extends SceneTree

## Headless verification script for Phase 3.1 Animal Entity System.
## Verifies all 20 species in AnimalDatabase, AnimalEntity reuse, all 7 animation states,
## flicker-free transitions, per-species FPS, AnimalManager pooling/capacity, tap interaction,
## Y-sorting with buildings, and dev-only AnimalDebugPreview.
## Run with:
##   Godot --headless --path . --script res://tests/test_animal_system.gd

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== Yumori Phase 3.1 Animal Entity System Verification ===")

	var main_packed: PackedScene = load("res://scenes/world/main.tscn") as PackedScene
	_assert(main_packed != null, "Failed to load main.tscn.")
	if main_packed == null:
		_finish()
		return

	var main_node: Node2D = main_packed.instantiate() as Node2D
	get_root().add_child(main_node)

	var animal_mgr: AnimalManager = main_node.get_node_or_null("AnimalManager") as AnimalManager
	var debug_preview: AnimalDebugPreview = main_node.get_node_or_null("AnimalDebugPreview") as AnimalDebugPreview
	_assert(animal_mgr != null, "AnimalManager missing from Main scene.")
	_assert(debug_preview != null, "AnimalDebugPreview missing from Main scene.")

	if animal_mgr != null:
		_test_database_all_20_species(animal_mgr)
		_test_spawn_all_20_and_all_7_states(animal_mgr)
		_test_flicker_free_and_fps(animal_mgr)
		_test_pooling_and_capacity(animal_mgr)
		_test_interaction_and_y_sorting(main_node, animal_mgr)

	if debug_preview != null:
		_test_debug_preview(debug_preview, animal_mgr)

	main_node.queue_free()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("ALL ANIMAL ENTITY SYSTEM CHECKS PASSED.")
		quit(0)
	else:
		printerr("ANIMAL ENTITY SYSTEM CHECKS FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_database_all_20_species(animal_mgr: AnimalManager) -> void:
	var db: AnimalDatabase = animal_mgr.database
	_assert(db.get_species_count() == 20, "Expected 20 animal species in database, got %d." % db.get_species_count())

	for sp: AnimalSpeciesData in db.get_all_species():
		_assert(not sp.id.is_empty(), "Species has empty ID.")
		_assert(not sp.display_name.is_empty(), "Species '%s' missing display_name." % sp.id)
		_assert(not sp.species.is_empty(), "Species '%s' missing species field." % sp.id)
		_assert(not sp.rarity.is_empty(), "Species '%s' missing rarity." % sp.id)
		_assert(not sp.description.is_empty(), "Species '%s' missing description." % sp.id)
		_assert(not sp.personality.is_empty(), "Species '%s' missing personality." % sp.id)
		_assert(not sp.resort_preferences.is_empty(), "Species '%s' missing resort_preferences." % sp.id)
		_assert(sp.move_speed > 0.0, "Species '%s' move_speed must be > 0." % sp.id)
		_assert(sp.size_scale > 0.0, "Species '%s' size_scale must be > 0." % sp.id)
		_assert(not sp.unlock_condition.is_empty(), "Species '%s' missing unlock_condition." % sp.id)
		for state: String in CharacterAnimationBuilder.STANDARD_STATES:
			_assert(sp.asset_ids.has(state), "Species '%s' missing asset_id for state '%s'." % [sp.id, state])


func _test_spawn_all_20_and_all_7_states(animal_mgr: AnimalManager) -> void:
	animal_mgr.despawn_all()
	var ids: PackedStringArray = animal_mgr.database.get_species_ids()
	for i: int in range(ids.size()):
		var entity: AnimalEntity = animal_mgr.spawn_animal(ids[i], Vector2(-300.0 + float(i * 30), 200.0), "idle")
		_assert(entity != null, "Failed to spawn species '%s'." % ids[i])
		if entity == null:
			continue
		for state: String in CharacterAnimationBuilder.STANDARD_STATES:
			_assert(entity.set_state(state), "Species '%s' failed to enter state '%s'." % [ids[i], state])
			_assert(entity.current_state == state, "Species '%s' current_state mismatch for '%s'." % [ids[i], state])

	_assert(animal_mgr.get_active_count() == 20, "Expected 20 active animals after spawning all species.")
	animal_mgr.despawn_all()


func _test_flicker_free_and_fps(animal_mgr: AnimalManager) -> void:
	var capy: AnimalEntity = animal_mgr.spawn_animal("capybara", Vector2(0.0, 220.0), "bath")
	_assert(capy != null, "Failed to spawn capybara.")
	if capy == null:
		return

	capy.character_sprite.frame = 2
	# Calling set_state with same state must NOT reset current frame.
	capy.set_state("bath")
	_assert(capy.character_sprite.frame == 2, "Redundant set_state() reset animation frame (causes flicker).")

	# Custom FPS override via speed_scale.
	capy.animation_controller.set_state_fps("bath", 12.0)
	_assert(capy.character_sprite.speed_scale > 1.5, "Custom FPS override did not adjust speed_scale.")

	# Facing flip_h without scale stretching.
	var scale_before: Vector2 = capy.character_sprite.scale
	capy.set_facing(Vector2.LEFT)
	_assert(capy.character_sprite.flip_h == true, "Facing LEFT should set flip_h = true.")
	_assert(capy.character_sprite.scale.is_equal_approx(scale_before), "Facing change must not distort sprite scale.")

	animal_mgr.despawn_animal(capy.instance_id)


func _test_pooling_and_capacity(animal_mgr: AnimalManager) -> void:
	animal_mgr.despawn_all()
	var orig_cap: int = animal_mgr.max_capacity
	animal_mgr.max_capacity = 3

	var a1: AnimalEntity = animal_mgr.spawn_animal("rabbit", Vector2(0.0, 100.0))
	var a2: AnimalEntity = animal_mgr.spawn_animal("cat", Vector2(40.0, 100.0))
	var a3: AnimalEntity = animal_mgr.spawn_animal("shiba", Vector2(80.0, 100.0))
	var blocked: AnimalEntity = animal_mgr.spawn_animal("duck", Vector2(120.0, 100.0))

	_assert(a1 != null and a2 != null and a3 != null, "Failed to spawn up to max_capacity.")
	_assert(blocked == null, "AnimalManager allowed spawning beyond max_capacity.")

	var pooled_before: int = animal_mgr.get_pooled_count()
	_assert(animal_mgr.despawn_animal(a2.instance_id), "Failed to despawn animal.")
	_assert(animal_mgr.get_pooled_count() == pooled_before + 1, "Despawned animal was not returned to pool.")

	var reused: AnimalEntity = animal_mgr.spawn_animal("duck", Vector2(120.0, 100.0))
	_assert(reused != null and reused == a2, "AnimalManager did not reuse pooled AnimalEntity instance.")

	animal_mgr.despawn_all()
	animal_mgr.max_capacity = orig_cap


func _test_interaction_and_y_sorting(main_node: Node2D, animal_mgr: AnimalManager) -> void:
	# Reception slot is at y=1153 on Onsen 2.4.2; shiba at y=1230 should Y-sort in front of reception.
	var shiba: AnimalEntity = animal_mgr.spawn_animal("shiba", Vector2(54.0, 1230.0), "idle")
	_assert(shiba != null, "Failed to spawn shiba for interaction test.")
	if shiba == null:
		return

	var reception: BuildingSlot = main_node.get_node("WorldRoot/BuildingSlots").get_slot("reception")
	_assert(
		WorldCoordinates.should_render_in_front(shiba, reception),
		"Animal at y=1230 should render in front of reception at y=1153."
	)

	# Tap hit-test near center of shiba sprite.
	var hit_rect: Rect2 = shiba.get_world_hit_rect()
	var tapped: AnimalEntity = animal_mgr.handle_world_tap(hit_rect.get_center(), true)
	_assert(tapped == shiba, "Tap hit-test did not detect shiba.")
	_assert(shiba.current_state == "happy", "Tapping animal should trigger happy reaction.")
	_assert(shiba.interaction_banner.visible, "Tapping animal should display name/state banner.")

	animal_mgr.despawn_all()


func _test_debug_preview(debug_preview: AnimalDebugPreview, animal_mgr: AnimalManager) -> void:
	_assert(not debug_preview.show_preview_panel, "AnimalDebugPreview panel should default to hidden.")
	var count: int = debug_preview.spawn_all_species_grid()
	_assert(count == 20, "AnimalDebugPreview.spawn_all_species_grid() should spawn 20 species.")
	var next_state: String = debug_preview.cycle_animation_state(1)
	_assert(CharacterAnimationBuilder.is_standard_state(next_state), "Debug preview cycled to invalid animation state.")
	debug_preview.clear_preview()
	_assert(animal_mgr.get_active_count() == 0, "AnimalDebugPreview.clear_preview() failed to clear active animals.")
