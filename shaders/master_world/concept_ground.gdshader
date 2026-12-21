shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D woodland_texture : source_color, filter_linear_mipmap;
uniform sampler2D moss_ochre_texture : source_color, filter_linear_mipmap;
uniform sampler2D ledge_stone : source_color, filter_linear;
uniform vec4 ledge; // crest U, toe U, upper retaining wall V, northern rim V
uniform sampler2D layout_mask : filter_linear;
uniform float mask_world_extent = 32.0;
uniform float night = 0.0;
uniform float twilight = 0.0;
#include "res://shaders/master_world/life_wind.gdshaderinc"
uniform float sim_time = 0.0;
uniform float wind_strength = 0.55;
uniform bool leaf_motion = true;
uniform int detail_level = 2;
uniform sampler2D light_mask : filter_linear, repeat_disable;
uniform vec2 light_extent = vec2(64.0,96.0);
uniform float world_uv_scale = 0.09;
varying vec2 world_xz;
varying float elevation;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_xz = world.xz;
	elevation = world.y;
}

// Jittered flagstone centres. The two closest distances define a narrow grout line.
vec2 stone_seed(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.xx + p.yz) * p.zy);
}

vec3 paving(vec2 uv, vec3 sand) {
	vec2 grid = uv * vec2(1.04, 1.43) + sand.rg * 0.12;
	vec2 nearest = vec2(9.0);
	float age = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 cell = vec2(float(x), float(y));
			vec2 seed = stone_seed(floor(grid) + cell);
			vec2 delta = cell + 0.18 + seed * 0.64 - fract(grid);
			float d = dot(delta, delta);
			if (d < nearest.x) {
				nearest.y = nearest.x;
				nearest.x = d;
				age = seed.x;
			} else {
				nearest.y = min(nearest.y, d);
			}
		}
	}
	float gap = nearest.y - nearest.x;
	vec3 stone = mix(vec3(0.82,0.66,0.53), vec3(1.0,0.87,0.73), age);
	stone += (sand - vec3(0.9,0.75,0.56)) * 0.47;
	stone += 0.07 * (1.0 - smoothstep(0.03,0.105,gap));
	return mix(stone * 0.73, stone, smoothstep(0.004,0.055,gap));
}

float court_mask(vec2 p, vec2 center, vec2 half_size) {
	vec2 d = max(abs(p - center) - half_size, 0.0);
	return 1.0 - smoothstep(0.15, 1.05, length(d));
}

// Two irregular scales of gaps in the canopy. The light mask stays fixed
// in layout space, only the edges of the gaps drift in the breeze.
float leaf_gap(vec2 p) {
	vec2 cell = floor(p);
	vec2 q = fract(p) - 0.5;
	vec2 seed = stone_seed(cell);
	q += 0.34*(seed-0.5);
	q.x += q.y*(seed.y-0.5);
	return 1.0-smoothstep(0.08,0.26+0.18*seed.x,length(q*vec2(1.17,0.94)));
}

void fragment() {
	vec2 tile = 1.0 - abs(mod(world_xz * world_uv_scale * 3.0, 2.0) - 1.0);
	vec4 mask = texture(layout_mask, world_xz / (mask_world_extent * 2.0) + 0.5);
	vec2 village = vec2(world_xz.x - world_xz.y, world_xz.x + world_xz.y) * 0.70710678;
	float breeze = life_phase(sim_time,world_xz);
	float edge = smoothstep(18.0, 31.0, max(abs(village.x), abs(village.y) - 16.0));
	float shade = 0.5 + 0.25 * sin(village.x * 0.63 + sin(village.y)) + 0.25 * sin(village.y * 0.81);
	vec3 grass = texture(woodland_texture, tile+vec2(0.0025,0.0007)*sin(breeze)*max(life_gain,0.0)).rgb * mix(vec3(0.96, 1.0, 0.99), vec3(0.38, 0.65, 0.61), max(edge, shade * 0.60));
	// Distant meadow beyond the navigable area, visible at the tall-screen pan limits.
	float rim = max(abs(village.x)-24.0, abs(village.y-1.5)-39.0);
	if (rim > 0.0) {
		vec2 field_uv = 1.0 - abs(mod(village * 0.042, 2.0) - 1.0);
		vec3 field = texture(woodland_texture, field_uv).rgb;
		float light = 0.5 + 0.25*sin(village.x*0.31+village.y*0.21) + 0.25*sin(village.y*0.48);
		vec3 meadow = field * mix(vec3(0.51,0.67,0.65),vec3(0.96,0.96,0.92),light);
		meadow = mix(meadow,vec3(0.83,0.77,0.62),0.32*smoothstep(5.0,26.0,rim));
		grass = mix(grass, meadow, smoothstep(0.0,6.0,rim));
	}
	vec3 sand = texture(moss_ochre_texture, tile).rgb;
	vec3 court = sand * mix(vec3(1.0, 0.88, 0.82), vec3(0.78, 0.87, 0.98), smoothstep(-5.0, 12.0, village.x));
	vec3 ground = mix(grass, court, mask.g);
	// The blue stroke continues beneath the alpha-faded stream. Break up
	// its dry edge with the existing lawn grain, leaving the wet core solid.
	if (mask.b > 0.0) {
		float grain = (grass.g - 0.64) * 0.9 + (sand.r - 0.86) * 0.63;
		float clumps = sin(village.x * 3.1 + village.y * 4.5) * cos(village.y * 6.3 - village.x * 4.6);
		float bank = mask.b * (1.24 + grain + 0.53 * clumps + 0.28 * sin(village.x * 3.4 + village.y * 2.2));
		vec3 earth = mix(sand * vec3(0.83,0.87,0.69), sand * vec3(0.51,0.62,0.55), smoothstep(0.19,0.86,bank));
		ground = mix(ground, earth, smoothstep(0.0,0.52,bank));
	}
	vec3 surface = mix(ground, sand, mask.r);
	// North pilot only. Keep the riverbed and the southern village intact.
	if (village.x < 5.6 && village.x > -22.5 && village.y < 1.6 && village.y > -34.5) {
		vec2 p = village + 0.26 * sin(village.yx * 1.62) + (sand.rg - 0.8) * 1.2;
		float plaza = court_mask(p, vec2(-8.1,-22.2), vec2(11.9,10.2));
		plaza = max(plaza, court_mask(p, vec2(-3.6,-6.4), vec2(6.55,5.85)));
		plaza = max(plaza, court_mask(p, vec2(3.4,-13.0), vec2(0.95,1.22)));
		float weight = plaza * (1.0-mask.b);
		if (weight > 0.0) {
			surface = mix(surface, paving(village, sand), weight);
		}
	}
	// The terrain mesh marks tread tops and vertical faces separately.
	if (UV.x > 2.5) {
		// Slope strips use the very same world-space grain and night mask at the toe.
		vec3 slope = grass * COLOR.rgb * vec3(1.03,1.04,1.17);
		surface = mix(surface,slope,smoothstep(0.1,2.9,UV.y));
	} else if (UV.x > 1.5) {
		surface = sand * mix(vec3(0.44,0.42,0.38),vec3(0.81,0.77,0.70),UV.y);
	} else if (UV.x > 0.5) {
		float joint = abs(fract(village.x*0.88 + floor(village.y*2.5)*0.37)-0.5);
		surface = sand * vec3(0.96,1.02,1.08) * (0.82 + 0.13*smoothstep(0.0,0.025,joint));
		surface += vec3(0.14,0.13,0.10) * smoothstep(0.80,0.98,UV.y);
	}
	// Project the steep skirt in metres along the stream and up its face.
	// Include only the upper wall's end seam, never the stair risers.
	if (village.x > ledge.x - 0.52 && village.x < ledge.y + 0.24 &&
			village.y > ledge.w && village.y < ledge.z + 2.3 && UV.x < 2.5) {
		float v = village.y;
		float seam = 0.09 * sin(v * 2.4) + 0.05 * sin(v * 5.7) + (sand.r - 0.8) * 0.36;
		float crest = smoothstep(ledge.x - 0.29, ledge.x + 0.11, village.x + seam);
		float toe = 1.0 - smoothstep(ledge.y - 0.19, ledge.y + 0.14, village.x - seam * 0.45);
		float reach = smoothstep(ledge.w, ledge.w + 1.8, v) * (1.0 - smoothstep(ledge.z, ledge.z + 2.3, v));
		float across = village.x - ledge.x;
		float along = v - elevation * 1.24;
		vec2 face = vec2(along * 0.43 + 0.12 * sin(v * 1.45), 0.46 - across * 0.70 + elevation * 0.26);
		face.y += 0.16 * sin(along * 1.8) + 0.09 * sin(along * 3.3 + across * 4.5);
		if (UV.x > 1.5) {
			face = vec2(across * 0.86, elevation * 1.3);
		}
		vec2 grain = 1.0 - abs(mod(face, 2.0) - 1.0);
		vec3 rock = texture(ledge_stone, vec2(0.27,0.83) + grain * vec2(0.52,-0.38)).rgb;
		float moss = smoothstep(0.52, 0.96, grain.y + seam + (rock.g - rock.r));
		vec3 shelf = mix(rock * vec3(0.92,0.89,0.85), grass, 0.22 * moss);
		shelf *= 0.74 + 0.26 * smoothstep(0.0, 0.66, elevation);
		surface = mix(surface, shelf, UV.x > 1.5 ? 1.0 : crest * toe * reach);
	}
	// Exposed stone faces receive only the time-of-day grade.
	float dry = 1.0 - smoothstep(0.02,0.45,mask.b);
	vec4 light = texture(light_mask,village/light_extent+0.5);
	if (UV.x > 2.5) {
		// Carry the same contact shadows over the join with the valley floor.
		light *= 1.0 - smoothstep(0.5, 3.0, UV.y);
	} else if (UV.x > 1.5) {
		light = vec4(0.0);
	}
	// Keep contact under the painted feet on wet sand. Fade lamps and canopy as before.
	light.r *= 1.0 - smoothstep(0.35, 0.70, mask.b);
	light.gba *= dry;
	float sun = 1.0-night;
	float canopy = light.g*sun;
	float dapples = 0.0;
	if (canopy > 0.002) {
		vec2 p = village;
		if (leaf_motion) {
			float phase = breeze;
			p += wind_strength*vec2(0.10*sin(phase),0.075*cos(phase*1.71+0.6));
		}
		dapples = leaf_gap(p*1.94);
		if (detail_level == 2) {
			dapples += 0.54*leaf_gap(p*3.65+0.37);
		}
	}
	float shade_amount = max(0.43*light.r,0.25*light.a);
	shade_amount = max(shade_amount,canopy*(0.24-0.11*dapples));
	surface *= mix(vec3(1.025,1.008,0.986),vec3(0.405,0.505,0.70),night);
	surface *= 1.0 - shade_amount*vec3(1.0,0.89,0.71);
	surface += vec3(0.155,0.138,0.078)*dapples*canopy*(1.0-light.r);
	surface += twilight*vec3(0.24,0.122,0.027)*dry*(1.0-shade_amount);
	if (UV.x > 2.5) {
		surface *= mix(vec3(1.0),vec3(0.85,0.98,1.19),night*smoothstep(0.0,2.5,UV.y));
		surface = mix(surface,vec3(0.59,0.66,0.62)*mix(1.0,0.43,night),smoothstep(3.0,20.0,UV.y)*0.22);
	}
	vec3 lit = vec3(1.0,0.61,0.235)*light.b*(0.035+0.87*night+0.13*twilight);
	ALBEDO = surface + lit*(1.0-surface)*(1.0-0.36*light.r);
}
