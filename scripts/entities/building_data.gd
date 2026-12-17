class_name BuildingData
extends RefCounted

## Data model for a resort building managed by BuildingManager (Phase 3.4).

enum State {
	LOCKED = 0,
	AVAILABLE = 1,
	CONSTRUCTING = 2,
	ACTIVE = 3,
	UPGRADING = 4,
}

var building_id: String = ""
var service_point_id: String = ""
var display_name: String = ""
var description: String = ""
var building_type: String = "service"
var zone_id: String = "zone_center"
var state: State = State.LOCKED
var current_level: int = 1
var max_level: int = 20
var unlock_resort_level: int = 1
var construction_cost: int = 0
var construction_duration_sec: float = 0.0
var upgrade_base_cost: int = 100
var upgrade_duration_sec: float = 10.0
var base_revenue: int = 0
var base_service_duration_sec: float = 5.5
var base_capacity: int = 1
var max_physical_capacity: int = 1
var staff_id: String = ""
var asset_ref: String = ""

## Runtime construction / upgrade timer progress (persisted across restarts)
var timer_remaining_sec: float = 0.0
var timer_total_sec: float = 0.0


static func from_dict(d: Dictionary) -> BuildingData:
	var b := BuildingData.new()
	b.building_id = str(d.get("building_id", ""))
	b.service_point_id = str(d.get("service_point_id", ""))
	b.display_name = str(d.get("display_name", b.building_id))
	b.description = str(d.get("description", ""))
	b.building_type = str(d.get("building_type", "service"))
	b.zone_id = str(d.get("zone_id", "zone_center"))
	b.state = state_from_string(str(d.get("initial_state", "LOCKED")))
	b.current_level = 1
	b.max_level = clampi(int(d.get("max_level", 20)), 1, 20)
	b.unlock_resort_level = maxi(1, int(d.get("unlock_resort_level", 1)))
	b.construction_cost = maxi(0, int(d.get("construction_cost", 0)))
	b.construction_duration_sec = maxf(0.0, float(d.get("construction_duration_sec", 0.0)))
	b.upgrade_base_cost = maxi(10, int(d.get("upgrade_base_cost", 100)))
	b.upgrade_duration_sec = maxf(0.0, float(d.get("upgrade_duration_sec", 10.0)))
	b.base_revenue = maxi(0, int(d.get("base_revenue", 0)))
	b.base_service_duration_sec = maxf(1.0, float(d.get("base_service_duration_sec", 5.5)))
	b.base_capacity = maxi(1, int(d.get("capacity", 1)))
	b.max_physical_capacity = maxi(b.base_capacity, int(d.get("max_physical_capacity", b.base_capacity)))
	b.staff_id = str(d.get("staff_id", ""))
	b.asset_ref = str(d.get("asset_ref", ""))
	return b


static func state_from_string(s: String) -> State:
	match s.to_upper():
		"AVAILABLE":
			return State.AVAILABLE
		"CONSTRUCTING":
			return State.CONSTRUCTING
		"ACTIVE":
			return State.ACTIVE
		"UPGRADING":
			return State.UPGRADING
		_:
			return State.LOCKED


static func state_to_string(st: State) -> String:
	match st:
		State.AVAILABLE:
			return "AVAILABLE"
		State.CONSTRUCTING:
			return "CONSTRUCTING"
		State.ACTIVE:
			return "ACTIVE"
		State.UPGRADING:
			return "UPGRADING"
		_:
			return "LOCKED"


func get_effective_capacity() -> int:
	## Only increases capacity if real physical seats exist (e.g. Main Onsen 4 -> 8 across milestones 1/5/10/15/20).
	if max_physical_capacity <= base_capacity:
		return base_capacity
	var bonus_slots: int = int(floor(float(current_level - 1) / 4.0))
	return clampi(base_capacity + bonus_slots, base_capacity, max_physical_capacity)


func export_save() -> Dictionary:
	return {
		"state": state_to_string(state),
		"level": current_level,
		"timer_remaining_sec": timer_remaining_sec,
		"timer_total_sec": timer_total_sec,
	}


func import_save(d: Dictionary) -> void:
	if d.is_empty():
		return
	if d.has("state"):
		state = state_from_string(str(d["state"]))
	if d.has("level"):
		current_level = clampi(int(d["level"]), 1, max_level)
	timer_remaining_sec = maxf(0.0, float(d.get("timer_remaining_sec", 0.0)))
	timer_total_sec = maxf(0.0, float(d.get("timer_total_sec", 0.0)))
