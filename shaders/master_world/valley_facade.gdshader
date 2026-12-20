shader_type spatial;
render_mode unshaded, cull_disabled;

// One material per painted facade or lantern texture. Preserve the wooden
// window frames by limiting light to the pale paper within each opening.
uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_disable;
uniform float night = 0.0;
uniform float twilight = 0.0;
uniform int kind = 0;

void fragment() {
	vec4 ink = texture(paint,UV);
	float amber = smoothstep(0.75,0.99,ink.r)*smoothstep(0.56,0.85,ink.g);
	float glow = 0.0;
	float paper = 0.0;
	if (kind == 1) {
		// Twin paper lanterns of the main bathhouse.
		float d = length((vec2(abs(UV.x-0.5),UV.y)-vec2(0.26,0.483))*vec2(1.0,0.80));
		paper = 1.0-smoothstep(0.033,0.054,d);
		glow = 1.0-smoothstep(0.015,0.20,d);
	} else if (kind == 2) {
		vec2 p = vec2(UV.x,UV.y*1.01);
		float upstairs = (1.0-smoothstep(0.035,0.062,abs(p.y-0.48)))*step(0.26,p.x)*step(p.x,0.79);
		float downstairs = (1.0-smoothstep(0.04,0.085,abs(p.y-0.68)))*step(0.22,p.x)*step(p.x,0.92);
		paper = max(upstairs,downstairs);
		glow = 0.54*paper;
	} else if (kind == 3) {
		paper = 1.0;
		glow = 1.0-smoothstep(0.04,0.48,length(UV-0.5));
	}
	// Lift the timber and cloth under the eaves, below the roof line.
	float porch = smoothstep(0.42,0.58,UV.y) * (kind == 1 ? 0.48 : 0.27);
	if (kind == 3) { porch = 0.0; }
	vec3 color = ink.rgb*mix(vec3(1.0),vec3(0.53,0.58,0.75),night);
	color += ink.rgb*vec3(0.98,0.77,0.42)*night*porch;
	color += ink.rgb*twilight*vec3(0.16,0.058,0.0);
	float strength = min(1.0,night+0.47*twilight);
	color = mix(color,ink.rgb*vec3(1.0,0.84,0.56),0.46*glow*strength);
	color += (1.0-color)*vec3(0.55,0.26,0.045)*glow*strength;
	color = mix(color,vec3(1.0,0.80,0.39)+vec3(0.0,0.09,0.17)*amber,paper*amber*strength);
	ALBEDO = color;
	ALPHA = ink.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
}
