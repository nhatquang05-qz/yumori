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
uniform float wind_strength : hint_range(0.0, 2.5) = 0.55;
uniform float wind_speed : hint_range(0.0, 3.5) = 0.45;
uniform float sway_amplitude : hint_range(0.0, 0.4) = 0.019;
uniform float flutter_amplitude : hint_range(0.0, 0.15) = 0.005;
uniform float random_phase = 0.0;
uniform float layer_phase_offset = 0.0;
uniform float layer_strength_scale : hint_range(0.0, 2.0) = 1.0;
uniform float root_anchor_uv_y : hint_range(0.0, 1.0) = 0.76;
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.42;
uniform vec3 tint_color : source_color = vec3(1.0, 1.0, 1.0);
#include "res://shaders/master_world/life_wind.gdshaderinc"
uniform float sim_time = 0.0;

void vertex() {
	if (wind_strength > 0.0001 && layer_strength_scale > 0.0001) {
		float w_weight = 0.0;
		float branch_phase = 0.0;
		float flutter_w = 0.0;

		if (use_wind_mask) {
			// Sample wind mask at vertex UV (UV.y=0 top, UV.y=1 bottom in Godot)
			vec3 m = textureLod(wind_mask_texture, UV, 0.0).rgb;
			w_weight = m.r * m.r;
			branch_phase = m.g * 2.2;
			flutter_w = m.b;
		} else {
			// Smooth cubic root-anchored height curve: trunk & roots stay virtually still, canopy tips sway gently
			float h = clamp((root_anchor_uv_y - UV.y) / max(root_anchor_uv_y, 0.05), 0.0, 1.0);
			w_weight = h * h * h;
			branch_phase = UV.x * 1.4;
			flutter_w = h * h * 0.55;
		}

		float eff_strength = wind_strength * layer_strength_scale;
		// Peaceful ~7-10s sway cycle (40% of previous speed, zero frantic gusts)
		float t = sim_time * (0.54 * max(wind_speed, 0.05)) + random_phase + layer_phase_offset;

		if (life_gain>=0.0) {
			t = life_phase(sim_time,MODEL_MATRIX[3].xz);
			eff_strength *= life_gain;
		}
		// 1. Gentle cohesive breeze sway (unified wind direction, soft secondary wave, no rubbery distortion)
		float sway_x = sin(t + branch_phase + UV.y * 0.65)
			+ 0.18 * sin(t * 1.55 + branch_phase - UV.x * 1.1);
		float sway_y = cos(t * 0.95 + branch_phase) * 0.16;

		// 2. Subtle leaf/blossom micro-breathing at canopy tips only
		float flutter_x = sin(t * 1.85 + UV.x * 4.5 + UV.y * 3.5) * flutter_w;
		float flutter_y = cos(t * 1.65 + UV.y * 4.0 - UV.x * 3.0) * flutter_w;

		VERTEX.x += (sway_x * sway_amplitude * w_weight + flutter_x * flutter_amplitude) * eff_strength;
		VERTEX.y += (sway_y * sway_amplitude * 0.35 * w_weight + flutter_y * flutter_amplitude * 0.5) * eff_strength;
		// Subtle depth breathing along local Z
		VERTEX.z += sin(t * 1.1 + branch_phase) * sway_amplitude * 0.14 * w_weight * eff_strength;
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
