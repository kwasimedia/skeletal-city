class_name DroneFX
## Shared effects for every flying drone (enemy drones and Tobin's own). Each drone's draw() calls the
## pieces it wants; particles are only spawned while the game is actually running a play tick.
##  shadow     - soft floor shadow that shrinks with height, rotor wash that kicks dust when low
##  thrust     - flickering jet under the body with heat-shimmer pixels
##  scan       - sweeping sensor fan while the drone is searching
##  trail      - afterimages + ion streak while it moves fast
##  holo       - orbiting data motes and a hex ring (idle "alive" read)
##  meltdown   - stunned: crawling arcs, smoke plume, sputtering eye

static func live(g) -> bool:
	return g.state == "play" and g.hitstop == 0 and g.transition == null

static func floor_y(g, x: float, y: float, max_tiles: int = 12) -> float:
	var tx := int(floor(x / 16.0))
	var ty0 := int(floor(y / 16.0)) + 1
	for k in max_tiles:
		var ty := ty0 + k
		if g.room.solid(tx, ty) or g.room.ch(tx, ty) == "=": return ty * 16.0
	return -1.0

static func shadow(ctx: Ctx, g, x: float, y: float, cam: Vector2, col: Color, t: int, wash: bool = true) -> void:
	var fy := floor_y(g, x, y)
	if fy < 0: return
	var h := fy - y
	if h > 150: return
	var k := clampf(1.0 - h / 150.0, 0.0, 1.0)
	var sx := x - cam.x; var sy := fy - cam.y
	var rx := 4.0 + 8.0 * k
	ctx.poly_fill(Ents.ellipse_pts(sx, sy - 1, rx, 1.5 + k, 0.0), Color(0, 0, 0, 0.35 * k))
	ctx.poly_stroke(Ents.ellipse_pts(sx, sy - 1, rx + 2, 2, 0.0), C.rgba(col, 0.18 * k), 1)
	if wash and h < 70:
		# rotor wash: a pressure ring on the floor and dust thrown outward
		var w := fmod(t * 0.9, 14.0)
		ctx.poly_stroke(Ents.ellipse_pts(sx, sy - 1, rx + w, 1.5 + w * 0.15, 0.0), C.rgba(Color("#c4d2ea"), 0.25 * (1.0 - w / 14.0) * k), 1)
		if live(g) and t % 5 == 0:
			for d in [-1, 1]:
				g.fx.smoke(x + d * (rx + 2), fy - 2, 1, "#4a4458")

static func thrust(ctx: Ctx, g, sx: float, sy: float, col: Color, t: int, power: float = 1.0) -> void:
	var fl := 0.7 + 0.3 * sin(t * 1.7) + C.rnd(-0.1, 0.1)
	var jl := (5.0 + 4.0 * power) * fl
	ctx.poly_fill(PackedVector2Array([Vector2(sx - 2.5, sy), Vector2(sx + 2.5, sy), Vector2(sx, sy + jl)]), C.rgba(col, 0.55))
	ctx.poly_fill(PackedVector2Array([Vector2(sx - 1, sy), Vector2(sx + 1, sy), Vector2(sx, sy + jl * 0.6)]), C.rgba(Color.WHITE, 0.85))
	ctx.glow(sx, sy + 2, col, 8 + 4 * power, 0.5 * fl)
	# heat shimmer pixels drifting down out of the jet
	for i in 3:
		var u := fmod(t * 0.13 + i * 0.33, 1.0)
		ctx.fill_rect(roundf(sx + sin(t * 0.4 + i * 2.1) * 2), roundf(sy + jl + u * 8), 1, 1, C.rgba(col, 0.6 * (1.0 - u)))

static func scan(ctx: Ctx, ex: float, ey: float, facing: int, col: Color, t: int, reach: float = 70.0) -> void:
	var a0 := 0.35 + sin(t * 0.03) * 0.45          # sweeps between ahead-level and steeply down
	var half := 0.16
	var dir := float(facing)
	var p1 := Vector2(ex + dir * cos(a0 - half) * reach, ey + sin(a0 - half) * reach)
	var p2 := Vector2(ex + dir * cos(a0 + half) * reach, ey + sin(a0 + half) * reach)
	ctx.poly_fill(PackedVector2Array([Vector2(ex, ey), p1, p2]), C.rgba(col, 0.07))
	var pm := Vector2(ex + dir * cos(a0) * reach, ey + sin(a0) * reach)
	ctx.line(ex, ey, pm.x, pm.y, C.rgba(col, 0.28), 1)
	# the sweep line's "hit" dot crawling along the far edge
	ctx.fill_rect(roundf(pm.x), roundf(pm.y), 1, 1, C.rgba(Color.WHITE, 0.8))
	# horizontal scan ticks inside the fan
	for i in 3:
		var u := fmod(t * 0.05 + i / 3.0, 1.0)
		var q1 := Vector2(ex, ey).lerp(p1, u); var q2 := Vector2(ex, ey).lerp(p2, u)
		ctx.line(q1.x, q1.y, q2.x, q2.y, C.rgba(col, 0.25 * (1.0 - u)), 1)

## Afterimage trail. Positions are kept on the drone itself (meta "fx_trail").
static func trail(ctx: Ctx, g, e, cam: Vector2, col: Color, fast: bool, draw_ghost: Callable = Callable()) -> void:
	var tr: Array = e.get_meta("fx_trail", [])
	var here := Vector2(e.x, e.y)
	var moved: bool = tr.is_empty() or (tr[0] as Vector2).distance_to(here) > 0.5
	if fast and moved:
		tr.push_front(here)
		if tr.size() > 16: tr.resize(16)
	elif not fast and moved:
		for i in 2:
			if not tr.is_empty(): tr.pop_back()
	e.set_meta("fx_trail", tr)
	if tr.size() < 2: return
	for i in range(tr.size() - 1, 0, -1):
		var p: Vector2 = tr[i]; var q: Vector2 = tr[i - 1]
		var a := 0.85 * (1.0 - float(i) / tr.size())
		ctx.line(p.x - cam.x, p.y - cam.y, q.x - cam.x, q.y - cam.y, C.rgba(col, a * 0.6), 5)
		ctx.line(p.x - cam.x, p.y - cam.y, q.x - cam.x, q.y - cam.y, C.rgba(Color.WHITE, a), 1)
		ctx.glow(p.x - cam.x, p.y - cam.y, col, 7, a * 0.7)
		ctx.fill_rect(roundf(p.x - cam.x), roundf(p.y - cam.y), 2, 1, C.rgba(Color.WHITE, a))
		if draw_ghost.is_valid() and i % 4 == 0: draw_ghost.call(p.x - cam.x, p.y - cam.y, a * 0.6)

static func holo(ctx: Ctx, sx: float, sy: float, col: Color, t: int, r: float = 11.0) -> void:
	# a tilted hex ring and three data motes orbiting through it
	var ring := PackedVector2Array()
	for k in 7:
		var a := k * TAU / 6.0 + t * 0.02
		ring.push_back(Vector2(sx + cos(a) * r, sy + 3 + sin(a) * r * 0.28))
	ctx.poly_stroke(ring, C.rgba(col, 0.18 + 0.08 * sin(t * 0.1)), 1, false)
	for i in 3:
		var a := t * 0.06 + i * TAU / 3.0
		var mx := sx + cos(a) * r; var my := sy + 3 + sin(a) * r * 0.28
		var front := sin(a) > 0
		ctx.fill_rect(roundf(mx), roundf(my), 1, 1, C.rgba(Color.WHITE if front else col, 0.9 if front else 0.4))

static func meltdown(ctx: Ctx, g, x: float, y: float, cam: Vector2, col: Color, t: int) -> void:
	var sx := x - cam.x; var sy := y - cam.y
	# arcs crawling over the shell: short zigzags that jump every few frames
	var sd := (t >> 2)
	for k in 2:
		var a := float((sd * 7 + k * 13) % 31) / 31.0 * TAU
		var p := Vector2(sx + cos(a) * 7, sy + sin(a) * 5)
		var pts := PackedVector2Array([p])
		for i in 4:
			p += Vector2(C.rnd(-3, 3), C.rnd(-3, 3))
			pts.push_back(p)
		ctx.poly_stroke(pts, C.rgba(col, 0.9), 1, false)
		ctx.glow(p.x, p.y, col, 5, 0.6)
	if live(g):
		if t % 4 == 0: g.fx.smoke(x + C.rnd(-3, 3), y - 6, 1, "#2a2434")
		if t % 9 == 0: g.fx.spark(x + C.rnd(-6, 6), y - C.rnd(0, 6), 2, col, 1.4, 10)
