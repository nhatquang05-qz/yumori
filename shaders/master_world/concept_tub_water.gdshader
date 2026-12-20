shader_type spatial;
render_mode unshaded, cull_disabled;

// Yumori Concept A2 — 2-Layer Composite Water Container Shader (Private Bamboo Bath).
//   layer_mode == 0 (Back + Water): Renders back wooden wall & animated interior hot-spring water.
//   layer_mode == 1 (Front Rim):    Renders ONLY the front wooden rim & lower exterior cedar staves
//                                   in front of the bathing animal so guests appear truly immersed!

uniform sampler2D tub_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D water_tex : source_color, filter_linear_mipmap, repeat_disable;
// Front pass only. Project the same water over the submerged part of a full-body VIP.
uniform vec2 vip_center = vec2(0.0);
uniform vec2 front_to_back_uv = vec2(0.0);
#include "res://shaders/master_world/valley_water.gdshaderinc"
uniform float sim_time = 0.0;
uniform int layer_mode = 0; // 0 = back+water, 1 = front rim & staves only

// Measured inner opening ellipse of assets/concept_a/building/private_tub.png (512x512):
// Back inner rim top v=0.207, front inner rim lip v=0.572, inner horizontal span u=0.109..0.891
uniform vec2 opening_center = vec2(0.500, 0.3895);
uniform vec2 opening_radii = vec2(0.390, 0.181);

// Water surface ellipse tucked naturally below the upper back rim, meeting front inner lip
uniform vec2 water_center = vec2(0.500, 0.440);
uniform vec2 water_radii = vec2(0.398, 0.162);

void fragment() {
	vec2 uv = UV;
	vec2 front = (UV - opening_center) / opening_radii;
	bool vip_water = layer_mode == 1 && vip_center.y > 0.0 && dot(front, front) < 0.95;
	float edge = 0.0;
	if (vip_water) {
		uv += front_to_back_uv;
		vec2 delta = uv - vip_center;
		edge = delta.y - 0.015 * (1.0 - smoothstep(0.0, 0.16, abs(delta.x)));
		if (edge < 0.0 || abs(delta.x) > 0.19) {
			discard;
		}
	}
	vec4 tub = texture(tub_tex, uv);
	if (tub.a < 0.35) {
		discard;
	}

	// Exact interior opening ellipse distance
	vec2 d_open = (uv - opening_center) / opening_radii;
	float open_dist = dot(d_open, d_open);
	float inside_opening = 1.0 - smoothstep(0.95, 1.00, open_dist);

	// Front inner rim arc Y(u): everything BELOW this curve is front cedar rim & exterior staves!
	float dx_clamped = clamp(abs(d_open.x), 0.0, 1.0);
	float front_lip_y = opening_center.y + opening_radii.y * sqrt(max(0.0, 1.0 - dx_clamped * dx_clamped));
	bool is_front_rim_or_stave = (UV.y >= front_lip_y - 0.014) && (inside_opening < 0.5 || UV.y >= front_lip_y - 0.004);

	if (layer_mode == 1 && !vip_water) {
		// Front occluder pass: draw ONLY the front cedar rim & exterior wooden staves!
		if (!is_front_rim_or_stave) {
			discard;
		}
		ALBEDO = tub.rgb * mix(vec3(1.0),vec3(0.72,0.70,0.78),night);
		ALPHA = tub.a;
	} else {
		// Back + interior water pass
		vec2 d_water = (uv - water_center) / water_radii;
		float water_dist = dot(d_water, d_water);
		float inside_water = 1.0 - smoothstep(0.93, 1.00, water_dist);
		float fill_mask = inside_opening * inside_water;

		vec2 local_w = (uv - water_center) / (water_radii * 2.0) + vec2(0.5);
		vec2 w_uv = vec2(
			mix(0.26, 0.74, clamp(local_w.x, 0.0, 1.0)),
			mix(0.36, 0.70, clamp(local_w.y, 0.0, 1.0))
		);
		vec2 ripple = vec2(
			sin(uv.y * 52.0 + sim_time * 1.15) * 0.0032,
			cos(uv.x * 44.0 + sim_time * 0.92) * 0.0024
		);
		vec3 water_rgb = texture(water_tex, w_uv + ripple).rgb;

		float ring = sin(sqrt(max(water_dist, 0.001)) * 18.0 - sim_time * 1.35) * 0.5 + 0.5;
		water_rgb = mix(water_rgb, vec3(0.48,0.88,0.78), 0.38);
		water_rgb = mix(water_rgb, vec3(0.92, 0.98, 0.96), ring * 0.14 * (1.0 - water_dist));

		float meniscus = smoothstep(0.76, 0.96, water_dist) * inside_opening * inside_water;
		vec3 submerged_wood = tub.rgb * vec3(0.86, 0.92, 0.90);
		vec3 blended_water = mix(submerged_wood, water_rgb, 0.80);
		blended_water = mix(blended_water, vec3(0.84, 0.94, 0.92), meniscus * 0.25);

		blended_water = valley_water(blended_water,d_water*vec2(1.42,0.7),sim_time,0.73);
		ALBEDO = mix(tub.rgb * mix(vec3(1.0),vec3(0.72,0.70,0.78),night), blended_water, fill_mask);
		ALPHA = tub.a;
		if (vip_water) {
			float foam = (1.0 - smoothstep(0.0, 0.009, edge)) * (1.0 - smoothstep(0.12, 0.19, abs(uv.x - vip_center.x)));
			ALBEDO = mix(ALBEDO, vec3(0.9, 0.99, 1.0), 0.65 * foam);
			ALPHA *= smoothstep(0.0, 0.006, edge);
		}
	}
}
