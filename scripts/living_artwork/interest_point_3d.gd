class_name InterestPoint3D
extends Node3D

## Reusable Editor-placeable 3D Interest Point for Yumori Living Artwork 2.5D worlds.
## Supports ENTRANCE, EXIT, WANDER_POINT, REST_POINT, SCENIC_POINT, SERVICE_POINT, QUEUE_POINT
## with capacity, occupancy, reservation, enabled state, and interaction duration.

enum PointType {
	ENTRANCE,
	EXIT,
	WANDER_POINT,
	REST_POINT,
	SCENIC_POINT,
	SERVICE_POINT,
	QUEUE_POINT,
}

@export var point_id: String = ""
@export var point_type: PointType = PointType.WANDER_POINT
@export_range(1, 12, 1) var capacity: int = 2
@export var enabled: bool = true
@export_range(1.0, 30.0, 0.5) var interaction_duration_min: float = 3.5
@export_range(1.5, 45.0, 0.5) var interaction_duration_max: float = 7.5
@export var preferred_animation: String = ""
@export_range(0.25, 2.0, 0.05) var slot_spread_radius: float = 0.65
@export_enum("Auto:0", "Face Left:-1", "Face Right:1") var preferred_facing: int = 0

var _reserved_by: Array[String] = []
var _occupied_by: Array[String] = []


func _ready() -> void:
	if point_id.is_empty():
		point_id = name
	add_to_group("interest_points_3d")


func get_type_name() -> String:
	match point_type:
		PointType.ENTRANCE:
			return "ENTRANCE"
		PointType.EXIT:
			return "EXIT"
		PointType.WANDER_POINT:
			return "WANDER_POINT"
		PointType.REST_POINT:
			return "REST_POINT"
		PointType.SCENIC_POINT:
			return "SCENIC_POINT"
		PointType.SERVICE_POINT:
			return "SERVICE_POINT"
		PointType.QUEUE_POINT:
			return "QUEUE_POINT"
	return "WANDER_POINT"


func get_occupancy() -> int:
	return _occupied_by.size()


func get_reservation_count() -> int:
	return _reserved_by.size()


func get_total_load() -> int:
	return _occupied_by.size() + _reserved_by.size()


func is_guest_registered(guest_id: String) -> bool:
	return _occupied_by.has(guest_id) or _reserved_by.has(guest_id)


func has_available_slot(guest_id: String = "") -> bool:
	if not enabled:
		return false
	if not guest_id.is_empty() and is_guest_registered(guest_id):
		return true
	# ENTRANCE and EXIT never block arrivals/departures due to capacity.
	if point_type == PointType.ENTRANCE or point_type == PointType.EXIT:
		return true
	return get_total_load() < capacity


func reserve(guest_id: String) -> bool:
	if guest_id.is_empty() or not enabled:
		return false
	if _occupied_by.has(guest_id) or _reserved_by.has(guest_id):
		return true
	if not has_available_slot(guest_id):
		return false
	_reserved_by.append(guest_id)
	return true


func occupy(guest_id: String) -> bool:
	if guest_id.is_empty() or not enabled:
		return false
	if _occupied_by.has(guest_id):
		return true
	if _reserved_by.has(guest_id):
		_reserved_by.erase(guest_id)
		_occupied_by.append(guest_id)
		return true
	if not has_available_slot(guest_id):
		return false
	_occupied_by.append(guest_id)
	return true


func release(guest_id: String) -> void:
	_reserved_by.erase(guest_id)
	_occupied_by.erase(guest_id)


func pick_interaction_duration(rng: RandomNumberGenerator) -> float:
	var lo: float = minf(interaction_duration_min, interaction_duration_max)
	var hi: float = maxf(interaction_duration_min, interaction_duration_max)
	return rng.randf_range(lo, hi)


func get_slot_world_position(guest_id: String = "") -> Vector3:
	var base_pos: Vector3 = global_position
	base_pos.y = 0.0
	if capacity <= 1:
		return base_pos

	var slot_idx: int = _occupied_by.find(guest_id)
	if slot_idx == -1:
		slot_idx = _occupied_by.size() + _reserved_by.find(guest_id)
	if slot_idx < 0:
		slot_idx = get_total_load()

	var clamped_idx: int = slot_idx % maxi(capacity, 1)
	if clamped_idx == 0:
		return base_pos

	# Queue points line up neatly in a clean isometric single-file row instead of a random circle!
	if point_type == PointType.QUEUE_POINT:
		var line_dir := Vector3(0.7071, 0.0, 0.7071) # steps back along the front walkway
		return base_pos + line_dir * (float(clamped_idx) * maxf(slot_spread_radius, 0.95))

	var angle: float = (float(clamped_idx) / float(capacity)) * TAU + 0.45
	return base_pos + Vector3(cos(angle) * slot_spread_radius, 0.0, sin(angle) * slot_spread_radius)
