extends SceneTree

## Yumori D5.5.2 — Targeted Verification Suite for Sổ tay nghề (Staff Mastery)
## Verifies all 15 textures, 7 staff_ids, 6 ranks (42 total), Lv19/Lv20/locked/shortfall/exact/max,
## stale quote, double-tap, corrupt config safety, legacy save & restart, all 7 professions +
## branches + Otter water scope (onsen/private_bath/watermill), R=100 & BigNumber & 2x buff &
## duplicate visit_id & unchanged hearts/idle/speed, plus UI / Android Back / 720x1280 & 720x1600.

const HUD_SCRIPT = preload("res://scripts/a2/concept_hud.gd")

var _passes: int = 0
var _fails: int = 0


func _init() -> void:
	call_deferred("_run")


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_fails += 1
		printerr("[FAIL] %s" % label)


func _reset_all(econ: Node, bm: Node, rp: Node, sm: Node, buff: Node) -> void:
	econ.call("apply_balance_version", "D3-v1")
	bm.call("apply_balance_version", "D3-v1")
	rp.call("apply_balance_version", "D3-v1")
	sm.call("apply_balance_version", "D3-v1")
	econ.call("reset_to_new_game_defaults")
	rp.call("reset_to_defaults")
	sm.call("reset_to_defaults")
	sm.call("load_mastery_config")
	buff.call("load_offers_config")
	buff.call("reset_buffs")


func _run() -> void:
	var gm: Node = root.get_node_or_null("GameManager")
	var save := root.get_node("SaveManager")
	var dir := OS.get_environment("OUT").replace("\\", "/")
	if dir.is_empty() or dir != OS.get_environment("APPDATA").replace("\\", "/") or not OS.get_user_data_dir().replace("\\", "/").begins_with(dir + "/") or save.has_save() or gm.is_initialized:
		quit(2)
		return

	var econ: Node = root.get_node("EconomyManager")
	var bm: Node = root.get_node("BuildingManager")
	var rp: Node = root.get_node("ResortProgressionManager")
	var sm: Node = root.get_node("StaffManager")
	var buff: Node = root.get_node("BuffManager")

	_reset_all(econ, bm, rp, sm, buff)

	var bear := "staff_bear_reception"
	sm._staff[bear].level = 20
	econ._balances_bn.hearts = BigNumber.from_int(500)
	var blocked: Dictionary = sm.promote_mastery(bear, 0)
	print("uninitialized ", blocked)
	_assert_true(not blocked.ok and blocked.save_failed and not save.has_save(), "Reject before initialization")
	_assert_true(sm.get_mastery_rank(bear) == 0 and econ.get_balance("hearts") == 500, "No early mutation")
	gm.initialize_app()
	econ.set_process(false)
	root.get_node("TutorialManager").skip_tutorial()
	_reset_all(econ, bm, rp, sm, buff)
	_assert_true(gm.is_initialized and econ._processed_tx_ids.is_empty(), "Ready with clean transaction history")

	# 1. All 15 textures load cleanly + 7 staff_ids + 6 ranks = 42 combinations
	var tex_ids: PackedStringArray = StaffMasteryAssetRegistry.get_all_ids()
	var tex_ok: bool = tex_ids.size() == 15
	for tid: String in tex_ids:
		var t: Texture2D = StaffMasteryAssetRegistry.get_texture(tid)
		if t == null or t.get_width() <= 0 or t.get_height() <= 0:
			tex_ok = false
			printerr("Missing/invalid texture: %s" % tid)
	var all_staff: Array = sm.call("get_all_staff") as Array
	var ranks: Array = sm.call("get_mastery_ranks") as Array
	var prog0: Dictionary = sm.call("get_mastery_collection_progress") as Dictionary
	_assert_true(
		tex_ok and all_staff.size() == 7 and ranks.size() == 6 and int(prog0.get("total", 0)) == 42,
		"1. All 15 PNG textures loaded, 7 staff_ids, 6 ranks, 42 total combinations"
	)

	# 2. Lv19 blocked, locked blocked, shortfall by 1 heart blocked, exact cost succeeds, max rank 6 stops
	sm._staff["staff_bear_reception"]["level"] = 19
	var q_19: Dictionary = sm.call("get_mastery_quote", "staff_bear_reception") as Dictionary
	var p_19: Dictionary = sm.call("promote_mastery", "staff_bear_reception", 0) as Dictionary
	print("p_19 ", p_19)

	sm._staff["staff_bear_reception"]["level"] = 20
	sm._staff["staff_bear_reception"]["unlocked"] = false
	var p_locked: Dictionary = sm.call("promote_mastery", "staff_bear_reception", 0) as Dictionary
	print("p_locked ", p_locked)

	sm._staff["staff_bear_reception"]["unlocked"] = true
	econ._balances_bn["hearts"] = BigNumber.from_int(499) # 1 heart short of 500
	var p_short: Dictionary = sm.call("promote_mastery", "staff_bear_reception", 0) as Dictionary
	print("p_short ", p_short)

	econ._balances_bn["hearts"] = BigNumber.from_int(500) # exact cost
	var temp: String = save.temp_file_path
	save.temp_file_path = "user://absent/mastery.tmp"
	var snapshot: Dictionary = econ.capture_transaction_snapshot()
	var failed: Dictionary = sm.promote_mastery(bear, 0)
	save.temp_file_path = temp
	print("write failure ",failed)
	_assert_true(not failed.ok and failed.save_failed, "Actual write failure")
	_assert_true(sm.get_mastery_rank(bear) == 0, "Rank rolled back")
	_assert_true(econ.get_balance("hearts") == 500, "Hearts rolled back")
	_assert_true(snapshot.processed_tx_ids == econ._processed_tx_ids and snapshot.transaction_history == econ.get_transaction_history(), "Transaction rolled back")
	var p_ok1: Dictionary = sm.call("promote_mastery", "staff_bear_reception", 0) as Dictionary
	print("p_ok1 ", p_ok1)
	var h_after1: int = int(econ.call("get_balance", "hearts"))

	_assert_true(not p_19.ok and not q_19.can_promote, "Level 19")
	_assert_true(not p_locked.ok, "Locked")
	_assert_true(not p_short.ok and p_short.reason.contains("1 tim"), "Short by one")
	_assert_true(p_ok1.ok and h_after1 == 0 and sm.get_mastery_rank(bear)==1, "Retry exact cost")
	var twice: Dictionary = sm.promote_mastery(bear, 0)
	print("double tap ",twice)
	_assert_true(not twice.ok and twice.stale and econ.get_balance("hearts")==0, "Double tap")
	var disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(save.save_file_path))
	_assert_true(disk.state.staff[bear].mastery_rank == 1 and disk.state.economy.balances.hearts == 0, "Disk after retry")

	# Stale quote / double tap with expected_rank=0 must fail with 0 deduction
	econ._balances_bn["hearts"] = BigNumber.from_int(50000)
	var p_stale: Dictionary = sm.call("promote_mastery", "staff_bear_reception", 0) as Dictionary
	print("p_stale ", p_stale)
	var h_after_stale: int = int(econ.call("get_balance", "hearts"))

	# Promote ranks 2..6 (1500+3500+7000+12500+20000 = 44500), then rank 7 must fail
	_assert_true(p_stale.stale and h_after_stale == 50000, "Stale quote with funds")
	var expected := 50000
	for r_exp: int in range(1, 6):
		var pr: Dictionary = sm.call("promote_mastery", "staff_bear_reception", r_exp) as Dictionary
		print("pr ", pr)
		expected -= int([1500,3500,7000,12500,20000][r_exp-1])
		_assert_true(pr.ok and sm.get_mastery_rank(bear)==r_exp+1 and econ.get_balance("hearts")==expected, "Rank and debit %d" % (r_exp+1))
	var h_after_6: int = int(econ.call("get_balance", "hearts")) # 50000 - 44500 = 5500
	var p_over: Dictionary = sm.call("promote_mastery", "staff_bear_reception", 6) as Dictionary
	print("p_over ", p_over)
	_assert_true(not p_over.ok and h_after_6 == 5500 and econ.get_balance("hearts")==5500, "Max rank")
	disk = JSON.parse_string(FileAccess.get_file_as_string(save.save_file_path))
	_assert_true(disk.state.staff[bear].mastery_rank == 6 and disk.state.economy.balances.hearts==5500, "Final disk balance and rank")

	# 3. Corrupt/missing config locks promotion safely WITHOUT overwriting stored mastery_rank
	var bad_loaded: bool = bool(sm.call("load_mastery_config", "res://data/nonexistent_mastery.json"))
	var rank_kept: int = int(sm.call("get_mastery_rank", "staff_bear_reception"))
	var bonus_when_bad: float = float(sm.call("get_staff_mastery_bonus_pct", "staff_bear_reception"))
	sm._staff["staff_cat_tea"]["level"] = 20
	var p_when_bad: Dictionary = sm.call("promote_mastery", "staff_cat_tea", 0) as Dictionary
	print("p_when_bad ", p_when_bad)
	var reloaded: bool = bool(sm.call("load_mastery_config"))
	_assert_true(not bad_loaded and not p_when_bad.ok, "Missing config blocks promotion")
	_assert_true(rank_kept == 6, "Stored rank retained")
	_assert_true(is_zero_approx(bonus_when_bad), "No bonus with missing config")
	_assert_true(reloaded and is_equal_approx(sm.get_staff_mastery_bonus_pct(bear), 12.0), "Restore rank 6 bonus")

	# 4. Legacy save defaults mastery_rank=0; save/load restart preserves rank 6
	var exported: Dictionary = save.load_game()
	sm.call("load_from_save", {"state": {"staff": {"staff_bear_reception": {"level": 20, "exp": 50, "unlocked": true}}}})
	var leg_rank: int = int(sm.call("get_mastery_rank", "staff_bear_reception"))
	sm.call("load_from_save", exported)
	var rest_rank: int = int(sm.call("get_mastery_rank", "staff_bear_reception"))
	_assert_true(leg_rank == 0, "Legacy default rank")
	_assert_true(rest_rank == 6, "Restore rank 6 from disk")

	# 5. All 7 professions + secondary branches + Otter scope (main_onsen, private_bath, watermill=0)
	_reset_all(econ, bm, rp, sm, buff)
	for bd: BuildingData in bm.call("get_all_buildings"):
		bd.state = BuildingData.State.ACTIVE
	for sid: String in sm._staff.keys():
		sm._staff[sid]["level"] = 20
		sm._staff[sid]["mastery_rank"] = 3 # +6%
	var scope_pairs: Array = [
		["service_reception", 6.0], ["service_reception_2", 6.0],
		["service_tea_house", 6.0], ["service_tea_house_2", 6.0],
		["service_food_stall", 6.0], ["service_food_stall_2", 6.0],
		["service_inn", 6.0], ["service_inn_2", 6.0],
		["service_massage", 6.0], ["service_massage_2", 6.0],
		["service_souvenir", 6.0], ["service_souvenir_2", 6.0],
		["service_main_onsen", 6.0], ["service_main_onsen_2", 6.0],
		["service_private_bath", 6.0], ["service_private_bath_2", 6.0], ["service_private_bath_3", 6.0],
		["service_watermill", 0.0],
	]
	var all_scopes_ok: bool = true
	for sp: Array in scope_pairs:
		var got: float = float(sm.call("get_service_mastery_bonus_pct", str(sp[0])))
		if not is_equal_approx(got, float(sp[1])):
			all_scopes_ok = false
			printerr("Scope mismatch %s: got=%.2f want=%.2f" % [str(sp[0]), got, float(sp[1])])
	# Inactive building must return 0.0
	(bm.call("get_building", "reception_2") as BuildingData).state = BuildingData.State.AVAILABLE
	var inactive_pct: float = float(sm.call("get_service_mastery_bonus_pct", "service_reception_2"))
	_assert_true(
		all_scopes_ok and is_equal_approx(inactive_pct, 0.0),
		"5. All 7 professions + branches + Otter (onsen/private_bath) = +6%; watermill & inactive = 0%"
	)

	# 6. Exact formula R=100 -> 106 (R3) / 212 (R3+2x) / 112 (R6) / 224 (R6+2x), BigNumber, dup visit_id, unchanged hearts/idle/speed
	_reset_all(econ, bm, rp, sm, buff)
	var rec_bd: BuildingData = bm.call("get_building", "reception") as BuildingData
	rec_bd.base_revenue = 100
	sm._staff["staff_bear_reception"]["level"] = 20
	# Measure R and base IPS at rank 0 (Lv20) first
	var ips_before: BigNumber = econ.call("get_income_per_second_bn") as BigNumber
	var r0_bn: BigNumber = econ.call("get_service_revenue_bn", "service_reception") as BigNumber
	var h0_bn: BigNumber = econ.call("satisfaction_for", "service_reception", r0_bn) as BigNumber

	# Rank 3 (+6%), no buff
	sm._staff["staff_bear_reception"]["mastery_rank"] = 3
	var ips_after: BigNumber = econ.call("get_income_per_second_bn") as BigNumber
	var c_pre: BigNumber = econ.call("get_balance_bn", "coins") as BigNumber
	var h_pre: BigNumber = econ.call("get_balance_bn", "hearts") as BigNumber
	econ.call("record_service_completed", "service_reception", "v_r3_1")
	var gain_r3: BigNumber = (econ.call("get_balance_bn", "coins") as BigNumber).sub_clamped_zero(c_pre)
	var h_gain_r3: BigNumber = (econ.call("get_balance_bn", "hearts") as BigNumber).sub_clamped_zero(h_pre)
	# Duplicate visit_id must pay 0
	var dup_res: int = int(econ.call("record_service_completed", "service_reception", "v_r3_1"))

	# Rank 3 + 2x gold buff
	buff.call("activate_offer", "buff_tea")
	var c_pre2: BigNumber = econ.call("get_balance_bn", "coins") as BigNumber
	econ.call("record_service_completed", "service_reception", "v_r3_buff")
	var gain_r3_2x: BigNumber = (econ.call("get_balance_bn", "coins") as BigNumber).sub_clamped_zero(c_pre2)

	# Rank 6 (+12%) + 2x gold buff
	sm._staff["staff_bear_reception"]["mastery_rank"] = 6
	var c_pre3: BigNumber = econ.call("get_balance_bn", "coins") as BigNumber
	econ.call("record_service_completed", "service_reception", "v_r6_buff")
	var gain_r6_2x: BigNumber = (econ.call("get_balance_bn", "coins") as BigNumber).sub_clamped_zero(c_pre3)

	# Huge BigNumber precision check (Lv 600 -> huge revenue, no int truncation!)
	rec_bd.current_level = 600
	var r_huge: BigNumber = econ.call("get_service_revenue_bn", "service_reception") as BigNumber
	var c_pre_huge: BigNumber = econ.call("get_balance_bn", "coins") as BigNumber
	econ.call("record_service_completed", "service_reception", "v_r6_huge")
	var gain_huge: BigNumber = (econ.call("get_balance_bn", "coins") as BigNumber).sub_clamped_zero(c_pre_huge)
	var want_huge: BigNumber = r_huge.mul_float(1.12 * 2.0)
	var huge_ratio: float = gain_huge.div(want_huge).to_float_clamped() if want_huge.is_positive() else 0.0

	var want_r3: float = r0_bn.to_float_clamped() * 1.06
	var want_r3_2x: float = r0_bn.to_float_clamped() * 1.06 * 2.0
	var want_r6_2x: float = r0_bn.to_float_clamped() * 1.12 * 2.0
	_assert_true(
		is_equal_approx(gain_r3.to_float_clamped(), want_r3)
		and is_equal_approx(gain_r3_2x.to_float_clamped(), want_r3_2x)
		and is_equal_approx(gain_r6_2x.to_float_clamped(), want_r6_2x)
		and absf(huge_ratio - 1.0) < 0.001
		and dup_res == 0
		and is_equal_approx(h_gain_r3.to_float_clamped(), h0_bn.to_float_clamped())
		and ips_before.eq(ips_after)
		and is_equal_approx(float(sm.call("get_speed_bonus", "staff_bear_reception")), 0.0),
		"6. Exact formula R*(1+pct)*buff (%.1f/%.1f/%.1f), BigNumber ratio=%.4f, dup visit=0, hearts/idle/speed untouched" % [
			gain_r3.to_float_clamped(), gain_r3_2x.to_float_clamped(), gain_r6_2x.to_float_clamped(), huge_ratio
		]
	)

	# 7. UI: Page 2 renders 7 cards, Otter upgradeable, Mastery Detail opens, Back closes detail first, 720x1280 & 720x1600
	for height in [1280, 1600]:
		_reset_all(econ, bm, rp, sm, buff)
		_assert_true(econ._processed_tx_ids.is_empty(), "Clean independent UI history")
		var otter := "staff_otter_mill"
		sm._staff[otter].level = 20
		econ._balances_bn.hearts = BigNumber.from_int(1000)
		var hud = HUD_SCRIPT.new()
		hud.demo = false
		root.add_child(hud)
		var inset := 60 if height == 1600 else 0
		hud.set_layout_simulation_override(Vector2(720,height),Vector2i(720,height),Rect2i(0,inset,720,height-2*inset))
		hud.refresh(root)
		hud.show_page(2)
		await process_frame
		_assert_true(hud._live_refs.page2_staff.size()==7, "Seven cards %d" % height)
		_assert_true(hud.dispatch_action("staff_open_mastery",otter) and hud._mastery_popup_staff_id==otter, "Open Otter")
		_assert_true(hud.dispatch_action("staff_promote_mastery",otter,0), "Promote Otter")
		await process_frame
		_assert_true(sm.get_mastery_rank(otter)==1 and econ.get_balance("hearts")==500, "UI debit")
		var ev := InputEventAction.new()
		ev.action = "ui_cancel"
		ev.pressed = true
		hud._unhandled_input(ev)
		await process_frame
		_assert_true(hud._mastery_popup_staff_id.is_empty() and hud.page==2, "Back closes detail")
		var header = hud.find_child("MasteryCollectionHeader",true,false)
		var badges := ""
		if header:
			for label in header.find_children("*","Label",true,false):
				badges += label.text
		print("UI ",height," badges=",badges," layout=",hud.get_layout_metrics().usable_rect_vp)
		_assert_true(badges.contains("1 / 42"), "Rendered badges")
		var safe := Rect2(0,inset,720,height-2*inset)
		_assert_true(hud.get_layout_metrics().usable_rect_vp == safe, "Usable layout")
		hud.queue_free()
		await process_frame
	print("[SUMMARY] D5.5.2 Staff Mastery verification: passes=%d fails=%d" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
