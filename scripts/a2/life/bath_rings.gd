extends RefCounted
## One per independent pool material. Local clock, not global TIME.
const TTL := 1.65
var _slots := [Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO]
var _next := 0
var _dirty := true

func trigger(uv: Vector2, strength := 1.0) -> void:
    if not Rect2(0,0,1,1).has_point(uv):
        return
    _slots[_next] = Vector4(uv.x,uv.y,0,clampf(strength,0.0,1.0))
    _next = (_next+1)%4
    _dirty = true

func advance(delta: float, mat: ShaderMaterial, reduced: bool) -> int:
    var count := 0
    for i in 4:
        var s: Vector4 = _slots[i]
        if s.w <= 0:
            continue
        s.z += maxf(delta,0.0)
        if reduced or s.z >= TTL or is_equal_approx(s.z,TTL):
            s = Vector4.ZERO
        else:
            count += 1
        _slots[i] = s
        _dirty = true
    if _dirty and mat != null:
        for i in 4:
            mat.set_shader_parameter("life_ring_"+str(i),_slots[i])
        _dirty = false
    return count

func limit_two() -> void:
    # The write cursor always follows the newest active ring.
    _slots[_next] = Vector4.ZERO
    _slots[(_next+1)%4] = Vector4.ZERO
    _dirty = true
