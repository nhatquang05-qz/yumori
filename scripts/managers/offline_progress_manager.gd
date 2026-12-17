extends Node

## Offline Progression Manager (Phase 3.6).
## - Tracks last_active_unix & last_save_unix
## - Calculates capped offline revenue (max 8h, 60% efficiency) from active buildings ONLY
## - Resolves offline construction & upgrade timers via BuildingManager
## - Never fabricates EXP, animal discoveries, or quest progress
## - Guards against clock rollback, negative time, duplicate claims, and mid-claim crash
## - Exposes future Rewarded-Ad 2x claim hook without integrating any ad SDK

signal offline_summary_ready(summary: Dictionary)
signal offline_rewards_claimed(coins_earned: int, doubled: bool, session_tx_id: String)

var balance: GameplayBalance = GameplayBalance.new()
var last_active_unix: int = 0
var last_save_unix: int = 0
var pending_summary: Dictionary = {}

var _claimed_session_ids: Dictionary = {} # session_tx_id -> true
var _claimed_order: Array[String] = []


func _ready() -> void:
	balance.load_from_json()


func record_activity(now_unix: int = -1) -> void:
	var ts: int = now_unix if now_unix > 0 else int(Time.get_unix_time_from_system())
	# Never move last_active_unix backwards if device clock rolled back
	if ts > last_active_unix:
		last_active_unix = ts


func evaluate_offline_progress(now_unix: int = -1) -> Dictionary:
	var now_ts: int = now_unix if now_unix > 0 else int(Time.get_unix_time_from_system())
	pending_summary.clear()

	if last_active_unix <= 0:
		last_active_unix = now_ts
		return _empty_summary("first_session", now_ts)

	var raw_elapsed: int = now_ts - last_active_unix
	if raw_elapsed < 0:
		# Device clock was moved backwards -> reject reward safely without crashing
		return {
			"eligible": false,
			"clock_anomaly": true,
			"raw_elapsed_sec": raw_elapsed,
			"clamped_elapsed_sec": 0,
			"estimated_coins": 0,
			"buildings_completed": [],
			"session_tx_id": "",
			"claimed": false,
		}

	var off_cfg: Dictionary = balance.config.get("offline", {}) as Dictionary
	var min_sec: int = maxi(1, int(off_cfg.get("min_offline_seconds", 60)))
	var max_sec: int = maxi(min_sec, int(off_cfg.get("max_offline_seconds", 28800)))
	var efficiency: float = clampf(float(off_cfg.get("offline_efficiency", 0.60)), 0.05, 1.0)
	var visits_per_min_cap: float = clampf(float(off_cfg.get("estimated_visits_per_minute_per_capacity", 0.35)), 0.05, 2.0)

	if raw_elapsed < min_sec:
		record_activity(now_ts)
		return _empty_summary("below_minimum", now_ts)

	var clamped_sec: int = mini(raw_elapsed, max_sec)
	var elapsed_min: float = float(clamped_sec) / 60.0

	# 1. Advance construction/upgrade timers first & record which buildings finished offline
	var completed_buildings: Array[String] = []
	var bm: Node = _get_autoload("BuildingManager")
	var rp: Node = _get_autoload("ResortProgressionManager")
	if bm != null and bm.has_method("get_all_buildings"):
		var before_states: Dictionary = {}
		for bd: BuildingData in bm.call("get_all_buildings"):
			before_states[bd.building_id] = bd.state
		bm.call("advance_timers", float(clamped_sec))
		for bd: BuildingData in bm.call("get_all_buildings"):
			var prev: int = int(before_states.get(bd.building_id, BuildingData.State.LOCKED))
			if (prev == BuildingData.State.CONSTRUCTING or prev == BuildingData.State.UPGRADING) and bd.state == BuildingData.State.ACTIVE:
				completed_buildings.append(bd.building_id)

	# 2. Estimate offline revenue strictly from ACTIVE unlocked buildings
	var estimated_coins_f: float = 0.0
	if bm != null and bm.has_method("get_all_buildings"):
		for bd: BuildingData in bm.call("get_all_buildings"):
			if bd.state != BuildingData.State.ACTIVE or bd.base_revenue <= 0:
				continue
			if rp != null and rp.has_method("is_zone_unlocked") and not bool(rp.call("is_zone_unlocked", bd.zone_id)):
				continue
			var eff_rev: int = int(bm.call("get_effective_revenue", bd.building_id))
			var cap: int = bd.get_effective_capacity()
			estimated_coins_f += float(eff_rev) * float(cap) * visits_per_min_cap * elapsed_min * efficiency

	var estimated_coins: int = maxi(0, int(round(estimated_coins_f)))
	var tx_id: String = "offline:%d:%d" % [last_active_unix, now_ts]

	if _claimed_session_ids.has(tx_id):
		return _empty_summary("already_claimed", now_ts)

	pending_summary = {
		"eligible": estimated_coins > 0 or not completed_buildings.is_empty(),
		"clock_anomaly": false,
		"raw_elapsed_sec": raw_elapsed,
		"clamped_elapsed_sec": clamped_sec,
		"capped": raw_elapsed > max_sec,
		"efficiency": efficiency,
		"estimated_coins": estimated_coins,
		"doubled_coins": estimated_coins * 2,
		"buildings_completed": completed_buildings,
		"session_tx_id": tx_id,
		"claimed": false,
		"from_unix": last_active_unix,
		"to_unix": now_ts,
	}
	if bool(pending_summary["eligible"]):
		offline_summary_ready.emit(pending_summary.duplicate(true))
	return pending_summary.duplicate(true)


func has_pending_rewards() -> bool:
	return not pending_summary.is_empty() and bool(pending_summary.get("eligible", false)) and not bool(pending_summary.get("claimed", false))


func claim_offline_rewards(double_via_ad: bool = false) -> int:
	## Atomically pays offline coins, records claimed tx_id, advances timestamp, and persists immediately.
	## Parameter `double_via_ad` is a future Rewarded Ads hook (no AdMob SDK integrated in Phase 3.6).
	if not has_pending_rewards():
		return 0

	var tx_id: String = str(pending_summary.get("session_tx_id", ""))
	if tx_id.is_empty() or _claimed_session_ids.has(tx_id):
		pending_summary["claimed"] = true
		return 0

	var base_coins: int = maxi(0, int(pending_summary.get("estimated_coins", 0)))
	var payout: int = base_coins * 2 if double_via_ad else base_coins

	# Mark claimed BEFORE saving so a crash mid-claim can never double-pay
	_register_claimed_session(tx_id)
	pending_summary["claimed"] = true
	record_activity(int(pending_summary.get("to_unix", int(Time.get_unix_time_from_system()))))

	if payout > 0:
		var econ: Node = _get_autoload("EconomyManager")
		if econ != null and econ.has_method("add_currency"):
			if not bool(econ.call("add_currency", "coins", payout, "offline_reward", tx_id)):
				return 0

	# Persist atomically alongside claimed state
	var gm: Node = _get_autoload("GameManager")
	if gm != null and gm.has_method("save_current_state") and bool(gm.get("is_initialized")):
		gm.call("save_current_state")

	offline_rewards_claimed.emit(payout, double_via_ad, tx_id)
	return payout


func export_save_data() -> Dictionary:
	var now_ts: int = int(Time.get_unix_time_from_system())
	last_save_unix = now_ts
	if last_active_unix <= 0:
		last_active_unix = now_ts
	return {
		"last_active_unix": last_active_unix,
		"last_save_unix": last_save_unix,
		"claimed_session_ids": _claimed_order.duplicate(),
	}


func load_from_save(save_data: Dictionary) -> void:
	pending_summary.clear()
	_claimed_session_ids.clear()
	_claimed_order.clear()
	var state: Variant = save_data.get("state", {})
	var off: Variant = (state as Dictionary).get("offline", {}) if (state is Dictionary) else {}
	if off is Dictionary and not (off as Dictionary).is_empty():
		var d: Dictionary = off as Dictionary
		last_active_unix = maxi(0, int(d.get("last_active_unix", 0)))
		last_save_unix = maxi(0, int(d.get("last_save_unix", 0)))
		var ids: Variant = d.get("claimed_session_ids", [])
		if ids is Array:
			for s: Variant in (ids as Array):
				_register_claimed_session(str(s))
	else:
		last_active_unix = 0
		last_save_unix = 0


func _register_claimed_session(tx_id: String) -> void:
	if tx_id.is_empty() or _claimed_session_ids.has(tx_id):
		return
	_claimed_session_ids[tx_id] = true
	_claimed_order.append(tx_id)
	if _claimed_order.size() > 64:
		var oldest: String = _claimed_order.pop_front()
		_claimed_session_ids.erase(oldest)


func _empty_summary(reason: String, now_ts: int) -> Dictionary:
	return {
		"eligible": false,
		"reason": reason,
		"clock_anomaly": false,
		"raw_elapsed_sec": 0,
		"clamped_elapsed_sec": 0,
		"estimated_coins": 0,
		"buildings_completed": [],
		"session_tx_id": "",
		"claimed": false,
		"to_unix": now_ts,
	}


func _get_autoload(name_str: String) -> Node:
	if get_tree() == null:
		return null
	return get_tree().get_root().get_node_or_null(name_str)
