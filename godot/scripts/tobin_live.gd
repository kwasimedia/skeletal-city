extends SubViewport
## Isolated, foot-anchored player renderer. No player or inventory writes.
const PAINT := preload("res://assets/sprites/tobin_live/paint.png")
const INK := preload("res://assets/sprites/tobin_live/tobin.gdshader")
const GARMENTS := {
	"rig":["30294c","f0ba60"], "duster":["623581","f7ad47"],
	"choir":["8c224f","ffc364"], "hazard":["e1d9d0","ff8b31"],
	"market":["312953","ff407f"], "archive":["875439","fac882"],
	"ward9":["325875","e8a058"]
}
const FRAME := Vector2(72,64)
const FOOT := Vector2(36,52)
var skeleton := Skeleton3D.new()
var ink := ShaderMaterial.new()
var slots := {}
var enabled := true
var last_tick := -1
var look := ""
var grip := Vector2.ZERO
var hip := Vector2.ZERO
var coat_trail := 0.0
var movement := 0.0
var run := 0.0
var lean := 0.0
var last_action := ""
var arm_angles := [Vector2.ZERO,Vector2.ZERO]
var chest_turn := 0.0
var waist_turn := 0.0
var shoulder_roll := 0.0
var hip_turn := 0.0
const SOCKET := Vector3(-.32,9.55,3.56)
const REST_SOCKET := Vector3(-.42,8.54,3.68)
var shoulder_mount := SOCKET
var last_feet := [Vector2.ZERO,Vector2.ZERO]
var air_dash_point := 0.0

func setup() -> void:
	size = Vector2i(FRAME*9)
	transparent_bg = true
	own_world_3d = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(skeleton)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = FRAME.y
	cam.position = Vector3(0,FOOT.y-FRAME.y/2,100)
	add_child(cam)
	cam.current = true
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprites/tobin_live/rig.json"))
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var tags := PackedVector2Array()
	var colors := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for key in data.bones:
		if not slots.has(key): slots[key] = skeleton.add_bone(key)
	# The belt and rib cage share a hip pivot but follow different rotations.
	slots.Waist = skeleton.add_bone("Waist")
	for i: int in data.bones.size():
		var key: String = data.bones[i]
		var j := i*3
		vertices.append(Vector3(data.vertices[j],data.vertices[j+1],data.vertices[j+2]))
		uv.append(Vector2(data.uv[i*2],data.uv[i*2+1]))
		tags.append(Vector2(data.regions[i],0))
		colors.append(Color(data.colors[j],data.colors[j+1],data.colors[j+2]))
		var blend: float = data.joint_weights[i]
		var distal := "Fore" if key.begins_with("Upper") else "Shin"
		var second: int = slots[distal+key.right(1)] if blend>0 else 0
		if key=="Spine":
			blend = 1.0-smoothstep(1.65,8.2,vertices[i].y)
			second = slots.Waist
		bones.append_array(PackedInt32Array([slots[key],second,0,0]))
		weights.append_array(PackedFloat32Array([1-blend,blend,0,0]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = tags
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(data.triangles)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var model := MeshInstance3D.new()
	model.mesh = mesh
	ink.shader = INK
	ink.set_shader_parameter("paint",PAINT)
	model.material_override = ink
	model.custom_aabb = AABB(Vector3(-40,-16,-40),Vector3(80,80,80))
	skeleton.add_child(model)
	model.skeleton = model.get_path_to(skeleton)
	var skin := skeleton.create_skin_from_rest_transforms()
	for label in ["R","L"]:
		skin.set_bind_pose(slots["Fore"+label],Transform3D(Basis.IDENTITY,Vector3.UP*6.25))
		skin.set_bind_pose(slots["Shin"+label],Transform3D(Basis.IDENTITY,Vector3.UP*9))
	model.skin = skin
	advance()

func _physics_process(_delta: float) -> void:
	advance()

## Set by the title screen: a stand-in Player (idle, facing right) to pose instead of the game's player.
var subject: Player = null

func advance() -> void:
	if subject != null and get_parent().state != "title": subject = null
	var p: Player = subject if subject != null else get_parent().player
	if p==null: return
	if p == subject:
		# Title stand-in: the game clock is stopped on the menu, so breathe on real time.
		p.t = get_parent().real_time
		p.ground = true
	var armor = p.preview_sheet if p==subject or p.preview_sheet!="" else p.stats().equip.armor
	p.look = TobinSprite.look_for(armor)
	pose(p,p.sprite_frame())

func dress(style: String) -> void:
	look = style
	var palette: Array = GARMENTS.get(style,GARMENTS.rig)
	ink.set_shader_parameter("fabric",Color(palette[0]))
	ink.set_shader_parameter("trim",Color(palette[1]))
	ink.set_shader_parameter("jacket",style!="rig")
	ink.set_shader_parameter("hood",style=="market")
	ink.set_shader_parameter("long_coat",style in ["duster","choir","archive"])

func joint(key: String, at: Vector2, depth: float, angle := 0.0, length := 1.0) -> void:
	var b := Basis(Vector3.BACK,angle)*Basis.from_scale(Vector3(1,length,1))
	skeleton.set_bone_pose(slots[key],Transform3D(b,Vector3(at.x,-at.y,depth)))

func link(key: String, start: Vector2, end: Vector2, z: float, rest: float) -> void:
	var d := end-start
	joint(key,start,z,atan2(d.x,d.y),maxf(.01,d.length()/rest))

func bend(start: Vector2, end: Vector2, length: float, forward: float) -> Vector2:
	var delta := end-start
	# Ease into extension instead of locking the knee at full stride.
	var slack := length*length-delta.length_squared()*.25
	var reach := sqrt(.5*(slack+sqrt(slack*slack+16)))
	return (start+end)*.5+Vector2(delta.y,-delta.x).normalized()*reach*forward

func attack_hand(p: Player, sf: Array) -> Vector2:
	# Interpolate the original authored wrist path between contact frames.
	var a := TobinSprite.info(p.look[0],sf[0])
	var i: int = sf[1]
	var h := TobinSprite.hand(p.look[0],sf[0],i)
	if a.has("times") and i+1<a.times.size() and not p.attack.get("overhead",false):
		var t := inverse_lerp(float(a.times[i]),float(a.times[i+1]),float(p.attack.t))
		h = h.lerp(TobinSprite.hand(p.look[0],sf[0],i+1),smoothstep(0,1,t))
	return h

var head_pitch := 0.0
var nod_speed := 0.0
var wrist_angles := [Vector2.ZERO,Vector2.ZERO]
var curl := 1.16

func arm_pose(i: int, socket: Vector3, angles: Vector2, wrist_target: Vector2, snap: bool, cocked: bool) -> void:
	# Shoulder angle from down, then elbow flexion relative to the upper arm.
	# Blend angles, not wrist positions: the hand travels in an arc through recovery.
	var old: Vector2 = arm_angles[i]
	var a := angles if snap else Vector2(lerp_angle(old.x,angles.x,.54),lerpf(old.y,angles.y,.48))
	if not cocked: a.y = clampf(a.y,.055,2.25)
	arm_angles[i] = a
	var label := "R" if i==0 else "L"
	# Lift the throwing elbow out from the ribs in depth, keeping the upper
	# arm full length while the fist folds back above and behind the elbow.
	var upper := Basis(Vector3.BACK,a.x)
	if cocked: upper *= Basis(Vector3.RIGHT,-1.04)
	var fore := Basis(Vector3.BACK,a.x+a.y)
	var elbow := socket+upper*(Vector3.DOWN*6.25)
	var wrist := elbow+fore*(Vector3.DOWN*5.65)
	skeleton.set_bone_pose(slots["Upper"+label],Transform3D(upper,socket))
	skeleton.set_bone_pose(slots["Fore"+label],Transform3D(fore,elbow))
	var side := 1.0 if i==0 else -1.0
	var offset: Vector2 = wrist_angles[i].lerp(wrist_target,.42)
	wrist_angles[i] = offset
	var basis := Basis(Vector3.BACK,a.x+a.y+offset.x)*Basis(Vector3.UP,side*offset.y)
	var glove := Transform3D(basis,wrist)
	skeleton.set_bone_pose(slots["Glove"+label],glove)
	var hinge := glove*(Vector3.DOWN*1.2)
	skeleton.set_bone_pose(slots["Curl"+label],Transform3D(basis*Basis(Vector3.RIGHT,side*curl),hinge))
	if i==0:
		var palm := glove*(Vector3.DOWN*1.17)
		grip = Vector2(palm.x,-palm.y)

func reach_arm(delta: Vector2) -> Vector2:
	# Fixed-length two-link chain; the elbow always bends toward the palm.
	var reach := clampf(delta.length(),5.75,13.07)
	var flex := acos(clampf((reach*reach-6.25*6.25-6.82*6.82)/(2*6.25*6.82),-1,1))
	return Vector2(atan2(delta.x,delta.y)-atan2(6.82*sin(flex),6.25+6.82*cos(flex)),flex)

const SPRINT := [
	# Ankle x, height above floor and boot pitch, every 5% of a stride.
	# Contact is solved separately. Carry the trailing leg back through flight
	# before folding the heel, then drive the knee past the supporting thigh.
	Vector3(7.5,2.52,.20), Vector3(5.2,2.3,.04), Vector3(2.8,2.27,0),
	Vector3(.47,2.27,0), Vector3(-1.88,2.8,-.13), Vector3(-4.72,4.05,-.49),
	Vector3(-6.98,4.8,-.97), Vector3(-9.6,5.6,-1.12),
	Vector3(-12.5,7.1,-1.16), Vector3(-14.3,8.7,-1.19),
	Vector3(-14.9,10.2,-1.21), Vector3(-14.3,11.5,-1.25),
	Vector3(-12.9,12.4,-1.27), Vector3(-11,12.7,-1.24),
	Vector3(-8,12.5,-1.14), Vector3(-4,12,-.96),
	Vector3(.6,11.1,-.71), Vector3(5.1,9.5,-.42),
	Vector3(8.8,6.85,-.07), Vector3(9.45,3.86,.19)
]

func sprint_pose(u: float) -> Vector3:
	if u<=.30:
		var pitch := .20*(1-smoothstep(0,.09,u))-.97*smoothstep(.16,.31,u)
		var pivot := Vector2(-1.6 if pitch>0 else 4.22,2.24)
		var offset := pivot-pivot.rotated(-pitch)
		return Vector3(7.5-46.875*u+offset.x,-2.27+offset.y,pitch)
	var t := u*SPRINT.size()
	var i := floori(t)
	var sample: Vector3 = SPRINT[i].cubic_interpolate(SPRINT[(i+1)%20],SPRINT[i-1],SPRINT[(i+2)%20],t-i)
	return Vector3(sample.x,-sample.y,sample.z)

func stride_pose(u: float) -> Vector3:
	if run>=1: return sprint_pose(u)
	var support := .54
	var stride := 37.0
	var stance := minf(u/support,1)
	var air := maxf(0,(u-support)/(1-support))
	var step := stride*(support*.5-u+smoothstep(0,1,air))
	var heel := .24
	var push := .55
	var pitch := heel*(1-smoothstep(0,.31,stance))-push*smoothstep(.48,1,stance)
	if air>0:
		pitch += (push+heel)*smoothstep(.18,.89,air)-.19*sin(PI*air*2)
	var lift := 4.1*pow(sin(PI*air),2)*(1+.26*sin(TAU*air))
	# Rotate about the heel or toe edge of the actual boot sole, not the ankle.
	var pivot := Vector2(-1.6 if pitch>0 else 4.22,2.24)
	var offset := pivot-pivot.rotated(-pitch)
	var walk := Vector3(step+offset.x,-2.27-lift+offset.y,pitch)
	return walk.lerp(sprint_pose(u),run) if run>0 else walk

func pose(p: Player, sf: Array) -> void:
	if look!=p.look[1]: dress(p.look[1])
	var tick: int = p.t if p == subject else p.g.time
	if last_tick==tick: return
	var first := last_tick<0
	last_tick = tick
	var action: String = sf[0]
	var resting := action=="idle"
	# Relax the clavicles down the rib cage without moving the head or
	# changing the reach of any attack. Both sides share one profile.
	shoulder_mount = shoulder_mount.lerp(REST_SOCKET,.42) if resting and not first else (REST_SOCKET if resting else SOCKET)
	var attacking := p.attack!=null
	var whipping: bool = attacking and p.attack.kind=="whip"
	var charging: bool = whipping and p.attack.get("charging",false)
	var clock: float = p.attack.t if attacking else 0
	var drawing_back := charging or (whipping and p.atk_held and clock==Player.WIND-2)
	var flying := not p.ground and p.state!="stairs"
	var descent := smoothstep(-4.8,4.5,p.vy)
	var slide := action=="slide"
	var low := (p.crouch or action in ["crouch","whip_crouch","melee_sweep"]) and not flying
	# The right hand carries the whip. Keep the left foot forward through release.
	var whip_stance := whipping and not flying and not low
	var dash := action=="dash"
	# Keep the toes pointed through the first airborne frames after the burst.
	if dash and flying: air_dash_point = 1.0
	elif flying and action in ["jump","fall"]: air_dash_point = move_toward(air_dash_point,0.0,.095)
	else: air_dash_point = 0.0
	var guard := action=="guard"
	var walking := action in ["run","walk","stairs_up","stairs_down"]
	var kick := action in ["melee_kick","melee_sweep","melee_air","melee_dive","push_kick","drive_knee"]
	# Ground RT: settle, rise into the backswing, then drive down on contact.
	var hammer := action=="heavy_hammer"
	var load_up := smoothstep(0,4,clock)*(1-smoothstep(4,10,clock)) if hammer else 0.0
	var impact := smoothstep(10,15,clock)*(1-smoothstep(20,33,clock)) if hammer else 0.0
	var hammer_pose := smoothstep(0,4,clock)*(1-smoothstep(25,33,clock)) if hammer else 0.0
	var fall := smoothstep(20,77,p.collapse_t) if action=="death" else 0.0
	var breath := sin(p.t*.061)
	var phase := p.step_ph/16.0*TAU if p.state=="stairs" else p.phase
	movement = move_toward(movement,1.0 if walking else 0.0,.22)
	run = move_toward(run,1.0 if action=="run" else 0.0,.13)
	var flow := minf(absf(p.vx)*.47,1.0)+(0.38 if flying else 0.0)
	coat_trail = lerpf(coat_trail,flow,.18)
	var hand := attack_hand(p,sf) if attacking else Vector2.ZERO
	if drawing_back: hand = Vector2(-12,-35)
	var drive := clampf((hand.x-4)/15,0,1) if attacking else 0.0
	# The throwing shoulder starts to turn before extension and stays forward
	# through contact. A held charge keeps the cocked pose until release.
	var strike := 0.0
	var twist_weight := 0.0
	if whip_stance and not drawing_back and not p.attack.get("overhead",false):
		strike = smoothstep(Player.WIND-3,Player.WIND+1,clock)*(1-smoothstep(Player.WIND+3,Player.WIND+Player.ACT+4,clock))
		twist_weight = smoothstep(Player.WIND-3,Player.WIND+1,clock)*(1-smoothstep(Player.WIND+4,Player.WIND+Player.ACT+6,clock))
	var target := .045+.09*movement+.018*breath
	if walking: target += run*(.48+.055*cos(phase*2-1.45))
	if flying: target = lerpf(.27,-.035,descent)
	if guard: target = .17
	if attacking: target = .06+.35*drive-.2*clampf(-hand.x/12,0,1)
	if whipping: target = .055+.18*drive-.16*clampf(-hand.x/12,0,1)
	target = lerpf(target,.69,strike)
	if kick: target = -.28
	if hammer: target = .05-.18*hammer_pose+.34*load_up+.98*impact
	if low: target = .51
	if dash: target = .74
	if slide: target = -.86
	if action=="hurt": target = -.13-.31*exp(-p.hurt_t*.11)
	if action=="death": target = lerpf(-.3,-1.54,fall)
	lean = lerpf(lean,target,1.0 if first or slide else (.73 if attacking else .38))
	var compression := .5+.5*cos(2*(phase-lerpf(.23,.17,run)*TAU))
	var height := 19.62+.22*breath+movement*(1.42*run-(1.65+1.16*run)*compression)
	if action=="run": height = lerpf(height,19.52-1.69*cos(2*phase-1.26),run)
	if p.land_t>0: height -= 3.8*p.land_t/10.0
	if low: height = 10.1
	if guard: height = 17.5
	if dash: height = 16 if flying else 11.55
	if slide: height = 6
	if attacking and not low: height -= drive*1.32
	if fall>0: height = lerpf(18,3.7,fall)
	hip = Vector2(lerpf(drive*(1.1 if whipping else 2.25),2.35,strike),-height+.86*strike)
	if hammer:
		hip = Vector2(-1.6*hammer_pose+4.4*impact,-19.62+1.3*hammer_pose+3.1*load_up+5.65*impact)
	# The sternum leads the upper arm, while the pelvis follows the planted leg.
	var swing := -cos(phase+.18)*movement
	var wind := clampf(-hand.x/12,0,1) if attacking else 0.0
	var turn := -.27+swing*(.33+.21*run)
	if resting: turn = -.045
	if action=="run": turn = lerpf(turn,-.14-.35*cos(phase+1.22),run)
	var roll := -.065*sin(phase+.25)*movement
	if flying: turn = lerpf(.21,-.31,descent)
	if guard: turn = -.39
	if attacking:
		turn = -.29-.46*wind+.83*drive
		roll = .13*wind-.095*drive
		turn = lerpf(turn,1.21,strike)
		roll = lerpf(roll,-.19,strike)
		if hammer:
			turn = -.27-.28*hammer_pose+.81*impact
			roll = -.1*impact
	if dash or slide: turn = -.48
	var follow := 1.0 if first else (.72 if attacking else .34)
	# Transfer the twist down the body in sequence. Let the waist catch up
	# during follow-through instead of reversing with the arm on contact.
	var previous_chest := chest_turn
	var previous_waist := waist_turn
	chest_turn = lerpf(chest_turn,turn,follow)
	shoulder_roll = lerpf(shoulder_roll,roll,follow)
	waist_turn = lerpf(previous_waist,previous_chest*.84,.54) if twist_weight>0 else chest_turn
	hip_turn = lerpf(hip_turn,-swing*.32-.14*drive,.34)
	var pelvis_yaw := lerpf(hip_turn,previous_waist*.56,twist_weight)
	skeleton.rotation.y = 0 if p.facing>0 else PI
	# The rib cage and both sockets share the same pivot below the neck.
	var spine_basis := Basis(Vector3.BACK,-lean)*Basis(Vector3.UP,chest_turn)*Basis(Vector3.RIGHT,shoulder_roll)
	var chest := Transform3D(spine_basis,Vector3(hip.x,-hip.y,0))
	skeleton.set_bone_pose(slots.Spine,chest)
	var waist_basis := Basis(Vector3.BACK,-lean*.64)*Basis(Vector3.UP,waist_turn)
	skeleton.set_bone_pose(slots.Waist,Transform3D(spine_basis.slerp(waist_basis,twist_weight),chest.origin))
	var collar := chest*Vector3(0,11.8,0)
	var neck := Vector2(collar.x,-collar.y)
	joint("Pelvis",hip,0,-lean*.24)
	skeleton.set_bone_pose_rotation(slots.Pelvis,Quaternion(Vector3.BACK,-lean*.24)*Quaternion(Vector3.UP,pelvis_yaw))
	# Pitch around the collar. Positive angles lift the chin in profile.
	var gaze := -.03+.043*sin(p.t*.061-.55)-.38*lean
	if walking: gaze += .215*run
	gaze += movement*(.049+.037*run)*sin(phase*2-.75)
	if flying: gaze = lerpf(.22,-.29,descent)
	elif p.land_t>0: gaze -= .28*smoothstep(0,8,p.land_t)
	if guard: gaze = -.16
	if attacking:
		gaze = .1*wind-.18*drive-.08
		if whipping: gaze = .12*cos(PI*smoothstep(1,6,clock))-.13*drive+.12*smoothstep(9,14,clock)
		gaze = lerpf(gaze,-.08,strike)
	if action=="hurt": gaze = .33*exp(-p.hurt_t*.09)
	if action=="death": gaze = -lean*.85
	if first: head_pitch = gaze
	nod_speed = nod_speed*.46+(gaze-head_pitch)*.32
	head_pitch += nod_speed
	joint("Head",neck,collar.z,head_pitch)
	var close_hand := 1.16+.19*run
	if flying: close_hand = 1.32
	if attacking or guard: close_hand = 1.54
	curl = lerpf(curl,close_hand,.45)
	joint("Coil",hip,3.61,-coat_trail*.63+.14*sin(phase)*movement)
	ink.set_shader_parameter("coiled",action not in ["whip","whip_crouch","whip_air"])
	for i in 2:
		var side := 1.0 if i==0 else -1.0
		var label := "R" if i==0 else "L"
		var z := side*1.88
		var h := hip+Vector2(side*(-.65+sin(pelvis_yaw)*1.75),0)
		var u := fposmod(phase/TAU+i*.5,1.0)
		var footfall := stride_pose(u)
		var ankle := Vector2(side*4.65,-2.27).lerp(Vector2(footfall.x,footfall.y),movement)
		var toe := footfall.z*movement if walking else 0.0
		if guard or attacking: ankle = Vector2(side*(6.8+drive*2),-2.27)
		if whip_stance:
			if i==0:
				toe = -.58*smoothstep(0,5,clock)
				var pivot := Vector2(4.22,2.24)
				ankle = Vector2(-8.6,-2.27)+pivot-pivot.rotated(-toe)
			else:
				ankle = Vector2(6.4,-2.27)
		if hammer:
			ankle = Vector2(side*lerpf(4.65,8.2,hammer_pose)+side*2.6*impact,-2.27)
		if flying:
			ankle = Vector2(4,-13).lerp(Vector2(7,-3),descent) if i==0 else Vector2(-12,-7).lerp(Vector2(-5,-4),descent)
			toe = lerpf(-.6,-.13,descent)
		if low: ankle = Vector2(5,-2.27) if i==0 else Vector2(-9,-2.27)
		var dash_toe := -1.29 if i==0 else -1.89
		if air_dash_point>0:
			toe = lerpf(toe,dash_toe,smoothstep(0,.65,air_dash_point))
		if slide: ankle = Vector2(16,-2.27) if i==0 else Vector2(2,-2.27)
		if kick and i==0:
			var peak := 11.0 if action=="melee_kick" else 7.0
			var reach := smoothstep(0,peak,clock)*(1-smoothstep(peak,peak+9,clock))
			var foot := Vector2(18,-23)
			if action=="drive_knee": foot = Vector2(4,-15)
			if action=="melee_sweep": foot = Vector2(16,-3)
			if action=="melee_dive": foot = Vector2(11,-4)
			ankle = ankle.lerp(foot,reach)
			toe = reach*.55
		if fall>0: ankle = ankle.lerp(Vector2(16,-2.5+side*.6),fall)
		if not first and not kick and not slide and not walking:
			ankle = last_feet[i].lerp(ankle,.53)
		var knee := bend(h,ankle,9,1)
		if dash:
			# Pose from the hip out: lifted lead thigh, trailing shin almost
			# horizontal. Solving from the boots alone tucked the rear knee in.
			var thigh_angle := 1.78 if i==0 else -1.05
			var shin_angle := -.16 if i==0 else -1.45
			knee = h+Vector2(0,9).rotated(-thigh_angle)
			ankle = knee+Vector2(0,8.75).rotated(-shin_angle)
			toe = dash_toe
		last_feet[i] = ankle
		link("Thigh"+label,h,knee,z,9)
		link("Shin"+label,knee,ankle,z,8.75)
		joint("Boot"+label,ankle,z,toe)
		var trailing := -(.22+coat_trail*.76+side*.09+.065*sin(p.t*.18+side))
		joint("Tail"+label,hip+Vector2(-1.66,0),side*2.43,trailing,clampf((height-1)/14,.38,1))
		var socket := chest*Vector3(shoulder_mount.x,shoulder_mount.y,side*shoulder_mount.z)
		var shoulder := Vector2(socket.x,-socket.y)
		var angles := Vector2(-.32*side-.16+.038*breath,.38+.04*breath)
		if resting:
			# A soft elbow brings the wrist back under the shoulder. The far
			# hand is occluded by the near one rather than hidden by the renderer.
			angles = Vector2(-.17+.012*side+.013*breath,.34-.018*breath)
		if walking:
			var swing_arm := -side*cos(phase-.09)
			angles = Vector2(swing_arm*(.49+.54*run)-.22-.28*run,
				.48+.92*run+.16*swing_arm-.14*side*sin(phase-.28))
			if action=="run":
				# The opposite fist peaks as the knee comes through, before
				# the foot lands. Open the elbow as the hand sweeps past the hip.
				var pump := -side*cos(phase+.96)
				var flex := 1.04+.49*pump*pump+.14*pump-.22*side*sin(phase+.85)
				angles = angles.lerp(Vector2(-.54+1.18*pump,flex),run)
		if flying:
			angles = Vector2(.94,1.38).lerp(Vector2(.41,.79),descent) if i==0 else Vector2(-1.23,.86).lerp(Vector2(-1.37,.48),descent)
		if guard: angles = Vector2(.57,2.16) if i==0 else Vector2(.97,1.52)
		if low: angles = Vector2(-.3+side*.23,1.57)
		if dash or slide: angles = Vector2(-1.37+side*.19,.43)
		if action=="hurt":
			angles = Vector2(1.38+side*.24,1.02).lerp(Vector2(-.2+side*.35,.87),smoothstep(0,14,p.hurt_t))
		if action in ["grapple","wall"]: angles = Vector2(2.62+side*.22,.49)
		if attacking:
			angles = Vector2(.34-1.4*drive+.32*wind,1.36-.65*drive)
			if i==1: angles = angles.lerp(Vector2(-1.45,.56),strike)
			if i==0:
				if kick or hand==Vector2(0,-20): angles = Vector2(.46,2.08)
				else: angles = reach_arm(hand-shoulder)
				if strike>0 and clock>=Player.WIND:
					# Extend from the moving shoulder; the sprite wrist target is
					# too close to the chest once the body commits to the lunge.
					var line := atan2(13.0,-27.0-shoulder.y)
					angles = angles.lerp(Vector2(line-.12,.24),smoothstep(0,.75,strike))
				if whipping and clock<7:
					# Pass above the shoulder before the frame-seven strike.
					angles = Vector2(-.58,.51).lerp(Vector2(-2.48,.35),smoothstep(0,4,clock))
					angles = angles.lerp(Vector2(-4.61,.12),smoothstep(4,7,clock))
				if drawing_back:
					# Hold behind the shoulder until release, including at full charge.
					angles = Vector2(-1.77+.025*breath,-1.09)
			if hammer:
				var raised := Vector2(2.36+side*.1,1.06)
				var down := Vector2(.39+side*.1,.38)
				angles = Vector2(-.24,.68).lerp(raised,smoothstep(0,9,clock))
				angles = angles.lerp(down,smoothstep(10,15,clock))
				angles = angles.lerp(Vector2(-.32*side-.16,.38),smoothstep(21,33,clock))
			if action=="heavy_slam":
				angles = Vector2(2.54,.8).lerp(Vector2(.85,.47),smoothstep(4,12,clock))
			if action=="melee_shoulder": angles = Vector2(-.34,1.92)
		if fall>0: angles = angles.lerp(Vector2(-1.65,.37),fall)
		var wrist_target := Vector2(-.08+.12*side*sin(phase-.42)*movement,.04+.07*run)
		if flying: wrist_target = Vector2(lerpf(-.19,.07,descent),-.07)
		if guard: wrist_target = Vector2(.08,.29)
		if attacking and i==0: wrist_target = Vector2(-.19*wind+.045*drive,.18+.48*drive)
		if drawing_back and i==0: wrist_target = Vector2(-.22,.38)
		arm_pose(i,socket,angles,wrist_target,first or (attacking and i==0),drawing_back and i==0)
	last_action = action

func paint_player(ctx: Ctx, feet: Vector2, zoom := 1.0) -> void:
	var dst := Rect2(((feet*C.PX).round()-FOOT*zoom*C.PX)/C.PX,FRAME*zoom)
	ctx.image_region(get_texture(),Rect2(Vector2.ZERO,Vector2(size)),dst)
