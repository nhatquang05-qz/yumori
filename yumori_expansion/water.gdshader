shader_type spatial;
render_mode unshaded,cull_disabled,depth_prepass_alpha;
uniform sampler2D painted : source_color,filter_linear_mipmap,repeat_disable;
uniform float flow = 0.0;
void fragment(){
 vec4 c=texture(painted,UV);
 float w=smoothstep(.04,.22,min(c.g,c.b)-c.r);
 vec2 d=vec2(sin(UV.y*57.+TIME*1.5),cos(71.*UV.x+TIME+UV.y*30.));
 vec4 b=texture(painted,UV+d*w*vec2(.003,.002));
 float spec=pow(max(0.,cos(UV.y*121.-TIME*(2.+flow*9.)+sin(UV.x*36.+TIME))),8.);
 ALBEDO=mix(c.rgb,b.rgb,b.a*w)+vec3(.052*spec*w);
 ALPHA=c.a;
}
