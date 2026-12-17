shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D bed : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D glints : filter_linear_mipmap, repeat_enable;
uniform float sim_time = 0.0;
uniform float flow_speed = 0.88;
uniform float uv_length = 1.0;

void fragment() {
	vec4 paint = texture(bed, vec2(UV.x, UV.y / uv_length));
	vec2 flow_uv = vec2(UV.x, UV.y - sim_time * flow_speed * 0.12);
	float streak = texture(glints, 1.0 - abs(mod(flow_uv, 2.0) - 1.0)).r;
	ALBEDO = mix(paint.rgb, vec3(0.92, 0.98, 0.91), streak * 0.68);
	ALPHA = paint.a;
	ALPHA_SCISSOR_THRESHOLD = 0.28;
}
