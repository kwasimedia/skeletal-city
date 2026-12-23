class_name Art
## Backdrop (sky gradient + 3 baked parallax layers) and animated props (port of art.js).

const LW := 768
const LH := C.VH + 160
const FACS := [0.12, 0.3, 0.6]
const SKY := {
	"city": ["#05030b", "#1a0f33", "#3c1c45"], "foundry": ["#06040c", "#140b22", "#2a1424"],
	"cathedral": ["#05030b", "#120a22", "#1d1036"], "choir": ["#06030c", "#1a0a26", "#2c0d2c"],
	"catacomb": ["#030307", "#0a0a16", "#0d1420"], "shaft": ["#04030a", "#100a20", "#1d1230"], "relay": ["#03040b", "#0a1020", "#0c1a2c"],
}

static var _layers := {}
static var _tex := {}
static var dawn := 0.0

## Painted backdrop sets (Grok art, processed by tools/grok/process.py). Textures are 3x density
## (3 texture pixels per game pixel, like Tobin). A room opts in with "bg": "<set>" in its data file.
## Per layer: tex (file in assets/parallax), f = scroll factor, y = top edge in game px when the camera
## is at the top, wrap = tile left-right, x = left edge at camera x 0 for non-wrapping layers.
const BG_SETS := {
	"gate": {
		"sky": ["#05030b", "#0d0820", "#1a0f33"],
		"layers": [
			{"tex": "gate_0", "f": 0.12, "y": -107.0, "wrap": true},
			{"tex": "gate_1", "f": 0.3, "y": -32.0, "wrap": true},
			{"tex": "gate_2", "f": 0.6, "y": -21.0, "wrap": false, "x": 211.0},
		],
		"fg": [
			{"tex": "gate_fg_top", "f": 1.25, "y": -4.0, "wrap": true},
			{"tex": "gate_fg_rail", "f": 1.25, "y": 175.0, "wrap": true},
		],
	},
	"title": {
		"sky": ["#05030b", "#0d0820", "#1a0f33"],
		"layers": [
			{"tex": "title_0", "f": 0.05, "y": -72.0, "wrap": true},
			{"tex": "title_1", "f": 0.2, "y": 96.0, "wrap": true},
		],
	},
	"catacombs": {
		"sky": ["#020306", "#04080e", "#061018"],
		"layers": [
			{"tex": "catacombs_0", "f": 0.08, "y": -40.0, "wrap": true},
			{"tex": "catacombs_1", "f": 0.25, "y": 70.0, "wrap": true},
		],
		"fg": [
			{"tex": "catacombs_fg_top", "f": 1.2, "y": -2.0, "wrap": true},
		],
	},
	"chapel": {
		"sky": ["#03040a", "#060914", "#0a0e1e"],
		"layers": [
			{"tex": "chapel_0", "f": 0.1, "y": 40.0, "wrap": true},
			{"tex": "chapel_1", "f": 0.3, "y": 62.0, "wrap": true},
		],
		"fg": [
			{"tex": "chapel_fg_top", "f": 1.2, "y": 30.0, "wrap": true},
		],
	},
	"relay": {
		"sky": ["#02040a", "#050a16", "#081020"],
		"layers": [
			{"tex": "relayset_0", "f": 0.1, "y": 0.0, "wrap": true},
			{"tex": "relayset_1", "f": 0.3, "y": 40.0, "wrap": true},
		],
		"fg": [
			{"tex": "relay_fg_top", "f": 1.2, "y": 30.0, "wrap": true},
		],
	},
	"choir": {
		"sky": ["#06030c", "#14081e", "#220a26"],
		"layers": [
			{"tex": "choirset_0", "f": 0.1, "y": 62.0, "wrap": false, "x": 48.0},
		],
		"fg": [
			{"tex": "choir_fg_hang", "f": 1.2, "y": -24.0, "wrap": false, "x": -4.0},
		],
	},
	"shrine": {
		"sky": ["#03050c", "#060b18", "#0a1224"],
		"layers": [
			{"tex": "secset_0", "f": 0.1, "y": 40.0, "wrap": true},
		],
		"fg": [
			{"tex": "shrine_fg_top", "f": 1.2, "y": -4.0, "wrap": true},
		],
	},
	"array_sky": {
		"sky": ["#03040b", "#070a18", "#0c1022"],
		"layers": [
			{"tex": "liftset_0", "f": 0.1, "y": -90.0, "wrap": true},
			{"tex": "relayset_1", "f": 0.35, "y": 98.0, "wrap": true},
		],
		"fg": [],
	},
	"spire": {
		"sky": ["#03040b", "#070a18", "#0c1022"],
		"layers": [
			{"tex": "liftset_0", "f": 0.1, "y": 0.0, "wrap": true},
		],
		"fg": [
			{"tex": "spire_fg_cable", "f": 1.2, "y": -10.0, "wrap": false, "x": 24.0},
			{"tex": "spire_fg_cable", "f": 1.2, "y": 163.0, "wrap": false, "x": 24.0},
			{"tex": "spire_fg_cable", "f": 1.2, "y": 336.0, "wrap": false, "x": 24.0},
		],
	},
	"atrium": {
		"sky": ["#05030b", "#0b0820", "#141030"],
		"layers": [
			{"tex": "atrium_0", "f": 0.1, "y": -92.0, "wrap": true},
		],
		"fg": [
			{"tex": "atrium_fg_hook", "f": 1.25, "y": -6.0, "wrap": false, "x": 250.0},
			{"tex": "atrium_fg_hook", "f": 1.25, "y": -14.0, "wrap": false, "x": 690.0},
		],
	},
	"f2_intake": {
		"sky": ["#0a0e1c", "#141c30", "#1e2a40"],
		"layers": [{"tex": "f2_city", "f": 0.08, "y": 16.0, "wrap": true}],
		"fg": [{"tex": "f2_intake_fg", "f": 1.2, "y": -6.0, "wrap": true}],
	},
	"f2_suites": {
		"sky": ["#0a0e1c", "#141c30", "#1e2a40"],
		"layers": [{"tex": "f2_city", "f": 0.08, "y": 16.0, "wrap": true}],
	},
	"f2_processing": {
		"sky": ["#03070c", "#06101a", "#0a1824"],
		"layers": [{"tex": "f2_proc_0", "f": 0.08, "y": 0.0, "wrap": true}, {"tex": "f2_proc_1", "f": 0.25, "y": 34.0, "wrap": true}],
		"fg": [{"tex": "f2_proc_fg", "f": 1.2, "y": -6.0, "wrap": true}],
	},
	"f2_podbay": {
		"sky": ["#03070c", "#06101a", "#0a1824"],
		"layers": [{"tex": "f2_proc_0", "f": 0.08, "y": 0.0, "wrap": true}],
		"fg": [{"tex": "f2_proc_fg", "f": 1.2, "y": -6.0, "wrap": true}],
	},
	"f2_staff": {
		"sky": ["#05080f", "#0a1018", "#101826"],
		"layers": [{"tex": "f2_staff_0", "f": 0.08, "y": 0.0, "wrap": true}],
		"fg": [{"tex": "f2_staff_fg", "f": 1.2, "y": -4.0, "wrap": true}],
	},
	"f2_assembly": {
		"sky": ["#02030a", "#040814", "#060c1c"],
		"layers": [{"tex": "f2_asm_0", "f": 0.08, "y": 0.0, "wrap": true}, {"tex": "f2_asm_1", "f": 0.25, "y": 40.0, "wrap": true}],
		"fg": [{"tex": "f2_asm_fg", "f": 1.2, "y": -6.0, "wrap": true}],
	},
	"sim_home": {
		"sky": ["#05030b", "#0d0820", "#1a0f33"],
		"layers": [
			{"tex": "gate_0", "f": 0.0, "y": -107.0, "wrap": true},
			{"tex": "gate_1", "f": 0.0, "y": -32.0, "wrap": true},
		],
	},
	"f2_chamber": {
		"sky": ["#02030a", "#040814", "#060c1c"],
		"layers": [{"tex": "f2_asm_0", "f": 0.08, "y": 0.0, "wrap": true}],
		"fg": [{"tex": "f2_asm_fg", "f": 1.2, "y": -6.0, "wrap": true}],
	},
	"f4_gallery": {
		"sky": ["#05070f", "#0a1020", "#101a30"],
		"layers": [{"tex": "f4_city", "f": 0.08, "y": 40.0, "wrap": true}],
		"fg": [{"tex": "f4_gallery_fg", "f": 1.2, "y": -4.0, "wrap": true}],
	},
	"f4_stacks": {
		"sky": ["#03060c", "#060c16", "#0a1220"],
		"layers": [{"tex": "f4_stacks_0", "f": 0.08, "y": 0.0, "wrap": true}, {"tex": "f4_stacks_1", "f": 0.25, "y": 40.0, "wrap": true}],
		"fg": [{"tex": "f4_vault_fg", "f": 1.2, "y": -6.0, "wrap": true}],
	},
	"f4_reading": {
		"sky": ["#03060c", "#060c16", "#0a1220"],
		"layers": [{"tex": "f4_stacks_0", "f": 0.08, "y": 0.0, "wrap": true}],
		"fg": [{"tex": "f4_legacy_fg", "f": 1.2, "y": -4.0, "wrap": true}],
	},
	"f4_legacy": {
		"sky": ["#04060e", "#080c18", "#0c1224"],
		"layers": [{"tex": "f4_legacy_0", "f": 0.08, "y": 0.0, "wrap": true}, {"tex": "f4_legacy_1", "f": 0.25, "y": 54.0, "wrap": true}],
		"fg": [{"tex": "f4_legacy_fg", "f": 1.2, "y": -4.0, "wrap": true}],
	},
	"f4_vault": {
		"sky": ["#03070e", "#061018", "#0a1826"],
		"layers": [{"tex": "f4_vault_0", "f": 0.08, "y": 0.0, "wrap": true}],
		"fg": [{"tex": "f4_vault_fg", "f": 1.2, "y": -6.0, "wrap": true}],
	},
	"f4_lab": {
		"sky": ["#03070e", "#061018", "#0a1826"],
		"layers": [{"tex": "f4_vault_0", "f": 0.08, "y": 0.0, "wrap": true}, {"tex": "f4_drum", "f": 0.15, "y": 52.0, "wrap": true}],
		"fg": [{"tex": "f4_vault_fg", "f": 1.2, "y": -6.0, "wrap": true}],
	},
	"f5_lobby": {
		"sky": ["#0c0704", "#160c06", "#20120a"],
		"layers": [{"tex": "f5_city", "f": 0.08, "y": 10.0, "wrap": true}],
		"fg": [{"tex": "f5_lobby_fg", "f": 1.2, "y": -4.0, "wrap": true}],
	},
	"f5_pool": {
		"sky": ["#0c0704", "#160c06", "#20120a"],
		"layers": [],
		"fg": [{"tex": "f5_lobby_fg", "f": 1.2, "y": -4.0, "wrap": true}],
	},
	"f5_garden": {
		"sky": ["#e8c98a", "#d9b06a", "#b88a4a"],
		"layers": [{"tex": "f5_city", "f": 0.08, "y": 10.0, "wrap": true}],
		"fg": [{"tex": "f5_garden_fg", "f": 1.2, "y": -4.0, "wrap": true}],
	},
	"f5_trading": {
		"sky": ["#06080a", "#0a0c10", "#100c0a"],
		"layers": [],
		"fg": [{"tex": "f5_trading_fg", "f": 1.2, "y": -6.0, "wrap": true}],
	},
	"f5_collection": {
		"sky": ["#06080a", "#0a0c10", "#100c0a"],
		"layers": [],
		"fg": [{"tex": "f5_collection_fg", "f": 1.2, "y": -6.0, "wrap": true}],
	},
	"f5_security": {
		"sky": ["#06080a", "#0a0c10", "#100c0a"],
		"layers": [],
		"fg": [],
	},
	"f5_boardroom": {
		"sky": ["#5a8ec4", "#9cc4e4", "#d8e8f0"],
		"layers": [{"tex": "f5_city", "f": 0.08, "y": 50.0, "wrap": true}],
		"fg": [{"tex": "f5_boardroom_fg", "f": 1.2, "y": -6.0, "wrap": true}],
	},
	"f5_office": {
		"sky": ["#5a8ec4", "#9cc4e4", "#d8e8f0"],
		"layers": [{"tex": "f5_city", "f": 0.08, "y": 50.0, "wrap": true}],
		"fg": [],
	},
	"f6_memorial": {
		"sky": ["#02030a", "#060814", "#0a0c1c"],
		"layers": [{"tex": "f6_memorial_far", "f": 0.1, "y": 0.0, "wrap": true}],
		"fg": [{"tex": "f6_memorial_fg", "f": 1.2, "y": -4.0, "wrap": true}],
	},
	"f6_crew": {
		"sky": ["#02030a", "#060814", "#0a0c1c"],
		"layers": [{"tex": "f6_crew_far", "f": 0.1, "y": 0.0, "wrap": true}],
		"fg": [{"tex": "f6_crew_fg", "f": 1.2, "y": -4.0, "wrap": true}],
	},
	"f6_spine": {
		"sky": ["#02030a", "#060814", "#0a0c1c"],
		"layers": [{"tex": "f6_spine_far", "f": 0.1, "y": 0.0, "wrap": true}],
		"fg": [],
	},
	"f6_cooling": {
		"sky": ["#02040c", "#061020", "#0a1628"],
		"layers": [{"tex": "f6_cooling_far", "f": 0.1, "y": 0.0, "wrap": true}],
		"fg": [{"tex": "f6_cooling_fg", "f": 1.2, "y": -4.0, "wrap": true}],
	},
	"f6_core": {
		"sky": ["#06020a", "#0c0414", "#14061c"],
		"layers": [{"tex": "f6_core_far", "f": 0.1, "y": 0.0, "wrap": true}],
		"fg": [{"tex": "f6_core_fg", "f": 1.2, "y": -6.0, "wrap": true}],
	},
	"f7_ascent": {
		"sky": ["#04060e", "#0a0e1c", "#1c0e14"],
		"layers": [{"tex": "f7_ascent_far", "f": 0.1, "y": 0.0, "wrap": true}],
		"fg": [{"tex": "f7_ascent_fg", "f": 1.2, "y": -4.0, "wrap": true}],
	},
	"f7_systems": {
		"sky": ["#030308", "#08081a", "#100a22"],
		"layers": [{"tex": "f7_systems_far", "f": 0.1, "y": 0.0, "wrap": true}],
		"fg": [],
	},
	"f7_roof": {
		"sky": ["#04060e", "#140a16", "#3a1210"],
		"layers": [{"tex": "f7_roof_far", "f": 0.08, "y": 0.0, "wrap": true}],
		"smoke": [[52, 111], [256, 112], [315, 110], [445, 112], [505, 111], [705, 110]],
		"fg": [],
	},
}

static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		var p := "res://assets/parallax/%s.png" % name
		_tex[name] = load(p) if ResourceLoader.exists(p) else null
	return _tex[name]

## Draw one 3x-density layer. Positions snap to canvas pixels so slow layers still move smoothly.
static func _hires_layer(ctx: Ctx, L: Dictionary, camx: float, camy: float) -> void:
	var t: Texture2D = tex(String(L.tex))
	if t == null: return
	var f: float = L.f
	var w := t.get_width() / C.PX; var h := t.get_height() / C.PX
	var y: float = roundf((float(L.y) - camy * f * 0.5) * C.PX) / C.PX
	var src := Rect2(0, 0, t.get_width(), t.get_height())
	if L.get("wrap", true):
		var ox := -fmod(camx * f, w)
		if ox > 0: ox -= w
		ox = roundf(ox * C.PX) / C.PX
		var x := ox
		while x < C.VW:
			ctx.image_region(t, src, Rect2(x, y, w, h))
			x += w
	else:
		var x: float = roundf((float(L.get("x", 0.0)) - camx * f) * C.PX) / C.PX
		ctx.image_region(t, src, Rect2(x, y, w, h))

## Smoke columns rising off the fires painted in a far layer. Each plume is a looping chain of soft puffs: lit orange
## by the fire at the base, then swelling, darkening and leaning with the wind as they climb. Plumes are given in the
## layer's canvas units so they scroll and wrap with it; at dawn they thin out and catch the gold light.
static func draw_live_smoke(ctx: Ctx, plumes: Array, L: Dictionary, camx: float, camy: float, t: int) -> void:
	var tx: Texture2D = tex(String(L.tex))
	if tx == null: return
	var f: float = L.f
	var w := tx.get_width() / C.PX
	var oy: float = float(L.y) - camy * f * 0.5
	var ox := -fmod(camx * f, w)
	if ox > 0: ox -= w
	var thin := 1.0 - 0.7 * dawn
	const N := 26
	for pi in plumes.size():
		var pl: Array = plumes[pi]
		var seed := pi * 0.37
		var sp := 0.0016 + 0.0004 * (pi % 3)
		for rep in 2:
			var bx: float = ox + float(pl[0]) + rep * w
			if bx < -80 or bx > C.VW + 40: continue
			var by: float = oy + float(pl[1])
			for j in N:
				var ph := fmod(t * sp + float(j) / N + seed, 1.0)
				var lean := ph * ph * 46.0
				var x := bx + lean + sin(t * 0.021 + j * 1.7 + pi) * (1.0 + ph * 4.0)
				var y := by - ph * 74.0
				var r := 5.0 + ph * 20.0
				var a := minf(1.0, sqrt(sin(ph * PI)) * 1.3) * thin
				var c := Color(0.42, 0.34, 0.38).lerp(Color(0.85, 0.7, 0.55), dawn * 0.6)
				if ph < 0.25: c = c.lerp(Color(1.0, 0.45, 0.2), (0.25 - ph) / 0.25 * 0.8)
				ctx.glow(x, y, c, r, a * 0.8)
				ctx.glow(x - r * 0.15, y - r * 0.1, c.lightened(0.12), r * 0.55, a)

## Foreground layers drawn over the player (after rain), for rooms with a painted set.
static func draw_foreground(ctx: Ctx, def: Dictionary, camx: float, camy: float) -> void:
	var set_name := String(def.get("bg", ""))
	if not BG_SETS.has(set_name): return
	for L in BG_SETS[set_name].get("fg", []): _hires_layer(ctx, L, camx, camy)

static func layers(theme: String) -> Array:
	if not _layers.has(theme):
		var arr := []
		for i in 3:
			var p := "res://assets/parallax/%s_%d.png" % [theme, i]
			arr.push_back(load(p) if ResourceLoader.exists(p) else null)
		_layers[theme] = arr
	return _layers[theme]

## Vertical gradient fill through vertex colours. stops: [[offset, Color], ...]
static func vgrad(ctx: Ctx, x: float, y: float, w: float, h: float, stops: Array) -> void:
	ctx._sync()
	for i in stops.size() - 1:
		var y0: float = y + h * float(stops[i][0]); var y1: float = y + h * float(stops[i + 1][0])
		var c0: Color = ctx._a(C.col(stops[i][1])); var c1: Color = ctx._a(C.col(stops[i + 1][1]))
		ctx.ci.draw_polygon(PackedVector2Array([Vector2(x, y0), Vector2(x + w, y0), Vector2(x + w, y1), Vector2(x, y1)]), PackedColorArray([c0, c0, c1, c1]))

## Horizontal gradient fill.
static func hgrad(ctx: Ctx, x: float, y: float, w: float, h: float, c0: Color, c1: Color) -> void:
	ctx._sync()
	ctx.ci.draw_polygon(PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)]), PackedColorArray([c0, c1, c1, c0]))

static func draw_backdrop(ctx: Ctx, theme: String, camx: float, camy: float, _t: int, def: Dictionary = {}) -> void:
	var set_name := String(def.get("bg", ""))
	if BG_SETS.has(set_name):
		var bs: Dictionary = BG_SETS[set_name]
		var sk: Array = bs.sky
		vgrad(ctx, 0, 0, C.VW, C.VH, [[0.0, sk[0]], [0.6, sk[1]], [1.0, sk[2]]])
		for L in bs.layers: _hires_layer(ctx, L, camx, camy)
		if bs.has("smoke"): draw_live_smoke(ctx, bs.smoke, bs.layers[0], camx, camy, _t)
		return
	var s: Array = SKY.get(theme, SKY.city)
	vgrad(ctx, 0, 0, C.VW, C.VH, [[0.0, s[0]], [0.6, s[1]], [1.0, s[2]]])
	if theme == "city":
		ctx.glow(300 - camx * 0.02, 40, C.magenta, 60, 0.4)
		ctx.glow(80 - camx * 0.02, 200, C.sodium, 90, 0.35)
	var ls := layers(theme)
	for i in 3:
		var L: Texture2D = ls[i]
		if L == null: continue
		var f: float = FACS[i]
		var ox := -fmod(camx * f, float(LW))
		if ox > 0: ox -= LW
		var oy := -minf(LH - C.VH, maxf(0.0, camy * f * 0.5 + (0.0 if i == 2 else 60.0)))
		ctx.image(L, roundf(ox), roundf(oy))
		ctx.image(L, roundf(ox + LW), roundf(oy))
		if i == 1: ctx.fill_rect(0, 0, C.VW, C.VH, Color(10 / 255.0, 5 / 255.0, 20 / 255.0, 0.25))

static func _dim(c) -> Color: return C.shade(c, -0.65)

static func draw_prop_dynamic(ctx: Ctx, p: Dictionary, t: int, ox: float, oy: float) -> void:
	var x: float = float(p.x) - ox; var y: float = float(p.y) - oy
	if x < -200 or x > C.VW + 200 or y < -200 or y > C.VH + 200: return
	var px := int(p.x)
	match String(p.type):
		"sign":
			if Signs.draw(ctx, p, x, y, t): return
			var flick := sin(t * 0.13 + px) > -0.92 and not ((t + px) % 211 < 6)
			var col := C.col(p.get("col", C.magenta))
			var sc := int(p.get("s", 1))
			var text := String(p.text)
			var w := text.length() * 4 * sc + 6
			var c := col if flick else _dim(col)
			if p.get("vertical", false):
				ctx.fill_rect(x - 2, y - 2, 5 * sc + 4, text.length() * 6 * sc + 4, "#0c0816")
				for i in text.length(): ctx.text(text[i], x, y + i * 6 * sc, c, sc, "left", null)
				if flick: ctx.glow(x + 2, y + text.length() * 3 * sc, col, 14 + text.length() * 2, 0.7)
			else:
				ctx.fill_rect(x - 3, y - 3, w, 5 * sc + 6, "#0c0816")
				ctx.fill_rect(x - 3, y - 3, w, 1, c); ctx.fill_rect(x - 3, y + 5 * sc + 2, w, 1)
				ctx.text(text, x, y, c, sc, "left", null)
				if flick: ctx.glow(x + w / 2.0, y + 3, col, maxf(18, w * 0.7), 0.55)
		"window":
			var cols: Array = p.get("cols", [C.magenta])
			var pw: float = p.w; var ph: float = p.h
			var pulse := 0.25 + 0.12 * sin(t * 0.03 + px * 0.1)
			ctx.glow(x + pw / 2, y + ph * 0.5, cols[0], maxf(pw, ph) * 0.8, pulse)
			var c2 = cols[1] if cols.size() > 1 else C.cyan
			ctx.poly_fill(PackedVector2Array([Vector2(x, y + ph), Vector2(x + pw, y + ph), Vector2(x + pw + 30, y + ph + 90), Vector2(x + 20, y + ph + 90)]), C.rgba(c2, 0.05))
		"rack":
			var h := int(p.get("h", 48))
			var yy := 4
			while yy < h - 3:
				var on := ((t >> 3) + yy * 7 + px) % 5
				if on < 2: ctx.fill_rect(x + 16, y - h + yy, 1, 1, [C.cyan, C.green, C.magenta][(yy + px) % 3])
				if on == 3: ctx.fill_rect(x + 5, y - h + yy, 1, 1, C.sodium)
				yy += 4
		"holo":
			var col := C.col(p.get("col", C.cyan))
			var pw: float = p.w; var ph: float = p.h
			var gl := (t + px) % 180 < 8
			ctx.fill_rect(x + (2 if gl else 0), y, pw, ph, C.rgba(col, 0.08 if gl else 0.16))
			ctx.fill_rect(x, y, pw, 1, C.rgba(col, 0.7)); ctx.fill_rect(x, y + ph - 1, pw, 1)
			var k := 0
			while k < ph:
				ctx.fill_rect(x, y + fmod(k + (t >> 1), ph), pw, 1, C.rgba(col, 0.06)); k += 3
			if p.get("text") != null: ctx.text(String(p.text), x + pw / 2, y + ph / 2 - 3, C.rgba(col, 0.9), 1, "center", null)
			if p.get("face", false):
				var cx := x + pw / 2; var cy := y + ph / 2
				var fc := C.rgba(col, 0.55)
				ctx.fill_rect(cx - 4, cy - 8, 8, 1, fc); ctx.fill_rect(cx - 5, cy - 7, 1, 9); ctx.fill_rect(cx + 4, cy - 7, 1, 9)
				ctx.fill_rect(cx - 3, cy - 3, 2, 1); ctx.fill_rect(cx + 1, cy - 3, 2, 1); ctx.fill_rect(cx - 1, cy, 2, 1); ctx.fill_rect(cx - 4, cy + 2, 8, 1)
				ctx.fill_rect(cx - 7, cy - 10, 14, 1)
			ctx.glow(x + pw / 2, y + ph / 2, col, maxf(pw, ph) * 0.8, 0.3)
		"lampPost":
			ctx.glow(x + 10, y - float(p.h) + 6, C.sodium, 40, 0.3)
		"glow":
			var a = p.get("a")
			ctx.glow(x, y, p.get("col", C.cyan), float(p.get("r", 30)), float(a) if a != null else 0.4 + 0.1 * sin(t * 0.05 + px))

# ------------------------------------------------------------------ room exit door frames
## Visible left/right exits get an open blast-door frame in profile (obj_door_frame: header, jamb with
## a light strip in the floor's colour, threshold), drawn over the baked tiles and under the entities.
const DOOR_TEX := "obj_door_frame"
const DOOR_W := 75; const DOOR_H := 190; const DOOR_HEAD := 26; const DOOR_FOOT := 20; const DOOR_OPEN := 144
const DOOR_ACCENT := {1: 0, 2: 1, 3: 0, 4: 2, 5: 3, 6: 4, 7: 5}
const DOOR_COLS := ["#3ad8ff", "#ffb050", "#4ab0ff", "#e8b850", "#ff4aa0", "#ff4a4a"]

## Openings in the outer side walls: [{side -1|1, y0 top px, y1 floor px, inner x of the wall face}].
static func find_exits(r) -> Array:
	var out := []
	for side in [-1, 1]:
		var cx: int = 0 if side < 0 else r.tw - 1
		var ty := 1
		while ty < r.th - 1:
			if r.solid(cx, ty) or not r.solid(cx, ty - 1):
				ty += 1; continue
			var t0 := ty
			while ty < r.th and not r.solid(cx, ty): ty += 1
			if ty >= r.th or ty - t0 > 6: continue      # no floor under it, or not a doorway
			# A breakable passage is a hole in the wall, even after it opens.
			var concealed := false
			for door in r.doors:
				if door.get("hidden", false) and door.side == ("L" if side < 0 else "R") and int(door.idx) == t0 / C.SCR_TH:
					concealed = true
					break
			if concealed: continue
			var wt := 0
			while wt < 4:
				var c: int = cx - side * wt
				if c < 0 or c >= r.tw or not r.solid(c, t0 - 1): break
				wt += 1
			var inner: float = wt * C.TS if side < 0 else r.pw - wt * C.TS
			out.push_back({"side": side, "y0": float(t0 * C.TS), "y1": float(ty * C.TS), "inner": inner})
	return out

static func draw_exits(ctx: Ctx, exits: Array, floor_n: int, camx: float, camy: float) -> void:
	var tex: Texture2D = tex(DOOR_TEX)
	if tex == null: return
	var v: int = DOOR_ACCENT.get(floor_n, 0)
	var px := float(C.PX)
	var w := DOOR_W / px
	for e in exits:
		var side: int = e.side
		var row := 0 if side < 0 else 1
		var x0: float = (float(e.inner) + 6.0 - w) if side < 0 else (float(e.inner) - 6.0)
		var sx := roundf(x0 - camx); var top := float(e.y0) - camy; var bot := float(e.y1) - camy
		if sx > C.VW or sx + w < 0 or bot + 8 < 0 or top - 10 > C.VH: continue
		var u := float(v * DOOR_W)
		var vy := float(row * DOOR_H)
		var head := DOOR_HEAD / px; var foot := DOOR_FOOT / px
		# header, stretched opening, threshold
		ctx.image_region(tex, Rect2(u, vy, DOOR_W, DOOR_HEAD), Rect2(sx, top - head, w, head))
		ctx.image_region(tex, Rect2(u, vy + DOOR_HEAD, DOOR_W, DOOR_OPEN), Rect2(sx, top, w, bot - top))
		ctx.image_region(tex, Rect2(u, vy + DOOR_HEAD + DOOR_OPEN, DOOR_W, DOOR_FOOT), Rect2(sx, bot, w, foot))
		# the jamb's light strip spills a little colour onto the wall
		var lx := sx + (21.5 if side < 0 else w - 21.5)
		ctx.glow(lx, (top + bot) / 2.0, Color(DOOR_COLS[v]), (bot - top) * 0.45, 0.22)
