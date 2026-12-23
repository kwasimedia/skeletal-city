shader_type canvas_item;
// A transparent 3x pass composited beneath the actors by the game canvas.
render_mode unshaded, blend_disabled;
uniform float tick = 0.0;
uniform float cycle = 0.0;
uniform float seed = 0.0;

float hash21(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031, .1030, .0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise2(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash21(cell), hash21(cell+vec2(1,0)), f.x),
		mix(hash21(cell+vec2(0,1)), hash21(cell+vec2(1,1)), f.x), f.y);
}

float vapor(vec2 p) {
	mat2 turn = mat2(vec2(1.67,1.28),vec2(-1.28,1.67));
	float v = 0.0;
	float amp = .52;
	for (int i=0; i<4; i++) {
		v += amp*noise2(p);
		p = turn*p + 7.4;
		amp *= .5;
	}
	return v;
}

// Jagged displacements pinned to the contacts. Branches split off the same path.
float lightning(float u, float id) {
	float disp = 0.0;
	float amp = 4.8;
	float freq = 4.0;
	for (int i=0; i<4; i++) {
		float t = u*freq;
		vec2 k = vec2(floor(t), id + float(i)*7.6);
		disp += amp*(mix(hash21(k),hash21(k+vec2(1,0)),fract(t))-.5);
		freq *= 2.0;
		amp *= .55;
	}
	return disp * smoothstep(0.0,.12,u) * (1.0-smoothstep(.86,1.0,u));
}

void fragment() {
	// Units are game pixels relative to the centre of the painted grate; up is positive.
	vec2 p = (UV-vec2(.5,.75))*vec2(96.0,-80.0);
	float time = tick/60.0;
	float hot = step(140.0,cycle);
	float charge = smoothstep(90.0,140.0,cycle)*(1.0-hot);
	float exhaust = (1.0-smoothstep(0.0,62.0,cycle))*step(180.0,tick);
	float jet = hot + exhaust;
	float h = max(0.0,p.y);
	float rise = smoothstep(-1.0,3.5,p.y);
	float drift = sin(h*.16-time*2.1+seed)*h*.095;
	vec2 flow = vec2(p.x-drift, h-time*22.0)*vec2(.09,.057)+seed;
	float warp = vapor(flow);
	float cloud = vapor(flow*1.5 + vec2(warp*3.2,warp*1.9));
	float width = 7.8+h*.22+warp*4.0;
	float density = smoothstep(.18,.7,cloud) * exp(-pow(abs(p.x-drift)/width,2.0));
	density *= rise*(1.0-smoothstep(4.0,22.0+jet*32.0+charge*12.0,h));
	float mist = density*(.27+.34*charge+.65*jet);
	vec3 cold = vec3(.06,.62,1.0);
	vec3 amber = vec3(1.0,.35,.045);
	vec3 tint = mix(cold,amber,step(90.0,cycle)*(1.0-hot));
	float energy = .055+charge*(.6+.16*sin(tick*.49))+hot*.94+exhaust*.22;
	float radial = length(p*vec2(.062,.082));
	float pool = exp(-radial*radial);
	float grate = (1.0-smoothstep(9.0,11.0,abs(p.x))) * (1.0-smoothstep(1.6,2.7,abs(p.y)));
	float slots = pow(max(0.0,cos(p.y*3.8+.5)),3.0)*grate;
	vec3 glow = tint*energy*(.58*pool + slots*1.45);
	glow += tint*energy*.25*exp(-abs(p.y+5.5)*.72-abs(p.x)*.043);
	vec3 steam = mix(vec3(.32,.46,.58),vec3(.85,.94,1.0),cloud);
	steam = mix(steam,tint,clamp(energy*pool,.0,.75));

	if (hot > 0.0 && abs(p.x)<24.0 && p.y > -2.0 && p.y<35.0) {
		float u = clamp(p.y/25.0,0.0,1.0);
		float frame = floor(tick*.25)+seed;
		float contact = sin(time*19.0+seed)*3.8;
		float main_d = 40.0;
		float fork_d = 40.0;
		for(int i=0; i<3; i++) {
			float side = float(i)-1.0;
			float id = frame + float(i)*11.33;
			float x = mix(side*9.0,contact,u) + side*sin(u*3.14159)*4.0;
			x += lightning(u,id)*1.65;
			main_d = min(main_d,abs(p.x-x));
			float branch = clamp((u-.34)*2.1,0.0,1.0);
			float split = mix(-1.0,1.0,step(.5,hash21(vec2(id,1.0))));
			float bx = x + split*branch*6.5 + lightning(branch,id+4.8);
			fork_d = min(fork_d,abs(p.x-bx)+max(0.0, u-.66)*13.0);
		}
		float mask = smoothstep(-1.5,.5,p.y)*(1.0-smoothstep(24.7,25.6,p.y));
		float d = min(main_d,fork_d*1.9);
		glow += mask*(vec3(.72,.95,1.0)*exp(-d*3.4)*2.0 + cold*exp(-d*.8)*.85
			+ vec3(.19,.2,1.0)*exp(-main_d*.28)*.42);
		float flare = length(p-vec2(contact,25.0));
		glow += vec3(.36,.68,1.0)*exp(-flare*.48);
	}
	// Short incandescent particles with ballistic tails, clocked by physics ticks.
	if (hot+charge+exhaust>.01 && p.y > 0.0) {
		for (int i=0; i<14; i++) {
			float k = float(i)*5.13 + seed;
			float age = fract(time*1.52+k);
			float spin = hash21(vec2(k,floor(time*1.52+k)));
			vec2 v = vec2((spin-.5)*46.0,38.0+spin*55.0);
			vec2 pos = vec2((hash21(vec2(k,2.0))-.5)*17.0,0.0)+v*age-vec2(0,54.0)*age*age;
			vec2 delta = p-pos;
			vec2 dir = normalize(v-vec2(0,108.0)*age);
			float dist = length(delta-dir*clamp(dot(delta,dir),-1.6,0.0));
			glow += mix(amber,vec3(1.0,.93,.69),hot)*exp(-dist*2.6)*(1.0-age)*(jet+charge);
		}
	}
	float edge = 1.0-smoothstep(.82,1.0,max(abs(p.x)/48.0,abs(p.y-20.0)/40.0));
	float a = clamp(mist+max(glow.r,max(glow.g,glow.b)),0.0,1.0);
	COLOR = vec4((steam*mist+glow)/max(.001,a),a*edge);
}
