class_name SurveyMap
extends RefCounted
## Persistent pins live with the save's stats; the viewport and cursor are session-only.
const CELL := Vector2(96,56)
const BOSSES := ["enforcer","choirmaster","warden","crewmate","custodian","proxy","ndegwa","charlez","caretaker","arbiter","founder","dispatch_unit","foreman","redactor","auditor","convergence","vale"]
const HINTS := {
	"relay": [Vector2i(6,2),"slide","relay_maintenance_open"],
	"spire": [Vector2i(7,0),"grapple","array_vital_coil"],
	"signal_junction": [Vector2i(8,2),"grapple","array_vital_coil"],
	"catacombs": [Vector2i(4,3),"lumen","sump_charm"]
}
const REWARDS := {"sump":"sump_charm","transmission_crown":"array_vital_coil","relay_dispatch":"relay_neural_coil"}
var floor_id := 1
var cursor := Vector2i.ZERO
var zoom := 0
var repeat := 0
var from_menu := false
var bounds := {}
var cells := {}
var floors := []

func _init() -> void:
	for r in Room.world().rooms:
		var f := int(r.get("floor",1))
		var rect := Rect2i(int(r.gx),int(r.gy),int(r.w),int(r.h))
		bounds[f] = bounds[f].merge(rect) if bounds.has(f) else rect
		var data := Room.get_def(r.id)
		for x in range(rect.position.x,rect.end.x):
			for y in range(rect.position.y,rect.end.y):
				cells[Vector2i(x,y)] = data

static func key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x,cell.y]

static func location(g) -> Vector2i:
	return Vector2i(int(g.room.def.gx)+floori(g.player.x/C.SCR_W),int(g.room.def.gy)+floori((g.player.y-10)/C.SCR_H))

func open(g, menu := false) -> void:
	from_menu = menu
	floor_id = int(g.room.def.get("floor",1))
	cursor = location(g)
	zoom = 0
	repeat = 0
	floors = [floor_id]
	for cell in cells:
		var f := int(cells[cell].get("floor",1))
		if not floors.has(f) and g.visited.has(key(cell)): floors.append(f)
	floors.sort()
	g.state = "map"

func update(g) -> void:
	var inp: GameInput = g.input
	var p := inp.pressed
	if p.map or p.pause or p.back:
		g.state = "pause" if from_menu else "play"
		g.audio.sfx("menu")
		inp.clear()
		return
	if p.block or p.sub:
		var step := 1 if p.sub else -1
		floor_id = floors[posmod(floors.find(floor_id)+step,floors.size())]
		if floor_id == int(g.room.def.get("floor",1)):
			cursor = location(g)
		else:
			for cell in cells:
				if bounds[floor_id].has_point(cell) and g.visited.has(key(cell)):
					cursor = cell
					break
	if p.attack: zoom = (zoom+1)%3
	if p.confirm and g.visited.has(key(cursor)):
		if not g.stats.has("survey_pins"): g.stats.survey_pins = []
		var pins: Array = g.stats.survey_pins
		if pins.has(key(cursor)): pins.erase(key(cursor))
		else: pins.append(key(cursor))
		g.audio.sfx("select")
	var h := inp.held
	var dir := Vector2i(int(h.right)-int(h.left),int(h.down)-int(h.up))
	if dir == Vector2i.ZERO:
		repeat = 0
	elif repeat <= 0 or p.up or p.down or p.left or p.right:
		var b: Rect2i = bounds[floor_id]
		cursor = (cursor+dir).clamp(b.position,b.end-Vector2i.ONE)
		repeat = 13 if p.up or p.down or p.left or p.right else 5
	else: repeat -= 1

func percent(g, f := 0) -> int:
	var total := 0
	var found := 0
	for cell in cells:
		if f != 0 and not bounds[f].has_point(cell): continue
		total += 1
		if g.visited.has(key(cell)): found += 1
	return floori(100.0*found/maxi(1,total))

static func stamp(ctx: Ctx, name: String, at: Vector2, size: float) -> void:
	var tex := Art.tex(name)
	if tex == null: return
	var dims := Vector2(tex.get_size())
	var box := dims*size/maxf(dims.x,dims.y)
	ctx.image_region(tex,Rect2(Vector2.ZERO,dims),Rect2(at-box/2,box))

func passage_known(id: String, g) -> bool:
	# A past visit also counts for saves made before entrance flags existed.
	match id:
		"relay": return g.flags.get("survey_relay",false) or g.visited.has("7,2")
		"spire": return g.flags.get("survey_array_entry",false) or g.visited.has("8,2")
		"catacombs": return g.flags.get("survey_sump_in",false) or g.visited.has("4,4")
		"f2_payroll": return g.flags.get("ledger_reader",false) or g.flags.get("ledger_open",false)
	return true

func visible_hint(cell: Vector2i, id: String, g) -> Array:
	var hint: Array = HINTS.get(id,[])
	if hint.is_empty() or hint[0] != cell or g.flags.get(hint[2],false): return []
	return hint if passage_known(id,g) else []

func features(cell: Vector2i, d: Dictionary, g) -> Array:
	var result := []
	var local := cell-Vector2i(int(d.gx),int(d.gy))
	for obj in d.get("ents",[]):
		if obj.type not in ["save","svclift","teleport","doorway","gate","npc"]: continue
		if Vector2i(floori(obj.x/24.0),floori(obj.y/14.0)) != local: continue
		match obj.type:
			"save": result.append(["SAVE","obj_save"])
			"svclift": result.append(["LIFT","obj_svc_lift"])
			"teleport": result.append(["WARP","obj_teleport_pad"])
			"doorway":
				if not passage_known(d.id,g): continue
				if obj.id == "ledger_in" and not g.flags.get("ledger_open",false):
					result.append(["OVERRIDE BADGE","obj_override_badge"])
					continue
				if not result.has(["PASSAGE","sump_exit"]): result.append(["PASSAGE","sump_exit"])
			"npc":
				if obj.get("sprite") == "vendor": result.append(["VENDOR","survey_vendor"])
			"gate":
				if obj.get("kind") == "lock" and not g.flags.get(obj.get("flag"),false):
					result.append(["LOCKED","obj_security_shutter"])
	for enemy in d.get("enemies",[]):
		if enemy.type in BOSSES and Vector2i(floori(enemy.x/24.0),floori(enemy.y/14.0)) == local:
			var portrait := "survey_" + str({"enforcer":"vosk","founder":"sereya"}.get(enemy.type,enemy.type))
			result.append(["BOSS","obj_dispatch_unit" if enemy.type=="dispatch_unit" else portrait])
			break
	return result

func draw(ctx: Ctx, g, area: Rect2, f: int, focus: Vector2i, level: int, mini := false) -> void:
	var b: Rect2i = bounds[f]
	var span := b.size
	if mini: span = Vector2i(5,3)
	elif level > 0: span = span.min(Vector2i(7,4) if level == 1 else Vector2i(4,3))
	var start := focus-Vector2i(span.x/2,span.y/2)
	if not mini: start = start.clamp(b.position,b.end-span)
	var unit := minf(area.size.x/span.x,area.size.y/span.y*12.0/7.0)
	var size := Vector2(unit,unit*7.0/12.0)
	var origin := area.get_center()-Vector2(span)*size/2.0
	var here := location(g)
	var pins: Array = g.stats.get("survey_pins",[])
	for y in span.y:
		for x in span.x:
			var cell := start+Vector2i(x,y)
			if not b.has_point(cell) or not cells.has(cell) or not g.visited.has(key(cell)): continue
			var d: Dictionary = cells[cell]
			var dst := Rect2(origin+Vector2(x,y)*size,size)
			var mid := dst.get_center()
			ctx.image_region(Art.tex("survey_layout"),Rect2(Vector2(cell)*CELL,CELL),dst)
			for door in d.get("doors",[]):
				if int(door.cx)!=cell.x or int(door.cy)!=cell.y: continue
				var dir: Vector2i = {"L":Vector2i.LEFT,"R":Vector2i.RIGHT,"T":Vector2i.UP,"B":Vector2i.DOWN}[door.side]
				var pt := mid+Vector2(dir)*size*.5
				var linked: bool = g.visited.has(key(cell+dir))
				if door.get("hidden",false) and not linked: continue
				var length := 1.0 if mini else 2.4
				ctx.line(pt.x-dir.y*length,pt.y-dir.x*length,pt.x+dir.y*length,pt.y+dir.x*length,C.cyan if linked else C.sodium,1.3)
			if not mini:
				var marks := features(cell,d,g)
				var width := minf(13,size.x/maxi(marks.size(),2))
				for i in marks.size():
					stamp(ctx,marks[i][1],mid+Vector2((i-(marks.size()-1)*.5)*width,0),width)
				var hint := visible_hint(cell,d.id,g)
				if not hint.is_empty():
					var point := dst.end-Vector2(4,4)
					ctx.glow(point.x,point.y,C.sodium,8,.85)
					if hint[1]=="lumen": Ents.draw_item_icon(ctx,"lumen",point.x,point.y,10)
					else: Powers.draw_icon(ctx,hint[1],point.x,point.y,10)
			if pins.has(key(cell)):
				ctx.text("*",dst.position.x+1,dst.position.y,C.sodium)
			if cell == here:
				var pos := dst.position+Vector2(fposmod(g.player.x,C.SCR_W)/C.SCR_W,fposmod(g.player.y-10,C.SCR_H)/C.SCR_H)*size
				ctx.glow(pos.x,pos.y,C.cyan,5 if mini else 10,.9)
				ctx.circle(pos.x,pos.y,1.4 if mini else 2.2,Color.WHITE)
	if level >= 0 and not mini:
		var pos := origin+Vector2(focus-start)*size
		UI.srect(ctx,pos.x,pos.y,size.x,size.y,C.sodium)

func screen(ctx: Ctx, g) -> void:
	ctx.image_region(Art.tex("survey_panel"),Rect2(0,0,1152,648),Rect2(0,0,384,216))
	ctx.text("O-K  /  ARCOLOGY SURVEY",10,10,C.cyan)
	ctx.text("F%02d   %d%%   /   TOWER %d%%" % [floor_id,percent(g,floor_id),percent(g)],373,10,Color.WHITE,1,"right")
	draw(ctx,g,Rect2(9,34,262,144),floor_id,cursor,zoom)
	ctx.fill_rect(279,31,99,151,Color("#06111eee"))
	ctx.text("SECTOR  %02d:%02d" % [cursor.x,cursor.y],285,37,C.sodium)
	var known: bool = g.visited.has(key(cursor)) and cells.has(cursor)
	if known:
		var d: Dictionary = cells[cursor]
		ctx.image_region(Art.tex("survey_view"),Rect2(Vector2(cursor)*CELL*2,CELL*2),Rect2(285,49,87,51))
		var line := ""
		var row := 105
		for word in String(d.name).to_upper().split(" "):
			if UI.tw(line+word)>87:
				ctx.text(line,285,row,Color.WHITE)
				line = ""
				row += 9
			line += word+" "
		ctx.text(line,285,row,Color.WHITE)
		var labels := PackedStringArray()
		for mark in features(cursor,d,g): labels.append(mark[0])
		ctx.text(" ".join(labels),285,128,C.cyan)
		var hint := visible_hint(cursor,d.id,g)
		if not hint.is_empty():
			ctx.text({"slide":"POD SLIDE","lumen":"LUMEN LENS","grapple":"GRAPPLE LINE"}[hint[1]],285,140,C.sodium)
		elif REWARDS.has(d.id):
			ctx.text("CLAIMED" if g.flags.get(REWARDS[d.id],false) else "UNCLAIMED",285,140,C.sodium)
		if g.stats.get("survey_pins",[]).has(key(cursor)): ctx.text("* PINNED",285,153,C.sodium)
	else:
		ctx.text("UNSURVEYED",285,57,"#94afc0")
	var count: int = g.stats.get("survey_pins",[]).size()
	ctx.text("%d %s  /  Z%d" % [count,"PIN" if count==1 else "PINS",zoom+1],285,169,"#8fbdcf")
	ctx.text("AMBER: UNEXPLORED   CYAN: LINKED   WHITE: YOU",10,181,"#a3cad9")
	var pad: bool = g.input.last_device == "pad"
	ctx.text("D-PAD MOVE   A PIN   X ZOOM   LB/Y FLOOR   B BACK" if pad else "WASD MOVE   SPACE PIN   J ZOOM   F/Q FLOOR   M BACK",192,201,Color.WHITE,1,"center")
