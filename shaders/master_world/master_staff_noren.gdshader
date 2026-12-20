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
#include "res://shaders/master_world/life_wind.gdshaderinc"
uniform float sim_time = 0.0;
uniform float wind_gust : hint_range(0.0, 2.5) = 1.0;

void vertex() {
	// Pin top curtain rod (UV.y == 0) and bend bottom hem smoothly in 3D without blurring texture!
	if (curtain_sway) {
		float w = UV.y * UV.y;
		float t = sim_time*1.35;
		if (life_gain>=0.0) {
			t = life_phase(sim_time,MODEL_MATRIX[3].xz);
			w *= life_gain;
		}
		float wave = sin(t + UV.x * 3.8) + 0.22 * sin(t * 1.71 + UV.x * 2.1);
		VERTEX.x += 0.028 * wind_gust * w * wave;
		VERTEX.z += 0.014 * wind_gust * w * cos(sim_time * 1.15 + UV.x * 3.0);
	}
}

void fragment() {
	vec2 uv = UV;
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
