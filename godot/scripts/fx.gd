class_name FX
extends RefCounted
## Particles, damage numbers, banners, screen shake, rain (port of fx.js).

var parts: Array = []
var nums: Array = []
var shake_t := 0
var shake_mag := 0.0
var flash := 0
var flash_col: Color = Color.WHITE
var rain: Array = []
var banner = null
var toasts: Array = []
## Short status words (e.g. SLOWED) that ride above an entity, pop in, hold, then fade out.
var tags: Array = []
const TAG_LIFE := 75

func reset() -> void:
	parts.clear(); nums.clear(); tags.clear()

## One short event per discharge. Draw the entire burst from its age so
## hit-stop and pause never desynchronise GPU time from gameplay.
func laser_flare(pos: Vector2, velocity: Vector2, tint: Color, impact: bool) -> void:
	var ticks := 12.0 if impact else 6.0
	_p({"kind":"flare", "x":pos.x, "y":pos.y, "vx":0.0, "vy":0.0, "g":0.0,
		"life":ticks, "max":ticks, "col":tint, "angle":velocity.angle(), "impact":impact})

static func _flare(ctx: Ctx, p: Dictionary, x: float, y: float, a: float) -> void:
	var age := 1.0-a
	var spread := 1.0-age*age
	var tint: Color = p.col
	var radius := (18.0 if p.impact else 11.0)*spread
	ctx.save()
	ctx.translate(x,y)
	ctx.rotate(p.angle)
	ctx.glow(0,0,tint,radius*1.55,a)
	# Shock front and a fan of cooling fragments, thrown back off the surface.
	var reach := (17.0 if p.impact else 9.0)*(1.0-a*a)
	if reach > 0.2:
		ctx.poly_stroke(Ents.ellipse_pts(0,0,reach*0.44,reach,0),C.rgba(tint,a*a),1.3)
	for i in (11 if p.impact else 6):
		var ray := Vector2.from_angle((PI if p.impact else 0.0) + sin(i*4.71+i*0.19)*1.54)
		var end := ray * (reach+3.0)*(0.5+fmod(i*0.618,1.0))
		end += Vector2.DOWN.rotated(-p.angle)*age*age*8.0
		var start := end-ray*(2.0+i%4)*a
		ctx.line(start.x,start.y,end.x,end.y,C.rgba(tint.lerp(Color.WHITE,a*0.8),a),1.15)
	ctx.line(0,-radius*0.68,0,radius*0.68,C.rgba(Color.WHITE,a*a),1.3)
	ctx.circle(0,0,3.2*a,C.rgba(Color.WHITE,a))
	ctx.restore()

## Show a status word over `who` (anything with x/y, feet at y). Restarts it if already showing.
func tag(who, text: String, col = C.cyan, rise: float = 44.0) -> void:
	for t in tags:
		if t.who == who and t.text == text:
			t.t = 0; return
	tags.push_back({"who": who, "text": text, "col": C.col(col), "rise": rise, "t": 0})

func _p(d: Dictionary) -> void:
	parts.push_back(d)

func spark(x: float, y: float, n: int = 6, col = C.cyan, spd: float = 2.2, life: float = 18) -> void:
	for i in n:
		var a := randf() * TAU
		var s := C.rnd(0.4, spd)
		_p({"x": x, "y": y, "vx": cos(a) * s, "vy": sin(a) * s - 0.6, "life": life + C.rnd(-6, 6), "max": life, "col": C.col(col), "g": 0.12, "kind": "spark"})

func debris(x: float, y: float, n: int = 8, cols: Array = ["#5a5074", "#3b3350", "#8a7fb0"], spd: float = 2.5) -> void:
	for i in n:
		var a := randf() * TAU
		var s := C.rnd(0.5, spd)
		_p({"x": x, "y": y, "vx": cos(a) * s, "vy": sin(a) * s - 1.5, "life": 40 + C.rnd(20), "max": 60.0, "col": C.col(C.choose(cols)), "g": 0.18, "kind": "chunk", "sz": 1 + randi() % 2})

func glass(x: float, y: float, col) -> void:
	for i in 12:
		var a := randf() * TAU
		var s := C.rnd(0.5, 2.5)
		_p({"x": x, "y": y, "vx": cos(a) * s, "vy": sin(a) * s - 1.2, "life": 30 + C.rnd(20), "max": 50.0, "col": C.col(col) if randf() < 0.5 else Color("#e0f8ff"), "g": 0.15, "kind": "chunk", "sz": 1})

func smoke(x: float, y: float, n: int = 4, col = "#3a3050") -> void:
	for i in n:
		_p({"x": x + C.rnd(-4, 4), "y": y + C.rnd(-4, 4), "vx": C.rnd(-0.3, 0.3), "vy": C.rnd(-0.6, -0.1), "life": 40 + C.rnd(20), "max": 60.0, "col": C.col(col), "g": -0.005, "kind": "smoke", "sz": 3 + C.rnd(3)})

func splash(x: float, y: float) -> void:
	for i in 6:
		_p({"x": x, "y": y, "vx": C.rnd(-1.2, 1.2), "vy": C.rnd(-2.4, -0.8), "life": 20.0, "max": 20.0, "col": Color("#9fe8ff"), "g": 0.18, "kind": "chunk", "sz": 1})

func explode(x: float, y: float, col = C.sodium, big: float = 1.0) -> void:
	spark(x, y, int(14 * big), col, 3 * big, 26)
	spark(x, y, int(8 * big), "#fff6d0", 2 * big, 14)
	smoke(x, y, int(6 * big))
	_p({"x": x, "y": y, "vx": 0.0, "vy": 0.0, "life": 14.0, "max": 14.0, "col": C.col(col), "g": 0.0, "kind": "ring", "sz": 6 * big})

## Jagged lightning between two points; the kinks are fixed at spawn and the bolt flickers out over 10 frames.
func bolt(x0: float, y0: float, x1: float, y1: float, col = "#7fe8ff") -> void:
	var pts := PackedVector2Array()
	var n := 7
	var nrm := Vector2(y0 - y1, x1 - x0).normalized()
	for i in n + 1:
		var u := float(i) / n
		var j := 0.0 if i == 0 or i == n else C.rnd(-5, 5)
		pts.push_back(Vector2(x0, y0).lerp(Vector2(x1, y1), u) + nrm * j)
	_p({"x": 0.0, "y": 0.0, "vx": 0.0, "vy": 0.0, "life": 10.0, "max": 10.0, "col": C.col(col), "g": 0.0, "kind": "bolt", "pts": pts})

func num(x: float, y: float, v, col = "#ffffff") -> void:
	nums.push_back({"x": x, "y": y, "v": str(v), "col": C.col(col), "t": 0})

func shake(mag: float, t: int = 10) -> void:
	shake_mag = maxf(shake_mag, mag); shake_t = maxi(shake_t, t)

func show_banner(text: String, sub: String, col = C.cyan, t: int = 150) -> void:
	banner = {"text": text, "sub": sub, "col": C.col(col), "t": t, "max": t}

func toast(text: String, col = "#ffffff") -> void:
	toasts.push_back({"text": text, "col": C.col(col), "t": 150})
	if toasts.size() > 3: toasts.pop_front()

func update() -> void:
	for p in parts:
		p.vy += p.g; p.x += p.vx; p.y += p.vy; p.life -= 1
		if p.kind == "smoke": p.vx *= 0.96
	parts = parts.filter(func(p): return p.life > 0)
	for n in nums: n.t += 1
	nums = nums.filter(func(n): return n.t < 50)
	for t in tags: t.t += 1
	tags = tags.filter(func(t): return t.t < TAG_LIFE)
	if shake_t > 0: shake_t -= 1
	else: shake_mag = 0
	if flash > 0: flash -= 1
	if banner != null:
		banner.t -= 1
		if banner.t <= 0: banner = null
	for t in toasts: t.t -= 1
	toasts = toasts.filter(func(t): return t.t > 0)

func offset() -> Vector2:
	if shake_t > 0:
		return Vector2(roundf(C.rnd(-shake_mag, shake_mag)), roundf(C.rnd(-shake_mag, shake_mag)))
	return Vector2.ZERO

func draw(ctx: Ctx, cx: float, cy: float) -> void:
	for p in parts:
		var x: float = p.x - cx
		var y: float = p.y - cy
		var a := maxf(0.0, p.life / p.max)
		match p.kind:
			"flare":
				_flare(ctx,p,x,y,a)
			"spark":
				ctx.fill_rect(roundf(x), roundf(y), 1, 1, p.col)
				ctx.fill_rect(roundf(x - p.vx), roundf(y - p.vy), 1, 1, C.rgba(p.col, 0.5 * a))
			"chunk":
				ctx.fill_rect(roundf(x), roundf(y), p.sz, p.sz, p.col)
			"smoke":
				ctx.fill_rect(roundf(x - p.sz / 2.0), roundf(y - p.sz / 2.0), int(p.sz), int(p.sz), C.rgba(p.col, 0.35 * a))
			"ring":
				ctx.circle(x, y, p.sz + (p.max - p.life) * 2.2, C.rgba(p.col, a), false, 2)
				ctx.glow(x, y, p.col, 40, a)
			"text":
				ctx.text(p.text, x, y, p.col, 1, "center")
			"bolt":
				if int(p.life) % 3 == 2: continue
				var sp := PackedVector2Array()
				for q in p.pts: sp.push_back(Vector2(q.x - cx, q.y - cy))
				ctx.poly_stroke(sp, C.rgba(p.col, a * 0.5), 3.0, false)
				ctx.poly_stroke(sp, C.rgba(Color("#e6feff"), a), 1.0, false)
				ctx.glow(sp[sp.size() / 2].x, sp[sp.size() / 2].y, p.col, 18, a * 0.6)
	for t in tags:
		var k: int = t.t
		# pop: drops in 4px over 6 frames with a bright flash, holds, then drifts up and fades over the last 25
		var pop := 1.0 - minf(1.0, k / 6.0)
		var fade := clampf((TAG_LIFE - k) / 25.0, 0.0, 1.0)
		var tx: float = roundf(t.who.x - cx)
		var ty: float = roundf(t.who.y - cy - t.rise - pop * 4.0 - (1.0 - fade) * 6.0)
		var w := PixelFont.width(t.text) + 6
		ctx.alpha = fade
		ctx.fill_rect(tx - w / 2.0, ty - 2, w, 9, Color(7 / 255.0, 4 / 255.0, 13 / 255.0, 0.75))
		ctx.fill_rect(tx - w / 2.0, ty + 7, w, 1, t.col)
		ctx.text(t.text, tx, ty, Color.WHITE if pop > 0.5 else t.col, 1, "center")
		ctx.alpha = 1.0
	for n in nums:
		var y: float = n.y - cy - minf(14, n.t * 0.9) + (-2.0 if n.t < 6 else 0.0)
		if n.t > 40 and n.t % 4 < 2: continue
		ctx.text(n.v, n.x - cx, y, n.col, 1, "center")

## Screen-space rain with splashes, two parallax depths.
func rain_update(active: bool, room, cam: Vector2, t: int) -> void:
	if not active:
		rain.clear(); return
	while rain.size() < 140:
		rain.push_back({"x": C.rnd(C.VW + 60), "y": C.rnd(-C.VH, C.VH), "d": 0 if randf() < 0.35 else 1})
	for r in rain:
		r.y += 7.0 if r.d else 4.5
		r.x -= 2.2 if r.d else 1.4
		if r.y > C.VH:
			r.y = C.rnd(-30, -5); r.x = C.rnd(C.VW + 60)
	if t % 3 == 0 and room != null:
		var wx := cam.x + C.rnd(C.VW)
		var tx := int(floor(wx / 16))
		for ty in range(int(floor(cam.y / 16)), int(floor((cam.y + C.VH) / 16))):
			if room.solid(tx, ty) and not room.solid(tx, ty - 1):
				_p({"x": wx, "y": ty * 16.0 - 1, "vx": C.rnd(-0.6, 0.6), "vy": C.rnd(-1.4, -0.6), "life": 10.0, "max": 10.0, "col": Color("#9fd8ff"), "g": 0.2, "kind": "chunk", "sz": 1})
				break

## Rain overlay textures (tools/grok/rain.py): two depths per level, scrolled along the rain angle.
const RAIN_DEPTHS := {"far": [4.5, 0.55], "near": [7.0, 1.0]}  # fall speed (game px/frame), camera factor
var _rain_tex := {}

func _rain_t(level: String, depth: String) -> Texture2D:
	var k := level + "_" + depth
	if not _rain_tex.has(k):
		var p := "res://assets/fx/rain_%s.png" % k
		_rain_tex[k] = load(p) if ResourceLoader.exists(p) else null
	return _rain_tex[k]

## Returns false when the level has no textures, so the caller can fall back to particle rain.
func rain_overlay_draw(ctx: Ctx, level: String, camx: float, t: int) -> bool:
	if level == "": return false
	var drew := false
	for depth in ["far", "near"]:
		var tx := _rain_t(level, depth)
		if tx == null: continue
		drew = true
		var w := tx.get_width() / C.PX; var h := tx.get_height() / C.PX
		var sp: float = RAIN_DEPTHS[depth][0]
		var fy := fmod(t * sp, h)
		var fx_ := fmod(-t * sp * 2.2 / 7.0 - camx * float(RAIN_DEPTHS[depth][1]), w)
		var ox := fx_ - w if fx_ > 0 else fx_
		var oy := fy - h
		var src := Rect2(0, 0, tx.get_width(), tx.get_height())
		var y := roundf(oy * C.PX) / C.PX
		while y < C.VH:
			var x := roundf(ox * C.PX) / C.PX
			while x < C.VW:
				ctx.image_region(tx, src, Rect2(x, y, w, h))
				x += w
			y += h
	return drew

func rain_draw(ctx: Ctx) -> void:
	var c1 := Color(170 / 255.0, 210 / 255.0, 1.0, 0.38)
	var c2 := Color(150 / 255.0, 140 / 255.0, 220 / 255.0, 0.2)
	for r in rain:
		ctx.line(r.x, r.y, r.x + (2.0 if r.d else 1.3), r.y - (7.0 if r.d else 4.0), c1 if r.d else c2)
