class_name WindManager
extends Node

## Centralized continuous wind simulation for modular 2D foliage & Hybrid 3D vegetation.
## Drives 2D ShaderMaterial uniforms and 3D skeletal/particle foliage controllers (e.g. SakuraTree3D).

signal wind_changed(speed_scale: float, strength: float, direction_3d: Vector3)

const FOLIAGE_SHADER_PATH: String = "res://shaders/foliage_sway.gdshader"

@export var wind_enabled: bool = true
@export_range(0.0, 2.0, 0.05) var base_strength: float = 0.55
@export_range(0.0, 1.5, 0.05) var gust_strength: float = 0.08
@export_range(0.05, 2.0, 0.05) var gust_frequency: float = 0.11
@export_range(0.0, 3.0, 0.05) var wind_speed_scale: float = 0.45
@export var wind_direction_3d: Vector3 = Vector3(1.0, 0.0, 0.35)

var current_wind_intensity: float = 0.55
var current_wind_speed: float = 0.45
var sim_time: float = 0.0

var _foliage_shader: Shader = null
var _materials_by_id: Dictionary = {}
var _foliage_3d_nodes: Array[Node] = []
var _sim_time_materials: Array[ShaderMaterial] = []
var _elapsed: float = 0.0


func _ready() -> void:
	add_to_group("wind_manager")
	if ResourceLoader.exists(FOLIAGE_SHADER_PATH):
		_foliage_shader = load(FOLIAGE_SHADER_PATH) as Shader
	_sync_3d_foliage()


func _process(delta: float) -> void:
	# Pause-aware continuous world simulation clock (freezes cleanly when get_tree().paused = true!)
	sim_time += minf(delta, 0.05)
	_push_sim_time_materials()

	if not wind_enabled:
		return
	if _materials_by_id.is_empty() and _foliage_3d_nodes.is_empty():
		return

	_elapsed += delta
	var gust: float = (0.5 + 0.5 * sin(_elapsed * gust_frequency * TAU)) * gust_strength
	current_wind_intensity = clampf(base_strength + gust, 0.0, 2.5)
	current_wind_speed = maxf(0.0, wind_speed_scale * clampf(0.65 + current_wind_intensity * 0.45, 0.0, 2.8))

	for mat: ShaderMaterial in _materials_by_id.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("intensity", current_wind_intensity)

	_sync_3d_foliage()


func register_sim_time_material(mat: ShaderMaterial) -> void:
	if mat == null:
		return
	if not _sim_time_materials.has(mat):
		_sim_time_materials.append(mat)
	mat.set_shader_parameter("sim_time", sim_time)


func scan_and_register_sim_time_materials(root: Node) -> int:
	## Auto-registers all ShaderMaterials in a world tree that declare uniform `sim_time`.
	var count: int = 0
	if root == null:
		return 0
	if root is GeometryInstance3D:
		var mat: ShaderMaterial = (root as GeometryInstance3D).material_override as ShaderMaterial
		if mat != null and mat.shader != null:
			var code: String = mat.shader.code
			if code.contains("uniform float sim_time"):
				register_sim_time_material(mat)
				count += 1
	for child: Node in root.get_children():
		count += scan_and_register_sim_time_materials(child)
	return count


func get_sim_time() -> float:
	return sim_time


func _push_sim_time_materials() -> void:
	for i: int in range(_sim_time_materials.size() - 1, -1, -1):
		var mat: ShaderMaterial = _sim_time_materials[i]
		if not is_instance_valid(mat):
			_sim_time_materials.remove_at(i)
			continue
		mat.set_shader_parameter("sim_time", sim_time)


func set_wind_speed(speed: float) -> void:
	wind_speed_scale = clampf(speed, 0.0, 3.0)
	current_wind_speed = maxf(0.0, wind_speed_scale * clampf(0.65 + current_wind_intensity * 0.45, 0.0, 2.8)) if wind_enabled else 0.0
	_sync_3d_foliage()
	wind_changed.emit(current_wind_speed, current_wind_intensity if wind_enabled else 0.0, wind_direction_3d.normalized())


func set_wind_strength(strength: float) -> void:
	base_strength = clampf(strength, 0.0, 2.0)
	current_wind_intensity = clampf(base_strength, 0.0, 2.5) if wind_enabled else 0.0
	current_wind_speed = maxf(0.0, wind_speed_scale * clampf(0.65 + current_wind_intensity * 0.45, 0.0, 2.8)) if wind_enabled else 0.0
	for mat: ShaderMaterial in _materials_by_id.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("intensity", current_wind_intensity)
	_sync_3d_foliage()
	wind_changed.emit(current_wind_speed, current_wind_intensity, wind_direction_3d.normalized())


func set_wind_direction_3d(dir: Vector3) -> void:
	if dir.length_squared() > 0.0001:
		wind_direction_3d = dir.normalized()
		_sync_3d_foliage()
		wind_changed.emit(current_wind_speed, current_wind_intensity if wind_enabled else 0.0, wind_direction_3d)


func register_foliage_3d(node: Node) -> bool:
	if node == null or not node.has_method("apply_wind_state"):
		return false
	if not _foliage_3d_nodes.has(node):
		_foliage_3d_nodes.append(node)
	var dir: Vector3 = wind_direction_3d.normalized() if wind_direction_3d.length_squared() > 0.0001 else Vector3.RIGHT
	node.call("apply_wind_state", current_wind_speed if wind_enabled else 0.0, current_wind_intensity if wind_enabled else 0.0, dir)
	return true


func unregister_foliage_3d(node: Node) -> void:
	_foliage_3d_nodes.erase(node)


func get_registered_3d_count() -> int:
	return _foliage_3d_nodes.size()


func _sync_3d_foliage() -> void:
	if _foliage_3d_nodes.is_empty():
		return
	var dir: Vector3 = wind_direction_3d.normalized() if wind_direction_3d.length_squared() > 0.0001 else Vector3.RIGHT
	var eff_speed: float = current_wind_speed if wind_enabled else 0.0
	var eff_strength: float = current_wind_intensity if wind_enabled else 0.0
	for i: int in range(_foliage_3d_nodes.size() - 1, -1, -1):
		var node: Node = _foliage_3d_nodes[i]
		if not is_instance_valid(node):
			_foliage_3d_nodes.remove_at(i)
			continue
		node.call("apply_wind_state", eff_speed, eff_strength, dir)


func register_world_object(world_object: WorldObject) -> bool:
	if world_object == null or world_object.primary_sprite == null or world_object.object_data == null:
		return false
	if not world_object.object_data.is_wind_affected():
		return false
	if _foliage_shader == null and ResourceLoader.exists(FOLIAGE_SHADER_PATH):
		_foliage_shader = load(FOLIAGE_SHADER_PATH) as Shader
	if _foliage_shader == null:
		return false

	var wind_cfg: Dictionary = world_object.object_data.wind_influence
	var mat := ShaderMaterial.new()
	mat.shader = _foliage_shader
	mat.set_shader_parameter("wind_strength", float(wind_cfg.get("strength", 4.0)))
	mat.set_shader_parameter("wind_speed", float(wind_cfg.get("frequency", 1.3)))
	mat.set_shader_parameter("phase_offset", fmod(absf(world_object.position.x + world_object.position.y) * 0.013, TAU))
	mat.set_shader_parameter("intensity", current_wind_intensity if wind_enabled else 0.0)

	world_object.primary_sprite.material = mat
	_materials_by_id[world_object.instance_id] = mat
	return true


func unregister_world_object(instance_id: String) -> void:
	_materials_by_id.erase(instance_id)


func apply_quality_profile(profile: Dictionary) -> void:
	wind_enabled = bool(profile.get("wind_enabled", true))
	var val: float = current_wind_intensity if wind_enabled else 0.0
	for mat: ShaderMaterial in _materials_by_id.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("intensity", val)
	_sync_3d_foliage()


func get_registered_count() -> int:
	return _materials_by_id.size()
