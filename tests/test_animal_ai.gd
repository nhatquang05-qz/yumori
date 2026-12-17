extends SceneTree

## Headless verification script for Phase 3.2 Animal AI & Navigation.
## Verifies NavigationRegion2D mesh baking, bridge vs stream blocking, all 6 AI states,
## unreachable target recovery, GuestSpawner entrance/exit lifecycle, and 10/20/30 animal stress test.
## Run with:
##   Godot --headless --path . --script res://tests/test_animal_ai.gd

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== Yumori Phase 3.2 Animal AI & Navigation Verification ===")

	var main_packed: PackedScene = load("res://scenes/world/main.tscn") as PackedScene
	_assert(main_packed != null, "Failed to load main.tscn.")
	if main_packed == null:
		_finish()
		return

	var main_node: Node2D = main_packed.instantiate() as Node2D
	get_root().add_child(main_node)
	# Disable auto initial spawns during deterministic unit assertions.
	var spawner: GuestSpawner = main_node.get_node("GuestSpawner") as GuestSpawner
	spawner.spawning_enabled = false

	await process_frame
	await process_frame

	var world_nav: WorldNavigation = main_node.get_node("WorldNavigation") as WorldNavigation
	var animal_mgr: AnimalManager = main_node.get_node("AnimalManager") as AnimalManager
	animal_mgr.despawn_all()

	_test_navigation_mesh_and_regions(world_nav)
	await _test_ai_states_and_movement(world_nav, animal_mgr)
	await _test_guest_spawner_and_exit_lifecycle(spawner, world_nav, animal_mgr)
	await _test_stress_10_20_30_animals(world_nav, animal_mgr)

	main_node.queue_free()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("ALL ANIMAL AI & NAVIGATION CHECKS PASSED.")
		quit(0)
	else:
		printerr("ANIMAL AI & NAVIGATION CHECKS FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_navigation_mesh_and_regions(world_nav: WorldNavigation) -> void:
	var nav_region: NavigationRegion2D = world_nav.get_navigation_region()
	_assert(nav_region != null, "WorldNavigation missing NavigationRegion2D.")
	_assert(nav_region.navigation_polygon != null, "NavigationRegion2D missing baked NavigationPolygon.")
	if nav_region.navigation_polygon != null:
		_assert(
			nav_region.navigation_polygon.get_polygon_count() > 0,
			"Baked NavigationPolygon has 0 polygons."
		)

	# Verify bridge walkable vs stream/basin/reception blocked.
	_assert(world_nav.is_point_walkable(Vector2(6.0, 80.0)), "Wooden bridge center must be walkable.")
	_assert(world_nav.is_point_walkable(world_nav.get_entrance_position()), "Entrance point must be walkable.")
	_assert(world_nav.is_point_walkable(world_nav.get_reception_position()), "Reception point must be walkable.")
	_assert(not world_nav.is_point_walkable(Vector2(0.0, 320.0)), "Stream off-bridge must be blocked.")
	_assert(not world_nav.is_point_walkable(Vector2(91.0, -880.0)), "Hot spring basin must be blocked.")
	_assert(not world_nav.is_point_walkable(Vector2(54.0, 1050.0)), "Reception building footprint must be blocked.")


func _test_ai_states_and_movement(world_nav: WorldNavigation, animal_mgr: AnimalManager) -> void:
	var guest: AnimalEntity = animal_mgr.spawn_animal_with_ai(
		"shiba", world_nav.get_entrance_position(), AnimalAIController.AIState.ARRIVING
	)
	_assert(guest != null, "Failed to spawn AI animal.")
	if guest == null:
		return

	_assert(guest.get_ai_state_name() == "arriving", "Initial AI state should be 'arriving'.")
	_assert(guest.current_state == "walk", "Arriving animal should play 'walk' animation.")

	# Step movement toward reception.
	var start_y: float = guest.position.y
	for _i: int in range(30):
		guest.ai_controller._process(0.05)
	_assert(guest.position.y < start_y - 20.0, "Arriving animal did not move toward reception.")
	_assert(world_nav.is_point_walkable(guest.position), "Animal moved into non-walkable area.")

	# Verify all 6 states can transition cleanly.
	guest.ai_controller.move_to_world_target(Vector2(85.0, -660.0), AnimalAIController.AIState.MOVING_TO_TARGET)
	_assert(guest.get_ai_state_name() == "moving_to_target", "Expected 'moving_to_target' state.")
	guest.ai_controller.start_ai(AnimalAIController.AIState.WANDERING)
	_assert(guest.get_ai_state_name() == "wandering", "Expected 'wandering' state.")
	guest.ai_controller.start_ai(AnimalAIController.AIState.IDLE)
	_assert(guest.get_ai_state_name() == "idle" and guest.current_state == "idle", "Expected 'idle' AI & anim state.")
	guest.ai_controller.start_ai(AnimalAIController.AIState.WAITING)
	_assert(guest.get_ai_state_name() == "waiting", "Expected 'waiting' state.")
	guest.ai_controller.command_leave()
	_assert(guest.get_ai_state_name() == "leaving", "Expected 'leaving' state.")

	# Unreachable/blocked target must clamp safely instead of breaking AI.
	guest.ai_controller.move_to_world_target(Vector2(91.0, -880.0), AnimalAIController.AIState.MOVING_TO_TARGET)
	_assert(guest.ai_controller.ai_enabled, "AI should remain healthy after blocked target request.")

	animal_mgr.despawn_all()


func _test_guest_spawner_and_exit_lifecycle(
	spawner: GuestSpawner,
	world_nav: WorldNavigation,
	animal_mgr: AnimalManager
) -> void:
	animal_mgr.despawn_all()
	spawner.max_concurrent_guests = 4

	var g: AnimalEntity = spawner.spawn_arriving_guest("capybara")
	_assert(g != null, "GuestSpawner failed to spawn arriving guest.")
	if g != null:
		_assert(world_nav.is_point_walkable(g.position), "Spawned guest is not on a walkable position.")
		# Place near exit and command leave -> should auto-despawn back into pool.
		g.position = world_nav.get_exit_position() + Vector2(0.0, -10.0)
		g.ai_controller.command_leave()
		g.ai_controller._process(0.05)
		g.ai_controller._process(0.05)
		_assert(animal_mgr.get_active_count() == 0, "Departing guest did not auto-despawn at exit.")
		_assert(animal_mgr.get_pooled_count() >= 1, "Despawned departing guest was not pooled.")


func _test_stress_10_20_30_animals(world_nav: WorldNavigation, animal_mgr: AnimalManager) -> void:
	var orig_cap: int = animal_mgr.max_capacity
	animal_mgr.max_capacity = 30
	var species_ids: PackedStringArray = animal_mgr.database.get_species_ids()

	for target_count: int in [10, 20, 30]:
		animal_mgr.despawn_all()
		for i: int in range(target_count):
			var sp_id: String = species_ids[i % species_ids.size()]
			var pt: Vector2 = world_nav.get_random_wander_position()
			var e: AnimalEntity = animal_mgr.spawn_animal_with_ai(sp_id, pt, AnimalAIController.AIState.WANDERING)
			_assert(e != null, "Stress test (%d): failed to spawn animal #%d." % [target_count, i])

		_assert(animal_mgr.get_active_count() == target_count, "Stress test: expected %d active animals." % target_count)

		var t0: int = Time.get_ticks_usec()
		for _step: int in range(30):
			for entity: AnimalEntity in animal_mgr.get_all_animals():
				entity.ai_controller._process(0.033)
		var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		var avg_frame_ms: float = elapsed_ms / 30.0
		print("  Stress test %d animals: avg AI+move step = %.3f ms/frame" % [target_count, avg_frame_ms])
		_assert(avg_frame_ms < 8.0, "Stress test (%d): AI step too slow (%.3f ms/frame)." % [target_count, avg_frame_ms])

		for entity: AnimalEntity in animal_mgr.get_all_animals():
			_assert(world_nav.is_point_walkable(entity.position), "Stress test (%d): animal clipped out of walkable area." % target_count)

	animal_mgr.despawn_all()
	animal_mgr.max_capacity = orig_cap
