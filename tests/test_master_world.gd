extends SceneTree

## Comprehensive Verification Suite for Yumori Master Map Reconstruction (master_onsen_world.tscn).
## Verifies:
##  1. Official F5 boot -> SceneManager.MAIN_SCENE_PATH points to master_onsen_world.tscn
##  2. Multi-zone modular layout (Center Onsen+Reception, North Waterfall, NW Bamboo, NE Shrine+Maple,
##     West Sakura, East Ryokan+Massage+Zen, SW Food Stall, SE Tea House+Koi, South Gate)
##  3. River water exclusion + Bridge elevated arched physics & NavMesh connection across banks
##  4. MainOnsenPool3D (8 seats, reservation, bathing submerge, ripple ring, leave_bath cleanup)
##  5. ReceptionBooth3D (Bear clerk 4-frame sequence & ticket_issued signal)
##  6. TeaHouse3D (Cat Tea Master) & FoodStall3D (Shiba Chef): reserve -> order -> dish_ready -> sit -> finished + cancel
##  7. Animal guest lifecycle, NavMesh integrity, depth sorting (ALPHA_CUT_DISCARD, render_priority==0)

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("=== Yumori Master Map Reconstruction Verification ===")

	# 1. Verify official gameplay entry path
	_assert(get_root().get_node("SceneManager").MAIN_SCENE_PATH == "res://scenes/a2/concept_a_slice.tscn", "SceneManager.MAIN_SCENE_PATH must point to authoritative A2 world concept_a_slice.tscn.")
	_assert(get_root().get_node("SceneManager").LEGACY_MASTER_WORLD_PATH == "res://scenes/master_world/master_onsen_world.tscn", "SceneManager.LEGACY_MASTER_WORLD_PATH must preserve master_onsen_world.tscn.")

	var packed: PackedScene = load("res://scenes/master_world/master_onsen_world.tscn") as PackedScene
	_assert(packed != null, "Failed to load res://scenes/master_world/master_onsen_world.tscn.")
	if packed == null:
		_finish()
		return

	var world: MasterOnsenWorld = packed.instantiate() as MasterOnsenWorld
	get_root().add_child(world)
	await physics_frame
	await physics_frame
	await process_frame

	# 2. Terrain, River, Bridges (Wood/Red/Stone) & Multi-height NavigationMesh + Raycast checks
	_assert(world.terrain_mesh.material_override is ShaderMaterial, "Master terrain must use master_terrain.gdshader.")
	_assert(world.river_3d != null and world.river_3d.river_mesh_instance != null, "MasterRiver3D missing.")
	_assert(world.bridges_root.get_child_count() >= 3, "Expected >= 3 MasterBridge3D instances (Wood, Red, Stone).")
	_assert(world.nav_region.navigation_mesh != null and world.nav_region.navigation_mesh.get_polygon_count() > 50, "Master NavigationMesh missing or too sparse.")

	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var nav_map: RID = world.get_world_3d().navigation_map
	var center_bridge: MasterBridge3D = world.bridges_root.get_node_or_null("Bridge_Center") as MasterBridge3D
	_assert(center_bridge != null and center_bridge.arch_height > 0.3, "Bridge_Center missing or flat.")

	for br_node: Node in world.bridges_root.get_children():
		if not (br_node is MasterBridge3D):
			continue
		var br: MasterBridge3D = br_node as MasterBridge3D
		_assert(br.is_in_group("master_bridges_3d"), "%s must stay in group 'master_bridges_3d'." % br.name)
		var elev_center: float = br.get_deck_elevation_at(br.global_position)
		_assert(elev_center > 0.50 and elev_center <= br.arch_height + 0.02, "%s center elevation out of arch range: %.3f." % [br.name, elev_center])

		# Downward physics raycast at bridge center -> must match get_deck_elevation_at (zero double-elevation!)
		var q_mid := PhysicsRayQueryParameters3D.create(br.global_position + Vector3(0.0, 3.0, 0.0), br.global_position + Vector3(0.0, -1.0, 0.0))
		var hit_mid: Dictionary = space.intersect_ray(q_mid)
		_assert(not hit_mid.is_empty(), "%s center downward raycast missed deck collider!" % br.name)
		if not hit_mid.is_empty():
			var hit_y: float = (hit_mid["position"] as Vector3).y
			_assert(absf(hit_y - elev_center) < 0.08, "%s center raycast y=%.3f mismatches get_deck_elevation_at=%.3f." % [br.name, hit_y, elev_center])

		# Downward raycasts at West & East ends -> must land smoothly near ground (y <= 0.12)
		var west_end: Vector3 = br.to_global(Vector3(-br.span_length * 0.48, 0.0, 0.0))
		var east_end: Vector3 = br.to_global(Vector3(br.span_length * 0.48, 0.0, 0.0))
		for end_pt: Vector3 in [west_end, east_end]:
			var q_end := PhysicsRayQueryParameters3D.create(end_pt + Vector3(0.0, 2.5, 0.0), end_pt + Vector3(0.0, -1.0, 0.0))
			var hit_end: Dictionary = space.intersect_ray(q_end)
			_assert(not hit_end.is_empty() and (hit_end["position"] as Vector3).y < 0.25, "%s end raycast failed or too high." % br.name)

		# Lateral raycasts toward left/right guardrails -> must hit BridgeGuardrailBody
		var mid_y: float = elev_center + 0.45
		var side_z: float = br.deck_width * 0.5 + 0.6
		for sgn: float in [-1.0, 1.0]:
			var from_p: Vector3 = br.to_global(Vector3(0.0, mid_y, 0.0))
			var to_p: Vector3 = br.to_global(Vector3(0.0, mid_y, sgn * side_z))
			var q_rail := PhysicsRayQueryParameters3D.create(from_p, to_p)
			var hit_rail: Dictionary = space.intersect_ray(q_rail)
			_assert(not hit_rail.is_empty(), "%s guardrail raycast (side %.0f) did not hit railing!" % [br.name, sgn])

		# Under-railing raycast outside bridge deck -> must NOT falsely hit deck at ground level
		var under_p: Vector3 = br.to_global(Vector3(0.0, 0.2, br.deck_width * 0.5 + 0.75))
		var q_under := PhysicsRayQueryParameters3D.create(under_p + Vector3(0.0, 2.0, 0.0), under_p + Vector3(0.0, -0.5, 0.0))
		var hit_under: Dictionary = space.intersect_ray(q_under)
		if not hit_under.is_empty():
			_assert((hit_under["position"] as Vector3).y < 0.15, "%s overhang collider leaked outside railings (y=%.2f)." % [br.name, (hit_under["position"] as Vector3).y])

		# Verify Rear / Deck / Front sprites use render_priority == 0 (no forced occlusion)
		var v_pivot: Node = br.get_node_or_null("BridgeVisuals")
		_assert(v_pivot != null and v_pivot.get_node_or_null("Rear") != null and v_pivot.get_node_or_null("Deck") != null and v_pivot.get_node_or_null("Front") != null, "%s missing Rear/Deck/Front layers." % br.name)
		if v_pivot != null:
			for lname: String in ["Rear", "Deck", "Front"]:
				var sp: Sprite3D = v_pivot.get_node_or_null(lname) as Sprite3D
				if sp != null:
					_assert(sp.render_priority == 0, "%s/%s must have render_priority == 0." % [br.name, lname])

	# Verify NavMesh path crosses in BOTH directions (West->East and East->West) AND blocks water shortcut
	if nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0:
		var path_we: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, Vector3(0.5, 0.0, 4.4), Vector3(8.5, 0.0, 4.4), true)
		var path_ew: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, Vector3(8.5, 0.0, 4.4), Vector3(0.5, 0.0, 4.4), true)
		_assert(path_we.size() >= 2 and path_we[path_we.size() - 1].distance_to(Vector3(8.5, 0.0, 4.4)) < 1.2, "NavMesh West->East crossing failed!")
		_assert(path_ew.size() >= 2 and path_ew[path_ew.size() - 1].distance_to(Vector3(0.5, 0.0, 4.4)) < 1.2, "NavMesh East->West crossing failed!")

		# Water shortcut test at z = -1.0 (open river between Bridge_North_Stone at z=-6 and Bridge_Center at z=4.2)
		var path_water: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, Vector3(1.5, 0.0, -1.0), Vector3(9.2, 0.0, -1.0), true)
		var crossed_open_water: bool = false
		for wp: Vector3 in path_water:
			if absf(wp.x - 5.3) < 0.9 and wp.z > -3.2 and wp.z < 1.2:
				crossed_open_water = true
		_assert(not crossed_open_water, "NavMesh allowed guest to swim across open river water at z=-1.0!")

	# Release live initial journey reservations before isolated single-station unit checks
	world.resort_director.clear_all_active_services_for_test()

	# 3. MainOnsenPool3D (8 seats, reservation, submerge, release)
	var onsen: MainOnsenPool3D = world.buildings_root.get_node_or_null("MainOnsenPool3D") as MainOnsenPool3D
	_assert(onsen != null and onsen.get_seat_count() == 8, "MainOnsenPool3D must have exactly 8 bathing seats.")
	if onsen != null and not world.guest_spawner.active_animals.is_empty():
		var test_animal: HybridAnimal3D = world.guest_spawner.active_animals[0]
		_assert(onsen.reserve_seat("test_bather_1") >= 0, "Failed to reserve Onsen seat.")
		test_animal.global_position = onsen.seat_markers[0].global_position
		_assert(onsen.enter_bath("test_bather_1", test_animal), "Failed to enter MainOnsenPool3D.")
		_assert(onsen.get_occupied_count() >= 1, "Onsen occupancy did not increment.")
		_assert(test_animal.current_state == "bath", "Bathing animal must play official 'bath' animation.")
		onsen.leave_bath("test_bather_1", test_animal)
		_assert(onsen.get_occupied_count() == 0, "Onsen leave_bath did not release seat.")

	# 4. ReceptionBooth3D (Bear clerk serving sequence + ticket_issued)
	var reception: ReceptionBooth3D = world.buildings_root.get_node_or_null("ReceptionBooth3D") as ReceptionBooth3D
	_assert(reception != null, "ReceptionBooth3D missing.")
	if reception != null:
		var tickets: Array[String] = []
		reception.ticket_issued.connect(func(vid: String) -> void: tickets.append(vid))
		_assert(reception.start_serving("visit_rx_1"), "Reception failed to start serving.")
		_assert(reception.get_clerk_frame() == 1, "Bear clerk should start at greet frame 1.")
		reception._process(0.9)
		_assert(reception.get_clerk_frame() == 2, "Bear clerk should advance to prepare-ticket frame 2.")
		reception._process(0.8)
		_assert(reception.get_clerk_frame() == 3 and tickets.has("visit_rx_1"), "Bear clerk should hand ticket (frame 3) and emit ticket_issued.")
		reception._process(1.0)
		_assert(not reception.busy and reception.get_clerk_frame() == 0, "Bear clerk should return to idle frame 0.")

	# 5. TeaHouse3D (Cat) & FoodStall3D (Shiba) full service cycle + cancellation
	var tea: DiningStall3D = world.buildings_root.get_node_or_null("TeaHouse3D") as DiningStall3D
	var food: DiningStall3D = world.buildings_root.get_node_or_null("FoodStall3D") as DiningStall3D
	_assert(tea != null and food != null, "TeaHouse3D or FoodStall3D missing.")
	for stall: DiningStall3D in [tea, food]:
		if stall == null:
			continue
		var ready_ids: Array[String] = []
		var done_ids: Array[String] = []
		var cancel_ids: Array[String] = []
		stall.dish_ready.connect(func(vid: String) -> void: ready_ids.append(vid))
		stall.finished.connect(func(vid: String) -> void: done_ids.append(vid))
		stall.cancelled.connect(func(vid: String) -> void: cancel_ids.append(vid))

		_assert(stall.reserve("v1"), "%s failed to reserve." % stall.name)
		_assert(not stall.reserve("v2"), "%s allowed double reservation!" % stall.name)
		_assert(stall.order("v1"), "%s failed to order." % stall.name)
		stall._process(stall.frame_seconds * 10.5)
		_assert(ready_ids.has("v1"), "%s failed to emit dish_ready." % stall.name)
		var guest_a: HybridAnimal3D = world.guest_spawner.active_animals[1] if world.guest_spawner.active_animals.size() > 1 else null
		_assert(stall.sit("v1", guest_a), "%s failed to sit guest." % stall.name)
		stall._process(stall.dining_seconds + 0.2)
		_assert(done_ids.has("v1") and stall.is_free(), "%s failed to finish & free station." % stall.name)

		# Verify cancellation & reuse
		_assert(stall.reserve("v3") and stall.cancel("v3") and cancel_ids.has("v3") and stall.is_free(), "%s cancel/reuse failed." % stall.name)

	# 6. Yumori Expansion Stations, Watermill Axle, Shrine Bell, Koi Pond XZ & Species Pose Gating
	var wm: ExpansionStation3D = world.buildings_root.get_node_or_null("Watermill_NW") as ExpansionStation3D
	_assert(wm != null and wm.station_node != null, "Watermill_NW must be replaced by ExpansionStation3D (watermill.tscn).")
	if wm != null and wm.station_node != null:
		var wheel: Sprite3D = wm.station_node.get_node_or_null("Axle/Wheel") as Sprite3D
		_assert(wheel != null, "Watermill_NW missing Axle/Wheel.")
		if wheel != null:
			var z0: float = wheel.rotation.z
			wm.station_node._process(0.5)
			_assert(absf(wheel.rotation.z - z0) > 0.1, "Watermill_NW Axle/Wheel did not rotate continuously.")

	_assert(world.buildings_root.get_node_or_null("Ryokan_East") is LivingArtworkProp3D, "Ryokan_East exterior must be preserved.")
	_assert(world.buildings_root.get_node_or_null("MassageHouse_East") is LivingArtworkProp3D, "MassageHouse_East exterior must be preserved.")

	var shrine: Node3D = world.buildings_root.get_node_or_null("FoxShrine_NE") as Node3D
	var bell: Sprite3D = shrine.get_node_or_null("ShrineBellPivot/ShrineBell") as Sprite3D if shrine != null else null
	_assert(bell != null, "FoxShrine_NE must have attached swaying expansion ShrineBell (no duplicate shrine).")

	var koi_pond: Node3D = world.get_node_or_null("WaterSystem/KoiPond_SE") as Node3D
	var koi0: Sprite3D = koi_pond.get_node_or_null("Koi0") as Sprite3D if koi_pond != null else null
	var koi1: Sprite3D = koi_pond.get_node_or_null("Koi1") as Sprite3D if koi_pond != null else null
	_assert(koi0 != null and koi1 != null and koi0.axis == Vector3.AXIS_Y and koi1.axis == Vector3.AXIS_Y, "KoiPond_SE must have 2 horizontal XZ Koi sprites.")
	if koi0 != null:
		var p0: Vector3 = koi0.position
		for _i: int in range(10):
			world._process(0.05)
		_assert(koi0.position.distance_to(p0) > 0.10 and absf(koi0.position.y - 0.09) < 0.02, "Koi0 must swim horizontally in XZ plane.")

	var changing: ExpansionStation3D = world.buildings_root.get_node_or_null("ChangingRoom_NW") as ExpansionStation3D
	_assert(changing != null and not changing.is_interactive_service and not changing.reserve("bad_guest"), "ChangingRoom_NW must be decorative non-interactive.")

	# Verify interactive expansion stations: single-guest reserve -> start_service -> finished + cancel + species pose gating
	var souvenir: ExpansionStation3D = world.buildings_root.get_node_or_null("SouvenirShop_SW") as ExpansionStation3D
	var priv_bath: ExpansionStation3D = world.buildings_root.get_node_or_null("PrivateBath_NW") as ExpansionStation3D
	var inn_st: ExpansionStation3D = world.buildings_root.get_node_or_null("InnInterior_East") as ExpansionStation3D
	var msg_st: ExpansionStation3D = world.buildings_root.get_node_or_null("MassageInterior_East") as ExpansionStation3D
	var picnic_st: ExpansionStation3D = world.props_root.get_node_or_null("Picnic_West") as ExpansionStation3D
	for st: ExpansionStation3D in [souvenir, priv_bath, inn_st, msg_st, picnic_st, wm]:
		_assert(st != null and st.station_node != null, "Missing required ExpansionStation3D in MasterOnsenWorld.")
		if st == null or st.station_node == null:
			continue
		var exp_done: Array[String] = []
		var exp_canc: Array[String] = []
		st.station_node.finished.connect(func(vid: String) -> void: exp_done.append(vid))
		st.station_node.cancelled.connect(func(vid: String) -> void: exp_canc.append(vid))
		_assert(st.reserve("e1") and not st.reserve("e2"), "%s failed single-capacity reserve." % st.name)
		_assert(st.start_service("e1", null), "%s failed start_service." % st.name)
		st.station_node._process(6.0)
		_assert(exp_done.has("e1") and st.is_free(), "%s failed finished lifecycle." % st.name)
		_assert(st.reserve("e3") and st.cancel("e3") and exp_canc.has("e3") and st.is_free(), "%s failed cancel/reuse." % st.name)

	# Species-faithful pose gating check on inn (bear), private_bath (capybara), massage (shiba)
	if inn_st != null and not world.guest_spawner.active_animals.is_empty():
		var dummy_a: HybridAnimal3D = world.guest_spawner.active_animals[0]
		var orig_sp: String = dummy_a.species_id
		dummy_a.species_id = "cat"
		_assert(inn_st.reserve("sp_mismatch") and inn_st.start_service("sp_mismatch", dummy_a), "Inn start_service failed for non-bear.")
		var inn_rest: Sprite3D = inn_st.station_node.get_node_or_null("Resting") as Sprite3D
		_assert(inn_rest != null and not inn_rest.visible and dummy_a.visible, "Non-bear must NOT trigger sleeping-bear pose or disappear!")
		inn_st.cancel("sp_mismatch", dummy_a)
		dummy_a.species_id = "bear"
		_assert(inn_st.reserve("sp_match") and inn_st.start_service("sp_match", dummy_a), "Inn start_service failed for bear.")
		_assert(inn_rest != null and inn_rest.visible and not dummy_a.visible, "Matching bear should display sleeping-bear pose without duplicating guest.")
		inn_st.cancel("sp_match", dummy_a)
		inn_st.restore_guest(dummy_a)
		_assert(dummy_a.visible, "restore_guest did not restore animal visibility.")
		dummy_a.species_id = orig_sp

	# 7. Depth sorting & InterestPoint coverage
	_assert(world.interest_point_registry.get_all_points().size() >= 18, "Expected >= 18 InterestPoint3D nodes across Master World + Expansion.")
	for a: HybridAnimal3D in world.guest_spawner.active_animals:
		if is_instance_valid(a):
			_assert(a.sprite_3d.alpha_cut == SpriteBase3D.ALPHA_CUT_DISCARD and a.sprite_3d.render_priority == 0, "Depth sorting invariant broken on animal.")

	world.queue_free()
	await process_frame
	_finish()


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL MASTER MAP RECONSTRUCTION CHECKS PASSED.")
		quit(0)
	else:
		printerr("MASTER MAP CHECKS FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)
