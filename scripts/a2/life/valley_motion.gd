extends RefCounted
## One timebase per world. Use world-local metres and seconds.
var clock := 0.0
var low := false
var reduced := false
var night := 0.0

func advance(delta: float) -> void:
    if not reduced:
        clock += maxf(delta,0.0)

func wind(at: Vector2) -> float:
    if reduced:
        return 0.0
    var p := clock*0.88-at.dot(Vector2(0.32,0.09))
    return (0.52+0.29*sin(p)+0.15*sin(p*1.71+0.6))*(0.58 if low else 1.0)

func leaf(base: Vector3, height: float, seed_phase: float, maple: bool) -> Transform3D:
    var u := fposmod(clock/(6.2 if maple else 8.0)+seed_phase,1.0)
    var wave := TAU*(u+seed_phase)
    var x := (0.43*sin(wave*1.3)+u*(0.83+wind(Vector2(base.x,base.z))))
    var y := height*(1.0-u)+0.052*sin(3.0*wave)
    return Transform3D(Basis.from_euler(Vector3(0.78*sin(wave*2.0),wave,wave*1.55)),base+Vector3(x,maxf(0.0,y),0.34*cos(wave)))

func insect(base: Vector3, seed_phase: float, dragon: bool) -> Dictionary:
    var t := clock + seed_phase*TAU
    var p := 1.32*t+0.67*sin(1.32*t) if dragon else t
    var offset := Vector3(sin(p)*0.82,0.13*sin(2.4*t),0.33*sin(2.0*p))
    return {"pos":base+offset,"yaw":atan2(0.82*cos(p),-0.66*cos(2*p)),
        "fold":sin(t*TAU*(6.0 if dragon else 3.7))>0.25,
        "alpha":0.0 if reduced else 1.0-smoothstep(0.22,0.68,night)}

func sparrow(a: Vector3, b: Vector3, seed_s: float) -> Dictionary:
    var t := fposmod(clock+seed_s,28.0)
    var back := t>=14.0
    var u := clampf((fposmod(t,14.0)-10.8)/3.2,0.0,1.0)
    var airborne := u>0.0 and u<1.0 and not reduced
    var pos := a if reduced else (b.lerp(a,u) if back else a.lerp(b,u))
    if airborne:
        pos.y += 1.1*sin(u*PI)
    var frame: int = [1,2,3,2][int(t*16.0)%4] if airborne else 0
    return {"pos":pos,"frame":frame,"left": (b.x<a.x) != back,"alpha":1.0-smoothstep(0.31,0.74,night)}
