class_name DecorManager2D
extends Node2D

## Lightweight 2D adapter for Garden / DecorManager so ConceptHUD's Decor & Shop
## tabs work seamlessly without requiring NavigationRegion3D or 3D raycasts.

signal decor_changed()

var placed_items: Array[Dictionary] = []
var _preview_active: bool = false


func is_preview_active() -> bool:
	return _preview_active


func get_placed_decor() -> Array[Dictionary]:
	return placed_items


func get_placed_count(decor_id: String = "") -> int:
	if decor_id.is_empty():
		return placed_items.size()
	var c: int = 0
	for item: Dictionary in placed_items:
		if str(item.get("id", "")) == decor_id:
			c += 1
	return c


func get_placed_instances(decor_id: String = "") -> Array[Dictionary]:
	if decor_id.is_empty():
		return placed_items.duplicate(true)
	var out: Array[Dictionary] = []
	for item: Dictionary in placed_items:
		if str(item.get("id", "")) == decor_id:
			out.append(item)
	return out


func has_decor_placed(decor_id: String) -> bool:
	return get_placed_count(decor_id) > 0


func place_decor(decor_id: String, world_pos: Vector3 = Vector3.ZERO) -> bool:
	placed_items.append({"id": decor_id, "pos": [world_pos.x, world_pos.y, world_pos.z]})
	decor_changed.emit()
	return true


func remove_decor(decor_id: String) -> bool:
	for i: int in range(placed_items.size() - 1, -1, -1):
		if str(placed_items[i].get("id", "")) == decor_id:
			placed_items.remove_at(i)
			decor_changed.emit()
			return true
	return false


func start_placement_preview(_decor_id: String) -> void:
	_preview_active = false


func cancel_placement_preview() -> void:
	_preview_active = false
