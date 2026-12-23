class_name SubWeapons
## Sub-weapon arsenal: Tobin keeps every sub-weapon he finds (stats.subs) and switches the one
## in hand (stats.sub) with the quick-switch button (C / left-stick click) or the pause menu's ARMS tab.
## Also holds the status effects some of them cause: chill (Coolant Flask, enemies move at half speed)
## and stasis (Stasis Stamp, enemies and their shots stop dead). The game asks held() before
## updating an enemy. player.gd only reads stats.sub, so none of this touches it.

## Display order (menu list, quick-switch cycle).
const ORDER := ["dagger", "grenade", "disc", "flask", "chakram", "rivet", "drones", "stasis"]
## Art: 3x-density atlases made by tools/sub_icons.py from the Grok renders (assets/parallax/).
## sub_icons: 54x54 per weapon (18 game px), sub_icons_big: 120x120 (40 game px), sub_proj: 42x42 (14 game px).
const ICON_PX := 54
const BIG_PX := 120
const PROJ_PX := 42
const FREEZE_T := 200
const FREEZE_BOSS_T := 80
const CHILL_T := 150

static func setup_action() -> void:
	if InputMap.has_action("subcycle"): return
	InputMap.add_action("subcycle", 0.5)
	var k := InputEventKey.new(); k.physical_keycode = KEY_C
	InputMap.action_add_event("subcycle", k)
	var b := InputEventJoypadButton.new(); b.button_index = JOY_BUTTON_LEFT_STICK
	b.device = -1  # accept the action from any connected controller, not just device 0
	InputMap.action_add_event("subcycle", b)

## Old saves only had "sub": turn it into the owned list. Also keeps the list in ORDER.
static func fix_stats(s: Dictionary) -> void:
	var l: Array = s.get("subs", [])
	if l == null: l = []
	if s.get("sub") != null and not l.has(s.sub): l.push_back(s.sub)
	var out := []
	for id in ORDER:
		if l.has(id): out.push_back(id)
	s["subs"] = out
	if s.get("sub") != null and not out.has(s.sub): s.sub = null
	if s.get("sub") == null and not out.is_empty(): s.sub = out[0]

static func owned(s: Dictionary) -> Array:
	var l = s.get("subs", [])
	return l if l is Array else []

## Only a first discovery should equip a weapon.
static func collect(g, id: String, _x: float, _y: float) -> void:
	var s: Dictionary = g.stats
	var sw: Dictionary = Items.SUBWEAPONS[id]
	if owned(s).has(id): return
	var l := owned(s).duplicate(); l.push_back(id); s["subs"] = l
	s.sub = id; fix_stats(s)
	g.audio.sfx("relic"); g.fx.flash = 12; g.fx.flash_col = C.col(sw.col)
	var how := "C / L3 SWITCHES SUB-WEAPONS" if owned(s).size() > 1 else "RMB / Q / Y TO THROW"
	g.fx.show_banner(String(sw.name).to_upper(), String(sw.desc).to_upper() + "  " + how, C.col(sw.col), 220)
	g.sub_flash = 90

static func cycle(g, dir: int = 1) -> bool:
	var s: Dictionary = g.stats
	var l := owned(s)
	if l.size() < 2: return false
	var i := l.find(s.sub)
	s.sub = l[(i + dir + l.size()) % l.size()]
	g.audio.sfx("menu"); g.sub_flash = 70
	return true

static func update_input(g, inp) -> void:
	if g.sub_flash > 0: g.sub_flash -= 1
	if inp.pressed.get("subcycle", false) and g.transition == null and g.seq == null:
		if not cycle(g, 1) and owned(g.stats).size() == 1: g.audio.sfx("deny")

# ------------------------------------------------------------ status effects
static func reset(g) -> void:
	g.chill = {}; g.frozen = {}; g.stasis_t = 0

## Called once per play tick.
static func tick(g) -> void:
	if g.stasis_t > 0: g.stasis_t -= 1

## True when the enemy should skip this tick's update (frozen, or chilled on alternate ticks).
static func held(g, e) -> bool:
	if g.frozen.has(e):
		g.frozen[e] -= 1
		if g.frozen[e] <= 0:
			g.frozen.erase(e); g.fx.debris(e.x, e.y - 14, 6, ["#9fd8ff", "#e8f6ff", "#3a78c8"], 2.0)
		return true
	if g.chill.has(e):
		g.chill[e] -= 1
		if g.chill[e] <= 0: g.chill.erase(e)
		if g.time % 9 == 0: g.fx.spark(e.x + C.rnd(-6, 6), e.y - C.rnd(4, 26), 1, "#bfeaff", 0.4, 16)
		return g.time % 2 == 0
	return false

static func is_frozen(g, e) -> bool:
	return g.frozen.has(e)

static func chill(g, e) -> void:
	if e.dead: return
	g.chill[e] = maxi(int(g.chill.get(e, 0)), CHILL_T / 2 if e.boss else CHILL_T)

## Stasis Stamp: every enemy on screen stops dead, and their shots hang in the air.
static func stasis(g) -> void:
	for e in g.enemies:
		if e.dead or not e.on_screen(g, 0): continue
		g.frozen[e] = FREEZE_BOSS_T if e.boss else FREEZE_T
		g.chill.erase(e)
	g.stasis_t = FREEZE_T
	g.fx.flash = 16; g.fx.flash_col = Color("#5aa8ff"); g.fx.shake(3, 10)
	g.audio.sfx("stasis_stamp")

## Ice over frozen enemies, frost over chilled ones. Drawn right after the enemies.
static func draw_enemy_fx(ctx: Ctx, g, cv: Vector2) -> void:
	for e in g.frozen:
		if e.dead: continue
		var left: int = g.frozen[e]
		if left < 40 and (left >> 2) % 2 == 0: continue
		var b: Dictionary = e.hurt_box()
		var x := roundf(b.x - cv.x); var y := roundf(b.y - cv.y)
		ctx.fill_rect(x - 1, y - 1, b.w + 2, b.h + 2, Color(0.35, 0.62, 1.0, 0.30))
		var cx: float = x + b.w / 2.0; var cy: float = y + b.h / 2.0
		var r: float = maxf(b.w, b.h) * 0.62
		ctx.poly_stroke(_hex(cx, cy, r), Color(0.62, 0.85, 1.0, 0.85), 1)
		ctx.poly_stroke(_hex(cx, cy, r * 0.55), Color(0.62, 0.85, 1.0, 0.45), 1)
		var k: int = (int(g.time) / 3 + int(e.x)) % 12
		ctx.fill_rect(x + fmod(k * 7.0, maxf(1.0, b.w)), y + fmod(k * 5.0, maxf(1.0, b.h)), 1, 1, Color.WHITE)
		ctx.glow(cx, cy, "#5aa8ff", r + 6, 0.35)
	for e in g.chill:
		if e.dead or g.frozen.has(e): continue
		var b: Dictionary = e.hurt_box()
		ctx.fill_rect(roundf(b.x - cv.x), roundf(b.y - cv.y + b.h * 0.55), b.w, b.h * 0.45, Color(0.75, 0.92, 1.0, 0.22))
		ctx.fill_rect(roundf(b.x - cv.x), roundf(b.y - cv.y + b.h - 2), b.w, 2, Color(0.88, 0.97, 1.0, 0.6))

static func draw_screen(ctx: Ctx, g) -> void:
	if g.stasis_t <= 0: return
	var a: float = minf(1.0, g.stasis_t / 30.0) * 0.10
	ctx.fill_rect(0, 0, UI.VW, UI.VH, Color(0.25, 0.5, 1.0, a))
	var y: int = (int(g.time) * 2) % 8
	while y < UI.VH:
		ctx.fill_rect(0, y, UI.VW, 1, Color(0.6, 0.8, 1.0, a * 0.6)); y += 8

static func _hex(cx: float, cy: float, r: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 6:
		var a := PI / 6 + i * PI / 3
		p.push_back(Vector2(cx + cos(a) * r, cy + sin(a) * r))
	return p

# ------------------------------------------------------------ art
## Detailed icon from the atlas, centred on (x, y). size = game px (18 = small atlas, bigger = big atlas).
static func draw_icon(ctx: Ctx, id: String, x: float, y: float, size: float = 18.0, a: float = 1.0) -> void:
	var i := ORDER.find(id)
	var big := size > 22
	var tex: Texture2D = Art.tex("sub_icons_big" if big else "sub_icons")
	if tex == null or i < 0:
		Ents.draw_sub_icon(ctx, id, x, y, 0); return
	var n := float(BIG_PX if big else ICON_PX)
	ctx.image_region(tex, Rect2(i * n, 0, n, n), Rect2(roundf(x - size / 2), roundf(y - size / 2), size, size), a)

## Projectile sprite (14 game px), centred, optionally rotated and mirrored.
static func draw_proj(ctx: Ctx, id: String, x: float, y: float, rot: float = 0.0, flip: float = 1.0, size: float = 14.0) -> bool:
	var i := ORDER.find(id)
	var tex: Texture2D = Art.tex("sub_proj")
	if tex == null or i < 0: return false
	ctx.save(); ctx.translate(x, y); ctx.rotate(rot); ctx.scale(flip, 1)
	ctx.image_region(tex, Rect2(i * PROJ_PX, 0, PROJ_PX, PROJ_PX), Rect2(-size / 2, -size / 2, size, size))
	ctx.restore()
	return true
