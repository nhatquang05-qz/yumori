shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;

// Yumori Concept A2 — 2-Layer Underwater Koi Pond Shader (uses official village/koi_pond.png).
//   layer_mode == 0 (Base):        Full painted pond bed, back rocks, flowers & gentle water ripples.
//   layer_mode == 1 (Surface+FG):  Foreground stones/lily pads occlude Koi cleanly + translucent
//                                  watercolor shimmer over the water interior so Koi swim BENEATH water!

uniform sampler2D pond_tex : source_color, filter_linear_mipmap, repeat_disable;
#include "res://shaders/master_world/valley_water.gdshaderinc"
uniform float sim_time = 0.0;
uniform int layer_mode = 0;

void fragment() {
	vec4 c = texture(pond_tex, UV);
	if (c.a < 0.25) {
		discard;
	}

	// Detect turquoise pond water vs painted rocks/lily pads/flowers from exact koi_pond.png palette
	bool is_water = (c.b > c.r + 0.045) && (c.g > c.r + 0.055) && ((c.g - c.b) < 0.11);
	bool is_lily = (c.g > c.r + 0.06) && (c.g > c.b + 0.09) && (UV.y > 0.50) && (UV.y < 0.82);

	if (layer_mode == 0) {
		// Subtle gentle water ripple inside turquoise pond basin only (zero stone/shore distortion)
		vec3 out_rgb = c.rgb;
		if (is_water) {
			vec2 rip = vec2(
				sin(UV.y * 48.0 + sim_time * 1.05) * 0.0022,
				cos(UV.x * 42.0 + sim_time * 0.85) * 0.0018
			);
			vec4 rc = texture(pond_tex, UV + rip);
			if (rc.a > 0.35 && rc.b > rc.r + 0.04) {
				out_rgb = mix(out_rgb, rc.rgb, 0.55);
			}
		}
		ALBEDO = is_water ? valley_water(out_rgb,(UV-0.5)*3.8,sim_time,0.78) : out_rgb*mix(vec3(1.0),vec3(0.59,0.66,0.81),night);
		ALPHA = c.a;
	} else {
		// Foreground occluder + translucent underwater glaze layer (drawn ABOVE swimming Koi)
		if (is_lily) {
			// Lily pads float ON the water surface above the Koi!
			ALBEDO = c.rgb*mix(vec3(1.0),vec3(0.59,0.66,0.81),night);
			ALPHA = c.a;
		} else if (!is_water && UV.y > 0.66) {
			// Foreground shore rocks & lotus flowers occlude Koi near the front rim
			ALBEDO = c.rgb*mix(vec3(1.0),vec3(0.59,0.66,0.81),night);
			ALPHA = c.a;
		} else if (is_water) {
			// Translucent watercolor glaze + soft surface caustic shimmer over submerged Koi
			float shimmer = sin(UV.x * 38.0 + UV.y * 26.0 - sim_time * 1.4) * 0.5 + 0.5;
			ALBEDO = mix(c.rgb, vec3(0.86, 0.96, 0.95), shimmer * 0.22);
			ALPHA = 0.12 + shimmer * 0.05;
		} else {
			discard;
		}
	}
}
