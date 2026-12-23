class_name Rig
## Bone-hierarchy rig + renderer (port of skeleton.js).
## Figures are tapered, outlined limb segments (hips > torso > neck > head, shoulders > upper arm > forearm > hand,
## hips > thigh > shin > foot) with clothing shapes layered on top. Poses are joint angles in radians.

const RIG := {"thigh": 9.0, "shin": 9.0, "foot": 4.0, "torso": 12.0, "neck": 2.5, "head": 4.2, "upper": 7.5, "fore": 7.0}
const INK := Color("#07040d")
const BASE_POSE := {"lean": 0.0, "head": 0.0, "aF": 0.15, "eF": 0.3, "aB": -0.1, "eB": 0.3, "tF": 0.1, "kF": 0.05, "tB": -0.1, "kB": 0.05, "bob": 0.0, "plant": true, "rot": 0.0, "hipY": -18.0, "hipX": 0.0}

static func pose(o: Dictionary) -> Dictionary:
	var p := BASE_POSE.duplicate()
	p.merge(o, true)
	return p

static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var o := {}
	for k in a:
		if (a[k] is float or a[k] is int) and b.has(k) and (b[k] is float or b[k] is int):
			o[k] = lerpf(a[k], b[k], t)
		else:
			o[k] = a[k] if t < 0.5 or not b.has(k) else b[k]
	for k in b:
		if not o.has(k):
			o[k] = b[k]
	return o

static func _dd(a: float) -> Vector2: return Vector2(sin(a), cos(a))
static func _du(a: float) -> Vector2: return Vector2(sin(a), -cos(a))

static func solve(rig: Dictionary, p: Dictionary, s: float = 1.0) -> Dictionary:
	var leg := func(t: float, k: float) -> Dictionary:
		var kn = _dd(t) * rig.thigh * s
		var a := t - k
		var an = kn + _dd(a) * rig.shin * s
		var fa := clampf(-0.6 * a, -0.6, 1.3)
		var toe = an + Vector2(cos(fa) * rig.foot * s, sin(fa) * rig.foot * s)
		return {"kn": kn, "an": an, "toe": toe}
	var LF: Dictionary = leg.call(float(p.tF), float(p.kF))
	var LB: Dictionary = leg.call(float(p.tB), float(p.kB))
	var hy: float
	if p.get("plant", true):
		hy = -maxf(maxf(LF.an.y, LB.an.y), maxf(LF.toe.y, LB.toe.y)) - 1.5 * s + float(p.get("bob", 0.0))
	else:
		hy = float(p.get("hipY", -18.0)) * s + float(p.get("bob", 0.0))
	var hip := Vector2(float(p.get("hipX", 0.0)), hy)
	var lf := {"kn": hip + LF.kn, "an": hip + LF.an, "toe": hip + LF.toe}
	var lb := {"kn": hip + LB.kn, "an": hip + LB.an, "toe": hip + LB.toe}
	var lean := float(p.lean)
	var up := _du(lean)
	var n := Vector2(cos(lean), sin(lean))
	var chest = hip + up * rig.torso * s
	var neck = chest + _du(lean + float(p.head) * 0.5) * rig.neck * s
	var head = neck + _du(lean + float(p.head)) * rig.head * s * 0.9
	var sh_base = chest + up * (-1.6 * s)
	var sh_f = sh_base + n * (0.8 * s)
	var sh_b = sh_base + n * (-0.8 * s)
	var arm := func(sh: Vector2, a: float, e: float) -> Dictionary:
		var el = sh + _dd(a) * rig.upper * s
		var ha = el + _dd(a + e) * rig.fore * s
		return {"sh": sh, "el": el, "ha": ha, "ang": a + e}
	return {"hip": hip, "lf": lf, "lb": lb, "chest": chest, "neck": neck, "head": head, "up": up, "n": n,
		"af": arm.call(sh_f, float(p.aF), float(p.eF)), "ab": arm.call(sh_b, float(p.aB), float(p.eB)),
		"s": s, "lean": lean, "headAng": lean + float(p.head)}

## Tapered segment with round joints and an outline.
static func limb(ctx: Ctx, a: Vector2, b: Vector2, wa: float, wb: float, fill, hi = null, ink = INK) -> void:
	var d := b - a
	var L := d.length()
	if L < 0.001: L = 1.0
	var nrm := Vector2(-d.y / L, d.x / L)
	ctx.begin_path()
	ctx.move_to(a.x + nrm.x * wa, a.y + nrm.y * wa)
	ctx.line_to(b.x + nrm.x * wb, b.y + nrm.y * wb)
	ctx.arc(b.x, b.y, wb, atan2(nrm.y, nrm.x), atan2(-nrm.y, -nrm.x), true)
	ctx.line_to(a.x - nrm.x * wa, a.y - nrm.y * wa)
	ctx.arc(a.x, a.y, wa, atan2(-nrm.y, -nrm.x), atan2(nrm.y, nrm.x), true)
	ctx.close_path()
	ctx.fill(fill)
	ctx.line_width = 1
	ctx.stroke(ink)
	if hi != null:
		ctx.line(a.x - nrm.x * wa * 0.45 + d.x * 0.1, a.y - nrm.y * wa * 0.45 + d.y * 0.1,
			b.x - nrm.x * wb * 0.45 - d.x * 0.1, b.y - nrm.y * wb * 0.45 - d.y * 0.1, hi)

static func poly(ctx: Ctx, pts: Array, fill, ink = INK, lw: float = 1.0) -> void:
	var pp := PackedVector2Array(pts)
	if fill != null:
		ctx.poly_fill(pp, fill)
	if ink != null:
		ctx.poly_stroke(pp, ink, lw)

static func head_pts(c: Vector2, ang: float, s: float, list: Array) -> Array:
	var ca := cos(ang); var sa := sin(ang)
	var out := []
	for q in list:
		out.push_back(Vector2(c.x + (q[0] * ca - q[1] * sa) * s, c.y + (q[0] * sa + q[1] * ca) * s))
	return out

const HEAD := [[-3, -4], [0, -5], [3, -4.2], [4, -2], [4.6, -0.2], [4, 0.8], [3.8, 2.2], [2.6, 3.8], [0.5, 4], [-2, 2.6], [-3.6, 0.2]]
const HAIR := [[-3.8, 0.8], [-4.3, -3.2], [-2, -5.8], [1.5, -6.2], [4.4, -4.2], [3.2, -3.4], [1.2, -3.9], [-0.6, -3], [-2.2, -2.2], [-2.6, 0.4]]
const HELM := [[-4, 1.5], [-4.3, -3.4], [-1.5, -5.8], [2.5, -5.6], [4.6, -3], [4.8, -0.6], [3.4, -0.8], [-1.5, -0.6], [-2.2, 2.4]]
const HOOD := [[-4.7, 3.9], [-5.1, -2.6], [-2.3, -5.8], [2.2, -5.6], [4.7, -2.2], [4.3, 1.9], [3.1, -1.0], [-0.8, -1.6], [-2.3, 1.4], [-2.9, 4.9]]

static func st(stl: Dictionary, k: String, d = null):
	var v = stl.get(k, d)
	return v

static func draw_head(ctx: Ctx, J: Dictionary, stl: Dictionary) -> void:
	var s: float = J.s
	var c: Vector2 = J.head
	var a: float = J.headAng
	var skin = stl.get("skin", C.skin)
	if stl.get("hood") != null:
		poly(ctx, head_pts(c, a, s, HOOD), C.shade(stl.hood, -0.2))
	poly(ctx, head_pts(c, a, s, HEAD), skin)
	poly(ctx, head_pts(c, a, s, [[-2, 2.6], [0.5, 4], [2.6, 3.8], [1, 2.6]]), C.shade(skin, -0.3), null)
	if stl.get("helmet") != null:
		poly(ctx, head_pts(c, a, s, HELM), stl.helmet)
		var vz := head_pts(c, a, s, [[1.2, -1.8], [4.8, -1.6]])
		ctx.line(vz[0].x, vz[0].y, vz[1].x, vz[1].y, stl.get("visor", C.cyan), 1.2 * s)
	elif stl.get("hair") != null:
		poly(ctx, head_pts(c, a, s, HAIR), stl.hair)
	if stl.get("hood") != null:
		poly(ctx, head_pts(c, a, s, [[-4.4, 3.5], [-4.8, -3], [-2, -6.2], [2.5, -6], [4.8, -3.2], [2.6, -4], [-1, -3.6], [-3, -0.6], [-2.6, 4.5]]), stl.hood)
	if stl.get("helmet") == null:
		var e: Vector2 = head_pts(c, a, s, [[2.4, -1.4]])[0]
		ctx.fill_rect(roundf(e.x), roundf(e.y), maxf(1, s), 1, stl.get("eye", INK))
		if stl.get("eyeGlow") != null:
			ctx.fill_rect(roundf(e.x), roundf(e.y), maxf(1, roundf(s)), maxf(1, roundf(s)), stl.eyeGlow)
		if s >= 1.8:
			var f := head_pts(c, a, s, [[1.4, -2.4], [3.4, -2.2], [4.4, -0.4], [4.0, 0.8], [2.4, 2.2], [3.6, 2.0]])
			var lc := C.shade(skin, -0.45)
			ctx.line(f[0].x, f[0].y, f[1].x, f[1].y, lc)
			ctx.line(f[2].x, f[2].y, f[3].x, f[3].y, lc)
			ctx.line(f[4].x, f[4].y, f[5].x, f[5].y, lc)
		if stl.get("scar") != null:
			var sc := head_pts(c, a, s, [[1.4, -3], [3.2, 0.6]])
			ctx.line(sc[0].x, sc[0].y, sc[1].x, sc[1].y, stl.scar)
	if stl.get("mask") != null:
		poly(ctx, head_pts(c, a, s, [[0.6, 0.4], [4.6, 0.2], [4.2, 2.8], [2.6, 4.2], [0.4, 3.4]]), stl.mask)
		var m: Vector2 = head_pts(c, a, s, [[3, 1.6]])[0]
		ctx.fill_rect(roundf(m.x), roundf(m.y), 1, 1, stl.get("maskGlow", C.red))

static func _draw_arm(ctx: Ctx, A: Dictionary, stl: Dictionary, back: bool) -> void:
	var s: float = stl._s
	var dk := -0.35 if back else 0.0
	var ca = stl.get("chromeArm")
	var sleeve: bool = ca != null and (ca.contains("B") if back else ca.contains("F"))
	var bulk: float = stl.get("bulk", 1.0)
	if sleeve:
		limb(ctx, A.sh, A.el, 2.2 * s, 1.8 * s, C.shade(C.chromeD, dk), C.shade(C.chrome, dk))
		limb(ctx, A.el, A.ha, 1.9 * s, 1.5 * s, C.shade(C.chrome, dk - 0.1), C.shade(C.white, dk))
		ctx.fill_rect(roundf(A.el.x), roundf(A.el.y), 1, 1, C.shade(C.cyan, dk))
	else:
		var sl = stl.get("sleeve", "#333344")
		limb(ctx, A.sh, A.el, 2.6 * s * bulk, 2.2 * s * bulk, C.shade(sl, dk), C.shade(sl, 0.25 + dk))
		limb(ctx, A.el, A.ha, 2.2 * s * bulk, 1.8 * s, C.shade(sl, dk - 0.08), C.shade(sl, 0.2 + dk))
		if stl.get("cuff") != null:
			limb(ctx, A.el.lerp(A.ha, 0.7), A.ha, 2.0 * s, 1.9 * s, C.shade(stl.cuff, dk), null)
	var d: Vector2 = A.ha - A.el
	var L := d.length()
	if L < 0.001: L = 1.0
	var hb: Vector2 = A.ha + d / L * 2.2 * s
	var gl = stl.get("glove") if stl.get("glove") != null else stl.get("skin", C.skin)
	limb(ctx, A.ha, hb, 1.5 * s, 1.2 * s, C.shade(gl, dk), null)

static func _draw_leg(ctx: Ctx, Lg: Dictionary, hip: Vector2, stl: Dictionary, back: bool) -> void:
	var s: float = stl._s
	var dk := -0.35 if back else 0.0
	var cl = stl.get("chromeLeg")
	var chrome: bool = cl != null and (cl.contains("B") if back else cl.contains("F"))
	var pants = C.chromeD if chrome else stl.get("pants", "#222233")
	var bulk: float = stl.get("bulk", 1.0)
	var boots = stl.get("boots", "#111118")
	limb(ctx, hip, Lg.kn, 3.2 * s * bulk, 2.6 * s, C.shade(pants, dk), C.shade(pants, 0.22 + dk))
	limb(ctx, Lg.kn, Lg.an, 2.6 * s, 2.0 * s, C.shade(C.chrome if chrome else pants, dk - 0.05), C.shade(C.white if chrome else pants, 0.2 + dk))
	if stl.get("kneePad") != null or chrome:
		var kp = stl.get("kneePad") if stl.get("kneePad") != null else C.chromeD
		var kn: Vector2 = Lg.kn
		poly(ctx, [kn + Vector2(-1.5 * s, -1.6 * s), kn + Vector2(2.2 * s, -1.2 * s), kn + Vector2(2 * s, 1.8 * s), kn + Vector2(-1 * s, 1.6 * s)], C.shade(kp, dk))
	var bt: Vector2 = Lg.kn.lerp(Lg.an, 0.45)
	limb(ctx, bt, Lg.an, 2.5 * s, 2.3 * s, C.shade(boots, dk), C.shade(boots, 0.25 + dk))
	var toe: Vector2 = Lg.toe
	var an: Vector2 = Lg.an
	var d := toe - an
	var L := d.length()
	if L < 0.001: L = 1.0
	var u := d / L
	var nrm := Vector2(-u.y, u.x)
	poly(ctx, [an - u * 2 * s - nrm * 2 * s, toe + u * 1.2 * s - nrm * 1.6 * s, toe + u * 1.4 * s + nrm * 1.2 * s, an - u * 2.2 * s + nrm * 1.6 * s], C.shade(boots, dk - 0.1))

## Draws a figure facing +x in local space; facing < 0 mirrors it. Returns the solved joints.
static func draw_human(ctx: Ctx, x: float, y: float, facing: int, p: Dictionary, stl: Dictionary, extras: Dictionary = {}) -> Dictionary:
	var s: float = stl.get("scale", 1.0)
	var rig: Dictionary = stl.get("rig", RIG)
	var J := solve(rig, p, s)
	stl._s = s
	ctx.save()
	ctx.translate(roundf(x), roundf(y))
	if facing < 0:
		ctx.scale(-1, 1)
	if float(p.get("rot", 0.0)) != 0.0:
		ctx.rotate(float(p.rot))
	if stl.get("alpha") != null:
		ctx.alpha = float(stl.alpha)
	var hip: Vector2 = J.hip
	var n: Vector2 = J.n
	var up: Vector2 = J.up
	var chest: Vector2 = J.chest
	var sway: float = extras.get("sway", 0.0)
	if extras.has("behind"):
		extras.behind.call(ctx, J)
	_draw_arm(ctx, J.ab, stl, true)
	var coat = stl.get("coat")
	var coat_len: float = stl.get("coatLen", 1.1)
	if coat != null:
		var hem_b: Vector2 = hip.lerp(J.lb.kn, coat_len + 0.05) + Vector2(-3 * s - sway, 2 * s)
		poly(ctx, [hip + n * (-3.6 * s), hip + n * (1 * s), hem_b + Vector2(3 * s, 1 * s), hem_b + Vector2(-2 * s - sway * 0.6, 0)], C.shade(coat, -0.4))
	if not stl.get("noLegs", false):
		_draw_leg(ctx, J.lb, hip, stl, true)
	var sh := chest + up * (-0.5 * s)
	var tw: float = stl.get("chestW", 3.8) * s
	var hw: float = stl.get("hipW", 3.2) * s
	poly(ctx, [sh + n * tw, hip + n * hw, hip + n * (-hw - 0.4 * s), sh + n * (-tw)], coat if coat != null else stl.get("torso", "#333344"))
	if stl.get("armor") != null:
		var ar = stl.armor
		poly(ctx, [chest + n * (tw * 0.95) + up * (-1 * s), chest + n * (tw * 0.9) + up * (-6 * s), chest + n * (-tw * 0.4) + up * (-6.5 * s), chest + n * (-tw * 0.5) + up * (-1 * s)], ar)
		var q := chest + n * (tw * 0.7) + up * (-2 * s)
		var q2 := chest + n * (-tw * 0.2) + up * (-2 * s)
		ctx.line(q.x, q.y, q2.x, q2.y, C.shade(ar, 0.35))
	if stl.get("ribs") != null:
		for k in range(1, 4):
			var q := sh.lerp(hip, k * 0.22)
			var a1 := q + n * (tw * 0.8)
			var a2 := q + n * (-tw * 0.2)
			ctx.line(a1.x, a1.y, a2.x, a2.y, stl.ribs)
	if coat != null:
		var a1 := sh + n * (tw * 0.55)
		var a2 := hip + n * (hw * 0.6)
		ctx.line(a1.x, a1.y, a2.x, a2.y, C.shade(coat, 0.3))
		if stl.get("trim") != null:
			var b1 := sh + n * tw
			var b2 := hip + n * hw
			ctx.line(b1.x, b1.y, b2.x, b2.y, stl.trim)
	if stl.get("rags") != null:
		for k in 3:
			var base := hip + n * ((k - 1) * 2.2 * s)
			poly(ctx, [base, base + Vector2(1.5 * s, 0), base + Vector2(0.5 * s - sway * 0.3, (5 + k * 2) * s)], C.shade(stl.rags, -0.1 * k))
	if not stl.get("noLegs", false):
		_draw_leg(ctx, J.lf, hip, stl, false)
	if coat != null:
		var hem_f: Vector2 = hip.lerp(J.lf.kn, coat_len) + Vector2(1 * s, 1 * s)
		poly(ctx, [hip + n * (hw + 0.3 * s), hem_f + Vector2(2.2 * s, 0), hem_f + Vector2(-2.5 * s - sway * 0.3, 1.5 * s), hip + n * (-1 * s)], coat)
		if stl.get("trim") != null:
			ctx.line(hem_f.x - 2.5 * s, hem_f.y + 1.5 * s, hem_f.x + 2.2 * s, hem_f.y, stl.trim)
	if stl.get("belt") != null:
		var b1 := hip + n * (-hw - 0.5 * s) + up * (1.5 * s)
		var b2 := hip + n * (hw + 0.4 * s) + up * (1.5 * s)
		limb(ctx, b1, b2, 1.1 * s, 1.1 * s, stl.belt, null)
		var bk := b1.lerp(b2, 0.78)
		ctx.fill_rect(roundf(bk.x), roundf(bk.y - 0.5), maxf(1, roundf(s)), maxf(1, roundf(s)), stl.get("buckle", C.sodium))
	if stl.get("collar") != null:
		poly(ctx, [chest + n * (-tw * 0.9), chest + n * (-tw * 0.8) + up * (4 * s), chest + n * (0.6 * s) + up * (2.5 * s), chest + n * (1.2 * s)], stl.collar)
	if extras.has("mid"):
		extras.mid.call(ctx, J)
	draw_head(ctx, J, stl)
	if stl.get("pauldron") != null:
		var a: Vector2 = J.af.sh
		var el: Vector2 = J.af.el
		var ang := atan2(el.y - a.y, el.x - a.x) - PI / 2
		var pts := []
		for q in [[-3.2, -1.8], [1, -3.2], [4, -1.2], [3.6, 2.2], [-1.6, 3]]:
			pts.push_back(Vector2(a.x + (q[0] * cos(ang) - q[1] * sin(ang)) * s, a.y + (q[0] * sin(ang) + q[1] * cos(ang)) * s))
		poly(ctx, pts, stl.pauldron)
		ctx.fill_rect(roundf(pts[1].x), roundf(pts[1].y + 1), 2, 1, C.shade(stl.pauldron, 0.4))
	_draw_arm(ctx, J.af, stl, false)
	if extras.has("front"):
		extras.front.call(ctx, J)
	ctx.restore()
	return J

## Convert a local joint (facing-relative) to world coordinates.
static func joint_world(x: float, y: float, facing: int, j: Vector2, rot: float = 0.0) -> Vector2:
	var jx := j.x; var jy := j.y
	if rot != 0.0:
		var c := cos(rot); var sn := sin(rot)
		var nx := jx * c - jy * sn
		jy = jx * sn + jy * c
		jx = nx
	return Vector2(roundf(x) + jx * (-1.0 if facing < 0 else 1.0), roundf(y) + jy)
