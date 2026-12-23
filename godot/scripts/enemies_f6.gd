class_name EnemiesF6
## Floor 6 (Brain Core): the Husk, the Docent, the Synapse Drone, the Caretaker (sub-boss) and the Founder (boss).

const TS := 16
const MAG := Color("#ff3cac")

static func spawn(g, o: Dictionary) -> Enemies.Base:
	match String(o.type):
		"husk": return Husk.new(g, o)
		"docent": return Docent.new(g, o)
		"synapse": return Synapse.new(g, o)
		"caretaker": return Caretaker.new(g, o)
		"founder": return Founder.new(g, o)
	return EnemiesF7.spawn(g, o)

static func floor_y(g, px: float, py: float) -> float:
	var tx := int(floor(px / TS))
	for k in 14:
		var ty := int(floor((py - 1) / TS)) + k
		if g.room.solid(tx, ty) or g.room.ch(tx, ty) == "=": return ty * float(TS)
	return py

# ===================================================================== husk
## A drained crew body still on its feet, cables trailing. Lurches toward Tobin, then lunges for a grab
## (its eyes flare first). Parry the lunge. Below half health it rages and moves faster.
class Husk extends Enemies.Base:
	var phase := 0.0; var cool := 40; var rage := false
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Husk", "hp": 40.0, "atk": 13.0, "def": 1.0, "xp": 24, "hw": 6.0, "h": 36.0, "drops": [["cell", 0.45], ["hp", 0.2]]})
		state = "walk"; cool = 30 + randi() % 40
	func scan_points() -> Array: return [[Vector2(x + facing * 8, y - 18), "PARRY THE GRAB"]]
	func attack_boxes() -> Array:
		if state == "grab" and st >= 18 and st < 28:
			return [C.box(x if facing > 0 else x - 30, y - 26, 30, 14)]
		return []
	func begin_grab(game) -> void:
		state = "grab"; st = 0; vx = 0; game.audio.sfx("charge")
	func parried(game) -> void:
		if state == "grab":
			super(game); state = "walk"; cool = 70
	func on_hurt(game) -> void:
		if state == "stalk":
			state = "walk"; dazed = 32; cool = 45
		if not rage and hp < max_hp * 0.5:
			rage = true; game.fx.spark(x, y - 30, 6, EnemiesF6.MAG, 1.6, 14)
	func update(game) -> void:
		tick()
		if dazed > 0:
			daze_update(game); return
		var p = game.player
		var dx: float = p.x - x; var dy: float = p.y - y
		if cool > 0: cool -= 1
		var near: bool = absf(dx) < 170 and absf(dy) < 50 and p.state != "dead" and not calm(game)
		match state:
			"walk":
				if near and dx != 0: facing = C.sgn(dx)
				if ground:
					hopping = false
					var sp := (0.6 if rage else 0.38) if near else 0.25
					if wall_ahead(game, facing) or ledge_ahead(game, facing) or hitWall != 0:
						if not near: facing = -facing
						vx = 0
					else: vx = facing * sp * (0.6 + 0.4 * absf(sin(phase * 1.6)))   # the lurch
					phase += absf(vx) * 0.17
					if near and cool <= 0 and absf(dx) < 44 and absf(dy) < 24:
						# Test a raised guard once. Strike during the shuffle to stagger it.
						if (p.guard and p.facing == -facing) or (elite and absf(dx) > 24 and read_pattern() == "reach"):
							state = "stalk"; st = 0; vx = 0
						else: begin_grab(game)
			"stalk":
				st += 1
				vx = facing * 0.65 if dx * facing > 18 and can_step(game, facing) else 0.0
				phase += absf(vx) * 0.17
				if not near or dx * facing < 0 or absf(dx) > 52:
					state = "walk"; cool = 35; vx = 0
				elif st >= 16: begin_grab(game)
			"grab":
				st += 1
				if st == 18: game.audio.sfx("swipe")
				vx = facing * (2.2 if rage else 1.8) if st >= 18 and st < 28 and can_step(game, facing) else 0.0
				if st > 60: state = "walk"; cool = 45 if rage else 75
		physics(game)
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		var an := "walk"; var i := CastSprite.loop_index("husk", "walk", phase); var v := "rage" if rage else "base"
		if dazed > 0: an = "stagger"; i = 0 if dazed > 30 else 1
		elif state == "grab": an = "grab"; i = CastSprite.timed_index("husk", "grab", st)
		elif absf(vx) < 0.05: an = "idle"; i = (t / 20) % 4
		CastSprite.draw(ctx, "husk", Enemies.flash_v(self, v), an, i, sx, sy, facing)
		var hd := CastSprite.pt("husk", an, i, "head", Vector2(3, -34))
		var tell: bool = state == "grab" and st < 18
		ctx.glow(sx + facing * (hd.x + 1), sy + hd.y, EnemiesF6.MAG, 8 if tell else 4, 0.8 if tell else 0.4)

# =================================================================== docent
## A founder-faced tour-guide animatronic. Keeps its distance, waves, and throws a magenta "advert" bolt from its palm.
class Docent extends Enemies.Base:
	var phase := 0.0; var cool := 60
	var retreat_cd := 0
	var aim := Vector2.ZERO
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Docent", "hp": 30.0, "atk": 12.0, "def": 0.0, "xp": 22, "hw": 6.0, "h": 36.0, "machine": true, "drops": [["cell", 0.5], ["mp", 0.2]]})
		state = "walk"; cool = 40 + randi() % 50
	func scan_points() -> Array: return [[Vector2(x + facing * 8, y - 24), "CLOSE IN. IT CAN'T MELEE"]]
	func attack_boxes() -> Array: return []
	func on_hurt(game) -> void:
		var p = game.player
		if state == "cast" and st < 20 and p.is_pulse() and p.attack.hit.has(self):
			state = "walk"; dazed = 40; cool = 60
			game.audio.sfx("drone_powerdown")
	func update(game) -> void:
		tick()
		if dazed > 0:
			daze_update(game); return
		var p = game.player
		var dx: float = p.x - x; var dy: float = p.y - y
		if cool > 0: cool -= 1
		var near: bool = absf(dx) < 200 and absf(dy) < 70 and p.state != "dead" and not calm(game)
		if retreat_cd > 0: retreat_cd -= 1
		match state:
			"walk":
				if near and dx != 0: facing = C.sgn(dx)
				if near and retreat_cd == 0 and absf(dx) < 64 and absf(dy) < 32:
					if (p.facing == -facing and p.state == "dash") or (elite and can_step(game, -facing) and read_pattern() != ""):
						state = "retreat"; st = 0; retreat_cd = 100; vx = 0
						physics(game); return
				if ground:
					hopping = false
					var ad := absf(dx); var want := 0.0
					if near:
						if ad > 150: want = 0.45
						elif ad < 90: want = -0.5
					else: want = 0.25
					var dir := facing if want >= 0 else -facing
					if wall_ahead(game, dir) or ledge_ahead(game, dir) or hitWall != 0:
						if not near: facing = -facing
						vx = 0
					elif t % 30 < 22: vx = dir * absf(want)       # jerky, stop-start gait
					else: vx = 0
					phase += absf(vx) * 0.17
				if near and cool <= 0 and absf(dx) < 190: state = "cast"; st = 0; vx = 0; game.audio.sfx("charge")
			"retreat":
				# One burst, then a pause even if cornered or crossed.
				st += 1
				vx = -facing * 1.35 if st <= 12 and can_step(game, -facing) else 0.0
				phase += absf(vx) * 0.17
				if st >= 36: state = "walk"
			"cast":
				st += 1; vx = 0
				if st <= 10: aim = Vector2(p.x, p.y - 18)
				if st == 20:
					var pp := CastSprite.pt("docent", "cast", 1, "palm", Vector2(7, -24))
					var ox := x + facing * pp.x; var oy := y + pp.y
					var a := atan2(aim.y - oy, facing * maxf(8, facing * (aim.x - ox)))
					Proj.fire(game, {"type": "bolt", "owner": "enemy", "x": ox, "y": oy, "vx": cos(a) * 2.6, "vy": sin(a) * 2.6, "dmg": atk, "w": 6.0, "h": 6.0, "col": "#ff3cac", "life": 160})
				if st > 50: state = "walk"; cool = 90 + randi() % 50
		physics(game)
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		var an := "walk"; var i := CastSprite.loop_index("docent", "walk", phase); var v := "base"
		if dazed > 0: an = "stagger"; i = 0 if dazed > 30 else 1
		elif state == "cast":
			an = "cast"; i = CastSprite.timed_index("docent", "cast", st)
			if st < 20: v = "charge"
		elif absf(vx) < 0.05: an = "idle"; i = (t / 16) % 4
		CastSprite.draw(ctx, "docent", Enemies.flash_v(self, v), an, i, sx, sy, facing)
		var pp := CastSprite.pt("docent", an, i, "palm", Vector2(7, -24))
		ctx.glow(sx + facing * pp.x, sy + pp.y, EnemiesF6.MAG, 9 if state == "cast" and st < 20 else 4, 0.6)
		game.lights.push_back({"x": x, "y": y - 24, "r": 14})

# ================================================================== synapse
## A glass sphere of magenta nerve. Hovers above Tobin, glows, then dives at where he stood. Any hit grounds it.
class Synapse extends Enemies.Base:
	var spacing := 40.0
	var home_y := 0.0; var cd := 60; var side := 1; var tx := 0.0; var ty := 0.0
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Synapse Drone", "hp": 14.0, "atk": 11.0, "def": 0.0, "xp": 16, "hw": 7.0, "h": 14.0, "machine": true, "gravity": false, "knock": false, "drops": [["cell", 0.4], ["mp", 0.2]]})
		home_y = y; state = "hover"; cd = 50 + randi() % 60; side = 1 if randf() < 0.5 else -1
	func scan_points() -> Array: return [[Vector2(x, y), "ANY HIT GROUNDS IT"]]
	func box() -> Dictionary: return C.box(x - 7, y - 7, 14, 14)
	func attack_boxes() -> Array: return [box()] if state == "dive" and stun <= 0 else []
	func parried(game) -> void:
		if state == "dive": on_hurt(game)
	func on_hurt(game) -> void:
		if stun <= 0:
			stun = 110; vx = 0; vy = 0; state = "hover"; game.audio.sfx("tink"); game.audio.sfx("drone_powerdown")
	func update(game) -> void:
		tick()
		var p = game.player
		var dx: float = p.x - x
		if stun > 0:
			stun -= 1
			vy = minf(vy + 0.15, 3); y += vy
			var fy := EnemiesF6.floor_y(game, x, y - 8)
			if y + 7 > fy: y = fy - 7; vy = 0
			if t % 6 == 0: game.fx.spark(x, y - 4, 2, EnemiesF6.MAG, 1.2, 10)
			if stun == 0:
				spacing = drone_spacing(40.0)
				if spacing > 40: side = C.sgn(dx) if dx != 0 else p.facing
				state = "return"
			return
		if not on_screen(game, 40): return
		if dx != 0: facing = C.sgn(dx)
		match state:
			"hover":
				var want: float = clampf(p.x - side * spacing, 16, game.room.pw - 16) if spacing > 40 else p.x - side * 40
				x += clampf((want - x) * 0.02, -0.8, 0.8)
				y += clampf((home_y + sin(t * 0.06) * 5 - y) * 0.1, -1, 1)
				cd -= 1
				if cd <= 0 and not calm(game) and absf(dx) < 160 and p.state != "dead":
					spacing = 40.0
					tx = p.x; ty = p.y - 14
					state = "charge"; st = 0; game.audio.sfx("charge")
			"charge":
				st += 1
				# Lead a runner, but never extrapolate a dash. Freeze the visible line before launch.
				if st <= 18:
					x += C.rnd(-0.6, 0.6)
					tx = p.x + (0.0 if p.state == "dash" else clampf(p.vx * 8, -14, 14))
					ty = p.y - 14
					if st == 18: game.audio.sfx("tink")
				if st == 30:
					var a := atan2(ty - y, tx - x)
					vx = cos(a) * 3.2; vy = sin(a) * 3.2
					state = "dive"; st = 0; game.audio.sfx("dash")
			"dive":
				st += 1
				var gx := floori((x + vx) / TS); var gy := floori((y + vy + 7) / TS)
				if st > 34 or game.room.solid(gx, gy):
					state = "recover"; st = 0; vx = 0; vy = 0
				else: x += vx; y += vy
			"recover":
				st += 1
				if st >= 36: state = "return"
			"return":
				y += clampf(home_y - y, -1.4, 1.4)
				if absf(home_y - y) < 2:
					state = "hover"; cd = 80 + randi() % 50
					if spacing == 40: side = -side
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		var stn := stun > 0
		var an := "stunned" if stn else ("charge" if state in ["charge", "dive"] else "hover")
		var v := Enemies.flash_v(self, "dead" if stn else ("charge" if state in ["charge", "dive"] else "base"))
		CastSprite.draw(ctx, "synapse", v, an, 0 if stn else (t >> 2) % 4, sx, sy, facing)
		if stn: return
		var hot: bool = state in ["charge", "dive"]
		ctx.glow(sx, sy, EnemiesF6.MAG, 12 if hot else 7, 0.8 if hot else 0.45)
		game.lights.push_back({"x": x, "y": y, "r": 20})

# ================================================================= caretaker
## Floor 6 sub-boss in the Pod Nursery. A six-armed nurse machine that rides a ceiling rail.
## Stab: tracks over Tobin, drops its arms into the floor and sticks there (the opening).
## Sweep: drops low at one wall and drags its scalpels across the room (jump it).
## Inject: a fan of needles. At half health it speeds up.
class Caretaker extends Enemies.Base:
	var rail_y := 0.0; var drop_y := 0.0; var next := 60.0; var angry := false
	var sweep_dir := 1
	var needle_angle := 0.0
	var stab_due := false
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "The Caretaker", "hp": 650.0, "atk": 23.0, "def": 2.0, "xp": 300, "hw": 14.0, "h": 40.0, "boss": true, "knock": false, "gravity": false, "machine": true, "drops": []})
		rail_y = float(o.get("rail", 4.5)) * TS; y = rail_y
		state = "dormant"; facing = -1
	func wake(_game) -> void:
		if state == "dormant": state = "intro"; st = 0
	func body_y() -> float: return rail_y + drop_y
	func box() -> Dictionary: return C.box(x - 14, body_y() + 4, 28, 36)
	func attack_boxes() -> Array:
		var b: Array = []
		var by := body_y()
		if state == "stab" and st >= 22 and st < 31: b.push_back(C.box(x - 16, by + 36, 32, 26))
		if state == "sweep" and st >= 30: b.push_back(C.box(x - 24, by + 40, 48, 18))
		return b
	func go(s: String) -> void: state = s; st = 0; vx = 0
	func done() -> void:
		state = "track"; st = 0
		next = (25 + C.rnd(25)) if angry else (50 + C.rnd(35))
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if state in ["dormant", "intro", "defeat"]: return false
		var m := 1.6 if state == "stab" and st >= 31 else 1.0
		var ok := super(game, dmg * m, src_x)
		if ok and not angry and hp < max_hp * 0.5 and hp > 0:
			angry = true
			game.fx.show_banner("TRIAGE", "THE CARETAKER SPEEDS UP", EnemiesF6.MAG, 120)
			game.audio.sfx("roar"); game.fx.shake(4, 20)
		return ok
	func die(game) -> void:
		if state == "defeat": return
		hp = 0; go("defeat"); invuln = true
		game.audio.sfx("collapse"); game.fx.shake(5, 30)
	func on_die(game) -> void: game.on_boss_defeated(self)
	func update(game) -> void:
		tick(); st += 1
		var p = game.player
		var dx: float = p.x - x
		var fl: float = EnemiesF6.floor_y(game, x, rail_y + 20)
		var low := fl - rail_y - 56.0           # how far the body drops so the arm tips reach the floor
		if state == "dormant": return
		if state == "intro":
			invuln = true
			if st > 90:
				invuln = false; done()
			return
		if state == "defeat":
			drop_y = minf(drop_y + 0.4, low)
			if st % 7 == 0: game.fx.explode(x + C.rnd(-14, 14), body_y() + C.rnd(4, 40), EnemiesF6.MAG if randf() < 0.6 else C.cyan, 0.7)
			if st % 12 == 0: game.audio.sfx("explode")
			if st > 110:
				game.fx.explode(x, body_y() + 20, EnemiesF6.MAG, 3.0); game.fx.shake(6, 30)
				super.die(game)
			return
		var sp := 1.3 if angry else 0.9
		match state:
			"track":
				drop_y += clampf(-drop_y, -1, 1)
				if dx != 0: facing = C.sgn(dx)
				x += clampf(dx * 0.03, -sp, sp)
				next -= 1
				if next <= 0 and p.state != "dead":
					var r := randf()
					var read := "" if stab_due else read_pattern()
					if stab_due: go("stab")
					elif read == "reach": go("inject")
					elif read == "inside": go("stab")
					elif r < 0.5 or absf(dx) < 30: go("stab")
					elif r < 0.78: go("sweep"); sweep_dir = 1 if x < game.room.pw / 2 else -1
					else: go("inject")
					stab_due = state != "stab"
					if state == "inject": needle_angle = atan2(p.y - 16 - body_y() - 40, p.x - x)
			"stab":
				if st < 22:
					if st == 6: game.audio.sfx("tink")
					if st == 1: game.audio.sfx("charge")
				elif st == 22: game.audio.sfx("swipe")
				elif st < 30: drop_y = minf(drop_y + low / 6.0, low)
				if st == 30:
					game.fx.shake(3, 10); game.audio.sfx("clang"); game.fx.debris(x, fl, 8, ["#c8ccd8", "#ff3cac"])
				if st > (78 if angry else 90):
					drop_y = maxf(drop_y - 2.0, 0.0)
					if drop_y <= 0: done()
			"sweep":
				var wall: float = 40.0 if sweep_dir > 0 else game.room.pw - 40.0
				if st < 30:
					x += (wall - x) / (30 - st); drop_y = minf(drop_y + 2.5, low + 6)
					if st == 1: game.audio.sfx("charge")
				else:
					x += sweep_dir * (3.0 if angry else 2.4)
					facing = sweep_dir
					if st % 4 == 0: game.fx.spark(x + sweep_dir * 20, fl - 4, 2, "#e8f0ff", 1.4, 8)
					if x < 36 or x > game.room.pw - 36 or st > 200:
						x = clampf(x, 36, game.room.pw - 36); done()
			"inject":
				drop_y += clampf(-drop_y, -1, 1)
				if st == 26 or (angry and st == 46):
					for k in 3:
						var a := needle_angle + (k - 1) * 0.26
						Proj.fire(game, {"type": "bolt", "owner": "enemy", "x": x, "y": body_y() + 40, "vx": cos(a) * 2.2, "vy": sin(a) * 2.2, "dmg": atk * 0.8, "w": 5.0, "h": 5.0, "col": "#ff3cac", "life": 140})
				if st > 60: done()
		x = clampf(x, 36, game.room.pw - 36)
		y = body_y() + 40
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var ry := rail_y - cam.y; var by := body_y() - cam.y
		# the rail and the cable the carriage hangs from
		ctx.fill_rect(0, ry - 4, C.VW, 3, "#2a3048"); ctx.fill_rect(0, ry - 4, C.VW, 1, "#6a7898")
		if drop_y > 1: ctx.line(sx, ry, sx, by, "#151a28", 2)
		var an := "idle"; var i := (t / 6) % 8; var v := "base"
		match state:
			"stab":
				an = "stab"; i = CastSprite.timed_index("caretaker", "stab", st)
				if st < 22: v = "charge"
			"sweep":
				an = "sweep"; i = 2 if st >= 30 else CastSprite.timed_index("caretaker", "sweep", st)
				if st < 30: v = "charge"
			"inject": an = "inject"; i = 0 if st < 26 else 1
			"defeat": an = "stagger"; i = (t / 10) % 2; v = "hurt"
		if angry and v == "base": v = "hurt"
		CastSprite.draw(ctx, "caretaker", Enemies.flash_v(self, v), an, i, sx, by, facing)
		var ep := CastSprite.pt("caretaker", an, i, "eye", Vector2(9, 18))
		var hot: bool = v == "charge"
		ctx.glow(sx + facing * ep.x, by + ep.y, EnemiesF6.MAG, 12 if hot else 6, 0.8 if hot else 0.5)
		game.lights.push_back({"x": x, "y": body_y() + 20, "r": 30})

# ================================================================== founder
## Floor 6 boss in the Brain Core: Adryel Ostrander, a porcelain bust wired into the ceiling, and his two hands.
## Phase 1 "hands": the bust is shielded; the hands slam, clap and sweep. Break both.
## Phase 2 "face": the bust lowers, the face opens; eye bolts and a sweeping eye beam. Hit the face.
## Phase 3 "core": below half health his chest core burns open; everything is faster and cables rain down.
class Founder extends Enemies.Base:
	static var tex := {}
	var hands: Array = []
	var hand_turn := 0
	var orb_angle := 0.0
	var beam_fast := false
	# One conductor: neither hand can start a tell during the other's punish window.
	func conduct(game, p) -> void:
		var live := live_hands()
		if live.is_empty() or p.state == "dead": return
		for hd in live:
			if hd.state != "idle": return
		next -= 1
		if next > 0: return
		var target := clampf(p.x, 36, game.room.pw - 36)
		if live.size() == 2 and hand_turn % 3 == 2:
			for hd in live:
				hd.state = "clap"; hd.st = 0; hd.clap_x = clampf(target, 62, game.room.pw - 62)
			game.audio.sfx("whip_charge")
		else:
			var hand = live[hand_turn % live.size()]
			var sweep := hand_turn % 3 == 1
			hand.state = "sweep" if sweep else "slam"
			hand.st = 0; hand.mark = target
		hand_turn += 1
		next = 12 if live.size() == 1 else 18
		game.audio.sfx("charge")
	var phase := 1; var next := 80.0; var sink := 0.0
	var cx := 0.0; var top0 := 0.0; var pods: Array = []
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "The Founder", "hp": 980.0, "atk": 24.0, "def": 2.0, "xp": 600, "hw": 20.0, "h": 80.0, "boss": true, "knock": false, "gravity": false, "machine": true, "drops": []})
		state = "dormant"; facing = -1; cx = x; top0 = 8.0
		for n in ["bust", "hand_open", "hand_side", "hand_fist", "hand_open_l", "hand_side_l", "hand_fist_l"]:
			if not tex.has(n): tex[n] = load("res://assets/sprites/founder/%s.png" % n)
	static func t_(n: String) -> Texture2D: return tex.get(n)
	func bust_top() -> float: return top0 + sink
	func wake(game) -> void:
		if state != "dormant": return
		state = "intro"; st = 0
		for side in [-1, 1]:
			var hd := FounderHand.new(game, {"x": cx + side * 120, "y": 90.0})
			hd.boss_ref = self; hd.side = side; hd.spec = {"type": "founder_hand"}
			hands.push_back(hd); game.enemies.push_back(hd)
	func box() -> Dictionary:
		var tp := bust_top()
		return C.box(cx - 20, tp + 12, 40, 90)
	func hurt_box() -> Dictionary:
		var tp := bust_top()
		if phase == 3: return C.box(cx - 18, tp + 70, 36, 50)
		return C.box(cx - 18, tp + 14, 36, 80)
	func attack_boxes() -> Array: return []
	func live_hands() -> Array: return hands.filter(func(h): return not h.dead and h.state != "broken")
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if state in ["dormant", "intro", "defeat", "lower"]: return false
		if phase == 1:
			game.audio.sfx("tink"); game.fx.spark(cx, bust_top() + 50, 4, EnemiesF6.MAG)
			return false
		var ok := super(game, dmg, src_x)
		if ok and phase == 2 and hp < max_hp * 0.5 and hp > 0:
			phase = 3; next = 40; spawn_pods(game)
			game.fx.show_banner("THE CORE", "HIS CHEST BURNS OPEN", EnemiesF6.MAG, 140)
			game.audio.sfx("roar"); game.fx.shake(5, 30); game.fx.flash = 14; game.fx.flash_col = EnemiesF6.MAG
		return ok
	func hand_broken(game) -> void:
		if live_hands().is_empty() and phase == 1:
			state = "lower"; st = 0; phase = 2
			game.fx.show_banner("THE FACE", "HE COMES DOWN HIMSELF", EnemiesF6.MAG, 140)
			game.audio.sfx("roar"); game.fx.shake(4, 30)
	func die(game) -> void:
		if state == "defeat": return
		hp = 0; state = "defeat"; st = 0; invuln = true
		if beam_proj != null: beam_proj.dead = true; beam_proj = null
		BeamFX.drive(game, "off", Vector2.ZERO, Vector2.ZERO, 0.0)
		for hd in hands:
			if not hd.dead: hd.dead = true; game.fx.explode(hd.x, hd.y, EnemiesF6.MAG, 0.8)
		for pd in pods:
			if pd.state != "broken": pd.die(game)
		for e in game.enemies:
			if e is Synapse and not e.dead: e.dead = true; game.fx.explode(e.x, e.y, EnemiesF6.MAG, 0.5)
		game.audio.sfx("collapse"); game.fx.shake(6, 40)
	func on_die(game) -> void: game.on_boss_defeated(self)
	func update(game) -> void:
		tick(); st += 1; _parts_update()
		var p = game.player
		x = cx; y = bust_top() + 110
		if state == "dormant": return
		if state == "intro":
			invuln = true
			if st > 100:
				state = "fight"; st = 0; invuln = false; next = 40
			return
		if state == "defeat":
			if st % 6 == 0: game.fx.explode(cx + C.rnd(-30, 30), bust_top() + C.rnd(10, 120), EnemiesF6.MAG if randf() < 0.6 else C.cyan, 0.8)
			if st % 10 == 0: game.audio.sfx("explode")
			sink += 0.3
			if st > 140:
				game.fx.explode(cx, bust_top() + 60, EnemiesF6.MAG, 4.0); game.fx.shake(8, 40)
				super.die(game)
			return
		if state == "lower":
			sink = minf(sink + 1.0, 70.0)
			if sink >= 70.0:
				state = "fight"; st = 0; next = 40
				spawn_pods(game)
			return
		if phase == 1:
			conduct(game, p)
			return
		var fast := phase == 3
		next -= 1.6 if fast else 1.0
		var eye := Vector2(cx, bust_top() + 40)
		match state:
			"fight":
				if next <= 0 and p.state != "dead":
					var read := read_pattern()
					state = "orbs" if read == "inside" or (read == "" and randf() < 0.55) else "beam"
					beam_fast = fast
					orb_angle = atan2(p.y - 18 - eye.y, p.x - eye.x)
					st = 0
					game.audio.sfx("charge")
			"orbs":
				if st == 24 or st == 44 or (fast and st == 64):
					for k in 5:
						var a := orb_angle + (k - 2) * 0.2
						Proj.fire(game, {"type": "bolt", "owner": "enemy", "x": eye.x, "y": eye.y, "vx": cos(a) * 2.6, "vy": sin(a) * 2.6, "dmg": atk, "w": 6.0, "h": 6.0, "col": "#ff3cac", "life": 220})
				if st > 80: state = "fight"; next = 40 + C.rnd(30)
			"beam":
				_beam_update(game, p, eye, beam_fast)
		_feed(game)
		if fast and t % 360 == 0 and game.enemies.filter(func(e): return e is Synapse and not e.dead).size() < 2:
			var dr := Synapse.new(game, {"x": cx + (-1 if randf() < 0.5 else 1) * 90.0, "y": bust_top() + 30})
			dr.spec = {"type": "synapse"}; game.enemies.push_back(dr); game.fx.spark(dr.x, dr.y, 6, EnemiesF6.MAG)
		if fast and state == "fight" and t % 40 == 0:
			# falling cable sparks
			var rx: float = p.x + C.rnd(-60, 60)
			Proj.fire(game, {"type": "bolt", "owner": "enemy", "x": rx, "y": 24.0, "vx": 0.0, "vy": 2.4, "dmg": atk * 0.7, "w": 5.0, "h": 8.0, "col": "#ff3cac", "life": 120})
	# ------------------------------------------------------------- feeding pods
	## Two pods by the walls pump sleepers' life up a cable into him. Whip them to cut the feed.
	func spawn_pods(game) -> void:
		for side in [-1, 1]:
			var have := false
			for pd in pods:
				if pd.side == side and pd.state != "broken": have = true
			if have: continue
			var px: float = 52.0 if side < 0 else game.room.pw - 52.0
			var pd := FeedPod.new(game, {"x": px, "y": EnemiesF6.floor_y(game, px, 100)})
			pd.boss_ref = self; pd.side = side; pd.spec = {"type": "feed_pod"}
			pods.push_back(pd); game.enemies.push_back(pd)
	func _feed(game) -> void:
		var cap := max_hp if phase == 2 else max_hp * 0.5
		for pd in pods:
			if pd.state == "feed" and pd.st % 90 == 89 and hp < cap:
				hp = minf(cap, hp + 7.0)
				game.fx.spark(cx, bust_top() + 50, 3, EnemiesF6.MAG)
	# ------------------------------------------------------------- eye beam
	# Charge the eye, lock aim, fire a sweeping beam, then burn out.
	var aim := 0.0; var beam_proj = null; var hit := Vector2.ZERO; var parts: Array = []
	var arcs_seed := 0
	func beam_times(fast: bool) -> Array: return [32 if fast else 44, 40, 20]      # charge, fire, burn-out
	func _beam_end(game, eye: Vector2, a: float) -> Vector2:
		var d := 0.0
		while d < 460:
			var q := eye + Vector2(cos(a), sin(a)) * d
			if q.y > 8 and game.room.solid(int(floor(q.x / TS)), int(floor(q.y / TS))): return q
			d += 4
		return eye + Vector2(cos(a), sin(a)) * 460
	func _part(pos: Vector2, vel: Vector2, life: int, col: Color, sz: float = 1.0, pull = null) -> void:
		if parts.size() < 260: parts.push_back({"p": pos, "v": vel, "l": life, "l0": life, "c": col, "s": sz, "pull": pull})
	func _parts_update() -> void:
		for q in parts:
			if q.pull != null:
				var to: Vector2 = q.pull - q.p
				q.v = q.v * 0.86 + to * 0.06
			else: q.v = q.v * 0.94 + Vector2(0, 0.05)
			q.p += q.v; q.l -= 1
		parts = parts.filter(func(q): return q.l > 0)
	func _beam_update(game, p, eye: Vector2, fast: bool) -> void:
		var T := beam_times(fast); var ch: int = T[0]; var fi: int = T[1]; var bo: int = T[2]
		var want := atan2(p.y - 16 - eye.y, p.x - eye.x)
		if st == 1:
			aim = want; game.audio.sfx("charge"); game.audio.sfx("drone_charge")
		if st < ch:
			if st < ch - 14: aim = lerp_angle(aim, want, 0.09)
			elif st == ch - 14: game.audio.sfx("tink"); game.audio.sfx("whip_charge")
			hit = _beam_end(game, eye, aim)
			var gap := maxi(2, 12 - st / 5)
			if st % gap == 0: game.audio.sfx("tink")
			BeamFX.drive(game, "charge", eye, hit, float(st) / ch, st >= ch - 14)
		elif st == ch:
			beam_proj = Proj.new({"type": "fbeam", "owner": "enemy", "x": eye.x, "y": eye.y, "ang": aim, "warn": 0, "dur": fi, "dmg": atk * 1.3, "life": fi + 4})
			game.projs.push_back(beam_proj)
			game.audio.sfx("shot")
			game.fx.flash = 10; game.fx.flash_col = EnemiesF6.MAG; game.fx.shake(7, fi)
			BeamFX.drive(game, "fire", eye, hit, 26.0)
		elif st < ch + fi:
			aim = lerp_angle(aim, want, 0.012)                       # drags after him
			if beam_proj != null: beam_proj.ang = aim
			hit = _beam_end(game, eye, aim)
			if st % 6 == 0:
				game.fx.debris(hit.x, hit.y, 3, ["#e8ecf4", "#ff3cac", "#ffd0ec"])
			if st % 5 == 0: game.audio.sfx("crack")
			if st % 8 == 0: game.audio.sfx("explode")
			var u := st - ch
			BeamFX.drive(game, "fire", eye, hit, (22.0 if u < 4 else 15.0) + sin(t * 1.3) * 2.5 + sin(t * 0.37) * 1.5)
		elif st < ch + fi + bo:
			if beam_proj != null: beam_proj.dead = true; beam_proj = null
			BeamFX.drive(game, "fade", eye, hit, 1.0 - float(st - ch - fi) / bo)
		else:
			BeamFX.drive(game, "off", eye, hit, 0.0)
			state = "fight"; next = 36 + C.rnd(30)

	## Beam lighting and firing flash. The beam itself is drawn by beam_fx.gd.
	func _beam_draw(ctx: Ctx, game) -> void:
		if state != "beam": return
		var T := beam_times(beam_fast); var ch: int = T[0]
		if st < ch:
			var k := float(st) / ch
			game.lights.push_back({"x": cx, "y": bust_top() + 40, "r": 30 + 40 * k})
			return
		var u := st - ch
		if u < 36:
			game.lights.push_back({"x": hit.x, "y": hit.y, "r": 70})
			game.lights.push_back({"x": cx, "y": bust_top() + 40, "r": 60})
		if u < 4: ctx.fill_rect(0, 0, C.VW, C.VH, C.rgba(Color.WHITE, 0.3 * (4 - u) / 4.0))

	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var bt: Texture2D = t_("bust")
		if bt == null: return
		var tp := bust_top() - cam.y; var bx := cx - cam.x - bt.get_width() / 2.0
		# cable bundle from the ceiling into the skull
		for k in 5:
			var kx := cx - cam.x - 16 + k * 8
			ctx.line(kx, -cam.y, kx + sin(t * 0.03 + k) * 2, tp + 10, "#1a1e2c" if k % 2 else "#2c3448", 2)
		var a := 1.0
		if state == "dormant": a = 0.85
		# the lowered bust sinks into the pit: clip it at the floor line
		var bw := float(bt.get_width())
		var vis := clampf(EnemiesF6.floor_y(game, cx, 100) + 4 - bust_top(), 0, float(bt.get_height()))
		ctx.image_region(bt, Rect2(0, 0, bw, vis), Rect2(roundf(bx), roundf(tp), bw, vis), a)
		var eye := Vector2(cx - cam.x, tp + 40)
		var pulse := 0.5 + 0.3 * sin(t * 0.08)
		if phase >= 2 and state != "dormant":
			ctx.glow(eye.x, eye.y, EnemiesF6.MAG, 16 if state != "fight" else 10, pulse + 0.2)
		if phase == 1 and state != "dormant":
			# shield shimmer over the bust
			ctx.glow(cx - cam.x, tp + 60, Color("#9fe8ff"), 50, 0.12 + 0.06 * sin(t * 0.1))
		if phase == 3:
			ctx.glow(cx - cam.x, tp + 96, EnemiesF6.MAG, 26, 0.6 + 0.3 * sin(t * 0.2))
		if flash > 0 and flash % 4 < 2: ctx.glow(cx - cam.x, tp + 60, Color.WHITE, 40, 0.6)
		_beam_draw(ctx, game)
		game.lights.push_back({"x": cx, "y": bust_top() + 60, "r": 60})

## One of the Founder's hands, on a cable from the ceiling. Slam: hovers over Tobin with the palm light on,
## then drops and sends shockwaves along the floor; stays down a moment (hit it). Sweep: a fist drags along the floor.
class FounderHand extends Enemies.Base:
	var boss_ref = null; var side := 1; var home := Vector2.ZERO; var fl := 176.0
	var mark := 0.0; var clap_x := 0.0
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Founder's Hand", "hp": 220.0, "atk": 16.0, "def": 2.0, "xp": 0, "hw": 14.0, "h": 40.0, "knock": false, "gravity": false, "machine": true, "drops": []})
		state = "idle"
	func box() -> Dictionary: return C.box(x - 13, y - 36, 26, 40)
	func attack_boxes() -> Array:
		if state == "slam" and st >= 28 and st < 40: return [box()]
		if state == "clap" and st >= 34 and st < 50: return [C.box(x - 13, y - 26, 26, 26)]
		if state == "sweep" and st >= 28: return [C.box(x - 13, y - 22, 26, 22)]
		return []
	func exposed() -> bool:
		return (state == "slam" and st >= 40) or (state == "clap" and st >= 50) or state == "recover"
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if state in ["broken", "rise"] or boss_ref == null or boss_ref.state != "fight": return false
		var m := 1.5 if exposed() else 1.0
		return super(game, dmg * m, src_x)
	func die(game) -> void:
		if state == "broken": return
		state = "broken"; st = 0; invuln = true
		game.fx.explode(x, y - 20, EnemiesF6.MAG, 1.4); game.audio.sfx("explode_big"); game.fx.shake(4, 20)
		if boss_ref != null: boss_ref.hand_broken(game)
	func update(game) -> void:
		tick(); st += 1
		if boss_ref == null: return
		fl = EnemiesF6.floor_y(game, x, 100)
		if home == Vector2.ZERO: home = Vector2(boss_ref.cx + side * 120, 96)
		if state == "broken":
			y = minf(y + 2.0, fl); if st > 60: dead = true
			if st % 8 == 0: game.fx.spark(x, y - 10, 3, EnemiesF6.MAG, 1.4, 12)
			return
		if boss_ref.state != "fight":
			x += (home.x - x) * 0.05; y += (home.y - y) * 0.05; return
		match state:
			"idle":
				x += (home.x + sin(t * 0.02 + side) * 12 - x) * 0.05
				y += (home.y + sin(t * 0.05 + side) * 4 - y) * 0.08
			"slam":
				if st < 28:
					x += (mark - x) / (28 - st); y += (fl - 100 - y) * 0.14
				elif st < 34: y = minf(y + 18, fl)
				if st == 34:
					y = fl
					game.fx.shake(4, 14); game.audio.sfx("clang"); game.fx.debris(x, fl, 10, ["#e8ecf4", "#ff3cac"])
					for d in [-1, 1]:
						Proj.fire(game, {"type": "shock", "owner": "enemy", "x": x + d * 16, "y": fl - 5, "vx": d * 2.9, "w": 8.0, "h": 8.0, "dmg": atk * 0.6, "col": "#ff3cac", "life": 60})
				if st > 92:
					state = "rise"; st = 0
			"sweep":
				var start_x := clampf(mark + side * 108, 36, game.room.pw - 36)
				if st < 28:
					x += (start_x - x) / (28 - st); y += (fl - y) * 0.16
				else:
					var stop := clampf(mark - side * 44, 36, game.room.pw - 36)
					x = move_toward(x, stop, 3.6); y = fl
					if st % 4 == 0: game.fx.spark(x, fl - 2, 2, "#e8f0ff", 1.4, 8)
					if x == stop: state = "recover"; st = 0
			"recover":
				if st >= 44: state = "rise"; st = 0
			"clap":
				# both hands drop to Tobin's height either side of him, then rush together: jump it
				var gx: float = clamp(clap_x + side * 110.0, 30.0, game.room.pw - 30.0)
				if st < 34:
					x += (gx - x) * 0.18; y += (fl - 4 - y) * 0.18
					if st % 6 == 0: game.fx.spark(x, y - 18, 2, EnemiesF6.MAG, 1.0, 8)
				elif st < 50:
					x += (clap_x + side * 12 - x) / (50 - st); y = fl - 4
					if st == 49 and side < 0:
						game.audio.sfx("clang"); game.fx.shake(5, 14); game.fx.debris(clap_x, fl - 16, 8, ["#e8ecf4", "#ff3cac"])
				elif st > 96: state = "rise"; st = 0
			"rise":
				x += (home.x - x) * 0.08; y += (home.y - y) * 0.08
				if st > 28: state = "idle"; st = 0
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var n := "hand_side"
		if state == "slam" or state == "clap": n = "hand_open"
		elif state == "sweep" or state == "broken": n = "hand_fist"
		var tx_: Texture2D = Founder.t_(n + ("_l" if side < 0 else ""))
		if tx_ == null: return
		var w := float(tx_.get_width()); var hh := float(tx_.get_height())
		var sx := x - cam.x; var sy := y - cam.y
		# the cable up to the ceiling
		ctx.line(sx, -cam.y, sx, sy - hh + 20, "#151a28", 3)
		ctx.image(tx_, sx - w / 2.0, sy - hh + 10, 0.6 if state == "broken" else 1.0)
		if state == "clap" and st < 34:
			ctx.glow(sx, sy - 18, EnemiesF6.MAG, 14, 0.4 + 0.5 * float((st >> 2) % 2))
		if state == "slam" and st < 34:
			var pa := 0.4 + 0.5 * float((st >> 2) % 2)
			ctx.glow(sx, sy - 18, EnemiesF6.MAG, 14, pa)
		if flash > 0 and flash % 4 < 2: ctx.glow(sx, sy - 20, Color.WHITE, 22, 0.7)
		game.lights.push_back({"x": x, "y": y - 20, "r": 22})

## A harvest pod by the arena wall, cabled up into the Founder. Rises out of the floor, then pumps a pulse of
## life up the cable every 90 frames (heals him). Whip it to smash the glass and snap the cable.
class FeedPod extends Enemies.Base:
	static var tex := {}
	var boss_ref = null; var side := 1; var rise := 0.0; var snap := 0.0
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Feeding Pod", "hp": 36.0, "atk": 0.0, "def": 0.0, "xp": 20, "hw": 9.0, "h": 44.0, "knock": false, "gravity": false, "machine": true, "drops": [["mp", 0.5]]})
		state = "rise"; invuln = true
		for n in ["pod", "pod_broken"]:
			if not tex.has(n): tex[n] = load("res://assets/sprites/founder/%s.png" % n)
	func scan_points() -> Array: return [[Vector2(x, y - 24), "IT FEEDS HIM. BREAK IT"]] if state == "feed" else []
	func attack_boxes() -> Array: return []
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if state != "feed": return false
		var ok := super(game, dmg, src_x)
		if ok and hp > 0: game.audio.sfx("tink"); game.fx.spark(x, y - 26, 3, Color("#e8f4ff"), 1.2, 10)
		return ok
	func die(game) -> void:
		if state == "broken": return
		state = "broken"; st = 0; invuln = true; hp = 0
		game.audio.sfx("crack"); game.audio.sfx("explode")
		game.fx.debris(x, y - 26, 12, ["#e8ecf4", "#ff3cac", "#ffd0ec", "#c8d4e8"]); game.fx.shake(3, 12)
		game.fx.spark(x, y - 44, 8, EnemiesF6.MAG, 1.6, 16)
		game.gain_xp(xp, x, y - 50)
	func anchor() -> Vector2: return Vector2(boss_ref.cx + side * 16, boss_ref.bust_top() + 34)
	func update(game) -> void:
		tick(); st += 1
		if boss_ref == null or boss_ref.dead: dead = true; return
		match state:
			"rise":
				rise = minf(1.0, rise + 1.0 / 40.0)
				if st % 4 == 0: game.fx.spark(x + C.rnd(-8, 8), y - 1, 1, "#c8d4e8", 0.8, 8)
				if rise >= 1.0: state = "feed"; st = 0; invuln = false
			"feed":
				if st % 90 == 0: game.audio.sfx("drone_charge")
			"broken":
				snap += 1.0
				if st % 10 == 0 and st < 90: game.fx.spark(x, y - 42, 2, EnemiesF6.MAG, 1.0, 10)
	## Sagging cable from the pod's cap to the Founder's chest: dark hose, rim light, and travelling magenta pulses.
	func _cable(ctx: Ctx, cam: Vector2, a: Vector2, b: Vector2, len_k: float) -> void:
		var pts := PackedVector2Array()
		var n := 22
		for i in n + 1:
			var u := float(i) / n * len_k
			var q := a.lerp(b, u); q.y += sin(u * PI) * 34.0 + (1.0 - len_k) * u * 60.0
			pts.push_back(q - cam)
		ctx.poly_stroke(pts, "#0c0e16", 4, false)
		ctx.poly_stroke(pts, "#2a3044", 2, false)
		for i in n: ctx.px(pts[i].x, pts[i].y - 1, C.rgba(Color("#6a7490"), 0.5))
		if state == "feed":
			var ph := float(st % 90) / 90.0
			for k in 3:
				var u2 := fmod(ph + k * 0.33, 1.0)
				var j := int(u2 * n)
				var g := pts[j].lerp(pts[mini(j + 1, n)], u2 * n - j)
				ctx.glow(g.x, g.y, EnemiesF6.MAG, 6, 0.55 + 0.4 * u2)
				ctx.fill_rect(roundf(g.x) - 1, roundf(g.y) - 1, 2, 2, "#ffd0ec")
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		if boss_ref == null: return
		var t_: Texture2D = tex.get("pod_broken" if state == "broken" else "pod")
		if t_ == null: return
		var w := float(t_.get_width()); var hh := float(t_.get_height())
		var sx := roundf(x - cam.x - w / 2.0); var top := y - hh * rise
		var cap := Vector2(x, top + 4)
		if state == "broken":
			_cable(ctx, cam, cap, anchor(), clampf(0.5 - snap * 0.01, 0.25, 0.5))
		else:
			_cable(ctx, cam, cap, anchor(), 1.0)
		var vis := hh * rise
		ctx.image_region(t_, Rect2(0, 0, w, vis), Rect2(sx, roundf(top - cam.y), w, vis))
		if state == "feed":
			var pa := 0.3 + 0.25 * sin(t * 0.12)
			ctx.glow(x - cam.x, y - 24 - cam.y, EnemiesF6.MAG, 16, pa)
		if flash > 0 and flash % 4 < 2: ctx.glow(x - cam.x, y - 24 - cam.y, Color.WHITE, 16, 0.7)
		game.lights.push_back({"x": x, "y": y - 24, "r": 26 if state != "broken" else 10})