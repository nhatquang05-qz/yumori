shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D bed : source_color, repeat_disable;
uniform sampler2D glints : repeat_enable, filter_linear_mipmap;
uniform float speed = 0.14;
uniform float tiles = 6.0;
uniform float strength : hint_range(0.0,1.0) = 0.24;
void fragment(){
    float t = TIME * speed;
    vec2 st = vec2(UV.x, UV.y * tiles);
    float a = texture(glints, st - vec2(0.,t)).r;
    float b = texture(glints, st * vec2(1.7,1.31) + vec2(0.23,-t*1.12)).r;
    float interior = smoothstep(0.,0.13,min(UV.x,1.-UV.x));
    vec3 base = texture(bed,UV).rgb;
    ALBEDO = mix(base,vec3(0.92,1.,0.96),strength * interior * smoothstep(0.36,0.88,a*0.65+b*0.35));
}
