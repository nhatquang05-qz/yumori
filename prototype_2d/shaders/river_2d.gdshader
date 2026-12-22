shader_type canvas_item;

// Yumori D5.7.7 — Optimized Pastel Turquoise Mountain Stream (2-noise ALU fast path).
// UV.x = distance along river curve (meters), UV.y = 0.0 (left bank) .. 1.0 (right bank).

uniform float sim_time = 0.0;
uniform float flow_speed = 0.88;
uniform float night_factor = 0.0;

uniform vec4 shallow_color : source_color = vec4(0.54, 0.84, 0.82, 0.86);
uniform vec4 mid_color : source_color = vec4(0.36, 0.74, 0.78, 0.94);
uniform vec4 deep_color : source_color = vec4(0.24, 0.62, 0.70, 0.97);
uniform vec4 foam_color : source_color = vec4(0.96, 0.99, 0.98, 0.84);
uniform vec4 glint_color : source_color = vec4(0.94, 0.99, 1.00, 0.72);

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void fragment() {
	float bank_dist = min(UV.y, 1.0 - UV.y) * 2.0;
	float edge_alpha = smoothstep(0.01, 0.13, bank_dist);

	float flow = sim_time * flow_speed * mix(0.70, 1.12, smoothstep(0.0, 0.65, bank_dist));

	// Shallow -> Mid -> Deep pastel turquoise gradient
	vec3 col = mix(shallow_color.rgb, mid_color.rgb, smoothstep(0.06, 0.42, bank_dist));
	col = mix(col, deep_color.rgb, smoothstep(0.42, 0.88, bank_dist));

	// Only 2 lightweight vnoise lookups per pixel!
	float sway_y = UV.y + sin(UV.x * 0.85 - flow * 0.9) * 0.025;
	float n_a = vnoise(vec2(UV.x * 0.72 - flow * 1.15, sway_y * 16.0));
	float n_b = vnoise(vec2(UV.x * 1.45 - flow * 1.75, sway_y * 22.0 + 3.1));

	// Fine longitudinal current streaks
	float line_a = smoothstep(0.74, 0.90, n_a) * smoothstep(0.08, 0.25, bank_dist);
	float line_b = smoothstep(0.79, 0.94, n_b) * smoothstep(0.14, 0.35, bank_dist);
	float current_lines = clamp(line_a * 0.42 + line_b * 0.34, 0.0, 0.65);
	col = mix(col, glint_color.rgb, current_lines * (1.0 - night_factor * 0.52));

	// Subtle darker current troughs
	float trough = smoothstep(0.32, 0.12, n_a) * smoothstep(0.20, 0.60, bank_dist);
	col = mix(col, deep_color.rgb * 0.84, trough * 0.24);

	// Sunlit sparkles derived from n_a * n_b (zero extra noise call!)
	float sparkle = smoothstep(0.76, 0.92, n_a * n_b * 1.15) * smoothstep(0.18, 0.50, bank_dist);
	col += vec3(0.95, 0.99, 0.96) * sparkle * 0.40 * (1.0 - night_factor * 0.78);

	// Crisp broken shoreline foam derived from n_b (zero extra noise call!)
	float foam_zone = 1.0 - smoothstep(0.04, 0.21, bank_dist);
	float foam_wisp = foam_zone * smoothstep(0.44, 0.76, n_b);
	col = mix(col, foam_color.rgb, foam_wisp * 0.78 * (1.0 - night_factor * 0.35));

	// Calm night moonlit tint
	col = mix(col, col * vec3(0.36, 0.48, 0.66), night_factor * 0.78);

	float alpha = mix(shallow_color.a, deep_color.a, smoothstep(0.08, 0.55, bank_dist)) * edge_alpha;
	COLOR = vec4(col, alpha);
}
