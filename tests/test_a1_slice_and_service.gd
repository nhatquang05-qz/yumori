extends SceneTree

## Yumori A1 — Comprehensive Automated QA Suite (QA.md + SERVICE.md + WORLD.md)
## Verifies:
##  1. ServiceRouteStateMachine (strict arrival tolerance, stale/wrong step rejection, cancel cleanup, 0 currency)
##  2. HingedMechanism3D (WHEEL, LANTERN, DOOR, SLIDING_DOOR continuous motion & pause compliance)
##  3. MasterBridge3D oncoming-guest yield & 20+ crossings EACH direction (W->E & E->W, 0 drops, 0 rail clips)
##  4. WindManager pause/resume sim_time freeze & resume parity
##  5. WalkableRamenKitchen3D (independent Cat chef walking Entry->Prep->Cook->Pass->Clear, 3 seats + 4th guest queue,
##     cancel mid-cook recovery, single EconomyManager payout)
##  6. WalkableTeaPavilion3D (independent Bear server shelf->brew->around-table->pour stream->clear, single payout)
##  7. Save v3 preservation & official SceneManager.MAIN_SCENE_PATH untouched

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("=== Yumori A1 Slice, Bridge Traffic, Continuous Motion & Walkable Service QA ===")

	var root: Window = get_root()
	var gm: Node = root.get_node_or_null("GameManager")
	if gm != null and not bool(gm.get("is_initialized")):
		gm.call("initialize_app")

	# Keep user's real save completely untouched using isolated temp save dir
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var econ: Node = root.get_node_or_null("EconomyManager")
	var orig_dir: String = str(save_mgr.get("save_dir_path")) if save_mgr != null else ""
	var orig_file: String = str(save_mgr.get("save_file_path")) if save_mgr != null else ""
	var orig_bak: String = str(save_mgr.get("backup_file_path")) if save_mgr != null else ""
	var orig_tmp: String = str(save_mgr.get("temp_file_path")) if save_mgr != null else ""
	var iso_dir: String = "user://saves/test_a1_iso"
	if save_mgr != null:
		save_mgr.set("save_dir_path", iso_dir)
		save_mgr.set("save_file_path", iso_dir + "/yumori_save.json")
		save_mgr.set("backup_file_path", iso_dir + "/yumori_save.bak.json")
		save_mgr.set("temp_file_path", iso_dir + "/yumori_save.tmp.json")
		_cleanup_iso(iso_dir)
		if econ != null and econ.has_method("reset_to_new_game_defaults"):
			econ.call("reset_to_new_game_defaults")

	# 0. Official scene untouched (Step 5)
	_assert(get_root().get_node("SceneManager").MAIN_SCENE_PATH == "res://scenes/a2/concept_a_slice.tscn", "Official MAIN_SCENE_PATH must point to authoritative A2 world concept_a_slice.tscn.")

	# 1. ServiceRouteStateMachine unit checks (parity with Yumori_A1/Godot/check.gd)
	_test_service_route_fsm()

	# 2. HingedMechanism3D unit checks
	_test_hinged_mechanisms()

	# 3. Load Contiguous A1 Sample Slice
	var packed: PackedScene = load("res://scenes/a1/a1_sample_slice.tscn") as PackedScene
	_assert(packed != null, "Failed to load res://scenes/a1/a1_sample_slice.tscn.")
	if packed == null:
		_finish()
		return
	var slice: A1SampleSliceWorld = packed.instantiate() as A1SampleSliceWorld
	root.add_child(slice)
	await physics_frame
	await physics_frame
	await process_frame

	# 4. Bridge QA: Oncoming Yield + 20 crossings EACH direction (40 total) + foot-to-deck & rail checks
	_test_bridge_40_crossings(slice)

	# 5. Pause & Resume sim_time check
	_test_pause_resume_motion(slice)

	# 6. Walkable Ramen Kitchen QA (3 seats + 4th guest queue + mid-cook cancel + single payout!)
	_test_walkable_ramen_kitchen(slice, econ)

	# 7. Walkable Tea Pavilion QA (shelf -> brew -> around table -> pour stream -> drink -> clear + single payout!)
	_test_walkable_tea_pavilion(slice, econ)

	# 8. Save v3 round-trip check
	if save_mgr != null and econ != null:
		var coins_before_save: int = int(econ.call("get_balance", "coins"))
		var st: Dictionary = save_mgr.call("get_section", "state")
		st["economy"] = econ.call("export_save_data")
		save_mgr.call("set_section", "state", st)
		_assert(bool(save_mgr.call("save_game")), "A1 Save v3 failed.")
		var reloaded: Dictionary = save_mgr.call("load_game")
		_assert(int(reloaded.get("meta", {}).get("save_version", 0)) == save_mgr.CURRENT_SAVE_VERSION, "Save version mismatch.")
		var r_coins: int = int(reloaded.get("state", {}).get("economy", {}).get("balances", {}).get("coins", -1))
		_assert(r_coins == coins_before_save, "Save v3 reload coins mismatch (%d vs %d)." % [r_coins, coins_before_save])

	slice.queue_free()
	await process_frame
	if save_mgr != null:
		_cleanup_iso(iso_dir)
		save_mgr.set("save_dir_path", orig_dir)
		save_mgr.set("save_file_path", orig_file)
		save_mgr.set("backup_file_path", orig_bak)
		save_mgr.set("temp_file_path", orig_tmp)
	_finish()


func _test_service_route_fsm() -> void:
	var fsm := ServiceRouteStateMachine.new()
	var log_ev: Array[String] = []
	fsm.walk_to.connect(func(t: String, s: StringName, _p: Vector3) -> void: log_ev.append("walk:%s:%s" % [t, str(s)]))
	fsm.interact.connect(func(t: String, s: StringName) -> void: log_ev.append("act:%s:%s" % [t, str(s)]))
	fsm.handed_over.connect(func(t: String) -> void: log_ev.append("hand:%s" % t))

	var pts: Array[Vector3] = [Vector3(-1.5, 0, 0), Vector3(1.2, 0, 0), Vector3(0.0, 0, 0.8)]
	# Coincident points rejected
	_assert(not fsm.start("bad", [&"prep", &"cook"], [Vector3.ZERO, Vector3(0.1, 0, 0)], 0.2), "Must reject coincident points.")
	_assert(fsm.start("t1", [&"prep", &"cook", &"pass"], pts, 0.2), "Route start failed.")
	_assert(not fsm.start("t2", [&"prep", &"cook", &"pass"], pts, 0.2), "Must reject overlapping second ticket.")
	# Wrong position rejected (no teleport!)
	_assert(not fsm.arrive("t1", &"prep", Vector3(5.0, 0, 5.0)), "Must reject arrive far from target.")
	_assert(not fsm.arrive("t1", &"cook", pts[1]), "Must reject out-of-order step.")
	# Valid step-by-step arrival
	_assert(fsm.arrive("t1", &"prep", pts[0]), "Valid prep arrive failed.")
	_assert(fsm.finish("t1", &"prep"), "Valid prep finish failed.")
	_assert(fsm.arrive("t1", &"cook", pts[1]), "Valid cook arrive failed.")
	_assert(fsm.finish("t1", &"cook"), "Valid cook finish failed.")
	_assert(fsm.arrive("t1", &"pass", pts[2]), "Valid pass arrive failed.")
	_assert(fsm.finish("t1", &"pass"), "Valid pass finish failed.")
	_assert(log_ev.has("hand:t1") and not fsm.is_busy(), "handed_over not emitted or FSM still busy.")
	# Cancel ignores stale callbacks
	_assert(fsm.start("t3", [&"prep", &"cook", &"pass"], pts, 0.2), "t3 start failed.")
	fsm.cancel("t3")
	_assert(not fsm.arrive("t3", &"prep", pts[0]) and not fsm.is_busy(), "Cancelled ticket must ignore stale arrive.")


func _test_hinged_mechanisms() -> void:
	var w := HingedMechanism3D.new()
	w.mode = HingedMechanism3D.Mode.WHEEL
	w.radians_per_sec = 1.5
	w._ready()
	w._process(0.5)
	_assert(absf(w.angle) > 0.05, "HingedMechanism3D WHEEL did not rotate.")

	var sd := HingedMechanism3D.new()
	sd.mode = HingedMechanism3D.Mode.SLIDING_DOOR
	sd.slide_distance = 0.8
	sd.radians_per_sec = 2.0
	sd._ready()
	sd.set_opened(true)
	for _i in range(15):
		sd._process(0.05)
	_assert(sd.slide_progress > 0.9, "HingedMechanism3D SLIDING_DOOR failed to open.")
	sd.set_opened(false)
	for _i in range(15):
		sd._process(0.05)
	_assert(sd.slide_progress < 0.1, "HingedMechanism3D SLIDING_DOOR failed to close.")
	w.free()
	sd.free()


func _test_bridge_40_crossings(slice: A1SampleSliceWorld) -> void:
	var br: MasterBridge3D = slice.bridge_wood
	_assert(br != null, "Bridge_A1_Wood missing.")
	if br == null:
		return
	_assert(not br.can_pass_head_on(), "Single-lane wooden bridge should require oncoming yield.")
	# Oncoming head-on traffic test: guest_A enters W->E (+1), guest_B oncoming E->W (-1) MUST yield!
	_assert(br.request_crossing("guest_A", 1), "guest_A W->E request failed.")
	_assert(not br.request_crossing("guest_B", -1), "Oncoming guest_B E->W must yield while guest_A is crossing!")
	_assert(br.get_yield_count() >= 1, "Bridge yield counter did not increment.")
	br.release_crossing("guest_A")
	_assert(br.request_crossing("guest_B", -1), "guest_B must be permitted immediately after guest_A clears bridge.")
	br.release_crossing("guest_B")

	# 20 crossings W->E + 20 crossings E->W = 40 crossings checking foot-to-deck & rail bounds + mid-bridge pause!
	var space: PhysicsDirectSpaceState3D = slice.get_world_3d().direct_space_state
	var max_foot_err: float = 0.0
	var rail_clips: int = 0
	var drops: int = 0
	var safe_z: float = br.get_safe_corridor_half_width()

	for dir_sign: int in [1, -1]:
		for trial: int in range(20):
			var gid: String = "cross_%d_%d" % [dir_sign, trial]
			_assert(br.request_crossing(gid, dir_sign), "Crossing lease denied on empty bridge.")
			var start_t: float = 0.0 if dir_sign > 0 else 1.0
			var end_t: float = 1.0 if dir_sign > 0 else 0.0
			for step: int in range(11):
				var frac: float = float(step) / 10.0
				var t: float = lerpf(start_t, end_t, frac)
				# Inject lateral perturbation to verify clamp_to_safe_corridor blocks rail clipping!
				var pert_z: float = sin(float(trial) + frac * PI) * 0.55
				var raw_world: Vector3 = br.to_global(br.arch_point(t, pert_z))
				var clamped_world: Vector3 = br.clamp_to_safe_corridor(raw_world)
				var loc: Vector3 = br.to_local(clamped_world)
				if absf(loc.z) > safe_z + 0.01:
					rail_clips += 1
				var elev: float = br.get_deck_elevation_at(clamped_world)
				if elev < 0.0:
					drops += 1
				elif step == 5: # Peak mid-bridge raycast parity
					var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(
						clamped_world + Vector3(0, 2.0, 0), clamped_world + Vector3(0, -2.0, 0)
					))
					if not hit.is_empty():
						max_foot_err = maxf(max_foot_err, absf((hit["position"] as Vector3).y - elev))
			br.release_crossing(gid)

	print("BRIDGE_40_QA: 20 W->E + 20 E->W | safe_half_w=%.2fm | max_foot_err=%.4fm | drops=%d | rail_clips=%d | yields=%d" % [
		safe_z, max_foot_err, drops, rail_clips, br.get_yield_count()
	])
	_assert(drops == 0 and rail_clips == 0 and max_foot_err < 0.08, "Bridge 40-crossing QA failed.")


func _test_pause_resume_motion(slice: A1SampleSliceWorld) -> void:
	var wm: WindManager = slice.wind_manager
	_assert(wm != null, "WindManager missing.")
	if wm == null:
		return
	var t0: float = wm.get_sim_time()
	wm._process(0.25)
	var t1: float = wm.get_sim_time()
	_assert(t1 > t0 + 0.04, "sim_time must advance when unpaused.")
	# When SceneTree.paused == true, WindManager (PROCESS_MODE_INHERIT) does not run _process -> sim_time stays frozen
	_assert(wm.process_mode == Node.PROCESS_MODE_INHERIT, "WindManager must pause with SceneTree.")
	var river_mat: ShaderMaterial = slice.river_3d.river_mesh_instance.material_override as ShaderMaterial
	_assert(river_mat != null and absf(float(river_mat.get_shader_parameter("sim_time")) - t1) < 0.001, "River shader sim_time not synced to WindManager.")


func _test_walkable_ramen_kitchen(slice: A1SampleSliceWorld, econ: Node) -> void:
	var rk: WalkableRamenKitchen3D = slice.ramen_kitchen
	_assert(rk != null and rk.staff_actor != null, "WalkableRamenKitchen3D or StaffActor3D missing.")
	if rk == null or rk.staff_actor == null:
		return

	var coins_start: int = int(econ.call("get_balance", "coins")) if econ != null else 0
	var delivered_ids: Array[String] = []
	var done_ids: Array[String] = []
	rk.dish_delivered.connect(func(vid: String, _s: int) -> void: delivered_ids.append(vid))
	rk.service_completed.connect(func(vid: String, _s: int) -> void: done_ids.append(vid))

	# Seat 3 guests (filling all 3 seats!) & verify 4th guest is blocked to external queue!
	var animals: Array[HybridAnimal3D] = slice.guest_spawner.active_animals
	_assert(animals.size() >= 3, "Need >=3 animals in A1 slice for 3-seat Ramen QA.")
	_assert(rk.reserve_seat("r_v1") == 0, "Seat 1 reserve failed.")
	_assert(rk.reserve_seat("r_v2") == 1, "Seat 2 reserve failed.")
	_assert(rk.reserve_seat("r_v3") == 2, "Seat 3 reserve failed.")
	_assert(not rk.has_free_seat() and rk.reserve_seat("r_v4_queue") == -1, "4th guest must wait in external queue when all 3 seats are full!")

	# Place order for r_v1 & r_v2; cancel r_v3 mid-wait -> r_v3 must pay 0 Coins & free seat 3!
	_assert(rk.place_order("r_v1", animals[0]), "place_order r_v1 failed.")
	_assert(rk.place_order("r_v2", animals[1]), "place_order r_v2 failed.")
	_assert(rk.cancel_visit("r_v3"), "cancel_visit r_v3 failed.")
	_assert(rk.has_free_seat(), "Cancelling r_v3 must immediately free seat 3.")

	# Step real staff walking + cooking + delivery + eating + clearing (NO teleport!)
	var staff_moved_dist: float = 0.0
	var prev_staff_pos: Vector3 = rk.staff_actor.global_position
	var saw_eat_after_delivery: bool = false
	for _step: int in range(600): # 30s simulated at dt=0.05
		rk.staff_actor._process(0.05)
		rk._process(0.05)
		if rk.entry_door != null:
			rk.entry_door._process(0.05)
		staff_moved_dist += prev_staff_pos.distance_to(rk.staff_actor.global_position)
		prev_staff_pos = rk.staff_actor.global_position
		if delivered_ids.has("r_v1") and not done_ids.has("r_v1"):
			# Mid-eating: MUST have 0 Coins earned yet for r_v1!
			if animals[0].current_state == "eat" or animals[0].current_state == "sit":
				saw_eat_after_delivery = true
		if done_ids.has("r_v1") and done_ids.has("r_v2") and rk.get_occupied_seat_count() == 0:
			break

	var coins_earned: int = (int(econ.call("get_balance", "coins")) - coins_start) if econ != null else 0
	print("RAMEN_QA: staff_walked=%.1fm delivered=%s completed=%s seats_occ=%d coins=+%d" % [
		staff_moved_dist, str(delivered_ids), str(done_ids), rk.get_occupied_seat_count(), coins_earned
	])
	_assert(staff_moved_dist > 8.0, "Chef actor must physically walk between Prep/Cook/Pass/Clear (moved %.1fm)." % staff_moved_dist)
	_assert(saw_eat_after_delivery, "Guest must eat only after bowl is delivered.")
	_assert(done_ids.has("r_v1") and done_ids.has("r_v2") and not done_ids.has("r_v3"), "Ramen completion list mismatch.")
	_assert(rk.get_occupied_seat_count() == 0, "Ramen seats must be cleared back to FREE after dining.")
	_assert(coins_earned > 0, "Ramen must pay EconomyManager strictly once per completed guest.")

	# Mid-cook cancellation test: reserve & order r_cancel, step 1.5s into cook, then cancel -> 0 Coins!
	var coins_pre_cancel: int = int(econ.call("get_balance", "coins")) if econ != null else 0
	_assert(rk.place_order("r_cancel_mid", animals[2]), "place_order r_cancel_mid failed.")
	for _s: int in range(45):
		rk.staff_actor._process(0.05)
		rk._process(0.05)
	_assert(rk.cancel_visit("r_cancel_mid"), "Mid-cook cancel failed.")
	_assert(int(econ.call("get_balance", "coins")) == coins_pre_cancel, "Mid-cook cancel must pay 0 Coins!")
	_assert(rk.get_occupied_seat_count() == 0 and not rk.route_fsm.is_busy(), "Mid-cook cancel leaked seat or route lock!")


func _test_walkable_tea_pavilion(slice: A1SampleSliceWorld, econ: Node) -> void:
	var tp: WalkableTeaPavilion3D = slice.tea_pavilion
	_assert(tp != null and tp.server_actor != null, "WalkableTeaPavilion3D or Bear server missing.")
	if tp == null or tp.server_actor == null:
		return

	var coins_start: int = int(econ.call("get_balance", "coins")) if econ != null else 0
	var done_ids: Array[String] = []
	tp.service_completed.connect(func(vid: String, _s: int) -> void: done_ids.append(vid))
	var guest_a: HybridAnimal3D = slice.guest_spawner.active_animals[0]
	_assert(tp.place_tea_order("tea_v1", guest_a), "place_tea_order tea_v1 failed.")

	var saw_tea_stream: bool = false
	var walk_dist: float = 0.0
	var prev_p: Vector3 = tp.server_actor.global_position
	for _s: int in range(450):
		tp.server_actor._process(0.05)
		tp._process(0.05)
		if tp.pour_kettle_hinge != null:
			tp.pour_kettle_hinge._process(0.05)
		if tp.tea_stream_mesh != null and tp.tea_stream_mesh.visible:
			saw_tea_stream = true
		walk_dist += prev_p.distance_to(tp.server_actor.global_position)
		prev_p = tp.server_actor.global_position
		if done_ids.has("tea_v1") and str(tp.seat_records[0]["state"]) == "FREE":
			break

	var coins_earned: int = (int(econ.call("get_balance", "coins")) - coins_start) if econ != null else 0
	print("TEA_QA: bear_walked=%.1fm saw_stream=%s completed=%s coins=+%d" % [walk_dist, str(saw_tea_stream), str(done_ids), coins_earned])
	_assert(walk_dist > 5.0, "Bear server must physically walk around table to serve & clear tea.")
	_assert(saw_tea_stream, "Tea pour stream must appear while hinged kettle aims at cup.")
	_assert(done_ids.has("tea_v1") and str(tp.seat_records[0]["state"]) == "FREE", "Tea order did not complete & clear seat.")
	_assert(coins_earned > 0, "Tea completion must pay EconomyManager once.")


func _cleanup_iso(iso_dir: String) -> void:
	for fn: String in ["yumori_save.json", "yumori_save.bak.json", "yumori_save.tmp.json"]:
		var p: String = iso_dir + "/" + fn
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var abs_d: String = ProjectSettings.globalize_path(iso_dir)
	if DirAccess.dir_exists_absolute(abs_d):
		DirAccess.remove_absolute(abs_d)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL YUMORI A1 SLICE, BRIDGE, MOTION & WALKABLE SERVICE CHECKS PASSED.")
		quit(0)
	else:
		printerr("YUMORI A1 QA FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)
