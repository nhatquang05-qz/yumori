shader_type spatial;
render_mode depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Phase 2.7 Living Artwork — Multi-Layer Vegetation Deformation Shader (GL Compatibility / Android)
// Supports:
//  - Root anchoring (wind_weight == 0 at base)
//  - Wind weight mask (R=wind_weight, G=independent_branch_phase, B=canopy_secondary_flutter)
//  - Independent branch movement + canopy secondary motion
//  - Per-tree & per-layer random animation phase
//  - Exact original hand-painted artwork when wind_strength == 0.0

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D wind_mask_texture : hint_default_white, filter_linear, repeat_disable;
uniform bool use_wind_mask = true;
uniform float wind_strength : hint_range(0.0, 2.5) = 1.0;
uniform float wind_speed : hint_range(0.0, 3.5) = 1.0;
uniform float sway_amplitude : hint_range(0.0, 0.4) = 0.085;
uniform float flutter_amplitude : hint_range(0.0, 0.15) = 0.022;
uniform float random_phase = 0.0;
uniform float layer_phase_offset = 0.0;
uniform float layer_strength_scale : hint_range(0.0, 2.0) = 1.0;
uniform float root_anchor_uv_y : hint_range(0.0, 1.0) = 0.76;
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.42;
uniform vec3 tint_color : source_color = vec3(1.0, 1.0, 1.0);
uniform float sim_time = 0.0;

void vertex() {
	if (wind_strength > 0.0001 && layer_strength_scale > 0.0001) {
		float w_weight = 0.0;
		float branch_phase = 0.0;
		float flutter_w = 0.0;

		if (use_wind_mask) {
			// Sample wind mask at vertex UV (UV.y=0 top, UV.y=1 bottom in Godot)
			vec3 m = textureLod(wind_mask_texture, UV, 0.0).rgb;
			w_weight = m.r;
			branch_phase = m.g * 6.28318;
			flutter_w = m.b;
		} else {
			// Fallback root-anchored height curve for single-layer plants (Maple, Bamboo, Hydrangea)
			float h = clamp((root_anchor_uv_y - UV.y) / max(root_anchor_uv_y, 0.05), 0.0, 1.0);
			w_weight = h * h;
			branch_phase = UV.x * 4.2;
			flutter_w = h * h * 0.75;
		}

		float eff_strength = wind_strength * layer_strength_scale;
		float t = sim_time * (1.35 * max(wind_speed, 0.05)) + random_phase + layer_phase_offset;

		// 1. Primary independent branch sway (organic gust + wave, NEVER rigid whole-image rotation)
		float sway_x = sin(t + branch_phase + UV.y * 1.4)
			+ 0.35 * sin(t * 1.85 + branch_phase * 1.6 - UV.x * 2.5);
		float sway_y = cos(t * 1.15 + branch_phase * 1.2) * 0.28;

		// 2. Canopy secondary micro-flutter (delicate blossom/leaf breathing)
		float flutter_x = sin(t * 2.9 + UV.x * 9.0 + UV.y * 6.0) * flutter_w;
		float flutter_y = cos(t * 2.5 + UV.y * 8.5 - UV.x * 5.0) * flutter_w;

		VERTEX.x += (sway_x * sway_amplitude * w_weight + flutter_x * flutter_amplitude) * eff_strength;
		VERTEX.y += (sway_y * sway_amplitude * 0.45 * w_weight + flutter_y * flutter_amplitude * 0.7) * eff_strength;
		// Subtle depth breathing along local Z for lush 2.5D parallax
		VERTEX.z += sin(t * 1.5 + branch_phase) * sway_amplitude * 0.22 * w_weight * eff_strength;
	}
}

void fragment() {
	vec4 tex = texture(albedo_texture, UV);
	ALBEDO = tex.rgb * tint_color;
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	ROUGHNESS = 0.90;
	SPECULAR = 0.04;
}
