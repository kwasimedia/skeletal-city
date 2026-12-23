class_name WhipArt
## In-world hardware cut from the item paintings by tools/tobin_live/whip_atlas.py.
## Drawn in game pixels but on the 1/3-pixel canvas grid (C.PX), so links and arcs keep sprite-level detail.

const S := 1.0 / 3.0
const INK := Color("#07040d")
const ENERGY := [Color("#22f4ff"), Color("#a1edff"), Color("#ff992e"), Color("#7fe8ff"), Color("#ffd060")]
const HARDWARE := preload("res://assets/whip_hardware.png")
const TIPS := [Vector2(4.6,1.85),Vector2(5.3,5.7),Vector2(6.9,6.9),Vector2(3.4,2.5),Vector2(1.5,1.5)]

static func tier_of(weapon) -> int:
	match str(weapon):
		"whip_mk2": return 1
		"arc_chain": return 2
		"live_lash": return 3
		"exec_wire": return 4
	return 0

static func q(v: float) -> float:
	return roundf(v * 3.0) / 3.0

static func dot(ctx: Ctx, x: float, y: float, c: Color, n: float = 1.0) -> void:
	ctx.fill_rect(q(x - S * (n - 1) * 0.5), q(y - S * (n - 1) * 0.5), S * n, S * n, c)

## Evenly spaced samples along the polyline: [pos, tangent] pairs.
static func samples(pts: PackedVector2Array, step: float) -> Array:
	var out := []
	var acc := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]; var b := pts[i]
		var L := a.distance_to(b)
		if L < 0.001: continue
		var d := (b - a) / L
		while acc <= L:
			out.push_back([a + d * acc, d])
			acc += step
		acc -= L
	return out

static func draw(ctx: Ctx, pts: PackedVector2Array, tier: int, lvl: int, active: bool, t: int) -> void:
	if pts.size() < 2: return
	var color: Color = ENERGY[tier]
	var links := samples(pts,2.15 if tier>=3 else 2.45+.21*tier)
	if links.size()<2: return
	var tip := pts[-1]
	if links[-1][0].distance_to(tip)>.5: links.append([tip,links[-1][1]])
	if tier!=1 and tier!=4: ctx.poly_stroke(pts,INK,1,false)
	if tier==4:
		ctx.poly_stroke(pts,Color("#ffd060"),1,false)
		ctx.poly_stroke(pts,Color("#fff4c4"),1,false)
	for i in range(1,links.size()):
		var a: Vector2 = links[i-1][0]
		var b: Vector2 = links[i][0]
		var axis := b-a
		var length := axis.length()
		if tier==4:
			continue
		if tier==3:
			_part(ctx,tier,2,(a+b)*.5,axis.angle(),Vector2(length+.15,1.2))
			if i%4==0:
				var fork := (a+b)*.5+axis.orthogonal().normalized()*(1.2 if i%8==0 else -1.2)
				ctx.poly_stroke(PackedVector2Array([a,fork,b]),color,1,false)
			continue
		var width := 1.02 if tier==0 else (1.9 if tier==1 else 1.76)
		if tier>0 and i%2==0: width *= .54
		if tier==2 and i%2==1:
			var rim := axis.orthogonal().normalized()*.49
			for offset in [rim,-rim]:
				_part(ctx,tier,2,(a+b)*.5+offset,axis.angle(),Vector2(length+.32,.85))
		else:
			_part(ctx,tier,2,(a+b)*.5,axis.angle(),Vector2(length+.44,width))
		if tier==0 and i%6==0:
			dot(ctx,b.x,b.y,Color("#dc62ed"),2)
		if tier==2 and i%2==1:
			var inset := (a+b)*.5+axis.orthogonal().normalized()*.5
			var diode := Color("#4ae3ff") if i%4==1 else Color("#ea55ee")
			ctx.poly_stroke(PackedVector2Array([inset-axis*.18,inset+axis*.18]),diode,1,false)
			if (active or lvl>0) and (i+t/4)%6==0:
				var spark := inset+axis.orthogonal().normalized()*1.55
				ctx.poly_stroke(PackedVector2Array([a,spark,b]),color,1,false)
	var direction := pts[-2].direction_to(tip)
	var head_size: Vector2 = TIPS[tier]
	_part(ctx,tier,1,tip+direction*.25,direction.angle(),head_size)
	if tier==2 or active: ctx.glow(tip.x,tip.y,color,4+lvl,.16)
	var grip_axis := pts[0].direction_to(links[mini(2,links.size()-1)][0])
	_part(ctx,tier,0,pts[0]+grip_axis*.85,grip_axis.angle(),Vector2(7.2,1.86))

static func _part(ctx: Ctx, tier: int, column: int, center: Vector2, angle: float, size: Vector2) -> void:
	var src_size: Vector2 = [Vector2(128,32),Vector2(128,128),Vector2(96,48)][column]
	_stamp(ctx,Rect2(Vector2(column,tier)*128,src_size),center,angle,size)

static func _stamp(ctx: Ctx, src: Rect2, center: Vector2, angle: float, size: Vector2) -> void:
	ctx.save()
	ctx.translate(center.x,center.y)
	ctx.rotate(angle)
	ctx.image_region(HARDWARE,src,Rect2(-size*.5,size))
	ctx.restore()

## Arc Chain: little arcs flicker around the coiled whip at Tobin's hip while it's stowed.
static func idle_sparks(ctx: Ctx, hip: Vector2, t: int) -> void:
	var pulse := 0.5 + 0.5 * sin(t * 0.18)
	ctx.glow(hip.x, hip.y, Color("#ffa040"), 7, 0.12 + 0.16 * pulse)
	if (t / 3) % 4 == 0:
		var line := PackedVector2Array()
		var a := randf() * TAU
		for k in 4:
			line.push_back(hip + Vector2(cos(a + k * 0.5), sin(a + k * 0.5)) * randf_range(1.2, 2.6))
		ctx.poly_stroke(line, Color(1.0, 0.7, 0.3, 0.8), 0.34, false)

## Energy gathering in Tobin's hand while a strike is charged.
static func charge_fx(ctx: Ctx, hand: Vector2, tier: int, ch: int, lvl: int, t: int) -> void:
	var col: Color = ENERGY[tier]
	var k := minf(1.0, ch / 50.0)
	var flick := 0.7 + 0.3 * sin(t * (0.6 if lvl >= 2 else 0.35))
	ctx.glow(hand.x, hand.y, col, 5 + 7 * k, (0.25 + 0.31 * k) * flick)
	# motes spiralling in
	for i in 4 + lvl * 3:
		var an := t * 0.21 + i * TAU / (4 + lvl * 3)
		var rr := (10.0 - fmod(t * 0.5 + i * 2.3, 10.0)) * (0.6 + 0.6 * k)
		dot(ctx, hand.x + cos(an) * rr, hand.y + sin(an) * rr * 0.8, col.lightened(0.4), 1.0 if lvl < 2 else 2.0)
	if lvl >= 2:
		ctx.circle(hand.x, hand.y, 3.0 + 1.5 * sin(t * 0.5), Color(1, 1, 1, 0.5), false, 0.67)
		if tier == 2 and t % 2 == 0:
			var line := PackedVector2Array([hand])
			var a := randf() * TAU
			var p := hand
			for s in 4:
				p += Vector2(cos(a), sin(a)) * randf_range(1.5, 3.0); a += randf_range(-1.0, 1.0)
				line.push_back(p)
			ctx.poly_stroke(line, Color(1.0, 0.75, 0.35, 0.9), 0.67, false)
