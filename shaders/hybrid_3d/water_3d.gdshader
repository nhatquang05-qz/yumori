shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Continuous stylized 3D water flow shader for Yumori Hybrid 3D (GL Compatibility safe).

uniform vec4 shallow_color : source_color = vec4(0.32, 0.78, 0.86, 0.86);
uniform vec4 deep_color : source_color = vec4(0.14, 0.52, 0.68, 0.94);
uniform vec4 foam_color : source_color = vec4(0.92, 0.98, 1.0, 1.0);
uniform vec2 flow_direction = vec2(0.0, 1.0);
uniform float flow_speed : hint_range(0.0, 3.0) = 0.45;
uniform float wave_scale : hint_range(1.0, 40.0) = 10.0;
uniform float wave_height : hint_range(0.0, 0.25) = 0.035;
uniform float shimmer_strength : hint_range(0.0, 1.0) = 0.22;

void vertex() {
	float t = TIME * flow_speed * 3.0;
	float w = sin(VERTEX.x * 2.2 + t) * cos(VERTEX.z * 2.0 - t * 0.8);
	VERTEX.y += w * wave_height;
}

void fragment() {
	vec2 flow_uv = UV * wave_scale + flow_direction * (TIME * flow_speed);
	float wave1 = sin(flow_uv.x * 2.4 + flow_uv.y * 3.1 + TIME * 1.6);
	float wave2 = cos(flow_uv.x * 1.9 - flow_uv.y * 2.7 - TIME * 1.2);
	float combined = (wave1 + wave2) * 0.25 + 0.5;

	vec3 base_col = mix(deep_color.rgb, shallow_color.rgb, combined);
	float highlight = smoothstep(0.76, 0.96, combined) * shimmer_strength;
	ALBEDO = mix(base_col, foam_color.rgb, highlight);
	ALPHA = mix(deep_color.a, shallow_color.a, combined);
	ROUGHNESS = 0.18;
	SPECULAR = 0.65;
}
