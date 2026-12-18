extends SceneTree

## Comprehensive QA Suite for Yumori Phases B2-B6 Staff Integration.
## --headless --fixed-fps 24 (set YUMORI_B2_B6_QA to an external folder for real OpenGL GPU captures).
## Verifies:
##  1. StaffAnimationRegistry mapping: 8 roles, 34 new sheets (136 frames) + 6 reused strips (24 frames), shared SpriteFrames cache, 0 fallback
##  2. Zero duplicate staff actors & zero legacy guest-idle staff sprites across all facilities
##  3. B2 (food_stall + food_stall_2): cat_ramen prep/work/serve/pass (F3 bowl), clear (F1 hide), wipe, mid-cancel, sequential guest switch
##  4. B3 (tea_house + tea_house_2): bear_tea brew/serve/pour (single hinged kettle + stream, never chr_bear_pour), give (F3 cup), bow (pingpong 7 frames), clear (F0 hide), mid-cancel
##  5. B4 (massage_house rabbit_spa, massage_house_2 bear_spa, guest_house 1-2 rabbit_inn): towel/massage/clean, no empty massage, linen/bed/pillow clear of sleeping guest
##  6. B5 (souvenir_shop tanuki_shop, souvenir_shop_2 otter_shrine): wrap/give/bow (pingpong vs once), no yellow reception ticket shown on guest, single payment
##  7. B6 (Buildings/Watermill_A1 otter_mill): dry-bank offset clear of wheel sweep, rotating wheel intact, idle->inspect->repair->oil->idle, zero economy impact
##  8. Save/load persistence & isolated save profile (never touches real user save).

var world: Node
var registry: FacilityRegistry3D
var spawner: GuestSpawner3D
var failures: Array[String] = []
var paid: Array[String] = []
var checks: int = 0
var shot_dir: String = OS.get_environment("YUMORI_B2_B6_QA")


func _initialize() -> void:
	run.call_deferred()


func _assert(ok: bool, msg: String) -> void:
	checks += 1
	if not ok and not failures.has(msg):
		failures.append(msg)
		push_error("[B2-B6 FAIL] " + msg)


func _shot(label: String) -> void:
	if not shot_dir.is_empty():
		await process_frame
		await process_frame
		root.get_texture().get_image().save_png(shot_dir.path_join(label + ".png"))


func _spawn_at_facility(bid: String, species: String, vid_override: String = "") -> AnimalBehaviorController3D:
	var fac: Dictionary = registry.get_facility(bid)
	var animal: HybridAnimal3D = spawner.spawn_guest_at(species, fac.entrance_pos as Vector3, AnimalStateMachine3D.State.IDLE)
	var ctrl: AnimalBehaviorController3D = spawner.get_controller_for_animal(animal)
	ctrl.journey_planner = Callable()
	var gid: String = ctrl.guest_id
	var book: Dictionary = registry.reserve_facility(bid, gid)
	_assert(book.get("mode") == "SERVICE", "Expected SERVICE slot at " + bid)
	animal.global_position = book.target_pos as Vector3
	var vid: String = vid_override if not vid_override.is_empty() else ("b26_" + bid + "_" + gid)
	world._guest_active_plan[gid] = {
		"building_id": bid,
		"facility_type": str(book.facility_type),
		"service_id": "service_" + bid,
		"slot_type": "service",
		"slot_index": int(book.slot_idx),
		"target_pos": book.target_pos,
		"visit_id": vid,
		"started_service": false,
		"station": null,
	}
	world._on_guest_world_destination_arrived(gid, "fac_" + bid)
	return ctrl


func _remove_guest(ctrl: AnimalBehaviorController3D) -> void:
	var gid: String = ctrl.guest_id
	world._cleanup_autonomous_visit(gid, false)
	_assert(registry.get_guest_booking(gid).is_empty(), "Booking leaked for " + gid)
	spawner._on_guest_departed(gid)


func run() -> void:
	# --- 1. Registry & Resource Validation (34 new sheets + 6 reused strips = 40 actions, 160 frames) ---
	var val: Dictionary = StaffAnimationRegistry.validate_all_resources()
	_assert(bool(val["ok"]), "StaffAnimationRegistry resource validation failed: %s" % str(val))
	_assert(int(val["roles"]) == 8, "Expected 8 B2-B6 staff roles, got %d" % int(val["roles"]))
	_assert(int(val["new_sheets"]) == 34, "Expected 34 new B2-B6 staff sheets, got %d" % int(val["new_sheets"]))
	_assert(int(val["reuse_sheets"]) == 6, "Expected 6 reused staff strips, got %d" % int(val["reuse_sheets"]))
	_assert(int(val["total_frames"]) == 160, "Expected 160 total staff frames (136 new + 24 reuse), got %d" % int(val["total_frames"]))

	for role_id: String in StaffAnimationRegistry.get_all_roles():
		var sf1: SpriteFrames = StaffAnimationRegistry.get_or_build_sprite_frames(role_id)
		var sf2: SpriteFrames = StaffAnimationRegistry.get_or_build_sprite_frames(role_id)
		_assert(sf1 != null and sf1 == sf2, "Shared SpriteFrames identity failed for " + role_id)
		for act: String in StaffAnimationRegistry.get_role_actions(role_id):
			var an := StringName(act)
			_assert(sf1.has_animation(an), "Missing animation %s.%s" % [role_id, act])
			var pb: String = StaffAnimationRegistry.get_playback_mode(role_id, act)
			var expected_fc: int = 7 if pb == "pingpong_once" else 4
			_assert(sf1.get_frame_count(an) == expected_fc, "%s.%s frame_count=%d expected %d" % [role_id, act, sf1.get_frame_count(an), expected_fc])
			_assert(sf1.get_animation_loop(an) == (pb == "while_active"), "%s.%s loop mismatch for %s" % [role_id, act, pb])

	# Verify guest cache A7 remains untouched (still strictly 20 guest species, 10 guest actions)
	_assert(GuestAnimationManifest.get_all_species_ids().size() == 20, "A7 guest manifest species count changed!")
	_assert(StaffAnimationRegistry.has_action("cat_ramen", "prep") and StaffAnimationRegistry.has_action("cat_ramen", "work") and StaffAnimationRegistry.has_action("cat_ramen", "serve"), "cat_ramen must resolve prep/work/serve")
	_assert(not StaffAnimationRegistry.get_action_spec("bear_tea", "pour").get("path", "").ends_with("chr_bear_pour.png"), "bear_tea.pour must NOT use reference_only chr_bear_pour.png")

	# --- 2. Isolated Save Profile + Production World Setup ---
	var save: Node = root.get_node("SaveManager")
	var td: String = "user://saves/b26_qa_%d" % Time.get_ticks_usec()
	save.save_dir_path = td
	save.save_file_path = td + "/save.json"
	save.backup_file_path = td + "/save.bak"
	save.temp_file_path = td + "/save.tmp"

	var econ: Node = root.get_node("EconomyManager")
	var bm: Node = root.get_node("BuildingManager")
	var clean: Dictionary = save.create_default_data()
	econ.load_from_save(clean)
	bm.load_from_save(clean)
	econ.add_currency_bn("coins", BigNumber.from_float(1e24), "b26_fund", "b26_fund_1")
	for b: BuildingData in bm.get_all_buildings():
		if not b.is_unlocked_and_active():
			bm.start_construction(b.building_id)
	econ.service_revenue_earned.connect(func(_svc: String, _amount: int, vid: String, _at: Vector3) -> void:
		paid.append(vid)
	)

	world = (load("res://scenes/a2/concept_a_slice.tscn") as PackedScene).instantiate()
	spawner = world.get_node("GuestSpawner3D") as GuestSpawner3D
	spawner.spawning_enabled = false
	spawner.dynamic_demand_enabled = false
	spawner.max_concurrent_guests = 32
	world.populate_bath = false
	root.add_child(world)
	world.yumori_ui.hide()
	registry = world.facility_registry
	for _i in range(10):
		await physics_frame

	# Panoramic full-resort shot (vertical overview)
	world.camera_rig.focus_xz(Vector3(0.0, 0.0, 2.0), true)
	world.camera_rig.zoom_to_size(22.0, true)
	await _shot("00_overview_portrait")

	# Verify NO legacy FacilityStaff_* guest-idle sprites remain and NO duplicate actors exist!
	var legacy_staff: Array = world.find_children("FacilityStaff_*", "Sprite3D", true, false)
	_assert(legacy_staff.is_empty(), "Legacy guest-idle FacilityStaff_* sprites still present: %d" % legacy_staff.size())

	var expected_roles: Dictionary = {
		"food_stall_2": "cat_ramen",
		"tea_house_2": "bear_tea",
		"massage_house": "rabbit_spa",
		"massage_house_2": "bear_spa",
		"guest_house": "rabbit_inn",
		"guest_house_2": "rabbit_inn",
		"souvenir_shop": "tanuki_shop",
		"souvenir_shop_2": "otter_shrine",
		"watermill": "otter_mill",
	}
	var actors_dict: Dictionary = world.facility_staff_actors
	for bid: String in expected_roles.keys():
		_assert(actors_dict.has(bid), "Missing FacilityStaffActor3D for " + bid)
		if actors_dict.has(bid):
			var a: FacilityStaffActor3D = actors_dict[bid] as FacilityStaffActor3D
			_assert(a != null and is_instance_valid(a) and a.role_id == str(expected_roles[bid]), "Role mismatch at %s" % bid)
			_assert(a.is_visible_in_tree(), "Staff actor hidden at unlocked " + bid)
			# Ensure strictly ONE staff actor inside each built visual root
			var p_node: Node = a.get_parent()
			var count_here: int = 0
			for ch: Node in p_node.get_children():
				if ch is FacilityStaffActor3D or ch is StaffActor3D:
					count_here += 1
			_assert(count_here == 1, "Duplicate staff actors (%d) under %s" % [count_here, bid])

	# Verify primary walkable Ramen & Tea have strictly 1 StaffActor3D with correct role
	var rk: WalkableRamenKitchen3D = world.ramen_kitchen
	var tp: WalkableTeaPavilion3D = world.tea_pavilion
	_assert(rk != null and rk.staff_actor != null and rk.staff_actor.staff_role_id == "cat_ramen", "food_stall must use StaffActor3D role cat_ramen")
	_assert(tp != null and tp.server_actor != null and tp.server_actor.staff_role_id == "bear_tea", "tea_house must use StaffActor3D role bear_tea")
	_assert(not actors_dict.has("food_stall") and not actors_dict.has("tea_house"), "food_stall/tea_house must NOT duplicate standing staff alongside walkable actor")

	# --- 3. B2: Primary food_stall (walkable cat_ramen) + food_stall_2 ---
	await _test_b2_ramen_primary(rk)
	await _test_b2_ramen_secondary()

	# --- 4. B3: Primary tea_house (walkable bear_tea) + tea_house_2 ---
	await _test_b3_tea_primary(tp)
	await _test_b3_tea_secondary()

	# --- 5. B4: Massage (rabbit_spa, bear_spa) & Ryokan (rabbit_inn x2) ---
	await _test_b4_massage("massage_house", "rabbit_spa")
	await _test_b4_massage("massage_house_2", "bear_spa")
	await _test_b4_ryokan("guest_house")
	await _test_b4_ryokan("guest_house_2")

	# --- 6. B5: Souvenir Shop (tanuki_shop) & Shrine Charms (otter_shrine) ---
	await _test_b5_souvenir("souvenir_shop", "tanuki_shop")
	await _test_b5_souvenir("souvenir_shop_2", "otter_shrine")

	# --- 7. B6: Watermill landmark (otter_mill) + zero economy impact ---
	await _test_b6_watermill(econ)

	# --- 8. Save / Load persistence check ---
	var state: Dictionary = save.get_section("state")
	state["buildings"] = bm.export_save_data()
	save.set_section("state", state)
	_assert(save.save_game(), "Failed to save B2-B6 state")
	world.queue_free()
	await process_frame

	var loaded: Dictionary = save.load_game()
	bm.load_from_save(loaded)
	var world2: Node = (load("res://scenes/a2/concept_a_slice.tscn") as PackedScene).instantiate()
	world2.populate_bath = false
	world2.get_node("GuestSpawner3D").spawning_enabled = false
	root.add_child(world2)
	world2.yumori_ui.hide()
	for _i2 in range(6):
		await physics_frame
	for bid2: String in expected_roles.keys():
		var a2: FacilityStaffActor3D = world2.facility_staff_actors.get(bid2, null) as FacilityStaffActor3D
		_assert(a2 != null and is_instance_valid(a2) and a2.is_visible_in_tree() and a2.role_id == str(expected_roles[bid2]), "Save/reload lost staff actor at " + bid2)
	_assert(world2.ramen_kitchen.staff_actor.staff_role_id == "cat_ramen", "Save/reload lost cat_ramen role")
	_assert(world2.tea_pavilion.server_actor.staff_role_id == "bear_tea", "Save/reload lost bear_tea role")
	world2.queue_free()
	await process_frame

	var stats: Dictionary = StaffAnimationRegistry.get_cache_stats()
	_assert(int(stats["cached_sprite_frames"]) == 8 and int(stats["cache_builds"]) == 8, "Expected exactly 8 shared SpriteFrames builds: %s" % str(stats))
	print("B2_B6_QA checks=%d payments=%d cache=%s failures=%s" % [checks, paid.size(), str(stats), str(failures)])
	quit(0 if failures.is_empty() else 1)


func _test_b2_ramen_primary(rk: WalkableRamenKitchen3D) -> void:
	world.camera_rig.focus_xz(rk.global_position, true)
	world.camera_rig.zoom_to_size(9.5, true)
	await _shot("b2_ramen1_idle")

	# Cancel mid-cook -> 0 payment & clean reset
	var c_can: AnimalBehaviorController3D = _spawn_at_facility("food_stall", "shiba", "b2_r1_cancel")
	for _i in range(45):
		await physics_frame
	_remove_guest(c_can)
	_assert(not paid.has("b2_r1_cancel"), "Cancelled food_stall order must pay 0")
	_assert(rk.get_occupied_seat_count() == 0, "Cancelled food_stall seat not freed")

	# Full cycle: prep -> work -> serve -> pass -> eat -> clear -> wipe -> idle
	var c1: AnimalBehaviorController3D = _spawn_at_facility("food_stall", "capybara", "b2_r1_ok")
	var anim_seen: Dictionary = {}
	var dup_bowl_err: bool = false
	var shot_prep := false; var shot_work := false; var shot_pass := false; var shot_clear := false; var shot_wipe := false
	for _tick in range(1100):
		await physics_frame
		var st: String = rk.staff_actor.animal.current_state
		anim_seen[st] = true
		if st == "prep" and not shot_prep:
			shot_prep = true
			await _shot("b2_ramen1_prep")
		elif st == "work" and not shot_work:
			shot_work = true
			await _shot("b2_ramen1_cook")
		elif st == "pass":
			if rk.staff_actor.animal.sprite_3d.frame < 3 and rk.seat_bowl_sprites[0].visible:
				dup_bowl_err = true
			if not shot_pass:
				shot_pass = true
				await _shot("b2_ramen1_pass")
		elif st == "clear" and not shot_clear:
			shot_clear = true
			await _shot("b2_ramen1_clear")
		elif st == "wipe" and not shot_wipe:
			shot_wipe = true
			await _shot("b2_ramen1_wipe")
		if paid.has("b2_r1_ok") and rk.get_occupied_seat_count() == 0 and anim_seen.has("wipe") and st == "idle":
			break
	for req: String in ["walk", "prep", "work", "serve", "pass", "clear", "wipe"]:
		_assert(anim_seen.has(req), "food_stall missed cat_ramen action '%s' (seen=%s)" % [req, str(anim_seen.keys())])
	_assert(not dup_bowl_err, "food_stall duplicated bowl during pass F0-F2")
	_assert(paid.count("b2_r1_ok") == 1, "food_stall must pay strictly once")
	_remove_guest(c1)


func _test_b2_ramen_secondary() -> void:
	var fac: Dictionary = registry.get_facility("food_stall_2")
	var actor: FacilityStaffActor3D = world.facility_staff_actors["food_stall_2"] as FacilityStaffActor3D
	world.camera_rig.focus_xz(fac.world_pos as Vector3, true)
	world.camera_rig.zoom_to_size(9.0, true)
	await _shot("b2_ramen2_idle")

	var c1: AnimalBehaviorController3D = _spawn_at_facility("food_stall_2", "tanuki", "b2_r2_ok")
	var seen: Dictionary = {}
	var shot_pass := false
	for _t in range(160):
		await physics_frame
		seen[actor.current_action] = true
		if actor.current_action == "pass" and not shot_pass:
			shot_pass = true
			await _shot("b2_ramen2_pass")
	world._on_autonomous_interaction_completed(c1.guest_id, "custom_service")
	var shot_wipe := false
	for _t2 in range(120):
		await physics_frame
		seen[actor.current_action] = true
		if actor.current_action == "wipe" and not shot_wipe:
			shot_wipe = true
			await _shot("b2_ramen2_wipe")
		if seen.has("wipe") and actor.current_action == "idle":
			break
	for req: String in ["prep", "work", "pass", "clear", "wipe"]:
		_assert(seen.has(req), "food_stall_2 missed action '%s' (seen=%s)" % [req, str(seen.keys())])
	_assert(paid.count("b2_r2_ok") == 1, "food_stall_2 must pay once")
	_remove_guest(c1)

	# Cancel mid-prep -> 0 payment, immediate visit clear, and genuine step-walk back to idle (no teleport!)
	var c_can: AnimalBehaviorController3D = _spawn_at_facility("food_stall_2", "rabbit", "b2_r2_cancel")
	for _t3 in range(12):
		await physics_frame
	_remove_guest(c_can)
	_assert(not paid.has("b2_r2_cancel") and not actor.is_busy(), "food_stall_2 cancel failed to clear active visit")
	for _t4 in range(50):
		await physics_frame
		if actor.current_action == "idle":
			break
	_assert(actor.current_action == "idle", "food_stall_2 cancel failed to walk home to idle")


func _test_b3_tea_primary(tp: WalkableTeaPavilion3D) -> void:
	world.camera_rig.focus_xz(tp.global_position, true)
	world.camera_rig.zoom_to_size(9.5, true)
	await _shot("b3_tea1_idle")

	# Cancel mid-brew -> 0 payment & kettle off
	var c_can: AnimalBehaviorController3D = _spawn_at_facility("tea_house", "fox", "b3_t1_cancel")
	for _i in range(45):
		await physics_frame
	_remove_guest(c_can)
	_assert(not paid.has("b3_t1_cancel") and not tp.pour_kettle_hinge.visible, "Cancelled tea_house leaked payment or kettle")

	# Full cycle: walk -> brew -> serve -> pour (kettle + stream) -> give -> bow -> drink -> clear
	var c1: AnimalBehaviorController3D = _spawn_at_facility("tea_house", "duck", "b3_t1_ok")
	var seen: Dictionary = {}
	var saw_kettle_and_stream := false
	var dup_cup_err := false
	var shot_brew := false; var shot_pour := false; var shot_give := false; var shot_bow := false; var shot_clear := false
	for _tick in range(1200):
		await physics_frame
		var st: String = tp.server_actor.animal.current_state
		seen[st] = true
		if st == "brew" and not shot_brew:
			shot_brew = true
			await _shot("b3_tea1_brew")
		elif st == "pour":
			if tp.pour_kettle_hinge.visible and tp.tea_stream_mesh.visible:
				saw_kettle_and_stream = true
				if not shot_pour:
					shot_pour = true
					await _shot("b3_tea1_pour")
		elif st == "give":
			if tp.server_actor.animal.sprite_3d.frame < 3 and tp.cup_sprites[0].visible:
				dup_cup_err = true
			if not shot_give:
				shot_give = true
				await _shot("b3_tea1_give")
		elif st == "bow" and not shot_bow:
			shot_bow = true
			await _shot("b3_tea1_bow")
		elif st == "clear":
			if tp.cup_sprites[0].visible:
				dup_cup_err = true
			if not shot_clear:
				shot_clear = true
				await _shot("b3_tea1_clear")
		if paid.has("b3_t1_ok") and str(tp.seat_records[0]["state"]) == "FREE" and seen.has("clear") and st == "idle":
			break
	for req: String in ["walk", "brew", "serve", "pour", "give", "bow", "clear"]:
		_assert(seen.has(req), "tea_house missed bear_tea action '%s' (seen=%s)" % [req, str(seen.keys())])
	_assert(saw_kettle_and_stream, "tea_house pour did not activate hinged kettle + stream")
	_assert(not dup_cup_err, "tea_house duplicated cup during give F0-F2 or clear F0")
	_assert(paid.count("b3_t1_ok") == 1, "tea_house must pay strictly once")
	_remove_guest(c1)


func _test_b3_tea_secondary() -> void:
	var fac: Dictionary = registry.get_facility("tea_house_2")
	var actor: FacilityStaffActor3D = world.facility_staff_actors["tea_house_2"] as FacilityStaffActor3D
	world.camera_rig.focus_xz(fac.world_pos as Vector3, true)
	world.camera_rig.zoom_to_size(9.0, true)
	await _shot("b3_tea2_idle")

	var c1: AnimalBehaviorController3D = _spawn_at_facility("tea_house_2", "panda", "b3_t2_ok")
	var seen: Dictionary = {}
	var single_kettle_ok := true
	var shot_pour := false; var shot_give := false
	var vis: Node3D = world._facility_nodes["tea_house_2"]["built_vis"] as Node3D
	var brew_k: Node3D = vis.get_node("tea_kettle_hinged") as Node3D
	for _t in range(180):
		await physics_frame
		seen[actor.current_action] = true
		if world._tea2_kettle_hinge.visible and brew_k.visible:
			single_kettle_ok = false
		if actor.current_action == "pour" and world._tea2_stream_mesh.visible and not shot_pour:
			shot_pour = true
			await _shot("b3_tea2_pour")
		elif actor.current_action == "give" and not shot_give:
			shot_give = true
			await _shot("b3_tea2_give")
	world._on_autonomous_interaction_completed(c1.guest_id, "custom_service")
	for _t2 in range(70):
		await physics_frame
		seen[actor.current_action] = true
	for req: String in ["brew", "pour", "give", "bow", "clear"]:
		_assert(seen.has(req), "tea_house_2 missed action '%s' (seen=%s)" % [req, str(seen.keys())])
	_assert(single_kettle_ok, "tea_house_2 duplicated brew kettle and pouring kettle simultaneously")
	_assert(paid.count("b3_t2_ok") == 1, "tea_house_2 must pay once")
	_remove_guest(c1)


func _test_b4_massage(bid: String, expected_role: String) -> void:
	var fac: Dictionary = registry.get_facility(bid)
	var actor: FacilityStaffActor3D = world.facility_staff_actors[bid] as FacilityStaffActor3D
	world.camera_rig.focus_xz(fac.world_pos as Vector3, true)
	world.camera_rig.zoom_to_size(9.0, true)
	# Empty facility MUST stay idle (NEVER massage empty space!)
	for _e in range(10):
		await physics_frame
	_assert(actor.current_action == "idle", "%s must stay idle when empty, got %s" % [bid, actor.current_action])

	var vid: String = "b4_" + bid + "_ok"
	var c1: AnimalBehaviorController3D = _spawn_at_facility(bid, "hedgehog" if bid == "massage_house" else "squirrel", vid)
	var seen: Dictionary = {}
	var shot_towel := false; var shot_msg := false
	for _t in range(60):
		await physics_frame
		seen[actor.current_action] = true
		if actor.current_action == "towel" and not shot_towel:
			shot_towel = true
			await _shot("b4_" + bid + "_towel")
		elif actor.current_action == "massage" and not shot_msg:
			shot_msg = true
			await _shot("b4_" + bid + "_massage")
	world._on_autonomous_interaction_completed(c1.guest_id, "custom_service")
	var shot_clean := false
	for _t2 in range(45):
		await physics_frame
		seen[actor.current_action] = true
		if actor.current_action == "clean" and not shot_clean:
			shot_clean = true
			await _shot("b4_" + bid + "_clean")
		if seen.has("clean") and actor.current_action == "idle":
			break
	for req: String in ["towel", "massage", "clean"]:
		_assert(seen.has(req), "%s (%s) missed action '%s' (seen=%s)" % [bid, expected_role, req, str(seen.keys())])
	_assert(paid.count(vid) == 1, "%s must pay strictly once" % bid)
	_remove_guest(c1)


func _test_b4_ryokan(bid: String) -> void:
	var fac: Dictionary = registry.get_facility(bid)
	var actor: FacilityStaffActor3D = world.facility_staff_actors[bid] as FacilityStaffActor3D
	world.camera_rig.focus_xz(fac.world_pos as Vector3, true)
	world.camera_rig.zoom_to_size(9.5, true)
	var vid: String = "b4_" + bid + "_ok"
	var c1: AnimalBehaviorController3D = _spawn_at_facility(bid, "koala" if bid == "guest_house" else "penguin", vid)
	var guest_a: HybridAnimal3D = c1.get_parent() as HybridAnimal3D
	var seen: Dictionary = {}
	var shot_bed := false; var shot_pillow := false
	var overlapped_sleeper := false
	for _t in range(90):
		await physics_frame
		seen[actor.current_action] = true
		if actor.current_action == "bed":
			var d_xz: float = Vector2(actor.global_position.x - guest_a.global_position.x, actor.global_position.z - guest_a.global_position.z).length()
			if d_xz < 0.45:
				overlapped_sleeper = true
			if not shot_bed:
				shot_bed = true
				await _shot("b4_" + bid + "_bed")
		elif actor.current_action == "pillow" and not shot_pillow:
			shot_pillow = true
			await _shot("b4_" + bid + "_pillow")
	for req: String in ["linen", "bed", "pillow"]:
		_assert(seen.has(req), "%s missed rabbit_inn action '%s' (seen=%s)" % [bid, req, str(seen.keys())])
	_assert(not overlapped_sleeper, "%s bed animation overlapped sleeping guest!" % bid)
	world._on_autonomous_interaction_completed(c1.guest_id, "custom_service")
	_assert(paid.count(vid) == 1, "%s must pay strictly once" % bid)
	_remove_guest(c1)


func _test_b5_souvenir(bid: String, expected_role: String) -> void:
	var fac: Dictionary = registry.get_facility(bid)
	var actor: FacilityStaffActor3D = world.facility_staff_actors[bid] as FacilityStaffActor3D
	world.camera_rig.focus_xz(fac.world_pos as Vector3, true)
	world.camera_rig.zoom_to_size(9.0, true)
	var vid: String = "b5_" + bid + "_ok"
	var c1: AnimalBehaviorController3D = _spawn_at_facility(bid, "red_panda" if bid == "souvenir_shop" else "arctic_fox", vid)
	var guest_a: HybridAnimal3D = c1.get_parent() as HybridAnimal3D
	var seen: Dictionary = {}
	var shot_wrap := false; var shot_give := false; var shot_bow := false
	for _t in range(95):
		await physics_frame
		seen[actor.current_action] = true
		if actor.current_action == "wrap" and not shot_wrap:
			shot_wrap = true
			await _shot("b5_" + bid + "_wrap")
		elif actor.current_action == "give" and not shot_give:
			shot_give = true
			await _shot("b5_" + bid + "_give")
		elif actor.current_action == "bow" and not shot_bow:
			shot_bow = true
			await _shot("b5_" + bid + "_bow")
	for req: String in ["wrap", "give", "bow"]:
		_assert(seen.has(req), "%s (%s) missed action '%s' (seen=%s)" % [bid, expected_role, req, str(seen.keys())])

	# Completion must NOT display yellow reception ticket frame on guest!
	world._on_autonomous_interaction_completed(c1.guest_id, "custom_service")
	var showed_yellow_ticket := false
	var t_frame: int = guest_a.get_receive_ticket_frame()
	for _t2 in range(45):
		await physics_frame
		if guest_a.current_state == "receive" and guest_a.sprite_3d.frame >= t_frame:
			showed_yellow_ticket = true
	_assert(not showed_yellow_ticket, "%s showed yellow reception ticket frame on guest!" % bid)
	_assert(paid.count(vid) == 1, "%s must pay strictly once" % bid)
	_remove_guest(c1)


func _test_b6_watermill(econ: Node) -> void:
	var mill: Node3D = world.get_node("Buildings/Watermill_A1") as Node3D
	var wheel: Node3D = mill.get_node("WatermillWheelHinge") as Node3D
	var actor: FacilityStaffActor3D = world.facility_staff_actors["watermill"] as FacilityStaffActor3D
	world.camera_rig.focus_xz(mill.global_position, true)
	world.camera_rig.zoom_to_size(8.5, true)

	# Verify dry-bank placement outside wheel sweep radius (wheel at (-1.35, 0.84, 0.22), radius ~0.95)
	var dist_to_wheel_xz: float = Vector2(actor.position.x - wheel.position.x, actor.position.z - wheel.position.z).length()
	_assert(dist_to_wheel_xz >= 1.15, "otter_mill too close to rotating wheel sweep (%.2fm)" % dist_to_wheel_xz)

	var wheel_r0: float = wheel.rotation.z
	var paid_before: int = paid.size()
	var served_before: int = int(econ.stats.total_guests_served)
	actor.cancel_sequence(true)
	actor._watermill_rest_timer = 0.05
	var seen: Dictionary = {}
	var shot_ins := false; var shot_rep := false; var shot_oil := false
	for _t in range(300):
		await physics_frame
		seen[actor.current_action] = true
		if actor.current_action == "inspect" and not shot_ins:
			shot_ins = true
			await _shot("b6_watermill_inspect")
		elif actor.current_action == "repair" and not shot_rep:
			shot_rep = true
			await _shot("b6_watermill_repair")
		elif actor.current_action == "oil" and not shot_oil:
			shot_oil = true
			await _shot("b6_watermill_oil")
		if seen.has("oil") and actor.current_action == "idle":
			break
	for req: String in ["idle", "inspect", "repair", "oil"]:
		_assert(seen.has(req), "watermill otter_mill missed action '%s' (seen=%s)" % [req, str(seen.keys())])
	_assert(absf(wheel.rotation.z - wheel_r0) > 0.2, "WatermillWheelHinge stopped rotating!")
	_assert(paid.size() == paid_before and int(econ.stats.total_guests_served) == served_before, "Watermill maintenance must NOT create payments or guest visits!")
