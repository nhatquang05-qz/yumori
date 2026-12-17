# Yumori — Development Progress

## Phase 1.1: Project Foundation — Completed

- [x] Standard folder structure created (`assets/`, `scenes/`, `scripts/`, `resources/`, `data/`, `shaders/`, `tests/`, `docs/`).
- [x] `project.godot` configured for Godot 4.4, GL Compatibility, Android-first portrait `720×1280`, `canvas_items` + `expand`, ETC2/ASTC compression, and mouse-to-touch emulation.
- [x] Autoload singletons implemented and registered (`EventBus`, `SaveManager`, `AudioManager`, `SceneManager`, `GameManager`).
- [x] Local `user://` persistence with atomic-style write, backup fallback, and versioned save migration (`CURRENT_SAVE_VERSION = 1`).
- [x] Audio bus layout configured (`Master`, `BGM`, `SFX`) in `res://resources/default_bus_layout.tres`.
- [x] Boot Scene (`res://scenes/boot/boot.tscn`) and Main Scene (`res://scenes/world/main.tscn`) created.
- [x] `.gitignore`, `README.md`, `docs/PROJECT_CONTEXT.md`, and `docs/PROGRESS.md` created.
- [x] Headless startup and automated foundation verification tests executed (`tests/test_foundation.gd`).

## Phase 1.2: World Foundation — Completed

- [x] **World Architecture (Isometric 2.5D)**: Implemented 7-layer hierarchy in `scenes/world/main.tscn` (`BackgroundLayer`, `TerrainLayer`, `WaterLayer`, `WorldRoot` with Y-sorting, `ForegroundLayer`, `EffectsLayer`, `UILayer`) backed by `WorldLayer` (`scripts/systems/world_layer.gd`).
- [x] **Camera Controller**: Implemented `WorldCamera` (`scripts/systems/world_camera.gd`) supporting 1-finger pan, 2-finger pinch-to-zoom, PC mouse pan/wheel zoom, smooth exponential damping, strict world-bounds clamping without exposing empty space, tap vs. drag disambiguation, UI input blocking, and Inspector-configurable parameters.
- [x] **World Coordinate System & Navigation Foundation**: Implemented `WorldCoordinates` (`scripts/systems/world_coordinates.gd`), `AssetAnchorHelper` (`scripts/utils/asset_anchor_helper.gd`) for foot-anchor standardization and Y-sorting, and `WorldNavigation` (`scripts/systems/world_navigation.gd`) with data-driven walkable/blocked polygons from `data/world_config.json` for future Animal AI.
- [x] **Building Slots (Data-Driven)**: Implemented `data/building_slots.json`, `BuildingSlotData`, `BuildingSlot`, and `BuildingSlotManager` for all 6 slots (`hot_spring`, `reception`, `tea_house`, `guest_house`, `massage_house`, `souvenir_shop`) with ID, foot-anchor position, facing, interaction area, and unlock state.
- [x] **Asset Integration & Dev Debug Overlay**: Prepared multi-layer PNG texture hooks, `Sprite2D` and `AnimatedSprite2D` (`SpriteFrames`) foot-anchor utilities, and dev-only toggleable `WorldDebugOverlay` (`scripts/systems/world_debug_overlay.gd`, automatically disabled in release builds).
- [x] **Verification**: Passed headless boot startup, Phase 1.1 regression suite (`tests/test_foundation.gd`), and Phase 1.2 verification suite (`tests/test_world_foundation.gd`).

## Next Steps

- Await specification and approval for the next phase before implementing buildings/economy, Animal AI, art assets, or finished UI.
