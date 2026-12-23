class_name Ctx
extends RefCounted
## A small Canvas2D-style drawing API on top of a CanvasItem's _draw().
## The procedural art (rigged figures, props, HUD) was written against the HTML canvas API,
## so this keeps the drawing code close to the original while rendering through Godot.

var ci: CanvasItem
var fill_style: Color = Color.WHITE
var stroke_style: Color = Color.WHITE
var line_width: float = 1.0
var alpha: float = 1.0
var xf: Transform2D = Transform2D.IDENTITY
var _stack: Array = []
var _paths: Array = []          # Array[PackedVector2Array]
var _cur: PackedVector2Array = PackedVector2Array()
var _closed: Array = []
var _applied: Transform2D = Transform2D.IDENTITY
## Game pixels -> canvas pixels. The game canvas is 1152x648 (3 per game pixel) so hi-res sprites keep
## their detail; everything else still draws in 384x216 game-pixel coordinates.
var base: Transform2D = Transform2D.IDENTITY

static var glow_tex: Texture2D

func _init(item: CanvasItem) -> void:
	ci = item
	if glow_tex == null:
		glow_tex = _make_glow()

static func _make_glow() -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.18), Color(1, 1, 1, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t

func begin_frame() -> void:
	xf = base
	_stack.clear()
	alpha = 1.0
	_applied = base
	ci.draw_set_transform_matrix(_applied)

func _sync() -> void:
	if _applied != xf:
		_applied = xf
		ci.draw_set_transform_matrix(xf)

func _a(c: Color) -> Color:
	if alpha >= 1.0:
		return c
	return Color(c.r, c.g, c.b, c.a * alpha)

# ----------------------------------------------------------------- state
func save() -> void:
	_stack.push_back([xf, alpha, fill_style, stroke_style, line_width])

func restore() -> void:
	if _stack.is_empty():
		return
	var s: Array = _stack.pop_back()
	xf = s[0]; alpha = s[1]; fill_style = s[2]; stroke_style = s[3]; line_width = s[4]

func translate(x: float, y: float) -> void:
	xf = xf * Transform2D(0.0, Vector2(x, y))

func rotate(a: float) -> void:
	xf = xf * Transform2D(a, Vector2.ZERO)

func scale(sx: float, sy: float) -> void:
	xf = xf * Transform2D(Vector2(sx, 0), Vector2(0, sy), Vector2.ZERO)

# ----------------------------------------------------------------- rects
func fill_rect(x: float, y: float, w: float, h: float, c = null) -> void:
	if c != null:
		fill_style = C.col(c)
	if w <= 0 or h <= 0:
		return
	_sync()
	ci.draw_rect(Rect2(x, y, w, h), _a(fill_style))

func px(x: float, y: float, c, w: float = 1, h: float = 1) -> void:
	fill_rect(roundf(x), roundf(y), w, h, c)

# ----------------------------------------------------------------- paths
func begin_path() -> void:
	_paths.clear(); _closed.clear()
	_cur = PackedVector2Array()

func move_to(x: float, y: float) -> void:
	if _cur.size() > 0:
		_paths.push_back(_cur); _closed.push_back(false)
	_cur = PackedVector2Array([Vector2(x, y)])

func line_to(x: float, y: float) -> void:
	_cur.push_back(Vector2(x, y))

func close_path() -> void:
	if _cur.size() > 0:
		_paths.push_back(_cur); _closed.push_back(true)
		_cur = PackedVector2Array([_cur[0]])

## Canvas-style arc: angles in radians; anticlockwise follows the HTML canvas rule.
func arc(cx: float, cy: float, r: float, a0: float, a1: float, anticlockwise: bool = false) -> void:
	var sweep := a1 - a0
	if not anticlockwise:
		if sweep < 0:
			sweep = fmod(sweep, TAU) + TAU
		if a1 - a0 >= TAU:
			sweep = TAU
	else:
		if sweep > 0:
			sweep = fmod(sweep, TAU) - TAU
		if a0 - a1 >= TAU:
			sweep = -TAU
	var n := clampi(int(ceil(absf(sweep) * maxf(r, 1.0) / 1.5)), 3, 28)
	for i in range(n + 1):
		var a := a0 + sweep * float(i) / float(n)
		_cur.push_back(Vector2(cx + cos(a) * r, cy + sin(a) * r))

func _all_paths() -> Array:
	var out: Array = _paths.duplicate()
	if _cur.size() > 1:
		out.push_back(_cur)
	return out

func fill(c = null) -> void:
	if c != null:
		fill_style = C.col(c)
	_sync()
	var col := _a(fill_style)
	for p in _all_paths():
		_fill_poly(p, col)

func _fill_poly(p: PackedVector2Array, col: Color) -> void:
	if p.size() < 3:
		return
	if p[0].is_equal_approx(p[p.size() - 1]):
		p = p.slice(0, p.size() - 1)
		if p.size() < 3:
			return
	var tri := Geometry2D.triangulate_polygon(p)
	if tri.size() == 0:
		var hull := Geometry2D.convex_hull(p)
		if hull.size() >= 4:
			hull = hull.slice(0, hull.size() - 1)
			if Geometry2D.triangulate_polygon(hull).size() > 0:
				ci.draw_colored_polygon(hull, col)
		return
	ci.draw_colored_polygon(p, col)

func stroke(c = null, w: float = -1.0) -> void:
	if c != null:
		stroke_style = C.col(c)
	if w > 0:
		line_width = w
	_sync()
	var col := _a(stroke_style)
	var paths := _all_paths()
	for i in paths.size():
		var p: PackedVector2Array = paths[i]
		if p.size() < 2:
			continue
		if i < _closed.size() and _closed[i]:
			p = p.duplicate(); p.push_back(p[0])
		ci.draw_polyline(p, col, line_width if line_width > 1.01 else -1.0)

func line(x1: float, y1: float, x2: float, y2: float, c, w: float = 1.0) -> void:
	_sync()
	ci.draw_line(Vector2(x1, y1), Vector2(x2, y2), _a(C.col(c)), w if w > 1.01 else -1.0)

func poly_fill(pts: PackedVector2Array, c) -> void:
	_sync()
	_fill_poly(pts, _a(C.col(c)))

func poly_stroke(pts: PackedVector2Array, c, w: float = 1.0, closed: bool = true) -> void:
	_sync()
	var p := pts
	if closed and p.size() > 1:
		p = p.duplicate(); p.push_back(p[0])
	ci.draw_polyline(p, _a(C.col(c)), w if w > 1.01 else -1.0)

func circle(x: float, y: float, r: float, c, filled: bool = true, w: float = 1.0) -> void:
	_sync()
	if filled:
		ci.draw_circle(Vector2(x, y), r, _a(C.col(c)))
	else:
		ci.draw_arc(Vector2(x, y), r, 0, TAU, clampi(int(r * 2), 8, 48), _a(C.col(c)), w if w > 1.01 else -1.0)

# ----------------------------------------------------------------- images
func image(tex: Texture2D, x: float, y: float, a: float = 1.0) -> void:
	if tex == null:
		return
	_sync()
	ci.draw_texture(tex, Vector2(roundf(x), roundf(y)), Color(1, 1, 1, a * alpha))

func image_region(tex: Texture2D, src: Rect2, dst: Rect2, a: float = 1.0) -> void:
	if tex == null:
		return
	_sync()
	ci.draw_texture_rect_region(tex, dst, src, Color(1, 1, 1, a * alpha))

## Soft neon glow (radial falloff), tinted.
func glow(x: float, y: float, c, r: float, a: float = 1.0) -> void:
	if r <= 0 or a <= 0:
		return
	_sync()
	var k := C.col(c)
	ci.draw_texture_rect(glow_tex, Rect2(roundf(x - r), roundf(y - r), r * 2, r * 2), false, Color(k.r, k.g, k.b, clampf(a, 0, 1) * alpha * 1.25))

## Menu panels supply their inner rectangle. HUD and world labels stay unbounded.
var text_bounds := Rect2()

static func menu_lines(value: String, width: float, sc: int, rows: int) -> PackedStringArray:
	var result := PackedStringArray()
	# Each glyph advances four pixels, including the one-pixel shadow.
	var capacity := floori(width / (4.0 * sc))
	if capacity < 1 or rows < 1: return result
	var rest := value.to_upper()
	while rest.length() > capacity:
		if result.size() + 1 == rows:
			result.append(rest.left(maxi(0, capacity - 3)).strip_edges() + "...".left(capacity))
			return result
		var split := rest.rfind(" ", capacity)
		if split <= 0: split = capacity
		result.append(rest.left(split).strip_edges())
		rest = rest.substr(split).strip_edges()
	result.append(rest)
	return result

func text(s, x: float, y: float, c = Color.WHITE, sc: int = 1, align: String = "left", shadow = C.ink) -> void:
	var value := str(s)
	if text_bounds.has_area():
		var left := x - text_bounds.position.x
		var right := text_bounds.end.x - x
		var available := right
		if align == "right": available = left
		elif align == "center": available = 2.0 * minf(left, right)
		var line_height := 9 * sc
		var rows := 1 + floori((text_bounds.end.y - y - 6 * sc) / line_height)
		if y < text_bounds.position.y or rows < 1 or minf(left, right) < 0: return
		if PixelFont.width(value, sc) + sc > available:
			for line in menu_lines(value, available, sc, rows):
				PixelFont.draw(self, line, x, y, C.col(c), sc, align, shadow)
				y += line_height
			return
	PixelFont.draw(self, value, x, y, C.col(c), sc, align, shadow)
