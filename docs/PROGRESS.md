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

## Phase 1.3: Asset Pipeline — Completed

- [x] **Standardized Assets Structure**: Standardized `assets/` including `environment/background/`, `environment/terrain/`, `environment/water/`, and `environment/foreground/`.
- [x] **AssetRegistry & Metadata**: Implemented `AssetEntry` (`scripts/entities/asset_entry.gd`), `AssetRegistry` (`scripts/systems/asset_registry.gd`), and `data/asset_registry.json` leveraging `ResourceLoader` caching and lazy/threaded loading (never loading all assets at once), with direct integration hooks for `WorldLayer` and `BuildingSlotManager`.
- [x] **Animation, Atlas & UI NinePatch Support**: Implemented `CharacterAnimationBuilder` (`scripts/utils/character_animation_builder.gd`) standardizing the 7 character states (`idle`, `walk`, `sit`, `bath`, `eat`, `sleep`, `happy`) with flexible direction/FPS/frame-count from sprite sheets (`AtlasTexture`) or frame lists, and `UINinePatchHelper` (`scripts/utils/ui_ninepatch_helper.gd`) for `NinePatchRect`.
- [x] **Texture Import Rules**: Explicitly enabled linear filtering (`default_texture_filter=1`) alongside ETC2/ASTC VRAM compression in `project.godot` and documented full import rules.
- [x] **Asset Validator Tool**: Implemented `AssetValidator` (`scripts/utils/asset_validator.gd`) and CLI runner `tests/validate_assets.gd` checking missing files, duplicate IDs, invalid paths/extensions, invalid animation frames, and invalid metadata.
- [x] **Documentation & Verification**: Created `docs/ASSET_SPECIFICATION.md`, verified asset pipeline with `tests/test_asset_pipeline.gd` and `tests/validate_assets.gd`, and passed full Phase 1.1 & 1.2 regression tests.

## Phase 2.2: Official Artwork Integration (Yumori 2.1) — Completed

- [x] **Source Isolation**: Added `Yumori-2.1-Godot/.gdignore` and added `/Yumori-2.1-Godot/` to `.gitignore`; preserved `project.godot` and kept source folder intact pending user confirmation.
- [x] **Assets & Metadata Merged**: Integrated all **220** approved PNG textures into `assets/` (`branding`, `environment/*`, `buildings`, `characters`, `decorations`, `effects`, `ui`) and merged all 220 metadata entries into `data/asset_registry.json` with 0 conflicts.
- [x] **Pipeline Extensions**: Added `fx_frames` support and validation in `AssetEntry`, `AssetRegistry`, and `AssetValidator`; added building milestone level fallback (`1, 5, 10, 15, 20`) and `build_character_sprite_frames()` / `build_fx_sprite_frames()` helpers.
- [x] **World Visual Assembly**: Created data-driven `data/world_props.json` and `WorldVisualLoader` (`scripts/systems/world_visual_loader.gd`) wired into `Main` (`TerrainLayer`, `WaterLayer`, Y-sorted `WorldRoot/Entities`, unlocked `BuildingSlots`, `ForegroundLayer`, animated `EffectsLayer`).
- [x] **Verification**: Verified all 220 textures, 560 character animation frames (20 guests × 7 states × 4 frames), 16 FX frames, `validate_assets.gd`, and full Phase 1.1–1.3 regression suites.

## Phase 2.3: Environmental Animation — Completed

- [x] **Water Animation**: Created GL Compatibility shader `shaders/water_surface.gdshader` with interior alpha masking (zero border/terrain deformation), gentle ripples, continuous waterfall flow (`env_water_falls`), and soft light shimmer, paired with official 4-frame `fx_ripple` sheets.
- [x] **Foliage Sway**: Created `shaders/foliage_sway.gdshader` anchored strictly at base (`UV.y == 1.0`) and applied exclusively to trees, bamboo, and bushes (never buildings or characters).
- [x] **Environmental Effects (16 Official FX Frames)**: Implemented pre-allocated pooled ambient effects in `EnvironmentManager` (`fx_steam`, `fx_ripple`, `fx_petal`, `fx_firefly` active at dusk/night) plus warm additive night glow halos for lanterns and unlocked building windows.
- [x] **Day & Night Cycle & EnvironmentManager**: Implemented `scripts/systems/environment_manager.gd` and `data/environment_config.json` with 4 smooth phases (`morning`, `day`, `dusk`, `night`), configurable cycle duration, `effect_intensity`, `GraphicsQuality` presets (`LOW`, `MEDIUM`, `HIGH`), `PerformanceMode` (`FPS_60`, `POWER_SAVER_30`), and camera frustum culling to pause off-screen effects.
- [x] **Verification**: Passed `tests/test_environment_animation.gd` and full regression suite (Phase 1.1 → 2.2 + `validate_assets.gd`).

## Phase 3.1: Animal Entity System — Completed

- [x] **Animal Database (20 Species)**: Created data-driven `data/animals.json`, `AnimalSpeciesData` (`scripts/entities/animal_species_data.gd`), and `AnimalDatabase` (`scripts/systems/animal_database.gd`) covering all 20 official species with unique ID, display name, species, rarity, description, personality, resort preferences, move speed, size scale, unlock condition, asset IDs, and per-state FPS.
- [x] **Animal Entity & Animation Controller**: Created reusable `scenes/characters/animal_entity.tscn`, `AnimalEntity` (`scripts/entities/animal_entity.gd`), and `AnimalAnimationController` (`scripts/entities/animal_animation_controller.gd`) supporting all 7 states (`idle`, `walk`, `sit`, `bath`, `eat`, `sleep`, `happy`), flicker-free transitions, per-species/per-state FPS, foot-anchor alignment, and Y-sorting inside `WorldRoot/Entities`.
- [x] **Animal Manager & Interaction**: Implemented `AnimalManager` (`scripts/systems/animal_manager.gd`) with lazy per-species `SpriteFrames` caching, entity pooling, capacity cap, spawn/despawn, lookup by ID, `EventBus` signals, and non-conflicting tap interaction (gentle highlight, name/state banner, temporary `happy` animation).
- [x] **Development Preview Tool**: Implemented dev-only `AnimalDebugPreview` (`scripts/systems/animal_debug_preview.gd`, toggleable via `F9` / Inspector in debug builds, disabled in release) for spawning all 20 species, cycling all 7 states, checking anchors/Y-sorting, and multi-animal stress testing.
- [x] **Verification**: Passed `tests/test_animal_system.gd` and full regression suite (Phase 1.1 → 2.3 + `validate_assets.gd`).

## Phase 2.4: World Visual Refinement — Completed

- [x] **Visual Audit**: Identified and resolved overlapping FX causes (ripples/steam previously sharing `EffectsLayer` above `WorldRoot` and `ForegroundLayer`, duplicate FX loading in `WorldVisualLoader`, overly dense steam/particle counts, and oversized light halos).
- [x] **Standardized 13-Layer Architecture**: Upgraded `scenes/world/main.tscn` and `scripts/core/main.gd` with explicit non-conflicting layers (`BackgroundLayer`, `TerrainLayer`, `WaterLayer`, `WaterEffectsLayer`, `GroundDetailsLayer`, `ShadowsLayer`, `WorldRoot` with pure Y-sorting, `LocalEffectsLayer`, `ForegroundLayer`, `WorldLightingLayer`, `EffectsLayer`, `UILayer`, `ModalOverlayLayer`).
- [x] **Effect Isolation**: Moved `fx_ripple` into `WaterEffectsLayer` clamped strictly inside `water_regions`; moved `fx_steam` (hot-spring bound) and localized lantern/window glow halos into `LocalEffectsLayer` below `ForegroundLayer`; added `min_effect_spacing_px` deduplication; reduced ambient particle density (`petals <= 5`, `fireflies <= 4`).
- [x] **Terrain Replacement Preparation**: Added data-driven `data/world_map_manifest.json` separating background, terrain, water, ground details, building slots, navigation polygons, and environment configs so new Japanese Onsen terrain artwork can replace the current terrain with zero gameplay code changes.
- [x] **Documentation & Verification**: Created `docs/WORLD_LAYER_SPECIFICATION.md`, passed `tests/test_world_visual_refinement.gd`, and passed full regression suite (Phase 1.1 → 3.1).

## Phase 2.4.1: Lighting & Rendering Fix — Completed

- [x] **Root Cause Identified**: Audited `EnvironmentManager` and all 4 FX PNG sheets (confirmed 0 opaque border pixels on all official FX PNGs). Found the yellow square bug was caused by `Gradient.add_point()` shifting the default opaque white endpoint to index 2 in `_glow_texture` on additive `Sprite2D`s.
- [x] **PointLight2D Lighting Rebuild**: Replaced square additive `Sprite2D` halos with real `PointLight2D` nodes in `WorldLightingLayer/NightLights` using a mathematically generated 128×128 smooth radial falloff `ImageTexture` (`0,0,0,0` at `r >= 0.92`), strict world-only light masks (`range_layer_min = 0`, `range_layer_max = 0`, `range_item_cull_mask = 1` — never touches UI/Modal), and balanced energies distinguishing lanterns, unlocked building windows, and soft hot-spring warmth.
- [x] **FX Polish & Anti-Bleeding**: Enabled `AtlasTexture.filter_clip = true` across `CharacterAnimationBuilder` and `AssetRegistry`; softened steam alpha (`<= 0.56`), scaled fireflies down to delicate `24–30px` with non-additive tint, and refined creek ripple bounds strictly inside water.
- [x] **Live Visual Verification**: Ran live non-headless Godot 4.4.1 OpenGL Compatibility renderer and inspected Day, Sunset, Night, and Night Zoomed screenshots — confirmed zero yellow squares, zero steam rectangles, zero overexposed buildings, and clean Day/Sunset/Night transitions.
- [x] **Regression Suite**: Passed all 9 automated test suites.

## Phase 2.4.2: Japanese Onsen Terrain Integration (Yumori-Onsen-2.4.2) — Completed

- [x] **Source Isolation**: Added `Yumori-Onsen-2.4.2/.gdignore` and `/Yumori-Onsen-2.4.2/` in `.gitignore`; preserved `project.godot` and all 220 assets from Yumori 2.1 untouched.
- [x] **Onsen Map Integration**: Copied `onsen_242/` into `res://onsen_242/` and instanced `res://onsen_242/onsen.tscn` once at `(0, 0)` in `Main` (`OnsenMap`, outside `WorldRoot`, preserving native `2.296651` scale covering `2160×3840`).
- [x] **Layout & Building Alignment**: Updated `data/world_props.json` (removed overlapping old grass/water/trees, placed single `dec_bridge` at `(6, 126, w=452)` in `GroundDetailsLayer` under guest feet, applied `display_width` from `layout.json` with zero old hot-spring Y offset) and merged all 6 building slot coordinates into `data/building_slots.json` preserving unlocked states. Initial camera focused at `(0, -380)`.
- [x] **Navigation, Water & Night Lighting**: Updated `data/world_config.json` (blocking off-bridge stream crossing while keeping bridge crossing walkable) and `data/environment_config.json` (hot spring steam anchored to `(91, -760)`, subtle stream ripples strictly inside water regions, 7 localized `PointLight2D` stone lanterns aligned to Onsen artwork + unlocked building windows).
- [x] **Live Visual & Regression Verification**: Verified Day and Night live OpenGL Compatibility screenshots (hot spring, bridge crossing, reception, lanterns) and passed all 9 automated test suites.

## Phase 3.2: Animal AI & Navigation — Completed

- [x] **Navigation System (`NavigationRegion2D`)**: Upgraded `WorldNavigation` (`scripts/systems/world_navigation.gd`) to bake a real triangulated `NavigationPolygon` via `NavigationServer2D.bake_from_source_geometry_data()` from `data/world_config.json`, keeping stone walkways, building entrances, and the wooden bridge navigable while blocking water off-bridge, hot spring basin, and building footprints.
- [x] **Animal AI State Machine**: Implemented `AnimalAIController` (`scripts/entities/animal_ai_controller.gd`) + `NavigationAgent2D` in `scenes/characters/animal_entity.tscn` with all 6 states (`ARRIVING`, `IDLE`, `WANDERING`, `MOVING_TO_TARGET`, `WAITING`, `LEAVING`), personality/species speed & rest variation, unreachable path & stuck recovery, smooth velocity steering, automatic `walk`/`idle` + horizontal facing sync, and staggered personal-space separation.
- [x] **Guest Spawner**: Implemented `GuestSpawner` (`scripts/systems/guest_spawner.gd`) spawning guests at safe walkable entrance points with configurable random intervals, capacity limits, arrival at Reception, and automatic pooled despawn upon reaching the exit.
- [x] **Performance & Live Visual Verification**: Verified staggered AI updates with 10, 20, and 30 simultaneous animals (`tests/test_animal_ai.gd`), inspected live Day & Night OpenGL Compatibility screenshots, and passed all 10 automated test suites.

## Phase 2.5.1: Dynamic World Architecture — Completed

- [x] **10 Modular Core Systems**: Implemented `TerrainManager` (`TileMapLayer` + free-placed HD modules + `LEGACY_FALLBACK`/`MODULAR_DYNAMIC`/`HYBRID` migration modes), `WorldObject` & `WorldObjectData`, `WorldObjectRegistry` (`data/world_objects.json`), `CollisionManager`, `WorldNavigationManager` (batched NavMesh rebake), `WindManager` (continuous GPU wind gusts), `WaterManager`, `LightingManager` (`DirectionalLight2D`, `PointLight2D`, `LightOccluder2D`), `EnvironmentAnimationManager`, and `GraphicsQualityManager` (`LOW`/`MEDIUM`/`HIGH`, `60/30 FPS`).
- [x] **Safe Migration & Zero Breakage**: Preserved `OnsenMap` (`res://onsen_242/onsen.tscn`) as `LEGACY_FALLBACK`, kept all 220 assets, `AssetRegistry`, `AnimalEntity`, and Animal AI completely intact.
- [x] **Documentation**: Created `docs/DYNAMIC_WORLD_ARCHITECTURE.md` and `docs/MODULAR_ASSET_SPECIFICATION.md` for Phase 2.5.2 modular terrain artwork production.
- [x] **Verification**: Passed `tests/test_dynamic_world_architecture.gd` and all 10 existing regression suites (11/11 total).

## Experiment: Hybrid 3D Vertical Slice (`experiment/hybrid-3d`) — Completed

- [x] **Branch & Project Isolation**: Created isolated branch `experiment/hybrid-3d` without modifying `dev`, `project.godot`, or any 2D scene/system.
- [x] **3D World Foundation**: Built `scenes/hybrid_3d/hybrid_3d_world.tscn`, `HybridCamera3D` (isometric Orthographic `Camera3D` with mobile pan/pinch-zoom/bounds/raycast), `TerrainMesh` + `StaticBody3D` + baked `NavigationRegion3D`, `DirectionalLight3D` with soft shadows, and stylized `WorldEnvironment`.
- [x] **Hybrid Character System**: Built `scenes/hybrid_3d/hybrid_animal_3d.tscn` & `HybridAnimal3D` integrating Yumori's real 20 official 2D animals via `AnimatedSprite3D` (`BILLBOARD_FIXED_Y`, `ALPHA_CUT_OPAQUE_PREPASS`, real 3D lighting & shadows), soft ground contact shadow, and `NavigationAgent3D`.
- [x] **Dynamic 3D Environment & GLB Pipeline**: Created `shaders/hybrid_3d/water_3d.gdshader` (continuous flowing 3D water), `shaders/hybrid_3d/foliage_wind_3d.gdshader` (continuous vertex wind deformation via vertex color weights), `HybridEnvironment3D` (Day/Night cycle, `OmniLight3D`, emissive PBR materials, 3D `CPUParticles3D` steam, `AnimationPlayer` hook), and `GLBAssetLoader` (`scripts/hybrid_3d/glb_asset_loader.gd`).
- [x] **Documentation & Verification**: Created `docs/3D_ASSET_SPECIFICATION.md`, verified live OpenGL Compatibility Day/Night rendering, passed `tests/test_hybrid_3d.gd` and all 11 existing 2D regression suites (12/12 total).

## Phase 2.7 & Environment Polish: Living Artwork 2.5D Onsen World — Completed

- [x] **Hand-Painted 2.5D Living Artwork Architecture**: Built `scenes/living_artwork/living_onsen_world.tscn` retaining Hybrid3D core (`HybridCamera3D`, 3D coordinates, `StaticBody3D` collision, carved `NavigationRegion3D`, Z-buffer depth sorting, `WindManager`, `HybridEnvironment3D`) while rendering independent HD official artworks (Master Artboard faithful).
- [x] **Unified Natural Wind & Lighting Polish**: Implemented `shaders/living_artwork/living_sakura_unified.gdshader` (unified root-anchored bend for Sakura, Bamboo, and Purple Flower Bushes, zero inter-layer slip, zero scale/squash/float), `living_water_25d.gdshader`, `living_grass_ground.gdshader`, calibrated soft neutral daylight (`glow_enabled = false`), and fixed hardware Z-buffer Alpha Scissor depth sorting (`ALPHA_CUT_DISCARD`) for all animals and props.

## Phase 3.2 (Living Artwork 2.5D): Animal Behavior System — Completed

- [x] **Modular 8-State Machine**: Implemented `AnimalStateMachine3D` (`scripts/living_artwork/animal_state_machine_3d.gd`) and `AnimalBehaviorController3D` (`scripts/living_artwork/animal_behavior_controller_3d.gd`) covering all 8 states (`ARRIVING`, `IDLE`, `WANDERING`, `MOVING_TO_TARGET`, `WAITING`, `INTERACTING`, `RELAXING`, `LEAVING`) with staggered AI/separation ticks, species-based speed, natural idle look-around pauses, facing hysteresis, stuck detection/recovery, and animation sync using only official animal animations.
- [x] **Reusable Interest Point System**: Implemented `InterestPoint3D` (`scripts/living_artwork/interest_point_3d.gd`) and `InterestPointRegistry3D` (`scripts/living_artwork/interest_point_registry_3d.gd`) supporting all 7 point types (`ENTRANCE`, `EXIT`, `WANDER_POINT`, `REST_POINT`, `SCENIC_POINT`, `SERVICE_POINT`, `QUEUE_POINT`) with ID, world position, capacity, occupancy, reservation, enabled toggle, and interaction duration, editable directly in Godot Editor (`InterestPoints` in `living_onsen_world.tscn`).
- [x] **Guest Lifecycle Foundation**: Implemented `GuestSpawner3D` (`scripts/living_artwork/guest_spawner_3d.gd`) managing `ARRIVING → WANDERING → RELAXING / INTERACTING → LEAVING` with configurable `max_concurrent_guests` cap, entrance spawning, and clean exit despawning with reservation release.
- [x] **Verification**: Passed `tests/test_animal_behavior_3d.gd`, `tests/test_living_artwork.gd`, `tests/test_hybrid_3d.gd`, `tests/test_sakura_3d.gd`, and `tests/test_animal_ai.gd` (5/5 suites), plus live OpenGL Compatibility visual/depth/FPS check.

## Master Map Reconstruction (`scenes/master_world/master_onsen_world.tscn`) — Completed

- [x] **Official Master Asset Pack Integration**: Isolated `Yumori-Master-Asset-Pack/` with `.gdignore` and `.gitignore`; curated 47 official HD hand-painted assets into `res://assets/master_world/` (seamless woodland & moss-ochre terrain textures, 8-seat Onsen pool + extracted foreground rock rim, Bear Reception Booth, Cat Tea House, Shiba Food Stall, bridges, waterfalls, Ryokan, Massage House, Fox Shrine, Watermill, Entrance Gate, Zen Garden, nature & props) without overwriting `project.godot` or `boot.tscn`.
- [x] **Multi-Zone Modular World Architecture**: Built `scenes/master_world/master_onsen_world.tscn` matching `vast_japanese_mountain_onsen_world_map.png` (Center Onsen + Reception, North Waterfalls, NW Bamboo + Watermill, NE Fox Shrine + Maple + Torii, West Sakura Garden, East Ryokan + Zen Garden + Massage, SW Food Stall, SE Tea House + Koi Pond, South Gate) with `master_terrain.gdshader` blending cool jade woodland & warm moss-ochre ground (zero neon grass, zero exposed terrain edges).
- [x] **River & Arched Bridge 3D Physics / NavMesh**: Built modular `MasterRiver3D` (`master_river_flow.gdshader` + non-walkable water exclusion polygons) and `MasterBridge3D` (`master_bridge_3d.tscn`, real arched `ConcavePolygonShape3D` deck + railing collisions + elevated `NavigationMesh` arch faces connecting both river banks).
- [x] **Layered Service Buildings & 8-Seat Onsen**: Built modular scenes `main_onsen_pool_3d.tscn` (8 seats, water ripples, steam, foreground rock occlusion, reservation/release), `reception_booth_3d.tscn` (Bear clerk 4-frame ticket sequence inside layered booth), `tea_house_3d.tscn` (Cat Tea Master 8-frame brewing + swaying green noren + separate world-depth cushion/table/cup/steam), and `food_stall_3d.tscn` (Shiba Chef 8-frame ramen cooking + swaying red noren + stool/table/bowl/steam).
- [x] **Guest Loop & Official F5 Entry**: Built `MasterResortDirector3D` connecting Phase 3.2 `AnimalBehaviorController3D` & `InterestPointRegistry3D` to Reception, Onsen, Tea House, and Food Stall; updated `SceneManager.MAIN_SCENE_PATH` to `res://scenes/master_world/master_onsen_world.tscn` while preserving legacy 2D (`scenes/world/main.tscn`) and Hybrid 3D (`scenes/hybrid_3d/hybrid_3d_world.tscn`) scenes for rollback.
- [x] **Verification**: Passed `tests/test_master_world.gd`, `tests/test_animal_behavior_3d.gd`, `tests/test_living_artwork.gd`, `tests/test_hybrid_3d.gd`, and `tests/test_foundation.gd` (5/5 suites), plus live OpenGL Compatibility visual & GPU FPS check (`5.28 ms / frame`, ~189 FPS).

## Yumori Expansion Integration (`res://yumori_expansion/` -> `scenes/master_world/master_onsen_world.tscn`) — Completed

- [x] **Clean Pack Import & Isolation**: Imported only `yumori_expansion/` (`arch.gd`, `station.gd`, `water.gdshader`, `art/`, `scenes/` — 60 files) into `res://yumori_expansion/`; isolated `Yumori-Master-Expansion-Pack/` via `.gdignore` and `.gitignore`. Preserved `project.godot`, `scenes/boot/boot.tscn`, existing services (`MainOnsenPool3D`, `ReceptionBooth3D`, `TeaHouse3D`, `FoodStall3D`, `MasterRiver3D`), and Phase 3.2 AI without copying `checks.gd` or `showcase`.
- [x] **World Placement & Asset Upgrades**: Created reusable Editor wrapper `ExpansionStation3D` (`scripts/master_world/expansion_station_3d.gd`) rotating +Z visuals toward the real orthographic isometric camera (`Yaw = +45°`) while keeping world-space `StaticBody3D` collision, single-pass `_carve_scene_obstacles_recursive()` NavMesh carving (zero double-carving), and `InterestPoint3D` (`capacity = 1`).
  - Replaced `Watermill_NW` static wheel with `watermill.tscn` (`mill.png` + continuously rotating `Axle/Wheel` + otter `Staff`) at the exact original coordinates/collision.
  - Preserved `Ryokan_East` & `MassageHouse_East` as exteriors and integrated `InnInterior_East` (`inn.tscn`) and `MassageInterior_East` (`massage.tscn`).
  - Added `SouvenirShop_SW` (`souvenir.tscn` with welded `Back`/`Staff`/`Counter`), `PrivateBath_NW` (`private_bath.tscn`), decorative `ChangingRoom_NW` (`changing.tscn`), and `Picnic_West` (`picnic.tscn` near `Rest_SakuraPicnic`).
  - Augmented existing `FoxShrine_NE` in-place with swaying `bell.png` (no duplicate shrine) and existing `KoiPond_SE` in-place with two horizontal XZ-swimming `koi.png` fish inside the actual pond rim (single pond background).
- [x] **Director, Reservation & Species-Faithful Poses**: Connected all interactive `ExpansionStation3D` stations into `MasterResortDirector3D` with single visit ID (`reserve(id)` on `MOVING_TO_TARGET` -> `start_service(id, animal)` on `INTERACTING`/`RELAXING` -> `finished`/`cancelled` cleanup & `restore_guest`). Fixed illustrative poses are strictly species-gated (`bear` on `inn`, `capybara` on `private_bath`, `shiba` on `massage`); non-matching species keep their own official sprite & animation with zero morphing or duplication.
- [x] **Unified `MasterBridge3D` Arch Physics & Layered Visuals**: Preserved `MasterBridge3D`, `"master_bridges_3d"` group, and legacy APIs; unified 16-segment arch height math with `arch.gd` (`ConcavePolygonShape3D` deck + 16-segment sloped guardrails, zero double-elevation with flat NavMesh deck corridor); integrated `Rear`, `Deck`, and `Front` sprites (`wood`, `red`, `stone` across `Bridge_Center`, `Bridge_SouthEast_Red`, `Bridge_North_Stone`) with isometric pitch compensation and `render_priority = 0` (`ALPHA_CUT_DISCARD`).
- [x] **Verification**: Passed `tests/test_master_world.gd` (including bridge physics raycasts at center, ends, both railings, and under-railing; both-direction NavMesh bridge crossing; open-water shortcut blocking; all 7 expansion stations; rotating watermill axle; swaying shrine bell; horizontal XZ koi; species pose gating; cancellation & reuse), plus `tests/test_animal_behavior_3d.gd`, `tests/test_living_artwork.gd`, `tests/test_hybrid_3d.gd`, and `tests/test_foundation.gd` (5/5 suites), and live OpenGL Compatibility render inspection.
- [ ] **Pending / Not Verified**: On-device Android performance profiling (no Android device attached in this environment); interactive manual F5 walkthrough of the post-calibration bridge visuals in the Godot Editor.

## Phase 3.3: Resort Management & Economy — Completed

- [x] **Currency System & Data-Driven Config**: Created `data/economy_config.json` (initial balances `500` Coins / `10` Gems, `200`-entry transaction history cap, `15s` debounced autosave interval, and config-driven service revenue/duration table: Reception `10`, Main Onsen `25`, Private Onsen `60`, Tea House `15`, Food Stall `30`, Guest House `80`, Massage House `50`, Souvenir Shop `40`; Watermill, Koi Pond, Fox Shrine, and Picnic set to `0` / non-revenue). Registered `EconomyManager` autoload (`scripts/managers/economy_manager.gd`) with `get_balance()`, `add_currency()`, `spend_currency()`, `can_afford()`, `currency_changed` & `service_revenue_earned` signals, strict non-negative balance protection, bounded history, and `transaction_id` deduplication.
- [x] **Resort Statistics**: Implemented `ResortStatistics` (`scripts/systems/resort_statistics.gd`) tracking lifetime total revenue, session revenue, per-service revenue, total guests served, per-service usage counts, active guest count, and live facility utilization ratios.
- [x] **Standardized Service Lifecycle (`AVAILABLE → RESERVED → SERVING → COMPLETED → AVAILABLE`)**: Upgraded `MasterResortDirector3D` (`scripts/master_world/master_resort_director_3d.gd`) and `AnimalBehaviorController3D` (`sync_service_duration()`, `complete_current_service()`, leave check restricted to `IDLE`) so every visit receives a unique `visit_id`, AI interaction timers never abort active services prematurely, reservations always release cleanly, and revenue is awarded strictly upon `COMPLETED` (never on `RESERVED` or `CANCELLED`).
- [x] **Persistence & Save Migration (`v1 → v2`)**: Upgraded `SaveManager` (`CURRENT_SAVE_VERSION = 2`) and `GameManager` to save/restore currency balances and resort statistics with non-destructive migration (preserves existing player balances & legacy state; seeds `500` Coins / `10` Gems only for new or uninitialized saves; debounced periodic + pause/close autosave, never saving per frame).
- [x] **Minimal Dev HUD & Floating `+Coins`**: Connected `MasterOnsenWorld` (`scripts/master_world/master_onsen_world.gd`) to `EconomyManager` signals (`currency_changed`, `statistics_changed`, `service_revenue_earned`) to display Coins, Gems, Active Guests, and Session Revenue with zero per-frame polling, plus lightweight rising/fading `Label3D` `+Coins` popups at completed service stations.
- [x] **Verification**: Passed `tests/test_economy.gd` and full regression suite (`tests/test_master_world.gd`, `tests/test_animal_behavior_3d.gd`, `tests/test_foundation.gd`, `tests/test_living_artwork.gd`, `tests/test_hybrid_3d.gd` — **6/6 PASS**).

## Next Steps

- Press **F5** in Godot Editor to verify live service completions, floating `+Coins` popups, and save persistence across restarts; profile on a physical Android device when available.
