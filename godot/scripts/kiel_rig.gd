extends SubViewport
## Orthographic live 3D stage for the Kiel Trooper. Units match the Blender drawing grid.
const PAINT := preload("res://assets/sprites/kiel_live/paint.png")
const INK := preload("res://assets/sprites/kiel_live/paint.gdshader")
const HIP := Vector2(-17,347)
const SHOULDER := Vector2(-45,505)
const HEAD := Vector2(22,544)
const ANKLE := Vector2(86,55)
const KNEE := Vector2(41,205)
const LEG := Vector2(-20,347)
var skeleton := Skeleton3D.new()
var slots := {}
var actor
var last_tick := -1
var yaw := 0.0
var stride := 0.0
var walk := 0.0
var ready_weight := 0.0
var hurt := 0.0
var kick := 0.0
var last_x := 0.0
var previous_flash := 0
var brace := 0.0
var foot_positions := [Vector2.ZERO,Vector2.ZERO]
## Last frame the trooper drew or updated. The stage frees itself once the trooper is gone.
var used_frame := 0

func touch() -> void:
	used_frame = Engine.get_process_frames()

func _process(_delta: float) -> void:
	if Engine.get_process_frames()-used_frame > 120:
		if actor != null and actor.get("stage") == self: actor.stage = null
		actor = null
		queue_free()

func setup(trooper) -> void:
	actor = trooper
	process_mode = Node.PROCESS_MODE_ALWAYS
	touch()
	last_x = actor.x
	yaw = 0.0 if actor.facing>0 else PI
	size = Vector2i(378,420)
	transparent_bg = true
	own_world_3d = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(skeleton)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 800
	camera.position = Vector3(0,310,1200)
	add_child(camera)
	camera.current = true
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprites/kiel_live/rig.json"))
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var colors := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for i in data.bones.size():
		var key: String = data.bones[i]
		if not slots.has(key):
			slots[key] = skeleton.add_bone(key)
		var j: int = i*3
		vertices.append(Vector3(data.vertices[j],data.vertices[j+1],data.vertices[j+2]))
		uv.append(Vector2(data.uv[i*2],data.uv[i*2+1]))
		colors.append(Color(data.colors[j]/2,data.colors[j+1]/2,data.colors[j+2]/2))
		bones.append_array(PackedInt32Array([slots[key],0,0,0]))
		weights.append_array(PackedFloat32Array([1,0,0,0]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(data.triangles)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var material := ShaderMaterial.new()
	material.shader = INK
	material.set_shader_parameter("paint",PAINT)
	var body := MeshInstance3D.new()
	body.mesh = mesh
	body.material_override = material
	body.custom_aabb = AABB(Vector3(-500,-200,-500),Vector3(1000,1000,1000))
	skeleton.add_child(body)
	body.skeleton = body.get_path_to(skeleton)
	body.skin = skeleton.create_skin_from_rest_transforms()
	animate()

func joint(key: String, pivot: Vector2, target: Vector2, angle: float, stretch := 1.0) -> void:
	var basis := Basis(Vector3.BACK,angle).scaled(Vector3(stretch,stretch,1))
	var origin := Vector3(target.x,target.y,0)-basis*Vector3(pivot.x,pivot.y,0)
	skeleton.set_bone_pose(slots[key],Transform3D(basis,origin))

func segment(key: String, a: Vector2, b: Vector2, start: Vector2, end: Vector2) -> void:
	joint(key,a,start,(b-a).angle_to(end-start),start.distance_to(end)/a.distance_to(b))

func animate() -> void:
	var tick: int = actor.g.time
	if last_tick == tick: return
	last_tick = tick
	var state: String = actor.state
	var st: int = actor.st
	var direction: int = actor.facing
	var firing: bool = state=="aim" and (st==36 or (actor.burst and st==50))
	var travel: float = (actor.x-last_x)*direction*720.0/42.0
	last_x = actor.x
	var moving: bool = absf(travel)>.1 and state in ["patrol","retreat"] and not actor.dead
	if moving: stride = fposmod(stride+travel/472.0,1.0)
	walk = move_toward(walk,1.0 if moving else 0.0,.145)
	ready_weight = move_toward(ready_weight,1.0 if state in ["aim","reload"] else 0.0,.08)
	brace = move_toward(brace,1.0 if state=="aim" else 0.0,.065)
	if actor.flash>previous_flash: hurt = 1.0
	previous_flash = actor.flash
	hurt = maxf(.48 if actor.dazed>0 else 0.0,hurt*.84)
	kick = 1.0 if firing else kick*.68
	var aim := smoothstep(0,1,brace)
	var load_phase := clampf(st/51.0,0,1) if state=="reload" else 0.0
	var lower := smoothstep(0,.29,load_phase)*(1-smoothstep(.67,1,load_phase))
	var pull := smoothstep(.18,.4,load_phase)*(1-smoothstep(.5,.69,load_phase))
	var fall := smoothstep(0,25,tick-actor.defeat_tick) if actor.dead else 0.0
	var breath := sin(tick*.076)
	var step_wave := sin(stride*TAU)
	var rise := 9.0*step_wave*step_wave*walk
	var lean := -.055-.045*aim+.26*hurt+.07*kick+fall*1.42
	var hip := HIP+Vector2(-9*kick-19*hurt-86*fall, rise+3*breath-21*ready_weight-261*fall)
	var shoulder := hip+(SHOULDER-HIP).rotated(lean)
	var neck := hip+(HEAD-HIP).rotated(lean)
	var angle := lerpf(-.41,.012,aim)+lower*.28+.028*step_wave*walk+.078*kick+.19*hurt+fall*.99
	var gun := shoulder+Vector2(-13*kick,1.5*breath)
	joint("01_Spine",HIP,hip,lean)
	joint("02_Helmet",HEAD,neck,lean*.68-.19*lower+.02*breath+.12*hurt+fall*.48)
	joint("03_Shoulder raise",SHOULDER,shoulder,angle)
	joint("04_Carbine and grips",SHOULDER,gun,angle)
	var mag_offset := Vector2(3,-44).rotated(angle)*pull
	joint("Magazine",SHOULDER,gun+mag_offset,angle)
	var elbow := Vector2(77,411)
	var hand := Vector2(185,479)
	var pivot := shoulder+(elbow-SHOULDER).rotated(angle)
	var grip := gun+(hand-SHOULDER+Vector2(-27,-5)*lower).rotated(angle)+mag_offset
	var wrist := Vector2(165,466)
	var wrist_target := grip+(wrist-hand).rotated(angle-.28*lower)
	segment("Support",elbow,wrist,pivot,wrist_target)
	joint("Support hand",hand,grip,angle-.28*lower)
	for i in 2:
		var label := "R_" if i==0 else "L_"
		var side := -1.0 if i==0 else 1.0
		var u := fposmod(stride+i*.5,1.0)
		# The planted half of a step cancels exactly the actor's travel.
		var swing := clampf((u-.5)*2,0,1)
		var offset := 118-472*u if u<.5 else lerpf(-118,118,smoothstep(0,1,swing))
		var lift := 60*sin(PI*swing)*walk
		var stance := side*lerpf(57,113,ready_weight)
		var ankle := Vector2(-25+lerpf(stance,offset,walk)+103*fall,55+lift)
		foot_positions[i] = ankle
		var h := hip+Vector2(side*9,0)
		var delta := ankle-h
		var length := 172.0+minf(0,delta.x)*.115
		var bend := minf(107,sqrt(maxf(0,length*length-delta.length_squared()*.25)))
		var knee := (h+ankle)*.5+Vector2(-delta.y,delta.x).normalized()*bend
		segment(label+"Thigh",LEG,KNEE,h,knee)
		segment(label+"Calf",KNEE,ANKLE,knee,ankle)
		joint(label+"Boot",ANKLE,ankle,-lift*.004*cos(PI*swing))
	var desired := (0.0 if direction>0 else PI)+.085*(1-aim)+.16*lower
	yaw = rotate_toward(yaw,desired,.48)
	skeleton.rotation.y = yaw
