extends SceneTree

## Headless verification script for Phase 2.5.1 Dynamic World Architecture.
## Verifies all 10 Core Systems, WorldObject placement/removal, automatic Collision &
## Navigation obstacle registration, WindManager shader binding, LightingManager
## DirectionalLight2D & LightOccluder2D, TerrainManager modes/TileMapLayers, and GraphicsQualityManager.
## Run with:
##   Godot --headless --path . --script res://tests/test_dynamic_world_architecture.gd

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== Yumori Phase 2.5.1 Dynamic World Architecture Verification ===")

	var main_packed: PackedScene = load("res://scenes/world/main.tscn") as PackedScene
	_assert(main_packed != null, "Failed to load main.tscn.")
	if main_packed == null:
		_finish()
		return

	var main_node: Node2D = main_packed.instantiate() as Node2D
	get_root().add_child(main_node)
	var spawner: GuestSpawner = main_node.get_node("GuestSpawner") as GuestSpawner
	spawner.spawning_enabled = false

	await process_frame

	_test_all_10_core_systems_present(main_node)
	_test_modular_world_object_lifecycle(main_node)
	_test_terrain_modes_and_tilemap_layers(main_node)
	_test_graphics_quality_propagation(main_node)

	main_node.queue_free()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("ALL DYNAMIC WORLD ARCHITECTURE CHECKS PASSED.")
		quit(0)
	else:
		printerr("DYNAMIC WORLD ARCHITECTURE CHECKS FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_all_10_core_systems_present(main_node: Node2D) -> void:
	var required_nodes: PackedStringArray = [
		"DynamicWorldSystems/TerrainManager",
		"DynamicWorldSystems/CollisionManager",
		"DynamicWorldSystems/WorldNavigationManager",
		"DynamicWorldSystems/WindManager",
		"DynamicWorldSystems/WaterManager",
		"DynamicWorldSystems/LightingManager",
		"DynamicWorldSystems/EnvironmentAnimationManager",
		"DynamicWorldSystems/GraphicsQualityManager",
	]
	for node_path: String in required_nodes:
		_assert(main_node.has_node(node_path), "Missing Dynamic World manager: %s" % node_path)

	var terrain_mgr: TerrainManager = main_node.get_node("DynamicWorldSystems/TerrainManager") as TerrainManager
	_assert(terrain_mgr.object_registry != null, "TerrainManager missing WorldObjectRegistry.")

	var water_mgr: WaterManager = main_node.get_node("DynamicWorldSystems/WaterManager") as WaterManager
	_assert(water_mgr.get_registered_water_count() >= 1, "WaterManager should register OnsenMap water sprite.")

	var light_mgr: LightingManager = main_node.get_node("DynamicWorldSystems/LightingManager") as LightingManager
	_assert(light_mgr.directional_light != null, "LightingManager missing DirectionalLight2D.")
	_assert(
		light_mgr.directional_light.range_layer_max == 0 and light_mgr.directional_light.range_item_cull_mask == 1,
		"DirectionalLight2D must be restricted to world layer 0 and light_mask 1."
	)


func _test_modular_world_object_lifecycle(main_node: Node2D) -> void:
	var terrain_mgr: TerrainManager = main_node.get_node("DynamicWorldSystems/TerrainManager") as TerrainManager
	var col_mgr: CollisionManager = main_node.get_node("DynamicWorldSystems/CollisionManager") as CollisionManager
	var nav_mgr: WorldNavigationManager = main_node.get_node("DynamicWorldSystems/WorldNavigationManager") as WorldNavigationManager
	var wind_mgr: WindManager = main_node.get_node("DynamicWorldSystems/WindManager") as WindManager
	var light_mgr: LightingManager = main_node.get_node("DynamicWorldSystems/LightingManager") as LightingManager

	# Register an in-memory modular WorldObjectData definition (no placeholder files written).
	var def: WorldObjectData = WorldObjectData.from_dict({
		"id": "test_mod_sakura",
		"category": "foliage",
		"asset_id": "dec_sakura",
		"y_sorted": true,
		"foot_anchored": true,
		"foot_margin_px": 8.0,
		"display_width": 320.0,
		"collision_polygon": [[-40, -30], [40, -30], [40, 20], [-40, 20]],
		"navigation_obstacle": [[-50, -40], [50, -40], [50, 30], [-50, 30]],
		"light_occluder_polygon": [[-30, -20], [30, -20], [30, 10], [-30, 10]],
		"wind_influence": {"enabled": true, "strength": 4.5, "frequency": 1.4},
		"interaction_points": [{"id": "shade", "x": 0.0, "y": 45.0, "facing": "south", "radius": 32.0}],
	})
	_assert(terrain_mgr.object_registry.register_definition(def), "Failed to register WorldObjectData.")

	var test_pos := Vector2(360.0, 900.0)
	var placed: WorldObject = terrain_mgr.place_world_object("test_mod_sakura", test_pos)
	_assert(placed != null, "TerrainManager.place_world_object() returned null.")
	if placed == null:
		return

	# Verify automatic registration across Collision, Navigation, Wind, Lighting, and Interaction points.
	_assert(col_mgr.is_point_blocked(test_pos), "CollisionManager did not block placed WorldObject position.")
	nav_mgr.flush_rebake()
	_assert(not nav_mgr.is_point_walkable(test_pos), "WorldNavigationManager did not block placed WorldObject obstacle.")
	_assert(wind_mgr.get_registered_count() >= 1, "WindManager did not bind wind shader to foliage WorldObject.")
	_assert(light_mgr.get_occluder_count() >= 1, "LightingManager did not register WorldObject LightOccluder2D.")
	_assert(placed.get_world_interaction_points().size() == 1, "WorldObject interaction_points missing.")

	# Clean removal must unregister from all managers.
	_assert(terrain_mgr.remove_world_object(placed.instance_id), "TerrainManager.remove_world_object() failed.")
	nav_mgr.flush_rebake()
	_assert(not col_mgr.is_point_blocked(test_pos), "CollisionManager still blocks after WorldObject removal.")
	_assert(nav_mgr.is_point_walkable(test_pos), "WorldNavigationManager still blocks after WorldObject removal.")
	_assert(wind_mgr.get_registered_count() == 0, "WindManager did not unregister removed WorldObject.")
	_assert(light_mgr.get_occluder_count() == 0, "LightingManager did not unregister removed WorldObject.")


func _test_terrain_modes_and_tilemap_layers(main_node: Node2D) -> void:
	var terrain_mgr: TerrainManager = main_node.get_node("DynamicWorldSystems/TerrainManager") as TerrainManager
	var onsen_map: Node2D = main_node.get_node("OnsenMap") as Node2D

	_assert(terrain_mgr.ground_tilemap is TileMapLayer, "TerrainManager missing GroundTileMapLayer.")
	_assert(terrain_mgr.path_tilemap is TileMapLayer, "TerrainManager missing PathTileMapLayer.")
	_assert(terrain_mgr.bank_tilemap is TileMapLayer, "TerrainManager missing StreamBankTileMapLayer.")
	_assert(terrain_mgr.cliff_tilemap is TileMapLayer, "TerrainManager missing CliffTileMapLayer.")

	# Default is LEGACY_FALLBACK (OnsenMap visible, modular TileMapLayers hidden).
	_assert(terrain_mgr.terrain_mode == TerrainManager.TerrainMode.LEGACY_FALLBACK, "Default terrain_mode must be LEGACY_FALLBACK.")
	_assert(onsen_map.visible and not terrain_mgr.ground_tilemap.visible, "LEGACY_FALLBACK visibility mismatch.")

	# Switch to MODULAR_DYNAMIC -> OnsenMap hidden, TileMapLayers visible.
	terrain_mgr.terrain_mode = TerrainManager.TerrainMode.MODULAR_DYNAMIC
	_assert(not onsen_map.visible and terrain_mgr.ground_tilemap.visible, "MODULAR_DYNAMIC visibility mismatch.")

	# Switch to HYBRID -> both visible.
	terrain_mgr.terrain_mode = TerrainManager.TerrainMode.HYBRID
	_assert(onsen_map.visible and terrain_mgr.ground_tilemap.visible, "HYBRID visibility mismatch.")

	# Restore LEGACY_FALLBACK.
	terrain_mgr.terrain_mode = TerrainManager.TerrainMode.LEGACY_FALLBACK


func _test_graphics_quality_propagation(main_node: Node2D) -> void:
	var quality_mgr: GraphicsQualityManager = main_node.get_node("DynamicWorldSystems/GraphicsQualityManager") as GraphicsQualityManager
	var wind_mgr: WindManager = main_node.get_node("DynamicWorldSystems/WindManager") as WindManager

	quality_mgr.quality_tier = GraphicsQualityManager.QualityTier.LOW
	_assert(not wind_mgr.wind_enabled, "LOW quality tier should disable wind simulation.")
	quality_mgr.target_fps = GraphicsQualityManager.TargetFPS.POWER_SAVER_30
	_assert(Engine.max_fps == 30, "POWER_SAVER_30 must set Engine.max_fps = 30.")

	# Restore defaults.
	quality_mgr.quality_tier = GraphicsQualityManager.QualityTier.HIGH
	quality_mgr.target_fps = GraphicsQualityManager.TargetFPS.FPS_60
	_assert(wind_mgr.wind_enabled and Engine.max_fps == 60, "Restoring HIGH/60FPS failed.")
