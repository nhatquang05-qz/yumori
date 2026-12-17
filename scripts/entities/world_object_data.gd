class_name WorldObjectData
extends Resource

## Data-driven blueprint for a modular Dynamic 2D World object.
## Encapsulates visual, foot-anchor, collision, navigation, Y-sorting,
## light occluder, shadow, continuous animation, wind, and interaction metadata.

const VALID_CATEGORIES: PackedStringArray = [
	"terrain_module",
	"path",
	"stream_bank",
	"water_body",
	"cliff",
	"foliage",
	"prop",
	"building",
	"light_source",
]

@export var id: String = ""
@export var category: String = "prop"
@export var asset_id: String = ""
@export var visual_type: String = "sprite2d" # sprite2d, mesh2d, skeleton2d, particles2d
@export var y_sorted: bool = true
@export var foot_anchored: bool = true
@export var foot_margin_px: float = 0.0
@export var display_width: float = 0.0
@export var scale: Vector2 = Vector2.ONE

@export var collision_polygon: PackedVector2Array = PackedVector2Array()
@export var navigation_obstacle: PackedVector2Array = PackedVector2Array()
@export var light_occluder_polygon: PackedVector2Array = PackedVector2Array()

@export var shadow_config: Dictionary = {
	"enabled": false,
	"offset_x": 0.0,
	"offset_y": 6.0,
	"opacity": 0.25,
}
@export var animation_params: Dictionary = {}
@export var wind_influence: Dictionary = {
	"enabled": false,
	"strength": 4.0,
	"frequency": 1.3,
	"stiffness": 1.0,
}
@export var interaction_points: Array[Dictionary] = []


static func from_dict(data: Dictionary) -> WorldObjectData:
	var item := WorldObjectData.new()
	item.id = str(data.get("id", ""))
	item.category = str(data.get("category", "prop"))
	item.asset_id = str(data.get("asset_id", ""))
	item.visual_type = str(data.get("visual_type", "sprite2d"))
	item.y_sorted = bool(data.get("y_sorted", true))
	item.foot_anchored = bool(data.get("foot_anchored", true))
	item.foot_margin_px = float(data.get("foot_margin_px", 0.0))
	item.display_width = float(data.get("display_width", 0.0))

	if data.has("scale") and data["scale"] is Dictionary:
		var sc: Dictionary = data["scale"]
		item.scale = Vector2(float(sc.get("x", 1.0)), float(sc.get("y", 1.0)))

	item.collision_polygon = _parse_poly(data.get("collision_polygon", []))
	item.navigation_obstacle = _parse_poly(data.get("navigation_obstacle", []))
	item.light_occluder_polygon = _parse_poly(data.get("light_occluder_polygon", []))

	if data.has("shadow_config") and data["shadow_config"] is Dictionary:
		item.shadow_config = (data["shadow_config"] as Dictionary).duplicate(true)
	if data.has("animation_params") and data["animation_params"] is Dictionary:
		item.animation_params = (data["animation_params"] as Dictionary).duplicate(true)
	if data.has("wind_influence") and data["wind_influence"] is Dictionary:
		item.wind_influence = (data["wind_influence"] as Dictionary).duplicate(true)

	if data.has("interaction_points") and data["interaction_points"] is Array:
		for raw_pt: Variant in data["interaction_points"]:
			if raw_pt is Dictionary:
				item.interaction_points.append((raw_pt as Dictionary).duplicate(true))

	return item


func has_collision() -> bool:
	return collision_polygon.size() >= 3


func has_navigation_obstacle() -> bool:
	return navigation_obstacle.size() >= 3


func has_light_occluder() -> bool:
	return light_occluder_polygon.size() >= 3


func is_wind_affected() -> bool:
	return bool(wind_influence.get("enabled", false))


static func _parse_poly(raw: Variant) -> PackedVector2Array:
	var result := PackedVector2Array()
	if not (raw is Array):
		return result
	for pt: Variant in (raw as Array):
		if pt is Array and (pt as Array).size() >= 2:
			result.append(Vector2(float(pt[0]), float(pt[1])))
		elif pt is Dictionary:
			result.append(Vector2(float((pt as Dictionary).get("x", 0.0)), float((pt as Dictionary).get("y", 0.0))))
	return result
