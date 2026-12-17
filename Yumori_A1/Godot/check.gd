extends SceneTree
const Route = preload("res://kitchen_route.gd")
const Hinge = preload("res://mechanism.gd")
var events := []
func _initialize() -> void:
    for path in ["res://wind.gdshader","res://stream.gdshader"]:
        var shader := load(path) as Shader
        assert(shader != null and shader.get_shader_uniform_list().size() >= 5)
    var h := Hinge.new()
    h._ready()
    h.mode = Hinge.Mode.WHEEL
    h._process(1.0)
    assert(is_equal_approx(h.angle,0.6))
    h.mode = Hinge.Mode.DOOR
    h.opened = false
    h._process(2.0)
    assert(is_zero_approx(h.angle))
    h.free()
    var r := Route.new()
    var p: Array[Vector3] = [Vector3.LEFT, Vector3.RIGHT, Vector3.BACK]
    r.handed_over.connect(func(id): events.append(id))
    assert(r.start("A",p))
    assert(not r.start("B",p))
    r.cancel("A")
    assert(r.start("B",p))
    r.arrive("B",&"prep",p[1])
    r.finish("B",&"prep")
    assert(r._index == 0)
    for i in 3:
        r.arrive("B",Route.STEPS[i],p[i])
        r.finish("A",Route.STEPS[i])
        assert(r._working)
        r.finish("B",Route.STEPS[i])
        r.finish("B",Route.STEPS[i])
    assert(events == ["B"])
    p[1] = p[0]
    assert(not r.start("C",p))
    print("PASS shader uniforms, hinge, kitchen route")
    quit()
