shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Whole-Fish Underwater Koi Shader (Reconstruction 07)
// Renders the intact 418x418 koi.png (NEVER sliced into frames!) with gentle sinusoidal
// tail flex (head at UV.x=1 stays rigid, tail at UV.x=0 swishes smoothly) and calm underwater tint.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float swim_phase = 0.0;
uniform float swim_speed = 4.2;
uniform float tail_amp = 0.055;
uniform float reduced_motion = 0.0;
uniform float sim_time = 0.0;

void fragment() {
	// Tail flex increases smoothly from head (UV.x = 0.78) toward tail tip (UV.x = 0.05)
	float tail_w = smoothstep(0.75, 0.08, UV.x) * (1.0 - reduced_motion);
	vec2 uv = UV;
	uv.y += sin(sim_time * swim_speed + swim_phase + UV.x * 7.5) * tail_amp * tail_w;

	if (uv.y < 0.005 || uv.y > 0.995 || uv.x < 0.005 || uv.x > 0.995) {
		discard;
	}
	vec4 tex = texture(albedo_tex, uv);
	if (tex.a < 0.42) {
		discard;
	}
	// Subtle underwater refraction/depth tint so fish clearly belongs beneath the water surface
	vec3 water_tint = vec3(0.20, 0.56, 0.62);
	vec3 col = mix(tex.rgb, water_tint, 0.20);
	ALBEDO = col;
	ALPHA = tex.a * 0.94;
	ROUGHNESS = 0.45;
	SPECULAR = 0.15;
}
