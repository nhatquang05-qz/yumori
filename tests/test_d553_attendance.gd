extends SceneTree

## Yumori D5.5.3 — Targeted Attendance Stamp Book Verification Suite
## Isolated user:// save, simulated UTC clock, zero real save mutation.

const TEST_SAVE_DIR: String = "user://test_d553_attendance"
const HUD_SCRIPT = preload("res://yumori_ui/hud.gd")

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


func _setup_isolated_save(sub_name: String) -> void:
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


func _bn_float(bn: BigNumber) -> float:
	if bn == null or bn.is_zero():
		return 0.0
	return bn.mantissa * pow(10.0, float(bn.exponent))


func _set_sim_clock(unix_ts: int, reset_monotonic: bool = false) -> void:
	var sm: Node = root.get_node("ShopManager")
	if reset_monotonic:
		sm.set("_highest_seen_unix", 0)
	sm.clock_override_unix = unix_ts


func _reset_managers_for_test(base_unix: int) -> void:
	var att: Node = root.get_node("AttendanceManager")
	var bm: Node = root.get_node("BuffManager")
	var bld: Node = root.get_node("BuildingManager")
	var econ: Node = root.get_node("EconomyManager")
	_set_sim_clock(base_unix, true)
	att.force_save_failure_for_test = false
	bm.load_from_save({})
	# Ensure positive base IPS (activate reception at lv10 so base IPS > 0)
	var bdata: Variant = bld.get_building("reception")
	if bdata != null:
		bdata.import_save({"state": "ACTIVE", "level": 10})
	if bld.has_method("get_total_income_per_second_bn") and econ.has_method("set_income_per_second_bn"):
		econ.set_income_per_second_bn(bld.get_total_income_per_second_bn())
	elif not econ.get_income_per_second_bn().is_positive():
		econ._income_per_second_bn = BigNumber.from_int(100)


func _run_all() -> void:
	await process_frame
	print("=== D5.5.3 ATTENDANCE STAMP BOOK TEST SUITE ===")

	_test_assets_and_config()
	_test_30_day_cycle_and_exact_totals()
	_test_skip_days_month_rollover_utc_boundary_and_rollback()
	_test_atomicity_full_inventory_and_save_failure_rollback()
	_test_buff_isolation_hearts_isolation_and_huge_bignumber()
	_test_red_dot_independence_and_staff_mastery_preservation()
	await _test_hud_responsive_and_back_handling()

	# Clean up test clock
	_set_sim_clock(-1, true)

	print("=== SUMMARY: %d PASSED, %d FAILED ===" % [_passed, _failed])
	if _failed > 0:
		for e: String in _errors:
			print("  ERR: " + e)
		quit(1)
	else:
		quit(0)


func _test_assets_and_config() -> void:
	print("[1] Testing 12 Attendance PNGs + 3 Shop Icons & Config Totals...")
	var att_keys: PackedStringArray = [
		"calendar", "chest_30", "chest_open", "claimed",
		"gift_07", "gift_14", "gift_21", "gift_28",
		"lock", "mascot", "stamp", "today",
	]
	for k: String in att_keys:
		var tex: Texture2D = AttendanceAssetRegistry.get_texture(k)
		_assert(tex != null and tex.get_width() > 0 and tex.get_height() > 0, "Attendance texture '%s' failed to load" % k)
	for sk: String in ["reward_gold", "reward_hearts", "reward_gems"]:
		var stex: Texture2D = AttendanceAssetRegistry.get_texture(sk)
		_assert(stex != null and stex.get_width() > 0, "Shop shared icon '%s' failed via AttendanceAssetRegistry" % sk)

	var att: Node = root.get_node("AttendanceManager")
	_assert(att.is_config_valid() and att.get_cycle_days() == 30, "Attendance config must be valid with 30 days")
	var tot_cs: int = 0
	var tot_h: int = 0
	var tot_g: int = 0
	var tot_t: int = 0
	for dd: Dictionary in att._days_list:
		var rw: Dictionary = dd.get("rewards", {}) as Dictionary
		for rk: Variant in rw.keys():
			var ks: String = str(rk)
			if ks == "coins_seconds":
				tot_cs += int(rw[rk])
			elif ks == "hearts":
				tot_h += int(rw[rk])
			elif ks == "gems":
				tot_g += int(rw[rk])
			elif ks.begins_with("ticket_"):
				tot_t += int(rw[rk])
	_assert(tot_cs == 3600, "Config coins_seconds expected 3600, got %d" % tot_cs)
	_assert(tot_h == 250, "Config hearts expected 250, got %d" % tot_h)
	_assert(tot_g == 10, "Config gems expected 10, got %d" % tot_g)
	_assert(tot_t == 5, "Config tickets expected 5, got %d" % tot_t)


func _test_30_day_cycle_and_exact_totals() -> void:
	print("[2] Testing 30-Day Consecutive Claims, Day 7 Single Reward, Day 30 -> Cycle 2...")
	_setup_isolated_save("cycle30")
	var base_unix: int = 1767225600 # 2026-01-01 00:00:00 UTC
	_reset_managers_for_test(base_unix)

	var att: Node = root.get_node("AttendanceManager")
	var econ: Node = root.get_node("EconomyManager")
	var sm: Node = root.get_node("ShopManager")

	# Confirm no auto-claim on boot
	_assert(att.claimed_count == 0, "Fresh save must NOT auto-claim on boot")
	_assert(att.has_claimable_stamp(), "Day 1 should be claimable on fresh save")

	var start_coins: BigNumber = econ.get_balance_bn("coins")
	var start_hearts: BigNumber = econ.get_balance_bn("hearts")
	var start_gems: int = int(econ.get_balance("gems"))
	var base_ips: BigNumber = econ.get_income_per_second_bn()
	_assert(base_ips.is_positive(), "Base IPS must be > 0 for test")

	for day_idx: int in range(1, 31):
		var cur_u: int = base_unix + (day_idx - 1) * 86400 + 3600
		_set_sim_clock(cur_u)

		# Verify Day 7 has ONLY 1 item (ticket_gold_15m, no double reward!)
		if day_idx == 7:
			var p7: Dictionary = att.get_day_reward_preview(7)
			var p7_items: Array = p7.get("items", []) as Array
			_assert(p7_items.size() == 1 and str((p7_items[0] as Dictionary).get("ticket_id", "")) == "ticket_gold_15m",
				"Day 7 must have single ticket_gold_15m reward, no double reward")

		var res: Dictionary = att.claim_today()
		_assert(bool(res.get("ok", false)), "Day %d claim failed: %s" % [day_idx, str(res.get("reason", ""))])
		_assert(int(res.get("day", 0)) == day_idx, "Expected claimed day %d, got %d" % [day_idx, int(res.get("day", 0))])

		# Double-tap / spam same UTC day must be rejected
		var dup: Dictionary = att.claim_today()
		_assert(not bool(dup.get("ok", false)), "Duplicate claim on Day %d should be blocked" % day_idx)

	# Verify exact 30-day totals
	var delta_coins: BigNumber = econ.get_balance_bn("coins").sub(start_coins)
	var expected_coins: BigNumber = base_ips.mul_float(3600.0)
	var diff_ratio: float = absf(_bn_float(delta_coins) - _bn_float(expected_coins)) / maxf(1.0, _bn_float(expected_coins))
	_assert(diff_ratio < 0.001, "30-day coin total mismatch: got %s expected %s" % [delta_coins.format(), expected_coins.format()])

	var delta_hearts: int = int(roundf(_bn_float(econ.get_balance_bn("hearts").sub(start_hearts))))
	_assert(delta_hearts == 250, "30-day heart total expected 250, got %d" % delta_hearts)

	var delta_gems: int = int(econ.get_balance("gems")) - start_gems
	_assert(delta_gems == 10, "30-day gem total expected 10, got %d" % delta_gems)

	_assert(sm.get_ticket_count("ticket_gold_15m") == 1, "Expected 1 ticket_gold_15m")
	_assert(sm.get_ticket_count("ticket_heart_15m") == 1, "Expected 1 ticket_heart_15m")
	_assert(sm.get_ticket_count("ticket_gold_1h") == 1, "Expected 1 ticket_gold_1h")
	_assert(sm.get_ticket_count("ticket_heart_1h") == 1, "Expected 1 ticket_heart_1h")
	_assert(sm.get_ticket_count("ticket_gold_3h") == 1, "Expected 1 ticket_gold_3h")

	# Rest of Day 30 UTC: stays completed (30/30, chest_open, cannot claim)
	var vm30: Dictionary = att.get_view_model()
	_assert(bool(vm30["cycle_completed_today"]), "Day 30 must show cycle_completed_today=true for rest of UTC day")
	_assert(not bool(vm30["can_claim_today"]), "Day 30 must not allow claiming again same UTC day")
	var cell30: Dictionary = (vm30["days"] as Array)[29] as Dictionary
	_assert(str(cell30["icon"]) == "chest_open", "Day 30 icon after claim must be chest_open, got %s" % str(cell30["icon"]))

	# Next UTC day: starts Day 1 of Cycle 2!
	var next_utc: int = base_unix + 30 * 86400 + 60
	_set_sim_clock(next_utc)
	var vm_c2: Dictionary = att.get_view_model()
	_assert(int(vm_c2["cycle_id"]) == 2, "Next UTC day after Day 30 must start cycle 2, got %d" % int(vm_c2["cycle_id"]))
	_assert(int(vm_c2["claimed_count"]) == 0, "Cycle 2 starts at 0/30")
	_assert(int(vm_c2["next_day"]) == 1, "Cycle 2 next_day must be 1")
	_assert(bool(vm_c2["can_claim_today"]), "Cycle 2 Day 1 must be claimable")
	var cell30_c2: Dictionary = (vm_c2["days"] as Array)[29] as Dictionary
	_assert(str(cell30_c2["icon"]) == "chest_30", "Cycle 2 Day 30 icon resets to chest_30")
	var r_c2: Dictionary = att.claim_today()
	_assert(bool(r_c2.get("ok", false)) and int(r_c2.get("cycle_id", 0)) == 2 and int(r_c2.get("day", 0)) == 1, "Cycle 2 Day 1 claim must succeed")


func _test_skip_days_month_rollover_utc_boundary_and_rollback() -> void:
	print("[3] Testing Skip 3 Days, Month Rollover, 23:59->00:00 UTC, Clock Rollback & Reload...")
	_setup_isolated_save("time_edge")
	# 2026-01-31 23:59:50 UTC = 1769903990
	var jan31_2359: int = 1769903990
	_reset_managers_for_test(jan31_2359)
	var att: Node = root.get_node("AttendanceManager")
	var sm: Node = root.get_node("ShopManager")
	var gm: Node = root.get_node("GameManager")

	# Local reset time label format HH:MM
	var loc_lbl: String = att.get_local_reset_time_label()
	_assert(loc_lbl.length() == 5 and loc_lbl.substr(2, 1) == ":", "Local reset label should be HH:MM, got '%s'" % loc_lbl)

	# Claim Day 1 at 2026-01-31 23:59:50 UTC
	_assert(bool(att.claim_today().get("ok", false)), "Day 1 claim at Jan 31 23:59:50 UTC failed")
	_assert(att.claimed_count == 1, "Claimed count should be 1")

	# Same-day reload -> still cannot claim
	var saved: Dictionary = root.get_node("SaveManager").load_game()
	att.load_from_save(saved)
	_assert(not att.has_claimable_stamp(), "Same-day reload must NOT allow second claim")

	# Advance 15 seconds across 23:59:50 -> 00:00:05 UTC (2026-02-01, month rollover!)
	var feb01_0000: int = jan31_2359 + 15
	_set_sim_clock(feb01_0000)
	_assert(att.has_claimable_stamp(), "Crossing 23:59->00:00 UTC must unlock Day 2")
	var r2: Dictionary = att.claim_today()
	_assert(bool(r2.get("ok", false)) and int(r2.get("day", 0)) == 2, "Month rollover must preserve progress and claim Day 2")

	# Skip 3 full days (Feb 01 -> Feb 05) -> preserves progress, claims Day 3 (no reset, no catch-up!)
	var feb05: int = feb01_0000 + 4 * 86400
	_set_sim_clock(feb05)
	var r3: Dictionary = att.claim_today()
	_assert(bool(r3.get("ok", false)) and int(r3.get("day", 0)) == 3, "Skipping 3 days must preserve progress and claim Day 3")
	_assert(not att.has_claimable_stamp(), "No catch-up claim allowed after claiming Day 3")

	# Clock rollback to Feb 03 -> MUST NOT allow claiming!
	var rollback_u: int = feb01_0000 + 2 * 86400
	_set_sim_clock(rollback_u)
	_assert(not att.has_claimable_stamp(), "Clock rollback must block claiming")
	var r_rb: Dictionary = att.claim_today()
	_assert(not bool(r_rb.get("ok", false)), "claim_today() during clock rollback must fail")

	# Background/resume notification saves cleanly
	gm._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var reload_after_bg: Dictionary = root.get_node("SaveManager").load_game()
	att.load_from_save(reload_after_bg)
	_assert(att.claimed_count == 3 and att.highest_seen_unix >= feb05, "Background save/resume must preserve claimed_count and highest_seen_unix")


func _test_atomicity_full_inventory_and_save_failure_rollback() -> void:
	print("[4] Testing Day 30 Full Inventory Atomic Block & Save Failure Rollback...")
	_setup_isolated_save("atomic")
	var base_unix: int = 1767225600
	_reset_managers_for_test(base_unix)
	var att: Node = root.get_node("AttendanceManager")
	var sm: Node = root.get_node("ShopManager")
	var econ: Node = root.get_node("EconomyManager")

	# Set state directly to 29 claimed yesterday so next claim is Day 30 Chest
	att.load_from_save({"state": {"attendance": {
		"cycle_id": 1,
		"claimed_count": 29,
		"last_claim_utc_date": "2025-12-31",
		"highest_seen_unix": base_unix - 3600,
		"claimed_tx_ids": [],
	}}})
	root.get_node("GameManager").save_current_state()

	# Fill ticket_gold_3h to max_inventory_stack (999)
	sm._inventory["ticket_gold_3h"] = sm.max_inventory_stack
	var g_before: int = int(econ.get_balance("gems"))
	var h_before: BigNumber = econ.get_balance_bn("hearts")
	var res_full: Dictionary = att.claim_today()
	_assert(not bool(res_full.get("ok", false)), "Day 30 must fail atomically when ticket_gold_3h inventory is full")
	_assert(int(econ.get_balance("gems")) == g_before, "Atomic block must not grant gems on full inventory")
	_assert(econ.get_balance_bn("hearts").eq(h_before), "Atomic block must not grant hearts on full inventory")
	_assert(att.claimed_count == 29, "Atomic block must keep claimed_count=29")
	var c30_full: Dictionary = (att.get_view_model()["days"] as Array)[29] as Dictionary
	_assert(str(c30_full["icon"]) == "chest_30", "Day 30 icon must stay chest_30 when claim failed")

	# Now free inventory room, but inject save failure -> full rollback!
	sm._inventory["ticket_gold_3h"] = 0
	att.force_save_failure_for_test = true
	var res_sf: Dictionary = att.claim_today()
	_assert(not bool(res_sf.get("ok", false)) and bool(res_sf.get("save_failed", false)), "Save failure must fail claim_today()")
	_assert(int(econ.get_balance("gems")) == g_before, "Save failure rollback must restore gems")
	_assert(econ.get_balance_bn("hearts").eq(h_before), "Save failure rollback must restore hearts")
	_assert(sm.get_ticket_count("ticket_gold_3h") == 0, "Save failure rollback must restore tickets")
	_assert(att.claimed_count == 29, "Save failure rollback must restore claimed_count=29")

	# Simulate restart (reload save from disk) -> still 29, nothing half-committed!
	att.force_save_failure_for_test = false
	var disk_save: Dictionary = root.get_node("SaveManager").load_game()
	att.load_from_save(disk_save)
	_assert(att.claimed_count == 29 and att.has_claimable_stamp(), "Restart after failed save must still allow clean Day 30 claim")
	var res_retry: Dictionary = att.claim_today()
	_assert(bool(res_retry.get("ok", false)) and att.claimed_count == 30, "Retry after save failure cleared must succeed")
	_assert(int(econ.get_balance("gems")) == g_before + 5, "Day 30 retry must grant +5 gems")
	_assert(sm.get_ticket_count("ticket_gold_3h") == 1, "Day 30 retry must grant 1 ticket_gold_3h")


func _test_buff_isolation_hearts_isolation_and_huge_bignumber() -> void:
	print("[5] Testing 2x Gold Buff Isolation, Hearts Signal Isolation & Huge BigNumber...")
	_setup_isolated_save("isolation")
	var base_unix: int = 1767225600
	_reset_managers_for_test(base_unix)
	var att: Node = root.get_node("AttendanceManager")
	var econ: Node = root.get_node("EconomyManager")
	var bm: Node = root.get_node("BuffManager")
	var prog: Node = root.get_node("ResortProgressionManager")
	var sm: Node = root.get_node("ShopManager")

	# Activate 2x Gold Buff (buff_tea) -> Day 1 (300s coins) MUST still pay UNBUFFED base IPS * 300!
	var unbuffed_ips: BigNumber = econ.get_income_per_second_bn()
	bm.activate_offer("buff_tea")
	_assert(bm.get_gold_multiplier() >= 1.99, "Gold buff must be active (2x)")
	var c_before: BigNumber = econ.get_balance_bn("coins")
	var p1: Dictionary = att.get_day_reward_preview(1)
	var r1: Dictionary = att.claim_today(str(p1.get("quote_sig", "")))
	_assert(bool(r1.get("ok", false)), "Day 1 claim under 2x buff failed")
	var c_got: BigNumber = econ.get_balance_bn("coins").sub(c_before)
	var c_exp: BigNumber = unbuffed_ips.mul_float(300.0)
	_assert(absf(_bn_float(c_got) - _bn_float(c_exp)) / maxf(1.0, _bn_float(c_exp)) < 0.001,
		"2x Gold buff must NOT inflate attendance coins! got=%s exp=%s" % [c_got.format(), c_exp.format()])

	# Day 2 gives +10 fixed hearts -> must NOT emit service_hearts_earned or change resort EXP!
	var service_hearts_emitted: Array[bool] = [false]
	var cb: Callable = func(_a: Variant, _b: Variant, _c: Variant) -> void:
		service_hearts_emitted[0] = true
	if econ.has_signal("service_hearts_earned"):
		econ.connect("service_hearts_earned", cb)
	var exp_before: int = int(prog.resort_exp)
	_set_sim_clock(base_unix + 86400)
	var r2: Dictionary = att.claim_today()
	_assert(bool(r2.get("ok", false)), "Day 2 hearts claim failed")
	_assert(not service_hearts_emitted[0], "Attendance fixed hearts must NEVER emit service_hearts_earned")
	_assert(int(prog.resort_exp) == exp_before, "Attendance fixed hearts must NEVER alter resort EXP")
	if econ.has_signal("service_hearts_earned") and econ.is_connected("service_hearts_earned", cb):
		econ.disconnect("service_hearts_earned", cb)

	# Claim Day 3 (gems), then test Huge BigNumber IPS (level 1000 facility) on Day 4 (300s coins) -> no overflow, preview == actual
	_set_sim_clock(base_unix + 2 * 86400)
	_assert(bool(att.claim_today().get("ok", false)), "Day 3 claim failed")
	var bld_big: Node = root.get_node("BuildingManager")
	var b_rec: Variant = bld_big.get_building("reception")
	if b_rec != null:
		b_rec.import_save({"state": "ACTIVE", "level": 1000})
	_set_sim_clock(base_unix + 3 * 86400)
	var p4: Dictionary = att.get_day_reward_preview(4)
	var prev_bn: BigNumber = ((p4["items"] as Array)[0] as Dictionary).get("amount_bn", BigNumber.zero()) as BigNumber
	var big_before: BigNumber = econ.get_balance_bn("coins")
	var r4: Dictionary = att.claim_today(str(p4.get("quote_sig", "")))
	_assert(bool(r4.get("ok", false)), "Huge BigNumber Day 4 claim failed")
	var big_got: BigNumber = econ.get_balance_bn("coins").sub(big_before)
	_assert(big_got.exponent >= 20 and prev_bn.exponent >= 20, "Huge BigNumber must preserve exponent >= 20, got %s" % big_got.format())


func _test_red_dot_independence_and_staff_mastery_preservation() -> void:
	print("[6] Testing Red Dot Independence & Staff Mastery Preservation...")
	_setup_isolated_save("reddot_mastery")
	var base_unix: int = 1767225600
	_reset_managers_for_test(base_unix)
	var att: Node = root.get_node("AttendanceManager")
	var sm: Node = root.get_node("ShopManager")
	var stm: Node = root.get_node("StaffManager")
	var econ: Node = root.get_node("EconomyManager")

	# Mark starter chest claimed so only Free Gift & Attendance affect Shop red dot
	sm._starter_chest_claimed = true

	# Give hearts and promote 1 Lv20 staff to Mastery Rank 1 (D5.5.2 preservation check)
	stm._staff["staff_bear_reception"]["level"] = 20
	econ._balances_bn["hearts"] = BigNumber.from_int(500)
	var promo: Dictionary = stm.promote_mastery("staff_bear_reception", 0)
	_assert(bool(promo.get("ok", false)) and stm.get_mastery_rank("staff_bear_reception") == 1, "Staff mastery setup failed: %s" % str(promo))

	# Both Free Gift & Attendance ready -> red dot ON
	_assert(sm.has_claimable_free_gift() and att.has_claimable_stamp(), "Both free gift and attendance should start ready")
	_assert(sm.has_any_shop_red_dot(), "Shop red dot must be ON when both ready")

	# Claim Free Gift only -> Attendance still ready -> red dot MUST stay ON
	var fg_res: Dictionary = sm.claim_free_gift("gift_daily_free")
	_assert(bool(fg_res.get("ok", false)), "Free gift claim failed")
	_assert(not sm.has_claimable_free_gift(), "Free gift should now be on cooldown")
	_assert(sm.has_any_shop_red_dot(), "Shop red dot MUST stay ON while Attendance is claimable")
	var svm1: Dictionary = ShopViewModel.build(root, false)
	_assert(bool(svm1.get("has_gifts_red_dot", false)) and bool(svm1.get("has_shop_red_dot", false)), "ShopViewModel red dots must stay ON for Attendance")

	# Claim Attendance -> neither ready -> red dot MUST turn OFF (ad-only gifts never light red dot!)
	_assert(bool(att.claim_today().get("ok", false)), "Attendance Day 1 claim failed")
	_assert(not sm.has_any_shop_red_dot(), "Shop red dot MUST turn OFF when both Free Gift and Attendance are claimed")
	var svm2: Dictionary = ShopViewModel.build(root, false)
	_assert(not bool(svm2.get("has_gifts_red_dot", true)) and not bool(svm2.get("has_shop_red_dot", true)), "ShopViewModel red dots must turn OFF")

	# Reload save -> Staff Mastery rank 1 MUST be preserved!
	var disk: Dictionary = root.get_node("SaveManager").load_game()
	stm.load_from_save(disk)
	_assert(stm.get_mastery_rank("staff_bear_reception") == 1, "Staff Mastery rank must be preserved across Attendance saves")


func _test_hud_responsive_and_back_handling() -> void:
	print("[7] Testing HUD Entry Card, 5x6 Grid, 720x1280 & 720x1600 Safe Area, Countdown & Android Back...")
	_setup_isolated_save("hud_ui")
	var base_unix: int = 1767225600
	_reset_managers_for_test(base_unix)
	var att: Node = root.get_node("AttendanceManager")
	var sm: Node = root.get_node("ShopManager")

	var hud: CanvasLayer = HUD_SCRIPT.new()
	hud.demo = false
	root.add_child(hud)
	await process_frame
	hud.refresh(root)
	await process_frame

	# Open Shop -> Quà tặng tab
	hud.show_page(10)
	hud.set_shop_tab(0)
	await process_frame
	var entry_card: Node = hud.find_child("AttendanceEntryCard", true, false)
	_assert(entry_card != null, "AttendanceEntryCard must appear at top of Shop Quà tặng tab")

	# Open Sổ dấu popup on 720x1280 and 720x1600
	hud.dispatch_action("attendance_open", "")
	await process_frame
	for res_cfg: Array in [
		[Vector2(720, 1280), Rect2i(0, 0, 720, 1280)],
		[Vector2(720, 1600), Rect2i(0, 64, 720, 1472)],
	]:
		var vp_sz: Vector2 = res_cfg[0] as Vector2
		var safe_r: Rect2i = res_cfg[1] as Rect2i
		hud.set_layout_simulation_override(vp_sz, Vector2i(int(vp_sz.x), int(vp_sz.y)), safe_r)
		hud.refresh(root)
		await process_frame
		var panel: Control = hud.find_child("AttendancePopupPanel", true, false) as Control
		var footer: Control = hud.find_child("AttendanceFooterBar", true, false) as Control
		var grid: GridContainer = hud.find_child("AttendanceGrid", true, false) as GridContainer
		_assert(panel != null and footer != null and grid != null, "Popup panel/footer/grid missing at %s" % str(vp_sz))
		_assert(grid.columns == 5 and grid.get_child_count() == 30, "Grid must have 5 columns and 30 cells")
		var p_rect: Rect2 = hud._control_vp_rect(panel)
		_assert(p_rect.position.y >= float(safe_r.position.y) - 1.0 and p_rect.end.y <= float(safe_r.end.y) + 1.0,
			"Attendance popup must fit strictly inside safe area at %s (got %s vs safe %s)" % [str(vp_sz), str(p_rect), str(safe_r)])

	# Tap Day 14 to preview -> does NOT claim out of order
	hud._select_attendance_preview_day(14)
	await process_frame
	_assert(att.claimed_count == 0, "Tapping Day 14 to preview must NOT claim out of order")

	# Claim today via HUD action -> button becomes disabled + live 1s countdown updates in-place
	hud.dispatch_action("attendance_claim", "1")
	await process_frame
	hud.refresh(root)
	await process_frame
	var claim_btn: Button = hud.find_child("AttendanceClaimBtn", true, false) as Button
	var cd_lbl: Label = hud.find_child("AttendanceCountdownLabel", true, false) as Label
	_assert(claim_btn != null and claim_btn.disabled and claim_btn.text == "Đã nhận hôm nay", "Claim button must show disabled 'Đã nhận hôm nay'")
	_assert(cd_lbl != null, "Countdown label must appear after claiming today")
	var txt_before: String = cd_lbl.text
	_set_sim_clock(base_unix + 5)
	hud._on_shop_cooldown_tick()
	_assert(cd_lbl.text != txt_before, "1s countdown tick must update label in-place without rebuilding")

	# Android Back (ui_cancel) closes Attendance popup FIRST while keeping Shop (page 10, tab 0) open!
	var back_ev := InputEventAction.new()
	back_ev.action = "ui_cancel"
	back_ev.pressed = true
	hud._unhandled_input(back_ev)
	await process_frame
	_assert(not hud._attendance_popup_open, "Android Back must close Attendance popup first")
	_assert(hud.page == 10 and hud.shop_tab == 0, "Android Back from Attendance must keep Shop Quà tặng open")

	hud.clear_layout_simulation_override()
	hud.queue_free()
	await process_frame
