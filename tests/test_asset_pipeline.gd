extends SceneTree

## Headless verification script for Phase 1.3 Asset Pipeline.
## Run with:
##   Godot --headless --path . --script res://tests/test_asset_pipeline.gd

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== Yumori Phase 1.3 Asset Pipeline Verification ===")

	_test_standardized_asset_directories()
	_test_texture_import_project_settings()
	_test_registry_metadata_and_queries()
	_test_spritesheet_animation_builder()
	_test_ui_ninepatch_helper()
	_test_validator_detects_all_issue_types()
	_test_repo_registry_passes_validation()

	if _failures.is_empty():
		print("ALL ASSET PIPELINE CHECKS PASSED.")
		quit(0)
	else:
		printerr("ASSET PIPELINE CHECKS FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_standardized_asset_directories() -> void:
	var required_dirs: PackedStringArray = [
		"res://assets/branding",
		"res://assets/environment/background",
		"res://assets/environment/terrain",
		"res://assets/environment/water",
		"res://assets/environment/foreground",
		"res://assets/buildings",
		"res://assets/characters",
		"res://assets/decorations",
		"res://assets/effects",
		"res://assets/ui",
		"res://assets/fonts",
		"res://assets/audio",
	]
	for dir_path: String in required_dirs:
		var abs_path: String = ProjectSettings.globalize_path(dir_path)
		_assert(DirAccess.dir_exists_absolute(abs_path), "Missing required asset directory: %s" % dir_path)


func _test_texture_import_project_settings() -> void:
	_assert(
		int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter", -1)) == 1,
		"default_texture_filter must be 1 (Linear)."
	)
	_assert(
		bool(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc", false)) == true,
		"import_etc2_astc must be enabled for Android VRAM efficiency."
	)


func _test_registry_metadata_and_queries() -> void:
	var registry := AssetRegistry.new()
	var sample_payload: Dictionary = {
		"version": 1,
		"assets": [
			{
				"id": "env_bg_far",
				"type": "background",
				"path": "res://assets/environment/background/env_bg_far.webp",
				"size": {"w": 1440, "h": 2560},
				"anchor": {"x": 0.5, "y": 0.5},
				"layer_order": -2,
			},
			{
				"id": "env_bg_mid",
				"type": "background",
				"path": "res://assets/environment/background/env_bg_mid.png",
				"size": {"w": 1440, "h": 2560},
				"anchor": {"x": 0.5, "y": 0.5},
				"layer_order": -1,
			},
			{
				"id": "bld_hot_spring_lv1",
				"type": "building",
				"path": "res://assets/buildings/bld_hot_spring_lv1.png",
				"building_id": "hot_spring",
				"level": 1,
				"size": {"w": 640, "h": 480},
				"anchor": {"x": 0.5, "y": 1.0},
				"foot_margin_px": 20.0,
				"scale": {"x": 1.0, "y": 1.0},
			},
			{
				"id": "bld_hot_spring_lv2",
				"type": "building",
				"path": "res://assets/buildings/bld_hot_spring_lv2.webp",
				"building_id": "hot_spring",
				"level": 2,
				"size": {"w": 640, "h": 512},
				"anchor": {"x": 0.5, "y": 1.0},
				"foot_margin_px": 24.0,
				"scale": {"x": 1.0, "y": 1.0},
			},
		],
	}

	_assert(registry.load_from_dict(sample_payload), "AssetRegistry.load_from_dict() failed.")
	_assert(registry.get_asset_count() == 4, "AssetRegistry asset count mismatch.")

	var bg_layers: Array[AssetEntry] = registry.get_environment_layer_entries("background")
	_assert(bg_layers.size() == 2 and bg_layers[0].id == "env_bg_far", "Background layer ordering mismatch.")

	var lv2: AssetEntry = registry.get_building_entry("hot_spring", 2)
	_assert(lv2 != null and lv2.id == "bld_hot_spring_lv2", "Building lookup by level failed.")


func _test_spritesheet_animation_builder() -> void:
	for state: String in ["idle", "walk", "sit", "bath", "eat", "sleep", "happy"]:
		_assert(CharacterAnimationBuilder.is_standard_state(state), "Missing standard state: %s" % state)

	# Build a 4-frame spritesheet in memory (no placeholder artwork saved to disk).
	var img: Image = Image.create(512, 128, false, Image.FORMAT_RGBA8)
	var sheet_tex: ImageTexture = ImageTexture.create_from_image(img)

	var entry: AssetEntry = AssetEntry.from_dict({
		"id": "chr_test_walk_south_east",
		"type": "character",
		"path": "res://assets/characters/chr_test_walk_south_east.png",
		"size": {"w": 512, "h": 128},
		"anchor": {"x": 0.5, "y": 1.0},
		"foot_margin_px": 8.0,
		"animation": {
			"state": "walk",
			"direction": "south_east",
			"columns": 4,
			"rows": 1,
			"frame_count": 4,
			"frame_size": {"w": 128, "h": 128},
			"fps": 10.0,
			"loop": true,
		},
	})

	var frames: SpriteFrames = CharacterAnimationBuilder.build_from_asset_entry(entry, sheet_tex)
	var anim_name: StringName = CharacterAnimationBuilder.format_animation_name("walk", "south_east")
	_assert(frames != null and frames.has_animation(anim_name), "SpriteFrames missing walk_south_east animation.")
	if frames != null and frames.has_animation(anim_name):
		_assert(frames.get_frame_count(anim_name) == 4, "Expected 4 frames in walk_south_east.")
		_assert(is_equal_approx(frames.get_animation_speed(anim_name), 10.0), "Animation FPS mismatch.")

		var anim_sprite := AnimatedSprite2D.new()
		CharacterAnimationBuilder.apply_to_animated_sprite(anim_sprite, frames, entry, anim_name)
		_assert(
			anim_sprite.offset.is_equal_approx(Vector2(-64.0, -120.0)),
			"AnimatedSprite2D foot anchor offset mismatch after builder apply."
		)
		anim_sprite.free()


func _test_ui_ninepatch_helper() -> void:
	var img: Image = Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	var entry: AssetEntry = AssetEntry.from_dict({
		"id": "ui_9p_panel",
		"type": "ui_ninepatch",
		"path": "res://assets/ui/ui_9p_panel.png",
		"size": {"w": 128, "h": 128},
		"anchor": {"x": 0.5, "y": 0.5},
		"nine_patch_margins": {"left": 16, "top": 20, "right": 16, "bottom": 20},
	})
	var rect: NinePatchRect = UINinePatchHelper.create_nine_patch(entry, tex)
	_assert(rect.patch_margin_left == 16 and rect.patch_margin_top == 20, "NinePatchRect margins not applied.")
	_assert(rect.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR, "NinePatchRect must use linear filtering.")
	rect.free()


func _test_validator_detects_all_issue_types() -> void:
	var invalid_registry: Dictionary = {
		"version": 1,
		"assets": [
			{
				"id": "dup_item",
				"type": "ui",
				"path": "res://assets/ui/missing_icon.png",
				"size": {"w": 64, "h": 64},
			},
			{
				"id": "dup_item",
				"type": "ui",
				"path": "res://wrong_folder/Bad Name.svg",
				"size": {"w": 0, "h": -10},
			},
			{
				"id": "chr_bad_anim",
				"type": "character",
				"path": "res://assets/characters/chr_bad_anim.png",
				"size": {"w": 256, "h": 128},
				"animation": {
					"state": "flying_invalid",
					"columns": 2,
					"rows": 1,
					"frame_count": 5,
					"frame_size": {"w": 200, "h": 128},
					"fps": 0.0,
				},
			},
		],
	}

	var issues: Array[Dictionary] = AssetValidator.validate_registry_dict(invalid_registry, true)
	var codes: Dictionary = {}
	for item: Dictionary in issues:
		codes[str(item["code"])] = true

	_assert(codes.has(AssetValidator.CODE_MISSING_FILE), "AssetValidator failed to detect MISSING_FILE.")
	_assert(codes.has(AssetValidator.CODE_DUPLICATE_ID), "AssetValidator failed to detect DUPLICATE_ID.")
	_assert(codes.has(AssetValidator.CODE_INVALID_PATH), "AssetValidator failed to detect INVALID_PATH.")
	_assert(codes.has(AssetValidator.CODE_INVALID_ANIMATION), "AssetValidator failed to detect INVALID_ANIMATION.")
	_assert(codes.has(AssetValidator.CODE_INVALID_METADATA), "AssetValidator failed to detect INVALID_METADATA.")


func _test_repo_registry_passes_validation() -> void:
	var issues: Array[Dictionary] = AssetValidator.validate_registry_file(AssetRegistry.DEFAULT_REGISTRY_PATH, true)
	_assert(issues.is_empty(), "Project data/asset_registry.json failed validation (%d issues)." % issues.size())
