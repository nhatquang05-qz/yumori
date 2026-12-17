class_name WorldCoordinates
extends RefCounted

## Standardized Isometric 2.5D coordinate system and screen/world conversion utilities.
## All entity positions use the foot-anchor convention (bottom-center of ground contact).

const DEFAULT_CONFIG_PATH: String = "res://data/world_config.json"

var world_bounds: Rect2 = Rect2(-1080.0, -1920.0, 2160.0, 3840.0)
var tile_width: float = 128.0
var tile_height: float = 64.0
var iso_origin: Vector2 = Vector2.ZERO


func load_from_json(config_path: String = DEFAULT_CONFIG_PATH) -> bool:
	if not FileAccess.file_exists(config_path):
		push_warning("WorldCoordinates: Config file not found: %s" % config_path)
		return false

	var file: FileAccess = FileAccess.open(config_path, FileAccess.READ)
	if file == null:
		push_warning("WorldCoordinates: Could not open config file: %s" % config_path)
		return false

	var text: String = file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		push_warning("WorldCoordinates: Invalid JSON in %s" % config_path)
		return false

	apply_config_dict(json.data)
	return true


func apply_config_dict(data: Dictionary) -> void:
	if data.has("world_bounds") and data["world_bounds"] is Dictionary:
		var b: Dictionary = data["world_bounds"]
		world_bounds = Rect2(
			float(b.get("x", world_bounds.position.x)),
			float(b.get("y", world_bounds.position.y)),
			maxf(1.0, float(b.get("width", world_bounds.size.x))),
			maxf(1.0, float(b.get("height", world_bounds.size.y)))
		)

	if data.has("isometric") and data["isometric"] is Dictionary:
		var iso: Dictionary = data["isometric"]
		tile_width = maxf(1.0, float(iso.get("tile_width", tile_width)))
		tile_height = maxf(1.0, float(iso.get("tile_height", tile_height)))
		iso_origin = Vector2(
			float(iso.get("origin_x", iso_origin.x)),
			float(iso.get("origin_y", iso_origin.y))
		)


func iso_to_world(iso_pos: Vector2) -> Vector2:
	var half_w: float = tile_width * 0.5
	var half_h: float = tile_height * 0.5
	return Vector2(
		iso_origin.x + (iso_pos.x - iso_pos.y) * half_w,
		iso_origin.y + (iso_pos.x + iso_pos.y) * half_h
	)


func world_to_iso(world_pos: Vector2) -> Vector2:
	var local: Vector2 = world_pos - iso_origin
	var half_w: float = tile_width * 0.5
	var half_h: float = tile_height * 0.5
	var norm_x: float = local.x / half_w
	var norm_y: float = local.y / half_h
	return Vector2(
		(norm_x + norm_y) * 0.5,
		(norm_y - norm_x) * 0.5
	)


func clamp_to_world_bounds(world_pos: Vector2) -> Vector2:
	return Vector2(
		clampf(world_pos.x, world_bounds.position.x, world_bounds.end.x),
		clampf(world_pos.y, world_bounds.position.y, world_bounds.end.y)
	)


func is_within_world_bounds(world_pos: Vector2) -> bool:
	return world_bounds.has_point(world_pos)


static func screen_to_world(screen_pos: Vector2, viewport: Viewport) -> Vector2:
	if viewport == null:
		return screen_pos
	return viewport.get_canvas_transform().affine_inverse() * screen_pos


static func world_to_screen(world_pos: Vector2, viewport: Viewport) -> Vector2:
	if viewport == null:
		return world_pos
	return viewport.get_canvas_transform() * world_pos


static func should_render_in_front(node_a: Node2D, node_b: Node2D) -> bool:
	if node_a == null or node_b == null:
		return false
	return node_a.global_position.y > node_b.global_position.y


static func enforce_y_sort_hierarchy(root: Node2D) -> void:
	if root == null:
		return
	root.y_sort_enabled = true
	for child: Node in root.get_children():
		if child is Node2D:
			(child as Node2D).y_sort_enabled = true
