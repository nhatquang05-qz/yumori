shader_type canvas_item;

// Lightweight GL Compatibility water surface & waterfall shader for Yumori.
// Preserves exact silhouette/borders of transparent PNGs by masking UV distortion
// strictly to interior opaque pixels (zero edge warping or terrain bleeding).

uniform float wave_speed : hint_range(0.0, 5.0) = 1.4;
uniform float wave_strength : hint_range(0.0, 0.015) = 0.0028;
uniform float wave_frequency : hint_range(1.0, 40.0) = 18.0;
uniform float flow_speed : hint_range(-3.0, 3.0) = 0.0;
uniform float shimmer_strength : hint_range(0.0, 0.5) = 0.12;
uniform vec4 shimmer_color : source_color = vec4(1.0, 0.98, 0.92, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 orig = texture(TEXTURE, UV);
	if (orig.a < 0.01 || intensity <= 0.001) {
		COLOR = orig;
	} else {
		// Interior mask: 0 near transparent edges so lake/creek borders never deform.
		vec2 px = TEXTURE_PIXEL_SIZE * 3.0;
		float a_l = texture(TEXTURE, UV + vec2(-px.x, 0.0)).a;
		float a_r = texture(TEXTURE, UV + vec2(px.x, 0.0)).a;
		float a_u = texture(TEXTURE, UV + vec2(0.0, -px.y)).a;
		float a_d = texture(TEXTURE, UV + vec2(0.0, px.y)).a;
		float interior = smoothstep(0.85, 0.99, min(min(a_l, a_r), min(a_u, a_d)));

		float t = TIME * wave_speed;
		float ripple_x = sin(UV.y * wave_frequency + t) * wave_strength * interior * intensity;
		float ripple_y = cos(UV.x * (wave_frequency * 0.75) + t * 0.85) * (wave_strength * 0.65) * interior * intensity;

		vec2 sample_uv = clamp(UV + vec2(ripple_x, ripple_y), vec2(0.001), vec2(0.999));
		vec4 col = texture(TEXTURE, sample_uv);
		// Keep exact original alpha silhouette.
		col.a = orig.a;

		// Soft animated light shimmer (or continuous downward waterfall sheen when flow_speed != 0).
		float flow_phase = UV.y * 22.0 - TIME * (abs(flow_speed) > 0.01 ? flow_speed * 5.0 : wave_speed * 1.1);
		float sheen = sin(flow_phase + sin(UV.x * 14.0 + t * 0.6) * 1.5);
		sheen = smoothstep(0.55, 1.0, sheen) * shimmer_strength * interior * intensity;

		col.rgb = mix(col.rgb, shimmer_color.rgb, clamp(sheen, 0.0, 0.35));
		COLOR = col;
	}
}
