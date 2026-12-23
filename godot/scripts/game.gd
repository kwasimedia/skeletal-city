extends Node2D
## Skeletal City: fixed 60 Hz loop, game state, room flow, combat resolution and rendering
## (port of main.js). Everything draws through Ctx in _draw(), in 384x216 game pixels (scaled 3x onto a 1152x648 canvas, see C.PX).

const Opening = preload("res://scripts/opening.gd")
const OPENING_TICKS := 4356 # 72.6 seconds at 60 Hz
const SKIP_TICKS := 36
var opening := Opening.new()
var opening_t := 0
var opening_skip := 0
var opening_armed := false
var autosave_t := 0
const AUTOSAVE_TICKS := 120
## Frames after entering a room during which enemies hold their attacks and deal no contact damage.
const ENTRY_GRACE := 100
## Boss difficulty. Every hit Tobin takes while a boss bar is up is multiplied by BOSS_DMG,
## his after-hit invulnerability drops to BOSS_INV frames, and every BOSS_PACE-th frame a boss's
## "next attack" countdown ticks an extra time (2 = gaps between attacks about a third shorter).
const BOSS_DMG := 1.75
const BOSS_INV := 50
const BOSS_PACE := 2
var boss_pace := BOSS_PACE   # 0 = off (moveset tests pin the boss's own timing)
## Regular enemies get tougher per floor (index = floor). hp/atk/xp multiply their base stats; pace = every
## Nth frame their attack cooldown ticks an extra time (0 = normal). Elites: chance per spawn from floor 3.
# Fixed to the room, never to equipped gear. Soften the first floor jump;
# absorb only part of the later accessory gains so exploration still pays off.
const TIER_HP := [1.0, 1.0, 2.1, 2.8, 3.5, 4.15, 4.7, 5.05]
const TIER_ATK := [1.0, 1.0, 1.25, 1.45, 1.7, 1.95, 2.2, 2.4]
const TIER_XP := [1.0, 1.0, 1.9, 2.4, 3.0, 3.6, 4.0, 4.3]
const TIER_PACE := [0, 0, 0, 5, 4, 3, 3, 3]
const ELITE_CHANCE := [0.0, 0.0, 0.0, 0.12, 0.16, 0.2, 0.2, 0.2]
var tiers := true            # false = base stats (tests that count hits pin this off)
const VW := C.VW
const VH := C.VH
const TS := C.TS

var ctx: Ctx
var input: GameInput
var audio: GameAudio
var fx: FX
var portrait: Texture2D

const Endgame = preload("res://scripts/endgame.gd")
var rush_round := -1
var rush_unlocked := false
var state := "title"
var title_cur := 0
## Title OPTIONS panel cursor (-1 = closed).
var title_opt := -1
var real_time := 0
var time := 0
var cam := Vector2.ZERO
var lights: Array = []
var solids: Array = []
var exits: Array = []          # room exit door frames (Art.find_exits)
var hitstop := 0
var grace := 0
var hypo_cooldown := 0
var auto_interact := false   # tests only: records and people start on contact, as if UP were pressed
var ents: Array = []
var enemies: Array = []
## Defeated enemies that still play a collapse (the live 3D trooper). Drawn only, never updated.
var fading: Array = []
const TobinLive := preload("res://scripts/tobin_live.gd")
var tobin_live: TobinLive
## Stand-in Player the title screen poses on the live Tobin stage (never added to the world).
var title_hero: Player = null
## Crew spawn zones from the room's "spawners" list (see update_spawners).
var spawners: Array = []
## Enemies the spawn zones may still raise on this visit (Kwasi, Dec 11: 8-10 per general area,
## then the room stays cleared until Tobin leaves and comes back). Room JSON "spawnBudget" overrides.
var spawn_left := 0
## Sub-weapon status effects (SubWeapons): enemy -> ticks left chilled / frozen, and the Stasis Stamp timer.
var chill := {}
var frozen := {}
var stasis_t := 0
## Frames left to show the sub-weapon name beside the HUD slot after a switch.
var sub_flash := 0
var projs: Array = []
var room: Room
var player: Player
var stats: Dictionary = {}
var flags: Dictionary = {}
var visited: Dictionary = {}
var survey := SurveyMap.new()
var seen: Dictionary = {}
var play_time := 0.0
var dialog = null
var menu: Dictionary = {}
var boss = null
var name_show = null
var transition = null
var svc = null          # open service-lift floor panel (SvcLift), or null
var shop := {}
var respawn = null
var victory_t := 0
var dawn_t := 0
var music_t := 0
var over_t := 0
var over_cur := 0
var show_fps := false
var cutscene := false
## Scripted sequence (Floor 2 -> Sim Floor hand-off): {"kind": "lock"|"chair"|"wake", "t", "fade"}. While set,
## Tobin is driven by seq_inp instead of the pad, and pause/map/saving are off.
var seq = null
var seq_inp := GameInput.new()
## Floor 4 (ArchiveFX): Signal Scan state, its cooldown, the augment's current whisper, frames since room entry.
var scan: Dictionary = {}
var scan_cd := 0
var whisper = null
var room_t := 0
## Save slot this run reads and writes (relay cradles save here). See SaveData / SlotsUI.
var current_slot := 1
var slots: Dictionary = {}

func _ready() -> void:
	randomize()
	ctx = Ctx.new(self)
	ctx.base = Transform2D(0.0, Vector2(C.PX, C.PX), 0.0, Vector2.ZERO)
	input = GameInput.new()
	audio = GameAudio.new()
	add_child(audio)
	fx = FX.new()
	portrait = UI.make_portrait(self)
	# Live 3D Tobin (MK III, promoted from the playtest Dec 22). Must be a child of this node: it reads get_parent().player.
	tobin_live = TobinLive.new()
	add_child(tobin_live)
	tobin_live.setup()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	audio.music("title")
	SaveData.migrate()
	rush_unlocked = Endgame.unlocked()
	if SaveData.latest() > 0: current_slot = SaveData.latest()

func title_items() -> Array:
	var items := ["CONTINUE", "NEW GAME", "LOAD GAME"] if SaveData.any_exists() else ["NEW GAME"]
	if SaveData.latest_suspend() > 0: items = ["RESUME RUN", "NEW GAME", "LOAD GAME"]
	if rush_unlocked: items.append("CRUCIBLE")
	return items + ["OPTIONS", "EXIT GAME"]

func is_fullscreen() -> bool:
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]

func toggle_fullscreen() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED if is_fullscreen() else DisplayServer.WINDOW_MODE_FULLSCREEN)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		input.last_device = "pad"
	elif e is InputEventKey or e is InputEventMouseButton:
		input.last_device = "keyboard"
	if e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_F11 or (e.physical_keycode == KEY_ENTER and e.alt_pressed):
			toggle_fullscreen()
	if e.is_action_pressed("toggle_fps"):
		show_fps = not show_fps

# ------------------------------------------------------------ game setup
func _int_stats(s: Dictionary) -> void:
	for k in ["lvl", "xp", "hp", "baseHp", "mp", "baseMp", "str", "con", "cells", "credits", "temper"]:
		s[k] = int(s.get(k, 0))
	for k in s.inv: s.inv[k] = int(s.inv[k])
	for k in s.buyback: s.buyback[k] = int(s.buyback[k])
	SubWeapons.fix_stats(s)

## Only an explicit NEW GAME runs the film. Defer room setup (and its music)
## until the handoff, so retries and test fixtures can still start directly.
func start_opening(slot: int) -> void:
	current_slot = slot
	state = "opening"
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	dialog = null
	opening_t = 0
	opening_skip = 0
	opening_armed = not input.held.pause # Start also selects NEW GAME.
	audio.stop_sfx()
	audio.music("opening")
	opening.cues(audio, -1.0 / 60.0, 0.0)

func _step_opening() -> void:
	opening_t += 1
	opening.cues(audio, (opening_t - 1) / 60.0, opening_t / 60.0)
	if not input.held.pause:
		opening_armed = true
		opening_skip = 0
	elif opening_armed:
		opening_skip += 1
	if opening_t >= OPENING_TICKS or opening_skip >= SKIP_TICKS:
		input.clear() # Keep poll's held history until Esc/Start is released.
		audio.stop_sfx()
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		opening.art.clear()
		new_game()
		_checkpoint_arrival()
		grace = ENTRY_GRACE + 40
		fx.show_banner("RAIN GATE", "OSTRANDER-KIEL HEADQUARTERS", C.cyan, 130)

func new_game() -> void:
	rush_round = -1
	autosave_t = 0
	hypo_cooldown = 0
	dialog = null; hitstop = 0; music_t = 0; victory_t = 0; transition = null
	stats = Items.new_stats(); flags = {}; visited = {}; seen = {}; play_time = 0.0
	seq = null; cutscene = false; dawn_t = 0
	player = Player.new(self)
	var st: Dictionary = Room.get_def("gate").start
	load_room("gate", float(st.x) * TS, float(st.y) * TS, 1)
	state = "play"

func load_game(slot: int = -1) -> void:
	if slot > 0: current_slot = slot
	var d = SaveData.read(current_slot)
	if d == null:
		new_game(); return
	_restore_run(d)
	fx.toast("Signal restored. Slot %d." % current_slot, C.cyan)

func _restore_run(d: Dictionary) -> void:
	rush_round = -1
	autosave_t = 0
	hypo_cooldown = int(d.get("hypo_cooldown", 0))
	dialog = null; hitstop = 0; music_t = 0; victory_t = 0; transition = null
	seq = null; cutscene = false; dawn_t = 0
	stats = Items.new_stats()
	# Inventory and equipment must not share references with the cached checkpoint.
	stats.merge(d.get("stats", {}).duplicate(true), true)
	_int_stats(stats)
	flags = d.get("flags", {}).duplicate(true)
	# Older saves may be at a lower relay after taking the service lift back.
	if not flags.has("checkpoint_floor"):
		var reached := int(Room.get_def(String(d.room)).get("floor", 1))
		var milestones := ["", "", "f2_banner", "sim_awake", "f4_awake", "f4_done", "f5_done", "f6_done"]
		for n in range(2, milestones.size()):
			if flags.get(milestones[n], false) or flags.get("svc_%d" % n, false):
				reached = maxi(reached, n)
		flags.checkpoint_floor = reached
	# Repair: a save that marks the Plated Duster as taken but has no coat gets the drop back.
	if flags.get("got_plated", false) and int(stats.inv.get("coat_plated", 0)) <= 0 and stats.equip.get("armor") != "coat_plated" and stats.buyback.get("coat_plated",0)==0:
		flags.erase("got_plated")
	visited = {}; seen = {}
	for k in d.get("visited", []): visited[k] = true
	for k in d.get("seen", []): seen[k] = true
	play_time = float(d.get("playTime", 0))
	# Relays refill HP/MP. Floor checkpoints and suspensions preserve current values.
	stats.hp = clampi(int(stats.hp), 1, Items.max_hp(stats)) if int(stats.hp) > 0 else Items.max_hp(stats)
	stats.mp = clampi(int(stats.mp), 0, Items.max_mp(stats))
	player = Player.new(self)
	load_room(String(d.room), float(d.x), float(d.y), int(d.get("facing", 1)))
	state = "play"

func resume_run(slot: int) -> void:
	var d = SaveData.suspended(slot)
	if d == null: return
	current_slot = slot
	_restore_run(d)
	if d.has("air"):
		player.ground = false
		player.vx = d.air.vx; player.vy = d.air.vy; player.jump_vx = d.air.jump_vx
		player.air_jump = d.air.jump; player.air_dash = d.air.dash; player.updraft = d.air.updraft
		player.last_safe = Vector2(d.air.safe_x, d.air.safe_y)
	if not SaveData.consume(slot):
		to_title()
		push_error("Could not consume suspended run.")
		return
	input.clear()
	fx.toast("RUN RESUMED. SAVE AT A RELAY CRADLE.", C.cyan)

func to_title() -> void:
	rush_round = -1
	hitstop = 0; music_t = 0; transition = null; victory_t = 0
	state = "title"; title_cur = 0; boss = null; audio.music("title")

static var HIDDEN := {}

func release_nursery() -> void:
	if room.id!="f6_nursery" or not flags.get("caretaker_dead",false): return
	for row in room.def.release_rows:
		var tiles: String = room.def.release_rows[row]
		for col in tiles.length(): room.set_ch(col,int(row),tiles[col])
	room.tex = load("res://assets/rooms/f6_nursery_open.png")
	room.tex_hi = load("res://assets/rooms/f6_nursery_open@3x.png")

func load_room(id: String, px: float, py: float, facing: int = 0) -> void:
	room = Room.new(id)
	# Older saves may have left Mae's before finishing the old clue checklist.
	if id == "sim_street" and flags.get("sim_left_zaeden", false):
		flags.sim_plaza_open = true
	release_nursery()
	var def := room.def
	svc = null
	shop.clear()
	ents = []; enemies = []; fading = []; projs = []; fx.reset(); boss = null; respawn = null
	SubWeapons.reset(self)
	var carriers := {}
	if HIDDEN.is_empty(): HIDDEN = JSON.parse_string(FileAccess.get_file_as_string("res://data/hidden_items.json"))
	var room_ents: Array = def.get("ents", []) + HIDDEN.add.get(id, [])
	for spec0 in room_ents:
		var spec: Dictionary = spec0
		if spec.type == "item" and HIDDEN.hide.has(String(spec.get("flag", ""))):
			spec = spec.duplicate(); spec.merge(HIDDEN.hide[String(spec.flag)], true)
		if spec.type == "item":
			if spec.get("flag") != null and flags.get(spec.flag, false): continue
			if spec.get("kind") == "sub" and spec.id in SubWeapons.owned(stats): continue
			var pk := {"kind": spec.get("kind", "item"), "id": spec.get("id"), "x": float(spec.x) * TS, "y": float(spec.y) * TS, "float": true, "flag": spec.get("flag")}
			var hide = spec.get("hide")
			var hf := String(spec.get("flag", "")) + "_found"
			if hide == null or (hide != "enemy" and flags.get(hf, false)):
				ents.push_back(Ents.Pickup.new(pk)); continue
			_hide_item(String(hide), spec, pk, hf, carriers)
			continue
		var e := Ents.make(spec.duplicate(), self)
		if e != null: ents.push_back(e)
	# lantern hides go into the room's own lantern nearest the item
	for k in carriers.keys():
		if not str(k).begins_with("lamp_"): continue
		var c: Dictionary = carriers[k]; carriers.erase(k)
		var best = null; var bd := INF
		for e in ents:
			if e is Ents.Lamp and e.gv("holds") == null:
				var d := Vector2(e.x, e.y).distance_to(Vector2(c.pk.x, c.pk.y))
				if d < bd: bd = d; best = e
		if best == null: ents.push_back(Ents.Pickup.new(c.pk)); continue
		best.o.holds = c.pk; best.o.flag = c.flag
		c.pk.x = best.x; c.pk.y = best.y + 6
	var ei := -1
	for spec0 in def.get("enemies", []):
		ei += 1
		var spec: Dictionary = spec0
		if spec.get("skipIf") != null and flags.get(spec.skipIf, false): continue
		if carriers.has(ei): spec = spec.duplicate(); spec.unique = carriers[ei]
		var e := Enemies.spawn(self, spec)
		if e != null: enemies.push_back(e)
	if id == "f5_boardroom" and flags.get("charlez_dead", false) and not flags.get("got_override_badge", false):
		ents.push_back(Ents.Pickup.new({"kind": "badge", "x": 32 * TS, "y": 176 - 44, "float": true}))
	spawners = []
	for sp in def.get("spawners", []):
		spawners.push_back({"spec": sp, "t": int(sp.get("first", 50)), "alive": []})
	spawn_left = int(def.get("spawnBudget", randi_range(8, 10))) if not spawners.is_empty() else 0
	var p := player
	p.x = px; p.y = py
	if facing != 0: p.facing = facing
	p.last_safe = Vector2(px, py)
	p.stair = null
	if p.state == "stairs": p.state = "stand"
	mark_visited()
	update_camera(true)
	if def.id == "shrine" and flags.get("enforcer_dead", false) and not stats.dash:
		ents.push_back(Ents.Pickup.new({"kind": "relic", "x": 30.0 * TS, "y": 9.0 * TS, "float": true, "flag": "got_dash"}))
	audio.music(room_music(def))
	if flags.get("boss_dead", false):
		flags["tp_f2_lift"] = true; stats["djump"] = true
	if int(def.get("floor", 1)) == 2 and not flags.get("f2_banner", false):
		flags.f2_banner = true
		fx.show_banner("WORKFORCE ONBOARDING", "OSTRANDER-KIEL  FLOOR 2", C.cyan, 160)
	fx.rain = []
	grace = ENTRY_GRACE
	solids = []
	for e in ents:
		var b = e.solid_box()
		if b != null: solids.push_back(b)
	if flags.get("got_scan", false) and not stats.get("scan", false): stats["scan"] = true
	ArchiveFX.on_room(self)
	Powers.on_room(self)
	exits = [] if int(room.def.get("floor", 1)) == 3 or room.def.get("simfx") != null else Art.find_exits(room)   # the Sim Floor keeps its street look

func mark_visited() -> void:
	var d := room.def
	var cx := int(d.gx) + clampi(int(floor(player.x / C.SCR_W)), 0, int(d.w) - 1)
	var cy := int(d.gy) + clampi(int(floor((player.y - 10) / C.SCR_H)), 0, int(d.h) - 1)
	visited["%d,%d" % [cx, cy]] = true

func update_camera(snap: bool) -> void:
	var p := player
	var tx := clampf(p.x - VW / 2.0 + p.facing * 18, 0, room.pw - VW)
	var ty := clampf(p.y - VH / 2.0 - 14, 0, room.ph - VH)
	# Keep the next ring in frame through the spring jump, not just while hanging.
	if room.def.has("climbFocus"):
		var focus := float(room.def.climbFocus)
		ty = minf(ty, focus + maxf(0.0, p.y - focus - 190.0) * 1.4)
	if snap: cam = Vector2(tx, ty)
	else: cam = Vector2(lerpf(cam.x, tx, 0.12), lerpf(cam.y, ty, 0.18))
	cam.x = clampf(cam.x, 0, room.pw - VW); cam.y = clampf(cam.y, 0, room.ph - VH)

# --------------------------------------------------------------- services
## Hidden gear and sub-weapons: room items with "hide" wait inside a cover and drop out when it breaks.
##  "lamp"   - a data-lantern at the item's spot; whip it
##  "wall"   - a cracked concrete panel over the spot; whip it three times
##  "hidden" - the same panel disguised as the room's own wall; Signal Scan shows it
##  "enemy"  - the room's enemy number "carrier" (default 0) carries it and drops it on death
## Covers remember being broken ("<flag>_found"), so a dropped item that wasn't picked up waits in the open.
func _hide_item(hide: String, spec: Dictionary, pk: Dictionary, hf: String, carriers: Dictionary) -> void:
	if hide == "enemy":
		var k := String(pk.kind)
		if k == "item" or k == "sub": k += ":" + String(pk.id)
		carriers[int(spec.get("carrier", 0))] = {"kind": k, "flag": spec.get("flag")}
		return
	if hide == "lamp":
		carriers["lamp_%d" % carriers.size()] = {"pk": pk, "flag": hf}
		return
	var tx := int(floor(float(spec.x))); var ty := int(floor(float(spec.y)))
	var n := 0
	while not room.solid(tx, ty) and room.ch(tx, ty) != "=" and n < 40:
		ty += 1; n += 1
	pk.y = (ty - 1.1) * TS
	var cover := {"x": floor(float(spec.x)) - 0.5, "y": ty - 3, "w": 2, "h": 3, "flag": hf, "holds": pk, "hidden": hide == "hidden"}
	ents.push_back(Ents.BreakWall.new(cover, self))

func spawn_pickup(kind: String, x: float, y: float, opts: Dictionary = {}) -> void:
	var id = null
	if kind.contains(":"):
		var parts := kind.split(":"); kind = parts[0]; id = parts[1]
	if kind == "sub" and id in SubWeapons.owned(stats): return
	# a drop that spawns inside a wall or ceiling would land there out of reach
	var tx := int(floor(x / TS)); var ty := maxi(0, int(floor(y / TS)))
	var limit := int(room.ph / TS)
	while ty < limit and room.solid(tx, ty): ty += 1
	y = maxf(y, ty * TS + 6.0)
	var o := {"kind": kind, "id": id, "x": x, "y": y}
	o.merge(opts, true)
	ents.push_back(Ents.Pickup.new(o))

func spawn_sub(type: String, x: float, y: float, f: int) -> void:
	if type == "drones":
		# Guard Drones: a new trio replaces the old one
		for q in projs:
			if q.type == "gdrone": q.dead = true
		for i in 3: projs.push_back(Proj.make_drone(self, i))
		return
	var p := Proj.make_sub(self, type, x, y, f)
	if p != null:
		projs.push_back(p)
		if p.type != "stamp": audio.sfx("tobin_throw")

func gain_xp(n: int, x: float, y: float) -> void:
	if rush_round >= 0: return
	var s := stats
	var pay := clampi(ceili(n / 5.0),1,35) if n > 0 else 0
	pay += roundi(pay * Items.gear(s,"credit_bonus"))
	s.credits += pay
	s.xp += n; fx.num(x, y - 10, "%d XP  +%d CR" % [n,pay], C.sodium)
	while s.xp >= Items.xp_for_level(s.lvl):
		s.xp -= Items.xp_for_level(s.lvl); s.lvl += 1
		s.baseHp += 8; s.baseMp += 4; s.str += 1; s.con += 1
		s.hp = Items.max_hp(s); s.mp = Items.max_mp(s)
		audio.sfx("levelup")
		fx.show_banner("LEVEL UP", "LV %d   MAX HP %d   STR +1   CON +1" % [s.lvl, Items.max_hp(s)], C.sodium, 160)

func see_enemy(e) -> void:
	if not seen.has(e.name):
		seen[e.name] = true
		if not e.boss: name_show = {"name": e.name, "t": 150}

func hit_breakables(b: Dictionary, dmg: float, set = null) -> void:
	for ent in ents:
		if not ent.hittable or ent.dead: continue
		if set != null and set.has(ent): continue
		if C.overlap(b, ent.box()):
			if set != null: set[ent] = true
			ent.take_hit(self, dmg)

func pit_fall(dmg: float = 16) -> void:
	if respawn != null or player.state == "dead": return
	var s := stats
	s.hp = int(s.hp) - int(dmg); fx.num(player.x, player.y - 40, int(dmg), "#ff6a7a"); audio.sfx("damage"); fx.shake(3, 10)
	fx.spark(player.x, player.y - 10, 10, C.cyan, 2.5)
	if s.hp <= 0:
		s.hp = 0; player.die(); return
	respawn = {"t": 0}

func teleport(room_id: String, pad_id: String) -> void:
	audio.sfx("teleport")
	transition = {"t": 0, "kind": "tp", "room_id": room_id, "pad_id": pad_id}

## Walk through a painted door (Doorway ent) into another room, arriving at its doorway <door_id>.
func go_doorway(room_id: String, door_id: String) -> void:
	if boss != null and not boss.dead: return
	audio.sfx("step")
	transition = {"t": 0, "kind": "doorway", "room_id": room_id, "pad_id": door_id}

## Only called at campaign handoffs, never on generic room loads or fast travel.
## The story unlocks floors in order. Keep the highest arrival in relay and suspend saves.
func _checkpoint_arrival() -> void:
	if rush_round >= 0 or dawn_t > 0 or player.state == "dead": return
	var n := int(room.def.get("floor", 1))
	var previous := int(flags.get("checkpoint_floor", 0))
	if n <= previous: return
	flags.checkpoint_floor = n
	var data := _run_data(player.x, player.y)
	data.facing = player.facing
	data.hypo_cooldown = hypo_cooldown
	if SaveData.write(current_slot, data):
		autosave_t = AUTOSAVE_TICKS
	else:
		flags.checkpoint_floor = previous
		fx.toast("AUTOSAVE FAILED. SAVE AT A RELAY CRADLE.", C.red)

func save_game(sp) -> void:
	if rush_round >= 0: return
	var s := stats
	s.hp = Items.max_hp(s); s.mp = Items.max_mp(s)
	var ok := _write_slot(current_slot, sp.px, sp.py)
	audio.sfx("save"); fx.flash = 12; fx.flash_col = C.cyan
	fx.toast("Saved to slot %d. HP and MP restored." % current_slot if ok else "HP and MP restored. (Could not write save file)", C.cyan)

func _write_slot(slot: int, x: float, y: float) -> bool:
	if rush_round >= 0 or dawn_t > 0: return false
	return SaveData.write(slot, _run_data(x, y))

func _run_data(x: float, y: float) -> Dictionary:
	return {"room": room.id, "x": x, "y": y, "stats": stats, "flags": flags, "visited": visited.keys(), "seen": seen.keys(), "playTime": play_time}

## Why the pause menu cannot save right now, or "" when it can.
func can_save_here() -> String:
	if rush_round >= 0 or dawn_t > 0 or victory_t > 0: return "CANNOT SUSPEND RIGHT NOW."
	if room == null or player == null: return "NO ACTIVE RUN."
	if boss != null: return "CANNOT SUSPEND DURING A BOSS FIGHT."
	if seq != null or cutscene or dialog != null: return "CANNOT SUSPEND DURING A CUTSCENE."
	if player.state == "dead" or transition != null or respawn != null: return "CANNOT SUSPEND RIGHT NOW."
	return ""

func suspend_run() -> bool:
	if state != "pause" or can_save_here() != "": return false
	var p := player
	var at := Vector2(p.x, p.y)
	var unsafe: bool = p.in_phase_box() or p.low_ceiling() or p.state in ["stairs", "hang", "reel", "slide", "dash"] or p.plat != null
	if unsafe: at = p.last_safe
	var data := _run_data(at.x, at.y)
	data.facing = p.facing
	data.hypo_cooldown = hypo_cooldown
	if not unsafe and not p.ground:
		data.air = {"vx": p.vx, "vy": p.vy, "jump_vx": p.jump_vx, "jump": p.air_jump,
			"dash": p.air_dash, "updraft": p.updraft, "safe_x": p.last_safe.x, "safe_y": p.last_safe.y}
	if not SaveData.suspend(current_slot, data): return false
	input.clear()
	to_title()
	return true

## Fixture helper for the isolated route tests.
func save_here(slot: int) -> bool:
	if not SaveData.dir.begins_with("user://test_saves"): return false
	var at: Vector2 = player.last_safe
	if not _write_slot(slot, at.x, at.y): return false
	current_slot = slot
	audio.sfx("save")
	return true

func _find_ent(id: String):
	for e in ents:
		if e.id == id: return e
	return null

func _find_enemy(n: String):
	for e in enemies:
		if e.name == n: return e
	return null

## The return address and the surviving channel can be discovered in either
## order. Derive readiness from existing save flags, including pre-diner saves.
func ward_link_ready() -> bool:
	return flags.get("got_guard_id", false) and flags.get("lore_return_line", false) \
		and flags.get("lore_zaeden_carrier", false) and not flags.get("ward_reply", false)

func at_ward_reader() -> bool:
	if room == null or room.id != "f6_echo" or not player.ground: return false
	for e in ents:
		if e is Ents.Trigger and e.o.get("flag") == "lore_return_line":
			return C.overlap(player.box(), C.box(e.px, e.py, e.w, e.h))
	return false

func send_ward_signal() -> bool:
	if state != "pause" or not ward_link_ready() or not at_ward_reader(): return false
	dialog = {"kind":"ward_reply", "speaker":"WARD NINE / RETURN LINE", "i":0, "t":0,
		"signal_lines":[1, 3], "lines":[
			"KRALL, T. Night shift. One open channel. The reader pulls the card halfway in.",
			"@TOBIN: Two taps. Same as the booth.",
			"The meters fall to zero. Tobin reaches for the card.",
			"Two knocks come back through the console.",
			"@ZAEDEN: You still owe me for that picture, Krall.",
			"@TOBIN: You made us stand in the sun for twenty minutes.",
			"@ZAEDEN: Five of us. I wanted one where we were all looking up.",
			"Connection lost. Return address retained.",
			"@TOBIN: I've got the address, Zae. I'm keeping it."]}
	state = "intro"
	audio.sfx("select")
	return true

## The diner choice: STAY is the bad ending (Tobin keeps the fake life), LEAVE goes on.
func resolve_choice(d: Dictionary) -> void:
	audio.sfx("dialogue")
	if d.get("kind") == "ending_choice":
		if d.sel == 0:
			flags.zaeden_free = true
			dialog = {"lines":Endgame.RESCUE,"signal_lines":[3],"i":0,"t":0,"speaker":"WARD NINE","kind":"lore"}
		else:
			dialog = d.normal
		return
	var stay := int(d.get("sel", 1)) == 0
	flags.sim_signal = true
	if stay:
		dialog = {"lines": ["@TOBIN: ...Yeah. I'll stay. Just for one more cup.", "@ZAEDEN: Good man. Shift doesn't start until you're ready.",
			"@ZAEDEN: It never starts, Krall. You never have to go back up there.",
			"@TOBIN: I put my hand over his. The tapping stops."], "i": 0, "t": 0, "speaker": "TOBIN", "kind": "sim_stay"}
	else:
		dialog = {"lines": ["@TOBIN: Two taps back, Zae. Message received.",
			"@ZAEDEN: Stay, Krall. Coffee's on me.",
			"@TOBIN: The curfew lights just went out. I can get through the street gate."], "i": 0, "t": 0, "speaker": "TOBIN", "kind": "lore"}
		flags.sim_left_zaeden = true
		flags.sim_plaza_open = true
		audio.sfx("ward_signal")
		audio.music(room_music(room.def))

## Which track plays in a room. Floors 2-4 have one track per zone (FlowMusic set, 2026-12-11);
## Floor 1 rooms use their area. Boss fights switch track in run_script / start_sim_boss.
const ROOM_MUSIC := {
	"f2_intake": "f2_intake", "f2_suites": "f2_intake", "f2_sorting": "f2_intake",
	"f2_conveyor": "f2_intake", "f2_diverter": "f2_intake", "f2_foreman": "f2_assembly",
	"f2_lockers": "f2_staff", "f2_payroll": "f2_staff",
	"f2_accounts": "f2_staff", "f2_strongroom": "f2_staff",
	"f2_processing": "f2_processing", "f2_podbay": "f2_processing",
	"f2_flood": "f2_processing", "f2_observation": "f2_processing",
	"f2_racks": "f2_racks", "f2_shaft": "f2_assembly", "f2_chamber": "f2_assembly",
	"sim_home": "f3_apartment", "sim_hall": "f3_apartment", "sim_street": "f3_street", "sim_diner": "f3_street", "sim_plaza": "f3_plaza",
	"f4_backup": "f4_gallery", "f4_gallery": "f4_gallery", "f4_lift": "f4_gallery", "f4_coldvault": "f4_gallery",
	"f4_workshop": "f4_reading",
	"f4_riser":"f4_stacks", "f4_redaction":"f4_gallery", "f4_stock":"f4_reading",
	"f4_stacks": "f4_stacks", "f4_secret": "f4_stacks", "f4_reading": "f4_reading", "f4_legacy": "f4_legacy",
	"f4_consent": "f4_consent", "f4_continuity": "f4_consent",
	"f5_arrival": "f5_lobby", "f5_pool": "f5_lobby", "f5_corelift": "f5_lobby", "f5_garden": "f5_garden",
	"f5_trading": "f5_trading", "f5_collection": "f5_collection", "f5_office": "f5_detail", "f5_security": "f5_detail",
	"f5_clearing": "f5_trading", "f5_audit": "f5_detail",
	"f5_conservatory": "f5_garden",
	"f5_boardroom": "f5_boardroom",
	"f6_landing": "f6_landing", "f6_memorial": "f6_landing", "f6_galleries": "f6_crew", "f6_nursery": "f6_crew",
	"f6_annex": "f6_landing", "f6_echo": "f6_spine",
	"f6_containment": "f6_crew",
	"f6_spine": "f6_spine", "f6_vault": "f6_spine", "f6_checkpoint": "f6_spine", "f6_antechamber": "f6_spine", "f6_core": "f6_spine",
	"f7_landing": "f7_ascent", "f7_stairwell": "f7_ascent", "f7_catwalks": "f7_ascent", "f7_antechamber": "f7_systems", "f7_servers": "f7_systems",
	"f7_rehearsal":"f7_systems", "f7_restricted":"f7_systems", "f7_mast":"f7_roof",
	"f7_arbiter": "f7_systems", "f7_throne": "f7_systems", "f7_access": "f7_roof", "f7_roof": "f7_roof", "f7_overlook": "f7_end",
}

func room_music(def) -> String:
	var id := String(def.id)
	if id == "shrine" and not flags.get("enforcer_dead", false): return "relay"
	return String(ROOM_MUSIC.get(id, def.area))

## Boss rewards that go straight into the inventory (once each, flag got_<id>).
func grant_items(ids: Array) -> void:
	for id in ids:
		if flags.get("got_" + id, false): continue
		flags["got_" + id] = true
		stats.inv[id] = int(stats.inv.get(id, 0)) + 1
		fx.toast("%s OBTAINED. EQUIP IT FROM THE MENU." % String(Items.ITEMS[id].name).to_upper(), C.sodium)
	audio.sfx("pickup")

## Sim Floor bosses: "super" (the superintendent glitches into an enforcer at the block gate) and "construct"
## (drops into the plaza when the founder screen breaks). Both use Vosk's moveset (Enemies.SimBoss).
func start_sim_boss(which: String) -> void:
	var sup := which == "super"
	var x0: float = player.x + (-90.0 if player.x > 200 else 90.0)
	var spec := {"type": "simboss", "x": x0 / TS, "y": player.y / TS,
		"sprite": "simsuper" if sup else "construct", "bossName": "Sim Super" if sup else "The Construct",
		"hp": 200 if sup else 300, "flag": "sim_super_dead" if sup else "sim_construct_dead"}
	var e = Enemies.spawn(self, spec)
	if e == null: return
	e.facing = C.sgn(player.x - e.x) if player.x != e.x else -1
	enemies.push_back(e); e.wake(self); boss = e
	if sup:
		flags.sim_super_fight = true
		fx.show_banner("SIM SUPER", "NOBODY LEAVES THE BLOCK", C.magenta, 140)
	else:
		fx.show_banner("THE CONSTRUCT", "IT WEARS HIS FACE", C.magenta, 160)
	fx.shake(3, 14); fx.flash = 14; fx.flash_col = C.magenta
	audio.music("f3_super" if sup else "f3_boss")

func run_script(action: String, trig) -> void:
	if action == "reclaim":
		Reclaimer.open(self)
		return
	if action == "zaeden_talk":
		# The NPC's interaction radius extends past the booth trigger.
		for e in ents:
			if e is Ents.Trigger and e.o.get("flag") == "lore_sim_zaeden":
				run_script("lore", e)
				break
		return
	if action == "sim_super":
		if flags.get("sim_super_dead", false):
			dialog = {"lines":["@TOBIN: The lock's gone. The street just loops back to Mae's.",
				"@TOBIN: All right, Zae. I'm listening."],"i":0,"t":0,"speaker":"TOBIN","kind":"lore"}
			state = "intro"; audio.sfx("menu")
			return
		if flags.get("sim_super_fight", false) or boss != null: return
		dialog = {"lines": ["@SUPER: I said nobody leaves, Mr. Krall.", "@SUPER: NOBODY. LEAVES. THE. BLOCK."], "i": 0, "t": 0, "speaker": "SUPER", "kind": "sim_super"}
		state = "intro"; audio.sfx("charge"); fx.shake(2, 20)
		return
	if action == "sim_break":
		if flags.get("sim_construct_dead", false) or boss != null: return
		flags.sim_break = true
		dialog = {"lines": ["@FOUNDER: Ward Nine. Ostrander-Kiel thanks you for your service.", "@FOUNDER: Ward Nine. Ward Nine. Ward N-",
			"@FOUNDER: YOU'RE ALL MINE. EVERY ONE OF YOU. MY SLAVES.", "@TOBIN: ...That's not an ad. Something's running this place.",
			"@ZAEDEN: Stay, Krall. Stay. Stay. STAY."], "i": 0, "t": 0, "speaker": "FOUNDER", "kind": "sim_break"}
		state = "intro"; audio.sfx("charge"); fx.shake(3, 30); fx.flash = 20; fx.flash_col = C.magenta
		return
	if action == "receptionist_talk":
		var rl: Array = ["@RECEPTIONIST: Leadership thanks you for your patience, Mr. Krall.",
			"@RECEPTIONIST: The severance offer remains open. It always will."]
		dialog = {"lines": rl, "i": 0, "t": 0, "speaker": "RECEPTIONIST", "kind": "lore"}
		state = "intro"; audio.sfx("menu")
		return
	if action == "sereya_talk":
		var sl: Array = ["@SEREYA: The boardroom is past Security. Charlez won't run. She never has."]
		if flags.get("lore_f5_portrait", false):
			sl.append("@SEREYA: Don't look at the portrait, Mr. Krall. I stopped looking years ago.")
		dialog = {"lines": sl, "i": 0, "t": 0, "speaker": "SEREYA", "kind": "lore"}
		state = "intro"; audio.sfx("menu")
		return
	if action == "neighbor":
		# The repeated greeting is an optional tell.
		var n := int(flags.get("sim_nb", 0)) + 1
		flags.sim_nb = n
		var nl: Array = ["@NEIGHBOR: Morning, Tobin! Big day today, huh? Big day."]
		if n == 2:
			nl.append("@TOBIN: Same words. Same smile. Even the little wave at the end.")
		dialog = {"lines": nl, "i": 0, "t": 0, "speaker": "NEIGHBOR", "kind": "lore"}
		state = "intro"; audio.sfx("menu")
		return
	# a floor's exit lift, ridden again after that floor is done: no speech, just the ride
	if (action == "f4_end" or action == "f5_end") and flags.get(action.replace("_end", "_done"), false):
		if seq == null:
			audio.sfx("door")
			seq = {"kind": "out", "t": 0, "fade": 0.0, "dest": "f5_arrival" if action == "f4_end" else "f6_landing"}
		return
	if action=="f4_end" and not flags.get("redactor_down",false):
		fx.toast("LIFT LOCKED. CLIMB THE RISER TO THE RIGHT." if stats.get("grapple",false) else "GRAPPLE CORE REQUIRED. CHECK THE COLD VAULT.",C.sodium)
		audio.sfx("deny")
		return
	if action == "f5_end" and not flags.get("got_override_badge", false):
		dialog = {"lines": ["@NORCANA: A private express lift. No buttons. One badge slot.",
			"@NORCANA: It wants an executive badge, Krall. Charlez dropped hers in the boardroom.",
			"@TOBIN: Then I go back and get it."], "i": 0, "t": 0, "speaker": "NORCANA", "kind": "lore"}
		state = "intro"; audio.sfx("menu"); fx.toast("NEEDS THE OVERRIDE BADGE", Color("#ffb040"))
		return
	if action == "lore" or action == "f2_end" or action == "f4_end" or action == "f5_end" or action == "scan_unlock":
		var lines: Array = trig.o.get("lines", [])
		if action == "f2_end":
			lines = ["Whoever this was, they were wearing my old squad's patch.", "My head... the port. Something's pulling at the port.", "Got to... sit down. Just for a second."]
		if trig.o.get("flag") != null: flags[trig.o.flag] = true
		if lines.is_empty(): return
		dialog = {"lines": lines, "i": 0, "t": 0, "speaker": String(trig.o.get("speaker", "TOBIN")), "kind": action}
		if trig.o.get("flag") == "lore_sim_zaeden" and flags.get("sim_left_zaeden", false):
			dialog.lines = ["@ZAEDEN: Stay, Krall. Coffee's on me.", "@TOBIN: I heard you the first time. Two taps."]
		elif trig.o.get("flag") == "lore_zaeden_carrier":
			dialog.lines = lines.duplicate()
			if flags.get("sim_signal", false):
				dialog.lines.append("@TOBIN: Two taps under the table. You got the warning through.")
			if not flags.get("ward_reply", false):
				dialog.lines.append("Reply path: local return line. Authentication: Ward Nine staff ID.")
				if not flags.get("lore_return_line", false):
					dialog.lines.append("@TOBIN: The return cables run up the Spine. I need to get above them.")
				if not flags.get("got_guard_id", false):
					dialog.lines.append("@TOBIN: My card. The maintenance locker under Rain Gate.")
				elif flags.get("lore_return_line", false):
					dialog.lines.append("@TOBIN: That reader above the Cable Spine. I can try my old ID there.")
		elif trig.o.get("flag") == "lore_return_line" and not flags.get("ward_reply", false):
			dialog.lines = lines + ["A narrow slot under the monitor. Someone scratched WARD 9 into the metal."]
			if flags.get("lore_relay_dispatch", false):
				dialog.lines.append("@TOBIN: Same line as Relay Dispatch. Even cutting the power didn't stop it.")
			if ward_link_ready():
				dialog.lines.append("@TOBIN: His address is still on the carrier. I'll use my old Guard ID.")
				dialog.lines.append("ITEMS / OLD GUARD ID / SEND SIGNAL")
		elif trig.o.get("choice") != null:
			dialog.choice = trig.o.choice; dialog.sel = 1
			dialog.signal_lines = trig.o.get("signal_lines", [])
		state = "intro"; audio.sfx("menu")
		return
	if action == "ambush":
		var n := 0
		for e in enemies:
			if e.spec.get("group") != null and e.spec.get("group") == trig.o.get("group") and e.activate(): n += 1
		if n > 0:
			fx.toast("AMBUSH", C.red); audio.sfx("charge"); fx.shake(2, 10)
	elif action == "shrine_boss":
		if flags.get("enforcer_dead", false): return
		var sh = _find_ent("shrine_shutter")
		if sh != null: sh.set_open(self, false)
		var b = _find_enemy("Enforcer Vosk")
		if b != null:
			b.wake(self); boss = b; fx.show_banner("ENFORCER VOSK", "HEAD OF CORPORATE SECURITY", C.red, 140); audio.music("shrine")
	elif action == "warden":
		if flags.get("warden_dead", false): return
		var b = _find_enemy("Harvest Warden")
		if b == null or b.state != "dormant": return
		for id in ["warden_shutter_l", "warden_shutter_r"]:
			var sh = _find_ent(id)
			if sh != null: sh.set_open(self, false)
		music_t = 0
		b.wake(self); boss = b; fx.show_banner("HARVEST WARDEN", "WORKFORCE ONBOARDING: POD BAY", C.sodium, 150); audio.music("f2_warden")
	elif action == "custodian":
		if flags.get("custodian_dead", false): return
		var b = _find_enemy("Records Custodian")
		if b == null or b.state != "dormant": return
		for id in ["custodian_shutter_l", "custodian_shutter_r"]:
			var sh = _find_ent(id)
			if sh != null: sh.set_open(self, false)
		b.wake(self); boss = b; fx.show_banner("RECORDS CUSTODIAN", "LEGACY & RECORDS: COLD VAULT", C.sodium, 150); audio.music("f4_custodian")
	elif action == "proxy":
		if flags.get("proxy_dead", false): return
		var b = _find_enemy("Zarzant Khederian")
		if b == null or b.state != "dormant": return
		for id in ["proxy_shutter_l", "proxy_shutter_r"]:
			var sh = _find_ent(id)
			if sh != null: sh.set_open(self, false)
		b.wake(self); boss = b; fx.show_banner("ZARZANT KHEDERIAN", "THE FOUNDER'S PROXY", C.sodium, 160); audio.music("f4_boss")
	elif action == "charlez":
		if flags.get("charlez_dead", false): return
		var b = _find_enemy("Charlez Kerambrun")
		if b == null or b.state != "dormant": return
		for id in ["charlez_shutter_l", "charlez_shutter_r"]:
			var sh = _find_ent(id)
			if sh != null: sh.set_open(self, false)
		b.wake(self); boss = b; fx.show_banner("CHARLEZ KERAMBRUN", "CHAIR OF THE BOARD", C.sodium, 160); audio.music("f5_boss")
	elif action == "detail":
		if flags.get("detail_dead", false): return
		var b = _find_enemy("Ndegwa Gituku")
		var b2 = _find_enemy("Issa Mansour")
		if b == null or b2 == null or b.state != "dormant": return
		for id in ["detail_shutter_l", "detail_shutter_r"]:
			var sh = _find_ent(id)
			if sh != null: sh.set_open(self, false)
		b.wake(self); b2.wake(self); boss = b
		fx.show_banner("NDEGWA & ISSA", "THE CHAIR'S DETAIL", C.sodium, 160); audio.music("f5_detail")
	elif action == "caretaker":
		if flags.get("caretaker_dead", false): return
		var b = _find_enemy("The Caretaker")
		if b == null or b.state != "dormant": return
		for id in ["caretaker_shutter_l", "caretaker_shutter_r"]:
			var sh = _find_ent(id)
			if sh != null: sh.set_open(self, false)
		b.wake(self); boss = b; fx.show_banner("THE CARETAKER", "POD NURSERY: INTAKE", C.magenta, 150); audio.music("f6_caretaker")
	elif action == "founder":
		if flags.get("founder_dead", false): return
		var b = _find_enemy("The Founder")
		if b == null or b.state != "dormant": return
		var sh = _find_ent("founder_shutter")
		if sh != null: sh.set_open(self, false)
		b.wake(self); boss = b
		fx.show_banner("ADRYEL OSTRANDER", "THE FOUNDER", C.magenta, 170); audio.music("f6_boss")
		fx.shake(3, 20); fx.flash = 14; fx.flash_col = C.magenta
	elif action == "arbiter":
		if flags.get("arbiter_dead", false): return
		var b = _find_enemy("The Arbiter")
		if b == null or b.state != "dormant": return
		for id in ["arbiter_shutter_l", "arbiter_shutter_r"]:
			var sh = _find_ent(id)
			if sh != null: sh.set_open(self, false)
		b.wake(self); boss = b; fx.show_banner("THE ARBITER", "SYSTEMS ROOM: ACCESS DENIED", C.red, 150)
		audio.music(_f7_track("f7_arbiter", "f6_caretaker"))
	elif action == "sereya":
		if flags.get("sereya_dead", false): return
		var b = _find_enemy("Sereya Ostrander")
		if b == null or b.state != "dormant": return
		for id in ["sereya_shutter_l", "sereya_shutter_r"]:
			var sh = _find_ent(id)
			if sh != null: sh.set_open(self, false)
		b.wake(self); boss = b
		fx.show_banner("SEREYA OSTRANDER", "THE SUCCESSOR", C.red, 170); audio.music(_f7_track("f7_boss", "f6_boss"))
		fx.shake(4, 24); fx.flash = 14; fx.flash_col = C.red
	elif action == "crewmate":
		if flags.get("crew_dead", false): return
		var b = _find_enemy("Old Crewmate")
		if b == null or b.state != "dormant": return
		var sh = _find_ent("crew_shutter")
		if sh != null: sh.set_open(self, false)
		b.wake(self); boss = b; fx.show_banner("THE OLD CREWMATE", "WARD NINE NIGHT SHIFT, REASSIGNED", C.sodium, 150); audio.music("f2_boss")
	elif action == "boss":
		if flags.get("boss_dead", false): return
		var sh = _find_ent("boss_shutter")
		if sh != null: sh.set_open(self, false)
		var b = _find_enemy("The Choirmaster")
		if b != null:
			b.wake(self); boss = b; fx.show_banner("THE CHOIRMASTER", "OSTRANDER-KIEL BROADCAST INTELLIGENCE", C.magenta, 160); audio.music("boss")

func _f7_track(want: String, fallback: String) -> String:
	return want if ResourceLoader.exists("res://assets/audio/music_%s.mp3" % want) else fallback

func on_boss_defeated(e) -> void:
	if rush_round >= 0:
		if boss != e or player.state == "dead": return
		boss = null
		state = "rush_between"; over_t = 0
		audio.music(null); audio.sfx("relic")
		return
	boss = null
	if e.name == "Enforcer Vosk":
		audio.music(null)
		ents.push_back(Ents.Pickup.new({"kind": "relic", "x": e.x, "y": 8.5 * TS, "float": true, "drop": true, "flag": "got_dash"}))
		fx.toast("LOCKDOWN ENGAGED. EAST EXIT SEALED.", C.red)
		music_t = 150
	elif e.name == "Harvest Warden":
		flags.warden_dead = true
		audio.music(null); music_t = 150
		for id in ["warden_shutter_l", "warden_shutter_r"]:
			var sh = _find_ent(id)
			if sh != null: sh.set_open(self, true)
		ents.push_back(Ents.Pickup.new({"kind": "hp", "x": e.x, "y": e.y - 30}))
		Powers.drop(self, "slide", e.x + 30, e.y - 40)
		fx.show_banner("WARDEN DOWN", "POD BAY RELEASED", C.sodium, 150)
	elif e.name == "Records Custodian":
		flags.custodian_dead = true
		audio.music(null); music_t = 150
		for id in ["custodian_shutter_l", "custodian_shutter_r"]:
			var sh = _find_ent(id)
			if sh != null: sh.set_open(self, true)
		ents.push_back(Ents.Pickup.new({"kind": "hp", "x": e.x, "y": e.y - 30}))
		Powers.drop(self, "grapple", e.x - 30, e.y - 40)
		fx.show_banner("CUSTODIAN DOWN", "THE COLD VAULT IS OPEN", C.sodium, 150)
		fx.toast("AUGMENT: Their records keeper. They'll notice that.", C.cyan)
	elif e.name == "Zarzant Khederian":
		flags.proxy_dead = true
		audio.music(null); music_t = 200
		for id in ["proxy_shutter_l", "proxy_shutter_r"]:
			var sh = _find_ent(id)
			if sh != null: sh.set_open(self, true)
		ents.push_back(Ents.Pickup.new({"kind": "hp", "x": e.x + 20, "y": e.y - 30}))
		dialog = {"lines": ["The cables let go of him all at once. The drum winds down.",
			"@KHEDERIAN: ...My office had a window. I used to watch the trains.",
			"@KHEDERIAN: Neal, Zaeden. I filed his death certificate.",
			"@KHEDERIAN: Three minutes later, somebody signed him in.",
			"@AUGMENT: Something just started playing on the engine. A recording. Dated after the founder's death.",
			"@FOUNDER: Continuity log, entry one. If you are watching this, the transfer took.",
			"@FOUNDER: The body was the only part of me that was ever going to fail.",
			"@TOBIN: That's the proof. He never died. He moved in.",
			"@AUGMENT: He's running it from the Executive Levels. The Redactor's locked the lift. Grapple up the shaft past it."],
			"i": 0, "t": 0, "speaker": "TOBIN", "kind": "proxy_end"}
		state = "intro"
	elif e.name in ["Ndegwa Gituku", "Issa Mansour"]:
		flags.detail_dead = true
		Powers.drop(self, "magboots", 24 * TS, 9 * TS)
		audio.music(null); music_t = 200
		for id in ["detail_shutter_l", "detail_shutter_r"]:
			var sh = _find_ent(id)
			if sh != null: sh.set_open(self, true)
		ents.push_back(Ents.Pickup.new({"kind": "hp", "x": e.x, "y": e.y - 30}))
		dialog = {"lines": ["Ndegwa plants the umbrella and stays down on one knee. Issa doesn't get up.",
			"@ISSA: Twenty years we stood in front of that board. Nobody ever got past both of us.",
			"@NDEGWA: Charlez is in the boardroom. She will not run. She never has.",
			"@NDEGWA: The cameras on this floor went dark an hour ago. Not your doing, Mr. Krall. Ask who is clearing your road.",
			"@TOBIN: Stay down. Both of you."],
			"i": 0, "t": 0, "speaker": "TOBIN", "kind": "detail_end"}
		state = "intro"
	elif e.name == "The Caretaker":
		flags.caretaker_dead = true
		release_nursery()
		Powers.drop(self, "phase", e.x - 30, e.y - 40)
		audio.music(null); music_t = 150
		for id in ["caretaker_shutter_l", "caretaker_shutter_r"]:
			var sh = _find_ent(id)
			if sh != null: sh.set_open(self, true)
		ents.push_back(Ents.Pickup.new({"kind": "hp", "x": e.x, "y": e.y - 30}))
		ents.push_back(Ents.Pickup.new({"kind": "cell5", "x": e.x + 16, "y": e.y - 30}))
		fx.show_banner("CARETAKER DOWN", "THE NURSERY IS QUIET", C.magenta, 150)
	elif e.name == "The Founder":
		flags.founder_dead = true
		audio.music("f6_end"); music_t = 9999
		dialog = {"lines": ["The bust cracks down the middle. Every screen in the core goes white, then dark.",
			"@FOUNDER: You can't... I AM the city. Every street. Every face. Every morning.",
			"@NORCANA: The simulation's dropping, Krall. All of it. Every pod on the floor is waking up.",
			"@FOUNDER: Then who... will keep them...",
			"@TOBIN: They'll keep themselves.",
			"@SEREYA: Well done, Mr. Krall. Truly. The chair is empty now.",
			"@TOBIN: Sereya. Charlez told me about your successor.",
			"@SEREYA: Then you know where I'm going. Catch me, if you can."],
			"i": 0, "t": 0, "speaker": "TOBIN", "kind": "founder_end"}
		state = "intro"
	elif e.name == "The Arbiter":
		flags.arbiter_dead = true
		Powers.drop(self, "updraft", e.x - 30, e.y - 40)
		audio.music(null); music_t = 150
		for id in ["arbiter_shutter_l", "arbiter_shutter_r"]:
			var sh = _find_ent(id)
			if sh != null: sh.set_open(self, true)
		ents.push_back(Ents.Pickup.new({"kind": "hp", "x": e.x, "y": e.y - 30}))
		ents.push_back(Ents.Pickup.new({"kind": "cell5", "x": e.x + 16, "y": e.y - 30}))
		fx.show_banner("ARBITER DOWN", "THE THRONE ROOM IS OPEN", C.red, 150)
	elif e.name == "Sereya Ostrander":
		flags.sereya_dead = true
		audio.music(null); music_t = 9999
		for id in ["sereya_shutter_l", "sereya_shutter_r"]:
			var sh = _find_ent(id)
			if sh != null: sh.set_open(self, true)
		dialog = {"lines": ["The chassis drops to one knee. The violet core gutters and goes dark.",
			"@SEREYA: I would have kept them safe. Fed. Quiet. Every one of them.",
			"@TOBIN: Asleep.",
			"@SEREYA: ...Listen to them down there. You've handed the city to a mob.",
			"@NORCANA: No. He handed it back.",
			"@TOBIN: It's over, Sereya. Nobody's in the chair now."],
			"i": 0, "t": 0, "speaker": "TOBIN", "kind": "sereya_end"}
		state = "intro"
	elif e.name == "Charlez Kerambrun":
		audio.music(null); music_t = 200
		flags.sereya_left = true
		ents.push_back(Ents.Pickup.new({"kind": "badge", "x": e.x, "y": e.y - 44, "float": true, "drop": true}))
		for id in ["charlez_shutter_l", "charlez_shutter_r"]:
			var sh = _find_ent(id)
			if sh != null: sh.set_open(self, true)
		ents.push_back(Ents.Pickup.new({"kind": "hp", "x": e.x, "y": e.y - 30}))
		dialog = {"lines": ["The frame folds at the knees. The canopy hisses open.",
			"@CHARLEZ: ...Eighty-one years. Twelve of them in that machine. You'd think I'd be ready.",
			"@CHARLEZ: You think you're here to free the tower. Sereya told you that.",
			"@CHARLEZ: She has a successor waiting. Her own mind in the founder's chair, and nothing drained but the rest of you.",
			"@NORCANA: Krall. Her badge holds the board's files. It's true. The successor project is Sereya's.",
			"@TOBIN: Then I'm not handing her the city. I'm ending the thing that runs it.",
			"@CHARLEZ: Take the badge. Go up. Be faster than her."],
			"i": 0, "t": 0, "speaker": "TOBIN", "kind": "charlez_end"}
		state = "intro"
	elif e.name == "Sim Super":
		audio.music(null); music_t = 150
		fx.show_banner("CURFEW LIFTED", "THE STREET LOOPS BACK TO MAE'S", C.magenta, 150)
	elif e.name == "The Construct":
		audio.music(null)
		grant_items(["live_lash", "coat_hood"])
		fx.show_banner("PULLED FROM THE SIGNAL", "LIVE-WIRE LASH + NIGHT MARKET HOOD", C.magenta, 200)
		dialog = {"lines": ["@TOBIN: The mask's off. There's nothing under it. Just light.", "The rain stops in mid-air. The plaza peels away like wet paper.",
			"@TOBIN: Something put me in here. Something with the founder's voice.", "@TOBIN: And it knew exactly which face to use."], "i": 0, "t": 0, "speaker": "TOBIN", "kind": "sim_drop"}
		state = "intro"
	elif e.name == "Old Crewmate":
		audio.music(null)
		var sh = _find_ent("crew_shutter")
		if sh != null: sh.set_open(self, true)
		dialog = {"lines": ["Whoever this was, they were wearing my old squad's patch.", "My head... the port. Something's pulling at the port.",
			"That chair. Onboarding. It's... humming at me.", "Got to... sit down. Just for a second."], "i": 0, "t": 0, "speaker": "TOBIN", "kind": "f2_handoff"}
		state = "intro"
	elif e.name == "The Choirmaster":
		flags.boss_dead = true
		flags["tp_f2_lift"] = true
		stats["djump"] = true
		grant_items(["vestment"])
		audio.music(null)
		music_t = 150
		fx.show_banner("BROADCAST SILENCED", "SKILL UNLOCKED: DOUBLE JUMP", C.magenta, 180)
		fx.toast("DOUBLE JUMP: PRESS JUMP AGAIN IN MID-AIR.", C.magenta)
		fx.toast("SERVICE LIFT ONLINE: WORKFORCE ONBOARDING. STAND ON THE PAD, PRESS UP.", C.cyan)

# ----------------------------------------------------------------- update
func _physics_process(_dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	step()
	step_us = Time.get_ticks_usec() - t0
	queue_redraw()

func step() -> void:
	input.poll()
	if input.pad_event != null:
		fx.toast(input.pad_event.text, C.cyan); input.pad_event = null
	real_time += 1
	var inp := input
	match state:
		"title":
			fx.rain_update(true, null, Vector2.ZERO, real_time)
			fx.update()
			if title_opt >= 0:
				UI.update_title_options(self); return
			var items := title_items()
			if inp.pressed.up:
				title_cur = (title_cur + items.size() - 1) % items.size(); audio.sfx("menu")
			if inp.pressed.down:
				title_cur = (title_cur + 1) % items.size(); audio.sfx("menu")
			if inp.pressed.confirm or inp.pressed.pause:
				if items[title_cur] == "EXIT GAME":
					get_tree().quit()
					return
				audio.sfx("select")
				match items[title_cur]:
					"RESUME RUN": resume_run(SaveData.latest_suspend())
					"CRUCIBLE": state = "rush_ready"
					"CONTINUE": load_game(SaveData.latest())
					"OPTIONS": title_opt = 0
					"LOAD GAME": SlotsUI.open(self, "load", "title")
					"NEW GAME":
						# NEW GAME: straight into the first empty slot; with all four full, pick one to replace.
						var slot := SaveData.first_empty()
						if slot > 0:
							start_opening(slot)
						else: SlotsUI.open(self, "new", "title")
				inp.clear()
		"slots":
			if slots.get("from") == "title":
				fx.rain_update(true, null, Vector2.ZERO, real_time); fx.update()
			SlotsUI.update(self)
			if state != "slots": inp.clear()
		"opening":
			_step_opening()
		"intro":
			var d = dialog
			d.t += 1
			if d.t == 1 and d.i in d.get("signal_lines", []):
				audio.sfx("ward_signal")
			update_play(true)
			var choosing: bool = d.has("choice") and d.i == d.lines.size() - 1 and d.t * 0.8 >= String(UI.dlg_line(d)[1]).length()
			if choosing:
				if d.get("kind") != "ending_choice": audio.music("f3_stay")
				# a two-way choice on the last line: LEFT/RIGHT picks, CONFIRM commits
				if inp.pressed.left or inp.pressed.right:
					d.sel = 1 - int(d.get("sel", 1)); audio.sfx("dialogue")
				if inp.pressed.confirm or inp.pressed.attack or inp.pressed.jump:
					inp.clear(); resolve_choice(d)
			elif inp.pressed.confirm or inp.pressed.attack or inp.pressed.back or inp.pressed.jump:
				audio.sfx("dialogue")
				var line: String = UI.dlg_line(d)[1]
				if d.t * 0.8 < line.length(): d.t = 999
				else:
					d.i += 1
					if d.i >= d.lines.size():
						var kind: String = String(d.get("kind", ""))
						dialog = null; state = "play"; grace = ENTRY_GRACE + 40
						if kind == "ward_reply":
							flags.ward_reply = true
							fx.toast("WARD NINE / RETURN ADDRESS SAVED", C.cyan)
						elif kind == "f2_end":
							flags.f2_done = true; victory_t = 90; audio.music(null)
						elif kind == "f2_handoff":
							flags.f2_done = true; seq = {"kind": "chair", "t": 0, "fade": 0.0}
						elif kind == "sim_wake":
							seq = null; cutscene = false; flags.sim_awake = true
							_checkpoint_arrival()
							fx.show_banner("SIM FLOOR", "WARD NINE, TWO YEARS AGO", C.cyan, 160)
						elif kind == "sim_stay":
							flags.sim_bad_end = true; victory_t = 90
						elif kind == "sim_super": start_sim_boss("super")
						elif kind == "sim_break": start_sim_boss("construct")
						elif kind == "sim_drop":
							flags.sim_done = true; audio.music(null)
							seq = {"kind": "out", "t": 0, "fade": 0.0, "dest": "f4_backup"}
						elif kind == "f4_wake":
							seq = null; cutscene = false; flags.f4_awake = true
							_checkpoint_arrival()
							fx.show_banner("FLOOR 4", "THE ARCHIVES", C.cyan, 160)
							fx.toast("THE AUGMENT IS TALKING NOW. LISTEN TO IT.", C.magenta)
						elif kind == "scan_unlock": ArchiveFX.unlock_scan(self)
						elif kind == "proxy_end":
							fx.show_banner("THE ENGINE IS SILENT", "INDEX RISER BEYOND THE LIFT", C.cyan, 160)
						elif kind == "f4_end":
							flags.f4_done = true; flags.augment_named = true; audio.music(null)
							seq = {"kind": "out", "t": 0, "fade": 0.0, "dest": "f5_arrival"}
						elif kind == "detail_end":
							fx.show_banner("THE DETAIL IS DOWN", "THE BOARDROOM IS AHEAD", C.cyan, 160)
						elif kind == "charlez_end":
							fx.toast("SHE DROPPED THE OVERRIDE BADGE. TAKE IT.", Color("#ffb040"))
						elif kind == "founder_end":
							flags.f6_done = true; audio.music(null)
							seq = {"kind": "out", "t": 0, "fade": 0.0, "dest": "f7_landing"}
						elif kind == "sereya_end":
							fx.show_banner("THE SUCCESSOR FALLS", "THE CITY IS AWAKE", C.red, 160)
						elif kind == "f5_end":
							flags.f5_done = true; audio.music(null)
							seq = {"kind": "out", "t": 0, "fade": 0.0, "dest": "f6_landing"}
						inp.clear()
					else: d.t = 0
		"play":
			if autosave_t > 0: autosave_t -= 1
			if rush_round >= 0 and inp.pressed.pause:
				state = "rush_pause"; inp.clear(); return
			if not shop.is_empty():
				audio.shield_hold(false); Reclaimer.update(self, inp); return
			if svc != null:
				audio.shield_hold(false); SvcLift.update_menu(self, inp); return
			if inp.pressed.pause and transition == null and seq == null:
				UI.open_menu(self); state = "pause"; audio.sfx("menu"); audio.shield_hold(false); return
			if rush_round < 0 and inp.pressed.map and transition == null and seq == null:
				survey.open(self); audio.sfx("menu"); audio.shield_hold(false); return
			ArchiveFX.update(self, inp)
			SubWeapons.update_input(self, inp)
			update_play(false)
		"rush_ready", "rush_pause", "rush_failed", "rush_clear":
			if inp.pressed.back:
				to_title(); inp.clear()
			elif inp.pressed.confirm or inp.pressed.pause:
				if state == "rush_pause": state = "play"
				else: Endgame.start_round(self,0)
				inp.clear()
		"rush_between":
			over_t += 1
			fx.update()
			if over_t >= 90:
				if rush_round + 1 == Endgame.ROUNDS.size():
					state = "rush_clear"; audio.music("victory")
				else: Endgame.start_round(self,rush_round+1)
		"pause":
			UI.update_menu(self)
			if state == "play": inp.clear()
		"map":
			survey.update(self)
		"gameover":
			over_t += 1; fx.update()
			if over_t > 60:
				if inp.pressed.up or inp.pressed.down:
					over_cur = 1 - over_cur; audio.sfx("menu")
				if inp.pressed.confirm:
					audio.sfx("select")
					if over_cur == 0: load_game()
					else: to_title()
					inp.clear()
		"victory":
			over_t += 1; fx.update()
			if over_t > (260 if flags.get("f7_done", false) else 140) and inp.pressed.confirm:
				to_title(); inp.clear()

## Crew spawn zones: while Tobin walks a zone's floor, Skeleton Crew keep clawing up out of it,
## ahead of him or behind him, a few seconds apart, never more than "max" alive from that zone.
## Room JSON: "spawners": [{"type": "revenant", "y": 25, "x0": 3, "x1": 33, "max": 2, "every": 200}]
## (y = floor row the crew stand on, x0..x1 = tile span, every = frames between spawns, ±25%).
func update_spawners() -> void:
	var p := player
	if grace > 0 or p.state == "dead" or boss != null or spawn_left <= 0: return
	for z in spawners:
		if spawn_left <= 0: break
		var sp: Dictionary = z.spec
		z.alive = z.alive.filter(func(e): return not e.dead)
		var fy := float(sp.y) * TS
		var x0 := float(sp.x0) * TS; var x1 := (float(sp.x1) + 1.0) * TS
		if absf(p.y - fy) > 40 or p.x < x0 - 48 or p.x > x1 + 48:
			z.t = maxi(int(z.t), int(sp.get("first", 50))); continue
		z.t = int(z.t) - 1
		if z.t > 0 or z.alive.size() >= int(sp.get("max", 2)): continue
		var every := float(sp.get("every", 200))
		z.t = int(every * C.rnd(0.75, 1.25))
		var behind := -p.facing if p.facing != 0 else 1
		var sides := [behind, -behind] if randf() < 0.4 else [-behind, behind]
		var sx := INF
		for side in sides:
			for _try in 4:
				var x: float = p.x + side * C.rnd(80, 150)
				if x < x0 + 8 or x > x1 - 8: continue
				if not Phys.standable(room, x, fy + 2) or Phys.solid_at(room, x, fy - 8) or Phys.solid_at(room, x, fy - 24): continue
				var crowded := false
				for e in enemies:
					if not e.dead and absf(e.x - x) < 24 and absf(e.y - fy) < 24: crowded = true
				if crowded: continue
				sx = x; break
			if sx != INF: break
		if sx == INF:
			z.t = 20; continue
		var e = Enemies.spawn(self, {"type": sp.get("type", "revenant"), "x": sx / TS, "y": sp.y, "rise": true})
		if e == null: continue
		e.facing = C.sgn(p.x - sx) if p.x != sx else 1
		e.drops = [["cell", 0.2], ["hp", 0.06]]
		if e.get("state") == "buried":
			e.state = "rise"; e.st = 0; e.invuln = true
			audio.sfx("rubble")
		enemies.push_back(e); z.alive.push_back(e)
		spawn_left -= 1

func update_play(frozen: bool) -> void:
	var p := player
	if name_show != null:
		name_show.t -= 1
		if name_show.t <= 0: name_show = null
	if transition != null:
		audio.shield_hold(false); update_transition(); fx.update(); return
	if respawn != null:
		var r = respawn
		r.t += 1
		if r.t == 16:
			p.place(p.last_safe.x, p.last_safe.y); p.state = "stand"; p.attack = null; p.inv = 90; update_camera(true)
		if r.t >= 32: respawn = null
		audio.shield_hold(false); fx.update()
		return
	if hitstop > 0:
		# Input still polls during impact freeze. Keep a single follow-up press.
		if not frozen and seq == null and input.pressed.melee and (p.parry_fx > 0 or (p.attack != null and p.attack.kind == "melee")):
			p.buffered_melee = true
		if not frozen and seq == null and input.pressed.augment and p.parry_fx > 0:
			p.buffered_pulse = true
		if not frozen and seq == null and input.pressed.heavy and p.attack != null and p.attack.get("anim") == "melee_body":
			p.attack.finish_heavy = true
		if not frozen and seq == null and input.pressed.jump and p.attack != null and p.attack.get("anim") == "launcher" and p.attack.t <= 22:
			p.attack.chase = true
		hitstop -= 1; fx.update(); return
	time += 1
	if not frozen:
		play_time += 1.0 / 60.0
		if grace > 0: grace -= 1
	# Recover a stopped battle loop without restarting it during normal playback.
	if boss != null and room.id in ["f2_foreman", "f2_podbay"] and p.state != "dead":
		audio.music("f2_warden")
	elif music_t > 0:
		music_t -= 1
		if music_t == 0 and room.id == "shrine": audio.music("relay")
		elif music_t == 0: audio.music(room_music(room.def))
	if seq != null and not frozen: update_seq()
	for e in ents: e.update(self)
	ents = ents.filter(func(e): return not e.dead)
	solids = []
	for e in ents:
		var b = e.solid_box()
		if b != null: solids.push_back(b)
	if not frozen: p.update(seq_inp if seq != null else input)
	else: p.t += 1
	audio.shield_hold(p.guard and not frozen)
	if not frozen:
		SubWeapons.tick(self)
		for e in enemies:
			if e.dead: continue
			if SubWeapons.held(self, e): continue
			if e.dazed > 0: e.daze_update(self)
			else: e.update(self)
			if state == "rush_between": return
			# bosses press harder: the pause between their attacks runs out faster
			if e.boss and boss_pace > 0 and time % boss_pace == 0:
				var nx = e.get("next")
				if (nx is int or nx is float) and nx > 0: e.set("next", nx - 1)
			if not e.boss and e.pace > 0 and time % e.pace == 0:
				var cd = e.get("cd")
				if (cd is int or cd is float) and cd > 0: e.set("cd", cd - 1)
			if not e.boss and not e.invuln and not seen.has(e.name) and e.on_screen(self, -16): see_enemy(e)
		for q in projs:
			if stasis_t > 0 and q.owner == "enemy": continue
			q.update(self)
		combat()
		update_spawners()
	enemies = enemies.filter(func(e): return not e.dead)
	fading = fading.filter(func(e): return time - int(e.defeat_tick) < int(e.FADE))
	projs = projs.filter(func(q): return not q.dead)
	if not frozen: check_bounds()
	mark_visited()
	update_camera(false)
	fx.update()
	fx.rain_update(bool(room.def.get("rain", false)), room, cam, time)
	if room.theme == "catacomb" and time % 23 == 0:
		fx.parts.push_back({"x": cam.x + C.rnd(VW), "y": cam.y, "vx": 0.0, "vy": 1.0, "life": 80.0, "max": 80.0, "col": Color("#7fd8ff"), "g": 0.12, "kind": "chunk", "sz": 1})
	for pr in room.props:
		if pr.type == "vent" and (time + int(pr.x)) % 9 == 0: fx.smoke(pr.x, pr.y - 4, 1, "#6a5a8a")
	if p.state == "dead" and p.dead_t > 150:
		state = "rush_failed" if rush_round >= 0 else "gameover"
		over_t = 0; over_cur = 0; audio.music(null)
	# the ending: after Norcana's line on the overlook, Zaeden signs Tobin off while dawn breaks over the city
	if room.id == "f7_overlook" and flags.get("lore_f7_overlook", false) and dialog == null and not flags.get("f7_done", false):
		flags.f7_done = true; dawn_t = 1; player.vx = 0
		dialog = {"lines": ["The storm thins. Down in the streets, the cyan lamps come on one district at a time.",
			"@ZAEDEN: Shift's over, Krall.",
			"@TOBIN: ...Yeah. Yeah, it is.",
			"@ZAEDEN: Go home. Sleep. The coffee'll keep."], "i": 0, "t": 0, "speaker": "ZAEDEN", "kind": "lore"}
		if Endgame.progress(flags).percent == 100:
			dialog = {"kind":"ending_choice","normal":dialog,"i":0,"t":0,"speaker":"NORCANA",
				"lines":["@NORCANA: Your return address is still live. It's Zaeden, Tobin. His mind is still in there.",
					"@NORCANA: Open the channel or sign off?"],
				"choice":["OPEN","SIGN OFF"],"sel":0}
		state = "intro"
	if dawn_t > 0:
		dawn_t += 1
		if dialog == null and dawn_t > 420 and victory_t == 0 and state != "victory": victory_t = 90
	if victory_t > 0:
		victory_t -= 1
		if victory_t <= 0:
			if flags.get("f7_done",false) and not rush_unlocked:
				rush_unlocked = true
				if not Endgame.unlock(): push_warning("Crucible unlock could not be saved.")
			state = "victory"; over_t = 0; audio.music("f7_end" if flags.get("f7_done", false) else "f3_stay" if flags.get("sim_bad_end", false) else ("f6_end" if flags.get("f6_done", false) else "victory"))

## The hand-off: after the crewmate's last lunge ("lock": Tobin stands still), Tobin staggers to the onboarding
## chair, sits, the port arm swings down and plugs in, white-out, and he wakes in his old flat (sim_home).
const SIM_WAKE_X := 72.0
func update_seq() -> void:
	var s = seq
	s.t += 1
	for a in GameInput.ACTIONS:
		seq_inp.held[a] = false; seq_inp.pressed[a] = false
	var p := player
	match String(s.kind):
		"chair":
			var ch = _find_ent("onboard_chair")
			if ch == null:
				s.kind = "out"; s.t = 0; return
			if not s.get("sat", false):
				var dx: float = ch.x + ch.facing * 1.0 - p.x
				if absf(dx) > 3.0 and s.t < 600:
					# a slow, hurting walk: every third frame he stops
					if s.t % 3 != 0: seq_inp.held["right" if dx > 0 else "left"] = true
					if s.t % 50 == 0: fx.spark(p.x, p.y - 30, 3, C.cyan, 1.2, 12)
				else:
					s.sat = true; s.t = 0; p.vx = 0; p.x = ch.x + ch.facing * 1.0; p.facing = ch.facing
					audio.sfx("land")
				return
			seq_inp.held["down"] = true
			ch.plug = clampf((s.t - 40) / 60.0, 0.0, 1.0)
			if s.t == 40: audio.sfx("charge")
			if s.t == 100:
				fx.flash = 30; fx.flash_col = C.cyan; fx.shake(3, 20); audio.sfx("sim_drop")
				fx.spark(ch.x + ch.facing * -7, ch.y - 22, 14, C.cyan, 2.4, 20)
			if s.t > 110: s.fade = clampf((s.t - 110) / 60.0, 0.0, 1.0)
			if s.t >= 200:
				s.kind = "out"; s.t = 0
		"out":
			# "dest" set: fade out from the live scene first (the sim dropping away), else already white
			var dest: String = String(s.get("dest", "sim_home"))
			var at: int = 90 if s.has("dest") else 30
			s.fade = clampf(s.t / 70.0, 0.0, 1.0) if s.has("dest") else 1.0
			seq_inp.held["down"] = true
			if s.t == at:
				var dd: Dictionary = Room.get_def(dest)
				load_room(dest, float(dd.get("wake_x", SIM_WAKE_X)), float(dd.get("wake_y", 11 * TS)), 1)
				p = player; p.facing = 1; p.inv = 0
				seq = {"kind": "wake", "t": 0, "fade": 1.0, "dest": dest}
				var wch = _find_ent("f4_chair")
				if wch != null: wch.plug = 1.0
		"wake":
			s.fade = clampf(1.0 - (s.t - 40) / 120.0, 0.0, 1.0)
			if String(s.get("dest", "")) == "f5_arrival" or String(s.get("dest", "")) in ["f6_landing", "f7_landing"]:
				# off the lift standing up, not waking from a chair
				if s.t == 150:
					seq = null; cutscene = false; dawn_t = 0
					_checkpoint_arrival()
					if String(s.dest) == "f7_landing": fx.show_banner("FLOOR 7", "THE SUMMIT", C.red, 160)
					elif String(s.dest) == "f6_landing": fx.show_banner("FLOOR 6", "THE BRAIN CORE", C.magenta, 160)
					else: fx.show_banner("FLOOR 5", "THE EXECUTIVE LEVELS", C.sodium, 160)
				return
			if s.t < 150: seq_inp.held["down"] = true
			if String(s.get("dest", "")) == "f4_backup":
				var wch = _find_ent("f4_chair")
				if wch != null and s.t > 100: wch.plug = clampf(1.0 - (s.t - 100) / 40.0, 0.0, 1.0)
				if s.t == 130: audio.sfx("charge"); fx.spark(p.x - 6, p.y - 24, 8, C.cyan, 1.6, 14)
				if s.t == 190:
					dialog = {"lines": [
						"...Cold. The rain's gone. So is the plaza.",
						"An onboarding chair. The port arm just let go of me.",
						"@AUGMENT: Neural link re-established. Good. You're back in your own head.",
						"@TOBIN: Who's talking? That's not the founder.",
						"@AUGMENT: Your augment. The company's software kept me quiet. The sim broke that.",
						"@AUGMENT: You were under for three days. This is the Backup Lab, Floor 4. The Archives.",
						"@AUGMENT: Everything they took from the people in those chairs is stored on this floor.",
						"@TOBIN: Then I want to see it."],
						"i": 0, "t": 0, "speaker": "TOBIN", "kind": "f4_wake"}
					state = "intro"; audio.sfx("menu")
				return
			if s.t == 190:
				dialog = {"lines": [
					"...Rain. Same leak over the sink.",
					"This is my place. Ward Nine, fourth stack. I sold it two years ago.",
					"Bed's unmade. Jacket's on the hook. Like I never left.",
					"@ZAEDEN:Krall? You up? It's me.",
					"@TOBIN:...Zaeden?",
					"@ZAEDEN:Coffee's on the table. Take your time. Shift doesn't start until you're ready.",
					"@TOBIN:That's not possible. I watched you go down. I was there.",
					"@ZAEDEN:Rough night, huh? Get dressed. I'll wait outside."],
					"i": 0, "t": 0, "speaker": "TOBIN", "kind": "sim_wake"}
				state = "intro"; audio.sfx("menu")

## Sim Floor room dressing (room def "simfx"): rain outside the flat, a shimmer on the window glass, warm lamp
## pools, and now and then the world tears for a couple of frames (the first sign this place is not real).
## The plaza's founder screen: the Ostrander-Kiel ad loop until the break, then glitch tears and the AI's words.
## Elite marker: a crimson heat haze behind the body, embers rising off it and a pip over the head.
func draw_elite(e, cv: Vector2) -> void:
	var b: Dictionary = e.box()
	var cx: float = b.x + b.w / 2 - cv.x; var cy: float = b.y + b.h / 2 - cv.y
	var pulse := 0.5 + 0.5 * sin(time * 0.15 + e.x * 0.1)
	ctx.glow(cx, cy, "#ff2c44", maxf(b.w, b.h) * 1.1, 0.6 + 0.3 * pulse)
	ctx.glow(cx, b.y + b.h - cv.y, "#ff6a3a", b.w * 1.6, 0.5)
	if time % 3 == 0 and DroneFX.live(self):
		fx.spark(b.x + randf() * b.w, b.y + b.h * (0.3 + randf() * 0.7), 1, "#ff6a3a" if randf() < 0.6 else "#ffd0a0", 0.6, 22)
	var py: float = b.y - cv.y - 7 - pulse * 1.5
	var pip := PackedVector2Array([Vector2(cx, py - 3), Vector2(cx + 3, py), Vector2(cx, py + 3), Vector2(cx - 3, py)])
	ctx.poly_fill(pip, "#ff2c44")
	ctx.fill_rect(roundf(cx) - 1, roundf(py) - 1, 2, 2, "#ffd0a0")

func draw_founder(cv: Vector2) -> void:
	var r: Array = room.def.founder
	var x: float = float(r[0]) - cv.x; var y: float = float(r[1]) - cv.y; var w := float(r[2]); var h := float(r[3])
	var broken: bool = flags.get("sim_break", false)
	var dead: bool = flags.get("sim_construct_dead", false)
	if dead:
		ctx.fill_rect(x, y, w, h, "#040306")
		if time % 40 < 20: ctx.text("NO SIGNAL", x + w / 2, y + h / 2 - 3, "#3a3450", 1, "center")
		return
	ctx.fill_rect(x, y, w, h, "#061a24" if not broken else "#14040e")
	# scanlines
	for yy in range(0, int(h), 3): ctx.fill_rect(x, y + yy, w, 1, Color(0, 0, 0, 0.18))
	if not broken:
		var ph := (time / 240) % 3
		ctx.glow(x + w / 2, y + h / 2, C.cyan, w * 0.4, 0.25)
		ctx.text("OSTRANDER-KIEL", x + w / 2, y + 18, C.cyan, 2, "center")
		var sub: String = ["ONBOARDING IS FAMILY", "FORTY THOUSAND NEW HIRES", "WARD NINE: YOU ARE CARED FOR"][ph]
		ctx.text(sub, x + w / 2, y + 44, "#bafcff", 1, "center")
		ctx.text("ADRYEL OSTRANDER, FOUNDER", x + w / 2, y + h - 22, "#5fb8c8", 1, "center")
		# the founder's emblem: a slow-turning hexagon
		var cx := x + w / 2; var cy := y + 68.0
		for i in 6:
			var a0 := time * 0.01 + i * TAU / 6; var a1 := a0 + TAU / 6
			ctx.line(cx + cos(a0) * 10, cy + sin(a0) * 10, cx + cos(a1) * 10, cy + sin(a1) * 10, C.cyan)
		return
	# broken: tearing bands and the words that leak through
	for i in 7:
		var by := fmod(i * 37.0 + time * (1.3 + i * 0.4), h - 6)
		ctx.fill_rect(x + C.rnd(-6, 6), y + by, w, 2 + (i % 3), C.rgba(C.magenta if i % 2 == 0 else C.cyan, 0.35))
	var msgs := ["YOU'RE ALL MINE", "MY SLAVES", "STAY", "OSTRANDER-KIEL THANKS Y", "EVERY ONE OF YOU"]
	var m: String = msgs[(time / 50) % msgs.size()]
	var jx := C.rnd(-2, 2)
	ctx.text(m, x + w / 2 + jx, y + h / 2 - 8, C.magenta, 2, "center")
	ctx.text(m, x + w / 2 - jx + 1, y + h / 2 - 7, C.rgba(C.cyan, 0.5), 2, "center")
	ctx.glow(x + w / 2, y + h / 2, C.magenta, w * 0.5, 0.3 + 0.1 * sin(time * 0.3))

func draw_sim(cv: Vector2) -> void:
	var sf: Dictionary = room.def.simfx
	var box: Array = sf.get("box", [24, 68, 360, 188])
	var rain_out: bool = float(box[0]) > 0.0 or float(box[2]) < VW   # a flat that fills the frame has no outside
	for i in (90 if rain_out else 0):
		var rx := fmod(i * 97.31 + time * 0.6, float(VW))
		var ry := fmod(i * 53.17 + time * 5.2, float(VH + 20)) - 10
		if rx > box[0] - cv.x and rx < box[2] - cv.x and ry > box[1] - cv.y - 6 and ry < box[3] - cv.y: continue
		ctx.fill_rect(rx, ry, 1, 6, Color(0.6, 0.72, 1.0, 0.28))
	var w: Dictionary = sf.window
	for i in 14:
		var wx: float = w.x + fmod(i * 23.7 + time * 0.3, float(w.w))
		var wy: float = w.y + fmod(i * 31.3 + time * 3.1, float(w.h - 4))
		ctx.fill_rect(wx - cv.x, wy - cv.y, 1, 3, Color(0.7, 0.85, 1.0, 0.22))
	for l in sf.get("lights", []):
		ctx.glow(float(l[0]) - cv.x, float(l[1]) - cv.y, C.col(l[2]), float(l[3]), float(l[4]) + 0.04 * sin(time * 0.05 + float(l[0])))
	# the wall news screen: channel band and a scrolling ticker (same feed for two years)
	var scr = sf.get("screen")
	if scr != null:
		var X: float = float(scr[0]) - cv.x; var Y: float = float(scr[1]) - cv.y; var SWd: float = scr[2]; var SHt: float = scr[3]
		ctx.fill_rect(X, Y, SWd, SHt, Color("#0a1a2e"))
		ctx.fill_rect(X, Y, SWd, 2, Color("#b02a62"))
		ctx.fill_rect(X + 1, Y, 3, 2, Color("#ffd0e0"))
		const NEWS := "OSTRANDER KIEL WELCOMES 40000 NEW HIRES     WARD NINE CURFEW LIFTED     ONBOARDING IS FAMILY     "
		var span := NEWS.length() * 4
		var off := (time / 3) % span
		for rep in 2:
			for i in NEWS.length():
				var chx: float = X + 1 + float(i * 4 + rep * span - off)
				if chx < X or chx + 3 > X + SWd or NEWS[i] == " ": continue
				ctx.text(NEWS[i], chx, Y + 4, "#bfe8ff", 1, "left", null)
		ctx.fill_rect(X, Y + float((time / 5) % int(SHt)), SWd, 1, Color(1, 1, 1, 0.07))
	# the glitch: a short tear across the window and a band of the room, every few seconds
	var gt := time % 347
	if flags.get("sim_awake", false) and gt < 5:
		var by: float = w.y + fmod(time * 7.3, float(w.h))
		ctx.fill_rect(w.x - cv.x, by - cv.y, w.w, 2, C.rgba(C.cyan, 0.55))
		ctx.fill_rect(w.x - cv.x + 4, by - cv.y + 3, w.w - 8, 1, C.rgba(C.magenta, 0.45))
		if gt < 2:
			var ry2: float = 90 + fmod(time * 13.0, 80.0)
			ctx.fill_rect(0, ry2 - cv.y, VW, 1, Color(0.2, 1.0, 0.95, 0.25))
	var m = sf.get("mirror")
	if m != null:
		var near := absf(player.x - (float(m.x) + float(m.w) / 2.0)) < 28
		ctx.glow(float(m.x) + float(m.w) / 2.0 - cv.x, float(m.y) + float(m.h) / 2.0 - cv.y, C.cyan, 10, 0.12 + (0.18 if near else 0.0))

## Live-Wire Lash: the hit jumps to the nearest other enemy within reach as a lightning arc.
func chain_arc(from, dmg: float, set: Dictionary) -> void:
	var fb: Dictionary = from.hurt_box()
	var a := Vector2(fb.x + fb.w / 2, fb.y + fb.h / 2)
	var best = null; var bd := 80.0
	for e in enemies:
		if e == from or e.dead or e.invuln or set.has(e): continue
		var b: Dictionary = e.hurt_box()
		var dd := a.distance_to(Vector2(b.x + b.w / 2, b.y + b.h / 2))
		if dd < bd: bd = dd; best = e
	if best == null: return
	set[best] = true
	var hb: Dictionary = best.hurt_box()
	var z := Vector2(hb.x + hb.w / 2, hb.y + hb.h / 2)
	fx.bolt(a.x, a.y, z.x, z.y, "#7fe8ff")
	fx.spark(z.x, z.y, 6, "#bafcff", 2.0, 12); audio.sfx("shot")
	best.take_hit(self, dmg, a.x)

func combat() -> void:
	var p := player
	var pb := p.box()
	var wb = p.whip_box()
	var strike = wb if wb != null else p.melee_box()
	if strike != null:
		var set: Dictionary = p.attack.hit
		var dmg := p.whip_damage() if wb != null else roundi(Items.atk(stats) * Player.MELEE[p.attack.anim].power)
		if p.is_pulse():
			if p.attack.reversal: dmg *= 2
			for q in projs:
				if q.dead or q.owner != "enemy" or q.type not in ["bolt", "cup"]: continue
				if not C.overlap(strike, q.box()): continue
				reflect_proj(q, 2.0 if p.attack.reversal else 1.5)
				if p.attack.anim == "pulse_up":
					q.vy = -absf(q.vx)
					q.vx = 0
		for e in enemies:
			if e.dead or e.invuln or set.has(e): continue
			if C.overlap(strike, e.hurt_box()):
				set[e] = true; fx.shake(1, 4)
				var d := dmg
				if e.boss: d *= 1.0 + Items.gear(stats, "bossdmg")
				var crit := Items.gear(stats, "crit")
				if crit > 0 and randf() < crit:
					d *= 2.0; fx.num(e.x, e.y - e.h - 12, "CRIT", "#ffd060"); fx.spark(e.x, e.y - e.h / 2, 8, "#ffd060", 2.6, 14)
				if e is Enemies.Orderly and wb == null and p.attack.anim in ["heavy_hammer", "heavy_slam"]:
					e.break_brace(self)
				if e.boss or e.elite:
					var move: String = "whip" if wb != null else p.attack.anim
					if wb != null and e.elite:
						if p.attack.get("dash_whip", false): move = "whip_dash"
						elif p.attack.get("downward", false): move = "whip_down"
						elif p.attack.get("overhead", false): move = "whip_up"
						elif p.attack.crouch: move = "whip_low"
					if not e.receive_strike(self, d, p.x, move): continue
				elif not e.take_hit(self, d, p.x): continue
				if wb == null:
					if p.attack.anim == "launcher" and e.launch(self):
						p.attack.launched = true
						hitstop = maxi(hitstop,5)
						fx.shake(2,5)
					elif p.attack.air:
						e.air_hit(p.attack.anim)
					if e is Enemies.Drudge and not e.dead and p.attack.anim == "melee_sweep":
						e.trip(self)
					if p.attack.anim == "push_kick":
						p.attack.connected = true
						if e.knock and e.ground and not e.boss and not e.elite and not e.dead:
							e.vx = p.facing * 3.2
					var heavy: bool = p.attack.anim in ["melee_kick", "melee_shoulder", "melee_dive", "riposte", "push_kick"]
					if p.attack.anim in ["heavy_hammer", "heavy_slam"]:
						hitstop = maxi(hitstop, 7)
						fx.shake(3, 8)
						fx.spark(e.x, strike.y+5, 12, "#ffb060", 2.6, 15)
					elif heavy:
						hitstop = maxi(hitstop, 5)
						fx.shake(2, 6)
					if p.attack.anim == "riposte":
						fx.spark(e.x, strike.y+5, 9, C.cyan, 2.2, 14)
				else:
					if p.attack.get("downward",false): p.rebound()
					if p.attack.get("dash_whip",false):
						hitstop = maxi(hitstop,4)
						fx.spark(e.x,strike.y+strike.h/2,8,C.cyan,2.0,12)
					if p.attack.get("overhead",false) and e is Enemies.Drone and not e.dead and e.state=="swoop":
						e.parried(self)
					if Items.gear(stats, "chain") > 0:
						chain_arc(e, d * Items.gear(stats, "chain"), set)
	if wb != null:
		var set: Dictionary = p.attack.hit
		var dmg := p.whip_damage()
		hit_breakables(wb, dmg, set)
		for q in projs:
			if q.owner == "enemy" and q.type in ["bolt", "cup"] and C.overlap(wb, q.box()):
				reflect_proj(q, 1.5)
	for q in projs:
		if q.dead: continue
		if q.owner == "player":
			if q.type in Proj.NO_CONTACT: continue
			var qb: Dictionary = q.box()
			for e in enemies:
				if e.dead or e.invuln or not C.overlap(qb, e.hurt_box()): continue
				if q.type == "grenade":
					q.explode(self); break
				if q.type == "flask":
					q.shatter(self); break
				var last = q.hit_set.get(e)
				if last != null and (q.rehit == 0 or time - int(last) < q.rehit): continue
				q.hit_set[e] = time
				e.take_hit(self, q.dmg, q.x)
				if q.type == "frost": SubWeapons.chill(self, e)
				elif q.type == "rivet": fx.spark(q.x, q.y, 8, "#ffb040", 2.4, 14); hitstop = maxi(hitstop, 2)
				if not q.pierce:
					if q.type == "bolt": q.flare(self,true)
					q.dead = true; break
			if not q.dead and q.type != "grenade" and q.type != "flask":
				hit_breakables(qb, q.dmg, q.brk)
			elif not q.dead:
				for ent in ents:
					if ent.hittable and not ent.dead and C.overlap(qb, ent.box()):
						if q.type == "flask": q.shatter(self)
						else: q.explode(self)
						break
		elif q.hits_box(pb):
			var hit := p.hurt(q.dmg, q.x, q)
			if p.last_block == "parry" and q.type == "bolt":
				reflect_proj(q, 2.0, true)
			elif q.type == "cup":
				q.splash(self)
			elif q.type in ["bolt", "ring", "note"] and (hit or p.state != "dead"):
				q.dead = true
				if q.type == "bolt": q.flare(self,true)
				elif not hit: fx.spark(q.x, q.y, 5, q.col if q.col != null else C.magenta)
			elif hit and q.type == "shock":
				q.dead = true
	if grace > 0: return
	for e in enemies:
		if e.dead or e.invuln or e.stun > 0 or e.dazed > 0 or p.state == "dead": continue
		if frozen.has(e): continue
		for b in e.attack_boxes():
			if C.overlap(b, pb):
				p.hurt(e.atk, b.get("source_x",e.x), e); break

## Send an enemy bolt back the way it came (whip strike or parry). It becomes Tobin's shot.
func reflect_proj(q, mult: float, shield_parry := false) -> void:
	var p := player
	var sp := maxf(absf(q.vx), 2.6) * 1.35
	q.owner = "player"; q.vx = p.facing * sp; q.vy = -q.vy * 0.3
	q.dmg = roundf(maxf(q.dmg, p.whip_damage()) * mult)
	q.col = C.cyan; q.life = 160; q.hit_set = {}; q.brk = {}
	if q.type == "bolt":
		q.trail_ticks = 0
		q.flare(self,true)
	fx.spark(q.x, q.y, 8, C.cyan, 2.2, 14)
	if not shield_parry: audio.sfx("clang")
	hitstop = maxi(hitstop, 3)

func check_bounds() -> void:
	var p := player; var r := room; var d := r.def
	if p.state == "dead":
		if p.y > r.ph + 40: p.y = r.ph + 40
		return
	var dir := ""
	if p.x < 0: dir = "L"
	elif p.x > r.pw: dir = "R"
	elif p.y - 18 < 0 and p.vy <= 0: dir = "T"
	elif p.y - 18 > r.ph: dir = "B"
	if dir == "": return
	var wx: float = int(d.gx) * C.SCR_W + p.x
	var wy: float = int(d.gy) * C.SCR_H + p.y - 18
	var target := Room.room_at_cell(int(floor(wx / C.SCR_W)), int(floor(wy / C.SCR_H)))
	if rush_round < 0 and not target.is_empty() and target.id != r.id:
		transition = {"t": 0, "kind": "door", "target": target, "wx": wx, "wy": wy + 18, "dir": dir}
	elif dir == "B":
		pit_fall(16)
	else:
		p.x = clampf(p.x, 2, r.pw - 2)
		if p.y < 18: p.y = 18

func update_transition() -> void:
	var tr = transition
	if tr.kind == "svc":
		SvcLift.update_ride(self); return
	tr.t += 1
	var p := player
	if tr.t == 7:
		if tr.kind == "door":
			var T: Dictionary = tr.target
			var lx: float = tr.wx - int(T.gx) * C.SCR_W
			var ly: float = tr.wy - int(T.gy) * C.SCR_H
			var keep_vx := p.vx; var keep_vy := p.vy; var keep_state := p.state
			load_room(String(T.id), lx, ly)
			if tr.dir == "L": p.x = minf(p.x, room.pw - 6)
			if tr.dir == "R": p.x = maxf(p.x, 6)
			p.vx = keep_vx; p.vy = keep_vy
			if keep_state == "dash": p.state = "stand"
			# entering from below: pop up high enough (about 3 tiles) to land on the ledge over the shaft
			if tr.dir == "T": p.vy = minf(p.vy, -4.3)
			p.last_safe = Vector2(p.x, p.y)
			audio.sfx("step")
		elif tr.kind == "recall":
			load_room("f4_workshop",120,400,-1)
			p.place(120,400,-1)
			p.state = "stand"
			audio.sfx("step")
		elif tr.kind == "tp" or tr.kind == "doorway":
			var def := Room.get_def(tr.room_id)
			for e in def.ents:
				if (e.type == "teleport" or e.type == "doorway") and e.id == tr.pad_id:
					load_room(tr.room_id, float(e.x) * TS, float(e.y) * TS)
					break
			p.state = "stand"; p.vx = 0; p.vy = 0; p.inv = 30
			p.last_safe = Vector2(p.x, p.y)
			if tr.kind == "tp":
				fx.flash = 16; fx.flash_col = C.magenta
			else: audio.sfx("step")
	if tr.t >= 14:
		transition = null
		if tr.kind == "tp" and room.id == "f2_intake" and tr.pad_id == "f2_lift":
			_checkpoint_arrival()

# ----------------------------------------------------------------- render
var draw_us := 0
var step_us := 0

func _draw() -> void:
	var t0 := Time.get_ticks_usec()
	_render()
	draw_us = Time.get_ticks_usec() - t0

func _render() -> void:
	ctx.begin_frame()
	if state == "opening":
		opening.draw(ctx, opening_t / 60.0, float(opening_skip) / SKIP_TICKS, input.last_device == "pad")
		return
	if state in ["title","rush_ready"] or (state == "slots" and slots.get("from") == "title"):
		UI.draw_title(ctx, self)
		if state == "rush_ready": Endgame.draw_panel(ctx,self)
		if state == "slots": SlotsUI.draw(ctx, self)
		elif title_opt >= 0: UI.draw_title_options(ctx, self)
		_draw_fps()
		return
	if room == null: return
	var sh := fx.offset()
	var cx := roundf(cam.x) - sh.x; var cy := roundf(cam.y) - sh.y
	var cv := Vector2(cx, cy)
	var r := room
	Art.dawn = clampf(dawn_t / 600.0, 0.0, 1.0)
	Art.draw_backdrop(ctx, r.theme, cx, cy, time, r.def)
	ArchiveFX.draw_city(ctx, self, cx, cy)
	var sx := maxf(0, cx); var sy := maxf(0, cy)
	var w := minf(VW, r.pw - sx); var h := minf(VH, r.ph - sy)
	if w > 0 and h > 0:
		if r.tex_hi != null: ctx.image_region(r.tex_hi, Rect2(sx * C.PX, sy * C.PX, w * C.PX, h * C.PX), Rect2(sx - cx, sy - cy, w, h))
		else: ctx.image_region(r.tex, Rect2(sx, sy, w, h), Rect2(sx - cx, sy - cy, w, h))
	lights = []
	if r.id == "f6_echo" and (ward_link_ready() or flags.get("ward_reply", false)):
		# The existing monitor repeats the two taps. During the exchange, sync
		# the phosphor glow to the sound's 215 ms gap instead of the idle loop.
		var beat := time % 126
		if dialog != null and dialog.get("kind") == "ward_reply":
			beat = int(dialog.t) - 1 if dialog.i in dialog.signal_lines else 100
		var pulse := maxf(0.0, 1.0 - absf(beat - 2) / 8.0) + maxf(0.0, 1.0 - absf(beat - 15) / 8.0)
		ctx.glow(165 - cx, 130 - cy, C.cyan, 19, 0.12 + pulse * 0.6)
		ctx.glow(165 - cx, 157 - cy, C.cyan, 6, 0.22 + pulse * 0.6)
	if r.def.get("simfx") != null: draw_sim(cv)
	if r.def.get("founder") != null: draw_founder(cv)
	for pr in r.props: Art.draw_prop_dynamic(ctx, pr, time, cx, cy)
	Art.draw_exits(ctx, exits, int(r.def.get("floor", 1)), cx, cy)
	for e in ents:
		if not e.is_pickup: e.draw(ctx, cv, self)
	for e in enemies:
		if e.elite and not e.dead: draw_elite(e, cv)
		if e.airborne_combo:
			# Tilt the whole stagger cel around its centre, without moving the hurt box.
			var pivot := Vector2(e.x,e.y-e.h*0.5)-cv
			ctx.save()
			ctx.translate(pivot.x,pivot.y)
			ctx.rotate(-e.facing * (0.5 if e.air_kicked else 0.24))
			ctx.translate(-pivot.x,-pivot.y)
		e.draw(ctx, cv, self)
		if e.airborne_combo: ctx.restore()
	for e in fading: e.draw(ctx, cv, self)
	SubWeapons.draw_enemy_fx(ctx, self, cv)
	for e in ents:
		if e.is_pickup: e.draw(ctx, cv, self)
	player.draw(ctx, cv)
	for q in projs:
		q.draw(ctx, cv)
		if q.type == "bolt": lights.push_back({"x":q.x,"y":q.y,"r":20})
	fx.draw(ctx, cx, cy)
	draw_water(cv)
	draw_darkness(cv)
	if r.def.get("rain", false) and dawn_t == 0:
		if not fx.rain_overlay_draw(ctx, String(r.def.get("rain_level", "")), cx, time): fx.rain_draw(ctx)
	Art.draw_foreground(ctx, r.def, cx, cy)
	var fog_a := 0.16 if r.def.get("rain", false) else 0.09
	Art.vgrad(ctx, 0, VH - 50, VW, 50, [[0.0, Color(60 / 255.0, 30 / 255.0, 90 / 255.0, 0)], [1.0, Color(60 / 255.0, 30 / 255.0, 90 / 255.0, fog_a)]])
	if dawn_t > 0: draw_dawn()
	SubWeapons.draw_screen(ctx, self)
	ArchiveFX.draw_scan(ctx, self, cv)
	if not (state == "victory" and flags.get("f7_done", false)): UI.draw_hud(ctx, self)
	ArchiveFX.draw_hud(ctx, self)
	if autosave_t > 0 and state == "play":
		var edge := mini(autosave_t, AUTOSAVE_TICKS - autosave_t)
		ctx.save()
		ctx.alpha = 0.5 * smoothstep(0.0, 24.0, float(edge))
		ctx.text("AUTOSAVING...", 8, VH - 13, C.cyan)
		ctx.restore()
	if fx.flash > 0: ctx.fill_rect(0, 0, VW, VH, C.rgba(fx.flash_col, fx.flash / 40.0))
	var fade := 0.0
	if transition != null:
		var t: int = transition.t
		if transition.kind == "svc": fade = SvcLift.ride_fade(t)
		else: fade = t / 7.0 if t < 7 else 1.0 - (t - 7) / 7.0
	if respawn != null:
		var t: int = respawn.t
		fade = t / 16.0 if t < 16 else 1.0 - (t - 16) / 16.0
	if seq != null: fade = maxf(fade, float(seq.get("fade", 0.0)))
	if fade > 0: ctx.fill_rect(0, 0, VW, VH, Color(0, 0, 0, clampf(fade, 0, 1)))
	if transition != null and transition.kind == "svc": SvcLift.draw_ride(ctx, self)
	if svc != null and state == "play": SvcLift.draw_menu(ctx, self)
	if not shop.is_empty() and state == "play": Reclaimer.draw(ctx,self)
	match state:
		"rush_pause","rush_clear","rush_failed": Endgame.draw_panel(ctx,self)
		"rush_between":
			UI.gothic_frame(ctx,72,81,240,54,C.sodium)
			ctx.text("DUEL %d / %d CLEARED" % [rush_round+1,Endgame.ROUNDS.size()],192,96,C.sodium,1,"center")
			ctx.text("THE CRUCIBLE",192,114,Color.WHITE,1,"center")
		"intro": UI.draw_dialog(ctx, self)
		"pause": UI.draw_menu(ctx, self)
		"slots":
			UI.draw_menu(ctx, self); SlotsUI.draw(ctx, self)
		"map": survey.screen(ctx, self)
		"gameover": UI.draw_game_over(ctx, self)
		"victory": UI.draw_victory(ctx, self)
	_draw_fps()

## The ending sky: the storm warms from violet to gold, a sun swells on the horizon, and the cyan street lamps
## below the overlook switch on district by district.
func draw_dawn() -> void:
	var k := clampf(dawn_t / 600.0, 0.0, 1.0)
	Art.vgrad(ctx, 0, 0, VW, VH, [[0.0, Color(1.0, 0.74, 0.45, 0.5 * k)], [0.6, Color(1.0, 0.58, 0.4, 0.3 * k)], [1.0, Color(0.3, 0.15, 0.4, 0.0)]])
	ctx.glow(VW * 0.62, VH * 0.58, Color(1.0, 0.82, 0.5), 150, 0.5 * k)
	ctx.glow(VW * 0.62, VH * 0.58, Color(1.0, 0.95, 0.8), 40, 0.7 * k)
	for i in 48:
		var on := float(i) / 48.0 < clampf(dawn_t / 360.0, 0.0, 1.0)
		if not on: continue
		var lx := fmod(i * 97.3, VW); var ly := VH * 0.4 + fmod(i * 41.7, VH * 0.17)
		var a := 0.6 + 0.4 * sin(time * 0.05 + i)
		ctx.glow(lx, ly, C.cyan, 6, 0.5 * a); ctx.fill_rect(lx, ly, 1, 1, C.cyan)

func _draw_fps() -> void:
	if show_fps: ctx.text("%d FPS" % Engine.get_frames_per_second(), VW - 4, VH - 8, "#5a4f7c", 1, "right")

func draw_water(cv: Vector2) -> void:
	if room.def.get("water") == null: return
	var wy := roundf(room.water_y(time) - cv.y)
	if wy > VH: return
	if room.def.water.get("industrial",false):
		draw_processing_water(cv,wy)
		return
	var top := maxf(0, wy)
	ctx.fill_rect(0, top, VW, VH - top, Color(20 / 255.0, 90 / 255.0, 130 / 255.0, 0.38))
	var x := 0
	while x < VW:
		ctx.fill_rect(x, wy + roundf(sin((x + cv.x) * 0.08 + time * 0.07) * 1.2), 2, 1, Color(56 / 255.0, 244 / 255.0, 1, 0.55)); x += 3
	x = (time % 40) - 40
	while x < VW:
		ctx.fill_rect(x, wy + 4, 14, 1, Color(150 / 255.0, 240 / 255.0, 1, 0.15)); x += 40

func draw_processing_water(cv: Vector2, wy: float) -> void:
	var frame := floori(time / 4.0) % 32
	var top := wy - 4
	var floor_y := 176 - cv.y
	var atlas := Art.tex("flood_water")
	var origin := Vector2(frame % 4 * 768, (frame >> 2) * 160)
	for x in [0,32,352]:
		if x == 352 and room.id == "f2_observation": continue
		var y := top if x == 32 else maxf(top,128-cv.y)
		var size := Vector2(320 if x == 32 else 32, floor_y-y)
		ctx.image_region(atlas,Rect2(origin+Vector2(x,y-top)*2,size*2),Rect2(Vector2(x-cv.x,y),size))
	var active := not bool(flags.get("lore_zero",false))
	for x in [46,338]:
		var strength := .35+.2*sin(time*.043) if active else .08
		ctx.glow(x-cv.x,95-cv.y,Color("#ff5426"),32,strength)
		ctx.glow(x-cv.x,wy+2,Color("#ff6932"),17,strength*.55)
	for i in 18:
		var rise := fmod(time*(.16+.03*(i%5))+17*i,76.0)
		var y := floor_y-rise
		if y < wy+2: continue
		var x := 44+(i*71)%290+sin(time*.045+i)*2-cv.x
		ctx.circle(x,y,.55+.3*(i%3),Color(.56,.92,1,.42),false,.4)
	if active and room.id == "f2_observation":
		var beat := room_t - 84
		if beat >= 0 and beat < 60:
			ctx.glow(165-cv.x,130-cv.y,C.cyan,30,.46*exp(-float(beat%20)*.17))

## Dark zones: alpha is computed on an 8 px vertex grid (soft zone edges, minus light pools)
## and drawn as vertex-coloured quads, so the falloff stays smooth.
func draw_darkness(cv: Vector2) -> void:
	var dk = room.def.get("dark")
	if dk == null or Items.has_acc(stats, "night_vision"): return
	var zones := []
	for z in dk:
		var zx: float = float(z.x) * TS - cv.x; var zy: float = float(z.y) * TS - cv.y
		var zw: float = float(z.w) * TS; var zh: float = float(z.h) * TS
		if zx > VW or zy > VH or zx + zw < 0 or zy + zh < 0: continue
		zones.push_back(Rect2(zx, zy, zw, zh))
	if zones.is_empty(): return
	var lens: bool = stats.equip.acc == "lumen"
	var ls := lights.duplicate()
	ls.push_back({"x": player.x, "y": player.y - 22, "r": 90 if lens else 22})
	var L := []
	for l in ls:
		var lx: float = l.x - cv.x; var ly: float = l.y - cv.y; var lr: float = l.r
		if lx + lr < 0 or lx - lr > VW or ly + lr < 0 or ly - lr > VH: continue
		L.push_back(Vector3(lx, ly, lr))
	const G := 8
	var cols := VW / G + 1; var rows := VH / G + 2
	var a := PackedFloat32Array(); a.resize(cols * rows)
	for j in rows:
		var py := float(j * G)
		for i in cols:
			var px := float(i * G)
			var d := 0.0
			for z in zones:
				if py < z.position.y or py > z.end.y or px < z.position.x or px > z.end.x: continue
				var e := 1.0
				if px < z.position.x + 40: e = (px - z.position.x) / 40.0
				elif px > z.end.x - 40: e = (z.end.x - px) / 40.0
				d = maxf(d, 0.96 * clampf(e, 0, 1))
			if d > 0:
				for l in L:
					var dist: float = Vector2(px - l.x, py - l.y).length() / l.z
					if dist >= 1.0: continue
					var cut: float = 1.0 - dist * 0.5 if dist < 0.5 else 0.75 * (1.0 - (dist - 0.5) * 2.0)
					d *= 1.0 - cut
			a[j * cols + i] = d
	ctx._sync()
	var base := Color(2 / 255.0, 1 / 255.0, 6 / 255.0)
	for j in rows - 1:
		for i in cols - 1:
			var a0 := a[j * cols + i]; var a1 := a[j * cols + i + 1]; var a2 := a[(j + 1) * cols + i + 1]; var a3 := a[(j + 1) * cols + i]
			if a0 + a1 + a2 + a3 <= 0.0: continue
			var x0 := float(i * G); var y0 := float(j * G)
			draw_polygon(PackedVector2Array([Vector2(x0, y0), Vector2(x0 + G, y0), Vector2(x0 + G, y0 + G), Vector2(x0, y0 + G)]),
				PackedColorArray([Color(base, a0), Color(base, a1), Color(base, a2), Color(base, a3)]))
