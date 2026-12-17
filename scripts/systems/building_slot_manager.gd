class_name BuildingSlotManager
extends Node2D

## Loads and manages data-driven building slots inside WorldRoot (Y-sorted).
## Scope: slot registration, lookup, and interaction hit-testing only (no construction/economy).

signal slots_loaded(slot_count: int)
signal slot_selected(slot_id: String)

const DEFAULT_CONFIG_PATH: String = "res://data/building_slots.json"

@export_file("*.json") var config_path: String = DEFAULT_CONFIG_PATH

var _slots_by_id: Dictionary = {}
var _slot_order: Array[BuildingSlot] = []


func _ready() -> void:
	y_sort_enabled = true
	load_slots(config_path)


func load_slots(path: String = config_path) -> bool:
	_clear_slots()

	if not FileAccess.file_exists(path):
		push_error("BuildingSlotManager: Config file not found: %s" % path)
		return false

	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("BuildingSlotManager: Failed to open config file: %s" % path)
		return false

	var text: String = file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		push_error("BuildingSlotManager: Invalid JSON in %s" % path)
		return false

	var root_dict: Dictionary = json.data
	if not root_dict.has("slots") or not (root_dict["slots"] is Array):
		push_error("BuildingSlotManager: Missing 'slots' array in %s" % path)
		return false

	for entry: Variant in root_dict["slots"]:
		if not (entry is Dictionary):
			continue
		var slot_data: BuildingSlotData = BuildingSlotData.from_dict(entry as Dictionary)
		if slot_data.id.is_empty():
			push_warning("BuildingSlotManager: Skipping slot with empty ID.")
			continue
		if _slots_by_id.has(slot_data.id):
			push_warning("BuildingSlotManager: Duplicate slot ID '%s', skipping." % slot_data.id)
			continue

		var slot_node := BuildingSlot.new()
		slot_node.setup(slot_data)
		slot_node.interacted.connect(_on_slot_interacted)
		add_child(slot_node)
		_slots_by_id[slot_data.id] = slot_node
		_slot_order.append(slot_node)

	slots_loaded.emit(_slot_order.size())
	return true


func get_slot(slot_id: String) -> BuildingSlot:
	return _slots_by_id.get(slot_id, null) as BuildingSlot


func get_all_slots() -> Array[BuildingSlot]:
	return _slot_order.duplicate()


func get_slot_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for slot: BuildingSlot in _slot_order:
		ids.append(slot.get_slot_id())
	return ids


func is_slot_unlocked(slot_id: String) -> bool:
	var slot: BuildingSlot = get_slot(slot_id)
	return slot != null and slot.is_unlocked()


func find_slot_at_world_position(world_pos: Vector2) -> BuildingSlot:
	# Iterate front-to-back (higher Y first) so overlapping interaction zones pick the foreground slot.
	var best_slot: BuildingSlot = null
	var best_y: float = -INF
	for slot: BuildingSlot in _slot_order:
		if slot.contains_world_point(world_pos):
			if slot.global_position.y >= best_y:
				best_y = slot.global_position.y
				best_slot = slot
	return best_slot


func _on_slot_interacted(slot_id: String) -> void:
	slot_selected.emit(slot_id)


func _clear_slots() -> void:
	for slot: BuildingSlot in _slot_order:
		if is_instance_valid(slot):
			slot.queue_free()
	_slot_order.clear()
	_slots_by_id.clear()
