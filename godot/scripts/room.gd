class_name Room
extends RefCounted
## A room: tile grid from data/rooms/<id>.json, baked art, collision queries (port of room.js).

const SOLID_TILES := "BSGFRPK"
const DOOR_ROWS := [8, 9, 10]
const DOOR_COLS := [10, 11, 12, 13]

static var _defs := {}
static var _world := {}
static var _cells := {}

var def: Dictionary
var id: String
var tw: int
var th: int
var pw: float
var ph: float
var grid: PackedStringArray = PackedStringArray()
var doors: Array = []
var stairs: Array = []
var props: Array = []
var theme: String
var tex: Texture2D
## Optional 3x-density bake (assets/rooms/<id>@3x.png); the game draws it instead of tex when present.
var tex_hi: Texture2D

static func is_solid_ch(ch: String) -> bool:
	return ch != "" and ch != "." and SOLID_TILES.contains(ch)

static func world() -> Dictionary:
	if _world.is_empty():
		_world = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	return _world

static func get_def(rid: String) -> Dictionary:
	if not _defs.has(rid):
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/rooms/%s.json" % rid))
		_defs[rid] = d
	return _defs[rid]

## The room covering world screen cell (cx, cy), or {} when none.
static func room_at_cell(cx: int, cy: int) -> Dictionary:
	if _cells.is_empty():
		for r in world().rooms:
			for dy in int(r.h):
				for dx in int(r.w):
					var cell := Vector2i(int(r.gx)+dx,int(r.gy)+dy)
					if not _cells.has(cell): _cells[cell] = r
	return _cells.get(Vector2i(cx,cy),{})

func _init(rid: String) -> void:
	id = rid
	def = get_def(rid)
	tw = int(def.tiles.width); th = int(def.tiles.height)
	pw = tw * C.TS; ph = th * C.TS
	for row in def.tiles.rows:
		var s: String = row
		for i in s.length():
			grid.push_back(s[i])
	doors = def.get("doors", []) if def.get("doors") != null else []
	for s in def.get("stairs", []):
		var x0: float = s.x * C.TS
		var y0: float = s.y * C.TS
		var ln: float = s.len * C.TS
		var dir := int(s.dir)
		stairs.push_back({"x0": x0, "y0": y0, "x1": x0 + dir * ln, "y1": y0 - ln, "dir": dir, "len": ln})
	props = def.get("props", [])
	theme = def.get("theme", "city")
	var hp := "res://assets/rooms/%s@3x.png" % rid
	tex_hi = load(hp) if ResourceLoader.exists(hp) else null
	if tex_hi == null: tex = load("res://assets/rooms/%s.png" % rid)

func ch(tx: int, ty: int) -> String:
	if tx >= 0 and ty >= 0 and tx < tw and ty < th:
		return grid[ty * tw + tx]
	var cx := int(def.gx) + int(floor(float(tx) / C.SCR_TW))
	var cy := int(def.gy) + int(floor(float(ty) / C.SCR_TH))
	return "." if not room_at_cell(cx, cy).is_empty() else "B"

func set_ch(tx: int, ty: int, c: String) -> void:
	if tx >= 0 and ty >= 0 and tx < tw and ty < th:
		grid[ty * tw + tx] = c

func solid(tx: int, ty: int) -> bool:
	return is_solid_ch(ch(tx, ty))

func water_y(t: float) -> float:
	var w = def.get("water")
	if w == null:
		return INF
	return (w.y + sin(t / (w.period * 60.0) * PI * 2.0) * w.amp) * C.TS

func in_dark(x: float, y: float) -> bool:
	var dk = def.get("dark")
	if dk == null:
		return false
	for d in dk:
		if x >= d.x * C.TS and x < (d.x + d.w) * C.TS and y >= d.y * C.TS and y < (d.y + d.h) * C.TS:
			return true
	return false
