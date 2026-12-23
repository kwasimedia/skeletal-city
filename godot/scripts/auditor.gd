class_name Auditor
extends Enemies.Base

## No contact damage. Only her extended glove can land a hit.
var round_two := false
var exchange := 0
var combo := 0
var counter := false
var stride := 0.0
var punch := "cross"
var retreat_ticks := 0
var rush_cd := 0
var slip_cd := 0
var high_memory := 0
var load_ticks := 0

func _init(game, data: Dictionary) -> void:
	super(game,data,{"name":"The Auditor","boss":true,"hp":620.0,"atk":24.0,
		"xp":315,"hw":8.0,"h":43.0,"gravity":false,"knock":false,"drops":[]})
	state = "waiting"
	facing = 1
	invuln = true

func enter(next: String) -> void:
	state = next
	st = 0

func step(distance: float) -> void:
	var old := x
	x = clampf(x+distance*facing,48,335)
	stride += absf(x-old)

func scan_points() -> Array:
	return [[Vector2(x,y-35),"VARY YOUR SWINGS. PARRY OR GET BEHIND."]]

func hurt_box() -> Dictionary:
	if state=="slip": return C.box(x-hw,y-21,hw*2,21)
	return box()

func attack_boxes() -> Array:
	if state!="cross": return []
	if punch=="body": return [C.box(x+(5 if facing>0 else -26),y-24,21,10)]
	if punch=="upper":
		var lift := mini(2,st/3)
		var reach := 25-4*lift
		return [C.box(x+(3 if facing>0 else -reach),y-41-6*lift,reach-3,14)]
	return [C.box(x+(6 if facing>0 else -28),y-37,22,10)]

func wind_up(p, fast: bool) -> void:
	counter = fast
	if not p.ground and p.y<y-8:
		punch = "upper"
	elif p.crouch or combo==1 or (not fast and combo==0 and exchange%3==0):
		punch = "body"
	else:
		punch = "cross"
	load_ticks = (15 if round_two else 19) if combo==0 else (18 if combo==2 else 16)
	if fast: load_ticks = 14
	enter("load")

func parried(game) -> void:
	if state!="cross": return
	enter("stunned")
	game.fx.spark(x+facing*22,y-32,9,C.sodium)

func break_stance(_game, move: String) -> bool:
	if state!="cover" or move not in ["melee_sweep","heavy_slam"]: return false
	combo = 0
	enter("stunned")
	return true

func take_hit(game,dmg: float,src_x: float) -> bool:
	if invuln or dead: return false
	var behind := (src_x-x)*facing<0
	if state=="cover" and not behind:
		game.audio.sfx("tink")
		game.fx.spark(x+facing*8,y-31,6,C.sodium)
		combo = 0
		wind_up(game.player,true)
		return false
	var vulnerable := state in ["stunned","winded"] or behind
	var landed := super.take_hit(game,dmg*(1.45 if vulnerable else 1.0),src_x)
	if landed and not dead:
		if state=="cover": enter("stunned")
		elif state=="approach": enter("cover")
	return landed

func update(game) -> void:
	tick()
	st += 1
	var p = game.player
	if p.state=="dead": return
	var dx: float = p.x-x
	var gap := absf(dx)
	rush_cd = maxi(0,rush_cd-1)
	slip_cd = maxi(0,slip_cd-1)
	high_memory = maxi(0,high_memory-1)
	retreat_ticks = mini(30,retreat_ticks+1) if p.vx*signf(dx)>.8 else maxi(0,retreat_ticks-2)
	# Read the second committed high swing, never the input button. Low and
	# charged swings can still catch her, and she cannot slip in recovery.
	var a = p.attack
	if a!=null and a.kind=="whip" and a.t==4 and not a.crouch and not a.air and p.facing*dx<0 and gap<94:
		if high_memory>0 and slip_cd==0 and state in ["approach","cover","rush"] and facing*dx>0:
			slip_cd = 110
			enter("slip")
			game.audio.sfx("dash")
		high_memory = 100
	match state:
		"waiting":
			if p.x>308: return
			game.boss = self
			game.grace = 0
			invuln = false
			game.audio.sfx("clunk")
			enter("approach")
		"approach":
			if not round_two and hp<=max_hp*.5:
				round_two = true
				game.fx.toast("FINAL NOTICE",C.sodium)
			facing = 1 if dx>0 else -1
			if rush_cd==0 and (gap>53 or (gap>28 and retreat_ticks>=8)):
				enter("rush")
				game.audio.sfx("dash")
			elif gap>33:
				step(3.35 if round_two else 2.65)
			else:
				exchange += 1
				if read_pattern()!="" or (round_two and exchange%2==0): enter("feint")
				else: wind_up(p,false)
		"rush":
			# No contact damage or turning through a dodge.
			if dx*facing<0:
				enter("winded")
			elif gap<=24 or st>16:
				rush_cd = 24
				enter("approach")
			else:
				step(minf(gap-22,8.0 if round_two else 6.5))
		"slip":
			if dx*facing>21: step(minf(gap-21,4.5))
			if st>=10:
				if dx*facing>0: wind_up(p,true)
				else: enter("winded")
		"cover":
			# Guard is directional. Waiting it out makes her lower her hands.
			if st>=32: enter("winded")
		"feint":
			if st<=6: step(-1.4)
			if st>=13:
				facing = 1 if dx>0 else -1
				wind_up(p,true)
		"load":
			# No retargeting after the shoulder drops.
			if st==1: game.audio.sfx("charge")
			if st<=load_ticks-8 and dx*facing>22:
				step(minf(gap-22,3.6))
			if st>=load_ticks:
				enter("cross")
				game.audio.sfx("dash")
		"cross":
			if dx*facing>14:
				step(minf(gap-14,5.5 if counter else 4.5))
			if st>=9:
				if round_two and combo<2 and dx*facing>0 and gap<45:
					combo += 1
					wind_up(p,false)
				else: enter("winded")
		"stunned","winded":
			# Let a player who jumped the body shot land and whip the finisher.
			var rest := 42 if combo==2 else 34
			if st>=(70 if state=="stunned" else rest):
				combo = 0
				counter = false
				enter("reset")
		"reset":
			if st<7: step(-1.8)
			if st>=9: enter("approach")

func on_die(game) -> void:
	game.flags.auditor_down = true
	game.boss = null
	game.fx.show_banner("ACCOUNTS CLOSED","AUDITOR'S PIN RELEASED",C.sodium,140)

func draw(ctx: Ctx,cam: Vector2,_game) -> void:
	var pose := 0
	var rise := 0.0
	var height := 1.0
	match state:
		"approach","reset":
			pose = [1,4,3,4][int(stride/8)%4]
			rise = absf(sin(stride*PI/16))*1.5
		"cover": pose = 4
		"rush":
			pose = 5
			height = .9
		"slip":
			pose = 5
			height = .52
		"feint": pose = 5 if st<8 else 4
		"load":
			pose = 5
			height = .75 if punch=="upper" else (.87 if punch=="body" else 1.0)
		"cross":
			pose = 6
			if punch=="body":
				pose = 8
				height = .83
			elif punch=="upper":
				pose = 9+mini(2,st/3)
				rise = minf(st,6)
		"winded": pose = 5 if st<13 else 1
		"stunned": pose = 7
	var screen := Vector2(x,y)-cam
	ctx.save()
	ctx.translate(screen.x,screen.y-rise)
	ctx.scale(-facing,height)
	var tex := Art.tex("auditor_hit" if flash>0 and flash%4<2 else "auditor")
	var src := Rect2(168*pose,0,168,210)
	if state=="rush":
		ctx.image_region(tex,src,Rect2(-18,-69,56,70),.16)
		ctx.image_region(tex,src,Rect2(-24,-69,56,70),.33)
	ctx.image_region(tex,src,Rect2(-30,-69,56,70))
	ctx.restore()
	if state in ["winded","stunned"]:
		ctx.glow(screen.x,screen.y-26,C.cyan,16,.55)
