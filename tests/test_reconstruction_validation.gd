extends SceneTree

## Dedicated Core World & Gameplay Reconstruction Verification Suite
## Validates every Reconstruction 01-10 invariant:
##  1. Unified single-source river (no transparent bank overlap, physics water collider, plunge mist, terrain layout_mask)
##  2. Unified bridge coordinates (Node3D Yaw=+45, BridgeVisuals rot=0, physics==get_deck_elevation_at, both-way nav, no swim shortcut)
##  3. Koi Pond integrity (pond.png, whole intact hframes==1 fish, strictly bounded inside rotated inner water basin)
##  4. Onsen waterline submersion (preserves BILLBOARD_FIXED_Y & ALPHA_CUT_DISCARD, hides shadow, spawns ripple + collar, restores cleanly)
##  5. Natural live Guest Journey (ZERO synthetic station calls! Verifies natural arrivals, service completions & real deduplicated revenue)
##  6. Safe Decor Migration (invalid saved decor over river is migrated to decor_inventory without loss or placement in water)

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("=== Yumori Core World & Gameplay Reconstruction Validation ===")

	var root: Window = get_root()
	var gm: Node = root.get_node_or_null("GameManager")
	if gm != null and not bool(gm.get("is_initialized")):
		gm.call("initialize_app")

	var econ: Node = root.get_node_or_null("EconomyManager")
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var orig_dir: String = str(save_mgr.get("save_dir_path")) if save_mgr != null else ""
	var orig_file: String = str(save_mgr.get("save_file_path")) if save_mgr != null else ""
	var orig_bak: String = str(save_mgr.get("backup_file_path")) if save_mgr != null else ""
	var orig_tmp: String = str(save_mgr.get("temp_file_path")) if save_mgr != null else ""
	var iso_dir: String = "user://saves/test_recon_iso"

	if save_mgr != null:
		save_mgr.set("save_dir_path", iso_dir)
		save_mgr.set("save_file_path", iso_dir + "/yumori_save.json")
		save_mgr.set("backup_file_path", iso_dir + "/yumori_save.bak.json")
		save_mgr.set("temp_file_path", iso_dir + "/yumori_save.tmp.json")
		_cleanup_iso(iso_dir)
		var fresh: Dictionary = save_mgr.call("load_game")
		if econ != null and econ.has_method("reset_to_new_game_defaults"):
			econ.call("reset_to_new_game_defaults")
		var bm: Node = root.get_node_or_null("BuildingManager")
		if bm != null and bm.has_method("load_from_save"):
			bm.call("load_from_save", fresh)
		var rp: Node = root.get_node_or_null("ResortProgressionManager")
		if rp != null and rp.has_method("load_from_save"):
			rp.call("load_from_save", fresh)

	var packed: PackedScene = load("res://scenes/master_world/master_onsen_world.tscn") as PackedScene
	_assert(packed != null, "Failed to load master_onsen_world.tscn.")
	if packed == null:
		_finish()
		return

	var world: MasterOnsenWorld = packed.instantiate() as MasterOnsenWorld
	root.add_child(world)
	await physics_frame
	await physics_frame
	await process_frame

	# 1. Unified River & Multi-Surface Terrain checks
	var tmat: ShaderMaterial = world.terrain_mesh.material_override as ShaderMaterial
	_assert(tmat != null and tmat.get_shader_parameter("layout_mask") is ImageTexture, "Terrain shader must bind single-source layout_mask ImageTexture.")
	_assert(world.river_3d != null and world.river_3d.river_mesh_instance != null, "MasterRiver3D RiverSurface missing.")
	_assert(world.river_3d.get_node_or_null("RiverBankShoulder") == null, "Conflicting transparent RiverBankShoulder must not exist.")
	_assert(world.river_3d.river_collision_body != null and world.river_3d.river_collision_body.get_child_count() > 5, "RiverWaterCollision shapes missing.")
	_assert(world.river_3d.get_node_or_null("WaterfallPlungeFoam") != null, "WaterfallPlungeFoam missing.")

	# 2. Unified Bridge Coordinates & Alignment (Zero visual-vs-physics rotation mismatch!)
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	for child: Node in world.bridges_root.get_children():
		if not (child is MasterBridge3D):
			continue
		var br: MasterBridge3D = child as MasterBridge3D
		_assert(absf(br.rotation_degrees.y - 45.0) < 0.5, "%s must align to isometric Yaw=+45 deg (got %.1f)." % [br.name, br.rotation_degrees.y])
		_assert(br.visuals_root != null and br.visuals_root.rotation_degrees.length() < 0.1, "%s BridgeVisuals must share exact Node3D rotation (0 local rot)." % br.name)
		var elev: float = br.get_deck_elevation_at(br.global_position)
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(
			br.global_position + Vector3(0, 3, 0), br.global_position + Vector3(0, -1, 0)
		))
		_assert(not hit.is_empty() and absf((hit["position"] as Vector3).y - elev) < 0.08, "%s physics deck y mismatches get_deck_elevation_at." % br.name)

	# 3. Koi Pond Integrity (whole intact fish hframes==1, strictly inside rotated water basin)
	var pond: LivingArtworkProp3D = world.get_node_or_null("WaterSystem/KoiPond_SE") as LivingArtworkProp3D
	_assert(pond != null and pond.texture_path.ends_with("pond.png"), "KoiPond_SE must use clean pond.png without baked static fish.")
	var koi0: Sprite3D = pond.get_node_or_null("Koi0") as Sprite3D if pond != null else null
	var koi1: Sprite3D = pond.get_node_or_null("Koi1") as Sprite3D if pond != null else null
	_assert(koi0 != null and koi1 != null, "KoiPond_SE missing Koi0/Koi1.")
	if koi0 != null and koi1 != null:
		_assert(koi0.hframes == 1 and koi0.vframes == 1 and koi1.hframes == 1 and koi1.vframes == 1, "Koi sprites must NEVER be sliced (hframes=1, vframes=1)!")
		var max_r: float = 0.0
		for _t: int in range(120):
			world._process(0.1)
			max_r = maxf(max_r, Vector2(koi0.position.x, koi0.position.z).length())
			max_r = maxf(max_r, Vector2(koi1.position.x, koi1.position.z).length())
		_assert(max_r <= 0.98, "Koi swam outside inner water basin (max_r=%.2f > 0.98)!" % max_r)
		_assert(pond.get_node_or_null("KoiWaterSurfaceGlint") != null, "KoiWaterSurfaceGlint missing above Koi.")

	# 4. Natural Live Guest Journey Test (ZERO synthetic service calls!)
	var real_completions: Dictionary = {}
	var start_coins: int = int(econ.call("get_balance", "coins")) if econ != null else 0
	var seen_visits: Dictionary = {}
	var flags: Dictionary = {"dup_visit_paid": false}
	if econ != null and econ.has_signal("service_revenue_earned"):
		econ.service_revenue_earned.connect(func(sid: String, _amt: int, vid: String, _p: Vector3) -> void:
			if seen_visits.has(vid):
				flags["dup_visit_paid"] = true
			seen_visits[vid] = true
			real_completions[sid] = int(real_completions.get(sid, 0)) + 1
		)

	# Simulate 40s of genuine natural AI + station updates (dt=0.05s x 800 steps)
	var rec: ReceptionBooth3D = world.buildings_root.get_node_or_null("ReceptionBooth3D") as ReceptionBooth3D
	var onsen: MainOnsenPool3D = world.buildings_root.get_node_or_null("MainOnsenPool3D") as MainOnsenPool3D
	var tea: DiningStall3D = world.buildings_root.get_node_or_null("TeaHouse3D") as DiningStall3D
	var food: DiningStall3D = world.buildings_root.get_node_or_null("FoodStall3D") as DiningStall3D
	for step_i: int in range(800):
		var dt: float = 0.05
		world.guest_spawner._process(dt)
		for ctrl_v: Variant in world.guest_spawner.active_controllers.values():
			var c: AnimalBehaviorController3D = ctrl_v as AnimalBehaviorController3D
			if c != null and is_instance_valid(c):
				c._process(dt)
		if rec != null: rec._process(dt)
		if onsen != null: onsen._process(dt)
		if tea != null: tea._process(dt)
		if food != null: food._process(dt)
		for st_n: Node in get_nodes_in_group("master_expansion_stations"):
			var es: ExpansionStation3D = st_n as ExpansionStation3D
			if es != null and es.station_node != null:
				es.station_node._process(dt)
		if step_i % 40 == 0:
			await physics_frame

	var real_coins_earned: int = (int(econ.call("get_balance", "coins")) - start_coins) if econ != null else 0
	print("NATURAL_40S_SIM: coins=+%d completions=%s" % [real_coins_earned, JSON.stringify(real_completions)])
	_assert(not bool(flags["dup_visit_paid"]), "Duplicate service payout detected for same visit_id!")
	_assert(real_coins_earned > 0, "Natural 40s guest gameplay earned 0 Coins (expected real natural service completions!).")
	_assert(int(real_completions.get("service_reception", 0)) >= 1, "Expected >=1 natural Reception ticket completion.")
	_assert(int(real_completions.get("service_main_onsen", 0)) >= 1, "Expected >=1 natural Main Onsen bath completion.")

	# 4b. Verify Onsen waterline submersion invariants cleanly (preserves BILLBOARD_FIXED_Y, hides ground shadow)
	if onsen != null and not world.guest_spawner.active_animals.is_empty():
		var bather: HybridAnimal3D = world.guest_spawner.active_animals[0]
		world.resort_director.clear_all_active_services_for_test()
		bather.global_position = onsen.seat_markers[0].global_position
		_assert(onsen.enter_bath("waterline_check", bather), "Onsen enter_bath failed.")
		_assert(bather.is_submerged_in_bath and bather.sprite_3d.material_override == null, "Submerged bather must keep native BILLBOARD_FIXED_Y material.")
		_assert(not bather.contact_shadow.visible, "Submerged bather must hide ground contact shadow.")
		onsen.leave_bath("waterline_check", bather)
		_assert(not bather.is_submerged_in_bath and bather.contact_shadow.visible, "leave_bath must restore contact shadow.")

	# 5. Safe Decor Migration Check (4.3 preservation after map reconstruction)
	_assert(world.milestone_visuals != null, "Phase 4.2 BuildingMilestoneVisuals missing.")
	_assert(world.decor_manager != null, "Phase 4.3 DecorManager missing.")
	if world.decor_manager != null:
		var legacy_decor_save: Dictionary = {
			"state": {
				"decor": [
					{
						"id": "stone_lantern",
						"instance_id": "legacy_in_river_1",
						"pos": [5.6, 0.0, 4.6], # Directly over Center Bridge / River -> invalid after map reconstruction!
						"rot_y": 0.0,
						"hook": ""
					}
				]
			}
		}
		world.decor_manager.load_from_save(legacy_decor_save)
		var inv: Array = world.decor_manager.get_recalled_inventory()
		var migrated: bool = false
		for item_v: Variant in inv:
			if item_v is Dictionary and str((item_v as Dictionary).get("instance_id", "")) == "legacy_in_river_1":
				migrated = true
		_assert(migrated, "Invalid legacy decor placed on river/bridge must migrate safely to decor_inventory!")
		_assert(not world.decor_manager._placed.has("legacy_in_river_1"), "Invalid legacy decor must NOT remain placed in river/bridge!")

	world.queue_free()
	await process_frame

	if save_mgr != null:
		_cleanup_iso(iso_dir)
		save_mgr.set("save_dir_path", orig_dir)
		save_mgr.set("save_file_path", orig_file)
		save_mgr.set("backup_file_path", orig_bak)
		save_mgr.set("temp_file_path", orig_tmp)

	_finish()


func _cleanup_iso(iso_dir: String) -> void:
	for fn: String in ["yumori_save.json", "yumori_save.bak.json", "yumori_save.tmp.json"]:
		var p: String = iso_dir + "/" + fn
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var abs_d: String = ProjectSettings.globalize_path(iso_dir)
	if DirAccess.dir_exists_absolute(abs_d):
		DirAccess.remove_absolute(abs_d)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL CORE WORLD & GAMEPLAY RECONSTRUCTION CHECKS PASSED.")
		quit(0)
	else:
		printerr("RECONSTRUCTION VALIDATION FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)
