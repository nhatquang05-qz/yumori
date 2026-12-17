class_name ConceptArt
extends RefCounted

const ROOT := "res://assets/concept_a/"
const SERVICE_LAYER := 1 << 6

static func texture(file: String) -> Texture2D:
	return load(ROOT + file + ".png") as Texture2D


static func optional_texture(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Width includes transparent canvas margins. UV origin is the upper left.
static func card(parent: Node3D, file: String, width: float, at: Vector3, pivot := Vector2(0.5, 0.94)) -> Sprite3D:
	var sp := Sprite3D.new()
	sp.name = file.get_file()
	sp.texture = texture(file)
	sp.pixel_size = width / sp.texture.get_width()
	sp.offset = (Vector2(0.5, 0.5) - pivot) * sp.texture.get_size() * Vector2(1, -1)
	sp.position = at
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sp.alpha_scissor_threshold = 0.35
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sp)
	return sp


static func blocker(parent: Node3D, label: String, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.position = at
	body.collision_layer = 1 | SERVICE_LAYER
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	body.add_child(collision)
	parent.add_child(body)


static func cloth_or_foliage(parent: Node3D, file: String, size: Vector2, base: Vector3, hanging := false) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = file.get_file()
	mesh.mesh = LivingArtworkProp3D.build_subdivided_quad(size.x, size.y, 12, 10)
	var mat := ShaderMaterial.new()
	if hanging:
		mat.shader = preload("res://shaders/master_world/master_staff_noren.gdshader")
		mat.set_shader_parameter("curtain_sway", true)
	else:
		mat.shader = preload("res://shaders/living_artwork/living_vegetation_25d.gdshader")
		mat.set_shader_parameter("use_wind_mask", false)
		mat.set_shader_parameter("root_anchor_uv_y", 0.91)
		mat.set_shader_parameter("random_phase", base.x + base.z)
	mat.set_shader_parameter("albedo_texture", texture(file))
	mesh.material_override = mat
	mesh.position = base
	parent.add_child(mesh)
	return mesh
