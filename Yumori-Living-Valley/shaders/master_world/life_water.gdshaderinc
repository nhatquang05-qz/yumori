// Use on bath cards only. XY in texture UV, Z age in seconds, W intensity.
uniform vec4 life_ring_0 = vec4(0.0);
uniform vec4 life_ring_1 = vec4(0.0);
uniform vec4 life_ring_2 = vec4(0.0);
uniform vec4 life_ring_3 = vec4(0.0);
uniform vec2 life_span_m = vec2(7.2,6.0);
float life_front(vec2 uv,vec4 event_data){
    if(event_data.w<=0.0) return 0.0;
    float age=event_data.z;
    float d=length((uv-event_data.xy)*life_span_m)-(0.075+age*(0.93-0.19*age));
    float fade=smoothstep(0.0,0.10,age)*(1.0-smoothstep(0.34,1.65,age));
    float crest=1.0-smoothstep(0.007,0.054,abs(d));
    float wake=1.0-smoothstep(0.0,0.043,abs(d+0.15));
    return fade*event_data.w*(crest+0.39*wake*smoothstep(0.16,0.33,age));
}
vec3 life_bath(vec3 col,vec2 uv,float wet,float darkness){
    float r=max(max(life_front(uv,life_ring_0),life_front(uv,life_ring_1)),
                max(life_front(uv,life_ring_2),life_front(uv,life_ring_3)));
    return mix(col,vec3(0.94,1.0,0.96),0.36*r*smoothstep(0.5,0.94,wet)*(1.0-0.38*darkness));
}
