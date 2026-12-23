class_name RelayService
extends RefCounted
## Both switchgear faults lose power permanently when the dispatch unit goes down.
const DOWN := "dispatch_unit_down"

class ArcFault extends Ents.Base:
	var center: Vector2
	var phase := 0
	var layer: SubViewport
	var effect: ShaderMaterial

	func _init(spec: Dictionary, game) -> void:
		super(spec, game)
		center = Vector2(spec.x, spec.y) * 16
		t = int(spec.offset)
		dead = game.flags.get(spec.get("shutdown",""), false)
		if dead or DisplayServer.get_name() == "headless": return
		# Render to a texture so the cloud stays behind actors, camera shake and menus.
		layer = SubViewport.new()
		layer.size = Vector2i(288, 240)
		layer.transparent_bg = true
		layer.disable_3d = true
		layer.render_target_update_mode = SubViewport.UPDATE_ONCE
		effect = ShaderMaterial.new()
		effect.shader = preload("res://assets/shaders/vent.gdshader")
		effect.set_shader_parameter("seed", center.x)
		var quad := ColorRect.new()
		quad.size = Vector2(layer.size)
		quad.material = effect
		layer.add_child(quad)
		game.add_child(layer)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and is_instance_valid(layer):
			layer.queue_free()

	func update(game) -> void:
		if o.has("shutdown") and game.flags.get(o.shutdown,false):
			dead = true
			return
		if dead or game.grace > 0 or game.player.state == "dead": return
		t += 1
		phase = t % 180
		if phase == 90: game.audio.sfx("drone_charge")
		if phase == 140: game.audio.sfx("drone_zap")
		if layer != null:
			effect.set_shader_parameter("tick", float(t))
			effect.set_shader_parameter("cycle", float(phase))
			layer.render_target_update_mode = SubViewport.UPDATE_ONCE
		if phase >= 140 and C.overlap(C.box(center.x - 14, center.y - 30, 28, 30), game.player.box()):
			game.player.hurt(9.0, center.x)

	func draw(ctx: Ctx, cam: Vector2, _game) -> void:
		if dead or layer == null: return
		var origin := center - cam - Vector2(48, 65)
		ctx.image_region(layer.get_texture(), Rect2(0, 0, 288, 240), Rect2(origin, Vector2(96, 80)))


class DispatchUnit extends Enemies.Base:
	## A loaded cargo carrier. Lock its drop point early so the player can bait the impact.
	var target := 0.0
	var cycle := 0
	var wave_drop := false

	func _init(game, data: Dictionary) -> void:
		super(game, data, {"name": "Dispatch Unit 09", "hp": 165.0, "atk": 9.0, "xp": 55,
			"hw": 17.0, "h": 49.0, "boss": true, "gravity": false, "knock": false,
			"machine": true, "drops": [["cell5", 1.0]]})
		state = "parked"
		invuln = true

	func attack_boxes() -> Array:
		if state in ["parked", "recover","stalled"]: return []
		return [box()]

	func change(next_state: String) -> void:
		state = next_state
		st = 0

	func break_stance(game, move: String) -> bool:
		if state!="windup" or move not in ["pulse","pulse_up"]: return false
		game.fx.spark(x,y-24,12,C.cyan)
		change("stalled")
		return true

	func update(game) -> void:
		tick()
		st += 1
		var p = game.player
		if p.state == "dead": return
		match state:
			"parked":
				if p.x < 68: return
				game.boss = self
				game.grace = 0
				invuln = false
				game.audio.sfx("drone_lock")
				change("track")
			"track":
				y = move_toward(y, 114.0, 2.0)
				x = move_toward(x, clampf(p.x, 50, 330), 2.1)
				if st >= (74 if hp > max_hp * 0.5 else 56):
					target = clampf(p.x, 50, 330)
					# Commit before aim so a hit cannot change this drop.
					wave_drop = cycle % 2 == 1 or hp <= max_hp * 0.5
					game.audio.sfx("charge")
					change("aim")
			"aim":
				x = move_toward(x, target, 8.0)
				if st >= 40:
					change("drop")
					game.audio.sfx("dash")
			"drop":
				y = minf(176, y + 8.0)
				if y >= 176:
					game.fx.shake(3, 10)
					game.fx.spark(x, y - 2, 12, C.sodium, 2.2, 18)
					game.audio.sfx("clang")
					cycle += 1
					if wave_drop:
						for dir in [-1, 1]:
							Proj.fire(game, {"type": "shock", "owner": "enemy",
								"x": x + dir * 14, "y": y - 5, "vx": dir * 2.0,
								"w": 8.0, "h": 10.0, "dmg": 6.0, "col": "#ffb050", "life": 150})
					change("recover")
			"stalled":
				if st >= 42: change("track")
			"recover":
				if st >= 62:
					if cycle % 2 == 1 or read_pattern()!="":
						target = 326.0 if x < 192 else 58.0
						game.audio.sfx("drone_lock")
						change("windup")
					else: change("track")
			"windup":
				y = move_toward(y, 160.0, 1.0)
				if st >= 48:
					game.audio.sfx("drone_saw")
					change("sweep")
			"sweep":
				x = move_toward(x, target, 3.5)
				if t % 4 == 0: game.fx.spark(x, y, 2, C.sodium, 1.0, 8)
				if x == target: change("track")

	func on_die(game) -> void:
		game.flags[RelayService.DOWN] = true
		game.boss = null
		for q in game.projs:
			if q.owner == "enemy": q.dead = true
		game.fx.toast("POWER ISOLATED. DISPATCH LOG ONLINE.", C.cyan)

	func draw(ctx: Ctx, cam: Vector2, game) -> void:
		var sx := roundf(x - cam.x)
		var sy := roundf(y - cam.y)
		var tex := Art.tex("obj_dispatch_flash" if flash > 0 and flash % 4 < 2 else "obj_dispatch_unit")
		var col: Color = C.sodium if state in ["drop", "sweep"] else C.cyan
		if state not in ["recover","stalled"]:
			for dx in [-16, 16]:
				DroneFX.thrust(ctx, game, sx + dx, sy - 28, col, t, 1.2)
		ctx.image_region(tex, Rect2(0, 0, 132, 150), Rect2(sx - 22, sy - 50, 44, 50))
		ctx.glow(sx, sy - 32, col, 11, 0.7)
