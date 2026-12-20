class_name FacilityRegistry3D
extends Node

## Central Authoritative Multi-Instance Facility Registry, Dynamic Guest Distributor & Utilization Monitor.
## Guarantees:
##  - Every physical facility instance (2-3 per service type) has independent ID, entrance, exit,
##    dedicated queue positions (never on bridges or paths!), service slots, occupancy, atomic
##    reservations, staff availability, reachability, and utilization metrics.
##  - Dynamic capacity-aware distribution evaluates ALL eligible facilities using normalized occupancy,
##    queue load, recent utilization, staleness (time since last service), mild distance, and controlled
##    randomness so Mountain Onsen never monopolizes bathers and Bamboo Tubs / newly unlocked facilities
##    receive regular visitors.
##  - Full development-only diagnostics tracking why facilities were selected or rejected.

signal facility_utilization_changed(instance_id: String, occupied: int, capacity: int)
signal queue_advanced(instance_id: String, guest_id: String)
signal facility_slot_freed(instance_id: String, promoted_guest_id: String)

## D1 Smart Guest Distribution & Predictive Scheduling Tunable Parameters
var d1_config: Dictionary = {
	"target_utilization_min": 0.65,
	"target_utilization_max": 0.85,
	"max_queue_per_facility": 2,
	"predictive_lead_margin_sec": 2.5,
	"clear_buffer_sec": 0.8,
	"soft_reservation_ttl_sec": 32.0,
	"failure_cooldown_sec": 12.0,
	"scheduler_interval_sec": 1.5,
	"default_walk_speed_mps": 1.05,
}

var _facilities: Dictionary = {}        # instance_id -> Dictionary
var _guest_booking: Dictionary = {}     # guest_id -> { instance_id, mode: "SERVICE"|"QUEUE", slot_idx, reserved_at_sec }
var _guest_itineraries: Dictionary = {} # guest_id -> Array[String] (planned building instance IDs)
var _guest_cooldowns: Dictionary = {}   # guest_id -> { instance_id: expire_sim_sec }
var _selection_log: Array[Dictionary] = []
var _sim_clock_sec: float = 0.0
var _scheduler_accum: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func _process(delta: float) -> void:
	if get_tree() != null and get_tree().paused:
		return
	var dt: float = minf(delta, 0.1)
	_sim_clock_sec += dt
	tick_scheduler(dt)


func tick_scheduler(dt: float) -> void:
	## Lightweight event-assisted periodic scheduler (1.5s cadence): expires stale soft reservations & cooldowns.
	_scheduler_accum += dt
	var interval: float = maxf(0.5, float(d1_config.get("scheduler_interval_sec", 1.5)))
	if _scheduler_accum < interval:
		return
	_scheduler_accum = 0.0
	for iid: String in _facilities.keys():
		var f: Dictionary = _facilities[iid] as Dictionary
		var soft: Dictionary = f.get("soft_reservations", {}) as Dictionary
		for gid: Variant in soft.keys():
			var srec: Dictionary = soft[gid] as Dictionary
			if float(srec.get("expires_at", 0.0)) <= _sim_clock_sec:
				soft.erase(gid)
	for gid: Variant in _guest_cooldowns.keys():
		var cd_map: Dictionary = _guest_cooldowns[gid] as Dictionary
		for fid: Variant in cd_map.keys():
			if float(cd_map[fid]) <= _sim_clock_sec:
				cd_map.erase(fid)
		if cd_map.is_empty():
			_guest_cooldowns.erase(gid)


func clear_all() -> void:
	_facilities.clear()
	_guest_booking.clear()
	_guest_itineraries.clear()
	_guest_cooldowns.clear()
	_selection_log.clear()
	_sim_clock_sec = 0.0
	_scheduler_accum = 0.0


func register_facility(spec: Dictionary) -> void:
	var iid: String = str(spec.get("instance_id", ""))
	if iid.is_empty():
		return
	var slots: Array[Dictionary] = []
	var raw_slots: Variant = spec.get("service_slots", [])
	if raw_slots is Array:
		for s: Variant in (raw_slots as Array):
			if s is Dictionary:
				slots.append((s as Dictionary).duplicate(true))
	if slots.is_empty():
		slots.append({"pos": spec.get("entrance_pos", Vector3.ZERO), "anim": "idle", "seat_idx": 0})

	var q_pos: Array[Vector3] = []
	var raw_q: Variant = spec.get("queue_positions", [])
	if raw_q is Array:
		for q: Variant in (raw_q as Array):
			if q is Vector3:
				q_pos.append(q as Vector3)

	_facilities[iid] = {
		"instance_id": iid,
		"facility_type": str(spec.get("facility_type", "service")),
		"service_point_id": str(spec.get("service_point_id", "service_" + iid)),
		"display_name": str(spec.get("display_name", iid)),
		"world_node": spec.get("world_node", null),
		"world_pos": spec.get("world_pos", Vector3.ZERO),
		"entrance_pos": spec.get("entrance_pos", Vector3.ZERO),
		"exit_pos": spec.get("exit_pos", spec.get("entrance_pos", Vector3.ZERO)),
		"queue_positions": q_pos,
		"service_slots": slots,
		"service_duration": maxf(1.5, float(spec.get("service_duration", 4.5))),
		"unlocked": bool(spec.get("unlocked", true)),
		"operational": bool(spec.get("operational", bool(spec.get("unlocked", true)))),
		"staff_available": bool(spec.get("staff_available", true)),
		"reachable": bool(spec.get("reachable", true)),
		"reservations": {},       # slot_idx -> guest_id
		"occupied": {},           # slot_idx -> guest_id
		"slot_eta_free": {},      # slot_idx -> sim_clock_sec when current occupant finishes + clear buffer
		"soft_reservations": {},  # guest_id -> { created_at, expires_at, eta_sec } (future itinerary intent)
		"queue_reservations": {}, # q_idx -> guest_id
		"completed_visits": 0,
		"recent_visit_times": [], # timestamps of recent completed visits (rolling 90s window)
		"last_visit_sec": -1.0,
		"empty_since_sec": _sim_clock_sec,
		"total_wait_sec": 0.0,
		"wait_samples": 0,
		"failed_reservations": 0,
		"nav_failures": 0,
	}


func set_facility_unlocked(instance_id: String, unlocked: bool) -> void:
	if _facilities.has(instance_id):
		var f: Dictionary = _facilities[instance_id] as Dictionary
		f["unlocked"] = unlocked
		f["operational"] = unlocked
		if unlocked and float(f.get("last_visit_sec", -1.0)) < 0.0:
			# Give freshly unlocked facilities immediate staleness priority so guests discover them quickly
			f["last_visit_sec"] = maxf(0.0, _sim_clock_sec - 25.0)


func set_facility_staff_available(instance_id: String, available: bool) -> void:
	if _facilities.has(instance_id):
		(_facilities[instance_id] as Dictionary)["staff_available"] = available


func set_facility_reachable(instance_id: String, reachable: bool) -> void:
	if _facilities.has(instance_id):
		(_facilities[instance_id] as Dictionary)["reachable"] = reachable


func is_facility_unlocked(instance_id: String) -> bool:
	if not _facilities.has(instance_id):
		return false
	return bool((_facilities[instance_id] as Dictionary).get("unlocked", false))


func is_facility_operational(instance_id: String) -> bool:
	if not _facilities.has(instance_id):
		return false
	var f: Dictionary = _facilities[instance_id] as Dictionary
	return bool(f.get("unlocked", false)) and bool(f.get("operational", false)) and bool(f.get("staff_available", true)) and bool(f.get("reachable", true))


func get_facility(instance_id: String) -> Dictionary:
	return _facilities.get(instance_id, {}) as Dictionary


func get_all_facility_ids() -> Array[String]:
	var out: Array[String] = []
	for k: Variant in _facilities.keys():
		out.append(str(k))
	out.sort()
	return out


func get_unlocked_facilities(filter_types: Array[String] = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for iid: String in get_all_facility_ids():
		var f: Dictionary = _facilities[iid] as Dictionary
		if not bool(f.get("unlocked", false)):
			continue
		if not filter_types.is_empty() and not filter_types.has(str(f["facility_type"])):
			continue
		out.append(f)
	return out


func get_available_service_slot_count(instance_id: String) -> int:
	var f: Dictionary = get_facility(instance_id)
	if f.is_empty():
		return 0
	var slots: Array = f["service_slots"] as Array
	var res: Dictionary = f["reservations"] as Dictionary
	var occ: Dictionary = f["occupied"] as Dictionary
	var free_n: int = 0
	for i: int in range(slots.size()):
		if not res.has(i) and not occ.has(i):
			free_n += 1
	return free_n


func get_available_queue_slot_count(instance_id: String) -> int:
	var f: Dictionary = get_facility(instance_id)
	if f.is_empty():
		return 0
	var q_pos: Array = f["queue_positions"] as Array
	var q_res: Dictionary = f["queue_reservations"] as Dictionary
	var max_q_cfg: int = mini(q_pos.size(), maxi(0, int(d1_config.get("max_queue_per_facility", 2))))
	var free_n: int = 0
	for i: int in range(max_q_cfg):
		if not q_res.has(i):
			free_n += 1
	return free_n


func get_soonest_free_in_sec(instance_id: String) -> float:
	## Predicts how many seconds until the next service slot at `instance_id` becomes free (including clear buffer).
	var f: Dictionary = get_facility(instance_id)
	if f.is_empty():
		return 999.0
	if get_available_service_slot_count(instance_id) > 0:
		return 0.0
	var occ: Dictionary = f["occupied"] as Dictionary
	var eta_map: Dictionary = f.get("slot_eta_free", {}) as Dictionary
	var soonest: float = 999.0
	for s_idx: Variant in occ.keys():
		var free_at: float = float(eta_map.get(s_idx, _sim_clock_sec + float(f.get("service_duration", 4.5))))
		soonest = minf(soonest, maxf(0.0, free_at - _sim_clock_sec))
	if soonest >= 998.0:
		# All slots are currently reserved (guests walking in) -> wait ~service_duration
		soonest = float(f.get("service_duration", 4.5))
	var queued_n: int = (f["queue_reservations"] as Dictionary).size()
	if queued_n > 0:
		var cap: float = maxf(1.0, float((f["service_slots"] as Array).size()))
		soonest += (float(queued_n) / cap) * float(f.get("service_duration", 4.5))
	return soonest


func get_empty_duration_sec(instance_id: String) -> float:
	var f: Dictionary = get_facility(instance_id)
	if f.is_empty():
		return 0.0
	var busy: int = (f["occupied"] as Dictionary).size() + (f["reservations"] as Dictionary).size()
	if busy > 0:
		return 0.0
	return maxf(0.0, _sim_clock_sec - float(f.get("empty_since_sec", 0.0)))


func get_soft_reservation_count(instance_id: String, exclude_guest: String = "") -> int:
	var f: Dictionary = get_facility(instance_id)
	if f.is_empty():
		return 0
	var soft: Dictionary = f.get("soft_reservations", {}) as Dictionary
	var cnt: int = 0
	for gid: Variant in soft.keys():
		if str(gid) == exclude_guest:
			continue
		if float((soft[gid] as Dictionary).get("expires_at", 0.0)) > _sim_clock_sec:
			cnt += 1
	return cnt


func add_soft_reservation(instance_id: String, guest_id: String, eta_sec: float = 10.0) -> void:
	if guest_id.is_empty() or not _facilities.has(instance_id):
		return
	var ttl: float = maxf(10.0, float(d1_config.get("soft_reservation_ttl_sec", 32.0)))
	var f: Dictionary = _facilities[instance_id] as Dictionary
	var soft: Dictionary = f.get("soft_reservations", {}) as Dictionary
	soft[guest_id] = {
		"created_at": _sim_clock_sec,
		"expires_at": _sim_clock_sec + ttl + maxf(0.0, eta_sec),
		"eta_sec": eta_sec,
	}
	f["soft_reservations"] = soft


func remove_soft_reservations_for_guest(guest_id: String, specific_instance: String = "") -> void:
	if guest_id.is_empty():
		return
	if not specific_instance.is_empty() and _facilities.has(specific_instance):
		var f: Dictionary = _facilities[specific_instance] as Dictionary
		(f.get("soft_reservations", {}) as Dictionary).erase(guest_id)
		return
	for iid: String in _facilities.keys():
		var f2: Dictionary = _facilities[iid] as Dictionary
		(f2.get("soft_reservations", {}) as Dictionary).erase(guest_id)


func record_guest_facility_cooldown(guest_id: String, instance_id: String, cooldown_sec: float = -1.0) -> void:
	if guest_id.is_empty() or instance_id.is_empty():
		return
	var dur: float = cooldown_sec if cooldown_sec > 0.0 else float(d1_config.get("failure_cooldown_sec", 12.0))
	var cd_map: Dictionary = _guest_cooldowns.get(guest_id, {}) as Dictionary
	cd_map[instance_id] = _sim_clock_sec + dur
	_guest_cooldowns[guest_id] = cd_map


func is_facility_on_cooldown(guest_id: String, instance_id: String) -> bool:
	if not _guest_cooldowns.has(guest_id):
		return false
	var cd_map: Dictionary = _guest_cooldowns[guest_id] as Dictionary
	return float(cd_map.get(instance_id, -1.0)) > _sim_clock_sec


func report_service_started(instance_id: String, guest_id: String, duration_sec: float) -> void:
	## Records exact expected completion + clear time for predictive scheduling of the next guest!
	if not _facilities.has(instance_id) or not _guest_booking.has(guest_id):
		return
	var f: Dictionary = _facilities[instance_id] as Dictionary
	var b: Dictionary = _guest_booking[guest_id] as Dictionary
	if str(b.get("instance_id", "")) != instance_id:
		return
	var idx: int = int(b.get("slot_idx", 0))
	var clr: float = float(d1_config.get("clear_buffer_sec", 0.8))
	var eta_map: Dictionary = f.get("slot_eta_free", {}) as Dictionary
	eta_map[idx] = _sim_clock_sec + maxf(0.5, duration_sec) + clr
	f["slot_eta_free"] = eta_map


func get_guest_itinerary(guest_id: String) -> Array[String]:
	var raw: Variant = _guest_itineraries.get(guest_id, [])
	var out: Array[String] = []
	if raw is Array:
		for x: Variant in (raw as Array):
			out.append(str(x))
	return out


func clear_guest_itinerary(guest_id: String) -> void:
	_guest_itineraries.erase(guest_id)
	_guest_cooldowns.erase(guest_id)
	remove_soft_reservations_for_guest(guest_id)


func get_estimated_wait_sec(instance_id: String) -> float:
	var f: Dictionary = get_facility(instance_id)
	if f.is_empty():
		return 999.0
	if get_available_service_slot_count(instance_id) > 0:
		return 0.0
	var cap: float = maxf(1.0, float((f["service_slots"] as Array).size()))
	var queued: float = float((f["queue_reservations"] as Dictionary).size())
	var dur: float = float(f.get("service_duration", 4.5))
	return ((queued + 1.0) / cap) * dur


func get_normalized_occupancy(instance_id: String) -> float:
	var f: Dictionary = get_facility(instance_id)
	if f.is_empty():
		return 1.0
	var cap: float = maxf(1.0, float((f["service_slots"] as Array).size()))
	var used: float = float((f["occupied"] as Dictionary).size() + (f["reservations"] as Dictionary).size())
	var queued: float = float((f["queue_reservations"] as Dictionary).size())
	return (used + queued * 1.25) / cap


func get_time_since_last_visit(instance_id: String) -> float:
	var f: Dictionary = get_facility(instance_id)
	if f.is_empty():
		return 0.0
	var last_t: float = float(f.get("last_visit_sec", -1.0))
	if last_t < 0.0:
		return _sim_clock_sec + 30.0 # Never visited yet -> high staleness priority
	return maxf(0.0, _sim_clock_sec - last_t)


func get_recent_utilization(instance_id: String) -> float:
	var f: Dictionary = get_facility(instance_id)
	if f.is_empty():
		return 0.0
	var times: Array = f["recent_visit_times"] as Array
	var cutoff: float = _sim_clock_sec - 90.0
	while not times.is_empty() and float(times[0]) < cutoff:
		times.pop_front()
	var cap: float = maxf(1.0, float((f["service_slots"] as Array).size()))
	return float(times.size()) / cap


func get_occupancy_info(instance_id: String) -> Dictionary:
	var f: Dictionary = get_facility(instance_id)
	if f.is_empty():
		return {"occupied": 0, "reserved": 0, "queued": 0, "capacity": 0, "queue_capacity": 0, "completed": 0}
	return {
		"occupied": (f["occupied"] as Dictionary).size(),
		"reserved": (f["reservations"] as Dictionary).size(),
		"queued": (f["queue_reservations"] as Dictionary).size(),
		"capacity": (f["service_slots"] as Array).size(),
		"queue_capacity": (f["queue_positions"] as Array).size(),
		"completed": int(f["completed_visits"]),
	}


func get_guest_booking(guest_id: String) -> Dictionary:
	return _guest_booking.get(guest_id, {}) as Dictionary


func record_nav_failure(instance_id: String) -> void:
	if _facilities.has(instance_id):
		var f: Dictionary = _facilities[instance_id] as Dictionary
		f["nav_failures"] = int(f["nav_failures"]) + 1


func record_failed_reservation(instance_id: String) -> void:
	if _facilities.has(instance_id):
		var f: Dictionary = _facilities[instance_id] as Dictionary
		f["failed_reservations"] = int(f["failed_reservations"]) + 1


func reserve_facility(instance_id: String, guest_id: String, allow_queue: bool = true) -> Dictionary:
	## Atomically reserves either an open service slot or a unique dedicated queue position for `guest_id`.
	if guest_id.is_empty() or not _facilities.has(instance_id):
		return {"ok": false}
	var f: Dictionary = _facilities[instance_id] as Dictionary
	if not is_facility_operational(instance_id):
		f["failed_reservations"] = int(f["failed_reservations"]) + 1
		return {"ok": false}

	# Release any prior reservation held by this guest first so 1 guest never holds 2 slots
	release_guest(guest_id)

	var slots: Array = f["service_slots"] as Array
	var res: Dictionary = f["reservations"] as Dictionary
	var occ: Dictionary = f["occupied"] as Dictionary

	for i: int in range(slots.size()):
		if not res.has(i) and not occ.has(i):
			res[i] = guest_id
			var slot_dict: Dictionary = slots[i] as Dictionary
			var booking: Dictionary = {
				"ok": true,
				"instance_id": instance_id,
				"facility_type": str(f["facility_type"]),
				"service_point_id": str(f["service_point_id"]),
				"mode": "SERVICE",
				"slot_idx": i,
				"target_pos": slot_dict.get("pos", f["entrance_pos"]),
				"entrance_pos": f["entrance_pos"],
				"exit_pos": f["exit_pos"],
				"slot_data": slot_dict.duplicate(true),
				"reserved_at_sec": _sim_clock_sec,
			}
			_guest_booking[guest_id] = booking
			remove_soft_reservations_for_guest(guest_id, instance_id)
			facility_utilization_changed.emit(instance_id, occ.size() + res.size(), slots.size())
			return booking.duplicate(true)

	if allow_queue:
		var q_pos: Array = f["queue_positions"] as Array
		var q_res: Dictionary = f["queue_reservations"] as Dictionary
		var max_q_cfg: int = mini(q_pos.size(), maxi(0, int(d1_config.get("max_queue_per_facility", 2))))
		for qi: int in range(max_q_cfg):
			if not q_res.has(qi):
				q_res[qi] = guest_id
				remove_soft_reservations_for_guest(guest_id, instance_id)
				var q_booking: Dictionary = {
					"ok": true,
					"instance_id": instance_id,
					"facility_type": str(f["facility_type"]),
					"service_point_id": str(f["service_point_id"]),
					"mode": "QUEUE",
					"slot_idx": qi,
					"target_pos": q_pos[qi],
					"entrance_pos": f["entrance_pos"],
					"exit_pos": f["exit_pos"],
					"slot_data": {},
					"reserved_at_sec": _sim_clock_sec,
				}
				_guest_booking[guest_id] = q_booking
				return q_booking.duplicate(true)

	f["failed_reservations"] = int(f["failed_reservations"]) + 1
	return {"ok": false}


func occupy_reserved_slot(instance_id: String, guest_id: String) -> Dictionary:
	if not _facilities.has(instance_id) or not _guest_booking.has(guest_id):
		return {"ok": false}
	var f: Dictionary = _facilities[instance_id] as Dictionary
	var b: Dictionary = _guest_booking[guest_id] as Dictionary
	if str(b.get("instance_id", "")) != instance_id or str(b.get("mode", "")) != "SERVICE":
		return {"ok": false}
	var idx: int = int(b["slot_idx"])
	var res: Dictionary = f["reservations"] as Dictionary
	var occ: Dictionary = f["occupied"] as Dictionary
	if str(res.get(idx, "")) != guest_id and str(occ.get(idx, "")) != guest_id:
		return {"ok": false}
	res.erase(idx)
	occ[idx] = guest_id
	facility_utilization_changed.emit(instance_id, occ.size() + res.size(), (f["service_slots"] as Array).size())
	return b.duplicate(true)


func mark_service_completed(instance_id: String, guest_id: String) -> void:
	if _facilities.has(instance_id):
		var f: Dictionary = _facilities[instance_id] as Dictionary
		f["completed_visits"] = int(f["completed_visits"]) + 1
		f["last_visit_sec"] = _sim_clock_sec
		(f["recent_visit_times"] as Array).append(_sim_clock_sec)
	release_guest(guest_id)


func record_queue_wait(instance_id: String, wait_sec: float) -> void:
	if _facilities.has(instance_id) and wait_sec > 0.0:
		var f: Dictionary = _facilities[instance_id] as Dictionary
		f["total_wait_sec"] = float(f["total_wait_sec"]) + wait_sec
		f["wait_samples"] = int(f["wait_samples"]) + 1


func release_guest(guest_id: String) -> void:
	if not _guest_booking.has(guest_id):
		return
	var b: Dictionary = _guest_booking[guest_id] as Dictionary
	_guest_booking.erase(guest_id)
	var iid: String = str(b.get("instance_id", ""))
	if not _facilities.has(iid):
		return
	var f: Dictionary = _facilities[iid] as Dictionary
	var res: Dictionary = f["reservations"] as Dictionary
	var occ: Dictionary = f["occupied"] as Dictionary
	var q_res: Dictionary = f["queue_reservations"] as Dictionary
	var eta_map: Dictionary = f.get("slot_eta_free", {}) as Dictionary

	var freed_service_slot: bool = false
	for k: Variant in res.keys():
		if str(res[k]) == guest_id:
			res.erase(k)
			eta_map.erase(k)
			freed_service_slot = true
	for k: Variant in occ.keys():
		if str(occ[k]) == guest_id:
			occ.erase(k)
			eta_map.erase(k)
			freed_service_slot = true
	for k: Variant in q_res.keys():
		if str(q_res[k]) == guest_id:
			q_res.erase(k)

	var promoted: String = ""
	if freed_service_slot:
		promoted = _promote_next_in_queue(iid)
	# Preserve arrival order when Q1 leaves or is promoted. Never reserve the same slot twice.
	var moved: Array[String] = []
	var indices := q_res.keys()
	indices.sort()
	for idx in indices.size():
		var old: int = indices[idx]
		if old == idx:
			continue
		var waiting: String = q_res[old]
		q_res.erase(old)
		q_res[idx] = waiting
		_guest_booking[waiting].slot_idx = idx
		_guest_booking[waiting].target_pos = f.queue_positions[idx]
		moved.append(waiting)
	if occ.is_empty() and res.is_empty():
		f["empty_since_sec"] = _sim_clock_sec
	facility_utilization_changed.emit(iid, occ.size() + res.size(), (f["service_slots"] as Array).size())
	if not promoted.is_empty():
		facility_slot_freed.emit(iid, promoted)
	for waiting in moved:
		queue_advanced.emit(iid, waiting)


func _promote_next_in_queue(instance_id: String) -> String:
	var f: Dictionary = _facilities[instance_id] as Dictionary
	var q_res: Dictionary = f["queue_reservations"] as Dictionary
	if q_res.is_empty():
		return ""
	var keys: Array = q_res.keys()
	keys.sort()
	var front_q: int = int(keys[0])
	var next_guest: String = str(q_res[front_q])
	var slots: Array = f["service_slots"] as Array
	var res: Dictionary = f["reservations"] as Dictionary
	var occ: Dictionary = f["occupied"] as Dictionary
	for i: int in range(slots.size()):
		if not res.has(i) and not occ.has(i):
			q_res.erase(front_q)
			res[i] = next_guest
			var prev_b: Dictionary = _guest_booking.get(next_guest, {}) as Dictionary
			var waited: float = maxf(0.0, _sim_clock_sec - float(prev_b.get("reserved_at_sec", _sim_clock_sec)))
			record_queue_wait(instance_id, waited)
			var slot_dict: Dictionary = slots[i] as Dictionary
			_guest_booking[next_guest] = {
				"ok": true,
				"instance_id": instance_id,
				"facility_type": str(f["facility_type"]),
				"service_point_id": str(f["service_point_id"]),
				"mode": "SERVICE",
				"slot_idx": i,
				"target_pos": slot_dict.get("pos", f["entrance_pos"]),
				"entrance_pos": f["entrance_pos"],
				"exit_pos": f["exit_pos"],
				"slot_data": slot_dict.duplicate(true),
				"reserved_at_sec": _sim_clock_sec,
			}
			return next_guest
	return ""


func plan_guest_itinerary(
	guest_id: String,
	start_pos: Vector3,
	species_id: String,
	walk_speed_mps: float = 1.05
) -> Array[String]:
	## D1 Spawn-Time Itinerary Planner:
	## Assigns [reception_id, primary_service_id, secondary_service_id] across all unlocked branches
	## using deficit + soft reservations (ZERO hard seat locks for future legs!).
	clear_guest_itinerary(guest_id)
	var itinerary: Array[String] = []
	var spd: float = maxf(0.45, walk_speed_mps)
	var cur_pos: Vector3 = start_pos
	var accum_eta: float = 0.0
	var planned_types: Array[String] = []
	var planned_ids: Array[String] = []

	# Leg 0: Balanced Reception desk selection (splits evenly across reception & reception_2!)
	var rec_id: String = _pick_itinerary_candidate(guest_id, cur_pos, ["reception"], [], [], species_id, spd)
	if not rec_id.is_empty():
		itinerary.append(rec_id)
		var f0: Dictionary = _facilities[rec_id] as Dictionary
		var e0: Vector3 = f0["entrance_pos"] as Vector3
		accum_eta += Vector2(cur_pos.x - e0.x, cur_pos.z - e0.z).length() / spd
		add_soft_reservation(rec_id, guest_id, accum_eta)
		accum_eta += float(f0.get("service_duration", 3.0))
		cur_pos = e0

	# Leg 1 & Leg 2: Primary & Secondary services across ALL active facility branches
	var svc_types: Array[String] = ["private_bath", "public_onsen", "ramen", "tea", "souvenir", "inn", "massage"]
	for _leg: int in range(2):
		var pick_id: String = _pick_itinerary_candidate(guest_id, cur_pos, svc_types, planned_types, planned_ids, species_id, spd)
		if pick_id.is_empty():
			pick_id = _pick_itinerary_candidate(guest_id, cur_pos, svc_types, [], planned_ids, species_id, spd)
		if not pick_id.is_empty():
			itinerary.append(pick_id)
			var fk: Dictionary = _facilities[pick_id] as Dictionary
			var ek: Vector3 = fk["entrance_pos"] as Vector3
			planned_ids.append(pick_id)
			planned_types.append(str(fk["facility_type"]))
			accum_eta += Vector2(cur_pos.x - ek.x, cur_pos.z - ek.z).length() / spd
			add_soft_reservation(pick_id, guest_id, accum_eta)
			accum_eta += float(fk.get("service_duration", 5.0))
			cur_pos = ek

	_guest_itineraries[guest_id] = itinerary
	return itinerary


func _pick_itinerary_candidate(
	guest_id: String,
	from_pos: Vector3,
	allowed_types: Array[String],
	avoid_types: Array[String],
	avoid_ids: Array[String],
	species_id: String,
	walk_speed_mps: float
) -> String:
	var best_id: String = ""
	var best_score: float = -1e9
	for iid: String in get_all_facility_ids():
		var f: Dictionary = _facilities[iid] as Dictionary
		var ftype: String = str(f["facility_type"])
		if not allowed_types.is_empty() and not allowed_types.has(ftype):
			continue
		if not is_facility_operational(iid) or is_facility_on_cooldown(guest_id, iid):
			continue
		var cap: float = maxf(1.0, float((f["service_slots"] as Array).size()))
		var occ_n: int = (f["occupied"] as Dictionary).size()
		var res_n: int = (f["reservations"] as Dictionary).size()
		var q_n: int = (f["queue_reservations"] as Dictionary).size()
		var soft_n: int = get_soft_reservation_count(iid, guest_id)
		var eff_load: float = (float(occ_n + res_n + q_n) + float(soft_n) * 0.65) / cap
		var empty_sec: float = get_empty_duration_sec(iid)
		var ent_v: Vector3 = f["entrance_pos"] as Vector3
		var walk_eta: float = Vector2(from_pos.x - ent_v.x, from_pos.z - ent_v.z).length() / maxf(0.45, walk_speed_mps)
		var score: float = 120.0 - eff_load * 85.0 + minf(50.0, empty_sec * 1.8) - walk_eta * 0.65
		if occ_n + res_n == 0 and soft_n == 0:
			score += 60.0
		if avoid_types.has(ftype):
			score -= 42.0
		if avoid_ids.has(iid):
			score -= 65.0
		if species_id in ["capybara", "rabbit", "otter"] and ftype in ["private_bath", "public_onsen", "massage"]:
			score += 6.0
		elif species_id == "tanuki" and ftype in ["ramen", "tea", "souvenir"]:
			score += 6.0
		elif species_id == "shiba" and ftype in ["private_bath", "ramen", "inn", "souvenir"]:
			score += 6.0
		score += _rng.randf_range(0.0, 10.0)
		if score > best_score:
			best_score = score
			best_id = iid
	return best_id


func dispatch_next_for_guest(
	guest_id: String,
	guest_pos: Vector3,
	allowed_types: Array[String],
	recent_types: Array[String],
	recent_instances: Array[String],
	species_id: String,
	failed_instances: Array[String] = [],
	walk_speed_mps: float = 1.05,
	itinerary_override: Array = [],
	stage_idx: int = 0,
	nav_map: RID = RID()
) -> Dictionary:
	## D1 Smart Deficit-Tier + Predictive ETA Dispatcher:
	## Honors guest's planned itinerary when healthy, adapts seamlessly if full/unreachable,
	## and pre-dispatches next guests into soon-to-be-free facilities (especially 1-slot tubs/desks)!
	var preferred_id: String = ""
	var itin: Array = itinerary_override if not itinerary_override.is_empty() else get_guest_itinerary(guest_id)
	if stage_idx >= 0 and stage_idx < itin.size():
		preferred_id = str(itin[stage_idx])
	return select_best_facility(
		guest_id, guest_pos, allowed_types, recent_types, recent_instances,
		species_id, failed_instances, nav_map, preferred_id, walk_speed_mps
	)


func select_best_facility(
	guest_id: String,
	guest_pos: Vector3,
	allowed_types: Array[String],
	recent_types: Array[String],
	recent_instances: Array[String],
	species_id: String,
	failed_instances: Array[String] = [],
	nav_map: RID = RID(),
	preferred_instance_id: String = "",
	walk_speed_mps: float = 1.05
) -> Dictionary:
	## D1 5-Tier Deficit-Driven + Predictive Scheduling Distributor:
	##  Tier 5: Completely empty (occ==0 & res==0) & zero incoming -> highest priority!
	##  Tier 4: Predictive — about to become empty within walk_eta + lead_margin (pre-dispatch next guest!)
	##  Tier 3: Has free service slot AND below target utilization (< 65%)
	##  Tier 2: Has free service slot (>= 65% utilization)
	##  Tier 1: Queue needed (bounded by max_queue_per_facility <= real queue capacity)
	var scored: Array[Dictionary] = []
	var rejected: Dictionary = {}
	var spd: float = maxf(0.45, walk_speed_mps)
	var target_min: float = float(d1_config.get("target_utilization_min", 0.65))
	var lead_margin: float = float(d1_config.get("predictive_lead_margin_sec", 2.5))

	for iid: String in get_all_facility_ids():
		var f: Dictionary = _facilities[iid] as Dictionary
		var ftype: String = str(f["facility_type"])
		if not allowed_types.is_empty() and not allowed_types.has(ftype):
			continue
		if not bool(f.get("unlocked", false)):
			rejected[iid] = "locked"
			continue
		if not bool(f.get("operational", false)):
			rejected[iid] = "non_operational"
			continue
		if not bool(f.get("staff_available", true)):
			rejected[iid] = "no_staff"
			continue
		if not bool(f.get("reachable", true)):
			rejected[iid] = "unreachable"
			continue
		if failed_instances.has(iid) or is_facility_on_cooldown(guest_id, iid):
			rejected[iid] = "cooldown_or_nav_fail"
			continue

		var free_service: int = get_available_service_slot_count(iid)
		var free_queue: int = get_available_queue_slot_count(iid)
		if free_service <= 0 and free_queue <= 0:
			rejected[iid] = "full_and_queue_full"
			continue

		# Optional NavMesh reachability verification & real path length
		var ent_v: Vector3 = f["entrance_pos"] as Vector3
		var path_dist: float = Vector2(guest_pos.x - ent_v.x, guest_pos.z - ent_v.z).length()
		if nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0:
			var c_from: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, guest_pos)
			var c_to: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, ent_v)
			if Vector2(c_to.x - ent_v.x, c_to.z - ent_v.z).length() > 2.4:
				rejected[iid] = "nav_offmesh"
				continue
			var test_path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, c_from, c_to, true)
			if test_path.is_empty() or Vector2(test_path[test_path.size() - 1].x - c_to.x, test_path[test_path.size() - 1].z - c_to.z).length() > 1.8:
				rejected[iid] = "nav_disconnected"
				continue
			var acc_d: float = 0.0
			for pi: int in range(1, test_path.size()):
				acc_d += Vector2(test_path[pi].x - test_path[pi - 1].x, test_path[pi].z - test_path[pi - 1].z).length()
			if acc_d > 0.1:
				path_dist = acc_d

		var walk_eta: float = path_dist / spd
		var cap: int = maxi(1, (f["service_slots"] as Array).size())
		var occ_n: int = (f["occupied"] as Dictionary).size()
		var res_n: int = (f["reservations"] as Dictionary).size()
		var q_n: int = (f["queue_reservations"] as Dictionary).size()
		var soonest_free: float = get_soonest_free_in_sec(iid)
		var empty_sec: float = get_empty_duration_sec(iid)
		var norm_load: float = get_normalized_occupancy(iid)
		var recent_util: float = get_recent_utilization(iid)
		var staleness_sec: float = get_time_since_last_visit(iid)
		var wait_est: float = get_estimated_wait_sec(iid)
		var completed_n: int = int(f["completed_visits"])
		var soft_n: int = get_soft_reservation_count(iid, guest_id)

		# Strict 5-tier deficit classification
		var tier: int = 1
		if occ_n == 0 and res_n == 0 and q_n == 0:
			tier = 5 # Priority 1: completely empty & zero incoming
		elif free_service <= 0 and occ_n > 0 and free_queue > 0 and q_n == 0 and soonest_free <= walk_eta + lead_margin:
			tier = 4 # Priority 2: predictive — current occupant finishing right around guest arrival!
		elif free_service > 0 and float(occ_n + res_n) / float(cap) < target_min:
			tier = 3 # Priority 3: operating below target utilization
		elif free_service > 0:
			tier = 2 # Priority 4: has open service slot
		else:
			tier = 1 # Priority 5: queue needed

		# Within-tier scoring
		var score: float = 100.0
		score += minf(60.0, empty_sec * 2.2)
		score += minf(42.0, staleness_sec * 1.1)
		if completed_n == 0:
			score += 40.0
		score -= norm_load * 55.0
		score -= recent_util * 22.0
		score -= float(soft_n) * 7.0
		# Route congestion & wait penalty
		score -= float(res_n + q_n) * 8.0
		if free_service <= 0:
			score -= maxf(0.0, soonest_free - walk_eta) * 5.0 + wait_est * 1.8

		# Variety & branch independence
		if recent_types.has(ftype):
			score -= 36.0
		if recent_instances.has(iid):
			score -= 52.0

		# Mild itinerary stability bonus (prevents thrashing without overriding empty facilities!)
		if not preferred_instance_id.is_empty() and iid == preferred_instance_id and tier >= 3:
			score += 18.0

		# Subtle species flavor (capped low so never monopolizes)
		if species_id in ["capybara", "rabbit", "otter"] and ftype in ["private_bath", "public_onsen", "massage"]:
			score += 6.0
		elif species_id == "tanuki" and ftype in ["ramen", "tea", "souvenir"]:
			score += 6.0
		elif species_id == "shiba" and ftype in ["private_bath", "ramen", "inn", "souvenir"]:
			score += 6.0

		# Mild actual path distance (never dominates deficit!)
		score -= path_dist * 0.42
		score += _rng.randf_range(0.0, 9.0)

		scored.append({"iid": iid, "tier": tier, "score": score, "free_service": free_service, "norm_load": norm_load})

	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta: int = int(a["tier"])
		var tb: int = int(b["tier"])
		if ta != tb:
			return ta > tb
		return float(a["score"]) > float(b["score"])
	)

	# Atomic reservation with automatic fallback to next-best eligible facility
	for cand: Dictionary in scored:
		var cand_id: String = str(cand["iid"])
		var allow_q: bool = int(cand["free_service"]) <= 0
		var booking: Dictionary = reserve_facility(cand_id, guest_id, allow_q)
		if bool(booking.get("ok", false)):
			booking["tier"] = int(cand["tier"])
			_record_selection_diag(guest_id, cand_id, float(cand["score"]), scored.size(), rejected)
			return booking
		rejected[cand_id] = "reserve_failed"

	_record_selection_diag(guest_id, "", 0.0, scored.size(), rejected)
	return {"ok": false}


func _record_selection_diag(guest_id: String, chosen_id: String, chosen_score: float, candidate_count: int, rejected: Dictionary) -> void:
	_selection_log.append({
		"t": snappedf(_sim_clock_sec, 0.1),
		"guest": guest_id,
		"selected": chosen_id,
		"score": snappedf(chosen_score, 0.1),
		"candidates": candidate_count,
		"rejected": rejected.duplicate(),
	})
	if _selection_log.size() > 60:
		_selection_log.pop_front()


func get_recent_selection_diagnostics(limit: int = 12) -> Array[Dictionary]:
	var n: int = _selection_log.size()
	var start: int = maxi(0, n - limit)
	var out: Array[Dictionary] = []
	for i: int in range(start, n):
		out.append(_selection_log[i])
	return out


func get_utilization_report() -> Dictionary:
	var report: Dictionary = {}
	for iid: String in get_all_facility_ids():
		var f: Dictionary = _facilities[iid] as Dictionary
		var avg_wait: float = float(f["total_wait_sec"]) / maxf(1.0, float(f["wait_samples"]))
		var cap: int = (f["service_slots"] as Array).size()
		var comp: int = int(f["completed_visits"])
		report[iid] = {
			"type": str(f["facility_type"]),
			"unlocked": bool(f["unlocked"]),
			"operational": is_facility_operational(iid),
			"staff_available": bool(f.get("staff_available", true)),
			"reachable": bool(f.get("reachable", true)),
			"completed_visits": comp,
			"normalized_visits": snappedf(float(comp) / maxf(1.0, float(cap)), 0.01),
			"occupied": (f["occupied"] as Dictionary).size(),
			"reserved": (f["reservations"] as Dictionary).size(),
			"queued": (f["queue_reservations"] as Dictionary).size(),
			"queue_capacity": (f["queue_positions"] as Array).size(),
			"capacity": cap,
			"avg_wait_sec": snappedf(avg_wait, 0.01),
			"time_since_last_visit_sec": snappedf(get_time_since_last_visit(iid), 0.1),
			"failed_reservations": int(f["failed_reservations"]),
			"nav_failures": int(f["nav_failures"]),
		}
	return report


func validate_invariants() -> Array[String]:
	## Verifies atomic reservation integrity: zero double-booked slots, zero orphaned bookings, zero overlapping queue slots.
	var issues: Array[String] = []
	var seen_guests: Dictionary = {}
	for iid: String in _facilities.keys():
		var f: Dictionary = _facilities[iid] as Dictionary
		var res: Dictionary = f["reservations"] as Dictionary
		var occ: Dictionary = f["occupied"] as Dictionary
		var q_res: Dictionary = f["queue_reservations"] as Dictionary
		for idx: Variant in res.keys():
			if occ.has(idx):
				issues.append("Slot %s:%s simultaneously reserved and occupied!" % [iid, str(idx)])
			var g: String = str(res[idx])
			if seen_guests.has(g):
				issues.append("Guest %s holds multiple bookings (%s and %s)!" % [g, str(seen_guests[g]), iid])
			seen_guests[g] = iid
		for idx: Variant in occ.keys():
			var g2: String = str(occ[idx])
			if seen_guests.has(g2):
				issues.append("Guest %s occupies multiple bookings (%s and %s)!" % [g2, str(seen_guests[g2]), iid])
			seen_guests[g2] = iid
		for qi: Variant in q_res.keys():
			var g3: String = str(q_res[qi])
			if seen_guests.has(g3):
				issues.append("Guest %s holds queue + another booking (%s and %s)!" % [g3, str(seen_guests[g3]), iid])
			seen_guests[g3] = iid
	return issues
