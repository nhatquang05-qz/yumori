shader_type spatial;
render_mode unshaded, cull_disabled, depth_prepass_alpha;
uniform sampler2D paint : source_color, filter_linear_mipmap;
uniform float phase = 0.0;
uniform float amplitude = 0.025;
uniform float rate = 1.2;
uniform float gust : hint_range(0.0,2.0) = 1.0;
uniform bool hang = false;
void vertex(){
    float weight = hang ? UV.y : 1.0 - UV.y;
    float t = TIME * rate + phase;
    float wave = sin(t) + 0.22 * sin(t * 2.1 + UV.x * 2.0);
    VERTEX.x += amplitude * gust * weight * weight * wave;
}
void fragment(){
    vec4 col = texture(paint, UV);
    ALBEDO = col.rgb;
    ALPHA = col.a;
}
