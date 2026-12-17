class_name InterestPointRegistry3D
extends Node

## Central registry & smart selector for InterestPoint3D nodes in a Living Artwork 2.5D world.
## Prevents overcrowding by tracking reservations & occupancy across all points.

var _points_by_id: Dictionary = {}
var _all_points: Array[InterestPoint3D] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func scan_container(container: Node) -> int:
	_points_by_id.clear()
	_all_points.clear()
	if container == null:
		return 0
	_scan_recursive(container)
	return _all_points.size()


func register_point(point: InterestPoint3D) -> void:
	if point == null:
		return
	var id: String = point.point_id if not point.point_id.is_empty() else point.name
	point.point_id = id
	if not _all_points.has(point):
		_all_points.append(point)
	_points_by_id[id] = point


func unregister_point(point: InterestPoint3D) -> void:
	if point == null:
		return
	_all_points.erase(point)
	if _points_by_id.get(point.point_id) == point:
		_points_by_id.erase(point.point_id)


func get_point_by_id(id: String) -> InterestPoint3D:
	return _points_by_id.get(id, null) as InterestPoint3D


func get_all_points() -> Array[InterestPoint3D]:
	return _all_points.duplicate()


func get_points_by_type(point_type: InterestPoint3D.PointType, only_available: bool = true, guest_id: String = "") -> Array[InterestPoint3D]:
	var result: Array[InterestPoint3D] = []
	for pt: InterestPoint3D in _all_points:
		if not is_instance_valid(pt) or not pt.enabled:
			continue
		if pt.point_type != point_type:
			continue
		if only_available and not pt.has_available_slot(guest_id):
			continue
		result.append(pt)
	return result


func pick_point(
	allowed_types: Array,
	guest_id: String,
	current_pos: Vector3,
	exclude_id: String = "",
	nav_map: RID = RID()
) -> InterestPoint3D:
	var candidates: Array[InterestPoint3D] = []
	for pt: InterestPoint3D in _all_points:
		if not is_instance_valid(pt) or not pt.enabled:
			continue
		if not allowed_types.has(pt.point_type):
			continue
		if pt.point_id == exclude_id:
			continue
		if not pt.has_available_slot(guest_id):
			continue
		if nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0:
			var closest: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, pt.global_position)
			if Vector2(closest.x - pt.global_position.x, closest.z - pt.global_position.z).length() > 1.8:
				continue
		candidates.append(pt)

	if candidates.is_empty():
		return null

	# Score candidates: strongly prefer lower occupancy ratio & reasonable travel distance (avoid crowding)
	var scored: Array[Dictionary] = []
	for pt: InterestPoint3D in candidates:
		var load_ratio: float = float(pt.get_total_load()) / float(maxi(pt.capacity, 1))
		var dist: float = Vector2(pt.global_position.x - current_pos.x, pt.global_position.z - current_pos.z).length()
		var dist_penalty: float = 0.35 if dist < 1.5 else 0.0
		var score: float = load_ratio * 2.5 + dist_penalty + _rng.randf_range(0.0, 0.85)
		scored.append({"pt": pt, "score": score})

	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["score"]) < float(b["score"]))
	return scored[0]["pt"] as InterestPoint3D


func release_all_for_guest(guest_id: String) -> void:
	for pt: InterestPoint3D in _all_points:
		if is_instance_valid(pt):
			pt.release(guest_id)


func _scan_recursive(node: Node) -> void:
	if node is InterestPoint3D:
		register_point(node as InterestPoint3D)
	for child: Node in node.get_children():
		_scan_recursive(child)
