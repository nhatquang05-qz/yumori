class_name AssetEntry
extends Resource

## Metadata record for a single registered asset in Yumori's AssetRegistry.

const VALID_TYPES: PackedStringArray = [
	"branding",
	"background",
	"terrain",
	"water",
	"foreground",
	"building",
	"character",
	"decoration",
	"effect",
	"ui",
	"ui_ninepatch",
	"atlas",
	"font",
	"audio",
]

const EXPECTED_PATH_PREFIXES: Dictionary = {
	"branding": "res://assets/branding/",
	"background": "res://assets/environment/background/",
	"terrain": "res://assets/environment/terrain/",
	"water": "res://assets/environment/water/",
	"foreground": "res://assets/environment/foreground/",
	"building": "res://assets/buildings/",
	"character": "res://assets/characters/",
	"decoration": "res://assets/decorations/",
	"effect": "res://assets/effects/",
	"ui": "res://assets/ui/",
	"ui_ninepatch": "res://assets/ui/",
	"atlas": "res://assets/",
	"font": "res://assets/fonts/",
	"audio": "res://assets/audio/",
}

@export var id: String = ""
@export var asset_type: String = ""
@export var path: String = ""
@export var size: Vector2i = Vector2i.ZERO
@export var anchor: Vector2 = Vector2(0.5, 1.0)
@export var foot_margin_px: float = 0.0
@export var scale: Vector2 = Vector2.ONE

# Optional type-specific metadata.
@export var building_id: String = ""
@export var level: int = 1
@export var layer_order: int = 0
@export var atlas_region: Rect2i = Rect2i(0, 0, 0, 0)
@export var nine_patch_margins: Dictionary = {}
@export var animation: Dictionary = {}
@export var fx_frames: Dictionary = {}


static func from_dict(data: Dictionary) -> AssetEntry:
	var entry := AssetEntry.new()
	entry.id = str(data.get("id", ""))
	entry.asset_type = str(data.get("type", ""))
	entry.path = str(data.get("path", ""))
	entry.foot_margin_px = float(data.get("foot_margin_px", 0.0))
	entry.building_id = str(data.get("building_id", ""))
	entry.level = int(data.get("level", 1))
	entry.layer_order = int(data.get("layer_order", 0))

	if data.has("size") and data["size"] is Dictionary:
		var s: Dictionary = data["size"]
		entry.size = Vector2i(int(s.get("w", s.get("width", 0))), int(s.get("h", s.get("height", 0))))

	if data.has("anchor") and data["anchor"] is Dictionary:
		var a: Dictionary = data["anchor"]
		entry.anchor = Vector2(float(a.get("x", 0.5)), float(a.get("y", 1.0)))

	if data.has("scale"):
		var raw_scale: Variant = data["scale"]
		if raw_scale is Dictionary:
			var sc: Dictionary = raw_scale
			entry.scale = Vector2(float(sc.get("x", 1.0)), float(sc.get("y", 1.0)))
		elif raw_scale is float or raw_scale is int:
			var uniform_scale: float = float(raw_scale)
			entry.scale = Vector2(uniform_scale, uniform_scale)

	if data.has("atlas_region") and data["atlas_region"] is Dictionary:
		var r: Dictionary = data["atlas_region"]
		entry.atlas_region = Rect2i(
			int(r.get("x", 0)),
			int(r.get("y", 0)),
			int(r.get("w", r.get("width", 0))),
			int(r.get("h", r.get("height", 0)))
		)

	if data.has("nine_patch_margins") and data["nine_patch_margins"] is Dictionary:
		entry.nine_patch_margins = (data["nine_patch_margins"] as Dictionary).duplicate(true)

	if data.has("animation") and data["animation"] is Dictionary:
		entry.animation = (data["animation"] as Dictionary).duplicate(true)

	if data.has("fx_frames") and data["fx_frames"] is Dictionary:
		entry.fx_frames = (data["fx_frames"] as Dictionary).duplicate(true)

	return entry


func to_dict() -> Dictionary:
	var result: Dictionary = {
		"id": id,
		"type": asset_type,
		"path": path,
		"size": {"w": size.x, "h": size.y},
		"anchor": {"x": anchor.x, "y": anchor.y},
		"foot_margin_px": foot_margin_px,
		"scale": {"x": scale.x, "y": scale.y},
	}
	if not building_id.is_empty():
		result["building_id"] = building_id
		result["level"] = level
	if layer_order != 0:
		result["layer_order"] = layer_order
	if has_atlas_region():
		result["atlas_region"] = {
			"x": atlas_region.position.x,
			"y": atlas_region.position.y,
			"w": atlas_region.size.x,
			"h": atlas_region.size.y,
		}
	if not nine_patch_margins.is_empty():
		result["nine_patch_margins"] = nine_patch_margins.duplicate(true)
	if not animation.is_empty():
		result["animation"] = animation.duplicate(true)
	if not fx_frames.is_empty():
		result["fx_frames"] = fx_frames.duplicate(true)
	return result


func has_atlas_region() -> bool:
	return atlas_region.size.x > 0 and atlas_region.size.y > 0


func is_foot_anchored() -> bool:
	return is_equal_approx(anchor.x, 0.5) and is_equal_approx(anchor.y, 1.0)
