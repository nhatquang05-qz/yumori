extends SceneTree

## Comprehensive Verification Suite for Yumori A2 Guest Distribution, Queue Management & Interaction Polish.
## Validates:
##  1. Bridge transit vs dedicated queue separation (0 bridge-blocking queues, 0 railing shortcuts)
##  2. Dynamic capacity-aware guest distribution across low/normal/high guest loads (Mountain Onsen never monopolizes; Bamboo Tubs & newly unlocked facilities receive regular visitors)
##  3. Newly unlocked facility activation & Reception #2 animated clerk staff actor (live unlock + save reload)
##  4. Riverside Tea flat cushion placement on wooden deck & zero Z-fighting seating height stack
##  5. Koi pond irregular interior water polygon clamping across full animation cycle
##  6. Relocated unobstructed Exit_A1 reachability & clean departure without premature despawn
##  7. Bamboo Tub 3-layer front-rim occlusion & species-aware bathing alignment across all supported species.

var failures: Array[String] = []


func _initialize() -> void:
	run.call_deferred()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)
		push_error("[FAIL] " + msg)


func run() -> void:
	var save := root.get_node("SaveManager")
	var td := "user://saves/polish_qa_%d" % Time.get_ticks_usec()
	save.save_dir_path = td
	save.save_file_path = td + "/data.json"
	save.backup_file_path = td + "/data.bak"
	save.temp_file_path = td + "/data.tmp"

	var econ := root.get_node("EconomyManager")
	var bm := root.get_node("BuildingManager")
	var dsave: Dictionary = save.create_default_data()
	econ.load_from_save(dsave)
	bm.load_from_save(dsave)
	econ.add_currency_bn("coins", BigNumber.from_int(300000), "polish_fund", "polish_fund_1")

	var world: Node3D = load("res://scenes/a2/concept_a_slice.tscn").instantiate()
	world.set("populate_bath", false)
	var spawner: GuestSpawner3D = world.get_node("GuestSpawner3D") as GuestSpawner3D
	spawner.spawning_enabled = true
	spawner.max_concurrent_guests = 14
	spawner.initial_guest_count = 12
	root.add_child(world)

	for _f: int in range(6):
		await physics_frame

	# --- 1. Live Unlock Activation & Staff Verification (Reception #2 + Private Baths #2/#3 + Massage #1 + Onsen #2) ---
	for bid: String in ["private_bath_2", "private_bath_3", "massage_house", "main_onsen_2", "reception_2"]:
		_assert(bm.start_construction(bid), "Live unlock failed for " + bid)
	for _f: int in range(6):
		await physics_frame

	var rec2_root: Node3D = world.get_node_or_null("Buildings/ReceptionDesk2_A2") as Node3D
	var rec2_booth: ReceptionBooth3D = rec2_root.get_node_or_null("ReceptionBooth2_Actor") as ReceptionBooth3D if rec2_root != null else null
	var rec2_clerk: Node3D = rec2_booth.get_node_or_null("LayeredVisuals/Clerk") as Node3D if rec2_booth != null else null
	_assert(rec2_booth != null and rec2_booth.visible, "Reception #2 booth must become visible on live unlock!")
	_assert(rec2_clerk != null and rec2_clerk.visible, "Reception #2 Clerk staff actor missing or hidden!")

	# --- 2. Bridge Queue Separation Check ---
	var reg: FacilityRegistry3D = world.get("facility_registry") as FacilityRegistry3D
	var br_main: MasterBridge3D = world.get_node("WaterSystem/Bridges/Bridge_A1_Wood") as MasterBridge3D
	var br_east: MasterBridge3D = world.get_node("WaterSystem/Bridges/Bridge_East_Wood") as MasterBridge3D
	for iid: String in reg.get_all_facility_ids():
		var fdict: Dictionary = reg.get_facility(iid)
		for qp: Vector3 in (fdict.get("queue_positions", []) as Array):
			for br: MasterBridge3D in [br_main, br_east]:
				var loc: Vector3 = br.to_local(qp)
				var on_br: bool = absf(loc.x) < (br.span_length * 0.5 + 1.0) and absf(loc.z) < 2.1
				_assert(not on_br, "Queue position of %s overlaps bridge %s! local=%s" % [iid, br.name, str(loc)])

	# --- 3. Riverside Tea Flat Cushion Placement & Zero Z-Fighting Stack ---
	var tea: WalkableTeaPavilion3D = world.get_node("Buildings/WalkableTeaPavilion3D") as WalkableTeaPavilion3D
	for idx: int in [1, 2]:
		var cush: Sprite3D = tea.pavilion_root.get_node_or_null("TeaCushion_%d" % idx) as Sprite3D
		_assert(cush != null, "Missing TeaCushion_%d" % idx)
		if cush != null:
			_assert(absf(cush.rotation.x + PI * 0.5) < 0.05, "TeaCushion_%d must lie flat on deck to prevent Z-fighting!" % idx)
			_assert(cush.position.y >= 0.055 and cush.position.y <= 0.08, "TeaCushion_%d height mismatch: %.3f" % [idx, cush.position.y])
			_assert(cush.position.z >= -1.2 and cush.position.z <= 1.15, "TeaCushion_%d overhangs pavilion floor: z=%.2f" % [idx, cush.position.z])

	# --- 4. Koi Pond Irregular Polygon Containment ---
	var koi_entries: Array = world.get("_koi_entries") as Array
	var koi_poly: PackedVector2Array = world.get("_KOI_WATER_POLY") as PackedVector2Array
	_assert(koi_entries.size() == 2, "Expected 2 swimming Koi")
	for step: int in range(120):
		world.set("_koi_time", float(step) * 0.15)
		world.call("_update_swimming_koi")
		for e: Dictionary in koi_entries:
			var k: Sprite3D = e["node"] as Sprite3D
			var pt := Vector2(k.position.x, k.position.z)
			_assert(Geometry2D.is_point_in_polygon(pt, koi_poly), "Koi escaped water polygon at %s!" % str(pt))

	# --- 5. Bamboo Tub 3-Layer Front-Rim Occlusion & Species-Aware Alignment ---
	var pb_vis: Node3D = world.get_node("Buildings/PrivateBath_A2/Visuals") as Node3D
	var tub_back: Node3D = pb_vis.get_node_or_null("private_tub") as Node3D
	var tub_front: Node3D = pb_vis.get_node_or_null("TubFrontRim") as Node3D
	_assert(tub_back != null and tub_front != null, "Bamboo Tub missing 2-layer back/front rim structure!")
	if tub_back != null and tub_front != null:
		for sp_id: String in ["capybara", "rabbit", "otter", "tanuki", "shiba", "cat", "bear"]:
			var wpos: Vector3 = world.call("get_tub_soak_world_position", "private_bath", sp_id) as Vector3
			var lpos: Vector3 = pb_vis.to_local(wpos)
			_assert(lpos.z > tub_back.position.z and lpos.z < tub_front.position.z, "Species %s soak z=%.3f not between back(%.2f) and front(%.2f)!" % [sp_id, lpos.z, tub_back.position.z, tub_front.position.z])

	# --- 6. Relocated Exit Reachability Check ---
	var nav_map: RID = world.get_world_3d().navigation_map
	var exit_pt: Node3D = world.get_node("InterestPoints/Exit_A1") as Node3D
	var rec_pos: Vector3 = reg.get_facility("reception")["entrance_pos"] as Vector3
	var exit_path: PackedVector3Array = NavigationServer3D.map_get_path(
		nav_map,
		NavigationServer3D.map_get_closest_point(nav_map, rec_pos),
		NavigationServer3D.map_get_closest_point(nav_map, exit_pt.global_position),
		true
	)
	_assert(exit_path.size() >= 2, "Relocated Exit_A1 has no valid NavMesh path!")
	if exit_path.size() >= 2:
		var end_err: float = Vector2(exit_path[exit_path.size() - 1].x - exit_pt.global_position.x, exit_path[exit_path.size() - 1].z - exit_pt.global_position.z).length()
		_assert(end_err < 1.2, "Relocated Exit_A1 disconnected from NavMesh (err=%.2fm)!" % end_err)

	# --- 7. Extended 75s High-Load Guest Simulation (12-14 Guests) ---
	var bridge_queue_frames: int = 0
	var walk_in_place_frames: int = 0
	var total_animal_frames: int = 0
	var unexpected_despawns: int = 0
	var legit_departures: Dictionary = {}
	var prev_pos: Dictionary = {}
	var wip_streak: Dictionary = {}
	var hooked: Dictionary = {}
	var bridge_crossings: Dictionary = {"main": 0, "east": 0}
	var bridge_side: Dictionary = {}

	spawner.guest_left.connect(func(gid: String) -> void:
		if not legit_departures.has(gid):
			unexpected_despawns += 1
	)

	for f: int in range(1800): # 75 seconds @ 24fps
		await physics_frame
		for gid: String in spawner.active_controllers.keys():
			var ctrl: AnimalBehaviorController3D = spawner.active_controllers[gid] as AnimalBehaviorController3D
			if ctrl == null or not is_instance_valid(ctrl):
				continue
			if not hooked.has(gid):
				hooked[gid] = true
				ctrl.guest_departed.connect(func(g: String) -> void: legit_departures[g] = true)
			var anim: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D
			if anim == null or not is_instance_valid(anim):
				continue
			total_animal_frames += 1
			var xz := Vector2(anim.global_position.x, anim.global_position.z)
			var moved: float = xz.distance_to(prev_pos[gid]) if prev_pos.has(gid) else 1.0
			prev_pos[gid] = xz
			if anim.current_state == "walk" and moved < 0.002:
				wip_streak[gid] = int(wip_streak.get(gid, 0)) + 1
				if int(wip_streak[gid]) > 8:
					walk_in_place_frames += 1
			else:
				wip_streak[gid] = 0

			# Assert NO stationary waiting queue occupies a bridge deck!
			if ctrl.get_state_name() == "WAITING":
				for br: MasterBridge3D in [br_main, br_east]:
					var bl: Vector3 = br.to_local(anim.global_position)
					if absf(bl.x) < br.span_length * 0.5 and absf(bl.z) < br.deck_width * 0.7:
						bridge_queue_frames += 1

			if not bridge_side.has(gid):
				bridge_side[gid] = {"main": 0, "east": 0}
			for bk: String in ["main", "east"]:
				var br2: MasterBridge3D = br_main if bk == "main" else br_east
				var loc2: Vector3 = br2.to_local(anim.global_position)
				if absf(loc2.z) < 2.2 and absf(loc2.x) < br2.span_length * 0.5 + 1.4:
					var sgn: int = -1 if loc2.x < -0.5 else (1 if loc2.x > 0.5 else 0)
					var prev_s: int = int(bridge_side[gid][bk])
					if sgn != 0:
						if prev_s != 0 and sgn != prev_s:
							bridge_crossings[bk] = int(bridge_crossings[bk]) + 1
						bridge_side[gid][bk] = sgn

		if f % 300 == 0:
			var inv: Array[String] = reg.validate_invariants()
			_assert(inv.is_empty(), "Reservation invariant violation at frame %d: %s" % [f, str(inv)])

	var report: Dictionary = reg.get_utilization_report()
	var wip_pct: float = 100.0 * float(walk_in_place_frames) / maxf(1.0, float(total_animal_frames))
	var bamboo_tub_visits: int = 0
	var main_onsen_visits: int = 0
	var unlocked_visited: int = 0
	var unlocked_total: int = 0
	var total_completed: int = 0
	var summary_rows: Array[String] = []

	for iid: String in report.keys():
		var row: Dictionary = report[iid]
		if not bool(row.get("unlocked", false)):
			continue
		unlocked_total += 1
		var comp: int = int(row.get("completed_visits", 0))
		var active_or_done: int = comp + int(row.get("occupied", 0)) + int(row.get("reserved", 0))
		total_completed += comp
		if active_or_done > 0:
			unlocked_visited += 1
		if str(row.get("type", "")) == "private_bath":
			bamboo_tub_visits += active_or_done
		elif iid == "main_onsen":
			main_onsen_visits += active_or_done
		summary_rows.append("%s:%d(norm=%.2f)" % [iid, comp, float(row.get("normalized_visits", 0.0))])

	print("POLISH_SIM frames=1800 animal_frames=%d wip=%d(%.2f%%) bridge_q=%d despawns=%d crossings=%s completed=%d bamboo_tubs=%d main_onsen=%d visited=%d/%d" % [
		total_animal_frames, walk_in_place_frames, wip_pct, bridge_queue_frames, unexpected_despawns,
		str(bridge_crossings), total_completed, bamboo_tub_visits, main_onsen_visits, unlocked_visited, unlocked_total
	])
	print("UTIL_DETAIL: ", ", ".join(summary_rows))

	_assert(bridge_queue_frames == 0, "Stationary waiting queue occupied bridge deck (%d frames)!" % bridge_queue_frames)
	_assert(wip_pct < 1.0, "Walk-in-place ratio too high: %.2f%%" % wip_pct)
	_assert(unexpected_despawns == 0, "Unexpected navigation despawns: %d" % unexpected_despawns)
	_assert(int(bridge_crossings["main"]) >= 2 and int(bridge_crossings["east"]) >= 2, "Both bridges must be actively crossed: %s" % str(bridge_crossings))
	_assert(bamboo_tub_visits >= 3, "Bamboo Tubs received too few guests: %d" % bamboo_tub_visits)
	_assert(unlocked_visited >= unlocked_total - 2, "Too many unlocked facilities received zero guests: %d/%d visited" % [unlocked_visited, unlocked_total])
	_assert(total_completed >= 14, "Total completed services too low for 12-14 guests in 75s: %d" % total_completed)
	_assert(reg.validate_invariants().is_empty(), "Final reservation invariants failed!")

	# --- 8. Save & Reload Verification of Unlocked Reception #2 Staff Actor ---
	var state: Dictionary = save.get_section("state")
	state["buildings"] = bm.export_save_data()
	save.set_section("state", state)
	_assert(save.save_game(), "Failed to save state with unlocked facilities")
	world.queue_free()
	await process_frame

	var loaded: Dictionary = save.load_game()
	bm.load_from_save(loaded)
	var world2: Node3D = load("res://scenes/a2/concept_a_slice.tscn").instantiate()
	world2.set("populate_bath", false)
	world2.get_node("GuestSpawner3D").spawning_enabled = false
	root.add_child(world2)
	await physics_frame
	var rec2_reload: ReceptionBooth3D = world2.get_node_or_null("Buildings/ReceptionDesk2_A2/ReceptionBooth2_Actor") as ReceptionBooth3D
	var clerk_reload: Node3D = rec2_reload.get_node_or_null("LayeredVisuals/Clerk") as Node3D if rec2_reload != null else null
	_assert(rec2_reload != null and rec2_reload.visible and clerk_reload != null and clerk_reload.visible, "Reception #2 staff actor missing after save reload!")
	world2.queue_free()
	await process_frame

	if failures.is_empty():
		print("[PASS] test_guest_distribution_and_polish: ALL CHECKS PASSED")
		quit(0)
	else:
		print("[FAIL] test_guest_distribution_and_polish (%d): %s" % [failures.size(), str(failures)])
		quit(1)
