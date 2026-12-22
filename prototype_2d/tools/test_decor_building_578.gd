extends SceneTree

const YumoriWorld2D := preload("res://prototype_2d/scripts/world_2d.gd")
const GuestActor2D := preload("res://prototype_2d/scripts/guest_actor_2d.gd")
const DecorManager2D := preload("res://prototype_2d/scripts/decor_manager_2d.gd")
const ResortPaths := preload("res://prototype_2d/scripts/resort_paths.gd")
const IsoProjection2D := preload("res://prototype_2d/scripts/iso_projection_2d.gd")

const OUT_JSON := "D:/Project/yumori-2d/docs/d578_decor/d578_test_results.json"


func _initialize() -> void:
	call_deferred("_run")


var _scan_cursor: int = 0

func _find_valid_spots(dm: DecorManager2D, decor_id: String, count: int) -> Array[Vector3]:
	var found: Array[Vector3] = []
	var candidates: Array[Vector2] = []
	for uy in range(-30, 34, 3):
		for ux in range(-22, 22, 3):
			candidates.append(Vector2(float(ux), float(uy)))
	var n := candidates.size()
	for k in range(n):
		var idx := (_scan_cursor + k) % n
		var wp := dm.layout.ground(candidates[idx])
		var r := dm.validate_placement(decor_id, wp, "", false)
		if bool(r.get("valid", false)):
			var r2 := dm.validate_placement(decor_id, wp, "", true)
			if bool(r2.get("valid", false)):
				var snapped: Vector3 = r2["snapped_pos"] as Vector3
				var too_close := false
				for prev: Vector3 in found:
					if Vector2(prev.x - snapped.x, prev.z - snapped.z).length() < 2.2:
						too_close = true
						break
				if not too_close:
					_scan_cursor = (idx + 1) % n
					found.append(snapped)
					if found.size() >= count:
						return found
	return found


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_JSON.get_base_dir())
	var gm := root.get_node_or_null("GameManager")
	if gm != null and not gm.is_initialized:
		gm.initialize_app()
	var bench := root.get_node_or_null("MeasureAB")
	if bench != null and bench.has_method("apply_pre_world_fixture"):
		bench.call("apply_pre_world_fixture")

	# Ensure clean save state for decor & building test (idempotent across repeat runs)
	var save_mgr := root.get_node_or_null("SaveManager")
	if save_mgr != null and save_mgr.has_method("get_data"):
		var st: Dictionary = (save_mgr.call("get_data") as Dictionary).get("state", {}) as Dictionary
		st["decor"] = []
		st["decor_inventory"] = []
		save_mgr.call("set_section", "state", st)
	var bmgr_init := root.get_node_or_null("BuildingManager")
	if bmgr_init != null and bmgr_init.has_method("get_building"):
		bmgr_init.set("_tx_seq", int(Time.get_ticks_usec() % 100000) + 100)
		var bd_fs2 = bmgr_init.call("get_building", "food_stall_2")
		if bd_fs2 != null:
			bd_fs2.state = BuildingData.State.AVAILABLE

	# Unlock all zones so we have ample space for 50 decor stress test
	var rp := root.get_node_or_null("ResortProgressionManager")
	if rp != null and rp.has_method("unlock_zone"):
		for z in ["zone_center", "zone_south", "zone_southwest", "zone_southeast", "zone_east", "zone_west", "zone_northeast", "zone_northwest"]:
			rp.call("unlock_zone", z)

	var packed: PackedScene = load("res://prototype_2d/scenes/world_2d.tscn") as PackedScene
	var world: YumoriWorld2D = packed.instantiate() as YumoriWorld2D
	GuestActor2D.audit_violations = true
	root.add_child(world)
	for _i in range(4):
		await process_frame

	var dm: DecorManager2D = world.decor_manager
	var failures: Array[String] = []
	var results := {}

	# ------------------------------------------------------------------
	# 1. Place 20 valid Decor items (real preview -> confirm -> visual node)
	# ------------------------------------------------------------------
	print("STEP 1: place 20")
	var sample_ids: Array[String] = ["bonsai", "stone_lantern", "tanuki", "hydrangea", "parasol", "bench", "tea_table", "picnic", "sakura", "maple"]
	var placed_20: Array[String] = []
	for i in range(20):
		var did := sample_ids[i % sample_ids.size()]
		var stock_iid := dm.grant_inventory_copy(did, "t20_%d" % i)
		var inv_before := dm.get_recalled_inventory().size()
		var spots := _find_valid_spots(dm, did, 1)
		if spots.is_empty():
			failures.append("place20_no_spot_%d_%s" % [i, did])
			break
		if not dm.start_placement_preview(did, "", stock_iid):
			failures.append("place20_preview_fail_%d" % i)
			break
		var val := dm.update_preview_world_pos(spots[0])
		if not bool(val.get("valid", false)):
			failures.append("place20_validate_fail_%d" % i)
			dm.cancel_preview()
			break
		var iid := dm.confirm_preview_at(spots[0])
		if iid.is_empty() or not dm._placed_nodes.has(iid) or not is_instance_valid(dm._placed_nodes[iid]):
			failures.append("place20_confirm_fail_%d" % i)
			break
		if dm.get_recalled_inventory().size() != inv_before - 1:
			failures.append("place20_inv_decrement_%d" % i)
			break
		placed_20.append(iid)
	results["placed_20"] = {"count": placed_20.size(), "visual_nodes": dm._placed_nodes.size()}
	if placed_20.size() != 20:
		failures.append("placed_20_incomplete")

	# ------------------------------------------------------------------
	# 2. Place 5 identical copies ("bonsai"), move each, recall exact instances
	# ------------------------------------------------------------------
	print("STEP 2: same 5, placed_20=", placed_20.size())
	var same5_iids: Array[String] = []
	for i in range(5):
		var stock_iid := dm.grant_inventory_copy("bonsai", "same5_%d" % i)
		var spots := _find_valid_spots(dm, "bonsai", 1)
		if spots.is_empty():
			failures.append("same5_no_spot_%d" % i)
			break
		dm.start_placement_preview("bonsai", "", stock_iid)
		dm.update_preview_world_pos(spots[0])
		var iid := dm.confirm_preview_at(spots[0])
		if not iid.is_empty():
			same5_iids.append(iid)
	var unique_set := {}
	for iid in same5_iids:
		unique_set[iid] = true
	if unique_set.size() != 5:
		failures.append("same5_not_unique")

	# Move each of the 5 instances + flip
	var moved_ok := 0
	for i in range(same5_iids.size()):
		var iid := same5_iids[i]
		var old_pos: Array = (dm.records[iid]["position"] as Array).duplicate()
		var spots := _find_valid_spots(dm, "bonsai", 1)
		if spots.is_empty():
			continue
		if dm.start_placement_preview("bonsai", iid):
			dm.flip = true
			dm.update_preview_world_pos(spots[0])
			var moved_iid := dm.confirm_preview_at(spots[0])
			if moved_iid == iid and bool(dm.records[iid].get("flip", false)) and dm.records[iid]["position"] != old_pos:
				moved_ok += 1
	if moved_ok != 5:
		failures.append("same5_move_failed")

	# Recall 3 specific instances (indices 0, 2, 4); verify 1 and 3 remain placed and zero duplicates!
	var inv_pre_recall := dm.get_recalled_inventory().size()
	var recalled_ok := true
	for idx in [0, 2, 4]:
		if not dm.recall_decor(same5_iids[idx]):
			recalled_ok = false
	if not recalled_ok or dm.records.has(same5_iids[0]) or dm.records.has(same5_iids[2]) or dm.records.has(same5_iids[4]):
		failures.append("same5_recall_mismatch")
	if not dm.records.has(same5_iids[1]) or not dm.records.has(same5_iids[3]):
		failures.append("same5_wrong_instance_deleted")
	if dm.get_recalled_inventory().size() != inv_pre_recall + 3:
		failures.append("same5_recall_inventory_dup")
	results["same_5_lifecycle"] = {"placed": same5_iids.size(), "moved": moved_ok, "recalled_exact": recalled_ok}

	# ------------------------------------------------------------------
	# 3. Cancel mid-placement & mid-edit (no item loss, original restored)
	# ------------------------------------------------------------------
	print("STEP 3: cancel")
	var inv_before_cancel := dm.get_recalled_inventory().size()
	var placed_before_cancel := dm.records.size()
	var cancel_stock := dm.grant_inventory_copy("tanuki", "cancel_test")
	dm.start_placement_preview("tanuki", "", cancel_stock)
	dm.cancel_preview()
	var cancel_ok := (not dm.is_preview_active()) and (dm.get_recalled_inventory().size() == inv_before_cancel + 1) and (dm.records.size() == placed_before_cancel)
	# Also test canceling move of existing instance
	var keep_iid := same5_iids[1]
	dm.start_placement_preview("bonsai", keep_iid)
	dm.cancel_preview()
	if not is_instance_valid(dm._placed_nodes[keep_iid]) or not (dm._placed_nodes[keep_iid] as Node2D).visible:
		cancel_ok = false
	if not cancel_ok:
		failures.append("cancel_preview_failed")
	results["cancel_safe"] = cancel_ok

	# ------------------------------------------------------------------
	# 4. Invalid placements: bridge, river, building, koi pond, standing animal, blocking route
	# ------------------------------------------------------------------
	print("STEP 4: invalid checks")
	var invalid_checks := {}
	var br0 := world.get_bridges()[0]
	invalid_checks["on_bridge"] = not bool(dm.validate_placement("bench", br0.local_xz_to_world(0.0, 0.0), "", true).get("valid", true))
	var rv_seg: Dictionary = world._river_segments[2]
	var rv_a: Vector2 = rv_seg["a"] as Vector2
	invalid_checks["in_river"] = not bool(dm.validate_placement("bench", Vector3(rv_a.x, 0.0, rv_a.y), "", true).get("valid", true))
	var rec_pos := IsoProjection2D._to_v3(world._facilities["reception"]["pos"])
	invalid_checks["on_building"] = not bool(dm.validate_placement("bench", rec_pos, "", true).get("valid", true))
	var koi_wp := ResortPaths.world(dm._koi_uv)
	invalid_checks["on_koi_pond"] = not bool(dm.validate_placement("bench", koi_wp, "", true).get("valid", true))
	var g0_pos: Vector3 = world.get_guests()[0].world_pos
	invalid_checks["on_animal"] = not bool(dm.validate_placement("bench", g0_pos, "", true).get("valid", true))
	# Check blocking route at entrance gate / bridge approach
	var ent_pos := world.paths.entrance_pos
	invalid_checks["block_entrance"] = not bool(dm.validate_placement("torii", ent_pos, "", true).get("valid", true))
	# Direct connectivity check: blocking reception entry disconnects reception from entrance
	var rec_entry_uv := ResortPaths.uv(world.paths.entries["reception"])
	invalid_checks["connectivity_guard"] = not world.paths.can_block_without_disconnecting(rec_entry_uv, Vector2(2.0, 2.0))

	for k: String in invalid_checks.keys():
		if not bool(invalid_checks[k]):
			failures.append("invalid_allowed_" + k)
	results["invalid_rejections"] = invalid_checks

	# ------------------------------------------------------------------
	# 5. Dynamic Building Placement + Preview + Single Deduction + Staff Sprite
	# ------------------------------------------------------------------
	print("STEP 5: building placement")
	var econ := root.get_node_or_null("EconomyManager")
	var bmgr := root.get_node_or_null("BuildingManager")
	if econ != null and econ.has_method("add_currency_bn"):
		econ.call("add_currency_bn", "coins", BigNumber.from_int(50000000), "test_578_seed", "tx_seed_578_%d" % Time.get_ticks_usec())
	if rp != null and "resort_level" in rp:
		rp.resort_level = maxi(int(rp.resort_level), 20)
	if econ != null and "stats" in econ and econ.stats != null:
		econ.stats.total_guests_served = maxi(int(econ.stats.total_guests_served), 1500)
	var prev_shown := world.show_building_preview("food_stall_2")
	var prev_count := world._building_preview_nodes.size()
	var coins_before: float = float(econ.call("get_balance", "coins")) if econ != null else 0.0
	var built_ok := false
	if bmgr != null and bmgr.has_method("start_construction"):
		built_ok = bool(bmgr.call("start_construction", "food_stall_2"))
		# Second call must NOT build or deduct again!
		var second_try := bool(bmgr.call("start_construction", "food_stall_2"))
		if second_try:
			failures.append("building_double_construct")
	var coins_after: float = float(econ.call("get_balance", "coins")) if econ != null else 0.0
	var built_nodes_cnt: int = (world._facility_built_nodes.get("food_stall_2", []) as Array).size()
	var fac_registered: bool = world.facility_registry != null and world.facility_registry.is_facility_operational("food_stall_2")
	if not prev_shown or prev_count <= 0:
		failures.append("building_preview_failed")
	if not built_ok or built_nodes_cnt <= 0 or not fac_registered or coins_after >= coins_before:
		failures.append("building_construct_failed")
	results["building_placement"] = {
		"preview_nodes": prev_count,
		"constructed": built_ok,
		"built_sprites_and_staff": built_nodes_cnt,
		"registered_operational": fac_registered,
		"coins_deducted_once": coins_after < coins_before,
	}

	# ------------------------------------------------------------------
	# 6. Bath animation mapping ("soak" -> "bath") while keeping _bath_booking() == true
	# ------------------------------------------------------------------
	var g_bath: GuestActor2D = world.get_guests()[0]
	g_bath._target_facility_id = "main_onsen"
	g_bath._target_slot_anim = "soak"
	g_bath._play_anim("soak")
	var bath_anim_ok: bool = g_bath._bath_booking() and g_bath.anim_sprite.animation == &"bath"
	if not bath_anim_ok:
		failures.append("bath_anim_mapping_failed")
	results["bath_anim_mapping"] = {
		"slot_anim": "soak",
		"played_anim": String(g_bath.anim_sprite.animation),
		"bath_booking_preserved": g_bath._bath_booking(),
	}

	# ------------------------------------------------------------------
	# 7. Save & Load Persistence across full World2D restart (no dupes / no double charge)
	# ------------------------------------------------------------------
	print("STEP 7: save/load restart")
	var saved_placed_count := dm.records.size()
	var saved_inv_count := dm.get_recalled_inventory().size()
	var saved_sample_iid := keep_iid
	var saved_sample_pos: Array = (dm.records[saved_sample_iid]["position"] as Array).duplicate()
	var saved_sample_flip := bool(dm.records[saved_sample_iid].get("flip", false))
	var coins_before_reload: float = float(econ.call("get_balance", "coins")) if econ != null else 0.0

	world.queue_free()
	await process_frame
	await process_frame

	var world2: YumoriWorld2D = packed.instantiate() as YumoriWorld2D
	root.add_child(world2)
	for _i in range(4):
		await process_frame

	var dm2: DecorManager2D = world2.decor_manager
	var reload_ok: bool = (
		dm2.records.size() == saved_placed_count
		and dm2.get_recalled_inventory().size() == saved_inv_count
		and dm2.records.has(saved_sample_iid)
		and dm2.records[saved_sample_iid]["position"] == saved_sample_pos
		and bool(dm2.records[saved_sample_iid].get("flip", false)) == saved_sample_flip
		and dm2._placed_nodes.size() == saved_placed_count
		and bool((world2._facilities["food_stall_2"] as Dictionary).get("built_visible", false))
	)
	var coins_after_reload: float = float(econ.call("get_balance", "coins")) if econ != null else 0.0
	if absf(coins_after_reload - coins_before_reload) > 1.0:
		reload_ok = false
		failures.append("reload_coins_changed")
	if not reload_ok:
		failures.append("save_load_restart_mismatch")
	results["save_load_restart"] = {
		"expected_placed": saved_placed_count,
		"restored_placed": dm2.records.size(),
		"expected_inv": saved_inv_count,
		"restored_inv": dm2.get_recalled_inventory().size(),
		"building_restored": bool((world2._facilities["food_stall_2"] as Dictionary).get("built_visible", false)),
		"ok": reload_ok,
	}

	# ------------------------------------------------------------------
	# 8. Stress Test: 30 animals + 50 placed Decor (120s sim @ 0.05s = 2400 ticks)
	# ------------------------------------------------------------------
	print("STEP 8: stress 30+50")
	var need_more := 50 - dm2.records.size()
	for i in range(maxi(0, need_more)):
		var did := sample_ids[i % sample_ids.size()]
		var sk := dm2.grant_inventory_copy(did, "stress_%d" % i)
		var spots := _find_valid_spots(dm2, did, 1)
		if spots.is_empty():
			break
		dm2.start_placement_preview(did, "", sk)
		dm2.update_preview_world_pos(spots[0])
		dm2.confirm_preview_at(spots[0])
	world2.set_guest_count(30, 578)
	var pen := 0
	var riv := 0
	var tel := 0
	var stuck := 0
	var srv := 0
	var br_x := 0
	for _t in range(2400):
		world2.spatial_hash.clear()
		for g: GuestActor2D in world2.get_guests():
			world2.spatial_hash.insert(g, g.world_pos)
		for b in world2.get_bridges():
			b.tick(0.05)
		for g: GuestActor2D in world2.get_guests():
			g.tick(0.05)
		if world2.facility_registry != null:
			world2.facility_registry.tick_scheduler(0.05)
	for g: GuestActor2D in world2.get_guests():
		pen += g.obstacle_penetrations
		riv += g.river_violations
		tel += g.teleport_events
		stuck += g.stuck_events
		srv += g.completed_services
		br_x += g.crossings_completed
	if dm2.records.size() < 50:
		failures.append("stress_under_50_decor")
	if pen > 0 or riv > 0 or tel > 0 or world2.duplicate_rewards > 0:
		failures.append("stress_30_50_violations")
	results["stress_30_guests_50_decor"] = {
		"decor_placed": dm2.records.size(),
		"guests": world2.get_active_guest_count(),
		"completed_services": srv,
		"completed_bridge_crossings": br_x,
		"obstacle_penetrations": pen,
		"river_violations": riv,
		"teleport_events": tel,
		"stuck_events": stuck,
		"duplicate_rewards": world2.duplicate_rewards,
	}

	var report := {
		"passed": failures.is_empty(),
		"failures": failures,
		"tests": results,
	}
	var f := FileAccess.open(OUT_JSON, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()

	print("TEST_578_DONE passed=%s failures=%s" % [str(failures.is_empty()), str(failures)])
	for k: String in results.keys():
		print("  ", k, ": ", JSON.stringify(results[k]))
	if not failures.is_empty():
		push_error("TEST_578_FAILED: " + ", ".join(failures))
		quit(1)
		return
	quit(0)
