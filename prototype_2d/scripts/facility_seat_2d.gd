extends RefCounted

## Yumori D5.7.8.2 — Authoritative 2D Service Seat / Station Definition.
## Unifies world ground anchor, seat surface height, facing target, animation,
## baked-food flag, supplementary food anchor, and Y-sort layer bias.

var seat_id: String = ""
var seat_idx: int = 0
var kind: String = "standing" # "cushion", "stool", "mat", "futon", "bath", "standing"
var world_pos: Vector3 = Vector3.ZERO
var surface_height: float = 0.0
var face_pos: Vector3 = Vector3.ZERO
var anim: String = "idle"
var has_baked_food: bool = false
var food_anchor: Vector3 = Vector3.ZERO
var has_food_anchor: bool = false
var depth_layer: String = "front" # "rear" or "front"
var sort_bias_px: float = 0.0
var facing_mode: String = "side" # "back" (counter/chef north of seat) or "side"


static func from_dict(d: Dictionary):
	var s = new()
	s.seat_id = str(d.get("seat_id", ""))
	s.seat_idx = int(d.get("seat_idx", 0))
	s.kind = str(d.get("kind", "standing"))
	s.world_pos = _v3(d.get("world_pos", [0.0, 0.0, 0.0]))
	s.surface_height = float(d.get("surface_height", 0.0))
	s.face_pos = _v3(d.get("face_pos", [0.0, 0.0, 0.0]))
	s.anim = str(d.get("anim", "idle"))
	s.has_baked_food = bool(d.get("has_baked_food", s.anim in ["eat", "drink"]))
	if d.has("food_anchor") and d["food_anchor"] is Array and (d["food_anchor"] as Array).size() >= 3:
		s.food_anchor = _v3(d["food_anchor"])
		s.has_food_anchor = true
	s.depth_layer = str(d.get("depth_layer", "front"))
	s.sort_bias_px = float(d.get("sort_bias_px", 0.0))
	s.facing_mode = str(d.get("facing_mode", "side"))
	return s


func to_registry_slot() -> Dictionary:
	return {
		"seat_id": seat_id,
		"seat_idx": seat_idx,
		"kind": kind,
		"pos": world_pos,
		"face_pos": face_pos,
		"surface_height": surface_height,
		"anim": anim,
		"has_baked_food": has_baked_food,
		"depth_layer": depth_layer,
		"sort_bias_px": sort_bias_px,
		"facing_mode": facing_mode,
	}


static func _v3(arr: Variant) -> Vector3:
	if arr is Array and (arr as Array).size() >= 3:
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3.ZERO
