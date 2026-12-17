class_name LightingManager
extends Node2D

## Unified lighting manager preparing DirectionalLight2D, PointLight2D, and LightOccluder2D
## for Modular Dynamic 2D World while remaining 100% compatible with GL Compatibility on Android.

@export var directional_light_enabled: bool = false:
	set(value):
		directional_light_enabled = value
		_sync_directional_light()

var directional_light: DirectionalLight2D = null

var _lighting_layer: Node2D = null
var _env_manager: EnvironmentManager = null
var _occluder_objects: Dictionary = {}
var _shadows_allowed: bool = true
var _occluders_allowed: bool = true


func setup(lighting_layer: Node2D, env_manager: EnvironmentManager = null) -> void:
	_lighting_layer = lighting_layer
	_env_manager = env_manager
	_ensure_directional_light()
	_sync_directional_light()


func register_occluder_object(world_object: WorldObject) -> void:
	if world_object == null or world_object.instance_id.is_empty():
		return
	_occluder_objects[world_object.instance_id] = world_object
	world_object.set_occluder_enabled(_occluders_allowed)


func unregister_occluder_object(instance_id: String) -> void:
	_occluder_objects.erase(instance_id)


func apply_quality_profile(profile: Dictionary) -> void:
	_shadows_allowed = bool(profile.get("directional_shadows", true))
	_occluders_allowed = bool(profile.get("occluders_enabled", true))
	_sync_directional_light()
	for obj: WorldObject in _occluder_objects.values():
		if is_instance_valid(obj):
			obj.set_occluder_enabled(_occluders_allowed)


func update_sun_angle_from_time(time_normalized: float) -> void:
	if directional_light == null:
		return
	# Smooth sun sweep from morning east to dusk west.
	directional_light.rotation = lerpf(-0.9, 0.9, clampf(time_normalized, 0.0, 1.0))


func get_occluder_count() -> int:
	return _occluder_objects.size()


func _ensure_directional_light() -> void:
	var parent_node: Node2D = _lighting_layer if _lighting_layer != null else self
	directional_light = parent_node.get_node_or_null("WorldDirectionalLight2D") as DirectionalLight2D
	if directional_light == null:
		directional_light = DirectionalLight2D.new()
		directional_light.name = "WorldDirectionalLight2D"
		directional_light.color = Color(1.0, 0.96, 0.88, 1.0)
		directional_light.energy = 0.18
		directional_light.blend_mode = Light2D.BLEND_MODE_ADD
		directional_light.range_layer_min = 0
		directional_light.range_layer_max = 0
		directional_light.range_item_cull_mask = 1
		directional_light.shadow_enabled = false
		parent_node.add_child(directional_light)


func _sync_directional_light() -> void:
	if directional_light == null:
		return
	directional_light.enabled = directional_light_enabled
	directional_light.visible = directional_light_enabled
	directional_light.shadow_enabled = directional_light_enabled and _shadows_allowed
