shader_type canvas_item;
uniform float strength : hint_range(0.0,0.1) = 0.036;
void fragment(){
    float wave = sin(UV.y*480.0+UV.x*80.0-TIME*2.1) * sin(UV.x*95.0+UV.y*118.0+TIME*1.6);
    COLOR.rgb *= 1.0 + strength*wave*COLOR.a;
}
