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
	if gm != null:
		gm.set("is_initialized", false)
	var am: Node = root.get_node_or_null("AudioManager")
	if am != null:
		am.set("_tearing_down", true)
		am.set("_is_background_paused", true)

	var econ: Node = root.get_node("EconomyManager")
	var bm: Node = root.get_node("BuildingManager")
	var rp: Node = root.get_node("ResortProgressionManager")
	var sm: Node = root.get_node("StaffManager")
	var buff: Node = root.get_node("BuffManager")

	_reset_all(econ, bm, rp, sm, buff)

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

	sm._staff["staff_bear_reception"]["level"] = 20
	sm._staff["staff_bear_reception"]["unlocked"] = false
	var p_locked: Dictionary = sm.call("promote_mastery", "staff_bear_reception", 0) as Dictionary

	sm._staff["staff_bear_reception"]["unlocked"] = true
	econ._balances_bn["hearts"] = BigNumber.from_int(499) # 1 heart short of 500
	var p_short: Dictionary = sm.call("promote_mastery", "staff_bear_reception", 0) as Dictionary

	econ._balances_bn["hearts"] = BigNumber.from_int(500) # exact cost
	var p_ok1: Dictionary = sm.call("promote_mastery", "staff_bear_reception", 0) as Dictionary
	var h_after1: int = int(econ.call("get_balance", "hearts"))

	# Stale quote / double tap with expected_rank=0 must fail with 0 deduction
	econ._balances_bn["hearts"] = BigNumber.from_int(50000)
	var p_stale: Dictionary = sm.call("promote_mastery", "staff_bear_reception", 0) as Dictionary
	var h_after_stale: int = int(econ.call("get_balance", "hearts"))

	# Promote ranks 2..6 (1500+3500+7000+12500+20000 = 44500), then rank 7 must fail
	var ok_2_6: bool = true
	for r_exp: int in range(1, 6):
		var pr: Dictionary = sm.call("promote_mastery", "staff_bear_reception", r_exp) as Dictionary
		if not bool(pr.get("ok", false)):
			ok_2_6 = false
	var h_after_6: int = int(econ.call("get_balance", "hearts")) # 50000 - 44500 = 5500
	var p_over: Dictionary = sm.call("promote_mastery", "staff_bear_reception", 6) as Dictionary
	_assert_true(
		(not bool(q_19.get("can_promote", false))) and (not bool(p_19.get("ok", false)))
		and (not bool(p_locked.get("ok", false)))
		and (not bool(p_short.get("ok", false)))
		and bool(p_ok1.get("ok", false)) and h_after1 == 0 and int(sm.call("get_mastery_rank", "staff_bear_reception")) == 6
		and (not bool(p_stale.get("ok", false))) and h_after_stale == 50000
		and ok_2_6 and h_after_6 == 5500 and (not bool(p_over.get("ok", false))),
		"2. Lv19/locked/shortfall-1/stale/over-max blocked; exact 500..20000 heart deductions succeed"
	)

	# 3. Corrupt/missing config locks promotion safely WITHOUT overwriting stored mastery_rank
	var bad_loaded: bool = bool(sm.call("load_mastery_config", "res://data/nonexistent_mastery.json"))
	var rank_kept: int = int(sm.call("get_mastery_rank", "staff_bear_reception"))
	var bonus_when_bad: float = float(sm.call("get_staff_mastery_bonus_pct", "staff_bear_reception"))
	sm._staff["staff_cat_tea"]["level"] = 20
	var p_when_bad: Dictionary = sm.call("promote_mastery", "staff_cat_tea", 0) as Dictionary
	var reloaded: bool = bool(sm.call("load_mastery_config"))
	_assert_true(
		(not bad_loaded) and rank_kept == 6 and is_equal_approx(bonus_when_bad, 0.0)
		and (not bool(p_when_bad.get("ok", false))) and reloaded
		and is_equal_approx(float(sm.call("get_staff_mastery_bonus_pct", "staff_bear_reception")), 12.0),
		"3. Missing/corrupt config locks training safely without overwriting saved rank 6"
	)

	# 4. Legacy save defaults mastery_rank=0; save/load restart preserves rank 4
	var exported: Dictionary = {"state": {"staff": sm.call("export_save_data")}}
	sm.call("load_from_save", {"state": {"staff": {"staff_bear_reception": {"level": 20, "exp": 50, "unlocked": true}}}})
	var leg_rank: int = int(sm.call("get_mastery_rank", "staff_bear_reception"))
	sm.call("load_from_save", exported)
	var rest_rank: int = int(sm.call("get_mastery_rank", "staff_bear_reception"))
	_assert_true(
		leg_rank == 0 and rest_rank == 6,
		"4. Legacy save defaults mastery_rank=0; restart preserves saved mastery_rank=6"
	)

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
	_reset_all(econ, bm, rp, sm, buff)
	sm._staff["staff_otter_mill"]["level"] = 20
	econ._balances_bn["hearts"] = BigNumber.from_int(1000)
	var hud: CanvasLayer = HUD_SCRIPT.new()
	hud.demo = false
	root.add_child(hud)
	hud.refresh(root)
	hud.show_page(2)
	var p2_refs: Dictionary = (hud.get("_live_refs") as Dictionary).get("page2_staff", {}) as Dictionary
	hud.dispatch_action("staff_open_mastery", "staff_otter_mill")
	var opened_id: String = str(hud.get("_mastery_popup_staff_id"))
	var promo_ui: bool = bool(hud.dispatch_action("staff_promote_mastery", "staff_otter_mill", 0))
	var otter_rank_ui: int = int(sm.call("get_mastery_rank", "staff_otter_mill"))

	# Simulate Android Back (ui_cancel): must close Mastery popup FIRST while staying on Page 2!
	var ev := InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	hud._unhandled_input(ev)
	var closed_detail_still_p2: bool = str(hud.get("_mastery_popup_staff_id")).is_empty() and int(hud.get("page")) == 2

	hud.set_layout_simulation_override(Vector2(720, 1280), Vector2i(720, 1280), Rect2i(0, 0, 720, 1280))
	var m1280: Dictionary = hud.get_layout_metrics()
	hud.set_layout_simulation_override(Vector2(720, 1600), Vector2i(720, 1600), Rect2i(0, 60, 720, 1480))
	var m1600: Dictionary = hud.get_layout_metrics()

	_assert_true(
		p2_refs.size() == 7 and opened_id == "staff_otter_mill"
		and promo_ui and otter_rank_ui == 1 and closed_detail_still_p2
		and not m1280.is_empty() and not m1600.is_empty(),
		"7. UI Page 2 (7 staff), Otter Mastery promote R0->R1, Back closes detail first, responsive 720x1280/1600"
	)

	hud.queue_free()
	print("[SUMMARY] D5.5.2 Staff Mastery verification: passes=%d fails=%d" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
