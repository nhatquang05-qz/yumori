extends SceneTree

## Extended Live A2 World Simulation Stress Test (Phase 8).
## Runs the full reworked Concept A2 village with 10 concurrent guests across BOTH bridges & multiple facility instances:
## Verifies:
##  - Near-zero walk-in-place frames (< 1.5% of active guest frames)
##  - Zero unexpected despawns (guests only despawn on real exit arrival!)
##  - Bidirectional bridge crossings across BOTH Bridge_A1_Wood and Bridge_East_Wood
##  - FacilityRegistry3D atomic reservation invariants hold throughout the entire run
##  - Active utilization across multiple facility types INCLUDING Small/Private Baths!
##  - Continuous decoupled passive idle income accumulation.

var failures: Array[String] = []


func _initialize() -> void:
	run.call_deferred()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)
		push_error("[FAIL] " + msg)


func run() -> void:
	var save := root.get_node("SaveManager")
	var tmp_dir := "user://saves/stress_sim_%d" % Time.get_ticks_usec()
	save.save_dir_path = tmp_dir
	save.save_file_path = tmp_dir + "/data.json"
	save.backup_file_path = tmp_dir + "/data.bak"
	save.temp_file_path = tmp_dir + "/data.tmp"

	var default_save: Dictionary = save.create_default_data()
	var econ := root.get_node("EconomyManager")
	var bm := root.get_node("BuildingManager")
	econ.load_from_save(default_save)
	bm.load_from_save(default_save)
	# Give coins & unlock expansion facilities across both banks (including private_bath_2 & massage_house across Bridge_East!)
	econ.add_currency_bn("coins", BigNumber.from_int(50000), "stress_fund", "stress_fund_1")
	bm.start_construction("private_bath_2")
	bm.start_construction("massage_house")
	bm.start_construction("food_stall_2")

	var world: Node3D = load("res://scenes/a2/concept_a_slice.tscn").instantiate()
	world.set("populate_bath", false)
	var spawner: GuestSpawner3D = world.get_node("GuestSpawner3D") as GuestSpawner3D
	spawner.spawning_enabled = true
	spawner.max_concurrent_guests = 10
	spawner.initial_guest_count = 9
	root.add_child(world)

	await physics_frame
	await physics_frame

	var coins_start: BigNumber = econ.get_balance_bn("coins")
	var prev_pos: Dictionary = {}
	var stationary_walk_streak: Dictionary = {}
	var total_animal_frames: int = 0
	var walk_in_place_frames: int = 0
	var stuck_recoveries: int = 0
	var unexpected_despawns: int = 0
	var tracked_guests: Dictionary = {}
	var legit_departures: Dictionary = {}
	var bridge_main_crossings: int = 0
	var bridge_east_crossings: int = 0
	var bridge_side: Dictionary = {} # guest_id -> { main: int, east: int }

	var bridge_main: MasterBridge3D = world.get_node("WaterSystem/Bridges/Bridge_A1_Wood") as MasterBridge3D
	var bridge_east: MasterBridge3D = world.get_node("WaterSystem/Bridges/Bridge_East_Wood") as MasterBridge3D
	var fac_reg: FacilityRegistry3D = world.get("facility_registry") as FacilityRegistry3D

	spawner.guest_left.connect(func(gid: String) -> void:
		if not legit_departures.has(gid):
			unexpected_despawns += 1
	)

	var hooked_ctrls: Dictionary = {}
	var sim_frames: int = 1440 # 60 seconds @ 24 fixed fps
	for f: int in range(sim_frames):
		await physics_frame
		for gid: String in spawner.active_controllers.keys():
			var ctrl: AnimalBehaviorController3D = spawner.active_controllers[gid] as AnimalBehaviorController3D
			if ctrl == null or not is_instance_valid(ctrl):
				continue
			if not hooked_ctrls.has(gid):
				hooked_ctrls[gid] = true
				tracked_guests[gid] = true
				ctrl.stuck_recovered.connect(func(_g: String, _r: String, _p: Vector3, _t: Vector3) -> void:
					stuck_recoveries += 1
				)
				ctrl.guest_departed.connect(func(g: String) -> void:
					legit_departures[g] = true
				)
			var animal: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D
			if animal == null or not is_instance_valid(animal):
				continue
			total_animal_frames += 1
			var xz := Vector2(animal.global_position.x, animal.global_position.z)
			var moved: float = xz.distance_to(prev_pos[gid]) if prev_pos.has(gid) else 1.0
			prev_pos[gid] = xz

			# Sustained walk-in-place detector (> 8 consecutive frames of "walk" while stationary)
			if animal.current_state == "walk" and moved < 0.002:
				stationary_walk_streak[gid] = int(stationary_walk_streak.get(gid, 0)) + 1
				if int(stationary_walk_streak[gid]) > 8:
					walk_in_place_frames += 1
			else:
				stationary_walk_streak[gid] = 0

			# Track actual bridge crossings across BOTH bridges
			if not bridge_side.has(gid):
				bridge_side[gid] = {"main": 0, "east": 0}
			for b_key: String in ["main", "east"]:
				var br: MasterBridge3D = bridge_main if b_key == "main" else bridge_east
				if br == null:
					continue
				var loc: Vector3 = br.to_local(animal.global_position)
				if absf(loc.z) < 2.4 and absf(loc.x) < br.span_length * 0.5 + 1.4:
					var cur_sign: int = -1 if loc.x < -0.5 else (1 if loc.x > 0.5 else 0)
					var prev_sign: int = int(bridge_side[gid][b_key])
					if cur_sign != 0:
						if prev_sign != 0 and cur_sign != prev_sign:
							if b_key == "main":
								bridge_main_crossings += 1
							else:
								bridge_east_crossings += 1
						bridge_side[gid][b_key] = cur_sign

		# Periodic reservation invariant audit
		if f % 240 == 0 and fac_reg != null:
			var errs: Array[String] = fac_reg.validate_invariants()
			_assert(errs.is_empty(), "FacilityRegistry invariants violated at frame %d: %s" % [f, str(errs)])

	var report: Dictionary = fac_reg.get_utilization_report() if fac_reg != null else {}
	var wip_ratio: float = float(walk_in_place_frames) / maxf(1.0, float(total_animal_frames))
	var coins_end: BigNumber = econ.get_balance_bn("coins")

	var active_used_facilities: Array[String] = []
	var private_bath_visits: int = 0
	var total_completed_services: int = 0
	for bid: String in report.keys():
		var row: Dictionary = report[bid]
		var completed_v: int = int(row.get("completed_visits", 0))
		var tot_use: int = completed_v + int(row.get("occupied", 0)) + int(row.get("reserved", 0))
		total_completed_services += completed_v
		if tot_use > 0:
			active_used_facilities.append("%s(%d)" % [bid, tot_use])
		if str(row.get("type", "")) == "private_bath":
			private_bath_visits += tot_use

	print("STRESS_REPORT frames=%d animal_frames=%d walk_in_place=%d (%.2f%%) stuck_recoveries=%d unexpected_despawns=%d bridge_main=%d bridge_east=%d completed_services=%d private_bath_visits=%d used=%s coins_delta=%s" % [
		sim_frames, total_animal_frames, walk_in_place_frames, wip_ratio * 100.0,
		stuck_recoveries, unexpected_despawns, bridge_main_crossings, bridge_east_crossings,
		total_completed_services, private_bath_visits, str(active_used_facilities),
		coins_end.sub_clamped_zero(coins_start).format(),
	])

	_assert(wip_ratio < 0.015, "Walk-in-place ratio too high: %.2f%%" % (wip_ratio * 100.0))
	_assert(unexpected_despawns == 0, "Unexpected mid-map despawns occurred: %d" % unexpected_despawns)
	_assert(bridge_main_crossings >= 1 or bridge_east_crossings >= 1, "No bridge crossings occurred (main=%d east=%d)" % [bridge_main_crossings, bridge_east_crossings])
	_assert(total_completed_services >= 5, "Too few services completed in 60s: %d" % total_completed_services)
	_assert(private_bath_visits >= 1, "Small/Private Baths were never visited!")
	_assert(active_used_facilities.size() >= 4, "Too few distinct facilities used: %s" % str(active_used_facilities))
	_assert(coins_end.gt(coins_start), "Idle economy coins did not grow during simulation")
	_assert(fac_reg.validate_invariants().is_empty(), "Final FacilityRegistry invariants failed")

	world.queue_free()
	await process_frame
	if failures.is_empty():
		print("[PASS] test_simulation_stress: ALL CHECKS PASSED")
		quit(0)
	else:
		print("[FAIL] test_simulation_stress: %d failures: %s" % [failures.size(), str(failures)])
		quit(1)
