shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
uniform float activity : hint_range(0.,1.) = 0.;
uniform float clock_s = 0.;
uniform float motion = 1.;
varying float pulse;
void vertex(){
    float p = INSTANCE_CUSTOM.x * 6.283185;
    float t = clock_s * (0.51 + INSTANCE_CUSTOM.y * 0.38);
    vec3 drift = vec3(0.46*sin(t+p)+0.14*cos(t*1.53+p),0.17*sin(t*1.46+p),0.28*cos(t*0.83+p));
    vec3 center = (MODELVIEW_MATRIX * vec4(drift*motion,1.0)).xyz;
    VERTEX.xy *= (0.76 + 0.38*INSTANCE_CUSTOM.z);
    POSITION = PROJECTION_MATRIX * vec4(center + VERTEX,1.0);
    float wave = 0.5+0.5*sin(1.57*t+p+0.6*sin(0.81*t+p));
    pulse = activity * mix(0.46,0.18+0.82*wave*wave,motion);
}
void fragment(){
    vec2 d = (UV-0.5)*2.0;
    float q = dot(d,d);
    float core = 1.0-smoothstep(0.004,0.037,q);
    float halo = max(0.0, exp(-5.0*q)-0.007);
    ALBEDO = mix(vec3(0.68,1.0,0.19), vec3(1.0,0.99,0.59),core);
    ALPHA = pulse*(0.78*core+0.22*halo);
}
