extends SceneTree

## Comprehensive Verification Suite for Yumori A2:
##  1. Complete Facility Visuals (Riverside Ramen #2, Village Souvenirs #1, Shrine Charms #2, Koi Garden Tea #2, Forest Spa #2)
##  2. Representative Facility Icons (0 basket/yuzu primary icons)
##  3. Fine-tuned Bamboo Tub Bathing Alignment (all 3 tubs x all 7 species)
##  4. Persistent Smart Quick Upgrade Bar (cheapest facility, x1/x10/x100/x1000 tiers, exact BigNumber cost == deducted,
##     target rotation, stale-quote safety, beyond-z suffixes & Lv. 500+, save/load, manual upgrade preservation)
##  5. Responsive Container Modal Layout across all 10 pages + Facility Card + Quick Upgrade Bar (0 overlap, full scroll height)
##  6. Relocated Village Exit, Immediate Guest Despawn, Progression-Aware Dynamic Guest Turnover & Balanced Facility Utilization.

var failures: Array[String] = []


func _initialize() -> void:
	run.call_deferred()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)
		push_error("[FAIL] " + msg)


func run() -> void:
	var save := root.get_node("SaveManager")
	var td := "user://saves/p2_qa_%d" % Time.get_ticks_usec()
	save.save_dir_path = td
	save.save_file_path = td + "/data.json"
	save.backup_file_path = td + "/data.bak"
	save.temp_file_path = td + "/data.tmp"

	var econ := root.get_node("EconomyManager")
	var bm := root.get_node("BuildingManager")
	var dsave: Dictionary = save.create_default_data()
	econ.load_from_save(dsave)
	bm.load_from_save(dsave)
	econ.add_currency_bn("coins", BigNumber.from_int(500000), "p2_seed", "p2_seed_1")

	var world: Node3D = load("res://scenes/a2/concept_a_slice.tscn").instantiate()
	world.set("populate_bath", false)
	var spawner: GuestSpawner3D = world.get_node("GuestSpawner3D") as GuestSpawner3D
	spawner.spawning_enabled = true
	spawner.initial_guest_count = 10
	root.add_child(world)
	for _i in range(6):
		await physics_frame

	# Unlock all listed facilities live
	for bid: String in ["food_stall_2", "tea_house_2", "souvenir_shop_2", "massage_house", "massage_house_2", "private_bath_2", "private_bath_3", "reception_2", "main_onsen_2"]:
		_assert(bm.start_construction(bid), "Failed to unlock " + bid)
	for _i in range(6):
		await physics_frame

	# --- 1. Complete Facility Visuals & Staff Verification ---
	var ramen2_vis: Node3D = world.get_node_or_null("Buildings/RamenStall2_A2/Visuals") as Node3D
	_assert(ramen2_vis != null and ramen2_vis.visible, "Riverside Ramen #2 Visuals missing/hidden")
	if ramen2_vis != null:
		_assert(ramen2_vis.get_node_or_null("ramen_floor") != null, "Riverside Ramen #2 missing wooden deck")
		_assert(ramen2_vis.get_node_or_null("ramen_back_wall_shelves") != null, "Riverside Ramen #2 missing back shelves")
		_assert(ramen2_vis.get_node_or_null("ramen_stove_hearth") != null, "Riverside Ramen #2 missing stove hearth")
		_assert(ramen2_vis.get_node_or_null("ramen_counter_front") != null, "Riverside Ramen #2 missing counter")
		_assert(ramen2_vis.get_node_or_null("FacilityStaff_cat") != null, "Riverside Ramen #2 missing Cat Chef")

	var souv1_vis: Node3D = world.get_node_or_null("Buildings/SouvenirShop_A2/Visuals") as Node3D
	_assert(souv1_vis != null and souv1_vis.visible, "Village Souvenirs #1 Visuals missing/hidden")
	if souv1_vis != null:
		_assert(souv1_vis.get_node_or_null("ramen_floor") != null, "Village Souvenirs #1 missing wooden deck")
		_assert(souv1_vis.get_node_or_null("shelves") != null, "Village Souvenirs #1 missing craft shelves")
		_assert(souv1_vis.get_node_or_null("ramen_counter_front") != null, "Village Souvenirs #1 missing shop counter")
		_assert(souv1_vis.get_node_or_null("FacilityStaff_tanuki") != null, "Village Souvenirs #1 missing Tanuki clerk")

	var shrine2_vis: Node3D = world.get_node_or_null("Buildings/SouvenirShop2_A2/Visuals") as Node3D
	_assert(shrine2_vis != null and shrine2_vis.visible, "Shrine Charms #2 Visuals missing/hidden")
	if shrine2_vis != null:
		_assert(shrine2_vis.get_node_or_null("shrine") != null, "Shrine Charms #2 must include shrine pavilion architecture (not a gate alone!)")
		_assert(shrine2_vis.get_node_or_null("shelves") != null, "Shrine Charms #2 missing charm shelves")
		_assert(shrine2_vis.get_node_or_null("notice_board") != null, "Shrine Charms #2 missing ema wish board")
		_assert(shrine2_vis.get_node_or_null("FacilityStaff_otter") != null, "Shrine Charms #2 missing Otter attendant")

	var tea2_vis: Node3D = world.get_node_or_null("Buildings/TeaGazebo2_A2/Visuals") as Node3D
	_assert(tea2_vis != null and tea2_vis.visible, "Koi Garden Tea #2 Visuals missing/hidden")
	if tea2_vis != null:
		_assert(tea2_vis.get_node_or_null("tea_pavilion_floor") != null, "Koi Garden Tea #2 missing wooden floor deck")
		_assert(tea2_vis.get_node_or_null("tea_kettle_hinged") != null, "Koi Garden Tea #2 missing kettle")
		_assert(tea2_vis.get_node_or_null("tea_tray") != null, "Koi Garden Tea #2 missing tea tray")
		_assert(tea2_vis.get_node_or_null("FacilityStaff_bear") != null, "Koi Garden Tea #2 missing Bear server")

	var spa2_vis: Node3D = world.get_node_or_null("Buildings/MassageHouse2_A2/Visuals") as Node3D
	_assert(spa2_vis != null and spa2_vis.visible and spa2_vis.get_node_or_null("ryokan") != null, "Forest Spa #2 must use distinct lodge architecture")

	# --- 2. Facility Icons Audit (0 basket/yuzu primary icons) ---
	var ui: CanvasLayer = world.get_node("YumoriUI") as CanvasLayer
	ui.call("refresh", root)
	for bd: BuildingData in bm.get_all_buildings():
		var thumb: Control = ui.call("_make_facility_thumb", bd.building_id, 76.0) as Control
		_assert(thumb != null and thumb.get_child_count() > 0, "Missing facility thumbnail for " + bd.building_id)
		var first_tr: TextureRect = thumb.get_child(0) as TextureRect if thumb != null and thumb.get_child_count() > 0 else null
		var tpath: String = first_tr.texture.resource_path if (first_tr != null and first_tr.texture != null) else ""
		_assert(not tpath.contains("basket.png"), "Facility %s primary icon must NOT be basket.png!" % bd.building_id)
		_assert(not tpath.contains("yuzu.png"), "Facility %s primary icon must NOT be yuzu.png!" % bd.building_id)
		if bd.building_id == "souvenir_shop_2":
			_assert(tpath.contains("shrine.png"), "Shrine Charms #2 must use shrine.png icon, got: " + tpath)
		if bd.building_id == "massage_house_2":
			_assert(tpath.contains("ryokan.png"), "Forest Spa #2 must use ryokan.png icon, got: " + tpath)
		thumb.free()

	# --- 3. Bamboo Tub Alignment Verification (all 3 tubs x all 7 species) ---
	for tub_bid: String in ["private_bath", "private_bath_2", "private_bath_3"]:
		var finfo: Dictionary = (world.get("_facility_nodes") as Dictionary).get(tub_bid, {})
		var vis: Node3D = finfo.get("built_vis", null) as Node3D
		_assert(vis != null, "Missing built_vis for " + tub_bid)
		for sp: String in ["capybara", "rabbit", "otter", "tanuki", "shiba", "cat", "bear"]:
			var wpos: Vector3 = world.call("get_tub_soak_world_position", tub_bid, sp) as Vector3
			var lpos: Vector3 = vis.to_local(wpos)
			var cerr: Dictionary = PrivateTubWaterGeometry.measure_screen_centering_error(vis, world.camera_rig.camera, wpos, sp, 0, false)
			_assert(float(cerr.get("err_x_pct", 100.0)) <= 5.0 and float(cerr.get("err_y_pct", 100.0)) <= 5.0, "%s %s visible-water centering error (%.2f%%, %.2f%%) > 5%%" % [tub_bid, sp, float(cerr.get("err_x_pct", 100.0)), float(cerr.get("err_y_pct", 100.0))])
			_assert(lpos.z > -0.15 and lpos.z < 0.19, "%s %s z=%.2f not between Back(-0.16) and FrontRim(+0.20)" % [tub_bid, sp, lpos.z])

	# --- 4. Smart Quick Upgrade Engine & Extreme BigNumber Tests ---
	# Reset to clean starter save to verify exact cheapest selection & tier math
	var clean_save: Dictionary = save.create_default_data()
	econ.load_from_save(clean_save)
	bm.load_from_save(clean_save)
	# Starter coins = 500 -> cheapest is reception (base 60). Check tier math:
	# 10 levels of reception from Lv.1 costs sum_{k=0..9} 60*1.08^k = 60*(1.08^10-1)/0.08 = 869.19 -> unaffordable with 500!
	# So at 500 coins, Smart Quick Upgrade must select reception x1 (cost 60)!
	var q0: Dictionary = bm.get_quick_upgrade_quote()
	_assert(bool(q0.get("valid", false)), "Quick upgrade quote must be valid")
	_assert(str(q0.get("building_id", "")) == "reception", "Cheapest starter facility must be reception, got: " + str(q0.get("building_id", "")))
	_assert(int(q0.get("count", 0)) == 1 and bool(q0.get("can_afford", false)), "With 500 coins reception must quote x1 affordable")

	# With 50,000 coins: x10 costs ~869 (affordable), x100 costs ~1,648,574 (unaffordable) -> must pick x10!
	econ.add_currency_bn("coins", BigNumber.from_int(49500), "qu_t1", "qu_t1")
	_assert(bm.get_quick_upgrade_quote().count == 1, "Extra coins must not change batch")
	bm.quick_batch = 10
	var q1: Dictionary = bm.get_quick_upgrade_quote()
	_assert(str(q1.get("building_id", "")) == "reception" and int(q1.get("count", 0)) == 10, "With 50k coins must pick reception x10, got %s x%d" % [str(q1.get("building_id", "")), int(q1.get("count", 0))])

	# Execute Quick Upgrade and verify EXACT deducted amount == displayed cost AND target rotates to next cheapest (tea_house = 100 < reception Lv.11 = 129)!
	var bal_before: BigNumber = econ.get_balance_bn("coins").clone()
	var expected_cost: BigNumber = (q1["cost_bn"] as BigNumber).clone()
	var res1: Dictionary = bm.execute_quick_upgrade(str(q1["building_id"]), int(q1["count"]), str(q1["quote_signature"]))
	_assert(bool(res1.get("ok", false)) and int(res1.get("added", 0)) == 10, "Quick upgrade x10 execution failed")
	var bal_after: BigNumber = econ.get_balance_bn("coins").clone()
	var deducted: BigNumber = bal_before.sub(bal_after)
	_assert(deducted.eq(expected_cost), "Deducted cost %s != quoted cost %s!" % [deducted.format(), expected_cost.format()])
	var q2: Dictionary = res1.get("next_quote", {}) as Dictionary
	_assert(str(q2.get("building_id", "")) == "tea_house", "After reception Lv.11 (129), cheapest must rotate to tea_house (100), got: " + str(q2.get("building_id", "")))

	# Stale quote guard: passing old q1 signature must NOT buy silently!
	var stale_res: Dictionary = bm.execute_quick_upgrade(str(q1["building_id"]), int(q1["count"]), str(q1["quote_signature"]))
	_assert(not bool(stale_res.get("ok", true)) and bool(stale_res.get("stale", false)), "Stale quote must be rejected without purchasing!")

	# Unaffordable x1 state: drain coins to 1 -> must still display cheapest with can_afford = false
	econ.spend_currency_bn("coins", econ.get_balance_bn("coins").sub_clamped_zero(BigNumber.from_int(1)), "drain", "drain_1")
	_assert(bm.get_quick_upgrade_quote().count == 10, "Insufficient funds must not change batch")
	bm.quick_batch = 1
	var q_poor: Dictionary = bm.get_quick_upgrade_quote()
	_assert(bool(q_poor.get("valid", false)) and int(q_poor.get("count", 0)) == 1 and not bool(q_poor.get("can_afford", true)), "Unaffordable quote must show x1 disabled")

	# Extreme scale beyond 'z' (1e100 = 100.0af+) -> x1000 tier & high levels Lv. 1001+!
	econ.add_currency_bn("coins", BigNumber.new(1.0, 100), "qu_mega", "qu_mega_1")
	bm.quick_batch = 1000
	var q_mega: Dictionary = bm.get_quick_upgrade_quote()
	_assert(int(q_mega.get("count", 0)) == 1000 and bool(q_mega.get("can_afford", false)), "With 1e100 coins must select x1000 tier, got x%d" % int(q_mega.get("count", 0)))
	var mega_exec: Dictionary = bm.execute_quick_upgrade(str(q_mega["building_id"]), 1000, str(q_mega["quote_signature"]))
	_assert(bool(mega_exec.get("ok", false)) and int(mega_exec.get("new_level", 0)) >= 1001, "x1000 beyond-z quick upgrade failed!")
	print("QUICK_UPGRADE_MEGA bid=%s new_lvl=%d spent=%s" % [str(mega_exec["building_id"]), int(mega_exec["new_level"]), str(mega_exec["spent_str"])])

	# Manual upgrade preservation still works cleanly
	var manual_added: int = bm.upgrade_bulk("food_stall", "x10")
	_assert(manual_added == 10, "Manual bulk x10 upgrade failed")

	# --- 5. Modal Layout & Quick Upgrade Non-Overlap Validation (all 10 pages + Facility Card) ---
	ui.call("refresh", root)
	await process_frame
	var qbar: Control = ui.canvas.get_node_or_null("QuickUpgradeBar") as Control
	_assert(qbar != null and qbar.visible, "Persistent QuickUpgradeBar must be visible during gameplay")
	if qbar != null:
		_assert(qbar.position.y + qbar.size.y <= 1110.0, "QuickUpgradeBar (bottom=%.1f) overlaps Bottom Nav Bar (1112)!" % (qbar.position.y + qbar.size.y))

	for p_idx: int in range(10):
		ui.call("show_page", p_idx)
		await process_frame
		var mroot: Control = ui.canvas.get_node_or_null("ModalRoot") as Control
		_assert(mroot != null, "ModalRoot missing on page %d" % p_idx)
		if mroot != null:
			var close_b: Button = mroot.find_child("ModalCloseButton", true, false) as Button
			var sc: ScrollContainer = mroot.find_child("PageScroll", true, false) as ScrollContainer
			_assert(close_b != null and close_b.visible, "Dedicated ModalCloseButton missing on page %d" % p_idx)
			_assert(sc != null, "PageScroll missing on page %d" % p_idx)
			if close_b != null and sc != null:
				var cr: Rect2 = close_b.get_global_rect()
				var sr: Rect2 = sc.get_global_rect()
				_assert(not cr.intersects(sr), "Page %d ModalCloseButton %s overlaps PageScroll %s!" % [p_idx, str(cr), str(sr)])
				if p_idx == 1:
					var tabs: Control = mroot.find_child("BuildSubtabs", true, false) as Control
					var bbar: Control = mroot.find_child("BulkModeBar", true, false) as Control
					if tabs != null:
						_assert(not cr.intersects(tabs.get_global_rect()), "Page 1 ModalCloseButton overlaps BuildSubtabs!")
					if bbar != null:
						_assert(not cr.intersects(bbar.get_global_rect()), "Page 1 ModalCloseButton overlaps BulkModeBar!")
					_assert(sc.size.y >= 650.0, "Page 1 ScrollContainer too short (%.1fpx) — wasted modal space!" % sc.size.y)
	ui.call("show_page", -1)
	await process_frame

	# --- 6. Progression-Aware Guest Demand Tiers + Relocated Exit + Immediate Despawn Simulation ---
	var low_d: Dictionary = spawner.apply_progression_demand(6, 12, 8, 0.2, 0.0, 1.0)
	var med_d: Dictionary = spawner.apply_progression_demand(12, 24, 60, 0.3, 0.0, 1.0)
	var adv_d: Dictionary = spawner.apply_progression_demand(17, 36, 5000, 0.3, 0.0, 1.0)
	_assert(int(low_d["target_budget"]) < int(med_d["target_budget"]), "Medium progression must raise guest budget over low")
	_assert(int(med_d["target_budget"]) <= int(adv_d["target_budget"]), "Advanced progression must sustain/raise demand")
	_assert(int(adv_d["target_budget"]) <= spawner.dynamic_guest_hard_cap, "Guest budget must respect sustainable hard cap even at Lv. 5000+")
	print("DEMAND_TIERS low=%d(%.2fs) med=%d(%.2fs) adv=%d(%.2fs) cap=%d" % [
		int(low_d["target_budget"]), float(low_d["min_interval"]),
		int(med_d["target_budget"]), float(med_d["min_interval"]),
		int(adv_d["target_budget"]), float(adv_d["min_interval"]),
		spawner.dynamic_guest_hard_cap
	])

	# Verify relocated Exit_A1 is reachable on NavMesh and far clear of WaterfallRocks
	var exit_pt: InterestPoint3D = world.get_node("InterestPoints/Exit_A1") as InterestPoint3D
	var wf_world: Vector3 = world.call("_uv_to_world", 6.25, -8.55, 0.0) as Vector3
	var dist_exit_wf: float = Vector2(exit_pt.global_position.x - wf_world.x, exit_pt.global_position.z - wf_world.z).length()
	_assert(dist_exit_wf > 12.0, "Relocated Exit_A1 must be far clear of waterfall rocks (dist=%.2fm)" % dist_exit_wf)
	var nav_map: RID = world.get_world_3d().navigation_map
	var ex_path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, Vector3(9.2, 0.0, 10.0), exit_pt.global_position, true)
	_assert(ex_path.size() >= 2, "Exit_A1 must have a valid connected NavMesh route from Reception!")

	# Re-unlock all facilities & run a 60s (1440-frame) live turnover simulation checking departures & replacements!
	econ.load_from_save(dsave)
	bm.load_from_save(dsave)
	econ.add_currency_bn("coins", BigNumber.from_int(500000), "p2_sim_f", "p2_sim_f1")
	for bid: String in ["food_stall_2", "tea_house_2", "souvenir_shop_2", "massage_house", "massage_house_2", "private_bath_2", "private_bath_3", "reception_2", "main_onsen_2"]:
		bm.start_construction(bid)
	var departed_before: int = spawner.total_departed_count
	var spawned_before: int = spawner.total_spawned_count
	var unexpected_despawns: int = 0
	var legit_deps: Dictionary = {}
	var hooked_g: Dictionary = {}
	spawner.guest_left.connect(func(gid: String) -> void:
		if not legit_deps.has(gid):
			unexpected_despawns += 1
	)
	for _f: int in range(1440):
		await process_frame
		for gid: String in spawner.active_controllers.keys():
			var ctrl: AnimalBehaviorController3D = spawner.active_controllers[gid] as AnimalBehaviorController3D
			if ctrl != null and is_instance_valid(ctrl) and not hooked_g.has(gid):
				hooked_g[gid] = true
				ctrl.guest_departed.connect(func(x: String) -> void: legit_deps[x] = true)

	var departed_delta: int = spawner.total_departed_count - departed_before
	var spawned_delta: int = spawner.total_spawned_count - spawned_before
	var reg: FacilityRegistry3D = world.get("facility_registry") as FacilityRegistry3D
	var total_visits: int = 0
	var distinct_visited: int = 0
	for fid: String in reg.get_all_facility_ids():
		var f: Dictionary = reg.get_facility(fid)
		var cv: int = int(f.get("completed_visits", 0))
		total_visits += cv
		if cv > 0:
			distinct_visited += 1
	print("TURNOVER_SIM departed=%d replaced=%d active=%d/%d visits=%d distinct=%d unexpected_despawns=%d" % [
		departed_delta, spawned_delta, spawner.get_active_guest_count(), spawner.max_concurrent_guests,
		total_visits, distinct_visited, unexpected_despawns
	])
	_assert(unexpected_despawns == 0, "Detected %d unexpected nav-failure despawns!" % unexpected_despawns)
	_assert(departed_delta >= 1, "Expected guests to complete lifecycle and cleanly depart at Exit_A1")
	_assert(spawned_delta >= 1, "Expected replacement visitors to spawn promptly after departures")
	_assert(distinct_visited >= 8, "Expected broad balanced facility utilization (>=8 distinct facilities), got %d" % distinct_visited)

	if failures.is_empty():
		print("[PASS] test_quick_upgrade_and_completion: ALL CHECKS PASSED")
		quit(0)
	else:
		print("[FAIL] test_quick_upgrade_and_completion: %d failures" % failures.size())
		quit(1)
