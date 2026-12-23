class_name SvcLift
## Staff service lift: the hub that ties the tower's floors together.
## One station per floor (an Ents.SvcLiftDoor "svclift" ent next to the floor's save point). Standing at a
## station registers its floor (flag "svc_<n>"). UP opens the floor panel; picking a registered floor rides the
## lift there (a short shaft ride, not an instant warp) and Tobin steps out of that floor's station.
## The Sim Floor (3) has no station: it was a one-time dream.

## [floor number, panel name, station room]
const FLOORS := [
	[1, "LOWER TOWER", "relay"],
	[2, "HARVEST LEVELS", "f2_lockers"],
	[4, "ARCHIVES", "f4_reading"],
	[5, "EXECUTIVE LEVELS", "f5_pool"],
	[6, "BRAIN CORE", "f6_checkpoint"],
	[7, "SUMMIT", "f7_landing"],
]
const RIDE_T := 84          # whole ride, frames
const RIDE_CUES := {0: "svc_door", 14: "lift_depart", 49: "lift_stop", 58: "lift_chime", 72: "svc_door"}
const LOAD_AT := 42         # room swap happens behind the ride overlay
const ART := "obj_svc_lift"
const ART_W := 97           # one frame of the atlas, 3x density
const ART_H := 195
const DOOR := [24, 48, 73, 188]   # door rect inside a frame (art px)
const SEAM := 49

static func registered(g, n: int) -> bool:
	return g.flags.get("svc_%d" % n, false)

static func station_room(n: int) -> String:
	for f in FLOORS:
		if int(f[0]) == n: return String(f[2])
	return ""

# ------------------------------------------------------------------ panel
static func open_menu(g, from: int) -> void:
	var cur := 0
	for i in FLOORS.size():
		if int(FLOORS[i][0]) == from: cur = i
	g.svc = {"from": from, "cur": cur, "t": 0}
	g.audio.sfx("menu")

static func update_menu(g, inp) -> void:
	var m: Dictionary = g.svc
	m.t += 1
	if inp.pressed.up or inp.pressed.down:
		var d := -1 if inp.pressed.up else 1
		m.cur = (int(m.cur) + d + FLOORS.size()) % FLOORS.size()
		g.audio.sfx("menu")
	elif inp.pressed.back or inp.pressed.pause:
		g.svc = null; g.audio.sfx("menu"); inp.clear()
	elif (inp.pressed.confirm or inp.pressed.attack or inp.pressed.jump) and m.t > 6:
		var f: Array = FLOORS[int(m.cur)]
		var n := int(f[0])
		if n == int(m.from):
			g.fx.toast("YOU ARE ON THIS FLOOR.", C.cyan); g.audio.sfx("deny")
		elif not registered(g, n):
			g.fx.toast("NO STATION REGISTERED ON FLOOR %d YET." % n, Color("#7f8fb0")); g.audio.sfx("deny")
		else:
			g.svc = null; inp.clear()
			start_ride(g, int(m.from), n)

static func draw_menu(ctx: Ctx, g) -> void:
	var m: Dictionary = g.svc
	var w := 196.0; var h := 30.0 + FLOORS.size() * 17.0
	var x := roundf((C.VW - w) / 2.0); var y := roundf((C.VH - h) / 2.0) - 6
	ctx.fill_rect(0, 0, C.VW, C.VH, Color(0, 0, 0, 0.45))
	ctx.fill_rect(x - 2, y - 2, w + 4, h + 4, "#05070d")
	ctx.fill_rect(x, y, w, h, "#0d1220")
	ctx.fill_rect(x, y, w, 1, "#59627e"); ctx.fill_rect(x, y + h - 1, w, 1, "#2a3042")
	ctx.fill_rect(x, y, 1, h, "#59627e"); ctx.fill_rect(x + w - 1, y, 1, h, "#2a3042")
	ctx.fill_rect(x + 3, y + 3, w - 6, 13, "#161d30")
	ctx.text("STAFF SERVICE LIFT", x + 8, y + 6, "#c8a46a", 1)
	ctx.text("UP/DOWN  CONFIRM  BACK", x + w - 8, y + 6, "#59627e", 1, "right")
	for i in FLOORS.size():
		var f: Array = FLOORS[i]
		var n := int(f[0])
		var yy := y + 22 + i * 17
		var sel := i == int(m.cur)
		var here := n == int(m.from)
		var ok := registered(g, n)
		if sel:
			ctx.fill_rect(x + 4, yy - 3, w - 8, 15, "#1b3442")
			ctx.fill_rect(x + 4, yy - 3, 2, 15, C.cyan)
		# floor number in a small lit badge
		ctx.fill_rect(x + 10, yy - 1, 13, 11, "#05070d")
		ctx.text(str(n), x + 16.5, yy + 1, C.cyan if ok else Color("#3a4560"), 1, "center")
		var name := String(f[1]) if ok else "- - - - - -"
		var col: Color = Color("#e8f6ff") if (sel and ok) else (Color("#9fb4cc") if ok else Color("#3a4560"))
		ctx.text(name, x + 30, yy + 1, col, 1)
		if here: ctx.text("YOU ARE HERE", x + w - 10, yy + 1, "#c8a46a", 1, "right")
		elif not ok: ctx.text("NO STATION", x + w - 10, yy + 1, "#3a4560", 1, "right")

# ------------------------------------------------------------------- ride
static func start_ride(g, from: int, to: int) -> void:
	g.audio.sfx(RIDE_CUES[0])
	g.transition = {"t": 0, "kind": "svc", "from": from, "to": to, "room_id": station_room(to)}

static func update_ride(g) -> void:
	var tr = g.transition
	tr.t += 1
	if RIDE_CUES.has(tr.t): g.audio.sfx(RIDE_CUES[tr.t])
	if tr.t == LOAD_AT:
		var rid := String(tr.room_id)
		var def := Room.get_def(rid)
		var at := Vector2(12 * C.TS, 11 * C.TS)
		for e in def.ents:
			if e.type == "svclift": at = Vector2(float(e.x) * C.TS, float(e.y) * C.TS)
		g.load_room(rid, at.x, at.y, 1)
		var p = g.player
		p.state = "stand"; p.vx = 0; p.vy = 0; p.inv = 30; p.attack = null
		p.last_safe = Vector2(p.x, p.y)
		for e in g.ents:
			if e is Ents.SvcLiftDoor: e.open = 1.0; e.arrived = 90
	if tr.t >= RIDE_T: g.transition = null

## Black-out amount for the ride (the ride overlay draws inside the black).
static func ride_fade(t: int) -> float:
	if t < 12: return t / 12.0
	if t > RIDE_T - 12: return (RIDE_T - t) / 12.0
	return 1.0

## The ride itself: the glass cab climbing the outside of the tower at night. The skyline sinks (or rises)
## behind, the facade and its rails stream past, rain cuts across, and a counter ticks through the floors.
const SKY := "ride_sky"; const FACADE := "ride_facade"; const CAB := "ride_cab"
const CAB_W := 60.0; const CAB_H := 101.0; const CAB_FLOOR := 75.8; const RAIL_X := 145.0

static func _img(ctx: Ctx, tex: Texture2D, x: float, y: float, a: float) -> void:
	if tex == null: return
	var w := tex.get_width() / float(C.PX); var h := tex.get_height() / float(C.PX)
	ctx.image_region(tex, Rect2(0, 0, tex.get_width(), tex.get_height()), Rect2(roundf(x * C.PX) / C.PX, roundf(y * C.PX) / C.PX, w, h), a)

static func draw_ride(ctx: Ctx, g) -> void:
	var tr = g.transition
	var t: int = tr.t
	var a := clampf(minf((t - 8) / 8.0, (RIDE_T - 6 - t) / 8.0), 0, 1)
	if a <= 0: return
	var from := int(tr.from); var to := int(tr.to)
	var up := to > from
	var dirv := 1.0 if up else -1.0
	var u := clampf((t - 12.0) / float(RIDE_T - 28), 0, 1)
	var e := u * u * (3.0 - 2.0 * u)         # eased travel
	var sp := sin(u * PI)                    # speed: 0 -> 1 -> 0
	# skyline: sinks as the cab climbs
	var sky: Texture2D = Art.tex(SKY)
	var sy := lerpf(-24.0, 0.0, e) if up else lerpf(0.0, -24.0, e)
	_img(ctx, sky, -48.0 - e * 18.0, sy, a)
	# the tower face with the lift rails, streaming past
	var fac: Texture2D = Art.tex(FACADE)
	var bob := sin(g.time * 0.9) * 0.4 * sp
	if fac != null:
		var fh := fac.get_height() / float(C.PX)
		var off := fposmod(e * 520.0 * dirv + 40.0, fh)
		var yy := off - fh
		while yy < C.VH:
			_img(ctx, fac, 0, yy, a)
			yy += fh
		# the tower edge: a cold rim of light, then shadow falling off it
		ctx.fill_rect(169, 0, 1, C.VH, C.rgba(Color("#78e6ff"), 0.18 * a))
		ctx.fill_rect(170, 0, 6, C.VH, C.rgba(Color("#04060c"), 0.35 * a))
	# the cab
	var cab: Texture2D = Art.tex(CAB)
	var cx := RAIL_X; var top := roundf(C.VH / 2.0 - CAB_H / 2.0 + 4.0 + bob)
	var x0 := cx - CAB_W / 2.0
	ctx.glow(cx, top + 30, Color("#bff6ff"), 70, 0.16 * a)
	_img(ctx, cab, x0, top, a)
	var p = g.player
	if p != null and a > 0.5 and t != LOAD_AT:
		var fy := top + CAB_FLOOR
		p.draw(ctx, Vector2(p.x - cx, p.y - fy))
	# the glass front: a faint cold tint and two sheens that slide as the floors pass
	var ix0 := x0 + 12.0; var ix1 := x0 + 48.0; var iy0 := top + 21.0; var iy1 := top + CAB_FLOOR
	ctx.fill_rect(ix0, iy0, ix1 - ix0, iy1 - iy0, C.rgba(Color("#9adfff"), 0.07 * a))
	var sh := fposmod(e * 140.0 * dirv, 90.0) - 30.0
	for k in [[0.0, 3.0, 0.10], [14.0, 1.0, 0.16]]:
		var yb: float = iy0 + sh + float(k[0])
		var yy2 := iy0
		while yy2 < iy1:
			var xx := ix0 + (yy2 - yb) * 0.6
			if xx >= ix0 and xx + float(k[1]) <= ix1:
				ctx.fill_rect(roundf(xx), yy2, k[1], 1, C.rgba(Color.WHITE, float(k[2]) * a))
			yy2 += 1.0
	# rain: thin streaks, swept down harder while the cab is moving
	for i in 46:
		var rx := fposmod(i * 97.3 - g.time * 0.8, C.VW + 20) - 10
		var ry := fposmod(i * 53.7 + g.time * (4.5 + sp * 5.0 * dirv), C.VH + 20) - 10
		var ln := 5.0 + sp * 5.0
		ctx.line(rx, ry, rx - 1.5, ry + ln, C.rgba(Color("#9cc4dc"), (0.12 + 0.1 * (i % 3)) * a), 1.0)
	# soft top and bottom shade
	for k in 6:
		ctx.fill_rect(0, k * 3, C.VW, 3, C.rgba(Color("#02040a"), (0.42 - k * 0.07) * a))
		ctx.fill_rect(0, C.VH - (k + 1) * 3, C.VW, 3, C.rgba(Color("#02040a"), (0.42 - k * 0.07) * a))
	# floor readout, top right: a slim panel in the lift's own style
	var shown := from + int(round((to - from) * e))
	if shown == 3: shown = 4 if up else 2      # the Sim Floor has no stop
	var name := ""
	for f in FLOORS:
		if int(f[0]) == to: name = String(f[1])
	var px := C.VW - 132.0; var py := 22.0
	ctx.fill_rect(px, py, 112, 44, C.rgba(Color("#05070d"), 0.88 * a))
	ctx.fill_rect(px, py, 112, 1, C.rgba(Color("#59627e"), a))
	ctx.fill_rect(px, py + 43, 112, 1, C.rgba(Color("#1a1e2c"), a))
	ctx.fill_rect(px, py, 2, 44, C.rgba(C.cyan, a))
	ctx.text("SERVICE LIFT", px + 8, py + 5, C.rgba(Color("#c8a46a"), a), 1)
	ctx.text("UP" if up else "DOWN", px + 104, py + 5, C.rgba(Color("#59627e"), a), 1, "right")
	ctx.text("%d" % shown, px + 8, py + 17, C.rgba(C.cyan, a), 2)
	var blink: bool = (g.time >> 3) % 2 == 0
	var ay := py + 22.0
	for r in 4:
		var wd := (r + 1) * 2.0 if up else (4 - r) * 2.0
		if blink or sp < 0.05: ctx.fill_rect(px + 34 - wd / 2.0, ay + r, wd, 1, C.rgba(C.cyan, 0.9 * a))
	ctx.text(name, px + 44, py + 21, C.rgba(Color("#e6eef8"), a), 1)
	ctx.fill_rect(px + 8, py + 35, 96 * e if up else 96 * (1.0 - e), 2, C.rgba(C.cyan, 0.7 * a))
	ctx.fill_rect(px + 8, py + 35, 96, 2, C.rgba(Color("#1a2238"), 0.5 * a))
