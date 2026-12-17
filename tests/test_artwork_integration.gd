extends SceneTree

## Headless verification script for Phase 2.2 Official Artwork Integration (Yumori 2.1).
## Verifies all 220 textures, 560 character animation frames, 16 FX frames,
## building milestone resolution, and live Main scene assembly.
## Run with:
##   Godot --headless --path . --script res://tests/test_artwork_integration.gd

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== Yumori Phase 2.2 Artwork Integration Verification ===")

	var registry := AssetRegistry.new()
	_assert(registry.load_from_json(), "Failed to load res://data/asset_registry.json.")
	_assert(registry.get_asset_count() == 220, "Expected 220 registered assets, got %d." % registry.get_asset_count())

	var char_frames_verified: int = 0
	var fx_frames_verified: int = 0

	for entry: AssetEntry in registry.get_all_entries():
		var tex: Texture2D = registry.load_texture(entry.id)
		_assert(tex != null, "Failed to load texture for '%s' (%s)." % [entry.id, entry.path])
		if tex == null:
			continue

		_assert(
			tex.get_width() == entry.size.x and tex.get_height() == entry.size.y,
			"Size mismatch for '%s': expected %dx%d, got %dx%d."
			% [entry.id, entry.size.x, entry.size.y, tex.get_width(), tex.get_height()]
		)

		if not entry.animation.is_empty():
			var frames: SpriteFrames = registry.build_character_sprite_frames(entry.id)
			var anim_name: StringName = CharacterAnimationBuilder.format_animation_name(
				str(entry.animation.get("state", "")),
				str(entry.animation.get("direction", ""))
			)
			_assert(frames != null and frames.has_animation(anim_name), "Failed to build character SpriteFrames for '%s'." % entry.id)
			if frames != null and frames.has_animation(anim_name):
				var count: int = frames.get_frame_count(anim_name)
				_assert(count == int(entry.animation.get("frame_count", 0)), "Frame count mismatch for '%s'." % entry.id)
				char_frames_verified += count

		if not entry.fx_frames.is_empty():
			var fx_sf: SpriteFrames = registry.build_fx_sprite_frames(entry.id)
			_assert(fx_sf != null and fx_sf.has_animation(&"default"), "Failed to build FX SpriteFrames for '%s'." % entry.id)
			if fx_sf != null and fx_sf.has_animation(&"default"):
				var count: int = fx_sf.get_frame_count(&"default")
				_assert(count == int(entry.fx_frames.get("frame_count", 0)), "FX frame count mismatch for '%s'." % entry.id)
				fx_frames_verified += count

	_assert(char_frames_verified == 560, "Expected 560 character animation frames, verified %d." % char_frames_verified)
	_assert(fx_frames_verified == 16, "Expected 16 FX animation frames, verified %d." % fx_frames_verified)

	# Verify building milestone level resolution (1, 5, 10, 15, 20).
	var lv7: AssetEntry = registry.get_building_entry("hot_spring", 7)
	_assert(lv7 != null and lv7.level == 5, "Expected hot_spring level 7 to resolve to milestone level 5.")
	var lv14: AssetEntry = registry.get_building_entry("tea_house", 14)
	_assert(lv14 != null and lv14.level == 10, "Expected tea_house level 14 to resolve to milestone level 10.")
	var lv25: AssetEntry = registry.get_building_entry("reception", 25)
	_assert(lv25 != null and lv25.level == 20, "Expected reception level 25 to resolve to milestone level 20.")

	# Verify Main scene live visual assembly.
	var main_packed: PackedScene = load("res://scenes/world/main.tscn") as PackedScene
	var main_node: Node2D = main_packed.instantiate() as Node2D
	get_root().add_child(main_node)

	_assert(main_node.get_node("TerrainLayer").get_child_count() == 1, "TerrainLayer should have 1 terrain sprite.")
	_assert(main_node.get_node("WaterLayer").get_child_count() == 3, "WaterLayer should have 3 water sprites.")
	_assert(main_node.get_node("WorldRoot/Entities").get_child_count() == 16, "Entities should have 16 Y-sorted decorations.")
	_assert(main_node.get_node("ForegroundLayer").get_child_count() == 2, "ForegroundLayer should have 2 foreground sprites.")
	_assert(main_node.get_node("WaterEffectsLayer").has_node("WaterRipples"), "WaterEffectsLayer should contain WaterRipples.")
	_assert(main_node.get_node("LocalEffectsLayer").has_node("HotSpringSteam"), "LocalEffectsLayer should contain HotSpringSteam.")
	_assert(main_node.get_node("WorldLightingLayer").has_node("NightLights"), "WorldLightingLayer should contain NightLights.")
	_assert(main_node.get_node("EffectsLayer").has_node("AmbientFXPool"), "EffectsLayer should contain AmbientFXPool.")

	var slot_mgr: BuildingSlotManager = main_node.get_node("WorldRoot/BuildingSlots") as BuildingSlotManager
	var hs_slot: BuildingSlot = slot_mgr.get_slot("hot_spring")
	var rec_slot: BuildingSlot = slot_mgr.get_slot("reception")
	var tea_slot: BuildingSlot = slot_mgr.get_slot("tea_house")
	_assert(hs_slot.visual_anchor.get_child_count() == 1, "Unlocked hot_spring slot should have building sprite.")
	_assert(rec_slot.visual_anchor.get_child_count() == 1, "Unlocked reception slot should have building sprite.")
	_assert(tea_slot.visual_anchor.get_child_count() == 0, "Locked tea_house slot should remain empty.")

	main_node.queue_free()

	# Verify .gdignore exists in source pack.
	_assert(
		FileAccess.file_exists(ProjectSettings.globalize_path("res://Yumori-2.1-Godot/.gdignore")),
		"Missing .gdignore in Yumori-2.1-Godot/."
	)

	if _failures.is_empty():
		print("ALL ARTWORK INTEGRATION CHECKS PASSED (220 textures, %d character frames, %d FX frames)." % [char_frames_verified, fx_frames_verified])
		quit(0)
	else:
		printerr("ARTWORK INTEGRATION CHECKS FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
