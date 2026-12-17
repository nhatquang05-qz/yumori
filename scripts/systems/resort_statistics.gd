class_name ResortStatistics
extends RefCounted

## Tracks persistent and session-level resort operational statistics:
## - Total lifetime revenue & session revenue
## - Per-building / per-service revenue
## - Total guests served & per-service usage counts
## - Current active guest count & per-service occupancy / utilization ratio

var total_revenue_coins: int = 0
var session_revenue_coins: int = 0
var revenue_by_service: Dictionary = {}       # service_id -> int
var total_guests_served: int = 0
var usage_count_by_service: Dictionary = {}   # service_id -> int
var current_guest_count: int = 0

## Live occupancy snapshot (session-only, updated by stations/director):
## service_id -> { "occupied": int, "capacity": int }
var _live_occupancy: Dictionary = {}


func reset_all() -> void:
	total_revenue_coins = 0
	session_revenue_coins = 0
	revenue_by_service.clear()
	total_guests_served = 0
	usage_count_by_service.clear()
	current_guest_count = 0
	_live_occupancy.clear()


func reset_session() -> void:
	session_revenue_coins = 0
	current_guest_count = 0
	_live_occupancy.clear()


func record_service_completion(service_id: String, revenue_coins: int) -> void:
	if service_id.is_empty():
		return
	total_guests_served += 1
	usage_count_by_service[service_id] = int(usage_count_by_service.get(service_id, 0)) + 1
	if revenue_coins > 0:
		total_revenue_coins += revenue_coins
		session_revenue_coins += revenue_coins
		revenue_by_service[service_id] = int(revenue_by_service.get(service_id, 0)) + revenue_coins


func set_service_occupancy(service_id: String, occupied: int, capacity: int) -> void:
	if service_id.is_empty() or capacity <= 0:
		return
	_live_occupancy[service_id] = {
		"occupied": clampi(occupied, 0, capacity),
		"capacity": capacity,
	}


func get_service_utilization(service_id: String) -> float:
	if not _live_occupancy.has(service_id):
		return 0.0
	var info: Dictionary = _live_occupancy[service_id]
	var cap: int = int(info.get("capacity", 0))
	if cap <= 0:
		return 0.0
	return float(int(info.get("occupied", 0))) / float(cap)


func get_overall_utilization() -> float:
	var total_occ: int = 0
	var total_cap: int = 0
	for sid: String in _live_occupancy.keys():
		var info: Dictionary = _live_occupancy[sid]
		total_occ += int(info.get("occupied", 0))
		total_cap += int(info.get("capacity", 0))
	if total_cap <= 0:
		return 0.0
	return float(total_occ) / float(total_cap)


func get_revenue_for_service(service_id: String) -> int:
	return int(revenue_by_service.get(service_id, 0))


func get_usage_for_service(service_id: String) -> int:
	return int(usage_count_by_service.get(service_id, 0))


func export_dict() -> Dictionary:
	return {
		"total_revenue_coins": total_revenue_coins,
		"revenue_by_service": revenue_by_service.duplicate(true),
		"total_guests_served": total_guests_served,
		"usage_count_by_service": usage_count_by_service.duplicate(true),
	}


func import_dict(data: Dictionary) -> void:
	reset_all()
	if data.is_empty():
		return
	total_revenue_coins = maxi(0, int(data.get("total_revenue_coins", 0)))
	total_guests_served = maxi(0, int(data.get("total_guests_served", 0)))
	var rev_map: Variant = data.get("revenue_by_service", {})
	if rev_map is Dictionary:
		for k: Variant in (rev_map as Dictionary).keys():
			revenue_by_service[str(k)] = maxi(0, int((rev_map as Dictionary)[k]))
	var use_map: Variant = data.get("usage_count_by_service", {})
	if use_map is Dictionary:
		for k: Variant in (use_map as Dictionary).keys():
			usage_count_by_service[str(k)] = maxi(0, int((use_map as Dictionary)[k]))
