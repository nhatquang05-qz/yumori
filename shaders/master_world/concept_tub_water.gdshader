shader_type spatial;
render_mode unshaded, cull_disabled;

// Yumori Concept A2 — Composite Interior Water Container Shader (Private Bamboo Bath).
// Renders animated watercolor hot-spring water strictly inside the measured interior opening
// ellipse of private_tub.png, below the upper cedar rim and naturally occluded by the front
// wooden rim and exterior staves (zero floating plane, zero wall clipping).

uniform sampler2D tub_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D water_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float sim_time = 0.0;

// Measured inner opening ellipse of assets/concept_a/building/private_tub.png (512x512):
// Back inner rim top v=0.207, front inner rim lip v=0.572, inner horizontal span u=0.109..0.891
uniform vec2 opening_center = vec2(0.500, 0.3895);
uniform vec2 opening_radii = vec2(0.390, 0.181);

// Water surface ellipse tucked naturally below the upper back rim, meeting front inner lip
uniform vec2 water_center = vec2(0.500, 0.440);
uniform vec2 water_radii = vec2(0.398, 0.162);

void fragment() {
	vec4 tub = texture(tub_tex, UV);
	if (tub.a < 0.35) {
		discard;
	}

	// Exact interior opening mask (1 inside rim opening, 0 on wooden rim & exterior staves)
	vec2 d_open = (UV - opening_center) / opening_radii;
	float open_dist = dot(d_open, d_open);
	float inside_opening = 1.0 - smoothstep(0.95, 1.00, open_dist);

	// Exact water fill ellipse (starts below back wooden rim so upper back planks stay visible!)
	vec2 d_water = (UV - water_center) / water_radii;
	float water_dist = dot(d_water, d_water);
	float inside_water = 1.0 - smoothstep(0.93, 1.00, water_dist);

	float fill_mask = inside_opening * inside_water;

	// Subtle continuous watercolor ripples mapped strictly inside the opaque turquoise center of bath_surface.png
	vec2 local_w = (UV - water_center) / (water_radii * 2.0) + vec2(0.5);
	vec2 w_uv = vec2(
		mix(0.26, 0.74, clamp(local_w.x, 0.0, 1.0)),
		mix(0.36, 0.70, clamp(local_w.y, 0.0, 1.0))
	);
	vec2 ripple = vec2(
		sin(UV.y * 52.0 + sim_time * 1.15) * 0.0032,
		cos(UV.x * 44.0 + sim_time * 0.92) * 0.0024
	);
	vec3 water_rgb = texture(water_tex, w_uv + ripple).rgb;

	// Gentle concentric watercolor shimmer rings inside the tub
	float ring = sin(sqrt(max(water_dist, 0.001)) * 18.0 - sim_time * 1.35) * 0.5 + 0.5;
	water_rgb = mix(water_rgb, vec3(0.92, 0.98, 0.96), ring * 0.14 * (1.0 - water_dist));

	// Soft wet-wood contact edge right along the back/side waterline meniscus
	float meniscus = smoothstep(0.76, 0.96, water_dist) * inside_opening * inside_water;
	vec3 submerged_wood = tub.rgb * vec3(0.86, 0.92, 0.90);
	vec3 blended_water = mix(submerged_wood, water_rgb, 0.80);
	blended_water = mix(blended_water, vec3(0.84, 0.94, 0.92), meniscus * 0.25);

	ALBEDO = mix(tub.rgb, blended_water, fill_mask);
	ALPHA = tub.a;
}
