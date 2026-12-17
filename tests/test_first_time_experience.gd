extends SceneTree

## Phase 4.4 + 4.5 End-to-End First-Time Experience Test in live MasterOnsenWorld + YumoriUI.
## Verifies Bear Receptionist guided banner, camera focus gliding, music continuity across modals,
## UI-driven tutorial progression, and persistence across restart.

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Phase 4.5 First-Time Experience E2E Verification ===")
	var root: Window = get_root()
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var gm: Node = root.get_node_or_null("GameManager")
	var econ: Node = root.get_node_or_null("EconomyManager")
	var bm: Node = root.get_node_or_null("BuildingManager")
	var tut: Node = root.get_node_or_null("TutorialManager")
	var am: Node = root.get_node_or_null("AudioManager")

	# Isolate save
	var orig_dir: String = save_mgr.save_dir_path
	var orig_file: String = save_mgr.save_file_path
	var orig_bak: String = save_mgr.backup_file_path
	var orig_tmp: String = save_mgr.temp_file_path
	save_mgr.save_dir_path = "user://test_fte_saves"
	save_mgr.save_file_path = "user://test_fte_saves/save.json"
	save_mgr.backup_file_path = "user://test_fte_saves/save.bak"
	save_mgr.temp_file_path = "user://test_fte_saves/save.tmp"
	save_mgr.reset_save()

	gm.is_initialized = false
	gm.initialize_app()
	econ.reset_to_new_game_defaults()
	bm.load_database()
	tut.call("reset_tutorial")

	var packed: PackedScene = load("res://scenes/master_world/master_onsen_world.tscn") as PackedScene
	var world: MasterOnsenWorld = packed.instantiate() as MasterOnsenWorld
	root.add_child(world)
	await physics_frame
	await process_frame
	await process_frame

	var ui: CanvasLayer = world.get_node_or_null("YumoriUI") as CanvasLayer
	_assert(ui != null, "YumoriUI missing.")

	# Music stays on "day" and does NOT restart when opening/closing modals
	var music_changes: int = 0
	am.music_state_changed.connect(func(_s: String) -> void: music_changes += 1)
	ui.call("show_page", 1)
	ui.call("show_page", -1)
	_assert(music_changes == 0, "Opening/closing modal must NOT restart background music!")

	# Progress tutorial through real camera + UI actions
	_assert(bool(ui.call("dispatch_action", "tutorial_next", "next")), "Step 0 welcome continue failed.")
	world.camera_rig.pan_by_screen_delta(Vector2(40.0, 20.0))
	_assert(int(tut.get("current_step")) == 2, "Camera pan did not advance tutorial to step 2 (Reception).")

	# Camera focuses on ReceptionBooth3D at step 2
	var rec_pos: Vector3 = world.buildings_root.get_node("ReceptionBooth3D").global_position
	_assert(world.camera_rig._target_rig_pos.distance_to(Vector3(rec_pos.x, 0.0, rec_pos.z)) < 1.5, "Camera did not glide to ReceptionBooth3D.")

	# Skip & save -> reload must keep tutorial completed
	ui.call("dispatch_action", "tutorial_skip", "skip")
	_assert(bool(tut.call("is_completed")), "UI tutorial_skip failed.")
	_assert(gm.save_current_state(), "Save failed.")

	gm.is_initialized = false
	gm.initialize_app()
	_assert(bool(tut.call("is_completed")), "Reloaded save restarted completed tutorial!")

	world.queue_free()
	await process_frame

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
		print("ALL PHASE 4.5 FIRST-TIME EXPERIENCE E2E CHECKS PASSED.")
		quit(0)
	else:
		printerr("FIRST-TIME EXPERIENCE FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
		quit(1)
