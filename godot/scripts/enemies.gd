class_name Enemies
## Enemies: Kiel Trooper, Scrap Revenant, Watcher Drone, Sentry Turret, Enforcer Vosk (mini-boss)
## and The Choirmaster (boss). Port of enemies/*.js, including the walker fixes (hop low walls,
## cross entity floors, take short drops, troopers keep their distance).

const TS := 16
## Loaded at spawn time: the live trooper extends Soldier, so a preload here would be circular.
const KIEL_TROOPER := "res://scripts/kiel_trooper.gd"

static func spawn(g, spec: Dictionary) -> Base:
	var o := spec.duplicate()
	o.x = float(spec.x) * TS; o.y = float(spec.y) * TS
	var e: Base = null
	match String(spec.type):
		"soldier": e = load(KIEL_TROOPER).new(g, o)   # live 3D Kiel Trooper (scripts/kiel_trooper.gd)
		"revenant": e = Revenant.new(g, o)
		"drone": e = Drone.new(g, o)
		"dispatch_unit": e = RelayService.DispatchUnit.new(g, o)
		"foreman": e = LineForeman.new(g, o)
		"redactor": e = Redactor.new(g, o)
		"auditor": e = Auditor.new(g, o)
		"convergence": e = Convergence.new(g, o)
		"vale": e = Vale.new(g, o)
		"turret": e = Turret.new(g, o)
		"enforcer": e = Enforcer.new(g, o)
		"choirmaster": e = Choirmaster.new(g, o)
		"drudge": e = Drudge.new(g, o)
		"orderly": e = Orderly.new(g, o)
		"tagdrone": e = TagDrone.new(g, o)
		"warden": e = Warden.new(g, o)
		"crewmate": e = Crewmate.new(g, o)
		"archdrone": e = ArchDrone.new(g, o)
		"agent": e = Agent.new(g, o)
		"ghost": e = DataGhost.new(g, o)
		"custodian": e = Custodian.new(g, o)
		"proxy": e = Proxy.new(g, o)
		"charlez": e = Charlez.new(g, o)
		"ndegwa": e = Ndegwa.new(g, o)
		"issa": e = Issa.new(g, o)
		"aide": e = Aide.new(g, o)
		"concierge": e = Concierge.new(g, o)
		"liquidator": e = Liquidator.new(g, o)
		"simboss":
			if String(o.get("sprite", "")) == "construct": e = Construct.new(g, o)
			else: e = SimSuper.new(g, o)
		_: e = EnemiesF6.spawn(g, o)
	if e != null:
		e.spec = spec
		if spec.get("facing") != null: e.facing = int(spec.facing)
		if not e.boss: tier(g, e, spec)
	return e

## Floor scaling for regular enemies (tables in game.gd); some roll as elites from floor 3 up.
static func tier(g, e: Base, spec: Dictionary) -> void:
	if not g.tiers or g.room == null: return
	var fl := clampi(int(g.room.def.get("floor", 1)), 0, g.TIER_HP.size() - 1)
	var hm: float = g.TIER_HP[fl]; var am: float = g.TIER_ATK[fl]; var xm: float = g.TIER_XP[fl]
	e.pace = g.TIER_PACE[fl]
	var roll: bool = bool(spec.elite) if spec.has("elite") else randf() < float(g.ELITE_CHANCE[fl])   # room data can force it either way
	if roll:
		e.elite = true
		hm *= 1.6; am *= 1.2; xm *= 2.0
		e.def += 2.0
		e.pace = 2
		e.drops = e.drops + [["cell5", 0.15], ["hp", 0.35]]
	e.max_hp = roundf(e.max_hp * hm); e.hp = e.max_hp
	e.atk = roundf(e.atk * am)
	e.xp = int(roundf(e.xp * xm))

static func pz(o: Dictionary) -> Dictionary: return Rig.pose(o)

## Sheet variant for the white hit flash.
static func flash_v(e, normal: String = "base") -> String:
	return "flash" if e.flash > 0 and e.flash % 4 < 2 else normal

static func quad(ctx: Ctx, p0: Vector2, c: Vector2, p1: Vector2, col, w: float = 1.0, n: int = 10) -> void:
	var pts := PackedVector2Array()
	for i in n + 1:
		var u := float(i) / n
		pts.push_back(p0.lerp(c, u).lerp(c.lerp(p1, u), u))
	ctx.poly_stroke(pts, col, w, false)

# ===================================================================== base
class Base extends RefCounted:
	var g
	var spec: Dictionary = {}
	var x := 0.0; var y := 0.0; var vx := 0.0; var vy := 0.0
	var hw := 6.0; var h := 30.0; var facing := -1
	var hp := 10.0; var max_hp := 10.0; var atk := 8.0; var def := 0.0; var xp := 5
	var name := "Enemy"
	var ground := false; var plat = null; var hitWall := 0; var hitCeil := false; var drop := 0
	var flash := 0; var dead := false; var t := 0; var st := 0; var stun := 0
	var machine := false; var knock := true; var gravity := true; var boss := false
	var invuln := false; var hopping := false
	var elite := false; var pace := 0
	var state := "idle"
	var drops: Array = [["cell", 0.3]]

	func _init(game, o: Dictionary, defaults: Dictionary = {}) -> void:
		g = game
		var all := defaults.duplicate()
		all.merge(o, true)
		for k in all:
			if (defaults.has(k) or k == "x" or k == "y") and k in self:
				set(k, all[k])
		max_hp = hp

	func box() -> Dictionary: return C.box(x - hw, y - h, hw * 2, h)
	func hurt_box() -> Dictionary: return box()
	func attack_boxes() -> Array: return [box()]
	func on_screen(game, m: float = 24) -> bool:
		var c: Vector2 = game.cam
		return x > c.x - m and x < c.x + C.VW + m and y > c.y - m and y - h < c.y + C.VH + m
	## True while the room-entry grace period is running: enemies hold their attacks.
	func calm(game) -> bool: return game.grace > 0
	func can_step(game, dir: int) -> bool:
		return ground and not wall_ahead(game, dir) and not ledge_ahead(game, dir)
	# A read costs two consecutive contacts. Spend it only at a decision point,
	# never while winding up, recovering or following a committed trajectory.
	var last_move := ""
	var last_contact := -1000
	var repeated := false
	var read_ready := 0
	var break_ready := 0
	func read_pattern() -> String:
		if not repeated or t - last_contact > 150 or t < read_ready: return ""
		var reach := last_move.begins_with("whip") or last_move in ["pulse","pulse_up"]
		repeated = false
		last_move = ""
		read_ready = t + 180
		return "reach" if reach else "inside"
	# Groundable drones choose a new approach after the full stun, before the
	# pattern expires during the climb. Keep that spacing for one attack only.
	func drone_spacing(normal: float) -> float:
		if elite and not calm(g) and g.player.state != "dead":
			match read_pattern():
				"reach": return 96.0
				"inside": return 72.0
		return normal
	func break_stance(_game, _move: String) -> bool:
		return false
	func receive_strike(game, dmg: float, src_x: float, move: String) -> bool:
		if dead or invuln: return false
		if t >= break_ready and break_stance(game, move):
			break_ready = t + 180
			game.fx.num(x,y-h-6,"BREAK",C.cyan)
			game.audio.sfx("clang")
			game.hitstop = maxi(game.hitstop,5)
		if not take_hit(game,dmg,src_x): return false
		repeated = move == last_move and t-last_contact <= 96
		last_move = move
		last_contact = t
		return true
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if dead or invuln: return false
		var d := maxi(1, int(roundf(dmg * (0.9 + randf() * 0.2) - def)))
		hp -= d; flash = 10
		var b := box()
		game.fx.num(b.x + b.w / 2, b.y - 4, d, "#ffffff")
		game.fx.spark(b.x + b.w / 2, b.y + b.h / 2, 5, C.sodium if machine else C.magenta, 1.8, 14)
		game.audio.sfx("hitMetal" if machine else "hit")
		game.hitstop = maxi(game.hitstop, 2 if boss else 3)
		game.see_enemy(self)
		if knock and ground:
			var sd := C.sgn(x - src_x)
			vx = (sd if sd != 0 else 1) * 1.1
		if hp <= 0: die(game)
		else: on_hurt(game)
		return true
	## Knocked off balance by a parry: briefly helpless, no contact damage.
	var dazed := 0
	# Only grounded enemies with a stagger pose and a safe neutral state can juggle.
	const LIFT := {
		"soldier":4.25, "revenant":4.25, "orderly":4.25, "aide":4.25,
		"drudge":3.65, "agent":3.65, "husk":3.65, "docent":3.65,
	}
	var airborne_combo := false
	var air_kicked := false
	var slammed := false
	var lift_ready := 0
	func launch(game) -> bool:
		var kind: String = spec.get("type","")
		if boss or dead or invuln or elite or not knock or not gravity or not ground: return false
		if airborne_combo or t < lift_ready or not LIFT.has(kind): return false
		for edge in [x-hw+1,x+hw-1]:
			if Phys.solid_at(game.room,edge,y-h-8): return false
		state = "walk" if kind in ["revenant","drudge","husk","docent"] else "patrol"
		st = 0; hopping = false; ground = false; plat = null
		airborne_combo = true; air_kicked = false; slammed = false
		vx = 0; vy = -float(LIFT[kind]); dazed = 42
		game.fx.spark(x,y-6,7,C.sodium,1.8,12)
		return true
	func air_hit(anim: String) -> void:
		if not airborne_combo or dead or slammed: return
		if anim == "melee_air" and not air_kicked:
			air_kicked = true
			vy = minf(vy,-1.35)
		elif anim == "melee_dive":
			slammed = true
			vy = 4.5
	func parried(game) -> void:
		if boss or machine and not gravity: return
		dazed = 55; flash = 6
		var sd := C.sgn(x - game.player.x)
		vx = (sd if sd != 0 else 1) * 2.2
	func daze_update(game) -> void:
		tick(); dazed -= 1
		physics(game)
		if airborne_combo:
			if not ground:
				dazed = maxi(1,dazed)
				return
			airborne_combo = false
			lift_ready = t + 72
			dazed = 20 if slammed else 9
			game.fx.smoke(x,y-1,4 if slammed else 2)
			if slammed:
				game.fx.shake(2,6)
				game.fx.spark(x,y-2,8,C.sodium,2.2,12)
				game.audio.sfx("hitMetal" if machine else "hit")
			return
		if dazed % 8 == 0: game.fx.spark(x + C.rnd(-5, 5), y - h - 4, 2, C.sodium, 0.8, 12)
	func on_hurt(_game) -> void: pass
	func on_die(_game) -> void: pass
	func wake(_game) -> void: pass
	func activate() -> bool: return false
	func die(game) -> void:
		dead = true
		var b := box()
		game.fx.explode(b.x + b.w / 2, b.y + b.h / 2, C.sodium if machine else C.magenta, 2.0 if boss else 0.8)
		game.audio.sfx("explode" if machine else "enemyDie")
		if boss: game.audio.sfx("explode_big")
		game.gain_xp(xp, b.x + b.w / 2, b.y)
		var healed := false
		for d in drops:
			if randf() >= float(d[1]): continue
			var kind := String(d[0])
			# Keep enemy-specific loot chances, but divert half the instant heals to cells.
			if not boss and kind == "hp" and (healed or randf() < 0.5): kind = "cell"
			if kind == "hp": healed = true
			game.spawn_pickup(kind, b.x + b.w / 2 + C.rnd(-4, 4), b.y + b.h / 2)
		# Stored medicine: space drops out, never stack with a +20 heal on the same kill.
		if not boss and xp > 0:
			if game.hypo_cooldown > 0:
				game.hypo_cooldown -= 1
			elif not healed and randf() < 0.05:
				game.hypo_cooldown = 18
				game.spawn_pickup("item:hypo", b.x + b.w / 2, b.y + b.h / 2, {"delay": true})
		# One-time guaranteed drop from the room data ("unique": {"kind", "flag"}).
		# The flag is set when the pickup is collected, so it drops until Tobin grabs it.
		var u = spec.get("unique")
		if u is Dictionary and not game.flags.get(String(u.get("flag", "")), false):
			game.spawn_pickup(String(u.kind), b.x + b.w / 2, b.y + b.h / 2, {"flag": u.get("flag")})
		on_die(game)
	func physics(game) -> void:
		if not gravity: return
		vy = minf(vy + 0.2, 4.5)
		if hopping and not ground: vx = facing * 0.9
		Phys.move_body(game, self, false)
		if ground:
			vx *= 0.8; hopping = false
		if y > game.room.ph + 40: dead = true
	func ledge_ahead(game, dir: int) -> bool:
		var fx := x + dir * (hw + 3); var fy := y + 2
		if Phys.standable(game.room, fx, fy): return false
		for b in game.solids:
			if b != null and fx >= b.x and fx <= b.x + b.w and fy >= b.y and fy <= b.y + b.h: return false
		return true
	func short_drop(game, dir: int) -> bool:
		var fx := x + dir * (hw + 3)
		for d in range(1, 4):
			if Phys.standable(game.room, fx, y + 2 + d * 16): return true
		return false
	func wall_ahead(game, dir: int) -> bool:
		var tx := int(floor((x + dir * (hw + 3)) / 16))
		return game.room.solid(tx, int(floor((y - 8) / 16))) or game.room.solid(tx, int(floor((y - 20) / 16)))
	func hop_wall(game, dir: int) -> bool:
		if not ground: return false
		var tx := int(floor((x + dir * (hw + 3)) / 16)); var fy := int(floor((y - 1) / 16))
		for k in range(2, 5):
			if game.room.solid(tx, fy - k) or game.room.solid(int(floor(x / 16)), fy - k): return false
		vy = -4.4; vx = dir * 0.9; ground = false; hopping = true
		return true
	func flash_style(stl: Dictionary) -> Dictionary:
		var s := stl.duplicate()
		if flash > 0 and flash % 4 < 2:
			var w := "#f2ecff"
			for k in ["skin", "coat", "sleeve", "pants", "boots", "armor", "helmet", "pauldron", "rags", "torso", "glove", "cuff"]:
				if s.has(k) or k in ["skin", "pants", "boots", "sleeve"]: s[k] = w
			if s.get("hood") != null: s.hood = w
		return s
	func tick() -> void:
		t += 1
		if flash > 0: flash -= 1
	func update(_game) -> void: tick()
	func draw(_ctx: Ctx, _cam: Vector2, _game) -> void: pass

# =================================================================== trooper
class Soldier extends Base:
	const STYLE := {
		"skin": "#b08a74", "helmet": "#3a4458", "visor": "#ff3b4e", "armor": "#4a5670", "sleeve": "#262c3c", "pants": "#22263a", "boots": "#121218",
		"chromeArm": "F", "chromeLeg": "B", "pauldron": "#7c8aa8", "belt": "#1a1a22", "buckle": "#ff3b4e", "torso": "#262c3c", "glove": "#1a1a22", "kneePad": "#4a5670", "chestW": 4.2,
	}
	var phase := 0.0; var cool := 60
	var retreat_cd := 0
	var burst := false
	func attack_boxes() -> Array:
		return [] if state == "reload" else [box()]
	func parried(game) -> void:
		super.parried(game)
		state = "patrol"; st = 0; cool = 45
	func begin_aim(dir: int) -> void:
		state = "aim"; st = 0; facing = dir; vx = 0
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Kiel Trooper", "hp": 30.0, "atk": 12.0, "def": 1.0, "xp": 14, "hw": 6.0, "h": 36.0, "drops": [["cell", 0.5], ["hp", 0.2]]})
		state = "patrol"
	func update(game) -> void:
		tick()
		var p = game.player
		var dx: float = p.x - x; var dy: float = p.y - y
		if cool > 0: cool -= 1
		if retreat_cd > 0: retreat_cd -= 1
		var engaged: bool = not calm(game) and on_screen(game, -10) and absf(dx) < 170 and absf(dy) < 40 and p.state != "dead"
		if state == "patrol":
			var sp := 0.45
			if engaged and ground and absf(dx) < 48:
				if dx != 0: facing = C.sgn(dx)
				vx = 0
				if retreat_cd == 0 and can_step(game, -facing):
					state = "retreat"; st = 0; retreat_cd = 140
				elif cool <= 0:
					begin_aim(facing)
				physics(game)
				return
			if ground:
				hopping = false
				var toward: bool = C.sgn(dx) == facing and absf(dy) < 60
				var blocked: bool = wall_ahead(game, facing) or hitWall != 0
				if blocked and toward and hop_wall(game, facing):
					pass
				else:
					var drop_ok: bool = toward and p.y >= y and short_drop(game, facing)
					if (ledge_ahead(game, facing) and not drop_ok) or blocked: facing = -facing
					vx = facing * sp; phase += sp * 0.17
			if engaged and cool <= 0:
				begin_aim(C.sgn(dx) if dx != 0 else facing)
		elif state == "retreat":
			st += 1
			if not engaged or dx * facing <= 0:
				state = "patrol"; vx = 0
			elif st >= 18 or not can_step(game, -facing):
				vx = 0
				if cool <= 0: begin_aim(facing)
				else: state = "patrol"
			else:
				vx = -facing * 1.45
				phase = fposmod(phase - 0.24, TAU)
		elif state == "aim":
			st += 1; vx = 0
			# Teach the high lane once. Both shots stay duckable and face the original direction.
			if st == 36 or (burst and st == 50):
				Proj.fire(game, {"type": "bolt", "owner": "enemy", "x": x + facing * 16, "y": y - 26, "vx": facing * 2.8, "dmg": atk, "w": 8.0, "h": 4.0, "col": C.magenta, "life": 200})
			if st >= (54 if burst else 40):
				state = "reload"; st = 0; burst = true
				game.audio.sfx("tink")
		elif state == "reload":
			st += 1; vx = 0
			if st >= 52:
				state = "patrol"; cool = 40
		physics(game)
	func draw(ctx: Ctx, cam: Vector2, _game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		if CastSprite.has("trooper"):
			var an := "walk"; var i := CastSprite.loop_index("trooper", "walk", phase)
			if dazed > 0:
				an = "stagger"; i = 0 if dazed > 30 else 1
			elif state == "aim":
				an = "aim"; i = CastSprite.timed_index("trooper", "aim", st)
			CastSprite.draw(ctx, "trooper", Enemies.flash_v(self), an, i, sx, sy, facing)
			return
		var p: Dictionary
		if state == "aim":
			p = Enemies.pz({"lean": -0.05, "aF": 1.45, "eF": 0.15, "aB": 1.15, "eB": 0.6, "tF": 0.4, "kF": 0.2, "tB": -0.35, "kB": 0.1, "head": 0.1})
		else:
			var s := sin(phase)
			p = Enemies.pz({"lean": 0.08, "aF": 1.0, "eF": 0.6, "aB": 0.9, "eB": 0.8, "tF": 0.45 * s, "kF": 0.15 + 0.7 * maxf(0, cos(phase)), "tB": -0.45 * s, "kB": 0.15 + 0.7 * maxf(0, -cos(phase)), "bob": absf(s) * -0.5})
		var aim_now := state == "aim"
		var front_fn := func(c: Ctx, J: Dictionary) -> void:
				var hnd: Vector2 = J.af.ha
				var el: Vector2 = J.af.el
				var ang := atan2(hnd.y - el.y, hnd.x - el.x)
				c.save(); c.translate(hnd.x, hnd.y); c.rotate(0.0 if aim_now else ang - 0.6)
				c.fill_rect(-8, -3, 24, 5, "#07040d")
				c.fill_rect(-7, -2, 16, 3, "#3a4058"); c.fill_rect(-7, -2, 16, 1, "#5a6278")
				c.fill_rect(9, -1, 6, 2, "#2a2e40"); c.fill_rect(-3, 1, 3, 3)
				c.fill_rect(2, -2, 2, 1, C.magenta)
				c.restore()
		Rig.draw_human(ctx, sx, sy, facing, p, flash_style(STYLE), {"front": front_fn})

# ================================================================== revenant
class Revenant extends Base:
	const STYLE := {
		"skin": "#7b8676", "hair": "#1e1c22", "rags": "#3e3226", "pants": "#2c2620", "boots": "#1a1512", "torso": "#4a4438", "sleeve": "#59605a",
		"ribs": "#b8c4d8", "eyeGlow": "#ff3fd8", "chromeArm": "B", "glove": "#5c6458", "hipW": 2.6, "chestW": 3.6, "mask": "#3a3a44", "maskGlow": "#ff3fd8",
	}
	static var RRIG := {}
	var phase := 0.0
	var follow_up := false
	var lunge := false
	var hold_ticks := 0
	func parried(game) -> void:
		super.parried(game)
		state = "walk"; st = 0; follow_up = false
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Scrap Revenant", "hp": 22.0, "atk": 10.0, "def": 0.0, "xp": 9, "hw": 6.0, "h": 28.0, "drops": [["cell", 0.35], ["hp", 0.12]]})
		state = "buried" if o.get("rise", false) else "walk"; phase = C.rnd(6)
		if RRIG.is_empty():
			RRIG = Rig.RIG.duplicate(); RRIG.merge({"upper": 9.0, "fore": 9.0, "torso": 11.0, "thigh": 8.0, "shin": 8.0}, true)
	func style() -> Dictionary:
		var s := flash_style(STYLE); s.rig = RRIG
		return s
	func attack_boxes() -> Array:
		if dazed > 0 or state in ["buried", "rise"]: return []
		if state != "swipe": return [box()]
		if st < 18 or st >= 28: return []
		return [C.box(x if facing > 0 else x - 26, y - 26, 26, 16)]
	func update(game) -> void:
		tick()
		var p = game.player
		var dx: float = p.x - x; var dy: float = p.y - y
		st += 1
		if state == "buried":
			invuln = true
			if absf(dx) < 110 and absf(dy) < 60:
				state = "rise"; st = 0; game.audio.sfx("rubble")
			return
		if state == "rise":
			if st % 6 == 0: game.fx.debris(x, y - 2, 2, ["#3b3350", "#5a5074", "#2c2620"])
			if st > 50:
				state = "walk"; invuln = false
			return
		if state == "walk":
			if p.state != "dead" and absf(dy) < 60 and absf(dx) < 220 and dx != 0: facing = C.sgn(dx)
			var sp := 0.75 if absf(dx) < 70 else 0.42
			if calm(game): sp = 0.3
			if ground:
				hopping = false
				if (wall_ahead(game, facing) or hitWall != 0) and hop_wall(game, facing):
					pass
				elif wall_ahead(game, facing) or (ledge_ahead(game, facing) and not (p.y >= y and short_drop(game, facing))):
					vx = 0
				else:
					vx = facing * sp * (0.7 if game.room.water_y(game.time) < y - 10 else 1.0)
				phase += sp * 0.16
			if ground and not calm(game) and absf(dx) < 50 and absf(dy) < 24 and p.state != "dead":
				state = "swipe"; st = 0; vx = 0; follow_up = false
				lunge = absf(dx) >= 34
				hold_ticks = 14 if lunge else 0
				if lunge: game.audio.sfx("charge")
		elif state == "swipe":
			# Hold the coiled pose, then travel only during active frames.
			if st == 12 and hold_ticks > 0:
				hold_ticks -= 1; st -= 1; vx = 0
			# One extra swing only if Tobin stayed in front. Never pivot mid-chain.
			if st == 30 and not lunge and not follow_up and dx*facing > 0 and absf(dx) < 32 and absf(dy) < 22 and p.state != "dead" and not calm(game):
				follow_up = true; st = 4; vx = 0
				game.audio.sfx("charge")
			if st == 18:
				vx = facing * (2.0 if follow_up else 1.6)
				game.audio.sfx("swipe")
			if lunge: vx = facing * 2.6 if st >= 18 and st < 28 else 0.0
			if not can_step(game, facing): vx = 0
			if st > (64 if follow_up or lunge else 52): state = "walk"
		physics(game)
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		if state == "buried": return
		var sx := x - cam.x; var sy := y - cam.y
		if CastSprite.has("revenant"):
			var v := Enemies.flash_v(self)
			if state == "rise":
				var k := minf(1.0, st / 45.0)
				# only the part above the floor line is drawn, so it climbs out of the deck instead of showing underneath
				CastSprite.draw(ctx, "revenant", v, "rise", 0 if k < 0.6 else 1, sx, sy + (1 - k) * 34, facing, 0.0, Color.WHITE, roundf(sy))
				if k < 1.0:
					# torn deck plating and a magenta seep where it is breaking through
					ctx.glow(sx, sy - 1, C.magenta, 14, 0.35 * (1.0 - k))
					ctx.fill_rect(roundf(sx) - 7, roundf(sy) - 1, 14, 1, "#1a1424")
				return
			var an := "walk"; var i := CastSprite.loop_index("revenant", "walk", phase)
			if dazed > 0:
				an = "stagger"; i = 0 if dazed > 30 else 1
			elif state == "swipe":
				an = "swipe"; i = CastSprite.timed_index("revenant", "swipe", st)
			CastSprite.draw(ctx, "revenant", v, an, i, sx, sy, facing)
			var winding := state == "swipe" and follow_up and st < 18
			ctx.glow(sx + facing * 8, sy - 24, C.magenta, 16 if winding else 8, 0.95 if winding else 0.5)
			game.lights.push_back({"x": x + facing * 8, "y": y - 24, "r": 14})
			return
		var p: Dictionary
		var ph := phase; var s := sin(ph)
		if state == "swipe":
			var k := st
			if k < 18: p = Enemies.pz({"lean": 0.5, "head": -0.4, "aF": -2.4, "eF": -0.6, "aB": -2.0, "eB": -0.4, "tF": 0.6, "kF": 0.9, "tB": -0.3, "kB": 0.6})
			elif k < 30: p = Enemies.pz({"lean": 1.05, "head": -0.8, "aF": 1.7, "eF": 0.3, "aB": 1.2, "eB": 0.4, "tF": 0.9, "kF": 1.0, "tB": -0.6, "kB": 0.4})
			else: p = Enemies.pz({"lean": 0.9, "head": -0.7, "aF": 0.6, "eF": 0.4, "aB": 0.4, "eB": 0.4, "tF": 0.4, "kF": 0.8, "tB": -0.2, "kB": 0.6})
		else:
			p = Enemies.pz({"lean": 0.85 + sin(ph * 2) * 0.05, "head": -0.75, "aF": 0.4 - 0.3 * s, "eF": 0.5, "aB": 0.2 + 0.3 * s, "eB": 0.6,
				"tF": 0.45 * s + 0.2, "kF": 0.6 + 0.6 * maxf(0, cos(ph)), "tB": -0.45 * s + 0.2, "kB": 0.6 + 0.6 * maxf(0, -cos(ph))})
		if state == "rise":
			var k := minf(1.0, st / 45.0)
			Rig.draw_human(ctx, sx, sy + (1 - k) * 34, facing, Enemies.pz({"lean": 0.2, "head": -0.3, "aF": 2.6, "eF": 0.4, "aB": 2.3, "eB": 0.6, "tF": 0.1, "kF": 0.1, "tB": -0.1, "kB": 0.1}), style(), {"sway": 0.0})
			# clip: repaint the floor it is climbing out of
			var rx := roundf(x) - 30; var ry := roundf(y)
			var rt: Texture2D = game.room.tex_hi if game.room.tex_hi != null else game.room.tex
			var rs: float = float(rt.get_width()) / float(game.room.pw)
			ctx.image_region(rt, Rect2(rx * rs, ry * rs, 60 * rs, 40 * rs), Rect2(rx - roundf(cam.x), ry - roundf(cam.y), 60, 40))
			return
		Rig.draw_human(ctx, sx, sy, facing, p, style(), {"sway": sin(t * 0.1) * 2})
		ctx.glow(sx + facing * 8, sy - 24, C.magenta, 8, 0.5)
		game.lights.push_back({"x": x + facing * 8, "y": y - 24, "r": 14})

# ===================================================================== drone
## Dives nearby, fires a fan at range. The last part of the lock is a dodge window.
class Drone extends Base:
	var home_y := 0.0; var cd := 60
	var diving := false
	var aim := Vector2.ZERO
	const COMMIT := 21
	func attack_boxes() -> Array:
		return [box()] if state == "swoop" else []
	func lane_busy(game) -> bool:
		for other in game.enemies:
			if other == self or not (other is Drone) or other.dead or other.stun > 0: continue
			if other.state in ["lock", "swoop", "burst"] and other.on_screen(game, 40): return true
		return false
	func parried(game) -> void:
		if state != "swoop": return
		stun = 60; vx = 0; vy = 0
		state = "return"
		game.fx.spark(x, y, 8, C.cyan, 2.0, 12)
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Watcher Drone", "hp": 10.0, "atk": 8.0, "def": 0.0, "xp": 6, "hw": 8.0, "h": 12.0, "machine": true, "gravity": false, "knock": false, "drops": [["cell", 0.45]]})
		home_y = y; state = "hover"; cd = 60 + randi() % 80; vx = 0
	func box() -> Dictionary: return C.box(x - 8, y - 6, 16, 12)
	func update(game) -> void:
		tick()
		var p = game.player
		var dx: float = p.x - x; var dy: float = (p.y - 22) - y
		if stun > 0:
			stun -= 1
			vy = minf(vy + 0.15, 3); y += vy
			var ty := int(floor((y + 6) / 16))
			var tx := int(floor(x / 16))
			if game.room.solid(tx, ty) or game.room.ch(tx, ty) == "=":
				y = ty * 16 - 6; vy = 0
			if t % 6 == 0: game.fx.spark(x, y - 4, 2, "#9cff6a", 1.2, 10)
			if stun == 0: state = "return"
			return
		if not on_screen(game, 40):
			if state in ["lock", "swoop", "burst"]:
				state = "return"; st = 0; vx = 0; vy = 0
			return
		if state == "hover":
			if dx != 0: facing = C.sgn(dx)
			x += clampf(dx * 0.008, -0.5, 0.5)
			y = home_y + sin(t * 0.05) * 6
			cd -= 1
			if cd <= 0 and not calm(game) and absf(dx) < 170 and p.state != "dead" and not lane_busy(game):
				diving = Vector2(dx,dy).length() <= 94
				aim = Vector2(p.x, p.y-22)
				state = "lock"; st = 0; game.audio.sfx("drone_lock")
		elif state == "lock":
			st += 1
			y += sin(t * 0.6) * 0.3
			if st <= COMMIT:
				aim = Vector2(p.x, p.y-22)
				if dx != 0: facing = C.sgn(dx)
				if st == COMMIT: game.audio.sfx("tink")
			if st > 32:
				if diving:
					var dir := (aim - Vector2(x,y)).normalized()
					vx = dir.x * 2.4; vy = dir.y * 2.4; state = "swoop"; st = 0
					game.audio.sfx("drone_saw")
				else:
					state = "burst"; st = 0; vx = 0; vy = 0
		elif state == "burst":
			st += 1
			y += sin(t * 0.8) * 0.2
			if st in [8, 14, 20]:
				var k := (st - 14) / 6.0
				var ang := atan2(aim.y-y, aim.x-x) + k * 0.2
				var ep := CastSprite.pt("drone", "hover", 0, "eye", Vector2(7, 0))
				Proj.fire(game, {"type": "bolt", "owner": "enemy", "x": x + facing * ep.x, "y": y + ep.y, "vx": cos(ang) * 3.4, "vy": sin(ang) * 3.4, "dmg": atk * 0.7, "w": 4.0, "h": 4.0, "col": C.red, "life": 140})
				x -= facing * 1.5
			if st > 44: state = "return"
		elif state == "swoop":
			if st % 4 == 0: game.fx.spark(x - vx * 3, y + 2, 1, "#ffd0a0", 1.6, 8)
			st += 1; x += vx; y += vy
			if st > 44 or game.room.solid(int(floor(x / 16)), int(floor(y / 16))):
				state = "return"; st = 0; vx = 0; vy = 0
		elif state == "return":
			st += 1
			if st <= 24: return
			y += clampf(home_y - y, -1.2, 1.2)
			if absf(home_y - y) < 2:
				state = "hover"; cd = 90 + randi() % 60
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var px := roundf(x - cam.x); var py := roundf(y - cam.y)
		if CastSprite.has("drone"):
			var stn := stun > 0
			var lk := state == "lock" or state == "swoop"
			var an := "stunned" if stn else ("swoop" if state == "swoop" else "hover")
			var v := Enemies.flash_v(self, "dead" if stn else ("lock" if lk else "base"))
			var sx := x - cam.x; var sy := y - cam.y
			var gc: Color = C.red if lk else C.cyan
			DroneFX.shadow(ctx, game, x, y + 6, cam, gc, t, not stn)
			DroneFX.trail(ctx, game, self, cam, C.red, state == "swoop",
				func(gx, gy, a): CastSprite.draw(ctx, "drone", "lock", "swoop", 0, gx, gy, facing, 0.0, Color(1, 0.4, 0.4, a)))
			if not stn: DroneFX.thrust(ctx, game, sx, sy + 5, gc, t, 2.0 if state == "swoop" else 1.0)
			CastSprite.draw(ctx, "drone", v, an, (t >> 1) % 3, sx, sy, facing)
			if stn:
				DroneFX.meltdown(ctx, game, x, y, cam, Color("#9cff6a"), t)
				return
			var ep := CastSprite.pt("drone", an, 0, "eye", Vector2(7, 0))
			var ex := sx + facing * ep.x; var ey := sy + ep.y
			if state == "hover":
				DroneFX.scan(ctx, ex, ey, facing, C.cyan, t + int(x))
				DroneFX.holo(ctx, sx, sy, C.cyan, t)
			elif state == "swoop":
				# buzz-saw: a blade ring spinning around the body, hot rim
				for k in 8:
					var a := k * TAU / 8.0 + t * 0.9
					var r0 := 8.0; var r1 := 13.0
					ctx.line(sx + cos(a) * r0, sy + sin(a) * r0 * 0.5, sx + cos(a + 0.35) * r1, sy + sin(a + 0.35) * r1 * 0.5, C.rgba(Color("#ffe0c0"), 0.8), 1)
				ctx.poly_stroke(Ents.ellipse_pts(sx, sy, 13, 6.5, 0.0), C.rgba(C.red, 0.55), 1)
				ctx.glow(sx, sy, "#ff6040", 18, 0.5)
			elif state == "burst":
				if st in [8, 9, 14, 15, 20, 21]:
					ctx.glow(ex, ey, Color.WHITE, 12, 0.9)
					ctx.poly_stroke(Ents.ellipse_pts(ex, ey, 5, 5, 0.0), C.rgba(C.red, 0.9), 1)
			ctx.glow(ex, ey, gc, 20 if lk else 12, 0.9 if lk else 0.6)
			game.lights.push_back({"x": x, "y": y, "r": 28})
			return
		var fl := flash > 0 and flash % 4 < 2
		var body := "#f2ecff" if fl else "#3a3f56"; var body_l := "#ffffff" if fl else "#6c7590"
		var stunned := stun > 0
		for k in [-1, 1]:
			ctx.fill_rect(px + k * 5 - (6 if k < 0 else 0), py - 5, 7, 3, "#07040d")
			ctx.fill_rect(px + k * 5 - (5 if k < 0 else 0), py - 4, 5, 1, body_l)
			var rx = px + k * 11; var ry := py - 7
			ctx.fill_rect(rx - 1, ry, 3, 4, "#07040d")
			if not stunned:
				ctx.poly_fill(Ents.ellipse_pts(rx, ry, 7, 1.5), C.rgba("#c4d2ea", 0.35))
				var a := fmod(t * 0.9 + k, PI)
				ctx.line(rx - cos(a) * 7, ry + 0.5, rx + cos(a) * 7, ry + 0.5, "#c4d2ea")
			else:
				ctx.fill_rect(rx - 5, ry, 10, 1, "#c4d2ea")
		Rig.poly(ctx, [Vector2(px - 7, py - 2), Vector2(px - 4, py - 6), Vector2(px + 4, py - 6), Vector2(px + 7, py - 2), Vector2(px + 5, py + 4), Vector2(px - 5, py + 4)], body)
		ctx.fill_rect(px - 4, py - 5, 8, 1, body_l)
		ctx.fill_rect(px - 6, py + 1, 12, 1, "#1a1c28")
		ctx.fill_rect(px - 3, py - 10, 1, 4, "#07040d"); ctx.fill_rect(px - 3, py - 11, 1, 1, C.red if (t >> 4) % 2 else Color("#5a1020"))
		ctx.fill_rect(px - 2, py + 4, 4, 3, "#07040d"); ctx.fill_rect(px - 1, py + 5, 2, 1, "#5a6278")
		var ex := px + facing * 2
		ctx.fill_rect(ex - 3, py - 3, 6, 6, "#07040d")
		var locking := state == "lock" or state == "swoop"
		var ic: Color = Color("#3a5a3a") if stunned else (C.red if locking else C.cyan)
		ctx.fill_rect(ex - 2, py - 2, 4, 4, ic)
		ctx.fill_rect(ex - 1 + facing, py - 1, 2, 2, "#07040d")
		ctx.fill_rect(ex - 2, py - 2, 1, 1, Color.WHITE)
		if not stunned:
			ctx.glow(ex, py, ic, 20 if locking else 12, 0.9 if locking else 0.6)
			game.lights.push_back({"x": x, "y": y, "r": 28})

# ==================================================================== turret
class Turret extends Base:
	var advanced := false
	func attack_boxes() -> Array:
		return [] if state == "overheat" else [box()]
	func on_hurt(game) -> void:
		var p = game.player
		if cd > 0 and cd <= 24 and p.is_pulse() and p.attack.hit.has(self):
			# Interrupt the warning, not a shot already in flight.
			stun = 45; cd = 55; state = "active"
			game.audio.sfx("tink")
	var mount := "L"; var base_ang := 0.0; var ang := 0.0; var cd := 60; var out := 1.0; var recoil := 0
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Sentry Turret", "hp": 18.0, "atk": 10.0, "def": 1.0, "xp": 8, "hw": 7.0, "h": 14.0, "machine": true, "gravity": false, "knock": false, "drops": [["cell", 0.5]]})
		mount = String(o.get("mount", "L"))
		advanced = bool(o.get("advanced", false))
		base_ang = 0.0 if mount == "L" else (PI if mount == "R" else PI / 2)
		ang = base_ang
		var hidden: bool = o.get("hidden", false)
		state = "hidden" if hidden else "active"; out = 0.0 if hidden else 1.0
	func box() -> Dictionary: return C.box(x - 7, y - 7, 14, 14)
	func activate() -> bool:
		if state == "hidden":
			state = "deploy"; invuln = false
			return true
		return false
	func update(game) -> void:
		tick()
		invuln = state == "hidden"
		if state == "hidden": return
		if state == "deploy":
			out = minf(1, out + 0.04)
			if out >= 1:
				state = "active"; cd = 40
			return
		if stun > 0:
			stun -= 1
			if t % 6 == 0: game.fx.spark(x, y, 2, "#9cff6a", 1.2, 10)
			return
		if recoil > 0: recoil -= 1
		if state == "overheat":
			st += 1
			if st % 12 == 0: game.fx.smoke(x, y - 6, 1, "#9aa3bf")
			if st >= 84:
				state = "active"; cd = 72
			return
		var p = game.player
		# Track a runner, but commit to the visible angle for the last 24 ticks.
		var lead := 0.0 if p.state == "dash" else clampf(p.vx * 10, -16, 16)
		var target := atan2(p.y - 22 - y, p.x + lead - x)
		var want := base_ang + clampf(wrapf(target - base_ang, -PI, PI), -1.2, 1.2)
		var dd := wrapf(want - ang, -PI, PI)
		if state == "active" and cd > 24: ang += clampf(dd, -0.03, 0.03)
		if not on_screen(game, -8) or calm(game) or p.state == "dead":
			state = "active"; cd = maxi(cd, 30)
			return
		if state == "active":
			if cd > 26:
				cd -= 1
				return
			if cd > 24 and (absf(dd) > 0.12 or absf(wrapf(target-base_ang, -PI, PI)) > 1.25):
				cd = 28
				return
			# Tier pacing also decrements cd. Use a separate clock so no shot or tell is skipped.
			state = "locked"; st = -clampi(cd, 1, 24)
			game.audio.sfx("tink")
		st += 1; cd = maxi(0, -st)
		if st == 0 or (advanced and st in [12, 24]):
			var sp := 2.4
			Proj.fire(game, {"type": "bolt", "owner": "enemy", "x": x + cos(ang) * 12, "y": y + sin(ang) * 12, "vx": cos(ang) * sp, "vy": sin(ang) * sp, "dmg": atk, "w": 6.0, "h": 6.0, "col": C.sodium, "life": 220})
			recoil = 4
			if not advanced or st == 24:
				state = "overheat"; st = 0; advanced = true
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var px := roundf(x - cam.x); var py := roundf(y - cam.y)
		if CastSprite.has("turret"):
			# Sheets show the turret on a wall to its left; right-wall turrets are mirrored, ceiling ones turned 90 degrees.
			var mir := mount == "R"
			var f := -1 if mir else 1
			var rot := 0.0 if mount in ["L", "R"] else base_ang
			var v := Enemies.flash_v(self)
			if state == "hidden":
				CastSprite.draw(ctx, "turret", v, "hidden", 0, px, py, f, rot)
				return
			CastSprite.draw(ctx, "turret", v, "base", clampi(int(roundf(out * 3)), 0, 3), px, py, f, rot)
			if out > 0.2:
				var rel := wrapf((PI - ang) if mir else (ang - base_ang), -PI, PI)
				var hi := CastSprite.value_index("turret", "head", -rel)
				var e := out * 4 - 4
				var hx := px + cos(base_ang) * (e - 2.0) - cos(ang) * recoil
				var hy := py + sin(base_ang) * (e - 2.0) - sin(ang) * recoil
				CastSprite.draw(ctx, "turret", v, "head", hi, hx, hy, f, rot)
			var charging_s := cd > 0 and cd < 24
			if charging_s: ctx.glow(px + cos(ang) * 12, py + sin(ang) * 12, C.sodium, 14, 0.9)
			game.lights.push_back({"x": x, "y": y, "r": 20})
			return
		var fl := flash > 0 and flash % 4 < 2
		ctx.save(); ctx.translate(px, py); ctx.rotate(base_ang)
		ctx.fill_rect(-10, -10, 6, 20, "#07040d")
		ctx.fill_rect(-9, -9, 4, 18, "#3a3f56"); ctx.fill_rect(-8, -8, 1, 1, "#9aa3bf"); ctx.fill_rect(-8, 7, 1, 1)
		if state == "hidden":
			ctx.fill_rect(-5, -7, 3, 14, "#2a2e40"); ctx.fill_rect(-4, -1, 1, 2, C.rgba(C.red, 0.4)); ctx.restore(); return
		var o := out * 4 - 4
		ctx.fill_rect(-5 + o, -6, 6, 3, "#07040d"); ctx.fill_rect(-5 + o, 3, 6, 3)
		ctx.fill_rect(-5 + o, -5, 5, 1, "#4a5068"); ctx.fill_rect(-5 + o, 4, 5, 1)
		ctx.restore()
		ctx.save(); ctx.translate(px + cos(base_ang) * (out * 4 - 2), py + sin(base_ang) * (out * 4 - 2)); ctx.rotate(ang)
		var r := recoil
		ctx.fill_rect(-1 - r, -3, 14, 6, "#07040d")
		ctx.fill_rect(0 - r, -2, 8, 4, "#ffffff" if fl else "#5a6278")
		ctx.fill_rect(8 - r, -1, 4, 2, "#ffffff" if fl else "#3a3f56")
		ctx.fill_rect(0 - r, -2, 8, 1, "#9aa3bf")
		var charging := cd > 0 and cd < 24
		ctx.fill_rect(11 - r, -1, 2, 2, ((Color.WHITE if (t >> 1) % 2 else C.sodium) if charging else Color("#5a2a10")))
		ctx.restore()
		var hx := px + cos(base_ang) * 2; var hy := py + sin(base_ang) * 2
		ctx.circle(hx, hy, 5, "#07040d")
		ctx.circle(hx, hy, 4, "#ffffff" if fl else "#4a5068")
		ctx.fill_rect(px + roundf(cos(base_ang) * 2) - 1, py + roundf(sin(base_ang) * 2) - 1, 2, 2, C.red)
		if charging: ctx.glow(px + cos(ang) * 12, py + sin(ang) * 12, C.sodium, 14, 0.9)
		game.lights.push_back({"x": x, "y": y, "r": 20})

# ================================================================== enforcer
class Enforcer extends Base:
	const STYLE := {
		"scale": 1.4, "skin": "#9c7a68", "helmet": "#2e3448", "visor": "#ff3b4e", "armor": "#56607a", "sleeve": "#2a2e40", "pants": "#262a38", "boots": "#101016",
		"chromeArm": "FB", "chromeLeg": "F", "pauldron": "#9aa8c4", "belt": "#18181f", "buckle": "#ff3b4e", "coat": "#4a1426", "trim": "#ff3b4e", "coatLen": 0.95, "glove": "#18181f",
		"kneePad": "#56607a", "chestW": 4.6, "hipW": 3.6, "mask": "#3a3f56", "maskGlow": "#ff3b4e", "collar": "#3a3f56",
	}
	var phase := 0.0; var next := 40.0
	## Sheet and texts, so the Sim Floor bosses can reuse Vosk's fight (SimBoss).
	var spr := "vosk"
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Enforcer Vosk", "hp": 240.0, "atk": 14.0, "def": 2.0, "xp": 140, "hw": 9.0, "h": 50.0, "boss": true, "knock": false, "drops": []})
		state = "dormant"
	## Openings: "stagger" (slammed a wall or got parried) takes double damage, "winded" and the
	## sword recovery take +25%. A stunned Vosk deals no contact damage.
	const STAGGER_T := 110
	const WINDED_T := 50
	var combo_rec := 30
	var swings_left := 0
	var combo_seen := false
	var desperate := false
	var double_volley := false
	func attack_boxes() -> Array:
		if state in ["stagger", "winded", "intro", "dormant"]: return []
		if state == "combo" and (st < 26 or st >= 34): return []
		if state == "charge" and st >= 34:
			# He runs low while charging: a well-timed jump clears him.
			return [C.box(x - hw, y - 36, hw * 2, 36)]
		var b := [box()]
		if state == "combo" and st >= 26 and st < 34: b.push_back(C.box(x if facing > 0 else x - 46, y - 46, 46, 34))
		return b
	func in_recovery() -> bool: return state == "combo" and st >= 34
	func parried(game) -> void:
		if state == "combo" and st >= 26 and st < 34 or state == "charge" and st >= 34:
			stagger(game, false)
	func stagger(game, slam: bool) -> void:
		state = "stagger"; st = 0
		vx = -facing * (1.5 if slam else 1.0); vy = -2
		game.audio.sfx("clang")
		if slam:
			game.fx.shake(4, 16); game.fx.debris(x + facing * 12, y - 30, 10)
		game.fx.num(x, y - h - 10, "STAGGERED", C.sodium)
	func wake(_game) -> void:
		if state == "dormant":
			state = "intro"; st = 0
	func update(game) -> void:
		tick(); st += 1
		var p = game.player
		var dx: float = p.x - x
		var angry := hp < max_hp * 0.5
		if state == "dormant":
			invuln = true; physics(game); return
		invuln = false
		if state == "intro":
			if st > 70:
				state = "walk"; st = 0
			physics(game); return
		if state == "walk":
			if not desperate and hp <= max_hp * 0.25:
				desperate = true; next = maxf(next, 36)
				game.fx.num(x, y - h - 10, "LAST STAND", C.sodium)
				game.audio.sfx("roar")
			if dx != 0: facing = C.sgn(dx)
			if ground:
				vx = facing * (0.85 if angry else 0.6); phase += 0.12
			next -= 1
			if next <= 0:
				var r := randf()
				var read := read_pattern()
				if read == "reach": go("charge")
				elif read == "inside" and absf(dx) >= 56: go("volley")
				elif absf(dx) < 56: go("combo")
				elif r < 0.5: go("charge")
				else: go("volley")
		elif state == "combo":
			vx = 0
			if st == 26:
				vx = facing * 2; game.audio.sfx("swipe"); game.fx.spark(x + facing * 40, y - 30, 8, C.cyan, 2.5)
			if st == 34:
				# Repeat the parryable swing without turning. Backing out ends the chain.
				if swings_left > 0 and dx * facing > 0 and absf(dx) < 56:
					swings_left -= 1
					st = 0 if desperate and swings_left == 0 else 6
					game.audio.sfx("charge")
				else:
					swings_left = 0
					combo_rec = 48 if desperate else 36
			if st > 34 and st % 5 == 0: game.fx.smoke(x + facing * 30, y - 12, 1, "#5a6278")
			if st > 34 + combo_rec: done(angry)
		elif state == "charge":
			if st < 34:
				vx = 0
				if st % 4 == 0: game.fx.spark(x + facing * 10, y - 30, 2, C.red, 1.2, 10)
				if st == 1: game.audio.sfx("charge")
			else:
				vx = facing * (4.2 if angry else 3.6)
				if st % 3 == 0: game.fx.smoke(x - facing * 6, y - 2, 1)
				if hitWall != 0 or wall_ahead(game, facing):
					stagger(game, true)
				elif st > 120 or (ground and ledge_ahead(game, facing)):
					# Missed: skids to a halt at the edge and has to catch his breath.
					state = "winded"; st = 0; vx = 0
					game.fx.smoke(x + facing * 8, y - 2, 4); game.audio.sfx("land")
		elif state == "stagger":
			vx *= 0.9
			if st % 9 == 0: game.fx.spark(x + C.rnd(-8, 8), y - h - 6, 3, C.sodium, 1.0, 14)
			if st > (STAGGER_T - 20 if angry else STAGGER_T): done(angry)
		elif state == "winded":
			vx = 0
			if st % 12 == 0: game.fx.smoke(x + facing * 4, y - 40, 1, "#5a6278")
			if st > WINDED_T: done(angry)
		elif state == "volley":
			vx = 0
			if st == 1: game.audio.sfx("charge")
			if double_volley and st == 31: game.audio.sfx("charge")
			if st == 30 or (double_volley and st == 46):
				for a in [-0.25, 0.0, 0.25]:
					Proj.fire(game, {"type": "bolt", "owner": "enemy", "x": x + facing * 22, "y": y - 40, "vx": cos(a) * 2.6 * facing, "vy": sin(a) * 2.6 + 0.5, "dmg": 12.0, "col": C.red, "w": 6.0, "h": 6.0, "life": 200})
			if st > 64:
				if desperate:
					state = "winded"; st = 0
				else: done(angry)
		var keep_vx := vx
		physics(game)
		if state == "charge" and st >= 34:
			if hitWall != 0 and state == "charge": stagger(game, true)
			else: vx = keep_vx
		if state == "walk" and hitWall != 0: facing = -facing
	func go(s: String) -> void:
		state = s; st = 0
		if s == "combo":
			swings_left = 2 if desperate else (1 if combo_seen else 0)
			combo_seen = true
		elif s == "volley":
			double_volley = hp < max_hp * 0.5
		var sd := C.sgn(g.player.x - x)
		if sd != 0: facing = sd
	func done(angry: bool) -> void:
		state = "walk"; st = 0; next = (30 + C.rnd(30)) if angry else (50 + C.rnd(40))
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if state == "charge" and st < 34 and C.sgn(src_x - x) == facing:
			game.audio.sfx("tink"); game.fx.spark(x + facing * 12, y - 30, 4, C.cyan); return false
		var mult := 2.0 if state == "stagger" else (1.25 if state == "winded" or in_recovery() else 1.0)
		return super(game, dmg * mult, src_x)
	func on_die(game) -> void:
		game.flags.enforcer_dead = true
		game.on_boss_defeated(self)
	func draw_sprite(ctx: Ctx, sx: float, sy: float) -> void:
		var an := "walk"; var i := CastSprite.loop_index(spr, "walk", phase)
		var v := "base"
		if state == "dormant":
			an = "dormant"; i = 0
		elif state == "intro":
			var k := minf(1.0, st / 50.0)
			if k < 0.2: an = "dormant"; i = 0
			else: an = "intro"; i = clampi(int((k - 0.2) / 0.8 * 4.0), 0, 3)
		elif state == "combo":
			an = "combo"; i = CastSprite.timed_index(spr, "combo", st)
			if st < 34: v = "hot"
			else:
				var c := clampf((st - 34) / float(combo_rec), 0, 1)
				v = "cool1" if c < 0.34 else ("cool2" if c < 0.67 else "cool3")
		elif state == "charge":
			if st < 34: an = "charge_wind"; i = 0; v = "charge"
			else: an = "charge"; i = (st / 4) % CastSprite.count(spr, "charge")
		elif state == "winded":
			an = "winded"; i = (st / 14) % 2
		elif state == "stagger":
			an = "stagger"; i = 0 if st < 24 else 1
		elif state == "volley":
			an = "volley"; i = CastSprite.timed_index(spr, "volley", st)
		CastSprite.draw(ctx, spr, Enemies.flash_v(self, v), an, i, sx, sy, facing)
		if v == "hot":
			var tp := CastSprite.pt(spr, an, i, "tip", Vector2(22, -54))
			ctx.glow(sx + facing * tp.x, sy + tp.y, C.cyan, 26, 0.6)
		var lp := CastSprite.pt(spr, an, i, "lamp", Vector2(10, -34))
		ctx.glow(sx + facing * lp.x, sy + lp.y, C.red if state == "charge" else C.magenta, 30 if state == "charge" and st < 34 else 10, 0.6 if state == "charge" else 0.35)
		if state == "stagger" or state == "winded":
			var n := 3 if state == "stagger" else 2
			for j in n:
				var an2 := t * 0.15 + j * TAU / n
				ctx.fill_rect(sx + cos(an2) * 12 - 1, sy - h - 10 + sin(an2) * 3 - 1, 2, 2, C.sodium if state == "stagger" else "#c4d2ea")
	func draw(ctx: Ctx, cam: Vector2, _game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		if CastSprite.has(spr):
			draw_sprite(ctx, sx, sy)
			return
		var p: Dictionary
		var s := sin(phase)
		var walk_p := Enemies.pz({"lean": 0.1, "aF": 0.6 - 0.3 * s, "eF": 0.7, "aB": 0.9, "eB": 1.4, "tF": 0.4 * s, "kF": 0.15 + 0.6 * maxf(0, cos(phase)), "tB": -0.4 * s, "kB": 0.15 + 0.6 * maxf(0, -cos(phase))})
		if state == "dormant" or state == "intro":
			var k := minf(1.0, st / 50.0) if state == "intro" else 0.0
			p = Rig.blend(Enemies.pz({"lean": 0.5, "head": 0.6, "aF": 0.2, "eF": 0.2, "aB": 0.2, "eB": 0.2, "tF": 1.4, "kF": 2.3, "tB": 0.1, "kB": 1.6}), walk_p, k)
		elif state == "combo":
			if st < 26: p = Enemies.pz({"lean": -0.15, "aF": -2.7, "eF": -0.5, "aB": 1.1, "eB": 1.4, "tF": 0.4, "kF": 0.2, "tB": -0.4, "kB": 0.1})
			else: p = Enemies.pz({"lean": 0.3, "aF": 1.4, "eF": 0.1, "aB": 0.6, "eB": 1.2, "tF": 0.7, "kF": 0.5, "tB": -0.5, "kB": 0.1})
		elif state == "charge":
			if st < 34: p = Enemies.pz({"lean": 0.55, "head": -0.4, "aF": 0.4, "eF": 1.2, "aB": 1.5, "eB": 0.4, "tF": 0.9, "kF": 1.3, "tB": -0.4, "kB": 0.7})
			else: p = Enemies.pz({"lean": 0.5, "head": -0.4, "aF": -0.4, "eF": 1.0, "aB": 1.5, "eB": 0.3, "tF": 0.8 * sin(st * 0.5), "kF": 0.8, "tB": -0.8 * sin(st * 0.5), "kB": 0.8})
		elif state == "winded":
			p = Enemies.pz({"lean": 0.6, "head": 0.3, "aF": 0.5, "eF": 0.4, "aB": 0.4, "eB": 0.4, "tF": 0.8, "kF": 1.0, "tB": -0.2, "kB": 0.6})
		elif state == "stagger":
			p = Enemies.pz({"lean": -0.4, "head": -0.5, "aF": 1.8, "eF": 0.6, "aB": 2.0, "eB": 0.6, "tF": 0.6, "kF": 0.9, "tB": -0.2, "kB": 0.6})
		elif state == "volley":
			p = Enemies.pz({"lean": -0.05, "aF": 0.5, "eF": 0.6, "aB": 2.0, "eB": 0.1, "tF": 0.4, "kF": 0.2, "tB": -0.4, "kB": 0.1})
		else:
			p = walk_p
		var charging := state == "combo" and st < 26
		var hot := charging or (state == "combo" and st < 34)
		var cooling := in_recovery()
		var blade: Color = Color.WHITE if hot else (Color("#ff9a3c").lerp(Color("#5a6278"), clampf((st - 34) / float(combo_rec), 0, 1)) if cooling else C.cyan)
		var shield_col := "#ffffff" if flash % 4 > 1 else "#3a3f56"
		var shield_lamp: Color = C.red if state == "charge" else C.magD
		var mid_fn := func(c: Ctx, J: Dictionary) -> void:
				var hh: Vector2 = J.ab.ha
				c.save(); c.translate(hh.x + 3, hh.y - 4)
				Rig.poly(c, [Vector2(-3, -14), Vector2(6, -15), Vector2(7, 10), Vector2(1, 16), Vector2(-4, 10)], shield_col)
				c.fill_rect(-2, -12, 1, 20, "#5a6278")
				c.fill_rect(1, -6, 3, 8, shield_lamp); c.fill_rect(0, -3, 5, 2)
				c.restore()
		var front_fn := func(c: Ctx, J: Dictionary) -> void:
				var hh: Vector2 = J.af.ha
				var el: Vector2 = J.af.el
				var a := atan2(hh.y - el.y, hh.x - el.x)
				c.save(); c.translate(hh.x, hh.y); c.rotate(a)
				c.fill_rect(-2, -2, 22, 4, "#07040d")
				c.fill_rect(-1, -1, 6, 2, "#4a5068")
				c.fill_rect(5, -1, 14, 2, blade)
				c.restore()
		Rig.draw_human(ctx, sx, sy, facing, p, flash_style(STYLE), {"sway": vx * 1.5, "mid": mid_fn, "front": front_fn})
		if hot: ctx.glow(sx + facing * 22, sy - 54, C.cyan, 26, 0.6)
		if state == "charge" and st < 34:
			ctx.glow(sx + facing * 12, sy - 34, C.red, 30, 0.6)
		if state == "stagger" or state == "winded":
			# Dazed sparks circling his helmet.
			var n := 3 if state == "stagger" else 2
			for i in n:
				var an := t * 0.15 + i * TAU / n
				ctx.fill_rect(sx + cos(an) * 10 - 1, sy - h - 6 + sin(an) * 3 - 1, 2, 2, C.sodium if state == "stagger" else "#c4d2ea")

# ================================================================ choirmaster
# ================================================================== sim bosses
## Sim Floor bosses. Both run on the Enforcer base (dormant/intro/stagger plumbing, cast sheet) but have their
## own movesets. Spec: sprite, bossName, hp, flag. Hazards ("haz") are boxes the boss owns (wrench, whip, slam).
class SimBoss extends Enforcer:
	var haz: Array = []
	var angry := false
	func _init(game, o: Dictionary) -> void:
		super(game, o)
		spr = String(o.get("sprite", "simsuper"))
		name = String(o.get("bossName", "Sim Super"))
		hp = float(o.get("hp", 200)); max_hp = hp
	func on_die(game) -> void:
		haz.clear()
		var f = spec.get("flag")
		if f != null: game.flags[String(f)] = true
		game.on_boss_defeated(self)
	## open: no contact damage (stunned / stuck / recovering)
	func body_safe() -> bool: return state in ["stagger", "winded", "intro", "dormant", "stuck", "guard", "glitch"]
	func attack_boxes() -> Array:
		var b: Array = [] if body_safe() else [box()]
		for hz in haz:
			if hz.get("on", true): b.push_back(C.box(float(hz.x) - float(hz.w) / 2, float(hz.y) - float(hz.h) / 2, float(hz.w), float(hz.h)))
		return b
	func in_recovery() -> bool: return false
	func intro_update(game) -> bool:
		if state == "dormant":
			invuln = true; physics(game); return true
		invuln = false
		if state == "intro":
			if st > 70:
				state = "walk"; st = 0
			physics(game); return true
		return false
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		super(ctx, cam, game)
		draw_haz(ctx, cam)
	func draw_haz(_ctx: Ctx, _cam: Vector2) -> void: pass

# ---------------------------------------------------------------- Charlez Kerambrun
## Floor 5 boss in the Boardroom: the Chair of the Board. Two phases on one health bar each.
## Phase 1, on foot (Tobin's height): keeps her distance and fights with her cane.
##  thrust  - rapier lunge at chest height (~44 px); parried = stagger, recovery = +25%
##  gavel   - cane raised, rapped on the floor: crimson shockwaves both ways (jump)
##  dismiss - a flick of the glove: a fan of gold severance contracts
##  guard   - blocks front hits with the cane while walking, then counters with a thrust; backsteps when crowded
## At zero she calls her mobility frame down through the ceiling and climbs in.
## Phase 2, the frame (2x Tobin): slow and heavy, every attack telegraphed.
##  beam  - palm emitter aimed at the floor ahead, the burn rakes outward along the floor (jump it, or stand under the arm)
##  slam  - both fists into the floor: shockwaves both ways, ceiling debris over Tobin when angry; fists stuck = +25%
##  sweep - low backhand across the floor in front of her (jump); parried = stagger
##  leap  - crouches, jumps at Tobin, lands with a small shockwave, then the canopy vents open: double damage
class Charlez extends SimBoss:
	var double_gavel := false
	const HP1 := 300.0
	const HP2 := 440.0
	var phase2 := false
	var rec := 30
	var drop_y := 0.0
	var tx := 0.0
	var step_ph := 0
	func _init(game, o: Dictionary) -> void:
		super(game, o)
		spr = "charlez"; name = "Charlez Kerambrun"
		hp = HP1; max_hp = HP1; xp = 600; atk = 19.0
		hw = 6.0; h = 40.0
	func body_safe() -> bool: return true
	func attack_boxes() -> Array:
		var b: Array = []
		if phase2 and state in ["walk", "leap"]: b.push_back(box())
		if state == "thrust" and st >= 24 and st < 31:
			b.push_back(C.box(x if facing > 0 else x - 46, y - 32, 46, 8))
		if state == "sweep" and st >= 20 and st < 30:
			b.push_back(C.box(x if facing > 0 else x - 62, y - 20, 62, 20))
		for hz in haz:
			if hz.get("on", true): b.push_back(C.box(float(hz.x) - float(hz.w) / 2, float(hz.y) - float(hz.h) / 2, float(hz.w), float(hz.h)))
		return b
	func in_recovery() -> bool:
		return state == "thrust" and st >= 31 or state == "stuck" or state == "sweep" and st >= 30
	func parried(game) -> void:
		if state == "thrust" and st >= 24 and st < 31 or state == "sweep" and st >= 20 and st < 30: stagger(game, false)
	func update(game) -> void:
		tick(); st += 1
		if intro_update(game): return
		if state == "defeat":
			if st % 6 == 0: game.fx.explode(x + C.rnd(-22, 22), y - C.rnd(14, 80), "#f4cc5a" if randf() < 0.6 else "#ff2c44", 0.8)
			if st % 11 == 0: game.audio.sfx("explode"); game.fx.shake(3, 8)
			if st % 4 == 0: game.fx.smoke(x + C.rnd(-16, 16), y - C.rnd(30, 70), 1, "#3a2a2a")
			if st > 120:
				game.fx.explode(x, y - 44, "#f4cc5a", 3.5); game.fx.shake(7, 34)
				game.fx.flash = 20; game.fx.flash_col = Color.WHITE
				super.die(game)
			physics(game); return
		var p = game.player
		var dx: float = p.x - x
		angry = hp < max_hp * 0.5
		update_haz(game)
		if phase2: update_frame(game, p, dx)
		else: update_chair(game, p, dx)
		var keep := vx
		physics(game)
		if state == "backstep" and not ground: vx = keep
		if state == "leap" and st > 24 and not ground: vx = keep

	# ------------------------------------------------------------ phase 1
	func update_chair(game, p, dx: float) -> void:
		if state == "walk":
			if dx != 0: facing = C.sgn(dx)
			var ad := absf(dx)
			if ground:
				if ad > 100: vx = facing * (0.75 if angry else 0.55); phase += 0.09
				elif ad < 54: vx = -facing * 0.45; phase -= 0.09
			next -= 1
			if next <= 0:
				var r := randf()
				var read := read_pattern()
				if read == "inside" and ad < 60: go("backstep")
				elif read == "reach": go("gavel")
				elif ad < 40 and r < 0.45: go("backstep")
				elif ad < 70: go("thrust")
				elif r < 0.5: go("gavel")
				else: go("dismiss")
		elif state == "thrust":
			vx = 0.0
			if st < 24 and st % 4 == 0: game.fx.spark(x + facing * 6, y - 30, 1, "#f4cc5a", 0.6, 8)
			if st == 24:
				vx = facing * 2.6; game.audio.sfx("swipe"); game.fx.spark(x + facing * 44, y - 28, 6, "#ff2c44", 2.2)
			if st == 31: rec = 28 if angry else 34
			if st > 31 + rec: done(angry)
		elif state == "gavel":
			vx = 0.0
			if st == 1:
				double_gavel = angry
				game.audio.sfx("charge")
			if st < 30 and st % 3 == 0: game.fx.spark(x + facing * 4, y - 52, 2, "#ff2c44", 1.0, 10)
			if double_gavel and st == 38: game.audio.sfx("charge")
			if double_gavel and st > 30 and st < 52 and st % 3 == 0: game.fx.spark(x + facing * 4, y - 52, 2, "#ff2c44", 1.0, 10)
			if st == 30 or (double_gavel and st == 52):
				game.audio.sfx("slam"); game.fx.shake(3, 10); game.fx.spark(x + facing * 8, y - 2, 10, "#ff2c44", 2.0)
				for d in [-1, 1]:
					Proj.fire(game, {"type": "shock", "owner": "enemy", "x": x + d * 10, "y": y - 6, "vx": d * (2.8 if angry else 2.3), "w": 10.0, "h": 12.0, "dmg": 12.0, "col": "#ff2c44", "life": 220})
			if st > (66 if double_gavel else 48): done(angry)
		elif state == "dismiss":
			vx = 0.0
			if st == 1: game.audio.sfx("charge")
			if st == 22:
				var fan := [-0.3, -0.1, 0.1, 0.3] if angry else [-0.22, 0.0, 0.22]
				for a in fan:
					Proj.fire(game, {"type": "bolt", "owner": "enemy", "x": x + facing * 12, "y": y - 28, "vx": cos(a) * 2.4 * facing, "vy": sin(a) * 2.4, "dmg": 11.0, "col": "#f4cc5a", "w": 6.0, "h": 6.0, "life": 200})
			if st > 40: done(angry)
		elif state == "guard":
			vx = 0.0
			if st > 14: go("thrust"); st = 12
		elif state == "backstep":
			if st == 1:
				vx = -facing * 2.8; vy = -2.6; ground = false; game.audio.sfx("swipe")
			elif ground and st > 6:
				if angry and absf(dx) < 68: go("thrust")
				else: done(angry)
		elif state == "stagger":
			vx *= 0.9
			if st > (STAGGER_T - 20 if angry else STAGGER_T): done(angry)
		elif state == "winded":
			vx = 0.0
			if st > WINDED_T: done(angry)
		elif state == "summon":
			vx = 0.0; invuln = true
			if st == 1:
				game.audio.music(null); game.audio.sfx("charge"); haz.clear()
				game.fx.show_banner("SHE WON'T STAY DOWN", "", "#f4cc5a", 90)
			if st == 40: drop_y = -260.0; game.audio.sfx("charge")
			if st > 40: drop_y = minf(0.0, drop_y + 9.0)
			if st > 40 and drop_y >= 0.0 and not phase2: enter_frame(game, p)
	func enter_frame(game, p) -> void:
		phase2 = true; spr = "charlez_frame"
		hw = 15.0; h = 74.0; atk = 22.0
		hp = HP2; max_hp = HP2
		state = "boot"; st = 0; vx = 0.0
		game.fx.shake(7, 26); game.fx.debris(x, y - 4, 18); game.fx.debris(x, y - 140, 12)
		game.audio.sfx("slam"); game.audio.sfx("explode")
		if absf(p.x - x) < 34:
			var sd := C.sgn(p.x - x)
			p.vx = (sd if sd != 0 else 1) * 3.2; p.vy = -2.5
		game.fx.show_banner("CHARLEZ KERAMBRUN", "EXECUTIVE MOBILITY FRAME", "#f4cc5a", 150)
		game.audio.music("f5_frame")

	# ------------------------------------------------------------ phase 2
	func update_frame(game, p, dx: float) -> void:
		if state == "boot":
			vx = 0.0; invuln = st < 50
			if st == 20: game.audio.sfx("clunk")
			if st > 60:
				done(angry)
		elif state == "walk":
			if dx != 0: facing = C.sgn(dx)
			if ground: vx = facing * (0.6 if angry else 0.45); phase += 0.07
			var s := int(floor(phase / PI))
			if s != step_ph:
				step_ph = s; game.fx.shake(1, 4); game.audio.sfx("land"); game.fx.smoke(x + facing * 8, y - 2, 2)
			next -= 1
			if next <= 0:
				var r := randf()
				var ad := absf(dx)
				var read := read_pattern()
				if read == "reach": go("leap")
				elif read == "inside" and ad < 64: go("sweep")
				elif ad < 64: go("sweep" if r < 0.55 else "slam")
				elif r < 0.4: go("beam")
				elif r < 0.75: go("leap")
				else: go("slam")
		elif state == "beam":
			vx = 0.0
			if st == 1: game.audio.sfx("charge")
			if st == 40:
				game.audio.sfx("shot"); game.fx.shake(2, 30)
				haz.push_back({"kind": "beam", "x": x, "y": y - 5, "w": 14.0, "h": 10.0, "d": 40.0, "t": 0, "on": true})
			if st > 40 and st % 3 == 0: game.fx.spark(x + facing * 30, y - 44, 1, "#ff2c44", 1.0, 8)
			if st > 82: done(angry)
		elif state == "slam":
			vx = 0.0
			if st == 1: game.audio.sfx("charge")
			if st < 34 and st % 4 == 0: game.fx.spark(x + C.rnd(-12, 12), y - 96, 2, "#f4cc5a", 1.0, 10)
			if st == 34:
				game.audio.sfx("slam"); game.fx.shake(6, 20); game.fx.debris(x + facing * 22, y - 2, 14)
				for d in [-1, 1]:
					Proj.fire(game, {"type": "shock", "owner": "enemy", "x": x + d * 26, "y": y - 7, "vx": d * (3.2 if angry else 2.7), "w": 12.0, "h": 14.0, "dmg": 15.0, "col": "#ff2c44", "life": 220})
				if angry:
					for k in 3:
						haz.push_back({"kind": "rock", "x": clampf(p.x + (k - 1) * 46 + C.rnd(-6, 6), 40, game.room.pw - 40), "y": 34.0, "w": 10.0, "h": 10.0, "vy": 0.0, "t": -18 - k * 10, "on": false})
				state = "stuck"; st = 0
		elif state == "stuck":
			vx = 0.0
			if st % 10 == 0: game.fx.spark(x + facing * 24, y - 4, 2, C.sodium, 1.0, 12)
			if st > (40 if angry else 56): game.audio.sfx("clunk"); done(angry)
		elif state == "sweep":
			vx = 0.0
			if st == 1: game.audio.sfx("charge")
			if st == 20: game.audio.sfx("swipe"); vx = facing * 1.5; game.fx.smoke(x + facing * 40, y - 2, 4)
			if st > 58:
				# Retreating out of the sweep invites a fully wound-up leap.
				if angry and absf(dx) > 96: go("leap")
				else: done(angry)
		elif state == "leap":
			if st < 24:
				vx = 0.0
				if st == 1: game.audio.sfx("charge"); tx = clampf(p.x, 48, game.room.pw - 48)
				if st % 4 == 0: game.fx.smoke(x + C.rnd(-14, 14), y - 2, 1)
			elif st == 24:
				vy = -6.0; ground = false
				vx = clampf((tx - x) / 58.0, -3.2, 3.2)
				game.audio.sfx("shot")
			elif ground and st > 30:
				vx = 0.0
				game.audio.sfx("slam"); game.fx.shake(7, 22); game.fx.debris(x, y - 2, 16)
				for d in [-1, 1]:
					Proj.fire(game, {"type": "shock", "owner": "enemy", "x": x + d * 24, "y": y - 6, "vx": d * 2.2, "w": 10.0, "h": 10.0, "dmg": 12.0, "col": "#f4cc5a", "life": 80})
				state = "vent"; st = 0; game.audio.sfx("teleport")
		elif state == "vent":
			vx = 0.0
			if st % 6 == 0: game.fx.smoke(x - facing * 10, y - 78, 1, "#c8c0b0")
			if st > (70 if angry else 95): game.audio.sfx("clunk"); done(angry)
		elif state == "stagger":
			vx *= 0.85
			if st > (STAGGER_T - 20 if angry else STAGGER_T): done(angry)

	func update_haz(game) -> void:
		for hz in haz.duplicate():
			hz.t += 1
			if hz.kind == "beam":
				hz.d = minf(260.0, float(hz.d) + 6.5)
				hz.x = x + facing * float(hz.d)
				if game.room.solid(int(floor(float(hz.x) / C.TS)), int(floor((y - 8) / C.TS))): hz.d -= 6.5
				if hz.t % 2 == 0: game.fx.spark(float(hz.x), y - 3, 2, "#ff2c44", 1.4, 10)
				if hz.t > 40 or state != "beam": haz.erase(hz)
			elif hz.kind == "rock":
				if hz.t < 0: continue
				hz.on = true
				hz.vy = minf(float(hz.vy) + 0.25, 5.0); hz.y += hz.vy
				if float(hz.y) > y - 6:
					game.fx.debris(float(hz.x), y - 4, 6); game.audio.sfx("clang"); haz.erase(hz)

	func take_hit(game, dmg: float, src_x: float) -> bool:
		if invuln or state in ["summon", "boot"]: return false
		var front := C.sgn(src_x - x) == facing
		if not phase2:
			if front and (state == "guard" or state == "walk" and randf() < (0.5 if angry else 0.35)):
				game.audio.sfx("tink"); game.fx.spark(x + facing * 8, y - 28, 4, "#f4cc5a")
				if state == "walk": go("guard")
				return false
			var m1 := 2.0 if state == "stagger" else (1.25 if in_recovery() or state == "winded" else 1.0)
			return _hit(game, dmg * m1, src_x)
		var m2 := 2.0 if state in ["vent", "stagger"] else (1.25 if in_recovery() else 0.85)
		return _hit(game, dmg * m2, src_x)
	func _hit(game, dmg: float, src_x: float) -> bool:
		if dead: return false
		var d := maxi(1, int(roundf(dmg * (0.9 + randf() * 0.2) - def)))
		hp -= d; flash = 10
		var hy := y - (60.0 if phase2 and state == "vent" else h * 0.6)
		game.fx.num(x, y - h - 4, d, "#ffffff")
		game.fx.spark(x, hy, 5, "#f4cc5a" if phase2 else "#ff2c44", 1.8, 14)
		game.audio.sfx("hitMetal" if phase2 and state != "vent" else "hit"); game.hitstop = maxi(game.hitstop, 2); game.see_enemy(self)
		if hp <= 0:
			if not phase2:
				hp = 1; state = "summon"; st = 0; vx = 0.0; flash = 0
			else: die(game)
		return true
	func die(game) -> void:
		if state == "defeat": return
		hp = 0; state = "defeat"; st = 0; vx = 0; invuln = true
		haz.clear()
		game.audio.sfx("collapse"); game.fx.shake(5, 30)
	func on_die(game) -> void:
		haz.clear()
		game.flags.charlez_dead = true
		game.on_boss_defeated(self)

	# ------------------------------------------------------------ drawing
	func draw_sprite(ctx: Ctx, sx: float, sy: float) -> void:
		var an := "walk"; var i := CastSprite.loop_index(spr, "walk", phase); var v := "base"
		if state == "dormant": an = "dormant"; i = 0
		elif state == "intro":
			var k := minf(1.0, st / 50.0)
			if k < 0.2: an = "dormant"; i = 0
			else: an = "intro"; i = clampi(int((k - 0.2) / 0.8 * 4.0), 0, 3)
		elif state == "walk" and not phase2 and absf(vx) < 0.05: an = "idle"; i = (t / 20) % 2
		elif state == "thrust": an = "thrust"; i = CastSprite.timed_index(spr, "thrust", st); v = "charge" if st < 24 and st % 6 < 3 else "base"
		elif state == "gavel": an = "gavel"; i = CastSprite.timed_index(spr, "gavel", st if st < 40 else 30 + (st - 40) % 22)
		elif state == "dismiss": an = "dismiss"; i = CastSprite.timed_index(spr, "dismiss", st)
		elif state == "guard": an = "guard"; i = 0
		elif state == "backstep": an = "backstep"; i = 0
		elif state == "winded": an = "winded"; i = (st / 14) % 2
		elif state == "stagger": an = "stagger"; i = 0 if st < 24 else 1
		elif state == "summon": an = "summon"; i = mini(st / 12, 2)
		elif state == "boot": an = "boot"; i = clampi(st / 14, 0, 3)
		elif state == "beam": an = "beam"; i = CastSprite.timed_index(spr, "beam", st); v = "hot" if st > 28 else "base"
		elif state == "slam": an = "slam"; i = CastSprite.timed_index(spr, "slam", st)
		elif state == "stuck": an = "slam"; i = 3
		elif state == "sweep": an = "sweep"; i = CastSprite.timed_index(spr, "sweep", st)
		elif state == "leap": an = "leap"; i = 0 if st < 24 else (1 if not ground else 2)
		elif state == "vent": an = "vent"; i = (st / 12) % 2
		elif state == "defeat": an = "stagger"; i = (st / 8) % 2; v = "hot" if (st >> 2) % 2 else "base"
		if state == "summon" and drop_y > -259.0:
			# the frame drops through the ceiling onto her
			CastSprite.draw(ctx, "charlez_frame", "base", "dormant", 0, sx, sy + drop_y, facing)
		CastSprite.draw(ctx, spr, Enemies.flash_v(self, v), an, i, sx, sy, facing)
		if not phase2:
			var tp := CastSprite.pt(spr, an, i, "tip", Vector2(14, -2))
			var ip := CastSprite.pt(spr, an, i, "implant", Vector2(-2, -38))
			ctx.glow(sx + facing * ip.x, sy + ip.y, "#ff9c1e", 6, 0.5)
			if state == "thrust" and st < 24 or state == "gavel" and st < 30:
				ctx.glow(sx + facing * tp.x, sy + tp.y, "#ff2c44", 14, 0.7)
			if state == "dismiss" and st < 22:
				var hp_ := CastSprite.pt(spr, an, i, "hand", Vector2(-6, -24))
				ctx.glow(sx + facing * hp_.x, sy + hp_.y, "#f4cc5a", 12, 0.6)
		else:
			var pp := CastSprite.pt(spr, an, i, "palm", Vector2(30, -50))
			var cp := CastSprite.pt(spr, an, i, "core", Vector2(8, -44))
			ctx.glow(sx + facing * cp.x, sy + cp.y, "#f4cc5a", 10, 0.35)
			if state == "beam":
				ctx.glow(sx + facing * pp.x, sy + pp.y, "#ff2c44", 10 + mini(st, 40) * 0.5, 0.8)
			if state == "vent":
				var hp2 := CastSprite.pt(spr, an, i, "head", Vector2(4, -72))
				ctx.glow(sx + facing * hp2.x, sy + hp2.y, "#ff9c1e", 16, 0.4 + 0.2 * float((st >> 3) % 2))
		if state == "stagger" or state == "winded" or state == "stuck":
			for j in 3:
				var an2 := t * 0.15 + j * TAU / 3
				ctx.fill_rect(sx + cos(an2) * 12 - 1, sy - h - 8 + sin(an2) * 3 - 1, 2, 2, C.sodium)
	func draw_haz(ctx: Ctx, cam: Vector2) -> void:
		for hz in haz:
			var px := roundf(float(hz.x) - cam.x); var py := roundf(float(hz.y) - cam.y)
			if hz.kind == "beam":
				var pp := CastSprite.pt(spr, "beam", 2, "palm", Vector2(30, -50))
				var ox := x - cam.x + facing * pp.x; var oy := y - cam.y + pp.y
				ctx.line(ox, oy, px, py + 3, C.rgba("#ff2c44", 0.55), 6)
				ctx.line(ox, oy, px, py + 3, Color.WHITE, 2)
				ctx.glow(px, py + 2, "#ff2c44", 22, 0.9)
				ctx.fill_rect(px - 7, py - 2, 14, 7, C.rgba("#ffb0b8", 0.8))
			elif hz.kind == "rock" and int(hz.t) >= 0:
				ctx.fill_rect(px - 5, py - 5, 10, 10, "#1a1820")
				ctx.fill_rect(px - 4, py - 4, 8, 3, "#a8781a")
				ctx.fill_rect(px - 3, py + 1, 3, 3, "#46465a")

# ---------------------------------------------------------------- Sim Super
## The block superintendent, glitched into an enforcer. A torn-off door is his shield: it blocks hits from the
## front while he walks. Openings: while his wrench is out (thrown) he can't raise the door; after a floor
## smash the wrench sticks and he takes double damage; a shove into a wall (or parried) staggers him.
##  throw - the glowing wrench spins out low along the floor and comes back (jump it, both ways)
##  slam  - wrench swung overhead into the floor: shockwaves run both ways (jump); it sticks there (double damage)
##  shove - close range: door-first shove; hits a wall = stagger
##  glitch step (under half health) - flickers out and reappears behind Tobin, straight into a shove
class SimSuper extends SimBoss:
	var wrench_out := false
	var gx := 0.0
	func _init(game, o: Dictionary) -> void:
		super(game, o)
		atk = 13.0
	func update(game) -> void:
		tick(); st += 1
		if intro_update(game): return
		var p = game.player
		var dx: float = p.x - x
		angry = hp < max_hp * 0.5
		update_wrench(game)
		if state == "walk":
			if dx != 0: facing = C.sgn(dx)
			if ground: vx = facing * (0.7 if angry else 0.5); phase += 0.1
			next -= 1
			if next <= 0 and not wrench_out:
				var r := randf()
				var read := read_pattern()
				if read == "reach": go("throw")
				elif read == "inside": go("slam")
				elif angry and r < 0.3: go("glitch")
				elif absf(dx) < 60: go("shove")
				elif r < 0.6: go("throw")
				else: go("slam")
		elif state == "throw":
			vx = 0
			if st == 1: game.audio.sfx("charge")
			if st == 28:
				wrench_out = true; game.audio.sfx("shot")
				haz.push_back({"kind": "wrench", "x": x + facing * 16, "y": y - 9, "w": 12.0, "h": 12.0, "vx": facing * (4.2 if angry else 3.6), "t": 0, "home": false})
			if st > 44: done(angry)
		elif state == "slam":
			vx = 0
			if st == 1: game.audio.sfx("charge")
			if st < 30 and st % 4 == 0: game.fx.spark(x + facing * 12, y - 60, 2, C.magenta, 1.2, 10)
			if st == 30:
				game.audio.sfx("slam"); game.fx.shake(5, 18); game.fx.debris(x + facing * 18, y - 2, 12)
				for d in [-1, 1]:
					Proj.fire(game, {"type": "shock", "owner": "enemy", "x": x + d * 20, "y": y - 6, "vx": d * (3.0 if angry else 2.5), "w": 10.0, "h": 12.0, "dmg": 13.0, "col": C.magenta, "life": 200})
				state = "stuck"; st = 0
		elif state == "stuck":
			vx = 0
			if st % 10 == 0: game.fx.spark(x + facing * 18, y - 4, 2, C.sodium, 1.0, 12)
			if st > (55 if angry else 75):
				game.audio.sfx("clunk"); done(angry)
		elif state == "shove":
			if st < 22:
				vx = 0
				if st == 1: game.audio.sfx("charge")
			else:
				vx = facing * (3.4 if angry else 3.0)
				if st % 3 == 0: game.fx.smoke(x - facing * 6, y - 2, 1)
				if hitWall != 0 or wall_ahead(game, facing):
					stagger(game, true)
				elif st > 52 or (ground and ledge_ahead(game, facing)):
					state = "winded"; st = 0; vx = 0
		elif state == "glitch":
			vx = 0
			if st == 1:
				invuln = true; game.audio.sfx("teleport")
				var side: float = -1.0 if float(p.facing) > 0 else 1.0
				gx = clampf(p.x + side * 40, 16, game.room.pw - 16)
			if st < 24: invuln = true
			if st == 24:
				x = gx; invuln = false; game.fx.spark(x, y - 30, 10, C.magenta, 2.4, 16)
				go("shove")
		elif state == "stagger":
			vx *= 0.9
			if st > (STAGGER_T - 20 if angry else STAGGER_T): done(angry)
		elif state == "winded":
			vx = 0
			if st > WINDED_T: done(angry)
		var keep := vx
		physics(game)
		if state == "shove" and st >= 22:
			if hitWall != 0: stagger(game, true)
			else: vx = keep
		if state == "walk" and hitWall != 0: facing = -facing
	func update_wrench(game) -> void:
		for hz in haz.duplicate():
			if hz.kind != "wrench": continue
			hz.t += 1
			if not hz.home:
				hz.vx *= 0.975
				if absf(hz.vx) < 0.6 or game.room.solid(int(floor((hz.x + hz.vx * 3) / C.TS)), int(floor(hz.y / C.TS))):
					hz.home = true
					game.fx.spark(hz.x, hz.y, 6, C.sodium, 1.4, 12)
					game.audio.sfx("tink")
			else:
				var d: float = x - hz.x
				hz.vx = clampf(hz.vx + C.sgn(d) * 0.18, -4.0, 4.0)
				if absf(d) < 10 or hz.t > 260:
					haz.erase(hz); wrench_out = false; game.audio.sfx("clunk")
					if state == "walk":
						if angry and absf(game.player.x - x) < 64: go("slam")
						else: go("winded")
					continue
			hz.x += hz.vx
			if hz.t % 6 == 0: game.audio.sfx("disc")
	func parried(game) -> void:
		if state == "shove" and st >= 22: stagger(game, false)
	func take_hit(game, dmg: float, src_x: float) -> bool:
		var front := C.sgn(src_x - x) == facing
		if front and not wrench_out and state in ["walk", "throw", "shove"] and not (state == "shove" and st >= 22):
			game.audio.sfx("tink"); game.fx.spark(x + facing * 14, y - 30, 4, C.cyan); return false
		var mult := 2.0 if state in ["stagger", "stuck"] else (1.5 if wrench_out else (1.25 if state == "winded" else 1.0))
		return _hit(game, dmg * mult, src_x)
	func _hit(game, dmg: float, src_x: float) -> bool:
		if dead or invuln: return false
		var d := maxi(1, int(roundf(dmg * (0.9 + randf() * 0.2) - def)))
		hp -= d; flash = 10
		game.fx.num(x, y - h - 4, d, "#ffffff"); game.fx.spark(x, y - h / 2, 5, C.magenta, 1.8, 14)
		game.audio.sfx("hit"); game.hitstop = maxi(game.hitstop, 2); game.see_enemy(self)
		if hp <= 0: die(game)
		return true
	func draw_sprite(ctx: Ctx, sx: float, sy: float) -> void:
		var wa := "walk_empty" if wrench_out and CastSprite.count(spr, "walk_empty") > 0 else "walk"
		var an := wa; var i := CastSprite.loop_index(spr, wa, phase); var v := "base"
		if state == "dormant": an = "dormant"; i = 0
		elif state == "intro":
			var k := minf(1.0, st / 50.0)
			if k < 0.2: an = "dormant"; i = 0
			else: an = "intro"; i = clampi(int((k - 0.2) / 0.8 * 4.0), 0, 3)
		elif state == "throw": an = "throw"; i = CastSprite.timed_index(spr, "throw", st)
		elif state == "slam":
			an = "combo"; i = 1 if st < 30 else 3; v = "hot" if st > 18 else "base"
		elif state == "stuck":
			an = "combo"; i = 4; var c := clampf(st / 70.0, 0, 1); v = "cool1" if c < 0.34 else ("cool2" if c < 0.67 else "cool3")
		elif state == "shove":
			if st < 22: an = "charge_wind"; i = 0; v = "charge"
			else: an = "charge"; i = (st / 4) % CastSprite.count(spr, "charge")
		elif state == "glitch":
			if st < 24 and st % 4 < 2: return
			an = "charge_wind"; i = 0
		elif state == "winded": an = "winded"; i = (st / 14) % 2
		elif state == "stagger": an = "stagger"; i = 0 if st < 24 else 1
		CastSprite.draw(ctx, spr, Enemies.flash_v(self, v), an, i, sx, sy, facing)
		var lp := CastSprite.pt(spr, an, i, "lamp", Vector2(10, -34))
		ctx.glow(sx + facing * lp.x, sy + lp.y, C.magenta, 10, 0.35)
		if state == "stagger" or state == "winded" or state == "stuck":
			for j in 3:
				var an2 := t * 0.15 + j * TAU / 3
				ctx.fill_rect(sx + cos(an2) * 12 - 1, sy - h - 10 + sin(an2) * 3 - 1, 2, 2, C.sodium)
	func draw_haz(ctx: Ctx, cam: Vector2) -> void:
		for hz in haz:
			if hz.kind != "wrench": continue
			var px: float = roundf(float(hz.x) - cam.x); var py: float = roundf(float(hz.y) - cam.y)
			var a: float = float(hz.t) * 0.55
			var dx := cos(a) * 7.0; var dy := sin(a) * 7.0
			ctx.line(px - dx, py - dy, px + dx, py + dy, "#4a5068", 3)
			ctx.line(px - dx, py - dy, px + dx, py + dy, "#9aa8c4", 1)
			ctx.fill_rect(px + dx - 2, py + dy - 2, 4, 4, C.magenta)
			ctx.glow(px + dx, py + dy, C.magenta, 12, 0.6)

# ---------------------------------------------------------------- the Construct
## Wears Zaeden's face and fights like him: an old squadmate who learned the same whip Tobin uses.
## Keeps its distance, lashes from range, blocks hits from the front and counters, dashes, dives.
## Openings: after a lash (recovery, +25%), after a dive lands (winded); a parried lash or dive staggers it
## (double damage). Hitting it from behind is never blocked.
##  lash   - hard-light whip, ~72 px reach at chest height
##  guard  - blocks a front hit, then snaps a quick counter-lash
##  dash   - backsteps when crowded; under half health it also dashes THROUGH Tobin and lashes from behind
##  dive   - jumps in and whips down at an angle, like Tobin's air whip
##  kick / cut - chambered front kick and short saber strike, both punishable
##  burst  - plant, draw, aim, fire; a second shot below half health
class Construct extends SimBoss:
	var aim := Vector2.ZERO
	var prior_attack := ""
	var recoil := 0
	func select_move(distance: float, read: String) -> String:
		if distance <= 31:
			return "kick" if prior_attack != "kick" else ("through" if angry else "dash")
		if distance <= 52 and prior_attack != "cut": return "cut"
		if distance > REACH + 4:
			return "burst" if prior_attack != "burst" else "dive"
		if read == "reach" and prior_attack != "dive": return "dive"
		if read == "inside": return "through" if angry else "dash"
		if prior_attack != "lash": return "lash"
		return "dive" if distance < 54 or randf() < .45 else "burst"

	var follow_lash := false
	const REACH := 72.0
	var hinted_guard := false
	var whip_k := 0.0
	var cur_wind := 16
	var trail: Array = []
	## The whip-charge sound is ~8 s long: keep hold of it and cut it when the move ends,
	## otherwise every lash stacks another copy on top of the last one.
	var charge_snd: AudioStreamPlayer = null
	var charge_state := ""
	func _init(game, o: Dictionary) -> void:
		super(game, o)
		atk = 15.0
	func _charge_sfx(game, name: String) -> void:
		_cut_charge(game)
		charge_snd = game.audio.sfx(name); charge_state = state
	func _cut_charge(game) -> void:
		if charge_snd != null and charge_snd.playing and charge_snd.stream == game.audio.stream_of("whip_charge"):
			charge_snd.stop()
		charge_snd = null
	func die(game) -> void:
		_cut_charge(game)
		super(game)
	func update(game) -> void:
		tick(); st += 1
		if charge_snd != null and state != charge_state: _cut_charge(game)
		if intro_update(game): return
		var p = game.player
		var dx: float = p.x - x
		var ad := absf(dx)
		angry = hp < max_hp * 0.5
		haz.clear(); whip_k = 0.0
		if state in ["dash", "through"] and t % 2 == 0: trail.push_back([x, y, 10])
		for tr in trail: tr[2] -= 1
		trail = trail.filter(func(tr): return tr[2] > 0)
		if state == "walk":
			follow_lash = false
			if dx != 0: facing = C.sgn(dx)
			# a veteran keeps spacing: drift to the edge of its whip reach
			var want := 0.0
			if ad > REACH - 6 and next > 20: want = 1.0
			elif ad < 24: want = -1.0
			if ground: vx = facing * want * (0.9 if angry else 0.7); phase += 0.12 * absf(want) + 0.02
			next -= 1
			if next <= 0:
				prior_attack = select_move(ad, read_pattern())
				go(prior_attack)
		elif state in ["kick","cut"]:
			vx = 0
			var kick := state == "kick"
			var wind := 15 if kick else 20
			if st == wind: game.audio.sfx("swipe")
			if st >= wind and st < wind+6:
				var reach := 31.0 if kick else 52.0
				haz.push_back({"x":x+facing*(reach+5)*.5, "y":y-(29 if kick else 31),
					"w":reach-5, "h":12.0})
			if st >= wind+32: done(angry)
		elif state == "lash" or state == "counter":
			vx = 0
			var wind := 6 if state == "counter" else 16
			cur_wind = wind
			if st == 1:
				if state == "lash": _charge_sfx(game, "whip_charge")
				else: game.audio.sfx("swipe")
			if st >= wind and st < wind + 10:
				if st == wind: _cut_charge(game); game.audio.sfx("whip")
				whip_k = minf(1.0, (st - wind + 1) / 4.0)
				var reach := REACH * whip_k
				haz.push_back({"x": x + facing * (10 + reach / 2), "y": y - 30, "w": reach, "h": 8.0})
			if st == wind + 10: combo_rec = 36 if follow_lash else 28
			if st > wind + 10 + combo_rec:
				if angry and state == "lash" and not follow_lash and ad < 36: go("dash")
				else: done(angry)
		elif state == "guard":
			vx = 0
			if st > 8: go("counter")
		elif state == "dash":
			if st == 1:
				game.audio.sfx("jump"); vx = -facing * 3.6; vy = -2.0
			if ground and st > 4: vx *= 0.7
			if st > 18:
				follow_lash = true
				go("lash")
		elif state == "through":
			if st < 14:
				vx = 0
				if st % 3 == 0: game.fx.spark(x + facing * 8, y - 28, 2, C.magenta, 1.2, 8)
			elif st == 14:
				invuln = true; game.audio.sfx("teleport"); vx = facing * 6.0
			elif st < 30:
				vx = facing * 6.0; invuln = true
				if hitWall != 0 or wall_ahead(game, facing): st = 30
			if st >= 30:
				invuln = false; vx = 0; follow_lash = true; go("lash")
		elif state == "dive":
			if st == 1:
				game.audio.sfx("jump"); vy = -5.0; vx = clampf(dx / 34.0, -2.6, 2.6)
			if not ground and st > 10 and vy > -1.5:
				whip_k = 1.0
				haz.push_back({"x": x + facing * 26, "y": y - 4, "w": 44.0, "h": 26.0})
				if st % 4 == 0: game.fx.spark(x + facing * 30, y + 6, 2, C.magenta, 1.5, 8)
			if ground and st > 8:
				game.audio.sfx("land"); game.fx.smoke(x, y - 2, 4); state = "winded"; st = 0; vx = 0
		elif state == "burst":
			vx = 0
			if st == 1: recoil = 0
			recoil = maxi(0,recoil-1)
			# Commit before each shot. Jumping or crossing behind beats the aim.
			if st <= 20 or (angry and st == 42):
				aim = Vector2(p.x,p.y-22)
			if st == 34 or (angry and st == 54):
				var muzzle := CastSprite.pt(spr,"volley",1,"muzzle",Vector2(34,-39))
				var pos := Vector2(x+facing*muzzle.x,y+muzzle.y)
				var slope := clampf((aim.y-pos.y)/maxf(24,(aim.x-pos.x)*facing),-.6,.65)
				var shot := Vector2(facing,slope).normalized()*3.3
				Proj.fire(game, {"type":"bolt","owner":"enemy","x":pos.x,"y":pos.y,
					"vx":shot.x,"vy":shot.y,"dmg":14.0,"col":C.magenta,"w":8.0,"h":8.0,"life":220})
				recoil = 6
			if st > (78 if angry else 58): done(angry)
		elif state == "stagger":
			vx *= 0.9
			if st > (STAGGER_T - 20 if angry else STAGGER_T): done(angry)
		elif state == "winded":
			vx = 0
			if st > (34 if angry else 46): done(angry)
		var keep := vx
		physics(game)
		if state in ["through", "dash"] and hitWall == 0: vx = keep
		if state == "walk" and hitWall != 0: vx = 0
	func body_safe() -> bool: return super() or in_recovery()
	func in_recovery() -> bool:
		if state == "kick": return st >= 21
		if state == "cut": return st >= 26
		if state == "burst": return st >= (60 if angry else 40)
		return (state == "lash" or state == "counter") and st >= cur_wind + 10
	func parried(game) -> void:
		if state in ["kick","cut"] and not haz.is_empty():
			haz.clear()
			stagger(game,false)
		if (state == "lash" or state == "counter") and whip_k > 0.0: stagger(game, false)
		elif state == "dive" and whip_k > 0.0: stagger(game, false)
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if invuln: return false
		var front := C.sgn(src_x - x) == facing
		if front and state in ["walk", "guard"] and randf() < (0.65 if angry else 0.45):
			game.audio.sfx("tink"); game.fx.spark(x + facing * 12, y - 30, 5, C.magenta)
			if state != "guard": go("guard")
			if not hinted_guard:
				hinted_guard = true; game.fx.toast("It blocked. Zaeden always did.", C.cyan)
			return false
		var mult := 2.0 if state == "stagger" else (1.25 if state == "winded" or in_recovery() else 1.0)
		if dead: return false
		var d := maxi(1, int(roundf(dmg * mult * (0.9 + randf() * 0.2) - def)))
		hp -= d; flash = 10
		game.fx.num(x, y - h - 4, d, "#ffffff"); game.fx.spark(x, y - h / 2, 5, C.magenta, 1.8, 14)
		game.audio.sfx("hit"); game.hitstop = maxi(game.hitstop, 2); game.see_enemy(self)
		if hp <= 0: die(game)
		elif angry and randf() < 0.12: game.fx.num(x, y - h - 16, "STAY", C.magenta)
		return true
	func draw_sprite(ctx: Ctx, sx: float, sy: float) -> void:
		for tr in trail:
			CastSprite.draw(ctx, spr, "base", "charge", 0, float(tr[0]) - (x - sx), float(tr[1]) - (y - sy), facing, 0.0, Color(1, 0.3, 0.9, float(tr[2]) / 20.0))
		var an := "walk"; var i := CastSprite.loop_index(spr, "walk", phase); var v := "base"
		if state == "dormant": an = "dormant"; i = 0
		elif state == "intro":
			var k := minf(1.0, st / 50.0)
			if k < 0.2: an = "dormant"; i = 0
			else: an = "intro"; i = clampi(int((k - 0.2) / 0.8 * 4.0), 0, 3)
		elif state == "lash" or state == "counter":
			an = "combo"; i = 1 if whip_k == 0.0 and st < 16 else (3 if whip_k > 0.0 else 4)
			v = "hot" if whip_k > 0.0 or st < 16 else "cool2"
		elif state == "kick":
			an = "kick"; i = 0 if st < 15 else (1 if st < 21 else 2)
		elif state == "cut":
			an = "combo"; i = 0 if st < 6 else (1 if st < 20 else (2 if st < 26 else 4))
			if i == 2: v = "hot"
		elif state == "guard": an = "charge_wind"; i = 0
		elif state == "dash" or state == "through": an = "charge"; i = (st / 3) % CastSprite.count(spr, "charge")
		elif state == "dive": an = "combo"; i = 3 if whip_k > 0.0 else 1
		elif state == "burst":
			an = "volley"; i = 0 if st < 12 or in_recovery() else (2 if recoil > 0 else 1)
		elif state == "winded": an = "winded"; i = (st / 14) % 2
		elif state == "stagger": an = "stagger"; i = 0 if st < 24 else 1
		if invuln and state == "through" and st % 4 < 2: return
		CastSprite.draw(ctx, spr, Enemies.flash_v(self, v), an, i, sx, sy, facing)
		# the mask cracks: more lines as it loses health, magenta light leaking through
		var n := int((1.0 - hp / maxf(1.0, max_hp)) * 6.0)
		if n > 0:
			var fp := CastSprite.pt(spr, an, i, "face", Vector2(6, -66))
			var cx := sx + facing * fp.x; var cy := sy + fp.y
			var segs := [[0, -4, 2, 0], [2, 0, -1, 3], [0, -4, -3, -1], [-3, -1, -2, 3], [2, 0, 4, 2], [-1, 3, 1, 5]]
			for j in mini(n, segs.size()):
				var q: Array = segs[j]
				ctx.line(cx + facing * q[0], cy + q[1], cx + facing * q[2], cy + q[3], C.magenta)
			ctx.glow(cx, cy, C.magenta, 6 + n * 3, 0.15 + 0.07 * n)
		if state == "burst" and recoil >= 4:
			var muzzle := CastSprite.pt(spr,"volley",1,"muzzle")
			ctx.glow(sx+facing*muzzle.x,sy+muzzle.y,C.magenta,13,.6)
		if state == "stagger" or state == "winded":
			for j in 3:
				var an2 := t * 0.15 + j * TAU / 3
				ctx.fill_rect(sx + cos(an2) * 12 - 1, sy - h - 10 + sin(an2) * 3 - 1, 2, 2, C.sodium)
	func draw_haz(ctx: Ctx, cam: Vector2) -> void:
		if whip_k <= 0.0: return
		# The six teeth separate from the hilt. Keep the tip at the actual hitbox edge.
		var socket := CastSprite.pt(spr, "combo", 3, "emitter", Vector2(12,-32))
		var origin := Vector2(x,y) - cam
		var start := origin + Vector2(facing * socket.x, socket.y)
		var end := origin + (Vector2(facing*48,9) if state == "dive" else Vector2(facing*(10+REACH*whip_k),-30))
		var a := start
		for j in 6:
			var u := (j+1)/6.0
			var b := start.lerp(end,u)
			b.y += sin(u*TAU+t*.65)*sin(PI*u)*2.6
			ctx.line(a.x,a.y,b.x,b.y,C.magenta,2)
			var l := a.lerp(b,.14)
			var r := a.lerp(b,.86)
			ctx.line(l.x,l.y-1,r.x,r.y-1,"#172336",3)
			ctx.line(l.x,l.y-2,r.x,r.y-2,"#accee4",1)
			ctx.line(a.x,a.y,b.x,b.y,"#fff1fb",1)
			a = b
		ctx.glow(end.x,end.y,C.magenta,13,.7)

class Choirmaster extends Base:
	const FLOOR := 176.0
	const OX := 248.0
	const STYLE := {
		"scale": 1.5, "noLegs": true, "skin": "#a8a0b8", "coat": "#3c1840", "sleeve": "#2a1430", "trim": "#ff3fd8", "torso": "#3c1840",
		"chromeArm": "FB", "ribs": "#c4d2ea", "mask": "#4a4560", "maskGlow": "#ff3fd8", "eyeGlow": "#ff3fd8", "collar": "#5a2460", "hood": "#24102a", "chestW": 3.4, "hipW": 3.0,
	}
	static var BRIG := {}
	var phase := 1; var next := 60.0; var seq: Array = []; var bx := 290.0; var by := 124.0
	var pipe_glow: Array = []; var mouth := {"low": 0.0, "high": 0.0}; var arm_k := 0.0
	var phrase := 0
	const CALLS := [["high", "low"], ["low", "high", "low"], ["high", "low", "high"]]
	var beam_ang := 0.0; var home := Vector2(290, 124); var t2 := 0; var beam = null; var bell_x: Array = []; var dive_t := Vector2.ZERO
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "The Choirmaster", "hp": 520.0, "atk": 16.0, "def": 2.0, "xp": 400, "hw": 12.0, "h": 40.0, "boss": true, "knock": false, "gravity": false, "drops": []})
		state = "dormant"; x = bx; y = by
		pipe_glow.resize(10); pipe_glow.fill(0.0)
		if BRIG.is_empty():
			BRIG = Rig.RIG.duplicate(); BRIG.merge({"upper": 10.0, "fore": 11.0, "torso": 13.0, "neck": 3.0}, true)
		if game.flags.get("boss_dead", false):
			state = "wreck"; phase = 2; invuln = true
	func box() -> Dictionary: return C.box(bx - 12, by - 36, 24, 40)
	func attack_boxes() -> Array:
		if state in ["dormant", "dying", "wreck", "rip", "idle", "intro"]: return []
		if state == "dive" and (st < 30 or st >= 70): return []
		return [box()]
	func wake(game) -> void:
		if state == "dormant":
			state = "intro"; st = 0; game.audio.sfx("organ")
	func update(game) -> void:
		tick(); st += 1
		var p = game.player
		for i in pipe_glow.size(): pipe_glow[i] *= 0.94
		mouth.low *= 0.92; mouth.high *= 0.92
		if state == "dormant" or state == "wreck":
			invuln = true
			if state == "wreck" and t % 7 == 0: game.fx.smoke(OX + C.rnd(0, 100), C.rnd(40, 120), 1, "#4a3a5a")
			return
		if state == "dying":
			invuln = true
			if st % 6 == 0:
				game.fx.explode(bx + C.rnd(-20, 20), by + C.rnd(-30, 10), C.magenta if randf() < 0.5 else C.sodium, 0.7); game.audio.sfx("explode"); game.fx.shake(3, 6)
			by += 0.15
			if st > 150:
				state = "wreck"; game.fx.explode(bx, by - 10, C.magenta, 3); game.fx.flash = 30; game.fx.flash_col = Color.WHITE; game.on_boss_defeated(self)
			return
		invuln = false
		if state == "intro":
			invuln = true
			arm_k = sin(st * 0.3) * 0.5
			if st % 10 == 0: pipe_glow[int(st / 10) % 10] = 1.0
			if st > 100:
				state = "idle"; st = 0
			return
		if phase == 1 and hp <= max_hp * 0.5:
			state = "rip"; st = 0; phase = 2; invuln = true; game.audio.sfx("roar")
			phrase = 0; next = 48
			game.projs = game.projs.filter(func(q): return q.owner == "player")
		if state == "rip":
			invuln = true
			game.fx.shake(2, 4)
			if st % 8 == 0:
				game.fx.explode(OX + C.rnd(0, 100), C.rnd(30, 120), C.sodium, 0.6); game.audio.sfx("explode")
			if st % 3 == 0: game.fx.smoke(OX + C.rnd(0, 100), C.rnd(40, 120), 2, "#5a4a6a")
			if st > 60:
				by = lerpf(by, 80, 0.05); bx = lerpf(bx, 230, 0.03)
			if st > 110:
				state = "idle"; st = 0; home = Vector2(bx, by); t2 = 0
			x = bx; y = by
			return
		if state == "chord": update_chord(game)
		elif phase == 1: update_p1(game, p)
		else: update_p2(game, p)
		x = bx; y = by
	func update_chord(game) -> void:
		# Preview every note, including the first. Leave a full jump between lane changes.
		var beat := 52 if phase == 1 else 46
		var first := 24 + seq.size() * 16
		if st <= seq.size() * 16 and st % 16 == 1:
			var k := floori(st / 16.0)
			mouth[seq[k]] = 1.0; game.audio.sfx("noteLow" if seq[k] == "low" else "noteHigh")
			pipe_glow[1 + k if seq[k] == "low" else 6 + k] = 1.0
		if st < first: return
		var i := floori((st - first) / float(beat))
		if i >= seq.size():
			end_attack()
		elif (st - first) % beat == 0:
			var low: bool = seq[i] == "low"
			Proj.fire(game, {"type": "ring", "owner": "enemy", "x": OX - 4, "y": FLOOR - 8 if low else FLOOR - 34, "vx": -2.1, "w": 10.0, "h": 14.0 if low else 20.0, "dmg": 13.0, "col": C.sodium if low else C.cyan, "life": 400})
			mouth[seq[i]] = 1.0
	func drop_bells(game) -> void:
		# Spawn below the solid ceiling (rows 0 and 1).
		for b in bell_x:
			Proj.fire(game, {"type": "note", "owner": "enemy", "x": b, "y": 38.0, "vy": 0.0, "w": 10.0, "h": 10.0, "dmg": 11.0, "life": 300})
	func update_p1(game, p) -> void:
		arm_k = sin(t * 0.25) * 0.25
		if state == "idle":
			next -= 1
			if next <= 0:
				state = ["chord", "lash", "chord", "slam"][phrase % 4]; st = 0
				if state == "chord":
					seq = CALLS[0 if phrase == 0 else (1 if phrase % 4 == 2 else 2)]
				else:
					match read_pattern():
						"reach": state = "lash"
						"inside": state = "slam"
				phrase += 1
			return
		if state == "slam":
			arm_k = -1.6 * (st / 30.0) if st < 30 else 0.8
			if st == 30:
				game.fx.shake(5, 16); game.audio.sfx("slam")
				Proj.fire(game, {"type": "shock", "owner": "enemy", "x": OX - 6, "y": FLOOR - 6, "vx": -2.6, "w": 10.0, "h": 12.0, "dmg": 12.0, "col": C.sodium, "life": 300})
			if st == 84:
				bell_x = [80, 160, clampf(p.x, 56, 240)]; game.audio.sfx("organ")
			if st == 124: drop_bells(game)
			if st > 174: end_attack()
		elif state == "lash":
			if st % 40 == 1 and st < 120:
				game.projs.push_back(Proj.new({"type": "lash", "owner": "enemy", "x": clampf(p.x, 40, 230), "y": FLOOR, "warn": 34, "dmg": 12.0, "life": 80}))
				game.audio.sfx("charge")
			if st > 150: end_attack()
	func end_attack() -> void:
		state = "idle"; st = 0; next = 60
	func update_p2(game, p) -> void:
		t2 += 1
		if state in ["idle", "bells"] or (state == "beam" and st < 36):
			var tx := 140 + sin(t2 * 0.012) * 90; var ty := 70 + sin(t2 * 0.024) * 22
			bx = lerpf(bx, tx, 0.04); by = lerpf(by, ty, 0.04)
		if state == "idle":
			next -= 1
			if next <= 0:
				# Give rings their own turn instead of crossing a locked beam or dive.
				state = ["dive", "beam", "chord", "dive", "bells", "chord"][phrase % 6]; st = 0
				if state == "chord": seq = CALLS[1 if phrase % 6 == 2 else 2]
				elif state != "dive":
					match read_pattern():
						"reach": state = "dive"
						"inside": state = "bells"
				phrase += 1
		elif state == "beam":
			var hx := bx - 6; var hy := by - 30
			if st < 36: beam_ang = atan2(p.y - 20 - hy, p.x - hx)
			if st == 1:
				beam = Proj.new({"type": "beam", "owner": "enemy", "x": hx, "y": hy, "ang": beam_ang, "warn": 52, "dur": 22, "dmg": 16.0, "life": 200})
				game.projs.push_back(beam); game.audio.sfx("charge")
			if beam != null:
				beam.x = hx; beam.y = hy; beam.ang = beam_ang
			if st == 53:
				game.audio.sfx("shot"); game.fx.shake(3, 18)
			if st > 80:
				beam = null; end_attack()
		elif state == "bells":
			if st == 1:
				bell_x = [60, 105, 150, 195, 240]
				game.audio.sfx("organ")
			if st == 40: drop_bells(game)
			if st > 90: end_attack()
		elif state == "dive":
			if st < 30:
				bx += sin(st) * 0.8
				if st == 1:
					dive_t = Vector2(p.x, p.y - 18); game.audio.sfx("roar")
			elif st < 70:
				var d := maxf(0.001, Vector2(dive_t.x - bx, dive_t.y - by).length())
				var sp := minf(3.4, d)
				bx += (dive_t.x - bx) / d * sp; by += (dive_t.y - by) / d * sp
				if st % 3 == 0: game.fx.spark(bx, by - 10, 2, C.magenta, 1.4, 10)
			elif st >= 106:
				by = lerpf(by, 70, 0.06)
				if st > 138: end_attack()
			by = minf(by, FLOOR - 4)
	func die(game) -> void:
		if state == "dying": return
		state = "dying"; st = 0; invuln = true; hp = 0
		game.projs = game.projs.filter(func(q): return q.owner == "player")
		game.audio.sfx("roar"); game.gain_xp(xp, bx, by - 30)
	func draw_organ(ctx: Ctx, cam: Vector2, game) -> void:
		# Speaker towers behind the dais (were organ pipes). Same 10 columns and glow slots, so the
		# low/high call-and-response still reads: the bottom cone of each tower lights up.
		var ox := OX - cam.x; var fy := FLOOR - cam.y
		var wrecked := (phase == 2 and state != "rip") or state == "wreck"
		for i in 10:
			var px := roundf(ox + 4 + i * 10)
			var hh := 64 + (i if i < 5 else 9 - i) * 16 + (i % 2) * 6
			var top := roundf(fy - 48 - hh)
			var gl: float = pipe_glow[i]
			var col: Color = C.sodium if i < 5 else C.cyan
			ctx.fill_rect(px - 1, top - 1, 10, hh + 2, "#07040d")
			ctx.fill_rect(px, top, 8, hh, "#1a1826" if wrecked else "#24222f")
			ctx.fill_rect(px, top, 1, hh, "#3a3850" if wrecked else "#6a6c88")       # chrome edge
			ctx.fill_rect(px + 7, top, 1, hh, "#121019")
			var yy := top + 3
			var my := top + hh - 26
			while yy < my - 8:                                                       # stacked cones
				ctx.fill_rect(px + 1, yy, 6, 6, "#121019")
				ctx.fill_rect(px + 2, yy + 1, 4, 4, "#3c1840" if wrecked else "#6a2468")
				ctx.fill_rect(px + 3, yy + 2, 2, 2, "#07040d")
				ctx.fill_rect(px + 1, yy + 7, 6, 1, "#2e2c3c")
				yy += 9
			ctx.fill_rect(px + 1, my, 6, 8, "#07040d")                               # driver that lights up
			ctx.fill_rect(px + 2, my + 1, 4, 6, "#2a2838")
			if gl > 0.05:
				ctx.fill_rect(px + 3, my + 2, 2, 4, C.rgba(col, gl)); ctx.glow(px + 4, my + 4, col, 18, gl)
			else:
				ctx.fill_rect(px + 3, my + 3, 2, 2, C.rgba(col, 0.25))
			ctx.fill_rect(px - 1, top - 3, 10, 3, "#4a4860"); ctx.fill_rect(px - 1, top - 3, 10, 1, "#8a8ca8")   # cap
			if wrecked and i % 3 == 0 and game.time % 5 == 0: game.fx.smoke(px + 4 + cam.x, top + cam.y, 1, "#4a3a5a")
		# broadcast dais: steel riser with grille panels and an LED strip
		var cx := roundf(ox); var cy := roundf(fy - 48)
		ctx.fill_rect(cx - 2, cy - 2, 108, 52, "#07040d")
		ctx.fill_rect(cx, cy, 104, 48, "#1c1a28")
		for k in 4:
			var gx := cx + 4 + k * 25
			ctx.fill_rect(gx, cy + 10, 21, 32, "#0e0c16")
			ctx.fill_rect(gx, cy + 10, 21, 1, "#4a4860")
			var gy := cy + 12
			while gy < cy + 40:
				ctx.fill_rect(gx + 2, gy, 17, 1, "#3c1840" if wrecked else "#5a2058"); gy += 3
		ctx.fill_rect(cx, cy, 104, 2, "#8a8ca8")
		ctx.fill_rect(cx, cy + 2, 104, 1, C.magenta)
		for k in 13:
			ctx.fill_rect(cx + 3 + k * 8, cy + 5, 5, 1, C.rgba(C.magenta, 0.35 if wrecked else 0.8))
		for m in [["low", FLOOR - 8, C.sodium], ["high", FLOOR - 34, C.cyan]]:
			var v: float = mouth[m[0]]
			var my := roundf(m[1] - cam.y)
			ctx.fill_rect(cx - 4, my - 6, 6, 12, "#07040d")
			ctx.fill_rect(cx - 3, my - 5, 4, 10, "#5a5878")
			ctx.fill_rect(cx - 2, my - 3, 2, 6, m[2] if v > 0.1 else C.rgba(m[2], 0.25))
			if v > 0.1: ctx.glow(cx - 2, my, m[2], 22, v)
	func draw_sprite(ctx: Ctx, cam: Vector2, game, sx: float, sy: float, ph2: bool) -> void:
		var an := "conduct"; var i := CastSprite.value_index("choirmaster", "conduct", arm_k)
		if ph2:
			if state == "dive" and st >= 30 and st < 70: an = "dive"; i = 0
			elif state == "beam": an = "beam"; i = 0
			else: an = "float"; i = CastSprite.loop_index("choirmaster", "float", t * 0.1)
		else:
			var slump := 1.0 if state == "dormant" else (maxf(0, 1 - st / 60.0) if state == "intro" else 0.0)
			if slump > 0.16: an = "slump"; i = CastSprite.value_index("choirmaster", "slump", slump)
		# cables from its back to the organ (phase 1) or trailing loose (phase 2)
		var bk := CastSprite.pt("choirmaster", an, i, "back", Vector2(4, -42))
		var hx := sx - bk.x; var hy := sy + bk.y
		for pass_i in 2:
			for k in 4:
				var tx: float = (sx - 30 + k * 20) if ph2 else (OX - cam.x + 10 + k * 24)
				var ty: float = -4.0 if ph2 else (30.0 + k * 6)
				Enemies.quad(ctx, Vector2(hx + k, hy), Vector2((hx + tx) / 2, maxf(hy, ty) + 20), Vector2(tx, ty), "#07040d" if pass_i == 0 else "#4a4068", 2.0 if pass_i == 0 else 1.0)
		if state == "dying" and (st >> 2) % 2: return
		CastSprite.draw(ctx, "choirmaster", Enemies.flash_v(self), an, i, sx, sy, -1)
		var hp_ := CastSprite.pt("choirmaster", an, i, "head", Vector2(2, -46))
		ctx.glow(sx - hp_.x, sy + hp_.y, C.magenta, 30, 1.0 if state == "beam" else 0.5)
		var cp := CastSprite.pt("choirmaster", an, i, "core", Vector2(2, -30))
		ctx.glow(sx - cp.x, sy + cp.y, C.magenta, 12, 0.5 + 0.3 * sin(t * 0.2))
		game.lights.push_back({"x": bx, "y": by - 30, "r": 80})
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		draw_organ(ctx, cam, game)
		if state == "wreck": return
		var sx := bx - cam.x; var sy := by - cam.y
		var ph2 := phase == 2 and state != "rip"
		if CastSprite.has("choirmaster"):
			draw_sprite(ctx, cam, game, sx, sy, ph2)
			return
		for pass_i in 2:
			for k in 4:
				var hx := sx + 2 + k; var hy := sy - 34
				var tx: float = (sx - 30 + k * 20) if ph2 else (OX - cam.x + 10 + k * 24)
				var ty: float = -4.0 if ph2 else (30.0 + k * 6)
				Enemies.quad(ctx, Vector2(hx, hy), Vector2((hx + tx) / 2, maxf(hy, ty) + 20), Vector2(tx, ty), "#07040d" if pass_i == 0 else "#4a4068", 2.0 if pass_i == 0 else 1.0)
		if state == "dying" and (st >> 2) % 2: return
		var slump := 1.0 if state == "dormant" else (maxf(0, 1 - st / 60.0) if state == "intro" else 0.0)
		var p: Dictionary
		if ph2:
			var k := state == "dive" and st >= 30 and st < 70
			var bm := state == "beam"
			p = Enemies.pz({"plant": false, "hipY": 0.0, "lean": 0.9 if k else (-0.2 if bm else 0.15 + sin(t * 0.05) * 0.08), "head": 0.1 if bm else -0.1,
				"aF": -1.2 if k else 1.2 + sin(t * 0.1) * 0.3, "eF": 0.8, "aB": -1.4 if k else 1.6 + sin(t * 0.1 + 1) * 0.3, "eB": 0.7})
		else:
			p = Enemies.pz({"plant": false, "hipY": 0.0, "lean": 0.35 + slump * 0.5, "head": 0.2 + slump * 0.6, "aF": 0.85 + arm_k, "eF": 0.55 - arm_k * 0.3, "aB": 0.6 + arm_k * 0.8, "eB": 0.7})
		var stl := flash_style(STYLE); stl.rig = BRIG
		var tt := t
		var coat_c = stl.coat
		var mid_fn := func(c: Ctx, J: Dictionary) -> void:
				var hp_: Vector2 = J.hip
				var sw := sin(tt * 0.06) * 3
				Rig.poly(c, [Vector2(hp_.x - 6, hp_.y - 2), Vector2(hp_.x + 6, hp_.y - 2), Vector2(hp_.x + 9 + sw, hp_.y + (34 if ph2 else 16)), Vector2(hp_.x + 2 + sw, hp_.y + (30 if ph2 else 14)), Vector2(hp_.x - 4 + sw, hp_.y + (38 if ph2 else 16)), Vector2(hp_.x - 9 + sw, hp_.y + (30 if ph2 else 14))], coat_c)
				if ph2:
					for k in 5:
						Enemies.quad(c, Vector2(hp_.x - 6 + k * 3, hp_.y + 20), Vector2(hp_.x - 6 + k * 3 + sw * 2, hp_.y + 40), Vector2(hp_.x - 10 + k * 5 + sw * 3, hp_.y + 52), "#4a4068" if k % 2 else "#07040d", 1.0, 6)
				c.fill_rect(roundf(hp_.x - 1), roundf(hp_.y - 12), 2, 2, C.magenta)
		Rig.draw_human(ctx, sx, sy, -1, p, stl, {"sway": sin(t * 0.07) * 3, "mid": mid_fn})
		var hx := sx - 2; var hy := sy - 30
		for k in 7:
			var a := -PI * 0.9 + k * 0.3
			ctx.fill_rect(roundf(hx + cos(a) * 12), roundf(hy + sin(a) * 12), 1, 1, Color.WHITE if (t >> 3) % 7 == k else C.magenta)
		ctx.glow(hx, hy, C.magenta, 26, 1.0 if state == "beam" else 0.5)
		game.lights.push_back({"x": bx, "y": by - 30, "r": 80})

# ============================================================ Floor 2: crew drudge
## Harvested Crew worker with a drill forearm. Shuffles at Tobin, winds the drill up, lunges and grinds.
## Spawned with "rise": true it rides a service hatch up out of the deck (clipped at the floor line).
class Drudge extends Base:
	var phase := 0.0; var cool := 40
	var charging := false
	func take_hit(game, dmg: float, src_x: float) -> bool:
		return super(game, dmg * (1.3 if state == "drill" and st >= 36 else 1.0), src_x)
	func interrupt() -> void:
		state = "walk"; st = 0; cool = 55; charging = false
	func parried(game) -> void:
		super.parried(game)
		interrupt()
	func trip(game) -> void:
		if state != "drill" or st >= 22 or not ground: return
		interrupt()
		dazed = 38
		game.fx.spark(x, y-4, 7, C.sodium, 1.5, 10)
		game.audio.sfx("clunk")
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Crew Drudge", "hp": 34.0, "atk": 13.0, "def": 1.0, "xp": 16, "hw": 7.0, "h": 34.0, "drops": [["cell", 0.4], ["hp", 0.15]]})
		state = "buried" if o.get("rise", false) else "walk"; phase = C.rnd(6)
	func attack_boxes() -> Array:
		if dazed > 0 or state in ["rise", "buried"]: return []
		if state != "drill": return [box()]
		if st < 22 or st >= 36: return []
		return [C.box(x if facing > 0 else x - 30, y - 24, 30, 10)]
	func update(game) -> void:
		tick()
		var p = game.player
		var dx: float = p.x - x; var dy: float = p.y - y
		st += 1
		if cool > 0: cool -= 1
		if state == "buried":
			invuln = true
			if absf(dx) < 120 and absf(dy) < 60:
				state = "rise"; st = 0; game.audio.sfx("rubble")
			return
		if state == "rise":
			if st % 5 == 0: game.fx.spark(x + C.rnd(-7, 7), y - 1, 1, C.sodium, 0.8, 10)
			if st > 50:
				state = "walk"; invuln = false
			return
		if state == "walk":
			if p.state != "dead" and absf(dy) < 60 and absf(dx) < 240 and dx != 0: facing = C.sgn(dx)
			var sp := 0.5 if absf(dx) < 90 else 0.36
			if calm(game): sp = 0.25
			if ground:
				hopping = false
				if (wall_ahead(game, facing) or hitWall != 0) and hop_wall(game, facing):
					pass
				elif wall_ahead(game, facing) or (ledge_ahead(game, facing) and not (p.y >= y and short_drop(game, facing))):
					vx = 0
				else:
					vx = facing * sp
				phase += sp * 0.17
			if ground and not calm(game) and cool <= 0 and absf(dx) < 68 and absf(dy) < 24 and p.state != "dead":
				charging = absf(dx) >= 38
				state = "drill"; st = 0; vx = 0; game.audio.sfx("drone")
		elif state == "drill":
			if st == 14 and charging: game.audio.sfx("clunk")
			if st == 22: game.audio.sfx("swipe")
			if st == 36: game.fx.smoke(x + facing * 22, y - 21, 3)
			if st < 22 or st >= 36 or not can_step(game, facing):
				vx = 0
			elif charging:
				vx = facing * 2.6
			elif st == 22:
				vx = facing * 2.2
			if st >= 22 and st < 36 and st % 3 == 0:
				var tp := CastSprite.pt("drudge", "drill", 3, "tip", Vector2(22, -21))
				game.fx.spark(x + facing * tp.x, y + tp.y, 2, C.sodium, 1.6, 10)
			if st > (73 if charging else 62):
				state = "walk"; cool = 50
		physics(game)
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		if state == "buried": return
		var sx := x - cam.x; var sy := y - cam.y
		var v := Enemies.flash_v(self)
		if state == "rise":
			var k := minf(1.0, st / 45.0)
			# hatch light and a sodium glow while the lift brings it up
			ctx.fill_rect(roundf(sx) - 10, roundf(sy) - 1, 20, 1, C.rgba(C.sodium, 0.8 * (1.0 - k)))
			ctx.glow(sx, sy - 2, C.sodium, 18, 0.5 * (1.0 - k))
			CastSprite.draw(ctx, "drudge", v, "idle", 0, sx, sy + (1 - k) * 36, facing, 0.0, Color.WHITE, roundf(sy))
			return
		var an := "walk"; var i := CastSprite.loop_index("drudge", "walk", phase)
		if dazed > 0:
			an = "stagger"; i = 0 if dazed > 30 else 1
		elif state == "drill":
			an = "drill"; i = CastSprite.timed_index("drudge", "drill", st)
			if st >= 36 and charging: an = "stagger"; i = 1
			if st >= 22 and st < 36: i = 2 + (st >> 1) % 2   # thrust/grind alternate so the bit visibly spins
		elif absf(vx) < 0.05:
			an = "idle"; i = 0
		CastSprite.draw(ctx, "drudge", v, an, i, sx, sy, facing)
		var hd := CastSprite.pt("drudge", an, i, "tip", Vector2(10, -14))
		if state == "drill" and st < 36:
			var radius := 10.0 if st >= 22 else (6.0 + st*0.65 if charging else 6.0)
			ctx.glow(sx + facing * hd.x, sy + hd.y, C.sodium, radius, 0.85)
		ctx.glow(sx + facing * 3, sy - 31, C.cyan, 5, 0.45)

# ========================================================== Floor 2: intake orderly
## Onboarding handler: paces its post, steps in and jabs with a stun baton.
class Orderly extends Base:
	const RUSH_WINDUP := 14
	const RUSH_LIMIT := 36
	var rush_cd := 0
	const FRONT_WINDOW := 50
	const BRACE_TICKS := 26
	const COUNTER_TICKS := 6
	const RECOVER_TICKS := 36
	const REACH := 32.0
	var last_front := -FRONT_WINDOW - 1
	var phase := 0.0; var cool := 50
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Intake Orderly", "hp": 30.0, "atk": 12.0, "def": 2.0, "xp": 15, "hw": 6.0, "h": 36.0, "drops": [["cell", 0.45], ["hp", 0.2]]})
		state = "patrol"
	func break_brace(game) -> void:
		if state != "brace" or (game.player.x - x) * facing <= 0: return
		state = "recover"; st = 0
		last_front = -FRONT_WINDOW - 1
		game.fx.spark(x + facing*8, y-22, 10, C.sodium, 2.0, 12)
		game.audio.sfx("clang")
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if dead or invuln: return false
		var front := (src_x - x) * facing > 0.0
		var guarding := state == "brace" or state == "counter"
		if guarding and front:
			game.audio.sfx("tink")
			game.fx.spark(x + facing * 8, y - 23, 6, C.cyan, 2.0, 10)
			return false
		var open := state == "recover" or (state == "jab" and st >= 30)
		if not super.take_hit(game, dmg * (1.25 if open else 1.0), src_x): return false
		if dead or dazed > 0 or open: return true
		if guarding:
			# A cross-up breaks the guard, even during the thrust.
			state = "recover"; st = 0
		elif state == "patrol" and rush_cd == 0 and not calm(game) and ground and absf(game.player.y-y) < 24 and absf(game.player.x-x) > 40 and absf(game.player.x-x) < 116:
			# React to damage, not button presses. Lock direction before the tell.
			facing = C.sgn(game.player.x-x)
			state = "rush"; st = 0; rush_cd = 150; vx = 0
			game.audio.sfx("charge")
		elif front:
			if t - last_front <= FRONT_WINDOW:
				last_front = -FRONT_WINDOW - 1
				state = "brace"; st = 0; vx = 0; hopping = false
				game.audio.sfx("charge")
			else:
				last_front = t
		return true
	func parried(game) -> void:
		super.parried(game)
		# Base daze suspends update. Discard the attack so it cannot resume.
		last_front = -FRONT_WINDOW - 1
		state = "patrol"; st = 0; cool = 70; hopping = false
	func attack_boxes() -> Array:
		if dazed > 0 or state in ["brace", "recover", "rush"]: return []
		if state == "counter":
			return [C.box(x if facing > 0 else x - REACH, y - 29, REACH, 10)]
		if state == "jab":
			if st < 16 or st >= 30: return []
			return [C.box(x if facing > 0 else x - REACH, y - 25, REACH, 8)]
		return [box()]
	func update(game) -> void:
		tick()
		var p = game.player
		var dx: float = p.x - x; var dy: float = p.y - y
		if cool > 0: cool -= 1
		if rush_cd > 0: rush_cd -= 1
		if state == "patrol":
			var near: bool = absf(dx) < 150 and absf(dy) < 50 and p.state != "dead" and not calm(game)
			var sp := 0.7 if near else 0.4
			if near and dx != 0: facing = C.sgn(dx)
			if ground:
				hopping = false
				var blocked: bool = wall_ahead(game, facing) or hitWall != 0
				if blocked and near and hop_wall(game, facing):
					pass
				elif (ledge_ahead(game, facing) and not (near and p.y >= y and short_drop(game, facing))) or blocked:
					if near: vx = 0
					else: facing = -facing
				elif near and absf(dx) < 30:
					vx = 0
				else:
					vx = facing * sp
				phase += absf(vx) * 0.17
			if near and cool <= 0 and absf(dx) < 44 and absf(dy) < 24:
				state = "jab"; st = 0; vx = 0; game.audio.sfx("charge")
		elif state == "rush":
			st += 1
			vx = 0
			if dx*facing <= 0 or absf(dy) >= 30 or p.state == "dead" or st >= RUSH_WINDUP + RUSH_LIMIT:
				state = "recover"; st = 0
			elif st >= RUSH_WINDUP:
				if not can_step(game, facing):
					state = "recover"; st = 0
				elif absf(dx) <= 27:
					state = "jab"; st = 0; game.audio.sfx("tink")
				else:
					vx = facing * 2.5
					phase += 0.42
		elif state == "brace":
			st += 1
			if st == BRACE_TICKS - 8: game.audio.sfx("tink")
			if st >= BRACE_TICKS:
				state = "counter"; st = 0
				game.audio.sfx("emp")
				game.fx.spark(x + facing * REACH, y - 24, 6, C.cyan, 1.8, 8)
		elif state == "counter":
			st += 1
			if st >= COUNTER_TICKS:
				state = "recover"; st = 0
		elif state == "recover":
			st += 1
			if st >= RECOVER_TICKS:
				state = "patrol"; st = 0; cool = 70
		elif state == "jab":
			st += 1
			if st < 16: vx = 0
			elif st == 16:
				vx = facing * 1.6 if can_step(game, facing) else 0.0
				game.audio.sfx("emp")
			elif not can_step(game, facing):
				vx = 0
			if st >= 16 and st < 30 and st % 2 == 0:
				var tp := CastSprite.pt("orderly", "jab", 1, "tip", Vector2(26, -24))
				game.fx.spark(x + facing * tp.x, y + tp.y, 2, C.cyan, 1.8, 8)
			if st > 56:
				state = "patrol"; cool = 70
		physics(game)
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		var an := "walk"; var i := CastSprite.loop_index("orderly", "walk", phase)
		var lean := 0.0
		if dazed > 0:
			an = "stagger"; i = 0 if dazed > 30 else 1
		elif state == "rush":
			if st < RUSH_WINDUP:
				an = "jab"; i = 0
				lean = -0.14
			else:
				lean = 0.16
		elif state == "brace":
			an = "jab"; i = 0
			# Raise the baton, then rock back onto the rear foot before striking.
			lean = -0.16 if st >= BRACE_TICKS - 8 else -0.05
		elif state == "counter":
			an = "jab"; i = 1
			lean = 0.13
		elif state == "recover":
			an = "jab"; i = 3
			lean = 0.18 * (1.0 - float(st) / RECOVER_TICKS)
		elif state == "jab":
			an = "jab"; i = CastSprite.timed_index("orderly", "jab", st)
		elif absf(vx) < 0.05:
			an = "idle"; i = 0
		CastSprite.draw(ctx, "orderly", Enemies.flash_v(self), an, i, sx, sy, facing, lean * facing)
		var tp := CastSprite.pt("orderly", an, i, "tip", Vector2(4, -6)).rotated(lean)
		if state == "rush" and st < RUSH_WINDUP:
			ctx.glow(sx + facing*tp.x, sy + tp.y, C.sodium, 8 + st, 0.95)
		elif state == "counter":
			ctx.line(sx + facing * tp.x, sy + tp.y, sx + facing * REACH, sy - 24, C.cyan, 3.0)
			ctx.line(sx + facing * tp.x, sy + tp.y, sx + facing * REACH, sy - 24, Color.WHITE)
		var charging := (state == "jab" and st < 30) or state == "brace" or state == "counter"
		ctx.glow(sx + facing * tp.x, sy + tp.y, C.cyan, 12 if charging else 5, 0.9 if charging else 0.5)
		game.lights.push_back({"x": x + facing * tp.x, "y": y + tp.y, "r": 14})

# =========================================================== Floor 2: tagging drone
## Hovers at its post, locks on (eye red) and fires a slow orange tag dart.
class TagDrone extends Base:
	func attack_boxes() -> Array:
		return [] if stun > 0 or state in ["fire", "return"] else [box()]
	var home_y := 0.0; var cd := 70; var home_x := 0.0
	var mark := Vector2.ZERO
	var scatter := false
	const COMMIT := 26
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Tagging Drone", "hp": 12.0, "atk": 9.0, "def": 0.0, "xp": 8, "hw": 9.0, "h": 14.0, "machine": true, "gravity": false, "knock": false, "drops": [["cell", 0.45]]})
		home_y = y; home_x = x; state = "hover"; cd = 70 + randi() % 80; vx = 0
	func box() -> Dictionary: return C.box(x - 9, y - 8, 18, 15)
	func update(game) -> void:
		tick()
		var p = game.player
		var dx: float = p.x - x
		if stun > 0:
			stun -= 1
			vy = minf(vy + 0.15, 3); y += vy
			var ty := int(floor((y + 8) / 16)); var tx := int(floor(x / 16))
			if game.room.solid(tx, ty) or game.room.ch(tx, ty) == "=":
				y = ty * 16 - 8; vy = 0
			if t % 6 == 0: game.fx.spark(x, y - 4, 2, C.sodium, 1.2, 10)
			if stun == 0: state = "return"
			return
		if not on_screen(game, 40): return
		if dx != 0 and (state == "hover" or (state == "lock" and st < COMMIT)): facing = C.sgn(dx)
		if state == "hover":
			# keep a stand-off distance to one side of Tobin
			var want: float = p.x - facing * 70
			x += clampf((want - x) * 0.01, -0.6, 0.6)
			y = home_y + sin(t * 0.05) * 5
			cd -= 1
			if cd <= 0 and not calm(game) and absf(dx) < 190 and p.state != "dead":
				mark = Vector2(p.x, p.y-20)
				state = "lock"; st = 0; game.audio.sfx("tag_lock")
		elif state == "lock":
			st += 1
			y += sin(t * 0.5) * 0.25
			if st < 40: x += sin(st * 1.3) * 0.4          # the can-shake
			if st <= COMMIT:
				# Cover a moving target's lane, or use one slow glob against a stationary target.
				scatter = absf(p.vx) > 0.7 or not p.ground
				mark = Vector2(p.x + clampf(p.vx * 7, -12, 12), p.y-20)
				if st == COMMIT: game.audio.sfx("tink")
			if st >= 40:
				var em := CastSprite.pt("tagdrone", "tag", 2, "emitter", Vector2(2, 6))
				var ang := atan2(mark.y-y-em.y, mark.x-x-facing*em.x)
				var spread: Array = [-0.28, 0.0, 0.28] if scatter else [0.0]
				var cols: Array = [C.sodium, C.magenta, C.cyan]
				for k in spread.size():
					var a: float = ang + spread[k]
					var sp := 2.1 if spread.size() == 1 else 2.6
					Proj.fire(game, {"type": "bolt", "owner": "enemy", "x": x + facing * em.x, "y": y + em.y, "vx": cos(a) * sp, "vy": sin(a) * sp, "dmg": atk if spread.size() == 1 else atk * 0.6, "w": 6.0 if spread.size() == 1 else 4.0, "h": 6.0 if spread.size() == 1 else 4.0, "col": cols[k] if spread.size() > 1 else C.sodium, "life": 220})
				for k in 6: game.fx.spark(x + facing * em.x, y + em.y, 1, cols[k % 3], 1.8, 12)
				state = "fire"; st = 0
		elif state == "fire":
			st += 1
			if st > 24:
				state = "hover"; cd = 110 + randi() % 60
		elif state == "return":
			y += clampf(home_y - y, -1.2, 1.2)
			if absf(home_y - y) < 2:
				state = "hover"; cd = 90 + randi() % 60
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		var stn := stun > 0
		var lk := state == "lock" or state == "fire"
		var an := "stunned" if stn else ("tag" if lk else "hover")
		var i := 0 if stn else ((t >> 1) % 3 if not lk else mini(2, st / 10))
		var v := Enemies.flash_v(self, "dead" if stn else ("lock" if lk else "base"))
		var gc: Color = C.red if lk else C.cyan
		DroneFX.shadow(ctx, game, x, y + 8, cam, C.sodium, t, not stn)
		if not stn:
			DroneFX.thrust(ctx, game, sx - facing * 4, sy + 6, C.sodium, t, 1.0)
			DroneFX.thrust(ctx, game, sx + facing * 4, sy + 6, C.sodium, t + 7, 1.0)
		CastSprite.draw(ctx, "tagdrone", v, an, i, sx, sy, facing)
		if stn:
			DroneFX.meltdown(ctx, game, x, y, cam, C.sodium, t)
			return
		var ep := CastSprite.pt("tagdrone", an, i, "eye", Vector2(5, 0))
		var ex := sx + facing * ep.x; var ey := sy + ep.y
		var em := CastSprite.pt("tagdrone", an, i, "emitter", Vector2(2, 6))
		var mx := sx + facing * em.x; var my := sy + em.y
		if state == "hover":
			DroneFX.scan(ctx, ex, ey, facing, C.cyan, t + int(x), 80.0)
			# spray-can nozzle drips a little paint mist
			if DroneFX.live(game) and t % 14 == 0: game.fx.spark(x + facing * em.x, y + em.y, 1, C.sodium, 0.3, 18)
		elif state == "fire" and st < 8:
			# muzzle bloom
			ctx.glow(mx, my, C.sodium, 18 - st * 2, 0.9)
			ctx.poly_stroke(Ents.ellipse_pts(mx, my, 3 + st * 1.5, 3 + st * 1.5, 0.0), C.rgba(Color.WHITE, 0.8 - st * 0.1), 1)
		ctx.glow(ex, ey, gc, 16 if lk else 10, 0.8 if lk else 0.5)
		ctx.glow(mx, my, C.sodium, 8 if lk else 4, 0.7)
		game.lights.push_back({"x": x, "y": y, "r": 26})

# ======================================================= Floor 2 sub-boss: Harvest Warden
## Pod Bay sub-boss. A sealed hazard suit with twin coolant tanks and a pod-loading claw on a telescoping piston.
## Grab: the claw fires out; if it catches Tobin it hauls him in and lifts him (mash any button to break free),
## then hurls him into the deck. Parrying the claw staggers him.
## Slam: claw driven into the deck sends shock waves both ways (jump them); the claw is then stuck (opening).
## Pod throw: lobs a harvest pod that splits open and lets out a Crew Drudge; he turns his tanks to you (opening).
## Coolant vent: floods the floor around him with freezing mist that slows Tobin and nips at him.
## Phase 2 (half HP): suit breached, faster, tanks leak.
class Warden extends Base:
	const REACH := 52.0          # extra px the piston adds at full extension
	var phase := 0.0; var next := 60.0
	var ext := 0.0; var grip := 0.0
	var held := false; var mash := 0; var hold_t := 0
	var waves: Array = []        # {x, dir, life}
	var pods: Array = []         # {x, y, vx, vy, t, open}
	var mist := 0.0              # coolant cloud radius
	var mist_t := 0
	var torn := false
	var drudges: Array = []
	var hinted := {}
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Harvest Warden", "hp": 420.0, "atk": 16.0, "def": 2.0, "xp": 260, "hw": 12.0, "h": 60.0, "boss": true, "knock": false, "drops": []})
		state = "dormant"; facing = -1
	func scan_points() -> Array:
		var vp := CastSprite.pt("warden", "vent", 0, "vent", Vector2(-6, -30))
		return [[Vector2(x - facing * absf(vp.x), y + vp.y), "COOLANT TANKS"]]
	func wake(_game) -> void:
		if state == "dormant": state = "intro"; st = 0
	# A breach during the windup must not skip the release frame.
	var attack_speed := 1.0
	func spd() -> float: return attack_speed
	func claw_pos() -> Vector2:
		var an := "reach_shut" if grip > 0.5 else "reach"
		var i := CastSprite.value_index("warden", an, ext)
		var c := CastSprite.pt("warden", an, i, "claw", Vector2(30 + ext * REACH, -44))
		return Vector2(x + facing * c.x, y + c.y)
	func attack_boxes() -> Array:
		var b: Array = []
		if state in ["walk", "vent"]: b.push_back(C.box(x - hw + 2, y - h + 6, hw * 2 - 4, h - 6))
		# the claw itself is resolved in update_grab (a hit there is a catch, not a plain hit)
		return b
	## Parry the claw as it lands: he over-extends and staggers.
	func parried(game) -> void:
		if state == "grab" and not held:
			stagger(game, "PARRIED")
	func stagger(game, why: String) -> void:
		state = "stagger"; st = 0; held = false; ext = 0.0; vx = -facing * 1.0
		game.audio.sfx("clang"); game.fx.num(x, y - h - 10, why, C.sodium)
	func hint(game, k: String, msg: String) -> void:
		if not hinted.has(k):
			hinted[k] = true; game.fx.toast(msg, C.sodium)
	func go(s: String) -> void:
		attack_speed = 0.75 if torn else 1.0
		state = s; st = 0; vx = 0
		var sd := C.sgn(g.player.x - x)
		if sd != 0: facing = sd
	func done() -> void:
		state = "walk"; st = 0; ext = 0.0; grip = 0.25
		next = (28 + C.rnd(30)) if torn else (50 + C.rnd(40))
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if state in ["dormant", "intro", "defeat"]: return false
		var m := 1.0
		if state == "stagger": m = 2.0
		elif state == "stuck": m = 1.6
		elif state == "exposed" and C.sgn(src_x - x) != facing: m = 1.8
		var ok := super(game, dmg * m, src_x)
		if ok and not torn and hp < max_hp * 0.5 and hp > 0:
			torn = true
			game.fx.show_banner("SUIT BREACHED", "COOLANT PRESSURE FAILING", C.sodium, 120)
			game.audio.sfx("roar"); game.fx.shake(4, 20)
			game.fx.explode(x - facing * 8, y - 40, C.cyan, 1.2)
		return ok
	func die(game) -> void:
		if state == "defeat": return
		hp = 0; release(game); state = "defeat"; st = 0; vx = 0; invuln = true
		waves.clear(); mist = 0; mist_t = 0
		for d in drudges:
			if not d.dead: d.die(game)
		game.audio.sfx("collapse"); game.fx.shake(5, 30)
	func on_die(game) -> void:
		game.on_boss_defeated(self)
	func release(game) -> void:
		if held:
			held = false
			var p = game.player
			p.state = "hurt"; p.hurt_t = 0; p.vy = -2.4; p.vx = facing * 2.4; p.inv = maxi(p.inv, 50)
	func update(game) -> void:
		tick(); st += 1
		var p = game.player
		var dx: float = p.x - x
		update_waves(game); update_pods(game); update_mist(game)
		if state == "dormant":
			invuln = true; physics(game); return
		if state == "intro":
			invuln = true
			if st > 80:
				state = "walk"; st = 0; invuln = false; next = 40
			physics(game); return
		if state == "defeat":
			if st % 7 == 0: game.fx.explode(x + C.rnd(-14, 14), y - C.rnd(10, 56), C.cyan if randf() < 0.5 else C.sodium, 0.7)
			if st % 12 == 0: game.audio.sfx("explode")
			if st > 110:
				game.fx.explode(x, y - 30, C.sodium, 3.0); game.fx.shake(6, 30)
				super.die(game)
			physics(game); return
		if torn and t % 9 == 0:
			game.fx.smoke(x - facing * 10, y - 44, 1, "#9ad8e4")
			if randf() < 0.4: game.fx.spark(x - facing * 12, y - 40, 2, C.cyan, 1.2, 10)
		drudges = drudges.filter(func(d): return not d.dead)
		if state == "walk":
			if dx != 0: facing = C.sgn(dx)
			var ad := absf(dx)
			if ground:
				vx = 0.0 if ad < 40 else facing * (0.75 if torn else 0.5)
				phase += absf(vx) * 0.2
			next -= 1
			if next <= 0 and not calm(game) and p.state != "dead":
				var r := randf()
				var read := read_pattern()
				if read == "reach" and ad < 170: go("grab")
				elif read == "inside" and ad < 60: go("vent")
				elif ad < 60 and r < 0.45: go("vent")
				elif ad < 70: go("slam")
				elif ad < 170 and r < 0.55: go("grab")
				elif drudges.size() < (2 if torn else 1) and r < 0.8: go("throw")
				elif ad < 170: go("grab")
				else: go("slam")
		elif state == "grab":
			update_grab(game)
		elif state == "slam":
			vx = 0
			var hit := int(30 * spd())
			if st < hit and st % 4 == 0: game.fx.spark(x + facing * 4, y - 86, 2, C.sodium, 1.0, 10)
			if st == 1: game.audio.sfx("charge")
			if st == hit:
				var c := Vector2(x + facing * 34, y)
				game.audio.sfx("slam"); game.fx.shake(5, 16); game.fx.debris(c.x, c.y - 2, 12)
				game.fx.spark(c.x, c.y - 4, 12, C.sodium, 3.0, 16)
				for d in [-1, 1]: waves.push_back({"x": c.x, "dir": d, "life": 90})
				if torn: waves.push_back({"x": c.x, "dir": facing, "life": 130, "delay": 22})
			if st > hit + 6:
				state = "stuck"; st = 0
		elif state == "stuck":
			vx = 0
			if st % 10 == 0: game.fx.spark(x + facing * 34, y - 4, 3, C.sodium, 1.4, 12)
			if st > (52 if torn else 75):
				game.audio.sfx("clunk"); game.fx.debris(x + facing * 34, y - 2, 6); done()
		elif state == "throw":
			vx = 0
			var rel := int(40 * spd())
			if st == 1: game.audio.sfx("clunk")
			if st == rel:
				var tx: float = clampf(p.x, 40.0, game.room.pw - 40.0)
				var T := 56.0
				var sx := x + facing * 6; var sy := y - 70
				pods.push_back({"x": sx, "y": sy, "vx": (tx - sx) / T, "vy": ((y - 12) - sy - 0.5 * 0.2 * T * T) / T, "t": 0, "open": -1})
				game.audio.sfx("shot")
			if st > rel + 12:
				state = "exposed"; st = 0; facing = -facing
		elif state == "exposed":
			vx = 0
			if st % 6 == 0: game.fx.smoke(x + facing * -10, y - 40, 1, "#9ad8e4")
			if st > (40 if torn else 60): done()
		elif state == "vent":
			vx = 0
			var go_t := int(26 * spd())
			if st < go_t and st % 5 == 0: game.fx.smoke(x - facing * 12, y - 22, 1, "#cfefff")
			if st == go_t:
				game.audio.sfx("emp"); mist_t = 90 if torn else 70
				hint(game, "mist", "Coolant mist slows you. Get clear of it!")
			# Don't start the next attack inside a damaging cloud.
			if st > go_t and mist_t == 0 and mist <= 0:
				state = "exposed"; st = 0
				if dx != 0: facing = -C.sgn(dx)
				game.audio.sfx("clunk")
		elif state == "stagger":
			vx *= 0.9
			if st % 9 == 0: game.fx.spark(x + C.rnd(-10, 10), y - h - 6, 3, C.sodium, 1.0, 14)
			if st > (75 if torn else 100): done()
		physics(game)

	func update_grab(game) -> void:
		var p = game.player
		var wind := int(36 * spd())
		vx = 0
		if st == 1: game.audio.sfx("charge"); grip = 0.0; ext = 0.0
		if st < wind:
			if st % 6 == 0: game.fx.spark(x + facing * 30, y - 46, 1, C.sodium, 0.8, 8)
			return
		if not held:
			var k := st - wind
			if k == 0: game.audio.sfx("shot")
			if k <= 12: ext = k / 12.0
			elif k <= 24: ext = 1.0
			elif k <= 44:
				ext = 1.0 - (k - 24) / 20.0; grip = 0.9
			else:
				if torn and absf(p.x - x) < 70 and p.state != "dead":
					grip = 0.25
					go("slam")
				else: done()
				return
			if k <= 24 and p.state != "dead":
				var c := claw_pos()
				if C.overlap(C.box(c.x - 10, c.y - 7, 20, 18), p.box()):
					var hurt: bool = p.hurt(atk * 0.5, x, self)
					if state != "grab": return            # parried
					if hurt:
						held = true; mash = 0; hold_t = 0; grip = 0.9
						game.audio.sfx("clang"); game.fx.shake(3, 10)
						hint(game, "mash", "GRABBED! Mash buttons to break free!")
			return
		# holding: haul in, lift, then hurl into the deck unless Tobin breaks free
		hold_t += 1
		var inp = game.input
		if inp.pressed.attack or inp.pressed.jump or inp.pressed.dash or inp.pressed.block or inp.pressed.sub:
			mash += 1; game.fx.spark(p.x, p.y - 20, 2, C.white, 1.2, 8)
		if mash >= (10 if torn else 8):
			release(game); stagger(game, "BROKE FREE"); return
		ext = maxf(0.15, ext - 0.03)
		var c := claw_pos()
		if hold_t > 40:                             # lifted overhead in the claw
			var hp_ := CastSprite.pt("warden", "hold", 0, "claw", Vector2(17, -62))
			c = Vector2(x + facing * hp_.x, y + hp_.y)
		p.x = clampf(c.x + facing * 2.0, 8.0, game.room.pw - 8.0); p.y = c.y + 28.0
		p.vx = 0; p.vy = 0; p.state = "hurt"; p.hurt_t = 0; p.inv = maxi(p.inv, 2)
		if hold_t % 20 == 0: game.fx.spark(c.x, c.y, 3, C.sodium, 1.0, 10)
		if hold_t >= (95 if torn else 110):
			held = false
			p.x = clampf(x + facing * 30, 8.0, game.room.pw - 8.0); p.y = y - 2
			p.inv = 0
			p.hurt(atk * 1.4, x, null)
			game.audio.sfx("slam"); game.fx.shake(6, 18); game.fx.debris(p.x, y - 2, 10)
			done()

	func update_waves(game) -> void:
		var p = game.player
		for w in waves:
			if w.get("delay", 0) > 0:
				if int(w.delay) % 4 == 0: game.fx.spark(w.x, y - 4, 2, C.sodium, 1.2, 8)
				if w.delay == 1: game.audio.sfx("slam")
				w.delay -= 1; continue
			w.x += w.dir * (3.4 if torn else 2.8); w.life -= 1
			if int(w.life) % 3 == 0: game.fx.spark(w.x, y - 3, 1, C.sodium, 1.0, 8)
			if not Phys.standable(game.room, w.x, y + 2) or Phys.solid_at(game.room, w.x, y - 6): w.life = 0
			if p.state != "dead" and C.overlap(C.box(w.x - 6, y - 14, 12, 14), p.box()):
				p.hurt(atk * 0.8, w.x - w.dir * 10, null)
		waves = waves.filter(func(w): return w.life > 0)

	func update_pods(game) -> void:
		var p = game.player
		for q in pods:
			q.t += 1
			if q.open < 0:
				q.vy += 0.2; q.x += q.vx; q.y += q.vy
				if p.state != "dead" and C.overlap(C.box(q.x - 9, q.y - 12, 18, 18), p.box()):
					p.hurt(atk * 0.9, q.x, null)
				if q.vy > 0 and (Phys.solid_at(game.room, q.x, q.y + 6) or q.y > y):
					q.y = floor((q.y + 6) / 16) * 16; q.open = 0
					if q.y > y: q.y = y
					game.audio.sfx("crack"); game.fx.shake(3, 10); game.fx.debris(q.x, q.y - 4, 8)
					game.fx.smoke(q.x, q.y - 6, 4, "#cfefff")
			else:
				q.open += 1
				if q.open == 26 and state != "defeat":
					var d := Enemies.spawn(game, {"type": "drudge", "x": q.x / 16.0, "y": q.y / 16.0})
					d.facing = C.sgn(p.x - q.x) if p.x != q.x else 1
					d.vy = -2.4
					game.enemies.push_back(d); drudges.push_back(d)
					game.fx.spark(q.x, q.y - 10, 8, C.cyan, 1.6, 14)
		pods = pods.filter(func(q): return q.open < 150)

	func update_mist(game) -> void:
		if mist_t > 0:
			mist_t -= 1; mist = minf(120.0, mist + 3.0)
		else:
			mist = maxf(0.0, mist - 5.0)
		if mist <= 0: return
		var p = game.player
		if t % 3 == 0: game.fx.smoke(x + C.rnd(-mist, mist), y - C.rnd(2, 14), 1, "#d8f4ff")
		if absf(p.x - x) < mist and absf(p.y - y) < 30 and p.state != "dead":
			if p.ground and p.state != "hurt": p.x -= p.vx * 0.5        # wading through freezing mist
			if t % 30 == 0: p.hurt(6.0, x, null)

	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		# coolant mist hugging the floor
		if mist > 0:
			var a := clampf(mist / 120.0, 0.0, 1.0)
			var k := -mist
			while k < mist:
				var edge := 1.0 - absf(k) / mist
				var ww := 16.0 + 7.0 * sin((k + t) * 0.07)
				var yy := sy - 7 + 2 * sin(k * 0.13 + t * 0.05)
				ctx.glow(sx + k, yy, Color("#bfeaff"), ww, 0.55 * a * (0.5 + 0.5 * edge))
				ctx.circle(sx + k + 3 * sin(t * 0.04 + k), yy + 2, 5.0 + 4.0 * edge, C.rgba(Color("#e6f8ff"), 0.35 * a))
				ctx.circle(sx + k * 0.9 + 4 * cos(t * 0.05 + k), yy - 6 * edge, 3.0 + 4.0 * edge, C.rgba(Color("#d4f2ff"), 0.25 * a))
				k += 9.0
			ctx.fill_rect(sx - mist, sy - 3, mist * 2, 3, C.rgba(Color("#e6f8ff"), 0.45 * a))
			for j in 6:
				var fx_ := sx + sin(t * 0.03 + j * 1.7) * mist * 0.9
				ctx.fill_rect(fx_, sy - 10 - (t + j * 9) % 14, 1, 1, C.rgba(Color.WHITE, 0.7 * a))
		for w in waves:
			if w.get("delay", 0) > 0: continue
			var wx: float = w.x - cam.x
			var f := clampf(w.life / 20.0, 0.0, 1.0)
			ctx.glow(wx, sy - 6, C.sodium, 14, 0.7 * f)
			Enemies.quad(ctx, Vector2(wx - w.dir * 8, sy), Vector2(wx - w.dir * 2, sy - 16), Vector2(wx + w.dir * 4, sy), C.rgba(Color("#ffe0b0"), f), 2.0, 6)
			ctx.fill_rect(wx - 6, sy - 2, 12, 2, C.rgba(C.sodium, f))
		for q in pods:
			var px: float = q.x - cam.x; var py: float = q.y - cam.y
			if q.open < 0:
				CastSprite.draw(ctx, "hpod", "base", "spin", (int(q.t) >> 2) % 8, px, py + 10, 1)
			else:
				var i := 0 if q.open < 10 else (1 if q.open < 22 else 2)
				var fade: float = 1.0 if q.open < 120 else 1.0 - (float(q.open) - 120.0) / 30.0
				CastSprite.draw(ctx, "hpod", "base", "open", i, px, py, 1, 0.0, Color(1, 1, 1, fade))
				if q.open < 40: ctx.glow(px, py - 8, C.cyan, 16, 0.5 * (1.0 - q.open / 40.0))
		draw_body(ctx, sx, sy, game)

	func draw_body(ctx: Ctx, sx: float, sy: float, game) -> void:
		var an := "idle"; var i := (t / 40) % 2
		if state == "walk" and absf(vx) > 0.05:
			an = "walk"; i = CastSprite.loop_index("warden", "walk", phase)
		elif state == "grab":
			if st < int(36 * spd()) and not held: an = "grab_wind"; i = 0
			elif held:
				an = "hold" if hold_t > 40 else "reach_shut"
				i = 0 if hold_t > 40 else CastSprite.value_index("warden", "reach_shut", ext)
			else:
				an = "reach_shut" if grip > 0.5 else "reach"; i = CastSprite.value_index("warden", an, ext)
		elif state == "slam" or state == "stuck":
			an = "slam"
			if state == "slam": i = 0 if st < int(30 * spd()) else 1
			else: i = 2 if (st >> 3) % 2 else 1
		elif state == "throw":
			an = "throw"; i = 0 if st < int(22 * spd()) else (1 if st < int(40 * spd()) else 2)
		elif state == "exposed": an = "vent"; i = (st >> 3) % 2
		elif state == "vent": an = "vent"; i = (st >> 2) % 2
		elif state == "stagger": an = "stagger"; i = 0 if st < 24 else 1
		elif state == "defeat": an = "stagger" if st < 40 else "kneel"; i = 0
		var v := Enemies.flash_v(self, "torn" if torn else "base")
		CastSprite.draw(ctx, "warden", v, an, i, sx, sy, facing)
		if state == "grab" and st < int(36 * spd()) and not held:
			var cp := CastSprite.pt("warden", "grab_wind", 0, "claw", Vector2(14, -60))
			ctx.glow(sx + facing * cp.x, sy + cp.y, C.sodium, 14, 0.6)
		if state == "slam" and st < int(30 * spd()):
			ctx.glow(sx + facing * 4, sy - 86, C.sodium, 18, 0.5 + 0.3 * float((st >> 2) % 2))
		if state == "vent" and st >= int(26 * spd()) and mist_t > 0:
			var vp := CastSprite.pt("warden", "vent", 0, "vent", Vector2(-6, -30))
			var bx := sx + facing * vp.x; var by := sy + vp.y
			for j in 2:
				var d := float(-facing if j == 0 else facing)
				var pts := PackedVector2Array([Vector2(bx, by - 2), Vector2(bx + d * 26, sy - 10), Vector2(bx + d * 30, sy - 1), Vector2(bx, by + 2)])
				ctx.poly_fill(pts, C.rgba(Color("#e6f8ff"), 0.35 + 0.15 * sin(st * 0.6 + j)))
			ctx.glow(bx, by, Color("#bfeaff"), 14, 0.7)
		if state == "exposed":
			ctx.glow(sx - facing * 8, sy - 40, C.cyan, 16, 0.45 + 0.25 * sin(st * 0.3))
		if state == "stagger" or state == "stuck":
			for j in 3:
				var an2 := t * 0.15 + j * TAU / 3
				ctx.fill_rect(sx + cos(an2) * 14 - 1, sy - h - 12 + sin(an2) * 3 - 1, 2, 2, C.sodium)

# ======================================================= Floor 2 boss: the old crewmate
## Assembly Chamber boss: one of Tobin's old guard crew rebuilt onto a lifting frame. Fights like a guard who
## still remembers the drills: claw combo up close, a shoulder-down charge (bait it into a wall), a pounce that
## sends shock waves along the deck. Sometimes he stops and salutes (an opening). Below 40% he stops remembering.
## When his HP runs out he makes one last lunge that tears into Tobin's augment port, then slumps for good.
class Crewmate extends Base:
	# Freeze the drill timing at windup, even if a hit triggers rage mid-swing.
	var first_claw := 22
	var second_claw := 40
	var delayed_claw := true
	var phase := 0.0; var next := 50.0
	var waves: Array = []
	var rage := false
	var saluted := 0
	var hinted := {}
	var jump_vx := 0.0
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Old Crewmate", "hp": 560.0, "atk": 18.0, "def": 2.0, "xp": 400, "hw": 12.0, "h": 64.0, "boss": true, "knock": false, "drops": []})
		state = "dormant"; facing = 1
		if game.flags.get("crew_dead", false): state = "down"
	func wake(_game) -> void:
		if state == "dormant": state = "intro"; st = 0
	var attack_speed := 1.0
	func spd() -> float: return attack_speed
	func hint(game, k: String, msg: String, col = C.sodium) -> void:
		if not hinted.has(k):
			hinted[k] = true; game.fx.toast(msg, col)
	func attack_boxes() -> Array:
		if state in ["dormant", "intro", "down", "stagger", "salute", "winded", "last", "slump", "landed"] or in_recovery(): return []
		var b := [C.box(x - hw + 2, y - h + 8, hw * 2 - 4, h - 8)]
		if state == "combo":
			if (st >= first_claw and st < first_claw + 8) or (st >= second_claw and st < second_claw + 8):
				b.push_back(C.box(x if facing > 0 else x - 52, y - 54, 52, 50))
		if state == "charge" and st >= int(32 * spd()):
			b = [C.box(x - hw, y - 42, hw * 2 + 10, 42)]
		return b
	func in_recovery() -> bool:
		return state == "combo" and st >= second_claw + 8
	func parried(game) -> void:
		if state == "combo" or (state == "charge" and st >= int(32 * spd())):
			stagger(game, "PARRIED", false)
	func stagger(game, why: String, slam: bool) -> void:
		state = "stagger"; st = 0; vx = -facing * (1.6 if slam else 1.0); vy = -2.0
		game.audio.sfx("clang"); game.fx.num(x, y - h - 10, why, C.sodium)
		if slam: game.fx.shake(5, 18); game.fx.debris(x + facing * 14, y - 34, 12)
	func go(s: String) -> void:
		attack_speed = 0.72 if rage else 1.0
		state = s; st = 0; vx = 0
		var sd := C.sgn(g.player.x - x)
		if sd != 0: facing = sd
	func done() -> void:
		state = "walk"; st = 0
		next = (22 + C.rnd(26)) if rage else (40 + C.rnd(40))
		# an old drill: now and then he stops and salutes the man he used to stand next to
		if not rage and hp < max_hp * 0.8 and saluted < 3 and randf() < 0.3:
			state = "salute"; st = 0; vx = 0; saluted += 1
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if state in ["dormant", "intro", "down", "last", "slump"]: return false
		if state == "charge" and st < int(32 * spd()) and C.sgn(src_x - x) == facing:
			game.audio.sfx("tink"); game.fx.spark(x + facing * 14, y - 40, 4, C.cyan); return false
		var m := 1.0
		if state == "stagger": m = 2.0
		elif state == "salute": m = 1.6
		elif state in ["winded", "landed"] or in_recovery(): m = 1.3
		var ok := super(game, dmg * m, src_x)
		if ok and not rage and hp < max_hp * 0.4 and hp > 0:
			rage = true
			game.fx.show_banner("NO MORE DRILLS", "THE LINE HAS HIM NOW", C.sodium, 120)
			game.audio.sfx("roar"); game.fx.shake(4, 20)
		return ok
	func die(game) -> void:
		if state in ["last", "slump", "down"]: return
		hp = 0; waves.clear(); state = "last"; st = 0; vx = 0; invuln = true
		game.cutscene = true; game.seq = {"kind": "lock", "t": 0}
		game.audio.sfx("roar")
	func update(game) -> void:
		tick(); st += 1
		var p = game.player
		var dx: float = p.x - x
		update_waves(game)
		if state == "dormant" or state == "down":
			invuln = true; physics(game); return
		if state == "intro":
			invuln = true
			if st == 30: game.audio.sfx("clunk")
			if st > 90:
				state = "walk"; st = 0; invuln = false; next = 40
			physics(game); return
		if state == "last":
			update_last(game); physics(game); return
		if state == "slump":
			if st == 1: game.audio.sfx("collapse")
			if st % 20 == 0 and st < 100: game.fx.spark(x + C.rnd(-10, 10), y - C.rnd(20, 50), 2, C.cyan, 0.8, 12)
			if st == 120:
				state = "down"; boss = false
				game.flags.crew_dead = true
				game.gain_xp(xp, x, y - 40)
				game.on_boss_defeated(self)
			physics(game); return
		if rage and t % 11 == 0: game.fx.spark(x + C.rnd(-8, 8), y - 58, 1, C.sodium, 0.8, 10)
		if state == "walk":
			if dx != 0: facing = C.sgn(dx)
			var ad := absf(dx)
			if ground:
				vx = 0.0 if ad < 44 else facing * (0.95 if rage else 0.65)
				phase += absf(vx) * 0.17
			next -= 1
			if next <= 0 and not calm(game) and p.state != "dead":
				var r := randf()
				var read := read_pattern()
				if read == "reach": go("pounce")
				elif read == "inside" and ad >= 64: go("charge")
				elif ad < 64: go("combo")
				elif r < 0.45: go("charge")
				else: go("pounce")
		elif state == "combo":
			vx = 0
			if st == 1:
				first_claw = int(22 * spd())
				delayed_claw = not delayed_claw
				second_claw = int(40 * spd()) + (12 if delayed_claw else 0)
				game.audio.sfx("charge")
			if st == first_claw + 8: game.audio.sfx("clunk")
			if st > first_claw + 7 and st < second_claw and st % 3 == 0:
				game.fx.spark(x + facing * 26, y - 36, 2, C.cyan, 1.2, 8)
			if st == first_claw or st == second_claw:
				vx = facing * 2.0; game.audio.sfx("swipe")
				game.fx.spark(x + facing * 40, y - 36, 6, C.cyan, 2.2)
			if in_recovery() and st % 6 == 0: game.fx.smoke(x + facing * 26, y - 12, 1, "#5a6278")
			if st > second_claw + 8 + (28 if rage else 36): done()
		elif state == "charge":
			var w := int(32 * spd())
			if st < w:
				vx = 0
				if st == 1: game.audio.sfx("charge")
				if st % 4 == 0: game.fx.spark(x + facing * 10, y - 40, 2, C.red, 1.2, 10)
			else:
				vx = facing * (4.4 if rage else 3.8)
				if st % 3 == 0: game.fx.smoke(x - facing * 8, y - 2, 1)
				if hitWall != 0 or wall_ahead(game, facing):
					stagger(game, "WALL SLAM", true)
				elif st > w + 90 or (ground and ledge_ahead(game, facing)):
					state = "winded"; st = 0; vx = 0
					game.fx.smoke(x + facing * 8, y - 2, 4); game.audio.sfx("land")
		elif state == "pounce":
			if st == 1: game.audio.sfx("charge")
			var w := int(24 * spd())
			if st < w: vx = 0
			elif st == w:
				var T := 50.0
				var tx: float = clampf(p.x, 40.0, game.room.pw - 40.0)
				jump_vx = (tx - x) / T; vy = -5.0; ground = false
				game.audio.sfx("jump"); game.fx.smoke(x, y - 2, 3)
			elif not ground:
				vx = jump_vx
			elif st > w + 4 and st < 999:
				# landed: claws into the deck, shock waves both ways
				game.audio.sfx("slam"); game.fx.shake(5, 16); game.fx.debris(x + facing * 20, y - 2, 12)
				game.fx.spark(x + facing * 20, y - 4, 10, C.sodium, 3.0, 16)
				for d in [-1, 1]: waves.push_back({"x": x + facing * 20, "dir": d, "life": 80})
				state = "landed"; st = 0; vx = 0
		elif state == "landed":
			vx = 0
			if st > (28 if rage else 44): done()
		elif state == "salute":
			vx = 0
			if st == 1:
				game.audio.sfx("shot")
				hint(game, "salute", "He's saluting. Ward Nine drill. Part of him still knows you.", C.cyan)
			if st > 80: done()
		elif state == "winded":
			vx = 0
			if st % 12 == 0: game.fx.smoke(x + facing * 4, y - 50, 1, "#5a6278")
			if st > 50: done()
		elif state == "stagger":
			vx *= 0.9
			if st % 9 == 0: game.fx.spark(x + C.rnd(-10, 10), y - h - 6, 3, C.sodium, 1.0, 14)
			if st > (70 if rage else 100): done()
		var keep := vx
		physics(game)
		if state == "charge" and st >= int(32 * spd()):
			if hitWall != 0: stagger(game, "WALL SLAM", true)
			else: vx = keep
		if state == "pounce" and not ground: vx = jump_vx

	## Out of HP: one last lunge at Tobin's neck. The hit tears into his augment port.
	func update_last(game) -> void:
		var p = game.player
		vx = 0
		if st < 26:
			if st % 4 == 0: game.fx.spark(x, y - 60, 2, C.sodium, 1.2, 10)
			facing = C.sgn(p.x - x) if p.x != x else facing
			return
		if st == 26:
			game.audio.sfx("swipe")
		if st >= 26 and st < 40:
			x = move_toward(x, p.x - facing * 26, 6.0)
		if st == 40:
			game.fx.flash = 22; game.fx.flash_col = Color.WHITE
			game.fx.shake(7, 24); game.hitstop = 10
			game.fx.spark(p.x, p.y - 30, 14, C.cyan, 3.0, 20)
			game.fx.spark(p.x, p.y - 30, 10, C.red, 2.4, 18)
			game.audio.sfx("damage"); game.audio.sfx("emp")
			p.state = "hurt"; p.hurt_t = 0; p.vx = facing * 2.6; p.vy = -2.6; p.ground = false
			game.stats.hp = maxi(1, int(game.stats.hp) - 20)
			game.fx.num(p.x, p.y - 44, "PORT DAMAGED", C.red)
		if st > 70:
			state = "slump"; st = 0

	func update_waves(game) -> void:
		var p = game.player
		for w in waves:
			w.x += w.dir * (3.4 if rage else 2.9); w.life -= 1
			if int(w.life) % 3 == 0: game.fx.spark(w.x, y - 3, 1, C.cyan, 1.0, 8)
			if not Phys.standable(game.room, w.x, y + 2) or Phys.solid_at(game.room, w.x, y - 6): w.life = 0
			if p.state != "dead" and C.overlap(C.box(w.x - 6, y - 14, 12, 14), p.box()):
				p.hurt(atk * 0.8, w.x - w.dir * 10, null)
		waves = waves.filter(func(w): return w.life > 0)

	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		for w in waves:
			var wx: float = w.x - cam.x
			var f := clampf(w.life / 20.0, 0.0, 1.0)
			ctx.glow(wx, sy - 6, C.cyan, 14, 0.7 * f)
			Enemies.quad(ctx, Vector2(wx - w.dir * 8, sy), Vector2(wx - w.dir * 2, sy - 16), Vector2(wx + w.dir * 4, sy), C.rgba(Color("#c4fbff"), f), 2.0, 6)
			ctx.fill_rect(wx - 6, sy - 2, 12, 2, C.rgba(C.cyan, f))
		var an := "idle"; var i := (t / 40) % 2
		var v := "rage" if rage else "base"
		if state == "dormant" or state == "down" or state == "slump":
			an = "kneel"; i = 0
			if state != "slump" or st > 40: v = "rage"   # eyes dark-ish orange once he's gone
		elif state == "intro":
			an = "kneel" if st < 40 else "idle"; i = 0
		elif state == "walk" and absf(vx) > 0.05:
			an = "walk"; i = CastSprite.loop_index("crewmate", "walk", phase)
		elif state == "combo":
			var beat := remap(float(st), 0.0, first_claw, 0.0, 22.0)
			if st >= first_claw: beat = remap(float(st), first_claw, second_claw, 22.0, 40.0)
			if st >= second_claw: beat = 40.0 + st - second_claw
			an = "combo"; i = CastSprite.timed_index("crewmate", "combo", beat)
		elif state == "charge":
			if st < int(32 * spd()): an = "charge_wind"; i = 0
			else: an = "charge"; i = (st / 4) % 6
		elif state == "pounce":
			an = "pounce"; i = 0 if (st < int(24 * spd())) else 1
		elif state == "landed": an = "pounce"; i = 2
		elif state == "salute": an = "salute"; i = 0 if st < 10 else 1
		elif state == "winded": an = "stagger"; i = 1
		elif state == "stagger": an = "stagger"; i = 0 if st < 24 else 1
		elif state == "last": an = "last"; i = 0 if st < 26 else 1
		var fv := Enemies.flash_v(self, v)
		CastSprite.draw(ctx, "crewmate", fv, an, i, sx, sy, facing)
		if state == "salute":
			ctx.glow(sx + facing * 8, sy - 56, C.cyan, 12, 0.4 + 0.3 * sin(st * 0.2))
		if state == "pounce" and st < int(24 * spd()):
			ctx.glow(sx, sy - 70, C.sodium, 16, 0.5 + 0.3 * float((st >> 2) % 2))
		if state == "stagger" or state == "winded" or state == "landed":
			for j in 3:
				var an2 := t * 0.15 + j * TAU / 3
				ctx.fill_rect(sx + cos(an2) * 14 - 1, sy - h - 12 + sin(an2) * 3 - 1, 2, 2, C.sodium)

# ========================================================== Floor 4: archive drone
## Bronze-and-black archive courier. Carries a file cabinet on a clamp, lines up over Tobin (eye goes red) and
## drops it; then, empty, it dives at him with the open clamp and climbs back up between dives.
class ArchDrone extends Base:
	var home_y := 0.0; var cd := 60
	var cab := true; var cab_fall := false; var cx := 0.0; var cy := 0.0; var cvy := 0.0; var crest := 0
	var tx := 0.0; var ty := 0.0
	var cards := false
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Archive Drone", "hp": 16.0, "atk": 10.0, "def": 0.0, "xp": 12, "hw": 8.0, "h": 12.0, "machine": true, "gravity": false, "knock": false, "drops": [["cell", 0.5], ["hp", 0.1]]})
		home_y = y; state = "patrol"; cd = 50 + randi() % 60
	func scan_points() -> Array: return [[Vector2(x, y + 2), "PARRY ITS DIVE"]]
	func box() -> Dictionary: return C.box(x - 8, y - 7, 16, 10)
	func cab_box() -> Dictionary: return C.box(cx - 5, cy - 5, 10, 10)
	func attack_boxes() -> Array:
		var b := [] if state in ["stunned", "release", "climb"] else [box()]
		if cab_fall: b.push_back(cab_box())
		return b
	func parried(game) -> void:
		if state == "ram":
			state = "stunned"; st = 0; vy = 0; flash = 6; game.audio.sfx("tink")
	func update(game) -> void:
		tick()
		var p = game.player
		var dx: float = p.x - x
		_update_cab(game)
		if state == "stunned":
			st += 1
			vy = minf(vy + 0.15, 3); y += vy
			var gy := int(floor((y + 6) / 16)); var gx := int(floor(x / 16))
			if game.room.solid(gx, gy) or game.room.ch(gx, gy) == "=":
				y = gy * 16 - 6; vy = 0
			if t % 6 == 0: game.fx.spark(x, y - 4, 2, C.sodium, 1.2, 10)
			if st > 110: state = "climb"
			return
		if not on_screen(game, 40): return
		if dx != 0 and state != "ram": facing = C.sgn(dx)
		match state:
			"patrol":
				# drift to a point above Tobin; the cabinet run lines up first, the empty drone keeps its distance
				var want: float = p.x if cab else p.x - facing * 60
				x += clampf((want - x) * 0.03, -0.9, 0.9)
				y = home_y + sin(t * 0.05) * 4
				cd -= 1
				if cd <= 0 and not calm(game) and p.state != "dead":
					if cab and absf(dx) < 10:
						state = "aim"; st = 0; game.audio.sfx("drone")
					elif not cab and absf(dx) < 150:
						tx = p.x; ty = p.y-14
						cards = absf(dx) > 85 or p.guard
						if elite and not p.guard:
							match read_pattern():
								"inside": cards = true
								"reach": cards = false
						state = "windup"; st = 0; game.audio.sfx("charge")
			"aim":
				st += 1
				if st <= 10: x += clampf((p.x - x) * 0.05, -0.6, 0.6)
				if st == 10: game.audio.sfx("tink")
				if st >= 22:
					cab = false; cab_fall = true; cx = x; cy = y + 9; cvy = 0.5
					state = "release"; st = 0; game.audio.sfx("swipe"); game.audio.sfx("drone_paper")
					game.fx.debris(x, y + 6, 6, ["#e8e0d0", "#d8ccb4"], 1.2)
			"release":
				st += 1; y -= 0.6
				if st > 20: state = "patrol"; cd = 80
			"windup":
				st += 1; y -= 0.3
				if st <= 14:
					tx = p.x; ty = p.y - 14
					if st == 14: game.audio.sfx("tink")
				if st >= 26:
					var d := Vector2(tx - x, ty - y)
					if not cards:
						var v := d.normalized() * 2.8
						vx = v.x; vy = v.y
						if vx != 0: facing = C.sgn(vx)
						state = "ram"; st = 0; game.audio.sfx("drone_dive")
					else:
						# a fan of razor-edged index cards that flutter down on Tobin
						var ang := d.angle()
						for k in 5:
							var a := ang + (k - 2) * 0.22
							Proj.fire(game, {"type": "card", "owner": "enemy", "x": x, "y": y + 2, "vx": cos(a) * 2.6, "vy": sin(a) * 2.6, "dmg": atk * 0.6, "w": 6.0, "h": 4.0, "life": 130})
						state = "climb"; st = 0
			"ram":
				st += 1; x += vx; y += vy
				var gx := int(floor(x / 16)); var gy := int(floor((y + 6) / 16))
				if st > 50 or game.room.solid(gx, gy) or game.room.solid(int(floor((x + facing * 9) / 16)), int(floor(y / 16))):
					state = "climb"; st = 0; vx = 0; vy = 0
					game.fx.spark(x, y + 4, 4, C.sodium, 1.2, 10)
			"climb":
				st += 1
				if not cards and st <= 20: return
				y += clampf(home_y - y, -1.1, 1.1)
				if absf(home_y - y) < 2: state = "patrol"; cd = 90 + randi() % 50
	func _update_cab(game) -> void:
		if crest > 0:
			crest -= 1; return
		if not cab_fall: return
		cvy = minf(cvy + 0.22, 5.0); cy += cvy
		var gx := int(floor(cx / 16)); var gy := int(floor((cy + 5) / 16))
		if game.room.solid(gx, gy) or (game.room.ch(gx, gy) == "=" and cvy > 0):
			cy = gy * 16 - 5; cab_fall = false; crest = 50
			game.audio.sfx("clang"); game.fx.shake(2, 8)
			game.fx.debris(cx, cy, 10, ["#2f333d", "#b88a52", "#e8e0d0", "#e8e0d0"])
		elif cy > game.room.ph + 20: cab_fall = false
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		if cab_fall or crest > 0:
			CastSprite.draw(ctx, "archdrone", "base", "cabinet", 1 if cab_fall else 0, cx - cam.x, cy - 4.6 - cam.y, facing)
		var stn := state == "stunned"
		var hot := state in ["aim", "windup", "ram"]
		var an := "hover"; var i := (t >> 1) % 3
		if stn: an = "stunned"; i = 0
		elif state == "aim": an = "drop"; i = 0
		elif state == "release" and st < 10: an = "drop"; i = 1
		elif state == "ram": an = "ram"; i = (t >> 1) % 2
		elif not cab: an = "empty"
		var v := Enemies.flash_v(self, "dead" if stn else ("alarm" if hot else "base"))
		var gc: Color = C.red if hot else Color("#4ab0ff")
		DroneFX.shadow(ctx, game, x, y + 6, cam, gc, t, not stn)
		DroneFX.trail(ctx, game, self, cam, C.red, state == "ram",
			func(gx, gy, a): CastSprite.draw(ctx, "archdrone", "alarm", "ram", 0, gx, gy, facing, 0.0, Color(1, 0.45, 0.45, a)))
		if not stn: DroneFX.thrust(ctx, game, sx, sy + 5, gc, t, 2.2 if state == "ram" else (1.4 if cab else 1.0))
		CastSprite.draw(ctx, "archdrone", v, an, i, sx, sy, facing)
		if stn:
			DroneFX.meltdown(ctx, game, x, y, cam, C.sodium, t)
			return
		var ep := CastSprite.pt("archdrone", an, i, "eye", Vector2(5, -2))
		var ex := sx + facing * ep.x; var ey := sy + ep.y
		if state == "patrol":
			DroneFX.holo(ctx, sx, sy, Color("#4ab0ff"), t, 12.0)
			DroneFX.scan(ctx, ex, ey, facing, Color("#4ab0ff"), t + int(x), 60.0)
			# old index cards shed from the cabinet as it hauls it around
			if cab and DroneFX.live(game) and t % 40 == 0: game.fx.debris(x + C.rnd(-4, 4), y + 10, 1, ["#e8e0d0"], 0.6)
		ctx.glow(ex, ey, gc, 14 if hot else 9, 0.75 if hot else 0.45)
		game.lights.push_back({"x": x, "y": y, "r": 24})

# ======================================================== Floor 4: retention agent
## Company security in a navy long coat. The black briefcase unfolds into a riot shield that blocks hits from the
## front; he swings it closed as a stun club (the opening is the recovery), or shoves forward behind it.
class Agent extends Base:
	var phase := 0.0; var cool := 40; var gcool := 0
	func parried(game) -> void:
		super.parried(game)
		state = "patrol"; st = 0; cool = 50
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Retention Agent", "hp": 42.0, "atk": 13.0, "def": 2.0, "xp": 20, "hw": 6.0, "h": 36.0, "drops": [["cell", 0.5], ["hp", 0.2]]})
		state = "patrol"
	func scan_points() -> Array: return [[Vector2(x - facing * 6, y - 22), "BACK: NO SHIELD"]]
	func attack_boxes() -> Array:
		if dazed > 0 or state in ["guard", "exposed"] or (state == "swing" and st >= 30): return []
		if state == "bash" and (st < 10 or st >= 26): return []
		var b := [box()]
		if state == "swing" and st >= 18 and st < 30:
			b.push_back(C.box(x if facing > 0 else x - 34, y - 30, 34, 14))
		if state == "bash":
			b.push_back(C.box(x if facing > 0 else x - 18, y - 34, 18, 30))
		return b
	func take_hit(game, dmg: float, src_x: float) -> bool:
		var front := C.sgn(src_x - x) == facing
		if front and (state == "guard" or (state == "bash" and st < 26)):
			game.audio.sfx("tink"); game.fx.spark(x + facing * 11, y - 24, 5, Color("#4ab0ff"))
			if state == "guard" and gcool <= 0 and absf(game.player.x - x) < 40 and not calm(game):
				state = "bash"; st = 0; vx = 0; game.audio.sfx("charge")
			return false
		var mult := 1.3 if state == "exposed" or (state == "swing" and st >= 30) else 1.0
		return super(game, dmg * mult, src_x)
	func update(game) -> void:
		tick()
		if dazed > 0:
			daze_update(game); return
		var p = game.player
		var dx: float = p.x - x; var dy: float = p.y - y
		if cool > 0: cool -= 1
		if gcool > 0: gcool -= 1
		var near: bool = absf(dx) < 160 and absf(dy) < 50 and p.state != "dead" and not calm(game)
		match state:
			"patrol":
				var sp := 0.6 if near else 0.35
				if near and dx != 0: facing = C.sgn(dx)
				if ground:
					hopping = false
					var blocked: bool = wall_ahead(game, facing) or hitWall != 0
					if blocked and near and hop_wall(game, facing): pass
					elif (ledge_ahead(game, facing) and not (near and p.y >= y and short_drop(game, facing))) or blocked:
						if near: vx = 0
						else: facing = -facing
					elif near and absf(dx) < 28: vx = 0
					else: vx = facing * sp
					phase += absf(vx) * 0.17
				if near and cool <= 0 and absf(dy) < 24:
					var response := read_pattern() if elite and ground and absf(dx) < 110 else ""
					if response == "reach":
						state = "guard"; st = 0; vx = 0; gcool = 20; game.audio.sfx("clang")
					elif response == "inside" and absf(dx) < 40 and can_step(game, facing):
						state = "bash"; st = 0; vx = 0; game.audio.sfx("charge")
					elif absf(dx) < 42:
						state = "swing"; st = 0; vx = 0; game.audio.sfx("charge")
					elif absf(dx) < 110 and (flash > 0 or p.guard or st >= 45):
						state = "guard"; st = 0; vx = 0; gcool = 20; game.audio.sfx("clang")
					else: st += 1
			"guard":
				# shield up, inching forward; drops it to swing once Tobin is close
				st += 1
				vx = facing * 0.35 if dx*facing > 30 and can_step(game,facing) else 0.0
				if dx*facing < 0:
					state = "exposed"; st = 0; vx = 0
				elif near and st > 50 and absf(dx) < 42: state = "swing"; st = 0; vx = 0; game.audio.sfx("charge")
				elif st > 110: state = "patrol"; cool = 30; st = 0
			"exposed":
				st += 1
				if st >= 32: state = "patrol"; st = 0; cool = 30
			"swing":
				st += 1
				if st < 18: vx = 0
				elif st == 18: vx = facing * 1.4; game.audio.sfx("emp")
				if st >= 18 and st < 30 and st % 2 == 0:
					var cp := CastSprite.pt("agent", "swing", 2, "case", Vector2(22, -26))
					game.fx.spark(x + facing * cp.x, y + cp.y, 2, Color("#4ab0ff"), 1.8, 8)
				if st > 52: state = "patrol"; cool = 60; st = 0
			"bash":
				st += 1
				if st == 10: game.audio.sfx("dash")
				vx = facing * 2.2 if st >= 10 and st < 26 and can_step(game,facing) else 0.0
				if st >= 26: state = "exposed"; st = 0
		physics(game)
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		var an := "walk"; var i := CastSprite.loop_index("agent", "walk", phase); var v := "base"
		if dazed > 0: an = "stagger"; i = 0 if dazed > 30 else 1
		elif state == "exposed": an = "stagger"; i = 1
		elif state == "guard" or (state == "bash" and st < 10): an = "guard"; i = (t / 20) % 2
		elif state == "bash": an = "bash"; i = 0
		elif state == "swing":
			an = "swing"; i = CastSprite.timed_index("agent", "swing", st)
			if st < 30: v = "charge"
		elif absf(vx) < 0.05: an = "idle"; i = 0
		CastSprite.draw(ctx, "agent", Enemies.flash_v(self, v), an, i, sx, sy, facing)
		var vp := CastSprite.pt("agent", an, i, "visor", Vector2(3, -33))
		ctx.glow(sx + facing * vp.x, sy + vp.y, Color("#4ab0ff"), 5, 0.5)
		if state == "swing" and st < 30:
			var cp := CastSprite.pt("agent", "swing", i, "case", Vector2(10, -20))
			ctx.glow(sx + facing * cp.x, sy + cp.y, Color("#4ab0ff"), 12, 0.8)

# =========================================================== Floor 4: data ghost
## A leftover of the Sim Floor: a flickering hologram of one of its people, repeating its one line. It looks
## harmless until Tobin is close, then it tears, lunges through him, fades and reappears somewhere nearby.
class DataGhost extends Base:
	func parried(game) -> void:
		super.parried(game)
		state = "idle"; cool = 70; st = 0; alpha = 1.0; vx = 0
	func on_hurt(game) -> void:
		var p = game.player
		if state == "glitch" and p.is_pulse() and p.attack.hit.has(self):
			state = "idle"; cool = 55; st = 0
			game.audio.sfx("glitch")
	func return_spot(game) -> float:
		# Reappear on the blind side only if the deck has room for the full figure.
		var p = game.player
		for side in [-p.facing, p.facing]:
			var nx: float = p.x + side*52
			if absf(nx-home_x)>80: continue
			var safe := true
			for foot in [nx-hw,nx+hw]:
				if not Phys.standable(game.room,foot,y+2): safe = false
				for height in [2,16,30,34]:
					if Phys.solid_at(game.room,foot,y-height): safe = false
			if safe: return nx
		return home_x
	const LINES := {"neighbor": "Morning, Tobin! Big day today, huh?", "vendor": "Two bowls? Two bowls."}
	var who := "neighbor"; var home_x := 0.0; var cool := 60; var alpha := 1.0; var line_t := 0
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Data Ghost", "hp": 16.0, "atk": 11.0, "def": 0.0, "xp": 14, "hw": 6.0, "h": 34.0, "knock": false, "drops": [["mp", 0.4]]})
		who = String(o.get("ghost", "neighbor")); home_x = x; state = "idle"; facing = int(o.get("facing", -1))
		line_t = randi() % 200
	func scan_points() -> Array:
		if state in ["fade", "gone"]: return []
		return [[Vector2(x, y - 20), "HITS WHEN SOLID"]]
	func attack_boxes() -> Array:
		if state in ["fade", "gone", "appear", "recover"]: return []
		if state == "idle" or state == "glitch": return []        # harmless-looking until it lunges
		return [box()]
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if state in ["fade", "gone"]: return false
		return super(game, dmg, src_x)
	func update(game) -> void:
		tick()
		var p = game.player
		var dx: float = p.x - x; var dy: float = p.y - y
		if cool > 0: cool -= 1
		line_t += 1
		match state:
			"idle":
				alpha = 0.85
				if not calm(game) and cool <= 0 and absf(dx) < 64 and absf(dy) < 30 and p.state != "dead":
					if elite and read_pattern() == "reach":
						state = "fade"; st = 0; vx = 0; game.audio.sfx("glitch")
						return
					state = "glitch"; st = 0; game.audio.sfx("glitch")
					if dx != 0: facing = C.sgn(dx)
			"glitch":
				st += 1
				if st >= 22:
					state = "lunge"; st = 0; vx = facing * 4.2; game.audio.sfx("dash")
			"lunge":
				st += 1
				if st % 2 == 0: game.fx.spark(x - facing * 6, y - 18, 2, C.cyan, 1.0, 10)
				if st > 14 or wall_ahead(game, facing):
					vx = 0; state = "recover"; st = 0; alpha = 1.0
					game.fx.spark(x, y - 18, 5, C.cyan, 1.2, 10)
			"recover":
				st += 1; vx = 0
				if st >= 24: state = "fade"; st = 0
			"fade":
				st += 1; alpha = 1.0 - st / 30.0; vx = 0
				if st >= 30:
					state = "gone"; st = 0
					x = return_spot(game)
			"gone":
				st += 1; alpha = 0.0
				if st > 50: state = "appear"; st = 0; game.audio.sfx("menu")
			"appear":
				st += 1; alpha = st / 30.0
				if st >= 30: state = "idle"; cool = 80
		physics(game)
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		if alpha <= 0.02: return
		var sx := x - cam.x; var sy := y - cam.y
		var tear := state == "glitch" or state == "lunge" or flash > 0
		var an := "talk" if state == "idle" and (line_t % 200) < 90 else "idle"
		var i := (t / 10) % 4 if an == "talk" else (t / 40) % 4
		# flicker: drop out for a frame or two now and then
		if not tear and (t + int(home_x)) % 97 < 3: return
		var a := alpha * (0.55 + 0.1 * sin(t * 0.3))
		var cyan := Color(0.45, 0.95, 1.0, a)
		if tear:
			CastSprite.draw(ctx, who, "base", an, i, sx - 2, sy, facing, 0.0, Color(1.0, 0.25, 0.85, a * 0.5))
		# draw in horizontal bands so some can tear sideways
		var h0 := 44.0; var n := 7
		for b in n:
			var top := h0 - b * h0 / n; var bot := h0 - (b + 1) * h0 / n
			var dxb := 0.0
			if tear and randf() < 0.45: dxb = C.rnd(-4, 4)
			elif (t / 3 + b * 7) % 53 == 0: dxb = C.rnd(-2, 2)
			CastSprite.draw_band(ctx, who, "base", an, i, sx, sy, facing, top, maxf(bot, -2.0), dxb, cyan)
		ctx.glow(sx, sy - 18, C.cyan, 20, 0.18 * alpha)
		if state == "idle" and (line_t % 200) < 90:
			var s: String = LINES.get(who, "...")
			var jx: float = 0.0
			if (t % 30) < 3: jx = C.rnd(-1, 1)
			ctx.text(s, sx + jx, sy - 50, C.rgba(C.cyan, 0.85), 1, "center")

# ===================================================== Floor 4 sub-boss: Records Custodian
## One of the Custodian's four rack drones. It orbits him, forms his shield wall, gets thrown, and drops its rack
## when whipped (then flies back to its dock on his back frame to reload). Only dies with the Custodian.
class RackDrone extends Base:
	# The Custodian owns its drones; don't keep the encounter alive after room exit.
	var _owner_ref: WeakRef
	var boss_ref:
		get: return _owner_ref.get_ref() if _owner_ref != null else null
		set(value): _owner_ref = weakref(value)
	var idx := 0
	var loaded := true; var mode := "orbit"; var mt := 0
	var tx := 0.0; var ty := 0.0
	var falls: Array = []   # loose canisters: {x, y, vx, vy, t}
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Rack Drone", "hp": 999.0, "atk": 12.0, "def": 0.0, "xp": 0, "hw": 6.0, "h": 14.0, "machine": true, "gravity": false, "knock": false, "drops": []})
	func scan_points() -> Array:
		if loaded and mode in ["orbit", "wall", "shuffle"]: return [[Vector2(x, y + 4), "RACK"]]
		return []
	func box() -> Dictionary: return C.box(x - 6, y - 8, 12, 16)
	func attack_boxes() -> Array:
		var b: Array = []
		if mode == "throw": b.push_back(box())
		for c in falls: b.push_back(C.box(c.x - 5, c.y - 6, 10, 12))
		return b
	func take_hit(game, _dmg: float, _src_x: float) -> bool:
		if dead: return false
		if not loaded or mode in ["dock", "throw"]:
			game.audio.sfx("tink"); game.fx.spark(x, y, 3, C.sodium); return false
		drop_rack(game, 0.0)
		flash = 10; game.audio.sfx("clang"); game.hitstop = maxi(game.hitstop, 2)
		game.fx.spark(x, y + 4, 6, C.sodium, 1.8, 12)
		if boss_ref != null: boss_ref.rack_lost(game, self)
		return true
	func drop_rack(_game, vx0: float) -> void:
		if not loaded: return
		loaded = false
		falls.push_back({"x": x, "y": y + 6, "vx": vx0, "vy": 0.4, "t": 0})
		go_dock()
	func go_dock() -> void:
		mode = "dock"; mt = 0
	func throw_at(px: float, py: float, spd: float) -> void:
		mode = "throw"; mt = 0
		g.audio.sfx("drone_dive")
		var d := Vector2(px - x, py - y).normalized() * spd
		vx = d.x; vy = d.y
	func update(game) -> void:
		tick(); mt += 1
		_update_falls(game)
		if boss_ref == null or boss_ref.dead: return
		match mode:
			"throw":
				x += vx; y += vy
				var hit_wall: bool = game.room.solid(int(floor(x / 16)), int(floor((y + 6) / 16)))
				if hit_wall or mt > 80 or y > game.room.ph:
					loaded = false
					game.audio.sfx("break"); game.fx.shake(2, 8)
					game.fx.debris(x, y, 10, ["#94683a", "#d4ab74", "#22252d", "#e8e0d0"])
					go_dock()
			"dock":
				var dp: Vector2 = boss_ref.dock_pos(idx)
				x += clampf(dp.x - x, -3.0, 3.0); y += clampf(dp.y - y, -3.0, 3.0)
				if mt > int(boss_ref.reload_time()):
					loaded = true; mode = "orbit"; mt = 0
					game.fx.spark(x, y + 4, 4, Color("#4ab0ff"), 1.2, 10)
			_:
				# orbit / wall / shuffle: chase the target the Custodian gives us
				x += (tx - x) * 0.16; y += (ty - y) * 0.16
	func _update_falls(game) -> void:
		for c in falls:
			c.t += 1; c.vy = minf(c.vy + 0.24, 5.0); c.x += c.vx; c.y += c.vy
			var gx := int(floor(c.x / 16)); var gy := int(floor((c.y + 6) / 16))
			if game.room.solid(gx, gy) or (game.room.ch(gx, gy) == "=" and c.vy > 0) or c.y > game.room.ph:
				c.t = -1
				game.audio.sfx("break"); game.fx.shake(2, 6)
				game.fx.debris(c.x, c.y, 10, ["#94683a", "#d4ab74", "#22252d", "#e8e0d0"])
				game.fx.spark(c.x, c.y, 5, Color("#4ab0ff"), 1.6, 10)
		falls = falls.filter(func(c): return c.t >= 0)
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		for c in falls:
			CastSprite.draw(ctx, "custodian", "base", "canister", (int(c.t) / 5) % 4, c.x - cam.x, c.y - cam.y + 11.2, 1)
		if dead: return
		var sx := x - cam.x; var sy := y - cam.y
		var an := "rack" if loaded else "rack_empty"
		var v := Enemies.flash_v(self, "angry" if mode == "throw" or (boss_ref != null and boss_ref.angry) else "base")
		var f := facing
		if boss_ref != null: f = boss_ref.facing
		var blue := Color("#4ab0ff")
		var hot: Color = C.red if mode == "throw" else blue
		if boss_ref != null and mode in ["orbit", "wall", "shuffle", "dock"]:
			# energy leash back to the Custodian's core, pulses running out along it
			var bx: float = boss_ref.x - cam.x; var by: float = boss_ref.y - 40 - cam.y
			var mid := Vector2((sx + bx) / 2, (sy + by) / 2 + 10 + sin(t * 0.07 + idx) * 4)
			var pts := PackedVector2Array()
			for k in 9:
				var u := k / 8.0
				pts.push_back(Vector2(sx, sy).lerp(mid, u).lerp(mid.lerp(Vector2(bx, by), u), u))
			ctx.poly_stroke(pts, C.rgba(blue, 0.18 if mode != "dock" else 0.35), 1, false)
			var u2 := fmod(t * 0.03 + idx * 0.25, 1.0)
			var pp: Vector2 = pts[int(u2 * 8)]
			ctx.glow(pp.x, pp.y, blue, 5, 0.6)
		DroneFX.trail(ctx, game, self, cam, C.red, mode == "throw")
		DroneFX.thrust(ctx, game, sx, sy + 8, hot, t + idx * 5, 2.0 if mode == "throw" else 0.8)
		CastSprite.draw(ctx, "custodian", v, an, (t >> 1) % 3, sx, sy + 11.2, f)
		if mode == "dock" and DroneFX.live(game) and t % 6 == 0:
			game.fx.spark(x + C.rnd(-4, 4), y + 6, 1, blue, 0.6, 12)
		if mode == "shuffle" and loaded:
			var beam := maxf(0.0, boss_ref.y - y - 10)
			ctx.fill_rect(roundf(sx) - 1, sy + 10, 2, beam, C.rgba(Color("#4ab0ff"), 0.3 if (t >> 1) % 2 else 0.12))
			ctx.fill_rect(roundf(sx) - 6, sy + 10 + beam - 1, 12, 1, C.rgba(Color("#4ab0ff"), 0.45))
		game.lights.push_back({"x": x, "y": y, "r": 18})

## The archive's keeper. Throws its rack drones, pulls them in as a shield wall, or flings them up to rain racks
## down. Openings: after a throw (fewer racks round it), the wall breaking (whip two racks off), and its recovery.
class Custodian extends Base:
	var phase := 0.0; var next := 60.0
	var drones: Array = []
	var angry := false
	var hinted := {}
	var shuffle_x: Array = []
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Records Custodian", "hp": 520.0, "atk": 19.0, "def": 2.0, "xp": 320, "hw": 12.0, "h": 60.0, "boss": true, "knock": false, "drops": []})
		state = "dormant"; facing = -1
	func wake(game) -> void:
		if state != "dormant": return
		state = "intro"; st = 0
		for i in 4:
			var d := RackDrone.new(game, {"x": x, "y": y - 60})
			d.boss_ref = self; d.idx = i; d.spec = {"type": "rackdrone"}
			var dp := dock_pos(i); d.x = dp.x; d.y = dp.y; d.mode = "dock"; d.mt = 9999
			drones.push_back(d); game.enemies.push_back(d)
	func reload_time() -> float: return 135.0 if angry else 210.0
	func dock_pos(i: int) -> Vector2:
		var an := "idle"
		var p := CastSprite.pt("custodian", an, 0, "dock%d" % i, Vector2(-7, -51))
		return Vector2(x + facing * p.x, y + p.y - 4)
	func loaded() -> Array: return drones.filter(func(d): return d.loaded and d.mode in ["orbit", "wall"])
	func hint(game, k: String, msg: String) -> void:
		if not hinted.has(k): hinted[k] = true; game.fx.toast(msg, C.cyan)
	func attack_boxes() -> Array:
		var b: Array = []
		if state in ["walk", "wall"]: b.push_back(C.box(x - hw + 2, y - h + 8, hw * 2 - 4, h - 8))
		# backhand: from inside his own guard out to 44 px, low enough to catch a crouching Tobin
		if state == "swat" and st >= 16 and st < 26: b.push_back(C.box(x - 6 if facing > 0 else x - 38, y - 44, 44, 40))
		# stomp: gauntlets into the floor, a low shock ring on both sides (jump it)
		if state == "stomp" and st >= 20 and st < 30:
			var r := 22.0 + (st - 20) * 3.5
			b.push_back(C.box(x - r, y - 14, r * 2, 14))
		return b
	func go(s: String) -> void:
		state = s; st = 0; vx = 0
		var sd := C.sgn(g.player.x - x)
		if sd != 0 and s != "stagger": facing = sd
	func done() -> void:
		state = "walk"; st = 0
		next = (20 + C.rnd(16)) if angry else (34 + C.rnd(22))
	func parried(game) -> void:
		if state == "swat": go("stagger"); game.audio.sfx("clang"); game.fx.num(x, y - h - 10, "PARRIED", C.sodium)
	func rack_lost(game, _d) -> void:
		hint(game, "rack", "Rack knocked loose. Fewer racks, fewer walls.")
		if state == "wall" and loaded().size() < 2:
			go("stagger"); game.audio.sfx("collapse"); game.fx.num(x, y - h - 10, "WALL DOWN", C.sodium)
			for d in drones:
				if d.mode == "wall": d.mode = "orbit"
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if state in ["dormant", "intro", "defeat"]: return false
		var front := C.sgn(src_x - x) == facing
		if state == "wall" and front and loaded().size() >= 2:
			game.audio.sfx("tink"); game.fx.spark(x + facing * 24, y - 30, 5, C.sodium)
			hint(game, "block", "The racks block you. Whip the drones holding them.")
			return false
		var m := 1.0
		if state == "stagger": m = 2.0
		elif state == "recover": m = 1.4
		var ok := super(game, dmg * m, src_x)
		if ok and not angry and hp < max_hp * 0.5 and hp > 0:
			angry = true
			game.fx.show_banner("REINDEXING", "THE CUSTODIAN SPEEDS UP", C.sodium, 120)
			game.audio.sfx("roar"); game.fx.shake(4, 20)
		return ok
	func die(game) -> void:
		if state == "defeat": return
		hp = 0; state = "defeat"; st = 0; vx = 0; invuln = true
		for d in drones:
			if d.loaded: d.drop_rack(game, C.rnd(-1, 1))
		game.audio.sfx("collapse"); game.fx.shake(5, 30)
	func on_die(game) -> void:
		for d in drones:
			if not d.dead: d.dead = true; game.fx.explode(d.x, d.y, C.sodium, 0.6)
		game.on_boss_defeated(self)
	func update(game) -> void:
		tick(); st += 1
		var p = game.player
		var dx: float = p.x - x
		_steer_drones(game)
		if state == "dormant": physics(game); return
		if state == "intro":
			invuln = true
			if st > 90:
				state = "walk"; st = 0; invuln = false; next = 50
			physics(game); return
		if state == "defeat":
			if st % 7 == 0: game.fx.explode(x + C.rnd(-14, 14), y - C.rnd(10, 56), C.sodium if randf() < 0.6 else C.cyan, 0.7)
			if st % 12 == 0: game.audio.sfx("explode")
			if st > 110:
				game.fx.explode(x, y - 30, C.sodium, 3.0); game.fx.shake(6, 30)
				super.die(game)
			physics(game); return
		var sp := 0.86 if angry else 0.64
		match state:
			"walk":
				if dx != 0: facing = C.sgn(dx)
				# Close through whip range, especially while the racks reload.
				vx = facing * sp if absf(dx) > 31 else 0.0
				phase += absf(vx) * 0.12
				# crowding him makes him act fast: hugging is the worst place to stand
				next -= 3 if absf(dx) < 50 else 1
				if next <= 0 and p.state != "dead":
					var n := loaded().size()
					var behind: bool = C.sgn(dx) != facing and absf(dx) > 2
					var read := read_pattern()
					if read == "reach" and n >= 3: go("wall")
					elif read == "inside" and absf(dx) < 46: go("stomp")
					elif absf(dx) < 26 or (behind and absf(dx) < 46) or (absf(dx) < 46 and randf() < 0.35): go("stomp")
					elif absf(dx) < 46: go("swat")
					elif n >= 3 and absf(dx) < 118 and randf() < 0.35: go("wall")
					elif n >= 2 and randf() < 0.3: go("call")
					elif n >= 1: go("throw")
					else: next = 6
			"throw":
				# Each release gets its own cue. Disarm the remaining drones to cancel the second.
				if (st == 1 or (angry and st == 26)) and not loaded().is_empty():
					game.audio.sfx("charge")
				if st == 22 or (angry and st == 42):
					var L := loaded()
					if not L.is_empty():
						var best = L[0]
						for d in L:
							if absf(d.x - p.x) < absf(best.x - p.x): best = d
						best.throw_at(p.x, p.y - 18, 3.4 if angry else 3.0)
						game.audio.sfx("shot")
				if st > (48 if angry else 40) or (st > 22 and loaded().is_empty()):
					state = "recover"; st = 0
			"recover":
				vx = 0
				if st == 1: game.fx.spark(x, y - 40, 5, C.sodium, 1.2, 12)
				if st > (32 if angry else 38): done()
			"wall":
				# Commit to one side so a dash behind the shield earns a clean hit.
				vx = facing * sp if dx * facing > 34 else 0.0
				if st == 1:
					for d in loaded(): d.mode = "wall"
					game.audio.sfx("clunk")
				if st >= 96 or (st >= 42 and dx * facing < 40):
					for d in drones:
						if d.mode == "wall": d.mode = "orbit"
					if dx * facing < 0 or p.state == "dead": go("recover")
					elif absf(dx) < 40: go("swat")
					else: go("throw")
			"call":
				vx = 0
				if st == 10:
					shuffle_x = []
					var L := loaded()
					var k := 0
					for d in L:
						d.mode = "shuffle"
						var off: float = [0.0, -44.0, 44.0, -88.0][k % 4]
						shuffle_x.append(clampf(p.x + off, 40.0, game.room.pw - 40.0)); k += 1
					game.audio.sfx("charge")
				if st == (52 if angry else 64):
					for d in drones:
						if d.mode == "shuffle": d.drop_rack(game, 0.0)
					game.audio.sfx("swipe")
				if st > 90:
					state = "recover"; st = 0
			"swat":
				if st == 16: vx = facing * 1.2; game.audio.sfx("swipe")
				if st > 40:
					if angry and absf(dx) < 54 and p.state != "dead": go("stomp")
					else: go("recover")
			"stomp":
				vx = 0
				if st == 1: game.audio.sfx("charge")
				if st == 20:
					game.audio.sfx("slam"); game.fx.shake(4, 14)
					game.fx.debris(x - 14, y - 2, 6); game.fx.debris(x + 14, y - 2, 6)
				if st >= 20 and st < 30 and st % 2 == 0:
					var r := 22.0 + (st - 20) * 3.5
					game.fx.spark(x - r, y - 3, 2, C.sodium, 1.2, 10); game.fx.spark(x + r, y - 3, 2, C.sodium, 1.2, 10)
				if st > (44 if angry else 52):
					state = "recover"; st = 0
			"stagger":
				vx = 0
				if st > 80: done()
		physics(game)
	func _steer_drones(game) -> void:
		var wall_k := 0
		var shuf_k := 0
		for d in drones:
			var i: int = d.idx
			if d.mode == "orbit":
				var a: float = t * (0.045 if angry else 0.03) + i * TAU / 4.0
				d.tx = x - facing * 4 + cos(a) * 34; d.ty = y - 44 + sin(a) * 14
			elif d.mode == "wall":
				d.tx = x + facing * 26; d.ty = y - 10 - wall_k * 17; wall_k += 1
			elif d.mode == "shuffle":
				var sxp: float = shuffle_x[shuf_k] if shuf_k < shuffle_x.size() else x
				d.tx = sxp; d.ty = maxf(40.0, y - 150); shuf_k += 1
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		var an := "walk"; var i := CastSprite.loop_index("custodian", "walk", phase)
		match state:
			"dormant": an = "dormant"; i = 0
			"intro":
				var k := minf(1.0, st / 70.0)
				an = "intro"; i = clampi(int(k * 4.0), 0, 3)
			"throw": an = "throw"; i = CastSprite.timed_index("custodian", "throw", st)
			"recover": an = "throw"; i = 3
			"wall": an = "wall"; i = (t / 20) % 2
			"call": an = "call"; i = CastSprite.timed_index("custodian", "call", st)
			"swat": an = "swat"; i = CastSprite.timed_index("custodian", "swat", st)
			"stomp": an = "stomp"; i = CastSprite.timed_index("custodian", "stomp", st)
			"stagger": an = "stagger"; i = 0 if st < 40 else 1
			"defeat": an = "stagger" if st < 40 else "kneel"; i = 0
			_:
				if absf(vx) < 0.05: an = "idle"; i = (t / 60) % 2
		CastSprite.draw(ctx, "custodian", Enemies.flash_v(self, "angry" if angry else "base"), an, i, sx, sy, facing)
		var vp := CastSprite.pt("custodian", an, i, "visor", Vector2(4, -52))
		var col: Color = C.red if angry else Color("#4ab0ff")
		if state != "defeat": ctx.glow(sx + facing * vp.x, sy + vp.y, col, 8, 0.6)
		if state == "swat" and st < 16:
			var hp2 := CastSprite.pt("custodian", an, i, "hand", Vector2(8, -30))
			ctx.glow(sx + facing * hp2.x, sy + hp2.y, C.sodium, 10, 0.6)
		if state == "stomp" and st < 20:
			var hp3 := CastSprite.pt("custodian", an, i, "hand", Vector2(0, -56))
			ctx.glow(sx + facing * hp3.x, sy + hp3.y, C.sodium, 12, 0.5 + st * 0.02)

# ===================================================== Floor 4 main boss: the Founder's Proxy + the Continuity Engine
## The engine's spots in the Continuity Lab (room px). The drum itself is the f4_lab parallax layer; the room is one
## screen wide so it never scrolls.
const ENGINE_HANG := Vector2(123, 128)          # where the Proxy hangs (feet) in phase 2
const ENGINE_BUNDLE := Vector2(116, 146)        # the cable bundle under the drum: the weak point
const ENGINE_ANCHORS := [Vector2(98, 86), Vector2(112, 80), Vector2(134, 80), Vector2(148, 86)]
const ENGINE_TOPS := [Vector2(102, 70), Vector2(115, 64), Vector2(131, 64), Vector2(144, 70)]
const ENGINE_MOUTHS := [Vector2(52, 98), Vector2(196, 96), Vector2(123, 74)]

## An archived memory thrown by the engine: a cyan ghost of someone Tobin knew. Whip it and it flies back into the
## Proxy. Not a real enemy: it can't be killed, only sent back or left to fade.
class MemoryGhost extends Base:
	const LINES := {"vosk": "Lockdown engaged.", "crewmate": "Night shift again, Krall?", "zaeden": "Don't go up there, Tobin."}
	const ANIM := {"vosk": "walk", "crewmate": "idle", "zaeden": "idle"}
	const HGT := {"vosk": 62.0, "crewmate": 46.0, "zaeden": 44.0}
	var who := "zaeden"; var boss_ref = null; var life := 0; var alpha := 0.0; var back := false
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Archived Memory", "hp": 999.0, "atk": 14.0, "def": 0.0, "xp": 0, "hw": 7.0, "h": 30.0, "gravity": false, "knock": false, "drops": []})
		who = String(o.get("who", "zaeden")); state = "fly"
	func scan_points() -> Array:
		if back or state != "fly": return []
		return [[Vector2(x, y - 13), "SEND IT BACK"]]
	func box() -> Dictionary: return C.box(x - 7, y - 26, 14, 26)
	func attack_boxes() -> Array:
		if back or alpha < 0.6 or state != "fly": return []
		return [box()]
	func take_hit(game, _dmg: float, _src_x: float) -> bool:
		if dead or back or state != "fly": return false
		back = true; life = 0
		var tgt := Vector2(boss_ref.x, boss_ref.y - 30) if boss_ref != null else Vector2(x, y - 100)
		var d := (tgt - Vector2(x, y - 13)).normalized() * 4.4
		vx = d.x; vy = d.y; flash = 8
		game.audio.sfx("clang"); game.fx.spark(x, y - 13, 8, C.cyan, 2.2, 14); game.hitstop = maxi(game.hitstop, 3)
		return true
	func update(game) -> void:
		tick(); life += 1
		if boss_ref == null or boss_ref.state in ["defeat", "free", "fallen"]: state = "fade"
		if state == "fade":
			alpha -= 0.05
			if alpha <= 0: dead = true
			return
		alpha = minf(1.0, alpha + 0.05)
		if back:
			var tgt := Vector2(boss_ref.x, boss_ref.y - 30)
			var d := (tgt - Vector2(x, y - 13)).normalized() * 4.6
			vx = d.x; vy = d.y
			x += vx; y += vy
			if life % 2 == 0: game.fx.spark(x, y - 13, 1, C.cyan, 0.6, 10)
			if Vector2(x, y - 13).distance_to(tgt) < 16:
				boss_ref.mem_hit(game, self); dead = true
			return
		var p = game.player
		if life < 50:   # homes in a little, then commits
			var d := (Vector2(p.x, p.y - 16) - Vector2(x, y - 13)).normalized() * 1.7
			vx += (d.x - vx) * 0.06; vy += (d.y - vy) * 0.06
		x += vx; y += vy
		if life > 260 or y > game.room.ph + 20 or x < -20 or x > game.room.pw + 20: state = "fade"
	func draw(ctx: Ctx, cam: Vector2, _game) -> void:
		if alpha <= 0.02: return
		var sx := x - cam.x; var sy := y - cam.y
		var an: String = ANIM[who]
		var i := (t / 12) % 2
		var a := alpha * (0.6 + 0.1 * sin(t * 0.35))
		var col := Color(0.45, 0.95, 1.0, a) if not back else Color(0.85, 1.0, 1.0, a)
		var h0: float = HGT[who]; var n := 6
		var f := C.sgn(vx)
		if f == 0: f = facing
		for b in n:
			var top := h0 - b * h0 / n; var bot := h0 - (b + 1) * h0 / n
			var dxb := 0.0
			if (t / 2 + b * 5) % 23 == 0: dxb = C.rnd(-3, 3)
			CastSprite.draw_band(ctx, who, "base", an, i, sx, sy + 8, f, top, maxf(bot, -2.0), dxb, col)
		ctx.glow(sx, sy - 14, C.cyan, 18, 0.22 * alpha)
		if not back and life < 70:
			ctx.text(LINES[who], clampf(sx, 60.0, 324.0), maxf(sy - h0 - 2, 44.0), C.rgba(C.cyan, 0.8 * alpha), 1, "center")

## The glowing cable bundle under the drum. Whip it three times and the engine stalls and drops the Proxy.
class EngineCable extends Base:
	var boss_ref = null
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Cable Bundle", "hp": 999.0, "atk": 0.0, "def": 0.0, "xp": 0, "hw": 14.0, "h": 30.0, "gravity": false, "knock": false, "machine": true, "drops": []})
	func scan_points() -> Array:
		if not live(): return []
		return [[Vector2(x, y), "CABLE BUNDLE"]]
	func box() -> Dictionary: return C.box(x - 14, y - 16, 28, 32)
	func attack_boxes() -> Array: return []
	func live() -> bool: return boss_ref != null and boss_ref.state in ["engine", "memories", "sweepbeam"]
	func take_hit(game, _dmg: float, _src_x: float) -> bool:
		if not live(): return false
		flash = 10
		boss_ref.bundle_hit(game)
		return true
	func update(_game) -> void:
		tick()
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		if boss_ref == null or not live(): return
		var sx := x - cam.x; var sy := y - cam.y
		var k: int = boss_ref.bundle_hits
		var pul := 0.55 + 0.3 * sin(t * 0.18)
		var col: Color = C.white if flash > 0 else Color("#4ab0ff")
		ctx.glow(sx, sy, col, 26, pul)
		ctx.glow(sx, sy - 6, col, 12, pul * 0.8)
		var bx := roundf(sx - 15); var by := roundf(sy - 17)     # pulsing target bracket round the bundle
		var bc := C.rgba(col, 0.45 + 0.35 * sin(t * 0.18))
		for cx in [bx, bx + 27]:
			ctx.fill_rect(cx, by, 3, 1, bc); ctx.fill_rect(cx, by + 33, 3, 1, bc)
		ctx.fill_rect(bx, by, 1, 5, bc); ctx.fill_rect(bx, by + 29, 1, 5, bc)
		ctx.fill_rect(bx + 29, by, 1, 5, bc); ctx.fill_rect(bx + 29, by + 29, 1, 5, bc)
		for j in 5:   # light running down the cables into the floor box
			var u := fmod(t * 0.03 + j * 0.2, 1.0)
			ctx.fill_rect(roundf(sx - 10 + j * 5), roundf(sy - 16 + u * 30), 2, 3, C.rgba(Color("#c8e6ff"), 0.7))
		for j in k:    # damage: sparking breaks
			if (t + j * 7) % 9 < 4: game.fx.spark(sx + cam.x - 8 + j * 8, sy + cam.y - 4, 1, C.sodium, 0.8, 8)

## The Archives' director, overwritten by the founder and wired into the Continuity Engine by his neck cables.
## Phase 1 on foot: cane thrust, low sweep, cane hook (pulls Tobin in), calls archive drones. Openings: after a
## thrust, and while his arm is raised. Phase 2 (half HP): the cables haul him up into the drum. The engine throws
## archived memories (whip them back into him) and sweeps the floor. Whip the cable bundle three times to stall it:
## he drops to the floor for a hit window. Defeat: the cables snap and he is himself again for one line.
class Proxy extends Base:
	var memories_next := true
	var next := 60.0; var phase := 1; var bundle_hits := 0
	var hinted := {}
	var drones: Array = []
	var cable_ent = null
	var hooked := false
	var mem_left := 0; var mem_k := 0
	var beam_x := 0.0; var beam_dir := 1
	var from := Vector2.ZERO
	var snap_t := 0
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Zarzant Khederian", "hp": 640.0, "atk": 20.0, "def": 2.0, "xp": 500, "hw": 8.0, "h": 44.0, "boss": true, "knock": false, "drops": []})
		state = "dormant"; facing = -1
	func scan_points() -> Array:
		if phase == 1 and state in ["walk", "thrust", "recover", "call", "sweep", "hook", "stagger"]:
			return [[Vector2(x, y - 28), "OPEN AFTER LUNGE"]]
		return []
	func wake(game) -> void:
		if state != "dormant": return
		state = "intro"; st = 0
		cable_ent = EngineCable.new(game, {"x": ENGINE_BUNDLE.x, "y": ENGINE_BUNDLE.y})
		cable_ent.boss_ref = self; cable_ent.spec = {"type": "enginecable"}
		game.enemies.push_back(cable_ent)
	func hint(game, k: String, msg: String) -> void:
		if not hinted.has(k): hinted[k] = true; game.fx.toast(msg, C.cyan)
	func hanging() -> bool: return state in ["engine", "memories", "sweepbeam"]
	func box() -> Dictionary:
		if state in ["stall", "free", "fallen"]: return C.box(x - 8, y - 28, 16, 28)
		return C.box(x - hw, y - h, hw * 2, h)
	func attack_boxes() -> Array:
		var b: Array = []
		match state:
			"walk": b.push_back(C.box(x - hw + 2, y - h + 6, hw * 2 - 4, h - 6))
			"thrust":
				if st >= 20 and st < 30: b.push_back(C.box(x + (8 if facing > 0 else -50), y - 34, 42, 10))
			"sweep":
				if st >= 16 and st < 26: b.push_back(C.box(x + (4 if facing > 0 else -44), y - 16, 40, 16))
			"sweepbeam":
				if st >= 54: b.push_back(C.box(beam_x - 6, game_floor() - 16, 12, 16))
		return b
	func game_floor() -> float: return 11 * 16.0
	func go(s: String) -> void:
		state = s; st = 0; vx = 0
		var sd := C.sgn(g.player.x - x)
		if sd != 0 and s != "stagger": facing = sd
	func done() -> void:
		state = "walk" if phase == 1 else "engine"; st = 0
		next = (40 + C.rnd(30)) if phase == 1 else (70 + C.rnd(40))
	func parried(game) -> void:
		if state in ["thrust", "sweep"]:
			go("stagger"); game.audio.sfx("clang"); game.fx.num(x, y - h - 10, "PARRIED", C.sodium)
	func mult() -> float:
		match state:
			"stagger": return 1.6
			"recover", "call": return 1.4
			"stall": return 1.5
		return 1.0
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if state in ["dormant", "intro", "lift", "relift", "drop", "defeat", "free", "fallen"]: return false
		if hanging():
			game.audio.sfx("tink"); game.fx.spark(x, y - 24, 4, Color("#4ab0ff"))
			hint(game, "hang", "The engine shields him. Whip the cable bundle under the drum, or send a memory back.")
			return false
		return _hurt(game, dmg * mult(), src_x)
	func _hurt(game, dmg: float, src_x: float) -> bool:
		var was_invuln := invuln
		invuln = false
		var ok := super.take_hit(game, dmg, src_x)
		invuln = was_invuln
		if ok and phase == 1 and hp <= max_hp * 0.5 and hp > 0: start_lift(game)
		return ok
	func mem_hit(game, m) -> void:
		if state in ["defeat", "free", "fallen", "lift"]: return
		game.fx.explode(x, y - 30, C.cyan, 0.8)
		_hurt(game, 26.0, m.x)
		hint(game, "mem", "Memories hurt him. Keep sending them back.")
	func bundle_hit(game) -> void:
		bundle_hits += 1
		game.audio.sfx("clang"); game.fx.spark(ENGINE_BUNDLE.x, ENGINE_BUNDLE.y, 8, C.sodium, 2.0, 14); game.fx.shake(2, 8)
		game.hitstop = maxi(game.hitstop, 3)
		if bundle_hits >= 3:
			bundle_hits = 0
			state = "drop"; st = 0; vy = 0
			game.audio.sfx("collapse"); game.fx.shake(4, 20)
			game.fx.num(ENGINE_BUNDLE.x, ENGINE_BUNDLE.y - 30, "ENGINE STALLED", C.sodium)
			hint(game, "stall", "The engine stalled. He's on the floor: hit him!")
	func die(game) -> void:
		if state in ["defeat", "free", "fallen"]: return
		hp = 0; state = "defeat"; st = 0; vx = 0; vy = 0; invuln = true; snap_t = 0
		_clear_drones(game)
		game.audio.sfx("collapse"); game.fx.shake(5, 30)
	func _clear_drones(game) -> void:
		for d in drones:
			if not d.dead: d.dead = true; game.fx.explode(d.x, d.y, C.sodium, 0.6)
		drones = []
	func start_lift(game) -> void:
		phase = 2; state = "lift"; st = 0; vx = 0; invuln = true; from = Vector2(x, y)
		_clear_drones(game)
		game.audio.sfx("roar"); game.fx.shake(5, 40)
		game.fx.show_banner("THE CONTINUITY ENGINE", "ADRYEL OSTRANDER, ARCHIVED", Color("#4ab0ff"), 150)
		game.fx.toast("FOUNDER: You walked through my whole life to get here, Mr. Krall.", Color("#4ab0ff"))
		game.fx.toast("FOUNDER: Now you can be part of it.", Color("#4ab0ff"))
	func cables_from() -> Vector2:
		var an := _anim()
		var p := CastSprite.pt("proxy", an[0], an[1], "port", Vector2(-1, -38))
		return Vector2(x + facing * p.x, y + p.y)
	func update(game) -> void:
		tick(); st += 1
		var p = game.player
		var dx: float = p.x - x
		drones = drones.filter(func(d): return not d.dead)
		match state:
			"dormant":
				physics(game); return
			"intro":
				invuln = true
				if st == 30: game.fx.toast("KHEDERIAN: Mr. Krall. The founder has been expecting you.", C.sodium)
				if st > 100:
					invuln = false; state = "walk"; st = 0; next = 40
				physics(game); return
			"defeat":
				if st == 1:
					for k in 6: game.fx.spark(x, y - 40, 4, Color("#4ab0ff"), 2.4, 18)
					game.audio.sfx("explode")
				if y < game_floor() - 0.5:
					vy = minf(vy + 0.3, 6.0); y = minf(y + vy, game_floor())
				if st % 9 == 0 and st < 90: game.fx.spark(x - facing * 4, y - 30, 3, Color("#4ab0ff"), 1.6, 12)
				if st == 120:
					state = "free"; st = 0
					game.on_boss_defeated(self)
				return
			"free":
				if st > 20 and game.dialog == null: state = "fallen"; st = 0; game.audio.sfx("land")
				return
			"fallen":
				return
			"lift":
				var k := minf(1.0, st / 90.0)
				var e := k * k * (3.0 - 2.0 * k)
				x = lerpf(from.x, ENGINE_HANG.x, e); y = lerpf(from.y, ENGINE_HANG.y, e) - sin(k * PI) * 18.0
				if st % 6 == 0: game.fx.spark(x, y - 38, 2, Color("#4ab0ff"), 1.4, 12)
				if st > 110:
					state = "engine"; st = 0; next = 60; invuln = false; x = ENGINE_HANG.x; y = ENGINE_HANG.y
					hint(game, "bundle", "Whip the glowing cable bundle under the drum.")
				return
			"relift":
				var k2 := minf(1.0, st / 70.0)
				var e2 := k2 * k2 * (3.0 - 2.0 * k2)
				x = lerpf(from.x, ENGINE_HANG.x, e2); y = lerpf(from.y, ENGINE_HANG.y, e2)
				if st > 80: done(); x = ENGINE_HANG.x; y = ENGINE_HANG.y
				return
			"drop":
				vy = minf(vy + 0.32, 6.0); y += vy
				if y >= game_floor():
					y = game_floor(); state = "stall"; st = 0; game.audio.sfx("land"); game.fx.shake(3, 10)
				return
			"stall":
				if dx != 0: facing = C.sgn(dx)
				if st > 210:
					state = "relift"; st = 0; from = Vector2(x, y); game.audio.sfx("charge")
				return
			"engine":
				if dx != 0: facing = C.sgn(dx)
				y = ENGINE_HANG.y + sin(t * 0.04) * 1.5
				next -= 1
				if next <= 0 and p.state != "dead":
					if memories_next: go("memories"); mem_left = 3 if hp > max_hp * 0.25 else 4
					else:
						go("sweepbeam")
						beam_dir = 1 if p.x > game.room.pw * 0.5 else -1
						beam_dir = -beam_dir if randf() < 0.3 else beam_dir
						beam_x = 20.0 if beam_dir > 0 else game.room.pw - 20.0
						game.audio.sfx("charge")
					memories_next = not memories_next
				return
			"memories":
				y = ENGINE_HANG.y + sin(t * 0.04) * 1.5
				if st % 34 == 1 and mem_left > 0:
					var mouth: Vector2 = ENGINE_MOUTHS[mem_k % 3]
					game.fx.spark(mouth.x, mouth.y, 6, C.cyan, 1.2, 10)
				if st % 34 == 10 and mem_left > 0:
					mem_left -= 1
					var who: String = ["zaeden", "crewmate", "vosk"][mem_k % 3]
					var mo: Vector2 = ENGINE_MOUTHS[mem_k % 3]; mem_k += 1
					var m := MemoryGhost.new(game, {"x": mo.x, "y": mo.y, "who": who})
					m.boss_ref = self; m.spec = {"type": "memory"}
					var d := (Vector2(p.x, p.y - 16) - mo).normalized() * 1.7
					m.vx = d.x; m.vy = d.y
					game.enemies.push_back(m); game.audio.sfx("glitch")
					hint(game, "memwhip", "Whip a memory to send it back into him.")
				if mem_left <= 0 and st > 130: done()
				return
			"sweepbeam":
				y = ENGINE_HANG.y + sin(t * 0.04) * 1.5
				if st == 54: game.audio.sfx("shot")
				if st >= 54:
					beam_x += beam_dir * 5.0
					if st % 3 == 0: game.fx.spark(beam_x, game_floor() - 4, 2, Color("#4ab0ff"), 1.6, 10)
					if beam_x < -10 or beam_x > game.room.pw + 10: done()
				return
		# ---- phase 1 on foot
		var sp := 0.55
		match state:
			"walk":
				if dx != 0: facing = C.sgn(dx)
				if absf(dx) > 70: vx = facing * sp
				elif absf(dx) < 34: vx = -facing * sp * 0.7
				else: vx = 0
				next -= 1
				if next <= 0 and p.state != "dead":
					var r := randf()
					var read := read_pattern()
					if read == "reach" and absf(dx) < 44: go("hook")
					elif read == "inside" and absf(dx) < 56: go("sweep")
					elif drones.size() < 1 and r < 0.25: go("call")
					elif absf(dx) < 44: go("hook" if r < 0.45 else ("thrust" if r < 0.7 else "sweep"))
					elif absf(dx) < 70: go("thrust")
					elif drones.size() < 2: go("call")
					else: next = 6
			"thrust":
				if st == 1: game.audio.sfx("charge")
				if st == 20: vx = facing * 2.6; game.audio.sfx("swipe")
				if st > 20: vx *= 0.86
				if st > 44:
					state = "recover"; st = 0; vx = 0
			"recover":
				if st > 30: done()
			"sweep":
				if st == 1: game.audio.sfx("charge")
				if st == 16: game.audio.sfx("swipe")
				if st > 40:
					if dx * facing > 44 and dx * facing < 70: go("thrust")
					else: go("recover")
			"hook":
				if st == 14: game.audio.sfx("shot")
				if st >= 14 and st < 24 and not hooked and p.state != "dead":
					var tip := Vector2(x + facing * 30, y - 32)
					if C.overlap(C.box(tip.x - 8, tip.y - 8, 16, 16), p.box()):
						if p.hurt(atk * 0.4, x, self):
							hooked = true; game.audio.sfx("clang")
							hint(game, "hook", "Hooked!")
				if hooked:
					var tx := x + facing * 22.0
					p.x += (tx - p.x) * 0.25; p.vx = 0
					if st > 32:
						hooked = false; go("thrust")
				elif st > 40: go("recover")
			"call":
				if st == 18:
					game.audio.sfx("drone")
					for k in 2:
						if drones.size() >= 2: break
						var d = Enemies.spawn(game, {"type": "archdrone", "x": clampf((p.x + (k * 2 - 1) * 50.0) / 16.0, 3.0, 21.0), "y": 3.5})
						if d != null: drones.push_back(d); game.enemies.push_back(d)
				if st > 60: done()
			"stagger":
				vx = 0
				if st > 70: done()
		physics(game)
	func _anim() -> Array:
		var an := "walk"; var i := CastSprite.loop_index("proxy", "walk", t * 0.06)
		match state:
			"dormant", "intro": an = "idle"; i = (t / 60) % 2
			"thrust": an = "thrust"; i = CastSprite.timed_index("proxy", "thrust", st)
			"recover": an = "thrust"; i = 3
			"sweep": an = "sweep"; i = CastSprite.timed_index("proxy", "sweep", st)
			"hook": an = "hook"; i = CastSprite.timed_index("proxy", "hook", st if not hooked else 30)
			"call": an = "call"; i = (t / 10) % 2
			"stagger": an = "stagger"; i = 0 if st < 30 else 1
			"lift", "relift", "drop": an = "lift"; i = 0
			"engine", "memories", "sweepbeam": an = "hang"; i = (t / 45) % 2
			"stall": an = "kneel"; i = (t / 40) % 2
			"defeat": an = "lift" if y < game_floor() - 1 else "kneel"; i = 0
			"free": an = "free"; i = (t / 12) % 2 if g.dialog != null else 1
			"fallen": an = "fallen"; i = 0
			_:
				if absf(vx) < 0.05: an = "idle"; i = (t / 60) % 2
		return [an, i]
	func _draw_cables(ctx: Ctx, cam: Vector2) -> void:
		if state in ["free", "fallen"]: return
		var pt := cables_from() - cam
		var snapped := state == "defeat"
		var hung := hanging() or state in ["lift", "relift"]
		for j in ENGINE_ANCHORS.size():
			var a: Vector2 = (ENGINE_TOPS[j] if hung else ENGINE_ANCHORS[j]) - cam
			if snapped:   # cut ends whipping loose
				var end := a + Vector2(sin(t * 0.3 + j) * 10.0, 26.0 + st * 0.1)
				Enemies.quad(ctx, a, a + Vector2(0, 14), end, Color("#16161a"), 2.0)
				if st < 60 and (t + j * 3) % 6 < 3: ctx.glow(end.x, end.y, Color("#4ab0ff"), 5, 0.7)
				continue
			var c := (a + pt) * 0.5 + Vector2(0, 26.0 + absf(a.x - pt.x) * 0.12)
			if hung: c = Vector2((a.x + pt.x) * 0.5 + (pt.x - a.x) * 0.3, (a.y + pt.y) * 0.5)
			Enemies.quad(ctx, pt + Vector2(0, j * 0.6 - 1), c, a, Color("#121216"), 2.0)
			Enemies.quad(ctx, pt + Vector2(0, j * 0.6 - 1), c, a, Color(0.29, 0.69, 1.0, 0.18), 1.0)
			var u := fmod(t * 0.02 + j * 0.25, 1.0)    # pulse running from the drum into his neck
			var q := a.lerp(c, u).lerp(c.lerp(pt, u), u)
			ctx.fill_rect(roundf(q.x) - 1, roundf(q.y) - 1, 2, 2, C.rgba(Color("#c8e6ff"), 0.8))
		ctx.glow(pt.x, pt.y, Color("#4ab0ff"), 7, 0.5 if not snapped else 0.2)
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		_draw_cables(ctx, cam)
		if state == "sweepbeam" and st >= 54:
			var fy := game_floor() - cam.y
			var bx := beam_x - cam.x
			ctx.fill_rect(bx - 3, fy - 16, 6, 16, C.rgba(Color("#c8e6ff"), 0.9))
			ctx.fill_rect(bx - 6, fy - 16, 12, 16, C.rgba(Color("#4ab0ff"), 0.35))
			for k in 4: ctx.fill_rect(bx - beam_dir * (8 + k * 7), fy - 10 + k * 2, 5, 1, C.rgba(Color("#4ab0ff"), 0.5 - k * 0.1))
			ctx.glow(bx, fy - 8, Color("#4ab0ff"), 18, 0.6)
		var a := _anim()
		var v := Enemies.flash_v(self, "dead" if state in ["free", "fallen"] else "base")
		CastSprite.draw(ctx, "proxy", v, a[0], a[1], sx, sy, facing)
		if state == "call":
			ctx.glow(sx - facing * 4, sy - 50, C.sodium, 8, 0.4 + 0.3 * sin(t * 0.3))
		if state == "hook" and hooked:
			ctx.glow(sx + facing * 26, sy - 32, C.sodium, 6, 0.6)
		game.lights.push_back({"x": x, "y": y - 30, "r": 26})

# ========================================================== Floor 5: executive aide
## A porcelain-faced android servant. Keeps a polite distance and lobs scalding cups in an arc (the cup leaves a
## hot puddle; the whip bats it back). Up close the tray turns edge-on and slashes; parry it to stagger her.
class Aide extends Base:
	var phase := 0.0; var cool := 50
	var retreat_cd := 0
	var aim := Vector2.ZERO
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Executive Aide", "hp": 34.0, "atk": 12.0, "def": 1.0, "xp": 22, "hw": 6.0, "h": 36.0, "drops": [["cell", 0.5], ["hp", 0.2]]})
		state = "patrol"; cool = 40 + randi() % 40
	func scan_points() -> Array: return [[Vector2(x + facing * 10, y - 22), "PARRY THE TRAY"]]
	func attack_boxes() -> Array:
		if dazed > 0 or (state in ["serve", "slash"] and st >= 26): return []
		var b := [box()]
		if state == "slash" and st >= 18 and st < 26:
			b.push_back(C.box(x if facing > 0 else x - 36, y - 26, 36, 10))
		return b
	func parried(game) -> void:
		if state == "slash":
			super(game); state = "patrol"; cool = 70
	func update(game) -> void:
		tick()
		if dazed > 0:
			daze_update(game); return
		var p = game.player
		var dx: float = p.x - x; var dy: float = p.y - y
		if cool > 0: cool -= 1
		var near: bool = absf(dx) < 180 and absf(dy) < 60 and p.state != "dead" and not calm(game)
		if retreat_cd > 0: retreat_cd -= 1
		match state:
			"patrol":
				if near and dx != 0: facing = C.sgn(dx)
				var ad := absf(dx)
				if near and retreat_cd == 0 and absf(dy) < 24 and can_step(game, -facing):
					var swing: bool = ad < 46 and p.facing == -facing and p.attack != null and p.attack.kind == "melee" and not p.is_pulse()
					if swing or (elite and ad < 78 and read_pattern() != ""):
						state = "retreat"; st = 0; retreat_cd = 110; vx = 0
						physics(game); return
				if ground:
					hopping = false
					var want := 0.0
					if near:
						if ad > 110: want = 0.5
						elif ad < 70 and ad > 38: want = -0.4      # backs off to her serving distance
					else: want = 0.3
					var dir := facing if want >= 0 else -facing
					if wall_ahead(game, dir) or ledge_ahead(game, dir) or hitWall != 0:
						if not near: facing = -facing
						vx = 0
					else: vx = dir * absf(want)
					phase += vx * facing * 0.17
				if near and cool <= 0 and absf(dy) < 30:
					if ad < 38: state = "slash"; st = 0; vx = 0; game.audio.sfx("charge")
					elif ad < 170: state = "serve"; st = 0; vx = 0
			"retreat":
				st += 1
				vx = -facing * 1.2 if st <= 10 and can_step(game, -facing) else 0.0
				phase += vx * facing * 0.17
				if st >= 20: state = "patrol"
			"serve":
				st += 1; vx = 0
				# Commit halfway through the tell. A late dash can bait the puddle.
				if st <= 14: aim = Vector2(p.x, p.y - 10)
				if st == 14: game.audio.sfx("tink")
				if st == 26:
					var hp_ := CastSprite.pt("aide", "serve", 2, "hand", Vector2(6, -30))
					var sx0 := x + facing * hp_.x; var sy0 := y + hp_.y
					var T := clampf(absf(aim.x - sx0) / 2.2, 28.0, 60.0)
					var gy := 0.16
					var tvx: float = (aim.x - sx0) / T
					var tvy: float = (aim.y - sy0 - 0.5 * gy * T * T) / T
					Proj.fire(game, {"type": "cup", "owner": "enemy", "x": sx0, "y": sy0, "vx": tvx, "vy": tvy, "dmg": atk, "w": 6.0, "h": 6.0, "life": 200})
				if st > 54: state = "patrol"; cool = 80 + randi() % 40
			"slash":
				st += 1
				if st < 18: vx = 0
				elif st == 18: vx = facing * 1.6; game.audio.sfx("swipe")
				if st >= 18 and st < 26 and st % 2 == 0:
					var tp := CastSprite.pt("aide", "slash", 2, "tray", Vector2(16, -26))
					game.fx.spark(x + facing * tp.x, y + tp.y, 2, "#eef2f8", 1.6, 8)
				if st > 54: state = "patrol"; cool = 60
		physics(game)
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		var an := "walk"; var i := CastSprite.loop_index("aide", "walk", phase); var v := "base"
		if dazed > 0: an = "stagger"; i = 0 if dazed > 30 else 1
		elif state == "serve":
			an = "serve"; i = CastSprite.timed_index("aide", "serve", st)
			if st < 26: v = "charge"
		elif state == "slash":
			an = "slash"; i = CastSprite.timed_index("aide", "slash", st)
			if st < 18: v = "charge"
		elif absf(vx) < 0.05: an = "idle"; i = (t / 20) % 2
		CastSprite.draw(ctx, "aide", Enemies.flash_v(self, v), an, i, sx, sy, facing)
		if state == "slash" and st < 18:
			var tp := CastSprite.pt("aide", "slash", i, "tray", Vector2(4, -22))
			ctx.glow(sx + facing * tp.x, sy + tp.y, "#ff9c1e", 10, 0.4 + 0.4 * float((st >> 2) % 2))
		var hp_ := CastSprite.pt("aide", an, i, "head", Vector2(2, -34))
		ctx.glow(sx + facing * hp_.x, sy + hp_.y, "#ff9c1e", 4, 0.35)
		game.lights.push_back({"x": x, "y": y - 24, "r": 18})

# ======================================================== Floor 5: concierge drone
## A gold briefcase-sized drone. Drifts above Tobin and paints a teal ring on the floor under him; the ring follows
## him, locks, then an amber column fires down on that spot. Any hit knocks it out of the air for a while.
class Concierge extends Base:
	var spacing := 44.0
	var home_y := 0.0; var cd := 60; var pulse = null; var side := 1
	var locked := false
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Concierge Drone", "hp": 16.0, "atk": 12.0, "def": 0.0, "xp": 16, "hw": 7.0, "h": 14.0, "machine": true, "gravity": false, "knock": false, "drops": [["cell", 0.5], ["mp", 0.15]]})
		home_y = y; state = "hover"; cd = 50 + randi() % 60; side = 1 if randf() < 0.5 else -1
	func scan_points() -> Array: return [[Vector2(x, y), "ANY HIT GROUNDS IT"]]
	func box() -> Dictionary: return C.box(x - 7, y - 8, 14, 15)
	func attack_boxes() -> Array: return []
	func on_die(_game) -> void:
		if pulse != null: pulse.dead = true; pulse = null
	func on_hurt(game) -> void:
		if stun <= 0:
			stun = 100; vy = 0; game.audio.sfx("tink"); game.audio.sfx("drone_powerdown")
			if pulse != null: pulse.dead = true; pulse = null
	func _floor_under(game, px: float, py: float) -> float:
		var tx := int(floor(px / 16))
		for k in 10:
			var ty := int(floor((py - 1) / 16)) + k
			if game.room.solid(tx, ty) or game.room.ch(tx, ty) == "=": return ty * 16.0
		return py
	func update(game) -> void:
		tick()
		var p = game.player
		var dx: float = p.x - x
		if stun > 0:
			stun -= 1
			vy = minf(vy + 0.15, 3); y += vy
			var gy := int(floor((y + 7) / 16)); var gx := int(floor(x / 16))
			if game.room.solid(gx, gy) or game.room.ch(gx, gy) == "=":
				y = gy * 16 - 7; vy = 0
			if t % 6 == 0: game.fx.spark(x, y - 4, 2, "#ffd890", 1.2, 10)
			if stun == 0:
				spacing = drone_spacing(44.0)
				if spacing > 44: side = C.sgn(dx) if dx != 0 else p.facing
				state = "return"
			return
		if not on_screen(game, 40): return
		if dx != 0: facing = C.sgn(dx)
		match state:
			"hover":
				var want: float = clampf(p.x - side * spacing, 16, game.room.pw - 16) if spacing > 44 else p.x - side * 44
				x += clampf((want - x) * 0.02, -0.7, 0.7)
				y = home_y + sin(t * 0.05) * 5
				cd -= 1
				if cd <= 0 and not calm(game) and absf(dx) < 170 and p.state != "dead":
					spacing = 44.0
					state = "scan"; st = 0; locked = p.state == "dash"; game.audio.sfx("shot")
					pulse = Proj.new({"type": "pulse", "owner": "enemy", "x": p.x, "y": _floor_under(game, p.x, p.y), "warn": 46, "dur": 16, "dmg": atk, "life": 80})
					game.projs.push_back(pulse)
			"scan":
				st += 1
				y = home_y + sin(t * 0.05) * 2
				# A dash breaks tracking, not the countdown. Keep the ring and eye in sync.
				if not locked and (st >= 30 or p.state == "dash"):
					locked = true
					game.audio.sfx("tink")
				if pulse != null and not pulse.dead and not locked:
					# Lead a grounded runner by up to one tile; reversing direction fools it.
					var lead := clampf(p.vx * 8.0, -16.0, 16.0) if p.ground else 0.0
					pulse.x += clampf(p.x + lead - pulse.x, -1.6, 1.6)
					pulse.y = _floor_under(game, pulse.x, p.y)
				if st > 64:
					pulse = null; state = "hover"; cd = 90 + randi() % 50; side = -side
			"return":
				y += clampf(home_y - y, -1.2, 1.2)
				if absf(home_y - y) < 2: state = "hover"; cd = 60
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		var stn := stun > 0
		var firing: bool = state == "scan" and st >= 46 and st < 60
		var an := "stunned" if stn else ("fire" if firing else ("scan" if state == "scan" else "hover"))
		var v := Enemies.flash_v(self, "dead" if stn else ("lock" if state == "scan" and locked else "base"))
		var amber := Color("#ffb040")
		DroneFX.shadow(ctx, game, x, y + 7, cam, amber, t, not stn)
		if not stn:
			# twin gold stabiliser jets, angled out like a hotel's brass sconces
			DroneFX.thrust(ctx, game, sx - 5, sy + 5, amber, t, 0.7)
			DroneFX.thrust(ctx, game, sx + 5, sy + 5, amber, t + 9, 0.7)
		CastSprite.draw(ctx, "concierge", v, an, (t >> 1) % 3 if not stn else 0, sx, sy, facing)
		if stn:
			DroneFX.meltdown(ctx, game, x, y, cam, Color("#ffd890"), t)
			return
		var ep := CastSprite.pt("concierge", an, 0, "eye", Vector2(5, -1))
		var pp := CastSprite.pt("concierge", an, 0, "proj", Vector2(0, 7))
		var lk: bool = state == "scan" and locked
		if state == "hover":
			# a slow gold halo and a projected "service" glyph turning under it
			DroneFX.holo(ctx, sx, sy, amber, t, 10.0)
			var gy := sy + 12
			for k in 6:
				var a := k * TAU / 6.0 + t * 0.03
				ctx.fill_rect(roundf(sx + cos(a) * 4), roundf(gy + sin(a) * 1.2), 1, 1, C.rgba(amber, 0.35))
		ctx.glow(sx + facing * ep.x, sy + ep.y, C.red if lk else Color("#ff9c1e"), 10 if lk else 6, 0.7)
		if firing and pulse != null and not pulse.dead:
			# teal projector cone from its belly down to the floor ring
			var bx := sx + facing * pp.x; var by := sy + pp.y
			var fx: float = pulse.x - cam.x; var fy: float = pulse.y - cam.y
			var a := 0.12 + 0.08 * float((t >> 2) % 2)
			ctx.poly_fill(PackedVector2Array([Vector2(bx - 1, by), Vector2(bx + 1, by), Vector2(fx + 9, fy), Vector2(fx - 9, fy)]), C.rgba(Color("#38f4ff"), a))
		if firing:
			ctx.line(sx + facing * ep.x, sy + ep.y, pulse.x - cam.x if pulse != null else sx, pulse.y - cam.y if pulse != null else sy + 60, C.rgba(Color("#ffd890"), 0.8), 2)
		game.lights.push_back({"x": x, "y": y, "r": 24})

# ============================================================== Floor 5: liquidator
## A company assassin who hangs from the ceiling. Drops on Tobin when he walks underneath (a crouch after landing is
## the opening), lashes a crimson monowire straight ahead, then springs back up.
class Liquidator extends Base:
	var phase := 0.0; var cool := 40; var cy := -1.0; var tell := 0
	var bait_cd := 0
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Liquidator", "hp": 38.0, "atk": 14.0, "def": 1.0, "xp": 26, "hw": 6.0, "h": 36.0, "drops": [["cell", 0.5], ["hp", 0.25]]})
		state = "walk"
		if o.get("cling", true):
			var c := _ceiling(game, x, y)
			if c >= 0: cy = c; state = "cling"; gravity = false
	func scan_points() -> Array:
		if state == "cling": return [[Vector2(x, cy + 14), "DROPS FROM ABOVE"]]
		return [[Vector2(x, y - 20), "OPEN AFTER LANDING"]]
	func _ceiling(game, px: float, py: float) -> float:
		var tx := int(floor(px / 16))
		for k in range(3, 10):
			var ty := int(floor((py - 1) / 16)) - k
			if ty < 0: return -1.0
			if game.room.solid(tx, ty): return (ty + 1) * 16.0
		return -1.0
	func box() -> Dictionary:
		if state == "cling": return C.box(x - 6, cy, 12, 36)
		return C.box(x - hw, y - h, hw * 2, h)
	func attack_boxes() -> Array:
		if dazed > 0 or state in ["cling", "land"] or (state == "lash" and st >= 30): return []
		var b := [box()]
		if state == "lash" and st >= 22 and st < 30:
			var hp_ := CastSprite.pt("liquidator", "lash", 2, "hand", Vector2(10, -27))
			b.push_back(C.box(x + facing * hp_.x if facing > 0 else x + facing * hp_.x - 78, y + hp_.y - 3, 78, 6))
		return b
	func take_hit(game, dmg: float, src_x: float) -> bool:
		var mult := 1.3 if state == "land" or (state == "lash" and st >= 30) else 1.0
		var ok := super(game, dmg * mult, src_x)
		if ok and state == "cling" and not dead: _fall(game)
		return ok
	func parried(game) -> void:
		if state == "lash":
			super(game); state = "walk"; cool = 60
	func _fall(game) -> void:
		state = "drop"; st = 0; gravity = true; y = cy + 36; vy = 0.5; vx = 0
		game.audio.sfx("swipe")
	func update(game) -> void:
		tick()
		if dazed > 0:
			daze_update(game); return
		var p = game.player
		var dx: float = p.x - x; var dy: float = p.y - y
		if cool > 0: cool -= 1
		if bait_cd > 0: bait_cd -= 1
		match state:
			"cling":
				vx = 0; vy = 0
				if dx != 0: facing = C.sgn(dx)
				if tell > 0:
					tell -= 1
					if tell % 4 == 0: game.fx.debris(x + C.rnd(-4, 4), cy + 1, 1, ["#3a3040", "#6a6070"])
					if tell == 0: _fall(game)
				elif not calm(game) and p.y > cy and p.y - cy < 150 and p.state != "dead" \
						and (absf(dx) < 26 or (absf(dx) < 56 and p.state == "dash" and dx * p.vx < 0)):
					tell = 14; game.audio.sfx("charge")
				return
			"drop":
				st += 1
				if ground:
					state = "land"; st = 0; vx = 0
					game.fx.shake(2, 6); game.fx.debris(x, y, 6, ["#3a3040", "#9699a3"]); game.audio.sfx("clang")
			"land":
				st += 1; vx = 0
				if st > 30: state = "walk"; cool = 20
			"walk":
				var near: bool = absf(dx) < 170 and absf(dy) < 50 and p.state != "dead" and not calm(game)
				if near and dx != 0: facing = C.sgn(dx)
				if ground:
					hopping = false
					var ad := absf(dx)
					var sp := 0.0
					if near: sp = 0.75 if ad > 80 else (0.0 if ad > 50 else -0.5)
					else: sp = 0.4
					var dir := facing if sp >= 0 else -facing
					if wall_ahead(game, dir) or ledge_ahead(game, dir) or hitWall != 0:
						if not near: facing = -facing
						vx = 0
					else: vx = dir * absf(sp)
					phase += absf(vx) * 0.17
					if near and cool <= 0 and absf(dy) < 24 and ad < 90:
						# Draw out an early guard once. No fake wire flash or shortened tell.
						if bait_cd == 0 and ad > 42 and can_step(game, facing) and \
								((p.guard and p.facing == -facing) or (elite and read_pattern() == "reach")):
							state = "bait"; st = 0; vx = 0; bait_cd = 150
						else:
							state = "lash"; st = 0; vx = 0; game.audio.sfx("charge")
			"bait":
				st += 1
				vx = facing * 1.25 if st <= 8 and dx * facing > 32 and can_step(game, facing) else 0.0
				phase += absf(vx) * 0.17
				if st >= 18: state = "walk"
			"lash":
				st += 1; vx = 0
				if st == 22: game.audio.sfx("whip"); game.fx.shake(1, 4)
				if st > 56:
					var c := _ceiling(game, x, y)
					if c >= 0 and randf() < 0.6:
						state = "leap"; st = 0
						vy = -sqrt(2.0 * 0.2 * maxf(8.0, y - 36.0 - c)) - 0.4; ground = false
						game.audio.sfx("dash")
					else: state = "walk"; cool = 70
			"leap":
				st += 1; vx = 0
				var c := _ceiling(game, x, y + 40)
				if c >= 0 and (y - 36.0 <= c + 1.0 or hitCeil):
					cy = c; state = "cling"; gravity = false; vy = 0; cool = 60; tell = 0
					game.audio.sfx("clunk"); return
				if st > 60 or (ground and st > 4): state = "walk"; cool = 50
		physics(game)
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		var an := "walk"; var i := CastSprite.loop_index("liquidator", "walk", phase); var v := "base"
		if state == "cling":
			an = "cling"; i = (t / 25) % 2
			# the cling frame's soles and gloves sit 28 px above its anchor (the named points don't follow the flip)
			var ay := cy - cam.y + 28.0
			var jx := C.rnd(-1, 1) if tell > 0 else 0.0
			CastSprite.draw(ctx, "liquidator", Enemies.flash_v(self, "charge" if tell > 0 and tell % 4 < 2 else "base"), an, i, sx + jx, ay, facing)
			ctx.glow(sx - facing * 2, ay + 6, "#ff2c44", 5, 0.5 + 0.3 * sin(t * 0.1))
			return
		if dazed > 0: an = "stagger"; i = 0 if dazed > 30 else 1
		elif state == "drop": an = "drop"; i = 0
		elif state == "land": an = "land"; i = 0
		elif state == "leap": an = "leap"; i = 0
		elif state == "lash":
			an = "lash"; i = CastSprite.timed_index("liquidator", "lash", st)
			if st < 22: v = "charge"
		elif absf(vx) < 0.05: an = "idle"; i = (t / 20) % 2
		CastSprite.draw(ctx, "liquidator", Enemies.flash_v(self, v), an, i, sx, sy, facing)
		var hd := CastSprite.pt("liquidator", an, i, "head", Vector2(2, -33))
		ctx.glow(sx + facing * (hd.x + 2), sy + hd.y, "#ff2c44", 5, 0.45)
		game.lights.push_back({"x": x, "y": y - 24, "r": 16})

# ================================================================== the Detail
## Floor 5 sub-boss in the Security Suite: Charlez's two bodyguards, fought together.
## They take turns: only one of them attacks at a time. When one goes down, the other gets angry (faster).
## Beaten, they kneel ("down") instead of exploding; when both are down the room opens.
class DetailGuard extends Base:
	var partner = null
	var next := 60
	var angry := false
	var hinted := {}
	var phase := 0.0
	func busy() -> bool: return false
	func is_down() -> bool: return state == "down"
	func wake(game) -> void:
		if state != "dormant": return
		state = "intro"; st = 0
		for e in game.enemies:
			if e != self and e is DetailGuard: partner = e
	## may this one start an attack now? (the partner must not be mid-attack)
	func my_turn() -> bool:
		return partner == null or partner.is_down() or (not partner.busy() and partner.state != "stagger")
	func hint(game, k: String, msg: String, col = C.sodium) -> void:
		if not hinted.has(k):
			hinted[k] = true; game.fx.toast(msg, col)
	func go(s: String) -> void:
		state = s; st = 0; vx = 0
		var sd := C.sgn(g.player.x - x)
		if sd != 0: facing = sd
	func done() -> void:
		state = "walk"; st = 0
		next = (24 + C.rnd(24)) if angry else (46 + C.rnd(36))
	func open() -> bool: return state in ["stagger", "dormant", "intro", "down"]
	func attack_boxes() -> Array:
		return [] if open() or dazed > 0 or (state == "walk" and not my_turn()) else [box()]
	func die(game) -> void:
		hp = 0; state = "down"; st = 0; vx = 0; invuln = true; flash = 0; dazed = 0
		game.audio.sfx("clang"); game.fx.shake(3, 10)
		game.fx.debris(x, y - 4, 6, ["#3a3040", "#9699a3"])
		game.gain_xp(xp, x, y - h)
		if partner != null and not partner.is_down():
			partner.angry = true
			game.fx.toast(partner.angry_line(), "#ff2c44")
			if game.boss == self: game.boss = partner
		else:
			var f = spec.get("flag")
			if f != null: game.flags[String(f)] = true
			game.on_boss_defeated(self)
	func angry_line() -> String: return ""
	func update(game) -> void:
		tick(); st += 1
		if state == "dormant":
			invuln = true; physics(game); return
		if state == "down":
			vx = 0; physics(game); return
		invuln = false
		if state == "intro":
			if st > 70: state = "walk"; st = 0; next = 40
			physics(game); return
		if dazed > 0:
			daze_update(game); return
		var p = game.player
		if next > 0 and state == "walk" and not calm(game): next -= 1
		act(game, p)
		physics(game)
	func act(_game, _p) -> void: pass

## Ndegwa Gĩtukũ: the heavy. 1.4x Tobin. A steel umbrella that is a spike when shut and a shield when open.
##  shield - opens it and walks Tobin down; front hits glance off. Ends in a bash.
##  jab    - shut umbrella thrust (~50 px). Parry it to stagger him.
##  slam   - umbrella driven into the floor: shockwaves both ways (jump), then he's stuck for a moment.
class Ndegwa extends DetailGuard:
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Ndegwa Gituku", "hp": 240.0, "atk": 16.0, "def": 2.0, "xp": 160, "hw": 9.0, "h": 52.0, "drops": []})
		boss = true; knock = false
		state = "dormant" if o.get("dormant", true) else "walk"
		facing = int(o.get("facing", -1))
	func angry_line() -> String: return "NDEGWA: Issa! ...You'll pay for that, boy."
	func busy() -> bool: return state in ["shield", "bash", "jab", "slam"]
	func open() -> bool:
		return super() or (state == "bash" and st >= 18) or (state == "jab" and st >= 28) or (state == "slam" and st > 34)
	func scan_points() -> Array:
		return [[Vector2(x, y - 34), "PARRY THE JAB"], [Vector2(x, y - 10), "SLAM: JUMP THE WAVES"]]
	func spd() -> float: return 1.35 if angry else 1.0
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if state in ["dormant", "intro", "down"]: return false
		if state == "shield" and C.sgn(src_x - x) == facing:
			game.audio.sfx("tink"); game.fx.spark(x + facing * 16, y - 34, 5, "#e0b050")
			return false
		var m := 2.0 if state == "stagger" else (1.25 if open() else 1.0)
		return super(game, dmg * m, src_x)
	func parried(game) -> void:
		if state == "jab":
			go("stagger"); vx = -facing * 1.2
			game.audio.sfx("clang"); game.fx.num(x, y - h - 10, "STAGGERED", C.sodium)
	func attack_boxes() -> Array:
		var b := super()
		if b.is_empty(): return b
		if state == "jab" and st >= 20 and st < 28:
			b.push_back(C.box(x + (12 if facing > 0 else -62), y - 38, 50, 8))
		if state == "bash" and st < 18:
			b.push_back(C.box(x + (6 if facing > 0 else -24), y - 50, 18, 46))
		return b
	func act(game, p) -> void:
		var dx: float = p.x - x; var ad := absf(dx)
		match state:
			"walk":
				if dx != 0: facing = C.sgn(dx)
				var sp := 0.0
				if ad > 46: sp = 0.55 * spd()
				elif ad < 26: sp = -0.4
				vx = facing * sp if not wall_ahead(game, facing if sp >= 0 else -facing) else 0.0
				phase += absf(vx) * 0.14
				if next <= 0 and my_turn() and p.state != "dead":
					var r := randf()
					var read := read_pattern()
					if read == "reach": go("shield")
					elif read == "inside": go("slam")
					elif ad < 56: go("slam" if r < 0.3 else "jab")
					elif r < 0.55: go("shield")
					else: go("slam")
					game.audio.sfx("charge")
			"shield":
				# Plant the umbrella before the bash; crossing behind beats it.
				vx = facing * 0.45 * spd() if dx * facing > 34 else 0.0
				phase += absf(vx) * 0.14
				if (st >= 24 and dx * facing <= 34) or st > 110:
					state = "bash"; st = 0; game.audio.sfx("dash")
			"bash":
				vx = facing * (2.6 if st < 18 else 0.0)
				if st == 4: game.audio.sfx("swipe")
				if st > 48:
					if angry and ad < 60: go("jab"); game.audio.sfx("charge")
					else: done()
			"jab":
				vx = 0
				if st == 20: game.audio.sfx("swipe")
				if st > 56: done()
			"slam":
				vx = 0
				if st == 26:
					game.audio.sfx("clang"); game.fx.shake(4, 14); game.fx.debris(x + facing * 14, y, 10)
					for d in [-1, 1]:
						Proj.fire(game, {"type": "shock", "owner": "enemy", "x": x + d * 14, "y": y - 6, "vx": d * (2.8 if angry else 2.3), "w": 10.0, "h": 12.0, "dmg": 13.0, "col": "#e0b050", "life": 200})
				if st > (60 if angry else 70): done()
			"stagger":
				vx *= 0.9
				if st > 60: done()
	func draw(ctx: Ctx, cam: Vector2, _game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		var an := "idle"; var i := (t / 22) % 2; var v := "base"
		match state:
			"down": an = "down"; i = 0
			"stagger": an = "stagger"; i = 0 if st < 30 else 1
			"shield":
				an = "shield"; i = (t / 16) % 2
			"bash": an = "bash"; i = 0
			"jab":
				an = "jab"; i = CastSprite.timed_index("ndegwa", "jab", st)
				if st < 20: v = "charge"
			"slam":
				an = "slam"; i = CastSprite.timed_index("ndegwa", "slam", st)
				if st < 26: v = "charge"
			_:
				if dazed > 0: an = "stagger"; i = 0
				elif absf(vx) > 0.05: an = "walk"; i = CastSprite.loop_index("ndegwa", "walk", phase)
		if state == "dormant" or state == "down": flash = 0
		CastSprite.draw(ctx, "ndegwa", Enemies.flash_v(self, v), an, i, sx, sy, facing)
		if state != "down":
			ctx.glow(sx - facing * 3, sy - 46, "#ffb040", 3, 0.5)

## Issa Mansour: the fast one. Tobin's height. Canister belt and a teal live-wire whip.
##  flank - circles to the side of Tobin opposite Ndegwa
##  dash  - crouch tell, then a lunge straight through Tobin. Open when he lands.
##  wire  - ~84 px lash at chest height. Parry it to daze him.
##  smoke - drops a canister, vanishes in the cloud, comes out behind Tobin with a dash
class Issa extends DetailGuard:
	var smoke := Vector2.ZERO
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Issa Mansour", "hp": 170.0, "atk": 13.0, "def": 0.0, "xp": 140, "hw": 6.0, "h": 37.0, "drops": []})
		boss = true; knock = false
		state = "dormant" if o.get("dormant", true) else "walk"
		facing = int(o.get("facing", -1))
	func angry_line() -> String: return "ISSA: Ndegwa?! ...Now I stop being polite."
	func busy() -> bool: return state in ["dash", "wire", "smoke", "gone"]
	func open() -> bool: return super() or state == "gone" or (state == "dash" and st >= 34) or (state == "wire" and st >= 26)
	func scan_points() -> Array:
		return [[Vector2(x, y - 27), "PARRY THE WIRE"], [Vector2(x, y - 14), "OPEN AFTER A DASH"]]
	func spd() -> float: return 1.3 if angry else 1.0
	func box() -> Dictionary:
		if state == "gone": return C.box(-999, -999, 1, 1)
		return super()
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if state in ["dormant", "intro", "down", "gone"]: return false
		var m := 2.0 if state == "stagger" else (1.3 if open() else 1.0)
		return super(game, dmg * m, src_x)
	func parried(game) -> void:
		if state in ["wire", "dash"]:
			go("stagger"); vx = -facing * 1.6
			game.audio.sfx("clang"); game.fx.num(x, y - h - 10, "PARRIED", C.sodium)
	func attack_boxes() -> Array:
		var b := super()
		if b.is_empty(): return b
		if state == "wire" and st >= 18 and st < 26:
			b.push_back(C.box(x + (8 if facing > 0 else -92), y - 30, 84, 6))
		return b
	func dash_at(game, tell: int) -> void:
		go("dash"); st = 16 - tell; game.audio.sfx("charge")
	func act(game, p) -> void:
		var dx: float = p.x - x; var ad := absf(dx)
		match state:
			"walk":
				var side := -1.0 if x < p.x else 1.0
				if partner != null and not partner.is_down():
					side = 1.0 if partner.x < p.x else -1.0
				var tx: float = p.x + side * 84.0
				var go_dir := C.sgn(tx - x)
				if absf(tx - x) > 6 and not wall_ahead(game, go_dir):
					vx = go_dir * 1.1 * spd()
				else: vx = 0
				if dx != 0: facing = C.sgn(dx)
				phase += absf(vx) * 0.2
				if next <= 0 and my_turn() and p.state != "dead" and absf(p.y - y) < 30:
					var r := randf()
					var read := read_pattern()
					if read == "inside": go("smoke")
					elif read == "reach": dash_at(game, 16)
					elif ad < 100 and r < 0.45: go("wire")
					elif r < 0.8: dash_at(game, 16)
					else: go("smoke")
					if state == "wire": game.audio.sfx("charge")
			"dash":
				if st < 16: vx = 0
				elif st < 34:
					if st == 16: game.audio.sfx("dash"); vx = facing * (4.6 if angry else 4.0)
					if wall_ahead(game, facing): vx = 0
					if st % 2 == 0: game.fx.spark(x - facing * 4, y - 14, 1, "#3ce0e0", 0.6, 10)
				else:
					vx *= 0.8
					if st > 64:
						if angry and ad < 92: go("wire"); game.audio.sfx("charge")
						else: done()
			"wire":
				vx = 0
				if st == 18: game.audio.sfx("whip"); game.fx.shake(1, 4)
				if st > 54: done()
			"smoke":
				vx = 0
				if st == 10:
					smoke = Vector2(x, y - 14)
					game.audio.sfx("dash")
					for k in 10: game.fx.smoke(x + C.rnd(-14, 14), y - C.rnd(2, 30), 3, "#6a6070")
					state = "gone"; st = 0
			"gone":
				vx = 0
				if st % 6 == 0: game.fx.smoke(smoke.x + C.rnd(-12, 12), smoke.y + C.rnd(-12, 12), 2, "#6a6070")
				if st > 44:
					var bx: float = p.x - p.facing * 54.0
					var lo: float = 24.0; var hi: float = game.room.pw - 24.0
					x = clampf(bx, lo, hi)
					if absf(x - p.x) < 30: x = clampf(p.x + p.facing * 54.0, lo, hi)
					for k in 8: game.fx.smoke(x + C.rnd(-10, 10), y - C.rnd(2, 30), 3, "#6a6070")
					dash_at(game, 16)
			"stagger":
				vx *= 0.88
				if st > 54: done()
	func draw(ctx: Ctx, cam: Vector2, _game) -> void:
		if state == "gone":
			var cx := smoke.x - cam.x; var cy := smoke.y - cam.y
			ctx.glow(cx, cy, "#6a6070", 20, 0.35)
			return
		var sx := x - cam.x; var sy := y - cam.y
		var an := "idle"; var i := (t / 20) % 2; var v := "base"
		match state:
			"down": an = "down"; i = 0
			"stagger": an = "stagger"; i = 0 if st < 27 else 1
			"dash":
				an = "dash"; i = 0 if st < 16 or st > 40 else 1
				if st < 16: v = "charge"
			"wire":
				an = "wire"; i = CastSprite.timed_index("issa", "wire", st)
				if st < 18: v = "charge"
			"smoke": an = "throw"; i = 0 if st < 6 else 1
			_:
				if dazed > 0: an = "stagger"; i = 0
				elif absf(vx) > 0.05: an = "walk"; i = CastSprite.loop_index("issa", "walk", phase)
		if state == "dormant" or state == "down": flash = 0
		var jx := C.rnd(-1, 1) if state == "dash" and st < 16 else 0.0
		CastSprite.draw(ctx, "issa", Enemies.flash_v(self, v), an, i, sx + jx, sy, facing)
		if state != "down":
			ctx.glow(sx, sy - 18, "#3ce0e0", 4, 0.3)
