shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, unshaded;

// Water-masked living decor shader for pond (ripples) and waterfall (flow).
// ONLY shifts UV inside detected blue/cyan water pixels; rocks & foliage stay 100% still!
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec3 tint_color : source_color = vec3(1.0);
uniform int mode = 0; // 0 = ripples (pond), 1 = flow (waterfall)
uniform float motion_scale = 1.0; // 0.0 when reduced_motion is enabled

void fragment() {
	vec4 base = texture(albedo_tex, UV);
	if (base.a < 0.42) {
		discard;
	}
	// Detect blue/cyan water pixels (b > r + 0.10 and b > 0.35)
	float water_mask = smoothstep(0.06, 0.20, base.b - base.r) * smoothstep(0.32, 0.52, base.b);
	vec2 uv = UV;
	if (motion_scale > 0.01 && water_mask > 0.05) {
		if (mode == 0) {
			// Gentle pond ripples
			uv.x += sin(UV.y * 26.0 + TIME * 2.2) * 0.004 * water_mask * motion_scale;
			uv.y += cos(UV.x * 22.0 + TIME * 1.8) * 0.003 * water_mask * motion_scale;
		} else {
			// Continuous downward waterfall shimmer (strictly inside water mask)
			float wave = sin(UV.y * 34.0 - TIME * 5.2 + UV.x * 12.0) * 0.005 * water_mask * motion_scale;
			uv.x += wave;
		}
	}
	vec4 col = texture(albedo_tex, clamp(uv, vec2(0.002), vec2(0.998)));
	if (col.a < 0.42) {
		discard;
	}
	// Subtle specular shimmer strictly on water
	float shimmer = sin(TIME * 3.0 + UV.x * 18.0 + UV.y * 14.0) * 0.05 * water_mask * motion_scale;
	ALBEDO = (col.rgb + vec3(shimmer * 0.6, shimmer * 0.85, shimmer)) * tint_color;
	ALPHA = col.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
}
