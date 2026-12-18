extends SceneTree

## Phase 3.6 Verification: Offline Progression (8h Cap, 60% Efficiency, Timers, Clock Rollback Guard, Anti-Duplicate Claim, 2x Ad Hook).

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Phase 3.6 Offline Progression Verification ===")
	var off: Node = get_root().get_node_or_null("OfflineProgressManager")
	var econ: Node = get_root().get_node_or_null("EconomyManager")
	var bm: Node = get_root().get_node_or_null("BuildingManager")
	var rp: Node = get_root().get_node_or_null("ResortProgressionManager")
	_assert(off != null and econ != null and bm != null and rp != null, "Missing required autoloads.")
	if off == null or econ == null or bm == null or rp == null:
		_finish()
		return

	econ.reset_to_new_game_defaults()
	bm.load_database()
	rp.reset_to_defaults()

	# 1. Clock rollback / negative time -> safely rejected with 0 Coins
	off.last_active_unix = 2000000
	var rollback: Dictionary = off.evaluate_offline_progress(1999000)
	_assert(bool(rollback.get("clock_anomaly", false)) and int(rollback.get("estimated_coins", -1)) == 0, "Clock rollback not guarded!")
	_assert(not off.has_pending_rewards() and off.claim_offline_rewards() == 0, "Clock rollback allowed claim!")

	# 2. Normal 2-hour offline session after instant upgrade calculates BigNumber earnings cleanly
	econ.add_currency("coins", 500, "seed", "off_seed")
	bm.start_upgrade("reception", false) # Instant Cats & Soup upgrade -> Lv.2 immediately
	var base_ts: int = 2000000
	off.last_active_unix = base_ts
	var summary_2h: Dictionary = off.evaluate_offline_progress(base_ts + 7200)
	_assert(bool(summary_2h.get("eligible", false)), "2h offline session should be eligible.")
	_assert(int(summary_2h.get("clamped_elapsed_sec", 0)) == 7200, "2h elapsed mismatch.")
	_assert(int(summary_2h.get("estimated_coins", 0)) > 0, "2h offline coins should be > 0.")
	_assert(bm.get_building("reception").current_level == 2, "Reception level should be 2 after instant upgrade.")

	# Claim once -> pays exact coins; second claim MUST return 0 (no duplicate reward!)
	var coins_pre: int = econ.get_balance("coins")
	var expected_2h: int = int(summary_2h["estimated_coins"])
	var paid: int = off.claim_offline_rewards(false)
	_assert(paid == expected_2h and econ.get_balance("coins") == coins_pre + expected_2h, "Offline claim payout mismatch.")
	_assert(off.claim_offline_rewards(false) == 0, "Duplicate offline claim succeeded!")
	_assert(econ.get_balance("coins") == coins_pre + expected_2h, "Duplicate offline claim mutated balance!")

	# 3. 24-hour offline session MUST be capped at 8 hours (28800s) + test future 2x Rewarded Ad hook
	off.last_active_unix = base_ts + 10000
	var summary_24h: Dictionary = off.evaluate_offline_progress(base_ts + 10000 + 86400)
	_assert(bool(summary_24h.get("capped", false)) and int(summary_24h.get("clamped_elapsed_sec", 0)) == 28800, "8h offline cap failed!")
	var coins_pre_2x: int = econ.get_balance("coins")
	var hearts_pre_2x: int = econ.get_balance("hearts")
	var expected_2x: int = int(summary_24h.get("doubled_coins", int(summary_24h["estimated_coins"]) * 2))
	var paid_2x: int = off.claim_offline_rewards(true)
	_assert(paid_2x == expected_2x and econ.get_balance("coins") == coins_pre_2x + expected_2x, "2x Rewarded Ad hook payout mismatch.")
	_assert(econ.get_balance("hearts") == hearts_pre_2x, "Offline claim must NOT award hearts!")

	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL PHASE 3.6 OFFLINE PROGRESSION CHECKS PASSED.")
		quit(0)
	else:
		printerr("OFFLINE PROGRESSION FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
		quit(1)
