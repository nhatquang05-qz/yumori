extends SceneTree

## Automated Verification & Performance Benchmark for SakuraTree3D (Yumori Stylized Organic 3D Standard).
## Verifies:
##   1. Clean GLB export (no Ref_Master_Plane / Ref_Sakura_Plane)
##   2. WindSway AnimationPlayer integration & LOOP_LINEAR
##   3. WindManager speed & strength control
##   4. Randomized start phase across trees
##   5. GPUParticles3D falling sakura petals
##   6. Dynamic shadow casting
##   7. Alpha Scissor & Alpha Hash material modes
##   8. Trunk StaticBody3D collision & NavigationObstacle3D
##   9. LOD0 <-> LOD1 switching (manual + camera ortho-size auto)
##  10. Performance benchmark with 10, 20, and 30 simultaneous SakuraTree3D instances
##
## Run with:
##   Godot --headless --path . --script res://tests/test_sakura_3d.gd

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("=== Yumori Sakura 3D Integration & Performance Verification ===")

	var tree_scene: PackedScene = load("res://scenes/hybrid_3d/sakura_tree_3d.tscn") as PackedScene
	_assert(tree_scene != null, "Failed to load res://scenes/hybrid_3d/sakura_tree_3d.tscn.")
	if tree_scene == null:
		_finish()
		return

	var preview_scene: PackedScene = load("res://scenes/hybrid_3d/sakura_preview.tscn") as PackedScene
	_assert(preview_scene != null, "Failed to load res://scenes/hybrid_3d/sakura_preview.tscn.")

	await _test_single_tree_and_preview(preview_scene)
	await _test_randomized_phase_and_wind_manager(tree_scene)
	await _benchmark_tree_counts(tree_scene, [10, 20, 30])

	_finish()


func _test_single_tree_and_preview(preview_scene: PackedScene) -> void:
	if preview_scene == null:
		return
	var preview: Node3D = preview_scene.instantiate() as Node3D
	get_root().add_child(preview)
	await process_frame
	await process_frame

	var tree: SakuraTree3D = preview.get_node_or_null("SakuraTree") as SakuraTree3D
	var wm: WindManager = preview.get_node_or_null("WindManager") as WindManager
	var sun: DirectionalLight3D = preview.get_node_or_null("SunLight") as DirectionalLight3D
	var cam: Camera3D = preview.get_node_or_null("CameraPivot/IsoCamera") as Camera3D

	_assert(tree != null, "SakuraPreview missing SakuraTree (SakuraTree3D).")
	_assert(wm != null, "SakuraPreview missing WindManager.")
	_assert(sun != null and sun.shadow_enabled, "SakuraPreview SunLight missing or shadow_enabled == false.")
	if tree == null or wm == null:
		preview.queue_free()
		return

	# 1. Verify ZERO Ref_Master_Plane / Ref_Sakura_Plane inside LOD0 & LOD1 GLB hierarchies
	_assert(not _has_node_prefix(tree.lod0_root, "Ref_"), "Ref_* plane leaked into sakura.glb (LOD0)!")
	_assert(not _has_node_prefix(tree.lod1_root, "Ref_"), "Ref_* plane leaked into sakura_lod1.glb (LOD1)!")

	# 2. Verify WindSway AnimationPlayer & LOOP_LINEAR
	var ap: AnimationPlayer = tree.get_active_animation_player()
	_assert(ap != null, "SakuraTree3D active AnimationPlayer missing.")
	if ap != null:
		_assert(ap.has_animation("WindSway"), "AnimationPlayer missing 'WindSway' animation.")
		var anim: Animation = ap.get_animation("WindSway")
		_assert(anim != null and anim.loop_mode == Animation.LOOP_LINEAR, "WindSway must use Animation.LOOP_LINEAR.")
		_assert(ap.is_playing(), "WindSway animation is not playing.")

	# 3. Verify WindManager controls speed & strength
	wm.set_wind_speed(1.75)
	wm.set_wind_strength(1.5)
	_assert(ap != null and ap.speed_scale > 1.5, "WindManager failed to increase WindSway speed_scale.")
	wm.set_wind_speed(0.4)
	wm.set_wind_strength(0.0)
	_assert(ap != null and is_equal_approx(ap.speed_scale, 0.0), "WindManager strength=0 should pause WindSway (speed_scale==0).")
	wm.set_wind_speed(1.0)
	wm.set_wind_strength(1.0)

	# 4. Verify GPUParticles3D falling petals
	_assert(tree.petals_particles != null, "SakuraPetals3D (GPUParticles3D) missing.")
	if tree.petals_particles != null:
		_assert(tree.petals_particles.emitting, "SakuraPetals3D should be emitting.")
		_assert(tree.petals_particles.process_material is ParticleProcessMaterial, "SakuraPetals3D missing ParticleProcessMaterial.")
		_assert(tree.petals_particles.draw_pass_1 is QuadMesh, "SakuraPetals3D missing shared petal QuadMesh.")

	# 5. Verify Dynamic Shadow Casting on meshes
	var mesh_count: int = _count_shadow_casting_meshes(tree.lod0_root)
	_assert(mesh_count >= 4, "Expected >= 4 shadow-casting meshes in LOD0, got %d." % mesh_count)

	# 6. Verify Alpha Scissor & Alpha Hash material modes
	var blossom_mats: Array[StandardMaterial3D] = tree.get_blossom_materials()
	_assert(blossom_mats.size() >= 2, "Expected blossom materials for LOD0 & LOD1, got %d." % blossom_mats.size())
	tree.blossom_alpha_mode = SakuraTree3D.AlphaMode.ALPHA_SCISSOR
	for m: StandardMaterial3D in blossom_mats:
		_assert(m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, "Expected TRANSPARENCY_ALPHA_SCISSOR.")
		_assert(m.cull_mode == BaseMaterial3D.CULL_DISABLED, "Blossom cards must use CULL_DISABLED.")
	tree.blossom_alpha_mode = SakuraTree3D.AlphaMode.ALPHA_HASH
	for m: StandardMaterial3D in blossom_mats:
		_assert(m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_HASH, "Expected TRANSPARENCY_ALPHA_HASH.")
	tree.blossom_alpha_mode = SakuraTree3D.AlphaMode.ALPHA_SCISSOR

	# 7. Verify Trunk Collision & NavigationObstacle3D
	_assert(tree.trunk_collision != null and tree.trunk_collision.get_child_count() > 0, "TrunkCollision missing CollisionShape3D.")
	_assert(tree.nav_obstacle != null, "NavObstacle (NavigationObstacle3D) missing.")
	if tree.nav_obstacle != null:
		_assert(tree.nav_obstacle.radius >= 0.5, "NavObstacle radius too small.")
		_assert(tree.nav_obstacle.affect_navigation_mesh, "NavObstacle must set affect_navigation_mesh = true.")

	# 8. Verify LOD0 <-> LOD1 switching (manual + auto ortho camera)
	tree.lod_mode = SakuraTree3D.LodMode.FORCE_LOD1
	_assert(tree.active_lod == 1 and tree.lod1_root.visible and not tree.lod0_root.visible, "FORCE_LOD1 failed.")
	tree.lod_mode = SakuraTree3D.LodMode.FORCE_LOD0
	_assert(tree.active_lod == 0 and tree.lod0_root.visible and not tree.lod1_root.visible, "FORCE_LOD0 failed.")
	if cam != null:
		tree.lod_mode = SakuraTree3D.LodMode.AUTO
		cam.size = 24.0
		tree._update_lod(true)
		_assert(tree.active_lod == 1, "AUTO LOD should switch to LOD1 when ortho camera.size >= threshold.")
		cam.size = 10.0
		tree._update_lod(true)
		_assert(tree.active_lod == 0, "AUTO LOD should switch back to LOD0 when ortho camera.size < threshold.")

	preview.queue_free()
	await process_frame


func _test_randomized_phase_and_wind_manager(tree_scene: PackedScene) -> void:
	var container := Node3D.new()
	var wm := WindManager.new()
	container.add_child(wm)
	get_root().add_child(container)
	await process_frame

	var phases: Array[float] = []
	for i: int in range(6):
		var t: SakuraTree3D = tree_scene.instantiate() as SakuraTree3D
		t.position = Vector3(float(i) * 4.5, 0.0, float(i % 2) * 3.5)
		container.add_child(t)
		phases.append(t.start_phase_sec)

	await process_frame
	_assert(wm.get_registered_3d_count() == 6, "Expected 6 SakuraTree3D auto-registered with WindManager, got %d." % wm.get_registered_3d_count())

	var distinct_count: int = 0
	for i: int in range(1, phases.size()):
		if absf(phases[i] - phases[0]) > 0.05:
			distinct_count += 1
	_assert(distinct_count >= 4, "Expected randomized WindSway start phases across trees, got %s." % str(phases))

	container.queue_free()
	await process_frame


func _benchmark_tree_counts(tree_scene: PackedScene, counts: Array[int]) -> void:
	print("--- Performance Benchmark (10 / 20 / 30 SakuraTree3D) ---")
	for count: int in counts:
		var root_node := Node3D.new()
		var wm := WindManager.new()
		root_node.add_child(wm)

		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 16.0
		cam.current = true
		cam.position = Vector3(14.0, 12.0, 14.0)
		root_node.add_child(cam)
		get_root().add_child(root_node)

		var t0_us: int = Time.get_ticks_usec()
		var cols: int = 6
		for i: int in range(count):
			var tree: SakuraTree3D = tree_scene.instantiate() as SakuraTree3D
			var gx: float = float(i % cols) * 4.8 - 12.0
			var gz: float = float(i / cols) * 4.8 - 10.0
			tree.position = Vector3(gx, 0.0, gz)
			root_node.add_child(tree)
		await process_frame
		var spawn_ms: float = float(Time.get_ticks_usec() - t0_us) / 1000.0

		# Measure 30 steady-state simulation frames (LOD0 + LOD1 mix test)
		var sim_t0: int = Time.get_ticks_usec()
		const FRAMES: int = 30
		for _f: int in range(FRAMES):
			await process_frame
		var avg_frame_ms: float = float(Time.get_ticks_usec() - sim_t0) / 1000.0 / float(FRAMES)
		var est_fps: float = 1000.0 / maxf(avg_frame_ms, 0.001)

		# Also test LOD1 zoom-out mode at same count
		cam.size = 24.0
		for child: Node in root_node.get_children():
			if child is SakuraTree3D:
				(child as SakuraTree3D)._update_lod(true)
		var lod1_t0: int = Time.get_ticks_usec()
		for _f: int in range(FRAMES):
			await process_frame
		var avg_lod1_ms: float = float(Time.get_ticks_usec() - lod1_t0) / 1000.0 / float(FRAMES)

		print("  [%2d trees] spawn=%.1f ms | LOD0 avg=%.2f ms (~%.0f FPS) | LOD1 avg=%.2f ms | WindMgr=%d" % [
			count, spawn_ms, avg_frame_ms, minf(est_fps, 999.0), avg_lod1_ms, wm.get_registered_3d_count()
		])
		_assert(wm.get_registered_3d_count() == count, "Expected %d registered trees in benchmark." % count)
		_assert(avg_frame_ms < 25.0, "Frame time too high for %d trees: %.2f ms." % [count, avg_frame_ms])

		root_node.queue_free()
		await process_frame


func _has_node_prefix(node: Node, prefix: String) -> bool:
	if node == null:
		return false
	if node.name.begins_with(prefix):
		return true
	for child: Node in node.get_children():
		if _has_node_prefix(child, prefix):
			return true
	return false


func _count_shadow_casting_meshes(node: Node) -> int:
	if node == null:
		return 0
	var c: int = 0
	if node is MeshInstance3D and (node as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
		c += 1
	for child: Node in node.get_children():
		c += _count_shadow_casting_meshes(child)
	return c


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL SAKURA 3D INTEGRATION & BENCHMARK CHECKS PASSED.")
		quit(0)
	else:
		printerr("SAKURA 3D CHECKS FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)
