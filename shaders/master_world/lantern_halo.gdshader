shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform float strength;

void fragment() {
	vec2 p = 2.0*UV-1.0;
	float falloff = max(0.0,1.0-dot(p,p));
	ALBEDO = vec3(1.0,0.58,0.15);
	ALPHA = strength*0.19*falloff*falloff*falloff;
}
