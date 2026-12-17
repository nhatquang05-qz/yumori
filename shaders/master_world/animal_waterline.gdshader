shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Living Onsen Bathing Waterline Shader (Reconstruction 04)
// Masks the lower ~28% of a bathing animal's sprite beneath an animated warm hot-spring waterline
// with a delicate white water-collar shimmer so animals genuinely soak IN water instead of standing ON it.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float clip_bottom_ratio : hint_range(0.0, 0.6) = 0.28;
uniform bool flip_h = false;

void fragment() {
	vec2 uv = UV;
	if (flip_h) {
		uv.x = 1.0 - uv.x;
	}
	vec4 col = texture(albedo_tex, uv);
	if (col.a < 0.42) {
		discard;
	}

	// UV.y = 0 at top of sprite, 1 at bottom feet. Waterline sits near (1.0 - clip_bottom_ratio).
	float wave = sin(uv.x * 16.0 + TIME * 2.8) * 0.012 + cos(uv.x * 9.0 - TIME * 1.9) * 0.008;
	float waterline_v = (1.0 - clip_bottom_ratio) + wave;

	if (UV.y > waterline_v + 0.025) {
		discard;
	}

	// Soft white-aqua water collar right along the submerged waterline edge
	float collar = smoothstep(waterline_v - 0.045, waterline_v + 0.015, UV.y);
	vec3 final_col = mix(col.rgb, vec3(0.84, 0.96, 0.98), collar * 0.72);
	ALBEDO = final_col;
	ALPHA = col.a * (1.0 - smoothstep(waterline_v, waterline_v + 0.025, UV.y));
	ROUGHNESS = 0.85;
	SPECULAR = 0.06;
}
