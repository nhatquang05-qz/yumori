extends Node

## Offline Progression Manager (Arbitrary-Scale BigNumber Idle Tycoon + Save v4).
## - Computes offline earnings strictly from saved facility levels & idle production rates
##   (100% independent of guest movement frame simulation!)
## - Supports BigNumber earnings beyond int64/float64 (z, aa, zz, aaa...)
## - Guards against clock rollback, negative time, duplicate claims, and mid-claim crash
## - Exposes future Rewarded-Ad 2x hook without integrating any ad SDK

signal offline_summary_ready(summary: Dictionary)
signal offline_rewards_claimed(coins_earned: int, doubled: bool, session_tx_id: String)

var balance: GameplayBalance = GameplayBalance.new()
var last_active_unix: int = 0
var last_save_unix: int = 0
var pending_summary: Dictionary = {}

var _claimed_session_ids: Dictionary = {}
var _claimed_order: Array[String] = []


func _ready() -> void:
	balance.load_from_json()


func record_activity(now_unix: int = -1) -> void:
	var ts: int = now_unix if now_unix > 0 else int(Time.get_unix_time_from_system())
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
		return {
			"eligible": false,
			"clock_anomaly": true,
			"raw_elapsed_sec": raw_elapsed,
			"clamped_elapsed_sec": 0,
			"estimated_coins": 0,
			"estimated_coins_str": "0",
			"estimated_coins_bn": BigNumber.zero().to_dict(),
			"buildings_completed": [],
			"session_tx_id": "",
			"claimed": false,
		}

	var off_cfg: Dictionary = balance.config.get("offline", {}) as Dictionary
	var min_sec: int = maxi(1, int(off_cfg.get("min_offline_seconds", 60)))
	var max_sec: int = maxi(min_sec, int(off_cfg.get("max_offline_seconds", 28800)))
	var efficiency: float = clampf(float(off_cfg.get("offline_efficiency", 0.60)), 0.05, 1.0)

	if raw_elapsed < min_sec:
		record_activity(now_ts)
		return _empty_summary("below_minimum", now_ts)

	var clamped_sec: int = mini(raw_elapsed, max_sec)
	var completed_buildings: Array[String] = []

	# Calculate arbitrary-scale BigNumber offline earnings strictly from active facility production rates
	var total_ips_bn: BigNumber = BigNumber.zero()
	var bm: Node = _get_autoload("BuildingManager")
	var rp: Node = _get_autoload("ResortProgressionManager")
	if bm != null and bm.has_method("get_all_buildings"):
		bm.call("advance_timers", float(clamped_sec))
		for bd: BuildingData in bm.call("get_all_buildings"):
			if not bd.is_unlocked_and_active() or bd.base_income_per_sec <= 0.0:
				continue
			if rp != null and rp.has_method("is_zone_unlocked") and not bool(rp.call("is_zone_unlocked", bd.zone_id)):
				continue
			var fac_ips: BigNumber = bm.call("get_facility_income_per_sec_bn", bd.building_id) as BigNumber
			total_ips_bn = total_ips_bn.add(fac_ips)

	var earned_bn: BigNumber = total_ips_bn.mul_float(float(clamped_sec) * efficiency)
	var doubled_bn: BigNumber = earned_bn.mul_float(2.0)
	var estimated_coins: int = maxi(0, earned_bn.to_int_clamped())
	var tx_id: String = "offline:%d:%d" % [last_active_unix, now_ts]

	if _claimed_session_ids.has(tx_id):
		return _empty_summary("already_claimed", now_ts)

	pending_summary = {
		"eligible": earned_bn.is_positive() or not completed_buildings.is_empty(),
		"clock_anomaly": false,
		"raw_elapsed_sec": raw_elapsed,
		"clamped_elapsed_sec": clamped_sec,
		"capped": raw_elapsed > max_sec,
		"efficiency": efficiency,
		"income_per_sec_str": total_ips_bn.format_rate(),
		"estimated_coins": estimated_coins,
		"estimated_coins_str": earned_bn.format(),
		"estimated_coins_bn": earned_bn.to_dict(),
		"doubled_coins": doubled_bn.to_int_clamped(),
		"doubled_coins_str": doubled_bn.format(),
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
	var paid_bn: BigNumber = claim_offline_rewards_bn(double_via_ad)
	return paid_bn.to_int_clamped()


func claim_offline_rewards_bn(double_via_ad: bool = false) -> BigNumber:
	if not has_pending_rewards():
		return BigNumber.zero()

	var tx_id: String = str(pending_summary.get("session_tx_id", ""))
	if tx_id.is_empty() or _claimed_session_ids.has(tx_id):
		pending_summary["claimed"] = true
		return BigNumber.zero()

	var base_bn: BigNumber = BigNumber.from_variant(pending_summary.get("estimated_coins_bn", pending_summary.get("estimated_coins", 0)))
	var payout_bn: BigNumber = base_bn.mul_float(2.0) if double_via_ad else base_bn

	_register_claimed_session(tx_id)
	pending_summary["claimed"] = true
	record_activity(int(pending_summary.get("to_unix", int(Time.get_unix_time_from_system()))))

	if payout_bn.is_positive():
		var econ: Node = _get_autoload("EconomyManager")
		if econ != null and econ.has_method("add_currency_bn"):
			if not bool(econ.call("add_currency_bn", "coins", payout_bn, "offline_reward", tx_id)):
				return BigNumber.zero()

	var gm: Node = _get_autoload("GameManager")
	if gm != null and gm.has_method("save_current_state") and bool(gm.get("is_initialized")):
		gm.call("save_current_state")

	offline_rewards_claimed.emit(payout_bn.to_int_clamped(), double_via_ad, tx_id)
	return payout_bn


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
		"estimated_coins_str": "0",
		"estimated_coins_bn": BigNumber.zero().to_dict(),
		"buildings_completed": [],
		"session_tx_id": "",
		"claimed": false,
		"to_unix": now_ts,
	}


func _get_autoload(name_str: String) -> Node:
	if get_tree() == null:
		return null
	return get_tree().get_root().get_node_or_null(name_str)
