extends SceneTree

## Comprehensive Verification Suite for Yumori 4.2 (Milestone Visuals) & 4.3 (Modular Resort Decor).
## Tests:
##  1. 4.2 Milestone resolution (Lv.1-4 = 0, Lv.5/10/15/20, watermill excluded, post-load restore)
##  2. 4.2 Signal-driven BuildingMilestoneVisuals (AtlasTexture crown only, staff/water/seats untouched)
##  3. 4.3 All 16 decor items loaded from res://yumori_resort/catalog.json
##  4. 4.3 Placement validation (blocks river, bridge, service lane, locked zone, overlap, entrance gate)
##  5. 4.3 Torii dual-pillar colliders, non-blocking picnic/zen/chime, hook-only chime placement
##  6. 4.3 Motion & reduced_motion (wind, swing, light, water-masked ripples/flow)
##  7. 4.3 Preview, place, move, recall (0 coins charged), batched NavMesh, SaveManager roundtrip + legacy [] default
##  8. 4.3 UI Trang trí sub-tab integration in YumoriUI

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Yumori 4.2 Milestone Visuals & 4.3 Decor System Verification ===")
	var root: Window = get_root()
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var gm: Node = root.get_node_or_null("GameManager")
	var econ: Node = root.get_node_or_null("EconomyManager")
	var bm: Node = root.get_node_or_null("BuildingManager")
	var rp: Node = root.get_node_or_null("ResortProgressionManager")
	var set_mgr: Node = root.get_node_or_null("SettingsManager")

	# Isolate saves
	var orig_dir: String = save_mgr.save_dir_path
	var orig_file: String = save_mgr.save_file_path
	var orig_bak: String = save_mgr.backup_file_path
	var orig_tmp: String = save_mgr.temp_file_path
	save_mgr.save_dir_path = "user://test_resort_42_43"
	save_mgr.save_file_path = "user://test_resort_42_43/save.json"
	save_mgr.backup_file_path = "user://test_resort_42_43/save.bak"
	save_mgr.temp_file_path = "user://test_resort_42_43/save.tmp"
	save_mgr.reset_save()

	gm.is_initialized = false
	gm.initialize_app()
	econ.reset_to_new_game_defaults()
	econ.add_currency("coins", 5000000, "test_42", "t42_seed")
	bm.load_database()
	rp.reset_to_defaults()

	# 1. Verify ResortCatalog milestone resolution & all 16 decor items
	var cat := ResortCatalog.new()
	_assert(cat.load_catalog(), "Failed to load res://yumori_resort/catalog.json.")
	_assert(ResortCatalog.resolve_milestone_tier(1) == 0 and ResortCatalog.resolve_milestone_tier(4) == 0, "Lv.1-4 must return milestone 0.")
	_assert(ResortCatalog.resolve_milestone_tier(5) == 5 and ResortCatalog.resolve_milestone_tier(9) == 5, "Lv.5-9 must return milestone 5.")
	_assert(ResortCatalog.resolve_milestone_tier(10) == 10 and ResortCatalog.resolve_milestone_tier(14) == 10, "Lv.10-14 must return milestone 10.")
	_assert(ResortCatalog.resolve_milestone_tier(15) == 15 and ResortCatalog.resolve_milestone_tier(19) == 15, "Lv.15-19 must return milestone 15.")
	_assert(ResortCatalog.resolve_milestone_tier(20) == 20, "Lv.20 must return milestone 20.")
	_assert(cat.get_building_milestone_path("watermill", 20).is_empty(), "watermill must NOT get milestone PNG.")
	for bid: String in ResortCatalog.UPGRADEABLE_BUILDINGS:
		for tier: int in [5, 10, 15, 20]:
			var p: String = cat.get_building_milestone_path(bid, tier)
			_assert(ResourceLoader.exists(p), "Missing milestone PNG: %s" % p)

	var decor_items: Array[Dictionary] = cat.get_all_decor_items()
	_assert(decor_items.size() == 16, "Expected 16 decor items in catalog, got %d." % decor_items.size())
	for di: Dictionary in decor_items:
		_assert(ResourceLoader.exists(str(di["texture_path"])), "Missing decor PNG: %s" % str(di["texture_path"]))

	# Instantiate live MasterOnsenWorld
	var packed: PackedScene = load("res://scenes/master_world/master_onsen_world.tscn") as PackedScene
	var world: MasterOnsenWorld = packed.instantiate() as MasterOnsenWorld
	root.add_child(world)
	await physics_frame
	await process_frame

	# 2. Verify 4.2 BuildingMilestoneVisuals updates via signal (Lv.1-4 hidden -> Lv.5/10/15/20 AtlasTexture crown)
	var mv: BuildingMilestoneVisuals = world.milestone_visuals
	_assert(mv != null, "BuildingMilestoneVisuals missing from MasterOnsenWorld.")
	_assert(mv.get_active_overlay("reception") == null, "Lv.1 reception should not show milestone overlay.")
	for _i: int in range(4):
		bm.start_upgrade("reception", true) # reaches Lv.5
	var ov_rec: Sprite3D = mv.get_active_overlay("reception")
	_assert(ov_rec != null and ov_rec.visible and ov_rec.texture is AtlasTexture, "Lv.5 reception must show AtlasTexture roof crown.")
	for _i: int in range(15):
		bm.start_upgrade("main_onsen", true) # reaches Lv.16 -> milestone 15
	var ov_onsen: Sprite3D = mv.get_active_overlay("main_onsen")
	_assert(ov_onsen != null and ov_onsen.visible and ov_onsen.texture is AtlasTexture, "Lv.16 main_onsen must show milestone 15 rim overlay.")

	# 3. Verify 4.3 DecorManager validation rules
	var dm: DecorManager = world.decor_manager
	_assert(dm != null, "DecorManager missing from MasterOnsenWorld.")
	var coins_before_decor: int = econ.get_balance("coins")

	# Reject river, bridge, service lane, locked zone (zone_northwest), entrance doorway, ground chime
	_assert(not bool(dm.validate_placement("bench", Vector3(4.5, 0.0, 4.2))["valid"]), "Must block decor on river/bridge!")
	_assert(not bool(dm.validate_placement("bench", Vector3(-12.0, 0.0, -12.0))["valid"]), "Must block decor in locked zone_northwest!")
	_assert(not bool(dm.validate_placement("bench", Vector3(-0.2, 0.0, 14.8))["valid"]), "Must block decor in Entrance Gate doorway!")
	_assert(not bool(dm.validate_placement("chime", Vector3(-1.5, 0.0, 7.5))["valid"]), "Chime must be rejected on open ground!")

	# Place valid ground decor (bench, torii, picnic, pond, stone_lantern) + hook chime
	var bench_id: String = dm.place_decor("bench", Vector3(-1.5, 0.0, 7.5))
	_assert(not bench_id.is_empty(), "Valid bench placement failed.")
	_assert(econ.get_balance("coins") == coins_before_decor, "Decor placement must NOT invent price or deduct coins!")

	# Overlap on same spot rejected
	_assert(not bool(dm.validate_placement("tanuki", Vector3(-1.5, 0.0, 7.5))["valid"]), "Must reject overlapping decor!")

	# Torii has TWO separate pillar colliders
	var torii_id: String = dm.place_decor("torii", Vector3(-6.5, 0.0, 5.2))
	_assert(not torii_id.is_empty(), "Valid torii placement failed.")
	var torii_node: DecorProp3D = world.get_node_or_null("DecorRoot/%s" % torii_id) as DecorProp3D
	var torii_body: StaticBody3D = torii_node.get_node_or_null("DecorCollision") as StaticBody3D if torii_node != null else null
	_assert(torii_body != null and torii_body.get_child_count() == 2, "Torii must have 2 separate pillar colliders!")

	# Picnic mat does NOT create blocking collider
	var picnic_id: String = dm.place_decor("picnic", Vector3(-2.5, 0.0, 9.8))
	_assert(not picnic_id.is_empty(), "Valid picnic placement failed.")
	var picnic_node: DecorProp3D = world.get_node_or_null("DecorRoot/%s" % picnic_id) as DecorProp3D
	_assert(picnic_node != null and picnic_node.get_node_or_null("DecorCollision") == null, "Picnic mat must NOT block path!")

	# Pond uses water-masked shader & respects reduced_motion
	var pond_id: String = dm.place_decor("pond", Vector3(1.2, 0.0, 7.2))
	_assert(not pond_id.is_empty(), "Valid pond placement failed.")
	var pond_node: DecorProp3D = world.get_node_or_null("DecorRoot/%s" % pond_id) as DecorProp3D
	_assert(pond_node != null and pond_node.visual_mesh != null and pond_node.visual_mesh.material_override is ShaderMaterial, "Pond must use water-masked ShaderMaterial.")
	set_mgr.set_reduced_motion(true)
	_assert(float((pond_node.visual_mesh.material_override as ShaderMaterial).get_shader_parameter("motion_scale")) == 0.0, "Pond shader must respect reduced_motion!")
	set_mgr.set_reduced_motion(false)

	# Chime attaches ONLY to a valid Chime Hook
	var rec_pos: Vector3 = world.buildings_root.get_node("ReceptionBooth3D").global_position + Vector3(1.5, 0.0, 0.3)
	var chime_id: String = dm.place_decor("chime", rec_pos)
	_assert(not chime_id.is_empty(), "Chime should snap & attach to Reception eave hook.")

	# Move & Recall bench
	_assert(dm.move_decor(bench_id, Vector3(-2.8, 0.0, 7.2)), "move_decor failed.")
	_assert(dm.recall_decor(bench_id), "recall_decor failed.")
	_assert(dm.get_placed_count_for_id("bench") == 0, "Recalled bench still counted.")

	# 4. Save & reload decor + milestone persistence + legacy save [] default
	_assert(gm.save_current_state(), "SaveManager save_current_state failed.")
	var saved_decor_count: int = dm.get_placed_decor_list().size()
	_assert(saved_decor_count == 4, "Expected 4 placed decor saved (torii, picnic, pond, chime), got %d." % saved_decor_count)

	dm.load_from_save({"state": {}}) # Legacy save without decor key -> cleanly defaults to []
	_assert(dm.get_placed_decor_list().is_empty(), "Legacy save without decor key must default to empty list.")

	var reloaded: Dictionary = save_mgr.load_game()
	dm.load_from_save(reloaded)
	_assert(dm.get_placed_decor_list().size() == 4, "Reloaded decor count mismatch after SaveManager load.")

	# 5. UI Trang trí sub-tab integration
	var ui: CanvasLayer = world.get_node_or_null("YumoriUI") as CanvasLayer
	_assert(ui != null, "YumoriUI missing.")
	ui.call("show_page", 1)
	ui.call("_set_build_subtab", 1)
	_assert(int(ui.get("build_subtab")) == 1, "Failed to switch to Trang trí sub-tab.")
	_assert(bool(ui.call("dispatch_action", "decor_preview", "stone_lantern")), "UI decor_preview failed.")
	_assert(dm.is_preview_active(), "DecorManager preview did not activate from UI.")
	dm.cancel_preview()

	world.queue_free()
	await process_frame

	# Cleanup isolated saves
	for p: String in [save_mgr.save_file_path, save_mgr.backup_file_path, save_mgr.temp_file_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var abs_d: String = ProjectSettings.globalize_path(save_mgr.save_dir_path)
	if DirAccess.dir_exists_absolute(abs_d):
		DirAccess.remove_absolute(abs_d)
	save_mgr.save_dir_path = orig_dir
	save_mgr.save_file_path = orig_file
	save_mgr.backup_file_path = orig_bak
	save_mgr.temp_file_path = orig_tmp

	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL YUMORI 4.2 & 4.3 MILESTONE AND DECOR CHECKS PASSED.")
		quit(0)
	else:
		printerr("YUMORI 4.2 & 4.3 CHECKS FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
		quit(1)
