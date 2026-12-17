shader_type spatial;
render_mode unshaded;
uniform sampler2D woodland_texture : source_color, filter_linear_mipmap;
uniform sampler2D moss_ochre_texture : source_color, filter_linear_mipmap;
uniform sampler2D layout_mask : filter_linear;
uniform float mask_world_extent = 32.0;
uniform float world_uv_scale = 0.09;
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 tile = 1.0 - abs(mod(world_xz * world_uv_scale * 3.0, 2.0) - 1.0);
	vec4 mask = texture(layout_mask, world_xz / (mask_world_extent * 2.0) + 0.5);
	ALBEDO = mix(texture(woodland_texture, tile).rgb, texture(moss_ochre_texture, tile).rgb, max(mask.r, mask.b * 0.62));
}
