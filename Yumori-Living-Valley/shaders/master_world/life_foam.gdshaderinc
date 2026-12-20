// Use with world_xz in the stream shader. Axis is the downstream unit vector.
float life_eddy(vec2 rel,vec2 axis,float t,float seed){
    vec2 p=vec2(dot(rel,vec2(axis.y,-axis.x)),dot(rel,axis));
    float phase=fract(t*0.54+seed);
    float w=0.09+phase*0.23;
    float arc=abs(length(vec2(p.x,(p.y-0.48*phase)*0.82))-w+0.015*sin(30.0*p.x+t*2.0));
    return (1.0-smoothstep(0.012,0.044,arc))*smoothstep(-0.08,0.10,p.y)*sin(phase*3.14159265);
}
