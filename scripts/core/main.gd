extends Node2D

## Root Main Scene for Yumori Isometric 2.5D world.
## Coordinates the standardized 13-layer architecture, data-driven map manifest,
## camera, navigation, environment effects, building slots, and animal entities.

const DEFAULT_MAP_MANIFEST_PATH: String = "res://data/world_map_manifest.json"

@export_file("*.json") var map_manifest_path: String = DEFAULT_MAP_MANIFEST_PATH

@onready var background_layer: WorldLayer = $BackgroundLayer
@onready var terrain_layer: WorldLayer = $TerrainLayer
@onready var water_layer: WorldLayer = $WaterLayer
@onready var water_effects_layer: WorldLayer = $WaterEffectsLayer
@onready var ground_details_layer: WorldLayer = $GroundDetailsLayer
@onready var shadows_layer: WorldLayer = $ShadowsLayer
@onready var world_root: Node2D = $WorldRoot
@onready var building_slot_manager: BuildingSlotManager = $WorldRoot/BuildingSlots
@onready var entities_root: Node2D = $WorldRoot/Entities
@onready var local_effects_layer: WorldLayer = $LocalEffectsLayer
@onready var foreground_layer: WorldLayer = $ForegroundLayer
@onready var world_lighting_layer: Node2D = $WorldLightingLayer
@onready var effects_layer: WorldLayer = $EffectsLayer
@onready var world_navigation: WorldNavigation = $WorldNavigation
@onready var environment_manager: EnvironmentManager = $EnvironmentManager
@onready var animal_manager: AnimalManager = $AnimalManager
@onready var guest_spawner: GuestSpawner = $GuestSpawner
@onready var animal_debug_preview: AnimalDebugPreview = $AnimalDebugPreview
@onready var onsen_map: Node2D = $OnsenMap
@onready var graphics_quality_manager: GraphicsQualityManager = $DynamicWorldSystems/GraphicsQualityManager
@onready var collision_manager: CollisionManager = $DynamicWorldSystems/CollisionManager
@onready var world_navigation_manager: WorldNavigationManager = $DynamicWorldSystems/WorldNavigationManager
@onready var wind_manager: WindManager = $DynamicWorldSystems/WindManager
@onready var water_manager: WaterManager = $DynamicWorldSystems/WaterManager
@onready var lighting_manager: LightingManager = $DynamicWorldSystems/LightingManager
@onready var terrain_manager: TerrainManager = $DynamicWorldSystems/TerrainManager
@onready var environment_animation_manager: EnvironmentAnimationManager = $DynamicWorldSystems/EnvironmentAnimationManager
@onready var camera_rig: Node2D = $CameraRig
@onready var main_camera: WorldCamera = $CameraRig/Camera2D
@onready var debug_overlay: WorldDebugOverlay = $WorldDebugOverlay
@onready var ui_layer: CanvasLayer = $UILayer
@onready var modal_overlay_layer: CanvasLayer = $ModalOverlayLayer

var world_coordinates: WorldCoordinates = WorldCoordinates.new()
var asset_registry: AssetRegistry = AssetRegistry.new()
var active_map_config: Dictionary = {}


func _ready() -> void:
	if not GameManager.is_initialized:
		GameManager.initialize_app()

	_setup_world_foundation()


func load_map_from_manifest(manifest_path: String = map_manifest_path) -> bool:
	active_map_config = _read_map_manifest(manifest_path)

	var world_cfg_path: String = str(active_map_config.get("world_config_path", WorldCoordinates.DEFAULT_CONFIG_PATH))
	var slots_cfg_path: String = str(active_map_config.get("building_slots_path", BuildingSlotManager.DEFAULT_CONFIG_PATH))
	var props_cfg_path: String = str(active_map_config.get("world_props_path", WorldVisualLoader.DEFAULT_PROPS_PATH))
	var env_cfg_path: String = str(active_map_config.get("environment_config_path", EnvironmentManager.DEFAULT_CONFIG_PATH))

	world_coordinates.load_from_json(world_cfg_path)
	world_navigation.load_from_json(world_cfg_path)
	if building_slot_manager.config_path != slots_cfg_path:
		building_slot_manager.config_path = slots_cfg_path
		building_slot_manager.load_slots(slots_cfg_path)

	WorldCoordinates.enforce_y_sort_hierarchy(world_root)

	WorldVisualLoader.load_world_visuals(
		asset_registry,
		background_layer,
		terrain_layer,
		water_layer,
		ground_details_layer,
		entities_root,
		building_slot_manager,
		foreground_layer,
		props_cfg_path
	)

	main_camera.set_world_bounds(world_coordinates.world_bounds)
	var initial_cam: Dictionary = active_map_config.get("initial_camera", {}) as Dictionary
	if not initial_cam.is_empty():
		main_camera.focus_world_position(
			Vector2(float(initial_cam.get("x", 0.0)), float(initial_cam.get("y", -380.0))),
			true
		)

	environment_manager.config_path = env_cfg_path
	environment_manager.setup(
		asset_registry,
		water_layer,
		water_effects_layer,
		entities_root,
		local_effects_layer,
		foreground_layer,
		world_lighting_layer,
		effects_layer,
		building_slot_manager,
		main_camera
	)
	debug_overlay.refresh()
	return true


func _setup_world_foundation() -> void:
	asset_registry.load_from_json()

	main_camera.ui_layer = ui_layer
	if not main_camera.world_tapped.is_connected(_on_world_tapped):
		main_camera.world_tapped.connect(_on_world_tapped)

	load_map_from_manifest(map_manifest_path)

	if not environment_manager.time_phase_changed.is_connected(_on_time_phase_changed):
		environment_manager.time_phase_changed.connect(_on_time_phase_changed)

	# Wire Dynamic World Architecture managers (LEGACY_FALLBACK preserves OnsenMap until Phase 2.5.2).
	world_navigation_manager.setup(world_navigation)
	lighting_manager.setup(world_lighting_layer, environment_manager)
	terrain_manager.setup(
		asset_registry,
		onsen_map,
		terrain_layer,
		water_layer,
		ground_details_layer,
		entities_root,
		collision_manager,
		world_navigation_manager,
		wind_manager,
		lighting_manager
	)
	var onsen_water_sprite: Sprite2D = onsen_map.get_node_or_null("Water") as Sprite2D
	if onsen_water_sprite != null:
		water_manager.register_water_sprite("onsen_stream", onsen_water_sprite)
	environment_animation_manager.setup(
		graphics_quality_manager,
		wind_manager,
		water_manager,
		lighting_manager,
		environment_manager
	)

	animal_manager.setup(asset_registry, entities_root, world_navigation)
	if not animal_manager.animal_spawned.is_connected(_on_animal_spawned):
		animal_manager.animal_spawned.connect(_on_animal_spawned)
	if not animal_manager.animal_despawned.is_connected(_on_animal_despawned):
		animal_manager.animal_despawned.connect(_on_animal_despawned)
	if not animal_manager.animal_interacted.is_connected(_on_animal_interacted):
		animal_manager.animal_interacted.connect(_on_animal_interacted)
	if not animal_manager.animal_state_changed.is_connected(_on_animal_state_changed):
		animal_manager.animal_state_changed.connect(_on_animal_state_changed)
	if not animal_manager.animal_ai_state_changed.is_connected(_on_animal_ai_state_changed):
		animal_manager.animal_ai_state_changed.connect(_on_animal_ai_state_changed)

	guest_spawner.setup(animal_manager, world_navigation)
	animal_debug_preview.setup(animal_manager, main_camera, debug_overlay, ui_layer)

	debug_overlay.world_coordinates = world_coordinates
	debug_overlay.world_navigation = world_navigation
	debug_overlay.building_slot_manager = building_slot_manager
	debug_overlay.refresh()


func _read_map_manifest(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var json := JSON.new()
	var text: String = file.get_as_text()
	file.close()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {}
	var root: Dictionary = json.data as Dictionary
	var active_id: String = str(root.get("active_map_id", ""))
	var maps: Dictionary = root.get("maps", {}) as Dictionary
	if maps.has(active_id) and maps[active_id] is Dictionary:
		return maps[active_id] as Dictionary
	return {}


func _on_world_tapped(world_position: Vector2, _screen_position: Vector2) -> void:
	EventBus.world_tapped.emit(world_position)
	var hit_animal: AnimalEntity = animal_manager.handle_world_tap(world_position)
	if hit_animal != null:
		return
	var hit_slot: BuildingSlot = building_slot_manager.find_slot_at_world_position(world_position)
	if hit_slot != null:
		hit_slot.trigger_interaction()
		EventBus.building_slot_selected.emit(hit_slot.get_slot_id())


func _on_time_phase_changed(phase_name: String) -> void:
	EventBus.environment_time_phase_changed.emit(phase_name)


func _on_animal_spawned(instance_id: String, species_id: String) -> void:
	EventBus.animal_spawned.emit(instance_id, species_id)


func _on_animal_despawned(instance_id: String, species_id: String) -> void:
	EventBus.animal_despawned.emit(instance_id, species_id)


func _on_animal_interacted(instance_id: String, species_id: String, state: String) -> void:
	EventBus.animal_interacted.emit(instance_id, species_id, state)


func _on_animal_state_changed(instance_id: String, new_state: String) -> void:
	EventBus.animal_state_changed.emit(instance_id, new_state)


func _on_animal_ai_state_changed(instance_id: String, new_ai_state: String) -> void:
	EventBus.animal_ai_state_changed.emit(instance_id, new_ai_state)
