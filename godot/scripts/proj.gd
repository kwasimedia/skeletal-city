class_name Proj
extends RefCounted
## Projectiles: player sub-weapons and enemy shots (port of weapons.js).

var type := ""
var dtr: Array = []   # helper drone's recent positions (motion trail)
var trail_ticks := 0
var x := 0.0
var y := 0.0
var vx := 0.0
var vy := 0.0
var w := 6.0
var h := 6.0
var life := 120
var t := 0
var dead := false
var owner := "enemy"
var dmg := 8.0
var hit_set := {}
var brk := {}
var col = null
var ang := 0.0
var warn := 0
var dur := 0
var pierce := false
var rehit := 0
## Guard Drone: which of the three, zap cooldown, and the last zap's target point / frames left to draw it.
var idx := 0
var cd := 0
var zx := 0.0
var zy := 0.0
var zt := 0

## Player shots that never hit by touch (they deal damage themselves in update()).
const NO_CONTACT := ["gdrone", "stamp"]

func _init(o: Dictionary) -> void:
	for k in o:
		set(k, o[k])

func box() -> Dictionary:
	return C.box(x - w / 2, y - h / 2, w, h)

func wall_hit(room: Room) -> bool:
	return room.solid(int(floor(x / C.TS)), int(floor(y / C.TS)))

## Fired shots share a launch cue. Tobin's hand throws use spawn_sub instead.
static func fire(g, spec: Dictionary) -> void:
	g.projs.push_back(Proj.new(spec))
	g.audio.sfx("shot")

## Each full turn gets one short air pass, with no loop left after impact.
func spin(g, radians: float) -> void:
	var turns := floori(absf(ang) / TAU)
	ang += radians
	if not dead and floori(absf(ang) / TAU) > turns:
		g.audio.sfx("tobin_spin")

func update(g) -> void:
	t += 1; life -= 1
	if life <= 0:
		dead = true; return
	var room: Room = g.room
	match type:
		"dagger":
			x += vx
			if t % 2 == 0: g.fx.spark(x - vx * 2, y, 1, C.cyan, 0.4, 8)
			if wall_hit(room):
				dead = true; g.fx.spark(x, y, 6, C.cyan); g.audio.sfx("tink")
		"grenade":
			vy += 0.17; x += vx; y += vy
			if wall_hit(room) or y > room.ph: explode(g)
			else: spin(g, 0.3)
		"disc":
			var p = g.player
			if t < 26:
				vx *= 0.97
			else:
				var dx: float = p.x - x
				var dy: float = p.y - 24 - y
				var d := maxf(0.001, Vector2(dx, dy).length())
				vx += (dx / d) * 0.45; vy += (dy / d) * 0.45
				var sp := Vector2(vx, vy).length()
				if sp > 4.5:
					vx *= 4.5 / sp; vy *= 4.5 / sp
				if d < 12: dead = true
			x += vx; y += vy
			spin(g, 0.6)
		"flask":
			vy += 0.18; x += vx; y += vy
			if t % 3 == 0: g.fx.spark(x, y, 1, "#bfeaff", 0.5, 12)
			if wall_hit(room) or y > room.ph: shatter(g)
			else: spin(g, 0.22 * signf(vx))
		"frost":
			if t % 4 == 0: g.fx.smoke(x + C.rnd(-w / 2, w / 2), y + 2, 1, "#9fc8e8")
			if t % 7 == 0: g.fx.spark(x + C.rnd(-w / 2, w / 2), y + 3, 1, "#e8f6ff", 0.6, 20)
		"chakram":
			var p = g.player
			if t < 20:
				vx *= 0.925; vy *= 0.9
				if t == 19: hit_set = {}   # turning back: everything can be cut again on the return
			else:
				var dx: float = p.x - x
				var dy: float = p.y - 22 - y
				var d := maxf(0.001, Vector2(dx, dy).length())
				vx += (dx / d) * 0.6; vy += (dy / d) * 0.6
				var sp := Vector2(vx, vy).length()
				if sp > 5.6:
					vx *= 5.6 / sp; vy *= 5.6 / sp
				if d < 12:
					dead = true; g.fx.spark(x, y, 4, C.cyan, 1.2, 10)
			x += vx; y += vy
			if t % 2 == 0: g.fx.spark(x, y, 1, C.cyan, 0.3, 9)
			spin(g, 0.55)
		"rivet":
			vy += 0.2; x += vx; y += vy; ang = atan2(vy, vx)
			g.fx.spark(x - vx, y - vy, 1, "#ffb040" if t % 2 else "#ffe28a", 0.8, 10)
			if wall_hit(room) or y > room.ph: rivet_impact(g)
		"gdrone":
			update_drone(g)
		"stamp":
			var p = g.player
			x = p.x; y = p.y - 30
			if t == 12: SubWeapons.stasis(g)
		"bolt":
			if t == 1: flare(g, false)
			trail_ticks = mini(trail_ticks+1, 9)
			x += vx; y += vy
			if wall_hit(room):
				dead = true; flare(g, true)
		"ring":
			x += vx; y += vy; vx *= 1.01
			if x < -20 or x > room.pw + 20: dead = true
		"shock":
			x += vx
			if t % 3 == 0: g.fx.spark(x, y + h / 2 - 2, 2, col if col != null else C.sodium, 1.5, 10)
			if wall_hit(room) or x < 0 or x > room.pw: dead = true
		"note":
			vy = minf(vy + 0.15, 4); y += vy
			if wall_hit(room):
				dead = true; g.fx.debris(x, y - 4, 6, ["#8a7fb0", "#c4d2ea", C.magenta]); g.audio.sfx("clang")
		"beam", "fbeam":
			if t > warn + dur: dead = true
		"card":
			# paper: air drag bleeds the throw, then it flutters down side to side
			vx *= 0.965; vy = vy * 0.965 + 0.035
			x += vx + sin(t * 0.25) * 0.5; y += vy
			ang = sin(t * 0.3) * 0.8
			if wall_hit(room) or y > room.ph:
				dead = true; g.fx.debris(x, y, 3, ["#e8e0d0", "#d8ccb4"], 0.8)
		"cup":
			vy = minf(vy + 0.16, 4.0); x += vx; y += vy; ang += 0.25 * signf(vx)
			if t % 3 == 0: g.fx.smoke(x, y - 3, 1, "#e8e0d8")
			if wall_hit(room) or y > room.ph: splash(g)
		"scald":
			if t % 5 == 0: g.fx.smoke(x + C.rnd(-w / 2, w / 2), y - 2, 1, "#f0d8c8")
		"pulse":
			if t == warn:
				g.fx.explode(x, y - 6, "#ffb040", 0.7); g.fx.shake(2, 6); g.audio.sfx("concierge_blast")
				# the column splits into two floor ripples that run outward (jump them)
				for d in [-1, 1]:
					Proj.fire(g, {"type": "shock", "owner": "enemy", "x": x + d * 16, "y": y - 5, "vx": d * 1.9, "w": 8.0, "h": 8.0, "dmg": dmg * 0.5, "col": "#ffb040", "life": 46})
			if t > warn and t % 2 == 0: g.fx.spark(x + C.rnd(-6, 6), y - C.rnd(0, 30), 1, "#ffd890", 1.4, 10)
			if t > warn + dur: dead = true
		"lash":
			if t > warn + 18: dead = true

func active() -> bool:
	if type == "beam" or type == "fbeam": return t > warn
	if type == "lash": return t > warn and t < warn + 14
	if type == "pulse": return t > warn and t < warn + 10
	if type == "scald": return t > 6
	return true

func hits_box(b: Dictionary) -> bool:
	if not active(): return false
	if type == "beam" or type == "fbeam":
		var d := 0.0
		while d < 400:
			var px := x + cos(ang) * d
			var py := y + sin(ang) * d
			if px > b.x - 3 and px < b.x + b.w + 3 and py > b.y - 3 and py < b.y + b.h + 3: return true
			d += 6
		return false
	var hb := C.box(x - 5, 0, 10, y) if type == "lash" else (C.box(x - 7, y - 60, 14, 60) if type == "pulse" else box())
	return C.overlap(hb, b)

func explode(g) -> void:
	if dead: return
	dead = true
	g.fx.explode(x, y, "#9cff6a", 1.1); g.fx.shake(2, 8); g.audio.sfx("emp"); g.audio.sfx("explode_big")
	for e in g.enemies:
		if e.dead: continue
		var b: Dictionary = e.box()
		var cx: float = b.x + b.w / 2
		var cy: float = b.y + b.h / 2
		if Vector2(cx - x, cy - y).length() < 34 + b.w / 2:
			e.take_hit(g, dmg, x)
			if e.machine:
				if e.stun <= 0 and not e.dead and not e.gravity: g.audio.sfx("drone_powerdown")
				e.stun = 240
	g.hit_breakables(C.box(x - 24, y - 24, 48, 48), dmg)

## Coolant Flask breaks: a freezing pool spreads on the floor under it (chills and nicks what stands in it).
func shatter(g) -> void:
	if dead: return
	dead = true
	var room: Room = g.room
	var fy := y
	var tx := int(floor(x / C.TS))
	for k in 7:
		var ty := int(floor(y / C.TS)) + k
		var c: String = room.ch(tx, ty)
		if room.solid(tx, ty) or c == "=":
			fy = ty * C.TS; break
	if room.solid(tx, int(floor((fy - 2) / C.TS))): fy = y
	g.fx.debris(x, y, 10, ["#d8f0ff", "#9fd8ff", "#2a2a38", "#b08040"], 2.4)
	g.fx.spark(x, y, 10, "#e8f6ff", 2.0, 16)
	g.audio.sfx("break"); g.audio.sfx("splash"); g.fx.shake(1, 5)
	g.projs.push_back(Proj.new({"type": "frost", "owner": "player", "x": x, "y": fy - 6, "w": 64.0, "h": 14.0, "dmg": frost_damage(dmg), "life": 150, "pierce": true, "rehit": 30}))

## Executive Aide's cup breaks: a short-lived scalding puddle on the floor under it.
func splash(g) -> void:
	if dead: return
	dead = true
	var room: Room = g.room
	var fy := y
	var tx := int(floor(x / C.TS))
	for k in 7:
		var ty := int(floor(y / C.TS)) + k
		if room.solid(tx, ty) or room.ch(tx, ty) == "=":
			fy = ty * C.TS; break
	if room.solid(tx, int(floor((fy - 2) / C.TS))): fy = y
	g.fx.debris(x, y, 8, ["#f4f4f8", "#d4a22c", "#c8a080"], 2.0)
	g.fx.spark(x, y, 6, "#ffe0c0", 1.6, 12)
	g.audio.sfx("break"); g.audio.sfx("splash")
	g.projs.push_back(Proj.new({"type": "scald", "owner": owner, "x": x, "y": fy - 3, "w": 30.0, "h": 6.0, "dmg": maxf(3.0, roundf(dmg * 0.5)), "life": 110, "pierce": true, "rehit": 40}))

## Rivet Driver lands: a burst of sparks that hurts anything close.
func rivet_impact(g) -> void:
	if dead: return
	dead = true
	g.fx.explode(x, y, "#ff8a3a", 0.7); g.fx.spark(x, y, 14, "#ffd060", 3.0, 18)
	g.fx.debris(x, y, 6, ["#3a3040", "#ff8a3a", "#8a7fb0"], 2.2); g.fx.shake(2, 7)
	g.audio.sfx("clang"); g.audio.sfx("crack")
	for e in g.enemies:
		if e.dead or e.invuln or hit_set.has(e): continue
		var b: Dictionary = e.box()
		if Vector2(b.x + b.w / 2 - x, b.y + b.h / 2 - y).length() < 24 + b.w / 2:
			e.take_hit(g, rivet_blast_damage(dmg), x)
	g.hit_breakables(C.box(x - 16, y - 16, 32, 32), dmg)

## Guard Drone: circles Tobin and zaps the nearest enemy in reach every so often.
func update_drone(g) -> void:
	var p = g.player
	var ph := idx * TAU / 3.0 + t * 0.055
	var tx: float = p.x + cos(ph) * 24
	var ty: float = p.y - 30 + sin(ph) * 11
	x += (tx - x) * 0.25; y += (ty - y) * 0.25
	dtr.push_front(Vector2(x, y))
	if dtr.size() > 6: dtr.resize(6)
	if zt > 0: zt -= 1
	cd -= 1
	if cd > 0: return
	var best = null; var bd := 78.0
	for e in g.enemies:
		if e.dead or e.invuln or not e.on_screen(g, 0): continue
		var b: Dictionary = e.hurt_box()
		var d := Vector2(b.x + b.w / 2 - x, b.y + b.h / 2 - y).length()
		if d < bd: bd = d; best = e
	if best == null:
		cd = 6; return
	var hb: Dictionary = best.hurt_box()
	zx = hb.x + hb.w / 2; zy = hb.y + hb.h / 2; zt = 8; cd = 40
	best.take_hit(g, dmg, x)
	g.fx.spark(zx, zy, 5, "#7fe8ff", 1.8, 12); g.audio.sfx("shot")

func flare(g, impact: bool) -> void:
	g.fx.laser_flare(Vector2(x,y),Vector2(vx,vy),C.col(col) if col != null else C.magenta,impact)

func _laser(ctx: Ctx, px: float, py: float) -> void:
	var tint := C.col(col) if col != null else C.magenta
	var speed := Vector2(vx,vy).length()
	var tail := minf(27.0, speed*trail_ticks)
	var pulse := 0.5+0.5*sin(t*0.81)
	var size := clampf(h*0.38,1.65,2.65)
	ctx.save()
	ctx.translate(px,py)
	ctx.rotate(atan2(vy,vx))
	# Stretched light spill, anchored to the damaging head, not the trail.
	ctx.save()
	ctx.scale(1.0+tail/18.0,0.68)
	ctx.glow(-tail*0.17,0,tint,15,0.84)
	ctx.restore()
	if tail > 1:
		ctx.poly_fill(PackedVector2Array([Vector2(-tail,0),Vector2(-2,-size),Vector2(1,0),Vector2(-2,size)]),C.rgba(tint,0.84))
		ctx.line(-tail*0.66,0,0,0,C.rgba(Color.WHITE,0.9),1.1)
		for side in [-1.0,1.0]:
			# Detached ion filaments stream aft instead of flickering at random.
			var u := fposmod(t*0.13+float(side)*0.23,1.0)
			var dy := float(side)*(size+1.8*u)
			ctx.line(-tail*u,dy,-tail*minf(1,u+0.24),dy*1.18,C.rgba(tint,0.9-u*0.75))
	ctx.glow(0,0,tint,10+pulse*3,1)
	if owner == "player":
		# Returned shots have a moving white collar, even against cyan enemy fire.
		_ellipse(ctx,-3-pulse*2,0,1.8,4.5,Color.WHITE,1.15)
	ctx.circle(0,0,size+0.6,tint)
	ctx.line(0,-4-pulse,0,4+pulse,C.rgba(tint,0.9))
	ctx.poly_fill(PackedVector2Array([Vector2(-5,0),Vector2(0,-size*0.78),Vector2(2.6,0),Vector2(0,size*0.78)]),Color.WHITE)
	ctx.restore()

func _beam(ctx: Ctx, px: float, py: float) -> void:
	ctx.save()
	ctx.translate(px,py)
	ctx.rotate(ang)
	if t <= warn:
		var charge := float(t)/maxi(1,warn)
		ctx.glow(0,0,C.red,8+charge*20,charge)
	else:
		var age := t-warn
		var energy := 0.8+0.2*sin(age*0.83)
		ctx.line(0,0,400,0,C.rgba(C.magenta,0.14),14)
		ctx.line(0,0,400,0,C.rgba(C.magenta,0.72),6)
		for i in 16:
			var d := fposmod(i*25.0+age*4.5,400)
			ctx.glow(d,0,C.magenta,22,0.54*energy)
			var side := -1.0 if i%2 else 1.0
			ctx.line(d,side*4,minf(400,d+12),side*3,C.rgba(Color.WHITE,0.65))
		ctx.line(0,0,400,0,Color.WHITE,2.0)
		ctx.glow(0,0,C.magenta,30,1)
		ctx.circle(0,0,4.0*energy,Color.WHITE)
	ctx.restore()

func draw(ctx: Ctx, cam: Vector2) -> void:
	var px := roundf(x - cam.x)
	var py := roundf(y - cam.y)
	match type:
		"dagger":
			var f := 1.0 if vx > 0 else -1.0
			if SubWeapons.draw_proj(ctx, "dagger", px, py, 0.0, f, 15):
				ctx.fill_rect(px - f * 9, py, 5, 1, C.rgba(C.cyan, 0.5)); ctx.glow(px, py, C.cyan, 14, 0.6); return
			ctx.save(); ctx.translate(px, py); ctx.scale(f, 1)
			ctx.fill_rect(-6, -2, 13, 4, C.ink)
			ctx.poly_fill(PackedVector2Array([Vector2(-1, -1.5), Vector2(6, 0), Vector2(-1, 1.5)]), "#c4d2ea")
			ctx.fill_rect(-1, -1, 5, 1, C.cyan)
			ctx.fill_rect(-5, -1, 4, 2, "#4a3222"); ctx.fill_rect(-2, -2, 1, 4, "#7c8aa8")
			ctx.restore(); ctx.glow(px, py, C.cyan, 14, 0.6)
		"grenade":
			if SubWeapons.draw_proj(ctx, "grenade", px, py, ang, 1.0, 11):
				if t % 8 < 4: ctx.glow(px, py, "#9cff6a", 10, 0.7)
				return
			ctx.save(); ctx.translate(px, py); ctx.rotate(t * 0.3)
			ctx.fill_rect(-3, -4, 6, 8, C.ink); ctx.fill_rect(-2, -3, 4, 6, "#3a4a3a")
			ctx.fill_rect(-2, -4, 4, 1, "#7c8aa8"); ctx.fill_rect(-2, 3, 4, 1, "#7c8aa8")
			ctx.fill_rect(-1, -1, 2, 2, "#9cff6a" if t % 8 < 4 else "#2a5a2a")
			ctx.restore()
			if t % 8 < 4: ctx.glow(px, py, "#9cff6a", 10, 0.7)
		"disc":
			if SubWeapons.draw_proj(ctx, "disc", px, py, ang, 1.0, 13):
				ctx.glow(px, py, C.magenta, 14, 0.6); return
			ctx.save(); ctx.translate(px, py); ctx.rotate(t * 0.6)
			for k in 4:
				ctx.rotate(PI / 2); ctx.poly_fill(PackedVector2Array([Vector2(0, -2), Vector2(6, -3), Vector2(2, 2)]), C.ink)
			for k in 4:
				ctx.rotate(PI / 2); ctx.poly_fill(PackedVector2Array([Vector2(0, -1), Vector2(5, -2), Vector2(1, 1)]), "#c4d2ea")
			ctx.fill_rect(-1, -1, 2, 2, C.magenta)
			ctx.restore(); ctx.glow(px, py, C.magenta, 14, 0.6)
		"flask":
			if not SubWeapons.draw_proj(ctx, "flask", px, py, ang, 1.0, 12):
				ctx.fill_rect(px - 3, py - 4, 6, 8, "#9fd8ff")
			ctx.glow(px, py, "#9fd8ff", 10, 0.5)
		"frost":
			var a := minf(1.0, life / 30.0) * minf(1.0, t / 6.0)
			var hw := w / 2 * minf(1.0, 0.4 + t / 10.0)
			var fy := py + h / 2
			ctx.fill_rect(px - hw, fy - 3, hw * 2, 3, Color(0.78, 0.93, 1.0, 0.55 * a))
			ctx.fill_rect(px - hw + 3, fy - 4, hw * 2 - 6, 1, Color(1, 1, 1, 0.6 * a))
			var k := 0
			while k < int(hw * 2) - 2:
				var sx := px - hw + 2 + k
				var hh := 2.0 + float((k * 7 + 3) % 5) * (1.2 if (k / 4) % 2 == 0 else 0.6)
				ctx.poly_fill(PackedVector2Array([Vector2(sx - 1, fy - 3), Vector2(sx + 0.5, fy - 3 - hh), Vector2(sx + 2, fy - 3)]), Color(0.86, 0.96, 1.0, 0.85 * a))
				k += 4 + (k % 3)
			for i in 3:
				var mx := px - hw + fmod(t * 0.7 + i * 23.0, hw * 2)
				ctx.fill_rect(mx, fy - 7 - (t + i * 9) % 5, 6, 2, Color(0.75, 0.9, 1.0, 0.18 * a))
			ctx.glow(px, fy - 3, "#9fd8ff", hw + 6, 0.35 * a)
		"chakram":
			for k in 3:
				var ta := ang - 0.5 - k * 0.45
				ctx.line(px + cos(ta) * 9, py + sin(ta) * 9, px + cos(ta - 0.35) * 9, py + sin(ta - 0.35) * 9, C.rgba(C.cyan, 0.7 - k * 0.2), 2)
			if not SubWeapons.draw_proj(ctx, "chakram", px, py, ang, 1.0, 13):
				ctx.fill_rect(px - 4, py - 4, 8, 8, "#2a2a38")
			ctx.glow(px, py, C.cyan, 14, 0.55)
		"rivet":
			ctx.line(px - vx * 3, py - vy * 3, px, py, C.rgba(Color("#ff8a3a"), 0.6), 3)
			if not SubWeapons.draw_proj(ctx, "rivet", px, py, ang, 1.0, 13):
				ctx.fill_rect(px - 4, py - 2, 8, 4, "#ff8a3a")
			ctx.glow(px, py, "#ff8a3a", 12, 0.7)
		"gdrone":
			if life < 50 and (life >> 2) % 2 == 0: return
			var ice := Color("#7fe8ff")
			var bob := sin(t * 0.3 + idx) * 1.0
			# motion trail
			for i in range(dtr.size() - 1, 0, -1):
				var a: Vector2 = dtr[i] - cam; var b: Vector2 = dtr[i - 1] - cam
				ctx.line(a.x, a.y + bob, b.x, b.y + bob, C.rgba(ice, 0.35 * (1.0 - float(i) / dtr.size())), 2)
			DroneFX.thrust(ctx, null, px, py + bob + 4, Color("#4fd8ff"), t + idx * 11, 0.6)
			if zt > 0:
				var zxs := zx - cam.x; var zys := zy - cam.y
				var pts := PackedVector2Array([Vector2(px, py)])
				for i in range(1, 6):
					var u := i / 6.0
					pts.push_back(Vector2(lerpf(px, zxs, u) + C.rnd(-3, 3), lerpf(py, zys, u) + C.rnd(-3, 3)))
				pts.push_back(Vector2(zxs, zys))
				ctx.poly_stroke(pts, C.rgba(ice, 0.6), 3, false)
				ctx.poly_stroke(pts, Color.WHITE, 1, false)
				# forks splitting off the main bolt
				for k in [2, 4]:
					var o: Vector2 = pts[k]
					var fork := PackedVector2Array([o, o + Vector2(C.rnd(-7, 7), C.rnd(-7, 7)), o + Vector2(C.rnd(-12, 12), C.rnd(-12, 12))])
					ctx.poly_stroke(fork, C.rgba(ice, 0.7), 1, false)
				# impact: a ring that bursts out on the target
				var r := (8 - zt) * 2.2
				ctx.poly_stroke(Ents.ellipse_pts(zxs, zys, r, r, 0.0), C.rgba(Color.WHITE, zt / 8.0), 1)
				ctx.glow(zxs, zys, ice, 14, 0.8)
				ctx.glow(px, py + bob, Color.WHITE, 10, zt / 8.0)
			if not SubWeapons.draw_proj(ctx, "drones", px, py + bob, 0.0, 1.0, 11):
				ctx.circle(px, py + bob, 3, "#2a2a38")
			# charging back up: an arc ring tightens around it before the next zap
			if cd < 14 and cd > 0:
				var k := 1.0 - cd / 14.0
				ctx.poly_stroke(Ents.ellipse_pts(px, py + bob, 9 - 5 * k, 9 - 5 * k, 0.0), C.rgba(ice, 0.25 + 0.5 * k), 1)
			ctx.glow(px, py + bob, "#4fd8ff", 9, 0.5)
		"stamp":
			var k := minf(1.0, t / 12.0)
			if t < 14:
				SubWeapons.draw_proj(ctx, "stasis", px, py - 18 * (1.0 - k), 0.0, 1.0, 16)
			else:
				var u := (t - 12) / 38.0
				var r := 18 + u * 300
				ctx.poly_stroke(SubWeapons._hex(px, py + 8, r), C.rgba(Color("#7fc0ff"), 0.9 * (1 - u)), 3)
				ctx.poly_stroke(SubWeapons._hex(px, py + 8, r * 0.7), C.rgba(Color("#bfe0ff"), 0.6 * (1 - u)), 1)
				ctx.poly_stroke(SubWeapons._hex(px, py + 8, 10), C.rgba(Color.WHITE, 1 - u), 2)
				ctx.glow(px, py + 8, "#5aa8ff", 40, 1 - u)
		"bolt":
			_laser(ctx,px,py)
		"ring":
			var c: Color = C.col(col) if col != null else C.magenta
			var r := 5 + sin(t * 0.4) * 1.5
			_ellipse(ctx, px, py, r * 0.6, r * 1.6, c, 2)
			_ellipse(ctx, px + 3, py, r * 0.4, r * 1.2, C.rgba(Color.WHITE, 0.7), 1)
			ctx.glow(px, py, c, 18, 0.7)
		"shock":
			var c: Color = C.col(col) if col != null else C.sodium
			for k in 4:
				ctx.fill_rect(px - 2 - k * 2 * signf(vx), py + h / 2 - (8 - k * 2) - (1.0 if t % 4 < 2 else 0.0), 2, 8 - k * 2, C.rgba(c, 1 - k * 0.22))
			ctx.glow(px, py + h / 2 - 4, c, 14, 0.8)
		"note":
			ctx.save(); ctx.translate(px, py)
			ctx.poly_fill(_bell(5, 4, 7), C.ink)
			ctx.poly_fill(_bell(4, 3, 6), "#8a7fb0")
			ctx.fill_rect(-2, -3, 1, 4, "#c4d2ea"); ctx.fill_rect(-1, 4, 2, 2, C.magenta)
			ctx.restore(); ctx.glow(px, py, C.magenta, 10, 0.5)
		"beam":
			_beam(ctx,px,py)
		"card":
			# index card turning in the air: it narrows as it flips edge-on, a red ruled line, a cut-glint edge
			var fw := 3.5 * absf(cos(t * 0.35)) + 0.6
			ctx.save(); ctx.translate(px, py); ctx.rotate(ang)
			ctx.fill_rect(-fw - 0.5, -2.5, fw * 2 + 1, 5, C.ink)
			ctx.fill_rect(-fw, -2, fw * 2, 4, "#efe6d2")
			ctx.fill_rect(-fw, -1, fw * 2, 1, "#c84040")
			ctx.fill_rect(-fw, 1, fw * 2, 1, "#a8b8d0")
			ctx.restore()
			if (t >> 2) % 3 == 0: ctx.fill_rect(px + 2, py - 2, 1, 1, Color.WHITE)
			ctx.glow(px, py, "#fff0d0", 6, 0.35)
		"cup":
			ctx.save(); ctx.translate(px, py); ctx.rotate(ang)
			ctx.fill_rect(-3, -3, 6, 6, C.ink)
			ctx.fill_rect(-2, -2, 4, 4, "#f2f2f6"); ctx.fill_rect(-2, -2, 4, 1, "#d4a22c"); ctx.fill_rect(2, -1, 1, 2, "#d4a22c")
			ctx.restore()
			ctx.glow(px, py, "#ffb070", 8, 0.35)
		"scald":
			var a := minf(1.0, life / 30.0) * minf(1.0, t / 6.0)
			var hw := w / 2 * minf(1.0, 0.4 + t / 8.0)
			var fy := py + h / 2
			ctx.fill_rect(px - hw, fy - 2, hw * 2, 2, Color(0.55, 0.32, 0.18, 0.75 * a))
			ctx.fill_rect(px - hw + 2, fy - 3, hw * 2 - 4, 1, Color(0.95, 0.75, 0.55, 0.6 * a))
			for i in 3:
				var mx := px - hw + fmod(t * 0.5 + i * 11.0, hw * 2)
				ctx.fill_rect(mx, fy - 6 - (t + i * 7) % 6, 1, 3, Color(1, 0.92, 0.85, 0.35 * a))
			ctx.glow(px, fy - 2, "#ff9050", hw + 4, 0.3 * a)
		"pulse":
			if t > warn:
				var u := float(t - warn) / dur
				var cw := 10.0 * (1.0 - u * 0.6)
				ctx.fill_rect(px - cw / 2, py - 60, cw, 60, C.rgba(Color("#ffb040"), 0.55 * (1 - u)))
				ctx.fill_rect(px - 1, py - 60, 2, 60, C.rgba(Color.WHITE, 0.9 * (1 - u)))
				_ellipse(ctx, px, py, 12 + u * 10, 3 + u * 2, C.rgba(Color("#ffd890"), 1 - u), 2)
				ctx.glow(px, py - 10, "#ffb040", 26, 0.9 * (1 - u))
		"lash":
			if t > warn:
				var k := minf(1.0, (t - warn) / 4.0)
				ctx.line(px + sin(t) * 3, 0, px, py * k, C.ink, 4)
				ctx.line(px + sin(t) * 3, 0, px, py * k, "#4a5068", 2)
				ctx.fill_rect(px - 1, py * k - 3, 3, 3, C.cyan)
				ctx.glow(px, py * k, C.cyan, 16, 0.8)

func _ellipse(ctx: Ctx, cx: float, cy: float, rx: float, ry: float, c: Color, wd: float) -> void:
	var pts := PackedVector2Array()
	for i in 17:
		var a := i / 16.0 * TAU
		pts.push_back(Vector2(cx + cos(a) * rx, cy + sin(a) * ry))
	ctx.poly_stroke(pts, c, wd, false)

func _bell(wb: float, hb: float, top: float) -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(-wb, hb), Vector2(-wb + 1, -2)])
	for i in range(1, 8):
		var u := i / 8.0
		var p0 := Vector2(-wb + 1, -2); var c := Vector2(0, -top); var p1 := Vector2(wb - 1, -2)
		pts.push_back(p0.lerp(c, u).lerp(c.lerp(p1, u), u))
	pts.push_back(Vector2(wb - 1, -2)); pts.push_back(Vector2(wb, hb))
	return pts

## Shared by the projectile factories and the ARMS preview, before enemy defenses.
static func sub_damage(stats: Dictionary, id: String) -> float:
	var a := Items.atk(stats)
	match id:
		"dagger": return roundf(a * 0.7 + 4)
		"grenade": return roundf(a * 1.05 + 9)
		"flask": return roundf(a * 0.5 + 4)
		"chakram": return roundf(a * 0.75 + 5)
		"rivet": return roundf(a * 1.5 + 12)
		"disc": return roundf(a * 0.6 + 3)
		"drones": return roundf(a * 0.3 + 3)
	return 0

static func frost_damage(power: float) -> float:
	return maxf(2.0, roundf(power * 0.4))

static func rivet_blast_damage(power: float) -> float:
	return roundf(power * 0.6)

static func make_sub(g, type: String, px: float, py: float, f: int) -> Proj:
	var power := sub_damage(g.stats, type)
	if type == "dagger":
		return Proj.new({"type": type, "owner": "player", "x": px, "y": py, "vx": f * 5.0, "w": 12.0, "h": 6.0, "dmg": power, "life": 80})
	if type == "grenade":
		return Proj.new({"type": type, "owner": "player", "x": px, "y": py - 2, "vx": f * 2.3, "vy": -3.3, "w": 6.0, "h": 8.0, "dmg": power, "life": 160})
	if type == "flask":
		return Proj.new({"type": type, "owner": "player", "x": px, "y": py - 2, "vx": f * 2.4, "vy": -3.4, "w": 8.0, "h": 10.0, "dmg": power, "life": 160})
	if type == "chakram":
		return Proj.new({"type": type, "owner": "player", "x": px, "y": py, "vx": f * 5.8, "vy": -0.5, "w": 13.0, "h": 13.0, "dmg": power, "life": 170, "pierce": true})
	if type == "rivet":
		return Proj.new({"type": type, "owner": "player", "x": px, "y": py - 4, "vx": f * 2.7, "vy": -4.8, "w": 9.0, "h": 9.0, "dmg": power, "life": 200, "pierce": true})
	if type == "stasis":
		return Proj.new({"type": "stamp", "owner": "player", "x": px, "y": py, "life": 50})
	if type == "disc":
		return Proj.new({"type": type, "owner": "player", "x": px, "y": py, "vx": f * 4.2, "vy": 0.0, "w": 12.0, "h": 12.0, "dmg": power, "life": 140, "pierce": true, "rehit": 14})
	return null

static func make_drone(g, i: int) -> Proj:
	var power := sub_damage(g.stats, "drones")
	if i == 0: g.audio.sfx("drone"); g.audio.sfx("charge")
	var p = g.player
	return Proj.new({"type": "gdrone", "owner": "player", "x": p.x, "y": p.y - 30, "idx": i, "cd": 20 + i * 13, "w": 0.0, "h": 0.0, "dmg": power, "life": 330})
