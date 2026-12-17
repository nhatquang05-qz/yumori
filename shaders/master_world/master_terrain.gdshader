shader_type spatial;
render_mode depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Yumori Master World — Seamless Multi-Biome Hand-Painted Terrain Shader
// Blends official cool jade woodland floor + warm moss/ochre ground + warm stone courtyard paths
// with zero obvious tiling pattern and subtle organic wind rustle.

uniform sampler2D woodland_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_ochre_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float world_uv_scale = 0.085;
uniform float wind_strength : hint_range(0.0, 2.0) = 1.0;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	// Anti-tiling dual-scale UV sampling (eliminates visible repeating grid)
	vec2 uv_a = wp * world_uv_scale;
	vec2 uv_b = vec2(wp.x * 0.72 - wp.y * 0.69, wp.x * 0.69 + wp.y * 0.72) * (world_uv_scale * 0.63);

	float n_macro = vnoise(wp * 0.075);
	float n_mid = vnoise(wp * 0.21 + vec2(3.7, -2.1));
	float detail_mix = smoothstep(0.25, 0.75, n_mid);

	// Subtle breeze shimmer across woodland grass
	float wave = sin(wp.x * 0.45 + wp.y * 0.35 - TIME * 1.1) * 0.5 + 0.5;
	vec2 sway = vec2(0.0022, 0.0012) * sin(wp.x * 1.8 + wp.y * 1.4 - TIME * 1.7) * clamp(wind_strength, 0.0, 1.5);

	vec3 jade_a = texture(woodland_texture, uv_a + sway).rgb;
	vec3 jade_b = texture(woodland_texture, uv_b - sway * 0.5).rgb;
	vec3 jade = mix(jade_a, jade_b, detail_mix * 0.48);

	vec3 ochre_a = texture(moss_ochre_texture, uv_a * 0.92).rgb;
	vec3 ochre_b = texture(moss_ochre_texture, uv_b * 1.08).rgb;
	vec3 ochre = mix(ochre_a, ochre_b, detail_mix * 0.45);

	// Blend jade woodland outer slopes with warm moss-ochre central courtyard & walkable terraces
	float center_dist = length(wp * vec2(0.85, 0.95));
	float courtyard_mask = 1.0 - smoothstep(7.5, 21.0, center_dist + (n_macro - 0.5) * 7.0);
	float elevation_jade = smoothstep(0.4, 2.2, v_world_pos.y);
	float ochre_weight = clamp(courtyard_mask * 0.78 + (n_macro - 0.35) * 0.35 - elevation_jade * 0.45, 0.0, 0.88);

	vec3 col = mix(jade, ochre, ochre_weight);
	col *= 0.96 + (wave - 0.5) * 0.035 * clamp(wind_strength, 0.0, 1.5);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.94;
	SPECULAR = 0.03;
}
