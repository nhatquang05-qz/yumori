class_name WorldNavigation
extends Node2D

## Walkable and blocked region data foundation for future Animal AI.
## Uses data-driven polygons from world_config.json and allocation-free point queries.

@export_file("*.json") var config_path: String = WorldCoordinates.DEFAULT_CONFIG_PATH

var world_bounds: Rect2 = Rect2(-1080.0, -1920.0, 2160.0, 3840.0)
var walkable_zones: Array[PackedVector2Array] = []
var static_blocked_zones: Dictionary = {}
var dynamic_blocked_zones: Dictionary = {}


func _ready() -> void:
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

	if data.has("world_bounds") and data["world_bounds"] is Dictionary:
		var b: Dictionary = data["world_bounds"]
		world_bounds = Rect2(
			float(b.get("x", world_bounds.position.x)),
			float(b.get("y", world_bounds.position.y)),
			maxf(1.0, float(b.get("width", world_bounds.size.x))),
			maxf(1.0, float(b.get("height", world_bounds.size.y)))
		)

	if not data.has("navigation") or not (data["navigation"] is Dictionary):
		return

	var nav: Dictionary = data["navigation"]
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


func register_dynamic_blocker(blocker_id: String, polygon: PackedVector2Array) -> void:
	if blocker_id.is_empty() or polygon.size() < 3:
		return
	dynamic_blocked_zones[blocker_id] = polygon


func unregister_dynamic_blocker(blocker_id: String) -> void:
	dynamic_blocked_zones.erase(blocker_id)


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


func _parse_polygon(raw_points: Array) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for pt: Variant in raw_points:
		if pt is Array and pt.size() >= 2:
			poly.append(Vector2(float(pt[0]), float(pt[1])))
		elif pt is Dictionary:
			poly.append(Vector2(float(pt.get("x", 0.0)), float(pt.get("y", 0.0))))
	return poly
