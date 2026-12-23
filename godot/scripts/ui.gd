class_name UI
## HUD, pause/inventory menu, auto-map, title, dialog, game over and victory (port of ui.js + map.js).

const VW := C.VW
const VH := C.VH
const TABS := ["EQUIP", "ITEMS", "ARMS", "MAP", "STATS", "SYSTEM"]
const SLOTS := [["weapon", "WEAPON"], ["armor", "ARMOR"], ["acc", "ACCESSORY"]]
const INSTALLED := ["magboots", "grapple", "slide", "updraft"]
const RELICS := ["dash", "djump", "slide", "scan", "grapple", "magboots", "phase", "updraft"]
const RELIC_NAMES := {"dash":"KINETIC DASH", "djump":"DOUBLE JUMP", "scan":"SIGNAL SCAN"}
const MODULE_ICONS := preload("res://assets/parallax/relic_modules.svg")
const SYSTEM_ITEMS := 8
## SYSTEM rows that LEFT/RIGHT adjust (so those keys don't switch tabs there).
const VOL_ROWS := {3: "music", 4: "sfx"}
const PORTRAIT_STYLE := {"skin": "#c69476", "hair": "#2b2235", "scar": "#e06a88", "coat": "#2f2542", "trim": "#d9711f", "sleeve": "#2f2542", "pants": "#1d1929", "boots": "#15111c", "belt": "#4a3222", "pauldron": "#7c8aa8", "collar": "#3a2e52", "glove": "#1c1822", "scale": 2.3, "coatLen": 1.2}

static var _ptex := {}

## Tobin's pixel-art portrait (tools/grok/portrait.py, from Kwasi's reference). Drawn at the sprite density:
## one portrait pixel = one canvas pixel, so "hud" (78px) fills 26 game px and "big" (132px) fills 44.
static func portrait_tex(size_name: String) -> Texture2D:
	if not _ptex.has(size_name):
		var path := "res://assets/sprites/tobin_portrait_%s.png" % size_name
		_ptex[size_name] = load(path) if ResourceLoader.exists(path) else null
	return _ptex[size_name]

## Other speakers' dialog portraits (assets/sprites/<name>_portrait_big.png, same 132px density), e.g. Zaeden.
static func cast_portrait(who: String) -> Texture2D:
	var k := "cast_" + who
	if not _ptex.has(k):
		var path := "res://assets/sprites/%s_portrait_big.png" % who
		_ptex[k] = load(path) if ResourceLoader.exists(path) else null
	return _ptex[k]

## A dialog line can switch speaker with an "@NAME:" prefix ("@ZAEDEN:Krall. You up?"). Returns [speaker, text].
static func dlg_line(d) -> Array:
	var line: String = d.lines[d.i]
	if line.begins_with("@") and line.find(":") > 1:
		var c := line.find(":")
		return [line.substr(1, c - 1), line.substr(c + 1)]
	return [str(d.get("speaker", "")), line]

static func draw_tobin_portrait(ctx: Ctx, size_name: String, x: float, y: float) -> bool:
	var t := portrait_tex(size_name)
	if t == null: return false
	var n := t.get_width() / C.PX
	ctx.image_region(t, Rect2(0, 0, t.get_width(), t.get_height()), Rect2(x, y, n, n))
	return true

## Renders the HUD portrait once into a small viewport (it is a cropped close-up of the rig).
class PortraitNode extends Node2D:
	func _draw() -> void:
		var ctx := Ctx.new(self)
		ctx.begin_frame()
		ctx.fill_rect(0, 0, 26, 26, "#120a22")
		ctx.glow(18, 6, C.magenta, 20, 0.5)
		Rig.draw_human(ctx, 11, 96, 1, Rig.pose({"lean": 0.05, "head": 0.05, "aF": 0.2, "eF": 0.3, "aB": -0.1, "eB": 0.3}), UI.PORTRAIT_STYLE.duplicate())

static func make_portrait(parent: Node) -> Texture2D:
	var vp := SubViewport.new()
	vp.size = Vector2i(26, 26)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	vp.add_child(PortraitNode.new())
	parent.add_child(vp)
	return vp.get_texture()

# ------------------------------------------------------------ primitives
static func srect(ctx: Ctx, x: float, y: float, w: float, h: float, c, t: float = 1.0) -> void:
	ctx.fill_rect(x, y, w, t, c); ctx.fill_rect(x, y + h - t, w, t)
	ctx.fill_rect(x, y, t, h); ctx.fill_rect(x + w - t, y, t, h)

static func tri(ctx: Ctx, a: Vector2, b: Vector2, c: Vector2, col) -> void:
	ctx.poly_fill(PackedVector2Array([a, b, c]), col)

static func gothic_frame(ctx: Ctx, x: float, y: float, w: float, h: float, col = C.cyan, fill = Color(9 / 255.0, 5 / 255.0, 18 / 255.0, 0.92)) -> void:
	ctx.fill_rect(x, y, w, h, fill)
	srect(ctx, x - 2, y - 2, w + 4, h + 4, "#07040d", 2)
	srect(ctx, x, y, w, h, "#5a4f7c")
	srect(ctx, x + 2, y + 2, w - 4, h - 4, C.rgba(col, 0.8))
	for p in [Vector2(x, y), Vector2(x + w, y), Vector2(x, y + h), Vector2(x + w, y + h)]:
		ctx.fill_rect(p.x - 3, p.y - 3, 6, 6, "#07040d")
		ctx.fill_rect(p.x - 2, p.y - 2, 4, 4, "#8a7fb0")
		ctx.fill_rect(p.x - 1, p.y - 1, 2, 2, col)
	var mx := x + w / 2
	tri(ctx, Vector2(mx - 8, y + 1), Vector2(mx, y - 6), Vector2(mx + 8, y + 1), "#07040d")
	tri(ctx, Vector2(mx - 6, y), Vector2(mx, y - 4), Vector2(mx + 6, y), "#5a4f7c")
	ctx.fill_rect(mx - 1, y - 2, 2, 2, col)

static func bar(ctx: Ctx, x: float, y: float, w: float, h: float, v: float, mx: float, col, back = "#2a1030") -> void:
	ctx.fill_rect(x - 1, y - 1, w + 2, h + 2, "#07040d")
	ctx.fill_rect(x, y, w, h, back)
	var f := roundf(w * clampf(v / maxf(1.0, mx), 0, 1))
	ctx.fill_rect(x, y, f, h, col)
	ctx.fill_rect(x, y, f, 1, C.shade(col, 0.45))
	if h > 2: ctx.fill_rect(x, y + h - 1, f, 1, C.shade(col, -0.35))

static func tw(s: String) -> int: return PixelFont.width(s.to_upper())

static func pad2(n: int) -> String: return "%02d" % n

# ------------------------------------------------------------------ HUD
## Sub-weapon slot: a 22x22 bezel with the weapon's own art, cost tab and owned-count pips.
static func draw_sub_slot(ctx: Ctx, g, x: float, y: float) -> void:
	var s: Dictionary = g.stats
	var col: Color = C.col(Items.SUBWEAPONS[s.sub].col) if s.sub != null else Color("#5a4f7c")
	ctx.fill_rect(x, y, 22, 22, "#07040d")
	ctx.fill_rect(x + 1, y + 1, 20, 20, "#120a22")
	if s.sub != null:
		ctx.glow(x + 11, y + 11, col, 14, 0.35)
		SubWeapons.draw_icon(ctx, String(s.sub), x + 11, y + 11, 18)
	srect(ctx, x, y, 22, 22, col)
	ctx.fill_rect(x, y, 3, 1, Color.WHITE); ctx.fill_rect(x, y, 1, 3, Color.WHITE)
	ctx.fill_rect(x + 19, y + 21, 3, 1, Color.WHITE); ctx.fill_rect(x + 21, y + 19, 1, 3, Color.WHITE)
	var l := SubWeapons.owned(s)
	if l.size() > 1:
		var i := l.find(s.sub)
		var px := x + 11 - l.size() * 1.5
		for k in l.size():
			ctx.fill_rect(px + k * 3, y + 24, 2, 2, col if k == i else Color("#3a3050"))

static func draw_hud(ctx: Ctx, g) -> void:
	var s: Dictionary = g.stats
	ctx.fill_rect(3, 3, 30, 30, "#07040d")
	ctx.fill_rect(5, 5, 26, 26, "#120a22")
	ctx.glow(18, 6, C.magenta, 20, 0.5)
	if draw_tobin_portrait(ctx, "hud", 5, 5): pass
	elif not TobinSprite.draw_portrait(ctx, g.player.look[0], g.player.look[1], Rect2(5, 5, 26, 26)) and g.portrait != null:
		ctx.image(g.portrait, 5, 5)
	if g.player.inv > 60: ctx.fill_rect(5, 5, 26, 26, Color(1, 40 / 255.0, 80 / 255.0, 0.35))
	srect(ctx, 4, 4, 28, 28, "#8a7fb0")
	srect(ctx, 3, 3, 30, 30, C.cyan)
	tri(ctx, Vector2(10, 4), Vector2(18, -2), Vector2(26, 4), "#07040d")
	ctx.fill_rect(17, 0, 2, 2, C.cyan)
	var mh := Items.max_hp(s); var mm := Items.max_mp(s)
	var hw := minf(110, 50 + mh * 0.5)
	ctx.text("HP", 37, 5, "#ff8aa0")
	var low: bool = s.hp < mh * 0.3 and (g.real_time >> 3) % 2
	bar(ctx, 49, 5, hw, 5, s.hp, mh, "#ff8a40" if low else "#ff3b6e")
	ctx.text(str(int(s.hp)), 52 + hw, 5, Color.WHITE)
	ctx.text("MP", 37, 13, "#8ae8ff")
	bar(ctx, 49, 14, minf(80, 30 + mm * 0.6), 3, s.mp, mm, C.cyan, "#0a2030")
	draw_sub_slot(ctx, g, 36, 20)
	var hx := 62.0
	if Art.tex("obj_cell") != null:
		ctx.glow(hx + 3, 26, C.cyan, 8, 0.4)
		ctx.image_region(Art.tex("obj_cell"), Rect2(0, 12, 24, 36), Rect2(hx - 1, 20, 8, 12))
	else:
		ctx.fill_rect(hx, 22, 6, 9, "#07040d")
		ctx.fill_rect(hx + 2, 21, 2, 1, "#7c8aa8")
		ctx.fill_rect(hx + 1, 25, 4, 5, C.cyan)
	ctx.text("x" + pad2(int(s.cells)), hx + 8, 24, C.cyan)
	ctx.text("LV " + str(int(s.lvl)), hx + 28, 24, C.sodium)
	if s.dash: ctx.text("DASH", hx + 50, 24, Color.WHITE if g.player.state == "dash" else Color("#5ab8d0"))
	if s.get("djump", false): ctx.text("2JUMP", hx + 74, 24, Color("#ff7ae0") if not g.player.air_jump else Color("#c08ad8"))
	if g.sub_flash > 0 and s.sub != null:
		var sw: Dictionary = Items.SUBWEAPONS[s.sub]
		var a := minf(1.0, g.sub_flash / 15.0)
		var label := "%s  %d CELL" % [String(sw.name).to_upper(), int(sw.cost)]
		ctx.fill_rect(hx - 1, 33, tw(label) + 4, 9, Color(7 / 255.0, 4 / 255.0, 13 / 255.0, 0.75 * a))
		ctx.text(label, hx + 1, 34, C.rgba(C.col(sw.col), a))
	# Same cutaway and pins as the full map, centred on the current cell.
	ctx.fill_rect(317, 3, 64, 24, Color("#030f1cee"))
	srect(ctx,317,3,64,24,"#4a91b1")
	g.survey.draw(ctx,g,Rect2(319,5,60,20),int(g.room.def.get("floor",1)),SurveyMap.location(g),0,true)
	ctx.text(String(g.room.def.name),378,29,"#a3cad9",1,"right")
	# boss bar / enemy name
	if g.boss != null and not g.boss.dead and g.boss.get("partner") != null:
		# a pair fought together: one bar each, side by side
		var pair: Array = [g.boss, g.boss.partner]
		if pair[0].x > pair[1].x: pair.reverse()
		var w := 104.0; var y := VH - 13.0
		for k in 2:
			var b = pair[k]
			var x := VW / 2.0 - 110 + k * 116
			ctx.fill_rect(x - 4, y - 9, w + 8, 18, Color(7 / 255.0, 4 / 255.0, 13 / 255.0, 0.85))
			ctx.text(b.name, x, y - 7, "#6a6070" if b.is_down() else C.magenta)
			bar(ctx, x, y, w, 5, maxf(0, b.hp), b.max_hp, "#ff3fd8" if b.angry else "#c21fa6", "#2a0a26")
	elif g.boss != null and not g.boss.dead:
		var b = g.boss
		var w := 220.0; var x := (VW - w) / 2; var y := VH - 13.0
		ctx.fill_rect(x - 4, y - 9, w + 8, 18, Color(7 / 255.0, 4 / 255.0, 13 / 255.0, 0.85))
		ctx.text(b.name, x, y - 7, C.magenta)
		var ph2: bool = b.get("phase") == 2
		bar(ctx, x, y, w, 5, maxf(0, b.hp), b.max_hp, "#ff3fd8" if ph2 else "#c21fa6", "#2a0a26")
		if b.max_hp > 300: ctx.fill_rect(x + w / 2, y, 1, 5, "#07040d")
	elif g.name_show != null:
		ctx.alpha = minf(1.0, g.name_show.t / 20.0)
		ctx.fill_rect(4, VH - 16, tw(g.name_show.name) + 12, 12, Color(7 / 255.0, 4 / 255.0, 13 / 255.0, 0.8))
		ctx.fill_rect(4, VH - 16, 2, 12, C.sodium)
		ctx.text(g.name_show.name, 10, VH - 13, Color.WHITE)
		ctx.alpha = 1.0
	var toasts: Array = g.fx.toasts
	for i in toasts.size():
		var t = toasts[i]
		var y := VH - 30 - (toasts.size() - 1 - i) * 10
		ctx.alpha = minf(1.0, t.t / 20.0)
		var w := tw(t.text) + 10
		ctx.fill_rect(VW / 2.0 - w / 2.0, y - 2, w, 9, Color(7 / 255.0, 4 / 255.0, 13 / 255.0, 0.8))
		ctx.text(t.text, VW / 2.0, y, t.col, 1, "center")
		ctx.alpha = 1.0
	var bn = g.fx.banner
	if bn != null:
		var k := minf(1.0, minf((bn.max - bn.t) / 15.0, bn.t / 20.0))
		ctx.alpha = k
		ctx.fill_rect(0, 54, VW, 34, Color(7 / 255.0, 4 / 255.0, 13 / 255.0, 0.75))
		ctx.fill_rect(0, 54, VW, 1, bn.col); ctx.fill_rect(0, 87, VW, 1)
		ctx.text(bn.text, VW / 2.0, 59, bn.col, 2, "center")
		if bn.sub != "": ctx.text(bn.sub, VW / 2.0, 76, "#e8e0ff", 1, "center")
		ctx.alpha = 1.0
		ctx.glow(VW / 2.0, 64, bn.col, 80, 0.3 * k)

# ------------------------------------------------------------ pause menu
static func open_menu(g, tab: int = 0) -> void:
	g.menu = {"tab": tab, "cur": 0, "mode": "list", "pick": 0}

static func owned_for(s: Dictionary, slot: String) -> Array:
	var l := []
	for k in s.inv:
		if Items.ITEMS.has(k) and Items.ITEMS[k].get("slot") == slot and int(s.inv[k]) > 0: l.push_back(k)
	if slot == "acc": l.push_front(null)
	return l

static func installed_gear(s: Dictionary) -> Array:
	return INSTALLED.filter(func(id): return s.get(id, false))

static func draw_relics(ctx: Ctx, s: Dictionary, x: float, y: float) -> void:
	ctx.text("RELICS", x, y, C.sodium)
	for i in RELICS.size():
		var id: String = RELICS[i]
		var row := y + 14 + i * 12
		if not s.get(id, false):
			ctx.text("???", x + 16, row, "#675d82")
			continue
		if id == "dash":
			Ents.draw_item_icon(ctx, "relic", x + 6, row + 2, 12)
		elif id in ["djump", "scan"]:
			ctx.image_region(MODULE_ICONS, Rect2(54 if id == "scan" else 0, 0, 54, 54), Rect2(x, row - 4, 12, 12))
		else:
			Powers.draw_icon(ctx, id, x + 6, row + 2, 12)
		var label: String = RELIC_NAMES[id] if RELIC_NAMES.has(id) else Powers.POWERS[id].name
		ctx.text(label, x + 16, row, C.cyan)

## Key items Tobin holds, as KEY_ITEMS rows, listed under the consumables in the ITEMS tab.
static func key_items(g) -> Array:
	return Items.KEY_ITEMS.filter(func(k): return g.flags.get(String(k[0]), false))

static func ward_notes(f: Dictionary) -> Array:
	var notes := ["FIVE OF US IN THE SUN.", "ZAE IN THE MIDDLE."]
	if f.get("sim_signal", false): notes.append("MAE'S / TWO TAPS. GET OUT.")
	if f.get("lore_relay_dispatch", false): notes.append("RELAY / VOICES AFTER POWER LOSS.")
	if f.get("lore_redacted", false): notes.append("03:11 / ZAE WITHDREW CONSENT.")
	if f.get("lore_return_line", false): notes.append("RETURN LINE / WARD 9 READER.")
	if f.get("lore_zaeden_carrier", false): notes.append("MAST / UNSENT MESSAGE TO ME.")
	if f.get("ward_reply", false): notes.append("ZAE ANSWERED. ADDRESS SAVED.")
	return notes

static func draw_ward_id(ctx: Ctx, g) -> void:
	ctx.fill_rect(27, 40, 330, 136, "#081723")
	ctx.fill_rect(27, 40, 2, 136, C.cyan)
	Ents.draw_guard_id(ctx, 76, 100, 4.5)
	ctx.text("KRALL, T.", 76, 154, C.cyan, 1, "center")
	ctx.text("WARD NINE / NIGHT SHIFT", 129, 49, C.cyan)
	ctx.line(129, 60, 345, 60, "#205161")
	var notes := ward_notes(g.flags)
	for i in notes.size():
		ctx.text(notes[i], 129, 68 + i * 11, "#e8e0ff")
	var prompt := "B: BACK" if g.input.pad_name != null else "ESC: BACK"
	if g.ward_link_ready():
		if g.at_ward_reader():
			prompt = ("A: SEND SIGNAL    " if g.input.pad_name != null else "ENTER: SEND SIGNAL    ") + prompt
		else: ctx.text("USE AT THE RETURN LINE READER", 129, 161, C.sodium)
	elif g.flags.get("lore_return_line", false) and not g.flags.get("lore_zaeden_carrier", false):
		ctx.text("MISSING SIGNAL / CHECK THE MAST ABOVE ROOF ACCESS", 129, 161, C.sodium)
	ctx.text(prompt, 28, 186, C.sodium)

static func consumables(s: Dictionary) -> Array:
	var l := []
	for k in s.inv:
		if Items.ITEMS.has(k) and Items.ITEMS[k].has("use") and int(s.inv[k]) > 0: l.push_back(k)
	return l

static func update_menu(g) -> void:
	var m: Dictionary = g.menu; var inp: GameInput = g.input; var s: Dictionary = g.stats; var au = g.audio
	if m.mode == "suspend":
		if inp.pressed.back or inp.pressed.pause:
			m.mode = "list"; au.sfx("menu")
		elif inp.pressed.confirm:
			if not g.suspend_run():
				m.mode = "list"; m.suspend_error = true; au.sfx("deny")
		return
	if inp.pressed.pause or (inp.pressed.back and m.mode == "list"):
		g.state = "play"; au.sfx("menu"); return
	if m.mode == "ward_id":
		if inp.pressed.back:
			m.mode = "list"; au.sfx("menu")
		elif inp.pressed.confirm and not g.send_ward_signal():
			au.sfx("deny")
		return
	var on_vol: bool = TABS[m.tab] == "SYSTEM" and VOL_ROWS.has(int(m.cur))
	if m.mode == "list":
		if inp.pressed.block or (not on_vol and inp.pressed.left):
			m.tab = (m.tab + TABS.size() - 1) % TABS.size(); m.cur = 0; au.sfx("menu")
		elif inp.pressed.melee or (not on_vol and inp.pressed.right):
			m.tab = (m.tab + 1) % TABS.size(); m.cur = 0; au.sfx("menu")
	var tab: String = TABS[m.tab]
	if tab == "MAP" and inp.pressed.confirm:
		g.survey.open(g,true)
		return
	if tab == "EQUIP":
		if m.mode == "list":
			var count := SLOTS.size() + installed_gear(s).size()
			if inp.pressed.up:
				m.cur = (m.cur + count - 1) % count; au.sfx("menu")
			if inp.pressed.down:
				m.cur = (m.cur + 1) % count; au.sfx("menu")
			if inp.pressed.confirm and m.cur < SLOTS.size():
				m.mode = "pick"
				var l := owned_for(s, SLOTS[m.cur][0])
				m.pick = maxi(0, l.find(s.equip[SLOTS[m.cur][0]])); au.sfx("select")
		else:
			var slot: String = SLOTS[m.cur][0]
			var l := owned_for(s, slot)
			if inp.pressed.up:
				m.pick = (m.pick + l.size() - 1) % l.size(); au.sfx("menu")
			if inp.pressed.down:
				m.pick = (m.pick + 1) % l.size(); au.sfx("menu")
			if inp.pressed.confirm:
				if slot == "armor": g.player.preview_sheet = ""
				s.equip[slot] = l[m.pick]; s.hp = mini(int(s.hp), Items.max_hp(s)); s.mp = mini(int(s.mp), Items.max_mp(s)); m.mode = "list"; au.sfx("select")
			elif inp.pressed.back:
				m.mode = "list"; au.sfx("menu")
	elif tab == "ITEMS":
		var l := consumables(s)
		var n := l.size() + key_items(g).size()
		if n > 0:
			if inp.pressed.up:
				m.cur = (m.cur + n - 1) % n; au.sfx("menu")
			if inp.pressed.down:
				m.cur = (m.cur + 1) % n; au.sfx("menu")
			m.cur = mini(m.cur, n - 1)
			if inp.pressed.confirm and m.cur >= l.size():
				if key_items(g)[m.cur-l.size()][0] == "got_guard_id":
					m.mode = "ward_id"; au.sfx("select")
				else: au.sfx("deny")
			elif inp.pressed.confirm:
				var it: Dictionary = Items.ITEMS[l[m.cur]]
				if it.use == "hp" and s.hp < Items.max_hp(s):
					s.hp = mini(Items.max_hp(s), int(s.hp) + int(it.amt)); s.inv[l[m.cur]] -= 1; au.sfx("pickup")
				elif it.use == "mp" and s.mp < Items.max_mp(s):
					s.mp = mini(Items.max_mp(s), int(s.mp) + int(it.amt)); s.inv[l[m.cur]] -= 1; au.sfx("pickup")
				elif it.use == "recall":
					Reclaimer.recall(g)
				else:
					au.sfx("deny")
	elif tab == "ARMS":
		var l: Array = SubWeapons.ORDER
		if inp.pressed.up:
			m.cur = (m.cur + l.size() - 1) % l.size(); au.sfx("menu")
		if inp.pressed.down:
			m.cur = (m.cur + 1) % l.size(); au.sfx("menu")
		if inp.pressed.confirm:
			var id: String = l[m.cur]
			if SubWeapons.owned(s).has(id):
				s.sub = id; au.sfx("select")
			else: au.sfx("deny")
	elif tab == "SYSTEM":
		if inp.pressed.up:
			m.cur = (m.cur + SYSTEM_ITEMS - 1) % SYSTEM_ITEMS; au.sfx("menu")
		if inp.pressed.down:
			m.cur = (m.cur + 1) % SYSTEM_ITEMS; au.sfx("menu")
		if VOL_ROWS.has(int(m.cur)):
			var which: String = VOL_ROWS[int(m.cur)]
			var v: int = au.music_vol if which == "music" else au.sfx_vol
			var d := (1 if inp.pressed.right else 0) - (1 if inp.pressed.left else 0)
			if d != 0 and v + d >= 0 and v + d <= 10:
				au.set_volume(which, v + d); au.sfx("menu")
		if inp.pressed.confirm:
			au.sfx("select")
			match m.cur:
				0: g.state = "play"
				1:
					if g.can_save_here() == "":
						m.mode = "suspend"; m.suspend_error = false
					else: au.sfx("deny")
				2: SlotsUI.open(g, "load", "pause")
				5: au.toggle_mute()
				6: g.toggle_fullscreen()
				7: g.to_title()

static func draw_menu(ctx: Ctx, g) -> void:
	var previous := ctx.text_bounds
	var panel := Rect2(14, 12, VW - 28, VH - 24)
	ctx.text_bounds = panel.grow_individual(-8, -4, -8, -4)
	_draw_menu_content(ctx, g, panel)
	ctx.text_bounds = previous

static func _draw_menu_content(ctx: Ctx, g, panel: Rect2) -> void:
	var m: Dictionary = g.menu; var s: Dictionary = g.stats
	ctx.fill_rect(0, 0, VW, VH, Color(5 / 255.0, 2 / 255.0, 12 / 255.0, 0.7))
	var X := panel.position.x; var Y := panel.position.y; var W := panel.size.x; var H := panel.size.y
	gothic_frame(ctx, X, Y, W, H, C.magenta)
	var tx := X + 12
	for i in TABS.size():
		var t: String = TABS[i]
		var w := tw(t) + 10; var on: bool = i == m.tab
		ctx.fill_rect(tx, Y + 8, w, 11, "#3c1046" if on else "#140a24")
		if on: ctx.fill_rect(tx, Y + 18, w, 1, C.magenta)
		ctx.text(t, tx + 5, Y + 11, Color.WHITE if on else Color("#8a7fb0"))
		tx += w + 4
	ctx.text("LB/RB TAB  A SELECT  B BACK" if g.input.pad_name != null else "A/D TAB  ENTER SELECT  ESC BACK", X + W - 10, Y + 11, "#5a4f7c", 1, "right")
	var cx := X + 14; var cy := Y + 28
	var tab: String = TABS[m.tab]
	if tab == "EQUIP":
		for i in SLOTS.size():
			var slot: String = SLOTS[i][0]
			var on: bool = m.cur == i
			var y := cy + i * 26
			ctx.fill_rect(cx, y, 150, 22, Color(194 / 255.0, 31 / 255.0, 166 / 255.0, 0.25) if on else Color(20 / 255.0, 10 / 255.0, 36 / 255.0, 0.8))
			if on: ctx.fill_rect(cx, y, 2, 22, C.magenta)
			ctx.text(SLOTS[i][1], cx + 6, y + 3, "#8a7fb0")
			var it := Items.item(s.equip[slot])
			ctx.text(it.name if not it.is_empty() else "- NONE -", cx + 6, y + 12, Color.WHITE if not it.is_empty() else Color("#5a4f7c"))
			if not it.is_empty(): Ents.draw_item_icon(ctx, s.equip[slot], cx + 139, y + 11, 18)
		var sx := cx + 166
		ctx.text("ATK", sx, cy + 2, "#8a7fb0"); ctx.text("DEF", sx, cy + 12, "#8a7fb0")
		var pa := Items.atk(s); var pd := Items.def(s); var desc := ""
		if m.mode == "pick":
			var slot: String = SLOTS[m.cur][0]
			var l := owned_for(s, slot)
			var copy := s.duplicate(); copy.equip = s.equip.duplicate(); copy.equip[slot] = l[m.pick]
			pa = Items.atk(copy); pd = Items.def(copy)
			var it := Items.item(l[m.pick]); desc = it.desc if not it.is_empty() else "Nothing equipped."
			var ly := cy + 50
			var visible := mini(8,l.size())
			var first := clampi(m.pick-3,0,l.size()-visible)
			if l.size()>visible: ctx.text("%d/%d"%[m.pick+1,l.size()],sx+158,ly-15,C.cyan,1,"right")
			ctx.fill_rect(sx - 4, ly - 4, 168, 10 + visible * 10, Color(7 / 255.0, 4 / 255.0, 13 / 255.0, 0.9))
			srect(ctx, sx - 4, ly - 4, 168, 10 + visible * 10, C.cyan)
			for i in range(first,first+visible):
				var k = l[i]
				var on: bool = i == m.pick
				var row_y := ly+(i-first)*10
				if on: ctx.fill_rect(sx - 2, row_y-1, 164, 9, Color(56 / 255.0, 244 / 255.0, 1, 0.2))
				ctx.text(("* " if s.equip[slot] == k else "  ") + (Items.ITEMS[k].name if k != null else "- NONE -"), sx, row_y, Color.WHITE if on else Color("#b0a6d0"))
				if k != null: Ents.draw_item_icon(ctx, k, sx + 155, row_y + 2, 9)
		else:
			var gear := installed_gear(s)
			if m.cur < SLOTS.size():
				var it := Items.item(s.equip[SLOTS[m.cur][0]]); desc = it.get("desc", "")
			if not gear.is_empty():
				ctx.text("INSTALLED GEAR", sx, cy + 28, C.sodium)
				ctx.text("ALWAYS ON", sx + 158, cy + 28, "#b0a6d0", 1, "right")
			for i in gear.size():
				var id: String = gear[i]
				var power: Dictionary = Powers.POWERS[id]
				var y := cy + 38 + i * 25
				var on: bool = m.cur == SLOTS.size() + i
				ctx.fill_rect(sx, y, 158, 22, "#401536" if on else "#140a24")
				if on:
					ctx.fill_rect(sx, y, 2, 22, C.magenta)
					desc = power.hint
				Powers.draw_icon(ctx, id, sx + 15, y + 11, 18)
				ctx.text(power.name, sx + 31, y + 8, Color.WHITE if on else C.col(power.col))
		var ca := Items.atk(s); var cd := Items.def(s)
		ctx.text(str(ca) + (" > " + str(pa) if pa != ca else ""), sx + 20, cy + 2, C.green if pa > ca else (C.red if pa < ca else Color.WHITE))
		ctx.text(str(cd) + (" > " + str(pd) if pd != cd else ""), sx + 20, cy + 12, C.green if pd > cd else (C.red if pd < cd else Color.WHITE))
		ctx.text(desc, cx, Y + H - 18, "#e8e0ff")
	elif tab == "ITEMS":
		if m.mode == "ward_id":
			draw_ward_id(ctx, g)
			return
		var l := consumables(s)
		var keys := key_items(g)
		if l.is_empty() and keys.is_empty(): ctx.text("NO ITEMS", cx, cy, "#5a4f7c")
		for j in keys.size():
			var i := l.size() + j
			var on: bool = i == m.cur
			var y := cy + i * 12
			if on: ctx.fill_rect(cx - 2, y - 2, 170, 10, Color(194 / 255.0, 31 / 255.0, 166 / 255.0, 0.25))
			var kid := String(keys[j][0])
			if kid == "got_guard_id": Ents.draw_guard_id(ctx, cx + 6, y + 2, 0.7)
			elif Art.tex("obj_override_badge") != null: ctx.image_region(Art.tex("obj_override_badge"), Rect2(0, 0, 60, 60), Rect2(cx + 1, y - 3, 10, 10))
			ctx.text(String(keys[j][1]), cx + 14, y, Color.WHITE if on else Color("#b0a6d0"))
			ctx.text("KEY", cx + 160, y, C.sodium, 1, "right")
			if on:
				var note := String(keys[j][2])
				if kid == "got_guard_id":
					note = "WARD NINE / SQUAD PHOTO   (CONFIRM: INSPECT)"
					if g.ward_link_ready(): note = "RETURN LINE / SIGNAL READY   (CONFIRM: INSPECT)"
				ctx.text(note, cx, Y + H - 18, "#e8e0ff")
		for i in l.size():
			var on: bool = i == m.cur
			var y := cy + i * 12
			if on: ctx.fill_rect(cx - 2, y - 2, 170, 10, Color(194 / 255.0, 31 / 255.0, 166 / 255.0, 0.25))
			ctx.text(Items.ITEMS[l[i]].name, cx + 14, y, Color.WHITE if on else Color("#b0a6d0"))
			Ents.draw_item_icon(ctx, l[i], cx + 6, y + 2, 10)
			ctx.text("x" + str(int(s.inv[l[i]])), cx + 160, y, C.cyan, 1, "right")
		if m.cur < l.size():
			var reason := Reclaimer.recall_blocked(g) if l[m.cur]=="recall" else ""
			ctx.text(reason if reason!="" else Items.ITEMS[l[m.cur]].desc + "  (CONFIRM: USE)", cx, Y + H - 18, "#e8e0ff")
		var kx := cx + 190
		draw_relics(ctx, s, kx, cy)
		ctx.text("SUB-WEAPON", kx, cy + 112, C.sodium)
		if s.sub != null:
			var sw: Dictionary = Items.SUBWEAPONS[s.sub]
			SubWeapons.draw_icon(ctx, String(s.sub), kx + 9, cy + 130, 18)
			ctx.text("%s (%d %s)" % [sw.name, sw.cost, "CELL" if sw.cost == 1 else "CELLS"], kx + 22, cy + 124, sw.col)
			ctx.text("%d OF %d FOUND. SEE ARMS" % [SubWeapons.owned(s).size(), SubWeapons.ORDER.size()], kx + 22, cy + 133, "#8a7fb0")
			ctx.text("Y THROW   L3 SWITCH" if g.input.pad_name != null else "RMB / Q THROW   C SWITCH", cx, cy + 130, "#b0a6d0")
		else:
			ctx.text("NONE", kx, cy + 124, "#5a4f7c")
	elif tab == "ARMS":
		draw_arms(ctx, g, cx, cy, X, Y, W, H)
	elif tab == "MAP":
		g.survey.draw(ctx,g,Rect2(X+12,Y+30,W-24,H-56),int(g.room.def.get("floor",1)),SurveyMap.location(g),-1)
		ctx.text("CONFIRM: OPEN SURVEY", X+W/2,Y+H-18,C.cyan,1,"center")
	elif tab == "STATS":
		var rows := [["LEVEL", s.lvl], ["EXP", "%d / %d" % [s.xp, Items.xp_for_level(s.lvl)]], ["HP", "%d / %d" % [s.hp, Items.max_hp(s)]], ["MP", "%d / %d" % [s.mp, Items.max_mp(s)]], ["ATK", Items.atk(s)], ["DEF", Items.def(s)], ["STR", s.str], ["CON", s.con]]
		for i in rows.size():
			ctx.text(rows[i][0], cx, cy + i * 12, "#8a7fb0"); ctx.text(str(rows[i][1]), cx + 50, cy + i * 12, Color.WHITE)
		var t := int(g.play_time)
		var r2 := [["CELLS", s.cells], ["MAP", str(map_completion(g)) + "%"], ["TIME", "%d:%s" % [t / 60, pad2(t % 60)]], ["ROOM", g.room.def.name], ["CREDITS",s.get("credits",0)]]
		for i in r2.size():
			ctx.text(r2[i][0], cx + 150, cy + i * 12, "#8a7fb0"); ctx.text(str(r2[i][1]), cx + 190, cy + i * 12, Color.WHITE)
		var discoveries: Dictionary = g.Endgame.progress(g.flags)
		ctx.text("DISCOVERIES  %d%%    %d / %d" % [discoveries.percent,discoveries.found,discoveries.total],cx,cy+104,C.sodium)
		for i in discoveries.rows.size():
			ctx.text(discoveries.rows[i],cx+(i%3)*70,cy+119+12*floori(i/3.0),C.cyan)
		var px := cx + 250; var py := cy + 58
		if portrait_tex("big") != null:
			ctx.fill_rect(px - 3, py - 3, 50, 50, "#07040d")
			ctx.fill_rect(px, py, 44, 44, "#120a22")
			ctx.glow(px + 30, py + 8, C.magenta, 30, 0.4)
			draw_tobin_portrait(ctx, "big", px, py)
			srect(ctx, px - 1, py - 1, 46, 46, "#8a7fb0")
			srect(ctx, px - 2, py - 2, 48, 48, C.magenta)
			ctx.text("TOBIN KRALL", px + 22, py + 50, Color.WHITE, 1, "center")
		else:
			var st: Dictionary = g.player.style().duplicate(); st.scale = 2.0
			Rig.draw_human(ctx, cx + 300, cy + 120, -1, Rig.pose({"lean": 0.05, "aF": 0.25, "eF": 0.4, "aB": -0.15, "eB": 0.3, "tF": 0.15, "kF": 0.1, "tB": -0.15, "kB": 0.1}), st)
	elif tab == "SYSTEM":
		var items := ["RESUME", "SUSPEND & QUIT", "LOAD GAME", "MUSIC", "SFX", "SOUND: " + ("OFF" if g.audio.muted else "ON"), "FULLSCREEN: " + ("ON" if g.is_fullscreen() else "OFF"), "QUIT TO TITLE"]
		var rh := 11
		for i in items.size():
			var on: bool = i == m.cur
			if on: ctx.fill_rect(cx - 2, cy - 2 + i * rh, 170, 10, Color(194 / 255.0, 31 / 255.0, 166 / 255.0, 0.25))
			ctx.text(items[i], cx + 4, cy + i * rh, Color.WHITE if on else Color("#b0a6d0"))
			if VOL_ROWS.has(i):
				var v: int = g.audio.music_vol if VOL_ROWS[i] == "music" else g.audio.sfx_vol
				var bx := cx + 44
				if on: ctx.text("<", bx - 7, cy + i * rh, C.cyan if v > 0 else Color("#3a3050"))
				for k in 10:
					var lit := k < v
					var hh := 3 + k * 0.5
					ctx.fill_rect(bx + k * 8, cy + i * rh + 6 - hh, 6, hh, (C.cyan if VOL_ROWS[i] == "music" else C.magenta) if lit else Color("#2a1f40"))
				ctx.text(str(v * 10) + "%" if v > 0 else "OFF", bx + 90, cy + i * rh, Color.WHITE if on else Color("#8a7fb0"))
				if on: ctx.text(">", bx + 81, cy + i * rh, C.cyan if v < 10 else Color("#3a3050"))
		if m.cur == 1:
			var why: String = g.can_save_here()
			if m.get("suspend_error", false): why = "SUSPEND FAILED. RUN STILL ACTIVE."
			ctx.text(why if why != "" else "RESUME ONCE FROM TITLE. YOUR CHECKPOINT WILL NOT CHANGE.", cx, cy + 92, C.red if why != "" else C.cyan)
		else:
			ctx.text("SLOT %d. NEW FLOORS AUTOSAVE. RELAYS (UP) SAVE AND RESTORE HP/MP." % g.current_slot, cx, cy + 92, "#5a4f7c")
		ctx.text("KEYS: WASD MOVE  SPACE JUMP  LMB/J WHIP  RMB/Q SUB  C SWITCH SUB  F/CTRL BLOCK", cx, cy + 104, "#8a7fb0")
		ctx.text("H MELEE  G HEAVY  V PULSE  SHIFT/L DASH  R SCAN  ESC MENU  M MAP  F11 FULLSCREEN", cx, cy + 114, "#8a7fb0")
		ctx.text("A JUMP  X WHIP  Y SUB  L3 SWITCH  LB BLOCK  RB MELEE  RT HEAVY  LT PULSE  B DASH", cx, cy + 124, "#8a7fb0")
		if m.mode == "suspend":
			UI.gothic_frame(ctx, 76, 78, 232, 60, C.cyan)
			ctx.text("SUSPEND & RETURN TO TITLE?", 192, 89, Color.WHITE, 1, "center")
			ctx.text("RESUME ONCE. NO HP OR MP RESTORED.", 192, 103, C.cyan, 1, "center")
			ctx.text("A / ENTER: CONFIRM    B / ESC: CANCEL", 192, 119, C.sodium, 1, "center")

# ------------------------------------------------------------------ map
static func map_completion(g) -> int:
	var total := 0
	for r in Room.world().rooms: total += int(r.w) * int(r.h)
	var n := 0
	for k in g.visited:
		var p: PackedStringArray = String(k).split(",")
		if not Room.room_at_cell(int(p[0]), int(p[1])).is_empty(): n += 1
	return floori(float(n) / total * 100.0)

# ----------------------------------------------------------------- title
static var _logo: Texture2D = null
static func title_logo() -> Texture2D:
	if _logo == null and ResourceLoader.exists("res://assets/ui/title_logo.png"): _logo = load("res://assets/ui/title_logo.png")
	return _logo

## Inner glass of assets/ui/menu_panel.png in game pixels (printed by tools/grok/menu_panel.py).
const PANEL_INNER := Rect2(15.3, 34.3, 59.0, 89.4)
static var _panel_tex = null
static func menu_panel_tex() -> Texture2D:
	if _panel_tex == null and ResourceLoader.exists("res://assets/ui/menu_panel.png"): _panel_tex = load("res://assets/ui/menu_panel.png")
	return _panel_tex

## Live Tobin is ~36 game px tall in play; the title hero stands about 76, like the old painted cel.
const TITLE_ZOOM := 2.1

static func draw_title(ctx: Ctx, g) -> void:
	var previous := ctx.text_bounds
	ctx.text_bounds = Rect2(4, 4, VW - 8, VH - 8)
	_draw_title_content(ctx, g)
	ctx.text_bounds = previous

static func _draw_title_content(ctx: Ctx, g) -> void:
	var t: int = g.real_time
	var camx := t * 0.6
	# painted corporate skyline (Rain Gate set), scrolling slowly
	Art.draw_backdrop(ctx, "city", camx, 0, t, {"bg": "title"})
	ctx.glow(330, 196, C.magenta, 70, 0.18)
	ctx.glow(250, 205, C.cyan, 60, 0.12)
	if not g.fx.rain_overlay_draw(ctx, "light", camx, t): g.fx.rain_draw(ctx)
	# painted rooftop on the left (static), Tobin looks out over the city
	var roof: Texture2D = Art.tex("title_roof")
	if roof != null: ctx.image_region(roof, Rect2(0, 0, roof.get_width(), roof.get_height()), Rect2(0, 0, roof.get_width() / C.PX, roof.get_height() / C.PX))
	var ly := 177.0
	var bl := (t >> 5) % 2 == 0
	if bl: ctx.glow(219, 112, C.red, 10, 0.6)
	# The same live 3D Tobin as in play (scripts/tobin_live.gd), posed from a stand-in player.
	var stage = g.get("tobin_live")
	if stage != null and stage.enabled:
		if g.title_hero == null:
			g.title_hero = Player.new(g)
			g.title_hero.facing = 1
		g.title_hero.g = g
		stage.subject = g.title_hero
		stage.paint_player(ctx, Vector2(186, ly), TITLE_ZOOM)
	else:
		# Fallback: the original full-resolution painted cel.
		var hero: Texture2D = preload("res://assets/sprites/tobin_title.png")
		var hero_h := 76.0 + sin(t * TAU / 120.0) * 0.6
		var hero_w := 76.0 * hero.get_width() / hero.get_height()
		ctx.image_region(hero, Rect2(Vector2.ZERO, hero.get_size()), Rect2(186-hero_w*.45, ly-hero_h, hero_w, hero_h))
	# painted logo, upper left
	var tx := 12.0
	var ga := 0.6 + sin(t * 0.05) * 0.15
	ctx.glow(70, 36, C.magenta, 80, 0.22 * ga)
	var logo: Texture2D = title_logo()
	var ty := 8.0
	if logo != null:
		ctx.image_region(logo, Rect2(0, 0, logo.get_width(), logo.get_height()), Rect2(tx - 2, ty, logo.get_width() / C.PX, logo.get_height() / C.PX))
		ty += logo.get_height() / C.PX + 4
	else:
		ctx.text("SKELETAL", tx, 18, C.magenta, 4); ctx.text("CITY", tx, 42, C.cyan, 4); ty = 70
	ctx.text("A NEON GOTHIC", tx, ty, "#e8e0ff", 1)
	# menu on a dark glass panel under the logo
	var items: Array = g.title_items()
	var pan: Texture2D = menu_panel_tex()
	if pan != null:
		# gothic reliquary frame (tools/grok/menu_panel.py); items centred in its inner glass
		var pw := pan.get_width() / C.PX; var ph := pan.get_height() / C.PX
		var px := tx - 6; var py := ty + 6
		ctx.glow(px + pw / 2, py + 22, C.cyan, 26, 0.18 + sin(t * 0.06) * 0.06)
		ctx.image_region(pan, Rect2(0, 0, pan.get_width(), pan.get_height()), Rect2(px, py, pw, ph))
		var ix := px + PANEL_INNER.position.x; var iw := PANEL_INNER.size.x
		ctx.text_bounds = ctx.text_bounds.intersection(Rect2(ix + 2, py + PANEL_INNER.position.y, iw - 4, PANEL_INNER.size.y))
		var spacing := 13 if items.size() > 5 else 15
		var y0 := py + PANEL_INNER.position.y + (PANEL_INNER.size.y - items.size() * spacing) / 2.0 + 3
		for i in items.size():
			var on: bool = i == g.title_cur
			var yy := roundf(y0 + i * spacing)
			if on:
				ctx.fill_rect(ix + 2, yy - 3, iw - 4, 11, C.rgba(C.cyan, 0.18))
				ctx.fill_rect(ix + 2, yy - 3, 1, 11, C.cyan); ctx.fill_rect(ix + iw - 3, yy - 3, 1, 11, C.cyan)
				ctx.glow(ix + iw / 2, yy + 2, C.magenta, 18, 0.25)
			ctx.text(items[i], ix + iw / 2, yy, Color.WHITE if on else Color("#9a8fc0"), 1, "center")
		return
	var my := ty + 20
	ctx.fill_rect(tx - 6, my - 7, 104, items.size() * 14 + 24, C.rgba(Color("#05030b"), 0.78))
	ctx.fill_rect(tx - 6, my - 7, 104, 1, C.rgba(C.cyan, 0.5)); ctx.fill_rect(tx - 6, my - 7, 24, 1, C.magenta)
	for i in items.size():
		var on: bool = i == g.title_cur
		var yy := my + i * 14
		if on:
			ctx.fill_rect(tx - 4, yy - 3, 96, 11, C.rgba(C.cyan, 0.16))
			ctx.fill_rect(tx - 4, yy - 3, 2, 11, C.cyan)
		ctx.text(items[i], tx + 4, yy, Color.WHITE if on else Color("#8a7fb0"))
	var pad = g.input.pad_name
	ctx.text("A / ENTER TO SELECT" if pad != null else "ENTER / CLICK TO SELECT", tx, my + items.size() * 14 + 3, "#6a6290")
	ctx.text("CONTROLLER DETECTED" if pad != null else "CONTROLLER: PLUG IN ANY XINPUT PAD", VW - 6, 6, C.cyan if pad != null else Color("#5a4f7c"), 1, "right")

## Title-screen OPTIONS panel: volume, sound, fullscreen and the control list.
const OPT_ROWS := ["MUSIC", "SFX", "SOUND", "FULLSCREEN", "BACK"]

static func update_title_options(g) -> void:
	var inp: GameInput = g.input; var au = g.audio
	var n := OPT_ROWS.size()
	if inp.pressed.back or inp.pressed.pause:
		g.title_opt = -1; au.sfx("menu"); inp.clear(); return
	if inp.pressed.up: g.title_opt = (g.title_opt + n - 1) % n; au.sfx("menu")
	if inp.pressed.down: g.title_opt = (g.title_opt + 1) % n; au.sfx("menu")
	var row: String = OPT_ROWS[g.title_opt]
	var d := (1 if inp.pressed.right else 0) - (1 if inp.pressed.left else 0)
	if row in ["MUSIC", "SFX"] and d != 0:
		var which := row.to_lower()
		var v: int = au.music_vol if which == "music" else au.sfx_vol
		if v + d >= 0 and v + d <= 10: au.set_volume(which, v + d); au.sfx("menu")
	if inp.pressed.confirm or (d != 0 and row in ["SOUND", "FULLSCREEN"]):
		match row:
			"SOUND": au.toggle_mute(); au.sfx("select")
			"FULLSCREEN": g.toggle_fullscreen(); au.sfx("select")
			"BACK": g.title_opt = -1; au.sfx("menu")
	inp.clear()

static func draw_title_options(ctx: Ctx, g) -> void:
	var X := 42.0; var Y := 8.0; var W := VW - 84.0; var H := VH - 16.0
	var previous := ctx.text_bounds
	ctx.text_bounds = Rect2(X, Y, W, H).grow(-6)
	ctx.fill_rect(0, 0, VW, VH, C.rgba(Color("#05030b"), 0.6))
	gothic_frame(ctx, X, Y, W, H)
	ctx.text("OPTIONS", X + 12, Y + 9, Color.WHITE)
	ctx.fill_rect(X + 12, Y + 18, tw("OPTIONS"), 1, C.cyan)
	var cx := X + 16; var cy := Y + 28; var rh := 12
	for i in OPT_ROWS.size():
		var on: bool = i == g.title_opt
		var yy := cy + i * rh
		if on:
			ctx.fill_rect(cx - 4, yy - 3, W - 24, 11, C.rgba(C.cyan, 0.16)); ctx.fill_rect(cx - 4, yy - 3, 2, 11, C.cyan)
		var row: String = OPT_ROWS[i]
		var col: Color = Color.WHITE if on else Color("#b0a6d0")
		ctx.text(row, cx + 4, yy, col)
		var vx := cx + 80
		if row in ["MUSIC", "SFX"]:
			var v: int = g.audio.music_vol if row == "MUSIC" else g.audio.sfx_vol
			if on: ctx.text("<", vx - 7, yy, C.cyan if v > 0 else Color("#3a3050"))
			for k in 10:
				var hh := 3 + k * 0.5
				ctx.fill_rect(vx + k * 8, yy + 6 - hh, 6, hh, (C.cyan if row == "MUSIC" else C.magenta) if k < v else Color("#2a1f40"))
			if on: ctx.text(">", vx + 81, yy, C.cyan if v < 10 else Color("#3a3050"))
			ctx.text(str(v * 10) + "%" if v > 0 else "OFF", vx + 90, yy, col)
		elif row == "SOUND": ctx.text("OFF" if g.audio.muted else "ON", vx, yy, col)
		elif row == "FULLSCREEN": ctx.text("ON" if g.is_fullscreen() else "OFF", vx, yy, col)
	var ky := cy + OPT_ROWS.size() * rh + 2
	ctx.text("CONTROLS", cx, ky, C.cyan)
	ctx.text("KEYS: WASD MOVE  SPACE JUMP  LMB/J WHIP  RMB/Q SUB", cx, ky + 12, "#8a7fb0")
	ctx.text("C SWITCH  F/CTRL BLOCK  H MELEE  G HEAVY  SHIFT/L DASH  R SCAN", cx, ky + 22, "#8a7fb0")
	ctx.text("V PULSE  UP+G LAUNCH  ESC/TAB MENU  M MAP  F11 FULLSCREEN", cx, ky + 32, "#8a7fb0")
	ctx.text("PAD: A JUMP  X WHIP  Y SUB  L3 SWITCH  LB BLOCK  R3 SCAN", cx, ky + 44, "#8a7fb0")
	ctx.text("RB MELEE  RT HEAVY  UP+RT LAUNCH  LT PULSE  B DASH  START MENU", cx, ky + 54, "#8a7fb0")
	ctx.text("UP+RB/H KNEE   RB/H FOLLOW-UP   DOWN+RT/G PUSH KICK", cx, ky + 65, C.cyan)
	ctx.text("UP+X / UP+J OVERHEAD WHIP   Y / Q SUBWEAPON", cx, ky + 74, C.cyan)
	ctx.text("AIR: DOWN+X/J BOUNCE   DASH THEN X/J DASH WHIP", cx, ky + 83, C.cyan)
	ctx.text("LEFT/RIGHT ADJUST   A/ENTER SELECT   B/ESC BACK", VW / 2.0, Y + H - 13, "#b0a6d0", 1, "center")
	ctx.text_bounds = previous

# -------------------------------------------------------------- overlays
static func draw_dialog(ctx: Ctx, g) -> void:
	var d = g.dialog
	if d == null: return
	var x := 20.0; var y := VH - 62.0; var w := VW - 40.0; var h := 50.0
	# Sim Floor rooms are small cut-away sets low on the screen: talk above them so Tobin stays visible
	if g.room != null and (g.room.def.get("simfx") != null or (g.room.def.get("area", "") == "sim" and g.room.def.get("founder") == null)): y = 40.0
	gothic_frame(ctx, x, y, w, h, C.sodium)
	var sl := dlg_line(d)
	var spk: String = sl[0]; var line: String = sl[1]
	var shown := line.substr(0, int(floor(d.t * 0.8)))
	# Lines Tobin speaks (speaker starts with TOBIN) show his portrait at the left of the box; Zaeden's show his.
	var tx := x + 10
	var cp: Texture2D = cast_portrait("zaeden") if spk.to_upper().begins_with("ZAEDEN") else null
	if spk.to_upper()=="SEREYA": cp = cast_portrait("sereya")
	if spk.to_upper().begins_with("TOBIN") and portrait_tex("big") != null:
		ctx.fill_rect(x + 4, y + 3, 44, 44, "#120a22")
		draw_tobin_portrait(ctx, "big", x + 4, y + 3)
		srect(ctx, x + 3, y + 2, 46, 46, C.sodium)
		tx = x + 56
	elif cp != null:
		ctx.fill_rect(x + 4, y + 3, 44, 44, "#06121a")
		ctx.image_region(cp, Rect2(0, 0, cp.get_width(), cp.get_height()), Rect2(x + 4, y + 3, 44, 44))
		srect(ctx, x + 3, y + 2, 46, 46, C.cyan)
		tx = x + 56
	var row := ""; var ry := y + 10
	for wd in shown.split(" "):
		if tw(row + wd + " ") > w - (tx - x) - 10:
			ctx.text(row, tx, ry, "#e8e0ff"); row = ""; ry += 9
		row += wd + " "
	ctx.text(row, tx, ry, "#e8e0ff")
	if spk != "": ctx.text(spk, x + 8, y - 8, C.cyan if cp != null else C.sodium)
	if d.has("choice") and d.i == d.lines.size() - 1 and shown.length() >= line.length():
		# two-way choice: the picked one is bright with a cursor
		var opts: Array = d.choice
		for k in opts.size():
			var on := int(d.get("sel", 1)) == k
			var ox: float = x + w - 110 + k * 54
			ctx.text(("> " if on else "  ") + String(opts[k]), ox, y + h - 11, C.magenta if on else "#8a7fb0")
		return
	if (g.real_time >> 4) % 2: ctx.text(">", x + w - 10, y + h - 9, C.sodium)

static func draw_game_over(ctx: Ctx, g) -> void:
	var k := minf(1.0, g.over_t / 60.0)
	ctx.fill_rect(0, 0, VW, VH, Color(20 / 255.0, 0, 10 / 255.0, 0.75 * k))
	ctx.text("SIGNAL LOST", VW / 2.0, 70, C.red, 3, "center")
	ctx.glow(VW / 2.0, 78, C.red, 100, 0.3 * k)
	if g.over_t > 60:
		ctx.text(("> " if g.over_cur == 0 else "  ") + ("CONTINUE FROM SLOT %d" % g.current_slot if SaveData.exists(g.current_slot) else "RETRY FROM START"), VW / 2.0 - 60, 120, Color.WHITE if g.over_cur == 0 else Color("#8a7fb0"))
		ctx.text(("> " if g.over_cur == 1 else "  ") + "QUIT TO TITLE", VW / 2.0 - 60, 132, Color.WHITE if g.over_cur == 1 else Color("#8a7fb0"))

static func draw_victory(ctx: Ctx, g) -> void:
	if g.flags.get("f7_done", false):
		draw_ending(ctx, g); return
	var k := minf(1.0, g.over_t / 90.0)
	ctx.fill_rect(0, 0, VW, VH, Color(6 / 255.0, 3 / 255.0, 14 / 255.0, 0.85 * k))
	ctx.glow(VW / 2.0, 60, C.magenta, 160, 0.4 * k)
	var f2: bool = g.flags.get("f2_done", false)
	var bad: bool = g.flags.get("sim_bad_end", false)
	var simd: bool = g.flags.get("sim_done", false)
	var f4: bool = g.flags.get("f4_done", false)
	var f6: bool = g.flags.get("f6_done", false)
	var head: String = "THE FOUNDER IS DEAD" if f6 else "BAD ENDING" if bad else ("THE ARCHIVES ARE OPEN" if f4 else ("THE SIMULATION DROPS" if simd else ("TO BE CONTINUED" if f2 else "THE CHOIR FALLS SILENT")))
	ctx.text(head, VW / 2.0, 44, C.red if bad else C.magenta, 2, "center")
	var s: Dictionary = g.stats; var t := int(g.play_time)
	var discoveries: Dictionary = g.Endgame.progress(g.flags)
	var first: String = "SEREYA IS GONE. THE CHAIR IS EMPTY. TOBIN HAS TO CATCH HER." if f6 else "TOBIN STAYED. THE COFFEE IS ALWAYS WARM. HIS SHIFT NEVER STARTS." if bad else ("TOBIN RIDES THE LIFT UP TO THE EXECUTIVE LEVELS." if f4 else ("TOBIN WAKES UP KNOWING SOMETHING IS CONTROLLING HIM." if simd else ("TOBIN COLLAPSES INTO AN ONBOARDING CHAIR. IT PLUGS IN." if f2 else "TOBIN KRALL CLIMBS ON INTO THE SPIRE.")))
	var last: String = "END OF FLOOR 6 PREVIEW. THANK YOU FOR PLAYING." if f6 else "END OF FLOOR 4 PREVIEW. THANK YOU FOR PLAYING." if (f4 and not bad) else ("END OF SIM FLOOR PREVIEW. THANK YOU FOR PLAYING." if (bad or simd) else ("END OF FLOOR 2 PREVIEW. THANK YOU FOR PLAYING." if f2 else "END OF PREVIEW. THANK YOU FOR PLAYING."))
	var lines := [first, "", "TIME %d:%s   LEVEL %d   MAP %d%%" % [t / 60, pad2(t % 60), s.lvl, map_completion(g)],
		"DISCOVERIES %d / %d" % [discoveries.found,discoveries.total], "", last, "", "CONFIRM: RETURN TO TITLE"]
	for i in lines.size():
		if g.over_t > 40 + i * 12: ctx.text(lines[i], VW / 2.0, 76 + i * 11, "#e8e0ff" if i == 0 else "#b0a6d0", 1, "center")

## The true ending: the dawn stays visible behind a light veil, the title card fades in, then the run's stats.
static func draw_ending(ctx: Ctx, g) -> void:
	var k := minf(1.0, g.over_t / 120.0)
	ctx.fill_rect(0, 0, VW, VH, Color(12 / 255.0, 6 / 255.0, 20 / 255.0, 0.55 * k))
	ctx.glow(VW / 2.0, 56, Color(1.0, 0.8, 0.45), 170, 0.35 * k)
	var gold := Color(1.0, 0.84, 0.5, k)
	ctx.text("SKELETAL CITY", VW / 2.0, 46, gold, 3, "center")
	if g.over_t < 150: return
	var s: Dictionary = g.stats; var t := int(g.play_time)
	var discoveries: Dictionary = g.Endgame.progress(g.flags)
	var free: bool = g.flags.get("zaeden_free",false)
	var lines := ["FOR THE FIRST TIME IN TWO YEARS, ZAEDEN SEES THE SUN." if free else "THE STORM BREAKS. THE CITY WAKES. TOBIN'S SHIFT IS OVER.", "",
		"TIME %d:%s   LEVEL %d   MAP %d%%" % [t / 3600, pad2((t / 60) % 60) + ":" + pad2(t % 60), s.lvl, map_completion(g)] if t >= 3600 else "TIME %d:%s   LEVEL %d   MAP %d%%" % [t / 60, pad2(t % 60), s.lvl, map_completion(g)],
		"DISCOVERIES %d / %d   %d%%" % [discoveries.found,discoveries.total,discoveries.percent], "", "SHIFT COMPLETE" if free else "THE END", "CRUCIBLE UNLOCKED", "CONFIRM: RETURN TO TITLE"]
	for i in lines.size():
		if g.over_t > 150 + i * 14:
			ctx.text(lines[i], VW / 2.0, 84 + i * 11 + (8 if i > 5 else 0), Color(1.0, 0.9, 0.7) if i == 5 else ("#f2e8ff" if i == 0 else "#c8bce0"), 2 if i == 5 else 1, "center")

## ARMS tab: every sub-weapon slot (found ones by name, the rest locked), and the selected one's art and notes.
static func draw_arms(ctx: Ctx, g, cx: float, cy: float, X: float, Y: float, W: float, H: float) -> void:
	var m: Dictionary = g.menu; var s: Dictionary = g.stats
	var l: Array = SubWeapons.ORDER
	var own := SubWeapons.owned(s)
	for i in l.size():
		var id: String = l[i]
		var on: bool = i == m.cur
		var y := cy - 2 + i * 15
		var has := own.has(id)
		var sw: Dictionary = Items.SUBWEAPONS[id]
		ctx.fill_rect(cx - 2, y, 150, 14, Color(194 / 255.0, 31 / 255.0, 166 / 255.0, 0.25) if on else Color(20 / 255.0, 10 / 255.0, 36 / 255.0, 0.8))
		if on: ctx.fill_rect(cx - 2, y, 2, 14, C.magenta)
		if has:
			SubWeapons.draw_icon(ctx, id, cx + 7, y + 7, 13)
			ctx.text(("* " if s.sub == id else "") + String(sw.name).to_upper(), cx + 17, y + 4, Color.WHITE if on else Color("#b0a6d0"))
			ctx.text(str(int(sw.cost)), cx + 144, y + 4, C.cyan, 1, "right")
		else:
			ctx.fill_rect(cx + 2, y + 2, 10, 10, "#0d0818"); srect(ctx, cx + 2, y + 2, 10, 10, "#2a1f40")
			ctx.text("- - - - - -", cx + 17, y + 4, "#3a3050")
	var sx := cx + 162; var sy := cy - 2
	var id: String = l[clampi(int(m.cur), 0, l.size() - 1)]
	var has := own.has(id)
	var sw: Dictionary = Items.SUBWEAPONS[id]
	var col: Color = C.col(sw.col) if has else Color("#3a3050")
	ctx.fill_rect(sx, sy, 52, 52, "#07040d"); ctx.fill_rect(sx + 2, sy + 2, 48, 48, "#100820")
	for k in 6: ctx.fill_rect(sx + 2, sy + 6 + k * 8, 48, 1, Color(1, 1, 1, 0.03))
	if has:
		ctx.glow(sx + 26, sy + 26, col, 30, 0.45)
		SubWeapons.draw_icon(ctx, id, sx + 26, sy + 26 + sin(g.real_time * 0.06) * 1.5, 44)
	else:
		ctx.text("?", sx + 26, sy + 22, "#3a3050", 2, "center")
	srect(ctx, sx, sy, 52, 52, col)
	ctx.fill_rect(sx, sy, 4, 1, Color.WHITE); ctx.fill_rect(sx, sy, 1, 4, Color.WHITE)
	ctx.fill_rect(sx + 48, sy + 51, 4, 1, Color.WHITE); ctx.fill_rect(sx + 51, sy + 48, 1, 4, Color.WHITE)
	var tx := sx + 58
	if has:
		ctx.text(String(sw.name).to_upper(), tx, sy + 2, col)
		ctx.text("COST %d CELL%s" % [int(sw.cost), "" if int(sw.cost) == 1 else "S"], tx, sy + 12, C.cyan)
		var power := Proj.sub_damage(s, id)
		var damage := "%d DMG PER HIT" % power
		match id:
			"grenade": damage = "%d DMG PER BLAST" % power
			"flask": damage = "%d DMG PER TICK" % Proj.frost_damage(power)
			"drones": damage = "%d DMG PER SHOT" % power
			"stasis": damage = "FREEZE ONLY - NO DMG"
			"rivet": ctx.text("%d DMG ON LANDING" % Proj.rivet_blast_damage(power), tx, sy + 32, Color.WHITE)
		ctx.text(damage, tx, sy + 22, Color.WHITE)
		ctx.text("IN HAND" if s.sub == id else "CONFIRM: EQUIP", tx, sy + 42, C.sodium if s.sub == id else Color("#8a7fb0"))
		var description := Rect2(sx, sy + 60, X + W - 18 - sx, Y + H - 28 - (sy + 60))
		var previous := ctx.text_bounds
		ctx.text_bounds = description.intersection(previous)
		ctx.text(sw.desc, description.position.x, description.position.y, "#e8e0ff")
		ctx.text_bounds = previous
	else:
		ctx.text("NOT FOUND YET", tx, sy + 2, "#5a4f7c")
		ctx.text("SOMEWHERE IN THE TOWER.", tx, sy + 12, "#3a3050")
	ctx.text("%d / %d FOUND   C / L3 SWITCHES IN PLAY" % [own.size(), l.size()], cx, Y + H - 18, "#8a7fb0")
