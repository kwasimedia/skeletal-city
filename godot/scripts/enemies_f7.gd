class_name EnemiesF7
## Floor 7 (Systems Room and Rooftop): the Successor Guard, the Uplink Wraith, the Sentry Kite, the Arbiter (sub-boss)
## and Sereya in her combat chassis (final boss).

const TS := 16
const CRIM := Color("#ff3b4e")
const VIO := Color("#a868ff")

static func spawn(g, o: Dictionary) -> Enemies.Base:
	match String(o.type):
		"guard": return Guard.new(g, o)
		"wraith": return Wraith.new(g, o)
		"kite": return Kite.new(g, o)
		"arbiter": return Arbiter.new(g, o)
		"brute": return Brute.new(g, o)
	return null

static func front_hit(e, src_x: float) -> bool: return C.sgn(src_x - e.x) == e.facing

# ==================================================================== guard
## Sereya's private soldier. Closes in behind a riot shield that stops hits from the front, then steps in with a shock
## baton. Openings: the recovery after the bash, or hitting it from behind.
class Guard extends Enemies.Base:
	var phase := 0.0; var cool := 40
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Successor Guard", "hp": 52.0, "atk": 15.0, "def": 2.0, "xp": 30, "hw": 6.0, "h": 36.0, "drops": [["cell", 0.45], ["hp", 0.25]]})
		state = "walk"; cool = 30 + randi() % 40
	func scan_points() -> Array: return [[Vector2(x + facing * 10, y - 22), "SHIELD BLOCKS THE FRONT. HIT IT AFTER IT SWINGS"]]
	func attack_boxes() -> Array:
		if state == "bash" and st >= 20 and st < 28:
			return [C.box(x if facing > 0 else x - 30, y - 30, 30, 18)]
		return [box()] if state == "walk" and dazed == 0 else []
	func wind_up(game) -> void:
		state = "bash"; st = 0; vx = 0
		game.audio.sfx("charge")
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if state in ["walk", "block"] and dazed <= 0 and EnemiesF7.front_hit(self, src_x):
			game.audio.sfx("tink"); game.fx.spark(x + facing * 10, y - 22, 4, "#e8ecf4", 1.2, 10)
			# A close shield impact provokes a committed counter, never a faster swing.
			if not calm(game) and game.player.state != "dead" and absf(game.player.x-x) <= 34 and absf(game.player.y-y) < 24 and cool <= 20:
				wind_up(game)
			elif state == "walk" and cool > 20: cool = 20
			return false
		return super(game, dmg * (1.4 if state == "recover" else 1.0), src_x)
	func parried(game) -> void:
		if state == "bash": super(game); state = "recover"; st = 0
	func update(game) -> void:
		tick()
		if dazed > 0:
			daze_update(game); return
		var p = game.player
		var dx: float = p.x - x; var dy: float = p.y - y
		if cool > 0: cool -= 1
		var near: bool = absf(dx) < 180 and absf(dy) < 50 and p.state != "dead" and not calm(game)
		match state:
			"walk":
				if near and dx != 0: facing = C.sgn(dx)
				if ground:
					hopping = false
					var sp := 0.5 if near else 0.25
					if absf(dx) < 34 and near: sp = 0.0
					if wall_ahead(game, facing) or ledge_ahead(game, facing) or hitWall != 0:
						if not near: facing = -facing
						vx = 0
					else: vx = facing * sp
					phase += absf(vx) * 0.17
				if near and absf(dx) < 80 and absf(dy) < 24:
					# Only successful hits (including flanks), not shield taps, teach the guard.
					var response := read_pattern() if elite and ground and cool <= 0 else ""
					if response == "inside" and absf(dx) <= 32:
						wind_up(game)
					elif absf(dx) < 60 or response == "reach":
						state = "block"; st = 0; vx = 0
			"block":
				st += 1; vx = 0
				if not near or absf(dx) > 80 or absf(dy) >= 24:
					state = "walk"
				elif dx * facing < 0:
					# Crossing the planted shield leaves the back exposed.
					state = "recover"; st = 0
				elif absf(dx) > 32:
					if can_step(game, facing): vx = facing * 0.65
				elif st > 30 and cool <= 0:
					wind_up(game)
			"bash":
				st += 1
				if st < 20: vx = 0
				elif st == 20: vx = facing * 2.2 if can_step(game, facing) else 0.0; game.audio.sfx("swipe"); game.audio.sfx("drone_zap")
				else: vx *= 0.85
				if st > 30: state = "recover"; st = 0
			"recover":
				st += 1; vx = 0
				if st > 48: state = "walk"; cool = 60 + randi() % 40
		physics(game)
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		var an := "walk"; var i := CastSprite.loop_index("guard", "walk", phase); var v := "base"
		if dazed > 0: an = "stagger"; i = 0 if dazed > 30 else 1
		elif state == "block": an = "block"; i = (t / 15) % 2
		elif state == "bash":
			an = "bash"; i = CastSprite.timed_index("guard", "bash", st)
			if st < 20: v = "charge"
		elif state == "recover": an = "stagger"; i = 1
		CastSprite.draw(ctx, "guard", Enemies.flash_v(self, v), an, i, sx, sy, facing)
		var tp := CastSprite.pt("guard", an, i, "tip", Vector2(8, -26))
		ctx.glow(sx + facing * tp.x, sy + tp.y, EnemiesF7.CRIM, 8 if v == "charge" else 4, 0.7)
		game.lights.push_back({"x": x + facing * tp.x, "y": y + tp.y, "r": 12})

# =================================================================== wraith
## A hostile hologram thrown up by the control system. Drifts toward Tobin, blinks out, reappears beside him and slashes.
## It can't be hit while blinking; it flickers as it comes back, which is the warning.
class Wraith extends Enemies.Base:
	var cool := 60; var tx := 0.0; var home_y := 0.0
	var ty := 0.0
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Uplink Wraith", "hp": 26.0, "atk": 14.0, "def": 0.0, "xp": 28, "hw": 6.0, "h": 40.0, "gravity": false, "knock": false, "machine": true, "drops": [["mp", 0.4], ["cell", 0.3]]})
		state = "drift"; cool = 50 + randi() % 50; home_y = y
	func scan_points() -> Array: return [[Vector2(x, y - 30), "BACK AWAY OR PULSE THE FLICKER"]]
	func attack_boxes() -> Array:
		if state == "slash" and st >= 16 and st < 26: return [C.box(x if facing > 0 else x - 34, y - 34, 34, 26)]
		return []
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if state == "gone": return false
		var p = game.player
		if state == "appear" and p.is_pulse() and p.attack.hit.has(self) and src_x == p.x:
			disrupt(game)
		return super(game, dmg, src_x)
	func parried(game) -> void:
		if state == "slash": disrupt(game)
	func disrupt(game) -> void:
		state = "drift"; st = 0; cool = 100; dazed = 32
		game.fx.spark(x, y - 24, 8, C.cyan, 1.4, 14)
	func update(game) -> void:
		tick()
		if dazed > 0:
			dazed -= 1
			return
		var p = game.player
		var dx: float = p.x - x
		if not on_screen(game, 40): return
		st += 1
		if calm(game) or p.state == "dead":
			state = "drift"; cool = maxi(cool, 20); return
		if cool > 0: cool -= 1
		match state:
			"drift":
				if dx != 0: facing = C.sgn(dx)
				x += clampf(dx * 0.01, -0.5, 0.5)
				y += clampf(home_y + sin(t * 0.05) * 3 - y, -0.5, 0.5)
				if cool <= 0 and absf(dx) < 170 and p.state != "dead" and not calm(game):
					state = "fade"; st = 0; game.audio.sfx("drone_powerdown")
			"fade":
				if st > 18:
					state = "gone"; st = 0
					# Flank a raised guard, otherwise approach from the original side.
					# Snapshot both axes so jumping or dashing can bait the slash.
					var flank: bool = p.guard or (elite and read_pattern() != "")
					var side: int = -p.facing if flank else -facing
					tx = p.x + side * 40.0
					if tx < 24 or tx > game.room.pw - 24:
						side = -side
						tx = p.x + side * 40.0
					ty = p.y; facing = -side
			"gone":
				if st > 30:
					x = tx; y = ty; home_y = y
					state = "appear"; st = 0; game.audio.sfx("charge")
					game.fx.spark(x, y - 24, 6, EnemiesF7.VIO, 1.4, 14)
			"appear":
				if st > 14: state = "slash"; st = 0
			"slash":
				if st == 16: x += facing * 12; game.audio.sfx("swipe")
				if st > 56: state = "drift"; cool = 90 + randi() % 50
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		if state == "gone":
			return
		var sx := x - cam.x; var sy := y - cam.y
		var a := 0.8 + 0.2 * sin(t * 0.7)
		if state == "fade": a = 1.0 - st / 18.0
		elif state == "appear": a = 0.3 + 0.7 * float((st >> 1) % 2)
		if randi() % 14 == 0: sx += C.rnd(-2, 2)                       # signal glitch
		var an := "float"; var i := (t / 10) % 4; var v := "base"
		if state == "slash": an = "slash"; i = CastSprite.timed_index("wraith", "slash", st); v = "charge" if st < 16 else "base"
		elif state == "appear": an = "blink"; i = (st >> 2) % 2; v = "charge"
		CastSprite.draw(ctx, "wraith", Enemies.flash_v(self, v), an, i, sx, sy, facing, 0.0, Color(1, 1, 1, a))
		for k in 3:                                                     # scanlines across the projection
			var ly := sy - 40 + fmod(t * 0.6 + k * 14.0, 42.0)
			ctx.fill_rect(sx - 10, ly, 20, 1, C.rgba(EnemiesF7.VIO, 0.25 * a))
		game.lights.push_back({"x": x, "y": y - 24, "r": 22})

# ===================================================================== kite
## A rooftop security drone. Patrols high, fires a short burst, and now and then swoops.
class Kite extends Enemies.Base:
	var cd := 70; var home_y := 0.0; var side := 1; var dead_fall := false
	var mark := Vector2.ZERO
	var dive_start := Vector2.ZERO
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Sentry Kite", "hp": 20.0, "atk": 12.0, "def": 0.0, "xp": 22, "hw": 10.0, "h": 10.0, "machine": true, "gravity": false, "knock": false, "drops": [["cell", 0.45], ["mp", 0.2]]})
		home_y = y; state = "patrol"; cd = 60 + randi() % 50; side = 1 if randf() < 0.5 else -1
	func scan_points() -> Array: return [[Vector2(x, y), "TWO-SHOT BURST. CLOSE IN WHILE IT VENTS"]]
	func box() -> Dictionary: return C.box(x - 10, y - 6, 20, 12)
	func attack_boxes() -> Array: return [box()] if state == "dive" else []
	func parried(game) -> void:
		if state != "dive": return
		state = "patrol"; st = 0; cd = 100; dazed = 40
		game.fx.spark(x, y, 8, C.cyan, 1.4, 14)
	func update(game) -> void:
		tick()
		if dazed > 0:
			dazed -= 1
			return
		var p = game.player
		var dx: float = p.x - x
		if not on_screen(game, 40): return
		st += 1
		if calm(game) or p.state == "dead":
			state = "patrol"; cd = maxi(cd, 20); return
		if dx != 0 and (state == "patrol" or (state == "aim" and st <= 23)): facing = C.sgn(dx)
		match state:
			"patrol":
				x += clampf((p.x - side * 70 - x) * 0.02, -1.0, 1.0)
				y += clampf((home_y + sin(t * 0.05) * 4 - y) * 0.1, -1, 1)
				cd -= 1
				if cd <= 0 and not calm(game) and absf(dx) < 200 and p.state != "dead":
					# Close targets and visible pulse casts draw a physical pass instead of bolts.
					var swoop: bool = p.y - y > 24 and (absf(dx) < 56 or (absf(dx) < 100 and p.is_pulse()))
					if elite and p.y - y > 24 and absf(dx) < 100:
						match read_pattern():
							"reach":
								var exit_x: float = 2 * p.x - x
								swoop = exit_x > 20 and exit_x < game.room.pw - 20
							"inside": swoop = false
					state = "bank" if swoop else "aim"; st = 0; game.audio.sfx("charge")
					mark = Vector2(p.x, p.y - 16)
					dive_start = Vector2(x, y)
			"aim":
				if st <= 23: mark = Vector2(p.x, p.y - 16)
				if st == 34 or st == 42:
					var a := atan2(mark.y - y - 2, mark.x - x - facing * 8)
					Proj.fire(game, {"type": "bolt", "owner": "enemy", "x": x + facing * 8, "y": y + 2, "vx": cos(a) * 3.4, "vy": sin(a) * 3.4, "dmg": atk, "w": 5.0, "h": 4.0, "col": "#ff3b4e", "life": 120})
				if st > 56: state = "recover"; st = 0; cd = 80 + randi() % 50; side = -side
			"bank":
				if st >= 24: state = "dive"; st = 0
			"dive":
				var u := st / 48.0
				x = lerpf(dive_start.x, mark.x, 2.0 * u)
				y = lerpf(dive_start.y, mark.y, sin(PI * u))
				if st >= 48: state = "recover"; st = 0; cd = 90; side = -facing
			"recover":
				# Vent at the height of the committed mark, not the player's new position.
				y = move_toward(y, mark.y - 5, 2.5)
				if st >= 52: state = "patrol"
		x = clampf(x, 24, game.room.pw - 24)
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		var an := "hover"; var i := (t >> 2) % 4; var v := "base"
		if state == "aim": an = "aim"; i = (t >> 3) % 2; v = "charge" if st > 26 else "base"
		elif state in ["bank", "dive"]:
			an = "dive"; i = (t >> 3) % 2
			if state == "bank": v = "charge"
		CastSprite.draw(ctx, "kite", Enemies.flash_v(self, v), an, i, sx, sy, facing)
		if dazed > 0:
			ctx.glow(sx, sy, C.cyan, 12, 0.65)
		var ep := CastSprite.pt("kite", an, i, "eye", Vector2(7, 0))
		ctx.glow(sx + facing * ep.x, sy + ep.y, EnemiesF7.CRIM, 6, 0.6)
		game.lights.push_back({"x": x, "y": y, "r": 18})

# ================================================================== arbiter
## Floor 7 sub-boss at the Systems Room door. A tall security mech with an energy halberd and a hex light shield.
## Guard: the shield is up and stops hits from the front. Thrust: a long level lunge (the opening is after it). Sweep:
## a low arc along the floor (jump it). Hex: below half health it throws its shield as a spinning disc and comes on faster.
class Arbiter extends Enemies.Base:
	var hex_angle := 0.0
	var next := 60.0; var angry := false; var phase := 0.0
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "The Arbiter", "hp": 770.0, "atk": 25.0, "def": 3.0, "xp": 420, "hw": 12.0, "h": 68.0, "boss": true, "knock": false, "machine": true, "drops": []})
		state = "dormant"; facing = -1
	func wake(_game) -> void:
		if state == "dormant": state = "intro"; st = 0
	func go(s: String) -> void: state = s; st = 0; vx = 0
	func done() -> void:
		state = "walk"; st = 0
		next = (30 + C.rnd(25)) if angry else (55 + C.rnd(35))
	func attack_boxes() -> Array:
		if state in ["recover", "defeat", "intro", "dormant"]: return []
		var b := [box()]
		if state == "thrust" and st >= 24 and st < 36: b.push_back(C.box(x if facing > 0 else x - 80, y - 46, 80, 14))
		if state == "sweep" and st >= 30 and st < 40: b.push_back(C.box(x - 70, y - 16, 140, 16))
		return b
	func break_stance(game, move: String) -> bool:
		if state != "guard" or move not in ["heavy_hammer","heavy_slam"]: return false
		go("recover")
		game.fx.spark(x+facing*20,y-40,12,EnemiesF7.VIO)
		return true
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if state in ["dormant", "intro", "defeat"]: return false
		if state == "guard" and EnemiesF7.front_hit(self, src_x):
			game.audio.sfx("tink"); game.fx.spark(x + facing * 20, y - 40, 5, EnemiesF7.VIO, 1.4, 12)
			return false
		var m := 1.5 if state == "recover" else 1.0
		var ok := super(game, dmg * m, src_x)
		if ok and not angry and hp < max_hp * 0.5 and hp > 0:
			angry = true
			game.fx.show_banner("OVERRIDE", "THE ARBITER DROPS ITS RESTRAINTS", EnemiesF7.CRIM, 120)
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
		if state == "dormant": physics(game); return
		if state == "intro":
			invuln = true
			if st > 80:
				invuln = false; done()
			physics(game); return
		if state == "defeat":
			if st % 8 == 0: game.fx.explode(x + C.rnd(-12, 12), y - C.rnd(10, 60), EnemiesF7.CRIM if randf() < 0.6 else EnemiesF7.VIO, 0.7)
			if st % 12 == 0: game.audio.sfx("explode")
			if st > 100:
				game.fx.explode(x, y - 34, EnemiesF7.VIO, 3.0); game.fx.shake(6, 30)
				super.die(game)
			physics(game); return
		var sp := 0.9 if angry else 0.6
		var before_x := x
		match state:
			"walk":
				if dx != 0: facing = C.sgn(dx)
				vx = facing * sp if absf(dx) > 60 else 0.0
				next -= 1
				if next <= 0 and p.state != "dead":
					var r := randf()
					var read := read_pattern()
					if read == "reach": go("guard")
					elif read == "inside" and absf(dx) < 70: go("sweep")
					elif angry and r < 0.25 and absf(dx) > 45: go("hex")
					elif absf(dx) > 70 or r < 0.55: go("thrust")
					elif r < 0.8: go("sweep")
					else: go("guard")
			"guard":
				vx = 0 # Plant both boots while braced behind the shield.
				if dx * facing < 0: go("recover")
				elif st > 52: go("thrust")
			"thrust":
				if st == 1: game.audio.sfx("charge")
				if st == 24: vx = facing * 3.4; game.audio.sfx("swipe")
				if st > 24: vx *= 0.88
				if st > 36: go("recover")
			"sweep":
				if st == 1: game.audio.sfx("charge")
				if st == 30: game.audio.sfx("swipe"); game.fx.shake(2, 8)
				if st >= 30 and st < 40 and st % 2 == 0: game.fx.spark(x + facing * C.rnd(-60, 60), y - 4, 2, EnemiesF7.CRIM, 1.2, 8)
				if st > 50: go("recover")
			"hex":
				if st == 1:
					hex_angle = atan2(p.y - 18 - (y - 40), dx - facing * 18)
					game.audio.sfx("drone_charge")
				if st == 24:
					for k in 2:
						var a := hex_angle + (k - 0.5) * 0.3
						Proj.fire(game, {"type": "bolt", "owner": "enemy", "x": x + facing * 18, "y": y - 40, "vx": cos(a) * 2.8, "vy": sin(a) * 2.8, "dmg": atk * 0.8, "w": 10.0, "h": 10.0, "col": "#a868ff", "life": 150})
				if st > 40: go("recover")
			"recover":
				vx = 0
				if st > (46 if angry else 56): done()
		physics(game)
		if state=="walk": phase += absf(x-before_x)*TAU/(76.0*.95*2/3)
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		var an := "walk"; var i := CastSprite.loop_index("arbiter", "walk", phase); var v := "hurt" if angry else "base"
		match state:
			"walk":
				if absf(vx)<0.05: an = "idle"; i = 0
			"dormant": an = "dormant"; i = 0
			"intro": an = "intro"; i = mini(2, st / 27)
			"guard": an = "guard"; i = (t / 15) % 2
			"thrust":
				an = "thrust"; i = CastSprite.timed_index("arbiter", "thrust", st)
				if st < 24: v = "charge"
			"sweep":
				an = "sweep"; i = CastSprite.timed_index("arbiter", "sweep", st)
				if st < 30: v = "charge"
			"hex": an = "guard"; i = 0; v = "charge" if st < 24 else v
			"recover":
				an = "stagger" if st<12 else "idle"
				i = 1 if st<12 else 0
			"defeat": an = "defeat"; i = 0
		# The low sweep hits behind as well. Show the far half of the
		# discharge behind the boots, then the near edge over them.
		if state=="sweep" and st>=30 and st<40:
			sweep_arc(ctx,sx,sy,-1)
		CastSprite.draw(ctx, "arbiter", Enemies.flash_v(self, v), an, i, sx, sy, facing)
		if state=="sweep" and st>=30 and st<40:
			sweep_arc(ctx,sx,sy,1)
		var ap := CastSprite.pt("arbiter", an, i, "axe", Vector2(10, -70))
		if an != "guard" and not (an=="intro" and i==1):
			ctx.glow(sx + facing * ap.x, sy + ap.y, EnemiesF7.CRIM, 12 if v == "charge" else 6, 0.6)
		if an == "guard":
			var shp := CastSprite.pt("arbiter", an, i, "shield", Vector2(14, -40))
			ctx.glow(sx + facing * shp.x, sy + shp.y, EnemiesF7.VIO, 22, 0.35 + 0.15 * sin(t * 0.3))
		game.lights.push_back({"x": x, "y": y - 40, "r": 34})

	func sweep_arc(ctx: Ctx, sx: float, sy: float, side: int) -> void:
		var age := (st-30)/10.0
		var arc := PackedVector2Array()
		for j in 33:
			var u := PI*j/32.0
			arc.append(Vector2(sx+facing*70*cos(u),sy-8+side*6*sin(u)))
		var strength := (1.0-age*.8)*(1.0 if side>0 else .55)
		ctx.poly_stroke(arc,C.rgba(EnemiesF7.CRIM,.16*strength),4,false)
		ctx.poly_stroke(arc,C.rgba(EnemiesF7.CRIM,.64*strength),1.5,false)
		var first := int(age*24)
		ctx.poly_stroke(arc.slice(first,first+9),C.rgba("#ffddd5",strength),.65,false)

# ==================================================================== brute
## Floor 7 final boss on the helipad: Sereya in her combat chassis.
## Slam: fists overhead, then into the deck (shockwaves both ways; jump them). Dash: blades out, a low lunge across the
## roof (jump or get clear). Leap: she jumps to where Tobin stands and lands hard. Each attack leaves her open a moment.
## Phase 2 (half health): the chest plates blow off over a violet core, everything is faster, the slam rains debris
## and the core fires a spread. She can reverse a missed rush once. Both phases can jab and cross.
class Brute extends Enemies.Base:
	var desperation_used := false
	var desperation := false
	var core_angle := 0.0
	var debris_x := 0.0
	var next := 60.0; var phase := 1; var walkp := 0.0; var tx := 0.0
	func _init(game, o: Dictionary) -> void:
		super(game, o, {"name": "Sereya Ostrander", "hp": 1220.0, "atk": 27.0, "def": 3.0, "xp": 0, "hw": 9.0, "h": 42.0, "boss": true, "knock": false, "drops": []})
		state = "dormant"; facing = -1
	func wake(_game) -> void:
		if state == "dormant": state = "intro"; st = 0
	func go(s: String) -> void: state = s; st = 0; vx = 0
	func sfx_(n: String) -> String: return n + ("2" if phase == 2 else "")
	func fast() -> bool: return phase == 2
	func done() -> void:
		state = "walk"; st = 0
		next = (20 + C.rnd(15)) if fast() else (34 + C.rnd(22))
	func combo_frame() -> int:
		return CastSprite.timed_index("brute", sfx_("combo"), st)
	func begin_leap(p) -> void:
		go("leap")
		tx = clampf(p.x, x - 270, x + 270)
		if tx != x: facing = C.sgn(tx - x)
	func attack_boxes() -> Array:
		if state in ["recover", "roar", "intro", "dormant", "defeat"]: return []
		var b := [box()]
		if state == "slam" and st >= 34 and st < 42: b.push_back(C.box(x if facing > 0 else x - 20, y - 15, 20, 15))
		if state in ["dash", "return_dash"] and st >= 22 and st < 60:
			b[0] = C.box(x - hw, y - 30, hw * 2, 30)
			var tip := CastSprite.pt("brute",sfx_("dash"),1,"bladeF").x
			b.push_back(C.box(x if facing > 0 else x-tip,y-29,tip,20))
		if state == "combo":
			var i := combo_frame()
			if i == 1 or i == 3:
				var reach := CastSprite.pt("brute", sfx_("combo"), i, "bladeF" if i == 1 else "bladeB", Vector2(28, -27)).x
				b.push_back(C.box(x if facing > 0 else x - reach, y - 33, reach, 10))
		if state == "leap" and st >= 46 and st < 54: b.push_back(C.box(x - 17, y - 12, 34, 12))
		return b
	func take_hit(game, dmg: float, src_x: float) -> bool:
		if state in ["dormant", "intro", "defeat", "roar"]: return false
		var m := 1.5 if state == "recover" else 1.0
		var ok := super(game, dmg * m, src_x)
		if ok and phase == 1 and hp < max_hp * 0.5 and hp > 0:
			phase = 2; go("roar")
			game.fx.show_banner("SEREYA", "THE CHASSIS TEARS OPEN", EnemiesF7.VIO, 140)
			game.audio.sfx("roar"); game.audio.sfx("explode_big"); game.fx.shake(6, 40); game.fx.flash = 14; game.fx.flash_col = EnemiesF7.VIO
			game.fx.debris(x, y - 30, 16, ["#e0dbd0", "#a868ff", "#ff3b4e"])
		return ok
	func die(game) -> void:
		if state == "defeat": return
		hp = 0; go("defeat"); invuln = true
		game.audio.sfx("collapse"); game.fx.shake(6, 40)
	func on_die(game) -> void: game.on_boss_defeated(self)
	func shock(game) -> void:
		var fl: float = y
		for d in [-1, 1]:
			Proj.fire(game, {"type": "shock", "owner": "enemy", "x": x + d * 26, "y": fl - 5, "vx": d * (3.0 if fast() else 2.4), "w": 8.0, "h": 10.0, "dmg": atk * 0.6, "col": "#ff3b4e", "life": 80})
	func update(game) -> void:
		tick(); st += 1
		var p = game.player
		var dx: float = p.x - x
		if state == "dormant": physics(game); return
		if state == "intro":
			invuln = true
			if dx != 0: facing = C.sgn(dx)
			if st > 110:
				invuln = false; done()
			physics(game); return
		if state == "defeat":
			vx = 0
			if st % 9 == 0 and st < 120: game.fx.spark(x + C.rnd(-8, 8), y - C.rnd(5, 23), 4, EnemiesF7.VIO, 1.4, 14)
			if st % 15 == 0 and st < 120: game.audio.sfx("explode")
			if st == 140: super.die(game)
			physics(game); return
		var before_x := x
		match state:
			"walk":
				if dx != 0: facing = C.sgn(dx)
				vx = facing * (1.45 if fast() else 1.0) if absf(dx) > 25 else 0.0
				next -= 1
				# Queue once at neutral; never cancel a tell or a recovery on a threshold hit.
				if fast() and not desperation_used and hp <= max_hp * 0.25 and p.state != "dead" and ground:
					desperation_used = true; desperation = true
					go("dash")
					game.audio.sfx("roar")
				elif next <= 0 and p.state != "dead":
					var r := randf()
					var read := read_pattern()
					if read == "reach": go("core" if fast() else "dash")
					elif read == "inside" and absf(dx) < 35: go("slam")
					elif read == "inside": begin_leap(p)
					elif absf(dx) < 42 and r < 0.5: go("combo")
					elif absf(dx) < 35 and r < 0.85: go("slam")
					elif r < 0.7: go("dash")
					else: begin_leap(p)
					if fast() and randf() < 0.3 and state == "dash": go("core")
			"combo":
				if st == 1:
					game.audio.sfx("charge")
				if st == 28:
					vx = 0
					if fast() and dx != 0: facing = C.sgn(dx)
					game.audio.sfx("charge")
				if st == 20 or st == 43:
					vx = facing * (3.6 if fast() else 2.6)
					game.audio.sfx("swipe")
					game.fx.spark(x + facing * 23, y - 27, 4, EnemiesF7.CRIM, 1.2, 8)
				if st >= 56: go("recover")
			"slam":
				if st == 1:
					debris_x = p.x
					game.audio.sfx("charge")
				if st == 34:
					game.fx.shake(6, 16); game.audio.sfx("clang"); game.audio.sfx("explode_big")
					game.fx.debris(x + facing * 15, y, 12, ["#e0dbd0", "#ff3b4e", "#404858"])
					shock(game)
					if fast():
						for d in [-1, 1]:
							Proj.fire(game, {"type": "bolt", "owner": "enemy", "x": debris_x + d * 68, "y": game.cam.y + 4.0, "vx": 0.0, "vy": 2.6, "dmg": atk * 0.6, "w": 7.0, "h": 7.0, "col": "#c8ccd8", "life": 120})
				if st > 50: go("recover")
			"dash", "return_dash":
				if st == 1:
					game.audio.sfx("charge")
				if st == 22: game.audio.sfx("dash"); game.audio.sfx("swipe")
				if st >= 22:
					# Ground friction otherwise kills a one-frame impulse after only ~25 pixels.
					vx = facing * (5.0 if fast() else 4.2)
					if st % 3 == 0: game.fx.spark(x - facing * 10, y - 4, 2, EnemiesF7.CRIM, 1.2, 8)
					if hitWall != 0 or st >= 60:
						if hitWall != 0: game.fx.shake(4, 10); game.audio.sfx("clang")
						if desperation and p.state != "dead":
							begin_leap(p)
						elif fast() and state == "dash" and dx * facing < -32 and p.state != "dead":
							facing *= -1
							go("return_dash")
						else: go("recover")
			"leap":
				if st == 1: game.audio.sfx("charge")
				if st == 16:
					vy = -6.2; vx = (tx - x) / 62.0; game.audio.sfx("dash")
				# Enemy gravity takes ~62 ticks to land. Never spawn a shockwave in midair.
				if st > 24 and st <= 46:
					if ground: st = 46
					elif st == 46: st = 45
				if st == 46:
					vx = 0; game.fx.shake(7, 18); game.audio.sfx("explode_big")
					game.fx.debris(x, y, 14, ["#e0dbd0", "#ff3b4e", "#404858"]); shock(game)
				if st > 62: go("recover")
			"core":
				var socket := CastSprite.pt("brute",sfx_("roar"),(t / 6) % 2,"core")
				var cp := Vector2(x + facing * socket.x, y + socket.y)
				if st == 1:
					game.audio.sfx("charge"); game.audio.sfx("drone_charge")
					core_angle = atan2(p.y - 18 - cp.y, p.x - cp.x)
				if st == 30 or st == 46:
					for k in 5:
						var a := core_angle + (k - 2) * 0.22
						Proj.fire(game, {"type": "bolt", "owner": "enemy", "x": cp.x, "y": cp.y, "vx": cos(a) * 2.6, "vy": sin(a) * 2.6, "dmg": atk * 0.7, "w": 6.0, "h": 6.0, "col": "#a868ff", "life": 160})
				if st > 58: go("recover")
			"roar":
				vx = 0
				if st > 70: done()
			"recover":
				vx = 0
				if st > (82 if desperation else (44 if fast() else 52)):
					desperation = false
					done()
		physics(game)
		if state=="walk": walkp += absf(x-before_x)*TAU/27.0
	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		var suf := "2" if phase == 2 else ""
		var an := "walk"; var i := CastSprite.loop_index("brute", "walk", walkp); var v := "base"
		match state:
			"dormant", "intro": an = "idle"; i = (t / 12) % 4
			"walk":
				if absf(vx) < 0.05: an = "idle"; i = (t / 12) % 4
			"slam":
				an = "slam"; i = CastSprite.timed_index("brute", "slam", st)
				if st < 34: v = "charge"
			"combo":
				an = "combo"; i = combo_frame()
				if i == 0 or i == 2: v = "charge"
			"dash", "return_dash":
				an = "dash"; i = 0 if st < 22 else 1
				if st < 22: v = "charge"
			"leap":
				an = "leap"; i = 0 if st < 16 else (1 if st < 46 else 2)
			"core": an = "roar"; i = (t / 6) % 2; v = "charge" if st < 30 else "base"
			"roar": an = "roar"; i = (t / 6) % 2; v = "charge"
			"recover":
				an = "stagger" if st<16 else "idle"
				i = 1 if st<16 else 0
			"defeat": an = "kneel"; i = 0
		CastSprite.draw(ctx, "brute", Enemies.flash_v(self, v), an + suf, i, sx, sy, facing)
		if phase == 2:
			var cp := CastSprite.pt("brute", an + suf, i, "core", Vector2(6, -62))
			ctx.glow(sx + facing * cp.x, sy + cp.y, EnemiesF7.VIO, 7 if v == "charge" else 5, 0.55 + 0.25 * sin(t * 0.2))
			if t % 10 == 0 and state != "defeat": game.fx.spark(x + C.rnd(-7, 7), y - C.rnd(15, 35), 2, "#ffd890", 1.2, 10)
		game.lights.push_back({"x": x, "y": y - 25, "r": 24})
