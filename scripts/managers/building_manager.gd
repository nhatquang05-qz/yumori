extends Node

## Manages all resort buildings, construction/upgrade timers, milestones, and live stats (Phase 3.4).
## States: LOCKED -> AVAILABLE -> CONSTRUCTING -> ACTIVE <-> UPGRADING.
## Never double-charges upgrades (unique tx_id + state lock), never exceeds real physical capacity,
## and preserves existing artwork/collision untouched.

signal building_state_changed(building_id: String, new_state: String)
signal building_constructed(building_id: String)
signal building_upgraded(building_id: String, new_level: int, artwork_milestone: int)

const BUILDINGS_CONFIG_PATH: String = "res://data/buildings.json"

var balance: GameplayBalance = GameplayBalance.new()
var _buildings: Dictionary = {}        # building_id -> BuildingData
var _by_service_point: Dictionary = {} # service_point_id -> BuildingData
var _tx_seq: int = 0


func _ready() -> void:
	balance.load_from_json()
	load_database()


func _process(delta: float) -> void:
	advance_timers(delta)


func load_database(path: String = BUILDINGS_CONFIG_PATH) -> bool:
	_buildings.clear()
	_by_service_point.clear()
	if not FileAccess.file_exists(path):
		push_warning("BuildingManager: Missing %s" % path)
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var json := JSON.new()
	var err: Error = json.parse(f.get_as_text())
	f.close()
	if err != OK or not (json.data is Dictionary):
		return false
	var list: Variant = (json.data as Dictionary).get("buildings", [])
	if list is Array:
		for item: Variant in (list as Array):
			if item is Dictionary:
				var bd: BuildingData = BuildingData.from_dict(item as Dictionary)
				if not bd.building_id.is_empty():
					_buildings[bd.building_id] = bd
					if not bd.service_point_id.is_empty():
						_by_service_point[bd.service_point_id] = bd
	return true


func get_building(building_id: String) -> BuildingData:
	return _buildings.get(building_id, null) as BuildingData


func get_building_by_service_id(service_point_id: String) -> BuildingData:
	return _by_service_point.get(service_point_id, null) as BuildingData


func get_all_buildings() -> Array[BuildingData]:
	var out: Array[BuildingData] = []
	for bd: BuildingData in _buildings.values():
		out.append(bd)
	return out


func get_active_building_count() -> int:
	var c: int = 0
	for bd: BuildingData in _buildings.values():
		if bd.state == BuildingData.State.ACTIVE or bd.state == BuildingData.State.UPGRADING:
			c += 1
	return c


func get_total_building_levels() -> int:
	var total: int = 0
	for bd: BuildingData in _buildings.values():
		if bd.state == BuildingData.State.ACTIVE or bd.state == BuildingData.State.UPGRADING:
			total += bd.current_level
	return total


func get_upgrade_cost(building_id: String) -> int:
	var bd: BuildingData = get_building(building_id)
	if bd == null:
		return 0
	return balance.compute_upgrade_cost(bd.upgrade_base_cost, bd.current_level)


func get_effective_revenue(building_id: String) -> int:
	var bd: BuildingData = get_building(building_id)
	if bd == null or bd.base_revenue <= 0:
		return 0
	var staff_bonus: float = _get_staff_revenue_bonus(bd.staff_id)
	return balance.compute_service_revenue(bd.base_revenue, bd.current_level, staff_bonus)


func get_effective_revenue_for_service(service_point_id: String) -> int:
	var bd: BuildingData = get_building_by_service_id(service_point_id)
	if bd == null:
		return -1
	return get_effective_revenue(bd.building_id)


func get_effective_duration_for_service(service_point_id: String, fallback_sec: float = 5.5) -> float:
	var bd: BuildingData = get_building_by_service_id(service_point_id)
	if bd == null:
		return fallback_sec
	var staff_speed: float = _get_staff_speed_bonus(bd.staff_id)
	return balance.compute_service_duration(bd.base_service_duration_sec, bd.current_level, staff_speed)


func unlock_building(building_id: String) -> bool:
	var bd: BuildingData = get_building(building_id)
	if bd == null or bd.state != BuildingData.State.LOCKED:
		return false
	bd.state = BuildingData.State.AVAILABLE
	building_state_changed.emit(building_id, BuildingData.state_to_string(bd.state))
	return true


func can_construct(building_id: String) -> bool:
	var bd: BuildingData = get_building(building_id)
	if bd == null or bd.state != BuildingData.State.AVAILABLE:
		return false
	var econ: Node = _get_autoload("EconomyManager")
	if bd.construction_cost > 0 and (econ == null or not bool(econ.call("can_afford", "coins", bd.construction_cost))):
		return false
	return true


func start_construction(building_id: String) -> bool:
	if not can_construct(building_id):
		return false
	var bd: BuildingData = get_building(building_id)
	var econ: Node = _get_autoload("EconomyManager")
	_tx_seq += 1
	var tx_id: String = "construct:%s:%d" % [building_id, _tx_seq]
	if bd.construction_cost > 0:
		if not bool(econ.call("spend_currency", "coins", bd.construction_cost, "construct_%s" % building_id, tx_id)):
			return false

	if bd.construction_duration_sec <= 0.0:
		bd.state = BuildingData.State.ACTIVE
		bd.timer_remaining_sec = 0.0
		bd.timer_total_sec = 0.0
		building_state_changed.emit(building_id, "ACTIVE")
		building_constructed.emit(building_id)
		_notify_progression("building_constructed", building_id)
	else:
		bd.state = BuildingData.State.CONSTRUCTING
		bd.timer_total_sec = bd.construction_duration_sec
		bd.timer_remaining_sec = bd.construction_duration_sec
		building_state_changed.emit(building_id, "CONSTRUCTING")
	return true


func can_upgrade(building_id: String) -> bool:
	var bd: BuildingData = get_building(building_id)
	if bd == null or bd.state != BuildingData.State.ACTIVE:
		return false
	if bd.current_level >= bd.max_level:
		return false
	var cost: int = get_upgrade_cost(building_id)
	var econ: Node = _get_autoload("EconomyManager")
	if econ == null or not bool(econ.call("can_afford", "coins", cost)):
		return false
	return true


func start_upgrade(building_id: String, instant: bool = false) -> bool:
	## Rejects rapid double-clicks because state immediately moves to UPGRADING (or increments atomically).
	if not can_upgrade(building_id):
		return false
	var bd: BuildingData = get_building(building_id)
	var cost: int = get_upgrade_cost(building_id)
	var econ: Node = _get_autoload("EconomyManager")
	var tx_id: String = "upgrade:%s:L%d->L%d" % [building_id, bd.current_level, bd.current_level + 1]
	if not bool(econ.call("spend_currency", "coins", cost, "upgrade_%s" % building_id, tx_id)):
		return false

	if instant or bd.upgrade_duration_sec <= 0.0:
		_complete_upgrade(bd)
	else:
		bd.state = BuildingData.State.UPGRADING
		bd.timer_total_sec = bd.upgrade_duration_sec
		bd.timer_remaining_sec = bd.upgrade_duration_sec
		building_state_changed.emit(building_id, "UPGRADING")
	return true


func advance_timers(delta_sec: float) -> void:
	if delta_sec <= 0.0:
		return
	for bd: BuildingData in _buildings.values():
		if bd.state == BuildingData.State.CONSTRUCTING:
			bd.timer_remaining_sec = maxf(0.0, bd.timer_remaining_sec - delta_sec)
			if bd.timer_remaining_sec <= 0.0:
				bd.timer_total_sec = 0.0
				bd.state = BuildingData.State.ACTIVE
				building_state_changed.emit(bd.building_id, "ACTIVE")
				building_constructed.emit(bd.building_id)
				_notify_progression("building_constructed", bd.building_id)
		elif bd.state == BuildingData.State.UPGRADING:
			bd.timer_remaining_sec = maxf(0.0, bd.timer_remaining_sec - delta_sec)
			if bd.timer_remaining_sec <= 0.0:
				_complete_upgrade(bd)


func _complete_upgrade(bd: BuildingData) -> void:
	bd.current_level = mini(bd.current_level + 1, bd.max_level)
	bd.timer_remaining_sec = 0.0
	bd.timer_total_sec = 0.0
	bd.state = BuildingData.State.ACTIVE
	var milestone: int = balance.get_artwork_milestone_level(bd.current_level)
	building_state_changed.emit(bd.building_id, "ACTIVE")
	building_upgraded.emit(bd.building_id, bd.current_level, milestone)
	_notify_progression("building_upgraded", bd.building_id)


func export_save_data() -> Dictionary:
	var out: Dictionary = {}
	for bid: String in _buildings.keys():
		out[bid] = (_buildings[bid] as BuildingData).export_save()
	return out


func load_from_save(save_data: Dictionary) -> void:
	if _buildings.is_empty():
		load_database()
	var state: Variant = save_data.get("state", {})
	var b_raw: Variant = (state as Dictionary).get("buildings", {}) if (state is Dictionary) else {}
	if b_raw is Dictionary:
		for bid: Variant in (b_raw as Dictionary).keys():
			var bd: BuildingData = get_building(str(bid))
			if bd != null and (b_raw as Dictionary)[bid] is Dictionary:
				bd.import_save((b_raw as Dictionary)[bid] as Dictionary)


func _get_autoload(name_str: String) -> Node:
	if get_tree() == null:
		return null
	return get_tree().get_root().get_node_or_null(name_str)


func _get_staff_revenue_bonus(staff_id: String) -> float:
	if staff_id.is_empty():
		return 0.0
	var sm: Node = _get_autoload("StaffManager")
	if sm != null and sm.has_method("get_revenue_bonus"):
		return float(sm.call("get_revenue_bonus", staff_id))
	return 0.0


func _get_staff_speed_bonus(staff_id: String) -> float:
	if staff_id.is_empty():
		return 0.0
	var sm: Node = _get_autoload("StaffManager")
	if sm != null and sm.has_method("get_speed_bonus"):
		return float(sm.call("get_speed_bonus", staff_id))
	return 0.0


func _notify_progression(event_name: String, building_id: String) -> void:
	var rp: Node = _get_autoload("ResortProgressionManager")
	if rp != null and rp.has_method("grant_event_exp"):
		rp.call("grant_event_exp", event_name, building_id)
	var qm: Node = _get_autoload("QuestManager")
	if qm != null and qm.has_method("notify_event"):
		qm.call("notify_event", event_name, {"building_id": building_id})
