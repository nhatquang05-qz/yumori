shader_type canvas_item;

// Continuous wind sway for 2D isometric trees, bamboo, bushes, and grass.
// Pinned at root (UV.y >= anchor_y) so trunks/bases never detach from the ground.

uniform float sim_time = 0.0;
uniform float wind_strength = 0.55;
uniform float sway_px = 6.0;
uniform float sway_freq = 1.45;
uniform float phase_offset = 0.0;
uniform float anchor_y = 0.92;
uniform float gust_detail = 0.35;

void vertex() {
	float height_factor = clamp((anchor_y - UV.y) / max(anchor_y, 0.01), 0.0, 1.0);
	float bend = height_factor * height_factor;
	float t = sim_time * sway_freq + phase_offset;
	float wave = sin(t) + gust_detail * sin(t * 2.13 + 0.7);
	VERTEX.x += wave * sway_px * wind_strength * bend;
	VERTEX.y += abs(wave) * sway_px * 0.12 * wind_strength * bend;
}
