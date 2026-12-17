extends SceneTree

## Headless verification script for Phase 2.4 World Visual Refinement.
## Verifies the 13-layer architecture, pure Y-sorting in WorldRoot, effect isolation
## (water ripples in water_regions, steam in LocalEffectsLayer, localized lights, deduplication),
## UI non-occlusion, and data-driven terrain replacement manifest.
## Run with:
##   Godot --headless --path . --script res://tests/test_world_visual_refinement.gd

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== Yumori Phase 2.4 World Visual Refinement Verification ===")

	var main_packed: PackedScene = load("res://scenes/world/main.tscn") as PackedScene
	_assert(main_packed != null, "Failed to load main.tscn.")
	if main_packed == null:
		_finish()
		return

	var main_node: Node2D = main_packed.instantiate() as Node2D
	get_root().add_child(main_node)

	_test_13_layer_architecture(main_node)
	_test_pure_y_sorting_in_world_root(main_node)
	_test_effect_isolation_and_deduplication(main_node)
	_test_terrain_replacement_manifest(main_node)

	main_node.queue_free()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("ALL WORLD VISUAL REFINEMENT CHECKS PASSED.")
		quit(0)
	else:
		printerr("WORLD VISUAL REFINEMENT CHECKS FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_13_layer_architecture(main_node: Node2D) -> void:
	var world_layers: PackedStringArray = [
		"BackgroundLayer",
		"TerrainLayer",
		"WaterLayer",
		"WaterEffectsLayer",
		"GroundDetailsLayer",
		"ShadowsLayer",
		"WorldRoot",
		"LocalEffectsLayer",
		"ForegroundLayer",
		"WorldLightingLayer",
		"EffectsLayer",
	]

	var prev_z: int = -9999
	for layer_name: String in world_layers:
		var node: Node2D = main_node.get_node_or_null(layer_name) as Node2D
		_assert(node != null, "Missing standardized world layer: %s" % layer_name)
		if node != null:
			_assert(node.z_index > prev_z, "Layer '%s' (z=%d) must be strictly above previous layer (z=%d)." % [layer_name, node.z_index, prev_z])
			prev_z = node.z_index

	var ui_layer: CanvasLayer = main_node.get_node_or_null("UILayer") as CanvasLayer
	var modal_layer: CanvasLayer = main_node.get_node_or_null("ModalOverlayLayer") as CanvasLayer
	_assert(ui_layer != null, "Missing UILayer (CanvasLayer).")
	_assert(modal_layer != null, "Missing ModalOverlayLayer (CanvasLayer).")
	if ui_layer != null and modal_layer != null:
		_assert(ui_layer.layer < modal_layer.layer, "ModalOverlayLayer must render above UILayer.")


func _test_pure_y_sorting_in_world_root(main_node: Node2D) -> void:
	var world_root: Node2D = main_node.get_node("WorldRoot") as Node2D
	var slots: Node2D = main_node.get_node("WorldRoot/BuildingSlots") as Node2D
	var entities: Node2D = main_node.get_node("WorldRoot/Entities") as Node2D

	_assert(world_root.y_sort_enabled and slots.y_sort_enabled and entities.y_sort_enabled, "WorldRoot hierarchy must have y_sort_enabled = true.")
	_assert(world_root.z_index == 0 and slots.z_index == 0 and entities.z_index == 0, "WorldRoot containers must stay at z_index = 0.")

	for child: Node in entities.get_children():
		if child is Node2D:
			_assert((child as Node2D).z_index == 0, "Entity '%s' has arbitrary z_index (%d) that breaks Y-sorting." % [child.name, (child as Node2D).z_index])


func _test_effect_isolation_and_deduplication(main_node: Node2D) -> void:
	var env_mgr: EnvironmentManager = main_node.get_node("EnvironmentManager") as EnvironmentManager

	# Ripples must live under WaterEffectsLayer (below WorldRoot) and inside water_regions.
	var ripples_root: Node2D = main_node.get_node("WaterEffectsLayer/WaterRipples") as Node2D
	_assert(ripples_root.get_child_count() > 0, "Expected water ripples inside WaterEffectsLayer.")
	for child: Node in ripples_root.get_children():
		if child is Node2D:
			var pos: Vector2 = (child as Node2D).position
			_assert(env_mgr.is_point_in_water_region(pos), "Water ripple '%s' at %s is outside configured water_regions." % [child.name, str(pos)])

	# Steam must live under LocalEffectsLayer; PointLight2D lights must live under WorldLightingLayer.
	var steam_root: Node2D = main_node.get_node("LocalEffectsLayer/HotSpringSteam") as Node2D
	var lights_root: Node2D = main_node.get_node("WorldLightingLayer/NightLights") as Node2D
	_assert(steam_root.get_child_count() >= 1, "Expected hot spring steam inside LocalEffectsLayer.")
	_assert(lights_root.get_child_count() >= 3, "Expected localized PointLight2D lights inside WorldLightingLayer.")

	# Verify every night light is a real PointLight2D with strict world-only masks and zero-alpha radial edges.
	for child: Node in lights_root.get_children():
		_assert(child is PointLight2D, "Night light '%s' must be a PointLight2D (no square glow Sprite2D)." % child.name)
		if child is PointLight2D:
			var pl: PointLight2D = child as PointLight2D
			_assert(pl.range_layer_min == 0 and pl.range_layer_max == 0, "PointLight2D '%s' must not affect UI/Modal CanvasLayers." % pl.name)
			_assert(pl.range_item_cull_mask == 1, "PointLight2D '%s' must use world light_mask 1." % pl.name)
			var img: Image = pl.texture.get_image()
			var w: int = img.get_width()
			var h: int = img.get_height()
			_assert(img.get_pixel(0, 0).a == 0.0 and img.get_pixel(w - 1, h - 1).a == 0.0, "Radial light texture has non-zero corner alpha (causes square border).")
			_assert(img.get_pixel(int(w / 2), 0).a == 0.0 and img.get_pixel(0, int(h / 2)).a == 0.0, "Radial light texture has non-zero edge alpha (causes square border).")

	# Steam emitters must respect min_effect_spacing_px (no overlapping identical steam).
	if steam_root.get_child_count() >= 2:
		var p0: Vector2 = (steam_root.get_child(0) as Node2D).position
		var p1: Vector2 = (steam_root.get_child(1) as Node2D).position
		_assert(p0.distance_to(p1) >= env_mgr.min_effect_spacing_px - 1.0, "Steam emitters are overlapping closer than min_effect_spacing_px.")

	# DayNight CanvasModulate must live under WorldLightingLayer.
	_assert(main_node.get_node("WorldLightingLayer").has_node("DayNightModulate"), "DayNightModulate must be under WorldLightingLayer.")


func _test_terrain_replacement_manifest(main_node: Node2D) -> void:
	_assert(FileAccess.file_exists("res://data/world_map_manifest.json"), "Missing data/world_map_manifest.json.")
	_assert(not main_node.active_map_config.is_empty(), "Main failed to load active_map_config from world_map_manifest.json.")
	_assert(
		str(main_node.active_map_config.get("world_props_path", "")) == "res://data/world_props.json",
		"Manifest world_props_path mismatch."
	)
