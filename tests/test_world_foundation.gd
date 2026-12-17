extends SceneTree

## Headless verification script for Phase 1.2 World Foundation.
## Run with:
##   Godot --headless --path . --script res://tests/test_world_foundation.gd

const EXPECTED_SLOTS: PackedStringArray = [
	"hot_spring",
	"reception",
	"tea_house",
	"guest_house",
	"massage_house",
	"souvenir_shop",
]

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== Yumori Phase 1.2 World Foundation Verification ===")

	var main_packed: PackedScene = load("res://scenes/world/main.tscn") as PackedScene
	_assert(main_packed != null, "Failed to load res://scenes/world/main.tscn.")
	if main_packed == null:
		_finish()
		return

	var main_node: Node2D = main_packed.instantiate() as Node2D
	get_root().add_child(main_node)

	_test_world_layers(main_node)
	_test_coordinates_and_navigation(main_node)
	_test_camera_pan_zoom_and_bounds(main_node)
	_test_y_sorting_and_foot_anchors(main_node)
	_test_building_slots(main_node)
	_test_debug_overlay_defaults(main_node)

	main_node.queue_free()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("ALL WORLD FOUNDATION CHECKS PASSED.")
		quit(0)
	else:
		printerr("WORLD FOUNDATION CHECKS FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_world_layers(main_node: Node2D) -> void:
	var required_layers: PackedStringArray = [
		"BackgroundLayer",
		"TerrainLayer",
		"WaterLayer",
		"WorldRoot",
		"WorldRoot/BuildingSlots",
		"WorldRoot/Entities",
		"ForegroundLayer",
		"EffectsLayer",
		"UILayer",
	]
	for path_str: String in required_layers:
		_assert(main_node.has_node(path_str), "Main scene missing required layer: %s" % path_str)

	var bg: Node2D = main_node.get_node("BackgroundLayer") as Node2D
	var terrain: Node2D = main_node.get_node("TerrainLayer") as Node2D
	var water: Node2D = main_node.get_node("WaterLayer") as Node2D
	var world_root: Node2D = main_node.get_node("WorldRoot") as Node2D
	var fg: Node2D = main_node.get_node("ForegroundLayer") as Node2D
	var fx: Node2D = main_node.get_node("EffectsLayer") as Node2D

	_assert(
		bg.z_index < terrain.z_index
		and terrain.z_index < water.z_index
		and water.z_index < world_root.z_index
		and world_root.z_index < fg.z_index
		and fg.z_index < fx.z_index,
		"World layer z_index ordering is incorrect."
	)
	_assert(world_root.y_sort_enabled, "WorldRoot must have y_sort_enabled = true.")


func _test_coordinates_and_navigation(main_node: Node2D) -> void:
	var coords: WorldCoordinates = main_node.world_coordinates
	_assert(coords != null, "WorldCoordinates instance missing on Main.")
	if coords == null:
		return

	# Isometric roundtrip test.
	var sample_iso := Vector2(3.5, -2.0)
	var world_pt: Vector2 = coords.iso_to_world(sample_iso)
	var back_iso: Vector2 = coords.world_to_iso(world_pt)
	_assert(back_iso.distance_to(sample_iso) < 0.001, "Isometric <-> World coordinate roundtrip mismatch.")

	# Screen <-> World roundtrip test.
	var vp: Viewport = get_root()
	var sample_screen := Vector2(360.0, 640.0)
	var to_world: Vector2 = WorldCoordinates.screen_to_world(sample_screen, vp)
	var back_screen: Vector2 = WorldCoordinates.world_to_screen(to_world, vp)
	_assert(back_screen.distance_to(sample_screen) < 0.5, "Screen <-> World coordinate roundtrip mismatch.")

	# Navigation walkable & blocked zones test.
	var nav: WorldNavigation = main_node.get_node("WorldNavigation") as WorldNavigation
	_assert(nav != null, "WorldNavigation node missing.")
	if nav != null:
		_assert(nav.is_point_walkable(Vector2(6.0, 80.0)), "Expected bridge crossing point to be walkable.")
		_assert(not nav.is_point_walkable(Vector2(91.0, -880.0)), "Expected hot_spring_basin blocker to be non-walkable.")
		_assert(not nav.is_point_walkable(Vector2(0.0, 320.0)), "Expected stream_lower off-bridge point to be non-walkable.")
		_assert(not nav.is_point_walkable(Vector2(5000.0, 5000.0)), "Point outside world bounds must not be walkable.")

		# Dynamic blocker registration.
		var dyn_poly := PackedVector2Array([
			Vector2(250.0, 850.0),
			Vector2(350.0, 850.0),
			Vector2(350.0, 950.0),
			Vector2(250.0, 950.0),
		])
		nav.register_dynamic_blocker("test_obstacle", dyn_poly)
		_assert(not nav.is_point_walkable(Vector2(300.0, 900.0)), "Dynamic blocker did not block point.")
		nav.unregister_dynamic_blocker("test_obstacle")
		_assert(nav.is_point_walkable(Vector2(300.0, 900.0)), "Unregistered dynamic blocker still blocks point.")


func _test_camera_pan_zoom_and_bounds(main_node: Node2D) -> void:
	var cam: WorldCamera = main_node.get_node("CameraRig/Camera2D") as WorldCamera
	_assert(cam != null, "WorldCamera missing at CameraRig/Camera2D.")
	if cam == null:
		return

	var bounds: Rect2 = cam.world_bounds
	var start_pos: Vector2 = cam.position

	# Pan test.
	cam.pan_by_screen_delta(Vector2(-120.0, -80.0), true)
	_assert(cam.position.x > start_pos.x and cam.position.y > start_pos.y, "Camera pan did not move in expected direction.")

	# Zoom-in & zoom-out clamping test.
	cam.zoom_to(99.0, Vector2(-1.0, -1.0), true)
	_assert(cam.zoom.x <= cam.max_zoom + 0.001, "Camera zoom exceeded max_zoom.")

	cam.zoom_to(0.01, Vector2(-1.0, -1.0), true)
	var eff_min: float = cam.get_effective_min_zoom()
	_assert(cam.zoom.x >= eff_min - 0.001, "Camera zoom went below effective_min_zoom.")

	# Extreme pan clamping: visible rect must NEVER exceed world bounds.
	cam.zoom_to(1.2, Vector2(-1.0, -1.0), true)
	cam.focus_world_position(Vector2(-99999.0, -99999.0), true)
	var vis_tl: Rect2 = cam.get_visible_world_rect()
	_assert(
		vis_tl.position.x >= bounds.position.x - 1.0 and vis_tl.position.y >= bounds.position.y - 1.0,
		"Camera exposed empty space past top-left world bounds."
	)

	cam.focus_world_position(Vector2(99999.0, 99999.0), true)
	var vis_br: Rect2 = cam.get_visible_world_rect()
	_assert(
		vis_br.end.x <= bounds.end.x + 1.0 and vis_br.end.y <= bounds.end.y + 1.0,
		"Camera exposed empty space past bottom-right world bounds."
	)

	# UI blocking test.
	var ui_layer: CanvasLayer = main_node.get_node("UILayer") as CanvasLayer
	var blocker := Control.new()
	blocker.position = Vector2(0.0, 0.0)
	blocker.size = Vector2(200.0, 200.0)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_layer.add_child(blocker)
	_assert(cam.is_screen_point_over_ui(Vector2(50.0, 50.0)), "Camera failed to detect blocking UI Control.")
	_assert(not cam.is_screen_point_over_ui(Vector2(400.0, 400.0)), "Camera falsely reported UI over empty screen area.")
	blocker.queue_free()


func _test_y_sorting_and_foot_anchors(main_node: Node2D) -> void:
	var entities: Node2D = main_node.get_node("WorldRoot/Entities") as Node2D
	_assert(entities.y_sort_enabled, "WorldRoot/Entities must have y_sort_enabled = true.")

	var back_entity := Node2D.new()
	var front_entity := Node2D.new()
	entities.add_child(back_entity)
	entities.add_child(front_entity)
	back_entity.position = Vector2(0.0, -100.0)
	front_entity.position = Vector2(0.0, 120.0)
	_assert(
		WorldCoordinates.should_render_in_front(front_entity, back_entity),
		"Y-sort ordering helper failed to rank higher Y in front."
	)
	_assert(
		not WorldCoordinates.should_render_in_front(back_entity, front_entity),
		"Y-sort ordering helper ranked lower Y in front."
	)

	# Foot-anchor standardization test with in-memory texture (no placeholder asset files created).
	var img: Image = Image.create(100, 200, false, Image.FORMAT_RGBA8)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	var sprite := Sprite2D.new()
	AssetAnchorHelper.configure_sprite_foot_anchor(sprite, tex, 0.0)
	_assert(not sprite.centered, "Foot-anchored Sprite2D should use centered = false.")
	_assert(sprite.offset.is_equal_approx(Vector2(-50.0, -200.0)), "Foot-anchor offset calculation mismatch.")
	sprite.free()

	var frames := SpriteFrames.new()
	frames.add_animation(&"idle")
	frames.add_frame(&"idle", tex)
	var anim_sprite: AnimatedSprite2D = AssetAnchorHelper.create_character_sprite(frames, &"idle", 4.0)
	_assert(
		anim_sprite.offset.is_equal_approx(Vector2(-50.0, -196.0)),
		"AnimatedSprite2D foot-anchor offset mismatch."
	)
	anim_sprite.free()

	back_entity.queue_free()
	front_entity.queue_free()


func _test_building_slots(main_node: Node2D) -> void:
	var slot_mgr: BuildingSlotManager = main_node.get_node("WorldRoot/BuildingSlots") as BuildingSlotManager
	_assert(slot_mgr != null, "BuildingSlotManager missing at WorldRoot/BuildingSlots.")
	if slot_mgr == null:
		return

	_assert(slot_mgr.y_sort_enabled, "BuildingSlots container must have y_sort_enabled = true.")
	_assert(slot_mgr.get_all_slots().size() == EXPECTED_SLOTS.size(), "Expected exactly 6 building slots.")

	for slot_id: String in EXPECTED_SLOTS:
		var slot: BuildingSlot = slot_mgr.get_slot(slot_id)
		_assert(slot != null, "Missing required building slot: %s" % slot_id)
		if slot != null:
			_assert(not slot.get_facing().is_empty(), "Building slot '%s' has empty facing." % slot_id)
			var hit: BuildingSlot = slot_mgr.find_slot_at_world_position(slot.global_position)
			_assert(hit != null and hit.get_slot_id() == slot_id, "Hit-test failed for building slot '%s'." % slot_id)


func _test_debug_overlay_defaults(main_node: Node2D) -> void:
	var overlay: WorldDebugOverlay = main_node.get_node("WorldDebugOverlay") as WorldDebugOverlay
	_assert(overlay != null, "WorldDebugOverlay missing.")
	if overlay != null:
		_assert(not overlay.show_debug_markers, "WorldDebugOverlay should default to disabled.")
		_assert(not overlay.visible, "WorldDebugOverlay should not be visible by default.")
