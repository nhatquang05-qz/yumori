// Negative selects the original behaviour outside A2.
uniform float life_gain = -1.0;
float life_phase(float clock_s, vec2 world_pos) {
	vec2 local = vec2(world_pos.x-world_pos.y,world_pos.x+world_pos.y)*0.70710678;
	return clock_s*0.88-dot(local,vec2(0.32,0.09));
}
