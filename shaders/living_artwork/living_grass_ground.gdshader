shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Phase 2.7 Living Artwork — Hand-Painted Meadow Ground with Subtle Wind Grass Shimmer
// Uses official hand-painted grass texture (never flat solid color) + continuous subtle wind waves
// while receiving crisp 3D dynamic shadows from all buildings, trees, props, and animals.

uniform sampler2D grass_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 uv_tile = vec2(7.0, 7.0);
uniform float wind_strength : hint_range(0.0, 2.5) = 1.0;
uniform float wind_speed : hint_range(0.0, 3.0) = 1.0;
uniform vec2 wind_dir_xz = vec2(0.92, 0.38);

void fragment() {
	vec2 base_uv = UV * uv_tile;
	float t = TIME * (0.95 * max(wind_speed, 0.1));
	vec2 wdir = normalize(wind_dir_xz);

	// Soft broad wind wave sweeping across the meadow
	float wave = sin(dot(base_uv, wdir) * 2.1 - t * 1.8) * 0.5 + 0.5;
	float micro = sin(base_uv.x * 9.5 + base_uv.y * 7.2 - t * 2.6);

	// Very subtle hand-painted grass blade rustle
	vec2 uv_sway = base_uv + wdir * (micro * 0.0038 * clamp(wind_strength, 0.0, 1.8));
	vec3 grass_col = texture(grass_texture, uv_sway).rgb;

	// Gentle sunlit wind-wave highlight (faithful original meadow color, no yellow blowout)
	float sun_lift = (wave - 0.5) * 0.045 * clamp(wind_strength, 0.0, 1.5);
	ALBEDO = clamp(grass_col * vec3(0.92, 0.95, 0.91) * (1.0 + sun_lift), vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.94;
	SPECULAR = 0.03;
}
