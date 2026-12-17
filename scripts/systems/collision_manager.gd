class_name CollisionManager
extends Node2D

## Centralized collision registry for modular Dynamic 2D World objects and terrain obstacles.
## Creates lightweight StaticBody2D + CollisionPolygon2D nodes on demand and provides
## fast spatial point queries without coupling to baked terrain images.

signal obstacle_registered(obstacle_id: String)
signal obstacle_unregistered(obstacle_id: String)

var _polygons_by_id: Dictionary = {}
var _bodies_by_id: Dictionary = {}


func register_obstacle(obstacle_id: String, world_polygon: PackedVector2Array, create_physics_body: bool = true) -> bool:
	if obstacle_id.is_empty() or world_polygon.size() < 3:
		return false

	unregister_obstacle(obstacle_id)
	_polygons_by_id[obstacle_id] = world_polygon

	if create_physics_body:
		var body := StaticBody2D.new()
		body.name = "Obstacle_%s" % obstacle_id
		var shape := CollisionPolygon2D.new()
		shape.polygon = world_polygon
		body.add_child(shape)
		add_child(body)
		_bodies_by_id[obstacle_id] = body

	obstacle_registered.emit(obstacle_id)
	return true


func register_world_object(world_object: WorldObject, create_physics_body: bool = true) -> bool:
	if world_object == null or world_object.instance_id.is_empty():
		return false
	var poly: PackedVector2Array = world_object.get_world_collision_polygon()
	if poly.size() < 3:
		return false
	return register_obstacle(world_object.instance_id, poly, create_physics_body)


func unregister_obstacle(obstacle_id: String) -> void:
	_polygons_by_id.erase(obstacle_id)
	if _bodies_by_id.has(obstacle_id):
		var body: Node = _bodies_by_id[obstacle_id] as Node
		_bodies_by_id.erase(obstacle_id)
		if body != null and is_instance_valid(body):
			body.queue_free()
		obstacle_unregistered.emit(obstacle_id)


func clear_all() -> void:
	for id_val: Variant in _polygons_by_id.keys().duplicate():
		unregister_obstacle(str(id_val))


func is_point_blocked(world_pos: Vector2) -> bool:
	for poly: PackedVector2Array in _polygons_by_id.values():
		if Geometry2D.is_point_in_polygon(world_pos, poly):
			return true
	return false


func get_blocking_ids_at(world_pos: Vector2) -> PackedStringArray:
	var hits := PackedStringArray()
	for id_key: String in _polygons_by_id.keys():
		var poly: PackedVector2Array = _polygons_by_id[id_key] as PackedVector2Array
		if Geometry2D.is_point_in_polygon(world_pos, poly):
			hits.append(id_key)
	return hits


func get_obstacle_count() -> int:
	return _polygons_by_id.size()
