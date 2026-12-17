shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Yumori Master World — Natural Hand-Painted Mountain Stream Shader (Reconstruction 03)
// Calm Japanese onsen valley river palette (zero neon turquoise), shallow-to-deep channel depth,
// stone-bank shoreline edge, directional current streaks, and soft waterfall/rock foam.

uniform float flow_speed : hint_range(0.0, 4.0) = 0.92;
uniform vec3 deep_color : source_color = vec3(0.16, 0.48, 0.57);
uniform vec3 shallow_color : source_color = vec3(0.34, 0.67, 0.72);
uniform vec3 pebble_tint : source_color = vec3(0.36, 0.52, 0.50);
uniform vec3 foam_color : source_color = vec3(0.93, 0.98, 0.99);
uniform float sim_time = 0.0;

void fragment() {
	float t = sim_time * flow_speed;
	float bank_dist = min(UV.x, 1.0 - UV.x);
	float edge_jitter = sin(UV.y * 19.0 + UV.x * 7.0) * 0.018;
	float bank_alpha = smoothstep(0.01, 0.11, bank_dist + edge_jitter);

	// Soft layered directional water ripples flowing downstream (+UV.y)
	float w1 = sin(UV.y * 28.0 - t * 2.8 + sin(UV.x * 10.0) * 1.1);
	float w2 = cos(UV.x * 18.0 + UV.y * 20.0 - t * 2.0);
	float caustic = pow(clamp(0.5 + 0.5 * (w1 * 0.58 + w2 * 0.42), 0.0, 1.0), 3.2);

	// Subtle white shoreline foam & gentle downstream current ribbons
	float edge_foam = smoothstep(0.17, 0.03, bank_dist) * (0.45 + 0.55 * sin(UV.y * 34.0 - t * 3.4));
	float streak = pow(clamp(sin(UV.x * 15.0 + sin(UV.y * 10.0 - t * 1.7)) * 0.5 + 0.5, 0.0, 1.0), 6.5)
		* (0.45 + 0.55 * sin(UV.y * 24.0 - t * 3.6));

	// Shallow translucent stone tint near banks transitioning into serene deep teal mid-channel
	vec3 shallow_mix = mix(pebble_tint, shallow_color, smoothstep(0.02, 0.18, bank_dist));
	vec3 base = mix(shallow_mix, deep_color, smoothstep(0.14, 0.44, bank_dist));
	vec3 col = mix(base, foam_color, clamp(caustic * 0.22 + edge_foam * 0.44 + streak * 0.22, 0.0, 0.76));

	ALBEDO = col;
	ALPHA = bank_alpha * 0.91;
	ROUGHNESS = 0.22;
	SPECULAR = 0.38;
}
