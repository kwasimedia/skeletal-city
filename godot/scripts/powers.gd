class_name Powers
## Movement powers (Kwasi, Dec 15): one per floor, each dropped by that floor's sub-boss, each opening
## side areas on the floors below. stats[<id>] = true once collected (player.gd reads them).
## "boss" is the sub-boss flag; "room" is its arena, where the core waits again for saves made after that fight.

const ORDER := ["slide", "grapple", "magboots", "phase", "updraft"]
const POWERS := {
	"slide": {"name": "POD SLIDE", "hint": "DOWN + JUMP TO SLIDE. FITS THROUGH CRAWLSPACES AND UNDER SHOTS.",
		"col": "#ffb050", "boss": "warden_dead", "room": "f2_podbay", "at": [24.0, 9.0]},
	"grapple": {"name": "GRAPPLE LINE", "hint": "ATTACK IN THE AIR NEAR A CEILING RING TO REEL UP. JUMP TO SPRING OFF.",
		"col": "#4ae0ff", "boss": "custodian_dead", "room": "f4_coldvault", "at": [26.0, 9.0]},
	"magboots": {"name": "MAG BOOTS", "hint": "PUSH INTO A WALL IN THE AIR TO GRIP IT. JUMP TO KICK OFF.",
		"col": "#9ad0ff", "boss": "detail_dead", "room": "f5_security", "at": [24.0, 9.0]},
	"phase": {"name": "PHASE SHIFT", "hint": "YOUR DASH PASSES THROUGH LASER FENCES AND SHOTS.",
		"col": "#d080ff", "boss": "caretaker_dead", "room": "f6_nursery", "at": [12.0, 9.0]},
	"updraft": {"name": "UPDRAFT THRUSTER", "hint": "JUMP A THIRD TIME IN THE AIR FOR A BIG BURST UPWARD.",
		"col": "#ffb060", "boss": "arbiter_dead", "room": "f7_arbiter", "at": [12.0, 9.0]},
}

static func has(g, id: String) -> bool:
	return bool(g.stats.get(id, false))

static func collect(g, id: String, x: float, y: float) -> void:
	var p: Dictionary = POWERS.get(id, {})
	if p.is_empty(): return
	g.stats[id] = true
	g.flags["got_power_" + id] = true
	g.audio.sfx("relic"); g.fx.flash = 22; g.fx.flash_col = C.col(p.col)
	g.fx.spark(x, y, 18, C.col(p.col), 2.6, 24)
	g.fx.show_banner(String(p.name), String(p.hint), C.col(p.col), 320)

## Drop a power core where its sub-boss fell.
static func drop(g, id: String, x: float, y: float) -> void:
	if has(g, id): return
	for e in g.ents:
		if e.is_pickup and e.kind == "power" and e.id == id: return
	g.ents.push_back(Ents.Pickup.new({"kind": "power", "id": id, "x": x, "y": y, "float": true, "delay": true, "drop": true}))

## Saves made after a sub-boss died before powers existed: the core waits in that arena.
static func on_room(g) -> void:
	for id in POWERS:
		var p: Dictionary = POWERS[id]
		if g.room.id == String(p.room) and g.flags.get(String(p.boss), false) and not has(g, id):
			var have := false
			for e in g.ents:
				if e.is_pickup and e.kind == "power" and e.id == id: have = true
			if not have:
				g.ents.push_back(Ents.Pickup.new({"kind": "power", "id": id, "x": float(p.at[0]) * C.TS, "y": float(p.at[1]) * C.TS, "float": true}))

static func draw_icon(ctx: Ctx, id: String, x: float, y: float, size: float) -> void:
	var tex: Texture2D = Art.tex("power_icons")
	var i := ORDER.find(id)
	if tex == null or i < 0:
		ctx.glow(x, y, C.cyan, size * 0.6, 0.8); return
	var cell := 54.0
	ctx.image_region(tex, Rect2(i * cell, 0, cell, cell), Rect2(x - size / 2.0, y - size / 2.0, size, size))

## The floating core: its icon in a turning double hex halo on a coloured light pillar.
static func draw_pickup(ctx: Ctx, g, pk, px: float, py: float) -> void:
	var p: Dictionary = POWERS.get(String(pk.id), {})
	var col: Color = C.col(p.get("col", "#38f4ff"))
	var t: int = pk.t
	var pulse := 0.5 + 0.5 * sin(t * 0.08)
	ctx.fill_rect(px - 7, py - 22, 14, 34, C.rgba(col, 0.06 + 0.05 * pulse))
	ctx.glow(px, py, col, 32 + pulse * 6, 0.65 + pulse * 0.25)
	ctx.poly_stroke(Ents.ellipse_pts(px, py + 13, 14, 3.5, 0.0), C.rgba(col, 0.6), 1)
	for r in [15.0, 19.0]:
		var halo := PackedVector2Array()
		var sp := 0.02 if r < 16 else -0.012
		for k in 6:
			var a := PI / 6 + k * PI / 3 + t * sp
			halo.push_back(Vector2(px + cos(a) * r, py + sin(a) * r))
		ctx.poly_stroke(halo, C.rgba(col, 0.55 if r < 16 else 0.3), 1)
	draw_icon(ctx, String(pk.id), px, py, 22)
	if (t >> 3) % 7 == 0: ctx.fill_rect(px + 6, py - 8, 1, 1, Color.WHITE)
	g.lights.push_back({"x": pk.x, "y": pk.y, "r": 44})
