class_name Phys
## Tile collision with slopes, one-way platforms and solid entity boxes (port of physics.js).
## Bodies use feet-centre coordinates: x = centre, y = feet, with half-width hw and height h.

const TS := 16

static func slope_surface(ch: String, tx: int, ty: int, x: float) -> float:
	var lx := clampf(x - tx * TS, 0, TS)
	if ch == "/":
		return ty * TS + (TS - lx)
	if ch == "\\":
		return ty * TS + lx
	return INF

static func standable(room: Room, x: float, y: float) -> bool:
	var c := room.ch(int(floor(x / TS)), int(floor(y / TS)))
	return Room.is_solid_ch(c) or c == "=" or c == "/" or c == "\\"

static func solid_at(room: Room, x: float, y: float) -> bool:
	return room.solid(int(floor(x / TS)), int(floor(y / TS)))

static func move_body(g, b, no_entities: bool = false) -> void:
	var room: Room = g.room
	var solids: Array = [] if no_entities else g.solids
	var was_ground: bool = b.ground
	var step := 7.0 if was_ground else 1.0
	b.hitWall = 0
	# ---- horizontal
	if b.vx != 0:
		b.x += b.vx
		var top: float = b.y - b.h + 1
		var bot: float = b.y - step
		var edge: float = b.x + b.hw if b.vx > 0 else b.x - b.hw
		var tx := int(floor(edge / TS))
		for ty in range(int(floor(top / TS)), int(floor(bot / TS)) + 1):
			if room.solid(tx, ty):
				b.x = tx * TS - b.hw - 0.01 if b.vx > 0 else (tx + 1) * TS + b.hw + 0.01
				b.hitWall = 1 if b.vx > 0 else -1
				b.vx = 0
				break
		for s in solids:
			if s.kind != "solid":
				continue
			if b.y - step > s.y and b.y - b.h < s.y + s.h and b.x + b.hw > s.x and b.x - b.hw < s.x + s.w:
				var dirv: float = b.vx
				if b.x < s.x + s.w / 2.0:
					b.x = s.x - b.hw - 0.01
				else:
					b.x = s.x + s.w + b.hw + 0.01
				b.hitWall = 1 if dirv > 0 else -1
				b.vx = 0
				if s.has("onPush") and s.onPush is Callable:
					s.onPush.call(b)
	# ---- vertical
	var prev_y: float = b.y
	b.y += b.vy
	b.ground = false
	b.plat = null
	if b.vy >= 0:
		var best := INF
		var plat = null
		for sx in [b.x - b.hw + 1, b.x + b.hw - 1]:
			var tx := int(floor(sx / TS))
			var ty0 := int(floor((prev_y - 8) / TS))
			var ty1 := int(floor(b.y / TS))
			for ty in range(ty0, ty1 + 1):
				var c := room.ch(tx, ty)
				var top := float(ty * TS)
				if Room.is_solid_ch(c):
					if room.solid(tx, ty - 1):
						continue
					if b.y >= top and prev_y <= top + 8:
						best = minf(best, top)
				elif c == "=" and not b.drop:
					if b.y >= top and prev_y <= top + 0.5:
						best = minf(best, top)
		# slopes sampled at the centre
		var tx := int(floor(b.x / TS))
		var snap := 7.0 if was_ground else 0.0
		for ty in range(int(floor((prev_y - 10) / TS)), int(floor((b.y + snap) / TS)) + 1):
			var c := room.ch(tx, ty)
			if c != "/" and c != "\\":
				continue
			var s := slope_surface(c, tx, ty, b.x)
			if b.y >= s - snap and prev_y <= s + 10:
				best = minf(best, s)
		# walking off a slope onto flat floor: stick to the ground
		if was_ground and best == INF and b.vy >= 0:
			var tx2 := int(floor(b.x / TS))
			var ty2 := int(floor((b.y + 6) / TS))
			var c2 := room.ch(tx2, ty2)
			if Room.is_solid_ch(c2) and not room.solid(tx2, ty2 - 1) and ty2 * TS - b.y <= 6 and ty2 * TS >= b.y:
				best = ty2 * TS
		for s in solids:
			if b.x + b.hw <= s.x or b.x - b.hw >= s.x + s.w:
				continue
			if s.kind == "top" and b.drop:
				continue
			var tol: float = 8.0 if s.kind == "solid" else 0.5 + absf(s.get("dy", 0.0))
			if b.y >= s.y and prev_y <= s.y + tol and s.y < best:
				best = s.y
				plat = s
		if best != INF:
			b.y = best
			b.vy = 0
			b.ground = true
			b.plat = plat
	else:
		var head: float = b.y - b.h
		for sx in [b.x - b.hw + 1, b.x + b.hw - 1]:
			var tx := int(floor(sx / TS))
			var ty := int(floor(head / TS))
			if room.solid(tx, ty):
				b.y = (ty + 1) * TS + b.h
				b.vy = 0
				b.hitCeil = true
				break
		for s in solids:
			if s.kind != "solid":
				continue
			if b.x + b.hw > s.x and b.x - b.hw < s.x + s.w and b.y - b.h < s.y + s.h and prev_y - b.h >= s.y + s.h - 1:
				b.y = s.y + s.h + b.h
				b.vy = 0
