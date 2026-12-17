class_name WaterManager
extends Node

## Centralized continuous water shader & region manager for Modular Dynamic 2D World.
## Uses continuous ShaderMaterial (water_surface.gdshader / stream.gdshader) instead of
## frame-flipped sprites for modular water surfaces and streams.

const WATER_SHADER_PATH: String = "res://shaders/water_surface.gdshader"

@export var water_shader_enabled: bool = true

var _water_shader: Shader = null
var _water_materials: Dictionary = {}
var _water_regions: Dictionary = {}


func _ready() -> void:
	if ResourceLoader.exists(WATER_SHADER_PATH):
		_water_shader = load(WATER_SHADER_PATH) as Shader


func register_water_sprite(
	water_id: String,
	sprite: Sprite2D,
	flow_speed: float = 0.0,
	region_bounds: Rect2 = Rect2()
) -> bool:
	if water_id.is_empty() or sprite == null:
		return false
	if _water_shader == null and ResourceLoader.exists(WATER_SHADER_PATH):
		_water_shader = load(WATER_SHADER_PATH) as Shader

	if sprite.material is ShaderMaterial:
		_water_materials[water_id] = sprite.material as ShaderMaterial
	elif _water_shader != null:
		var mat := ShaderMaterial.new()
		mat.shader = _water_shader
		mat.set_shader_parameter("flow_speed", flow_speed)
		mat.set_shader_parameter("intensity", 1.0 if water_shader_enabled else 0.0)
		sprite.material = mat
		_water_materials[water_id] = mat

	if region_bounds.size.x > 0.0 and region_bounds.size.y > 0.0:
		_water_regions[water_id] = region_bounds
	return true


func unregister_water_sprite(water_id: String) -> void:
	_water_materials.erase(water_id)
	_water_regions.erase(water_id)


func apply_quality_profile(profile: Dictionary) -> void:
	water_shader_enabled = bool(profile.get("water_shader_enabled", true))
	var val: float = 1.0 if water_shader_enabled else 0.0
	for mat: ShaderMaterial in _water_materials.values():
		if is_instance_valid(mat) and mat.shader == _water_shader:
			mat.set_shader_parameter("intensity", val)


func get_registered_water_count() -> int:
	return _water_materials.size()
