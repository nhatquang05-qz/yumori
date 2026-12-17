class_name AnimalSpeciesData
extends Resource

## Data-driven definition for one animal species loaded from data/animals.json.

@export var id: String = ""
@export var display_name: String = ""
@export var species: String = ""
@export var rarity: String = "common"
@export var description: String = ""
@export var personality: String = "calm"
@export var resort_preferences: PackedStringArray = PackedStringArray()
@export var move_speed: float = 60.0
@export var size_scale: float = 1.0
@export var unlock_condition: Dictionary = {}
@export var asset_ids: Dictionary = {}
@export var animation_fps: Dictionary = {}


static func from_dict(data: Dictionary) -> AnimalSpeciesData:
	var item := AnimalSpeciesData.new()
	item.id = str(data.get("id", ""))
	item.display_name = str(data.get("display_name", item.id.capitalize()))
	item.species = str(data.get("species", item.display_name))
	item.rarity = str(data.get("rarity", "common"))
	item.description = str(data.get("description", ""))
	item.personality = str(data.get("personality", "calm"))
	item.move_speed = maxf(1.0, float(data.get("move_speed", 60.0)))
	item.size_scale = maxf(0.1, float(data.get("size_scale", 1.0)))

	if data.has("resort_preferences") and data["resort_preferences"] is Array:
		var prefs := PackedStringArray()
		for p: Variant in data["resort_preferences"]:
			prefs.append(str(p))
		item.resort_preferences = prefs

	if data.has("unlock_condition") and data["unlock_condition"] is Dictionary:
		item.unlock_condition = (data["unlock_condition"] as Dictionary).duplicate(true)

	if data.has("asset_ids") and data["asset_ids"] is Dictionary:
		item.asset_ids = (data["asset_ids"] as Dictionary).duplicate(true)

	if data.has("animation_fps") and data["animation_fps"] is Dictionary:
		item.animation_fps = (data["animation_fps"] as Dictionary).duplicate(true)

	return item


func get_asset_id(state: String) -> String:
	if asset_ids.has(state):
		return str(asset_ids[state])
	return "chr_%s_%s" % [id, state]


func get_state_fps(state: String, fallback_fps: float = 0.0) -> float:
	if animation_fps.has(state):
		var configured: float = float(animation_fps[state])
		if configured > 0.0:
			return configured
	return fallback_fps
