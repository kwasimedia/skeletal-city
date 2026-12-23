class_name Signs
## In-world wayfinding signs: a mounted steel-and-bronze LED housing (Grok render, 3-slice
## stretched to fit the text) with a lit LED face: pictogram + text, scanlines and flicker.
## Room prop: {"type": "sign", "x", "y", "text", "col", "vertical"?, "hang"?, "icon"?}
## Art (tools_f4/item_icons.py): assets/parallax/sign_h.png (wall-mounted), sign_v.png (vertical blade),
## sign_hang.png (hanging from rods). LAYOUT gives each one's caps and LED face.

## Layout of each housing texture (3x density px): cap = width kept unstretched at each end,
## face = LED face inset (left, top, right, bottom-of-face), top = rods/arms above the box.
const LAYOUT := {
	"sign_h": {"cap": 40, "fl": 19, "ft": 23, "fr": 16, "fb": 44, "top": 15},
	"sign_hang": {"cap": 40, "fl": 13, "ft": 45, "fr": 11, "fb": 75, "top": 34},
}
const V_CAP := 10
const V_FACE := {"fl": 19, "fw": 10, "ft": 7, "fb": 8}

## Pictogram picked from the text when the prop gives none.
static func auto_icon(text: String) -> String:
	var t := text.to_upper()
	if t.contains("OSTRANDER") or t == "KIEL": return "logo"
	if t == "EAST": return "right"
	if t == "WEST": return "left"
	if t == "SPIRE" or t.contains("UP"): return "up"
	if t.contains("CACHE"): return "box"
	if t.contains("COOLANT"): return "drop"
	if t.contains("NO ") or t.contains("DANGER"): return "warn"
	if t.contains("NODE"): return "signal"
	if t.contains("24H"): return "clock"
	return ""

static func draw(ctx: Ctx, p: Dictionary, x: float, y: float, t: int) -> bool:
	var vertical: bool = p.get("vertical", false)
	var hang: bool = p.get("hang", false)
	var tex: Texture2D = Art.tex("sign_v" if vertical else ("sign_hang" if hang else "sign_h"))
	if tex == null: return false
	var px := int(p.x)
	var flick := sin(t * 0.13 + px) > -0.92 and not ((t + px) % 211 < 6)
	var col := C.col(p.get("col", C.magenta))
	var text := String(p.text).to_upper()
	var icon := String(p.get("icon", auto_icon(text)))
	if vertical:
		_draw_v(ctx, tex, x, y, text, col, flick, t)
	else:
		_draw_h(ctx, tex, x, y, text, icon, col, flick, t, hang)
	return true

static func _draw_h(ctx: Ctx, tex: Texture2D, x: float, y: float, text: String, icon: String, col: Color, on: bool, t: int, hang: bool) -> void:
	var L: Dictionary = LAYOUT["sign_hang" if hang else "sign_h"]
	var tw := PixelFont.width(text)
	var iw := 9.0 if icon != "" else 0.0
	var inner := tw + iw + 6.0                       # LED content width in game px
	var th := float(tex.get_height()); var tws := float(tex.get_width())
	var cap := float(L.cap)
	var fl := float(L.fl) / 3.0; var fr := float(L.fr) / 3.0
	var w := maxf(inner + fl + fr, cap * 2.0 / 3.0 + 4.0)
	var face_h := (float(L.fb) - float(L.ft)) / 3.0
	# room x/y mark where the old flat sign's text started: keep the LED face centred on that text
	var tcx := x + tw / 2.0
	var bx := roundf(tcx - (fl + (w - fl - fr) / 2.0))
	var by := roundf(y + 2.5 - float(L.ft) / 3.0 - face_h / 2.0)
	var hh := th / 3.0
	ctx.image_region(tex, Rect2(0, 0, cap, th), Rect2(bx, by, cap / 3.0, hh))
	ctx.image_region(tex, Rect2(cap, 0, tws - cap * 2, th), Rect2(bx + cap / 3.0, by, w - cap * 2 / 3.0, hh))
	ctx.image_region(tex, Rect2(tws - cap, 0, cap, th), Rect2(bx + w - cap / 3.0, by, cap / 3.0, hh))
	var fx := bx + fl; var fw := w - fl - fr
	var fy := by + float(L.ft) / 3.0; var fh := face_h
	ctx.fill_rect(fx, fy, fw, fh, Color(0.02, 0.01, 0.05, 0.9))
	var c := col if on else C.shade(col, -0.65)
	var cx := roundf(fx + (fw - (tw + iw)) / 2.0)
	var ty := roundf(fy + (fh - 5) / 2.0)
	if icon != "": _icon(ctx, icon, cx + 3, ty + 2, c)
	ctx.text(text, cx + iw, ty, c, 1, "left", null)
	var sy := fy + 1
	while sy < fy + fh:
		ctx.fill_rect(fx, sy, fw, 1, Color(0, 0, 0, 0.2)); sy += 2
	var band := fy + fmod(t * 0.25, fh + 6) - 3
	if band > fy and band < fy + fh - 1: ctx.fill_rect(fx, band, fw, 1, C.rgba(col, 0.16 if on else 0.04))
	if on:
		ctx.glow(fx + fw / 2.0, fy + fh / 2.0, col, maxf(18, fw * 0.6), 0.45)
		ctx.fill_rect(fx, fy, fw, 1, C.rgba(col, 0.22))

static func _draw_v(ctx: Ctx, tex: Texture2D, x: float, y: float, text: String, col: Color, on: bool, t: int) -> void:
	var th := float(tex.get_height()); var tws := float(tex.get_width())
	var ft := float(V_FACE.ft) / 3.0; var fb := float(V_FACE.fb) / 3.0
	var h := maxf(text.length() * 6.0 + 4.0 + ft + fb, V_CAP * 2 / 3.0 + 4.0)
	var w := tws / 3.0
	var fxo := float(V_FACE.fl) / 3.0; var fw := float(V_FACE.fw) / 3.0
	var bx := roundf(x + 1.5 - fxo - fw / 2.0); var by := roundf(y - 2 - ft)
	var cap := float(V_CAP)
	ctx.image_region(tex, Rect2(0, 0, tws, cap), Rect2(bx, by, w, cap / 3.0))
	ctx.image_region(tex, Rect2(0, cap, tws, th - cap * 2), Rect2(bx, by + cap / 3.0, w, h - cap * 2 / 3.0))
	ctx.image_region(tex, Rect2(0, th - cap, tws, cap), Rect2(bx, by + h - cap / 3.0, w, cap / 3.0))
	var fx := bx + fxo; var fy := by + ft; var fh := h - ft - fb
	ctx.fill_rect(fx, fy, fw, fh, Color(0.02, 0.01, 0.05, 0.9))
	var c := col if on else C.shade(col, -0.65)
	var y0 := roundf(fy + (fh - text.length() * 6.0) / 2.0 + 1)
	for i in text.length():
		ctx.text(text[i], roundf(fx + (fw - PixelFont.width(text[i])) / 2.0), y0 + i * 6, c, 1, "left", null)
	var sy := fy + 1
	while sy < fy + fh:
		ctx.fill_rect(fx, sy, fw, 1, Color(0, 0, 0, 0.18)); sy += 2
	if on: ctx.glow(fx + fw / 2.0, fy + fh / 2.0, col, 14 + text.length() * 2, 0.5)

## 7x7 wayfinding pictograms, centred on (x, y).
static func _icon(ctx: Ctx, kind: String, x: float, y: float, c: Color) -> void:
	match kind:
		"right":
			ctx.poly_fill(PackedVector2Array([Vector2(x - 3, y - 1), Vector2(x, y - 1), Vector2(x, y - 3), Vector2(x + 3, y), Vector2(x, y + 3), Vector2(x, y + 1), Vector2(x - 3, y + 1)]), c)
		"left":
			ctx.poly_fill(PackedVector2Array([Vector2(x + 3, y - 1), Vector2(x, y - 1), Vector2(x, y - 3), Vector2(x - 3, y), Vector2(x, y + 3), Vector2(x, y + 1), Vector2(x + 3, y + 1)]), c)
		"up":
			ctx.poly_fill(PackedVector2Array([Vector2(x - 1, y + 3), Vector2(x - 1, y), Vector2(x - 3, y), Vector2(x, y - 3), Vector2(x + 3, y), Vector2(x + 1, y), Vector2(x + 1, y + 3)]), c)
		"logo":
			var hx := PackedVector2Array()
			for i in 6:
				var a := PI / 6 + i * PI / 3
				hx.push_back(Vector2(x + cos(a) * 3.6, y + sin(a) * 3.6))
			ctx.poly_stroke(hx, c, 1)
			ctx.poly_stroke(PackedVector2Array([Vector2(x, y - 2), Vector2(x + 2, y + 1.5), Vector2(x - 2, y + 1.5)]), c, 1)
		"box":
			ctx.fill_rect(x - 3, y - 2, 6, 5, c); ctx.fill_rect(x - 2, y - 1, 4, 3, Color(0.02, 0.01, 0.05)); ctx.fill_rect(x - 3, y - 3, 6, 1, c)
		"drop":
			ctx.poly_fill(PackedVector2Array([Vector2(x, y - 3), Vector2(x + 2.5, y + 1), Vector2(x + 1.5, y + 3), Vector2(x - 1.5, y + 3), Vector2(x - 2.5, y + 1)]), c)
		"warn":
			ctx.poly_stroke(PackedVector2Array([Vector2(x, y - 3), Vector2(x + 3.5, y + 3), Vector2(x - 3.5, y + 3)]), c, 1)
			ctx.fill_rect(x, y - 1, 1, 2, c); ctx.fill_rect(x, y + 2, 1, 1, c)
		"signal":
			ctx.fill_rect(x, y - 1, 1, 4, c); ctx.fill_rect(x - 1, y - 2, 3, 1, c)
			ctx.fill_rect(x - 3, y - 3, 1, 3, c); ctx.fill_rect(x + 3, y - 3, 1, 3, c)
		"clock":
			ctx.circle(x, y, 3, c, false, 1); ctx.fill_rect(x, y - 2, 1, 2, c); ctx.fill_rect(x, y, 2, 1, c)
