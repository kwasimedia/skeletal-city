shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_disable;

void fragment() {
	vec3 pigment = UV.x < 0.0 ? vec3(1.0) : texture(paint, UV).rgb;
	vec3 normal = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	normal *= sign(normal.z);
	float edge = 1.0 - smoothstep(0.06, 0.32, normal.z);
	float key = smoothstep(-0.18, 0.55, dot(normal, normalize(vec3(-0.5,0.8,0.45))));
	vec3 color = pigment * COLOR.rgb * 2.0 * mix(0.88,1.32,key);
	ALBEDO = mix(color,vec3(.035,.043,.075),edge*.84);
}
