extends Enemies.Soldier
## Kiel Trooper, live 3D (promoted from the playtest, Dec 22). Same attack frames, physics and
## damage as Enemies.Soldier; drawn from a skinned 3D rig in its own SubViewport (scripts/kiel_rig.gd).
## The Blender sheets (trooper_1/3) are kept as the fallback when `live` is off.
const Stage := preload("res://scripts/kiel_rig.gd")
const NORMAL := preload("res://assets/sprites/kiel_live/trooper_1.png")
const DETAIL := preload("res://assets/sprites/kiel_live/trooper_3.png")
const SIZE := Vector2(126,140)
const ANCHOR := Vector2(63,124)
const FADE := 42
var defeat_tick := -1
var stage: Stage
var live := true

func attach(game: Node) -> void:
	if stage != null and is_instance_valid(stage): return
	stage = Stage.new()
	game.add_child(stage)
	stage.setup(self)

func ensure_stage() -> void:
	if stage == null or not is_instance_valid(stage): attach(g)
	stage.touch()

func die(game) -> void:
	defeat_tick = game.time
	super(game)
	# Dead enemies leave game.enemies at once; keep drawing the collapse until it fades out.
	if live and "fading" in game: game.fading.append(self)

func update(game) -> void:
	super(game)
	if live:
		ensure_stage()
		stage.animate()

func pose_number() -> int:
	# One-based Blender frame numbers, shared by both views.
	if dead: return 38 + clampi((g.time-defeat_tick)/4,0,6)
	if dazed > 0: return 31 if dazed > 30 else 32
	if flash > 0: return clampi(33 - flash/4,31,33)
	if state == "aim":
		if st == 36 or st == 50: return 23
		if st in [37,38,51,52]: return 24
		return 17 + mini(5,st/4)
	if state == "reload": return 25 + mini(5,st/9)
	if state == "patrol" and absf(vx) < .05: return 34 + (t/13)%4
	return 1 + int(fposmod(phase,TAU)*16/TAU)%16

func paint(ctx: Ctx, feet: Vector2, detail := false) -> void:
	var zoom := 3 if detail else 1
	var dst := Rect2(((feet*C.PX).round()-ANCHOR*zoom)/C.PX,SIZE*zoom/C.PX)
	var opacity := 1.0-smoothstep(27.0,float(FADE),float(g.time-defeat_tick)) if dead else 1.0
	var tex: Texture2D
	var src: Rect2
	if live:
		ensure_stage()
		if dead: stage.animate()
		tex = stage.get_texture()
		src = Rect2(Vector2.ZERO,Vector2(stage.size))
	else:
		var index := 2*(pose_number()-1) + (1 if facing < 0 else 0)
		var size := SIZE*zoom
		src = Rect2(Vector2(index%8,index/8)*size,size)
		tex = DETAIL if detail else NORMAL
	ctx.image_region(tex,src,dst,opacity)
	if not dead and Enemies.flash_v(self)=="flash":
		ctx.ci.draw_texture_rect_region(tex,dst,src,Color(3,3,3,.7))

func draw(ctx: Ctx, cam: Vector2, _game) -> void:
	paint(ctx,Vector2(x,y)-cam)
