shader_type spatial;
render_mode depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Phase 2.7 Living Artwork — Continuous Water Ripple, Flow & Waterfall Shader
// Applies continuous motion strictly to hand-painted cyan/blue water pixels inside official
// artwork (env_water_creek, env_water_falls, env_water_koi, bld_hot_spring) while keeping
// surrounding rocks, wood roofs, moss, and flowers 100% crisp and unwarped.

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform bool waterfall_mode = false;
uniform float flow_speed : hint_range(0.0, 4.0) = 1.15;
uniform float ripple_strength : hint_range(0.0, 0.02) = 0.0042;
uniform float shimmer_strength : hint_range(0.0, 0.5) = 0.16;
uniform float water_mask_bias : hint_range(-0.1, 0.2) = 0.03;
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.42;
uniform float sim_time = 0.0;

float detect_water_mask(vec3 col, vec2 uv) {
	// Detect turquoise/aqua/blue water & bright waterfall foam while rejecting brown wood, green moss, pink petals
	float blue_dom = col.b - col.r;
	float cyan_dom = (col.g + col.b) * 0.5 - col.r;
	float aqua = smoothstep(water_mask_bias, water_mask_bias + 0.14, max(blue_dom, cyan_dom));
	// Also include bright white/pale-blue water foam inside central water band
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	float foam = smoothstep(0.76, 0.92, lum) * smoothstep(-0.04, 0.06, col.b - col.r);
	float mask = clamp(max(aqua, foam * 0.85), 0.0, 1.0);
	// Soft interior fade near texture borders so edges never clip
	float edge = smoothstep(0.02, 0.08, uv.x) * smoothstep(0.02, 0.08, 1.0 - uv.x)
		* smoothstep(0.02, 0.08, uv.y) * smoothstep(0.02, 0.08, 1.0 - uv.y);
	return mask * edge;
}

void fragment() {
	vec4 orig = texture(albedo_texture, UV);
	if (orig.a < alpha_cutoff) {
		discard;
	}

	float wmask = detect_water_mask(orig.rgb, UV);
	vec2 uv_anim = UV;
	float shimmer = 0.0;

	if (wmask > 0.01) {
		float t = sim_time * flow_speed;
		if (waterfall_mode) {
			// Continuous downward cascading waterfall ripples & foam streaks
			float cascade = sin(UV.y * 42.0 - t * 6.5 + sin(UV.x * 18.0) * 1.5);
			float mist_wave = cos(UV.x * 26.0 + UV.y * 20.0 - t * 4.8);
			uv_anim.x += mist_wave * ripple_strength * 0.75 * wmask;
			uv_anim.y += cascade * ripple_strength * 1.45 * wmask;
			shimmer = max(0.0, cascade * 0.6 + mist_wave * 0.4) * shimmer_strength * 1.35 * wmask;
		} else {
			// Gentle flowing creek / hot spring ripples & sunlight sparkle
			float r1 = sin(UV.x * 28.0 + UV.y * 18.0 - t * 2.6);
			float r2 = cos(UV.x * 19.0 - UV.y * 32.0 + t * 2.1);
			uv_anim.x += r1 * ripple_strength * wmask;
			uv_anim.y += r2 * ripple_strength * 0.85 * wmask;
			shimmer = pow(clamp(0.5 + 0.5 * (r1 * r2), 0.0, 1.0), 3.0) * shimmer_strength * wmask;
		}
	}

	vec4 sampled = texture(albedo_texture, uv_anim);
	// Preserve original alpha strictly so rock silhouettes never wobble
	vec3 final_col = mix(orig.rgb, sampled.rgb, wmask) + vec3(0.88, 0.97, 1.0) * shimmer;
	ALBEDO = clamp(final_col, vec3(0.0), vec3(1.0));
	ALPHA = orig.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	ROUGHNESS = mix(0.90, 0.24, wmask);
	SPECULAR = mix(0.05, 0.40, wmask);
}
