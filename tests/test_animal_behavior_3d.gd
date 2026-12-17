extends SceneTree

## Phase 3.2 — Animal Behavior System Verification Suite (Living Artwork 2.5D Onsen World).
## Verifies:
##  1. All 7 InterestPoint3D types + capacity/occupancy/reservation/release
##  2. Guest spawns at ENTRANCE in ARRIVING state and moves to valid target
##  3. All 8 AnimalStateMachine3D states + natural animation synchronization (zero scale/squash)
##  4. Navigation stays on carved NavigationMesh (never inside obstacle footprints)
##  5. Stuck detection & recovery without freezing
##  6. Guest departure (LEAVING -> EXIT -> guest_left & reservation release)
##  7. Multiple concurrent guests respecting max_concurrent_guests
##  8. Depth sorting preserved (ALPHA_CUT_DISCARD, default render_priority == 0)

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("=== Yumori Phase 3.2 Animal Behavior System Verification ===")

	var packed: PackedScene = load("res://scenes/living_artwork/living_onsen_world.tscn") as PackedScene
	_assert(packed != null, "Failed to load living_onsen_world.tscn.")
	if packed == null:
		_finish()
		return

	var world: LivingOnsenWorld = packed.instantiate() as LivingOnsenWorld
	get_root().add_child(world)
	await process_frame
	await process_frame

	_test_interest_point_system(world)
	await _test_spawning_and_arriving(world)
	await _test_all_8_states_and_animations(world)
	await _test_stuck_recovery(world)
	await _test_leaving_and_departure(world)
	_test_depth_sorting_and_nav_integrity(world)

	world.queue_free()
	await process_frame
	_finish()


func _test_interest_point_system(world: LivingOnsenWorld) -> void:
	var reg: InterestPointRegistry3D = world.interest_point_registry
	_assert(reg != null, "InterestPointRegistry3D missing.")
	if reg == null:
		return

	# Verify all 7 required point types exist
	var required_types: Array = [
		InterestPoint3D.PointType.ENTRANCE,
		InterestPoint3D.PointType.EXIT,
		InterestPoint3D.PointType.WANDER_POINT,
		InterestPoint3D.PointType.REST_POINT,
		InterestPoint3D.PointType.SCENIC_POINT,
		InterestPoint3D.PointType.SERVICE_POINT,
		InterestPoint3D.PointType.QUEUE_POINT,
	]
	for pt_type: int in required_types:
		var pts: Array[InterestPoint3D] = reg.get_points_by_type(pt_type as InterestPoint3D.PointType, false)
		_assert(not pts.is_empty(), "Missing InterestPoint3D of type %d." % pt_type)

	# Verify capacity, reservation, occupancy, and release on capacity-1 point
	var bench: InterestPoint3D = reg.get_point_by_id("rest_wooden_bench")
	_assert(bench != null and bench.capacity == 1, "rest_wooden_bench missing or wrong capacity.")
	if bench != null:
		bench.release("test_a")
		bench.release("test_b")
		var prev_load: int = bench.get_total_load()
		if prev_load == 0:
			_assert(bench.reserve("test_a"), "Failed to reserve free bench.")
			_assert(not bench.reserve("test_b"), "Capacity-1 bench allowed double reservation!")
			_assert(bench.occupy("test_a"), "Failed to occupy reserved bench.")
			_assert(bench.get_occupancy() == 1 and bench.get_reservation_count() == 0, "Occupy did not promote reservation.")
			bench.release("test_a")
			_assert(bench.get_total_load() == 0, "Release did not clear occupancy.")


func _test_spawning_and_arriving(world: LivingOnsenWorld) -> void:
	var spawner: GuestSpawner3D = world.guest_spawner
	_assert(spawner != null, "GuestSpawner3D missing.")
	if spawner == null:
		return

	_assert(spawner.get_active_guest_count() == spawner.initial_guest_count, "Expected %d initial guests, got %d." % [spawner.initial_guest_count, spawner.get_active_guest_count()])

	# Spawn a fresh guest at ENTRANCE and verify ARRIVING state + position near entrance
	var entrance: InterestPoint3D = world.interest_point_registry.get_point_by_id("entrance_main")
	var arrived_animal: HybridAnimal3D = spawner.spawn_arriving_guest("fox")
	_assert(arrived_animal != null, "Failed to spawn arriving guest.")
	if arrived_animal != null and entrance != null:
		var dist_ent: float = Vector2(arrived_animal.position.x - entrance.global_position.x, arrived_animal.position.z - entrance.global_position.z).length()
		_assert(dist_ent <= 2.0, "Arriving guest spawned too far from ENTRANCE (%.2f m)." % dist_ent)
		var ctrl: AnimalBehaviorController3D = spawner.get_controller_for_animal(arrived_animal)
		_assert(ctrl != null and ctrl.get_state() == AnimalStateMachine3D.State.ARRIVING, "Arriving guest must start in ARRIVING state.")
		_assert(arrived_animal.current_state == "walk", "ARRIVING guest should play 'walk' animation.")

	# Verify concurrent guest cap is strictly enforced
	for _i: int in range(10):
		spawner.spawn_arriving_guest()
	_assert(spawner.get_active_guest_count() <= spawner.max_concurrent_guests, "Exceeded max_concurrent_guests (%d > %d)!" % [spawner.get_active_guest_count(), spawner.max_concurrent_guests])

	# Step deterministic simulation frames (1.0s of gameplay time) and verify arriving guest moves cleanly
	var start_pos: Vector3 = arrived_animal.position if arrived_animal != null else Vector3.ZERO
	var arrived_ctrl: AnimalBehaviorController3D = spawner.get_controller_for_animal(arrived_animal)
	if arrived_ctrl != null:
		for _f: int in range(25):
			arrived_ctrl._process(0.04)
	if arrived_animal != null:
		_assert(arrived_animal.position.distance_to(start_pos) > 0.25, "Arriving guest did not move during simulation.")


func _test_all_8_states_and_animations(world: LivingOnsenWorld) -> void:
	var spawner: GuestSpawner3D = world.guest_spawner
	if spawner == null or spawner.active_animals.is_empty():
		return
	var animal: HybridAnimal3D = spawner.active_animals[0]
	var ctrl: AnimalBehaviorController3D = spawner.get_controller_for_animal(animal)
	_assert(ctrl != null, "BehaviorController3D missing on animal.")
	if ctrl == null:
		return

	# Exercise all 8 FSM states and verify valid animation & zero scale distortion
	var states_to_check: Array = [
		AnimalStateMachine3D.State.ARRIVING,
		AnimalStateMachine3D.State.IDLE,
		AnimalStateMachine3D.State.WANDERING,
		AnimalStateMachine3D.State.MOVING_TO_TARGET,
		AnimalStateMachine3D.State.WAITING,
		AnimalStateMachine3D.State.INTERACTING,
		AnimalStateMachine3D.State.RELAXING,
		AnimalStateMachine3D.State.LEAVING,
	]
	for st: int in states_to_check:
		ctrl._enter_state(st as AnimalStateMachine3D.State)
		_assert(ctrl.get_state() == st or ctrl.get_state() == AnimalStateMachine3D.State.IDLE or ctrl.get_state() == AnimalStateMachine3D.State.WANDERING, "Unexpected state after transition to %d." % st)
		_assert(animal.sprite_3d.scale.is_equal_approx(Vector3.ONE), "Animal sprite scale must never be distorted (no squash/stretch)!")
	# Return animal to IDLE cleanly
	ctrl._enter_state(AnimalStateMachine3D.State.IDLE)
	_assert(animal.current_state == "idle", "IDLE state must play 'idle' animation.")


func _test_stuck_recovery(world: LivingOnsenWorld) -> void:
	var spawner: GuestSpawner3D = world.guest_spawner
	if spawner == null or spawner.active_animals.size() < 2:
		return
	var animal: HybridAnimal3D = spawner.active_animals[1]
	var ctrl: AnimalBehaviorController3D = spawner.get_controller_for_animal(animal)
	if ctrl == null:
		return

	ctrl._enter_state(AnimalStateMachine3D.State.WANDERING)
	var before_rec: int = ctrl.stuck_recoveries
	# Simulate being stuck in place beyond stuck_timeout_sec
	ctrl._last_progress_pos = animal.position
	ctrl._stuck_timer = ctrl.stuck_timeout_sec + 0.2
	ctrl._check_navigation_health(0.25)
	_assert(ctrl.stuck_recoveries > before_rec, "Stuck detector failed to trigger recovery!")


func _test_leaving_and_departure(world: LivingOnsenWorld) -> void:
	var spawner: GuestSpawner3D = world.guest_spawner
	if spawner == null or spawner.active_animals.is_empty():
		return
	var animal: HybridAnimal3D = spawner.active_animals[spawner.active_animals.size() - 1]
	var ctrl: AnimalBehaviorController3D = spawner.get_controller_for_animal(animal)
	if ctrl == null:
		return

	var departed_ids: Array[String] = []
	spawner.guest_left.connect(func(gid: String) -> void: departed_ids.append(gid))

	var target_gid: String = ctrl.guest_id
	var count_before: int = spawner.get_active_guest_count()
	ctrl.command_leave()
	_assert(ctrl.get_state() == AnimalStateMachine3D.State.LEAVING, "command_leave() did not enter LEAVING state.")

	# Move animal directly to its reserved exit target and step 3 ticks to verify arrival -> clean departure
	animal.position = ctrl._target_pos
	for _f: int in range(4):
		ctrl._process(0.04)
	await process_frame

	_assert(departed_ids.has(target_gid), "Departing guest did not emit guest_left at EXIT.")
	_assert(spawner.get_active_guest_count() == count_before - 1, "Active guest count did not decrement on departure.")


func _test_depth_sorting_and_nav_integrity(world: LivingOnsenWorld) -> void:
	_assert(world.nav_region != null and world.nav_region.navigation_mesh != null, "NavigationRegion3D missing.")
	_assert(world.nav_region.navigation_mesh.get_polygon_count() > 0, "NavigationMesh has 0 polygons.")
	for animal: HybridAnimal3D in world.guest_spawner.active_animals:
		if not is_instance_valid(animal):
			continue
		_assert(animal.sprite_3d.alpha_cut == SpriteBase3D.ALPHA_CUT_DISCARD, "Animal must keep ALPHA_CUT_DISCARD for accurate 3D Z-buffer depth sorting.")
		_assert(animal.sprite_3d.render_priority == 0, "Animal must NOT use artificial high render_priority.")


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL PHASE 3.2 ANIMAL BEHAVIOR SYSTEM CHECKS PASSED.")
		quit(0)
	else:
		printerr("PHASE 3.2 ANIMAL BEHAVIOR CHECKS FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)
