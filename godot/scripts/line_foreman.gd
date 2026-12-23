class_name LineForeman
extends Enemies.Base

## Keep the reward pedestal and the exit on stationary aprons.
class Belt extends Ents.Base:
	var travel := 0.0
	var speed := 0.0

	func update(game) -> void:
		t += 1
		var requested := 0.0
		if not game.flags.get("foreman_down",false):
			if game.room.id == "f2_diverter":
				requested = .72 if t % 240 < 120 else -.72
			elif game.boss != null:
				requested = game.boss.feed
		if requested * speed < 0 and absf(speed) <= .08: game.audio.sfx("clunk")
		speed = move_toward(speed,requested,.08)
		travel = fposmod(travel+speed,48.0)
		var p = game.player
		if p.ground and p.y == 176 and p.x >= 80 and p.x <= 336 and p.state != "dead":
			p.x += speed

	func draw(ctx: Ctx, cam: Vector2, _game) -> void:
		var tex := Art.tex("line_belt")
		for i in 7:
			var start := travel + i*48 - 48
			var a := maxf(0,start)
			var w := minf(256,start+48)-a
			if w > 0:
				ctx.image_region(tex,Rect2((a-start)*3,0,w*3,24),Rect2(80+a-cam.x,176-cam.y,w,8))

var feed := 0.0
var cycle := 0
var fast := false
var press_x := 192.0
var bottom := 68.0
var destination := 0.0

func _init(game, data: Dictionary) -> void:
	super(game,data,{"name":"Line Foreman","hp":920.0,"atk":32.0,"xp":460,
		"hw":20.0,"h":65.0,"boss":true,"gravity":false,"knock":false,
		"machine":true,"drops":[]})
	state = "idle"
	invuln = true

func enter(next: String) -> void:
	state = next
	st = 0

func break_stance(game, move: String) -> bool:
	if state!="windup" or move not in ["heavy_hammer","heavy_slam"]: return false
	bottom = 68
	feed = 0
	game.fx.spark(x,y-22,18,C.cyan,2.4,20)
	enter("vent")
	return true

func take_hit(game, dmg: float, src_x: float) -> bool:
	return super.take_hit(game,dmg * (1.6 if state=="vent" else .55),src_x)

func attack_boxes() -> Array:
	if state=="slam": return [C.box(press_x-26,bottom-18,52,18)]
	# Only the lowered manipulators strike. A normal jump clears the drive.
	if state=="ram": return [C.box(x-36,y-32,72,32)]
	return []

func parried(game) -> void:
	# Catching the manipulator stalls the drive before its end-of-rail discharge.
	if state!="ram": return
	feed = 0
	game.fx.spark(x,y-22,18,C.cyan,2.4,20)
	enter("vent")

func update(game) -> void:
	tick()
	st += 1
	var p = game.player
	if p.state=="dead": return
	match state:
		"idle":
			if p.x > 306: return
			game.boss = self
			game.music_t = 0
			game.audio.music("f2_warden")
			game.grace = 0
			invuln = false
			game.audio.sfx("drone_lock")
			enter("track")
		"track":
			if st==1: feed = .85 if cycle%2==0 else -.85
			var lock_at := 42 if fast else 65
			if st==lock_at-10 and read_pattern()!="": feed *= -1
			press_x = move_toward(press_x,clampf(p.x,60,324),4.0)
			if st >= lock_at:
				game.audio.sfx("charge")
				enter("lock")
		"lock":
			if st >= (32 if fast else 46): enter("slam")
		"slam":
			bottom = minf(bottom+10,176)
			if bottom==176:
				if st==11:
					game.fx.shake(3,9)
					game.fx.spark(press_x,174,16,C.sodium,2.4,20)
					game.audio.sfx("clang")
					feed *= -1
				if st>=24:
					destination = 292 if x<192 else 92
					enter("windup")
		"windup":
			bottom = maxf(68,bottom-6)
			if st==1: game.audio.sfx("drone_saw")
			if st >= (36 if fast else 52): enter("ram")
		"ram":
			x = move_toward(x,destination,4.7 if fast else 3.6)
			if t%4==0: game.fx.spark(x,174,3,C.sodium,1.5,10)
			if x==destination:
				feed = 0
				if fast:
					for dir in [-1,1]:
						Proj.fire(game, {"type":"shock","owner":"enemy","x":x+dir*15,
							"y":170,"vx":dir*2.6,"w":9,"h":12,"dmg":25,"col":"#ffb050","life":120})
				game.audio.sfx("clunk")
				enter("vent")
		"vent":
			if st%9==0: game.fx.smoke(x,y-27,2)
			if st>=105:
				if not fast and hp<=max_hp*.5:
					fast = true
					game.fx.toast("SHIFT OVERRIDE",C.sodium)
					game.audio.sfx("charge")
				cycle += 1
				enter("track")

func on_die(game) -> void:
	game.flags.foreman_down = true
	game.boss = null
	game.audio.music(game.room_music(game.room.def))
	for q in game.projs:
		if q.owner=="enemy": q.dead = true
	game.fx.toast("LINE STOPPED. CLUTCH RELEASED.",C.cyan)

func draw(ctx: Ctx, cam: Vector2, _game) -> void:
	var sx := x-cam.x
	var sy := y-cam.y
	var px := press_x-cam.x
	var py := bottom-cam.y
	var suffix := "_hit" if flash>0 and flash%4<2 else ""
	var lamp := C.red if fast else C.sodium
	for dx in [-16,16]:
		for j in range(32,int(bottom)-14,9):
			ctx.image_region(Art.tex("line_chain"),Rect2(0,0,15,30),Rect2(px+dx-2.5,j-cam.y,5,10))
	ctx.image_region(Art.tex("line_press"),Rect2(0,0,162,54),Rect2(px-27,py-18,54,18))
	var lift := .08*sin(t*.075)
	if state=="windup": lift -= minf(.6,st*.02)
	if state=="ram": lift = .32
	if state=="vent": lift = -.8
	for side in [-1,1]:
		ctx.save()
		ctx.translate(sx+side*17,sy-22)
		ctx.rotate(side*lift)
		var key := "left" if side<0 else "arm"
		ctx.image_region(Art.tex("line_"+key+suffix),Rect2(0,0,132,108),Rect2(-34 if side<0 else -10,-29,44,36))
		ctx.restore()
	var sag := 9.0 if state=="vent" else sin(t*.09)*1.3
	ctx.image_region(Art.tex("line_worker"+suffix),Rect2(0,0,93,102),Rect2(sx-15.5,sy-69+sag,31,34))
	ctx.image_region(Art.tex("line_drive"+suffix),Rect2(0,0,114,129),Rect2(sx-19,sy-43,38,43))
	ctx.glow(sx,sy-22,C.cyan if state=="vent" else lamp,24,.88 if state=="vent" else .29)
