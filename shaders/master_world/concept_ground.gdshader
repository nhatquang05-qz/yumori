shader_type spatial;
render_mode unshaded;
uniform sampler2D woodland_texture : source_color, filter_linear_mipmap;
uniform sampler2D moss_ochre_texture : source_color, filter_linear_mipmap;
uniform sampler2D layout_mask : filter_linear;
uniform float mask_world_extent = 32.0;
uniform float night = 0.0;
uniform float world_uv_scale = 0.09;
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 tile = 1.0 - abs(mod(world_xz * world_uv_scale * 3.0, 2.0) - 1.0);
	vec4 mask = texture(layout_mask, world_xz / (mask_world_extent * 2.0) + 0.5);
	vec2 village = vec2(world_xz.x - world_xz.y, world_xz.x + world_xz.y) * 0.70710678;
	float edge = smoothstep(18.0, 31.0, max(abs(village.x), abs(village.y) - 16.0));
	float shade = 0.5 + 0.25 * sin(village.x * 0.63 + sin(village.y)) + 0.25 * sin(village.y * 0.81);
	vec3 grass = texture(woodland_texture, tile).rgb * mix(vec3(0.96, 1.0, 0.99), vec3(0.38, 0.65, 0.61), max(edge, shade * 0.60));
	vec3 sand = texture(moss_ochre_texture, tile).rgb;
	vec3 court = sand * mix(vec3(1.0, 0.88, 0.82), vec3(0.78, 0.87, 0.98), smoothstep(-5.0, 12.0, village.x));
	vec3 ground = mix(grass, court, mask.g);
	ground = mix(ground, sand * vec3(0.58, 0.63, 0.53), mask.b);
	vec3 surface = mix(ground, sand, mask.r);
	vec3 dusk = mix(vec3(0.23, 0.29, 0.51), vec3(0.75, 0.57, 0.45), mask.g);
	ALBEDO = surface * mix(vec3(1.0), dusk, night);
}
