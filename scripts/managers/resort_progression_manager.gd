extends Node

## Manages Resort Level (1..50), EXP, Fame/Reputation, and 9-Zone Unlock System (Phase 3.5).
## Locked zones remain visible in Master World while disabling their service points for AI & revenue.
## Never re-locks zones already owned in legacy saves.

signal resort_exp_changed(current_exp: int, required_exp: int, delta: int)
signal resort_level_up(new_level: int)
signal zone_unlocked(zone_id: String)

const ZONES_CONFIG_PATH: String = "res://data/zones.json"

var balance: GameplayBalance = GameplayBalance.new()
var active_balance_version: String = GameplayBalance.BALANCE_VERSION_LEGACY
var resort_level: int = 1
var resort_exp: int = 0
var max_resort_level: int = 50

var _zones: Dictionary = {}          # zone_id -> Dictionary config
var _unlocked_zones: Dictionary = {} # zone_id -> true
var _service_to_zone: Dictionary = {} # service_point_id -> zone_id
var seen_unlock_notifications: Dictionary = {} # "b:<id>" or "z:<id>" -> true (save-safe dedupe)


func _ready() -> void:
	balance.apply_balance_version(active_balance_version)
	var rp: Dictionary = balance.config.get("resort_progression", {}) as Dictionary
	max_resort_level = clampi(int(rp.get("max_resort_level", 50)), 1, 100)
	load_zones()


func apply_balance_version(version: String) -> void:
	var norm: String = GameplayBalance.BALANCE_VERSION_D3 if version == GameplayBalance.BALANCE_VERSION_D3 else GameplayBalance.BALANCE_VERSION_LEGACY
	active_balance_version = norm
	balance.apply_balance_version(norm)
	var rp: Dictionary = balance.config.get("resort_progression", {}) as Dictionary
	max_resort_level = clampi(int(rp.get("max_resort_level", 50)), 1, 100)
	load_zones()
	if norm == GameplayBalance.BALANCE_VERSION_D3:
		_apply_d3_zone_overrides()


func _apply_d3_zone_overrides() -> void:
	var ov: Dictionary = GameplayBalance.load_d3_override_dict()
	var open_add: Variant = ov.get("default_open_zones_add", ["zone_east"])
	if open_add is Array:
		for z_add: Variant in (open_add as Array):
			var zid_a: String = str(z_add)
			if _zones.has(zid_a):
				(_zones[zid_a] as Dictionary)["default_unlocked"] = true
				_unlocked_zones[zid_a] = true
	var z_ov: Variant = ov.get("zones", {})
	if z_ov is Dictionary:
		for zid_v: Variant in (z_ov as Dictionary).keys():
			var zid: String = str(zid_v)
			if not _zones.has(zid) or not ((z_ov as Dictionary)[zid_v] is Dictionary):
				continue
			var dst: Dictionary = _zones[zid] as Dictionary
			var src: Dictionary = (z_ov as Dictionary)[zid_v] as Dictionary
			for k: Variant in src.keys():
				dst[str(k)] = src[k]
	# Ensure starter private_bath & watermill are NOT blocked while zone_northwest is locked in D3.
	_service_to_zone.erase("service_private_bath")
	_service_to_zone.erase("service_watermill")


func load_zones(path: String = ZONES_CONFIG_PATH) -> bool:
	_zones.clear()
	_unlocked_zones.clear()
	_service_to_zone.clear()
	if not FileAccess.file_exists(path):
		push_warning("ResortProgressionManager: Missing %s" % path)
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var json := JSON.new()
	var err: Error = json.parse(f.get_as_text())
	f.close()
	if err != OK or not (json.data is Dictionary):
		return false
	var list: Variant = (json.data as Dictionary).get("zones", [])
	if list is Array:
		for item: Variant in (list as Array):
			if item is Dictionary:
				var d: Dictionary = (item as Dictionary).duplicate(true)
				var zid: String = str(d.get("zone_id", ""))
				if zid.is_empty():
					continue
				_zones[zid] = d
				if bool(d.get("default_unlocked", false)):
					_unlocked_zones[zid] = true
				var sids: Variant = d.get("service_point_ids", [])
				if sids is Array:
					for sid: Variant in (sids as Array):
						_service_to_zone[str(sid)] = zid
	return true


func reset_to_defaults() -> void:
	resort_level = 1
	resort_exp = 0
	_unlocked_zones.clear()
	for zid: String in _zones.keys():
		if bool((_zones[zid] as Dictionary).get("default_unlocked", false)):
			_unlocked_zones[zid] = true
	resort_exp_changed.emit(resort_exp, get_exp_required(), 0)


func get_exp_required(level: int = resort_level) -> int:
	if level >= max_resort_level:
		return 0
	return balance.compute_resort_exp_required(level)


func get_fame_score() -> int:
	## Composite reputation score combining resort level, unlocked zones, building levels, and guests served.
	var bm: Node = _get_autoload("BuildingManager")
	var econ: Node = _get_autoload("EconomyManager")
	var b_levels: int = int(bm.call("get_total_building_levels")) if (bm != null and bm.has_method("get_total_building_levels")) else 0
	var served: int = int(econ.stats.total_guests_served) if (econ != null and "stats" in econ and econ.stats != null) else 0
	return resort_level * 100 + _unlocked_zones.size() * 75 + b_levels * 15 + served * 2


func add_exp(amount: int) -> void:
	var before := resort_level
	if add_exp_silent(amount):
		emit_exp_committed(before, amount)


func add_exp_silent(amount: int) -> bool:
	if amount <= 0 or resort_level >= max_resort_level:
		return false
	resort_exp += amount
	var req: int = get_exp_required()
	while resort_level < max_resort_level and req > 0 and resort_exp >= req:
		resort_exp -= req
		resort_level += 1
		req = get_exp_required()
	if resort_level >= max_resort_level:
		resort_exp = 0
	return true


func emit_exp_committed(before: int, amount: int, notify_quests: bool = true) -> void:
	for level: int in range(before + 1, resort_level + 1):
		resort_level_up.emit(level)
		if notify_quests:
			var qm: Node = _get_autoload("QuestManager")
			if qm != null:
				qm.call("notify_event", "resort_level_up", {"level": level})
	resort_exp_changed.emit(resort_exp, get_exp_required(), amount)


func get_event_exp(event_key: String) -> int:
	var rp: Dictionary = balance.config.get("resort_progression", {}) as Dictionary
	var rewards: Dictionary = rp.get("exp_rewards", {}) as Dictionary
	return maxi(0, int(rewards.get(event_key, 0)))


func grant_event_exp(event_key: String, _context_id: String = "") -> int:
	var amt := get_event_exp(event_key)
	if amt > 0:
		add_exp(amt)
	return amt


func is_zone_unlocked(zone_id: String) -> bool:
	return _unlocked_zones.has(zone_id)


func is_service_point_unlocked(service_point_id: String) -> bool:
	if not _service_to_zone.has(service_point_id):
		return true
	return is_zone_unlocked(str(_service_to_zone[service_point_id]))


func get_zone_config(zone_id: String) -> Dictionary:
	if _zones.has(zone_id):
		return (_zones[zone_id] as Dictionary).duplicate(true)
	return {}


func get_all_zones() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for zid: String in _zones.keys():
		var d: Dictionary = (_zones[zid] as Dictionary).duplicate(true)
		var blk: Dictionary = get_zone_unlock_blockers(zid)
		d["unlocked"] = is_zone_unlocked(zid)
		d["can_unlock"] = bool(blk.get("can_unlock", false))
		d["prereqs_met"] = bool(blk.get("prereqs_met", false))
		d["resort_level"] = int(blk.get("resort_level", resort_level))
		d["guests_served"] = int(blk.get("guests_served", 0))
		d["missing_level"] = bool(blk.get("missing_level", false))
		d["missing_guests"] = bool(blk.get("missing_guests", false))
		d["missing_buildings"] = blk.get("missing_buildings", [])
		d["required_building_names"] = blk.get("required_building_names", [])
		d["missing_coins"] = bool(blk.get("missing_coins", false))
		d["reason_text"] = str(blk.get("reason_text", ""))
		out.append(d)
	return out


func get_unlocked_zone_count() -> int:
	return _unlocked_zones.size()


func get_total_zone_count() -> int:
	return _zones.size()


func get_zone_unlock_blockers(zone_id: String) -> Dictionary:
	var out: Dictionary = {
		"can_unlock": false,
		"prereqs_met": false,
		"unlocked": is_zone_unlocked(zone_id),
		"resort_level": resort_level,
		"req_level": 1,
		"missing_level": false,
		"guests_served": 0,
		"req_guests": 0,
		"missing_guests": false,
		"required_buildings": [],
		"required_building_names": [],
		"missing_buildings": [],
		"missing_coins": false,
		"cost_coins": 0,
		"reason_text": "",
	}
	if not _zones.has(zone_id) or is_zone_unlocked(zone_id):
		return out
	var cfg: Dictionary = _zones[zone_id] as Dictionary
	var req_lvl: int = maxi(1, int(cfg.get("unlock_resort_level", 1)))
	var req_guests: int = maxi(0, int(cfg.get("required_guests_served", 0)))
	var cost: int = maxi(0, int(cfg.get("unlock_cost_coins", 0)))
	var econ: Node = _get_autoload("EconomyManager")
	var served: int = int(econ.stats.total_guests_served) if (econ != null and "stats" in econ and econ.stats != null) else 0
	var miss_lvl: bool = resort_level < req_lvl
	var miss_g: bool = req_guests > 0 and served < req_guests
	var miss_c: bool = cost > 0 and (econ == null or not bool(econ.call("can_afford", "coins", cost)))

	var req_b_ids: Array[String] = []
	var req_b_names: Array[String] = []
	var miss_b_names: Array[String] = []
	var req_bld: Variant = cfg.get("required_buildings", [])
	if req_bld is Array and not (req_bld as Array).is_empty():
		var bm: Node = _get_autoload("BuildingManager")
		for bid_v: Variant in (req_bld as Array):
			var bid_s: String = str(bid_v)
			req_b_ids.append(bid_s)
			var bd: BuildingData = bm.call("get_building", bid_s) as BuildingData if bm != null else null
			var disp: String = bd.display_name if bd != null else bid_s
			req_b_names.append(disp)
			if bd == null or (bd.state != BuildingData.State.ACTIVE and bd.state != BuildingData.State.UPGRADING):
				miss_b_names.append(disp)

	var parts: PackedStringArray = []
	if miss_lvl:
		parts.append("Cấp khu nghỉ dưỡng %d/%d" % [resort_level, req_lvl])
	if miss_g:
		parts.append("Lượt phục vụ %d/%d" % [served, req_guests])
	if not miss_b_names.is_empty():
		parts.append("Cần: %s" % ", ".join(miss_b_names))

	var prereqs_ok: bool = (not miss_lvl) and (not miss_g) and miss_b_names.is_empty()
	out["req_level"] = req_lvl
	out["missing_level"] = miss_lvl
	out["guests_served"] = served
	out["req_guests"] = req_guests
	out["missing_guests"] = miss_g
	out["required_buildings"] = req_b_ids
	out["required_building_names"] = req_b_names
	out["missing_buildings"] = miss_b_names
	out["missing_coins"] = miss_c
	out["cost_coins"] = cost
	out["prereqs_met"] = prereqs_ok
	out["can_unlock"] = prereqs_ok and (not miss_c)
	out["reason_text"] = " · ".join(parts)
	return out


func can_unlock_zone(zone_id: String) -> bool:
	return bool(get_zone_unlock_blockers(zone_id).get("can_unlock", false))


func unlock_zone(zone_id: String) -> bool:
	if not can_unlock_zone(zone_id):
		return false
	var cfg: Dictionary = _zones[zone_id] as Dictionary
	var cost: int = maxi(0, int(cfg.get("unlock_cost_coins", 0)))
	if cost > 0:
		var econ: Node = _get_autoload("EconomyManager")
		var tx_id: String = "unlock_zone:%s" % zone_id
		if not bool(econ.call("spend_currency", "coins", cost, "unlock_%s" % zone_id, tx_id)):
			return false

	_unlocked_zones[zone_id] = true
	zone_unlocked.emit(zone_id)
	grant_event_exp("zone_unlocked", zone_id)
	var qm: Node = _get_autoload("QuestManager")
	if qm != null and qm.has_method("notify_event"):
		qm.call("notify_event", "zone_unlocked", {"zone_id": zone_id, "unlocked_count": _unlocked_zones.size()})
	return true


func mark_unlock_notification_seen(key: String) -> void:
	if not key.is_empty():
		seen_unlock_notifications[key] = true


func is_unlock_notification_seen(key: String) -> bool:
	return seen_unlock_notifications.has(key)


func export_save_data() -> Dictionary:
	var list: Array[String] = []
	for zid: String in _unlocked_zones.keys():
		list.append(zid)
	var seen_list: Array[String] = []
	for sk: Variant in seen_unlock_notifications.keys():
		seen_list.append(str(sk))
	return {
		"resort_level": resort_level,
		"resort_exp": resort_exp,
		"unlocked_zones": list,
		"seen_unlock_notifications": seen_list,
	}


func load_from_save(save_data: Dictionary) -> void:
	if _zones.is_empty():
		load_zones()
	reset_to_defaults()
	seen_unlock_notifications.clear()
	var state: Variant = save_data.get("state", {})
	var prog: Variant = (state as Dictionary).get("progression", {}) if (state is Dictionary) else {}
	if prog is Dictionary and not (prog as Dictionary).is_empty():
		var p: Dictionary = prog as Dictionary
		resort_level = clampi(int(p.get("resort_level", 1)), 1, max_resort_level)
		resort_exp = maxi(0, int(p.get("resort_exp", 0)))
		var uz: Variant = p.get("unlocked_zones", [])
		if uz is Array:
			for z: Variant in (uz as Array):
				if _zones.has(str(z)):
					_unlocked_zones[str(z)] = true
		var sn: Variant = p.get("seen_unlock_notifications", [])
		if sn is Array:
			for sk2: Variant in (sn as Array):
				var s_str: String = str(sk2)
				if not s_str.is_empty():
					seen_unlock_notifications[s_str] = true

	# Never re-lock zones that already contain player-owned ACTIVE/UPGRADING/CONSTRUCTING buildings from legacy saves
	var bm: Node = _get_autoload("BuildingManager")
	if bm != null and bm.has_method("get_all_buildings"):
		for bd: BuildingData in bm.call("get_all_buildings"):
			if bd.state == BuildingData.State.ACTIVE or bd.state == BuildingData.State.UPGRADING or bd.state == BuildingData.State.CONSTRUCTING:
				if _zones.has(bd.zone_id):
					_unlocked_zones[bd.zone_id] = true

	resort_exp_changed.emit(resort_exp, get_exp_required(), 0)


func _get_autoload(name_str: String) -> Node:
	if get_tree() == null:
		return null
	return get_tree().get_root().get_node_or_null(name_str)
