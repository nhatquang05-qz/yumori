extends SceneTree

## Headless verification script for Phase 2.3 Environmental Animation.
## Run with:
##   Godot --headless --path . --script res://tests/test_environment_animation.gd

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== Yumori Phase 2.3 Environmental Animation Verification ===")

	var main_packed: PackedScene = load("res://scenes/world/main.tscn") as PackedScene
	_assert(main_packed != null, "Failed to load main.tscn.")
	if main_packed == null:
		_finish()
		return

	var main_node: Node2D = main_packed.instantiate() as Node2D
	get_root().add_child(main_node)

	var env_mgr: EnvironmentManager = main_node.get_node_or_null("EnvironmentManager") as EnvironmentManager
	_assert(env_mgr != null, "EnvironmentManager missing from Main scene.")
	if env_mgr == null:
		main_node.queue_free()
		_finish()
		return

	_test_shaders_assigned_correctly(main_node)
	_test_day_night_cycle_and_lights(env_mgr)
	_test_quality_and_performance_modes(env_mgr)
	_test_zero_per_frame_allocations(main_node, env_mgr)

	# Reset Engine.max_fps before quitting.
	env_mgr.performance_mode = EnvironmentManager.PerformanceMode.FPS_60
	main_node.queue_free()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("ALL ENVIRONMENTAL ANIMATION CHECKS PASSED.")
		quit(0)
	else:
		printerr("ENVIRONMENTAL ANIMATION CHECKS FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_shaders_assigned_correctly(main_node: Node2D) -> void:
	# Water sprites must have water_surface.gdshader.
	var water_layer: Node2D = main_node.get_node("WaterLayer") as Node2D
	_assert(water_layer.get_child_count() == 3, "Expected 3 water sprites.")
	for child: Node in water_layer.get_children():
		if child is Sprite2D:
			var mat: ShaderMaterial = (child as Sprite2D).material as ShaderMaterial
			_assert(mat != null and mat.shader != null, "Water sprite '%s' missing ShaderMaterial." % child.name)

	# Foliage decorations must have foliage_sway.gdshader; non-foliage & buildings must NOT.
	var sakura: Sprite2D = main_node.get_node("WorldRoot/Entities/dec_sakura_nw/Sprite") as Sprite2D
	var bench: Sprite2D = main_node.get_node("WorldRoot/Entities/dec_bench_sw/Sprite") as Sprite2D
	var reception_slot: BuildingSlot = main_node.get_node("WorldRoot/BuildingSlots").get_slot("reception")
	var reception_sprite: Sprite2D = reception_slot.visual_anchor.get_node("BuildingSprite") as Sprite2D

	_assert(sakura != null and sakura.material is ShaderMaterial, "Sakura foliage missing sway shader.")
	_assert(bench != null and bench.material == null, "Non-foliage decoration (bench) should not have sway shader.")
	_assert(reception_sprite != null and reception_sprite.material == null, "Buildings must NEVER have sway/stretch shader.")


func _test_day_night_cycle_and_lights(env_mgr: EnvironmentManager) -> void:
	env_mgr.graphics_quality = EnvironmentManager.GraphicsQuality.HIGH
	env_mgr.effects_enabled = true

	# Day phase: pure artwork white, no fireflies, no night lights.
	env_mgr.set_time_phase(EnvironmentManager.TimePhase.DAY)
	env_mgr._process(0.016)
	_assert(env_mgr.current_phase == EnvironmentManager.TimePhase.DAY, "Expected DAY phase.")
	_assert(env_mgr.get_ambient_color().is_equal_approx(Color.WHITE), "DAY tint must preserve pure white (#FFFFFF).")
	var day_counts: Dictionary = env_mgr.get_active_particle_counts()
	_assert(int(day_counts["fireflies"]) == 0, "Fireflies must not be active during DAY.")
	_assert(int(day_counts["lights"]) == 0, "Night lights must not be active during DAY.")

	# Morning & Dusk phases.
	env_mgr.set_time_phase(EnvironmentManager.TimePhase.MORNING)
	_assert(env_mgr.current_phase == EnvironmentManager.TimePhase.MORNING, "Expected MORNING phase.")
	env_mgr.set_time_phase(EnvironmentManager.TimePhase.DUSK)
	_assert(env_mgr.current_phase == EnvironmentManager.TimePhase.DUSK, "Expected DUSK phase.")

	# Night phase: night_factor near 1.0, lanterns & unlocked buildings glow, fireflies active.
	env_mgr.set_time_phase(EnvironmentManager.TimePhase.NIGHT)
	env_mgr._process(0.016)
	env_mgr._process(0.20) # Trigger culling pass
	_assert(env_mgr.current_phase == EnvironmentManager.TimePhase.NIGHT, "Expected NIGHT phase.")
	_assert(env_mgr.night_factor > 0.9, "Expected high night_factor during NIGHT.")
	var pooled: Dictionary = env_mgr.get_total_pooled_counts()
	_assert(int(pooled["steam"]) == 2, "Expected 2 deduplicated pooled steam emitters.")
	_assert(int(pooled["ripples"]) == 2, "Expected 2 water-isolated pooled ripples.")
	_assert(int(pooled["petals"]) == 5, "Expected 5 serene pooled petals.")
	_assert(int(pooled["fireflies"]) == 4, "Expected 4 serene pooled fireflies.")
	var night_counts: Dictionary = env_mgr.get_active_particle_counts()
	_assert(int(night_counts["lights"]) > 0, "Lantern/building lights should be active at NIGHT.")


func _test_quality_and_performance_modes(env_mgr: EnvironmentManager) -> void:
	env_mgr.set_time_phase(EnvironmentManager.TimePhase.NIGHT)

	# Low quality disables petals and fireflies.
	env_mgr.graphics_quality = EnvironmentManager.GraphicsQuality.LOW
	env_mgr._process(0.016)
	var low_counts: Dictionary = env_mgr.get_active_particle_counts()
	_assert(int(low_counts["petals"]) == 0, "LOW quality must cap petals to 0.")
	_assert(int(low_counts["fireflies"]) == 0, "LOW quality must cap fireflies to 0.")

	# Performance modes: 30 FPS power saver vs 60 FPS.
	env_mgr.performance_mode = EnvironmentManager.PerformanceMode.POWER_SAVER_30
	_assert(Engine.max_fps == 30, "POWER_SAVER_30 mode must set Engine.max_fps = 30.")
	env_mgr.performance_mode = EnvironmentManager.PerformanceMode.FPS_60
	_assert(Engine.max_fps == 60, "FPS_60 mode must set Engine.max_fps = 60.")

	# Toggle effects off.
	env_mgr.effects_enabled = false
	_assert(not env_mgr._ambient_fx_root.visible, "Disabling effects must hide AmbientFXPool.")
	_assert(not env_mgr._local_fx_root.visible, "Disabling effects must hide HotSpringSteam.")
	_assert(not env_mgr._water_fx_root.visible, "Disabling effects must hide WaterRipples.")
	env_mgr.effects_enabled = true


func _test_zero_per_frame_allocations(main_node: Node2D, env_mgr: EnvironmentManager) -> void:
	var fx_root: Node = main_node.get_node("EffectsLayer/AmbientFXPool")
	var lights_root: Node = main_node.get_node("WorldLightingLayer/NightLights")
	var before_fx: int = fx_root.get_child_count()
	var before_lights: int = lights_root.get_child_count()

	for _i: int in range(20):
		env_mgr._process(0.05)

	_assert(fx_root.get_child_count() == before_fx, "EnvironmentManager must not create new FX nodes per frame.")
	_assert(lights_root.get_child_count() == before_lights, "EnvironmentManager must not create new light nodes per frame.")
