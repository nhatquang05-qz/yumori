extends Node

## Multi-Instance Instant & Unlimited Facility Manager (Cats & Soup-inspired Idle Tycoon).
## - Manages 18+ independent facility instances across all service types (2-3 per core type)
## - All unlocks & upgrades are instantaneous (zero construction/upgrade wait timers!)
## - Unlimited facility levels (1, 10, 100, 1,000, 10,000+ with BigNumber arithmetic)
## - Supports x1, x10, x100, and MAX affordable bulk upgrades via closed-form O(1) geometric series
## - Immediate income/sec updates on every upgrade; never double-charges; preserves physical capacity

signal building_state_changed(building_id: String, new_state: String)
signal building_constructed(building_id: String)
signal building_upgraded(building_id: String, new_level: int, artwork_milestone: int)
signal total_income_changed(income_per_sec_str: String)

const BUILDINGS_CONFIG_PATH: String = "res://data/buildings.json"

var balance: GameplayBalance = GameplayBalance.new()
var active_balance_version: String = GameplayBalance.BALANCE_VERSION_LEGACY
var _buildings: Dictionary = {}        # building_id -> BuildingData
var _building_order: Array[String] = [] # Stable display order matching buildings.json
var _by_service_point: Dictionary = {} # service_point_id -> BuildingData
var _tx_seq: int = 0
var upgrade_actions: int = 0


func _ready() -> void:
	balance.apply_balance_version(active_balance_version)
	load_database()


func apply_balance_version(version: String) -> void:
	var norm: String = GameplayBalance.BALANCE_VERSION_D3 if version == GameplayBalance.BALANCE_VERSION_D3 else GameplayBalance.BALANCE_VERSION_LEGACY
	active_balance_version = norm
	balance.apply_balance_version(norm)
	load_database()
	if norm == GameplayBalance.BALANCE_VERSION_D3:
		_apply_d3_facility_overrides()
	total_income_changed.emit(get_total_income_per_second_bn().format_rate())


func _apply_d3_facility_overrides() -> void:
	var ov: Dictionary = GameplayBalance.load_d3_override_dict()
	var facs: Variant = ov.get("facilities", {})
	if not (facs is Dictionary):
		return
	for bid_v: Variant in (facs as Dictionary).keys():
		var bid: String = str(bid_v)
		if bid == "watermill" or not _buildings.has(bid):
			continue
		var src: Variant = (facs as Dictionary)[bid_v]
		if not (src is Dictionary):
			continue
		var d: Dictionary = src as Dictionary
		var bd: BuildingData = _buildings[bid] as BuildingData
		if d.has("base_income_per_sec"):
			bd.base_income_per_sec = maxf(0.0, float(d["base_income_per_sec"]))
		if d.has("base_revenue"):
			bd.base_revenue = maxi(0, int(d["base_revenue"]))
		if d.has("construction_cost"):
			bd.construction_cost_bn = BigNumber.from_variant(d["construction_cost"])
			bd.construction_cost = maxi(0, bd.construction_cost_bn.to_int_clamped())
		if d.has("upgrade_base_cost"):
			bd.upgrade_base_cost = maxi(10, int(d["upgrade_base_cost"]))
		if d.has("income_growth"):
			bd.income_growth = float(d["income_growth"])
		if d.has("cost_growth"):
			bd.cost_growth = float(d["cost_growth"])
		if d.has("unlock_resort_level"):
			bd.unlock_resort_level = maxi(1, int(d["unlock_resort_level"]))
		if d.has("required_guests_served"):
			bd.required_guests_served = maxi(0, int(d["required_guests_served"]))
		if d.has("required_zone"):
			bd.required_zone = str(d["required_zone"])


func _process(delta: float) -> void:
	advance_timers(delta)


func load_database(path: String = BUILDINGS_CONFIG_PATH) -> bool:
	upgrade_actions = 0
	_buildings.clear()
	_building_order.clear()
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
					_building_order.append(bd.building_id)
					if not bd.service_point_id.is_empty():
						_by_service_point[bd.service_point_id] = bd
	return true


func get_building(building_id: String) -> BuildingData:
	return _buildings.get(building_id, null) as BuildingData


func get_building_by_service_id(service_point_id: String) -> BuildingData:
	return _by_service_point.get(service_point_id, null) as BuildingData


func get_all_buildings() -> Array[BuildingData]:
	var out: Array[BuildingData] = []
	for bid: String in _building_order:
		if _buildings.has(bid):
			out.append(_buildings[bid] as BuildingData)
	return out


func get_buildings_by_type(facility_type: String) -> Array[BuildingData]:
	var out: Array[BuildingData] = []
	for bd: BuildingData in get_all_buildings():
		if bd.facility_type == facility_type:
			out.append(bd)
	return out


func get_active_building_count() -> int:
	var c: int = 0
	for bd: BuildingData in _buildings.values():
		if bd.is_unlocked_and_active():
			c += 1
	return c


func get_total_building_levels() -> int:
	var total: int = 0
	for bd: BuildingData in _buildings.values():
		if bd.is_unlocked_and_active():
			total += bd.current_level
	return total


# ==============================================================================
# ARBITRARY-SCALE BIGNUMBER INCOME & BULK UPGRADE FORMULAS
# ==============================================================================

func get_facility_income_per_sec_bn(building_id: String) -> BigNumber:
	var bd: BuildingData = get_building(building_id)
	if bd == null or not bd.is_unlocked_and_active() or bd.base_income_per_sec <= 0.0:
		return BigNumber.zero()
	var staff_bonus: float = _get_staff_revenue_bonus(bd.staff_id)
	return balance.compute_idle_income_per_sec_bn(
		bd.base_income_per_sec,
		bd.current_level,
		bd.facility_type,
		staff_bonus,
		bd.income_growth
	)


func get_total_income_per_second_bn() -> BigNumber:
	var total: BigNumber = BigNumber.zero()
	for bd: BuildingData in _buildings.values():
		if bd.is_unlocked_and_active() and bd.base_income_per_sec > 0.0:
			total = total.add(get_facility_income_per_sec_bn(bd.building_id))
	return total


func get_upgrade_cost_bn(building_id: String, count: int = 1) -> BigNumber:
	var bd: BuildingData = get_building(building_id)
	if bd == null or count <= 0:
		return BigNumber.zero()
	return balance.compute_bulk_upgrade_cost_bn(float(bd.upgrade_base_cost), bd.current_level, count, bd.cost_growth)


func get_max_affordable_upgrades(building_id: String) -> int:
	var bd: BuildingData = get_building(building_id)
	if bd == null or bd.state != BuildingData.State.ACTIVE:
		return 0
	var econ: Node = _get_autoload("EconomyManager")
	if econ == null or not econ.has_method("get_balance_bn"):
		return 0
	var budget: BigNumber = econ.call("get_balance_bn", "coins") as BigNumber
	var count: int = balance.compute_max_affordable_upgrades(float(bd.upgrade_base_cost), bd.current_level, budget, bd.cost_growth)
	if bd.max_level > 0:
		count = mini(count, maxi(0, bd.max_level - bd.current_level))
	return count


func get_bulk_upgrade_preview(building_id: String, mode: String = "x1") -> Dictionary:
	var bd: BuildingData = get_building(building_id)
	if bd == null:
		return {"count": 0, "cost_bn": BigNumber.zero(), "cost_str": "0", "can_afford": false}
	var econ: Node = _get_autoload("EconomyManager")
	var budget: BigNumber = econ.call("get_balance_bn", "coins") as BigNumber if (econ != null and econ.has_method("get_balance_bn")) else BigNumber.zero()

	var count: int = 1
	match mode.to_upper():
		"X10", "10":
			count = 10
		"X100", "100":
			count = 100
		"X1000", "1000":
			count = 1000
		"MAX":
			count = maxi(1, get_max_affordable_upgrades(building_id))
		_:
			count = 1
	if bd.max_level > 0:
		count = mini(count, maxi(0, bd.max_level - bd.current_level))

	var cost_bn: BigNumber = get_upgrade_cost_bn(building_id, count)
	var can_buy: bool = bd.state == BuildingData.State.ACTIVE and count > 0 and budget.gte(cost_bn)
	var staff_bonus: float = _get_staff_revenue_bonus(bd.staff_id)
	var inc_now: BigNumber = balance.compute_idle_income_per_sec_bn(bd.base_income_per_sec, bd.current_level, bd.facility_type, staff_bonus, bd.income_growth)
	var inc_after: BigNumber = balance.compute_idle_income_per_sec_bn(bd.base_income_per_sec, bd.current_level + count, bd.facility_type, staff_bonus, bd.income_growth)
	return {
		"mode": mode.to_upper(),
		"count": count,
		"cost_bn": cost_bn,
		"cost_str": cost_bn.format(),
		"can_afford": can_buy,
		"income_now_bn": inc_now,
		"income_after_bn": inc_after,
		"current_ips_str": inc_now.format_rate(),
		"next_ips_str": inc_after.format_rate(),
		"income_delta_bn": inc_after.sub_clamped_zero(inc_now),
	}


# ==============================================================================
# LEGACY-COMPATIBLE INT HELPERS
# ==============================================================================

func get_upgrade_cost(building_id: String) -> int:
	return maxi(1, get_upgrade_cost_bn(building_id, 1).to_int_clamped())


func get_effective_revenue_bn(building_id: String) -> BigNumber:
	var bd: BuildingData = get_building(building_id)
	if bd == null or bd.base_revenue <= 0:
		return BigNumber.zero()
	var staff_bonus: float = _get_staff_revenue_bonus(bd.staff_id)
	return balance.compute_service_revenue_bn(float(bd.base_revenue), bd.current_level, bd.facility_type, staff_bonus, bd.income_growth)


func get_effective_revenue(building_id: String) -> int:
	var bd: BuildingData = get_building(building_id)
	if bd == null or bd.base_revenue <= 0:
		return 0
	return maxi(1, get_effective_revenue_bn(building_id).to_int_clamped())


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


# ==============================================================================
# INSTANT UNLOCK, CONSTRUCTION & BULK UPGRADES
# ==============================================================================

func unlock_building(building_id: String) -> bool:
	var bd: BuildingData = get_building(building_id)
	if bd == null or bd.state != BuildingData.State.LOCKED:
		return false
	bd.state = BuildingData.State.AVAILABLE
	building_state_changed.emit(building_id, BuildingData.state_to_string(bd.state))
	return true


func _get_zone_vi_name(zone_id: String) -> String:
	match zone_id:
		"zone_northwest":
			return "Tây Bắc"
		"zone_northeast":
			return "Đông Bắc"
		"zone_east":
			return "Phía Đông"
		"zone_north":
			return "Phía Bắc"
		_:
			return zone_id


func get_construct_blockers(building_id: String) -> Dictionary:
	var bd: BuildingData = get_building(building_id)
	var out: Dictionary = {
		"can_construct": false,
		"missing_level": false,
		"resort_level": 1,
		"req_level": 1,
		"missing_guests": false,
		"guests_served": 0,
		"req_guests": 0,
		"missing_zone": false,
		"required_zone": "",
		"required_zone_name": "",
		"missing_coins": false,
		"cost_bn": BigNumber.zero(),
		"reason_text": "",
	}
	if bd == null or bd.state != BuildingData.State.AVAILABLE:
		return out

	var econ: Node = _get_autoload("EconomyManager")
	var rp: Node = _get_autoload("ResortProgressionManager")
	var resort_lvl: int = int(rp.get("resort_level")) if rp != null else 1
	var served: int = int(econ.stats.total_guests_served) if (econ != null and "stats" in econ and econ.stats != null) else 0
	var cost_bn: BigNumber = bd.construction_cost_bn if bd.construction_cost_bn.is_positive() else BigNumber.from_int(bd.construction_cost)

	var miss_lvl: bool = resort_lvl < bd.unlock_resort_level
	var miss_g: bool = bd.required_guests_served > 0 and served < bd.required_guests_served
	var miss_z: bool = not bd.required_zone.is_empty() and (rp == null or not bool(rp.call("is_zone_unlocked", bd.required_zone)))
	var miss_c: bool = cost_bn.is_positive() and (econ == null or not econ.has_method("can_afford_bn") or not bool(econ.call("can_afford_bn", "coins", cost_bn)))

	var parts: PackedStringArray = []
	if miss_lvl:
		parts.append("Cấp khu nghỉ dưỡng %d/%d" % [resort_lvl, bd.unlock_resort_level])
	if miss_g:
		parts.append("Lượt phục vụ %d/%d" % [served, bd.required_guests_served])
	if miss_z:
		parts.append("Mở khu %s" % _get_zone_vi_name(bd.required_zone))

	var prereqs_ok: bool = (not miss_lvl) and (not miss_g) and (not miss_z)
	out["missing_level"] = miss_lvl
	out["resort_level"] = resort_lvl
	out["req_level"] = bd.unlock_resort_level
	out["missing_guests"] = miss_g
	out["guests_served"] = served
	out["req_guests"] = bd.required_guests_served
	out["missing_zone"] = miss_z
	out["required_zone"] = bd.required_zone
	out["required_zone_name"] = _get_zone_vi_name(bd.required_zone) if not bd.required_zone.is_empty() else ""
	out["missing_coins"] = miss_c
	out["cost_bn"] = cost_bn
	out["reason_text"] = " · ".join(parts)
	out["prereqs_met"] = prereqs_ok
	out["can_construct"] = prereqs_ok and (not miss_c)
	return out


func can_construct(building_id: String) -> bool:
	return bool(get_construct_blockers(building_id).get("can_construct", false))


func start_construction(building_id: String) -> bool:
	## Unlocks and activates a facility instance instantaneously (zero wait timer!).
	if not can_construct(building_id):
		return false
	var bd: BuildingData = get_building(building_id)
	var econ: Node = _get_autoload("EconomyManager")
	_tx_seq += 1
	var tx_id: String = "construct:%s:%d" % [building_id, _tx_seq]
	var cost_bn: BigNumber = bd.construction_cost_bn if bd.construction_cost_bn.is_positive() else BigNumber.from_int(bd.construction_cost)
	if cost_bn.is_positive():
		if not bool(econ.call("spend_currency_bn", "coins", cost_bn, "construct_%s" % building_id, tx_id)):
			return false

	bd.state = BuildingData.State.ACTIVE
	bd.timer_remaining_sec = 0.0
	bd.timer_total_sec = 0.0
	building_state_changed.emit(building_id, "ACTIVE")
	building_constructed.emit(building_id)
	total_income_changed.emit(get_total_income_per_second_bn().format_rate())
	_notify_progression("building_constructed", building_id)
	return true


func can_upgrade(building_id: String, count: int = 1) -> bool:
	var bd: BuildingData = get_building(building_id)
	if bd == null or bd.state != BuildingData.State.ACTIVE or count <= 0:
		return false
	if bd.max_level > 0 and bd.current_level + count > bd.max_level:
		return false
	var cost_bn: BigNumber = get_upgrade_cost_bn(building_id, count)
	var econ: Node = _get_autoload("EconomyManager")
	if econ == null or not econ.has_method("can_afford_bn"):
		return false
	return bool(econ.call("can_afford_bn", "coins", cost_bn))


func start_upgrade(building_id: String, _instant: bool = true) -> bool:
	## All normal facility level upgrades are instantaneous (zero wait timers, zero cooldowns!).
	return upgrade_bulk(building_id, 1) > 0


func upgrade_bulk(building_id: String, count_or_mode: Variant = 1) -> int:
	## Atomically purchases x1, x10, x100, or MAX upgrades in O(1) using BigNumber geometric series.
	## Returns the actual number of levels added (0 if unaffordable or inactive).
	var bd: BuildingData = get_building(building_id)
	if bd == null or bd.state != BuildingData.State.ACTIVE:
		return 0

	var count: int = 0
	if count_or_mode is String:
		var m: String = str(count_or_mode).to_upper()
		if m == "MAX":
			count = get_max_affordable_upgrades(building_id)
		elif m == "X10" or m == "10":
			count = 10
		elif m == "X100" or m == "100":
			count = 100
		elif m == "X1000" or m == "1000":
			count = 1000
		else:
			count = 1
	else:
		var c_int: int = int(count_or_mode)
		count = get_max_affordable_upgrades(building_id) if c_int <= 0 else c_int

	if bd.max_level > 0:
		count = mini(count, maxi(0, bd.max_level - bd.current_level))
	if count <= 0:
		return 0

	var cost_bn: BigNumber = get_upgrade_cost_bn(building_id, count)
	var econ: Node = _get_autoload("EconomyManager")
	if econ == null or not econ.has_method("spend_currency_bn"):
		return 0

	_tx_seq += 1
	var target_level: int = bd.current_level + count
	var tx_id: String = "upgrade:%s:L%d->L%d:%d" % [building_id, bd.current_level, target_level, _tx_seq]
	if not bool(econ.call("spend_currency_bn", "coins", cost_bn, "upgrade_%s_x%d" % [building_id, count], tx_id)):
		return 0

	bd.current_level = target_level
	upgrade_actions += 1 # One successful purchase, including bulk, as in the original quest.
	bd.timer_remaining_sec = 0.0
	bd.timer_total_sec = 0.0
	bd.state = BuildingData.State.ACTIVE
	var milestone: int = balance.get_artwork_milestone_level(bd.current_level)
	building_state_changed.emit(bd.building_id, "ACTIVE")
	building_upgraded.emit(bd.building_id, bd.current_level, milestone)
	total_income_changed.emit(get_total_income_per_second_bn().format_rate())
	_notify_progression("building_upgraded", bd.building_id)
	return count


# ==============================================================================
# PERSISTENT SMART QUICK UPGRADE ENGINE (CHEAPEST FACILITY + LARGEST TIER)
# ==============================================================================

var quick_batch := 1
const QUICK_UPGRADE_TIERS: Array[int] = [1000, 100, 10, 1]


func get_quick_upgrade_quote() -> Dictionary:
	# Compare equally sized purchases. Never silently change the selected batch.
	var best_bd: BuildingData = null
	var best_single_cost: BigNumber = null

	for bid: String in _building_order:
		var bd: BuildingData = _buildings.get(bid, null) as BuildingData
		if bd == null or bd.state != BuildingData.State.ACTIVE:
			continue
		if bd.base_income_per_sec <= 0.0:
			continue
		if bd.max_level > 0 and bd.current_level >= bd.max_level:
			continue
		if bd.max_level > 0 and bd.max_level - bd.current_level < quick_batch:
			continue
		var c1: BigNumber = get_upgrade_cost_bn(bid, quick_batch)
		if c1 == null or not c1.is_positive():
			continue
		if best_bd == null:
			best_bd = bd
			best_single_cost = c1
		elif c1.lt(best_single_cost):
			best_bd = bd
			best_single_cost = c1
		elif c1.eq(best_single_cost) and bd.current_level < best_bd.current_level:
			best_bd = bd
			best_single_cost = c1

	if best_bd == null:
		if quick_batch > 1:
			quick_batch = 1
			return get_quick_upgrade_quote()
		return {
			"valid": false,
			"building_id": "",
			"display_name": "",
			"facility_type": "",
			"level_before": 0,
			"level_after": 0,
			"count": 0,
			"tier_label": "x1",
			"cost_bn": BigNumber.zero(),
			"cost_str": "0",
			"single_cost_bn": BigNumber.zero(),
			"single_cost_str": "0",
			"income_now_bn": BigNumber.zero(),
			"income_after_bn": BigNumber.zero(),
			"income_delta_bn": BigNumber.zero(),
			"income_delta_str": "0/s",
			"can_afford": false,
			"quote_signature": "",
		}

	var econ: Node = _get_autoload("EconomyManager")
	var budget: BigNumber = econ.call("get_balance_bn", "coins") as BigNumber if (econ != null and econ.has_method("get_balance_bn")) else BigNumber.zero()
	var bid: String = best_bd.building_id

	var chosen_count := quick_batch
	var chosen_cost := best_single_cost
	var can_buy := budget.gte(chosen_cost)
	best_single_cost = get_upgrade_cost_bn(bid,1)

	var staff_bonus: float = _get_staff_revenue_bonus(best_bd.staff_id)
	var inc_now: BigNumber = balance.compute_idle_income_per_sec_bn(best_bd.base_income_per_sec, best_bd.current_level, best_bd.facility_type, staff_bonus, best_bd.income_growth)
	var inc_after: BigNumber = balance.compute_idle_income_per_sec_bn(best_bd.base_income_per_sec, best_bd.current_level + chosen_count, best_bd.facility_type, staff_bonus, best_bd.income_growth)
	var inc_delta: BigNumber = inc_after.sub_clamped_zero(inc_now)
	var cost_s: String = chosen_cost.format()
	var sig: String = "%s:%d:+%d:%s" % [bid, best_bd.current_level, chosen_count, str(chosen_cost.to_dict())]

	return {
		"valid": true,
		"building_id": bid,
		"display_name": best_bd.display_name,
		"facility_type": best_bd.facility_type,
		"level_before": best_bd.current_level,
		"level_after": best_bd.current_level + chosen_count,
		"count": chosen_count,
		"tier_label": "x%d" % chosen_count,
		"cost_bn": chosen_cost,
		"cost_str": cost_s,
		"single_cost_bn": best_single_cost,
		"single_cost_str": best_single_cost.format(),
		"income_now_bn": inc_now,
		"income_after_bn": inc_after,
		"income_delta_bn": inc_delta,
		"income_delta_str": inc_delta.format_rate(),
		"can_afford": can_buy,
		"quote_signature": sig,
	}


func execute_quick_upgrade(expected_building_id: String, expected_count: int, expected_quote_sig: String = "") -> Dictionary:
	## Validates the displayed Quick Upgrade quote against live state before purchasing.
	## If stale, returns ok=false, stale=true with the refreshed quote (never silently buys a different target!).
	var live: Dictionary = get_quick_upgrade_quote()
	if not bool(live.get("valid", false)):
		return {"ok": false, "stale": true, "added": 0, "quote": live}

	var live_bid: String = str(live.get("building_id", ""))
	var live_cnt: int = int(live.get("count", 0))
	var live_sig: String = str(live.get("quote_signature", ""))
	var matches_quote: bool = (live_bid == expected_building_id and live_cnt == expected_count)
	if not expected_quote_sig.is_empty():
		matches_quote = matches_quote and (live_sig == expected_quote_sig)

	if not matches_quote:
		return {"ok": false, "stale": true, "added": 0, "quote": live}
	if not bool(live.get("can_afford", false)):
		return {"ok": false, "stale": false, "added": 0, "quote": live}

	var added: int = upgrade_bulk(live_bid, live_cnt)
	if added <= 0:
		return {"ok": false, "stale": false, "added": 0, "quote": get_quick_upgrade_quote()}

	var gm: Node = _get_autoload("GameManager")
	if gm != null and gm.has_method("save_all_managers"):
		gm.call("save_all_managers")
	else:
		var save_mgr: Node = _get_autoload("SaveManager")
		if save_mgr != null and save_mgr.has_method("get_data") and save_mgr.has_method("save_game"):
			var sdata: Dictionary = save_mgr.call("get_data") as Dictionary
			if not sdata.is_empty():
				if not sdata.has("state") or not (sdata["state"] is Dictionary):
					sdata["state"] = {}
				(sdata["state"] as Dictionary)["buildings"] = export_save_data()
				var econ_s: Node = _get_autoload("EconomyManager")
				if econ_s != null and econ_s.has_method("export_save_data"):
					sdata["economy"] = econ_s.call("export_save_data")
				save_mgr.call("save_game", sdata)

	var bd_after: BuildingData = get_building(live_bid)
	var next_q: Dictionary = get_quick_upgrade_quote()
	return {
		"ok": true,
		"stale": false,
		"added": added,
		"building_id": live_bid,
		"display_name": str(live.get("display_name", live_bid)),
		"new_level": bd_after.current_level if bd_after != null else int(live.get("level_after", 1)),
		"spent_bn": live.get("cost_bn", BigNumber.zero()),
		"spent_str": str(live.get("cost_str", "0")),
		"next_quote": next_q,
	}


func advance_timers(_delta_sec: float) -> void:
	## Instant-upgrade tycoon mode has zero active wait timers; finishes any stale state cleanly.
	for bd: BuildingData in _buildings.values():
		if bd.state == BuildingData.State.CONSTRUCTING or bd.state == BuildingData.State.UPGRADING:
			bd.timer_remaining_sec = 0.0
			bd.timer_total_sec = 0.0
			bd.state = BuildingData.State.ACTIVE
			building_state_changed.emit(bd.building_id, "ACTIVE")


func export_save_data() -> Dictionary:
	var out: Dictionary = {}
	for bid: String in _buildings.keys():
		out[bid] = (_buildings[bid] as BuildingData).export_save()
	return out


func load_from_save(save_data: Dictionary) -> void:
	var sm_save: Node = _get_autoload("SaveManager")
	var target_ver: String = active_balance_version
	if save_data.has("meta") and save_data["meta"] is Dictionary:
		if sm_save != null and sm_save.has_method("get_balance_version_from_data"):
			target_ver = str(sm_save.call("get_balance_version_from_data", save_data))
		else:
			var bv: String = str((save_data["meta"] as Dictionary).get("balance_version", ""))
			if bv == GameplayBalance.BALANCE_VERSION_D3 or bv == GameplayBalance.BALANCE_VERSION_LEGACY:
				target_ver = bv
	if _buildings.is_empty() or target_ver != active_balance_version:
		apply_balance_version(target_ver)
	var state: Variant = save_data.get("state", {})
	var b_raw: Variant = (state as Dictionary).get("buildings", {}) if (state is Dictionary) else {}
	if state is Dictionary:
		var old: Variant = state.get("quests", {})
		if old is Dictionary:
			old = old.get("achievements", {})
		if old is Dictionary:
			old = old.get("ach_upgrades_10", {})
		upgrade_actions = maxi(0, int(state.get("building_upgrade_actions", old.get("progress", 0) if old is Dictionary else 0)))
	if b_raw is Dictionary:
		for bid: Variant in (b_raw as Dictionary).keys():
			var bd: BuildingData = get_building(str(bid))
			if bd != null and (b_raw as Dictionary)[bid] is Dictionary:
				bd.import_save((b_raw as Dictionary)[bid] as Dictionary)
	total_income_changed.emit(get_total_income_per_second_bn().format_rate())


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


func _get_staff_speed_bonus(_staff_id: String) -> float:
	## Staff level upgrades do not shorten service duration; building-level stats remain independent.
	return 0.0


func _notify_progression(event_name: String, building_id: String) -> void:
	var rp: Node = _get_autoload("ResortProgressionManager")
	if rp != null and rp.has_method("grant_event_exp"):
		rp.call("grant_event_exp", event_name, building_id)
	var qm: Node = _get_autoload("QuestManager")
	if qm != null and qm.has_method("notify_event"):
		qm.call("notify_event", event_name, {"building_id": building_id, "amount": 1})
	var tut: Node = _get_autoload("TutorialManager")
	if tut != null and tut.has_method("notify_event") and event_name == "building_upgraded":
		tut.call("notify_event", "building_upgraded")
