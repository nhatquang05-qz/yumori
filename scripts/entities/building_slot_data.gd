class_name BuildingSlotData
extends Resource

## Data model for a single world building slot loaded from configuration.

@export var id: String = ""
@export var world_position: Vector2 = Vector2.ZERO
@export var facing: String = "south"
@export var interaction_rect: Rect2 = Rect2(-120.0, -120.0, 240.0, 160.0)
@export var unlocked: bool = false


static func from_dict(data: Dictionary) -> BuildingSlotData:
	var slot_data := BuildingSlotData.new()
	slot_data.id = str(data.get("id", ""))
	slot_data.facing = str(data.get("facing", "south"))
	slot_data.unlocked = bool(data.get("unlocked", false))

	if data.has("position") and data["position"] is Dictionary:
		var pos_dict: Dictionary = data["position"]
		slot_data.world_position = Vector2(
			float(pos_dict.get("x", 0.0)),
			float(pos_dict.get("y", 0.0))
		)

	if data.has("interaction_area") and data["interaction_area"] is Dictionary:
		var area: Dictionary = data["interaction_area"]
		slot_data.interaction_rect = Rect2(
			float(area.get("offset_x", -120.0)),
			float(area.get("offset_y", -120.0)),
			maxf(1.0, float(area.get("width", 240.0))),
			maxf(1.0, float(area.get("height", 160.0)))
		)

	return slot_data


func to_dict() -> Dictionary:
	return {
		"id": id,
		"position": {
			"x": world_position.x,
			"y": world_position.y,
		},
		"facing": facing,
		"interaction_area": {
			"offset_x": interaction_rect.position.x,
			"offset_y": interaction_rect.position.y,
			"width": interaction_rect.size.x,
			"height": interaction_rect.size.y,
		},
		"unlocked": unlocked,
	}
