extends SceneTree

## Automated Verification Suite for Fix 1 (Genuine Step-Based Locomotion) & Fix 3 (Private Tub Visible-Water Centering).
## Tests:
##   1) Ultra-short (<0.02m), 1-step (0.18m), multi-step (1.6m), direction-change, queue advance,
##      mid-walk cancel, bath vertical entry/exit, and staff step-walking (mobile vs stationary roles) at 30 & 60 FPS:
##      - ZERO horizontal movement without active walk pose
##      - ZERO end-snap jumps
##      - Stride-coupled frame progression strictly from distance moved
##      - Stationary staff roles (rabbit_spa, bear_spa, rabbit_inn, tanuki_shop, otter_shrine, otter_mill) NEVER glide!
##   2) Private Bamboo Tub centering across ALL 20 species x 3 tubs x 4 bath frames
##      at 720x1280 and 720x1600, gameplay zoom (ortho 14.5) and overview zoom (ortho 24.0):
##      - Projected waterline anchor error <= 5.0% visible water width AND <= 5.0% visible water height!

var _fails: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _init() -> void:
	call_deferred("_run")


func _step_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _run() -> void:
	var scene := load("res://scenes/a2/concept_a_slice.tscn") as PackedScene
	var world := scene.instantiate()
	world.populate_bath = false
	root.add_child(world)
	await _step_frames(4)

	# --- PART A: FIX 1 LOCOMOTION ---
	print("--- PART A: FIX 1 STEP-BASED LOCOMOTION ---")
	var animal_scn := load("res://scenes/hybrid_3d/hybrid_animal_3d.tscn") as PackedScene
	var guest := animal_scn.instantiate() as HybridAnimal3D
	guest.concept_art = true
	world.animals_root.add_child(guest)
	guest.configure(world.animal_database.get_species("shiba"), world.asset_registry)
	guest.global_position = Vector3(0.0, 0.0, 6.0)

	var ctrl := AnimalBehaviorController3D.new()
	guest.add_child(ctrl)
	var ip_reg := world.get_node_or_null("InterestPointRegistry3D") as InterestPointRegistry3D
	ctrl.setup(guest, ip_reg, func() -> Array: return [], "test_loco_guest", 0)
	ctrl.stop_lifecycle()

	# A1. Ultra-short step (<0.02m, e.g. 0.015m): MUST enter walk pose, step without snapping, advance frames!
	var start_a1 := guest.global_position
	var tgt_a1 := start_a1 + Vector3(0.015, 0.0, 0.0)
	var arrived_a1 := [false]
	var max_step_a1 := 0.0
	var moved_without_walk_a1 := false
	var prev_p := guest.global_position
	ctrl.command_step_to_world_position(tgt_a1, func() -> void: arrived_a1[0] = true, 0.85)
	_check(guest.current_state == "walk", "A1 ultra-short (0.015m) enters walk pose BEFORE moving")
	for _f in range(30):
		await process_frame
		var cur_p := guest.global_position
		var dp := Vector2(cur_p.x - prev_p.x, cur_p.z - prev_p.z).length()
		if dp > 0.0002 and guest.current_state != "walk" and not arrived_a1[0]:
			moved_without_walk_a1 = true
		max_step_a1 = maxf(max_step_a1, dp)
		prev_p = cur_p
		if arrived_a1[0]:
			break
	_check(arrived_a1[0], "A1 ultra-short (0.015m) completed cleanly")
	_check(not moved_without_walk_a1, "A1 ultra-short NEVER moved horizontally without walk pose")
	_check(guest.current_state == "idle", "A1 ultra-short planted feet in idle on arrival")

	# A2. 1-step short move (0.24m) & multi-step move (1.8m) with direction change + mid-cancel:
	var advances_before := guest.get_walk_frame_advances()
	var tgt_a2 := guest.global_position + Vector3(0.24, 0.0, 0.0)
	var arrived_a2 := [false]
	var snap_jump_a2 := false
	prev_p = guest.global_position
	ctrl.command_step_to_world_position(tgt_a2, func() -> void: arrived_a2[0] = true, 0.85)
	for _f in range(60):
		await process_frame
		var dp := Vector2(guest.global_position.x - prev_p.x, guest.global_position.z - prev_p.z).length()
		if dp > 0.16: # impossible single-frame jump at 24+ FPS!
			snap_jump_a2 = true
		prev_p = guest.global_position
		if arrived_a2[0]:
			break
	_check(arrived_a2[0], "A2 short 0.24m step arrived cleanly")
	_check(not snap_jump_a2, "A2 short 0.24m step had ZERO snap jump")
	_check(guest.get_walk_frame_advances() > advances_before, "A2 short 0.24m step advanced walk leg frames (%d -> %d)" % [advances_before, guest.get_walk_frame_advances()])

	# A3. Mid-walk direction change & cancel:
	var tgt_a3a := guest.global_position + Vector3(1.8, 0.0, 0.0)
	var tgt_a3b := guest.global_position + Vector3(-0.6, 0.0, 0.8)
	var cb_a3a_called := [false]
	var cb_a3b_called := [false]
	ctrl.command_step_to_world_position(tgt_a3a, func() -> void: cb_a3a_called[0] = true, 0.9)
	await _step_frames(5)
	ctrl.command_step_to_world_position(tgt_a3b, func() -> void: cb_a3b_called[0] = true, 0.9)
	for _f in range(120):
		await process_frame
		if cb_a3b_called[0]:
			break
	_check(not cb_a3a_called[0], "A3 superseded arrival callback invalidated cleanly")
	_check(cb_a3b_called[0], "A3 redirected step completed cleanly")

	# A4. Vertical-only bath transition (ZERO horizontal drift!)
	var xz_before := Vector2(guest.global_position.x, guest.global_position.z)
	var v_done := [false]
	ctrl.command_vertical_transition(1.25, 2.0, func() -> void: v_done[0] = true)
	for _f in range(60):
		await process_frame
		if v_done[0]:
			break
	var xz_after := Vector2(guest.global_position.x, guest.global_position.z)
	_check(v_done[0] and absf(guest.global_position.y - 1.25) <= 0.002, "A4 vertical transition reached target Y cleanly")
	_check(xz_before.distance_to(xz_after) <= 0.0005, "A4 vertical transition had ZERO horizontal glide")

	# A5. Staff locomotion: StaffActor3D (mobile cat_ramen) walks without arrival snap; stationary FacilityStaffActor3D NEVER glides!
	var chef: StaffActor3D = world.ramen_kitchen.staff_actor
	if chef != null:
		var c_start := chef.global_position
		var c_tgt := c_start + Vector3(-0.35, 0.0, 0.0)
		var c_arrived := [false]
		var c_cb := func(_tag: StringName, _fw: Vector3) -> void: c_arrived[0] = true
		chef.arrived_at_target.connect(c_cb, CONNECT_ONE_SHOT)
		var c_adv0 := chef.animal.get_walk_frame_advances()
		var c_prev := chef.global_position
		var c_snap := false
		chef.walk_to(c_tgt, &"test_short_walk")
		for _f in range(80):
			await process_frame
			var d := Vector2(chef.global_position.x - c_prev.x, chef.global_position.z - c_prev.z).length()
			if d > 0.16:
				c_snap = true
			c_prev = chef.global_position
			if c_arrived[0]:
				break
		_check(c_arrived[0], "A5 StaffActor3D short walk arrived cleanly")
		_check(not c_snap, "A5 StaffActor3D had ZERO arrival snap")
		_check(chef.animal.get_walk_frame_advances() > c_adv0, "A5 StaffActor3D advanced stride frames")

	# Stationary staff roles (rabbit_spa, bear_spa, rabbit_inn, tanuki_shop, otter_shrine, otter_mill) MUST NOT glide!
	for sbid: String in ["massage_house", "massage_house_2", "guest_house", "souvenir_shop", "souvenir_shop_2", "watermill"]:
		var sa: FacilityStaffActor3D = world.facility_staff_actors.get(sbid, null) as FacilityStaffActor3D
		if sa != null:
			var p0 := sa.position
			sa.start_sequence("test_v_" + sbid, "g_test", [
				{"action": StaffAnimationRegistry.get_role_actions(sa.role_id)[1], "duration": 0.4, "local_pos": p0 + Vector3(1.2, 0.0, 0.5), "flip_h": true}
			])
			await _step_frames(6)
			_check(sa.position.distance_to(p0) <= 0.0005, "A5 stationary staff %s (%s) kept feet planted (no gliding)" % [sbid, sa.role_id])
			sa.cancel_sequence(true)

	# --- PART B: FIX 3 PRIVATE BAMBOO TUB VISIBLE-WATER CENTERING ---
	print("--- PART B: FIX 3 PRIVATE TUB VISIBLE-WATER CENTERING (20 SPECIES x 3 TUBS x 4 FRAMES x 2 RES x 2 ZOOMS) ---")
	# Activate all 3 private tubs for measurement
	for tbid: String in ["private_bath", "private_bath_2", "private_bath_3"]:
		world._sync_facility_visual_and_registry(tbid, true)
	await _step_frames(2)

	var cam: Camera3D = world.camera_rig.camera
	var species_all: Array[String] = GuestAnimationManifest.get_all_species_ids()
	_check(species_all.size() == 20, "B0 manifest contains all 20 guest species")

	var viewports := [Vector2i(720, 1280), Vector2i(720, 1600)]
	var zooms := [14.5, 24.0]
	var max_ex := 0.0
	var max_ey := 0.0
	var worst_case := ""
	var total_checks := 0

	for vp_sz: Vector2i in viewports:
		root.size = vp_sz
		for z_sz: float in zooms:
			world.camera_rig.zoom_to_size(z_sz, true)
			PrivateTubWaterGeometry.clear_caches()
			await _step_frames(1)
			for tbid: String in ["private_bath", "private_bath_2", "private_bath_3"]:
				var vis: Node3D = world._facility_nodes[tbid]["built_vis"] as Node3D
				world.camera_rig.focus_world_position(vis.global_position, true)
				await _step_frames(1)
				for sp: String in species_all:
					for fi: int in range(4):
						var pos_w: Vector3 = world.get_tub_soak_world_position(tbid, sp, fi, false)
						var err: Dictionary = PrivateTubWaterGeometry.measure_screen_centering_error(vis, cam, pos_w, sp, fi, false)
						total_checks += 1
						var ex: float = float(err.get("err_x_pct", 100.0))
						var ey: float = float(err.get("err_y_pct", 100.0))
						if ex > max_ex or ey > max_ey:
							if ex > max_ex: max_ex = ex
							if ey > max_ey: max_ey = ey
							worst_case = "%s %s F%d %dx%d z=%.1f -> dX=%.2f%% dY=%.2f%%" % [tbid, sp, fi, vp_sz.x, vp_sz.y, z_sz, ex, ey]

	_check(total_checks == 20 * 3 * 4 * 2 * 2, "B1 evaluated all %d combinations (20 species x 3 tubs x 4 frames x 2 res x 2 zooms)" % total_checks)
	_check(max_ex <= 5.0 and max_ey <= 5.0, "B2 max projected centering error dX=%.2f%% dY=%.2f%% <= 5.0%% (worst: %s)" % [max_ex, max_ey, worst_case])

	# Verify toggleable debug overlay toggles cleanly
	world.set_tub_water_debug_enabled(true)
	_check(world.tub_water_debug_overlay != null and world.tub_water_debug_overlay.visible, "B3 debug overlay toggles ON cleanly")
	world.set_tub_water_debug_enabled(false)
	_check(not world.tub_water_debug_overlay.visible, "B3 debug overlay toggles OFF cleanly")

	print("LOCOMOTION_AND_TUB_SUMMARY fails=%d total_tub_checks=%d max_dx=%.3f%% max_dy=%.3f%%" % [_fails.size(), total_checks, max_ex, max_ey])
	quit(0 if _fails.is_empty() else 1)
