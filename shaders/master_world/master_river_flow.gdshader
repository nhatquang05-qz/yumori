shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Yumori Master World — Continuous Flowing Mountain River Shader (Android GL Compatibility)
// Hand-painted turquoise mountain stream with directional flow, shoreline foam, and sunlit ripples.

uniform float flow_speed : hint_range(0.0, 4.0) = 1.15;
uniform vec3 deep_color : source_color = vec3(0.11, 0.52, 0.68);
uniform vec3 shallow_color : source_color = vec3(0.28, 0.78, 0.86);
uniform vec3 foam_color : source_color = vec3(0.92, 0.98, 1.0);

void fragment() {
	float t = TIME * flow_speed;
	// UV.y flows downstream from 0 (North waterfall) to 1 (South/Southeast pond)
	// UV.x spans across river width from 0 (left bank) to 1 (right bank)
	float bank_dist = min(UV.x, 1.0 - UV.x);
	float bank_alpha = smoothstep(0.0, 0.14, bank_dist);

	float w1 = sin(UV.y * 38.0 - t * 3.4 + sin(UV.x * 12.0) * 1.4);
	float w2 = cos(UV.x * 22.0 + UV.y * 26.0 - t * 2.5);
	float caustic = pow(clamp(0.5 + 0.5 * (w1 * 0.6 + w2 * 0.4), 0.0, 1.0), 2.8);

	// Shoreline white foam & current streaks
	float edge_foam = smoothstep(0.24, 0.05, bank_dist) * (0.55 + 0.45 * sin(UV.y * 46.0 - t * 4.2));
	float streak = pow(clamp(sin(UV.x * 18.0 + sin(UV.y * 12.0 - t * 2.0)) * 0.5 + 0.5, 0.0, 1.0), 6.0)
		* (0.5 + 0.5 * sin(UV.y * 30.0 - t * 4.5));

	vec3 base = mix(shallow_color, deep_color, smoothstep(0.08, 0.42, bank_dist));
	vec3 col = mix(base, foam_color, clamp(caustic * 0.28 + edge_foam * 0.52 + streak * 0.22, 0.0, 0.85));

	ALBEDO = col;
	ALPHA = bank_alpha * 0.94;
	ROUGHNESS = 0.20;
	SPECULAR = 0.48;
}
