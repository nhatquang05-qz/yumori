shader_type canvas_item;

// Warm turquoise onsen bath surface shader in pure 2D canvas_item.
uniform float sim_time = 0.0;
uniform float night_factor = 0.0;

void fragment() {
	vec2 uv = UV;
	float r1 = sin(uv.x * 16.0 + sim_time * 1.3 + sin(uv.y * 10.0 - sim_time * 0.9));
	float r2 = cos(uv.y * 14.0 - sim_time * 1.1 + cos(uv.x * 12.0 + sim_time * 0.8));
	vec2 warp = vec2(r1, r2) * 0.0045;
	vec4 tex = texture(TEXTURE, clamp(uv + warp, vec2(0.001), vec2(0.999)));
	float sheen = smoothstep(0.55, 0.95, (r1 + r2) * 0.5) * 0.10 * (1.0 - night_factor * 0.5);
	vec3 col = tex.rgb + vec3(sheen);
	COLOR = vec4(col, tex.a) * COLOR;
}
