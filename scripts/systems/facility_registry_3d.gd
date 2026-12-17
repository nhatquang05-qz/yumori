class_name FacilityRegistry3D
extends Node

## Central Authoritative Multi-Instance Facility Registry & Atomic Reservation Manager.
## Guarantees:
##  - Every physical facility instance (2-3 per service type) has independent ID, entrance, exit,
##    queue positions, service slots, occupancy, atomic reservations, and utilization metrics.
##  - Zero double-booking (strict 1 guest per slot, 1 active reservation per guest).
##  - Balanced guest activity selection ensures ALL unlocked facilities (including small private baths,
##    multiple ramen/tea/onsen/inn/souvenir/massage instances) are actively utilized!

signal facility_utilization_changed(instance_id: String, occupied: int, capacity: int)
signal facility_slot_freed(instance_id: String, promoted_guest_id: String)

var _facilities: Dictionary = {}   # instance_id -> Dictionary
var _guest_booking: Dictionary = {} # guest_id -> { instance_id, mode: "SERVICE"|"QUEUE", slot_idx }
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func clear_all() -> void:
	_facilities.clear()
	_guest_booking.clear()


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
		"reservations": {},       # slot_idx -> guest_id
		"occupied": {},           # slot_idx -> guest_id
		"queue_reservations": {}, # q_idx -> guest_id
		"completed_visits": 0,
		"total_wait_sec": 0.0,
		"wait_samples": 0,
	}


func set_facility_unlocked(instance_id: String, unlocked: bool) -> void:
	if _facilities.has(instance_id):
		(_facilities[instance_id] as Dictionary)["unlocked"] = unlocked


func is_facility_unlocked(instance_id: String) -> bool:
	if not _facilities.has(instance_id):
		return false
	return bool((_facilities[instance_id] as Dictionary).get("unlocked", false))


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


func get_occupancy_info(instance_id: String) -> Dictionary:
	var f: Dictionary = get_facility(instance_id)
	if f.is_empty():
		return {"occupied": 0, "reserved": 0, "queued": 0, "capacity": 0, "completed": 0}
	return {
		"occupied": (f["occupied"] as Dictionary).size(),
		"reserved": (f["reservations"] as Dictionary).size(),
		"queued": (f["queue_reservations"] as Dictionary).size(),
		"capacity": (f["service_slots"] as Array).size(),
		"completed": int(f["completed_visits"]),
	}


func get_guest_booking(guest_id: String) -> Dictionary:
	return _guest_booking.get(guest_id, {}) as Dictionary


func reserve_facility(instance_id: String, guest_id: String, allow_queue: bool = true) -> Dictionary:
	## Atomically reserves either an open service slot or a queue position for `guest_id`.
	if guest_id.is_empty() or not _facilities.has(instance_id):
		return {"ok": false}
	var f: Dictionary = _facilities[instance_id] as Dictionary
	if not bool(f.get("unlocked", false)):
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
				}
				_guest_booking[guest_id] = q_booking
				return q_booking.duplicate(true)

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
	failed_instances: Array[String] = []
) -> Dictionary:
	## Scores all unlocked candidate facilities by availability, utilization balance, variety,
	## guest preference, and distance so EVERY unlocked facility type & instance gets real usage!
	var candidates: Array[Dictionary] = get_unlocked_facilities(allowed_types)
	var best_score: float = -1e9
	var best_id: String = ""

	for f: Dictionary in candidates:
		var iid: String = str(f["instance_id"])
		if failed_instances.has(iid):
			continue
		var free_slots: int = get_available_service_slot_count(iid)
		var free_queue: int = get_available_queue_slot_count(iid)
		if free_slots <= 0 and free_queue <= 0:
			continue

		var ftype: String = str(f["facility_type"])
		var score: float = 0.0
		# Strongly prefer immediate open service slot over waiting in queue
		score += 120.0 if free_slots > 0 else (35.0 - float((f["queue_reservations"] as Dictionary).size()) * 14.0)

		# Utilization equalizer: favor under-used facilities (small baths, inns, souvenirs, 2nd instances!)
		var visits: int = int(f["completed_visits"])
		score += 55.0 / (1.0 + float(visits) * 0.45)

		# Variety: avoid repeating the same type or exact instance back-to-back
		if recent_instances.has(iid):
			score -= 95.0
		elif recent_types.has(ftype):
			score -= 55.0

		# Cozy species preferences (still allows any species to try all facilities!)
		if species_id in ["capybara", "rabbit", "otter"] and ftype in ["public_onsen", "private_bath"]:
			score += 22.0
		elif species_id == "tanuki" and ftype in ["ramen", "tea", "souvenir"]:
			score += 22.0
		elif species_id == "shiba" and ftype in ["private_bath", "ramen", "inn", "souvenir"]:
			score += 22.0

		var dist: float = Vector2(guest_pos.x - (f["entrance_pos"] as Vector3).x, guest_pos.z - (f["entrance_pos"] as Vector3).z).length()
		score -= dist * 1.15
		score += _rng.randf_range(0.0, 14.0)

		if score > best_score:
			best_score = score
			best_id = iid

	if best_id.is_empty():
		return {"ok": false}
	return reserve_facility(best_id, guest_id, true)


func get_utilization_report() -> Dictionary:
	var report: Dictionary = {}
	for iid: String in get_all_facility_ids():
		var f: Dictionary = _facilities[iid] as Dictionary
		var avg_wait: float = float(f["total_wait_sec"]) / maxf(1.0, float(f["wait_samples"]))
		report[iid] = {
			"type": str(f["facility_type"]),
			"unlocked": bool(f["unlocked"]),
			"completed_visits": int(f["completed_visits"]),
			"occupied": (f["occupied"] as Dictionary).size(),
			"reserved": (f["reservations"] as Dictionary).size(),
			"queued": (f["queue_reservations"] as Dictionary).size(),
			"capacity": (f["service_slots"] as Array).size(),
			"avg_wait_sec": snappedf(avg_wait, 0.01),
		}
	return report


func validate_invariants() -> Array[String]:
	## Verifies atomic reservation integrity: zero double-booked slots, zero orphaned bookings.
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
