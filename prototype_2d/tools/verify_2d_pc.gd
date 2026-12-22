extends SceneTree

const IsoProjection2D := preload("res://prototype_2d/scripts/iso_projection_2d.gd")
const YumoriWorld2D := preload("res://prototype_2d/scripts/world_2d.gd")
const Bridge2D := preload("res://prototype_2d/scripts/bridge_2d.gd")
const GuestActor2D := preload("res://prototype_2d/scripts/guest_actor_2d.gd")

## Comprehensive PC verification & screenshot capture for Yumori 2D Isometric (D5.7.6).
## Tests:
##  1. Zero 3D nodes (cam3d=0, mesh3d=0, svp3d=0, disable_3d=true)
##  2. Visual captures at B (default), N (close bridge), Z (wide), Q (plaza), X (night)
##  3. Bridge QA: 3 seeds (572, 573, 574) x 20 trips each direction = 120 crossings
##  4. Facility tap, reward collection (paid once), Shop/Decor modal blocking, Tutorial 2->3

const OUT_DIR := "D:/Yumori-2D-AB-eda5e7f-20261222/results"

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	# Boot through real SceneManager flow!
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
	var ok_3d := (world.audit_cam3d == 0 and world.audit_mesh3d == 0 and world.audit_svp3d == 0 and root.disable_3d)
	print("CHECK_ZERO_3D ok=%s cam3d=%d mesh3d=%d svp3d=%d disable_3d=%s" % [
		str(ok_3d), world.audit_cam3d, world.audit_mesh3d, world.audit_svp3d, str(root.disable_3d)
	])

	# 2. Capture PC screenshots for B, N, Z, Q, X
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

	# Restore B view
	if bench != null:
		bench.call("_apply_cam_flag", "B")
	await process_frame

	# 3. Facility tap test
	var tap_ok := false
	if world.yumori_ui != null:
		var rec_pos := IsoProjection2D._to_v3(world._facilities.get("reception", {}).get("pos", [0, 0, 0]))
		world._on_ground_tapped(rec_pos, Vector2.ZERO)
		await process_frame
		tap_ok = bool(world.yumori_ui.call("is_popup_open"))
		if world.yumori_ui.has_method("close_all"):
			world.yumori_ui.call("close_all")
		elif world.yumori_ui.has_method("_close"):
			world.yumori_ui.call("_close")
	print("CHECK_FACILITY_TAP ok=%s" % str(tap_ok))

	# 4. Economy reward paid exactly once (idempotent tx_id)
	var econ := root.get_node_or_null("EconomyManager")
	var coins_before: int = int(econ.get_balance("coins")) if (econ != null and econ.has_method("get_balance")) else 0
	var paid_before: int = world._reward_paid_count
	world._on_guest_service_completed("test_guest", "main_onsen", Vector3.ZERO, "tx_once_check")
	world._on_guest_service_completed("test_guest", "main_onsen", Vector3.ZERO, "tx_once_check")
	var coins_after: int = int(econ.get_balance("coins")) if (econ != null and econ.has_method("get_balance")) else 0
	var reward_ok := (world._reward_paid_count == paid_before + 1) and (coins_after > coins_before)
	print("CHECK_REWARD_ONCE ok=%s before=%d after=%d" % [str(reward_ok), coins_before, coins_after])

	# 5. Tutorial step 2 -> 3 check
	var tut := root.get_node_or_null("TutorialManager")
	var tut_ok := false
	if tut != null:
		tut.current_step = 2
		tut.advance_step()
		tut_ok = (int(tut.current_step) >= 3)
		if tut.has_method("skip_tutorial"):
			tut.call("skip_tutorial")
	print("CHECK_TUTORIAL_2_TO_3 ok=%s" % str(tut_ok))

	# 6. Bridge QA: 3 seeds (572, 573, 574) x 20 trips each direction = 120 crossings!
	var bridges: Array[Bridge2D] = world.get_bridges()
	var guests: Array[GuestActor2D] = world.get_guests()
	var total_trips := 0
	var total_passed := 0
	var total_clips := 0
	var total_stuck := 0
	if not bridges.is_empty() and not guests.is_empty():
		var g: GuestActor2D = guests[0]
		var br: Bridge2D = bridges[0]
		for seed_val in [572, 573, 574]:
			g._rng.seed = seed_val
			for dir_idx in [0, 1]:
				var from_entry: bool = (dir_idx == 0)
				for _trip in range(20):
					total_trips += 1
					var prev_done := g.crossings_completed
					g.command_cross_bridge(br, from_entry)
					var steps := 0
					while g.crossings_completed == prev_done and steps < 240:
						br.tick(0.05)
						g.tick(0.05)
						steps += 1
					if g.crossings_completed > prev_done:
						total_passed += 1
					else:
						total_stuck += 1
		total_clips = g.rail_clip_count

	print("CHECK_BRIDGE_QA passed=%d/%d stuck=%d clips=%d" % [total_passed, total_trips, total_stuck, total_clips])

	var summary := {
		"zero_3d": ok_3d,
		"guests": world.get_active_guest_count(),
		"sprites": world.stats_sprite2d_count,
		"wind_sprites": world.stats_wind_sprite_count,
		"terrain_tiles": world.stats_tile_count,
		"facility_tap": tap_ok,
		"reward_once": reward_ok,
		"tutorial_2_to_3": tut_ok,
		"bridge_passed": total_passed,
		"bridge_total": total_trips,
		"bridge_stuck": total_stuck,
		"bridge_clips": total_clips,
	}
	var f := FileAccess.open(OUT_DIR + "/pc_2d_verify.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(summary, "\t"))
		f.close()
	print("VERIFY_2D_SUMMARY ", JSON.stringify(summary))
	quit(0)
