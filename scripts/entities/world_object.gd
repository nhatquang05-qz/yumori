class_name WorldObject
extends Node2D

## Modular Dynamic 2D World object instance.
## Composes visual nodes (Sprite2D / MeshInstance2D / Skeleton2D / Particles),
## foot anchor alignment, Y-sorting, LightOccluder2D, shadow config, continuous shader/animation
## parameters, wind influence, collision polygon, navigation obstacle, and interaction points.

var instance_id: String = ""
var object_data: WorldObjectData = null

var visual_root: Node2D = null
var primary_sprite: Sprite2D = null
var light_occluder: LightOccluder2D = null
var animation_player: AnimationPlayer = null


func configure(
	p_instance_id: String,
	data: WorldObjectData,
	texture: Texture2D = null
) -> void:
	instance_id = p_instance_id
	object_data = data
	name = "WorldObject_%s_%s" % [data.id, instance_id]
	y_sort_enabled = data.y_sorted

	if visual_root == null:
		visual_root = Node2D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)

	if texture != null:
		set_primary_texture(texture)

	_setup_light_occluder()


func set_primary_texture(texture: Texture2D) -> Sprite2D:
	if visual_root == null:
		visual_root = Node2D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)

	if primary_sprite == null or not is_instance_valid(primary_sprite):
		primary_sprite = Sprite2D.new()
		primary_sprite.name = "PrimarySprite"
		primary_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		visual_root.add_child(primary_sprite)

	if object_data != null and object_data.foot_anchored:
		AssetAnchorHelper.configure_sprite_foot_anchor(primary_sprite, texture, object_data.foot_margin_px)
	else:
		primary_sprite.centered = true
		primary_sprite.offset = Vector2.ZERO
		primary_sprite.texture = texture

	if object_data != null:
		if object_data.display_width > 0.0 and texture != null and texture.get_width() > 0:
			var s: float = object_data.display_width / float(texture.get_width())
			primary_sprite.scale = Vector2(s, s)
		else:
			primary_sprite.scale = object_data.scale

	return primary_sprite


func get_world_collision_polygon() -> PackedVector2Array:
	if object_data == null or not object_data.has_collision():
		return PackedVector2Array()
	return _to_world_polygon(object_data.collision_polygon)


func get_world_navigation_obstacle() -> PackedVector2Array:
	if object_data == null:
		return PackedVector2Array()
	if object_data.has_navigation_obstacle():
		return _to_world_polygon(object_data.navigation_obstacle)
	if object_data.has_collision():
		return _to_world_polygon(object_data.collision_polygon)
	return PackedVector2Array()


func get_world_interaction_points() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if object_data == null:
		return result
	for pt: Dictionary in object_data.interaction_points:
		var local_pos := Vector2(float(pt.get("x", 0.0)), float(pt.get("y", 0.0)))
		result.append({
			"id": str(pt.get("id", "default")),
			"world_position": global_position + local_pos,
			"facing": str(pt.get("facing", "south")),
			"radius": float(pt.get("radius", 32.0)),
		})
	return result


func set_occluder_enabled(enabled: bool) -> void:
	if light_occluder != null and is_instance_valid(light_occluder):
		light_occluder.visible = enabled


func _setup_light_occluder() -> void:
	if object_data == null or not object_data.has_light_occluder():
		return
	if light_occluder == null:
		light_occluder = LightOccluder2D.new()
		light_occluder.name = "LightOccluder2D"
		add_child(light_occluder)
	var occ_poly := OccluderPolygon2D.new()
	occ_poly.polygon = object_data.light_occluder_polygon
	light_occluder.occluder = occ_poly
	light_occluder.occluder_light_mask = 1


func _to_world_polygon(local_poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for pt: Vector2 in local_poly:
		out.append(global_position + pt)
	return out
