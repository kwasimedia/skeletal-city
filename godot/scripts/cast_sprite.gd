class_name CastSprite
extends RefCounted
## Pre-rendered pixel-art sheets for the enemies and bosses (made by tools/cast_sprites, same pipeline and
## pixel density as Tobin's): trooper, revenant, drone, turret, vosk, choirmaster.
## Characters in MK2_CAST draw from their MK II repaint instead (see mk2()).
## Each character has <name>.json plus one sheet per palette variant (<name>_<variant>.png); every character
## also has a "flash" sheet for the white hit flash. Sheets are 3 sprite pixels per game pixel (C.PX).

const SCALE := 3.0
const DIR := "res://assets/sprites/cast/"

static var meta := {}
static var tex := {}

## MK II repaints (promoted from the playtest, Dec 22): same frame layout as the sheets in DIR, one sheet per
## facing (<id>.png, <id>_left.png) plus a white-flash pair (_flash). The palette variants become tints.
const MK2_DIR := "res://assets/sprites/cast_mk2/"
const MK2_TINT := {
	"rage":Color(1.34,.76,.73), "angry":Color(1.34,.76,.73), "hot":Color(1.3,.84,.79),
	"charge":Color(1.15,1.18,1.36), "lock":Color(1.4,.86,.95), "cool1":Color(.92,1.1,1.28),
	"cool2":Color(.83,1.15,1.4), "cool3":Color(.79,1.2,1.55), "dead":Color(.52,.56,.64),
	"hurt":Color(1.24,.7,.77), "torn":Color(.86,.79,.74), "founder":Color(1.26,1.14,.85)
}
const MK2_CAST := ["revenant","vosk","choirmaster","drudge","orderly","warden","crewmate",
	"simsuper","construct","agent","custodian","proxy","aide","liquidator","ndegwa",
	"issa","charlez","charlez_frame","husk","docent","guard","caretaker","synapse","concierge"]
## Props drawn from the same sheets that MK II does not repaint.
const MK2_SKIP := ["canister","rack","rack_empty","rack_fall","fallen"]
static var mk2_tex := {}

## The MK II sheet for this character and facing, or null when it has none (falls back to the original).
static func mk2(n: String, anim: String, facing: int, flash := false) -> Texture2D:
	if n not in MK2_CAST or anim in MK2_SKIP: return null
	var k := n + ("_left" if facing < 0 else "") + ("_flash" if flash else "")
	if not mk2_tex.has(k):
		var path := MK2_DIR + k + ".png"
		mk2_tex[k] = load(path) if ResourceLoader.exists(path) else null
	return mk2_tex[k]

static func _meta(n: String) -> Dictionary:
	if meta.has(n): return meta[n]
	var f := FileAccess.open(DIR + n + ".json", FileAccess.READ)
	var m = JSON.parse_string(f.get_as_text()) if f != null else null
	meta[n] = m if m is Dictionary else {}
	return meta[n]

static func _tex(n: String, v: String) -> Texture2D:
	var k := n + "_" + v
	if not tex.has(k):
		var path := DIR + k + ".png"
		tex[k] = load(path) if ResourceLoader.exists(path) else null
	return tex[k]

static func has(n: String) -> bool:
	return not _meta(n).is_empty() and _tex(n, "base") != null

static func count(n: String, anim: String) -> int:
	var m := _meta(n)
	if m.is_empty() or not m.anims.has(anim): return 1
	return int(m.anims[anim].count)

## Frame for a looping animation from a phase in radians (walk cycles).
static func loop_index(n: String, anim: String, phase: float) -> int:
	var c := count(n, anim)
	return int(floor(fposmod(phase, TAU) / TAU * c)) % c

## Last sampled frame whose start time is <= t (timed attacks).
static func timed_index(n: String, anim: String, t: float) -> int:
	var m := _meta(n)
	if m.is_empty() or not m.anims.has(anim) or not m.anims[anim].has("times"): return 0
	var idx := 0
	var times: Array = m.anims[anim].times
	for i in times.size():
		if t >= float(times[i]): idx = i
	return idx

## Frame whose sampled value is nearest v (e.g. the Choirmaster's arm sweep, turret aim angle).
static func value_index(n: String, anim: String, v: float) -> int:
	var m := _meta(n)
	if m.is_empty() or not m.anims.has(anim) or not m.anims[anim].has("values"): return 0
	var vals: Array = m.anims[anim]["values"]
	var best := 0; var bd := INF
	for i in vals.size():
		var d := absf(float(vals[i]) - v)
		if d < bd: bd = d; best = i
	return best

## A named point baked into a frame (muzzle, blade tip, lamp...), game pixels from the anchor, facing right.
static func pt(n: String, anim: String, i: int, key: String, fallback := Vector2.ZERO) -> Vector2:
	var m := _meta(n)
	if m.is_empty() or not m.anims.has(anim): return fallback
	var pts: Dictionary = m.anims[anim].get("pts", {})
	if not pts.has(key): return fallback
	var a: Array = pts[key]
	var p: Array = a[clampi(i, 0, a.size() - 1)]
	return Vector2(p[0], p[1])

## Draw one frame with its anchor (feet, or centre for machines) at (sx, sy) in game pixels.
## clip_y: screen y below which nothing is drawn (used to hide the part of a body still under the floor).
static func draw(ctx: Ctx, n: String, variant: String, anim: String, i: int, sx: float, sy: float, facing: int, rot: float = 0.0, mod: Color = Color.WHITE, clip_y: float = INF) -> bool:
	var m := _meta(n)
	if m.is_empty() or not m.anims.has(anim): return false
	var t := _tex(n, variant)
	if t == null: t = _tex(n, "base")
	if t == null: return false
	var a: Dictionary = m.anims[anim]
	var idx := int(a.start) + clampi(i, 0, int(a.count) - 1)
	var cols := int(m.cols)
	var fw := float(m.frame_w); var fh := float(m.frame_h)
	var src := Rect2((idx % cols) * fw, (idx / cols) * fh, fw, fh)
	var dh := fh
	if clip_y != INF:
		dh = clampf((clip_y - sy) * SCALE + float(m.anchor[1]), 0.0, fh)
		if dh <= 0.0: return true
		src.size.y = dh
	ctx.save()
	ctx.translate(roundf(sx * SCALE) / SCALE, roundf(sy * SCALE) / SCALE)
	if rot != 0.0: ctx.rotate(rot)
	ctx.scale(float(facing) / SCALE, 1.0 / SCALE)
	ctx._sync()
	var dst := Rect2(-float(m.anchor[0]), -float(m.anchor[1]), fw, dh)
	var tint := Color(mod.r, mod.g, mod.b, mod.a * ctx.alpha)
	var replaced := false
	if OS.has_feature("editor") and ctx.ci.has_meta("cast_preview"):
		# Playtest compare hook: gets the original sheet and draws either version itself.
		replaced = ctx.ci.get_meta("cast_preview").call(ctx,n,variant,anim,facing,t,src,dst,tint,sx)
	if not replaced:
		var m2 := mk2(n, anim, facing, variant == "flash")
		if m2 != null: ctx.ci.draw_texture_rect_region(m2, dst, src, tint * MK2_TINT.get(variant, Color.WHITE))
		else: ctx.ci.draw_texture_rect_region(t, dst, src, tint)
	ctx.restore()
	return true

## Draws one horizontal band of a frame (rows y0..y1 in game px above the feet, y0 > y1 >= 0 measured upward
## as distance from the anchor) shifted sideways by dx: used for the data ghosts' glitch tearing.
static func draw_band(ctx: Ctx, n: String, variant: String, anim: String, i: int, sx: float, sy: float, facing: int, top: float, bot: float, dx: float, mod: Color = Color.WHITE) -> void:
	var m := _meta(n)
	if m.is_empty() or not m.anims.has(anim): return
	var t := _tex(n, variant)
	if t == null: return
	var m2 := mk2(n, anim, facing, variant == "flash")
	if m2 != null:
		t = m2; mod *= MK2_TINT.get(variant, Color.WHITE)
	var a: Dictionary = m.anims[anim]
	var idx := int(a.start) + clampi(i, 0, int(a.count) - 1)
	var cols := int(m.cols)
	var fw := float(m.frame_w); var fh := float(m.frame_h)
	var ay := float(m.anchor[1])
	var r0 := clampf(ay - top * SCALE, 0.0, fh); var r1 := clampf(ay - bot * SCALE, 0.0, fh)
	if r1 <= r0: return
	var src := Rect2((idx % cols) * fw, (idx / cols) * fh + r0, fw, r1 - r0)
	ctx.save()
	ctx.translate(roundf((sx + dx) * SCALE) / SCALE, roundf(sy * SCALE) / SCALE)
	ctx.scale(float(facing) / SCALE, 1.0 / SCALE)
	ctx._sync()
	ctx.ci.draw_texture_rect_region(t, Rect2(-float(m.anchor[0]), -ay + r0, fw, r1 - r0), src, Color(mod.r, mod.g, mod.b, mod.a * ctx.alpha))
	ctx.restore()
