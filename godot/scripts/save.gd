class_name SaveData
## Save slots in user://saves/slot_N.json (4 slots). The old single save file
## (user://skeletal_city_save.json) is moved into slot 1 the first time the game runs
## and kept beside it as skeletal_city_save.json.bak.

const SLOTS := 4
static var legacy_path := "user://skeletal_city_save.json"
## Folder that holds the slot files. Test scripts call use_test_dir() so they never touch real saves.
static var dir := "user://saves"
static var _migrated := false
## Parsed slot contents keyed by slot number (null = empty). Menus read slots every frame.
static var _cache := {}
static var _suspends := {}

static func use_test_dir() -> void:
	_suspends.clear()
	dir = "user://test_saves"; legacy_path = dir + "/legacy_save.json"; _migrated = false; _cache = {}
	GameAudio.settings_path = dir + "/settings.json"

static func path(slot: int) -> String:
	return "%s/slot_%d.json" % [dir, slot]

static func suspend_path(slot: int) -> String:
	return "%s/suspend_%d.json" % [dir, slot]

static func suspended(slot: int):
	if _suspends.has(slot): return _suspends[slot]
	var file := suspend_path(slot)
	var d = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	if not (d is Dictionary and d.get("slot") == slot and d.get("room") is String
			and d.get("stats") is Dictionary and d.stats.get("hp", 0) > 0 and d.stats.has("mp")
			and d.has("x") and d.has("y") and d.has("savedAt") and FileAccess.file_exists("res://data/rooms/%s.json" % d.room)):
		d = null
	_suspends[slot] = d
	return d

static func suspend(slot: int, data: Dictionary) -> bool:
	migrate()
	var file := suspend_path(slot)
	if FileAccess.file_exists(file): return false
	data.slot = slot
	data.savedAt = int(Time.get_unix_time_from_system())
	var tmp := file + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return false
	var text := JSON.stringify(data, "", false, true)
	f.store_string(text)
	f.close()
	if FileAccess.get_file_as_string(tmp) != text: return false
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(file)) != OK: return false
	_suspends.erase(slot)
	return suspended(slot) != null

static func consume(slot: int) -> bool:
	if DirAccess.remove_absolute(ProjectSettings.globalize_path(suspend_path(slot))) != OK: return false
	_suspends.erase(slot)
	return true

static func latest_suspend() -> int:
	var best := -1
	for i in range(1, SLOTS + 1):
		var d = suspended(i)
		if d != null and (best < 0 or d.savedAt > suspended(best).savedAt): best = i
	return best

## Moves the old single save into slot 1 (only if slot 1 is empty).
static func migrate() -> void:
	if _migrated: return
	_migrated = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	if not FileAccess.file_exists(legacy_path) or FileAccess.file_exists(path(1)): return
	var d = JSON.parse_string(FileAccess.get_file_as_string(legacy_path))
	if not d is Dictionary: return
	if not d.has("savedAt"): d["savedAt"] = FileAccess.get_modified_time(legacy_path)
	if _store(1, d):
		DirAccess.rename_absolute(ProjectSettings.globalize_path(legacy_path), ProjectSettings.globalize_path(legacy_path + ".bak"))

static func _store(slot: int, data: Dictionary) -> bool:
	_cache.erase(slot)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var tmp := path(slot) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return false
	var text := JSON.stringify(data, "", false, true)
	f.store_string(text)
	f.close()
	# Verify the whole temporary file before replacing a working checkpoint.
	if FileAccess.get_file_as_string(tmp) != text: return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path(slot))) == OK

static func write(slot: int, data: Dictionary) -> bool:
	migrate()
	data["savedAt"] = Time.get_unix_time_from_system()
	return _store(slot, data)

static func read(slot: int):
	migrate()
	if _cache.has(slot): return _cache[slot]
	var d = null
	if FileAccess.file_exists(path(slot)):
		d = JSON.parse_string(FileAccess.get_file_as_string(path(slot)))
		if not (d is Dictionary and d.has("room")): d = null
	_cache[slot] = d
	return d

static func exists(slot: int) -> bool:
	return read(slot) != null

static func any_exists() -> bool:
	for i in range(1, SLOTS + 1):
		if exists(i): return true
	return false

static func first_empty() -> int:
	for i in range(1, SLOTS + 1):
		if not exists(i) and not FileAccess.file_exists(suspend_path(i)): return i
	return -1

## The slot saved most recently (for CONTINUE), or -1.
static func latest() -> int:
	var best := -1; var bt := -1.0
	for i in range(1, SLOTS + 1):
		var d = read(i)
		if d != null and float(d.get("savedAt", 0)) > bt:
			bt = float(d.get("savedAt", 0)); best = i
	return best

static func delete(slot: int) -> bool:
	if FileAccess.file_exists(suspend_path(slot)) and not consume(slot): return false
	_suspends.erase(slot)
	_cache.erase(slot)
	if FileAccess.file_exists(path(slot)):
		return DirAccess.remove_absolute(ProjectSettings.globalize_path(path(slot))) == OK
	return true

## Deletes every slot in the current folder (tests only: call use_test_dir() first).
static func clear() -> void:
	for i in range(1, SLOTS + 1): delete(i)

## Display summary of a slot: {"empty": true}, or room name, level, play time, save date and visited cells.
static func info(slot: int) -> Dictionary:
	var d = suspended(slot)
	if d == null: d = read(slot)
	if d == null: return {"empty": true}
	var rname := String(d.room).to_upper()
	if FileAccess.file_exists("res://data/rooms/%s.json" % d.room):
		var def = Room.get_def(String(d.room))
		if def is Dictionary: rname = "FLOOR %d - %s" % [int(def.get("floor", 1)), String(def.get("name", d.room)).to_upper()]
	var t := int(float(d.get("playTime", 0)))
	var st: Dictionary = d.get("stats", {})
	return {"empty": false, "room": rname, "lvl": int(st.get("lvl", 1)),
		"time": "%d:%02d:%02d" % [t / 3600, (t / 60) % 60, t % 60],
		"date": format_date(int(d.get("savedAt", 0))), "visited": d.get("visited", [])}

static func format_date(unix: int) -> String:
	if unix <= 0: return "--"
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var dt := Time.get_datetime_dict_from_unix_time(unix + bias)
	const MON := ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
	return "%02d %s %d  %02d:%02d" % [dt.day, MON[dt.month - 1], dt.year, dt.hour, dt.minute]
