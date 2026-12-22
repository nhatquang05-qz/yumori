extends SceneTree

const YumoriWorld2D := preload("res://prototype_2d/scripts/world_2d.gd")
const GuestActor2D := preload("res://prototype_2d/scripts/guest_actor_2d.gd")

## D5.7.7.2 Real Gameplay Integration Test Suite (Tests A, B, C, D, E).
## Zero command_cross_bridge() or direct teleportation shortcuts!
## Exits with code 1 if ANY zero-tolerance violation or mandatory check fails.

const OUT_JSON := "D:/Project/yumori-2d/docs/d5773_navigation/integration_results.json"

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_JSON.get_base_dir())
	var gm := root.get_node_or_null("GameManager")
	if gm != null and not gm.is_initialized:
		gm.initialize_app()
	var bench := root.get_node_or_null("MeasureAB")
	if bench != null and bench.has_method("apply_pre_world_fixture"):
		bench.call("apply_pre_world_fixture")

	var packed: PackedScene = load("res://prototype_2d/scenes/world_2d.tscn") as PackedScene
	if packed == null:
		push_error("Failed to load world_2d.tscn")
		quit(1)
		return
	var world: YumoriWorld2D = packed.instantiate() as YumoriWorld2D
	GuestActor2D.audit_violations = true
	root.add_child(world)
	for _i in range(4):
		await process_frame

	var results := {}
	var failures: Array[String] = []

	# Test A: 7 animals, 10 minutes simulated (600s = 12,000 ticks @ 0.05s)
	results["test_A_7guests_10min"] = _run_crowd_sim(world, 7, 600.0, 575)
	_check_sim_result("TestA", results["test_A_7guests_10min"], failures, 5, 1)

	# Test B: 15 animals, 10 minutes simulated
	results["test_B_15guests_10min"] = _run_crowd_sim(world, 15, 600.0, 675)
	_check_sim_result("TestB", results["test_B_15guests_10min"], failures, 10, 2)

	# Test C: 30 animals, 10 minutes simulated
	results["test_C_30guests_10min"] = _run_crowd_sim(world, 30, 600.0, 775)
	_check_sim_result("TestC", results["test_C_30guests_10min"], failures, 15, 2)

	# Test E: All 42 routes between 7 unlocked facilities (real step-by-step walking!)
	results["test_E_42routes"] = _run_42_routes_real_walk(world)
	if int(results["test_E_42routes"]["completed_routes"]) < 42:
		failures.append("TestE_incomplete_routes")
	if int(results["test_E_42routes"]["obstacle_penetrations"]) > 0 or int(results["test_E_42routes"]["river_violations"]) > 0:
		failures.append("TestE_violations")

	if not _test_service_motion(world):
		failures.append("service_motion_30_60_120")
	# Test D: Dynamic construction mid-walk (build food_stall_2 & main_onsen_2)
	results["test_D_dynamic_build"] = _run_dynamic_build_test(world)
	if not bool(results["test_D_dynamic_build"]["nav_rebuilt"]) or not bool(results["test_D_dynamic_build"]["new_footprint_blocked"]):
		failures.append("TestD_dynamic_nav")
	if int(results["test_D_dynamic_build"]["obstacle_penetrations"]) > 0 or int(results["test_D_dynamic_build"]["river_violations"]) > 0:
		failures.append("TestD_violations")

	for key: String in results:
		if int(results[key].get("teleport_events", -1)) != 0:
			failures.append(key + "_motion_limit")
	var report := {
		"tests": results,
		"failures": failures,
		"passed": failures.is_empty(),
	}
	var f := FileAccess.open(OUT_JSON, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()

	print("INTEGRATION_5772_DONE passed=%s failures=%s" % [str(failures.is_empty()), str(failures)])
	for k: String in results.keys():
		print("  ", k, ": ", JSON.stringify(results[k]))

	if not failures.is_empty():
		push_error("INTEGRATION_5772_FAILED: " + ", ".join(failures))
		quit(1)
		return
	quit(0)


func _run_crowd_sim(world: YumoriWorld2D, count: int, sim_seconds: float, base_seed: int) -> Dictionary:
	world.set_guest_count(count, base_seed)
	var ticks: int = int(sim_seconds / 0.05)
	var queue_overflows := 0
	var max_occ_seen := 0

	for _t in range(ticks):
		world.spatial_hash.clear()
		for g: GuestActor2D in world.get_guests():
			world.spatial_hash.insert(g, g.world_pos)
		for b in world.get_bridges():
			b.tick(0.05)
		for srv in world._dining_staff.values():
			srv.advance(0.05)
		for g: GuestActor2D in world.get_guests():
			var before := g.world_pos
			var baths := g.bath_entries
			var dt := 0.05
			g.tick(dt)
			if g.bath_entries == baths:
				if GuestActor2D._gap(before, g.world_pos) > g.move_speed * dt + 0.0001:
					g.teleport_events += 1
			elif g.state != GuestActor2D.State.USING_FACILITY or not g._bath_booking() or GuestActor2D._gap(before, g._slot_goal) > 0.0001:
				g.teleport_events += 1
			if g.anim_sprite.speed_scale > 1.0001:
				g.teleport_events += 1
		if world.facility_registry != null:
			world.facility_registry.tick_scheduler(0.05)
			# Verify capacity invariant every 20 ticks (1s)
			if _t % 20 == 0:
				for fid: String in world.facility_registry.get_all_facility_ids():
					var fac: Dictionary = world.facility_registry.get_facility(fid)
					var cap: int = (fac.get("service_slots", []) as Array).size()
					var occ: int = (fac.get("occupied", {}) as Dictionary).size()
					var res: int = (fac.get("reservations", {}) as Dictionary).size()
					if occ + res > cap:
						queue_overflows += 1
					max_occ_seen = maxi(max_occ_seen, occ)

	return _collect_metrics(world, queue_overflows, max_occ_seen)


func _run_42_routes_real_walk(world: YumoriWorld2D) -> Dictionary:
	world.set_guest_count(1, 888)
	world.spatial_hash.clear()
	var g: GuestActor2D = world.get_guests()[0]
	var ids: Array = world.paths.entries.keys()
	ids.sort()
	var completed := 0
	var total := 0
	var bridge_crossings := 0

	for src_id in ids:
		for dst_id in ids:
			if src_id == dst_id:
				continue
			total += 1
			var start_p: Vector3 = world.paths.entries[src_id] as Vector3
			var end_p: Vector3 = world.paths.entries[dst_id] as Vector3
			var reached := true
			for dest: Vector3 in [start_p, end_p]:
				if not g.command_walk_to(dest):
					reached = false
					break
				for step_idx in range(3600):
					if g.state == GuestActor2D.State.IDLE:
						break
					var dt := 1.0 / 60.0 if step_idx % 2 == 0 else 1.0 / 30.0
					for b in world.get_bridges():
						b.tick(dt)
					g.tick(dt)
				if g.state != GuestActor2D.State.IDLE or GuestActor2D._gap(g.world_pos, dest) > 0.001:
					reached = false
					break
			if reached:
				completed += 1
	bridge_crossings = g.crossings_completed
	return {
		"total_routes": total,
		"completed_routes": completed,
		"obstacle_penetrations": g.obstacle_penetrations,
		"river_violations": g.river_violations,
		"rail_clips": g.rail_clips,
		"completed_bridge_crossings": bridge_crossings,
		"stuck_events": g.stuck_events,
		"recovery_events": g.recovery_events,
		"teleport_events": g.teleport_events,
	}


func _run_dynamic_build_test(world: YumoriWorld2D) -> Dictionary:
	world.set_guest_count(15, 910)
	var ver_before: int = world.paths.build_version
	var blocked_before: int = world.paths.blocked.size()
	# Simulate 30s of active walking
	for _t in range(600):
		world.spatial_hash.clear()
		for g: GuestActor2D in world.get_guests():
			world.spatial_hash.insert(g, g.world_pos)
		for b in world.get_bridges():
			b.tick(0.05)
		for srv in world._dining_staff.values():
			srv.advance(0.05)
		for g: GuestActor2D in world.get_guests():
			g.tick(0.05)

	# Build two new facilities mid-walk!
	var built1 := world.build_facility_dynamic("food_stall_2")
	var built2 := world.build_facility_dynamic("main_onsen_2")
	var ver_after: int = world.paths.build_version
	var blocked_after: int = world.paths.blocked.size()

	# Verify new facility footprint centers are now non-walkable!
	var f2_pos := IsoProjection2D._to_v3(world._facilities.get("food_stall_2", {}).get("pos", [0, 0, 0]))
	var new_blocked: bool = not world.paths.is_walkable_world(f2_pos)

	# Continue simulating 90s after dynamic build
	for _t in range(1800):
		world.spatial_hash.clear()
		for g: GuestActor2D in world.get_guests():
			world.spatial_hash.insert(g, g.world_pos)
		for b in world.get_bridges():
			b.tick(0.05)
		for srv in world._dining_staff.values():
			srv.advance(0.05)
		for g: GuestActor2D in world.get_guests():
			g.tick(0.05)

	var m := _collect_metrics(world, 0, 0)
	m["nav_rebuilt"] = (built1 and built2 and ver_after > ver_before)
	m["new_footprint_blocked"] = new_blocked
	m["blocked_cells_before"] = blocked_before
	m["blocked_cells_after"] = blocked_after
	return m


func _collect_metrics(world: YumoriWorld2D, queue_overflows: int, max_occ: int) -> Dictionary:
	var m := {
		"guests": world.get_active_guest_count(),
		"obstacle_penetrations": 0,
		"river_violations": 0,
		"rail_clips": 0,
		"stuck_events": 0,
		"recovery_events": 0,
		"teleport_events": 0,
		"unreachable_destinations": 0,
		"queue_overflows": queue_overflows,
		"duplicate_rewards": world.duplicate_rewards,
		"completed_services": 0,
		"completed_bridge_crossings": 0,
		"queue_wait_ticks": 0,
		"max_simultaneous_occupants": max_occ,
	}
	for g: GuestActor2D in world.get_guests():
		m["obstacle_penetrations"] += g.obstacle_penetrations
		m["river_violations"] += g.river_violations
		m["rail_clips"] += g.rail_clips
		m["stuck_events"] += g.stuck_events
		m["recovery_events"] += g.recovery_events
		m["teleport_events"] += g.teleport_events
		m["unreachable_destinations"] += g.unreachable_destinations
		m["completed_services"] += g.completed_services
		m["completed_bridge_crossings"] += g.crossings_completed
		m["queue_wait_ticks"] += g.queue_wait_ticks
	return m


func _check_sim_result(tag: String, m: Dictionary, failures: Array[String], min_services: int, min_bridges: int) -> void:
	if int(m["obstacle_penetrations"]) > 0:
		failures.append(tag + "_obstacle_penetrations")
	if int(m["river_violations"]) > 0:
		failures.append(tag + "_river_violations")
	if int(m["rail_clips"]) > 0:
		failures.append(tag + "_rail_clips")
	if int(m["teleport_events"]) > 0:
		failures.append(tag + "_teleport_events")
	if int(m["queue_overflows"]) > 0:
		failures.append(tag + "_queue_overflows")
	if int(m["duplicate_rewards"]) > 0:
		failures.append(tag + "_duplicate_rewards")
	if int(m["completed_services"]) < min_services:
		failures.append(tag + "_low_services")
	if int(m["completed_bridge_crossings"]) < min_bridges:
		failures.append(tag + "_low_bridges")


func _test_service_motion(world: YumoriWorld2D) -> bool:
	for fps in [30, 60, 120]:
		var dt := 1.0 / float(fps)
		world.set_guest_count(1, 883)
		world.spatial_hash.clear()
		var g: GuestActor2D = world.get_guests()[0]
		for bid: String in ["reception", "food_stall", "main_onsen", "private_bath"]:
			var before_count := g.completed_services
			var before_baths := g.bath_entries
			var allowed: Array[String] = [bid]
			g._service_paid_for_visit = false
			if not g._try_book_and_walk_to_facility(allowed) or g._target_facility_id != bid:
				return false
			for frame in range(120 * int(fps)):
				for bridge in world.get_bridges():
					bridge.tick(dt)
				for srv in world._dining_staff.values():
					srv.advance(dt)
				var old := g.world_pos
				var n := g.bath_entries
				g.tick(dt)
				if n == g.bath_entries:
					var distance := GuestActor2D._gap(old, g.world_pos)
					if distance > g.move_speed * dt + 0.0001:
						return false
					if g.anim_sprite.animation == &"walk" and g.anim_sprite.speed_scale > distance / (g.move_speed * dt) + 0.001:
						return false
				elif not g._bath_booking() or GuestActor2D._gap(old, world.paths.entries[bid]) > 0.001:
					return false
				if g.completed_services > before_count and g.state == GuestActor2D.State.IDLE and not g._walking_out:
					break
			if g.completed_services != before_count + 1 or g.teleport_events != 0:
				return false
			if g.bath_entries - before_baths != int(bid in ["main_onsen", "private_bath"]):
				return false
			if GuestActor2D._gap(g.world_pos, world.paths.exits[bid]) > 0.001:
				return false
	return true
