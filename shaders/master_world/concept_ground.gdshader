shader_type spatial;
render_mode unshaded;
uniform sampler2D woodland_texture : source_color, filter_linear_mipmap;
uniform sampler2D moss_ochre_texture : source_color, filter_linear_mipmap;
uniform sampler2D layout_mask : filter_linear;
uniform float mask_world_extent = 32.0;
uniform bool preview_steps = false;
uniform float night = 0.0;
uniform float world_uv_scale = 0.09;
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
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

void fragment() {
	vec2 tile = 1.0 - abs(mod(world_xz * world_uv_scale * 3.0, 2.0) - 1.0);
	vec4 mask = texture(layout_mask, world_xz / (mask_world_extent * 2.0) + 0.5);
	vec2 village = vec2(world_xz.x - world_xz.y, world_xz.x + world_xz.y) * 0.70710678;
	float edge = smoothstep(18.0, 31.0, max(abs(village.x), abs(village.y) - 16.0));
	float shade = 0.5 + 0.25 * sin(village.x * 0.63 + sin(village.y)) + 0.25 * sin(village.y * 0.81);
	vec3 grass = texture(woodland_texture, tile).rgb * mix(vec3(0.96, 1.0, 0.99), vec3(0.38, 0.65, 0.61), max(edge, shade * 0.60));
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
	ground = mix(ground, sand * vec3(0.58, 0.63, 0.53), mask.b);
	vec3 surface = mix(ground, sand, mask.r);
	// North pilot only. Keep the riverbed and the southern village intact.
	if (village.x < 5.6 && village.x > -22.5 && village.y < 1.6 && village.y > -34.5) {
		vec2 p = village + 0.26 * sin(village.yx * 1.62) + (sand.rg - 0.8) * 1.2;
		float plaza = court_mask(p, vec2(-8.1,-22.2), vec2(11.9,10.2));
		plaza = max(plaza, court_mask(p, vec2(-3.6,-6.4), vec2(6.55,5.85)));
		plaza = max(plaza, court_mask(p, vec2(3.4,-13.0), vec2(0.95,1.22)));
		vec3 slabs = paving(village, sand);
		// Flush tread and riser detailing at the openings, keeping foot contact at y=0.
		float stairs = min(abs(village.x + 11.0), abs(village.x + 3.1));
		float run = min(abs(village.y + 22.32), abs(village.y + 11.24));
		if (stairs < 1.38 && run < 0.93 && !(preview_steps && village.x < -8.0 && village.y > -16.0)) {
			float step_uv = fract((village.y + 0.05) * 2.7);
			slabs = mix(slabs, sand * vec3(0.96,1.01,1.11), 0.74);
			slabs *= 1.0 - 0.31 * smoothstep(0.68,0.82,step_uv) + 0.11 * (1.0-smoothstep(0.0,0.15,step_uv));
		}
		surface = mix(surface, slabs, plaza * (1.0-mask.b));
	}
	if (preview_steps && abs(village.x+11.0)<1.41 && village.y > -15.01 && village.y < -10.43) {
		float lip = fract((village.y+12.04)*2.5);
		surface = paving(village,sand)*COLOR.rgb;
		if (village.y > -12.04) {
			surface *= 0.88+0.22*smoothstep(0.83,0.98,lip);
		}
	}
	vec3 dusk = mix(vec3(0.23, 0.29, 0.51), vec3(0.75, 0.57, 0.45), mask.g);
	// Soft pools beneath fixed lanterns, without additional lights.
	float lamp = min(distance(village,vec2(3.28,-11.62)),distance(village,vec2(-4.75,34.1)));
	lamp = min(lamp,distance(village,vec2(6.32,25.8)));
	lamp = min(lamp,distance(village,vec2(-16.0,-27.95)));
	lamp = min(lamp,distance(village,vec2(0.0,31.35)));
	float warmth = 1.0-smoothstep(0.0,2.35,lamp);
	ALBEDO = surface * mix(vec3(1.0), dusk, night) + vec3(1.0,0.56,0.16)*warmth*(0.04+night*0.36);
}
