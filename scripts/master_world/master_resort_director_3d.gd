class_name MasterResortDirector3D
extends Node

## Orchestrates the Yumori Resort Service Lifecycle & Economy Revenue on top of Phase 3.2's
## AnimalBehaviorController3D + InterestPointRegistry3D without modifying animal artwork or animations.
##
## Standardized Service Lifecycle:
##   AVAILABLE -> RESERVED -> SERVING -> COMPLETED -> AVAILABLE
## Guarantees:
##   - Every service visit receives a unique visit_id (never reused across visits).
##   - Revenue is paid via EconomyManager ONLY upon COMPLETED (never on RESERVED or CANCELLED).
##   - AI interaction duration is synchronized to station duration so guests never abandon services mid-way.
##   - Stations are always released cleanly on completion, cancellation, stuck, or departure.

signal service_lifecycle_changed(service_id: String, visit_id: String, lifecycle_state: int)

enum ServiceLifecycle {
	AVAILABLE = 0,
	RESERVED = 1,
	SERVING = 2,
	COMPLETED = 3,
}

var _reception: ReceptionBooth3D = null
var _onsen: MainOnsenPool3D = null
var _tea_house: DiningStall3D = null
var _food_stall: DiningStall3D = null
var _expansion_stations: Dictionary = {} # service_point_id -> ExpansionStation3D
var _spawner: GuestSpawner3D = null
var _registry: InterestPointRegistry3D = null

## Active visit records:
## guest_id -> {
##   "visit_id": String,
##   "service_id": String,
##   "kind": "reception"|"onsen"|"tea"|"ramen"|"expansion",
##   "lifecycle": ServiceLifecycle,
##   "animal": HybridAnimal3D,
##   "station": Node3D,
##   "required_duration": float,
##   "paid": bool
## }
var _active_services: Dictionary = {}
var _visit_to_guest: Dictionary = {} # visit_id -> guest_id
var _visit_seq: int = 0
var _guest_visited_reception: Dictionary = {}
var _guest_visited_onsen: Dictionary = {}


func setup(
	spawner: GuestSpawner3D,
	registry: InterestPointRegistry3D,
	reception: ReceptionBooth3D,
	onsen: MainOnsenPool3D,
	tea_house: DiningStall3D,
	food_stall: DiningStall3D,
	expansion_stations: Array[ExpansionStation3D] = []
) -> void:
	_spawner = spawner
	_registry = registry
	_reception = reception
	_onsen = onsen
	_tea_house = tea_house
	_food_stall = food_stall
	_expansion_stations.clear()

	if _reception != null:
		if not _reception.ticket_issued.is_connected(_on_reception_ticket_issued):
			_reception.ticket_issued.connect(_on_reception_ticket_issued)

	if _tea_house != null:
		if not _tea_house.dish_ready.is_connected(_on_dining_dish_ready):
			_tea_house.dish_ready.connect(_on_dining_dish_ready.bind(_tea_house))
		if not _tea_house.finished.is_connected(_on_dining_finished):
			_tea_house.finished.connect(_on_dining_finished)
		if not _tea_house.cancelled.is_connected(_on_dining_cancelled):
			_tea_house.cancelled.connect(_on_dining_cancelled)

	if _food_stall != null:
		if not _food_stall.dish_ready.is_connected(_on_dining_dish_ready):
			_food_stall.dish_ready.connect(_on_dining_dish_ready.bind(_food_stall))
		if not _food_stall.finished.is_connected(_on_dining_finished):
			_food_stall.finished.connect(_on_dining_finished)
		if not _food_stall.cancelled.is_connected(_on_dining_cancelled):
			_food_stall.cancelled.connect(_on_dining_cancelled)

	for st: ExpansionStation3D in expansion_stations:
		if st == null or not st.is_interactive_service or st.service_point_id.is_empty():
			continue
		_expansion_stations[st.service_point_id] = st
		if st.station_node != null:
			if st.station_node.has_signal("finished") and not st.station_node.finished.is_connected(_on_expansion_finished):
				st.station_node.finished.connect(_on_expansion_finished.bind(st))
			if st.station_node.has_signal("cancelled") and not st.station_node.cancelled.is_connected(_on_expansion_cancelled):
				st.station_node.cancelled.connect(_on_expansion_cancelled.bind(st))

	if _spawner != null:
		if not _spawner.guest_spawned.is_connected(_on_guest_spawned):
			_spawner.guest_spawned.connect(_on_guest_spawned)
		if not _spawner.guest_left.is_connected(_on_guest_left):
			_spawner.guest_left.connect(_on_guest_left)
		for gid: String in _spawner.active_controllers.keys():
			_hook_controller(_spawner.active_controllers[gid] as AnimalBehaviorController3D)
		_sync_guest_count_stat()
	_sync_all_occupancy_stats()


func _next_visit_id(guest_id: String) -> String:
	_visit_seq += 1
	return "%s#v%d" % [guest_id, _visit_seq]


func _get_economy() -> Node:
	if get_tree() == null:
		return null
	return get_tree().get_root().get_node_or_null("EconomyManager")


func _get_service_duration(service_id: String, fallback_sec: float) -> float:
	var econ: Node = _get_economy()
	if econ != null and econ.has_method("get_service_duration"):
		return float(econ.call("get_service_duration", service_id, fallback_sec))
	return fallback_sec


func _on_guest_spawned(guest_id: String, species_id: String) -> void:
	var ctrl: AnimalBehaviorController3D = _spawner.active_controllers.get(guest_id, null) as AnimalBehaviorController3D
	_hook_controller(ctrl)
	_sync_guest_count_stat()
	if get_tree() != null:
		var cm: Node = get_tree().get_root().get_node_or_null("AnimalCollectionManager")
		if cm != null and cm.has_method("record_animal_visit"):
			cm.call("record_animal_visit", species_id)


func _hook_controller(ctrl: AnimalBehaviorController3D) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	if not ctrl.behavior_state_changed.is_connected(_on_guest_state_changed):
		ctrl.behavior_state_changed.connect(_on_guest_state_changed)


func _on_guest_state_changed(guest_id: String, state_name: String) -> void:
	var ctrl: AnimalBehaviorController3D = _spawner.active_controllers.get(guest_id, null) as AnimalBehaviorController3D
	if ctrl == null or not is_instance_valid(ctrl):
		return
	var animal: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D

	if state_name == "MOVING_TO_TARGET":
		if _active_services.has(guest_id):
			_cleanup_guest_service(guest_id, animal, false)
		var pt_move: InterestPoint3D = ctrl.current_point
		if pt_move == null:
			return
		_try_reserve_on_approach(guest_id, pt_move.point_id, animal)
		return

	if state_name == "INTERACTING" or state_name == "RELAXING":
		var pt: InterestPoint3D = ctrl.current_point
		if pt == null:
			return
		_try_begin_serving(guest_id, pt.point_id, state_name, ctrl, animal)
		return

	if state_name == "WAITING":
		# Keep reservation while waiting at Approach before INTERACTING/RELAXING
		var existing_w: Dictionary = _active_services.get(guest_id, {})
		if int(existing_w.get("lifecycle", ServiceLifecycle.AVAILABLE)) == ServiceLifecycle.RESERVED:
			return

	# Guest left active state -> check if Main Onsen bath completed full duration before cleanup
	if _active_services.has(guest_id):
		var info: Dictionary = _active_services[guest_id]
		var completed_naturally: bool = false
		if str(info.get("kind", "")) == "onsen" and int(info.get("lifecycle", 0)) == ServiceLifecycle.SERVING:
			var req_dur: float = float(info.get("required_duration", 6.5))
			# Only pay Onsen revenue if guest completed the full bath (leaving into IDLE, not LEAVING/cancelled)
			if state_name == "IDLE" and ctrl.fsm.state_elapsed_sec >= req_dur - 0.35:
				completed_naturally = true
		_cleanup_guest_service(guest_id, animal, completed_naturally)


func _try_reserve_on_approach(guest_id: String, point_id: String, animal: HybridAnimal3D) -> void:
	if _expansion_stations.has(point_id):
		var st: ExpansionStation3D = _expansion_stations[point_id] as ExpansionStation3D
		var vid: String = _next_visit_id(guest_id)
		if st != null and st.reserve(vid):
			_register_active_visit(guest_id, vid, point_id, "expansion", ServiceLifecycle.RESERVED, animal, st, _get_service_duration(point_id, 5.5))
	elif point_id == "service_tea_house" and _tea_house != null:
		var vid: String = _next_visit_id(guest_id)
		if _tea_house.reserve(vid):
			_register_active_visit(guest_id, vid, point_id, "tea", ServiceLifecycle.RESERVED, animal, _tea_house, _get_service_duration(point_id, 8.5))
	elif point_id == "service_food_stall" and _food_stall != null:
		var vid: String = _next_visit_id(guest_id)
		if _food_stall.reserve(vid):
			_register_active_visit(guest_id, vid, point_id, "ramen", ServiceLifecycle.RESERVED, animal, _food_stall, _get_service_duration(point_id, 8.5))
	elif point_id == "service_main_onsen" and _onsen != null:
		var vid: String = _next_visit_id(guest_id)
		if _onsen.reserve_seat(vid) >= 0:
			_register_active_visit(guest_id, vid, point_id, "onsen", ServiceLifecycle.RESERVED, animal, _onsen, _get_service_duration(point_id, 6.5))


func _try_begin_serving(
	guest_id: String,
	point_id: String,
	state_name: String,
	ctrl: AnimalBehaviorController3D,
	animal: HybridAnimal3D
) -> void:
	var existing: Dictionary = _active_services.get(guest_id, {})

	if _expansion_stations.has(point_id):
		var st: ExpansionStation3D = _expansion_stations[point_id] as ExpansionStation3D
		if st == null:
			return
		var vid: String = str(existing.get("visit_id", ""))
		var already_reserved: bool = (str(existing.get("service_id", "")) == point_id and int(existing.get("lifecycle", 0)) == ServiceLifecycle.RESERVED)
		if not already_reserved:
			vid = _next_visit_id(guest_id)
			if not st.reserve(vid):
				return
		var dur: float = _get_service_duration(point_id, 5.5)
		if st.start_service(vid, animal):
			_register_active_visit(guest_id, vid, point_id, "expansion", ServiceLifecycle.SERVING, animal, st, dur)
			ctrl.sync_service_duration(dur + 1.5)
		return

	if state_name != "INTERACTING":
		return

	match point_id:
		"service_reception":
			if _reception != null:
				var vid: String = _next_visit_id(guest_id)
				var dur: float = _get_service_duration(point_id, 2.6)
				if _reception.start_serving(vid):
					_register_active_visit(guest_id, vid, point_id, "reception", ServiceLifecycle.SERVING, animal, _reception, dur)
					_guest_visited_reception[guest_id] = true
					ctrl.sync_service_duration(dur + 0.8)
		"service_main_onsen":
			if _onsen != null:
				var vid: String = str(existing.get("visit_id", ""))
				var already_res: bool = (str(existing.get("service_id", "")) == point_id and int(existing.get("lifecycle", 0)) == ServiceLifecycle.RESERVED)
				if not already_res:
					vid = _next_visit_id(guest_id)
				var dur: float = _get_service_duration(point_id, 6.5)
				if _onsen.enter_bath(vid, animal):
					_register_active_visit(guest_id, vid, point_id, "onsen", ServiceLifecycle.SERVING, animal, _onsen, dur)
					_guest_visited_onsen[guest_id] = true
					ctrl.sync_service_duration(dur)
		"service_tea_house":
			if _tea_house != null:
				var vid: String = str(existing.get("visit_id", ""))
				var already_res: bool = (str(existing.get("service_id", "")) == point_id and int(existing.get("lifecycle", 0)) == ServiceLifecycle.RESERVED)
				if not already_res:
					vid = _next_visit_id(guest_id)
					if not _tea_house.reserve(vid):
						return
				var dur: float = _get_service_duration(point_id, 8.5)
				if _tea_house.order(vid):
					_register_active_visit(guest_id, vid, point_id, "tea", ServiceLifecycle.SERVING, animal, _tea_house, dur)
					ctrl.sync_service_duration(dur + 2.0)
		"service_food_stall":
			if _food_stall != null:
				var vid: String = str(existing.get("visit_id", ""))
				var already_res: bool = (str(existing.get("service_id", "")) == point_id and int(existing.get("lifecycle", 0)) == ServiceLifecycle.RESERVED)
				if not already_res:
					vid = _next_visit_id(guest_id)
					if not _food_stall.reserve(vid):
						return
				var dur: float = _get_service_duration(point_id, 8.5)
				if _food_stall.order(vid):
					_register_active_visit(guest_id, vid, point_id, "ramen", ServiceLifecycle.SERVING, animal, _food_stall, dur)
					ctrl.sync_service_duration(dur + 2.0)


func _register_active_visit(
	guest_id: String,
	visit_id: String,
	service_id: String,
	kind: String,
	lifecycle: ServiceLifecycle,
	animal: HybridAnimal3D,
	station: Node3D,
	required_duration: float
) -> void:
	_active_services[guest_id] = {
		"visit_id": visit_id,
		"service_id": service_id,
		"kind": kind,
		"lifecycle": lifecycle,
		"animal": animal,
		"station": station,
		"required_duration": required_duration,
		"paid": false,
	}
	_visit_to_guest[visit_id] = guest_id
	service_lifecycle_changed.emit(service_id, visit_id, int(lifecycle))
	_sync_all_occupancy_stats()


func _complete_and_pay_visit(visit_id: String, trigger_ctrl_exit: bool) -> void:
	var guest_id: String = str(_visit_to_guest.get(visit_id, ""))
	if guest_id.is_empty() or not _active_services.has(guest_id):
		return
	var info: Dictionary = _active_services[guest_id]
	if str(info.get("visit_id", "")) != visit_id:
		return

	var service_id: String = str(info.get("service_id", ""))
	var station: Node3D = info.get("station", null) as Node3D
	var animal: HybridAnimal3D = info.get("animal", null) as HybridAnimal3D
	var world_pos: Vector3 = station.global_position if (station != null and is_instance_valid(station)) else Vector3.ZERO

	if not bool(info.get("paid", false)):
		info["paid"] = true
		info["lifecycle"] = ServiceLifecycle.COMPLETED
		service_lifecycle_changed.emit(service_id, visit_id, int(ServiceLifecycle.COMPLETED))
		var econ: Node = _get_economy()
		if econ != null and econ.has_method("record_service_completed"):
			econ.call("record_service_completed", service_id, visit_id, world_pos)
		if animal != null and is_instance_valid(animal) and get_tree() != null:
			var cm: Node = get_tree().get_root().get_node_or_null("AnimalCollectionManager")
			if cm != null and cm.has_method("record_animal_service_completed"):
				cm.call("record_animal_service_completed", animal.species_id, service_id)

	_active_services.erase(guest_id)
	_visit_to_guest.erase(visit_id)
	service_lifecycle_changed.emit(service_id, visit_id, int(ServiceLifecycle.AVAILABLE))
	_sync_all_occupancy_stats()

	if station is ExpansionStation3D and animal != null and is_instance_valid(animal):
		(station as ExpansionStation3D).restore_guest(animal)

	if trigger_ctrl_exit and _spawner != null:
		var ctrl: AnimalBehaviorController3D = _spawner.active_controllers.get(guest_id, null) as AnimalBehaviorController3D
		if ctrl != null and is_instance_valid(ctrl):
			ctrl.complete_current_service()


func _on_reception_ticket_issued(visit_id: String) -> void:
	_complete_and_pay_visit(visit_id, true)


func _on_dining_dish_ready(visit_id: String, stall: DiningStall3D) -> void:
	var guest_id: String = str(_visit_to_guest.get(visit_id, ""))
	if guest_id.is_empty() or not _active_services.has(guest_id):
		return
	var info: Dictionary = _active_services[guest_id]
	var animal: HybridAnimal3D = info.get("animal") as HybridAnimal3D
	if animal == null or not is_instance_valid(animal):
		stall.cancel(visit_id)
		return
	stall.sit(visit_id, animal)


func _on_dining_finished(visit_id: String) -> void:
	_complete_and_pay_visit(visit_id, true)


func _on_dining_cancelled(visit_id: String) -> void:
	var guest_id: String = str(_visit_to_guest.get(visit_id, ""))
	_visit_to_guest.erase(visit_id)
	if not guest_id.is_empty():
		_active_services.erase(guest_id)
	_sync_all_occupancy_stats()


func _on_expansion_finished(visit_id: String, _station: ExpansionStation3D) -> void:
	_complete_and_pay_visit(visit_id, true)


func _on_expansion_cancelled(visit_id: String, station: ExpansionStation3D) -> void:
	var guest_id: String = str(_visit_to_guest.get(visit_id, ""))
	var info: Dictionary = _active_services.get(guest_id, {})
	var animal: HybridAnimal3D = info.get("animal", null) as HybridAnimal3D
	_visit_to_guest.erase(visit_id)
	if not guest_id.is_empty():
		_active_services.erase(guest_id)
	if station != null and animal != null and is_instance_valid(animal):
		station.restore_guest(animal)
	_sync_all_occupancy_stats()


func _on_guest_left(guest_id: String) -> void:
	_cleanup_guest_service(guest_id, null, false)
	_guest_visited_reception.erase(guest_id)
	_guest_visited_onsen.erase(guest_id)
	_sync_guest_count_stat()


func _cleanup_guest_service(guest_id: String, animal: HybridAnimal3D, completed_naturally: bool) -> void:
	if not _active_services.has(guest_id):
		return
	var info: Dictionary = _active_services[guest_id]
	var visit_id: String = str(info.get("visit_id", ""))
	var service_id: String = str(info.get("service_id", ""))
	var kind: String = str(info.get("kind", ""))
	var target_animal: HybridAnimal3D = animal if animal != null else (info.get("animal") as HybridAnimal3D)

	if completed_naturally and kind == "onsen":
		_complete_and_pay_visit(visit_id, false)
		if _onsen != null:
			_onsen.leave_bath(visit_id, target_animal)
		_sync_all_occupancy_stats()
		return

	_active_services.erase(guest_id)
	_visit_to_guest.erase(visit_id)

	match kind:
		"reception":
			if _reception != null:
				_reception.cancel_serving(visit_id)
		"onsen":
			if _onsen != null:
				_onsen.leave_bath(visit_id, target_animal)
		"tea":
			if _tea_house != null:
				_tea_house.cancel(visit_id)
		"ramen":
			if _food_stall != null:
				_food_stall.cancel(visit_id)
		"expansion":
			var st: ExpansionStation3D = info.get("station", null) as ExpansionStation3D
			if st != null:
				st.cancel(visit_id, target_animal)
				st.restore_guest(target_animal)

	service_lifecycle_changed.emit(service_id, visit_id, int(ServiceLifecycle.AVAILABLE))
	_sync_all_occupancy_stats()


func _sync_guest_count_stat() -> void:
	var econ: Node = _get_economy()
	if econ != null and _spawner != null and econ.has_method("set_current_guest_count"):
		econ.call("set_current_guest_count", _spawner.get_active_guest_count())


func _sync_all_occupancy_stats() -> void:
	var econ: Node = _get_economy()
	if econ == null or not econ.has_method("set_service_occupancy"):
		return
	if _reception != null:
		econ.call("set_service_occupancy", "service_reception", 1 if _reception.busy else 0, 1)
	if _onsen != null:
		econ.call("set_service_occupancy", "service_main_onsen", _onsen.get_occupied_count(), _onsen.get_seat_count())
	if _tea_house != null:
		econ.call("set_service_occupancy", "service_tea_house", 0 if _tea_house.is_free() else 1, 1)
	if _food_stall != null:
		econ.call("set_service_occupancy", "service_food_stall", 0 if _food_stall.is_free() else 1, 1)
	for sid: String in _expansion_stations.keys():
		var st: ExpansionStation3D = _expansion_stations[sid] as ExpansionStation3D
		if st != null:
			econ.call("set_service_occupancy", sid, 0 if st.is_free() else 1, 1)
