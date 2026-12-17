shader_type canvas_item;

// Lightweight GL Compatibility foliage sway shader for Yumori.
// Applied ONLY to trees, bamboo, and bushes (never buildings or characters).
// Bottom base (UV.y == 1.0) remains strictly anchored to ground contact.

uniform float wind_speed : hint_range(0.0, 5.0) = 1.35;
uniform float wind_strength : hint_range(0.0, 24.0) = 4.5;
uniform float phase_offset : hint_range(0.0, 6.283) = 0.0;
uniform float intensity : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	float height_factor = clamp(1.0 - UV.y, 0.0, 1.0);
	float sway_weight = height_factor * height_factor;
	float wave = sin(TIME * wind_speed + phase_offset + UV.x * 1.2)
		+ 0.35 * sin(TIME * (wind_speed * 1.9) + phase_offset * 1.7);
	VERTEX.x += wave * wind_strength * sway_weight * intensity;
}
