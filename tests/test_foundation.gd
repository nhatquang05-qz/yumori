extends SceneTree

## Headless verification script for Phase 1.1 Project Foundation.
## Run with:
##   Godot --headless --path . --script res://tests/test_foundation.gd

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== Yumori Phase 1.1 Foundation Verification ===")

	_test_autoloads_exist()
	_test_project_settings()
	_test_scenes_load()
	_test_save_manager_roundtrip_and_migration()
	_test_audio_manager_settings()
	_test_game_manager_init()

	if _failures.is_empty():
		print("ALL FOUNDATION CHECKS PASSED.")
		quit(0)
	else:
		printerr("FOUNDATION CHECKS FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_autoloads_exist() -> void:
	var root_node: Window = get_root()
	for name_str: String in ["EventBus", "SaveManager", "AudioManager", "SceneManager", "GameManager"]:
		_assert(root_node.has_node(name_str), "Autoload '%s' is missing from SceneTree root." % name_str)


func _test_project_settings() -> void:
	_assert(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 0)) == 720,
		"Viewport width must be 720."
	)
	_assert(
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 0)) == 1280,
		"Viewport height must be 1280."
	)
	_assert(
		str(ProjectSettings.get_setting("display/window/stretch/mode", "")) == "canvas_items",
		"Stretch mode must be canvas_items."
	)
	_assert(
		str(ProjectSettings.get_setting("display/window/stretch/aspect", "")) == "expand",
		"Stretch aspect must be expand."
	)
	_assert(
		int(ProjectSettings.get_setting("display/window/handheld/orientation", -1)) == 1,
		"Handheld orientation must be 1 (Portrait)."
	)
	_assert(
		str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")) == "gl_compatibility",
		"Renderer must be gl_compatibility."
	)
	_assert(
		str(ProjectSettings.get_setting("application/run/main_scene", "")) == "res://scenes/boot/boot.tscn",
		"Main scene must point to res://scenes/boot/boot.tscn."
	)


func _test_scenes_load() -> void:
	var boot_packed: PackedScene = load("res://scenes/boot/boot.tscn") as PackedScene
	_assert(boot_packed != null, "Failed to load boot.tscn.")
	if boot_packed != null:
		var boot_instance: Node = boot_packed.instantiate()
		_assert(boot_instance != null, "Failed to instantiate boot.tscn.")
		if boot_instance != null:
			boot_instance.free()

	var main_packed: PackedScene = load("res://scenes/world/main.tscn") as PackedScene
	_assert(main_packed != null, "Failed to load main.tscn.")
	if main_packed != null:
		var main_instance: Node = main_packed.instantiate()
		_assert(main_instance != null, "Failed to instantiate main.tscn.")
		if main_instance != null:
			_assert(main_instance.has_node("WorldRoot"), "Main scene missing WorldRoot.")
			_assert(main_instance.has_node("CameraRig/Camera2D"), "Main scene missing CameraRig/Camera2D.")
			_assert(main_instance.has_node("UILayer"), "Main scene missing UILayer.")
			main_instance.free()


func _test_save_manager_roundtrip_and_migration() -> void:
	var save_mgr: Node = get_root().get_node_or_null("SaveManager")
	if save_mgr == null:
		return

	# Isolate test files from normal user save data.
	var orig_dir: String = save_mgr.save_dir_path
	var orig_file: String = save_mgr.save_file_path
	var orig_bak: String = save_mgr.backup_file_path
	var orig_tmp: String = save_mgr.temp_file_path

	save_mgr.save_dir_path = "user://test_saves"
	save_mgr.save_file_path = "user://test_saves/test_save.json"
	save_mgr.backup_file_path = "user://test_saves/test_save.bak"
	save_mgr.temp_file_path = "user://test_saves/test_save.tmp"

	var reset_ok: bool = save_mgr.reset_save()
	_assert(reset_ok, "SaveManager.reset_save() failed.")
	_assert(FileAccess.file_exists(save_mgr.save_file_path), "Save file was not created in user://.")

	# Test migration from unversioned v0 payload.
	var legacy_payload: Dictionary = {
		"state": {"marker": "legacy_preserved"}
	}
	var migrated: Dictionary = save_mgr.migrate_save_data(legacy_payload)
	_assert(
		int(migrated.get("meta", {}).get("save_version", 0)) == save_mgr.CURRENT_SAVE_VERSION,
		"Migrated save_version does not match CURRENT_SAVE_VERSION."
	)
	_assert(
		str(migrated.get("state", {}).get("marker", "")) == "legacy_preserved",
		"Migration did not preserve existing state data."
	)

	# Test save & reload roundtrip.
	_assert(save_mgr.save_game(migrated), "SaveManager.save_game() failed on migrated payload.")
	var reloaded: Dictionary = save_mgr.load_game()
	_assert(
		str(reloaded.get("state", {}).get("marker", "")) == "legacy_preserved",
		"Reloaded save data did not match saved state."
	)

	# Clean up test files.
	for path: String in [save_mgr.save_file_path, save_mgr.backup_file_path, save_mgr.temp_file_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var abs_test_dir: String = ProjectSettings.globalize_path(save_mgr.save_dir_path)
	if DirAccess.dir_exists_absolute(abs_test_dir):
		DirAccess.remove_absolute(abs_test_dir)

	# Restore original paths.
	save_mgr.save_dir_path = orig_dir
	save_mgr.save_file_path = orig_file
	save_mgr.backup_file_path = orig_bak
	save_mgr.temp_file_path = orig_tmp


func _test_audio_manager_settings() -> void:
	var audio_mgr: Node = get_root().get_node_or_null("AudioManager")
	if audio_mgr == null:
		return

	audio_mgr.apply_settings({
		"master_volume": 0.8,
		"bgm_volume": 0.5,
		"sfx_volume": 0.75,
		"master_muted": false,
		"bgm_muted": true,
		"sfx_muted": false,
	})
	var exported: Dictionary = audio_mgr.export_settings()
	_assert(absf(float(exported["master_volume"]) - 0.8) < 0.02, "AudioManager master volume mismatch.")
	_assert(absf(float(exported["bgm_volume"]) - 0.5) < 0.02, "AudioManager BGM volume mismatch.")
	_assert(bool(exported["bgm_muted"]) == true, "AudioManager BGM mute state mismatch.")


func _test_game_manager_init() -> void:
	var game_mgr: Node = get_root().get_node_or_null("GameManager")
	if game_mgr == null:
		return
	game_mgr.initialize_app()
	_assert(game_mgr.is_initialized, "GameManager failed to initialize.")
