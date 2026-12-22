shader_type canvas_item;

// Yumori D5.7.8.1 — Exact 2D canvas_item port of shaders/master_world/concept_tub_water.gdshader.
//   layer_mode == 0 (Back + Water): Back wooden wall & bright warm turquoise animated interior water.
//   layer_mode == 1 (Front Rim):    Front wooden rim & lower exterior cedar staves ONLY (occludes bather).

uniform sampler2D water_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float sim_time = 0.0;
uniform float night_factor = 0.0;
uniform int layer_mode = 0;

// Measured inner opening ellipse of assets/concept_a/building/private_tub.png (512x512)
uniform vec2 opening_center = vec2(0.500, 0.3895);
uniform vec2 opening_radii = vec2(0.390, 0.181);

// Water surface ellipse tucked naturally below the upper back rim, meeting front inner lip
uniform vec2 water_center = vec2(0.500, 0.440);
uniform vec2 water_radii = vec2(0.398, 0.162);

vec3 valley_water_2d(vec3 pigment, vec2 p, float t, float intensity, float night) {
	vec3 water = pigment * mix(vec3(1.0), vec3(0.46, 0.68, 0.86), night);
	water += vec3(0.045, 0.03, 0.073) * night;
	float wave = sin(p.y * 32.0 + 1.9 * sin(p.x * 7.0 + t * 0.88) - t * 1.53);
	float breaks = sin(p.y * 9.0 + p.x * 3.0 + 0.73 * t);
	float sparkle = smoothstep(0.71, 0.99, wave) * smoothstep(-0.1, 0.95, breaks);
	float stripe = 1.0 - smoothstep(0.045, 0.53, abs(p.x + 0.095 * breaks));
	vec3 reflected = vec3(0.76, 0.93, 1.0);
	float sky = (0.09 * night) * (0.68 + 0.32 * wave);
	water = mix(water, reflected, sky + sparkle * 0.20 * intensity);
	return mix(water, vec3(1.0, 0.78, 0.40), stripe * night * (0.12 + sparkle * 0.62 + 0.08 * wave) * intensity);
}

void fragment() {
	vec2 uv = UV;
	vec4 tub = texture(TEXTURE, uv);
	if (tub.a < 0.35) {
		discard;
	}

	vec2 d_open = (uv - opening_center) / opening_radii;
	float open_dist = dot(d_open, d_open);
	float inside_opening = 1.0 - smoothstep(0.95, 1.00, open_dist);

	float dx_clamped = clamp(abs(d_open.x), 0.0, 1.0);
	float front_lip_y = opening_center.y + opening_radii.y * sqrt(max(0.0, 1.0 - dx_clamped * dx_clamped));
	bool is_front_rim_or_stave = (uv.y >= front_lip_y - 0.014) && (inside_opening < 0.5 || uv.y >= front_lip_y - 0.004);

	vec3 wood_lit = tub.rgb * mix(vec3(1.0), vec3(0.72, 0.70, 0.78), night_factor);

	if (layer_mode == 1) {
		if (!is_front_rim_or_stave) {
			discard;
		}
		COLOR = vec4(wood_lit, tub.a) * COLOR;
	} else {
		// Discard lower front staves in back pass so only TubFrontRim renders them (zero double-rim!)
		if (uv.y > front_lip_y + 0.015) {
			discard;
		}
		vec2 d_water = (uv - water_center) / water_radii;
		float water_dist = dot(d_water, d_water);
		float inside_water = 1.0 - smoothstep(0.92, 1.00, water_dist);
		float fill_mask = inside_opening * inside_water;

		vec2 local_w = (uv - water_center) / (water_radii * 2.0) + vec2(0.5);
		vec2 w_uv = vec2(
			mix(0.26, 0.74, clamp(local_w.x, 0.0, 1.0)),
			mix(0.36, 0.70, clamp(local_w.y, 0.0, 1.0))
		);
		vec2 ripple = vec2(
			sin(uv.y * 52.0 + sim_time * 1.35) * 0.0038,
			cos(uv.x * 44.0 + sim_time * 1.05) * 0.0028
		);
		vec3 water_tex_rgb = texture(water_tex, w_uv + ripple).rgb;

		float ring = sin(sqrt(max(water_dist, 0.001)) * 18.0 - sim_time * 1.55) * 0.5 + 0.5;
		vec3 shallow_turq = vec3(0.46, 0.91, 0.92);
		vec3 deep_turq = vec3(0.22, 0.78, 0.85);
		vec3 base_turq = mix(deep_turq, shallow_turq, smoothstep(0.0, 0.9, water_dist));
		vec3 water_rgb = mix(base_turq, water_tex_rgb * vec3(0.75, 1.18, 1.25), 0.22);
		water_rgb = mix(water_rgb, vec3(0.96, 1.00, 1.00), ring * 0.24 * (1.0 - water_dist * 0.5));

		float meniscus = smoothstep(0.76, 0.96, water_dist) * fill_mask;
		vec3 submerged_wood = tub.rgb * vec3(0.68, 0.88, 0.90);
		vec3 blended_water = mix(submerged_wood, water_rgb, 0.95);
		blended_water = mix(blended_water, vec3(0.92, 0.99, 1.00), meniscus * 0.38);
		blended_water = valley_water_2d(blended_water, d_water * vec2(1.42, 0.7), sim_time, 0.85, night_factor);

		vec3 final_rgb = mix(wood_lit, blended_water, fill_mask);
		COLOR = vec4(final_rgb, tub.a) * COLOR;
	}
}
