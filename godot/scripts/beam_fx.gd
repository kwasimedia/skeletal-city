class_name BeamFX
extends Node2D
## Shader + GPU-particle layer for the Founder's eye beam, drawn above the game canvas (child of the game node, in
## game pixels). The boss calls BeamFX.drive() every step with a mode; if it stops calling, the layer hides itself.
## Beam: a quad whose shader builds a white core, a magenta body and noise-driven wisps/filaments (additive).
## Flares: radial shader quads at the eye and the impact. Particles: charge in-pull, impact sparks, beam embers.

const MAG := Color("#ff3cac")

const BEAM_SHADER := """
shader_type canvas_item;
render_mode blend_add, unshaded;
uniform float len_px = 300.0;
uniform float intensity = 1.0;
uniform float thick = 1.0;
uniform vec4 core_col : source_color = vec4(1.0, 0.96, 1.0, 1.0);
uniform vec4 glow_col : source_color = vec4(1.0, 0.24, 0.67, 1.0);
uniform vec4 wisp_col : source_color = vec4(1.0, 0.55, 0.85, 1.0);
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) { float v = 0.0; float a = 0.5; for (int i = 0; i < 5; i++) { v += a * vnoise(p); p *= 2.03; a *= 0.5; } return v; }
void fragment() {
	float x = UV.x * len_px;
	float y = (UV.y - 0.5) * 2.0;
	float warp = (fbm(vec2(x * 0.018 - TIME * 3.0, TIME * 0.7)) - 0.5) * 0.18;
	float yy = abs(y + warp) / thick;
	float core = exp(-pow(yy / 0.04, 2.0));
	float body = exp(-pow(yy / 0.12, 2.0));
	float haze = exp(-pow(yy / 0.32, 2.0));
	float n = fbm(vec2(x * 0.03 - TIME * 4.5, y * 2.6 + TIME * 1.3));
	float n2 = fbm(vec2(x * 0.06 - TIME * 6.0, y * 5.0 - TIME * 0.8));
	float wisps = (smoothstep(0.48, 0.8, n) + 0.6 * smoothstep(0.55, 0.85, n2)) * exp(-pow(abs(y) / 0.6, 2.0));
	float fl = 0.0;
	for (int k = 0; k < 3; k++) {
		float fk = float(k);
		float ph = fbm(vec2(x * 0.022 - TIME * (3.5 + fk), fk * 7.1 + TIME * 0.4)) * 6.0;
		float d = abs(sin((y * (3.0 + fk * 1.7) + ph) * 3.14159));
		fl += pow(1.0 - d, 18.0) * exp(-abs(y) * (1.6 + fk * 0.4)) * (0.6 + 0.8 * fbm(vec2(x * 0.05 - TIME * 5.0, fk)));
	}
	float sparkle = step(0.994, hash(floor(vec2(x * 0.5 - TIME * 120.0, y * 20.0)))) * exp(-abs(y) * 1.5);
	float taper = smoothstep(0.0, 0.035, UV.x) * (1.0 - smoothstep(0.97, 1.0, UV.x) * 0.5);
	vec3 col = core_col.rgb * core * 2.2 + glow_col.rgb * (body * 1.1 + haze * 0.35) + wisp_col.rgb * (wisps * 1.5 + fl * 1.6) + vec3(sparkle);
	COLOR = vec4(col * intensity * taper, 1.0);
}
"""

const FLARE_SHADER := """
shader_type canvas_item;
render_mode blend_add, unshaded;
uniform float intensity = 1.0;
uniform float rays = 1.0;
uniform vec4 core_col : source_color = vec4(1.0, 0.97, 1.0, 1.0);
uniform vec4 glow_col : source_color = vec4(1.0, 0.24, 0.67, 1.0);
float hash(float p) { return fract(sin(p * 91.3458) * 47453.5453); }
float n1(float p) { float i = floor(p); float f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(hash(i), hash(i + 1.0), f); }
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float core = exp(-pow(r / 0.09, 2.0));
	float glow = exp(-pow(r / 0.35, 2.0));
	float spikes = pow(n1(a * 5.0 + TIME * 2.0) * n1(a * 11.0 - TIME * 3.3), 2.0) * exp(-r * 2.2) * rays;
	float ring = exp(-pow((r - 0.55 - 0.08 * sin(TIME * 9.0)) / 0.03, 2.0)) * 0.35 * rays;
	vec3 col = core_col.rgb * core * 2.5 + glow_col.rgb * (glow * 1.2 + spikes * 2.0 + ring);
	COLOR = vec4(col * intensity * (1.0 - smoothstep(0.85, 1.0, r)), 1.0);
}
"""

var beam: Polygon2D
var eye_flare: Polygon2D
var hit_flare: Polygon2D
var charge_p: GPUParticles2D
var spark_p: GPUParticles2D
var ember_p: GPUParticles2D
var touched := -1
var step_i := 0

static func get_fx(game) -> BeamFX:
	var n = game.get_node_or_null("BeamFX")
	if n == null:
		n = BeamFX.new(); n.name = "BeamFX"
		n.scale = Vector2(C.PX, C.PX); n.z_index = 10
		game.add_child(n)
	return n

## mode: "off", "charge" (k = 0..1, lock), "fire" (k = width), "fade" (k = 0..1 remaining).
static func drive(game, mode: String, eye_w: Vector2, hit_w: Vector2, k: float, lock: bool = false) -> void:
	get_fx(game).apply(game, mode, eye_w, hit_w, k, lock)

func _ready() -> void:
	beam = _quad(BEAM_SHADER); eye_flare = _quad(FLARE_SHADER); hit_flare = _quad(FLARE_SHADER)
	var dot := _dot_tex(16, false); var streak := _dot_tex(16, true)
	charge_p = _particles(dot, 90, 0.55, _ramp([Color(1, 1, 1, 0), Color(1, 0.6, 0.9, 1), Color(1, 1, 1, 1)]))
	var m: ParticleProcessMaterial = charge_p.process_material
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE; m.emission_sphere_radius = 42.0
	m.radial_velocity_min = -95.0; m.radial_velocity_max = -60.0
	m.orbit_velocity_min = 0.15; m.orbit_velocity_max = 0.35
	m.gravity = Vector3.ZERO; m.spread = 180.0; m.scale_min = 0.12; m.scale_max = 0.3
	spark_p = _particles(streak, 220, 0.5, _ramp([Color(1, 1, 1, 1), Color(1, 0.75, 0.92, 1), Color(1, 0.24, 0.67, 0.9), Color(0.5, 0.05, 0.3, 0)]))
	m = spark_p.process_material
	m.particle_flag_align_y = true
	m.spread = 75.0; m.initial_velocity_min = 90.0; m.initial_velocity_max = 280.0
	m.gravity = Vector3(0, 320, 0); m.damping_min = 40.0; m.damping_max = 90.0
	m.scale_min = 0.12; m.scale_max = 0.35
	ember_p = _particles(dot, 420, 1.1, _ramp([Color(1, 1, 1, 1), Color(1, 0.4, 0.8, 0.9), Color(0.6, 0.1, 0.4, 0)]))
	m = ember_p.process_material
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.direction = Vector3(0, -1, 0); m.spread = 180.0
	m.initial_velocity_min = 8.0; m.initial_velocity_max = 40.0
	m.gravity = Vector3(0, -12, 0); m.damping_min = 5.0; m.damping_max = 15.0
	m.turbulence_enabled = true; m.turbulence_noise_strength = 6.0; m.turbulence_noise_scale = 3.0
	m.scale_min = 0.12; m.scale_max = 0.34
	_hide_all()

func _quad(code: String) -> Polygon2D:
	var q := Polygon2D.new()
	q.polygon = PackedVector2Array([Vector2(0, -0.5), Vector2(1, -0.5), Vector2(1, 0.5), Vector2(0, 0.5)])
	q.uv = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	# Polygon2D only passes UV to the shader when it has a texture
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8); img.fill(Color.WHITE)
	q.texture = ImageTexture.create_from_image(img)
	q.texture_scale = Vector2(2, 2)
	var sh := Shader.new(); sh.code = code
	var mat := ShaderMaterial.new(); mat.shader = sh
	q.material = mat
	add_child(q)
	return q

func _particles(tex: Texture2D, amount: int, life: float, ramp: GradientTexture1D) -> GPUParticles2D:
	var p := GPUParticles2D.new()
	p.amount = amount; p.lifetime = life; p.texture = tex; p.emitting = false; p.local_coords = false
	var m := ParticleProcessMaterial.new()
	m.particle_flag_disable_z = true; m.color_ramp = ramp
	p.process_material = m
	var cm := CanvasItemMaterial.new(); cm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = cm
	add_child(p)
	return p

static func _ramp(cols: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(range(cols.size()).map(func(i): return float(i) / (cols.size() - 1)))
	g.colors = PackedColorArray(cols)
	var t := GradientTexture1D.new(); t.gradient = g
	return t

static func _dot_tex(sz: int, streak: bool) -> Texture2D:
	var img := Image.create(sz, sz * (4 if streak else 1), false, Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in sz:
			var dx := (x + 0.5) / sz * 2.0 - 1.0
			var dy := (y + 0.5) / img.get_height() * 2.0 - 1.0
			var a := clampf(1.0 - sqrt(dx * dx + dy * dy), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	return ImageTexture.create_from_image(img)

func _hide_all() -> void:
	for n in [beam, eye_flare, hit_flare]: n.visible = false
	for p in [charge_p, spark_p, ember_p]: p.emitting = false

func _place(q: Polygon2D, at: Vector2, size: float) -> void:
	q.visible = true; q.position = at - Vector2(size / 2.0, 0); q.scale = Vector2(size, size); q.rotation = 0.0

func apply(game, mode: String, eye_w: Vector2, hit_w: Vector2, k: float, _lock: bool) -> void:
	touched = step_i
	var cam: Vector2 = game.cam
	var e := eye_w - cam; var h := hit_w - cam
	var d := h - e; var L := maxf(d.length(), 1.0); var ang := d.angle()
	_hide_all()
	if mode == "off": return
	var em: ShaderMaterial = eye_flare.material; var hm: ShaderMaterial = hit_flare.material; var bm: ShaderMaterial = beam.material
	if mode == "charge":
		_place(eye_flare, e, 30.0 + 60.0 * k)
		em.set_shader_parameter("intensity", 0.5 + 0.9 * k)
		em.set_shader_parameter("rays", 0.3 + 0.7 * k)
		charge_p.position = e; charge_p.emitting = true
		charge_p.amount_ratio = 0.3 + 0.7 * k
		return
	var w: float = k
	var inten := 1.0 if mode == "fire" else clampf(k, 0.0, 1.0)
	var thick := 1.0 if mode == "fire" else maxf(0.15, k)
	if mode == "fade": w = 16.0
	beam.visible = true
	beam.position = e; beam.rotation = ang; beam.scale = Vector2(L, w * 6.0)
	bm.set_shader_parameter("len_px", L); bm.set_shader_parameter("intensity", inten); bm.set_shader_parameter("thick", thick)
	_place(eye_flare, e, 90.0)
	em.set_shader_parameter("intensity", 1.4 * inten); em.set_shader_parameter("rays", 1.0)
	_place(hit_flare, h, 110.0)
	hm.set_shader_parameter("intensity", 1.6 * inten); hm.set_shader_parameter("rays", 1.0)
	if mode == "fire":
		spark_p.position = h; spark_p.rotation = ang + PI; spark_p.emitting = true
		ember_p.emitting = true
		var em_m: ParticleProcessMaterial = ember_p.process_material
		ember_p.position = e + d * 0.5; ember_p.rotation = ang
		em_m.emission_box_extents = Vector3(L * 0.5, w * 0.8, 0)

func _process(_d: float) -> void:
	step_i += 1
	if touched < step_i - 2 and beam != null and (beam.visible or eye_flare.visible or charge_p.emitting): _hide_all()
