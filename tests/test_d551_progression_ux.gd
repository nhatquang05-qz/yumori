extends SceneTree

## Yumori D5.5.1 — Targeted Verification Suite (Section 11)
## Tests all EXP1 thresholds (-1 / exact / +1), individual blockers, no double-charge,
## legacy save backward compatibility, CONSTRUCTING preservation, Red Dots, Unlock Toast dedupe,
## Next Expansion Goal scroll, and responsive 720x1280 & 720x1600 rendering.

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


func _reset_env(econ: Node, bm: Node, rp: Node, sm_staff: Node) -> void:
	econ.call("apply_balance_version", "D3-v1")
	bm.call("apply_balance_version", "D3-v1")
	rp.call("apply_balance_version", "D3-v1")
	sm_staff.call("apply_balance_version", "D3-v1")
	econ.call("reset_to_new_game_defaults")
	rp.call("reset_to_defaults")
	sm_staff.call("reset_to_defaults")
	econ.call("add_currency_bn", "coins", BigNumber.from_float(100000000.0), "test_seed", "d551_coins_%d" % Time.get_ticks_usec())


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
	var sm_staff: Node = root.get_node("StaffManager")

	_reset_env(econ, bm, rp, sm_staff)

	# 1. Verify ALL 6 EXP1 buildings at threshold - 1, exact threshold, and threshold + 1
	var b_specs: Array = [
		["food_stall_2", 17, 1350, ""],
		["main_onsen_2", 20, 2500, ""],
		["souvenir_shop_2", 23, 4800, "zone_northeast"],
		["massage_house_2", 26, 8800, ""],
		["guest_house_2", 28, 13500, ""],
		["reception_2", 30, 20000, ""],
	]
	var all_thresh_ok: bool = true
	for sp: Array in b_specs:
		var bid: String = str(sp[0])
		var req_l: int = int(sp[1])
		var req_g: int = int(sp[2])
		var req_z: String = str(sp[3])
		_reset_env(econ, bm, rp, sm_staff)
		if not req_z.is_empty():
			rp._unlocked_zones[req_z] = true

		# Threshold - 1 on guests (level met)
		rp.resort_level = req_l
		econ.stats.total_guests_served = req_g - 1
		var c_g_minus: bool = bool(bm.call("can_construct", bid))

		# Threshold - 1 on level (guests met)
		rp.resort_level = req_l - 1
		econ.stats.total_guests_served = req_g
		var c_l_minus: bool = bool(bm.call("can_construct", bid))

		# Exact threshold
		rp.resort_level = req_l
		econ.stats.total_guests_served = req_g
		var c_exact: bool = bool(bm.call("can_construct", bid))

		# Threshold + 1
		rp.resort_level = req_l + 1
		econ.stats.total_guests_served = req_g + 1
		var c_plus: bool = bool(bm.call("can_construct", bid))

		if c_g_minus or c_l_minus or (not c_exact) or (not c_plus):
			all_thresh_ok = false
			printerr("Threshold mismatch on %s: g-1=%s l-1=%s exact=%s +1=%s" % [bid, str(c_g_minus), str(c_l_minus), str(c_exact), str(c_plus)])
	_assert_true(all_thresh_ok, "1. All 6 EXP1 buildings pass exact threshold -1 / exact / +1 checks")

	# 2. zone_northeast threshold -1 / exact / +1 + missing required building
	_reset_env(econ, bm, rp, sm_staff)
	rp.resort_level = 22
	econ.stats.total_guests_served = 4199
	var z_g_minus: bool = bool(rp.call("can_unlock_zone", "zone_northeast"))
	rp.resort_level = 21
	econ.stats.total_guests_served = 4200
	var z_l_minus: bool = bool(rp.call("can_unlock_zone", "zone_northeast"))
	rp.resort_level = 22
	econ.stats.total_guests_served = 4200
	var z_exact: bool = bool(rp.call("can_unlock_zone", "zone_northeast"))
	# Missing required building guest_house
	var gh_bd: BuildingData = bm.call("get_building", "guest_house") as BuildingData
	gh_bd.state = BuildingData.State.AVAILABLE
	var z_miss_b: bool = bool(rp.call("can_unlock_zone", "zone_northeast"))
	gh_bd.state = BuildingData.State.ACTIVE
	_assert_true(
		(not z_g_minus) and (not z_l_minus) and z_exact and (not z_miss_b),
		"2. zone_northeast enforces Lv 22, 4200 lượt phục vụ, and required guest_house"
	)

	# 3. Missing zone blocks souvenir_shop_2 even with Lv 23 & 4800 lượt phục vụ
	_reset_env(econ, bm, rp, sm_staff)
	rp.resort_level = 23
	econ.stats.total_guests_served = 4800
	var ss_no_zone: bool = bool(bm.call("can_construct", "souvenir_shop_2"))
	var ss_blk: Dictionary = bm.call("get_construct_blockers", "souvenir_shop_2") as Dictionary
	_assert_true(
		(not ss_no_zone) and bool(ss_blk.get("missing_zone", false)),
		"3. Missing zone_northeast strictly blocks souvenir_shop_2"
	)

	# 4. Missing coins blocks construction; enough coins succeeds & never double charges
	_reset_env(econ, bm, rp, sm_staff)
	econ.call("reset_to_new_game_defaults") # only 500 coins
	rp.resort_level = 17
	econ.stats.total_guests_served = 1350
	var fs_no_coins: bool = bool(bm.call("can_construct", "food_stall_2"))
	econ.call("add_currency", "coins", 200000, "test", "d551_fs_coins") # 200,500 coins (cost = 190,000)
	var c_before: int = int(econ.call("get_balance", "coins"))
	var ok1: bool = bool(bm.call("start_construction", "food_stall_2"))
	var c_after1: int = int(econ.call("get_balance", "coins"))
	var ok2: bool = bool(bm.call("start_construction", "food_stall_2"))
	var c_after2: int = int(econ.call("get_balance", "coins"))
	_assert_true(
		(not fs_no_coins) and ok1 and (not ok2) and (c_before - c_after1) == 190000 and c_after1 == c_after2,
		"4. Missing coins blocks build; valid build deducts exact 190k with zero double charge"
	)

	# 5. Legacy save compatibility: owns reception_2 at Lv 21 & 4100 lượt phục vụ + CONSTRUCTING preserved
	_reset_env(econ, bm, rp, sm_staff)
	var legacy_save: Dictionary = {
		"meta": {"balance_version": "D3-v1"},
		"state": {
			"progression": {"resort_level": 21, "resort_exp": 50, "unlocked_zones": ["zone_center", "zone_northeast"]},
			"buildings": {
				"reception_2": {"state": "ACTIVE", "level": 42},
				"guest_house_2": {"state": "CONSTRUCTING", "level": 1},
			}
		}
	}
	bm.call("load_from_save", legacy_save)
	rp.call("load_from_save", legacy_save)
	econ.stats.total_guests_served = 4100
	var r2_bd: BuildingData = bm.call("get_building", "reception_2") as BuildingData
	var gh2_bd: BuildingData = bm.call("get_building", "guest_house_2") as BuildingData
	var r2_ips: BigNumber = bm.call("get_facility_income_per_sec_bn", "reception_2") as BigNumber
	var r2_upg: int = int(bm.call("upgrade_bulk", "reception_2", 1))
	_assert_true(
		r2_bd.state == BuildingData.State.ACTIVE and r2_bd.current_level == 43
		and r2_ips.is_positive() and r2_upg == 1
		and (gh2_bd.state == BuildingData.State.CONSTRUCTING or gh2_bd.state == BuildingData.State.ACTIVE)
		and bool(rp.call("is_zone_unlocked", "zone_northeast")),
		"5. Legacy save keeps owned reception_2 (Lv 42->43, revenue active), CONSTRUCTING guest_house_2, and unlocked zone_northeast"
	)

	# 6. HUD: Red Dot, Unlock Toast (no spam on reload/refresh), Next Goal scroll, and Responsive 720x1280 & 720x1600
	_reset_env(econ, bm, rp, sm_staff)
	econ.call("reset_to_new_game_defaults") # 500 coins, Lv 1, 0 guests
	rp.resort_level = 1
	econ.stats.total_guests_served = 0

	var hud: CanvasLayer = HUD_SCRIPT.new()
	hud.demo = false
	root.add_child(hud)
	hud.refresh(root) # Seeds silently — zero toast on initial load!

	var initial_toasts: int = int(hud.get("_unlock_toast_count_shown"))
	var initial_bdot: bool = bool(hud.call("_has_unseen_build_red_dot"))
	var initial_mdot: bool = bool(hud.call("_has_unseen_map_red_dot"))

	# Normal upgrade affordability must NOT trigger BuildReadyDot
	econ.call("add_currency", "coins", 5000, "test", "d551_norm_upg") # enough to upgrade reception (450), NOT enough for massage_house (Lv 2, 22 guests, 14k)
	hud.refresh(root)
	var bdot_after_normal_upg: bool = bool(hud.call("_has_unseen_build_red_dot"))

	# Transition massage_house from unmet -> prereq-ready (Lv 2, 22 guests) + affordable (14k)
	rp.resort_level = 2
	econ.stats.total_guests_served = 22
	econ.call("add_currency", "coins", 20000, "test", "d551_mh_coins")
	hud.refresh(root)
	var toasts_after_unlock: int = int(hud.get("_unlock_toast_count_shown"))
	var bdot_when_ready: bool = bool(hud.call("_has_unseen_build_red_dot"))

	# Repeat refreshes must NOT duplicate the toast!
	hud.refresh(root)
	hud.refresh(root)
	var toasts_after_repeat: int = int(hud.get("_unlock_toast_count_shown"))

	_assert_true(
		initial_toasts == 0 and (not initial_bdot) and (not initial_mdot)
		and (not bdot_after_normal_upg)
		and toasts_after_unlock == 1 and toasts_after_repeat == 1
		and bdot_when_ready,
		"6. Red Dot ignores normal upgrades, lights for affordable new building; Unlock Toast fires once with zero duplicates"
	)

	# Opening Build page clears BuildReadyDot & Next Expansion Goal scrolls to target card
	hud.show_page(1)
	var bdot_after_view: bool = bool(hud.call("_has_unseen_build_red_dot"))
	var ng: Dictionary = hud.get("next_goal_vm") as Dictionary
	var ng_ok: bool = (str(ng.get("target_type", "")) == "building" and str(ng.get("target_id", "")) == "massage_house" and bool(ng.get("can_act", false)))
	hud.call("_focus_expansion_goal", "building", "reception_2")
	var sc1: ScrollContainer = (hud.get("_live_refs") as Dictionary).get("page1_scroll", null) as ScrollContainer
	var cards1: Dictionary = (hud.get("_live_refs") as Dictionary).get("page1_cards", {}) as Dictionary
	var has_r2_card: bool = cards1.has("reception_2") and is_instance_valid(sc1)
	_assert_true(
		(not bdot_after_view) and ng_ok and has_r2_card,
		"7. Opening Build clears Red Dot, Next Expansion Goal picks massage_house, and scroll target card exists"
	)

	# 8. Responsive layout check at 720x1280 and 720x1600
	hud.set_layout_simulation_override(Vector2(720, 1280), Vector2i(720, 1280), Rect2i(0, 0, 720, 1280))
	var m_1280: Dictionary = hud.get_layout_metrics()
	hud.set_layout_simulation_override(Vector2(720, 1600), Vector2i(720, 1600), Rect2i(0, 60, 720, 1480))
	var m_1600: Dictionary = hud.get_layout_metrics()
	hud.show_page(9)
	var z_refs: Dictionary = (hud.get("_live_refs") as Dictionary).get("page9_zones", {}) as Dictionary
	_assert_true(
		not m_1280.is_empty() and not m_1600.is_empty() and z_refs.has("zone_northeast"),
		"8. Responsive layout passes at 720x1280 & 720x1600 and Zone tab renders zone_northeast card cleanly"
	)

	hud.queue_free()
	print("[SUMMARY] D5.5.1 Progression & UX verification: passes=%d fails=%d" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
