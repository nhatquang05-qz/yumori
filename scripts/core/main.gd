extends Node2D

## Root Main Scene for Yumori Isometric 2.5D world foundation.
## Coordinates world layers, coordinate system, camera bounds, navigation, and building slots.

@export_file("*.json") var world_config_path: String = WorldCoordinates.DEFAULT_CONFIG_PATH

@onready var background_layer: WorldLayer = $BackgroundLayer
@onready var terrain_layer: WorldLayer = $TerrainLayer
@onready var water_layer: WorldLayer = $WaterLayer
@onready var world_root: Node2D = $WorldRoot
@onready var building_slot_manager: BuildingSlotManager = $WorldRoot/BuildingSlots
@onready var entities_root: Node2D = $WorldRoot/Entities
@onready var foreground_layer: WorldLayer = $ForegroundLayer
@onready var effects_layer: WorldLayer = $EffectsLayer
@onready var world_navigation: WorldNavigation = $WorldNavigation
@onready var environment_manager: EnvironmentManager = $EnvironmentManager
@onready var camera_rig: Node2D = $CameraRig
@onready var main_camera: WorldCamera = $CameraRig/Camera2D
@onready var debug_overlay: WorldDebugOverlay = $WorldDebugOverlay
@onready var ui_layer: CanvasLayer = $UILayer

var world_coordinates: WorldCoordinates = WorldCoordinates.new()
var asset_registry: AssetRegistry = AssetRegistry.new()


func _ready() -> void:
	if not GameManager.is_initialized:
		GameManager.initialize_app()

	_setup_world_foundation()


func _setup_world_foundation() -> void:
	world_coordinates.load_from_json(world_config_path)
	asset_registry.load_from_json()
	WorldCoordinates.enforce_y_sort_hierarchy(world_root)

	WorldVisualLoader.load_world_visuals(
		asset_registry,
		terrain_layer,
		water_layer,
		entities_root,
		building_slot_manager,
		foreground_layer,
		effects_layer
	)

	main_camera.ui_layer = ui_layer
	main_camera.set_world_bounds(world_coordinates.world_bounds)
	if not main_camera.world_tapped.is_connected(_on_world_tapped):
		main_camera.world_tapped.connect(_on_world_tapped)

	environment_manager.setup(
		asset_registry,
		water_layer,
		entities_root,
		foreground_layer,
		effects_layer,
		building_slot_manager,
		main_camera
	)
	if not environment_manager.time_phase_changed.is_connected(_on_time_phase_changed):
		environment_manager.time_phase_changed.connect(_on_time_phase_changed)

	debug_overlay.world_coordinates = world_coordinates
	debug_overlay.world_navigation = world_navigation
	debug_overlay.building_slot_manager = building_slot_manager
	debug_overlay.refresh()


func _on_world_tapped(world_position: Vector2, _screen_position: Vector2) -> void:
	EventBus.world_tapped.emit(world_position)
	var hit_slot: BuildingSlot = building_slot_manager.find_slot_at_world_position(world_position)
	if hit_slot != null:
		hit_slot.trigger_interaction()
		EventBus.building_slot_selected.emit(hit_slot.get_slot_id())


func _on_time_phase_changed(phase_name: String) -> void:
	EventBus.environment_time_phase_changed.emit(phase_name)
