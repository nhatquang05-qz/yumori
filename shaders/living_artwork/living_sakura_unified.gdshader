shader_type spatial;
render_mode depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Hotfix — Unified Natural Wind Field for Sakura, Bamboo, and Purple Flower Bushes.
// Uses hardware Z-buffer ALPHA_SCISSOR_THRESHOLD (no blend_mix AABB-center sorting glitches!).
// Guarantees:
//  - Single unified deformation field shared identically by all layers of an object
//    (zero inter-layer slip, zero gaps, blossoms/leaves stay locked to branches/stalks).
//  - Root displacement strictly 0.0 below root_anchor_uv_y.
//  - Smooth monotonic cantilever bend from root to tip along shared global wind direction.
//  - Zero scale, squash, stretch, vertical floating, or Z-breathing.
//  - Exact original hand-painted artwork when wind_strength == 0.0.

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform float wind_strength : hint_range(0.0, 2.5) = 1.0;
uniform float wind_speed : hint_range(0.0, 3.0) = 1.0;
uniform float wind_dir_sign = 1.0;                                        // shared global wind direction sign
uniform float tree_height : hint_range(0.5, 12.0) = 4.0;
uniform float canopy_displacement_ratio : hint_range(0.0, 0.025) = 0.011; // 0.5-1.5% tree height
uniform float sway_period_sec : hint_range(4.0, 12.0) = 6.5;              // 5-8s calm natural period
uniform float random_phase = 0.0;                                         // per-object ONLY (identical across all layers)
uniform float horizontal_phase_lag : hint_range(0.0, 0.6) = 0.0;          // tiny bounded lag for bamboo clumps (0 for Sakura/Bush)
uniform float root_anchor_uv_y : hint_range(0.0, 1.0) = 0.76;
uniform float alpha_scissor : hint_range(0.1, 0.9) = 0.42;
uniform vec3 tint_color : source_color = vec3(1.0, 1.0, 1.0);
uniform float sim_time = 0.0;
uniform bool garden_wind = false;
uniform bool mirror_x = false;

void vertex() {
	if (wind_strength > 0.0001 && canopy_displacement_ratio > 0.00001) {
		// UV.y = 1.0 at bottom (ground/roots), UV.y = 0.0 at crown top.
		// Strictly 0.0 at and below root_anchor_uv_y -> root displacement is always 0.
		float h = clamp((root_anchor_uv_y - UV.y) / max(root_anchor_uv_y, 0.05), 0.0, 1.0);
		float bend = h * h;

		float omega = 6.2831853 / max(sway_period_sec, 1.0);
		float t = (garden_wind ? TIME : sim_time) * omega * max(wind_speed, 0.05) + random_phase + (UV.x - 0.5) * horizontal_phase_lag;

		// Gentle, slow, organic breeze along shared global wind direction
		float wave = sin(t) * 0.82 + sin(t * 0.58 + 1.15) * 0.18;

		float max_disp = tree_height * canopy_displacement_ratio * clamp(wind_strength, 0.0, 2.0);
		VERTEX.x += wave * max_disp * bend * wind_dir_sign;
	}
}

void fragment() {
	vec4 tex = texture(albedo_texture, mirror_x ? vec2(1.0 - UV.x, UV.y) : UV);
	ALBEDO = tex.rgb * tint_color;
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = 0.90;
	SPECULAR = 0.04;
}
