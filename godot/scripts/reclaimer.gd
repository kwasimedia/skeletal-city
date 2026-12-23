class_name Reclaimer

enum { SUPPLIES, REFIT, GEAR, SELL, BUYBACK }
const TABS := ["SUPPLY","REFITS","GEAR","SELL","BUYBACK"]
const PRICES := {"relay_loop":45,"slip_ring":65,"glass_core":90,"trauma_kit":28,"deep_charge":24}
const UNLOCK := {"slip_ring":4,"trauma_kit":4,"deep_charge":5,"glass_core":6}
const SALVAGE := {"hypo":4,"tonic":3,"recall":6,"trauma_kit":10,"deep_charge":8}

# ID, display name, cost, description, artwork.
const STOCK := [
	["hypo","MED-HYPO",12,"Restores 40 HP from Items.","hypo"],
	["tonic","NEURAL TONIC",10,"Restores 30 MP from Items.","tonic"],
	["cells","CELL PACK",8,"Adds five subweapon cells.",""],
	["recall","RECLAMATION PASS",20,"One way here from registered floors.","recall"]
]
# The original accessory is a blueprint, never a consumable.
const REFITS := [
	["temper","DRIVE REFIT",85,"Permanent +3 ATK.","clutch"],
	["reservoir","NEURAL RESERVOIR",60,"Permanent +10 max MP.","index_seal"],
	["contract","STAFF PRICING",35,"25% off supplies, rounded down in CR.","audit_pin"],
	["mesh","VITAL MESH",80,"Permanent +15 max HP.","triad"],
	["lining","PHASE LINING",95,"Permanent +2 DEF with any armor.","phase_cuff"]
]

static func catalog(g,tab:int) -> Array:
	if tab==REFIT: return REFITS
	var rows := STOCK.duplicate() if tab==SUPPLIES else []
	if tab==SUPPLIES or tab==GEAR:
		for id in PRICES:
			var item := Items.item(id)
			if item.has("slot") != (tab==GEAR): continue
			rows.append([id,item.name.to_upper(),PRICES[id],item.desc,id])
		return rows
	var inventory: Dictionary = g.stats.inv if tab==SELL else g.stats.buyback
	for id in inventory:
		if inventory[id]<=0: continue
		var item := Items.item(id)
		if item.is_empty(): continue
		if tab==SELL and g.stats.equip.values().has(id): continue
		if not item.has("slot") and not SALVAGE.has(id): continue
		var amount := int(SALVAGE.get(id,18 if item.get("slot")=="acc" else 24))
		rows.append([id,item.name.to_upper(),amount,item.desc,id])
	return rows

static func greeting(g) -> String:
	if g.flags.get("f6_done",false): return "Heading up? Take the Glass Core. Carefully."
	if g.flags.get("f5_done",false): return "Board's gone. Their batteries still work."
	if g.flags.get("f4_done",false): return "Salvaged a courier's ring. Try it on."
	return "I keep what they throw away. You buying?"

static func installed(g, row: Array) -> bool:
	if row[0]=="temper": return g.stats.get("temper",0)>0
	return g.flags.get("refit_"+row[0],false)

static func price(g, row: Array) -> int:
	if (row in STOCK or (PRICES.has(row[0]) and Items.item(row[0]).has("use"))) and g.flags.get("refit_contract",false):
		return int(row[2])-floori(float(row[2])*.25)
	return int(row[2])

static func open(g) -> void:
	if not g.shop.is_empty(): return
	g.shop = {"cur":0,"tab":SUPPLIES,"pending":"","note":greeting(g)}
	if not g.flags.get("met_reclaimer",false):
		g.flags.met_reclaimer = true
		g.stats.inv.recall = int(g.stats.inv.get("recall",0))+1
		g.shop.note = "First pass is free. Walk out through storage."
	g.audio.sfx("menu")

static func blocked(g, row: Array) -> String:
	var id: String = row[0]
	if UNLOCK.has(id) and not g.flags.get("f%d_done"%UNLOCK[id],false):
		return "Clear Floor %d to unlock."%UNLOCK[id]
	if Items.item(id).has("slot"):
		if g.stats.buyback.get(id,0)>0: return "Reclaim this from Buyback."
		if g.stats.inv.get(id,0)>0: return "Already owned."
	if row in REFITS:
		if installed(g,row): return "Already installed."
		if g.stats.buyback.get(row[4],0)>0 and g.stats.inv.get(row[4],0)<1:
			return "Get the %s from Buyback." % Items.item(row[4]).name
		if g.stats.inv.get(row[4],0)<1 and not g.flags.get("got_"+row[4],false):
			return "Bring me the %s." % Items.item(row[4]).name
	elif row[0]=="cells":
		if g.stats.cells>94: return "Make room for five cells first."
	elif g.stats.inv.get(row[0],0)>=99: return "Inventory full."
	var shortfall := price(g,row)-int(g.stats.credits)
	if shortfall>0: return "Need %d more CR." % shortfall
	return ""

static func trade(g,row:Array) -> void:
	var m: Dictionary = g.shop
	var s: Dictionary = g.stats
	var id: String = row[0]
	var cost: int = row[2]
	if m.tab==SELL:
		if s.inv.get(id,0)<1 or s.equip.values().has(id): return
		if m.pending!=id:
			m.pending = id
			m.note = "Confirm again to sell one for %d CR."%cost
			g.audio.sfx("menu")
			return
		s.inv[id] -= 1
		s.credits += cost
		if Items.item(id).has("slot"):
			s.buyback[id] = int(s.buyback.get(id,0))+1
		m.note = "Sold %s. +%d CR."%[row[1],cost]
	else:
		if s.buyback.get(id,0)<1 or s.credits<cost:
			m.note = "Not enough credits."
			g.audio.sfx("deny")
			return
		s.credits -= cost
		s.buyback[id] -= 1
		s.inv[id] = int(s.inv.get(id,0))+1
		m.note = "Reclaimed %s."%row[1]
	m.pending = ""
	m.cur = clampi(m.cur,0,maxi(0,catalog(g,m.tab).size()-1))
	g.audio.sfx("pickup")

static func update(g, inp) -> void:
	var m: Dictionary = g.shop
	if inp.pressed.back and m.pending!="":
		m.pending = ""
		m.note = ""
		return
	if inp.pressed.back or inp.pressed.pause:
		m.clear()
		g.audio.sfx("menu")
		inp.clear()
		return
	if inp.pressed.left or inp.pressed.right:
		m.tab = posmod(m.tab+(-1 if inp.pressed.left else 1),TABS.size())
		m.pending = ""
		m.cur = 0
		m.note = ""
		g.audio.sfx("menu")
		return
	var rows := catalog(g,m.tab)
	if rows.is_empty(): return
	if inp.pressed.up or inp.pressed.down:
		m.pending = ""
		m.cur = posmod(int(m.cur)+(-1 if inp.pressed.up else 1),rows.size())
		m.note = ""
		g.audio.sfx("menu")
	elif inp.pressed.confirm:
		var row: Array = rows[m.cur]
		if m.tab in [SELL,BUYBACK]:
			trade(g,row)
			return
		m.note = blocked(g,row)
		if m.note!="":
			g.audio.sfx("deny")
			return
		g.stats.credits -= price(g,row)
		match row[0]:
			"cells": g.stats.cells += 5
			"temper": g.stats.temper = 3
			"reservoir":
				g.stats.baseMp += 10
				g.stats.mp += 10
			"mesh":
				g.stats.baseHp += 15
				g.stats.hp += 15
			"lining": g.stats.con += 2
			"contract": pass # The saved installation flag drives the discount.
			_: g.stats.inv[row[0]] = int(g.stats.inv.get(row[0],0))+1
		if m.tab==REFIT:
			g.flags["refit_"+row[0]] = true
			m.note = "Installed. You keep the %s." % Items.item(row[4]).name
		else:
			m.note = "Packed and ready."
		g.audio.sfx("pickup")

static func recall_blocked(g) -> String:
	var p = g.player
	var floor_n := int(g.room.def.get("floor",1))
	if floor_n==3: return "No workshop signal in the simulation."
	if g.room.id=="f4_workshop": return "Already at the workshop."
	if not g.can_save_here().is_empty() or g.cutscene: return "Pass unavailable during fights or transit."
	if not SvcLift.registered(g,4): return "Register the Reading Room lift first."
	if not SvcLift.registered(g,floor_n): return "Register this floor's lift first."
	if not p.ground or p.state!="stand" or p.attack!=null: return "Stand on solid ground first."
	return ""

static func recall(g) -> void:
	if recall_blocked(g)!="" or g.stats.inv.get("recall",0)<1:
		g.audio.sfx("deny")
		return
	g.stats.inv.recall -= 1
	g.state = "play"
	g.transition = {"kind":"recall","t":0}
	g.audio.sfx("door")

static func draw(ctx: Ctx,g) -> void:
	var m: Dictionary = g.shop
	ctx.fill_rect(0,0,C.VW,C.VH,Color(0,0,0,.48))
	ctx.fill_rect(53,10,278,196,"#080e19")
	ctx.fill_rect(53,10,278,1,C.sodium)
	ctx.text("THE RECLAIMER",65,18,C.sodium)
	ctx.text("%d CR" % int(g.stats.credits),318,18,C.cyan,1,"right")
	for i in TABS.size():
		if i==m.tab: ctx.fill_rect(59+i*53,31,53,15,"#183344")
		ctx.text(TABS[i],85+i*53,35,Color.WHITE if i==m.tab else "#98adbc",1,"center")
	var rows := catalog(g,m.tab)
	var trade_tab: bool = m.tab in [SELL,BUYBACK]
	var first := clampi(m.cur-2,0,maxi(0,rows.size()-5))
	if rows.size()>5:
		ctx.text("%d/%d"%[m.cur+1,rows.size()],192,18,"#98adbc",1,"center")
	if rows.is_empty():
		ctx.text("NOTHING TO SELL" if m.tab==SELL else "NO GEAR HELD",192,90,"#98adbc",1,"center")
	for i in range(first,mini(first+5,rows.size())):
		var row: Array = rows[i]
		var y := 55+(i-first)*19
		if i==m.cur:
			ctx.fill_rect(59,y-5,266,18,"#183344")
			ctx.fill_rect(59,y-5,2,18,C.cyan)
		if row[0]=="cells":
			var tex := Art.tex("obj_cell")
			ctx.image_region(tex,Rect2(Vector2.ZERO,tex.get_size()),Rect2(67,y-4,12,16))
		else:
			Ents.draw_item_icon(ctx,row[4],73,y+4,17)
		ctx.text(row[1],88,y,Color.WHITE if i==m.cur else Color("#9cb0c6"))
		var count := int(g.stats.cells if row[0]=="cells" else g.stats.inv.get(row[0],0))
		if m.tab==BUYBACK: count = int(g.stats.buyback[row[0]])
		if m.tab in [SUPPLIES,SELL,BUYBACK]: ctx.text("x%d"%count,245,y,"#98adbc",1,"right")
		if trade_tab:
			ctx.text(("+%d CR" if m.tab==SELL else "%d CR")%row[2],318,y,C.sodium if m.tab==SELL else C.cyan,1,"right")
		elif m.tab==REFIT and installed(g,row):
			ctx.text("INSTALLED",318,y,C.sodium,1,"right")
		elif m.tab==GEAR and count>0:
			ctx.text("OWNED",318,y,C.sodium,1,"right")
		elif UNLOCK.has(row[0]) and not g.flags.get("f%d_done"%UNLOCK[row[0]],false):
			ctx.text("LOCKED",318,y,"#978796",1,"right")
		else:
			ctx.text("%d CR"%price(g,row),318,y,C.cyan if blocked(g,row)=="" else Color("#978796"),1,"right")
	ctx.line(60,145,324,145,"#335372")
	var note := str(m.note)
	if not rows.is_empty():
		var selected: Array = rows[m.cur]
		ctx.text(selected[3],65,151,"#d1dcea")
		if not trade_tab and note=="": note = blocked(g,selected)
	if m.tab==REFIT:
		var selected: Array = rows[m.cur]
		ctx.text("REQUIRES: %s (KEPT)" % Items.item(selected[4]).name.to_upper(),65,164,"#98adbc")
	elif m.tab==SELL:
		ctx.text("GEAR CAN BE BOUGHT BACK. SUPPLIES CANNOT.",65,164,"#98adbc")
	elif m.tab==GEAR:
		ctx.text("EQUIP IN THE ACCESSORY SLOT",65,164,"#98adbc")
	elif m.tab==SUPPLIES and g.flags.get("refit_contract",false):
		ctx.text("STAFF PRICING ACTIVE",65,164,C.cyan)
	ctx.text(note,65,177,C.sodium)
	var action := "SELL" if m.tab==SELL else "BUY"
	ctx.text("L/R: TAB   CONFIRM: %s   BACK: %s"%[action,"CANCEL" if m.pending!="" else "LEAVE"],65,192,Color.WHITE)
