class_name TobinSprite
extends RefCounted
## Full-figure cels from tools/grok/tobin_full.py --bake . --apply.
## Sheets are drawn at SCALE x the game's pixel density: the game renders at 384x216 game pixels on a
## 1152x648 canvas, so one sprite pixel = one real canvas pixel (3 per game pixel).

const SCALE := 3.0
const DIR := "res://assets/sprites/"

## Which look each armour gives Tobin: [sheet set, palette variant].
const LOOKS := {
	"": ["heronocoat", "rig"],
	"coat_contractor": ["heronocoat", "rig"],
	"coat_plated": ["herocoat", "duster"],
	"vestment": ["herocoat", "choir"],
	"coat_hazard": ["herojacket", "hazard"],
	"coat_hood": ["herohood", "market"],
	"coat_archive": ["herogreatcoat", "archive"],
	"coat_ward9": ["herojacket", "ward9"],
}

static var meta := {}          # set -> parsed json
static var tex := {}           # "set_variant" -> Texture2D

static func _load_set(set_name: String) -> Dictionary:
	if meta.has(set_name): return meta[set_name]
	var f := FileAccess.open(DIR + "tobin_%s.json" % set_name, FileAccess.READ)
	if f == null:
		meta[set_name] = {}
		return meta[set_name]
	var m = JSON.parse_string(f.get_as_text())
	meta[set_name] = m if m is Dictionary else {}
	return meta[set_name]

static func _tex(set_name: String, variant: String) -> Texture2D:
	var k := set_name + "_" + variant
	if not tex.has(k):
		var path := DIR + "tobin_%s_%s.png" % [set_name, variant]
		tex[k] = load(path) if ResourceLoader.exists(path) else null
	return tex[k]

static func look_for(armor) -> Array:
	var key := "" if armor == null else str(armor)
	var lk: Array = LOOKS.get(key, LOOKS[""])
	if _load_set(lk[0]).is_empty() or _tex(lk[0],lk[1]) == null:
		if lk != LOOKS[""]: return look_for("")
		for s in ["nocoat", "coat"]:
			if not _load_set(s).is_empty(): return [s, "base"]
	return lk

static func info(set_name: String, anim: String) -> Dictionary:
	var m := _load_set(set_name)
	if m.is_empty() or not m.anims.has(anim): return {}
	return m.anims[anim]

static func count(set_name: String, anim: String) -> int:
	var a := info(set_name, anim)
	return int(a.get("count", 1)) if not a.is_empty() else 1

## Index of the last sampled frame whose start time is <= t (for timed attacks).
static func timed_index(set_name: String, anim: String, t: float) -> int:
	var a := info(set_name, anim)
	if a.is_empty() or not a.has("times"): return 0
	var idx := 0
	var times: Array = a.times
	for i in times.size():
		if t >= float(times[i]): idx = i
	return idx

## Grip point of the near hand for a frame, in game pixels relative to the feet (facing right).
static func hand(set_name: String, anim: String, i: int) -> Vector2:
	var a := info(set_name, anim)
	if a.is_empty(): return Vector2(6, -18)
	var h: Array = a.hand[clampi(i, 0, a.hand.size() - 1)]
	return Vector2(h[0], h[1])

## Point on the coiled whip at the hip for a frame (game pixels from the feet, facing right).
static func hip(set_name: String, anim: String, i: int) -> Vector2:
	var a := info(set_name, anim)
	if a.is_empty() or not a.has("hip"): return Vector2(-1, -18)
	var h: Array = a.hip[clampi(i, 0, a.hip.size() - 1)]
	return Vector2(h[0], h[1])

## Draw one frame with the feet at (sx, sy) in game pixels.
static func draw(ctx: Ctx, set_name: String, variant: String, anim: String, i: int, sx: float, sy: float, facing: int, mod: Color = Color.WHITE, k: float = 1.0) -> bool:
	var m := _load_set(set_name)
	var t := _tex(set_name, variant)
	if m.is_empty() or t == null or not m.anims.has(anim): return false
	var a: Dictionary = m.anims[anim]
	var n := int(a.count)
	var idx := int(a.start) + clampi(i, 0, n - 1)
	var cols := int(m.cols)
	var fw := float(m.frame_w); var fh := float(m.frame_h)
	var src := Rect2((idx % cols) * fw, (idx / cols) * fh, fw, fh)
	var ax := float(m.anchor[0]); var ay := float(m.anchor[1])
	ctx.save()
	# snap to the sprite's own pixel grid (1/3 game pixel) so motion stays smooth and crisp
	ctx.translate(roundf(sx * SCALE) / SCALE, roundf(sy * SCALE) / SCALE)
	ctx.scale(float(facing) * k / SCALE, k / SCALE)
	ctx._sync()
	ctx.ci.draw_texture_rect_region(t, Rect2(-ax, -ay, fw, fh), src, Color(mod.r, mod.g, mod.b, mod.a * ctx.alpha))
	ctx.restore()
	return true

## Head-and-shoulders crop of the idle frame, for the HUD portrait. dst is in game pixels.
static func draw_portrait(ctx: Ctx, set_name: String, variant: String, dst: Rect2) -> bool:
	var m := _load_set(set_name)
	var t := _tex(set_name, variant)
	if m.is_empty() or t == null or not m.has("portrait"): return false
	var p: Array = m.portrait
	ctx.image_region(t, Rect2(p[0], p[1], p[2], p[3]), dst)
	return true
