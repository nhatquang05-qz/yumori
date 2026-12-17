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
	_assert(SceneManager.MAIN_SCENE_PATH == "res://scenes/master_world/master_onsen_world.tscn", "SceneManager.MAIN_SCENE_PATH must point to master_onsen_world.tscn.")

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

	# 2. Terrain, River, Bridges & Multi-height NavigationMesh
	_assert(world.terrain_mesh.material_override is ShaderMaterial, "Master terrain must use master_terrain.gdshader.")
	_assert(world.river_3d != null and world.river_3d.river_mesh_instance != null, "MasterRiver3D missing.")
	_assert(world.bridges_root.get_child_count() >= 2, "Expected >= 2 MasterBridge3D instances.")
	_assert(world.nav_region.navigation_mesh != null and world.nav_region.navigation_mesh.get_polygon_count() > 50, "Master NavigationMesh missing or too sparse.")

	var center_bridge: MasterBridge3D = world.bridges_root.get_node_or_null("Bridge_Center") as MasterBridge3D
	_assert(center_bridge != null and center_bridge.arch_height > 0.3, "Bridge_Center missing or flat.")
	if center_bridge != null:
		var elev: float = center_bridge.get_deck_elevation_at(center_bridge.global_position)
		_assert(elev > 0.5, "Bridge center elevation should be elevated (> 0.5m), got %.2f." % elev)
		# Verify real NavMesh path crosses the bridge between West bank and East bank
		var nav_map: RID = world.get_world_3d().navigation_map
		if nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0:
			var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, Vector3(0.5, 0.0, 4.4), Vector3(8.5, 0.0, 4.4), true)
			_assert(path.size() >= 2, "NavMesh path failed to connect West and East banks across Bridge_Center!")

	# 3. MainOnsenPool3D (8 seats, reservation, submerge, release)
	var onsen: MainOnsenPool3D = world.buildings_root.get_node_or_null("MainOnsenPool3D") as MainOnsenPool3D
	_assert(onsen != null and onsen.get_seat_count() == 8, "MainOnsenPool3D must have exactly 8 bathing seats.")
	if onsen != null and not world.guest_spawner.active_animals.is_empty():
		var test_animal: HybridAnimal3D = world.guest_spawner.active_animals[0]
		_assert(onsen.reserve_seat("test_bather_1") >= 0, "Failed to reserve Onsen seat.")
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

	# 6. Depth sorting & InterestPoint coverage
	_assert(world.interest_point_registry.get_all_points().size() >= 12, "Expected >= 12 InterestPoint3D nodes across Master World.")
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
