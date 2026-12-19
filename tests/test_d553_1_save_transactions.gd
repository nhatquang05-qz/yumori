extends SceneTree

## Yumori D5.5.3.1 — Targeted Save & Atomic Transaction Hotfix Test Suite
## Isolated user:// saves, simulated UTC clock, zero real save mutation.

const TEST_SAVE_DIR: String = "user://test_d553_1_save_tx"

var _passed: int = 0
var _failed: int = 0
var _errors: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_errors.append(msg)
		print("[FAIL] " + msg)


func _init() -> void:
	call_deferred("_run_all")


func _setup_isolated_save(sub_name: String) -> String:
	var dir_path: String = "%s/%s" % [TEST_SAVE_DIR, sub_name]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var sm: Node = root.get_node("SaveManager")
	sm.save_dir_path = dir_path
	sm.save_file_path = dir_path + "/save_data.json"
	sm.backup_file_path = dir_path + "/save_data.bak"
	sm.temp_file_path = dir_path + "/save_data.tmp"
	for f: String in [sm.save_file_path, sm.backup_file_path, sm.temp_file_path]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	sm.set("_is_loaded", false)
	sm.set("_data", {})
	var gm: Node = root.get_node("GameManager")
	gm.is_initialized = false
	gm.initialize_app()
	return dir_path


func _reload_from_disk() -> void:
	var sm: Node = root.get_node("SaveManager")
	sm.set("_is_loaded", false)
	sm.set("_data", {})
	var gm: Node = root.get_node("GameManager")
	gm.is_initialized = false
	gm.initialize_app()


func _set_sim_clock(unix_ts: int, reset_monotonic: bool = false) -> void:
	var sm: Node = root.get_node("ShopManager")
	if reset_monotonic:
		sm.set("_highest_seen_unix", 0)
	sm.clock_override_unix = unix_ts


func _prep_base_state(base_unix: int) -> void:
	var att: Node = root.get_node("AttendanceManager")
	var stm: Node = root.get_node("StaffManager")
	var bm: Node = root.get_node("BuffManager")
	var bld: Node = root.get_node("BuildingManager")
	var gm: Node = root.get_node("GameManager")
	_set_sim_clock(base_unix, true)
	att.force_save_failure_for_test = false
	stm.force_save_failure_for_test = false
	bm.load_from_save({})
	var bdata: Variant = bld.get_building("reception")
	if bdata != null:
		bdata.import_save({"state": "ACTIVE", "level": 10})
	gm.save_current_state()


func _snapshot_all() -> Dictionary:
	var econ: Node = root.get_node("EconomyManager")
	var shop: Node = root.get_node("ShopManager")
	var att: Node = root.get_node("AttendanceManager")
	var stm: Node = root.get_node("StaffManager")
	return {
		"coins": econ.get_balance_bn("coins").clone(),
		"hearts": econ.get_balance_bn("hearts").clone(),
		"gems": econ.get_balance_bn("gems").clone(),
		"total_earned": (econ.get("_total_earned_bn") as BigNumber).clone(),
		"session_earned": (econ.get("_session_earned_bn") as BigNumber).clone(),
		"econ_hist_len": (econ.get("_transaction_history") as Array).size(),
		"econ_tx_keys": (econ.get("_processed_tx_ids") as Dictionary).duplicate(true),
		"econ_tx_order": (econ.get("_tx_id_order") as Array).duplicate(),
		"econ_dirty": bool(econ.get("_dirty")),
		"econ_timer": float(econ.get("_autosave_timer")),
		"shop_inv": (shop.get("_inventory") as Dictionary).duplicate(true),
		"shop_tx_keys": (shop.get("_processed_tx_ids") as Dictionary).duplicate(true),
		"shop_tx_order": (shop.get("_tx_id_order") as Array).duplicate(),
		"att_cycle": int(att.cycle_id),
		"att_claimed": int(att.claimed_count),
		"att_date": str(att.last_claim_utc_date),
		"att_high": int(att.highest_seen_unix),
		"att_tx": (att.get("_claimed_tx_ids") as Dictionary).duplicate(true),
		"att_order": (att.get("_claimed_tx_order") as Array).duplicate(),
		"bear_rank": int(stm.get_mastery_rank("staff_bear_reception")),
	}


func _assert_snapshot_unchanged(before: Dictionary, label: String) -> void:
	var after: Dictionary = _snapshot_all()
	_assert((after["coins"] as BigNumber).eq(before["coins"] as BigNumber), "%s: coins changed" % label)
	_assert((after["hearts"] as BigNumber).eq(before["hearts"] as BigNumber), "%s: hearts changed" % label)
	_assert((after["gems"] as BigNumber).eq(before["gems"] as BigNumber), "%s: gems changed" % label)
	_assert((after["total_earned"] as BigNumber).eq(before["total_earned"] as BigNumber), "%s: _total_earned_bn changed" % label)
	_assert((after["session_earned"] as BigNumber).eq(before["session_earned"] as BigNumber), "%s: _session_earned_bn changed" % label)
	_assert(int(after["econ_hist_len"]) == int(before["econ_hist_len"]), "%s: _transaction_history length changed (%d vs %d)" % [label, int(after["econ_hist_len"]), int(before["econ_hist_len"])])
	_assert(after["econ_tx_keys"] == before["econ_tx_keys"], "%s: EconomyManager._processed_tx_ids changed" % label)
	_assert(after["econ_tx_order"] == before["econ_tx_order"], "%s: EconomyManager._tx_id_order changed" % label)
	_assert(bool(after["econ_dirty"]) == bool(before["econ_dirty"]), "%s: EconomyManager._dirty changed" % label)
	_assert(absf(float(after["econ_timer"]) - float(before["econ_timer"])) < 0.0001, "%s: EconomyManager._autosave_timer changed" % label)
	_assert(after["shop_inv"] == before["shop_inv"], "%s: ShopManager._inventory changed" % label)
	_assert(after["shop_tx_keys"] == before["shop_tx_keys"], "%s: ShopManager._processed_tx_ids changed" % label)
	_assert(after["shop_tx_order"] == before["shop_tx_order"], "%s: ShopManager._tx_id_order changed" % label)
	_assert(int(after["att_cycle"]) == int(before["att_cycle"]), "%s: Attendance cycle_id changed" % label)
	_assert(int(after["att_claimed"]) == int(before["att_claimed"]), "%s: Attendance claimed_count changed" % label)
	_assert(str(after["att_date"]) == str(before["att_date"]), "%s: Attendance last_claim_utc_date changed" % label)
	_assert(int(after["att_high"]) == int(before["att_high"]), "%s: Attendance highest_seen_unix changed" % label)
	_assert(after["att_tx"] == before["att_tx"], "%s: Attendance _claimed_tx_ids changed" % label)
	_assert(after["att_order"] == before["att_order"], "%s: Attendance _claimed_tx_order changed" % label)
	_assert(int(after["bear_rank"]) == int(before["bear_rank"]), "%s: Staff mastery rank changed" % label)


func _run_all() -> void:
	await process_frame
	print("=== D5.5.3.1 SAVE & TRANSACTION HOTFIX TEST SUITE ===")

	_test_mastery_promote_and_immediate_reload()
	_test_mastery_save_failure_rollback_and_retry()
	_test_attendance_coins_day_save_failure_rollback_and_retry()
	_test_attendance_day30_save_failure_rollback_reload_and_retry()
	_test_uninitialized_gamemanager_returns_save_failed()

	_set_sim_clock(-1, true)
	print("=== SUMMARY: %d PASSED, %d FAILED ===" % [_passed, _failed])
	if _failed > 0:
		for e: String in _errors:
			print("  ERR: " + e)
		quit(1)
	else:
		quit(0)


func _test_mastery_promote_and_immediate_reload() -> void:
	print("[1] Staff Mastery: promote -> immediate reload (no extra save call)...")
	_setup_isolated_save("mastery_reload")
	_prep_base_state(1767225600)
	var stm: Node = root.get_node("StaffManager")
	var econ: Node = root.get_node("EconomyManager")
	var gm: Node = root.get_node("GameManager")

	stm._staff["staff_bear_reception"]["level"] = 20
	econ._balances_bn["hearts"] = BigNumber.from_int(750)
	gm.save_current_state()

	var sig_hits: Array[int] = [0]
	var cb: Callable = func(_a: Variant, _b: Variant, _c: Variant) -> void: sig_hits[0] += 1
	stm.staff_mastery_changed.connect(cb)

	var res: Dictionary = stm.promote_mastery("staff_bear_reception", 0)
	_assert(bool(res.get("ok", false)) and not bool(res.get("save_failed", true)), "Promote rank 1 must succeed")
	_assert(sig_hits[0] == 1, "staff_mastery_changed must emit once on commit")
	_assert(int(econ.get_balance("hearts")) == 250, "Hearts must drop 750 -> 250")
	_assert(stm.get_mastery_rank("staff_bear_reception") == 1, "Rank must be 1 in memory")

	# Immediately reload from disk without any extra save call!
	_reload_from_disk()
	_assert(stm.get_mastery_rank("staff_bear_reception") == 1, "Rank 1 MUST persist immediately on reload")
	_assert(int(econ.get_balance("hearts")) == 250, "Hearts balance 250 MUST persist immediately on reload")

	# Re-promoting with stale expected_rank=0 must be blocked (no duplicate tx)
	var dup: Dictionary = stm.promote_mastery("staff_bear_reception", 0)
	_assert(not bool(dup.get("ok", false)), "Duplicate/stale promote must be blocked")
	stm.staff_mastery_changed.disconnect(cb)


func _test_mastery_save_failure_rollback_and_retry() -> void:
	print("[2] Staff Mastery: save failure -> full rollback, zero signals, reload + retry...")
	_setup_isolated_save("mastery_fail")
	_prep_base_state(1767225600)
	var stm: Node = root.get_node("StaffManager")
	var econ: Node = root.get_node("EconomyManager")
	var gm: Node = root.get_node("GameManager")

	stm._staff["staff_bear_reception"]["level"] = 20
	econ._balances_bn["hearts"] = BigNumber.from_int(600)
	gm.save_current_state()
	econ.mark_clean_after_save()

	var sig_count: Array[int] = [0]
	var cb_m: Callable = func(_a: Variant, _b: Variant, _c: Variant) -> void: sig_count[0] += 1
	var cb_c: Callable = func(_a: Variant, _b: Variant, _c: Variant, _d: Variant) -> void: sig_count[0] += 1
	stm.staff_mastery_changed.connect(cb_m)
	econ.currency_changed.connect(cb_c)
	econ.currency_bn_changed.connect(cb_c)

	var snap_before: Dictionary = _snapshot_all()
	stm.force_save_failure_for_test = true
	var res_fail: Dictionary = stm.promote_mastery("staff_bear_reception", 0)
	_assert(not bool(res_fail.get("ok", false)) and bool(res_fail.get("save_failed", false)), "Failed save must return ok=false, save_failed=true")
	_assert(sig_count[0] == 0, "Zero success/currency signals allowed on failed promote (got %d)" % sig_count[0])
	_assert_snapshot_unchanged(snap_before, "Mastery save failure rollback")

	# Save & reload after rollback, then retry -> must succeed cleanly (no leftover tx_id blocking!)
	stm.force_save_failure_for_test = false
	gm.save_current_state()
	_reload_from_disk()
	_assert(stm.get_mastery_rank("staff_bear_reception") == 0 and int(econ.get_balance("hearts")) == 600, "Reload after rollback must show rank 0 & 600 hearts")

	var res_retry: Dictionary = stm.promote_mastery("staff_bear_reception", 0)
	_assert(bool(res_retry.get("ok", false)), "Retry after rollback+reload must succeed: %s" % str(res_retry))
	_assert(stm.get_mastery_rank("staff_bear_reception") == 1 and int(econ.get_balance("hearts")) == 100, "Retry must commit rank 1 & 100 hearts")
	_assert(sig_count[0] > 0, "Signals must emit after successful retry")

	stm.staff_mastery_changed.disconnect(cb_m)
	econ.currency_changed.disconnect(cb_c)
	econ.currency_bn_changed.disconnect(cb_c)


func _test_attendance_coins_day_save_failure_rollback_and_retry() -> void:
	print("[3] Attendance Coins Day (Day 1): save failure -> full rollback incl. _session_earned_bn, reload + retry...")
	_setup_isolated_save("att_day1_fail")
	var base_unix: int = 1767225600
	_prep_base_state(base_unix)
	var att: Node = root.get_node("AttendanceManager")
	var econ: Node = root.get_node("EconomyManager")
	var shop: Node = root.get_node("ShopManager")
	var gm: Node = root.get_node("GameManager")
	econ.mark_clean_after_save()

	var sig_count: Array[int] = [0]
	var cb0: Callable = func() -> void: sig_count[0] += 1
	var cb4: Callable = func(_a: Variant, _b: Variant, _c: Variant, _d: Variant) -> void: sig_count[0] += 1
	att.stamp_claimed.connect(cb4)
	att.attendance_state_changed.connect(cb0)
	econ.currency_changed.connect(cb4)
	econ.currency_bn_changed.connect(cb4)
	shop.inventory_changed.connect(cb0)
	shop.rewards_state_changed.connect(cb0)

	var snap_before: Dictionary = _snapshot_all()
	var expected_coins: BigNumber = econ.get_income_per_second_bn().mul_float(300.0)
	var expected_session_after: BigNumber = (snap_before["session_earned"] as BigNumber).add(expected_coins)

	# Inject REAL save failure by pointing SaveManager.temp_file_path to an invalid directory!
	var save_mgr: Node = root.get_node("SaveManager")
	var orig_temp: String = save_mgr.temp_file_path
	save_mgr.temp_file_path = "user://nonexistent_dir_d553_1/sub/cannot_write.tmp"
	var res_real_fail: Dictionary = att.claim_today()
	save_mgr.temp_file_path = orig_temp

	_assert(not bool(res_real_fail.get("ok", false)) and bool(res_real_fail.get("save_failed", false)), "Real disk save failure must return save_failed=true (without force flag!)")
	_assert(sig_count[0] == 0, "Zero signals allowed on real save failure (got %d)" % sig_count[0])
	_assert_snapshot_unchanged(snap_before, "Attendance Day 1 real save failure rollback")

	# Save & reload after rollback, then retry -> must succeed with exact _session_earned_bn (no double add!)
	gm.save_current_state()
	_reload_from_disk()
	_set_sim_clock(base_unix, true)
	var session_before_retry: BigNumber = (econ.get("_session_earned_bn") as BigNumber).clone()
	var res_retry: Dictionary = att.claim_today()
	_assert(bool(res_retry.get("ok", false)), "Day 1 retry after rollback+reload must succeed: %s" % str(res_retry))
	_assert(att.claimed_count == 1, "Day 1 claimed_count must be 1")
	var session_after_retry: BigNumber = econ.get("_session_earned_bn") as BigNumber
	_assert(session_after_retry.eq(session_before_retry.add(expected_coins)), "_session_earned_bn must increase by exact Day 1 coins once (not double)")
	_assert(sig_count[0] > 0, "Signals must emit after successful Day 1 commit")

	# Duplicate claim same day must fail
	var res_dup: Dictionary = att.claim_today()
	_assert(not bool(res_dup.get("ok", false)), "Duplicate Day 1 claim must be rejected")

	att.stamp_claimed.disconnect(cb4)
	att.attendance_state_changed.disconnect(cb0)
	econ.currency_changed.disconnect(cb4)
	econ.currency_bn_changed.disconnect(cb4)
	shop.inventory_changed.disconnect(cb0)
	shop.rewards_state_changed.disconnect(cb0)


func _test_attendance_day30_save_failure_rollback_reload_and_retry() -> void:
	print("[4] Attendance Day 30 Chest: save failure -> full Economy+Shop+Attendance rollback, reload + retry...")
	_setup_isolated_save("att_day30_fail")
	var base_unix: int = 1767225600
	_prep_base_state(base_unix)
	var att: Node = root.get_node("AttendanceManager")
	var econ: Node = root.get_node("EconomyManager")
	var shop: Node = root.get_node("ShopManager")
	var gm: Node = root.get_node("GameManager")

	att.load_from_save({"state": {"attendance": {
		"cycle_id": 1,
		"claimed_count": 29,
		"last_claim_utc_date": "2025-12-31",
		"highest_seen_unix": base_unix - 3600,
		"claimed_tx_ids": [],
	}}})
	gm.save_current_state()
	econ.mark_clean_after_save()

	var sig_count: Array[int] = [0]
	var svc_hearts_emitted: Array[bool] = [false]
	var cb0: Callable = func() -> void: sig_count[0] += 1
	var cb3: Callable = func(_a: Variant, _b: Variant, _c: Variant) -> void: svc_hearts_emitted[0] = true
	var cb4: Callable = func(_a: Variant, _b: Variant, _c: Variant, _d: Variant) -> void: sig_count[0] += 1
	att.stamp_claimed.connect(cb4)
	att.attendance_state_changed.connect(cb0)
	econ.currency_changed.connect(cb4)
	econ.currency_bn_changed.connect(cb4)
	econ.service_hearts_earned.connect(cb3)
	shop.inventory_changed.connect(cb0)
	shop.rewards_state_changed.connect(cb0)

	var snap_before: Dictionary = _snapshot_all()
	att.force_save_failure_for_test = true
	var res_fail: Dictionary = att.claim_today()
	_assert(not bool(res_fail.get("ok", false)) and bool(res_fail.get("save_failed", false)), "Day 30 save failure must return save_failed=true")
	_assert(sig_count[0] == 0, "Zero signals allowed on Day 30 save failure (got %d)" % sig_count[0])
	_assert(not svc_hearts_emitted[0], "service_hearts_earned must never emit")
	_assert_snapshot_unchanged(snap_before, "Attendance Day 30 save failure rollback")

	# Save & reload after rollback -> still 29, then retry succeeds!
	att.force_save_failure_for_test = false
	gm.save_current_state()
	_reload_from_disk()
	_set_sim_clock(base_unix, true)
	_assert(att.claimed_count == 29 and shop.get_ticket_count("ticket_gold_3h") == 0, "After rollback+reload, Day 30 must remain unclaimed")

	var gems_pre: int = int(econ.get_balance("gems"))
	var coins_pre: BigNumber = econ.get_balance_bn("coins")
	var expected_d30_coins: BigNumber = econ.get_income_per_second_bn().mul_float(600.0)
	var res_ok: Dictionary = att.claim_today()
	_assert(bool(res_ok.get("ok", false)) and att.claimed_count == 30, "Day 30 retry must succeed")
	_assert(int(econ.get_balance("gems")) == gems_pre + 5, "Day 30 must grant +5 gems")
	_assert(econ.get_balance_bn("coins").eq(coins_pre.add(expected_d30_coins)), "Day 30 must grant +600s unbuffed coins")
	_assert(shop.get_ticket_count("ticket_gold_3h") == 1, "Day 30 must grant 1 ticket_gold_3h")
	_assert(not svc_hearts_emitted[0], "Day 30 fixed hearts must NEVER emit service_hearts_earned")
	_assert(sig_count[0] > 0, "Deferred signals must emit after Day 30 commit")

	# Immediate reload confirms Day 30 persisted!
	_reload_from_disk()
	_set_sim_clock(base_unix, true)
	_assert(att.claimed_count == 30 and shop.get_ticket_count("ticket_gold_3h") == 1, "Day 30 commit must persist on immediate reload")
	_assert(not bool(att.claim_today().get("ok", false)), "No duplicate Day 30 claim after reload")

	att.stamp_claimed.disconnect(cb4)
	att.attendance_state_changed.disconnect(cb0)
	econ.currency_changed.disconnect(cb4)
	econ.currency_bn_changed.disconnect(cb4)
	econ.service_hearts_earned.disconnect(cb3)
	shop.inventory_changed.disconnect(cb0)
	shop.rewards_state_changed.disconnect(cb0)


func _test_uninitialized_gamemanager_returns_save_failed() -> void:
	print("[5] Uninitialized GameManager in runtime -> no false success (save_failed=true)...")
	_setup_isolated_save("gm_uninit")
	var base_unix: int = 1767225600
	_prep_base_state(base_unix)
	var gm: Node = root.get_node("GameManager")
	var stm: Node = root.get_node("StaffManager")
	var att: Node = root.get_node("AttendanceManager")
	var econ: Node = root.get_node("EconomyManager")

	stm._staff["staff_bear_reception"]["level"] = 20
	econ._balances_bn["hearts"] = BigNumber.from_int(600)
	econ.mark_clean_after_save()

	var snap_before: Dictionary = _snapshot_all()
	gm.is_initialized = false

	var rm: Dictionary = stm.promote_mastery("staff_bear_reception", 0)
	_assert(not bool(rm.get("ok", false)) and bool(rm.get("save_failed", false)), "Mastery must return save_failed=true when GameManager is not initialized")
	var ra: Dictionary = att.claim_today()
	_assert(not bool(ra.get("ok", false)) and bool(ra.get("save_failed", false)), "Attendance must return save_failed=true when GameManager is not initialized")
	_assert_snapshot_unchanged(snap_before, "Uninitialized GameManager guard")

	gm.is_initialized = true
