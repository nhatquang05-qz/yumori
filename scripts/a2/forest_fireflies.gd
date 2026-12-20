extends MultiMeshInstance3D
## Parent to Vegetation. Pass local positions above the surveyed forest floor.
var _mat := ShaderMaterial.new()
var _seconds := 0.0
var _still := false

func setup(anchors: PackedVector3Array) -> void:
    if anchors.is_empty():
        hide()
        set_process(false)
        return
    var rng := RandomNumberGenerator.new()
    rng.seed = 2525
    _mat.shader = preload("res://shaders/master_world/forest_fireflies.gdshader")
    var quad := QuadMesh.new()
    quad.size = Vector2.ONE * 0.49
    quad.material = _mat
    var batch := MultiMesh.new()
    batch.transform_format = MultiMesh.TRANSFORM_3D
    batch.use_custom_data = true
    batch.mesh = quad
    batch.instance_count = anchors.size() * 5
    for i in range(batch.instance_count):
        var center := anchors[i % anchors.size()]
        var offset := Vector3(rng.randf_range(-1.12,1.12),rng.randf_range(0.53,1.38),rng.randf_range(-0.36,0.36))
        batch.set_instance_transform(i,Transform3D(Basis.IDENTITY,center+offset))
        batch.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),1))
    multimesh = batch
    # Includes shader drift (up to 0.60 m) and camera-facing corners.
    extra_cull_margin = 1.2
    cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    sync(0.0,false,false)

func sync(night: float, low: bool, reduced: bool) -> void:
    if multimesh == null:
        return
    var level := smoothstep(0.34,0.9,night)
    visible = level > 0.001
    _still = reduced
    multimesh.visible_instance_count = int(multimesh.instance_count * 0.4) if low else -1
    _mat.set_shader_parameter("activity",level)
    _mat.set_shader_parameter("motion",0.0 if reduced else 1.0)
    set_process(visible and not reduced)

func _process(delta: float) -> void:
    if _still or not is_visible_in_tree():
        return
    _seconds += delta
    _mat.set_shader_parameter("clock_s",_seconds)
