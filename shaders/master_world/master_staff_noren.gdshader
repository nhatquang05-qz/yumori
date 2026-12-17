shader_type spatial;
render_mode depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// 3D Spatial equivalent of Yumori-Tea-Ramen's staff.gdshader (clean alpha halo removal) +
// curtain.gdshader (gentle noren cloth sway) + optional sprite-sheet frame indexing.

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform int hframes = 1;
uniform int vframes = 1;
uniform int current_frame = 0;
uniform bool clean_staff_alpha = false;
uniform bool curtain_sway = false;
uniform float alpha_scissor : hint_range(0.1, 0.9) = 0.45;

void fragment() {
	vec2 uv = UV;
	if (curtain_sway) {
		uv.x += (sin(TIME * 1.1 + UV.x * 4.0) * 0.006 + sin(TIME * 0.7) * 0.004) * smoothstep(0.0, 1.0, UV.y);
	}
	int hf = max(hframes, 1);
	int vf = max(vframes, 1);
	int col_i = current_frame % hf;
	int row_i = current_frame / hf;
	vec2 frame_uv = (uv + vec2(float(col_i), float(row_i))) / vec2(float(hf), float(vf));
	vec4 col = texture(albedo_texture, frame_uv);
	float a = clean_staff_alpha ? smoothstep(0.59, 0.86, col.a) : col.a;
	ALBEDO = col.rgb;
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = 0.90;
	SPECULAR = 0.04;
}
