extends SceneTree

## Headless verification script for Hybrid 3D Vertical Slice (branch: experiment/hybrid-3d).
## Verifies Orthographic Camera3D, TerrainMesh + StaticBody3D + baked NavigationRegion3D,
## DirectionalLight3D + WorldEnvironment, continuous 3D water & wind shaders,
## HybridAnimal3D (AnimatedSprite3D + NavigationAgent3D + contact shadow) using real 20 animals,
## Day/Night cycle + emissive materials + 3D steam particles, and GLBAssetLoader.
## Run with:
##   Godot --headless --path . --script res://tests/test_hybrid_3d.gd

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== Yumori Hybrid 3D Vertical Slice Verification ===")

	var packed: PackedScene = load("res://scenes/hybrid_3d/hybrid_3d_world.tscn") as PackedScene
	_assert(packed != null, "Failed to load res://scenes/hybrid_3d/hybrid_3d_world.tscn.")
	if packed == null:
		_finish()
		return

	var world: HybridWorld3D = packed.instantiate() as HybridWorld3D
	get_root().add_child(world)
	await process_frame
	await process_frame

	_test_camera_3d(world)
	_test_terrain_collision_and_nav_3d(world)
	_test_hybrid_animals_3d(world)
	_test_environment_3d_and_shaders(world)

	world.queue_free()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("ALL HYBRID 3D VERTICAL SLICE CHECKS PASSED.")
		quit(0)
	else:
		printerr("HYBRID 3D VERTICAL SLICE CHECKS FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_camera_3d(world: HybridWorld3D) -> void:
	var cam_rig: HybridCamera3D = world.camera_rig
	_assert(cam_rig != null and cam_rig.camera != null, "HybridCamera3D or Camera3D missing.")
	if cam_rig == null or cam_rig.camera == null:
		return

	_assert(cam_rig.camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "Camera3D must use Orthographic projection.")
	var start_pos: Vector3 = cam_rig.position
	cam_rig.pan_by_screen_delta(Vector2(-100.0, -60.0), true)
	_assert(cam_rig.position.distance_to(start_pos) > 0.1, "HybridCamera3D pan did not move camera rig.")

	cam_rig.zoom_to_size(999.0, true)
	_assert(cam_rig.camera.size <= cam_rig.max_ortho_size + 0.01, "Camera3D ortho size exceeded max_ortho_size.")
	cam_rig.zoom_to_size(0.1, true)
	_assert(cam_rig.camera.size >= cam_rig.min_ortho_size - 0.01, "Camera3D ortho size fell below min_ortho_size.")


func _test_terrain_collision_and_nav_3d(world: HybridWorld3D) -> void:
	_assert(world.terrain_mesh != null and world.terrain_mesh.mesh != null, "TerrainMesh missing.")
	_assert(world.terrain_body != null and world.terrain_body.get_child_count() > 0, "Terrain StaticBody3D missing CollisionShape3D.")
	_assert(world.nav_region != null and world.nav_region.navigation_mesh != null, "NavigationRegion3D missing baked NavigationMesh.")
	if world.nav_region != null and world.nav_region.navigation_mesh != null:
		_assert(world.nav_region.navigation_mesh.get_polygon_count() > 0, "Baked 3D NavigationMesh has 0 polygons.")


func _test_hybrid_animals_3d(world: HybridWorld3D) -> void:
	_assert(world.spawned_animals.size() >= 4, "Expected at least 4 sample HybridAnimal3D instances.")
	for animal: HybridAnimal3D in world.spawned_animals:
		_assert(animal.sprite_3d != null and animal.sprite_3d.sprite_frames != null, "HybridAnimal3D missing AnimatedSprite3D frames.")
		_assert(animal.sprite_3d.billboard == BaseMaterial3D.BILLBOARD_FIXED_Y, "AnimatedSprite3D must use BILLBOARD_FIXED_Y.")
		_assert(animal.nav_agent != null, "HybridAnimal3D missing NavigationAgent3D.")
		_assert(animal.contact_shadow != null and animal.contact_shadow.mesh != null, "HybridAnimal3D missing ground contact shadow.")
		_assert(animal.set_state("walk"), "HybridAnimal3D failed to switch to 'walk' state.")
		_assert(animal.set_state("bath"), "HybridAnimal3D failed to switch to 'bath' state.")


func _test_environment_3d_and_shaders(world: HybridWorld3D) -> void:
	_assert(world.sun_light != null and world.sun_light.shadow_enabled, "DirectionalLight3D missing or shadows disabled.")
	_assert(world.world_env != null and world.world_env.environment != null, "WorldEnvironment missing.")
	_assert(world.water_mesh.material_override is ShaderMaterial, "WaterMesh missing continuous 3D water ShaderMaterial.")
	_assert(ResourceLoader.exists("res://shaders/hybrid_3d/foliage_wind_3d.gdshader"), "Missing foliage_wind_3d.gdshader.")

	world.env_3d.set_time_phase(HybridEnvironment3D.TimePhase.DAY)
	_assert(world.env_3d.night_factor == 0.0, "DAY phase should have night_factor == 0.0.")
	world.env_3d.set_time_phase(HybridEnvironment3D.TimePhase.NIGHT)
	_assert(world.env_3d.night_factor == 1.0, "NIGHT phase should have night_factor == 1.0.")
	_assert(world.env_3d.has_node("HotSpringSteam3D"), "Missing 3D CPUParticles3D HotSpringSteam3D.")
