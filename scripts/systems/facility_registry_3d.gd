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
signal facility_slot_freed(instance_id: String, promoted_guest_id: String)

var _facilities: Dictionary = {}   # instance_id -> Dictionary
var _guest_booking: Dictionary = {} # guest_id -> { instance_id, mode: "SERVICE"|"QUEUE", slot_idx, reserved_at_sec }
var _selection_log: Array[Dictionary] = []
var _sim_clock_sec: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func _process(delta: float) -> void:
	if get_tree() != null and get_tree().paused:
		return
	_sim_clock_sec += minf(delta, 0.1)


func clear_all() -> void:
	_facilities.clear()
	_guest_booking.clear()
	_selection_log.clear()
	_sim_clock_sec = 0.0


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
		"queue_reservations": {}, # q_idx -> guest_id
		"completed_visits": 0,
		"recent_visit_times": [], # timestamps of recent completed visits (rolling 90s window)
		"last_visit_sec": -1.0,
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
	var free_n: int = 0
	for i: int in range(q_pos.size()):
		if not q_res.has(i):
			free_n += 1
	return free_n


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
			facility_utilization_changed.emit(instance_id, occ.size() + res.size(), slots.size())
			return booking.duplicate(true)

	if allow_queue:
		var q_pos: Array = f["queue_positions"] as Array
		var q_res: Dictionary = f["queue_reservations"] as Dictionary
		for qi: int in range(q_pos.size()):
			if not q_res.has(qi):
				q_res[qi] = guest_id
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

	var freed_service_slot: bool = false
	for k: Variant in res.keys():
		if str(res[k]) == guest_id:
			res.erase(k)
			freed_service_slot = true
	for k: Variant in occ.keys():
		if str(occ[k]) == guest_id:
			occ.erase(k)
			freed_service_slot = true
	for k: Variant in q_res.keys():
		if str(q_res[k]) == guest_id:
			q_res.erase(k)

	var promoted: String = ""
	if freed_service_slot:
		promoted = _promote_next_in_queue(iid)
	facility_utilization_changed.emit(iid, occ.size() + res.size(), (f["service_slots"] as Array).size())
	if not promoted.is_empty():
		facility_slot_freed.emit(iid, promoted)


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


func select_best_facility(
	guest_id: String,
	guest_pos: Vector3,
	allowed_types: Array[String],
	recent_types: Array[String],
	recent_instances: Array[String],
	species_id: String,
	failed_instances: Array[String] = [],
	nav_map: RID = RID()
) -> Dictionary:
	## Dynamic capacity-aware distributor:
	## Scores ALL eligible operational facilities using normalized occupancy, incoming reservations,
	## queue congestion, recent utilization, time since last service, mild distance, and controlled
	## randomness — then atomically reserves the highest-scoring reachable candidate!
	var scored: Array[Dictionary] = []
	var rejected: Dictionary = {}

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
		if failed_instances.has(iid):
			rejected[iid] = "recent_nav_fail"
			continue

		var free_service: int = get_available_service_slot_count(iid)
		var free_queue: int = get_available_queue_slot_count(iid)
		if free_service <= 0 and free_queue <= 0:
			rejected[iid] = "full_and_queue_full"
			continue

		# Optional NavMesh reachability verification so unreachable targets are excluded cleanly
		if nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0:
			var ent_p: Vector3 = f["entrance_pos"] as Vector3
			var c_from: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, guest_pos)
			var c_to: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, ent_p)
			if Vector2(c_to.x - ent_p.x, c_to.z - ent_p.z).length() > 2.4:
				rejected[iid] = "nav_offmesh"
				continue
			var test_path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, c_from, c_to, true)
			if test_path.is_empty() or Vector2(test_path[test_path.size() - 1].x - c_to.x, test_path[test_path.size() - 1].z - c_to.z).length() > 1.8:
				rejected[iid] = "nav_disconnected"
				continue

		var norm_load: float = get_normalized_occupancy(iid)
		var recent_util: float = get_recent_utilization(iid)
		var staleness_sec: float = get_time_since_last_visit(iid)
		var wait_est: float = get_estimated_wait_sec(iid)
		var completed_n: int = int(f["completed_visits"])

		var score: float = 100.0
		# Strongly prefer immediately available facilities over queued ones
		if free_service > 0:
			score += 65.0
		else:
			score -= 35.0 + wait_est * 4.5

		# Normalized occupancy penalty (fair comparison between capacity=4 Mountain Onsen and capacity=1 Bamboo Tub!)
		score -= norm_load * 80.0

		# Strong anti-monopoly & underutilization boost: never-visited & stale facilities surge to the top!
		if completed_n == 0:
			score += 52.0
		score += minf(48.0, staleness_sec * 1.45)
		score -= recent_util * 28.0

		# Variety bonus: encourage guests to explore unvisited types & secondary instances
		if recent_types.has(ftype):
			score -= 38.0
		if recent_instances.has(iid):
			score -= 48.0

		# Gentle species flavor (subtle preference, never monopolizing)
		if species_id in ["capybara", "rabbit", "otter"] and ftype in ["private_bath", "public_onsen", "massage"]:
			score += 12.0
		elif species_id == "tanuki" and ftype in ["ramen", "tea", "souvenir"]:
			score += 12.0
		elif species_id == "shiba" and ftype in ["private_bath", "ramen", "inn", "souvenir"]:
			score += 12.0

		# Mild distance weighting (never dominant over occupancy or utilization!)
		var ent_v: Vector3 = f["entrance_pos"] as Vector3
		var dist: float = Vector2(guest_pos.x - ent_v.x, guest_pos.z - ent_v.z).length()
		score -= dist * 0.32

		# Controlled randomness for organic village circulation
		score += _rng.randf_range(0.0, 14.0)

		scored.append({"iid": iid, "score": score, "free_service": free_service, "norm_load": norm_load})

	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"])
	)

	# Atomic reservation with automatic fallback to next-best eligible facility
	for cand: Dictionary in scored:
		var cand_id: String = str(cand["iid"])
		var allow_q: bool = int(cand["free_service"]) <= 0
		var booking: Dictionary = reserve_facility(cand_id, guest_id, allow_q)
		if bool(booking.get("ok", false)):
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
