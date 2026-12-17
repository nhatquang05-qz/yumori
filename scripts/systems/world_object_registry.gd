class_name WorldObjectRegistry
extends RefCounted

## Data-driven registry for modular WorldObject definitions.
## Loads blueprints from data/world_objects.json and instantiates WorldObject nodes
## on-demand using AssetRegistry (never preloads all textures eagerly).

const DEFAULT_REGISTRY_PATH: String = "res://data/world_objects.json"

var _definitions_by_id: Dictionary = {}
var _definitions_by_category: Dictionary = {}


func load_from_json(path: String = DEFAULT_REGISTRY_PATH) -> bool:
	clear()
	if not FileAccess.file_exists(path):
		push_warning("WorldObjectRegistry: File not found: %s" % path)
		return false

	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var text: String = file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		push_warning("WorldObjectRegistry: Invalid JSON in %s" % path)
		return false

	var root_dict: Dictionary = json.data as Dictionary
	if not root_dict.has("objects") or not (root_dict["objects"] is Array):
		return false

	for raw: Variant in root_dict["objects"]:
		if raw is Dictionary:
			register_definition(WorldObjectData.from_dict(raw as Dictionary))
	return true


func register_definition(data: WorldObjectData) -> bool:
	if data == null or data.id.is_empty():
		return false
	if _definitions_by_id.has(data.id):
		push_warning("WorldObjectRegistry: Duplicate object ID '%s' ignored." % data.id)
		return false

	_definitions_by_id[data.id] = data
	if not _definitions_by_category.has(data.category):
		_definitions_by_category[data.category] = []
	(_definitions_by_category[data.category] as Array).append(data)
	return true


func clear() -> void:
	_definitions_by_id.clear()
	_definitions_by_category.clear()


func has_definition(object_id: String) -> bool:
	return _definitions_by_id.has(object_id)


func get_definition(object_id: String) -> WorldObjectData:
	return _definitions_by_id.get(object_id, null) as WorldObjectData


func get_definitions_by_category(category: String) -> Array[WorldObjectData]:
	var result: Array[WorldObjectData] = []
	if not _definitions_by_category.has(category):
		return result
	for item: WorldObjectData in _definitions_by_category[category]:
		result.append(item)
	return result


func get_definition_count() -> int:
	return _definitions_by_id.size()


func instantiate_object(
	object_id: String,
	instance_id: String,
	world_position: Vector2,
	asset_registry: AssetRegistry = null
) -> WorldObject:
	var data: WorldObjectData = get_definition(object_id)
	if data == null:
		push_warning("WorldObjectRegistry: Unknown object ID '%s'." % object_id)
		return null

	var tex: Texture2D = null
	if asset_registry != null and not data.asset_id.is_empty() and asset_registry.has_asset(data.asset_id):
		tex = asset_registry.load_texture(data.asset_id)

	var obj := WorldObject.new()
	obj.position = world_position
	obj.configure(instance_id, data, tex)
	return obj
