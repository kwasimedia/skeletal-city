class_name Redactor
extends Enemies.Base

var spread := .35
var exposure := 0.0
var guard_fold := 0.0
var phase_two := false
var counter := false
var follow := false
var target := 0.0

func stamp_step() -> float:
	return 3.4 if counter else 1.9

func _init(game, data: Dictionary) -> void:
	super(game,data,{"name":"The Redactor","boss":true,"hp":420.0,"atk":19.0,"xp":155,
		"gravity":false,"knock":false,"machine":true,"hw":13.0,"h":68.0,"drops":[["hp",1.0]]})
	invuln = true
	state = "watch"

func enter(next_state: String) -> void:
	state = next_state
	st = 0

func scan_points() -> Array:
	return [[Vector2(x,y-33),"PARRY THE STAMP TO EXPOSE THE CORE"]]

func attack_boxes() -> Array:
	if state!="strike": return []
	return [C.box(x if facing>0 else x-42,y-38,42,24)]

func parried(game) -> void:
	if state!="strike": return
	enter("stagger")
	game.fx.spark(x,y-32,10,C.cyan,2,16)

func break_stance(game, move: String) -> bool:
	if state!="brace" or move not in ["heavy_hammer","heavy_slam"]: return false
	counter = false
	enter("stagger")
	game.fx.spark(x,y-28,10,C.cyan)
	return true

func take_hit(game,dmg: float,src_x: float) -> bool:
	if invuln or dead: return false
	var front := (src_x-x)*facing>=0
	if state=="brace" and front:
		counter = true
		game.audio.sfx("clang")
		game.fx.spark(x+facing*15,y-28,7,C.sodium)
		enter("tell")
		return false
	var exposed := state=="stagger" or (state=="brace" and not front)
	var multiplier := 1.6 if exposed else (1.25 if state=="recover" else 1.0)
	var hit := super.take_hit(game,dmg*multiplier,src_x)
	if hit and not dead:
		if state=="close": enter("brace")
		elif state=="brace": enter("stagger")
	return hit

func update(game) -> void:
	tick()
	st += 1
	var fan := 1.0 if phase_two else .58
	if state=="tell" or state=="erase": fan = 1.18
	elif state in ["strike","brace","recover"]: fan = .14
	spread = move_toward(spread,fan,.075)
	var opening := 1.0 if state=="stagger" else (.6 if state=="recover" else 0.0)
	exposure = move_toward(exposure,opening,.12)
	guard_fold = move_toward(guard_fold,1.0 if state=="brace" else 0.0,.2)
	var p = game.player
	if p.state=="dead": return
	var dx: float = p.x-x
	match state:
		"watch":
			if p.x<66: return
			game.boss = self
			game.grace = 0
			invuln = false
			game.audio.sfx("drone_lock")
			enter("close")
		"close":
			if hp<=max_hp*.5 and not phase_two:
				phase_two = true
				game.fx.toast("RECORD PURGE",C.red)
			facing = 1 if dx>0 else -1
			if read_pattern()=="reach":
				target = clampf(p.x-facing*28,50,326)
				enter("erase")
				game.audio.sfx("charge")
			elif absf(dx)<44:
				enter("tell")
				game.audio.sfx("charge")
			elif phase_two and st>=34:
				# Commit to the last recorded position. Moving after the cue evades it.
				target = clampf(p.x-facing*28,50,326)
				enter("erase")
				game.audio.sfx("charge")
			else:
				x = clampf(x+facing*1.45,42,334)
		"brace":
			if st>=42: enter("recover")
		"erase":
			if st>=36:
				x = target
				enter("tell")
		"tell":
			if st>=(20 if counter or follow else 30):
				game.audio.sfx("dash")
				enter("strike")
		"strike":
			x = clampf(x+facing*stamp_step(),42,334)
			if st>=10:
				if phase_two and not follow and dx*facing>0 and absf(dx)<70:
					follow = true
					game.audio.sfx("charge")
					enter("tell")
				else: enter("recover")
		"stagger","recover":
			if st>=(82 if state=="stagger" else 40):
				counter = false
				follow = false
				enter("close")

func on_die(game) -> void:
	game.flags.redactor_down = true
	game.boss = null
	game.audio.sfx("door")
	game.fx.show_banner("INDEX RESTORED","LIFT ONLINE. PRIVATE STOCK RELEASED.",C.cyan,140)

func part(ctx: Ctx,key: String,rect: Rect2) -> void:
	var tex := Art.tex("redactor_"+key+("_hit" if flash>0 and flash%4<2 else ""))
	ctx.image_region(tex,Rect2(Vector2.ZERO,tex.get_size()),rect)

## Local origin is the floor under the scanner. Art faces left.
func rig(ctx: Ctx, pos: Vector2, opacity: float) -> void:
	ctx.save()
	ctx.translate(pos.x,pos.y)
	ctx.scale(-facing,1)
	ctx.alpha *= opacity
	var bob := sin(t*.067)*2.1+exposure*5
	var pulse := .5+.5*sin(t*.15)
	var light := C.red if phase_two else C.sodium
	# The files pivot around their brass bearings, not their sprite centers.
	for i in range(3,0,-1):
		ctx.save()
		ctx.translate(7+i*1.5,-32+bob)
		ctx.rotate(spread*i*.49+.035*sin(t*.08+i))
		part(ctx,"file",Rect2(-5,-36,14,43))
		ctx.restore()
	ctx.save()
	ctx.translate(0,bob)
	ctx.rotate(-.16*exposure+.04*sin(t*.05))
	part(ctx,"mask",Rect2(-13,-72,26,64))
	ctx.glow(-8,-54,C.red,14,.44+.22*pulse)
	ctx.restore()
	# Stamp telescopes horizontally; keep its contact face at the damage box edge.
	var reach := 17.0
	if state=="tell": reach = 13
	elif state=="strike": reach = 42
	elif state=="recover": reach = maxf(17,42-st*2.0)
	reach = lerpf(reach,6.0,exposure)
	if exposure<1:
		part(ctx,"stamp",Rect2(-reach,-37,reach+6,22))
	if guard_fold>0:
		ctx.save()
		ctx.translate(-17*guard_fold,-18)
		ctx.rotate(-1.3*(1-guard_fold))
		part(ctx,"file",Rect2(-6,-36,14,43))
		ctx.restore()
	if exposure>0:
		ctx.save()
		ctx.translate(-4,-29)
		ctx.rotate(t*.04)
		ctx.scale(exposure,exposure)
		part(ctx,"iris",Rect2(-10,-10,20,20))
		ctx.restore()
		ctx.glow(-4,-29,C.cyan,24,exposure*(.55+.3*pulse))
	elif state=="brace":
		ctx.glow(-reach,-26,light,22,.9)
	ctx.restore()

func draw(ctx: Ctx,cam: Vector2,_game) -> void:
	var pos := Vector2(x,y)-cam
	if state=="erase":
		var progress := st/36.0
		rig(ctx,pos,1.0-.78*progress)
	else:
		rig(ctx,pos,1)
