shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

// Yumori Concept A2 — Soft Living Watercolor Mountain Stream Shader.
// Replaces high-contrast scrolling ribbon streaks with calm, multi-layer,
// organic hand-painted watercolor flow, shallow-to-deep bank grading,
// subtle UV ripple distortion, and feathered translucent shoreline blending.

uniform sampler2D bed : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D glints : filter_linear_mipmap, repeat_enable;
uniform float night = 0.0;
uniform float sim_time = 0.0;
uniform float flow_speed = 0.88;
uniform float uv_length = 1.0;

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
	float t = sim_time * flow_speed;
	float edge_dist = min(UV.x, 1.0 - UV.x);

	// 1. Multi-scale organic flow distortion (eliminates rigid straight rails)
	float n_broad = vnoise(vec2(UV.x * 3.2, UV.y * 0.55 - t * 0.14));
	float n_mid = vnoise(vec2(UV.x * 6.8 + 1.7, UV.y * 1.15 - t * 0.22));
	float n_fine = vnoise(vec2(UV.x * 11.5 - 2.3, UV.y * 2.10 - t * 0.17));

	float warp_x = (n_broad - 0.5) * 0.09 + (n_mid - 0.5) * 0.045;
	float warp_y = (n_mid - 0.5) * 0.07 + sin(UV.x * 12.0 + t * 0.65) * 0.012;

	// 2. Hand-painted watercolor pigment base (tiled smoothly along stream length without stretching)
	vec2 bed_uv1 = mirror_uv(vec2(clamp(UV.x + warp_x * 0.65, 0.06, 0.94), UV.y * 0.16 - t * 0.018 + warp_y * 0.35));
	vec2 bed_uv2 = mirror_uv(vec2(clamp(1.0 - UV.x - warp_x * 0.45, 0.06, 0.94), UV.y * 0.27 - t * 0.032 - warp_y * 0.25));
	vec4 paint1 = texture(bed, bed_uv1);
	vec4 paint2 = texture(bed, bed_uv2);
	vec3 base_pigment = mix(paint1.rgb, paint2.rgb, 0.42);

	// 3. Calm shallow-bank to deeper-center watercolor color grading
	float depth_t = smoothstep(0.06, 0.40, edge_dist + (n_broad - 0.5) * 0.06);
	vec3 shallow_tint = vec3(0.56, 0.77, 0.70);
	vec3 deep_tint = vec3(0.30, 0.58, 0.56);
	vec3 water_col = mix(base_pigment, mix(shallow_tint, deep_tint, depth_t), 0.48);

	// 4. Two calm counter-scaled ripple/shimmer layers (soft watercolor glint, zero harsh ribbon streaks)
	vec2 g_uv1 = mirror_uv(vec2(UV.x * 1.25 + warp_x * 1.6, UV.y * 0.62 - t * 0.105 + warp_y * 0.9));
	vec2 g_uv2 = mirror_uv(vec2(UV.x * 2.10 - warp_x * 1.3 + 0.41, UV.y * 1.08 - t * 0.062 - warp_y * 0.8));
	float g1 = texture(glints, g_uv1).r;
	float g2 = texture(glints, g_uv2).r;
	float ripple_shimmer = smoothstep(0.28, 0.88, g1 * 0.54 + g2 * 0.46) * (0.35 + 0.65 * n_mid) * depth_t;
	water_col = mix(water_col, vec3(0.86, 0.95, 0.90), ripple_shimmer * 0.24);

	// 5. Restrained organic watercolor eddy foam strictly near shallow banks
	float bank_band = smoothstep(0.02, 0.08, edge_dist) * (1.0 - smoothstep(0.11, 0.21, edge_dist));
	float foam_mask = bank_band * smoothstep(0.56, 0.82, n_fine * 0.65 + n_mid * 0.35);
	water_col = mix(water_col, vec3(0.93, 0.96, 0.92), foam_mask * 0.28);

	// 6. Soft feathered watercolor shoreline translucency strictly inside the carved water bank
	float shore_feather = smoothstep(0.05, 0.21, edge_dist + (n_broad - 0.5) * 0.045);
	float body_alpha = mix(0.70, 0.90, depth_t);

	// V advances by 0.16 per metre from the falls. Fade below the east bridge.
	float upper = 1.0 - smoothstep(4.0, 4.85, UV.y);
	vec3 clear = mix(vec3(0.51,0.86,0.79), vec3(0.14,0.61,0.69), depth_t);
	clear += (base_pigment - vec3(0.38,0.65,0.55)) * 0.64;
	float streak = abs(sin(UV.x * 28.0 + n_mid * 8.0 + n_fine * 3.0 - t * 0.42));
	float flecks = (1.0 - smoothstep(0.04,0.21,streak)) * smoothstep(0.49,0.71,n_fine);
	float froth = max(foam_mask, bank_band * flecks);
	clear = mix(clear, vec3(0.94,1.0,0.98), clamp(froth + flecks * 0.53 + ripple_shimmer,0.0,0.92));
	clear *= mix(vec3(1.0), vec3(0.44,0.58,0.78), night);
	water_col = mix(water_col, clear, upper);
	shore_feather = mix(shore_feather, smoothstep(0.02,0.11,edge_dist), upper);
	body_alpha = mix(body_alpha, 0.92, upper);
	ALBEDO = water_col;
	ALPHA = clamp(shore_feather * body_alpha, 0.0, 0.92);
}
