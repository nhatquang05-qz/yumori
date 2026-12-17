class_name WorldNavigation
extends Node2D

## Walkable & blocked navigation system backed by Godot's NavigationRegion2D.
## Bakes a real triangulated NavigationPolygon from data/world_config.json so
## NavigationAgent2D finds valid paths along stone walkways and across the wooden bridge
## while avoiding water, rocks, cliffs, and building footprints.

signal navigation_mesh_rebuilt

@export_file("*.json") var config_path: String = WorldCoordinates.DEFAULT_CONFIG_PATH

var world_bounds: Rect2 = Rect2(-1080.0, -1920.0, 2160.0, 3840.0)
var agent_radius: float = 18.0
var walkable_zones: Array[PackedVector2Array] = []
var static_blocked_zones: Dictionary = {}
var dynamic_blocked_zones: Dictionary = {}

var entrance_point: Vector2 = Vector2(40.0, 1540.0)
var exit_point: Vector2 = Vector2(40.0, 1560.0)
var reception_point: Vector2 = Vector2(54.0, 1235.0)
var wander_points: Array[Vector2] = []

var _nav_region: NavigationRegion2D = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_ensure_nav_region()
	load_from_json(config_path)


func load_from_json(path: String = config_path) -> bool:
	if not FileAccess.file_exists(path):
		push_warning("WorldNavigation: Config file not found: %s" % path)
		return false

	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var text: String = file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		push_warning("WorldNavigation: Invalid JSON in %s" % path)
		return false

	apply_config_dict(json.data)
	return true


func apply_config_dict(data: Dictionary) -> void:
	walkable_zones.clear()
	static_blocked_zones.clear()
	wander_points.clear()

	if data.has("world_bounds") and data["world_bounds"] is Dictionary:
		var b: Dictionary = data["world_bounds"]
		world_bounds = Rect2(
			float(b.get("x", world_bounds.position.x)),
			float(b.get("y", world_bounds.position.y)),
			maxf(1.0, float(b.get("width", world_bounds.size.x))),
			maxf(1.0, float(b.get("height", world_bounds.size.y)))
		)

	if not data.has("navigation") or not (data["navigation"] is Dictionary):
		rebuild_navigation_mesh()
		return

	var nav: Dictionary = data["navigation"]
	agent_radius = maxf(4.0, float(nav.get("agent_radius", 18.0)))

	if nav.has("entrance_point") and nav["entrance_point"] is Dictionary:
		var ep: Dictionary = nav["entrance_point"]
		entrance_point = Vector2(float(ep.get("x", entrance_point.x)), float(ep.get("y", entrance_point.y)))

	if nav.has("exit_point") and nav["exit_point"] is Dictionary:
		var xp: Dictionary = nav["exit_point"]
		exit_point = Vector2(float(xp.get("x", exit_point.x)), float(xp.get("y", exit_point.y)))

	if nav.has("reception_point") and nav["reception_point"] is Dictionary:
		var rp: Dictionary = nav["reception_point"]
		reception_point = Vector2(float(rp.get("x", reception_point.x)), float(rp.get("y", reception_point.y)))

	if nav.has("wander_points") and nav["wander_points"] is Array:
		for raw_pt: Variant in nav["wander_points"]:
			if raw_pt is Dictionary:
				var d: Dictionary = raw_pt as Dictionary
				wander_points.append(Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0))))

	if nav.has("walkable_zones") and nav["walkable_zones"] is Array:
		for raw_poly: Variant in nav["walkable_zones"]:
			if raw_poly is Array:
				var poly: PackedVector2Array = _parse_polygon(raw_poly)
				if poly.size() >= 3:
					walkable_zones.append(poly)

	if nav.has("blocked_zones") and nav["blocked_zones"] is Array:
		for idx: int in range(nav["blocked_zones"].size()):
			var entry: Variant = nav["blocked_zones"][idx]
			if entry is Dictionary and entry.has("points") and entry["points"] is Array:
				var blocker_id: String = str(entry.get("id", "blocker_%d" % idx))
				var poly: PackedVector2Array = _parse_polygon(entry["points"])
				if poly.size() >= 3:
					static_blocked_zones[blocker_id] = poly

	rebuild_navigation_mesh()


func rebuild_navigation_mesh() -> void:
	_ensure_nav_region()

	var nav_poly := NavigationPolygon.new()
	nav_poly.agent_radius = agent_radius

	var source := NavigationMeshSourceGeometryData2D.new()
	for poly: PackedVector2Array in walkable_zones:
		if poly.size() >= 3:
			source.add_traversable_outline(poly)

	for blocker: PackedVector2Array in static_blocked_zones.values():
		if blocker.size() >= 3:
			source.add_obstruction_outline(blocker)

	for blocker: PackedVector2Array in dynamic_blocked_zones.values():
		if blocker.size() >= 3:
			source.add_obstruction_outline(blocker)

	NavigationServer2D.bake_from_source_geometry_data(nav_poly, source)
	_nav_region.navigation_polygon = nav_poly
	navigation_mesh_rebuilt.emit()


func get_navigation_region() -> NavigationRegion2D:
	_ensure_nav_region()
	return _nav_region


func get_navigation_map_rid() -> RID:
	if is_inside_tree():
		return get_world_2d().get_navigation_map()
	return RID()


func get_entrance_position() -> Vector2:
	return entrance_point


func get_exit_position() -> Vector2:
	return exit_point


func get_reception_position() -> Vector2:
	return reception_point


func get_random_wander_position(exclude_near: Vector2 = Vector2(INF, INF), min_dist: float = 120.0) -> Vector2:
	var candidates: Array[Vector2] = []
	for pt: Vector2 in wander_points:
		if not is_point_walkable(pt):
			continue
		if exclude_near.x < INF and pt.distance_to(exclude_near) < min_dist:
			continue
		candidates.append(pt)

	if candidates.is_empty():
		for pt: Vector2 in wander_points:
			if is_point_walkable(pt):
				candidates.append(pt)

	if candidates.is_empty():
		return reception_point

	var base: Vector2 = candidates[_rng.randi_range(0, candidates.size() - 1)]
	# Add subtle organic offset while staying walkable.
	for _attempt: int in range(6):
		var jitter := Vector2(_rng.randf_range(-48.0, 48.0), _rng.randf_range(-32.0, 32.0))
		var candidate: Vector2 = base + jitter
		if is_point_walkable(candidate):
			return candidate
	return base


func get_closest_navigable_point(world_pos: Vector2) -> Vector2:
	var map_rid: RID = get_navigation_map_rid()
	if map_rid.is_valid():
		return NavigationServer2D.map_get_closest_point(map_rid, world_pos)
	return world_pos


func register_dynamic_blocker(blocker_id: String, polygon: PackedVector2Array, rebake: bool = true) -> void:
	if blocker_id.is_empty() or polygon.size() < 3:
		return
	dynamic_blocked_zones[blocker_id] = polygon
	if rebake:
		rebuild_navigation_mesh()


func unregister_dynamic_blocker(blocker_id: String, rebake: bool = true) -> void:
	dynamic_blocked_zones.erase(blocker_id)
	if rebake:
		rebuild_navigation_mesh()


func is_point_walkable(world_pos: Vector2) -> bool:
	if not world_bounds.has_point(world_pos):
		return false

	if not walkable_zones.is_empty():
		var inside_walkable: bool = false
		for poly: PackedVector2Array in walkable_zones:
			if Geometry2D.is_point_in_polygon(world_pos, poly):
				inside_walkable = true
				break
		if not inside_walkable:
			return false

	for blocker_poly: PackedVector2Array in static_blocked_zones.values():
		if Geometry2D.is_point_in_polygon(world_pos, blocker_poly):
			return false

	for blocker_poly: PackedVector2Array in dynamic_blocked_zones.values():
		if Geometry2D.is_point_in_polygon(world_pos, blocker_poly):
			return false

	return true


func get_all_blocked_polygons() -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for poly: PackedVector2Array in static_blocked_zones.values():
		result.append(poly)
	for poly: PackedVector2Array in dynamic_blocked_zones.values():
		result.append(poly)
	return result


func _ensure_nav_region() -> void:
	if _nav_region == null:
		_nav_region = get_node_or_null("NavigationRegion2D") as NavigationRegion2D
	if _nav_region == null:
		_nav_region = NavigationRegion2D.new()
		_nav_region.name = "NavigationRegion2D"
		add_child(_nav_region)


func _parse_polygon(raw_points: Array) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for pt: Variant in raw_points:
		if pt is Array and pt.size() >= 2:
			poly.append(Vector2(float(pt[0]), float(pt[1])))
		elif pt is Dictionary:
			poly.append(Vector2(float(pt.get("x", 0.0)), float(pt.get("y", 0.0))))
	return poly
