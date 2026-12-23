class_name C
## Shared constants, palette and small helpers (port of util.js).

const VW := 384
const VH := 216
## Canvas pixels per game pixel (project viewport is VW*PX x VH*PX). Tobin's sprites use this density.
const PX := 3.0
const TS := 16
const SCR_TW := 24
const SCR_TH := 14
const SCR_W := 384
const SCR_H := 224

# Palette: deep blacks and purples, wet cyan/magenta neon, warm sodium orange.
const ink := Color("#07040d")
const voidc := Color("#0b0716")
const deep := Color("#140b24")
const night := Color("#1d1233")
const purple := Color("#2b1a47")
const violet := Color("#40285e")
const mauve := Color("#634683")
const lilac := Color("#9479b6")
const cyan := Color("#38f4ff")
const cyanM := Color("#19b4cc")
const cyanD := Color("#0d5c72")
const magenta := Color("#ff3fd8")
const magM := Color("#c21fa6")
const magD := Color("#5e1257")
const sodium := Color("#ffa040")
const sodiumM := Color("#d9711f")
const sodiumD := Color("#7a3812")
const red := Color("#ff3b4e")
const redD := Color("#7a1426")
const green := Color("#6dffa8")
const stone := Color("#3b3350")
const stoneL := Color("#5a5074")
const stoneD := Color("#221c31")
const steel := Color("#43506a")
const steelL := Color("#7889a8")
const steelD := Color("#232a3a")
const chrome := Color("#c4d2ea")
const chromeD := Color("#6c7a96")
const skin := Color("#c99a7e")
const skinD := Color("#8a5f4e")
const white := Color("#f2ecff")

static var _cache := {}

## Accepts a Color or an html string ("#rrggbb") and returns a Color.
static func col(v) -> Color:
	if v is Color:
		return v
	if v == null:
		return Color(0, 0, 0, 0)
	var s: String = v
	if _cache.has(s):
		return _cache[s]
	var c := Color(s)
	_cache[s] = c
	return c

static func rgba(c, a: float) -> Color:
	var k := col(c)
	return Color(k.r, k.g, k.b, a)

## amt < 0 darkens, > 0 lightens (matches the JS shade()).
static func shade(c, amt: float) -> Color:
	var k := col(c)
	if amt < 0:
		return Color(k.r * (1.0 + amt), k.g * (1.0 + amt), k.b * (1.0 + amt), k.a)
	return Color(k.r + (1.0 - k.r) * amt, k.g + (1.0 - k.g) * amt, k.b + (1.0 - k.b) * amt, k.a)

static func mix(a, b, t: float) -> Color:
	return col(a).lerp(col(b), t)

static func overlap(a: Dictionary, b: Dictionary) -> bool:
	return a.x < b.x + b.w and a.x + a.w > b.x and a.y < b.y + b.h and a.y + a.h > b.y

static func box(x: float, y: float, w: float, h: float) -> Dictionary:
	return {"x": x, "y": y, "w": w, "h": h}

static func rnd(a: float = 1.0, b = null) -> float:
	if b == null:
		return randf() * a
	return a + randf() * (float(b) - a)

static func sgn(v: float) -> int:
	return 1 if v > 0 else (-1 if v < 0 else 0)

static func choose(arr: Array):
	return arr[randi() % arr.size()]
