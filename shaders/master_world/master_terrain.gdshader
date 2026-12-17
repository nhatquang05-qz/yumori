shader_type spatial;
render_mode depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Yumori Master World — Reconstructed Multi-Surface Hand-Painted Valley Terrain Shader
// Blends woodland moss/grass, flagstone resort walkways/plazas, warm wood/gravel pads,
// wet stone/pebble river embankments, and grounding contact AO from a unified single-source layout mask.

uniform sampler2D woodland_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_ochre_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D layout_mask : filter_linear, repeat_disable; // R=stone path/plaza, G=wood/gravel pad, B=riverbank earth/pebbles, A=ground AO
uniform float mask_world_extent = 44.0; // half-size of 88x88 terrain
uniform float world_uv_scale = 0.085;
uniform float wind_strength : hint_range(0.0, 2.0) = 1.0;
uniform float sim_time = 0.0;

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

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

// Organic hand-painted Japanese garden stepping stones & warm mossy gravel (Voronoi cobbles, zero brick grid!)
vec3 sample_flagstone(vec2 wp, vec3 moss_col) {
	vec2 p = wp * 0.92;
	vec2 ip = floor(p);
	vec2 fp = fract(p);

	float md1 = 8.0;
	float md2 = 8.0;
	vec2 best_id = vec2(0.0);

	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = 0.18 + 0.64 * hash22(ip + g);
			vec2 diff = g + o - fp;
			float d = length(diff);
			if (d < md1) {
				md2 = md1;
				md1 = d;
				best_id = ip + g;
			} else if (d < md2) {
				md2 = d;
			}
		}
	}

	// Organic rounded stone edge & soft warm mossy gravel gap between stones
	float edge_gap = md2 - md1;
	float stone_mask = smoothstep(0.035, 0.095, edge_gap);
	float rnd = hash21(best_id);
	float grain = vnoise(wp * 4.4);
	float macro_var = vnoise(wp * 0.65);

	// Warm hand-painted Japanese granite / sandstone tones matching the painted buildings
	vec3 warm_stone = mix(vec3(0.71, 0.66, 0.57), vec3(0.79, 0.74, 0.64), rnd);
	warm_stone *= 0.92 + grain * 0.14;
	warm_stone *= 0.95 + (macro_var - 0.5) * 0.10;
	// Soft inner pillow highlight on each rounded stone
	float dome = smoothstep(0.45, 0.08, md1) * 0.045;
	warm_stone += vec3(dome);

	// Soft warm sandy-moss crevice fill (subtle cozy contrast, no harsh geometric grid!)
	vec3 crevice_col = mix(vec3(0.56, 0.51, 0.41), moss_col * 0.88, 0.24);
	return mix(crevice_col, warm_stone, stone_mask);
}

// Warm cedar wood deck & raked gravel foundation for dining/building terraces
vec3 sample_terrace_pad(vec2 wp) {
	vec2 r = vec2(wp.x * 0.7071 - wp.y * 0.7071, wp.x * 0.7071 + wp.y * 0.7071);
	float plank = fract(r.y * 2.2);
	float seam = 1.0 - smoothstep(0.03, 0.08, min(plank, 1.0 - plank));
	float grain = vnoise(vec2(r.x * 1.8, r.y * 9.0));
	vec3 wood = mix(vec3(0.58, 0.44, 0.30), vec3(0.66, 0.52, 0.36), grain);
	return mix(wood, vec3(0.34, 0.24, 0.16), seam * 0.65);
}

// Wet mossy riverbank pebbles & rich dark earth transitioning cleanly into the stream
vec3 sample_riverbank(vec2 wp, vec3 grass_col) {
	float n1 = vnoise(wp * 2.6);
	float n2 = vnoise(wp * 7.5 + vec2(4.2, -3.1));
	float pebble = smoothstep(0.45, 0.72, n2);
	vec3 wet_earth = vec3(0.32, 0.29, 0.22);
	vec3 river_stone = vec3(0.48, 0.49, 0.45) * (0.86 + n1 * 0.26);
	vec3 bank = mix(wet_earth, river_stone, pebble * 0.72);
	return mix(bank, grass_col * 0.68, smoothstep(0.65, 0.92, n1) * 0.35);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	vec2 uv_a = wp * world_uv_scale;
	vec2 uv_b = vec2(wp.x * 0.72 - wp.y * 0.69, wp.x * 0.69 + wp.y * 0.72) * (world_uv_scale * 0.63);

	float n_macro = vnoise(wp * 0.075);
	float n_mid = vnoise(wp * 0.24 + vec2(3.7, -2.1));
	float n_edge = vnoise(wp * 1.35);
	float detail_mix = smoothstep(0.25, 0.75, n_mid);

	float wave = sin(wp.x * 0.45 + wp.y * 0.35 - sim_time * 1.1) * 0.5 + 0.5;
	vec2 sway = vec2(0.0018, 0.0010) * sin(wp.x * 1.8 + wp.y * 1.4 - sim_time * 1.6) * clamp(wind_strength, 0.0, 1.5);

	vec3 jade = mix(texture(woodland_texture, uv_a + sway).rgb, texture(woodland_texture, uv_b - sway * 0.5).rgb, detail_mix * 0.48);
	vec3 ochre = mix(texture(moss_ochre_texture, uv_a * 0.92).rgb, texture(moss_ochre_texture, uv_b * 1.08).rgb, detail_mix * 0.45);

	// Natural valley floor: richer woodland moss on outer hills, softer moss-ochre inside valley
	float center_dist = length(wp * vec2(0.85, 0.95));
	float valley_mask = 1.0 - smoothstep(8.5, 22.5, center_dist + (n_macro - 0.5) * 6.5);
	float ochre_w = clamp(valley_mask * 0.68 + (n_macro - 0.38) * 0.30, 0.0, 0.80);
	vec3 grass_col = mix(jade * 0.88, ochre * 0.94, ochre_w);
	grass_col *= 0.97 + (wave - 0.5) * 0.028 * clamp(wind_strength, 0.0, 1.5);

	// Sample single-source world layout mask
	vec2 mask_uv = (wp / (mask_world_extent * 2.0)) + vec2(0.5);
	vec4 m = texture(layout_mask, clamp(mask_uv, vec2(0.002), vec2(0.998)));

	// Organic broken edges using mid/high frequency noise so paths & banks never look like harsh geometric lines
	float path_w = smoothstep(0.26, 0.62, m.r + (n_edge - 0.5) * 0.16);
	float pad_w = smoothstep(0.28, 0.65, m.g + (n_edge - 0.5) * 0.10);
	float bank_w = smoothstep(0.18, 0.58, m.b + (n_edge - 0.5) * 0.18);
	float ao_darken = 1.0 - clamp(m.a, 0.0, 1.0) * 0.32;

	// Warm dirt border halo framing every flagstone path
	float dirt_border = smoothstep(0.08, 0.34, m.r + (n_edge - 0.5) * 0.14) * (1.0 - path_w);
	vec3 dirt_col = vec3(0.48, 0.41, 0.31) * (0.92 + n_mid * 0.16);

	vec3 col = mix(grass_col, dirt_col, dirt_border * 0.72);
	col = mix(col, sample_flagstone(wp, jade), path_w * 0.94);
	col = mix(col, sample_terrace_pad(wp), pad_w * 0.92);
	col = mix(col, sample_riverbank(wp, jade), bank_w * 0.95);
	col *= ao_darken;

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = mix(0.94, 0.80, bank_w * 0.5 + path_w * 0.25);
	SPECULAR = mix(0.03, 0.12, bank_w);
}
