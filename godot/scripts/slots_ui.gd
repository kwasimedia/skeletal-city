class_name SlotsUI
## New runs and loading checkpoints or suspended runs.

const VW := C.VW
const VH := C.VH
const TITLES := {"load": "LOAD GAME", "new": "NEW GAME: CHOOSE A SLOT"}

static func open(g, mode: String, from: String) -> void:
	var cur := maxi(0, g.current_slot - 1)
	if mode == "new" and SaveData.first_empty() > 0: cur = SaveData.first_empty() - 1
	elif mode == "load" and from == "title":
		var latest := SaveData.latest_suspend()
		if latest < 0: latest = SaveData.latest()
		cur = maxi(0, latest - 1)
	g.slots = {"mode": mode, "from": from, "cur": cur, "ask": null, "ask_yes": false, "msg": "", "msg_t": 0, "msg_col": C.cyan}
	g.state = "slots"

static func close(g) -> void:
	g.state = "title" if g.slots.from == "title" else "pause"
	if g.state == "title": g.title_cur = mini(g.title_cur, g.title_items().size() - 1)

static func _say(m: Dictionary, text: String, col = C.cyan) -> void:
	m.msg = text; m.msg_t = 150; m.msg_col = col

static func update(g) -> void:
	var m: Dictionary = g.slots; var inp: GameInput = g.input; var au = g.audio
	if m.msg_t > 0: m.msg_t -= 1
	var slot: int = m.cur + 1
	if m.ask != null:
		if inp.pressed.left or inp.pressed.right or inp.pressed.up or inp.pressed.down:
			m.ask_yes = not m.ask_yes; au.sfx("menu")
		if inp.pressed.back or inp.pressed.pause:
			m.ask = null; au.sfx("menu"); return
		if inp.pressed.confirm:
			var kind: String = m.ask; m.ask = null
			if not m.ask_yes:
				au.sfx("menu"); return
			au.sfx("select")
			_do(g, kind, slot)
		return
	if inp.pressed.back or inp.pressed.pause:
		au.sfx("menu"); close(g); return
	if inp.pressed.up:
		m.cur = (m.cur + SaveData.SLOTS - 1) % SaveData.SLOTS; au.sfx("menu")
	if inp.pressed.down:
		m.cur = (m.cur + 1) % SaveData.SLOTS; au.sfx("menu")
	slot = m.cur + 1
	var full := SaveData.exists(slot) or SaveData.suspended(slot) != null
	if inp.pressed.delete:
		if full: _ask(m, "delete"); au.sfx("menu")
		else: au.sfx("deny")
		return
	if inp.pressed.confirm:
		match m.mode:
			"load":
				if not full: au.sfx("deny")
				elif m.from == "pause": _ask(m, "load"); au.sfx("menu")
				else: au.sfx("select"); _do(g, "load", slot)
			"new":
				if full: _ask(m, "new"); au.sfx("menu")
				else: au.sfx("select"); _do(g, "new", slot)

static func _ask(m: Dictionary, kind: String) -> void:
	m.ask = kind; m.ask_yes = false

static func _do(g, kind: String, slot: int) -> void:
	var m: Dictionary = g.slots
	if kind in ["delete", "new"] and not SaveData.delete(slot):
		_say(m, "COULD NOT CLEAR SLOT.", C.red)
		return
	match kind:
		"delete":
			g.audio.sfx("hurt"); _say(m, "SLOT %d DELETED." % slot, C.red)
		"load":
			g.input.clear()
			if SaveData.suspended(slot) != null: g.resume_run(slot)
			else: g.load_game(slot)
		"new":
			g.input.clear(); g.start_opening(slot)

static func _ask_text(kind: String, slot: int) -> Array:
	match kind:
		"delete": return ["DELETE SLOT %d?" % slot, "CLEARS CHECKPOINT AND SUSPENDED RUN."]
		"load": return ["LOAD SLOT %d?" % slot, "UNSAVED PROGRESS WILL BE LOST."]
		"new": return ["START A NEW RUN IN SLOT %d?" % slot, "ITS CURRENT SAVE WILL BE ERASED."]
	return ["", ""]

static func draw(ctx: Ctx, g) -> void:
	var m: Dictionary = g.slots
	ctx.fill_rect(0, 0, VW, VH, Color(5 / 255.0, 2 / 255.0, 12 / 255.0, 0.72))
	var X := 44.0; var Y := 20.0; var W := VW - 88.0; var H := VH - 40.0
	var previous := ctx.text_bounds
	var panel := Rect2(X, Y, W, H).grow(-6)
	ctx.text_bounds = panel
	var accent = C.cyan
	UI.gothic_frame(ctx, X, Y, W, H, accent)
	ctx.text(TITLES[m.mode], X + 12, Y + 9, Color.WHITE)
	ctx.fill_rect(X + 12, Y + 18, UI.tw(TITLES[m.mode]), 1, accent)
	ctx.text("OSTRANDER-KIEL RECORDS // %d SLOTS" % SaveData.SLOTS, X + W - 10, Y + 9, "#5a4f7c", 1, "right")
	var rx := X + 10; var rw := W - 20
	for i in SaveData.SLOTS:
		var slot := i + 1
		var inf := SaveData.info(slot)
		var on: bool = i == m.cur
		var y := Y + 26 + i * 31
		ctx.fill_rect(rx, y, rw, 27, C.rgba(accent, 0.16) if on else Color(20 / 255.0, 10 / 255.0, 36 / 255.0, 0.8))
		if on:
			ctx.fill_rect(rx, y, 2, 27, accent)
			UI.srect(ctx, rx, y, rw, 27, C.rgba(accent, 0.5))
		ctx.text("SLOT %d" % slot, rx + 7, y + 4, accent if on else Color("#8a7fb0"))
		if SaveData.suspended(slot) != null:
			ctx.text("SUSPENDED", rx + 7, y + 15, C.cyan)
		elif m.from == "pause" and slot == g.current_slot:
			ctx.text("ACTIVE", rx + 7, y + 15, C.sodium)
		if inf.empty:
			ctx.text("- EMPTY -", rx + 52, y + 9, "#5a4f7c")
			continue
		ctx.text_bounds = Rect2(rx + 52, y + 4, rw - 96, 8)
		ctx.text(inf.room, rx + 52, y + 4, Color.WHITE if on else Color("#d8d0f0"))
		ctx.text_bounds = panel
		ctx.text("LV %d" % inf.lvl, rx + rw - 7, y + 4, C.sodium, 1, "right")
		var mp := UI.map_completion({"visited": inf.visited})
		ctx.text("TIME %s   MAP %d%%" % [inf.time, mp], rx + 52, y + 15, "#b0a6d0")
		ctx.text(inf.date, rx + rw - 7, y + 15, "#8a7fb0", 1, "right")
	var fy := Y + H - 13
	if m.msg_t > 0:
		ctx.text(m.msg, X + W / 2.0, fy, m.msg_col, 1, "center")
	else:
		var pad = g.input.pad_name != null
		var verb := "START" if m.mode == "new" else ("RESUME ONCE" if SaveData.suspended(m.cur + 1) != null else "LOAD")
		ctx.text(("A %s   Y DELETE   B BACK" if pad else "ENTER %s   DEL/X DELETE   ESC BACK") % verb, X + W / 2.0, fy, "#6a6290", 1, "center")
	if m.ask != null:
		var lines := _ask_text(m.ask, m.cur + 1)
		var danger: bool = m.ask in ["delete", "new"]
		var col = C.red if danger else C.sodium
		var bw := 200.0; var bh := 50.0; var bx := (VW - bw) / 2.0; var by := (VH - bh) / 2.0
		ctx.fill_rect(0, 0, VW, VH, Color(0, 0, 0, 0.45))
		UI.gothic_frame(ctx, bx, by, bw, bh, col)
		ctx.text_bounds = Rect2(bx, by, bw, bh).grow(-6)
		ctx.text(lines[0], VW / 2.0, by + 8, Color.WHITE, 1, "center")
		ctx.text(lines[1], VW / 2.0, by + 18, "#b0a6d0", 1, "center")
		for k in 2:
			var yes := k == 1
			var on: bool = yes == m.ask_yes
			var ox := VW / 2.0 - 40 + k * 44
			if on: ctx.fill_rect(ox - 2, by + 33, 38, 11, C.rgba(col, 0.3))
			if on: ctx.fill_rect(ox - 2, by + 43, 38, 1, col)
			ctx.text("YES" if yes else "NO", ox + 17, by + 35, Color.WHITE if on else Color("#8a7fb0"), 1, "center")
	ctx.text_bounds = previous
