class_name GLBAssetLoader
extends RefCounted

## Blender -> GLB/glTF -> Godot 4.4 3D asset loader for Yumori Hybrid 3D.
## Supports mesh/UV/PBR stylized materials, ground bottom-center pivot, -col collisions,
## AnimationPlayer tracks, vertex-color wind shader binding, and emissive material registration.

const FOLIAGE_WIND_SHADER_PATH: String = "res://shaders/hybrid_3d/foliage_wind_3d.gdshader"


static func load_glb_scene(
	glb_path: String,
	parent: Node3D = null,
	world_pos: Vector3 = Vector3.ZERO,
	env_3d: HybridEnvironment3D = null,
	enable_wind: bool = false
) -> Node3D:
	if glb_path.is_empty() or not ResourceLoader.exists(glb_path):
		push_warning("GLBAssetLoader: Model file not found: %s" % glb_path)
		return null

	var ext: String = glb_path.get_extension().to_lower()
	if ext != "glb" and ext != "gltf" and ext != "tscn":
		push_warning("GLBAssetLoader: Unsupported 3D model format '.%s' (%s)." % [ext, glb_path])
		return null

	var packed: PackedScene = ResourceLoader.load(glb_path, "", ResourceLoader.CACHE_MODE_REUSE) as PackedScene
	if packed == null:
		push_warning("GLBAssetLoader: Failed to load PackedScene from %s" % glb_path)
		return null

	var instance: Node3D = packed.instantiate() as Node3D
	if instance == null:
		return null

	instance.position = world_pos
	if parent != null:
		parent.add_child(instance)

	_configure_imported_hierarchy(instance, env_3d, enable_wind)
	return instance


static func _configure_imported_hierarchy(
	node: Node,
	env_3d: HybridEnvironment3D,
	enable_wind: bool
) -> void:
	if node is AnimationPlayer and env_3d != null:
		env_3d.register_building_animation(node as AnimationPlayer)

	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if enable_wind and ResourceLoader.exists(FOLIAGE_WIND_SHADER_PATH):
			_apply_wind_shader(mi)
		elif env_3d != null:
			_register_emissive_surfaces(mi, env_3d)

	for child: Node in node.get_children():
		_configure_imported_hierarchy(child, env_3d, enable_wind)


static func _apply_wind_shader(mesh_instance: MeshInstance3D) -> void:
	var shader: Shader = load(FOLIAGE_WIND_SHADER_PATH) as Shader
	if shader == null or mesh_instance.mesh == null:
		return

	var base_mat: Material = mesh_instance.get_active_material(0)
	var smat := ShaderMaterial.new()
	smat.shader = shader
	smat.set_shader_parameter("use_vertex_color_weight", true)
	if base_mat is StandardMaterial3D:
		var std: StandardMaterial3D = base_mat as StandardMaterial3D
		if std.albedo_texture != null:
			smat.set_shader_parameter("albedo_texture", std.albedo_texture)
		smat.set_shader_parameter("tint_color", std.albedo_color)
	mesh_instance.material_override = smat


static func _register_emissive_surfaces(mesh_instance: MeshInstance3D, env_3d: HybridEnvironment3D) -> void:
	if mesh_instance.mesh == null:
		return
	for surf_idx: int in range(mesh_instance.mesh.get_surface_count()):
		var mat: Material = mesh_instance.get_active_material(surf_idx)
		if mat is StandardMaterial3D:
			var std: StandardMaterial3D = mat as StandardMaterial3D
			if std.emission_enabled or std.resource_name.to_lower().find("emissive") != -1:
				var unique_mat: StandardMaterial3D = std.duplicate() as StandardMaterial3D
				mesh_instance.set_surface_override_material(surf_idx, unique_mat)
				env_3d.register_emissive_material(unique_mat)
