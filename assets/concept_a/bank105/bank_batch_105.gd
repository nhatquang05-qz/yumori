extends RefCounted
## Static batch for new bank props. All positions are local to the parent.
## Facing is an orthonormal basis. Position is the point of support, not the card center.
const FILE := "res://assets/concept_a/bank105/bank_105"
var entries: Dictionary = {}
var _tool := SurfaceTool.new()
var _count := 0

func _init() -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE + ".json"))
	entries = meta.items
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

func append_prop(key: String, support: Vector3, facing: Basis, width_m := -1.0, flip := false, rock := false) -> void:
	var spec: Dictionary = entries[key]
	var r: Array = spec.rect
	var pin: Array = spec.pivot
	var w := width_m if width_m > 0 else float(spec.width_m)
	var h := w * float(r[3]) / float(r[2])
	for uv: Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
		# Mirror the atlas coordinates, keeping front faces lit on both banks.
		var x := (uv.x - (1.0 - float(pin[0]) if flip else float(pin[0]))) * w
		var tex_x := 1.0 - uv.x if flip else uv.x
		var y := (float(pin[1]) - uv.y) * h
		var pixel := Vector2(float(r[0])+0.5+tex_x*(float(r[2])-1.0),float(r[1])+0.5+uv.y*(float(r[3])-1.0))
		_tool.set_uv(pixel / 1024.0)
		# Signed height above the support. Other accents retain their original depth.
		_tool.set_uv2(Vector2(y, 1.0) if rock else Vector2.ZERO)
		_tool.set_normal(facing.z.normalized())
		_tool.add_vertex(support + facing * Vector3(x,y,0))
	_count += 1

func finish(parent: Node3D) -> MeshInstance3D:
	if _count == 0:
		return null
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/master_world/bank_depth.gdshader")
	mat.set_shader_parameter("paint", load(FILE + ".png"))
	mat.set_shader_parameter("atlas", true)
	var node := MeshInstance3D.new()
	node.name = "BankAccents105"
	node.mesh = _tool.commit()
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
