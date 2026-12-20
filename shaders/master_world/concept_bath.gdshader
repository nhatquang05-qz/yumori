shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D paint : source_color, filter_linear, repeat_disable;
uniform sampler2D surface_mask : filter_linear, repeat_disable;
#include "res://shaders/master_world/valley_water.gdshaderinc"
#include "res://shaders/master_world/life_water.gdshaderinc"
uniform float main_pool = 0.0;
uniform float sim_time = 0.0;

void fragment() {
	float wet = texture(surface_mask, UV).r;
	vec2 ripple = vec2(sin(UV.y * 54.0 + sim_time), cos(UV.x * 48.0 + sim_time * 1.2));
	vec3 mineral = texture(paint, UV + ripple * wet * 0.0025).rgb;
	vec3 water = mix(mineral, vec3(0.41,0.91,0.88), 0.46) + vec3(0.0,0.04,0.05);
	// The lamps flanking the bathhouse sit just above the far shore.
	vec2 reflection = vec2(abs(UV.x-0.5)-0.16,UV.y-0.5)*vec2(6.0,3.1);
	vec3 lit = valley_water(water,reflection,sim_time,1.0);
	ALBEDO = bath_light(lit,UV,sim_time,main_pool);
	ALBEDO = life_bath(ALBEDO,UV,wet,night);
	ALPHA = wet;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
}
