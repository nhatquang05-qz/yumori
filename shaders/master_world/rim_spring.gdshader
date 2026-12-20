shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform sampler2D bed : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D glints : filter_linear_mipmap, repeat_enable;
uniform float sim_time = 0.0;
#include "res://shaders/master_world/valley_water.gdshaderinc"
uniform float motion = 1.0;
varying vec2 ground;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
}

void fragment() {
	// U spans the stream. V follows the 3D arc, including both drops.
	float s = UV.y;
	float across = 2.0 * UV.x - 1.0;
	float edge = abs(across);
	float fall = UV2.y;
	float t = sim_time * mix(0.53,0.31,COLOR.g);
	vec3 stones = texture(bed,ground*0.77).rgb;
	float a = texture(glints,vec2(0.47*across,0.66*(s-t))).r;
	float b = texture(glints,vec2(0.67*across+0.3,0.83*(s-0.68*t))).r;
	float light = smoothstep(0.29,0.71,a*0.63+b*0.60);
	// Narrow, broken cross-stream ripples still read at the default phone zoom.
	float arc = sin(16.0*(s-t*0.79)-across*across*2.1+2.0*b);
	float ripple = smoothstep(0.83,1.0,arc)*smoothstep(0.05,0.57,0.5+0.5*sin(5.3*s+across*6.0-2.4*t));
	float depth = (1.0-smoothstep(0.3,1.05,edge))*(1.0-COLOR.g*0.31);
	vec3 water = mix(vec3(0.57,0.91,0.82),vec3(0.13,0.66,0.72),depth);
	water = mix(water,stones,(0.17+0.31*edge)*(1.0-fall));
	float rim = smoothstep(0.70,0.94,edge)*(0.54+0.46*sin(14.0*s+1.7*across));
	float threads = smoothstep(0.42,0.97,sin(mix(13.0,3.0,COLOR.b)*across+0.85*sin(s*6.0-t*8.0)*motion));
	float froth = rim + (light*0.58+ripple*0.32*(1.0-fall))*motion + fall*(0.34+threads*0.39+light*0.14);
	// Along-channel distance from the last landing, in metres.
	float d = length(vec2(COLOR.r,across*UV2.x));
	float ring = 0.5 + 0.5*cos(d*30.0-t*mix(13.0,8.0,COLOR.b));
	froth += (1.0-smoothstep(0.0,0.18,d))*(0.72+0.28*sin(21.0*t)*motion);
	froth += (1.0-smoothstep(0.35,0.61,d))*smoothstep(0.79,0.99,ring)*motion*(1.0-fall);
	// Brief flecks of white water where the two slate steps meet their pools.
	float bubbles = sin(across*22.0 + 4.5*t)*sin(s*47.0-20.0*t);
	froth += smoothstep(0.58,0.94,bubbles)*(1.0-smoothstep(0.12,0.43,d))*motion*(1.0-COLOR.b);
	water = mix(water,vec3(0.95,1.0,0.97),clamp(froth,0.0,1.0));
	if (COLOR.g > 0.5) {
		vec2 petal = vec2(across*UV2.x+0.083*sin(2.8*s),mod(s-t*0.41,3.15)-1.575);
		float pink = 1.0-smoothstep(0.036,0.059,length(petal*vec2(1.28,0.69)));
		water = mix(water,vec3(1.0,0.65,0.78),pink*motion);
	}
	ALBEDO = valley_water(water,vec2(across*0.44,s*0.45),sim_time,0.48*motion);
	ALPHA = COLOR.a*(0.98-0.40*smoothstep(0.81,1.0,edge));
}
