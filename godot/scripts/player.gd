class_name Player
extends RefCounted
## Tobin Krall: committed CV-style movement, whip, stairs, knockback, dash (port of player.js).

const WALK := 1.05
const RUN := 1.6
const JUMP := -4.45
const GRAV := 0.2
const MAXF := 4.6
const WIND := 7
const ACT := 6
const REC := 11
const DASH_T := 16
const SLIDE_T := 24        # Pod Slide (Floor 2 power): frames of a full slide
const SLIDE_V := 3.6
const SLIDE_H := 14.0      # body height while sliding: fits a one-tile crawlspace
const STAND_H := 36.0
const DASH_V := 4.5
## Frames after pressing Block in which a hit counts as a parry.
const PARRY_WIN := 10
# Ticks at 60 Hz. The active interval includes both endpoints.
const MELEE := {
	"melee_jab": {"active":5, "end":7, "total":15, "reach":24, "height":29, "power":0.7, "next":"melee_body"},
	"melee_body": {"active":6, "end":9, "total":18, "reach":27, "height":19, "power":0.95, "next":"melee_kick"},
	"melee_kick": {"active":9, "end":12, "total":26, "reach":25, "height":24, "power":1.5},
	"drive_knee": {"active":7, "end":11, "total":17, "reach":14, "height":21, "power":0.95, "next":"push_kick"},
	"push_kick": {"active":8, "end":12, "total":25, "reach":23, "height":25, "power":1.2},
	"melee_sweep": {"active":6, "end":11, "total":21, "reach":21, "height":4, "power":1.05},
	"melee_shoulder": {"active":4, "end":9, "total":16, "reach":17, "height":21, "power":1.25},
	"melee_air": {"active":4, "end":8, "total":12, "reach":24, "height":20, "power":0.8, "next":"melee_dive"},
	"melee_dive": {"active":4, "end":10, "total":17, "reach":20, "height":5, "power":1.2},
	"heavy_hammer": {"active":15, "end":20, "total":34, "reach":19, "height":12, "power":1.9},
	"launcher": {"active":9, "end":13, "total":29, "reach":17, "height":23, "power":1.1},
	"heavy_slam": {"active":9, "end":13, "total":25, "reach":19, "height":5, "power":1.65},
	"pulse": {"active":8, "end":14, "total":25, "reach":68, "power":1.25},
	"pulse_up": {"active":8, "end":14, "total":25, "reach":72, "power":1.45},
	"riposte": {"active":5, "end":9, "total":22, "reach":28, "height":30, "power":2.0},
}
var buffered_melee := false
var buffered_pulse := false
const PULSE_COST := 6
## Hold-to-charge whip: keep Attack held through the wind-up to charge, release to strike.
const CH1 := 22          # frames held for a charged strike
const CH2 := 50          # frames held for a full charge
const CH_MULT := [1.0, 1.6, 2.2]
const CH_REACH := [1.0, 1.15, 1.3]

static var P := {}
const STYLE := {
	"skin": "#d2a184", "hair": "#3a2c4a", "scar": "#e06a88", "coat": "#4a3868", "trim": "#ff9a3c", "sleeve": "#4a3868", "cuff": "#19b4cc",
	"pants": "#2c2540", "boots": "#1c1624", "belt": "#4a3222", "buckle": "#ffa040", "pauldron": "#7c8aa8", "collar": "#3a2e52", "glove": "#1c1822", "coatLen": 1.3,
}

var g
var x := 0.0
var y := 0.0
var hw := 5.0
var h := 36.0
var vx := 0.0
var vy := 0.0
var ground := true
var plat = null
var hitWall := 0
var hitCeil := false
var drop := 0
var facing := 1
var state := "stand"
var crouch := false
var attack = null   # Dictionary or null
var inv := 0
var t := 0
var run_t := 0
var phase := 0.0
var land_t := 0
var stair = null
var st := 0.0
var step_ph := 0.0
var step_i := 0
var charge_snd: AudioStreamPlayer = null
var dead_t := 0
var collapse_t := 0
var dash_t := 0
var slide_t := 0
var hook = null           # Grapple Line: the anchor ent being reeled to / hung from
var hook_t := 0
const HOOK_RANGE := 112.0
const HOOK_V := 5.2
var air_dash := true
## Double jump (unlocked by beating the Choirmaster): one extra jump per airtime.
var air_jump := true
const AIR_JUMP := -4.1
var wall_dir := 0          # Mag Boots: -1/1 while airborne against a wall on that side
var wall_t := 0            # frames since the last wall kick (keeps the kick from being steered straight back)
var updraft := true        # Updraft Thruster: one burst per airtime, after the double jump
const WALL_SLIDE := 1.1
const UPDRAFT_V := -5.3
var last_safe := Vector2.ZERO
var hurt_t := 0
var flinch := 0
var ghosts: Array = []
var jump_vx := 0.0
var fall_start := 0.0
var in_water := false
var was_water := false
var dash_msg_t := -999
var guard := false      # holding Block on the ground
var guard_t := 99       # frames since Block was pressed
var guard_cd := 0       # short window after a block where repeat hits are absorbed
var parry_fx := 0
var last_block := ""   # "block" or "parry" for the hit just resolved
var crouch_t := 0
var atk_held := false

static func _poses() -> Dictionary:
	if P.is_empty():
		P = {
			"idle": Rig.pose({"lean": 0.04, "aF": 0.18, "eF": 0.35, "aB": -0.12, "eB": 0.3, "tF": 0.12, "kF": 0.08, "tB": -0.14, "kB": 0.1}),
			"crouch": Rig.pose({"lean": 0.38, "head": -0.25, "aF": 0.6, "eF": 0.9, "aB": 0.2, "eB": 0.8, "tF": 1.5, "kF": 2.4, "tB": 0.35, "kB": 2.05}),
			"jump": Rig.pose({"lean": 0.1, "aF": 1.0, "eF": 0.9, "aB": -0.9, "eB": 0.6, "tF": 1.15, "kF": 1.7, "tB": 0.15, "kB": 1.3}),
			"fall": Rig.pose({"lean": 0.02, "aF": 1.3, "eF": 0.5, "aB": -1.1, "eB": 0.5, "tF": 0.45, "kF": 0.4, "tB": -0.25, "kB": 0.7}),
			"land": Rig.pose({"lean": 0.25, "aF": 0.5, "eF": 0.6, "aB": -0.2, "eB": 0.6, "tF": 0.9, "kF": 1.5, "tB": 0.0, "kB": 1.1}),
			"hurt": Rig.pose({"lean": -0.5, "head": -0.35, "aF": 2.3, "eF": 0.7, "aB": 1.8, "eB": 0.6, "tF": 0.7, "kF": 1.0, "tB": -0.2, "kB": 0.7, "plant": false, "hipY": -19.0}),
			"dash": Rig.pose({"lean": 0.6, "head": -0.3, "aF": -1.2, "eF": 0.4, "aB": -1.4, "eB": 0.3, "tF": 1.0, "kF": 1.1, "tB": -0.7, "kB": 0.5}),
			"guard": Rig.pose({"lean": 0.22, "head": -0.1, "aF": -1.2, "eF": 2.1, "aB": 0.5, "eB": 1.2, "tF": 0.55, "kF": 0.5, "tB": -0.45, "kB": 0.25}),
			"kneel": Rig.pose({"lean": 0.5, "head": 0.5, "aF": 0.3, "eF": 0.2, "aB": 0.1, "eB": 0.2, "tF": 1.5, "kF": 2.4, "tB": 0.0, "kB": 1.6}),
		}
	return P

func _init(game) -> void:
	g = game
	_poses()

func stats() -> Dictionary:
	return g.stats

func box() -> Dictionary:
	var hh := 22.0 if crouch and state != "stairs" else h
	return C.box(x - hw, y - hh, hw * 2, hh)

func place(px: float, py: float, f: int = 0) -> void:
	buffered_melee = false
	buffered_pulse = false
	parry_fx = 0
	if attack != null and attack.kind == "melee": attack = null
	x = px; y = py
	if f != 0: facing = f
	vx = 0; vy = 0
	last_safe = Vector2(px, py)

func update(inp: GameInput) -> void:
	var s := stats()
	var melee_press: bool = inp.pressed.melee or buffered_melee
	var pulse_press: bool = inp.pressed.augment or buffered_pulse
	buffered_pulse = false
	buffered_melee = false
	t += 1
	# whatever moved Tobin out of a slide (room change, respawn, cutscene) restores his full height
	if state != "slide" and state != "dead" and h != STAND_H:
		if low_ceiling() and ground: state = "slide"; slide_t = 0
		else: h = STAND_H
	atk_held = inp.held.attack
	crouch_t = crouch_t + 1 if crouch and state != "stairs" else 0
	if inv > 0: inv -= 1
	if drop > 0: drop -= 1
	if flinch > 0: flinch -= 1
	if land_t > 0: land_t -= 1
	if guard_cd > 0: guard_cd -= 1
	if parry_fx > 0: parry_fx -= 1
	guard_t += 1
	if inp.pressed.block: guard_t = 0
	guard = false
	for gh in ghosts: gh.life -= 1
	ghosts = ghosts.filter(func(gh): return gh.life > 0)
	var wy: float = g.room.water_y(g.time)
	in_water = y - 10 > wy
	var swim := Items.has_acc(s, "swim")
	var w_slow := 0.62 if in_water and not swim else 1.0

	if state == "dead":
		dead_t += 1
		vy = minf(vy + GRAV, MAXF); vx *= 0.9
		Phys.move_body(g, self)
		# Keep the game-over timeout running in pits. Kneeling and settling
		# require actual contact, even if the fatal hit happened high in a room.
		if ground:
			vx = 0
			collapse_t += 1
		else:
			collapse_t = mini(15, collapse_t + 1)
		return
	if state == "stairs":
		update_stairs(inp)
		return
	if state == "hurt":
		hurt_t += 1
		vy = minf(vy + GRAV * (0.6 if in_water else 1.0), MAXF)
		Phys.move_body(g, self)
		if ground and hurt_t > 8:
			state = "stand"; vx = 0; land_t = 6
		return
	if state == "slide":
		update_slide(inp)
		return
	if state == "reel" or state == "hang":
		update_hook(inp)
		return
	if state == "dash":
		if melee_press and ground and attack == null and not in_phase_box():
			start_melee("melee_shoulder")
		elif inp.pressed.attack and attack == null and not in_phase_box():
			start_attack("whip")
			attack.dash_whip = true
			attack.t = WIND-3
		update_attack()
		dash_t -= 1
		vx = facing * DASH_V; vy = 0
		drop = 0
		if s.get("phase", false):
			inv = maxi(inv, 3)
			# Phase Shift: still inside a laser fence when the dash runs out? carry on through it
			if dash_t <= 0 and in_phase_box(): dash_t = 1
		if dash_t % 2 == 0:
			var sf := sprite_frame()
			ghosts.push_back({"x": x, "y": y, "facing": facing, "p": P.dash, "anim": sf[0], "i": sf[1], "life": 12})
		if dash_t % 3 == 0:
			g.fx.spark(x - facing * 6, y - 16, 2, C.cyan, 1.2, 12)
		if s.get("phase", false):
			var keep: Array = g.solids
			g.solids = keep.filter(func(b): return not b.get("phase", false))
			Phys.move_body(g, self)
			g.solids = keep
		else:
			Phys.move_body(g, self)
		if dash_t <= 0 or hitWall != 0:
			state = "stand"
			vx = 0.0 if ground else facing * RUN
		return

	var L: bool = inp.held.left
	var R: bool = inp.held.right
	var U: bool = inp.held.up
	var D: bool = inp.held.down
	var dir := (1 if R else 0) - (1 if L else 0)
	var dash_cost := 4 - int(Items.item(s.equip.acc).get("dash_discount",0))
	if attack != null and attack.kind == "melee":
		var move: Dictionary = MELEE[attack.anim]
		if attack.anim == "launcher" and attack.t <= 22:
			if inp.pressed.jump: attack.chase = true
			if attack.get("chase",false) and melee_press: attack.kick = true
		if move.has("next"):
			# Recover into defence after either punch, but commit to the kick.
			var dash_out: bool = inp.pressed.dash and s.dash and int(s.mp) >= dash_cost
			if ground and (inp.held.block or dash_out) and attack.t >= move.end:
				attack = null
				melee_press = false
			elif attack.anim == "melee_body" and (inp.pressed.heavy or attack.get("finish_heavy", false)):
				# Let RT replace the third kick once the body blow's active frames end.
				if attack.t >= move.end: start_melee("heavy_hammer")
				else: attack.finish_heavy = true
			elif melee_press:
				attack.queued = true
	if pulse_press and ground and attack == null:
		var reversal := parry_fx > 0
		if U and not s.dash and not reversal:
			g.fx.toast("Sky Pulse requires Kinetic Dash.", C.cyan)
			g.audio.sfx("deny")
		elif not reversal and s.mp < PULSE_COST:
			g.fx.toast("Pulse needs 6 MP.", C.cyan)
			g.audio.sfx("deny")
		else:
			if dir != 0: facing = dir
			if not reversal: s.mp -= PULSE_COST
			start_melee("pulse_up" if U and s.dash else "pulse")
			attack.reversal = reversal
			if reversal: attack.t = 5
	elif inp.pressed.heavy and attack == null:
		if dir != 0: facing = dir
		if not ground: start_melee("heavy_slam")
		elif D: start_melee("push_kick")
		else: start_melee("launcher" if U else "heavy_hammer")
	elif melee_press and attack == null:
		if dir != 0: facing = dir
		if not ground: start_melee("melee_air")
		elif parry_fx > 0: start_melee("riposte")
		elif U: start_melee("drive_knee")
		else: start_melee("melee_sweep" if D else "melee_jab")
	# Grapple Line: ATTACK in the air near an anchor ring fires the line instead of the whip
	if attack == null and not ground and inp.pressed.attack and not U and not D and s.get("grapple", false):
		var an = find_anchor()
		if an != null:
			start_hook(an)
			return
	if attack == null:
		if inp.pressed.sub and s.sub != null and int(s.cells) >= int(Items.SUBWEAPONS[s.sub].cost):
			start_attack("throw")
		elif inp.pressed.attack:
			start_attack("whip",U)
			attack.downward = D and not U and not ground
	if inp.pressed.dash and not (s.dash and int(s.mp) >= dash_cost) and g.time - dash_msg_t > 90:
		dash_msg_t = g.time
		if not s.dash:
			g.fx.toast("Dash locked. Defeat Enforcer Vosk on the Security Floor.", C.cyan)
		else:
			g.fx.toast("Not enough MP to dash.", C.cyan)
		g.audio.sfx("deny")
	if inp.pressed.dash and s.dash and attack == null and (ground or air_dash) and int(s.mp) >= dash_cost:
		s.mp = int(s.mp) - dash_cost
		state = "dash"; dash_t = DASH_T
		if not ground: air_dash = false
		if dir != 0: facing = dir
		crouch = false
		inv = maxi(inv, 10)
		g.audio.sfx("dash"); g.fx.smoke(x, y - 2, 3)
		return
	if ground:
		air_dash = true; air_jump = true; updraft = true; wall_dir = 0
		if attack == null and inp.held.block and not inp.pressed.jump:
			# Guard: stand your ground, turn to face threats, slide back from blocked hits.
			if inp.pressed.block: g.audio.sfx("shield_raise")
			guard = true; crouch = false; run_t = 0
			if dir != 0: facing = dir
			vx = move_toward(vx, 0.0, 0.2)
		elif attack == null:
			if U and try_stairs(true): return
			if D and try_stairs(false): return
			crouch = D
			if dir != 0: facing = dir
			if dir != 0 and not crouch:
				run_t += 1
				var sp := (RUN if run_t > 28 else WALK) * w_slow
				vx = dir * sp
				var ph0 := phase
				var running := absf(vx) > 1.3
				# V2 poses are authored against travel distance, with contact at 0 and PI.
				var stride := 46.875 if running else 37.0
				phase += absf(vx) * TAU / stride
				if ground and floori(phase / PI) != floori(ph0 / PI): footstep()
			else:
				run_t = 0; vx = 0
			if inp.pressed.jump:
				if D and on_one_way():
					drop = 12; ground = false; y += 1
				elif D and s.get("slide", false):
					start_slide()
					return
				else:
					vy = JUMP * (0.95 if in_water else 1.0); ground = false; crouch = false
					jump_vx = vx; g.audio.sfx("jump")
		elif not attack.air:
			vx = 0
			if attack.kind == "melee" and attack.anim == "riposte" and attack.t < 4:
				vx = facing * 2.0
			elif attack.kind == "melee" and attack.anim == "drive_knee" and attack.t in [3,4,5,6,7]:
				vx = facing * 2.6
			elif attack.kind == "melee" and attack.anim == "push_kick" and attack.t in [13,14,15,16,17]:
				# Recoil only on a confirmed hit, and never back off a ledge.
				if attack.get("connected",false) and Phys.standable(g.room,x-facing*7,y+2):
					vx = -facing * 2.4
			elif attack.kind == "melee" and attack.anim == "heavy_hammer" and attack.t in [11,12,13,14]:
				vx = facing * 2.0
			elif attack.kind == "melee" and attack.anim == "launcher":
				if attack.t in [6,7,8]: vx = facing * 1.5
				if attack.t >= 13 and attack.get("launched",false) and attack.get("chase",false):
					# Resolve after the rising cel, even when Jump arrived in hit-stop.
					var kick: bool = attack.get("kick",false)
					attack = null; ground = false; jump_vx = 0
					vy = JUMP * (0.95 if in_water else 1.0)
					g.audio.sfx("jump")
					if kick: start_melee("melee_air")
	else:
		run_t = 0
		wall_t += 1
		wall_dir = touching_wall() if s.get("magboots", false) and attack == null else 0
		var kicked := false
		if wall_dir != 0 and inp.pressed.jump:
			# Mag Boots: kick off the wall, away from it, and get the air jump and dash back
			kicked = true; wall_t = 0
			vy = JUMP * 0.98; jump_vx = -wall_dir * RUN; vx = jump_vx; facing = -wall_dir
			air_jump = true; air_dash = true; updraft = true
			g.audio.sfx("jump"); g.audio.sfx("clunk")
			g.fx.spark(x + wall_dir * hw, y - 14, 8, Color("#9ad0ff"), 1.6, 12)
			wall_dir = 0
		elif wall_dir != 0 and dir == wall_dir and vy > WALL_SLIDE:
			# boots bite into the wall: a slow, sparking slide down it
			vy = WALL_SLIDE; facing = -wall_dir
			if t % 4 == 0: g.fx.spark(x + wall_dir * hw, y - 4, 2, Color("#ffd08a"), 0.8, 8)
		if kicked: pass
		elif inp.pressed.jump and s.get("updraft", false) and not air_jump and updraft and attack == null and state != "dash":
			# Updraft Thruster: a third, much bigger burst straight up once the double jump is spent
			updraft = false
			vy = UPDRAFT_V * (0.9 if in_water else 1.0)
			g.audio.sfx("dash"); g.audio.sfx("jump")
			g.fx.smoke(x, y + 2, 6, "#ff9a4a"); g.fx.spark(x, y, 16, Color("#ffb060"), 2.4, 18)
		elif inp.pressed.jump and s.get("djump", false) and air_jump and attack == null and state != "dash":
			# second jump: kick off a burst of thruster light under the boots
			air_jump = false
			vy = AIR_JUMP * (0.95 if in_water else 1.0)
			if dir != 0: jump_vx = dir * maxf(absf(jump_vx), WALK); vx = jump_vx; facing = dir
			g.audio.sfx("jump"); g.fx.smoke(x, y, 4, "#5ab8d0"); g.fx.spark(x, y - 2, 10, C.cyan, 1.8, 14)
		if attack == null:
			crouch = false
			if dir != 0 and wall_t > 10:
				var cap := maxf(absf(jump_vx), WALK * 0.7)
				vx = move_toward(vx, dir * cap * w_slow, 0.05)
				if wall_dir == 0: facing = dir
	var was_ground := ground
	if attack != null and attack.kind == "melee" and attack.anim == "heavy_slam" and attack.air and attack.t >= 5:
		vy = MAXF
	var vy_before := vy
	vy = minf(vy + GRAV * (0.55 if in_water else 1.0), MAXF * (0.55 if in_water else 1.0))
	if not was_ground and fall_start == 0: fall_start = y
	Phys.move_body(g, self)
	if ground and not was_ground:
		land_t = 10 if vy_before > 3 else 5
		if attack != null and attack.air:
			if attack.kind == "melee" and attack.anim == "heavy_slam":
				attack.air = false
				attack.t = MELEE.heavy_slam.active - 1
				g.fx.shake(2, 5)
				g.fx.spark(x + facing * 10, y - 2, 9, C.cyan, 1.7, 12)
				g.audio.sfx("clunk")
			elif attack.kind == "melee" or attack.get("downward",false): attack = null
			else: attack.air = false
		g.audio.sfx("tobin_land")
		if vy_before > 3.5: g.fx.smoke(x, y, 3, "#4a4060")
		fall_start = 0
		vx = 0.0 if attack != null else vx
	if ground:
		fall_start = 0
		if plat == null and g.room.solid(int(floor((x - 7) / 16.0)), int(floor((y + 2) / 16.0))) and g.room.solid(int(floor((x + 7) / 16.0)), int(floor((y + 2) / 16.0))):
			last_safe = Vector2(x, y)
	if in_water and not was_water:
		g.fx.splash(x, wy); g.audio.sfx("splash")
		if not Items.has_acc(g.stats, "swim"): g.fx.tag(self, "SLOWED", C.cyan)
	was_water = in_water
	update_attack()

## Pod Slide: a fast low slide (DOWN + JUMP on the ground). The body drops to SLIDE_H so it fits
## through one-tile crawlspaces; under a low ceiling it keeps going until there is room to stand.
func start_slide() -> void:
	state = "slide"; slide_t = SLIDE_T; crouch = false
	h = SLIDE_H; vx = facing * SLIDE_V
	inv = maxi(inv, 6)
	g.audio.sfx("dash"); g.fx.smoke(x - facing * 4, y - 1, 3, "#7a8aa0")

## True when a standing body here would hit the ceiling (a crawlspace).
func low_ceiling() -> bool:
	for sx in [x - hw + 1, x + hw - 1]:
		for yy in [y - STAND_H + 1, y - STAND_H / 2.0, y - SLIDE_H - 1]:
			if g.room.solid(int(floor(sx / 16.0)), int(floor(yy / 16.0))): return true
	# solid entities too (jammed shutters): anything over the slide body but inside a standing one
	for sb in g.solids:
		if sb.kind != "solid": continue
		if x + hw > sb.x and x - hw < sb.x + sb.w and y - STAND_H < sb.y + sb.h and y - SLIDE_H > sb.y: return true
	return false

func update_slide(inp: GameInput) -> void:
	slide_t -= 1
	var low := low_ceiling()
	var k := clampf(slide_t / float(SLIDE_T), 0.0, 1.0)
	vx = facing * (2.0 + (SLIDE_V - 2.0) * k) if (slide_t > 0 or low) else 0.0
	vy = minf(vy + GRAV, MAXF)
	if t % 3 == 0 and ground: g.fx.spark(x - facing * 6, y - 1, 2, Color("#ffd08a"), 1.0, 10)
	if t % 4 == 0:
		ghosts.push_back({"x": x, "y": y, "facing": facing, "p": P.crouch, "anim": "slide", "i": sprite_frame()[1], "life": 8})
	Phys.move_body(g, self)
	if hitWall != 0:
		if low: facing = -facing   # a dead end inside a crawlspace: turn back
		else: slide_t = 0
	# jump out of a slide when there is headroom
	if inp.pressed.jump and ground and not low:
		h = STAND_H; state = "stand"
		vy = JUMP; ground = false; jump_vx = vx; g.audio.sfx("jump")
		return
	if (slide_t <= 0 or not ground) and not low:
		h = STAND_H; state = "stand"
		if ground: vx = 0.0; land_t = 4

## The nearest anchor ring above Tobin and within reach of the line (prefers the way he faces).
func find_anchor():
	var best = null; var bd := INF
	for e in g.ents:
		if not (e is Ents.Anchor): continue
		var dx: float = e.px - x; var dy: float = e.py - (y - 30)
		if dy > -8: continue
		var d := Vector2(dx, dy).length()
		if d > HOOK_RANGE: continue
		if signf(dx) == -facing and absf(dx) > 24: d += 40
		if d < bd: bd = d; best = e
	return best

func start_hook(an) -> void:
	hook = an; hook_t = 0; state = "reel"; attack = null; crouch = false
	vx = 0; vy = 0
	if absf(an.px - x) > 4: facing = 1 if an.px > x else -1
	g.audio.sfx("whip"); g.audio.sfx("tink")
	g.fx.spark(an.px, an.py, 8, C.cyan, 1.8, 14)

func end_hook() -> void:
	hook = null; state = "stand"

func update_hook(inp: GameInput) -> void:
	hook_t += 1
	if hook == null or hook.dead:
		end_hook(); return
	var hx: float = hook.px; var hy: float = hook.py + 40.0   # hang with the hands at the ring
	if state == "reel":
		var to := Vector2(hx - x, hy - y)
		var d := to.length()
		if d <= HOOK_V + 1:
			x = hx; y = hy; vx = 0; vy = 0; state = "hang"; hook_t = 0
			g.audio.sfx("clunk"); g.fx.spark(hook.px, hook.py, 6, C.cyan, 1.2, 10)
			return
		var v := to / d * HOOK_V
		vx = v.x; vy = v.y
		hitCeil = false   # Phys only ever sets it; clear so an old bump doesn't cut the line
		Phys.move_body(g, self, true)
		if hitWall != 0 or hitCeil:
			# something solid in the way: let go
			end_hook(); vy = 0.5
		return
	# hanging: hold still under the ring; JUMP springs up and off, DOWN lets go
	x = hx; y = hy; vx = 0; vy = 0; ground = false
	var dir := (1 if inp.held.right else 0) - (1 if inp.held.left else 0)
	if dir != 0: facing = dir
	if inp.pressed.jump:
		end_hook(); vy = JUMP * 1.05; jump_vx = dir * RUN; vx = jump_vx
		air_jump = true; air_dash = true; updraft = true
		g.audio.sfx("jump"); g.fx.spark(x, y - 40, 6, C.cyan, 1.4, 12)
	elif inp.pressed.down:
		end_hook(); vy = 0.5

## Mag Boots: which side Tobin's body is pressed against a wall (tiles or solid entities), else 0.
func touching_wall() -> int:
	for side in [-1, 1]:
		var wx: float = x + side * (hw + 1)
		var hits := 0
		for yy in [y - 8, y - 28]:
			if g.room.solid(int(floor(wx / 16.0)), int(floor(yy / 16.0))): hits += 1
			else:
				for sb in g.solids:
					if sb.kind == "solid" and wx >= sb.x and wx <= sb.x + sb.w and yy >= sb.y and yy <= sb.y + sb.h:
						hits += 1; break
		if hits == 2: return side
	return 0

## Phase Shift: is Tobin's body inside a laser fence's beam?
func in_phase_box() -> bool:
	for sb in g.solids:
		if sb.get("phase", false) and x + hw > sb.x and x - hw < sb.x + sb.w and y > sb.y and y - h < sb.y + sb.h: return true
	return false

func on_one_way() -> bool:
	var ty := int(floor((y + 1) / 16.0))
	if plat != null and plat.kind == "top": return true
	return g.room.ch(int(floor(x / 16.0)), ty) == "="

func try_stairs(up: bool) -> bool:
	for s in g.room.stairs:
		if up and absf(x - s.x0) < 9 and absf(y - s.y0) < 5:
			enter_stairs(s, 0.0); return true
		if not up and absf(x - s.x1) < 9 and absf(y - s.y1) < 5:
			enter_stairs(s, s.len); return true
	return false

func enter_stairs(s: Dictionary, at: float) -> void:
	state = "stairs"; stair = s; st = at; vx = 0; vy = 0; crouch = false
	facing = s.dir if at == 0 else -s.dir
	x = s.x0 + s.dir * st; y = s.y0 - st

func update_stairs(inp: GameInput) -> void:
	var s: Dictionary = stair
	if attack == null:
		var ss := stats()
		if inp.pressed.sub and ss.sub != null and int(ss.cells) >= int(Items.SUBWEAPONS[ss.sub].cost):
			start_attack("throw")
		elif inp.pressed.attack:
			start_attack("whip",inp.held.up)
	if attack == null and flinch <= 0:
		var L: bool = inp.held.left
		var R: bool = inp.held.right
		var U: bool = inp.held.up
		var D: bool = inp.held.down
		var m := 0
		if U or (R and s.dir > 0) or (L and s.dir < 0): m = 1
		elif D or (L and s.dir > 0) or (R and s.dir < 0): m = -1
		if m != 0:
			st += m * 0.9; step_ph += 0.9
			facing = s.dir if m > 0 else -s.dir
			if floori(step_ph / 8.0) != floori((step_ph - 0.9) / 8.0): footstep()
	st = clampf(st, 0, s.len)
	x = s.x0 + s.dir * st; y = s.y0 - st
	if attack == null and (st >= s.len or st <= 0):
		state = "stand"; stair = null; ground = true; vy = 0
		y = s.y0 if st <= 0 else s.y1
		x += facing * 1
	update_attack()

func start_attack(kind: String, overhead := false) -> void:
	var s := stats()
	if kind == "throw":
		s.cells = int(s.cells) - int(Items.SUBWEAPONS[s.sub].cost)
		attack = {"kind": kind, "t": 0, "air": not ground and state != "stairs", "crouch": false, "sub": s.sub}
	else:
		if overhead: crouch = false
		attack = {"kind": kind, "t": 0, "air": not ground and state != "stairs", "crouch": crouch and state != "stairs", "hit": {}, "overhead":overhead}
		g.audio.sfx("whip")
	if ground and state != "stairs": vx = 0

func start_melee(anim: String) -> void:
	crouch = anim == "melee_sweep"
	if anim == "melee_dive": vy = maxf(vy, 1.5)
	parry_fx = 0
	run_t = 0
	attack = {"kind":"melee", "anim":anim, "t":-1, "air":not ground, "crouch":crouch, "hit":{}, "queued":false}

func is_pulse() -> bool:
	return attack != null and attack.kind == "melee" and attack.anim in ["pulse", "pulse_up"]

# Clip both the drawn discharge and its hit area to the same wall or ceiling.
func pulse_length() -> int:
	var up: bool = attack.anim == "pulse_up"
	var reach: int = MELEE[attack.anim].reach
	for i in range(1, reach + 1):
		var px := x + facing * (6 if up else i)
		var py := y - 28 - (i if up else 0)
		if g.room.solid(floori(px / 16), floori(py / 16)): return i - 1
	return reach

func melee_box():
	if attack == null or attack.kind != "melee" or attack.air == ground: return null
	if state == "dash" and in_phase_box(): return null
	var move: Dictionary = MELEE[attack.anim]
	if attack.t < move.active or attack.t > move.end: return null
	if is_pulse():
		var length := pulse_length()
		if length == 0: return null
		if attack.anim == "pulse_up": return C.box(x + facing*6 - 10, y - 28 - length, 20, length)
		return C.box(x if facing > 0 else x-length, y-38, length, 20)
	var reach: float = move.reach
	var cy: float = y - move.height
	if attack.anim == "launcher": cy -= (attack.t - move.active)*3.5
	# Stop at the first wall even when the target is just across one thin tile.
	for offset in range(1,move.reach+1):
		if g.room.solid(floori((x+facing*offset)/16.0),floori(cy/16.0)):
			reach = offset-1
			break
	if reach <= 0: return null
	return C.box(x if facing > 0 else x-reach,cy-5,reach,10)

func overhead_reach(length: float) -> float:
	var grip := TobinSprite.hand(look[0],"pulse_up",4)
	var px := x+facing*grip.x
	for step in range(ceili(-grip.y+length)):
		if Phys.solid_at(g.room,px,y-1-step):
			return maxf(0,step+grip.y)
	return length

func downward_reach(length: float) -> float:
	var px := x+facing*5
	for step in range(ceili(length)):
		if Phys.solid_at(g.room,px,y+step): return step
	return length

func rebound() -> void:
	if ground or attack.get("bounced",false): return
	attack.bounced = true
	vy = JUMP*.88
	fall_start = 0
	g.fx.spark(x,y,7,C.cyan,1.6,10)
	g.audio.sfx("jump")

func whip_box():
	var a = attack
	if a == null or a.kind != "whip": return null
	if state=="dash" and in_phase_box(): return null
	var tt: int = a.t - WIND
	if tt < 0 or tt >= ACT: return null
	var lvl: int = a.get("lvl", 0)
	var ln: float = Items.whip_len(stats()) * (0.55 if tt == 0 else 1.0) * CH_REACH[lvl]
	var hy := y - (15.0 if a.crouch else 27.0)
	var x0 := x + facing * 5
	var hh := 10.0 + 4.0 * lvl
	if lvl >= 2 and whip_tier() == 2: hh = 26.0  # full Arc Chain charge: the lightning field hits above and below
	if a.get("downward",false):
		var reach := downward_reach(ln)
		if reach<=0: return null
		return C.box(x0-hh/2,y,hh,reach)
	if a.get("overhead",false):
		var grip := TobinSprite.hand(look[0],"pulse_up",4)
		var reach := overhead_reach(ln)
		if reach<=0: return null
		return C.box(x+facing*grip.x-hh/2,y+grip.y-reach,hh,reach)
	return C.box(x0 if facing > 0 else x0 - ln, hy - hh / 2, ln, hh)

func whip_tier() -> int:
	return WhipArt.tier_of(stats().equip.weapon)

func charge_level() -> int:
	var a = attack
	if a == null or a.kind != "whip": return 0
	if a.get("charging", false):
		var ch: int = a.ch
		return 0 if ch < CH1 else (1 if ch < CH2 else 2)
	return a.get("lvl", 0)

func footstep() -> void:
	step_i = (step_i + 1) % 4
	g.audio.sfx("footstep_%d" % (step_i + 1))

func _stop_charge_snd() -> void:
	if charge_snd != null and charge_snd.stream == g.audio.stream_of("whip_charge"):
		var p := charge_snd
		var tw := p.create_tween()
		tw.tween_property(p, "volume_db", -40.0, 0.12)
		tw.tween_callback(func(): p.stop(); p.volume_db = -3.0)
	charge_snd = null

func update_attack() -> void:
	var a = attack
	if charge_snd != null and (a == null or not a.get("charging", false)): _stop_charge_snd()
	if a == null: return
	if a.kind == "melee":
		var move: Dictionary = MELEE[a.anim]
		a.t += 1
		# Wait for actual floor contact, even on a long fall.
		if a.anim == "heavy_slam" and a.air:
			a.t = mini(a.t, move.active - 1)
		if a.anim in ["drive_knee","push_kick"] and a.t == move.active-2:
			g.audio.sfx("swipe")
		if is_pulse() and a.t == move.active and ground:
			g.audio.sfx("dash")
			var up: bool = a.anim == "pulse_up"
			g.fx.spark(x + facing*(6 if up else 16), y-(42 if up else 28), 8, C.cyan, 1.6, 10)
		if a.air == ground:
			attack = null
		elif a.t >= move.total:
			if a.queued:
				start_melee(move.next)
				attack.t = 0
			else:
				attack = null
		return
	if a.kind == "whip" and a.get("charging", false):
		if atk_held and state != "hurt" and state != "dead":
			a.ch += 1
			var col := Items.whip_col(stats())
			if a.ch == CH1:
				g.fx.spark(x - facing * 2, y - 30, 6, col, 1.4, 14)
			if a.ch == CH2:
				g.audio.sfx("whip_charge_burst"); g.fx.spark(x - facing * 2, y - 30, 12, Color.WHITE, 2.0, 16); g.fx.shake(1, 4)
			return
		a.charging = false
		a.lvl = 0 if a.ch < CH1 else (1 if a.ch < CH2 else 2)
	a.t += 1
	if a.kind == "whip":
		var lvl: int = a.get("lvl", 0)
		if a.t == WIND - 1 and atk_held and not a.get("charged", false) and not a.get("dash_whip",false) and not a.get("downward",false) and state != "hurt":
			a.charging = true; a.charged = true; a.ch = 0
			charge_snd = g.audio.sfx("whip_charge")
			return
		if a.t == WIND:
			g.audio.sfx("crack")
			if lvl > 0:
				g.audio.sfx("whip_release_max" if whip_tier() == 2 and lvl >= 2 else "whip_release")
				g.fx.shake(1 + lvl, 6 + 4 * lvl); g.hitstop = maxi(g.hitstop, 2 + 2 * lvl)
		if a.t == WIND + 1:
			var b = whip_box()
			if b != null:
				var tip := Vector2(b.x + b.w if facing > 0 else b.x, b.y + b.h / 2)
				if a.get("overhead",false): tip = Vector2(b.x+b.w/2,b.y)
				if a.get("downward",false): tip = Vector2(b.x+b.w/2,b.y+b.h)
				g.fx.spark(tip.x,tip.y, 4 + 6 * lvl, Items.whip_col(stats()), 1.6 + 0.6 * lvl, 12)
				if lvl >= 2 and whip_tier() == 2:
					g.audio.sfx("emp")
					g.fx.spark(tip.x,tip.y, 14, Color.WHITE, 3.0, 18)
		if a.t >= WIND + ACT + REC: attack = null
	else:
		if a.t == 7: g.spawn_sub(a.sub, x + facing * 8, y - (16.0 if crouch else 28.0), facing)
		if a.t >= 20: attack = null

func whip_damage() -> int:
	var lvl := charge_level()
	var m: float = CH_MULT[lvl]
	if attack != null and attack.get("dash_whip",false): m *= 1.3
	if lvl >= 2 and whip_tier() == 2: m = 2.6
	return int(round(Items.atk(stats()) * m))

func hurt(dmg: float, from_x: float, src = null) -> bool:
	var s := stats()
	last_block = ""
	if inv > 0 or state == "dead" or g.cutscene: return false
	if guard:
		var side := C.sgn(from_x - x)
		if side == facing or side == 0:
			if guard_t <= PARRY_WIN and guard_cd == 0:
				# Parry: perfectly timed block. No damage, attacker is thrown off balance.
				last_block = "parry"; parry_fx = 16; guard_cd = 24
				if Items.has_acc(s,"parry_mp"):
					s.mp = mini(Items.max_mp(s),int(s.mp)+int(Items.gear(s,"parry_mp")))
				g.audio.sfx("shield_parry"); g.fx.shake(2, 6); g.hitstop = maxi(g.hitstop, 7)
				g.fx.spark(x + facing * 10, y - 26, 10, Color.WHITE, 2.8, 16)
				g.fx.spark(x + facing * 10, y - 26, 6, C.cyan, 2.0, 18)
				g.fx.num(x + facing * 4, y - 46, "PARRY", C.cyan)
				if src != null and src.has_method("parried"):
					g.audio.resolving_parry = true
					src.parried(g)
					g.audio.resolving_parry = false
				return false
			last_block = "block"
			if guard_cd > 0: return false
			guard_cd = 18
			g.audio.sfx("shield_block"); g.fx.spark(x + facing * 9, y - 24, 6, C.cyan, 1.8, 12)
			vx = -facing * (2.6 if dmg >= 12 else 1.5)
			return false
	parry_fx = 0
	var boss_fight: bool = g.boss != null and not g.boss.dead
	if boss_fight: dmg *= g.BOSS_DMG
	# Full armor value through 30% mitigation; extra DEF still helps without
	# reducing a whole volley to chip damage in the late-game jackets.
	var armor := Items.def(s) * 0.5
	var threshold := dmg * 0.30
	if armor > threshold:
		armor = minf(dmg * 0.65, threshold + (armor - threshold) * 0.4)
	var d := maxi(1, roundi(dmg - armor))
	s.hp = int(s.hp) - d
	g.fx.num(x, y - 40, d, "#ff6a7a")
	g.audio.sfx("damage"); g.fx.shake(2, 8); g.hitstop = maxi(g.hitstop, 3)
	g.fx.spark(x, y - 20, 6, C.red, 2, 16)
	if int(s.hp) <= 0:
		s.hp = 0; die(); return true
	inv = g.BOSS_INV if boss_fight else 80
	if boss_fight: g.fx.shake(4, 12); g.hitstop = maxi(g.hitstop, 6)
	if state == "stairs":
		flinch = 14; attack = null; return true
	if state == "reel" or state == "hang": hook = null
	if state == "slide" and low_ceiling():
		flinch = 14; return true   # no knockback inside a crawlspace
	h = STAND_H
	var dir := 1 if from_x < x else -1
	state = "hurt"; hurt_t = 0; attack = null; crouch = false
	vx = dir * 1.5; vy = -2.7; ground = false; facing = -dir
	return true

func die() -> void:
	state = "dead"; dead_t = 0; collapse_t = 0
	attack = null; guard = false; parry_fx = 0; hook = null
	vy = 0.0 if ground else maxf(0.0, vy)
	vx = 0.0 if ground else -facing * 0.8
	g.audio.sfx("death"); g.fx.shake(3, 20)

func current_pose() -> Dictionary:
	if state == "dead":
		var d := collapse_t
		if d < 25: return P.hurt
		if d < 55: return Rig.blend(P.hurt, P.kneel, (d - 25) / 30.0)
		var k := minf(1.0, (d - 55) / 25.0)
		var pk: Dictionary = P.kneel.duplicate()
		pk.rot = -1.5 * k * k; pk.lean = lerpf(0.5, 0.1, k)
		return pk
	if state == "dash": return P.dash
	if state == "slide": return P.crouch
	if state == "reel" or state == "hang": return P.jump
	if state == "hurt": return P.hurt
	if guard: return P.guard
	var base: Dictionary
	if state == "stairs":
		var ph := (step_ph / 16.0) * PI * 2
		var up: bool = facing == stair.dir
		var a := sin(ph)
		base = Rig.pose({"lean": 0.12 if up else -0.02, "aF": -0.3 * a + 0.1, "eF": 0.4, "aB": 0.3 * a, "eB": 0.4,
			"tF": 0.75 + 0.25 * a if up else 0.15 + 0.2 * a, "kF": 0.9 + 0.3 * a if up else 0.4, "tB": -0.1 - 0.1 * a if up else 0.35 - 0.2 * a, "kB": 0.25 if up else 0.9 + 0.3 * a})
		if flinch > 0: base = Rig.blend(base, P.hurt, 0.5)
	elif not ground:
		base = P.jump if vy < 0.3 else Rig.blend(P.jump, P.fall, minf(1.0, (vy - 0.3) / 2.5))
	elif crouch or (attack != null and attack.crouch):
		base = P.crouch
	elif absf(vx) > 0.1:
		var run := absf(vx) > 1.3
		var A := 0.85 if run else 0.55
		var ph := phase
		var sF := sin(ph); var sB := sin(ph + PI)
		base = Rig.pose({
			"lean": 0.28 if run else 0.08, "head": -0.15 if run else 0.0,
			"tF": A * sF, "kF": 0.15 + (1.4 if run else 0.8) * maxf(0, cos(ph)), "tB": A * sB, "kB": 0.15 + (1.4 if run else 0.8) * maxf(0, cos(ph + PI)),
			"aF": -A * 0.8 * sF + (0.2 if run else 0.0), "eF": 1.3 if run else 0.4, "aB": -A * 0.8 * sB + (0.2 if run else 0.0), "eB": 1.3 if run else 0.4, "bob": -absf(sF) if run else 0.0,
		})
	else:
		base = P.idle.duplicate()
		base.bob = sin(t * 0.06) * 0.6; base.lean = 0.04 + sin(t * 0.06) * 0.015; base.aF = 0.18 + sin(t * 0.06) * 0.04
		if land_t > 0: base = Rig.blend(base, P.land, land_t / 10.0)
	var a = attack
	if a != null:
		var arm: Dictionary
		var at: int = a.t
		if a.kind == "whip":
			if at < WIND:
				var k := at / float(WIND)
				arm = {"aF": lerpf(0.3, -2.6, k), "eF": lerpf(0.3, -0.5, k), "lean": lerpf(base.lean, base.lean - 0.12, k), "aB": 0.5, "eB": 0.6}
			elif at < WIND + ACT:
				arm = {"aF": 1.57, "eF": 0.0, "lean": base.lean + 0.18, "aB": -0.7, "eB": 0.5, "head": 0.0}
			else:
				var k := (at - WIND - ACT) / float(REC)
				arm = {"aF": lerpf(1.5, 0.6, k), "eF": lerpf(0, 0.4, k), "lean": base.lean + 0.18 * (1 - k), "aB": -0.4, "eB": 0.5}
			if ground and not a.crouch and state != "stairs" and at >= WIND - 2:
				arm.merge({"tF": 0.55, "kF": 0.35, "tB": -0.45, "kB": 0.1}, true)
		else:
			if at < 7:
				var k := at / 7.0
				arm = {"aF": lerpf(0.3, -2.9, k), "eF": -0.4, "aB": 0.4, "eB": 0.5, "lean": base.lean - 0.1}
			else:
				var k := minf(1.0, (at - 7) / 5.0)
				arm = {"aF": lerpf(-2.9, 2.0, k), "eF": 0.1, "aB": -0.6, "eB": 0.4, "lean": base.lean + 0.15}
		base = base.duplicate()
		base.merge(arm, true)
	return base

func style() -> Dictionary:
	var s := stats()
	var stl := STYLE.duplicate()
	if s.equip.armor == "coat_plated":
		stl.armor = "#6a7896"; stl.pauldron = "#aab8d4"; stl.coat = "#3a3a52"; stl.sleeve = "#3a3a52"
	if s.equip.armor == "vestment":
		stl.coat = "#3c1840"; stl.sleeve = "#3c1840"; stl.trim = C.magenta
	return stl

## Which sprite animation and frame shows Tobin right now (mirrors current_pose()).
func sprite_frame() -> Array:
	if state == "dead":
		var marks := [0, 8, 16, 25, 34, 44, 55, 62, 70, 78]
		var di := 0
		for i in marks.size():
			if collapse_t >= marks[i]: di = i
		return ["death", di]
	if state == "dash" and attack == null:
		return ["dash", 0 if dash_t > DASH_T - 3 else 1 + (t >> 2) % 2]
	if state == "slide":
		return ["slide", clampi((SLIDE_T - slide_t) / 6, 0, 3)]
	if state == "reel" or state == "hang":
		return ["grapple", (t >> 3) % 4]
	if state == "hurt":
		return ["hurt", 2 if ground else (0 if hurt_t < 4 else 1)]
	var a = attack
	if a != null:
		if a.kind == "melee":
			return [a.anim, TobinSprite.timed_index(look[0], a.anim, a.t)]
		if a.kind == "whip":
			if a.get("overhead",false) and a.t>=WIND-1:
				if a.t==WIND-1 or a.t>=WIND+ACT+4: return ["pulse_up",3]
				return ["pulse_up",4]
			var an := "whip_air" if a.air else ("whip_crouch" if a.crouch else "whip")
			return [an, TobinSprite.timed_index(look[0], an, a.t)]
		return ["throw", TobinSprite.timed_index(look[0], "throw", a.t)]
	if guard: return ["guard", 1 if parry_fx > 0 else 0]
	if state == "stairs":
		if flinch > 0: return ["hurt", 0]
		var up: bool = facing == stair.dir
		var stairs_anim := "stairs_up" if up else "stairs_down"
		var steps := TobinSprite.count(look[0], stairs_anim)
		return [stairs_anim, floori(step_ph / 16.0 * steps) % steps]
	if not ground:
		if wall_dir != 0 and vy > 0: return ["wall", (t >> 3) % 2]
		if vy < 0.3:
			var rise := "updraft" if not updraft else ("double_jump" if not air_jump else "jump")
			return [rise, 0 if vy < -2.5 else (1 if vy < -0.8 else 2)]
		return ["fall", 0 if vy < 1.5 else (1 if vy < 3.2 else 2)]
	if crouch:
		return ["crouch", 0 if crouch_t < 4 else 1]
	if absf(vx) > 0.1:
		var an2 := "run" if absf(vx) > 1.3 else "walk"
		var frames := TobinSprite.count(look[0], an2)
		return [an2, floori(fposmod(phase, TAU) / TAU * frames) % frames]
	if land_t > 0:
		return ["land", 0 if land_t > 6 else (1 if land_t > 3 else 2)]
	return ["idle", int(floor(t / 15.0)) % 8]

var look: Array = TobinSprite.LOOKS[""]
## Playtest-only cosmetic override. Never stored in equipment or saves.
var preview_sheet := ""

func draw(ctx: Ctx, cam: Vector2) -> void:
	look = TobinSprite.look_for(stats().equip.armor if preview_sheet == "" else preview_sheet)
	# Keep the impact pose visible during hit-stop and the first recoil cel.
	var reacting := (state == "hurt" and hurt_t < 4) or flinch > 10
	if inv > 0 and not reacting and state not in ["dead","dash"] and (inv >> 2) % 2 == 0: return
	var sx := x - cam.x
	var sy := y - cam.y
	for gh in ghosts:
		var ga: float = gh.life / 24.0
		var ghost_anim: String = gh.get("anim", "dash")
		if not TobinSprite.draw(ctx, look[0], look[1], ghost_anim, gh.get("i", 1), gh.x - cam.x, gh.y - cam.y, gh.facing, Color(0.35, 0.95, 1.0, ga)):
			var gs := style()
			gs.merge({"coat": "#1a7a9a", "sleeve": "#1a7a9a", "pants": "#126080", "boots": "#0d4a66", "skin": "#38c4e0", "hair": "#0d5c72", "alpha": ga}, true)
			Rig.draw_human(ctx, gh.x - cam.x, gh.y - cam.y, gh.facing, gh.p, gs)
	var sf := sprite_frame()
	# Live 3D Tobin stage (scripts/tobin_live.gd); the old sheets stay as the fallback.
	var preview = g.get_meta(&"tobin_preview") if OS.has_feature("editor") and g.has_meta(&"tobin_preview") else g.get("tobin_live")
	var live: bool = preview!=null and preview.enabled
	if live: preview.paint_player(ctx,Vector2(sx,sy))
	if live or TobinSprite.draw(ctx, look[0], look[1], sf[0], sf[1], sx, sy, facing):
		var hp: Vector2 = preview.grip if live else TobinSprite.hand(look[0], sf[0], sf[1])
		if is_pulse() and attack.t >= 6 and attack.t <= 14:
			draw_pulse(ctx, Vector2(sx, sy), Vector2(facing * hp.x, hp.y))
		if sf[0] == "launcher" and sf[1] in [4,5]:
			var fist := Vector2(sx + facing*hp.x, sy + hp.y)
			var arc := PackedVector2Array()
			for i in 10:
				var u := i/9.0
				arc.append(fist + Vector2(facing*sin(u*2.3)*15, u*25))
			var fade: float = (18-attack.t)/7.0
			ctx.poly_stroke(arc,C.rgba(C.sodium,fade*0.38),3.0,false)
			ctx.poly_stroke(arc,C.rgba(Color.WHITE,fade),1.0,false)
			ctx.glow(fist.x,fist.y,C.sodium,10,fade)
		draw_whip(ctx, Vector2(sx + facing * hp.x, sy + hp.y),Vector2(sx,sy))
		if attack == null and whip_tier() == 2 and state != "dead":
			var hip: Vector2 = preview.hip if live else TobinSprite.hip(look[0], sf[0], sf[1])
			WhipArt.idle_sparks(ctx, Vector2(sx + facing * (hip.x + 4.5), sy + hip.y + 4.5), t)
	else:
		# sprite sheets missing: fall back to the old procedural rig
		var p := current_pose()
		var sway := clampf(vx * 1.6, -3, 3) + sin(t * 0.08) * 0.6 + (0.0 if ground else -vy * 0.4)
		var J := Rig.draw_human(ctx, sx, sy, facing, p, style(), {"sway": sway})
		draw_whip(ctx, Rig.joint_world(sx, sy, facing, J.af.ha, p.get("rot", 0.0)),Vector2(sx,sy))
	if g.room.in_dark(x, y - 20): ctx.glow(sx, sy - 22, C.cyan, 14, 0.15)
	if guard or parry_fx > 0: draw_guard(ctx, sx, sy)
	if hook != null and (state == "reel" or state == "hang"):
		# the Grapple Line: a taut cyan monofilament from the wrist to the ring, with a bright bead running along it
		var hx: float = hook.px - cam.x; var hy: float = hook.py - cam.y
		var wx := sx + facing * 3.0; var wy := sy - 30.0
		if sf[0] == "grapple":
			var grip: Vector2 = preview.grip if live else TobinSprite.hand(look[0], "grapple", sf[1])
			wx = sx + facing * grip.x
			wy = sy + grip.y
		ctx.line(wx, wy, hx, hy, C.rgba(Color("#0b2a33"), 0.9), 2.0)
		ctx.line(wx, wy, hx, hy, C.cyan, 1.0)
		var u := fmod(t * 0.08, 1.0)
		ctx.fill_rect(roundf(lerpf(wx, hx, u)), roundf(lerpf(wy, hy, u)), 1, 1, Color.WHITE)
		ctx.glow(hx, hy, C.cyan, 10, 0.5)

func draw_pulse(ctx: Ctx, pos: Vector2, palm: Vector2) -> void:
	var up: bool = attack.anim == "pulse_up"
	var axis := Vector2.UP if up else Vector2(facing, 0)
	var side := axis.orthogonal()
	var tint := Color("#ffca61") if attack.reversal else Color("#36ebff")
	var start := pos + palm
	ctx.glow(start.x, start.y, tint, 16, 0.85)
	if attack.t < 8: return
	var tip := pos + Vector2(6*facing if up else 0, -28) + axis*pulse_length()
	if (tip-start).dot(axis) <= 0: return
	var fade := minf(1.0, (15-attack.t)/3.0)
	for strand in [-1, 1]:
		var prev := start
		for i in range(1, 25):
			var u := i/24.0
			var pt := start.lerp(tip, u) + side * float(strand) * 7 * sin(PI*u) * sin(12*u-attack.t*0.8)
			ctx.line(prev.x, prev.y, pt.x, pt.y, C.rgba(tint, 0.22*fade), 4)
			ctx.line(prev.x, prev.y, pt.x, pt.y, C.rgba(tint, fade), 1)
			prev = pt
	ctx.line(start.x, start.y, tip.x, tip.y, C.rgba(Color.WHITE, fade), 1.5)
	ctx.glow(tip.x, tip.y, tint, 13, fade)

## Block ward: a flickering arc of light in front of Tobin; flares white on a parry.
func draw_guard(ctx: Ctx, sx: float, sy: float) -> void:
	var cx := sx + facing * 7; var cy := sy - 24
	var flare := parry_fx > 0
	var r := 15.0 + (3.0 if flare else 0.0) + (1.0 if guard_cd > 12 else 0.0)
	var col: Color = Color.WHITE if flare else C.cyan
	var a0 := -1.15; var n := 9
	var pts := PackedVector2Array()
	for i in n + 1:
		var a := a0 + 2.3 * i / n
		pts.push_back(Vector2(cx + facing * cos(a) * r * 0.55, cy + sin(a) * r))
	ctx.poly_stroke(pts, C.rgba(col, 0.35), 3, false)
	ctx.poly_stroke(pts, C.rgba(col, 0.9 if (t >> 1) % 3 != 0 or flare else 0.6), 1, false)
	for i in [0, n]:
		ctx.px(pts[i].x, pts[i].y, Color.WHITE)
	ctx.glow(cx + facing * 6, cy, col, 18 if flare else 12, 0.5 if flare else 0.25)

func draw_whip(ctx: Ctx, hand: Vector2, feet: Vector2) -> void:
	var a = attack
	var col := Items.whip_col(stats())
	var f := facing
	var ln := Items.whip_len(stats())
	if a == null or a.kind != "whip": return
	var lvl := charge_level()
	var tier := whip_tier()
	ln *= CH_REACH[a.get("lvl", 0)]
	var N := 24
	var pts := PackedVector2Array()
	var at: int = a.t
	if a.get("downward",false) and at>=WIND:
		var recovery := clampf((at-WIND-ACT)/float(REC),0,1)
		var reach := downward_reach(ln*(0.55 if at==WIND else 1.0))
		var knee := feet+Vector2(f*5,0)
		for i in N+1:
			var u := i/float(N)*(1-recovery)
			var pt := knee+Vector2(0,reach*maxf(0,(u-.35)/.65))
			if u<.35:
				pt = hand.lerp(knee,u/.35)
				pt.x += f*sin(u*PI/.35)*6
			pts.push_back(pt)
	elif a.get("overhead",false) and at>=WIND:
		var recovery := clampf((at-WIND-ACT)/float(REC),0,1)
		var reach := overhead_reach(ln*(0.55 if at==WIND else 1.0))*(1-recovery)
		if reach<=0: return
		for i in N+1:
			var u := i/float(N)
			var ripple := sin(u*9-at*2.2)*sin(PI*u)*1.5
			pts.push_back(hand+Vector2(f*(ripple+u*u*10*recovery),-reach*u))
	elif at < WIND:
		# A sprung cable sweeps back and turns inward at the tip. Only the
		# control points breathe; the handle stays fixed inside the glove.
		var k := smoothstep(0,WIND-1,at)
		var tension := smoothstep(0,CH2,a.get("ch",0))
		var span := ln*(.29+.14*k)
		var sway := sin(t*.105)*(.65-.4*tension) if a.get("charging",false) else 0.0
		var lead := hand+Vector2(-f*span*.51,-(2+6*k))
		var bend := hand+Vector2(-f*span*(1.25+.06*tension),3+4*k+sway)
		var end := hand+Vector2(-f*span*.78,14+6*k+2*sway)
		for i in N + 1:
			pts.push_back(hand.bezier_interpolate(lead,bend,end,i/float(N)))
	elif at < WIND + ACT:
		var tt := at - WIND
		var ext := 0.55 if tt == 0 else 1.0
		for i in N + 1:
			var u := i / float(N)
			var bow := -sin(PI*u)*(7.5 if tt==0 else 3.2 if tt==1 else .65)
			var ripple := sin(u*9-tt*2.2)*sin(PI*u)*(1.2 if tt<3 else .4)
			pts.push_back(hand+Vector2(f*u*ln*ext,bow+ripple))
	else:
		var k := (at - WIND - ACT) / float(REC)
		for i in N + 1:
			var u := i / float(N)
			pts.push_back(Vector2(hand.x + f * u * ln * (1 - k * 0.65), hand.y + u * u * 24 * k))
	var active: bool = at >= WIND and at < WIND + ACT
	WhipArt.draw(ctx, pts, tier, lvl, active, t)
	if a.get("charging", false):
		WhipArt.charge_fx(ctx, hand, tier, a.ch, lvl, t)
	var tip := pts[N]
	if at >= WIND and at < WIND + ACT:
		ctx.glow(tip.x, tip.y, col, 18, 0.9)
		g.lights.push_back({"x": tip.x + g.cam.x, "y": tip.y + g.cam.y, "r": 70.0})
		if randf() < 0.6: g.fx.spark(tip.x + g.cam.x, tip.y + g.cam.y, 1, col, 1, 10)
