class_name Ents
## World entities: lamps, pickups, lifts, crumbling floors, secret walls, kinetic seals,
## locked doors / boss shutters, save cradle, teleport pads, hazards, triggers (port of entities.js).

const TS := 16

static var _tiles := {}

static func tile(ch: String, v: int) -> Texture2D:
	var k := "%s_%d" % [ch, v]
	if not _tiles.has(k):
		_tiles[k] = load("res://assets/tiles/%s.png" % k)
	return _tiles[k]

static func make(spec: Dictionary, g) -> Base:
	match String(spec.type):
		"lamp": return Lamp.new(spec, g)
		"lift": return Lift.new(spec, g)
		"crumble": return Crumble.new(spec, g)
		"breakwall": return BreakWall.new(spec, g)
		"barrier": return Barrier.new(spec, g)
		"gate": return Gate.new(spec, g)
		"save": return SavePoint.new(spec, g)
		"teleport": return Teleport.new(spec, g)
		"ochair": return OChair.new(spec, g)
		"doorway": return LedgerDoor.new(spec, g) if spec.get("id") == "ledger_in" else Doorway.new(spec, g)
		"npc": return Npc.new(spec, g)
		"hazard": return Hazard.new(spec, g)
		"arc_fault": return RelayService.ArcFault.new(spec, g)
		"sealed_pickup": return SealedPickup.new(spec, g)
		"line_belt": return LineForeman.Belt.new(spec, g)
		"trigger": return Trigger.new(spec, g)
		"altar": return Altar.new(spec, g)
		"weight": return Weight.new(spec, g)
		"svclift": return SvcLiftDoor.new(spec, g)
		"jam":
			if spec.has("openAfterSlideRight") and g.flags.get(spec.openAfterSlideRight, false):
				return null
			return JamShutter.new(spec, g)
		"laser": return LaserFence.new(spec, g)
		"anchor": return Anchor.new(spec, g)
		"setpiece": return SetPiece.new(spec, g)
	return null

## The pause menu and the world pickup use the same Ward Nine photo ID.
static func draw_guard_id(ctx: Ctx, x: float, y: float, k: float) -> void:
	var size := 20.0 * k
	ctx.image_region(Art.tex("obj_guard_id"), Rect2(0, 0, 90, 90), Rect2(x-size/2, y-size/2, size, size))

static func ellipse_pts(cx: float, cy: float, rx: float, ry: float, rot: float = 0.0, n: int = 20) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cr := cos(rot); var sr := sin(rot)
	for i in n:
		var a := float(i) / n * TAU
		var ex := cos(a) * rx; var ey := sin(a) * ry
		pts.push_back(Vector2(cx + ex * cr - ey * sr, cy + ex * sr + ey * cr))
	return pts

static func pts(arr: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in range(0, arr.size(), 2):
		p.push_back(Vector2(arr[i], arr[i + 1]))
	return p

## Detailed item art (tools_f4/item_icons.py from Grok renders): equipment, consumables, relic, vital coil.
const ITEM_ORDER := ["relic", "maxhp", "whip_mk1", "whip_mk2", "arc_chain", "coat_contractor", "coat_plated", "vestment", "signet", "archivist_band", "lumen", "coolant", "hypo", "tonic",
	"coat_hazard", "live_lash", "coat_hood", "coat_archive", "exec_wire", "coat_ward9", "board_ring"]

## Draws item id's art centred on (x, y), size in game px (<= 22 uses the 54 px atlas, else the 120 px one). False if no art.
const OBJECT_ICONS := ["dividend_band","clutch","recall","index_seal","audit_pin","triad","phase_cuff","vale_step",
	"relay_loop","slip_ring","glass_core","trauma_kit","deep_charge"]
static func draw_item_icon(ctx: Ctx, id, x: float, y: float, size: float = 18.0, a: float = 1.0) -> bool:
	if id=="maxmp" or id in OBJECT_ICONS:
		var art := "obj_neural_coil" if id == "maxmp" else "obj_"+str(id)
		ctx.image_region(Art.tex(art), Rect2(0, 0, 120, 120), Rect2(x-size/2, y-size/2, size, size), a)
		return true
	var i := ITEM_ORDER.find(String(id)) if id != null else -1
	if i < 0: return false
	var big := size > 22
	var tex: Texture2D = Art.tex("item_icons_big" if big else "item_icons")
	if tex == null: return false
	var n := 120.0 if big else 54.0
	if i * n >= tex.get_width(): return false
	ctx.image_region(tex, Rect2(i * n, 0, n, n), Rect2(roundf(x - size / 2), roundf(y - size / 2), size, size), a)
	return true

static func has_item_icon(id) -> bool:
	if id in OBJECT_ICONS: return Art.tex("obj_"+str(id)) != null
	if id == "maxmp": return Art.tex("obj_neural_coil") != null
	if id == null or not ITEM_ORDER.has(String(id)): return false
	var tex: Texture2D = Art.tex("item_icons")
	return tex != null and ITEM_ORDER.find(String(id)) * 54 < tex.get_width()

static func draw_sub_icon(ctx: Ctx, id: String, x: float, y: float, t: int = 0) -> void:
	ctx.save(); ctx.translate(roundf(x), roundf(y))
	if id == "dagger":
		ctx.poly_fill(pts([-4, 1, 4, -3, -2, 3]), "#c4d2ea")
		ctx.fill_rect(-1, -1, 3, 1, C.cyan); ctx.fill_rect(-5, 2, 3, 2, "#4a3222")
	elif id == "grenade":
		ctx.fill_rect(-2, -3, 5, 7, "#3a4a3a"); ctx.fill_rect(-2, -4, 5, 1, "#7c8aa8"); ctx.fill_rect(0, -5, 1, 1)
		ctx.fill_rect(0, 0, 1, 1, "#9cff6a")
	elif id == "disc":
		ctx.rotate(t * 0.1)
		for k in 4:
			ctx.rotate(PI / 2); ctx.poly_fill(pts([0, -1, 5, -2, 1, 1]), "#c4d2ea")
		ctx.fill_rect(-1, -1, 2, 2, C.magenta)
	ctx.restore()

# ===================================================================== base
class Base extends RefCounted:
	var o: Dictionary
	var type := ""
	var id = null
	var dead := false
	var t := 0
	var hittable := false
	var is_pickup := false
	func _init(spec: Dictionary, _g = null) -> void:
		o = spec
		type = String(spec.get("type", ""))
		id = spec.get("id")
	func gv(k: String, d = null):
		var v = o.get(k)
		return d if v == null else v
	func update(_g) -> void: t += 1
	func draw(_ctx: Ctx, _cam: Vector2, _g) -> void: pass
	func solid_box(): return null
	func box() -> Dictionary: return C.box(0, 0, 0, 0)
	func take_hit(_g, _dmg = 0) -> void: pass

# ===================================================================== lamp
class Lamp extends Base:
	var x: float; var y: float; var chain: int; var col: Color
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		x = spec.x * TS; y = spec.y * TS; hittable = true
		chain = int(gv("chain", 24)); col = C.col(gv("col", C.cyan))
	func box() -> Dictionary: return C.box(x - 5, y - 12, 10, 24)
	## Hanging data-lantern (Kwasi picked it Dec 11): a glass cylinder on a cable with neon rings and the company
	## mark. Sheet obj_lamp_data: intact / cracked / bursting, 18x31 game px each, cable attach at top centre.
	const LW := 18.0; const LH := 31.0
	var broken := 0
	var cable_top := -1.0
	func take_hit(g, _dmg = 0) -> void:
		if dead or broken > 0: return
		broken = 1; hittable = false
		g.fx.glass(x, y, C.cyan); g.fx.spark(x, y, 8, C.cyan, 2.2, 16); g.fx.spark(x, y + 4, 5, C.magenta, 1.8, 14)
		if g.audio.sfx("lamp_break") == null: g.audio.sfx("break")
		if gv("holds") != null:
			if gv("flag") != null: g.flags[o.flag] = true
			var drop := Pickup.new(o.holds)
			drop.magnetic = true
			g.ents.push_back(drop); g.fx.toast("Something was hidden inside!", C.sodium); return
		var d = roll_drop(gv("drop"), SubWeapons.owned(g.stats))
		if d != null: g.spawn_pickup(String(d), x, y + 6)
	## After the first pickup, weapon lanterns roll ordinary loot on every visit.
	static func roll_drop(spec_drop, owned: Array):
		# Guaranteed return dash on the far side of the Summit laser.
		if spec_drop == "mp": return "mp"
		if spec_drop != null and String(spec_drop).begins_with("sub:") and String(spec_drop).substr(4) not in owned:
			return spec_drop
		var r := randf()
		# Large-cell lanterns: 10% instead of the ordinary 45%. Misses stay empty.
		if r < (0.70 if spec_drop == "cell5" else 0.35): return null
		if r < 0.80: return "cell5" if spec_drop == "cell5" else "cell"
		if r < 0.88: return "hp"
		return "mp"
	func update(g) -> void:
		t += 1
		if broken > 0:
			broken += 1
			if broken > 22: dead = true
	func _cable_top(g) -> float:
		if cable_top < 0:
			var top := y - LH / 2.0
			var ty := int(floor((top - 1) / TS))
			var n := 0
			while ty >= 0 and not g.room.solid(int(floor(x / TS)), ty) and n < 12:
				ty -= 1; n += 1
			cable_top = float(ty + 1) * TS if n < 12 else top - float(gv("chain", 24))
		return cable_top
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		var px := roundf(x - cam.x); var py := roundf(y - cam.y)
		var fl := 1.0 if sin(g.time * 0.21 + x) > -0.85 else 0.4
		var sheet: Texture2D = Art.tex("obj_lamp_data")
		if sheet != null:
			var top := py - LH / 2.0
			var sway := sin(g.time * 0.03 + x * 0.1) * 0.6 if broken == 0 else 0.0
			var ct := roundf(_cable_top(g) - cam.y)
			if ct < top - 1:
				ctx.fill_rect(px - 0.33 + sway, ct, 0.67, top - ct + 1, "#05040a")
				ctx.fill_rect(px + 0.33 + sway, ct, 0.34, top - ct + 1, "#3a4058")
			var f := 0
			if broken > 0: f = 1 if broken < 5 else 2
			elif fl < 0.5: f = 1
			var a := 1.0 if broken < 10 else clampf(1.0 - (broken - 10) / 12.0, 0, 1)
			var fw := sheet.get_width() / 3.0
			ctx.image_region(sheet, Rect2(fw * f, 0, fw, sheet.get_height()), Rect2(px - LW / 2.0 + sway, top, LW, LH), a)
			if broken == 0:
				ctx.glow(px, py - 3, C.cyan, 22, 0.55 * fl)
				ctx.glow(px, py + 4, C.magenta, 12, 0.35 * fl)
				g.lights.push_back({"x": x, "y": y, "r": 40})
			elif broken < 8:
				ctx.glow(px, py, Color.WHITE, 26, 0.6 * (1.0 - broken / 8.0))
			return
		if broken > 0: return
		if gv("style") == "conduit":
			ctx.fill_rect(px - 6, py - 8, 12, 16, "#07040d")
			ctx.fill_rect(px - 5, py - 7, 10, 14, "#3a3650")
			ctx.fill_rect(px - 3, py - 5, 6, 10, "#1a1628")
			ctx.fill_rect(px - 1, py - 5, 2, 10, col if fl > 0.5 else C.shade(col, -0.5))
			ctx.fill_rect(px - 5, py - 7, 10, 1, "#7c8aa8"); ctx.fill_rect(px - 6, py - 2, 1, 4); ctx.fill_rect(px + 5, py - 2, 1, 4)
			ctx.glow(px, py, col, 22, 0.6 * fl)
			g.lights.push_back({"x": x, "y": y, "r": 34})
			return
		# Wall-mounted light pod (replaces the old hanging lantern): steel back plate bolted to the wall,
		# a short conduit feeding it from above, a glass housing with a bright tube, and a status LED.
		var dim := C.shade(col, -0.5)
		var lit: Color = col if fl > 0.5 else dim
		ctx.fill_rect(px - 0.67, py - 15, 1.34, 6, "#1c1a28")                 # conduit
		ctx.fill_rect(px - 1.67, py - 12, 3.34, 1, "#5a6280")                 # conduit clamp
		ctx.fill_rect(px - 6, py - 9, 12, 18, "#07040d")                       # outline
		ctx.fill_rect(px - 5.33, py - 8.33, 10.66, 16.66, "#2c3044")           # back plate
		ctx.fill_rect(px - 5.33, py - 8.33, 10.66, 0.67, "#7c8aa8")            # top edge highlight
		ctx.fill_rect(px + 4.67, py - 8.33, 0.67, 16.66, "#171a26")            # right edge shadow
		for b in [[-4.33, -7.33], [3.67, -7.33], [-4.33, 6.67], [3.67, 6.67]]:
			ctx.fill_rect(px + b[0], py + b[1], 0.67, 0.67, "#8a96b4")        # bolts
		ctx.fill_rect(px - 6.67, py - 6, 13.34, 1.34, "#3d4460")               # hood
		ctx.fill_rect(px - 6.67, py - 6, 13.34, 0.67, "#9aa6c4")
		ctx.fill_rect(px - 3.33, py - 4.33, 6.66, 10, "#0d0b16")               # housing
		ctx.fill_rect(px - 2.67, py - 3.67, 5.34, 8.67, C.rgba(col, 0.5 if fl > 0.5 else 0.18))
		ctx.fill_rect(px - 0.67, py - 3.33, 1.34, 8, Color.WHITE if fl > 0.5 else col)
		ctx.fill_rect(px - 2.67, py - 3.67, 0.67, 2.67, C.rgba(Color.WHITE, 0.35)) # glass glint
		ctx.fill_rect(px - 3.33, py + 0.33, 6.66, 0.67, "#0d0b16")             # cage bar
		ctx.fill_rect(px - 1, py + 6.67, 2, 0.67, lit)                          # status LED
		ctx.glow(px, py, col, 26, 0.7 * fl)
		g.lights.push_back({"x": x, "y": y, "r": 40})

# ============================================================ drop weight
## A hanging counterweight from the old Ostrander-Kiel cargo rails. Whip it to drop it:
## anything underneath takes a heavy hit (and Vosk is staggered). It winches back up.
class Weight extends Base:
	var x: float; var ax: float; var top: float; var hang_y: float; var y: float
	var vy := 0.0
	var state := "hang"
	var st := 0
	var hit := {}
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		x = spec.x * TS + 8; top = spec.y * TS
		hang_y = top + float(gv("chain", 64)); y = hang_y; hittable = true
	func box() -> Dictionary: return C.box(x - 8, y - 6, 16, 18)
	func take_hit(g, _dmg = 0) -> void:
		if state != "hang": return
		state = "fall"; st = 0; vy = 0.5; hit = {}
		g.audio.sfx("crack"); g.fx.spark(x, y - 6, 6, C.sodium, 1.6, 12)
	func crush_box() -> Dictionary: return C.box(x - 10, y, 20, 14)
	func update(g) -> void:
		t += 1; st += 1
		if state == "fall":
			vy = minf(vy + 0.35, 7.0); y += vy
			var cb := crush_box()
			for e in g.enemies:
				if e.dead or e.invuln or hit.has(e) or not C.overlap(cb, e.hurt_box()): continue
				hit[e] = true
				e.take_hit(g, 45.0, x)
				if e.has_method("stagger"): e.stagger(g, true)
				vy = -1.5
			if not hit.has(g.player) and C.overlap(cb, g.player.box()):
				hit[g.player] = true; g.player.hurt(14.0, x)
			var tx := int(floor(x / TS)); var ty := int(floor((y + 12) / TS))
			if g.room.solid(tx, ty) or y > g.room.ph:
				y = ty * TS - 12; state = "down"; st = 0
				g.fx.shake(4, 12); g.audio.sfx("clang")
				g.fx.debris(x, y + 12, 10, ["#5a5074", "#8a7fb0", "#ffa040"]); g.fx.smoke(x, y + 12, 4)
		elif state == "down":
			if st > 90:
				y -= 1.2
				if y <= hang_y:
					y = hang_y; state = "hang"; st = 0
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		var px := roundf(x - cam.x); var py := roundf(y - cam.y); var ty := roundf(top - cam.y)
		# chain
		var k := ty
		while k < py - 8:
			ctx.fill_rect(px - 1, k, 2, 3, "#4d4368"); ctx.fill_rect(px, k + 1, 1, 1, "#8a7fb0"); k += 4
		ctx.fill_rect(px - 4, ty, 8, 3, "#2a2438")
		# hook and shackle
		ctx.fill_rect(px - 2, py - 9, 4, 3, "#7c8aa8")
		# body: a riveted brass counterweight in a steel cage, company sigil lit in red
		ctx.poly_fill(Ents.pts([px - 7, py - 6, px + 7, py - 6, px + 9, py + 10, px - 9, py + 10]), "#07040d")
		ctx.poly_fill(Ents.pts([px - 6, py - 5, px + 6, py - 5, px + 8, py + 9, px - 8, py + 9]), "#6a4a2a")
		ctx.fill_rect(px - 6, py - 5, 12, 2, "#c08a4a"); ctx.fill_rect(px - 8, py + 7, 16, 2, "#3a2818")
		ctx.fill_rect(px - 5, py - 3, 1, 11, "#a87a44"); ctx.fill_rect(px + 4, py - 3, 1, 11, "#3a2818")
		for rv in [-5, 5]:
			ctx.px(px + rv, py - 4, "#ffd28a"); ctx.px(px + rv, py + 7, "#ffd28a")
		var lit: Color = C.red if state == "hang" else C.shade(C.red, -0.5)
		ctx.fill_rect(px - 3, py, 6, 4, "#1a1220"); ctx.fill_rect(px - 2, py + 1, 1, 2, lit); ctx.fill_rect(px + 1, py + 1, 1, 2, lit); ctx.fill_rect(px - 1, py + 2, 2, 1, lit)
		if state == "hang":
			ctx.glow(px, py + 2, C.red, 14, 0.35 + 0.15 * sin(g.time * 0.1))
			if (g.time >> 3) % 2 == 0: ctx.px(px, py - 12, C.sodium)

# ================================================================== pickups
class Pickup extends Base:
	const PULL_RADIUS := 5.0 * C.TS
	var magnetic := false
	var pull_speed := 0.0
	var kind := ""
	var x := 0.0; var y := 0.0; var vx := 0.0; var vy := 0.0
	var life := INF
	var landed := false
	var floating := false
	var missing_art := false
	var flag = null
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		is_pickup = true
		kind = String(spec.get("kind", "item")); x = spec.x; y = spec.y
		floating = bool(spec.get("float", false)); flag = spec.get("flag")
		magnetic = not floating or spec.get("drop", false)
		vy = 0.0 if floating else -2.2
		vx = 0.0 if floating else C.rnd(-0.6, 0.6)
		life = INF if (floating or kind == "item" or kind == "sub") else 600.0
		if spec.get("delay", false): t = -40
	func box() -> Dictionary: return C.box(x - 6, y - 7, 12, 12)
	func update(g) -> void:
		if kind == "sub" and id in SubWeapons.owned(g.stats):
			dead = true
			return
		t += 1
		# Let the drop pop out first. Once caught, follow a running player.
		var p = g.player
		if magnetic and t > 8 and p.state != "dead" and g.state == "play" and not g.cutscene:
			var target := Vector2(p.x, p.y - p.box().h * 0.5)
			var pos := Vector2(x, y)
			if pull_speed > 0.0 or pos.distance_squared_to(target) <= PULL_RADIUS * PULL_RADIUS:
				pull_speed = minf(pull_speed + 0.65, 7.0)
				pos = pos.move_toward(target, pull_speed)
				x = pos.x; y = pos.y
				if t > 15 and C.overlap(box(), p.box()): collect(g)
				return
		if not floating:
			if not landed:
				vy = minf(vy + 0.15, 3); y += vy; x += vx
				var tx := int(floor(x / TS)); var ty := int(floor((y + 5) / TS))
				var c: String = g.room.ch(tx, ty)
				if (g.room.solid(tx, ty) or c == "=") and vy > 0:
					y = ty * TS - 5; landed = true; vy = 0
				if g.room.solid(int(floor(x / TS)), int(floor(y / TS))): vx = -vx
				if y > g.room.ph: dead = true
			life -= 1
			if life <= 0: dead = true
		if t > 15 and C.overlap(box(), g.player.box()) and g.player.state != "dead": collect(g)
	func collect(g) -> void:
		var s: Dictionary = g.stats
		dead = true
		if flag != null: g.flags[flag] = true
		match kind:
			"cell", "cell5":
				var amount := (5 if kind == "cell5" else 1) + int(Items.gear(s,"cell_bonus"))
				var gain := mini(99 - int(s.cells), amount)
				s.cells += gain
				g.audio.sfx("cell")
				g.fx.num(x, y - 8, "+%d" % gain, C.cyan)
			"hp":
				s.hp = mini(Items.max_hp(s), int(s.hp) + 20); g.audio.sfx("pickup"); g.fx.num(x, y - 8, "+20", C.green)
			"mp":
				s.mp = mini(Items.max_mp(s), int(s.mp) + 20); g.audio.sfx("pickup")
			"maxmp":
				s.baseMp = int(s.baseMp) + 10; s.mp = Items.max_mp(s); g.audio.sfx("levelup"); g.fx.show_banner("NEURAL COIL", "MAX MP +10", C.cyan)
			"maxhp":
				s.baseHp = int(s.baseHp) + 20; s.hp = Items.max_hp(s); g.audio.sfx("levelup"); g.fx.show_banner("VITAL COIL", "MAX HP +20", C.green)
			"sub":
				SubWeapons.collect(g, String(id), x, y)
			"power":
				Powers.collect(g, String(id), x, y)
			"item":
				s.inv[id] = int(s.inv.get(id, 0)) + 1; g.audio.sfx("pickup")
				var it: Dictionary = Items.ITEMS[id]
				if it.has("slot"): g.fx.show_banner(it.name, it.desc, C.sodium, 170)
				else: g.fx.toast(it.name + " obtained", C.sodium)
			"relic":
				s.dash = true; g.audio.sfx("relic"); g.fx.flash = 20; g.fx.flash_col = C.cyan
				g.fx.show_banner("KINETIC DASH", "SHIFT/B BREAKS SEALS. UP + V/LT: SKY PULSE.", C.cyan, 300)
			"badge":
				g.flags.got_override_badge = true
				g.audio.sfx("relic"); g.fx.flash = 20; g.fx.flash_col = Color("#ffb040")
				g.fx.show_banner("OVERRIDE BADGE", "THE CORE LIFT WILL TAKE IT", Color("#ffb040"), 220)
			"guard_id":
				g.flags.got_guard_id = true
				g.audio.sfx("relic"); g.fx.flash = 12; g.fx.flash_col = Color("#3fd6c8")
				g.fx.show_banner("OLD GUARD ID", "KEY ITEM. SEE ITEMS IN THE MENU", Color("#3fd6c8"), 200)
				g.dialog = {"lines": ["A scuffed Ostrander-Kiel ID card, taped inside a maintenance locker. WARD NINE SECURITY. KRALL, T.",
					"There's a squad photo laminated on the back. Five guards in teal patches, squinting into the sun.",
					"Zaeden Neal in the middle, arm around Tobin, grinning like he owns the tower.",
					"@TOBIN: ...I left this here. The night before. I never came back for it."], "i": 0, "t": 0, "speaker": "TOBIN", "kind": "lore"}
				g.state = "intro"
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		if life < 120 and (t >> 2) % 2: return
		var bob := 0.0
		if floating or landed: bob = sin(t * 0.08) * (2.0 if floating else 0.6)
		var px := roundf(x - cam.x); var py := roundf(y - cam.y + bob)
		if kind == "power":
			if t < 0: return
			Powers.draw_pickup(ctx, g, self, px, py)
		elif kind == "cell" or kind == "cell5":
			# power cell: glass capsule in a steel/bronze cage, plasma level pulsing (art: obj_cell.png)
			var big := kind == "cell5"
			var w := 11.0 if big else 8.0; var h := 16.0 if big else 12.0
			var src := Rect2(24, 0, 33, 48) if big else Rect2(0, 12, 24, 36)
			var pulse := 0.5 + 0.5 * sin(t * 0.12)
			ctx.glow(px, py, C.cyan, (18.0 if big else 12.0) + pulse * 3, 0.45 + pulse * 0.25)
			ctx.image_region(Art.tex("obj_cell"), src, Rect2(px - w / 2, py - h / 2, w, h))
			var gy := py - h / 2 + 3 + fmod(t * 0.35, h - 6)
			ctx.fill_rect(px - w / 2 + 2, gy, w - 4, 1, C.rgba(Color.WHITE, 0.35 * pulse))
			if (t >> 4) % 5 == 0: ctx.fill_rect(px + w / 2 - 3, py - h / 2 + 3, 1, 1, Color.WHITE)
		elif kind == "hp" or kind == "mp":
			var fl: Color = C.red if kind == "hp" else C.magenta
			ctx.glow(px, py, fl, 13, 0.55)
			Ents.draw_item_icon(ctx, "hypo" if kind == "hp" else "tonic", px, py, 15)
		elif kind == "guard_id":
			# Tobin's old Ward Nine ID: a teal-striped card with a tiny squad photo, turning slowly in a soft light
			var col := Color("#3fd6c8")
			var pulse := 0.5 + 0.5 * sin(t * 0.08)
			ctx.glow(px, py, col, 22 + pulse * 4, 0.55 + pulse * 0.2)
			var sw := absf(cos(t * 0.03)) * 0.7 + 0.3
			ctx.save(); ctx.translate(px, py); ctx.scale(sw, 1)
			Ents.draw_guard_id(ctx, 0, 0, 1.0)
			ctx.restore()
			g.lights.push_back({"x": x, "y": y, "r": 28})
		elif kind == "badge" and Art.tex("obj_override_badge") != null:
			# Charlez's Override Badge: the card turning slowly on an amber pillar
			var col := Color("#ffb040")
			var pulse := 0.5 + 0.5 * sin(t * 0.08)
			ctx.fill_rect(px - 6, py - 18, 12, 30, C.rgba(col, 0.05 + 0.04 * pulse))
			ctx.glow(px, py, col, 30 + pulse * 5, 0.8 + pulse * 0.2)
			ctx.glow(px, py, Color("#fff0c0"), 12, 0.5)
			ctx.poly_stroke(Ents.ellipse_pts(px, py + 14, 13, 3, 0.0), C.rgba(col, 0.7), 1)
			var halo := PackedVector2Array()
			for k in 6:
				var a := PI / 6 + k * PI / 3 + t * 0.015
				halo.push_back(Vector2(px + cos(a) * 16, py + sin(a) * 16))
			ctx.poly_stroke(halo, C.rgba(col, 0.6), 1)
			var sw := absf(cos(t * 0.03)) * 0.7 + 0.3
			ctx.save(); ctx.translate(px, py); ctx.scale(sw, 1)
			ctx.image_region(Art.tex("obj_override_badge"), Rect2(0, 0, 60, 60), Rect2(-13, -13, 26, 26))
			ctx.restore()
			if (t >> 3) % 7 == 0: ctx.fill_rect(px + 5, py - 6, 1, 1, Color.WHITE)
			g.lights.push_back({"x": x, "y": y, "r": 36})
		elif kind == "sub":
			# the weapon itself floating in a slow-turning hex halo
			var sw: Dictionary = Items.SUBWEAPONS[id]
			var sc: Color = C.col(sw.col)
			ctx.glow(px, py, sc, 22, 0.55 + sin(t * 0.1) * 0.15)
			var hx := SubWeapons._hex(px, py, 11)
			var rot := PackedVector2Array()
			for v in hx: rot.push_back(Vector2(px, py) + (v - Vector2(px, py)).rotated(t * 0.02))
			ctx.poly_stroke(rot, C.rgba(sc, 0.55), 1)
			SubWeapons.draw_icon(ctx, String(id), px, py, 18)
			if (t >> 3) % 6 == 0: ctx.fill_rect(px + 4, py - 6, 1, 1, Color.WHITE)
			g.lights.push_back({"x": x, "y": y, "r": 30})
		elif Ents.has_item_icon(kind if kind != "item" else id):
			# granted item: its own art floating in a slow-turning hex halo, on a soft light pillar
			var col: Color = C.cyan if kind in ["relic", "maxmp"] else (Color("#ff4f7a") if kind == "maxhp" else C.sodium)
			var pulse := 0.5 + 0.5 * sin(t * 0.08)
			ctx.fill_rect(px - 5, py - 16, 10, 26, C.rgba(col, 0.05 + 0.04 * pulse))
			ctx.glow(px, py, col, 26 + pulse * 4, 0.55 + pulse * 0.2)
			var hx := Ents.ellipse_pts(px, py + 9, 10, 2.5, 0.0)
			ctx.poly_stroke(hx, C.rgba(col, 0.5), 1)
			var halo := PackedVector2Array()
			for k in 6:
				var a := PI / 6 + k * PI / 3 + t * 0.015
				halo.push_back(Vector2(px + cos(a) * 13, py + sin(a) * 13))
			ctx.poly_stroke(halo, C.rgba(col, 0.45), 1)
			Ents.draw_item_icon(ctx, kind if kind != "item" else id, px, py, 20)
			if (t >> 3) % 7 == 0: ctx.fill_rect(px + 5, py - 7, 1, 1, Color.WHITE)
			g.lights.push_back({"x": x, "y": y, "r": 36})
		else:
			if not missing_art:
				missing_art = true
				push_error("Missing pickup artwork: %s / %s" % [kind, id])
			Ents.draw_item_icon(ctx, "relic", px, py, 18)

# ===================================================================== lift
class Lift extends Base:
	var w: float; var px: float; var py: float
	var a: Vector2; var b: Vector2
	var u := 0.0; var dir := 1; var wait := 60; var speed: float; var dx := 0.0; var dy := 0.0; var mode: String
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		w = float(gv("w", 3)) * TS; px = spec.x * TS; py = spec.y * TS
		a = Vector2(px, py); b = Vector2(float(gv("x2", spec.x)) * TS, float(gv("y2", spec.y)) * TS)
		speed = float(gv("speed", 0.9)); mode = String(gv("mode", "loop"))
	func solid_box(): return {"x": px, "y": py, "w": w, "h": 6.0, "kind": "top", "dy": dy, "ent": self}
	func update(g) -> void:
		t += 1
		var p = g.player
		var riding: bool = p.ground and p.plat != null and p.plat.get("ent") == self
		var ox := px; var oy := py
		var L := maxf(1.0, a.distance_to(b))
		if mode == "ride" and not riding and u <= 0: wait = 20
		if wait > 0: wait -= 1
		else:
			u += (dir * speed) / L
			if u >= 1:
				u = 1; dir = -1; wait = 70; g.audio.sfx("clunk")
			if u <= 0:
				u = 0; dir = 1; wait = 70; g.audio.sfx("clunk")
		px = a.x + (b.x - a.x) * u; py = a.y + (b.y - a.y) * u
		dx = px - ox; dy = py - oy
		if riding:
			p.x += dx; p.y += dy
		# carry enemies standing on it too
		for e in g.enemies:
			if not e.dead and e.ground and e.plat != null and e.plat.get("ent") == self:
				e.x += dx; e.y += dy
	func draw(ctx: Ctx, cam: Vector2, _g) -> void:
		var x := roundf(px - cam.x); var y := roundf(py - cam.y)
		ctx.line(x + 4.5, y - 46, x + 4.5, -2, "#1c1a2a"); ctx.line(x + w - 3.5, y - 46, x + w - 3.5, -2, "#1c1a2a")
		# steel cage frame above the glass car, tall enough to hold a rider
		ctx.fill_rect(x + 2, y - 44, 3, 28, "#2a3042"); ctx.fill_rect(x + 2, y - 44, 1, 28, "#59627e")
		ctx.fill_rect(x + w - 5, y - 44, 3, 28, "#2a3042"); ctx.fill_rect(x + w - 5, y - 44, 1, 28, "#59627e")
		ctx.fill_rect(x, y - 47, w, 4, "#2a3042"); ctx.fill_rect(x, y - 47, w, 1, "#6a7594"); ctx.fill_rect(x, y - 44, w, 1, "#141824")
		ctx.fill_rect(x + 6, y - 42, w - 12, 1, C.rgba(C.cyan, 0.35))
		var car: Texture2D = Art.tex("obj_lift_car")
		if car != null:
			# painted glass lift car; its floor line sits on the platform top (y)
			ctx.image_region(car, Rect2(0, 0, car.get_width(), car.get_height()), Rect2(x, y - 18, w, car.get_height() / C.PX))
		else:
			ctx.fill_rect(x - 1, y - 1, w + 2, 8, "#07040d")
			ctx.fill_rect(x, y, w, 5, "#4a5068")
			ctx.fill_rect(x, y, w, 1, "#9aa3bf")
		var lc: Color = C.red if wait > 0 else C.green
		ctx.fill_rect(x + w / 2 - 2, y - 46, 4, 2, lc)
		ctx.glow(x + w / 2, y - 45, lc, 8, 0.6)

# ================================================================== crumble
class Crumble extends Base:
	var state := "solid"; var px: float; var py: float; var w: float
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		px = spec.x * TS; py = spec.y * TS; w = float(spec.w) * TS
	func solid_box():
		if state == "gone": return null
		return {"x": px, "y": py, "w": w, "h": float(TS), "kind": "solid", "ent": self}
	func update(g) -> void:
		t += 1
		var p = g.player
		if state == "solid" and p.ground and p.plat != null and p.plat.get("ent") == self:
			state = "shake"; t = 0; g.audio.sfx("rumble")
		if state == "shake" and t > int(gv("delay", 26)):
			state = "gone"; g.audio.sfx("collapse"); g.fx.shake(2, 10)
			var i := 0
			while i < w:
				g.fx.debris(px + i, py + 4, 3, ["#3a3150", "#c4d2ea", "#1b1530"]); i += 8
	func draw(ctx: Ctx, cam: Vector2, _g) -> void:
		if state == "gone": return
		var sx := 0.0
		if state == "shake": sx = 1.0 if (t >> 1) % 2 else -1.0
		var i := 0
		while i < w:
			var x := roundf(px + i - cam.x + sx); var y := roundf(py - cam.y)
			var cr: Texture2D = Art.tex("obj_crumble")
			if cr != null: ctx.image_region(cr, Rect2(0, 0, cr.get_width(), cr.get_height()), Rect2(x, y, TS, TS))
			else: ctx.image(Ents.tile("G", (i / TS) % 3), x, y)
			ctx.fill_rect(x, y, TS, 1, "#a9b8d8")
			ctx.fill_rect(x + 4, y + 2, 1, 5, "#07040d"); ctx.fill_rect(x + 5, y + 6, 1, 4); ctx.fill_rect(x + 11, y + 3, 1, 6)
			ctx.fill_rect(x + 2, y + 1, 12, 1, C.rgba(C.sodium, 0.6))
			i += TS

# ================================================================ breakwall
class BreakWall extends Base:
	var hp := 3; var px: float; var py: float; var w: float; var h: float; var shk := 0
	## "hidden": the wall is disguised as the room's own wall (copied from "mimic_dy" tiles above), so only a
	## Signal Scan, or a lucky whip, finds it.
	var hidden := false; var mimic_dy := -3
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		hittable = true
		hidden = bool(gv("hidden", false)); mimic_dy = int(gv("mimic_dy", -3))
		px = spec.x * TS; py = spec.y * TS; w = float(gv("w", 1)) * TS; h = float(gv("h", 3)) * TS
		if g != null and g.flags.get(gv("flag", ""), false): dead = true
	func box() -> Dictionary: return C.box(px, py, w, h)
	## Stash covers (holding an item) leave the painted wall as it is and never block the way.
	func solid_box():
		if gv("holds") != null: return null
		return {"x": px, "y": py, "w": w, "h": h, "kind": "solid", "ent": self}
	func take_hit(g, _dmg = 0) -> void:
		hp -= 1; shk = 8; g.audio.sfx("rubble")
		g.fx.debris(px + w / 2, py + h / 2, 5)
		if hp <= 0:
			dead = true; g.flags[o.flag] = true; g.audio.sfx("collapse"); g.fx.shake(3, 12)
			var k := 0
			while k < h:
				g.fx.debris(px + w / 2, py + k, 6); k += 8
			if gv("holds") != null:
				g.ents.push_back(Pickup.new(o.holds)); g.fx.toast("Something was hidden behind it!", C.sodium)
			else: g.fx.toast("A hidden passage!", C.sodium)
	func update(_g) -> void:
		t += 1
		if shk > 0: shk -= 1
	func draw(ctx: Ctx, cam: Vector2, _g) -> void:
		var sx := 0.0
		if shk: sx = 1.0 if (shk >> 1) % 2 else -1.0
		if gv("holds") != null:
			_draw_stash(ctx, cam, sx); return
		if hidden and _g != null and _g.room != null:
			var rt: Texture2D = _g.room.tex_hi if _g.room.tex_hi != null else _g.room.tex
			var k: float = C.PX if _g.room.tex_hi != null else 1.0
			ctx.image_region(rt, Rect2(px * k, (py + mimic_dy * TS) * k, w * k, h * k), Rect2(roundf(px - cam.x + sx), roundf(py - cam.y), w, h))
			if hp < 3:   # cracks start to show once it's been hit
				for c in (3 - hp) * 3:
					var cx := px + fmod(c * 7.3, w - 2); var cy := py + fmod(c * 13.7, h - 4)
					ctx.fill_rect(roundf(cx - cam.x + sx), roundf(cy - cam.y), 1, 4, Color(0, 0, 0, 0.6))
			return
		var bw: Texture2D = Art.tex("obj_breakwall")
		var j := 0
		while j < h:
			var i := 0
			while i < w:
				if bw != null:
					# cracked concrete panel with exposed rebar (16 x 48 per piece)
					var ph := minf(48.0, h - j)
					ctx.image_region(bw, Rect2(0, 0, bw.get_width(), ph * C.PX), Rect2(roundf(px + i - cam.x + sx), roundf(py + j - cam.y), TS, ph))
				else:
					ctx.image(Ents.tile("K", int((i + j) / TS) % 3), roundf(px + i - cam.x + sx), roundf(py + j - cam.y))
				i += TS
			j += 48 if bw != null else TS

	## Cracks drawn straight onto the room art: a few jagged dark lines (more after each hit) with a thin edge of light
	## leaking through. Disguised stashes show nothing until they're hit.
	func _draw_stash(ctx: Ctx, cam: Vector2, sx: float) -> void:
		var n := (3 - hp) * 2 + (0 if hidden else 3)
		if n <= 0: return
		var ox := px - cam.x + sx; var oy := py - cam.y
		for c in n:
			var cx := ox + 4.0 + fmod(c * 11.3 + 3.0, w - 8.0); var cy := oy + 6.0 + fmod(c * 17.9, h - 16.0)
			var line := PackedVector2Array([Vector2(cx, cy)])
			for k in 4:
				cx += fmod(c * 5.7 + k * 3.1, 5.0) - 2.5; cy += 2.0 + fmod(c * 2.3 + k, 2.0)
				line.push_back(Vector2(cx, cy))
			ctx.poly_stroke(line, Color(0.02, 0.01, 0.04, 0.75), 1, false)
			if not hidden and c % 2 == 0:
				var lp := line[2]
				ctx.fill_rect(roundf(lp.x + 1), roundf(lp.y), 1, 2, Color(1.0, 0.85, 0.55, 0.35 + 0.2 * sin(t * 0.07 + c)))
		if not hidden: ctx.glow(ox + w / 2, oy + h * 0.55, Color(1.0, 0.8, 0.5), w * 0.6, 0.06 + 0.03 * sin(t * 0.05))

# ================================================================== barrier
class Barrier extends Base:
	var gref; var px: float; var py: float; var w := 8.0; var h: float; var warned := false
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		gref = g; hittable = true
		px = spec.x * TS + 4; py = spec.y * TS; h = float(gv("h", 3)) * TS
		if gv("w") != null: px = spec.x * TS; w = float(o.w) * TS
		if g != null and g.flags.get(gv("flag", ""), false): dead = true
	func box() -> Dictionary: return C.box(px, py, w, h)
	func solid_box(): return {"x": px, "y": py, "w": w, "h": h, "kind": "solid", "ent": self, "onPush": push}
	func push(b) -> void:
		if b == gref.player and b.state == "dash": shatter(gref)
	func shatter(g) -> void:
		if dead: return
		dead = true; g.flags[o.flag] = true
		g.audio.sfx("break"); g.audio.sfx("collapse"); g.fx.shake(3, 12); g.hitstop = 4
		var k := 0
		while k < h:
			g.fx.glass(px + w / 2, py + k, C.cyan); k += 6
		if gv("holds") != null:
			g.ents.push_back(Pickup.new(o.holds)); g.fx.toast("The seal shatters!", C.sodium)
	func take_hit(g, _dmg = 0) -> void:
		g.audio.sfx("tink"); g.fx.spark(px + w / 2, py + h / 2, 4, C.cyan)
		if not warned:
			warned = true; g.fx.toast("Kinetic seal. Needs a dash impact.", C.cyan)
	func update(g) -> void:
		t += 1; gref = g
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		var x := roundf(px - cam.x); var y := roundf(py - cam.y)
		var bw := w + 6.0
		if w > 8.0: ctx.fill_rect(x, y, w, h, Color(0.2, 0.9, 1.0, 0.08))
		ctx.fill_rect(x - 3, y - 4, bw, 5, "#2b3046"); ctx.fill_rect(x - 3, y + h - 1, bw, 5)
		ctx.fill_rect(x - 3, y - 4, bw, 1, "#7c8aa8")
		var nl := 4 if w <= 8.0 else int(w / 4.0)
		for k in nl:
			var line := PackedVector2Array()
			var yy := 0
			var lx := 1.0 + k * 2.0 if w <= 8.0 else 2.0 + k * (w - 4.0) / maxf(1.0, nl - 1)
			while yy <= h:
				line.push_back(Vector2(x + lx + sin(yy * 0.4 + g.time * 0.3 + k) * 1.5, y + yy)); yy += 4
			ctx.poly_stroke(line, C.rgba(C.cyan if k % 2 else C.magenta, 0.8 if w <= 8.0 else 0.45), 1, false)
		ctx.glow(x + w / 2, y + h / 2, C.cyan, 28, 0.5 + sin(g.time * 0.2) * 0.15)

# ===================================================================== gate
class Gate extends Base:
	var px: float; var py: float; var w := float(TS); var h: float
	var open := false; var lift := 0.0; var msg_t := 0; var kind := ""
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		px = spec.x * TS; py = spec.y * TS; h = float(gv("h", 3)) * TS; kind = String(gv("kind", ""))
		var fl: Dictionary = g.flags if g != null else {}
		if gv("openIf") != null and fl.get(o.openIf, false): open = true
		elif gv("closedIf") != null and fl.get(o.closedIf, false): open = false
		else: open = bool(fl.get(o.flag, false)) if gv("flag") != null else not bool(gv("closed", false))
		lift = h if open else 0.0
	func solid_box():
		if lift >= h - 2: return null
		return {"x": px, "y": py, "w": w, "h": h - lift, "kind": "solid", "ent": self}
	func set_open(g, v: bool) -> void:
		if open != v:
			open = v; g.audio.sfx("door")
	func update(g) -> void:
		t += 1
		if msg_t > 0: msg_t -= 1
		if (gv("flag") != null and g.flags.get(o.flag, false)) or (gv("openIf") != null and g.flags.get(o.openIf, false)): open = true
		var p = g.player
		if kind == "lock" and not open:
			var near: bool = absf(p.x - (px + 8)) < 26 and p.y > py and p.y <= py + h + 2
			if near:
				var from_side := "L" if p.x < px else "R"
				var needs = gv("needs")
				if from_side == gv("openSide") and (needs == null or g.stats.get(needs, false) or g.flags.get(needs, false)):
					g.flags[o.flag] = true; open = true; g.audio.sfx("door")
					g.fx.toast(gv("openMsg", "Emergency release engaged."), C.green)
				elif msg_t == 0:
					msg_t = 240; g.fx.toast(gv("lockMsg", "Sealed. The release is on the other side."), C.red)
		var target := h if open else 0.0
		if lift != target:
			lift = minf(h, lift + 1.5) if open else maxf(0.0, lift - 4)
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		var x := roundf(px - cam.x); var y := roundf(py - cam.y)
		var hh := h - lift
		if not gv("bare", false):   # bare: a painted set piece above it already houses the shutter
			ctx.fill_rect(x - 2, y - 6, w + 4, 6, "#2c2540")
			ctx.fill_rect(x - 2, y - 6, w + 4, 1, "#5a4f7c")
		if hh <= 0: return
		if gv("tex") != null:   # painted slab (spec: tex, vtop = housing bottom px, vw = drawn width); rises into its housing
			var tex: Texture2D = Art.tex(String(o.tex))
			if tex != null:
				var tw := float(tex.get_width()); var th := float(tex.get_height())
				var vis := roundf(th / 3.0 * hh / h)
				var vw := float(gv("vw", tw / 3.0))
				var vy := roundf(float(gv("vtop", py)) - cam.y)
				ctx.image_region(tex, Rect2(0, th - vis * 3.0, tw, vis * 3.0), Rect2(roundf(x + w / 2.0 - vw / 2.0), vy, vw, vis))
				return
		if kind == "shutter":
			var k := 1
			while k < w:
				ctx.fill_rect(x + k - 1, y, 3, hh, "#07040d"); ctx.fill_rect(x + k, y, 1, hh, "#5a6278"); k += 4
			var yy := 6
			while yy < hh:
				ctx.fill_rect(x, y + yy, w, 2, "#3a4058"); yy += 12
			k = 2
			while k < w:
				ctx.fill_rect(x + k, y + hh - 3, 1, 3, C.red); k += 4
			ctx.glow(x + 8, y + hh - 2, C.red, 14, 0.5)
		else:
			ctx.fill_rect(x, y, w, hh, "#07040d")
			ctx.fill_rect(x + 1, y, w - 2, hh, "#3a3f56")
			var yy := 4
			while yy < hh:
				ctx.fill_rect(x + 1, y + yy, w - 2, 2, "#5a6278"); ctx.fill_rect(x + 2, y + yy, 1, 1, "#9aa3bf"); ctx.fill_rect(x + w - 3, y + yy, 1, 1); yy += 10
			var col: Color = C.green if open else (C.red if (g.time >> 4) % 2 else Color("#a01828"))
			var ly := y + minf(hh - 10, 18)
			ctx.fill_rect(x + 4, ly, 8, 10, "#07040d")
			ctx.fill_rect(x + 6, ly + 2, 4, 3, col); ctx.fill_rect(x + 7, ly + 5, 2, 3)
			ctx.glow(x + 8, ly + 5, col, 16, 0.6)

# ===================================================================== save
class SavePoint extends Base:
	var px: float; var py: float; var flash := 0; var near := false
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		px = spec.x * TS; py = spec.y * TS
	func box() -> Dictionary: return C.box(px - 12, py - 40, 24, 40)
	func update(g) -> void:
		t += 1
		if flash > 0: flash -= 1
		var p = g.player
		near = C.overlap(box(), p.box()) and p.ground
		if near and g.input.pressed.up and p.state == "stand":
			g.save_game(self); flash = 60
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		var x := roundf(px - cam.x); var y := roundf(py - cam.y)
		var pulse := 0.5 + 0.3 * sin(g.time * 0.08) + (0.5 if flash else 0.0)
		var sv: Texture2D = Art.tex("obj_save")
		if sv != null:
			# data kiosk save terminal with a floor ring
			var sh := sv.get_height() / C.PX
			ctx.image_region(sv, Rect2(0, 0, sv.get_width(), sv.get_height()), Rect2(x - 12, y - sh + 2, 24, sh))
			ctx.fill_rect(x - 5, y - sh + 8, 10, 1, C.rgba(C.cyan, clampf(pulse, 0, 1)))
		else:
			ctx.poly_fill(Ents.pts([x - 11, y, x - 12, y - 30, x, y - 46, x + 12, y - 30, x + 11, y]), "#07040d")
			ctx.poly_fill(Ents.pts([x - 10, y - 1, x - 11, y - 30, x, y - 44, x + 11, y - 30, x + 10, y - 1]), "#3a3150")
			ctx.poly_fill(Ents.pts([x - 6, y - 4, x - 7, y - 28, x, y - 37, x + 7, y - 28, x + 6, y - 4]), C.rgba(C.cyan, clampf(0.25 + pulse * 0.3, 0, 1)))
			ctx.fill_rect(x - 1, y - 30, 3, 3, C.rgba(C.cyanD, 0.9)); ctx.fill_rect(x - 2, y - 26, 5, 10); ctx.fill_rect(x - 3, y - 16, 2, 10); ctx.fill_rect(x + 2, y - 16, 2, 10)
			ctx.fill_rect(x - 12, y - 30, 24, 2, "#7c8aa8"); ctx.fill_rect(x - 1, y - 46, 2, 4)
			ctx.fill_rect(x - 14, y - 3, 28, 3, "#5a6278")
			for k in [-1, 1]:
				var c := PackedVector2Array()
				var p0 := Vector2(x + k * 11, y - 20); var cp := Vector2(x + k * 20, y - 10); var p1 := Vector2(x + k * 22, y)
				for i in 9:
					var u := i / 8.0
					c.push_back(p0.lerp(cp, u).lerp(cp.lerp(p1, u), u))
				ctx.poly_stroke(c, "#1c1a2a", 1, false)
		ctx.glow(x, y - 22, C.cyan, 34, pulse * 0.8)
		g.lights.push_back({"x": px, "y": py - 20, "r": 60})
		if near: ctx.text("UP: SAVE", x, y - 56, C.cyan, 1, "center")

# ================================================================= teleport
class Teleport extends Base:
	var px: float; var py: float; var near := false; var other_known := false
	## Pads with "showIf" stay hidden until that flag is set, then materialise (appear counts up from 0).
	var shown := true; var appear := 999
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		px = spec.x * TS; py = spec.y * TS
		if spec.has("showIf") and g != null and not g.flags.get(String(spec.showIf), false):
			shown = false
	func box() -> Dictionary: return C.box(px - 14, py - 30, 28, 30)
	func update(g) -> void:
		if not shown:
			if not g.flags.get(String(o.showIf), false): return
			shown = true; appear = 0
			g.fx.spark(px, py - 12, 24, C.cyan, 2.6, 26); g.audio.sfx("teleport")
		appear += 1
		t += 1
		g.flags["tp_" + String(id)] = true
		var p = g.player
		near = C.overlap(box(), p.box()) and p.ground
		var other: bool = g.flags.get("tp_" + String(o.target), false)
		if near and other and g.input.pressed.up and p.state == "stand": g.teleport(String(o.targetRoom), String(o.target))
		other_known = other
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		if not shown: return
		var x := roundf(px - cam.x); var y := roundf(py - cam.y)
		if appear < 40:
			# materialising: a light column that the pad builds inside
			var k := 1.0 - appear / 40.0
			ctx.fill_rect(x - 16, y - 120, 32, 120, C.rgba(C.cyan, 0.35 * k))
			ctx.glow(x, y - 20, C.cyan, 50, 0.8 * k)
			if appear < 20: return
		var lit: Color = C.cyan if other_known else Color("#12464f")
		for k in [-1, 1]:
			# flat-topped steel emitter posts
			ctx.fill_rect(x + k * 15 - 2, y - 30, 4, 28, "#2a3042")
			ctx.fill_rect(x + k * 15 - 2, y - 30, 1, 28, "#59627e")
			ctx.fill_rect(x + k * 15 - 3, y - 32, 6, 2, "#59627e")
			ctx.fill_rect(x + k * 15 - 3, y - 31, 6, 1, "#1a1e2c")
			ctx.fill_rect(x + k * 15 - 1, y - 24, 2, 14, lit)
		var pad: Texture2D = Art.tex("obj_teleport_pad")
		if pad != null:
			ctx.image_region(pad, Rect2(0, 0, pad.get_width(), pad.get_height()), Rect2(x - 18, y - 9, 36, pad.get_height() / C.PX))
		else:
			ctx.poly_fill(Ents.ellipse_pts(x, y - 3, 14, 3), "#3a3150")
		if other_known:
			for k in 3:
				var yy := y - 4 - fmod(g.time * 0.6 + k * 10, 28.0)
				ctx.fill_rect(x - 8, roundf(yy), 16, 1, C.rgba(C.cyan, 0.5))
			ctx.glow(x, y - 12, C.cyan, 30, 0.5)
		if near: ctx.text("UP: TELEPORT" if other_known else "LINK OFFLINE", x, y - 46, C.cyan if other_known else Color("#7f8fb0"), 1, "center")

# =================================================================== hazard
class Hazard extends Base:
	var px: float; var py: float; var w: float; var h: float
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		px = spec.x * TS; py = spec.y * TS; w = float(spec.w) * TS; h = float(gv("h", 1)) * TS
	func box() -> Dictionary: return C.box(px, py + 4, w, h - 4)
	func update(g) -> void:
		t += 1
		if g.player.state != "dead" and C.overlap(box(), g.player.box()): g.pit_fall(float(gv("dmg", 14)))
		if t % 17 == 0 and String(gv("look", "")) != "drop": g.fx.spark(px + C.rnd(w), py + 5, 3, C.cyan, 1.4, 10)
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		var x := roundf(px - cam.x); var y := roundf(py - cam.y)
		if String(gv("look", "")) == "drop":
			# an open gap in the deck: darkness falling away to the burning city, rain streaking down into it
			var n := int(h)
			for i in n:
				ctx.fill_rect(x, y - 16 + i, w, 1, Color(0.01, 0.015, 0.04, clampf(0.25 + float(i) / n, 0.0, 1.0)))
			ctx.fill_rect(x, y + h - 6, w, 6, Color(0.55, 0.12, 0.08, 0.18 + 0.06 * sin(g.time * 0.05)))
			var k2 := 2
			while k2 < w:
				var ry := fmod(g.time * 2.6 + k2 * 7.0, h + 16.0)
				ctx.fill_rect(x + k2, y - 16 + ry, 1, 4, Color(0.6, 0.7, 0.85, 0.25)); k2 += 5
			return
		ctx.fill_rect(x, y + 5, w, h - 5, Color(10 / 255.0, 40 / 255.0, 60 / 255.0, 0.85))
		var k := 0
		while k < w:
			ctx.fill_rect(x + k, y + 5 + roundf(sin(k * 0.3 + g.time * 0.1)), 3, 1, C.rgba(C.cyan, 0.6)); k += 4
		if (g.time >> 2) % 3 == 0:
			var xx := x + C.rnd(w)
			var line := PackedVector2Array([Vector2(xx, y + 5)])
			for i in 4:
				xx += C.rnd(-6, 6); line.push_back(Vector2(xx, y + 5 - C.rnd(8)))
			ctx.poly_stroke(line, C.rgba(Color.WHITE, 0.8), 1, false)
		ctx.glow(x + w / 2, y + 6, C.cyan, minf(60, w), 0.35)

## Reward becomes available on clearance, even if the player left before collecting it.
class SealedPickup extends Base:
	func update(g) -> void:
		if g.flags.get(o.flag, false):
			dead = true
		elif g.flags.get(o.requiresFlag, false):
			dead = true
			g.ents.push_back(Pickup.new({"kind": o.kind, "id": o.get("id"), "flag": o.flag, "float": true,
				"x": float(o.x) * TS, "y": float(o.y) * TS}))

# ================================================================== trigger
## Records, notes and people ("lore" / "scan_unlock" with lines) wait for Tobin to stand in the zone and press UP,
## and can be read again. Norcana on the radio, the Founder over the speakers, and every scripted event (bosses,
## ambushes, floor exits) still fire on contact. "auto": true forces a lore trigger to fire on contact.
class Trigger extends Base:
	var px: float; var py: float; var w: float; var h: float; var fired := false
	var interact := false; var near := false; var label := "READ"
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		px = spec.x * TS; py = spec.y * TS; w = float(spec.w) * TS; h = float(spec.h) * TS
		var lines: Array = spec.get("lines", [])
		if String(spec.get("action", "")) in ["lore", "scan_unlock"] and not lines.is_empty() and not spec.get("auto", false):
			interact = true
			for l in lines:
				var s := String(l)
				if s.begins_with("@NORCANA:") or s.begins_with("@FOUNDER:"): interact = false
			var sp := String(spec.get("speaker", "TOBIN")).to_upper()
			if sp != "TOBIN" and String(lines[0]).begins_with("@"): label = "TALK"
		elif String(spec.get("action", "")) == "f4_end":
			interact = true; label = "LIFT"
		elif String(spec.get("action", "")) == "neighbor":
			interact = true; label = "TALK"
	func hidden(g) -> bool:
		if o.has("requiresFlag") and not g.flags.get(o.requiresFlag, false): return true
		return gv("hideIf") != null and g.flags.get(String(o.hideIf), false)
	func update(g) -> void:
		if interact:
			t += 1
			var p = g.player
			var pb: Dictionary = p.box()
			near = not hidden(g) and pb.x < px + w and pb.x + pb.w > px and pb.y < py + h and pb.y + pb.h > py and (p.ground or g.auto_interact) and p.state != "dead"
			# a door right here takes the UP press instead; so does a person, once this first conversation is read
			var read: bool = gv("flag") != null and g.flags.get(String(o.flag), false)
			if near:
				for e in g.ents:
					if e is Doorway and e.near: near = false
					elif e is Npc and e.near and read: near = false
			var auto: bool = g.auto_interact and not fired and not (gv("flag") != null and g.flags.get(String(o.flag), false))
			if near and (g.input.pressed.up or auto) and g.dialog == null and g.state == "play":
				fired = true
				g.run_script(String(o.action), self)
			return
		if fired: return
		var b: Dictionary = g.player.box()
		if b.x < px + w and b.x + b.w > px and b.y < py + h and b.y + b.h > py:
			fired = true
			# a finished floor's exit lift still rides (run_script skips the speech)
			if String(o.action) in ["f4_end", "f5_end"] and g.flags.get(String(o.action).replace("_end", "_done"), false):
				g.run_script(String(o.action), self); return
			if gv("flag") != null and g.flags.get(o.flag, false): return
			if gv("hideIf") != null and g.flags.get(String(o.hideIf), false): return
			g.run_script(String(o.action), self)
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		if not near or g.dialog != null or (t / 20) % 2 == 1: return
		var cxw := px + w / 2 if w <= 48 else clampf(g.player.x, px + 8, px + w - 8)
		var ax := roundf(cxw - cam.x); var ay := roundf(py + h - cam.y) - 50
		for k in 3: ctx.fill_rect(ax - k, ay + k, 1 + k * 2, 1, C.cyan)
		ctx.fill_rect(ax, ay + 3, 1, 3, C.cyan)
		ctx.text(label, ax, ay - 8, C.cyan, 1, "center")

# ==================================================================== npc
## A Sim Floor person drawn from a cast sheet (assets/sprites/cast/<sprite>.json). Plays "anim" (idle / sit), and
## "talk" (or "sit_talk") while the dialog line's speaker is this NPC's "speaker". "facePlayer" turns them toward Tobin.
class Npc extends Base:
	var x: float; var y: float; var facing := 1; var near := false
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		x = float(spec.x) * TS; y = float(spec.y) * TS; facing = int(spec.get("facing", 1))
	func hidden(g) -> bool:
		var hf = gv("hideIf")
		if hf == null: return false
		for f in (hf if hf is Array else [hf]):
			if g.flags.get(String(f), false): return true
		return false
	func update(g) -> void:
		t += 1
		if gv("facePlayer", false) and g.player != null and absf(g.player.x - x) > 6:
			facing = 1 if g.player.x > x else -1
		# "talk": stand next to the NPC and press UP to run that script (repeatable)
		var tk = gv("talk")
		var p = g.player
		near = tk != null and p != null and not hidden(g) and absf(p.x - x) < 30 and absf(p.y - y) < 24 and p.ground and p.state == "stand"
		if near and g.input.pressed.up and g.dialog == null and g.state == "play":
			# an unread first conversation in the same spot goes first
			for e in g.ents:
				if e is Trigger and e.interact and e.near: return
			g.run_script(String(tk), self)
	func talking(g) -> bool:
		if g.dialog == null: return false
		return String(UI.dlg_line(g.dialog)[0]).to_upper() == String(gv("speaker", "")).to_upper()
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		if hidden(g): return
		var n := String(o.sprite)
		var an := String(gv("anim", "idle"))
		var rate := int(gv("rate", 14))
		if talking(g):
			an = "sit_talk" if an.begins_with("sit") else "talk"; rate = 9
		var i := int(t / rate) % CastSprite.count(n, an)
		if n=="sereya" and an=="talk":
			# World time pauses in dialogue. Gesture once per line, then hold.
			i = mini(int(g.dialog.t / 12),CastSprite.count(n,an)-1)
		CastSprite.draw(ctx, n, "base", an, i, x - cam.x, y - cam.y, facing)
		# "front": room-art rects (game px) redrawn over the NPC, e.g. the booth table top in front of Zaeden's lap
		var rt: Texture2D = g.room.tex_hi
		if rt != null:
			for r in gv("front", []):
				ctx.image_region(rt, Rect2(r[0] * C.PX, r[1] * C.PX, r[2] * C.PX, r[3] * C.PX), Rect2(r[0] - cam.x, r[1] - cam.y, r[2], r[3]))
		# blinking "talk" prompt over the head
		if near and g.dialog == null and (t / 20) % 2 == 0:
			var ax := roundf(x - cam.x); var ay := roundf(y - cam.y) - 50
			for k in 3: ctx.fill_rect(ax - k, ay + k, 1 + k * 2, 1, C.cyan)
			ctx.fill_rect(ax, ay + 3, 1, 3, C.cyan)
			ctx.text("TALK", ax, ay - 8, C.cyan, 1, "center")

# ==================================================================== doorway
## An ordinary door painted into the room art (Sim Floor). Stand in front of it and press UP to go through:
## fade out, load targetRoom at the doorway whose id is target. "needs": flag required first, else the
## "locked" lines play (speaker / "@NAME:" prefixes as in lore).
class Doorway extends Base:
	var px: float; var py: float; var near := false
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		px = float(spec.x) * TS; py = float(spec.y) * TS
	func box() -> Dictionary: return C.box(px - 10, py - 40, 20, 40)
	func update(g) -> void:
		t += 1
		var p = g.player
		near = C.overlap(box(), p.box()) and p.ground and p.state == "stand"
		if near and id == "sump_in": g.flags.survey_sump_in = true
		# The elevated doorway can be spotted from the lift before the line is acquired.
		if id == "array_entry" and (near or (py - g.cam.y >= 24 and py - g.cam.y <= C.VH)):
			g.flags.survey_array_entry = true
		# no ducking through a door mid-fight: room exits are already sealed while a boss is up
		if g.boss != null and not g.boss.dead:
			if near and g.input.pressed.up and g.dialog == null and t > 30:
				g.fx.toast("Not with that thing on you.", C.cyan); g.audio.sfx("deny"); t = 0
			near = false
			return
		if not near or not g.input.pressed.up or g.dialog != null: return
		var need = gv("needs")
		if need != null and not g.flags.get(String(need), false):
			# "lockedAction": a second try runs a script instead (the Sim Super won't let Tobin leave early)
			var la = gv("lockedAction")
			if la != null and g.flags.get("tried_" + String(id), false):
				g.run_script(String(la), self); return
			g.flags["tried_" + String(id)] = true
			var lines: Array = gv("locked", ["It won't open."])
			g.dialog = {"lines": lines, "i": 0, "t": 0, "speaker": String(gv("speaker", "TOBIN")), "kind": "lore"}
			g.state = "intro"; g.audio.sfx("menu")
			return
		g.go_doorway(String(o.targetRoom), String(o.target))
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		if id == "sump_in":
			# Only the indicator leaks through the blackout; the lens reveals the hatch.
			g.lights.push_back({"x":px, "y":py-55, "r":15 + 3*sin(t*.08)})
			ctx.glow(px-cam.x,py-cam.y-55,C.cyan,9,.8)
		if not near: return
		# small blinking up-arrow over the door
		if (t / 20) % 2 == 1: return
		var x := roundf(px - cam.x); var y := roundf(py - cam.y) - 50
		for i in 3:
			ctx.fill_rect(x - i, y + i, 1 + i * 2, 1, C.cyan)
		ctx.fill_rect(x, y + 3, 1, 3, C.cyan)

# ==================================================================== altar
class Altar extends Base:
	var px: float; var py: float
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		px = spec.x * TS; py = spec.y * TS
	func draw(ctx: Ctx, cam: Vector2, _g) -> void:
		var x := roundf(px - cam.x); var y := roundf(py - cam.y)
		var ped: Texture2D = Art.tex("obj_pedestal")
		if ped != null:
			# painted steel equipment plinth with a glowing top
			var ph := ped.get_height() / C.PX
			ctx.image_region(ped, Rect2(0, 0, ped.get_width(), ped.get_height()), Rect2(x - 14, y - ph + 1, 28, ph))
			ctx.glow(x, y - ph + 3, C.cyan, 16, 0.35)
		else:
			ctx.fill_rect(x - 13, y - 13, 26, 13, "#07040d")
			ctx.fill_rect(x - 12, y - 11, 24, 11, "#3a3150")
			ctx.fill_rect(x - 14, y - 13, 28, 3, "#5a4f7c")
			ctx.fill_rect(x - 11, y - 13, 22, 1, C.rgba(C.cyan, 0.5))


# ============================================================ onboarding chair
## Reclining intake chair (Floor 2). Static prop; the hand-off sequence sets "plug" (0..1) to swing its port arm
## down and light the headrest socket.
class OChair extends Base:
	var x: float; var y: float; var facing := 1; var plug := 0.0
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		x = spec.x * TS; y = spec.y * TS; facing = int(spec.get("facing", 1))
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		var sx := x - cam.x; var sy := y - cam.y
		if plug <= 0.0: CastSprite.draw(ctx, "ochair", "base", "idle", 0, sx, sy, facing)
		else:
			var i := clampi(int(plug * 3.0), 0, 2)
			CastSprite.draw(ctx, "ochair", "live" if plug >= 1.0 else "base", "plug", i, sx, sy, facing)
		var pp := CastSprite.pt("ochair", "idle", 0, "port", Vector2(-9, -22))
		var a := 0.25 + 0.15 * sin(g.time * 0.08) + plug * 0.6
		ctx.glow(sx + facing * pp.x, sy + pp.y, C.cyan, 6 + plug * 18, clampf(a, 0, 1))

# ============================================================ service lift
## A floor's staff service-lift station (see SvcLift). Doors part when Tobin walks up; UP opens the floor panel.
class SvcLiftDoor extends Base:
	var px: float; var py: float; var near := false; var open := 0.0; var floor_n := 1; var arrived := 0
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		px = float(spec.x) * TS; py = float(spec.y) * TS; floor_n = int(spec.get("floor", 1))
	func box() -> Dictionary: return C.box(px - 12, py - 44, 24, 44)
	func update(g) -> void:
		t += 1
		if arrived > 0: arrived -= 1
		var p = g.player
		var busy: bool = g.boss != null and not g.boss.dead
		near = C.overlap(box(), p.box()) and p.ground and p.state != "dead" and not busy
		var key := "svc_%d" % floor_n
		if near and not g.flags.get(key, false):
			g.flags[key] = true
			g.fx.toast("SERVICE LIFT: FLOOR %d STATION REGISTERED" % floor_n, C.cyan); g.audio.sfx("select")
		var want := 1.0 if (near or arrived > 0) else 0.0
		if want > open and open == 0.0 and g.transition == null: g.audio.sfx("svc_door")
		elif want < open and open == 1.0: g.audio.sfx("svc_door")
		open = move_toward(open, want, 0.05)
		if near and g.input.pressed.up and p.state == "stand" and g.dialog == null and g.svc == null and g.transition == null:
			SvcLift.open_menu(g, floor_n)
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		var tex: Texture2D = Art.tex(SvcLift.ART)
		var w := SvcLift.ART_W / float(C.PX); var h := SvcLift.ART_H / float(C.PX)
		var x := roundf(px - cam.x - w / 2.0); var y := roundf(py - cam.y - h + 2)
		var D: Array = SvcLift.DOOR
		if tex == null:
			ctx.fill_rect(x, y, w, h, "#1a1e2c"); return
		var fw := float(SvcLift.ART_W)
		ctx.image_region(tex, Rect2(0, 0, fw, SvcLift.ART_H), Rect2(x, y, w, h))
		# cab light spills out as the doors part
		if open > 0.0:
			ctx.glow(x + (D[0] + D[2]) / 6.0, y + D[1] / 3.0 + 8, C.cyan, 26, 0.35 * open)
		# the two door leaves slide into the frame (each shows only its still-visible part)
		var half := float(SvcLift.SEAM - D[0])
		var sh := roundf(half * open)
		if sh < half:
			var src_l := Rect2(fw + D[0] + sh, D[1], SvcLift.SEAM - D[0] - sh, D[3] - D[1])
			ctx.image_region(tex, src_l, Rect2(x + D[0] / 3.0, y + D[1] / 3.0, src_l.size.x / 3.0, src_l.size.y / 3.0))
			var src_r := Rect2(fw * 2 + SvcLift.SEAM, D[1], D[2] - SvcLift.SEAM - sh, D[3] - D[1])
			ctx.image_region(tex, src_r, Rect2(x + (SvcLift.SEAM + sh) / 3.0, y + D[1] / 3.0, src_r.size.x / 3.0, src_r.size.y / 3.0))
			if sh < 1: ctx.fill_rect(x + SvcLift.SEAM / 3.0 - 0.34, y + D[1] / 3.0, 0.67, (D[3] - D[1]) / 3.0, "#0b0d14")
		# indicator bar: cyan when this floor is registered
		var lit: bool = g.flags.get("svc_%d" % floor_n, false)
		var pulse := 0.6 + 0.4 * sin(g.time * 0.07)
		ctx.glow(x + w / 2.0, y + 14, C.cyan if lit else Color("#c8a46a"), 16, 0.3 * pulse)
		g.lights.push_back({"x": px, "y": py - 30, "r": 50})
		if near: ctx.text("UP: SERVICE LIFT", x + w / 2.0, y - 8, C.cyan, 1, "center")

## The cabinets are part of Payroll's painting until the reader accepts the badge.
class LedgerDoor extends Doorway:
	const OPEN := "ledger_open"
	const FOUND := "ledger_reader"
	var travel := 0.0

	func _init(spec: Dictionary, g) -> void:
		super(spec,g)
		if g.flags.get(OPEN,false): travel = 1.0

	func update(g) -> void:
		if travel >= 1.0:
			super.update(g)
			return
		if g.flags.get(OPEN,false):
			travel = minf(1.0,travel + 1.0/48.0)
			return
		var p = g.player
		if not g.scan.is_empty() and Vector2(g.scan.x,g.scan.y).distance_to(Vector2(px,py-24)) <= g.scan.t*6.0:
			g.flags[FOUND] = true
		var close: bool = absf(p.x-px) <= 14 and absf(p.y-py) < 6 and p.ground
		if not close or p.state != "stand" or g.dialog != null: return
		if g.flags.get("got_override_badge",false):
			g.flags[FOUND] = true
			if g.input.pressed.up:
				g.flags[OPEN] = true
				g.audio.sfx("lift_door")
		elif g.flags.get(FOUND,false) and g.input.pressed.up:
			g.fx.toast("EXECUTIVE OVERRIDE BADGE REQUIRED",C.sodium)
			g.audio.sfx("deny")

	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		var x := px-cam.x-50
		var y := py-cam.y
		if travel > 0:
			var shift := roundf(28*smoothstep(0,1,travel))
			if shift > 0:
				ctx.image_region(Art.tex("ledger_passage"),Rect2((28-shift)*3,0,shift*3,144),Rect2(x+64-shift,y-48,shift,48))
				ctx.image_region(Art.tex("ledger_cabinets"),Rect2(0,0,192,144),Rect2(x-shift,y-48,64,48))
		elif g.flags.get(FOUND,false):
			ctx.image_region(Art.tex("ledger_reader"),Rect2(0,0,27,36),Rect2(x+42,y-36,9,12))
			ctx.glow(x+46,y-29,C.cyan,10,.8)
			if g.flags.get("got_override_badge",false) and absf(g.player.x-px)<=14:
				ctx.text("UP: BADGE",px-cam.x,y-53,C.cyan,1,"center")
		if travel >= 1.0: super.draw(ctx,cam,g)

# ========================================================= jammed shutter
## A security shutter that jammed partway down: solid from its top to one tile above the floor.
## Only a Pod Slide (Powers "slide") fits through the gap. spec: x, y = top tile, h = tiles down to the floor.
class JamShutter extends Base:
	var px: float; var py: float; var w := 12.0; var hh: float; var msg_t := 0
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		px = float(spec.x) * TS + 2; py = float(spec.y) * TS; hh = float(gv("h", 3)) * TS - TS
	func solid_box(): return {"x": px, "y": py, "w": w, "h": hh, "kind": "solid", "ent": self}
	func update(g) -> void:
		t += 1
		if msg_t > 0: msg_t -= 1
		var p = g.player
		# Trip the far edge only while sliding through the gap, not on approach.
		if o.has("openAfterSlideRight") and p.state == "slide" and p.facing > 0:
			if p.x >= px + w and p.x < px + w + TS and absf(p.y - (py + hh + TS)) < 2:
				g.flags[o.openAfterSlideRight] = true
				dead = true
				g.audio.sfx("lift_door")
				return
		if msg_t == 0 and p.state != "slide" and absf(p.x - (px + w / 2)) < 16 and p.y > py and p.y <= py + hh + TS + 2:
			msg_t = 400
			if o.has("openAfterSlideRight"): g.flags.survey_relay = true
			if g.stats.get("slide", false): g.fx.toast("Jammed shutter. Slide under it: DOWN + JUMP.", Color("#ffb050"))
			else: g.fx.toast("Jammed shutter. There's a gap at the floor, too low to crawl through.", Color("#ffb050"))
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		var x := roundf(px - cam.x); var y := roundf(py - cam.y)
		var b := y + hh
		if o.has("tex"):
			var tex := Art.tex(o.tex)
			ctx.image_region(tex,Rect2(Vector2.ZERO,tex.get_size()),Rect2(x-2,y,16,hh))
			return
		# housing over the opening
		ctx.fill_rect(x - 3, y - 6, w + 6, 6, "#1a1e2c"); ctx.fill_rect(x - 3, y - 6, w + 6, 1, "#59627e")
		ctx.fill_rect(x - 3, y - 1, w + 6, 1, "#0b0d14")
		# slab: dark steel with ribbed slats and bevelled edges
		ctx.fill_rect(x, y, w, hh, "#0b0d14")
		ctx.fill_rect(x + 1, y, w - 2, hh - 1, "#2e3446")
		ctx.fill_rect(x + 1, y, 1, hh - 1, "#59627e"); ctx.fill_rect(x + w - 2, y, 1, hh - 1, "#1a1e2c")
		var yy := 5.0
		while yy < hh - 6:
			ctx.fill_rect(x + 2, y + yy, w - 4, 1, "#1a1e2c"); ctx.fill_rect(x + 2, y + yy + 1, w - 4, 1, "#454d66"); yy += 6
		# bent bottom edge with hazard stripes
		for i in int(w / 3):
			ctx.fill_rect(x + 1 + i * 3, b - 4, 2, 3, "#e0a020" if i % 2 == 0 else "#151515")
		ctx.fill_rect(x, b - 1, w, 1, "#0b0d14")
		# jammed servo: amber light blinking, sparks now and then
		var on: bool = (g.time >> 4) % 2 == 0
		ctx.fill_rect(x + w / 2 - 2, y + 4, 4, 4, "#0b0d14")
		ctx.fill_rect(x + w / 2 - 1, y + 5, 2, 2, Color("#ffb050") if on else Color("#5a3a10"))
		if on: ctx.glow(x + w / 2, y + 6, Color("#ffb050"), 12, 0.5)
		if t % 97 < 6: g.fx.spark(px + w / 2, py + hh - 2, 1, Color("#ffd08a"), 1.2, 10)
		# the gap: a faint strip of light from the far side
		ctx.fill_rect(x - 1, b, w + 2, TS, C.rgba(Color("#ffb050"), 0.06))

# ============================================================ laser fence
## A security laser fence: emitter posts in floor and ceiling with a ladder of red beams between them.
## Solid to walking, jumping and plain dashes; a dash with Phase Shift (Powers "phase") passes through.
## spec: x (tile), y (top tile), h (height in tiles). The solid box carries "phase": true.
class LaserFence extends Base:
	var px: float; var py: float; var w := 6.0; var hh: float; var msg_t := 0; var zap := 0
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		px = float(spec.x) * TS + 5; py = float(spec.y) * TS; hh = float(gv("h", 3)) * TS
	func solid_box(): return {"x": px, "y": py, "w": w, "h": hh, "kind": "solid", "phase": true, "ent": self}
	func update(g) -> void:
		t += 1
		if msg_t > 0: msg_t -= 1
		if zap > 0: zap -= 1
		var p = g.player
		var near: bool = absf(p.x - (px + w / 2)) < p.hw + w / 2 + 2 and p.y > py and p.y - p.h < py + hh
		if near and p.state == "dash" and g.stats.get("phase", false):
			if t % 2 == 0: g.fx.spark(px + w / 2, p.y - 18, 3, Color("#d080ff"), 1.6, 10)
			if zap == 0: g.audio.sfx("dash"); zap = 20
		elif near and p.hitWall != 0:
			if t % 6 == 0: g.fx.spark(px + w / 2, p.y - 18, 2, Color("#ff5a6a"), 1.2, 8)
			if msg_t == 0:
				msg_t = 400
				if g.stats.get("phase", false): g.fx.toast("Laser fence. Dash through it: Phase Shift.", Color("#d080ff"))
				else: g.fx.toast("Laser fence. Solid light. Nothing gets through this... at walking speed.", Color("#ff5a6a"))
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		var x := roundf(px - cam.x); var y := roundf(py - cam.y)
		var b := y + hh
		var flick := 0.75 + 0.25 * sin(t * 0.35)
		# beams: a ladder of thin red lines, each with a soft bloom, rippling slightly out of phase
		var n := int(hh / 7.0)
		for i in n:
			var yy := y + 5 + i * (hh - 10) / maxf(1.0, n - 1)
			var a := flick * (0.8 + 0.2 * sin(t * 0.2 + i))
			ctx.fill_rect(x - 1, roundf(yy) - 1, w + 2, 3, C.rgba(Color("#ff2a40"), 0.18 * a))
			ctx.fill_rect(x, roundf(yy), w, 1, C.rgba(Color("#ff7080"), a))
		ctx.fill_rect(x + w / 2, y + 4, 1, hh - 8, C.rgba(Color("#ff2a40"), 0.25 * flick))
		ctx.glow(x + w / 2, y + hh / 2, Color("#ff2a40"), hh * 0.45, 0.18 * flick)
		# emitter posts: ceiling and floor housings in gunmetal with a red lens each
		if o.has("emitter"):
			var housing := Art.tex(o.emitter)
			ctx.image_region(housing,Rect2(0,0,36,30),Rect2(x-3,b-10,12,10))
			ctx.save()
			ctx.translate(x-3,y)
			ctx.scale(1,-1)
			ctx.image_region(housing,Rect2(0,0,36,30),Rect2(0,-10,12,10))
			ctx.restore()
			return
		for ey in [y - 1, b - 5]:
			ctx.fill_rect(x - 3, ey, w + 6, 6, "#0b0d14")
			ctx.fill_rect(x - 2, ey + 1, w + 4, 4, "#2a2f40")
			ctx.fill_rect(x - 2, ey + 1, w + 4, 1, "#59627e")
			ctx.fill_rect(x + w / 2 - 1, ey + 2, 2, 2, "#ff5a6a")
		# hazard chevrons on the floor housing
		for i in 3:
			ctx.fill_rect(x - 2 + i * 4, b - 1, 2, 1, "#e0a020")

# ============================================================ anchor ring
## A grapple anchor: a bronze ring on a short bracket. With the Grapple Line (Powers "grapple"),
## ATTACK in the air within reach reels Tobin up to hang from it. spec: x, y (the ring's centre, tiles);
## "arm" = bracket length in px (default 10), from the ceiling down to the ring.
class Anchor extends Base:
	var px: float; var py: float; var arm := 10.0; var lit := 0.0
	var roof_width := 0.0
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		px = float(spec.x) * TS; py = float(spec.y) * TS; arm = float(gv("arm", 10))
		if o.has("hatch") and not g.flags.get(o.latch,false): roof_width = 32
	func solid_box():
		if roof_width==0: return null
		return {"x":px-16,"y":0.0,"w":roof_width,"h":32.0,"kind":"solid","ent":self}
	func update(g) -> void:
		t += 1
		var p = g.player
		if p.hook == self and p.state=="hang" and o.has("latch") and not g.flags.get(o.latch,false):
			g.flags[o.latch] = true
			g.audio.sfx("clunk")
			g.fx.toast(gv("message","INDEX LINK ENGAGED"),C.cyan)
		if roof_width>0 and g.flags.get(o.latch,false):
			roof_width = maxf(0,roof_width-4)
		var reach: bool = g.stats.get("grapple", false) and p.hook == null and not p.ground \
			and Vector2(px - p.x, py - (p.y - 30)).length() <= p.HOOK_RANGE and py < p.y - 38
		lit = move_toward(lit, 1.0 if (reach or p.hook == self) else 0.0, 0.1)
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		var x := roundf(px - cam.x); var y := roundf(py - cam.y)
		if roof_width>0:
			ctx.image_region(Art.tex(o.hatch),Rect2((32-roof_width)*3,0,roof_width*3,96),Rect2(x-16,-cam.y,roof_width,32))
		ctx.image_region(Art.tex("array_cable"), Rect2(0,0,18,114), Rect2(x-4,y-arm-8,6,arm))
		ctx.image_region(Art.tex("array_anchor"), Rect2(0,0,57,72), Rect2(x-10,y-15,19,24))
		ctx.glow(x, y, C.cyan, 12 + lit * 10, 0.35 + 0.1 * sin(g.time * 0.09) + lit * 0.5)

# ============================================================== set piece
## A painted structure standing in the room, drawn behind the player (e.g. the broken gatehouse on the helipad).
## Spec: tex (assets/parallax name, 3x density), x = left edge in game px, y = floor line (bottom edge) in game px.
class SetPiece extends Base:
	var px: float; var py: float
	func _init(spec: Dictionary, g = null) -> void:
		super(spec, g)
		px = float(spec.x); py = float(spec.y)
	func draw(ctx: Ctx, cam: Vector2, g) -> void:
		if o.has("requiresFlag") and not g.flags.get(o.requiresFlag,false): return
		var tex: Texture2D = Art.tex(String(gv("tex", "")))
		if tex == null: return
		var w := tex.get_width() / 3.0; var h := tex.get_height() / 3.0
		ctx.image_region(tex, Rect2(0, 0, tex.get_width(), tex.get_height()), Rect2(roundf(px - cam.x), roundf(py - h - cam.y), w, h))
