shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

// Yumori Concept A2 — Soft Living Watercolor Mountain Stream Shader.
// Replaces high-contrast scrolling ribbon streaks with calm, multi-layer,
// organic hand-painted watercolor flow, shallow-to-deep bank grading,
// subtle UV ripple distortion, and feathered translucent shoreline blending.

uniform sampler2D bed : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D glints : filter_linear_mipmap, repeat_enable;
#include "res://shaders/master_world/valley_water.gdshaderinc"
#include "res://shaders/master_world/life_foam.gdshaderinc"
uniform bool fallback_petals = false;
uniform bool extra_foam = false;
uniform int detail_level = 2;
uniform vec4 eddy_a = vec4(1000.0);
uniform vec4 eddy_b = vec4(1000.0);
uniform float sim_time = 0.0;
uniform float flow_speed = 0.88;
uniform vec3 shallow : source_color = vec3(0.522,0.871,0.816);
uniform vec3 current_color : source_color = vec3(0.220,0.725,0.745);
uniform vec3 deep : source_color = vec3(0.145,0.549,0.608);
uniform vec3 foam : source_color = vec3(1.0,0.984,0.918);
uniform vec4 impacts = vec4(1000.0);
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

vec2 mirror_uv(vec2 uv) {
	return 1.0 - abs(mod(uv, 2.0) - 1.0);
}

void fragment() {
	float time = sim_time * flow_speed;
	float phase = UV2.x - time;
	float speed = smoothstep(0.55,1.3,UV2.y);
	float edge = min(UV.x,1.0-UV.x);
	float broad = vnoise(vec2(UV.x*3.0, phase*0.36));
	float fine = vnoise(vec2(UV.x*12.0, phase*1.36));
	float x = UV.x + (broad-0.5)*0.095 + (fine-0.5)*0.028;
	float depth = smoothstep(0.03,0.49,edge + (broad-0.5)*0.1);
	vec3 pigment = texture(bed,mirror_uv(world_xz*0.26)).rgb;
	vec3 water = mix(shallow,current_color,smoothstep(0.0,0.6,depth));
	water = mix(water,deep,depth*(0.81-speed*0.37));
	water = mix(water,pigment,0.12+0.42*(1.0-smoothstep(0.02,0.19,edge)));

	float g1 = texture(glints,mirror_uv(vec2(x*1.8,phase*0.14))).r;
	float highlights = g1*0.45;
	if (detail_level > 0) {
		float g2 = texture(glints,mirror_uv(vec2(2.7*x+0.3,(UV2.x-time*0.72)*0.24))).r;
		float streak = 1.0-smoothstep(0.04,0.21,abs(sin(32.0*x+fine*2.2)));
		highlights = smoothstep(0.51,0.76,fine)*streak + g1*g2*1.7;
	}
	float froth = (0.40+0.66*speed)*(highlights+smoothstep(0.42,0.82,g1)*0.32);
	froth += (1.0-smoothstep(0.06,0.18,edge))*smoothstep(0.53,0.89,fine);
	float radius = min(distance(world_xz,impacts.xy),distance(world_xz,impacts.zw));
	float ring = abs(fract(radius*1.65-time*0.86)-0.5);
	froth += (1.0-smoothstep(0.3,1.4,radius))*(1.0-smoothstep(0.0,0.1,ring))*0.78;
	if (detail_level > 0) {
		vec2 eddy = vec2((UV.x-0.64)*3.0,mod(UV.y*6.25,3.0)-1.5);
		float whirl = length(eddy)+0.045*sin(atan(eddy.y,eddy.x)*2.0-time*2.0);
		froth += (1.0-speed)*0.32*(1.0-smoothstep(0.0,0.045,abs(whirl-0.34)))*broad;
	}
	if (extra_foam) {
		vec2 a = world_xz-eddy_a.xy;
		vec2 b = world_xz-eddy_b.xy;
		if (dot(a,a)<1.0) froth += 0.32*life_eddy(a,eddy_a.zw,time,0.17);
		if (dot(b,b)<1.0) froth += 0.32*life_eddy(b,eddy_b.zw,time,0.72);
	}
	water = mix(water,foam,min(0.9,froth));
	if (fallback_petals) {
		// A short lived petal in each twelve-second stretch of travel time.
		float cell = floor(phase/12.0);
		vec2 petal = vec2((UV.x-0.3-0.4*hash21(vec2(cell,2.0)))*3.0,mod(phase,12.0)-6.0);
		float fade = smoothstep(0.0,0.22,sin(time*0.7+cell))*smoothstep(0.0,0.2,UV.y);
		water = mix(water,vec3(1.0,0.71,0.76),fade*(1.0-smoothstep(0.04,0.075,length(petal*vec2(1.5,1.0)))));
	}
	// Break up reflections along the current instead of repeating across the river.
	float reflection = broad*0.045 + fine*0.025;
	ALBEDO = valley_water(water,vec2(x-0.37,reflection),sim_time,0.14+0.16*fine);
	ALPHA = smoothstep(0.0,0.085,edge)*0.93;
}
