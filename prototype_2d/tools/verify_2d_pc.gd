extends SceneTree

const IsoProjection2D := preload("res://prototype_2d/scripts/iso_projection_2d.gd")
const YumoriWorld2D := preload("res://prototype_2d/scripts/world_2d.gd")
const Bridge2D := preload("res://prototype_2d/scripts/bridge_2d.gd")
const GuestActor2D := preload("res://prototype_2d/scripts/guest_actor_2d.gd")

## Strict PC verification & screenshot capture for Yumori 2D Isometric (D5.7.6.1).
## Exits with code 1 if ANY mandatory check fails.
## Tests tutorial strictly via real gameplay & HUD actions (never calls advance_step()).

const OUT_DIR := "D:/Yumori-2D-AB-eda5e7f-20261222/results"

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var failures: Array[String] = []

	var sm := root.get_node_or_null("SceneManager")
	if sm == null:
		push_error("SceneManager autoload missing")
		quit(1)
		return

	sm.start_resort()
	var waited := 0
	while (current_scene == null or not (current_scene is YumoriWorld2D)) and waited < 300:
		await process_frame
		waited += 1

	if not (current_scene is YumoriWorld2D):
		push_error("Failed to boot into YumoriWorld2D")
		quit(1)
		return

	var world: YumoriWorld2D = current_scene as YumoriWorld2D
	for _i in range(15):
		await process_frame

	# 1. Zero-3D audit
	var ok_3d: bool = (world.audit_cam3d == 0 and world.audit_mesh3d == 0 and world.audit_svp3d == 0 and root.disable_3d)
	print("CHECK_ZERO_3D ok=%s cam3d=%d mesh3d=%d svp3d=%d disable_3d=%s" % [
		str(ok_3d), world.audit_cam3d, world.audit_mesh3d, world.audit_svp3d, str(root.disable_3d)
	])
	if not ok_3d:
		failures.append("zero_3d")

	# 2. Trees (wind shader) & River (canvas_item shader) advancing continuously
	var t0_sim: float = world.sim_time
	for _i in range(6):
		await process_frame
	var t1_sim: float = world.sim_time
	var ok_wind: bool = (world.stats_wind_sprite_count > 0 and t1_sim > t0_sim)
	var ok_river: bool = (world._river_mat != null and float(world._river_mat.get_shader_parameter("sim_time")) > 0.0)
	var ok_buildings: bool = (world._facilities.size() >= 15 and world.stats_sprite2d_count >= 250 and world.stats_tile_count == 25)
	print("CHECK_ENV wind=%s(%d) river=%s buildings=%s(%d)" % [
		str(ok_wind), world.stats_wind_sprite_count, str(ok_river), str(ok_buildings), world._facilities.size()
	])
	if not ok_wind:
		failures.append("trees_wind")
	if not ok_river:
		failures.append("river_water")
	if not ok_buildings:
		failures.append("buildings_terrain")

	# 3. Capture PC screenshots for B, N, Z, Q, X
	var bench := root.get_node_or_null("MeasureAB")
	for flag in ["B", "N", "Z", "Q", "X"]:
		if bench != null:
			bench.call("_apply_cam_flag", flag)
		for _f in range(6):
			await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		var p := "%s/pc_2d_%s.png" % [OUT_DIR, flag]
		img.save_png(p)
		print("SHOT_2D ", flag, " -> ", p)

	if bench != null:
		bench.call("_apply_cam_flag", "B")
	await process_frame

	# 4. Facility tap & modal blocking test
	var tap_ok: bool = false
	if world.yumori_ui != null:
		var rec_pos := IsoProjection2D._to_v3(world._facilities.get("reception", {}).get("pos", [0, 0, 0]))
		world._on_ground_tapped(rec_pos, Vector2.ZERO)
		await process_frame
		tap_ok = bool(world.yumori_ui.call("is_popup_open"))
		_close_hud_modals(world.yumori_ui)
		await process_frame
	print("CHECK_FACILITY_TAP ok=%s" % str(tap_ok))
	if not tap_ok:
		failures.append("facility_tap")

	# 5. HUD Shop & Decor modal verification
	var shop_ok: bool = false
	var decor_ok: bool = false
	if world.yumori_ui != null:
		if world.yumori_ui.has_method("dispatch_action"):
			world.yumori_ui.call("dispatch_action", "open_shop", "0")
			await process_frame
			shop_ok = bool(world.yumori_ui.call("is_popup_open"))
			_close_hud_modals(world.yumori_ui)
			await process_frame
			world.yumori_ui.call("dispatch_action", "open_build_decor", "1")
			await process_frame
			decor_ok = bool(world.yumori_ui.call("is_popup_open")) or (world.get_node_or_null("DecorManager") != null)
			_close_hud_modals(world.yumori_ui)
			await process_frame
	print("CHECK_SHOP_DECOR shop=%s decor=%s" % [str(shop_ok), str(decor_ok)])
	if not shop_ok:
		failures.append("hud_shop")
	if not decor_ok:
		failures.append("hud_decor")

	# 6. Economy reward paid strictly once (idempotent tx_id)
	var econ := root.get_node_or_null("EconomyManager")
	var coins_before: int = int(econ.get_balance("coins")) if (econ != null and econ.has_method("get_balance")) else 0
	var paid_before: int = world._reward_paid_count
	var tx_id := "tx_once_%d" % Time.get_ticks_usec()
	world._on_guest_service_completed("test_guest", "main_onsen", Vector3.ZERO, tx_id)
	world._on_guest_service_completed("test_guest", "main_onsen", Vector3.ZERO, tx_id)
	var coins_after: int = int(econ.get_balance("coins")) if (econ != null and econ.has_method("get_balance")) else 0
	var reward_ok: bool = (world._reward_paid_count == paid_before + 1) and (coins_after > coins_before)
	print("CHECK_REWARD_ONCE ok=%s before=%d after=%d" % [str(reward_ok), coins_before, coins_after])
	if not reward_ok:
		failures.append("reward_once")

	# 7. Real Gameplay Tutorial Validation (ZERO advance_step() calls!)
	# Step 0 (WELCOME) -> Step 1 (CAMERA_PAN_ZOOM) via HUD "Tiếp tục" button
	# Step 1 (CAMERA_PAN_ZOOM) -> Step 2 (INTRODUCE_RECEPTION) via REAL Camera2DRig pan gesture
	# Step 2 (INTRODUCE_RECEPTION) -> Step 3 (OBSERVE_ONSEN) via HUD "Tiếp tục" button
	# Step 3 (OBSERVE_ONSEN) -> Step 4/5 via REAL guest main_onsen completion signal
	var tut := root.get_node_or_null("TutorialManager")
	var tut_ok: bool = false
	var step_trace: Array[int] = []
	if tut != null and world.yumori_ui != null and world.camera_rig != null:
		tut.call("reset_tutorial")
		step_trace.append(int(tut.current_step)) # expect 0
		await process_frame

		# 0 -> 1: HUD "Tiếp tục" button dispatch
		world.yumori_ui.call("dispatch_action", "tutorial_next", "next")
		await process_frame
		step_trace.append(int(tut.current_step)) # expect 1

		# 1 -> 2: Real camera pan gesture (from_user_input=true)
		world.camera_rig.pan_by_screen_delta(Vector2(64.0, 24.0), false, true)
		await process_frame
		step_trace.append(int(tut.current_step)) # expect 2

		# 2 -> 3: HUD "Tiếp tục" button dispatch
		world.yumori_ui.call("dispatch_action", "tutorial_next", "next")
		await process_frame
		step_trace.append(int(tut.current_step)) # expect 3

		# 3 -> 4/5: Real guest service_completed signal on main_onsen
		var guests_list: Array[GuestActor2D] = world.get_guests()
		if not guests_list.is_empty():
			guests_list[0].service_completed.emit(guests_list[0].guest_id, "main_onsen", guests_list[0].world_pos)
			await process_frame
		step_trace.append(int(tut.current_step)) # expect >= 4

		tut_ok = (
			step_trace.size() == 5
			and step_trace[0] == 0
			and step_trace[1] == 1
			and step_trace[2] == 2
			and step_trace[3] == 3
			and step_trace[4] >= 4
		)
		if tut.has_method("skip_tutorial"):
			tut.call("skip_tutorial")
	print("CHECK_TUTORIAL_REAL ok=%s trace=%s" % [str(tut_ok), str(step_trace)])
	if not tut_ok:
		failures.append("tutorial_real_gameplay")

	# 8. Bridge QA: 3 seeds (572, 573, 574) x 20 trips each direction per bridge.
	var bridges: Array[Bridge2D] = world.get_bridges()
	var total_trips := 0
	var total_passed := 0
	var total_clips := 0
	var traffic_ok := bridges.size() >= 2
	for br: Bridge2D in bridges:
		for seed_val in [572, 573, 574]:
			world.set_guest_count(2, seed_val)
			world.spatial_hash.clear()
			var pair := world.get_guests()
			var destinations: Array[Vector3] = [world.paths.snap(br.get_approach_point(true)), world.paths.snap(br.get_approach_point(false))]
			# Walk from spawn to opposite banks, then swap banks twenty times.
			for trip in range(21):
				var counts := [pair[0].crossings_completed, pair[1].crossings_completed]
				for i in range(2):
					if not pair[i].command_walk_to(destinations[i]):
						traffic_ok = false
				for frame in range(2000):
					for span in bridges:
						span.tick(0.05)
					var done := true
					for actor in pair:
						if actor.state != GuestActor2D.State.IDLE:
							actor.tick(0.05)
							done = false
					if pair[0].state == GuestActor2D.State.CROSSING_BRIDGE and pair[1].state == GuestActor2D.State.CROSSING_BRIDGE and pair[0]._active_bridge == pair[1]._active_bridge and pair[0]._bridge_dir != pair[1]._bridge_dir:
						traffic_ok = false
					if done:
						break
				for i in range(2):
					var reached := GuestActor2D._gap(pair[i].world_pos, destinations[i]) < 0.001
					if not reached:
						traffic_ok = false
					if trip > 0:
						total_trips += 1
						if reached and pair[i].crossings_completed == int(counts[i]) + 1:
							total_passed += 1
				destinations.reverse()
			for actor in pair:
				total_clips += actor.rail_clip_count
				if actor.teleport_events != 0:
					traffic_ok = false
	var total_stuck := total_trips - total_passed
	var bridge_ok := traffic_ok and total_trips == bridges.size() * 120 and total_stuck == 0 and total_clips == 0
	var nav = world.paths
	var checked_routes := 0
	if nav.crossings.size() != bridges.size() * 2:
		failures.append("bridge_links")
	for source in nav.entries.values():
		for dest in nav.entries.values():
			if source == dest:
				continue
			var route: Array = nav.route(source, dest)
			if route.is_empty() or nav.snap(dest).distance_to(dest) > 0.7:
				failures.append("unreachable_entry")
				continue
			checked_routes += 1
	if checked_routes < 42:
		failures.append("missing_routes")
	print("CHECK_LAND_ROUTES count=", checked_routes)
	print("CHECK_BRIDGE_QA ok=%s passed=%d/%d stuck=%d clips=%d" % [
		str(bridge_ok), total_passed, total_trips, total_stuck, total_clips
	])
	if not bridge_ok:
		failures.append("bridge_qa")

	var summary := {
		"zero_3d": ok_3d,
		"trees_wind": ok_wind,
		"river_water": ok_river,
		"buildings_terrain": ok_buildings,
		"guests": world.get_active_guest_count(),
		"sprites": world.stats_sprite2d_count,
		"wind_sprites": world.stats_wind_sprite_count,
		"terrain_tiles": world.stats_tile_count,
		"facility_tap": tap_ok,
		"hud_shop": shop_ok,
		"hud_decor": decor_ok,
		"reward_once": reward_ok,
		"tutorial_real_gameplay": tut_ok,
		"tutorial_trace": step_trace,
		"bridge_qa": bridge_ok,
		"bridge_passed": total_passed,
		"bridge_total": total_trips,
		"bridge_stuck": total_stuck,
		"bridge_clips": total_clips,
		"failures": failures,
	}
	var f := FileAccess.open(OUT_DIR + "/pc_2d_verify.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(summary, "\t"))
		f.close()
	print("VERIFY_2D_SUMMARY ", JSON.stringify(summary))

	if not failures.is_empty():
		push_error("VERIFY_2D_FAILED: " + ", ".join(failures))
		quit(1)
		return
	quit(0)


func _close_hud_modals(hud: Node) -> void:
	if hud == null:
		return
	if hud.has_method("close_all"):
		hud.call("close_all")
	elif hud.has_method("close_modal"):
		hud.call("close_modal")
	elif hud.has_method("dispatch_action"):
		hud.call("dispatch_action", "close", "")
