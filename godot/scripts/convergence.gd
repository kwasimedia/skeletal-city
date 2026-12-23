class_name Convergence
extends Enemies.Base

enum { SOLDIER, TECHNICIAN, PATIENT }
const VOICES := ["SOLDIER","TECHNICIAN","PATIENT"]
const TINT := ["#ffbc62","#58efff","#ff69cc"]
var voice := SOLDIER
var fractured := false
var second := false
var charge := 0
var strike_x := 0.0
var aim := 0.0
var origin := 0.0
var evade := false

func dive_lock_tick() -> int:
	return 12 if fractured else 20

func _init(game, data: Dictionary) -> void:
	super(game,data,{"name":"The Convergence","boss":true,"hp":760.0,"atk":25.0,
		"xp":410,"hw":10.0,"h":49.0,"gravity":false,"knock":false,"drops":[]})
	state = "waiting"
	invuln = true

func enter(next: String) -> void:
	state = next
	st = 0

func scan_points() -> Array:
	return [[Vector2(x,y-40),["PARRY THE SECOND BLOW.","LEAVE THE CHARGED TILE.","JUMP THE DIVE."][voice]]]

func hurt_box() -> Dictionary:
	if state=="coil": return C.box(x-11,y-32,22,32)
	if state=="dive": return C.box(x-14,y-35,28,30)
	return box()

func attack_boxes() -> Array:
	var hits := []
	if state=="punch":
		hits.append(C.box(x+(4 if facing>0 else -31),y-45,27,13))
	if state=="dive" and st>=2 and st<17:
		hits.append(C.box(x+(4 if facing>0 else -36),y-26,32,13))
	if charge>0 and charge<=9:
		hits.append(C.box(strike_x-12,32,24,144))
	return hits

func parried(game) -> void:
	charge = 0
	enter("stagger")
	game.fx.spark(x,y-34,10,C.cyan)

func break_stance(game, move: String) -> bool:
	if game.player.x<112: return false
	if state=="guard" and move=="melee_shoulder":
		parried(game)
		return true
	if state=="conduct" and charge>9 and move in ["pulse","pulse_up"]:
		parried(game)
		return true
	return false

func take_hit(game,dmg: float,src_x: float) -> bool:
	if game.player.x<112: return false
	var weak := state in ["recover","stagger"]
	return super.take_hit(game,dmg*(1.5 if weak else 1.0),src_x)

func switch_to(next: int) -> void:
	voice = next
	second = false
	evade = false
	g.audio.sfx("tink")
	enter("shift")

func update(game) -> void:
	tick()
	st += 1
	var p = game.player
	if p.state=="dead": return
	var dx: float = p.x-x
	var gap := absf(dx)
	if charge>0:
		charge -= 1
		if charge==9:
			game.audio.sfx("emp")
			game.fx.spark(strike_x,174,12,C.cyan)
	# Never shorten a committed dive or change its aim mid-flight.
	if not fractured and hp<=max_hp*.4 and state in ["shift","run","guard","punch"]:
		fractured = true
		game.fx.toast("THREE VOICES / ONE PULSE",C.magenta)
	match state:
		"waiting":
			if p.x<138: return
			game.boss = self
			game.grace = 0
			invuln = false
			game.audio.music("f6_caretaker")
			switch_to(SOLDIER)
		"shift":
			facing = 1 if dx>0 else -1
			if st<(10 if fractured else 22): return
			match voice:
				SOLDIER: enter("run")
				TECHNICIAN:
					# Commit to the strike position now.
					strike_x = clampf(p.x,136,338)
					charge = 52
					game.audio.sfx("charge")
					enter("conduct")
				PATIENT: enter("coil")
		"run":
			facing = 1 if dx>0 else -1
			if gap<=42 or st>=48:
				enter("guard")
			else: x += facing*(5.8 if fractured else 4.5)
		"guard":
			if st>=(13 if second else 20):
				game.audio.sfx("dash")
				enter("punch")
		"punch":
			if dx*facing>18: x += facing*minf(5.0,gap-18)
			if st>=8:
				if fractured: switch_to(TECHNICIAN)
				elif not second and dx*facing>0 and gap<62:
					second = true
					game.audio.sfx("charge")
					enter("guard")
				else: enter("recover")
		"conduct":
			# In the final phase the Patient takes over before the arc lands.
			if fractured and charge>10: switch_to(PATIENT)
			elif charge==0: enter("recover")
		"coil":
			if st==1:
				evade = gap<76 or read_pattern()!=""
				facing = 1 if dx>0 else -1
			if evade and st<=8: x -= facing*4.0
			if st==dive_lock_tick():
				facing = 1 if dx>0 else -1
				origin = x
				aim = clampf(p.x+facing*34,132,334)
				game.audio.sfx("charge")
			if st>=(26 if fractured else 36):
				enter("dive")
				game.audio.sfx("dash")
		"dive":
			x = lerpf(origin,aim,minf(st/18.0,1))
			if st>=18: enter("recover")
		"recover","stagger":
			# Leave time to land after jumping the Patient, even during fracture.
			var recovery := 48 if voice==PATIENT else 36
			if st>=(68 if state=="stagger" else recovery):
				switch_to(SOLDIER if fractured else (voice+1)%3)
	x = clampf(x,132,334)

func on_die(game) -> void:
	game.flags.convergence_down = true
	game.boss = null
	game.audio.music("f6_crew")
	game.fx.show_banner("THREE SIGNALS RELEASED","TRIAD LINK",C.cyan,140)

func draw_arc(ctx: Ctx,cam: Vector2) -> void:
	var cx := strike_x-cam.x
	var floor_y := y-cam.y
	ctx.glow(cx,floor_y-2,C.cyan,25,.65)
	# A bright central discharge with short, asymmetric forks inside its hit lane.
	var core := Vector2(cx,32-cam.y)
	for i in range(1,25):
		var pt := Vector2(cx+sin(i*43.73+t*2.17)*4+cos(i*13.1-t)*2,core.y+6)
		ctx.line(core.x,core.y,pt.x,pt.y,C.rgba(C.cyan,.22),8)
		ctx.line(core.x,core.y,pt.x,pt.y,C.cyan,2.4)
		ctx.line(core.x,core.y,pt.x,pt.y,Color.WHITE,1)
		if i%4==0: ctx.glow(pt.x,pt.y,C.cyan,14,.55)
		core = pt
	for side in [-1,1]:
		var last := Vector2(cx,32-cam.y)
		for i in range(1,17):
			var pt := Vector2(cx+side*(6+5*sin(i*23.1+t*1.8+side)),last.y+9)
			ctx.line(last.x,last.y,pt.x,pt.y,C.rgba(C.cyan,.7),1)
			last = pt

func draw(ctx: Ctx,cam: Vector2,_game) -> void:
	if charge>0 and charge<=9: draw_arc(ctx,cam)
	var pose := 0
	var bob := 0.0
	match state:
		"run":
			pose = 1
			bob = absf(sin(st*.45))*3
		"guard": pose = 2
		"punch": pose = 3
		"conduct": pose = 4
		"coil": pose = 5
		"dive": pose = 6
		"stagger","recover": pose = 7
	var pos := Vector2(x,y-bob)-cam
	ctx.save()
	ctx.translate(pos.x,pos.y)
	ctx.scale(-facing,1)
	var tex := Art.tex("convergence")
	var src := Rect2(pose*240,0,240,180)
	if state=="dive" or state=="run":
		ctx.image_region(tex,src,Rect2(-30,-59,80,60),.22)
	if state=="shift" or fractured:
		for side in [-1,1]:
			var other: int = (voice+side+3)%3
			var off: float = side*(15+sin(t*.09)*3)
			ctx.glow(off,-48,TINT[other],16,.42)
			ctx.image_region(Art.tex("convergence_faces"),Rect2(other*48,0,48,48),Rect2(off-9,-59+side*4,18,18),.72)
	ctx.image_region(tex,src,Rect2(-40,-59,80,60),.55 if flash>0 and flash%4<2 else 1.0)
	ctx.restore()
	if state in ["recover","stagger"]:
		ctx.glow(pos.x,pos.y-26,C.cyan,18,.65)
