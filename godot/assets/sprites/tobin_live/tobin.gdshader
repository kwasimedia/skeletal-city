shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D paint : source_color, filter_linear, repeat_disable;
uniform vec3 fabric : source_color;
uniform vec3 trim : source_color;
uniform bool jacket;
uniform bool long_coat;
uniform bool hood;
uniform bool coiled;

void fragment() {
	int part = int(round(UV2.x));
	if (((part == 1 || part == 2) && !jacket) ||
			(part == 4 && !hood) || (part == 5 && !coiled) ||
			(part >= 9 && !long_coat) || (part == 7 && !long_coat)) {
		discard;
	}
	vec3 base = UV.x < 0.0 ? COLOR.rgb : texture(paint,UV).rgb;
	vec3 n = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	n *= sign(n.z);
	float key = dot(n,normalize(vec3(-.42,.78,.55)));
	float edge = 1.0-smoothstep(.04,.31,n.z);
	float light = .79+.24*smoothstep(-.25,-.08,key)+.24*smoothstep(.52,.6,key);
	if (part == 1 || part == 4 || part == 9) base = fabric;
	if (part == 3 && jacket) base = fabric * (.53 + base.b*1.65);
	if (part == 2 || part == 10) base = trim;
	if (part == 6) {
		base = (base-vec3(.18))*1.12+vec3(.20);
		if (UV.y < .044) base *= vec3(1.24,1.04,1.42);
		light = mix(light,1.18,.65);
	}
	vec3 lit = base*light+vec3(.025,.048,.085)*smoothstep(.63,.91,key);
	if (part == 8) lit = vec3(.19,.97,1.);
	ALBEDO = mix(lit,vec3(.035,.025,.076),edge*.94);
}
