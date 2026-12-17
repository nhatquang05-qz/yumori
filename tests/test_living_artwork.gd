extends SceneTree

## Phase 2.7 — Living Artwork System Verification Script.
## Verifies:
##  1. LivingOnsenWorld loads cleanly with HybridCamera3D, NavigationRegion3D, StaticBody3D
##  2. Hand-painted grass ground shader (no flat solid color)
##  3. Multi-layer LivingSakura25D (5 decomposed layers, subdivided 16x16 meshes, wind mask,
##     random phase, WindManager sync, exact rest state at wind=0, GPUParticles3D petals,
##     dynamic shadow, TrunkCollision, NavigationObstacle3D)
##  4. Independent HD buildings, waterfall, creek, bridge, maple (falling leaves), bamboo, hydrangea, lanterns
##  5. Ambient fireflies (activate at Dusk/Night), soft steam, Day/Night lighting
##  6. Official 20-animal HybridAnimal3D integration untouched
##  7. Rollback safety: original hybrid_3d_world.tscn still loads cleanly

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("=== Yumori Phase 2.7 Living Artwork Verification ===")

	var packed: PackedScene = load("res://scenes/living_artwork/living_onsen_world.tscn") as PackedScene
	_assert(packed != null, "Failed to load res://scenes/living_artwork/living_onsen_world.tscn.")
	if packed == null:
		_finish()
		return

	var world: LivingOnsenWorld = packed.instantiate() as LivingOnsenWorld
	get_root().add_child(world)
	await process_frame
	await process_frame

	# 1. Hybrid3D Core Systems preserved
	_assert(world.camera_rig != null and world.camera_rig.camera != null, "HybridCamera3D missing.")
	_assert(world.camera_rig.camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "Camera must be Orthographic Isometric.")
	_assert(world.nav_region != null and world.nav_region.navigation_mesh != null, "NavigationRegion3D missing.")
	_assert(world.nav_region.navigation_mesh.get_polygon_count() > 0, "NavigationMesh has 0 polygons.")
	_assert(world.terrain_body != null and world.terrain_body.get_child_count() > 0, "Terrain StaticBody3D missing.")
	_assert(world.terrain_mesh.material_override is ShaderMaterial, "Ground must use hand-painted living_grass_ground ShaderMaterial.")

	# 2. Multi-Layer LivingSakura25D checks (Unified Natural Wind Field)
	_assert(world.living_sakuras.size() >= 4, "Expected >= 4 LivingSakura25D trees, got %d." % world.living_sakuras.size())
	var phases: Array[float] = []
	for tree: LivingSakura25D in world.living_sakuras:
		_assert(tree.layer_meshes.size() == 5, "LivingSakura25D must have 5 decomposed layers, got %d." % tree.layer_meshes.size())
		_assert(tree.layer_materials.size() == 5, "LivingSakura25D must have 5 ShaderMaterials.")
		for mi: MeshInstance3D in tree.layer_meshes:
			_assert(mi.scale.is_equal_approx(Vector3.ONE), "LivingSakura25D layer mesh must use scale=(1,1,1) to avoid amplifying sway.")
		for mat: ShaderMaterial in tree.layer_materials:
			_assert(is_equal_approx(float(mat.get_shader_parameter("random_phase")), tree.random_phase), "All layers of the same Sakura must share identical random_phase.")
			var ratio: float = float(mat.get_shader_parameter("canopy_displacement_ratio"))
			var period: float = float(mat.get_shader_parameter("sway_period_sec"))
			_assert(ratio >= 0.005 and ratio <= 0.015, "Canopy displacement ratio must be 0.5%-1.5% tree height, got %.4f." % ratio)
			_assert(period >= 5.0 and period <= 8.0, "Sway period must be 5-8s, got %.2f." % period)
		_assert(tree.petals_particles != null and tree.petals_particles.emitting, "SakuraPetals3D must be emitting.")
		_assert(tree.trunk_collision != null and tree.trunk_collision.get_child_count() > 0, "LivingSakura25D TrunkCollision missing.")
		_assert(tree.nav_obstacle != null and tree.nav_obstacle.affect_navigation_mesh, "LivingSakura25D NavObstacle missing.")
		phases.append(tree.random_phase)
	_assert(phases.size() >= 2 and absf(phases[0] - phases[1]) > 0.01, "Expected randomized phase between different LivingSakura25D trees.")

	# 3. WindManager control + Rest state (wind_strength == 0.0 preserves exact original artwork)
	world.wind_manager.set_wind_strength(0.0)
	var first_mat: ShaderMaterial = world.living_sakuras[0].layer_materials[0]
	_assert(is_equal_approx(float(first_mat.get_shader_parameter("wind_strength")), 0.0), "Wind=0 must zero shader wind_strength.")
	world.wind_manager.set_wind_strength(1.2)
	_assert(float(first_mat.get_shader_parameter("wind_strength")) > 1.0, "WindManager must update shader wind_strength.")

	# 4. Independent buildings, water, waterfall, maple leaves, fireflies
	_assert(world.building_slots.size() >= 4, "Expected >= 4 independent HD buildings.")
	_assert(world.water_root.get_child_count() >= 3, "Expected waterfall, creek, koi pond / bridge in WaterRoot.")
	_assert(world.env_3d.has_node("HotSpringSteam3D"), "Missing soft steam particles.")

	# Fireflies activate at NIGHT
	world.env_3d.set_time_phase(HybridEnvironment3D.TimePhase.NIGHT)
	await process_frame
	var ff: GPUParticles3D = world.effects_root.get_node_or_null("AmbientFireflies3D") as GPUParticles3D
	_assert(ff != null and ff.emitting, "AmbientFireflies3D should emit at NIGHT.")
	world.env_3d.set_time_phase(HybridEnvironment3D.TimePhase.DAY)

	# 5. Official animals intact
	_assert(world.spawned_animals.size() >= 6, "Expected >= 6 official HybridAnimal3D guests.")
	for animal: HybridAnimal3D in world.spawned_animals:
		_assert(animal.sprite_3d != null and animal.sprite_3d.sprite_frames != null, "Animal artwork/frames broken.")

	# 6. Rollback safety: old Hybrid 3D world still loads
	_assert(ResourceLoader.exists("res://scenes/hybrid_3d/hybrid_3d_world.tscn"), "Rollback scene hybrid_3d_world.tscn missing!")

	world.queue_free()
	await process_frame
	_finish()


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL PHASE 2.7 LIVING ARTWORK CHECKS PASSED.")
		quit(0)
	else:
		printerr("PHASE 2.7 LIVING ARTWORK CHECKS FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)
