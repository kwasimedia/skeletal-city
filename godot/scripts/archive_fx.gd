class_name ArchiveFX
## Floor 4 (the Archives) systems that sit on top of the game loop:
##  - Signal Scan: the rebooted augment lights up hidden walls, unread records, items and enemy weak points.
##  - Augment whispers: one line per Archives room as the harvest speeds up (it replaces a clock).
##  - The city through the windows: pods, intake queues, ad blimps and districts going dark, worse in each room
##    with a window and worse again as Tobin gets further in (room "city" level vs. story progress).

const SCAN_COST := 6
const SCAN_LEN := 300
const SCAN_CD := 90
const BLUE := Color("#4ab0ff")
const ICE := Color("#c8e6ff")

const WHISPERS := {
	"f4_gallery": "Pods docking every nine seconds. That's new.",
	"f4_stacks": "District 9 intake was just made mandatory.",
	"f4_reading": "The ad network switched over. Look outside.",
	"f4_legacy": "Throughput up a hundred and twenty percent. They've stopped screening people.",
	"f4_coldvault": "Districts 4 through 7 just went dark. Their people are in the queue.",
	"f4_consent": "The line outside the tower is eleven blocks long now.",
	"f4_continuity": "Intake at three hundred percent. Whatever's running this knows you're here.",
}

# ------------------------------------------------------------------ hooks called by game.gd
static func on_room(g) -> void:
	g.room_t = 0
	g.scan = {}
	var id := String(g.room.def.id)
	if WHISPERS.has(id) and not g.flags.get("wh_" + id, false) and g.flags.get("f4_awake", false):
		g.whisper = {"text": WHISPERS[id], "t": -60, "flag": "wh_" + id}

static func update(g, inp) -> void:
	g.room_t += 1
	if g.room.id == "f2_observation" and g.room_t in [84,104,124] and not g.flags.get("lore_zero",false):
		g.audio.sfx("clunk")
	if g.whisper != null:
		g.whisper.t += 1
		if g.whisper.t == 0:
			g.flags[g.whisper.flag] = true; g.audio.sfx("menu")
		if g.whisper.t > 300: g.whisper = null
	if g.scan_cd > 0: g.scan_cd -= 1
	if not g.scan.is_empty():
		g.scan.t += 1
		if g.scan.t > SCAN_LEN: g.scan = {}; g.scan_cd = SCAN_CD
	if inp.pressed.get("scan", false) and g.seq == null and g.transition == null:
		try_scan(g)

static func try_scan(g) -> bool:
	if not g.stats.get("scan", false): return false
	if not g.scan.is_empty() or g.scan_cd > 0:
		return false
	if int(g.stats.mp) < SCAN_COST:
		g.fx.toast("NOT ENOUGH MP TO SCAN", BLUE); g.audio.sfx("tink"); return false
	g.stats.mp = int(g.stats.mp) - SCAN_COST
	g.scan = {"t": 0, "x": g.player.x, "y": g.player.y - 20}
	g.audio.sfx("emp")
	return true

static func unlock_scan(g) -> void:
	g.stats["scan"] = true
	g.flags["got_scan"] = true
	g.fx.flash = 16; g.fx.flash_col = BLUE
	g.audio.sfx("relic")
	g.fx.show_banner("SIGNAL SCAN", "R / RIGHT STICK: SHOW HIDDEN WALLS, RECORDS AND WEAK POINTS", BLUE, 260)

## Everything the scan can show in this room: [{"x", "y", "label", "kind", "box"?}] in room px.
static func targets(g) -> Array:
	var out: Array = []
	for e in g.ents:
		if e.dead: continue
		if e is Ents.LedgerDoor and not g.flags.get("ledger_open",false):
			out.push_back({"x":e.px,"y":e.py-24,"label":"OVERRIDE READER","kind":"record","box":C.box(e.px-14,e.py-36,24,36)})
		elif e is Ents.BreakWall:
			out.push_back({"x": e.px + e.w / 2.0, "y": e.py + e.h / 2.0, "label": "HOLLOW WALL", "kind": "wall", "box": e.box()})
		elif e is Ents.Trigger and e.interact and not e.hidden(g):
			var f = e.o.get("flag")
			var read: bool = f != null and g.flags.get(String(f), false)
			var lbl := "TALK" if e.label == "TALK" else ("READ" if read else "RECORD")
			out.push_back({"x": e.px + e.w / 2.0, "y": e.py + e.h - 34.0, "label": lbl, "kind": "read" if read else "record"})
		elif e is Ents.Npc and e.gv("talk") != null and not e.hidden(g):
			out.push_back({"x": e.x, "y": e.y - 30.0, "label": "TALK", "kind": "record"})
		elif e.is_pickup:
			out.push_back({"x": e.x, "y": e.y - 4.0, "label": "ITEM", "kind": "item"})
	for e in g.enemies:
		var u = e.spec.get("unique") if not e.dead else null
		if u is Dictionary and not g.flags.get(String(u.get("flag", "")), false):
			out.push_back({"x": e.x, "y": e.y - 44.0, "label": "CARRIER", "kind": "item"})
		if e.dead or not e.has_method("scan_points"): continue
		for sp in e.scan_points():
			out.push_back({"x": sp[0].x, "y": sp[0].y, "label": String(sp[1]), "kind": "weak"})
	return out

# ------------------------------------------------------------------ drawing
const SIGNAL := Color("#38f5ff")

static func _sweep(ctx: Ctx, origin: Vector2, cam: Vector2, radius: float, t: int) -> void:
	var a := 1.0 - smoothstep(42.0, 76.0, float(t))
	var burst := 1.0 - smoothstep(0.0, 17.0, float(t))
	ctx.glow(origin.x, origin.y, SIGNAL, 38, burst * 0.74)
	if burst > 0:
		var w := 55.0 * burst
		ctx.fill_rect(origin.x - w, origin.y, w * 2, 0.6, C.rgba(ICE, burst))
	if radius < 1: return
	# Sample a grid fixed to the room, not the camera. Only the band behind
	# the front lights up, leaving clear space for the target readouts.
	for row in range(floori(cam.y / 16), ceili((cam.y + C.VH) / 16)):
		for col in range(floori(cam.x / 16), ceili((cam.x + C.VW) / 16)):
			var pos := Vector2(col * 16, row * 16) - cam
			var behind := radius - pos.distance_to(origin)
			if behind < 0 or behind > 86: continue
			var power := a * (1.0 - behind / 86.0)
			var ink := C.rgba(SIGNAL, 0.22 * power)
			ctx.line(pos.x - 8, pos.y, pos.x + 8, pos.y, ink)
			ctx.line(pos.x, pos.y - 8, pos.x, pos.y + 8, ink)
			ctx.fill_rect(pos.x - 0.5, pos.y - 0.5, 1, 1, C.rgba(ICE, power * 0.8))
			if (col * 7 + row * 11) % 9 == 0:
				ctx.fill_rect(pos.x, pos.y, 16, 16, C.rgba(BLUE, power * 0.18))
	# The glow call above syncs the canvas transform for these subpixel arcs.
	var steps := clampi(ceili(radius), 32, 180)
	for band in [[20.0, 0.07], [9.0, 0.15], [4.0, 0.36], [1.6, 0.94]]:
		ctx.ci.draw_arc(origin, radius, 0, TAU, steps, C.rgba(SIGNAL, a * band[1]), band[0])
	ctx.ci.draw_arc(origin, radius, 0, TAU, steps, C.rgba(Color.WHITE, a), 0.65)
	if radius < 16: return
	# Segmented telemetry band with counter-rotating blue and violet traces.
	for i in 12:
		var angle := TAU * i / 12 + t * 0.012
		var ink := SIGNAL if i % 3 else Color("#bd8bff")
		ctx.ci.draw_arc(origin, radius - 7, angle, angle + 0.38, 16, C.rgba(ink, a * 0.83), 1.1)
		ctx.ci.draw_arc(origin, radius - 14, -angle, -angle + 0.16, 10, C.rgba(BLUE, a * 0.75), 2.0)
		for j in 4:
			var dir := Vector2.from_angle(angle + j * 0.088)
			ctx.ci.draw_line(origin + dir * (radius - 6), origin + dir * (radius - (1 if j == 0 else 4)), C.rgba(ICE, a * 0.85), 0.65)

static func draw_scan(ctx: Ctx, g, cam: Vector2) -> void:
	if g.scan.is_empty(): return
	var t: int = g.scan.t
	var rad := t * 6.0
	var fade: float = 1.0 if t < SCAN_LEN - 40 else (SCAN_LEN - t) / 40.0
	var ox: float = g.scan.x - cam.x; var oy: float = g.scan.y - cam.y
	if t < 76: _sweep(ctx, Vector2(ox, oy), cam, rad, t)
	# faint scanlines over the whole view while it runs
	var y := float((t * 2) % 6)
	while y < C.VH:
		ctx.fill_rect(0, y, C.VW, 1, C.rgba(BLUE, 0.035 * fade))
		y += 6
	for tg in targets(g):
		var d := Vector2(tg.x, tg.y).distance_to(Vector2(g.scan.x, g.scan.y))
		if d > rad: continue
		var k := minf(1.0, (rad - d) / 18.0) * fade
		var lock := 1.0 - smoothstep(0.0, 84.0, rad - d)
		var sx: float = tg.x - cam.x; var sy: float = tg.y - cam.y
		if sx < -24 or sx > C.VW + 24 or sy < -32 or sy > C.VH + 32: continue
		var col: Color = SIGNAL
		match String(tg.kind):
			"weak": col = Color("#ff5a6a")
			"item": col = Color("#7dffb0")
			"read": col = Color("#5a7a96")
		var pul := 0.6 + 0.4 * sin(t * 0.2)
		if lock > 0:
			ctx.glow(sx, sy, col, 26, 0.6 * k * lock)
			var span := 9.0 + lock * 12.0
			_bracket(ctx, sx - span, sy - span, span * 2, span * 2, C.rgba(ICE, k * lock))
		if tg.has("box"):
			var b: Dictionary = tg.box
			var bx: float = b.x - cam.x; var by: float = b.y - cam.y
			ctx.fill_rect(bx, by, b.w, b.h, C.rgba(col, 0.12 * k * pul))
			var sweep_y := fposmod((rad - d) * 0.17, b.h)
			ctx.fill_rect(bx, by + sweep_y, b.w, 1, C.rgba(col, 0.75 * k))
			_bracket(ctx, bx - 1, by - 1, b.w + 2, b.h + 2, C.rgba(col, 0.85 * k))
		elif tg.kind == "weak":
			var r := 6.0 + 1.5 * sin(t * 0.25)
			ctx.circle(sx, sy, r, C.rgba(col, 0.8 * k), false, 1.0)
			ctx.fill_rect(sx - r - 3, sy, 3, 1, C.rgba(col, 0.8 * k)); ctx.fill_rect(sx + r + 1, sy, 3, 1, C.rgba(col, 0.8 * k))
			ctx.fill_rect(sx, sy - r - 3, 1, 3, C.rgba(col, 0.8 * k)); ctx.fill_rect(sx, sy + r + 1, 1, 3, C.rgba(col, 0.8 * k))
		else:
			_bracket(ctx, sx - 6, sy - 6, 12, 12, C.rgba(col, 0.85 * k))
			ctx.glow(sx, sy, col, 10, 0.35 * k * pul)
		var ly := sy - 12.0
		if tg.has("box"): ly = float(tg.box.y) - cam.y - 8.0
		# keep the label on screen and clear of the HUD / augment bar
		var hw := PixelFont.width(String(tg.label)) / 2.0 + 3.0
		var lx := clampf(sx, hw, C.VW - hw)
		if ly < 50.0 and not tg.has("box"): ly = sy + 12.0   # too close to the HUD: label under the target
		ly = clampf(ly, 50.0, C.VH - 30.0)
		ctx.fill_rect(lx - hw, ly - 2, hw * 2, 9, Color(0.01, 0.04, 0.10, 0.85 * k))
		ctx.fill_rect(lx - hw, ly - 2, 1, 9, C.rgba(col, k))
		ctx.text(String(tg.label), lx, ly, C.rgba(col, 0.95 * k), 1, "center")

static func _bracket(ctx: Ctx, x: float, y: float, w: float, h: float, col: Color) -> void:
	var L := minf(5.0, minf(w, h) * 0.4)
	x = roundf(x); y = roundf(y); w = roundf(w); h = roundf(h)
	ctx.fill_rect(x, y, L, 1, col); ctx.fill_rect(x, y, 1, L, col)
	ctx.fill_rect(x + w - L, y, L, 1, col); ctx.fill_rect(x + w - 1, y, 1, L, col)
	ctx.fill_rect(x, y + h - 1, L, 1, col); ctx.fill_rect(x, y + h - L, 1, L, col)
	ctx.fill_rect(x + w - L, y + h - 1, L, 1, col); ctx.fill_rect(x + w - 1, y + h - L, 1, L, col)

## The augment's whisper bar and the SCAN readout under the HUD.
static func draw_hud(ctx: Ctx, g) -> void:
	if g.stats.get("scan", false) and g.state == "play":
		var on: bool = not g.scan.is_empty()
		var ready: bool = not on and g.scan_cd <= 0 and int(g.stats.mp) >= SCAN_COST
		var c: Color = ICE if on else (BLUE if ready else Color("#2f4a66"))
		var x: float = 158.0 if g.stats.get("djump", false) else 128.0
		ctx.text("SCAN", x, 24, c)
		if on: ctx.fill_rect(x, 31, 16.0 * (1.0 - float(g.scan.t) / SCAN_LEN), 1, c)
	if g.whisper == null or g.whisper.t < 0: return
	var t: int = g.whisper.t
	var s: String = g.whisper.text
	var n := mini(s.length(), int(t * 0.9))
	var a: float = 1.0 if t < 260 else (300 - t) / 40.0
	var w := float(PixelFont.width(s)) + 50.0
	var x0 := roundf((C.VW - w) / 2.0); var y0 := 38.0
	ctx.fill_rect(x0, y0, w, 13, Color(0.02, 0.05, 0.1, 0.78 * a))
	ctx.fill_rect(x0, y0, 2, 13, C.rgba(BLUE, a))
	ctx.text("NORCANA" if g.flags.get("augment_named", false) else "AUGMENT", x0 + 5, y0 + 4, C.rgba(BLUE, a))
	var jx: float = 0.0
	if (t / 3) % 37 == 0: jx = 1.0
	ctx.text(s.substr(0, n), x0 + 44 + jx, y0 + 4, C.rgba(ICE, a))

# ------------------------------------------------------------------ the city through the windows
## Districts on the f4_city layer (layer px; the layer is 600 x 150 and tiles), in the order they go dark.
const DISTRICTS := [[360.0, 450.0], [20.0, 110.0], [470.0, 560.0], [130.0, 230.0]]
const BLIMP_TEXT := ["YOUR FUTURE STARTS HERE", "YOUR FUTURE STARTS HERE", "ONBOARDING NOW REQUIRED", "ONBOARDING NOW REQUIRED", "ALL RESIDENTS REPORT FOR ONBOARDING"]

static func city_level(g) -> int:
	var lv := int(g.room.def.get("city", 0))
	if lv <= 0: return 0
	var stage := 1
	if g.flags.get("wh_f4_reading", false): stage = 2
	if g.flags.get("custodian_dead", false): stage = 3
	if g.flags.get("proxy_dead", false): stage = 4
	return clampi(maxi(lv, stage), 1, 4)

static func draw_city(ctx: Ctx, g, camx: float, camy: float) -> void:
	var lv := city_level(g)
	if lv <= 0: return
	var f := 0.08
	var lx0 := -fmod(camx * f, 600.0)
	if lx0 > 0: lx0 -= 600.0
	var ly0 := 40.0 - camy * f * 0.5
	var t: int = g.time
	var rt: int = g.room_t
	var x := lx0
	while x < C.VW:
		_city_tile(ctx, x, ly0, lv, t, rt)
		x += 600.0

static func _city_tile(ctx: Ctx, ox: float, oy: float, lv: int, t: int, rt: int) -> void:
	# districts going dark: the newest one for this level flickers out a moment after Tobin walks in
	var dark := 0
	match lv:
		2: dark = 1
		3: dark = 3
		4: dark = 4
	for i in dark:
		var d: Array = DISTRICTS[i]
		var a := 0.72
		if i == dark - 1 and rt < 150:
			if rt < 90: a = 0.0
			elif rt < 130: a = 0.72 if (rt / 4) % 3 == 0 else 0.15
		if a <= 0.0: continue
		var x0: float = ox + d[0]; var x1: float = ox + d[1]
		ctx.fill_rect(x0, oy + 30, x1 - x0, 120, Color(0.01, 0.015, 0.035, a))
		# a few emergency lights left on
		for k in 4:
			var px := x0 + fmod(k * 23.7 + d[0], x1 - x0)
			if (t / 40 + k) % 5 != 0: ctx.fill_rect(roundf(px), roundf(oy + 70 + k * 17), 1, 1, Color(1.0, 0.3, 0.3, 0.7 * a))
	# the intake queue: lights crawling along the two avenues toward the tower
	var q: int = [0, 26, 48, 70, 90][lv]
	for k in q:
		var u := fmod(k / float(q) + t * 0.0004, 1.0)
		var p1 := Vector2(ox + 20 + u * 170, oy + 98 + u * 50)
		var p2 := Vector2(ox + 590 - u * 160, oy + 98 + u * 50)
		var qc := Color(1.0, 0.72, 0.35, 0.75)
		ctx.fill_rect(roundf(p1.x), roundf(p1.y), 1, 1, qc)
		ctx.fill_rect(roundf(p2.x), roundf(p2.y), 1, 1, qc)
	# transport pods streaming up into the tower (above the window, toward the viewer)
	var n: int = [0, 10, 22, 36, 52][lv]
	for k in n:
		var seed := float(k) * 97.31
		var per := 240.0 - lv * 30.0
		var u := fmod(t / per + fmod(seed, 1.0) + k * 0.137, 1.0)
		var sx := ox + fmod(seed * 3.7, 560.0) + 20.0
		var start := Vector2(sx, oy + 120)
		var end := Vector2(300.0 + ox + (sx - ox - 300.0) * 0.35, oy - 30)
		var p := start.lerp(end, u)
		var dir := (end - start).normalized()
		var col: Color = ICE if (k % 7 != 0 or lv < 3) else Color(1.0, 0.45, 0.45)
		ctx.fill_rect(roundf(p.x), roundf(p.y), 2, 1, C.rgba(col, 0.9))
		ctx.fill_rect(roundf(p.x - dir.x * 3), roundf(p.y - dir.y * 3), 1, 1, C.rgba(col, 0.4))
	# one ad blimp towing a lit banner
	var bx := ox + fmod(t * 0.06, 700.0) - 60.0
	var by := oy + 22
	ctx.circle(bx, by, 5, Color("#0c1220"))
	ctx.fill_rect(bx - 12, by - 4, 24, 8, Color("#0c1220"))
	ctx.circle(bx + 12, by, 4, Color("#0c1220"))
	ctx.circle(bx - 12, by, 4, Color("#0c1220"))
	ctx.fill_rect(bx - 4, by + 4, 8, 2, Color("#1a2438"))
	ctx.fill_rect(bx + 15, by - 1, 1, 1, Color(1, 0.3, 0.3, 0.8 if (t / 20) % 2 else 0.2))
	var txt: String = BLIMP_TEXT[lv]
	var tw := float(PixelFont.width(txt)) + 6.0
	var bc: Color = Color("#4ab0ff") if lv <= 1 else (Color("#ffb347") if lv <= 3 else Color("#ff4a5a"))
	ctx.line(bx - 16, by, bx - 22, by, Color("#3a4458"), 1.0)
	ctx.fill_rect(bx - 22 - tw, by - 4, tw, 8, Color(0.02, 0.03, 0.06, 0.9))
	ctx.fill_rect(bx - 22 - tw, by - 4, tw, 1, C.rgba(bc, 0.5))
	ctx.text(txt, bx - 22 - tw + 3, by - 2, C.rgba(bc, 0.95 if (t / 90) % 8 != 0 else 0.5))
