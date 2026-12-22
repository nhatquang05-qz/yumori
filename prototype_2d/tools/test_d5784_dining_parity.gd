extends SceneTree

## Yumori D5.7.8.4 — verify the existing 3D guest actions and 3D dining markers.
## Real walking gameplay only (0 teleports, waits for smooth _visual_seat_y settle before capturing!).

const OUT_DIR := "user://d5784_parity"
const GIF_TMP := "user://d5784_parity/frames"
const DT := 1.0 / 30.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(GIF_TMP + "/ramen")
	DirAccess.make_dir_recursive_absolute(GIF_TMP + "/tea")

	var failures: Array[String] = []
	var results: Dictionary = {
		"species_20_check": {},
		"observed_wait": {},
		"ramen_main_3of3": {},
		"ramen_exp_2of2": {},
		"tea_main_2of2": {},
		"tea_exp_2of2": {},
		"teleports": 0,
		"failures": failures,
	}

	var scene: PackedScene = load("res://prototype_2d/scenes/world_2d.tscn")
	var world = scene.instantiate()
	root.add_child(world)
	world.set_process(false) # Manual fixed ticks only, no second automatic tick.
	world.auto_advance_time = false
	world.set_time_normalized(0.38)
	if world.yumori_ui != null:
		world.yumori_ui.visible = false
	await _wait_frames(4)

	# 1. Verify ALL 20 species have zero missing required animations
	var req := ["idle", "walk", "sit", "eat", "drink", "bath", "sleep", "massage"]
	for sp_id: String in world.CONCEPT_GUESTS:
		var frames: SpriteFrames = GuestAnimationManifest.get_or_build_sprite_frames(sp_id)
		var miss: Array[String] = []
		if frames == null:
			miss.append("NO_FRAMES")
		else:
			for a: String in req:
				if not frames.has_animation(StringName(a)):
					miss.append(a)
		if not miss.is_empty():
			failures.append("Species %s missing required anims: %s" % [sp_id, str(miss)])
		results["species_20_check"][sp_id] = miss.is_empty()
		if frames != null and (frames.has_animation(&"eat_back") or frames.has_animation(&"sit_back")):
			failures.append("Unexpected directional sheet for " + sp_id)

	var tp := 0
	# Extend only the screenshot overlap after handoff. This is not a throughput test.
	# Verify Tea House empty with rectangular brew counter first
	world.set_guest_count(1, 57840)
	await _wait_frames(3)
	var tea_pos := _v3(world._facilities["tea_house"]["pos"])
	await _snap(world, tea_pos + Vector3(0.2, 0.0, 0.2), 7.5, "05_tea_main_empty.png")

	# 2. MAIN RAMEN (food_stall) — 3/3 guests (shiba, capybara, rabbit) + full interaction GIF + debug anchors
	for previous in world.get_guests():
		tp += previous.teleport_events
	world.set_guest_count(3, 57841) # CONCEPT_GUESTS[0..2] = shiba, capybara, rabbit!
	await _wait_frames(2)
	var ramen_pos := _v3(world._facilities["food_stall"]["pos"])
	_cam(world, ramen_pos + Vector3(0.4, 0.0, 0.4), 7.6)
	var ramen_captured := false
	var ramen_left := false
	var ramen_gif := 0
	var ramen_seen := {}

	for step in range(3000):
		for g in world.get_guests():
			if g.state == g.State.IDLE and g._target_facility_id.is_empty():
				g.journey_stage = g.JourneyStage.PRIMARY_ACTIVITY
				g._try_book_and_walk_to_facility(["food_stall"] as Array[String])
			elif g.state == g.State.USING_FACILITY and g._target_facility_id == "food_stall":
				ramen_seen[g.guest_id] = true
				if not ramen_captured and not g.awaiting_meal and g._state_timer < 1.2:
					g._state_timer = 1.6
		world._process(DT)
		for visitor in world.get_guests():
			if visitor.awaiting_meal and visitor.anim_sprite.animation == &"sit":
				results["observed_wait"][visitor._target_facility_id] = true
		await process_frame

		var using_r := _guests_using_settled(world, "food_stall")
		if step % 6 == 0 and ramen_gif < 180 and not ramen_seen.is_empty():
			_save_gif_frame(GIF_TMP + "/ramen", ramen_gif)
			ramen_gif += 1

		if not ramen_captured and using_r.size() >= 3:
			await _save_shot("01_ramen_main_3of3.png")
			ramen_captured = true
			results["ramen_main_3of3"] = _detailed_report(world, "food_stall", using_r)
			# Check all three guests with the same 3D animation set.
			for g in using_r:
				if g.species_id == "shiba":
					await _snap(world, g.world_pos + Vector3(0.0, 0.3, 0.0), 5.2, "02_shiba_closeup.png")
				elif g.species_id == "rabbit":
					await _snap(world, g.world_pos + Vector3(0.0, 0.3, 0.0), 5.2, "03_rabbit_closeup.png")
				elif g.species_id == "capybara":
					await _snap(world, g.world_pos + Vector3(0.0, 0.3, 0.0), 5.2, "04_capybara_closeup.png")
			_cam(world, ramen_pos + Vector3(0.4, 0.0, 0.4), 7.6)
			world.set_debug_interior_overlay(true)
			await _wait_frames(2)
			await _save_shot("debug_ramen_anchors_5784.png")
			world.set_debug_interior_overlay(false)
			await _wait_frames(1)

		if ramen_captured and not ramen_left:
			for g in world.get_guests():
				if ramen_seen.has(g.guest_id) and g._walking_out and g.state == g.State.WALKING:
					ramen_left = true
					break
		if ramen_captured and ramen_left and ramen_gif >= 36:
			break

	if not ramen_captured:
		failures.append("Main Ramen did not reach 3/3 settled guests")

	# 3. EXPANDED RAMEN — two CounterSpots, with a third guest queued.
	world.build_facility_dynamic("food_stall_2")
	world.build_facility_dynamic("tea_house_2")
	await _wait_frames(3)
	var ramen2_pos := _v3(world._facilities["food_stall_2"]["pos"])
	for previous in world.get_guests():
		tp += previous.teleport_events
	world.set_guest_count(3, 57842)
	await _wait_frames(2)
	_cam(world, ramen2_pos + Vector3(0.3, 0.0, 0.3), 7.6)
	var ramen2_captured := false
	for step in range(3000):
		for g in world.get_guests():
			if g.state == g.State.IDLE and g._target_facility_id.is_empty():
				g._try_book_and_walk_to_facility(["food_stall_2"] as Array[String])
			elif g.state == g.State.USING_FACILITY and g._target_facility_id == "food_stall_2" and not ramen2_captured and not g.awaiting_meal and g._state_timer < 1.2:
				g._state_timer = 1.6
		world._process(DT)
		for visitor in world.get_guests():
			if visitor.awaiting_meal and visitor.anim_sprite.animation == &"sit":
				results["observed_wait"][visitor._target_facility_id] = true
		await process_frame
		var using_r2 := _guests_using_settled(world, "food_stall_2")
		if using_r2.size() == 2:
			await _save_shot("08_ramen_expanded_2of2.png")
			ramen2_captured = true
			results["ramen_exp_2of2"] = _detailed_report(world, "food_stall_2", using_r2)
			break
	if not ramen2_captured:
		failures.append("Expanded Ramen (food_stall_2) did not reach 2/2 settled guests")

	# 4. MAIN TEA HOUSE (tea_house) — 2/2 guests + brew counter + wagashi + full GIF + debug anchors
	for previous in world.get_guests():
		tp += previous.teleport_events
	world.set_guest_count(4, 57843)
	await _wait_frames(2)
	_cam(world, tea_pos + Vector3(0.2, 0.0, 0.2), 7.5)
	var tea1_captured := false
	var tea1_left := false
	var tea_gif := 0
	var tea_seen := {}
	for step in range(3000):
		for g in world.get_guests():
			if g.state == g.State.IDLE and g._target_facility_id.is_empty():
				g._try_book_and_walk_to_facility(["tea_house"] as Array[String])
			elif g.state == g.State.USING_FACILITY and g._target_facility_id == "tea_house":
				tea_seen[g.guest_id] = true
				if not tea1_captured and not g.awaiting_meal and g._state_timer < 1.2:
					g._state_timer = 1.6
		world._process(DT)
		for visitor in world.get_guests():
			if visitor.awaiting_meal and visitor.anim_sprite.animation == &"sit":
				results["observed_wait"][visitor._target_facility_id] = true
		await process_frame
		if step % 6 == 0 and tea_gif < 180 and not tea_seen.is_empty():
			_save_gif_frame(GIF_TMP + "/tea", tea_gif)
			tea_gif += 1
		var u1 := _guests_using_settled(world, "tea_house")
		if not tea1_captured and u1.size() >= 2:
			await _save_shot("06_tea_main_2of2_polished.png")
			tea1_captured = true
			results["tea_main_2of2"] = _detailed_report(world, "tea_house", u1)
			world.set_debug_interior_overlay(true)
			await _wait_frames(2)
			await _save_shot("debug_tea_anchors_5784.png")
			world.set_debug_interior_overlay(false)
			await _wait_frames(1)
		if tea1_captured and not tea1_left:
			for g in world.get_guests():
				if tea_seen.has(g.guest_id) and g._walking_out and g.state == g.State.WALKING:
					tea1_left = true
					break
		if tea1_captured and tea1_left and tea_gif >= 34:
			break
	if not tea1_captured:
		failures.append("Main Tea House did not reach 2/2 settled guests")

	# 5. EXPANDED TEA HOUSE (tea_house_2) — 2/2 guests + brew counter + wagashi
	var tea2_pos := _v3(world._facilities["tea_house_2"]["pos"])
	for previous in world.get_guests():
		tp += previous.teleport_events
	world.set_guest_count(4, 57844)
	await _wait_frames(2)
	_cam(world, tea2_pos + Vector3(0.2, 0.0, 0.2), 7.6)
	var tea2_captured := false
	for step in range(3000):
		for g in world.get_guests():
			if g.state == g.State.IDLE and g._target_facility_id.is_empty():
				g._try_book_and_walk_to_facility(["tea_house_2"] as Array[String])
			elif g.state == g.State.USING_FACILITY and g._target_facility_id == "tea_house_2" and not tea2_captured and not g.awaiting_meal and g._state_timer < 1.2:
				g._state_timer = 1.6
		world._process(DT)
		for visitor in world.get_guests():
			if visitor.awaiting_meal and visitor.anim_sprite.animation == &"sit":
				results["observed_wait"][visitor._target_facility_id] = true
		await process_frame
		var u2 := _guests_using_settled(world, "tea_house_2")
		if u2.size() >= 2:
			await _save_shot("07_tea_expanded_2of2_polished.png")
			tea2_captured = true
			results["tea_exp_2of2"] = _detailed_report(world, "tea_house_2", u2)
			break
	if not tea2_captured:
		failures.append("Expanded Tea House (tea_house_2) did not reach 2/2 settled guests")

	for g in world.get_guests():
		tp += g.teleport_events
	for id: String in ["tea_house", "tea_house_2", "food_stall", "food_stall_2"]:
		if not results["observed_wait"].has(id):
			failures.append("No sit phase observed at " + id)
		var expected := 3 if id == "food_stall" else 2
		if world._interiors[id].seats.size() != expected:
			failures.append("Wrong capacity at " + id)
	for key: String in ["ramen_main_3of3", "ramen_exp_2of2", "tea_main_2of2", "tea_exp_2of2"]:
		var want := "eat" if key.begins_with("ramen") else "drink"
		for row in results[key].get("guests", []):
			if row["played_anim"] != want:
				failures.append("Unexpected animation at " + key)
	results["teleports"] = tp
	if tp > 0:
		failures.append("Illegal teleports: %d" % tp)

	var f := FileAccess.open(OUT_DIR + "/d5784_test_results.json", FileAccess.WRITE)
	if f == null:
		failures.append("Could not write QA results")
	else:
		f.store_string(JSON.stringify(results, "  "))
		f.close()

	print("D5784_TEST failures=%d ramen1=%s ramen2=%s tea1=%s tea2=%s teleports=%d" % [
		failures.size(), str(ramen_captured), str(ramen2_captured), str(tea1_captured), str(tea2_captured), tp
	])
	if not failures.is_empty():
		for fl: String in failures:
			push_error("D5784_FAIL: " + fl)
		quit(1)
	else:
		quit(0)


func _guests_using_settled(world, bid: String) -> Array:
	var out := []
	for g in world.get_guests():
		if g.state == g.State.USING_FACILITY and g._target_facility_id == bid:
			if not g.awaiting_meal and absf(g._visual_seat_y - g._target_seat_y) <= 0.01:
				out.append(g)
	return out


func _detailed_report(world, bid: String, guests: Array) -> Dictionary:
	var entries := []
	var fi = world._interiors.get(bid)
	for g in guests:
		var sid := ""
		if fi != null:
			var s = fi.get_seat(g._active_service_seat)
			if s != null:
				sid = s.seat_id
		entries.append({
			"guest_id": g.guest_id,
			"species": g.species_id,
			"seat_id": sid,
			"played_anim": str(g.anim_sprite.animation) if g.anim_sprite != null else "",
			"visual_seat_y": snappedf(g._visual_seat_y, 0.001),
		})
	return {"count": guests.size(), "guests": entries}


func _cam(world, wp: Vector3, ortho_sz: float) -> void:
	world.camera_rig._rig_pos = wp
	world.camera_rig._target_rig_pos = wp
	world.camera_rig._current_ortho_size = ortho_sz
	world.camera_rig._target_ortho_size = ortho_sz
	world.camera_rig._focus_duration = 0.0
	world.camera_rig._sync_camera_transform()


func _snap(world, wp: Vector3, ortho_sz: float, filename: String) -> void:
	_cam(world, wp, ortho_sz)
	await _wait_frames(3)
	await _save_shot(filename)


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(OUT_DIR + "/" + filename)


func _save_gif_frame(folder: String, idx: int) -> void:
	var img := root.get_texture().get_image()
	img.resize(640, 360, Image.INTERPOLATE_BILINEAR)
	img.save_png("%s/f_%03d.png" % [folder, idx])


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


static func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))
