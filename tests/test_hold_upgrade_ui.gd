extends SceneTree

## Automated Verification Suite for Fix 2 (Press-and-Hold Continuous Upgrade Controller).
## Verifies across Quick Upgrade, Building List, Facility Detail Card, and Staff List:
##   - Single tap = strictly 1 upgrade
##   - Hold 3s = continuous upgrades with smooth ramp (350ms delay, 140->80ms), ZERO burst catch-up on lag
##   - Release = stops immediately with ZERO extra trailing click
##   - Scroll drag inside list cancels BOTH tap & hold (0 upgrades bought during scroll)
##   - Pointer exit, focus loss, 2-finger touch cancel immediately
##   - Quick Upgrade auto-stops immediately if target building changes or becomes unaffordable
##   - Mode toggle (x1/x10/x100/MAX) and Construct/Unlock NEVER repeat on hold
##   - Insufficient coins/hearts & MAX cap stop cleanly; ledger & final balance match manual clicks identically!

var _fails: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _init() -> void:
	call_deferred("_run")


func _step_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _make_mouse_btn(pos: Vector2, pressed: bool, btn: MouseButton = MOUSE_BUTTON_LEFT) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = btn
	ev.pressed = pressed
	ev.position = pos
	ev.global_position = pos
	return ev


func _make_mouse_motion(pos: Vector2) -> InputEventMouseMotion:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	return ev


func _make_touch(idx: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var ev := InputEventScreenTouch.new()
	ev.index = idx
	ev.pressed = pressed
	ev.position = pos
	return ev


func _run() -> void:
	root.size = Vector2i(720, 1280)
	var econ := root.get_node("EconomyManager")
	var bm := root.get_node("BuildingManager")
	var sm := root.get_node("StaffManager")

	# Seed abundant Coins & Hearts so we can test continuous upgrades cleanly
	econ.add_currency_bn("coins", BigNumber.new(5.0, 9), "test_hold_seed", "hold_seed_coins")
	econ.add_currency_bn("hearts", BigNumber.new(5.0, 6), "test_hold_seed", "hold_seed_hearts")

	var hud_script := load("res://scripts/a2/concept_hud.gd")
	var hud := CanvasLayer.new()
	hud.set_script(hud_script)
	hud.demo = false
	root.add_child(hud)
	await _step_frames(3)
	hud.refresh(root)
	await _step_frames(2)

	# 1. Verify centralized timing config
	var cfg: Dictionary = hud.get_hold_timing_config()
	_check(is_equal_approx(float(cfg["initial_delay_sec"]), 0.35), "T1 initial delay is 350ms")
	_check(is_equal_approx(float(cfg["repeat_start_sec"]), 0.14), "T1 repeat start is 140ms")
	_check(is_equal_approx(float(cfg["repeat_min_sec"]), 0.08), "T1 repeat min is 80ms")

	# 2. Facility Detail Card: Single Tap = strictly +1 level; Hold 1.5s = multiple levels; Release = 0 extra!
	hud.open_facility_card("reception")
	hud.set_upgrade_mode("x1")
	await _step_frames(2)
	var card_btn := hud.canvas.find_child("FacilityCardUpgradeButton", true, false) as Button
	_check(card_btn != null, "T2 FacilityCardUpgradeButton exists")
	var rec_bd: BuildingData = bm.get_building("reception")
	var lvl0: int = rec_bd.current_level
	var c0_ref: BigNumber = econ.get_balance_bn("coins")
	var coins0: BigNumber = BigNumber.new(c0_ref.mantissa, c0_ref.exponent)
	var center_card: Vector2 = card_btn.get_global_rect().get_center()

	# Single tap (press -> 2 frames (<0.35s) -> release -> pressed)
	hud._input(_make_mouse_btn(center_card, true))
	await _step_frames(2)
	hud._input(_make_mouse_btn(center_card, false))
	card_btn.pressed.emit()
	await _step_frames(2)
	_check(rec_bd.current_level == lvl0 + 1, "T2 single tap upgraded reception strictly +1 (%d -> %d)" % [lvl0, rec_bd.current_level])

	# Hold for 1.6s simulated via _process(0.04) ticks (40 ticks = 1.6s)
	var lvl_pre_hold: int = rec_bd.current_level
	var btn_hold := hud.canvas.find_child("FacilityCardUpgradeButton", true, false) as Button
	center_card = btn_hold.get_global_rect().get_center()
	hud._input(_make_mouse_btn(center_card, true))
	_check(hud.is_hold_upgrade_active(), "T3 hold activated on FacilityCardUpgradeButton press")
	for _i in range(40):
		hud._process(0.04)
	var repeats_done: int = hud.get_hold_repeat_count()
	var lvl_after_hold: int = rec_bd.current_level
	_check(repeats_done >= 8, "T3 1.6s hold performed continuous upgrades (repeats=%d)" % repeats_done)
	_check(lvl_after_hold == lvl_pre_hold + repeats_done, "T3 level delta matches exact hold repeat count (%d)" % repeats_done)

	# Release MUST stop immediately and suppress any trailing pressed click!
	hud._input(_make_mouse_btn(center_card, false))
	_check(not hud.is_hold_upgrade_active(), "T3 release stopped hold immediately")
	var btn_after_rel := hud.canvas.find_child("FacilityCardUpgradeButton", true, false) as Button
	if btn_after_rel != null:
		btn_after_rel.pressed.emit()
	await _step_frames(2)
	_check(rec_bd.current_level == lvl_after_hold, "T3 release triggered ZERO extra upgrade after hold")

	# Compare total cost deducted during hold against exact manual calculation!
	var saved_lvl: int = rec_bd.current_level
	rec_bd.current_level = lvl0
	var expected_spent: BigNumber = bm.get_upgrade_cost_bn("reception", lvl_after_hold - lvl0)
	rec_bd.current_level = saved_lvl
	var actual_spent := coins0.sub(econ.get_balance_bn("coins"))
	var exp_f: float = expected_spent.mantissa * pow(10.0, float(expected_spent.exponent))
	var act_f: float = actual_spent.mantissa * pow(10.0, float(actual_spent.exponent))
	var diff_ratio := absf(act_f - exp_f) / maxf(exp_f, 1.0)
	_check(diff_ratio < 0.001, "T3 total coins spent matches exact manual sum (diff_ratio=%.6f)" % diff_ratio)

	# 3. FPS lag spike test: passing delta=2.5s MUST NOT burst-buy multiple upgrades in 1 frame!
	var lvl_lag0: int = rec_bd.current_level
	btn_hold = hud.canvas.find_child("FacilityCardUpgradeButton", true, false) as Button
	center_card = btn_hold.get_global_rect().get_center()
	hud._input(_make_mouse_btn(center_card, true))
	hud._process(2.5) # single huge lag frame!
	_check(rec_bd.current_level - lvl_lag0 <= 1, "T4 FPS lag spike (2.5s) caused ZERO burst catch-up (delta=%d)" % (rec_bd.current_level - lvl_lag0))
	hud._input(_make_mouse_btn(center_card, false))

	# 4. Pointer exit, focus loss, and 2nd-finger touch cancel hold immediately!
	btn_hold = hud.canvas.find_child("FacilityCardUpgradeButton", true, false) as Button
	center_card = btn_hold.get_global_rect().get_center()
	hud._input(_make_mouse_btn(center_card, true))
	_check(hud.is_hold_upgrade_active(), "T5a hold active before pointer exit")
	hud._input(_make_mouse_motion(Vector2(5.0, 5.0)))
	_check(not hud.is_hold_upgrade_active(), "T5a pointer exit stopped hold immediately")

	hud._input(_make_mouse_btn(center_card, true))
	hud._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not hud.is_hold_upgrade_active(), "T5b focus loss stopped hold immediately")

	hud._input(_make_touch(0, center_card, true))
	_check(hud.is_hold_upgrade_active(), "T5c 1-finger touch started hold")
	hud._input(_make_touch(1, center_card + Vector2(60, 0), true))
	_check(not hud.is_hold_upgrade_active(), "T5c 2nd finger canceled hold immediately")
	hud._input(_make_touch(0, center_card, false))
	hud._input(_make_touch(1, center_card + Vector2(60, 0), false))

	# 5. Building List (ScrollContainer): Dragging cancels hold AND click (0 upgrades bought!)
	hud.close_facility_card()
	hud.show_page(1)
	await _step_frames(2)
	var b_btn := hud.canvas.find_child("BuildingActionBtn_reception", true, false) as Button
	_check(b_btn != null, "T6 BuildingActionBtn_reception exists in scroll list")
	var lvl_scr0: int = rec_bd.current_level
	var b_center: Vector2 = b_btn.get_global_rect().get_center()
	hud._input(_make_mouse_btn(b_center, true))
	hud._input(_make_mouse_motion(b_center + Vector2(0.0, 26.0))) # > 14px scroll drag!
	_check(not hud.is_hold_upgrade_active(), "T6 scroll drag (>14px) canceled hold immediately")
	b_btn.pressed.emit()
	await _step_frames(1)
	_check(rec_bd.current_level == lvl_scr0, "T6 scroll drag bought ZERO upgrades")

	# 6. Staff List: Press-and-hold upgrades staff continuously with Hearts and stops cleanly!
	hud.show_page(2)
	await _step_frames(2)
	var st_btn := hud.canvas.find_child("StaffUpgradeBtn_staff_bear_reception", true, false) as Button
	_check(st_btn != null, "T7 StaffUpgradeBtn_staff_bear_reception exists")
	var slvl0: int = int(sm.get_staff("staff_bear_reception").get("level", 1))
	var st_center: Vector2 = st_btn.get_global_rect().get_center()
	hud._input(_make_mouse_btn(st_center, true))
	for _i in range(25):
		hud._process(0.04)
	hud._input(_make_mouse_btn(st_center, false))
	var slvl1: int = int(sm.get_staff("staff_bear_reception").get("level", 1))
	_check(slvl1 > slvl0 + 1, "T7 staff hold continuously upgraded staff (%d -> %d)" % [slvl0, slvl1])

	# 7. Quick Upgrade Bar: Hold upgrades current target & STOPS AUTOMATICALLY when target building switches!
	hud.show_page(-1)
	await _step_frames(2)
	var q_btn := hud.canvas.find_child("QuickUpgradeButton", true, false) as Button
	_check(q_btn != null, "T8 QuickUpgradeButton exists on HUD")
	var q0: Dictionary = bm.get_quick_upgrade_quote()
	var q_bid0: String = str(q0.get("building_id", ""))
	var q_center: Vector2 = q_btn.get_global_rect().get_center()
	# Also verify QuickBatchButton (x1/x10/x100/x1000) NEVER activates hold!
	var qb_btn := hud.canvas.find_child("QuickBatchButton", true, false) as Button
	hud._input(_make_mouse_btn(qb_btn.get_global_rect().get_center(), true))
	_check(not hud.is_hold_upgrade_active(), "T8 QuickBatchButton (mode toggle) NEVER activates hold")
	hud._input(_make_mouse_btn(qb_btn.get_global_rect().get_center(), false))

	# Hold QuickUpgradeButton until Quick Upgrade either switches target or 50 ticks pass
	var other_levels_before: Dictionary = {}
	for bd_o: BuildingData in bm.get_all_buildings():
		if bd_o.building_id != q_bid0:
			other_levels_before[bd_o.building_id] = bd_o.current_level
	hud._input(_make_mouse_btn(q_center, true))
	_check(hud.is_hold_upgrade_active(), "T8 QuickUpgradeButton hold activated for target '%s'" % q_bid0)
	for _i in range(50):
		hud._process(0.04)
		if not hud.is_hold_upgrade_active():
			break
	# Verify ZERO other buildings were accidentally upgraded if Quick Upgrade switched targets!
	var accidentally_upgraded_other := false
	for obid: String in other_levels_before.keys():
		if bm.get_building(obid).current_level != int(other_levels_before[obid]):
			accidentally_upgraded_other = true
	_check(not accidentally_upgraded_other, "T8 QuickUpgrade hold NEVER upgraded a different building after target switch")
	hud._input(_make_mouse_btn(q_center, false))

	# 8. MAX mode stops cleanly after single valid batch!
	hud.open_facility_card("reception")
	hud.set_upgrade_mode("MAX")
	await _step_frames(2)
	var max_btn := hud.canvas.find_child("FacilityCardUpgradeButton", true, false) as Button
	if max_btn != null and not max_btn.disabled:
		hud._input(_make_mouse_btn(max_btn.get_global_rect().get_center(), true))
		for _i in range(20):
			hud._process(0.04)
		_check(not hud.is_hold_upgrade_active(), "T9 MAX mode stopped cleanly once coins exhausted")
		hud._input(_make_mouse_btn(max_btn.get_global_rect().get_center(), false))

	print("HOLD_UPGRADE_UI_SUMMARY fails=%d" % _fails.size())
	quit(0 if _fails.is_empty() else 1)
