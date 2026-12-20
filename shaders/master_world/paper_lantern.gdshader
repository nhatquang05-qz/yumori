shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 core;
uniform float night;
uniform float twilight;

void fragment() {
	vec4 ink = texture(paint,UV);
	// Wood, tassels, calligraphy and the metal cap stay dark around the paper.
	float glow = 1.0-smoothstep(0.08,0.39,length((UV-core)*vec2(0.86,1.0)));
	float paper = glow*smoothstep(0.54,0.94,ink.r)*smoothstep(0.24,0.72,ink.g);
	vec3 day = mix(ink.rgb,vec3(dot(ink.rgb,vec3(0.3,0.56,0.14))),0.32*paper);
	day *= 1.0-0.21*paper;
	vec3 evening = ink.rgb*mix(vec3(0.54,0.59,0.72),vec3(0.98,0.82,0.57),glow);
	evening = mix(evening,vec3(1.0,0.85,0.46),paper*0.86);
	ALBEDO = mix(day,evening,min(1.0,night+twilight*0.32));
	ALPHA = ink.a;
	ALPHA_SCISSOR_THRESHOLD = 0.38;
}
