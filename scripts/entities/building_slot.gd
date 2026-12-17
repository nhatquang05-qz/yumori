class_name BuildingSlot
extends Node2D

## World anchor for a single building slot.
## Node position represents the standardized foot-anchor (ground contact center) for Y-sorting.

signal interacted(slot_id: String)

var slot_data: BuildingSlotData
var visual_anchor: Node2D
var _building_sprite: Sprite2D


func setup(data: BuildingSlotData) -> void:
	slot_data = data
	name = "Slot_%s" % data.id
	position = data.world_position
	y_sort_enabled = true

	if visual_anchor == null:
		visual_anchor = Node2D.new()
		visual_anchor.name = "VisualAnchor"
		add_child(visual_anchor)


func get_slot_id() -> String:
	return slot_data.id if slot_data != null else ""


func get_facing() -> String:
	return slot_data.facing if slot_data != null else "south"


func is_unlocked() -> bool:
	return slot_data.unlocked if slot_data != null else false


func set_unlocked(value: bool) -> void:
	if slot_data != null:
		slot_data.unlocked = value


func get_world_interaction_rect() -> Rect2:
	if slot_data == null:
		return Rect2(global_position, Vector2.ZERO)
	return Rect2(global_position + slot_data.interaction_rect.position, slot_data.interaction_rect.size)


func contains_world_point(world_pos: Vector2) -> bool:
	return get_world_interaction_rect().has_point(world_pos)


func set_building_texture(texture: Texture2D, foot_margin_px: float = 0.0) -> Sprite2D:
	if visual_anchor == null:
		visual_anchor = Node2D.new()
		visual_anchor.name = "VisualAnchor"
		add_child(visual_anchor)

	if _building_sprite == null or not is_instance_valid(_building_sprite):
		_building_sprite = Sprite2D.new()
		_building_sprite.name = "BuildingSprite"
		visual_anchor.add_child(_building_sprite)

	AssetAnchorHelper.configure_sprite_foot_anchor(_building_sprite, texture, foot_margin_px)
	return _building_sprite


func trigger_interaction() -> void:
	if slot_data == null:
		return
	interacted.emit(slot_data.id)
