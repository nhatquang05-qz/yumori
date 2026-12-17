class_name AnimalDatabase
extends RefCounted

## Data-driven registry for all 20 Yumori animal species loaded from data/animals.json.

const DEFAULT_DATABASE_PATH: String = "res://data/animals.json"

var _species_by_id: Dictionary = {}
var _species_order: Array[AnimalSpeciesData] = []


func load_from_json(path: String = DEFAULT_DATABASE_PATH) -> bool:
	clear()
	if not FileAccess.file_exists(path):
		push_error("AnimalDatabase: File not found: %s" % path)
		return false

	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("AnimalDatabase: Failed to open file: %s" % path)
		return false

	var text: String = file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		push_error("AnimalDatabase: Invalid JSON in %s" % path)
		return false

	var root_dict: Dictionary = json.data as Dictionary
	if not root_dict.has("animals") or not (root_dict["animals"] is Array):
		push_error("AnimalDatabase: Missing 'animals' array in %s" % path)
		return false

	for raw: Variant in root_dict["animals"]:
		if not (raw is Dictionary):
			continue
		var entry: AnimalSpeciesData = AnimalSpeciesData.from_dict(raw as Dictionary)
		if entry.id.is_empty():
			push_warning("AnimalDatabase: Skipping species with empty ID.")
			continue
		if _species_by_id.has(entry.id):
			push_warning("AnimalDatabase: Duplicate species ID '%s', skipping." % entry.id)
			continue
		_species_by_id[entry.id] = entry
		_species_order.append(entry)

	return true


func clear() -> void:
	_species_by_id.clear()
	_species_order.clear()


func get_species_count() -> int:
	return _species_order.size()


func has_species(species_id: String) -> bool:
	return _species_by_id.has(species_id)


func get_species(species_id: String) -> AnimalSpeciesData:
	return _species_by_id.get(species_id, null) as AnimalSpeciesData


func get_all_species() -> Array[AnimalSpeciesData]:
	return _species_order.duplicate()


func get_species_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for sp: AnimalSpeciesData in _species_order:
		ids.append(sp.id)
	return ids


func get_species_by_rarity(rarity: String) -> Array[AnimalSpeciesData]:
	var result: Array[AnimalSpeciesData] = []
	for sp: AnimalSpeciesData in _species_order:
		if sp.rarity == rarity:
			result.append(sp)
	return result
