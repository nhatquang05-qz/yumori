class_name WorldNavigationManager
extends Node

## High-level navigation coordinator for Modular Dynamic 2D World.
## Wraps WorldNavigation (NavigationRegion2D), collects obstacle polygons from
## modular WorldObjects and terrain modules, and batches NavigationPolygon rebakes
## (at most once per frame when dirty) to keep Android CPU usage minimal.

var _world_navigation: WorldNavigation = null
var _dirty: bool = false


func setup(world_navigation: WorldNavigation) -> void:
	_world_navigation = world_navigation
	_dirty = false


func _process(_delta: float) -> void:
	if _dirty and _world_navigation != null:
		_dirty = false
		_world_navigation.rebuild_navigation_mesh()


func register_world_object_obstacle(world_object: WorldObject) -> bool:
	if _world_navigation == null or world_object == null or world_object.instance_id.is_empty():
		return false
	var poly: PackedVector2Array = world_object.get_world_navigation_obstacle()
	if poly.size() < 3:
		return false
	_world_navigation.register_dynamic_blocker(world_object.instance_id, poly, false)
	_dirty = true
	return true


func unregister_world_object_obstacle(instance_id: String) -> void:
	if _world_navigation == null or instance_id.is_empty():
		return
	_world_navigation.unregister_dynamic_blocker(instance_id, false)
	_dirty = true


func flush_rebake() -> void:
	if _dirty and _world_navigation != null:
		_dirty = false
		_world_navigation.rebuild_navigation_mesh()


func is_point_walkable(world_pos: Vector2) -> bool:
	return _world_navigation != null and _world_navigation.is_point_walkable(world_pos)


func get_world_navigation() -> WorldNavigation:
	return _world_navigation
