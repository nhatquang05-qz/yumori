shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Continuous 3D vertex wind deformation shader for Yumori Hybrid 3D foliage.
// Uses vertex color R channel (Blender wind weight) or local height fallback so trunk base stays fixed.

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec3 wind_direction = vec3(1.0, 0.0, 0.35);
uniform float wind_speed : hint_range(0.0, 5.0) = 1.6;
uniform float wind_strength : hint_range(0.0, 1.0) = 0.14;
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.45;
uniform bool use_vertex_color_weight = false;

void vertex() {
	float weight = use_vertex_color_weight ? COLOR.r : clamp(VERTEX.y * 0.45, 0.0, 1.0);
	weight = weight * weight;
	float phase = VERTEX.x * 1.3 + VERTEX.z * 1.1;
	float gust = sin(TIME * wind_speed + phase) + 0.35 * sin(TIME * (wind_speed * 2.1) + phase * 1.6);
	vec3 dir = normalize(wind_direction);
	VERTEX += dir * (gust * wind_strength * weight);
}

void fragment() {
	vec4 tex = texture(albedo_texture, UV);
	ALBEDO = tex.rgb * tint_color.rgb;
	ALPHA = tex.a * tint_color.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = 0.78;
}
