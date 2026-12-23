class_name Vale
extends Enemies.Base

## Each phrase is recorded once. The violet echo repeats its exact path,
## including misses, and never redirects after Tobin moves.
const DELAY := 28
const KICK_TELL := 16
const WALK_STRIDE := 26.0
const RUN_STRIDE := 66.0
const ATTACK_RANGE := 48.0
const WALK_RANGE := ATTACK_RANGE + WALK_STRIDE
var travel := 0.0
var walking := false
var history: Array[Dictionary] = []
var echo := {}
var phrase := 0
var doubles := false
var origin := 0.0
var target := 0.0
var rise := 0.0

func _init(game,data: Dictionary) -> void:
	super(game,data,{"name":"Ilyra Vale","boss":true,"hp":880.0,"atk":27.0,"xp":490,
		"hw":9.0,"h":47.0,"gravity":false,"knock":false,"drops":[]})
	state = "waiting"
	facing = 1
	invuln = true

func enter(next: String) -> void:
	state = next
	st = 0
	travel = 0.0
	if next == "close": walking = true

func scan_points() -> Array:
	return [[Vector2(x,y-45),"DUCK THE KICK. PARRY TO BREAK THE ECHO."]]

func hurt_box() -> Dictionary:
	var height := 32 if state in ["bow","palm","recover","stagger"] else 47
	return C.box(x-hw,y-rise-height,2*hw,height)

func pose() -> int:
	match state:
		"close":
			if walking: return 8 + posmod(roundi(travel * 8.0 / WALK_STRIDE), 8)
			return 16 + floori(fposmod(travel, RUN_STRIDE) * 6.0 / RUN_STRIDE)
		"reset":
			# Keep watching Tobin as she steps back; reverse the foot plants too.
			return 8 + posmod(-roundi(travel * 8.0 / WALK_STRIDE), 8)
		"guard": return 2
		"palm": return 3
		"kick": return 4
		"bow": return 5
		"leap": return 6
		"recover","stagger","lifted": return 7
	return 0

func contact() -> Dictionary:
	match state:
		"palm": return C.box(x+(3 if facing>0 else -27),y-28,24,11)
		"kick": return C.box(x+(3 if facing>0 else -28),y-36,25,11)
		"leap":
			if st>=14: return C.box(x+(0 if facing>0 else -23),y-rise-20,23,20)
	return {}

func attack_boxes() -> Array:
	var hits := []
	var now := contact()
	if not now.is_empty(): hits.append(now)
	if not echo.is_empty() and not echo.hit.is_empty():
		echo.hit.source_x = echo.x
		hits.append(echo.hit)
	return hits

func parried(game) -> void:
	history.clear()
	echo.clear()
	rise = 0
	enter("stagger")
	game.fx.spark(x,y-29,12,C.cyan)

func break_stance(game, move: String) -> bool:
	if state != "guard" or move not in ["melee_sweep","heavy_hammer","heavy_slam"]: return false
	parried(game)
	return true

func launch(game) -> bool:
	if dead or invuln or state != "stagger" or t < lift_ready: return false
	# Keep her floor anchor fixed, just like the authored leap and echo.
	enter("lifted")
	airborne_combo = true
	air_kicked = false
	slammed = false
	vy = -4.25
	game.fx.spark(x,y-6,7,C.sodium,1.8,12)
	return true

func take_hit(game,dmg: float,src_x: float) -> bool:
	if state=="guard" and (src_x-x)*facing>0:
		game.fx.spark(x+facing*13,y-32,5,C.magenta)
		game.audio.sfx("tink")
		return false
	return super.take_hit(game,dmg*(1.45 if state in ["recover","stagger"] else 1.0),src_x)

func update(game) -> void:
	tick()
	st += 1
	var p = game.player
	if p.state=="dead": return
	var dx: float = p.x-x
	var previous_x := x
	match state:
		"waiting":
			if p.x>304: return
			invuln = false
			game.boss = self
			game.grace = 0
			game.audio.music(game._f7_track("f7_arbiter","f6_caretaker"))
			enter("close")
		"close":
			if not doubles and hp<=max_hp*.5:
				doubles = true
				game.fx.toast("SECOND MOVEMENT / ECHO",C.magenta)
			facing = 1 if dx>0 else -1
			if absf(dx)>ATTACK_RANGE and st<74:
				# Brake into footwork one stride out. Hysteresis prevents the
				# animation restarting if Tobin backs away at the threshold.
				var approach := absf(dx) <= WALK_RANGE + (5.0 if walking else 0.0)
				if walking != approach:
					travel = 0.0
					walking = approach
				var speed := WALK_STRIDE / (20.0 if doubles else 24.0) if walking else (4.6 if doubles else 3.8)
				var stop_at := ATTACK_RANGE if walking else WALK_RANGE
				x += facing*minf(absf(dx)-stop_at,speed)
			else:
				phrase += 1
				game.audio.sfx("charge")
				var read := read_pattern()
				if read=="inside" and x-facing*26>=46 and x-facing*26<=336: enter("reset")
				elif read=="reach" or phrase%3==0 or not p.ground: enter("bow")
				else: enter("guard")
		"guard":
			if st>=22:
				game.audio.sfx("dash")
				enter("kick" if phrase%3==2 else "palm")
		"palm","kick":
			if dx*facing>17: x += facing*minf(absf(dx)-17,5.0)
			if st>=10:
				if state=="palm" and dx*facing>0 and absf(dx)<66: enter("turn")
				else: enter("hold")
		"turn":
			# Finish the echoed palm before asking for a duck, not during it.
			var pause := DELAY if doubles else 0
			if st==pause+1: game.audio.sfx("charge")
			if st>=pause+KICK_TELL: enter("kick")
		"bow":
			if st==10:
				origin = x
				target = clampf(p.x+facing*16,46,336)
			if st>=26:
				game.audio.sfx("dash")
				enter("leap")
		"leap":
			var u := minf(st/27.0,1)
			x = lerpf(origin,target,u)
			rise = 65*4*u*(1-u)
			if st>=27: enter("hold")
		"lifted":
			vy = minf(4.5,vy+.2)
			rise = maxf(0,rise-vy)
			if rise==0:
				airborne_combo = false
				lift_ready = t+180
				vy = 0
				game.fx.smoke(x,y-1,4 if slammed else 2)
				if slammed: game.fx.shake(2,6)
				enter("recover" if slammed else "reset")
		"hold":
			if st>=(DELAY if doubles else 5): enter("recover")
		"recover","stagger":
			if st>=(70 if state=="stagger" else 40): enter("reset")
		"reset":
			if st<=10: x -= facing*2.6
			else: enter("close")
	x = clampf(x,46,336)
	if state in ["close","reset"]:
		travel += absf(x-previous_x)
	if doubles and state not in ["stagger","lifted"]:
		history.append({"x":x,"rise":rise,"face":facing,"pose":pose(),"hit":contact()})
		if history.size()>DELAY: echo = history.pop_front()

func on_die(game) -> void:
	game.flags.vale_down = true
	game.boss = null
	game.audio.music("f7_systems")
	game.fx.show_banner("LAST LESSON","VALE'S STEP",C.magenta,140)

func figure(ctx: Ctx,cam: Vector2,px: float,lift: float,side: int,frame: int,ghost: bool) -> void:
	ctx.save()
	ctx.translate(px-cam.x,y-cam.y-lift)
	ctx.scale(-side,1)
	var tex := Art.tex("vale_echo" if ghost else "vale")
	var src := Rect2((frame%8)*240,floori(frame/8.0)*180,240,180)
	if ghost: ctx.glow(0,-25,C.magenta,29,.34)
	ctx.image_region(tex,src,Rect2(-40,-59,80,60),.56 if ghost else 1.0)
	if not ghost and flash>0 and flash%4<2:
		ctx.image_region(Art.tex("vale_echo"),src,Rect2(-40,-59,80,60),.83)
	ctx.restore()

func draw(ctx: Ctx,cam: Vector2,_game) -> void:
	if not echo.is_empty(): figure(ctx,cam,echo.x,echo.rise,echo.face,echo.pose,true)
	figure(ctx,cam,x,rise,facing,pose(),false)
	if state in ["recover","stagger"]:
		ctx.glow(x-cam.x,y-cam.y-22,C.cyan,16,.6)
