// Reflected sky and narrow glints, evaluated in surface coordinates.
// Keep the pigment of the water visible underneath the evening light.
uniform float night = 0.0;
uniform float twilight = 0.0;

vec3 valley_water(vec3 pigment, vec2 p, float t, float intensity) {
	vec3 water = pigment * mix(vec3(1.0),vec3(0.42,0.65,0.84),night);
	water += vec3(0.045,0.03,0.073)*night;
	float wave = sin(p.y*32.0 + 1.9*sin(p.x*7.0+t*0.88) - t*1.53);
	float breaks = sin(p.y*9.0+p.x*3.0+0.73*t);
	float sparkle = smoothstep(0.71,0.99,wave)*smoothstep(-0.1,0.95,breaks);
	float stripe = 1.0-smoothstep(0.045,0.53,abs(p.x+0.095*breaks));
	vec3 reflected = mix(vec3(0.74,0.91,1.0),vec3(1.0,0.72,0.38),twilight);
	float sky = (0.17*twilight + 0.09*night)*(0.68+0.32*wave);
	water = mix(water,reflected,sky + sparkle*0.20*intensity);
	return mix(water,vec3(1.0,0.78,0.40),stripe*night*(0.12+sparkle*0.62+0.08*wave)*intensity);
}

// The cedar posts illuminate only the rear shallows of the main bath.
vec3 bath_light(vec3 water, vec2 uv, float t, float main) {
	float wave = sin(uv.y*104.0 - t*1.72 + sin(uv.x*47.0+t));
	float dx = abs(uv.x-0.5) - 0.235 + 0.019*wave;
	float edge = 1.0-smoothstep(0.39,0.55,uv.y);
	float glint = (1.0-smoothstep(0.006,0.09,abs(dx)))*edge*(0.34+0.26*wave);
	vec3 jade = water + (1.0-water)*vec3(0.145,0.53,0.27);
	return mix(water,mix(jade,vec3(1.0,0.83,0.43),glint),main*night);
}
