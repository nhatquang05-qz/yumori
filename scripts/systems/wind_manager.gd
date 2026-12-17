class_name WindManager
extends Node

## Centralized continuous wind simulation for modular foliage & cloth WorldObjects.
## Drives ShaderMaterial uniforms continuously (no sprite frame animation for trees/bamboo).

const FOLIAGE_SHADER_PATH: String = "res://shaders/foliage_sway.gdshader"

@export var wind_enabled: bool = true
@export_range(0.0, 2.0, 0.05) var base_strength: float = 1.0
@export_range(0.0, 1.5, 0.05) var gust_strength: float = 0.35
@export_range(0.05, 2.0, 0.05) var gust_frequency: float = 0.25

var current_wind_intensity: float = 1.0

var _foliage_shader: Shader = null
var _materials_by_id: Dictionary = {}
var _elapsed: float = 0.0


func _ready() -> void:
	if ResourceLoader.exists(FOLIAGE_SHADER_PATH):
		_foliage_shader = load(FOLIAGE_SHADER_PATH) as Shader


func _process(delta: float) -> void:
	if not wind_enabled or _materials_by_id.is_empty():
		return

	_elapsed += delta
	var gust: float = (0.5 + 0.5 * sin(_elapsed * gust_frequency * TAU)) * gust_strength
	current_wind_intensity = clampf(base_strength + gust, 0.0, 2.0)

	for mat: ShaderMaterial in _materials_by_id.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("intensity", current_wind_intensity)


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


func get_registered_count() -> int:
	return _materials_by_id.size()
