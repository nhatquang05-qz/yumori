shader_type canvas_item;

// Pure 2D canvas_item mountain river shader for Yumori Isometric 2D.
// UV.x = distance along river (meters), UV.y = 0.0 (left bank) .. 1.0 (right bank).
// Features flowing current, soft watercolor ripples, sky reflection, and bank foam.

uniform float sim_time = 0.0;
uniform float flow_speed = 0.88;
uniform float night_factor = 0.0;
uniform vec4 shallow_color : source_color = vec4(0.56, 0.78, 0.76, 0.86);
uniform vec4 deep_color : source_color = vec4(0.32, 0.59, 0.62, 0.94);
uniform vec4 foam_color : source_color = vec4(0.95, 0.97, 0.95, 0.78);
uniform vec4 glint_color : source_color = vec4(0.98, 0.97, 0.90, 0.55);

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

void fragment() {
	float bank_dist = min(UV.y, 1.0 - UV.y) * 2.0; // 0 at edge, 1 at center
	float edge_alpha = smoothstep(0.0, 0.14, bank_dist);

	float flow = sim_time * flow_speed;
	vec2 uv1 = vec2(UV.x * 0.42 - flow * 0.65, UV.y * 3.2);
	vec2 uv2 = vec2(UV.x * 0.78 - flow * 1.05, UV.y * 5.0 + 1.7);

	float n1 = vnoise(uv1);
	float n2 = vnoise(uv2);
	float ripple = n1 * 0.6 + n2 * 0.4;

	// Depth gradient from shallow banks to deeper channel center
	float depth_t = smoothstep(0.12, 0.72, bank_dist);
	vec3 col = mix(shallow_color.rgb, deep_color.rgb, depth_t);

	// Soft sky/canopy reflection streaks along current
	float streak = smoothstep(0.58, 0.86, ripple) * smoothstep(0.10, 0.45, bank_dist);
	col = mix(col, glint_color.rgb, streak * 0.36 * (1.0 - night_factor * 0.55));

	// Subtle secondary current highlight lines
	float line_wave = sin(UV.x * 2.2 - flow * 3.1 + UV.y * 6.0 + n1 * 2.4);
	float shimmer = smoothstep(0.76, 0.96, line_wave) * bank_dist;
	col += glint_color.rgb * shimmer * 0.16 * (1.0 - night_factor * 0.6);

	// Animated shoreline foam hugging both banks
	float foam_band = (1.0 - smoothstep(0.06, 0.28, bank_dist));
	float foam_mask = foam_band * smoothstep(0.32, 0.72, n2 + 0.18 * sin(UV.x * 3.5 - flow * 2.4));
	col = mix(col, foam_color.rgb, foam_mask * 0.72);

	// Gentle night tinting
	col = mix(col, col * vec3(0.42, 0.50, 0.68), night_factor * 0.75);

	float alpha = mix(shallow_color.a, deep_color.a, depth_t) * edge_alpha;
	COLOR = vec4(col, alpha);
}
