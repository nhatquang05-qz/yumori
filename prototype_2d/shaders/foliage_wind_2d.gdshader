shader_type canvas_item;

// Yumori D5.7.7 — Optimized Shared-Material 2D Wind Sway.
// Uses world position (MODEL_MATRIX[3].xy) for automatic per-sprite organic phase variation
// so dozens of trees/grass/lanterns share ONE ShaderMaterial and batch cleanly in GL Compatibility!

uniform float sim_time = 0.0;
uniform float wind_strength = 0.55;
uniform float sway_px = 5.5;
uniform float sway_freq = 1.40;
uniform float anchor_y = 0.92;
uniform float gust_detail = 0.35;
uniform float pivot_top = 0.0;

void vertex() {
	float h_bottom = clamp((anchor_y - UV.y) / max(anchor_y, 0.01), 0.0, 1.0);
	float h_top = clamp((UV.y - 0.10) / 0.90, 0.0, 1.0);
	float height_factor = mix(h_bottom, h_top, pivot_top);
	float bend = height_factor * height_factor;
	// Automatic per-object phase & subtle amplitude variation from world position (zero per-sprite material needed!)
	float pos_seed = MODEL_MATRIX[3].x * 0.017 + MODEL_MATRIX[3].y * 0.013;
	float amp_var = 0.85 + 0.30 * fract(sin(pos_seed * 12.9898) * 43758.5453);
	float t = sim_time * sway_freq + pos_seed;
	float wave = sin(t) + gust_detail * sin(t * 2.13 + 0.7);
	VERTEX.x += wave * sway_px * amp_var * wind_strength * bend;
	VERTEX.y += abs(wave) * sway_px * 0.10 * amp_var * wind_strength * bend;
}
