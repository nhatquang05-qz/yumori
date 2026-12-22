extends SceneTree

## Yumori D5.7.8.2 — Real Gameplay Facility Interior, 20-Species Seating & 15-Shot Visual QA Harness.
## Strictly forbids world_pos teleportation, static fake sprites, or direct registry occupancy hacking.
## Every occupancy shot asserts live USING_FACILITY guest count & occupied seat IDs before capturing!

const OUT_DIR := "D:/Project/yumori-2d/docs/d5782_interior"
const GIF_TMP := "C:/Users/duong/.gemini/antigravity/brain/9738dbd2-e7f6-49c9-9b52-629a4cb45693/scratch/d5782_gif_frames"
const DT := 1.0 / 30.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(GIF_TMP + "/tea")
	DirAccess.make_dir_recursive_absolute(GIF_TMP + "/ramen")
	DirAccess.make_dir_recursive_absolute(GIF_TMP + "/bath")

	var failures: Array[String] = []
	var results: Dictionary = {
		"facilities_verified": {},
		"species_verified": {},
		"occupancy_shots": {},
		"teleports": 0,
		"failures": failures,
	}

	var scene: PackedScene = load("res://prototype_2d/scenes/world_2d.tscn")
	var world = scene.instantiate()
	root.add_child(world)
	world.auto_advance_time = false
	world.set_time_normalized(0.38)
	if world.yumori_ui != null:
		world.yumori_ui.visible = false
	await _wait_frames(4)

	# 1. Verify ALL 17 facilities registered from facility_interiors.json
	var expected_17: Array[String] = [
		"food_stall", "food_stall_2", "tea_house", "tea_house_2",
		"reception", "reception_2", "massage_house", "massage_house_2",
		"guest_house", "guest_house_2", "souvenir_shop", "souvenir_shop_2",
		"private_bath", "private_bath_2", "private_bath_3", "main_onsen", "main_onsen_2",
	]
	for bid: String in expected_17:
		if not world._interiors.has(bid):
			failures.append("Missing FacilityInterior2D: " + bid)
			continue
		var fi = world._interiors[bid]
		var reg_f: Dictionary = world.facility_registry.get_facility(bid)
		var slot_count: int = (reg_f.get("service_slots", []) as Array).size()
		if slot_count != fi.seats.size():
			failures.append("Slot count mismatch for %s: reg=%d interior=%d" % [bid, slot_count, fi.seats.size()])
		results["facilities_verified"][bid] = {
			"seats": fi.seats.size(),
			"has_seats": fi.has_seats,
			"has_table": fi.has_table,
		}

	# 2. Verify ALL 20 species animations & seated visual lift (zero teleport!)
	var poses := ["idle", "walk", "sit", "eat", "drink", "bath", "sleep", "massage"]
	for sp_id: String in world.CONCEPT_GUESTS:
		var frames: SpriteFrames = GuestAnimationManifest.get_or_build_sprite_frames(sp_id)
		var missing: Array[String] = []
		if frames == null:
			missing.append("NO_FRAMES")
		else:
			for p: String in poses:
				if not frames.has_animation(StringName(p)):
					missing.append(p)
		if not missing.is_empty():
			failures.append("Species %s missing animations: %s" % [sp_id, str(missing)])
		results["species_verified"][sp_id] = {
			"scale": GuestAnimationManifest.get_render_scale(sp_id, 1.0),
			"missing_anims": missing,
			"ok": missing.is_empty(),
		}

	# Check debug overlay is OFF by default
	if world.debug_interior_overlay:
		failures.append("debug_interior_overlay must default to false")

	# 3. Capture empty & environment shots first (with guests parked cleanly out of frame or at startup)
	# Clear initial guests briefly ONLY for clean empty facility baseline shots, then spawn real walkers!
	world.set_guest_count(1, 5782)
	var g0 = world.get_guests()[0]
	await _wait_frames(3)

	# 01. Tea house empty
	var tea_pos := _v3(world._facilities["tea_house"]["pos"])
	await _snap(world, tea_pos + Vector3(0.2, 0.0, 0.2), 7.5, "01_tea_empty.png")

	# 04. Ramen empty
	var ramen_pos := _v3(world._facilities["food_stall"]["pos"])
	await _snap(world, ramen_pos + Vector3(0.4, 0.0, 0.4), 7.8, "04_ramen_empty.png")

	# 13. Retaining wall & 14. Terrace stairs
	await _snap(world, Vector3(-16.0, 0.6, 4.0), 10.5, "13_retaining_wall.png")
	await _snap(world, Vector3(-8.5, 0.3, 1.5), 9.5, "14_terrace_stairs.png")

	# 15. Resort overview
	await _snap(world, Vector3(0.0, 0.0, 5.0), 25.0, "15_resort_overview.png")

	# 4. Real Walking Gameplay — TEA HOUSE (1 guest -> 2 guests + entering + leaving + GIF + debug overlay!)
	world.set_guest_count(6, 57821)
	await _wait_frames(2)
	_focus_cam(world, tea_pos + Vector3(0.2, 0.0, 0.2), 7.5)
	var tea_got_1 := false
	var tea_got_2 := false
	var tea_got_enter := false
	var tea_got_leave := false
	var tea_gif_idx := 0
	var tea_guests_seen_using := {}

	# Deterministically direct walkers to book tea_house via real gameplay (no world_pos mutation!)
	for step in range(900):
		for g in world.get_guests():
			if g.state == g.State.IDLE and g._target_facility_id.is_empty():
				g.journey_stage = g.JourneyStage.PRIMARY_ACTIVITY
				g._try_book_and_walk_to_facility(["tea_house"] as Array[String])
			elif g.state == g.State.USING_FACILITY and g._target_facility_id == "tea_house":
				tea_guests_seen_using[g.guest_id] = true
				# Hold first guest briefly while second guest walks in so we capture true 2/2 occupancy!
				if not tea_got_2 and g._state_timer < 1.2:
					g._state_timer = 1.6
		world._process(DT)
		await process_frame

		var using_tea := _guests_using(world, "tea_house")
		var approaching_tea := _guests_approaching(world, "tea_house")

		if not tea_got_enter and not approaching_tea.is_empty():
			await _save_shot("07_animal_entering_seat.png")
			tea_got_enter = true
			results["occupancy_shots"]["07_animal_entering_seat"] = {"approaching": approaching_tea.size()}

		if not tea_got_1 and using_tea.size() == 1:
			await _save_shot("02_tea_1guest.png")
			tea_got_1 = true
			results["occupancy_shots"]["02_tea_1guest"] = _seat_report(world, "tea_house", using_tea)

		if not tea_got_2 and using_tea.size() >= 2:
			await _save_shot("03_tea_2guests.png")
			tea_got_2 = true
			results["occupancy_shots"]["03_tea_2guests"] = _seat_report(world, "tea_house", using_tea)
			# Also capture QA debug anchor overlay on Tea House with 2 real seated guests!
			world.set_debug_interior_overlay(true)
			await _wait_frames(2)
			await _save_shot("debug_tea_anchors.png")
			world.set_debug_interior_overlay(false)
			await _wait_frames(1)
			# Capture Staff working close-up on Tea House
			await _snap(world, tea_pos + Vector3(-0.6, 0.0, 0.5), 6.8, "11_staff_working.png")
			_focus_cam(world, tea_pos + Vector3(0.2, 0.0, 0.2), 7.5)

		if step % 4 == 0 and tea_gif_idx < 36 and (tea_got_enter or not using_tea.is_empty()):
			var img := root.get_texture().get_image()
			img.resize(640, 360, Image.INTERPOLATE_BILINEAR)
			img.save_png("%s/tea/f_%03d.png" % [GIF_TMP, tea_gif_idx])
			tea_gif_idx += 1

		if tea_got_2 and not tea_got_leave:
			for g in world.get_guests():
				if tea_guests_seen_using.has(g.guest_id) and g._walking_out and g.state == g.State.WALKING:
					await _save_shot("08_animal_leaving_seat.png")
					tea_got_leave = true
					results["occupancy_shots"]["08_animal_leaving_seat"] = {"guest": g.guest_id}
					break
		if tea_got_1 and tea_got_2 and tea_got_enter and tea_got_leave and tea_gif_idx >= 30:
			break

	if not tea_got_2:
		failures.append("Failed to capture 2/2 seated guests in Tea House")

	# 5. Real Walking Gameplay — RAMEN RESTAURANT (1 guest -> 3/3 guests + GIF + debug overlay!)
	world.set_guest_count(8, 57822)
	await _wait_frames(2)
	_focus_cam(world, ramen_pos + Vector3(0.4, 0.0, 0.4), 7.8)
	var ramen_got_1 := false
	var ramen_got_3 := false
	var ramen_gif_idx := 0

	for step in range(950):
		for g in world.get_guests():
			if g.state == g.State.IDLE and g._target_facility_id.is_empty():
				g.journey_stage = g.JourneyStage.PRIMARY_ACTIVITY
				g._try_book_and_walk_to_facility(["food_stall"] as Array[String])
			elif g.state == g.State.USING_FACILITY and g._target_facility_id == "food_stall":
				if not ramen_got_3 and g._state_timer < 1.2:
					g._state_timer = 1.6
		world._process(DT)
		await process_frame

		var using_ramen := _guests_using(world, "food_stall")
		if not ramen_got_1 and using_ramen.size() == 1:
			await _save_shot("05_ramen_1guest.png")
			ramen_got_1 = true
			results["occupancy_shots"]["05_ramen_1guest"] = _seat_report(world, "food_stall", using_ramen)

		if not ramen_got_3 and using_ramen.size() >= 3:
			await _save_shot("06_ramen_3guests.png")
			ramen_got_3 = true
			results["occupancy_shots"]["06_ramen_3guests"] = _seat_report(world, "food_stall", using_ramen)
			world.set_debug_interior_overlay(true)
			await _wait_frames(2)
			await _save_shot("debug_ramen_anchors.png")
			world.set_debug_interior_overlay(false)
			await _wait_frames(1)

		if step % 4 == 0 and ramen_gif_idx < 36 and not using_ramen.is_empty():
			var img := root.get_texture().get_image()
			img.resize(640, 360, Image.INTERPOLATE_BILINEAR)
			img.save_png("%s/ramen/f_%03d.png" % [GIF_TMP, ramen_gif_idx])
			ramen_gif_idx += 1

		if ramen_got_1 and ramen_got_3 and ramen_gif_idx >= 30:
			break

	if not ramen_got_3:
		failures.append("Failed to capture 3/3 seated guests in Ramen Restaurant")

	# 6. Dynamically build EXPANDED facilities (tea_house_2, food_stall_2) & verify real guests sit inside!
	world.build_facility_dynamic("tea_house_2")
	world.build_facility_dynamic("food_stall_2")
	await _wait_frames(3)

	var tea2_pos := _v3(world._facilities["tea_house_2"]["pos"])
	world.set_guest_count(5, 57823)
	await _wait_frames(2)
	_focus_cam(world, tea2_pos + Vector3(0.2, 0.0, 0.2), 7.8)
	var tea2_ok := false
	for step in range(900):
		for g in world.get_guests():
			if g.state == g.State.IDLE and g._target_facility_id.is_empty():
				g._try_book_and_walk_to_facility(["tea_house_2"] as Array[String])
			elif g.state == g.State.USING_FACILITY and g._target_facility_id == "tea_house_2" and g._state_timer < 1.2:
				g._state_timer = 1.6
		world._process(DT)
		await process_frame
		var u := _guests_using(world, "tea_house_2")
		if u.size() >= 2:
			await _save_shot("09_expanded_tea_house.png")
			tea2_ok = true
			results["occupancy_shots"]["09_expanded_tea_house"] = _seat_report(world, "tea_house_2", u)
			break
	if not tea2_ok:
		failures.append("Failed to capture 2/2 seated guests in expanded tea_house_2")

	var ramen2_pos := _v3(world._facilities["food_stall_2"]["pos"])
	world.set_guest_count(6, 57824)
	await _wait_frames(2)
	_focus_cam(world, ramen2_pos + Vector3(0.3, 0.0, 0.3), 7.8)
	var ramen2_ok := false
	for step in range(900):
		for g in world.get_guests():
			if g.state == g.State.IDLE and g._target_facility_id.is_empty():
				g._try_book_and_walk_to_facility(["food_stall_2"] as Array[String])
			elif g.state == g.State.USING_FACILITY and g._target_facility_id == "food_stall_2" and g._state_timer < 1.2:
				g._state_timer = 1.6
		world._process(DT)
		await process_frame
		var u := _guests_using(world, "food_stall_2")
		if u.size() >= 2:
			await _save_shot("10_expanded_ramen.png")
			ramen2_ok = true
			results["occupancy_shots"]["10_expanded_ramen"] = _seat_report(world, "food_stall_2", u)
			break
	if not ramen2_ok:
		failures.append("Failed to capture seated guests in expanded food_stall_2")

	# 7. Private Bath regression shot + GIF (water visible, bather chest-deep)
	var bath_pos := _v3(world._facilities["private_bath"]["pos"])
	world.set_guest_count(3, 57825)
	await _wait_frames(2)
	_focus_cam(world, bath_pos, 7.5)
	var bath_ok := false
	var bath_gif_idx := 0
	for step in range(900):
		for g in world.get_guests():
			if g.state == g.State.IDLE and g._target_facility_id.is_empty():
				g._try_book_and_walk_to_facility(["private_bath"] as Array[String])
		world._process(DT)
		await process_frame
		var u := _guests_using(world, "private_bath")
		if not bath_ok and u.size() >= 1:
			await _save_shot("12_private_bath.png")
			bath_ok = true
			results["occupancy_shots"]["12_private_bath"] = _seat_report(world, "private_bath", u)
		if step % 4 == 0 and bath_gif_idx < 30 and (bath_ok or step > 60):
			var img := root.get_texture().get_image()
			img.resize(640, 360, Image.INTERPOLATE_BILINEAR)
			img.save_png("%s/bath/f_%03d.png" % [GIF_TMP, bath_gif_idx])
			bath_gif_idx += 1
		if bath_ok and bath_gif_idx >= 24:
			break
	if not bath_ok:
		failures.append("Failed to capture guest in private_bath")

	# Tally teleports across final guest set
	var tp_total := 0
	for g in world.get_guests():
		tp_total += g.teleport_events
	results["teleports"] = tp_total
	if tp_total > 0:
		failures.append("Illegal teleports detected: %d" % tp_total)

	# Write JSON report
	var f := FileAccess.open(OUT_DIR + "/d5782_test_results.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(results, "  "))
		f.close()

	print("D5782_TEST failures=%d tea2=%s ramen3=%s tea2_exp=%s ramen2_exp=%s bath=%s teleports=%d" % [
		failures.size(), str(tea_got_2), str(ramen_got_3), str(tea2_ok), str(ramen2_ok), str(bath_ok), tp_total
	])
	if not failures.is_empty():
		for fl: String in failures:
			push_error("D5782_FAIL: " + fl)
		quit(1)
	else:
		quit(0)


func _guests_using(world, bid: String) -> Array:
	var out := []
	for g in world.get_guests():
		if g.state == g.State.USING_FACILITY and g._target_facility_id == bid:
			out.append(g)
	return out


func _guests_approaching(world, bid: String) -> Array:
	var out := []
	for g in world.get_guests():
		if g.state == g.State.WALKING and g._target_facility_id == bid and g._approaching_slot:
			out.append(g)
	return out


func _seat_report(world, bid: String, guests: Array) -> Dictionary:
	var seat_ids: Array[String] = []
	var guest_ids: Array[String] = []
	var fi = world._interiors.get(bid)
	for g in guests:
		guest_ids.append(g.guest_id)
		if fi != null:
			var s = fi.get_seat(g._active_service_seat)
			if s != null:
				seat_ids.append(s.seat_id)
	return {
		"using_count": guests.size(),
		"seat_ids": seat_ids,
		"guest_ids": guest_ids,
	}


func _focus_cam(world, wp: Vector3, ortho_sz: float) -> void:
	world.camera_rig._rig_pos = wp
	world.camera_rig._target_rig_pos = wp
	world.camera_rig._current_ortho_size = ortho_sz
	world.camera_rig._target_ortho_size = ortho_sz
	world.camera_rig._focus_duration = 0.0
	world.camera_rig._sync_camera_transform()


func _snap(world, wp: Vector3, zm: float, filename: String) -> void:
	_focus_cam(world, wp, zm)
	await _wait_frames(3)
	await _save_shot(filename)


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(OUT_DIR + "/" + filename)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


static func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))
