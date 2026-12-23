class_name GameAudio
extends Node
## Sound effects and per-area music loops. Every sound is a file in assets/audio:
## music_<area>.mp3 is used first (then .ogg, then .wav); point MUSIC_SLOTS at a file to override.
## Music loops except for the opening and story endings.

const MUSIC_SLOTS := {
	"opening": "res://assets/audio/music_opening.mp3",
	"title": "", "gate": "", "atrium": "", "chapel": "", "catacombs": "", "relay": "", "shrine": "", "spire": "", "boss": "", "victory": "",
}

## Areas without their own track yet borrow one (Floor 2 until its music is in).
## Tracks that play once and end (story stings) instead of looping.
const ONE_SHOT := ["opening", "f6_end", "f7_end"]
# Trim the loudest room cues toward the soundtrack's -15.5 LUFS sample median.
# Leave the quieter story cues and the player's Music bus setting alone.
const ROOM_TRIM_DB := {
	"f4_reading": -2.5, "f2_processing": -2.0, "f4_consent": -1.5,
	"f7_roof": -1.5, "f5_garden": -1.0,
}
const AREA_FALLBACK := {"onboarding": "atrium", "processing": "catacombs", "staff": "relay", "assembly": "catacombs", "archive": "relay", "executive": "f5_lobby"}

var muted := false
var resolving_parry := false
## Volume steps 0..10 for the "Music" and "SFX" buses (pause menu > SYSTEM). Saved in settings.json,
## apart from the save slots. Tests point settings_path at the test folder (SaveData.use_test_dir).
var music_vol := 10
var sfx_vol := 10
static var settings_path := "user://settings.json"
var track = null
var _music: AudioStreamPlayer
var _pool: Array = []
var _damage_voice: AudioStreamPlayer
var _shield: AudioStreamPlayer
var _shield_on := false
const IMPACTS := {"damage":"tobin_grunt", "hit":"body_hit", "hitMetal":"alloy_hit", "shield_block":"shield_block", "shield_parry":"shield_parry"}
var _variation := {}
var _cache := {}
var _last := {}
# Fixed-tick headless runs can outrun the mixer. Resolve the same cues and
# streams, but only enqueue playback when there's an output device.
var _has_output := AudioServer.get_driver_name() != "Dummy"

func _ready() -> void:
	_ensure_bus("Music"); _ensure_bus("SFX")
	_music = AudioStreamPlayer.new()
	_music.volume_db = -6.0
	_music.bus = "Music"
	add_child(_music)
	for i in 13:
		var p := AudioStreamPlayer.new()
		p.volume_db = -3.0
		p.bus = "SFX"
		add_child(p)
		if i == 0: _damage_voice = p
		else: _pool.push_back(p)
	for prefix in IMPACTS.values():
		for i in 3: stream_of("%s_%d" % [prefix,i])
	_make_shield()
	for cue in ["tag_lock","shot","shield_raise","shield_hold"]: stream_of(cue)
	load_settings()

func _exit_tree() -> void:
	for voice in _pool + [_music, _damage_voice, _shield]:
		if voice != null and is_instance_valid(voice):
			voice.stop()
			voice.stream = null
	_cache.clear()

static func _ensure_bus(n: String) -> void:
	if AudioServer.get_bus_index(n) >= 0: return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, n)
	AudioServer.set_bus_send(i, "Master")

## Applies music_vol / sfx_vol to the buses (10 = the game's normal mix, 0 = silent).
func apply_volume() -> void:
	for pair in [["Music", music_vol], ["SFX", sfx_vol]]:
		var i := AudioServer.get_bus_index(pair[0])
		if i < 0: continue
		var v: int = clampi(int(pair[1]), 0, 10)
		AudioServer.set_bus_mute(i, v == 0)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(0.001, pow(v / 10.0, 1.6))))

func set_volume(which: String, v: int) -> void:
	if which == "music": music_vol = clampi(v, 0, 10)
	else: sfx_vol = clampi(v, 0, 10)
	apply_volume(); save_settings()

func load_settings() -> void:
	if FileAccess.file_exists(settings_path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(settings_path))
		if d is Dictionary:
			music_vol = clampi(int(d.get("music", 10)), 0, 10)
			sfx_vol = clampi(int(d.get("sfx", 10)), 0, 10)
			muted = bool(d.get("muted", false))
	apply_volume()

func save_settings() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(settings_path.get_base_dir()))
	var f := FileAccess.open(settings_path, FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify({"music": music_vol, "sfx": sfx_vol, "muted": muted}))
	f.close()

func _load(path: String) -> AudioStream:
	if _cache.has(path):
		return _cache[path]
	var s: AudioStream = null
	if ResourceLoader.exists(path):
		s = load(path)
	elif FileAccess.file_exists(path):
		# a sound dropped in without being imported by the editor yet: read the raw file instead
		if path.ends_with(".wav"): s = AudioStreamWAV.load_from_file(path)
		elif path.ends_with(".mp3"): s = AudioStreamMP3.load_from_file(path)
		elif path.ends_with(".ogg"): s = AudioStreamOggVorbis.load_from_file(path)
	# The player holds the current song. Don't retain every previous floor's MP3.
	if not path.get_file().begins_with("music_"): _cache[path] = s
	return s

## Plays a one-shot and returns its player (null if muted/missing), so long sounds can be stopped early.
func sfx(name: String) -> AudioStreamPlayer:
	# Enemy stagger callbacks can otherwise double the shield's discharge.
	if resolving_parry and name in ["tink", "clang"]: return null
	if muted:
		return null
	var now := Time.get_ticks_msec()
	if _last.has(name) and now - _last[name] < 30:
		return null
	_last[name] = now
	var cue := name
	if IMPACTS.has(name):
		var index := int(_variation.get(name,0))
		cue = "%s_%d" % [IMPACTS[name],index]
		_variation[name] = (index+1)%3
	var s := stream_of(cue)
	if s == null:
		return null
	# Incoming damage must survive a full room of simultaneous hit and death cues.
	if name == "damage":
		_damage_voice.stream = s
		if _has_output: _damage_voice.play()
		return _damage_voice
	for p in _pool:
		if not p.playing:
			p.stream = s
			if _has_output: p.play()
			return p
	_pool[0].stream = s
	if _has_output: _pool[0].play()
	return _pool[0]

## Game-wide sound swaps: every call site that asks for the key plays the value instead.
const SFX_ALIAS := {
	"shot": "tag_single", "beam": "tag_single", "ring": "tag_single",
	"menu": "field_menu", "select": "field_select", "deny": "field_deny",
	"cell": "field_cell", "pickup": "field_pickup", "relic": "field_relic",
	"levelup": "field_levelup", "save": "field_save", "charge": "field_charge",
	"tink": "field_tink", "clang": "field_clang", "clunk": "field_clunk",
	"step": "field_step", "land": "field_land", "slam": "field_slam",
	"swipe": "field_swipe", "disc": "field_disc", "drone": "field_drone",
	"door": "field_door", "break": "field_break", "crack": "field_crack",
	"rubble": "field_rubble", "teleport": "field_teleport", "death": "field_death",
	"roar": "field_roar", "splash": "field_splash", "organ": "field_organ",
	"noteHigh": "field_noteHigh", "noteLow": "field_noteLow",
	"enemyDie": "floor_enemy_explosion", "explode": "floor_enemy_explosion",   # enemy deaths
	"collapse": "debris_ceiling_floor", "rumble": "debris_ceiling_floor",      # walls, ceilings, floors coming down
}

func stream_of(name: String) -> AudioStream:
	name = SFX_ALIAS.get(name, name)
	var wav := "res://assets/audio/sfx_%s.wav" % name
	if ResourceLoader.exists(wav) or FileAccess.file_exists(wav): return _load(wav)
	return _load("res://assets/audio/sfx_%s.mp3" % name)

func music(area) -> void:
	if track == area:
		if area != null and area not in ONE_SHOT and not muted and _has_output and _music.stream != null and not _music.playing and not _music.stream_paused:
			_music.play()
		return
	track = area
	_music.stop()
	_music.stream = null
	if area == null:
		return
	var path: String = MUSIC_SLOTS.get(area, "")
	if path == "":
		for ext in ["mp3", "ogg", "wav"]:
			path = "res://assets/audio/music_%s.%s" % [area, ext]
			if ResourceLoader.exists(path):
				break
	var s := _load(path)
	if s == null and AREA_FALLBACK.has(area):
		track = null; music(AREA_FALLBACK[area]); track = area
		return
	if s == null:
		return
	if s is AudioStreamWAV:
		s.loop_mode = AudioStreamWAV.LOOP_DISABLED if area in ONE_SHOT else AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	elif "loop" in s:
		s.loop = not area in ONE_SHOT
	_music.volume_db = -6.0 + float(ROOM_TRIM_DB.get(area, 0.0))
	_music.stream = s
	if not muted and _has_output:
		_music.play()

func stop_music() -> void:
	_music.stop(); _music.stream = null; track = null

func stop_sfx() -> void:
	_damage_voice.stop()
	shield_hold(false)
	for p in _pool: p.stop()
	_last.clear()

func toggle_mute() -> void:
	muted = not muted
	save_settings()
	if muted:
		_music.stop()
		stop_sfx()
	elif track != null and _music.stream != null and _has_output:
		_music.play()

## The shield's sustained field. One dedicated voice, so one-shots cannot cut it off.
func _make_shield() -> void:
	if _shield != null: return
	_shield = AudioStreamPlayer.new()
	_shield.volume_db = -5.0
	_shield.bus = "SFX"
	add_child(_shield)

func shield_hold(active: bool) -> void:
	_make_shield()
	if not active or muted:
		_shield_on = false
		if _shield.playing: _shield.stop()
		return
	_shield_on = true
	if _shield.playing: return
	var s := stream_of("shield_hold")
	if s == null: return
	if s is AudioStreamWAV:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	elif "loop" in s:
		s.loop = true
	_shield.stream = s
	if _has_output: _shield.play()
