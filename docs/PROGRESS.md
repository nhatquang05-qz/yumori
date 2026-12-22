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

## Phase 3.4 → Phase 4.0: Core Gameplay Implementation — Completed

- [x] **Phase 3.4 — Building Management**: Created `data/buildings.json`, `BuildingData` (`scripts/entities/building_data.gd`), and `BuildingManager` autoload (`scripts/managers/building_manager.gd`) supporting `LOCKED → AVAILABLE → CONSTRUCTING → ACTIVE ↔ UPGRADING`, Level 1–20 upgrades, artwork milestone hooks (`1, 5, 10, 15, 20`), real physical capacity caps, anti-double-charge state locks + unique `tx_id`, and persistent build/upgrade timers.
- [x] **Phase 3.5 — Resort Progression & 9-Zone Unlock**: Created `data/zones.json` and `ResortProgressionManager` autoload (`scripts/managers/resort_progression_manager.gd`) managing Resort Level `1..50`, EXP curve, Fame score, and all 9 Master Map zones. Wired `MasterOnsenWorld._sync_interest_point_locks()` so locked zones remain visually visible while disabling their service points for AI/revenue without breaking navigation or re-locking legacy owned buildings.
- [x] **Phase 3.6 — Offline Progression**: Created `OfflineProgressManager` autoload (`scripts/managers/offline_progress_manager.gd`) with `8h` cap, `60%` efficiency, offline construction/upgrade timer resolution, device clock rollback protection, atomic `session_tx_id` anti-duplicate claim + save, and future `double_via_ad` Rewarded Ad hook (no AdMob SDK).
- [x] **Phase 3.7 — Animal Collection & Rarity Spawning**: Created `AnimalCollectionManager` autoload (`scripts/managers/animal_collection_manager.gd`) over all 20 official `AnimalDatabase` species (`discovered`, `first_visit_timestamp`, `total_visits`, `completed_services`, `favorite_services`, one-time `reward_claimed`), wired into `GuestSpawner3D` (rarity + resort-level weighted spawning) and `MasterResortDirector3D`.
- [x] **Phase 3.8 — Quest & Achievement System**: Created `data/quests.json` and event-driven `QuestManager` autoload (`scripts/managers/quest_manager.gd`) with 3 unlocked-only Daily Quests (UTC day-key reset), Progression Quests, and Long-Term Achievements (`100/500/1000` guests, revenue milestones, 20 species, upgrades, all 9 zones), with one-time `tx_id` reward claims and zero per-frame polling.
- [x] **Phase 3.9 — Cozy Staff Management**: Created `data/staff.json` and `StaffManager` autoload (`scripts/managers/staff_manager.gd`) covering the 7 existing staff (Bear, Cat, Shiba, Rabbit, Panda, Tanuki, Otter) with service EXP, level-up speed/revenue bonuses within caps, and zero salaries/fatigue/firing/gacha.
- [x] **Phase 3.10 — Gameplay Balancing & Simulator**: Created `data/game_balance.json` and `GameplayBalance` (`scripts/systems/gameplay_balance.gd`) with bounded formulas (`1.35^(L-1)`, `1.12^(L-1)`, `1.8s` duration floor) and 7-horizon economy simulator (`5m, 15m, 30m, 1h, 8h, 24h, 7d`).
- [x] **Phase 4.0 — Core Foundation Polish**: Upgraded `SaveManager` to `CURRENT_SAVE_VERSION = 3` (non-destructive `v0/v1/v2 → v3` migration + `.bak` recovery) and `GameManager` full init/save/background persistence; created `SettingsManager`, 8-step `TutorialManager`, and `UIIntegrationAPI` view-model contracts.
- [x] **Documentation & Verification**: Created `docs/GAMEPLAY_SYSTEMS.md`, `docs/ECONOMY_BALANCE.md`, `docs/UI_INTEGRATION_API.md`, and passed **16/16** automated test suites (`test_economy`, `test_building_management`, `test_resort_progression`, `test_offline_progress`, `test_animal_collection`, `test_quests`, `test_achievements`, `test_staff_management`, `test_game_balance`, `test_save_migration`, `test_core_gameplay`, plus all 5 regression suites: `test_master_world`, `test_animal_behavior_3d`, `test_foundation`, `test_living_artwork`, `test_hybrid_3d`).

## Official Yumori UI Integration (`res://yumori_ui/` -> `scenes/master_world/master_onsen_world.tscn`) — Completed

- [x] **Clean Pack Import & Mounting**: Copied only `yumori_ui/` (64 files: `hud.tscn`, `hud.gd`, `yumori.tres`, `OpenSans-Bold.ttf`, `FONT-LICENSE.txt`, 59 PNGs in `art/`) into `res://yumori_ui/` while preserving `project.godot` and excluding demo/preview/smoke files from gameplay. Mounted `YumoriUI` (`hud.tscn`, `demo = false`) once in `scenes/master_world/master_onsen_world.tscn`; moved debug `UILayer/HudLabel` to dev-only toggle (`F3`, hidden by default).
- [x] **Cozy Visual Fidelity & Mobile Ergonomics**: Preserved hand-painted PNG art, `yumori.tres`, and Vietnamese Open Sans font; used `NinePatchRect` on stretchable frames (`panel`, `paper`, `plank`) to protect sakura flower corners; added number abbreviation (`12.8K`, `1.50M`), smart text wrap/ellipsis, mobile-only safe-area fitting (`720×1280` 9:16 & `1080×2400` 20:9 portrait ratios), touch scrolling with preserved scroll position/page, gentle modal open tween respecting `SettingsManager.reduced_motion`, Android Back (`NOTIFICATION_WM_GO_BACK_REQUEST`) + `Esc` dismissal, and full camera pan/zoom blocking in `HybridCamera3D` while any modal is open.
- [x] **Signal-Driven Architecture & All 10 Pages Wired**: Connected all manager signals from `docs/UI_INTEGRATION_API.md` with per-frame coalescing (`schedule_refresh()` -> `call_deferred`, zero per-frame polling). Replaced label-parsed demo actions with stable `requested(action, id)` codes, double-tap guard, and verified manager execution across all 10 pages (0: Profile/EXP/Fame, 1: Buildings details/capacity/revenue/duration/construct/upgrade, 2: Staff assignment/upgrade, 3: Collection `species_id`/portraits/visits/one-time reward, 4: Daily + Progression Quests, 5: Achievements, 6: One-time Offline Claim, 7: Settings sliders & toggles, 8: Real 8-step `TutorialManager`, 9: 9-Zone Unlock requirements).
- [x] **Verification**: Passed `tests/test_ui_integration.gd`, `tests/test_master_world.gd`, `tests/test_core_gameplay.gd`, `tests/test_economy.gd`, and `tests/test_foundation.gd` (**5/5 PASS**), plus live OpenGL Compatibility desktop renders at 9:16 (`540×960`, matching `720×1280`) and 20:9 (`450×1000`, matching `1080×2400`) portrait aspect ratios. Not yet tested on a physical Android device.

## Yumori 4.2 (Milestone Upgrade Visuals) & 4.3 (Modular Resort Decor) — Completed

- [x] **Clean Asset Import**: Isolated `Yumori-Resort/` with `.gdignore` and `.gitignore`; copied `res://yumori_resort/` (`catalog.json`, 32 building milestone PNGs, 16 decor PNGs) without modifying `project.godot` or resetting saves.
- [x] **Phase 4.2 — Building Milestone Visuals (Lv.5 / 10 / 15 / 20)**:
  - Created `ResortCatalog` (`scripts/systems/resort_catalog.gd`) reading `res://yumori_resort/catalog.json` relative paths, resolving highest completed milestone `<= level` (0 for Lv.1–4 and `watermill`, preserved after save load).
  - Created signal-driven `BuildingMilestoneVisuals` (`scripts/master_world/building_milestone_visuals.gd`) hooked to `BuildingManager.building_upgraded` (zero polling) with explicit per-building, per-milestone transforms using `AtlasTexture` roof/rim crowns so counters, staff, noren, animated water, 8 bath seats, and foreground rocks are never covered.
  - Added current milestone thumbnail + Before → After next-milestone preview in `YumoriUI` Page 1 (`yumori_ui/hud.gd`).
- [x] **Phase 4.3 — Modular Resort Decoration (16 Items)**:
  - Created `DecorProp3D` (`scripts/master_world/decor_prop_3d.gd`), `decor_water_masked.gdshader`, and `DecorManager` (`scripts/managers/decor_manager.gd`) hosted in `MasterOnsenWorld` with live ground-raycast preview, place, move, and recall (zero invented prices or coin deductions).
  - Enforced real world-space placement validation: blocks river water, bridges, service/queue lanes, locked zones, overlapping world/decor objects, and Entrance Gate doorway; `torii` uses two separate pillar colliders (`LeftPillar`/`RightPillar`, center walkable); `picnic`, `zen`, and `chime` are non-blocking; `chime` attaches strictly to designated Chime Hooks on building eaves.
  - Implemented catalog motions (`wind` root-anchored, `swing` around hook, `light` warm night `OmniLight3D`, `ripples`/`flow` water-masked UV shader) respecting `SettingsManager.reduced_motion` and `graphics_quality`; batched NavMesh rebake after confirmation; `SaveManager` persistence (`id`, `instance_id`, `position`, `rotation_y`, `hook_id`, defaulting to `[]` on legacy saves).
  - Added `Trang trí (16)` sub-tab in `YumoriUI` Page 1 (`Đặt` / `Thu hồi`).
- [x] **Verification**: Passed `tests/test_resort_upgrades_and_decor.gd`, `tests/test_master_world.gd`, `tests/test_ui_integration.gd`, `tests/test_building_management.gd`, and `tests/test_save_migration.gd` (**5/5 PASS**), plus live OpenGL Compatibility screenshots inspecting Lv.20 milestone overlays, placed decor, and UI Before/After + Trang trí tab.

## Phase 4.4 (Audio System) & Phase 4.5 (Tutorial & First-Time Experience) — Completed

- [x] **Phase 4.4 — 5-Bus AudioManager & Asset Catalog**: Upgraded `resources/default_bus_layout.tres` and `AudioManager` (`scripts/managers/audio_manager.gd`) to 5 buses (`Master`, `Music`, `Ambience`, `SFX`, `UI`, preserving `"BGM"` alias), dual-deck seamless looping music (`day`, `night`, `menu`) with crossfade and no modal restart, anti-overlap SFX pools, `.ogg`/`.wav` resolution via `data/audio_catalog.json`, silent-safe fallback for missing files (zero spam/placeholders), and automatic background pause/resume. Created `assets/audio/{music,ambience,services,ui,gameplay}/` and `docs/AUDIO_ASSET_CATALOG.md`.
- [x] **Phase 4.4 — Spatial 3D Audio & Settings**: Built `WorldSpatialAudio3D` (`scripts/master_world/world_spatial_audio_3d.gd`) with isometric `AudioListener3D`, 8 spatial `AudioStreamPlayer3D` sources (river/waterfall, onsen, tea house, food stall, watermill, wind chime, day birds, night ambience), and a strict 4-voice concurrent cap prioritized by distance. Extended `SettingsManager` (`ambience_volume`, `muted`) and `YumoriUI` Page 7 sliders/toggles + event-driven UI/gameplay SFX triggers.
- [x] **Phase 4.5 — 10-Step Event-Driven Tutorial & Bear Receptionist Guide**: Upgraded existing `TutorialManager` (`scripts/managers/tutorial_manager.gd`) to all 10 event-driven steps (`WELCOME → CAMERA_PAN_ZOOM → INTRODUCE_RECEPTION → OBSERVE_ONSEN → FIRST_REVENUE → UPGRADE_BUILDING → OPEN_COLLECTION → INTRODUCE_QUESTS → GUIDE_DECOR → COMPLETED`) with zero repeated work, soft-lock protection when broke/upgrading, skip support, legacy completed-save preservation, smooth `HybridCamera3D.focus_world_position()` gliding (respecting `reduced_motion`), and Bear Receptionist non-blocking guided banner + nav highlight in `yumori_ui/hud.gd`.
- [x] **Verification**: Passed `tests/test_audio_manager.gd`, `tests/test_tutorial_flow.gd`, `tests/test_first_time_experience.gd`, `tests/test_resort_upgrades_and_decor.gd`, `tests/test_ui_integration.gd`, `tests/test_master_world.gd`, `tests/test_core_gameplay.gd`, and `tests/test_foundation.gd` (**8/8 PASS**).

## Core World & Gameplay Reconstruction (Master World Rebuild) — Completed

- [x] **Reconstruction 01–02 — Cohesive Mountain Valley & Multi-Surface Terrain**: Upgraded `scenes/master_world/master_onsen_world.tscn`, `scripts/master_world/master_onsen_world.gd`, and `shaders/master_world/master_terrain.gdshader` with a unified single-source `256×256` RGBA `layout_mask` blending woodland moss/ochre grass, organic Voronoi Japanese stepping-stone walkways & plazas, cedar wooden dining terraces, spline-matched pebble riverbanks, and grounding contact AO beneath all buildings/cliffs/trees. Rebalanced zone spacing (North cliffs + waterfall, Center Onsen + Reception, SW Food Stall + Souvenir cleanly separated, SE Tea House + Koi Pond clear of river & Massage Interior).
- [x] **Reconstruction 03 & 07 — Unified River, Connected Waterfall, Aligned Bridges & Fixed Koi Pond**:
  - Single-source `MasterRiver3D` spline drives serene mountain teal `RiverSurface` (`master_river_flow.gdshader`, removed alpha-conflicting `RiverBankShoulder`), shoreline rocks, `WaterfallPlungeFoam`, `RiverWaterCollision`, and tight `1.55m` bridge-deck NavMesh openings.
  - Unified `MasterBridge3D` coordinate frame (`Yaw = +45°`, `BridgeVisuals.rotation = 0`, centerline corridor `half_w = 0.95m`) perpendicular to the river so `Rear`/`Deck`/`Front` sprites, 16-segment arched collider, guardrails, and NavMesh match 1:1 with single elevation.
  - Fixed sliced/flying Koi in `KoiPond_SE`: switched to clean `pond.png`, intact `hframes = 1, vframes = 1` whole Koi with `koi_underwater.gdshader` strictly inside the `+45°` rotated inner water basin (`max_r <= 0.82m`) beneath `KoiWaterSurfaceGlint`.
- [x] **Reconstruction 04–08 — Living Onsen, Purposeful Guest Journey & Active Buildings**:
  - Upgraded `MainOnsenPool3D` with `BuildingManager` seat capacity (`4→8`), `changing_main_onsen`, smooth walk-in before switching to official species `bath` animation, clean horizontal Z-buffer waterline submersion (`Seat_i.y = -0.30` under opaque `PoolWaterSurface` at `y = 0.08`, preserving `BILLBOARD_FIXED_Y` & hiding contact shadow), bubbly water collar + expanding ripples, and subtle diegetic status badges (`HybridAnimal3D.show_status_badge()`).
  - Fixed critical root gameplay bugs in `AnimalBehaviorController3D` & `MasterResortDirector3D`: added `service_interaction_completed` before `IDLE` timer reset (fixed Main Onsen 0-revenue bug), fixed `NavigationAgent3D` `path_height_offset = 0.0` + preserved Recast `safe_target.y` (fixed silent `is_target_reachable() == false` abort on distant stations & bridges), widened booth/stall NavMesh clearances, added single-file `queue_reception` auto-advance (`ReceptionBooth3D.ready_for_next_guest`), and wired `DiningStall3D` `OrderPoint -> SeatPoint` seated eating/drinking with soft radial steam puffs.
  - Added safe decoration migration (`state.decor_inventory`) in `DecorManager` so invalid saved decor after reconstruction returns safely to inventory without loss.
- [x] **Verification & Documentation**:
  - Passed **31 / 31** automated test suites across `tests/` (including new `tests/test_reconstruction_validation.gd`).
  - Verified live OpenGL Compatibility gameplay (`720×1280`, NVIDIA RTX 3050 Ti, `0` synthetic calls): continuous **300.009s (5-minute)** run (`17,735` frames, `59.28 FPS` avg, `41` guests spawned, `32` departures, `500 → 2,276 Coins (+1,776 real Coins)`, `33` Main Onsen soaks, up to `3` simultaneous settled bathers, `0` river intrusions, `0` Koi OOB frames, existing v3 save preserved, isolated save/reload exact match) + post-NavAgent-fix **56s** live check verifying `10` two-way bridge crossings (`4 W→E`, `6 E→W` on centerline `loc.z = -0.02`) and seated Tea House & Ramen dining.
  - Archived full evidence & reports in `docs/reconstruction/` (`WORLD_LAYOUT.md`, `GUEST_JOURNEY.md`, `WATER_AND_BRIDGE.md`, `VISUAL_QA.md`, `RECONSTRUCTION_REPORT.md`, and 8 verified live screenshots in `docs/reconstruction/screenshots/`).
  - *Remaining limitations*: Physical Android device QA still pending; no gameplay video clip recorded (`ffmpeg` unavailable on workstation); licensed audio assets from `docs/AUDIO_ASSET_CATALOG.md` still pending.

## Yumori A1 — Contiguous Concept A Sample Slice, Bridge Yield, Pause-Synced Motion & Walkable Service Actors — Sample Complete (Pending Concept A Watercolor Art Layers)

- [x] **Step 1 — Audit & Root-Cause Evidence**: Audited all 13 asset groups against `Yumori_A1/assets.csv` (`docs/a1/ASSET_AUDIT.md`, including exact missing layer specs: resolution, alpha, pivot, occlusion, reference PNG) and captured BEFORE OpenGL baseline + bridge debug foot-projection evidence (`docs/a1/BRIDGE_ROOT_CAUSE.md`, `docs/a1/screenshots/before_01..03_*.png`).
- [x] **Step 2 — Unified Bridge Oncoming Yield & Contiguous A1 Sample Slice**:
  - Upgraded production `MasterBridge3D` (`scripts/master_world/master_bridge_3d.gd`) & `AnimalBehaviorController3D` (`scripts/living_artwork/animal_behavior_controller_3d.gd`) with single-lane oncoming-guest yield (`request_crossing`, `release_crossing`, `get_wait_world_position`), `clamp_to_safe_corridor()` (`±0.45m` strictly inside `±0.70m` rails), endpoint epsilon fix (`0` drops), and toggleable 3D `set_debug_overlay(true)`.
  - Built contiguous playable Concept A sample slice (`scenes/a1/a1_sample_slice.tscn` + `scripts/a1/a1_sample_slice.gd`) matching `Art/01_Concept_A.png` & `WORLD.md` (top-right waterfall → curved stream → Otter watermill with paddle spray → central wooden bridge → left stream exit, Onsen + Bathhouse + Sakura, bottom-left walkable Ramen Kitchen, bottom-right walkable Tea Pavilion, Reception & `YumoriUI` `demo = false`). Kept `SceneManager.MAIN_SCENE_PATH = "res://scenes/master_world/master_onsen_world.tscn"` unchanged per Step 5 (do not swap main scene before missing watercolor layers arrive).
- [x] **Step 3 — Continuous Pause-Synced Environmental Motion**:
  - Upgraded `WindManager` (`scripts/systems/wind_manager.gd`) with pause-aware `sim_time` accumulator + `scan_and_register_sim_time_materials()` wired into all 7 environmental shaders (`living_sakura_unified`, `living_vegetation_25d`, `living_water_25d`, `master_river_flow`, `master_staff_noren`, `master_terrain`, `koi_underwater`) — live OpenGL Pause/Resume verified `0.000s` drift during pause.
  - Added `HingedMechanism3D` (`scripts/master_world/hinged_mechanism_3d.gd`: `WHEEL`, `LANTERN`, `DOOR`, `SLIDING_DOOR`), Onsen bamboo spout contact ripples (`MainOnsenPool3D`), stream boulder collision foam (`MasterRiver3D`), and watermill paddle spray (`ExpansionStation3D`).
- [x] **Step 4 — Walkable Service Stations with Independent Walking Staff Actors (`SERVICE.md`)**:
  - Built `ServiceRouteStateMachine` (`scripts/master_world/service_route_state_machine.gd`), `StaffActor3D` (`scripts/master_world/staff_actor_3d.gd`), `WalkableRamenKitchen3D` (`scripts/master_world/walkable_ramen_kitchen_3d.gd`: walkable floor, `Entry/Prep/Cook/Pass/Clear`, 3 seats + external queue, dynamic pot steam, swinging lantern, sliding side door, top-pinned noren, mid-cook cancel cleanup, single `EconomyManager` payout), and `WalkableTeaPavilion3D` (`scripts/master_world/walkable_tea_pavilion_3d.gd`: independent Bear server walking around table, hinged kettle pour stream strictly aimed at cup, cup clearing, single payout).
- [x] **Step 5 & 6 — Verification & Deliverables**:
  - Passed **32 / 32** automated test suites (`tests/test_a1_slice_and_service.gd` — 40 bridge crossings `20 W→E + 20 E→W` with `0` drops / `0` rail clips / `max_foot_err = 0.0000m`, 21.8m real chef walk, 6.1m real bear tea walk — plus all 31 existing regression suites).
  - Captured BEFORE & AFTER live OpenGL Compatibility screenshots (`docs/a1/screenshots/before_*.png`, `after_*.png`) and documented full QA metrics in `docs/a1/QA_REPORT.md` (`60.33 FPS` avg, `p95 = 16.939 ms`, `217.65` draw calls, `47.03 MB` static RAM).
  - **How to Run**:
    - Official gameplay scene (F5): `res://scenes/boot/boot.tscn` → `res://scenes/master_world/master_onsen_world.tscn`
    - Contiguous A1 Sample Slice (F6 in Godot Editor or CLI): `res://scenes/a1/a1_sample_slice.tscn`
    - A1 QA Suite: `Godot.exe --headless --path D:\Project\yumori --script res://tests/test_a1_slice_and_service.gd`
  - **How to Rollback**:
    - Because official `SceneManager.MAIN_SCENE_PATH` and `project.godot` were never altered, rollback of the A1 slice is non-destructive: `git checkout -- scripts/ shaders/ docs/PROGRESS.md` and remove untracked `scenes/a1/`, `scripts/a1/`, `docs/a1/`, `tests/test_a1_slice_and_service.gd`, `scripts/master_world/{hinged_mechanism_3d,service_route_state_machine,staff_actor_3d,walkable_ramen_kitchen_3d,walkable_tea_pavilion_3d}.gd`.
  - *Remaining / Unverified*: Physical Android device profiling, MP4 runtime video encoding (`ffmpeg` absent on host), missing Concept A watercolor separated art layers (`docs/a1/ASSET_AUDIT.md`), and rolling out independent walkable staff actors to remaining stalls (`Reception`, `Souvenir`, `Massage`, `Inn`) once Concept A art layers arrive.

## A2 Concept A artwork review on dev ? 2026-12-17

**Isolated review scene.** Open `res://scenes/a2/concept_a_slice.tscn` and press F6. Tap the kitchen or pavilion to place a tanuki order, or the reception desk to see the greeting. This extends the A1 world and uses its camera, navigation, guest spawner, service routes, managers and save format. The review scene seats test diners directly and populates three bath slots. It does not run the Master Map resort director.

The starting commit matched `df45c89a0bf247a767aa1ecbd682f544b2da20d1`. The only local input was the untracked A2 package. Reviewed Concept A, both catalogs, A1 audit and A2 prop notes. Verified all 132 PNGs against the manifest and source bytes, including canvas sizes and 20 four-frame animal sheets. Pivots were adjusted in the projected scene. The two source packages and review evidence have Godot import exclusions. Catalogs and the trial project stay outside the runtime.

- Ramen uses an independent sliding door, prep bench, hearth, front counter, stools and roof. The cat walks to Prep, Cook and the seat-specific Pass. Cropping the work surface during actions and hiding the extra bowl/stool during eating avoids duplicated props.
- Tea uses the shelf, brew point, tray pickup and a route around the table. The bear carries the illustrated tray. A separate kettle turns about the handle with a ribbon to the cup. Both stations test swept staff clearance against furniture and cancel blocked jobs. Clearing uses the original seat ticket with a `#clear` suffix.
- The deck uses the same 16 arch segments as collision, with separate near/far rails, one abutment per bank and radius-aware limits. Opposing guests wait off the centerline. The onsen separates back stones, masked water and front rim, with contact rings at bathers and the left spout.
- Wind moves the subdivided canopies, grass and bamboo leaves. The noren is pinned at the top. The kitchen lamp, door and mill wheel use hinges. Stream glints move along arc length over a fixed bed. The falls use a separate flowing sheet, mist and splash particles. Frame animation is confined to animals.

### Automated checks

Godot 4.4.1 on Windows passed 33/33 `tests/test*.gd` suites with isolated user directories. A1 and Master Map still assert the production scene using the running SceneManager autoload. Capacity and deliberately corrupt-save tests produced their expected warnings.

- `tests/test_a1_slice_and_service.gd` recorded 20 crossings each way, zero drops or rail clips, 0.0000 m maximum foot error, 21.8 m of chef travel and 6.1 m of bear travel.
- `tests/test_a2_concept.gd` recorded 20 opposing pairs, 0.0000 m maximum foot error and 1.102 m minimum center separation headless. All 31 deck rays hit the deck within 2 mm. Tests cover both side openings, counter and tea table obstruction, one payout per finished order, cooking/pouring cancellation, queue recovery on seat two and cancellation during clearing. A save round trip restores the economy after spending one coin. Live orders across app restarts were not tested.
- Texture checks traversed the world, animation atlases, materials, particles, ten HUD pages and decor tab. No external PNG appeared in those checks. Run `Godot.exe --headless --fixed-fps 24 --script res://tests/test_a2_concept.gd` after import with an isolated APPDATA. For capture, set YUMORI_CAPTURE to an empty external directory, omit --headless and use `--rendering-method gl_compatibility --resolution 540x960 --disable-vsync`.

### Rendered review

[OpenGL video](a2/QA.mp4) runs 3 min 00.75 s at a fixed simulation rate of 24 fps, 540 ? 960, with 4,338 decoded frames. This scripted recording on an RTX 3050 Ti is not a performance measurement. The default scene also ran separately for 600 frames with normal spawning. The final extra tea collision checks and HUD lookup cleanup were tested after the recording.

| Time | Evidence |
|---|---|
| 0?4 s | [Empty world](a2/screenshots/empty.png), [portrait HUD](a2/screenshots/portrait.png), [bath and foot occlusion](a2/screenshots/bath.png) |
| 4?21 s | Gameplay zoom 11.2, [cooking](a2/screenshots/cook.png), [eating](a2/screenshots/eat.png), cleanup and [cancel](a2/screenshots/cancel_ramen.png) |
| 21?34 s | [Tray](a2/screenshots/tray.png), [pour](a2/screenshots/pour.png), [drink](a2/screenshots/drink.png), cleanup and [cancel](a2/screenshots/cancel_tea.png) |
| 34?37 s | Two payments raised coins from 500 to 545. [Spent one coin](a2/screenshots/before_reload.png), then [restored 545](a2/screenshots/reload.png) |
| 37 s to end | [Bridge](a2/screenshots/bridge.png) with 20 trips each way, opposing traffic in every pair, minimum center separation 1.101 m and maximum sampled foot error 0.0000 m |

The wider stream bends removed the visible fold below the bridge. The bear is partly hidden by the left post when returning to the shelf. The tea lanterns and bathhouse cloth are baked into the roofs. The bamboo spout has contact rings but lacks a separate falling stream. The outer terrain is sparse. Mobile touch and physical Android performance remain unverified.

### Art still needed and release boundary

[Coverage](a2/COVERAGE.csv) lists 512 dependency and supply records. The 255 missing rows include roles across the wider game. They are not a count of unique illustrations needed for this slice. Sizes for missing art are proposed production targets based on old canvases, the audit or the per-frame convention. Pivot UV is relative to each frame. Multiple paths in one cell are separated by a vertical bar.

- `integrated` means mapped in the review scene. `partial` describes an incomplete role. `available-unwired` marks possible matches pending placement or preview checks. `pack-only` records unused supplied variants. `legacy-only` marks resources outside this replacement. The shared theme supplies font and colors. Vertex weights replace the old wind mask.
- Supply `tea_roof_without_lanterns.png` 1024 ? 1024 (0.50, 0.88), `bathhouse_frame.png` 512 ? 512 (0.50, 0.94), `bath_spout_stream.png` 256 ? 256 (0.50, 0.04), `tea_table_clear.png` 512 ? 512 (0.50, 0.94) and `food_ramen_empty.png` 256 ? 256 (0.50, 0.55). Only the wood of the supplied service table is used at tea. The bowl shown for clearing still contains ramen.
- Walking sheets supply a held standing pose while dedicated idle, seat and directional poses are missing. Reception can bow but cannot hand over a painted ticket. Mill staff and ticket actions need `chr_otter_mill.png` and `chr_reception_ticket.png`, each 1024 ? 256 with four cells at (0.50, 0.94).
- A2 uses plain HUD surfaces and leaves missing illustration slots empty. Collection portraits, staff and status icons, nine-patches, decor previews/placement and 32 building milestone canvases remain incomplete. F5 Master Map, the A1 sample, the legacy worlds, their collection, decor and upgrade previews retain the original art. No scene switch or mixed release.

## Concept A2 Full Integration, World Completion & Runtime Fix — Completed (2026-12-17)

### Authoritative Production Promotion & F5 Startup (P0–P1)
- Audited all **132 / 132** Concept A2 PNGs in `Yumori_A2/Yumori_A2/assets/concept_a/` against `res://assets/concept_a/` (`0` missing files; documented in `docs/a2/ASSET_INVENTORY.md`).
- Validated all 95 `.gd` scripts and 39 `.tscn` scenes in Godot 4.4.1 GL Compatibility with zero startup-blocking errors.
- Promoted `res://scenes/a2/concept_a_slice.tscn` as `SceneManager.MAIN_SCENE_PATH` (`scripts/managers/scene_manager.gd`) while preserving `LEGACY_MASTER_WORLD_PATH = "res://scenes/master_world/master_onsen_world.tscn"` and `LEGACY_2D_MAIN_SCENE_PATH = "res://scenes/world/main.tscn"` for backward compatibility.
- Verified real windowed F5 boot (`Godot.exe --path D:\Project\yumori --rendering-method gl_compatibility --windowed`) launches through `scenes/boot/boot.tscn` directly into the completed Concept A2 production world with `exit 0` and zero stderr.

### Camera Footprint Clamping & World Boundaries (P2)
- Fixed `scripts/hybrid_3d/hybrid_camera_3d.gd` to compute exact 4-corner orthographic viewport ground-plane footprints (`get_visible_ground_corners()`, `get_ground_half_extents_for_size()`, `get_uv_half_extents_for_size()`) accounting for pitch (`-35.264°`), yaw (`+45°`), orthographic size, aspect ratio, and viewport resizing (`viewport.size_changed`).
- Added dynamic maximum orthographic size capping (`get_effective_max_ortho_size()`), dual clamping of both target and interpolated rig transforms against `rendered_world_bounds_xz` and isometric `rendered_world_bounds_uv`, and `raycast_ground()`.
- Expanded A2 terrain to `180m × 180m` seamless mirrored watercolor meadow + full valley forest framing (`U ∈ [-21, +21], V ∈ [-24, +27]`) and extended stream waypoints upstream/downstream so **zero terrain borders, floating island edges, or empty margins** can ever be exposed across portrait `720×1280`, mobile 20:9 (`540×1200`), or wide desktop 16:9 (`1280×720`) at any zoom or corner pan.

### Full Concept A2 Village, Continuous Animations, Gameplay & HUD (P3–P6)
- Integrated **132 / 132 (100%)** supplied Concept A2 PNGs into `scenes/a2/concept_a_slice.tscn`, `scripts/a2/concept_slice.gd`, `scripts/a2/concept_hud.gd`, and the walkable service stations:
  - Added **Ryokan Inn** (`village/ryokan`, swinging lantern, stone stairs), **Private Bamboo Bath** (`building/private_tub`, animated water surface, rising steam, bamboo fences, `noren_onsen`, towel/bucket/basket), **Fox Shrine & Vermilion Torii** (`village/shrine`, `village/torii` with dual pillar colliders, stone lanterns & stairs), **Koi Pond & Bench** (`village/koi_pond`, 2 smoothly swimming & turning `garden/koi`, `village/bench`), **South Entrance Gate** (`building/entry_frame` with dual pillar colliders, swaying `noren_sakura`/`noren_red`, `notice_board`, `stump`), **Autumn Maples** (`maple_trunk`, wind-swaying `maple_canopy`, falling `maple_leaf`), **Falling Sakura Petals** (`sakura_petal`), **Waterfall Mist** (`water/mist`), **Watermill Paddle Splash** (`water/foam`), **Floating Yuzu** (`garden/yuzu`), **Tea Wind Chime** (`garden/wind_chime`), **Ramen Kitchen Props** (`food_vegetables`, `food_noodles_raw`, `food_ladle`, `food_tray`), and full valley pine/bamboo/sakura/azalea/grass framing.
- Wired autonomous guest journey (`Arrival → Reception → Main Onsen / Private Bath → Walkable Ramen Kitchen / Walkable Tea Pavilion → Koi Pond / Shrine / Ryokan → Departure`) over expanded `[-28, +28]` baked NavMesh with real obstacle carving, `WorldSpatialAudio3D` (`setup(world: Node3D)`), `TutorialManager` camera focus, `AnimalCollectionManager` visit tracking, and `EconomyManager` deduplicated revenue payouts.
- Upgraded `scripts/a2/concept_hud.gd` with warm rounded watercolor `StyleBoxFlat` panels/pills, full Concept A2 icon/building/decor mapping, and cropped `AtlasTexture` animal portraits while maintaining 100% Concept A2 texture purity.

### Verification, Visual QA & Performance Telemetry (P7)
- **Automated Regression Suite:** **34 / 34 PASS (`FAIL=0`)**, including new `tests/test_a2_production_world.gd` (exhaustive 4-corner camera boundary verification across portrait `720×1280`, mobile 20:9 `540×1200`, desktop 16:9 `1280×720`, default/min/max zoom, and all 9 extreme pan targets), `tests/test_a2_concept.gd` (`40/40` bridge crossings, `0.0000 m` elevation error, `0` non-A2 texture leaks, save/load round trip), `tests/test_master_world.gd`, `tests/test_ui_integration.gd`, `tests/test_economy.gd`, and `tests/test_save_migration.gd`.
- **Real GPU OpenGL Compatibility Visual QA (`docs/a2/screenshots/01..13_*.png`):** Verified default portrait + HUD, Buildings & Collection modals, max zoom out (`25.35`), max zoom in (`7.5`), upper valley (Ryokan/Private Bath/Shrine), lower valley (Koi Pond/Swimming Koi/South Gate), all 4 corners (NW/NE/SW/SE), desktop 16:9 (`1280×720`, dynamically capped at `18.52`), and mobile 20:9 (`540×1200`).

## Concept A2 World Polish, Natural Water & Bridge Navigation Fix — Completed (2026-12-18)

### Targeted Fixes Implemented
- **Decluttered Perimeter Vegetation & Spacious Composition (`scenes/a2/concept_a_slice.tscn`, `scripts/a2/concept_slice.gd`):** Cut perimeter vegetation by >55% (Sakura `11 → 4`, Maples `5 → 2`, Bamboo `27 → 7`, Pines `20 → 6`, Grass tufts `44 → 18`), removing artificial border rows and replacing them with small asymmetrical landmark clusters and generous grassy negative space while keeping `HybridCamera3D` 4-corner footprint bounds 100% edge-safe across portrait, 20:9, and 16:9 (`xz_ok=true`, `uv_ok=true`).
- **Reception Visibility & Plaza Flow:** Repositioned `ReceptionBooth3D` into a wide open central-south forecourt (`U=-0.6, V=13.6`) with `EntranceGate_A2` set 6.0 m south (`U=-0.6, V=19.6`), giving unobstructed visibility of the Otter clerk and counter from the normal gameplay camera and clear walkway connections to Onsen, Ramen, Tea, and Koi Pond.
- **Bridge Navigation & Stuck-Animal Root Fixes (`scripts/living_artwork/animal_behavior_controller_3d.gd`, `scripts/master_world/master_bridge_3d.gd`, `scripts/hybrid_3d/hybrid_animal_3d.gd`):**
  - Fixed infinite yield deadlock in `concept_art = true` mode (yield timeout was unreachable after early `return false` while `_stuck_timer` reset every frame).
  - Prevented animals already on the bridge deck from freezing mid-span and ensured `_recover_from_stuck()` / non-moving state transitions release bridge leases and preserve bridge deck elevation.
  - Prevented animals exiting a bridge bank toward Ramen/Tea from falsely triggering `approaching_bridge` yield checks, and restricted single-file spacing checks strictly to peers currently on the bridge deck so waiting bank guests never mutually deadlock.
  - Widened baked bridge NavMesh corridor (`half_w = maxf(deck_width * 0.5, 0.95)`) for clean diagonal Recast connectivity while keeping `clamp_to_safe_corridor()` strictly inside visual railings, and enabled `ALPHA_CUT_DISCARD` depth writing on `concept_art` animals so translucent water never draws over sprites.
- **Private Bamboo Bath Water Container Fix (`shaders/master_world/concept_tub_water.gdshader`):** Replaced the clipped floating horizontal water quad on `PrivateBath_A2` with a composite interior water shader masked strictly to the measured inner rim opening of `private_tub.png`, keeping animated watercolor ripples below the upper rim and pixel-accurately occluded by the front wooden rim and staves.
- **Living Watercolor River Material (`shaders/master_world/concept_stream.gdshader`, `scripts/master_world/master_river_3d.gd`):** Replaced high-contrast ribbon streaks and hard alpha-scissor borders with calm multi-scale noise-warped watercolor flow, two counter-scaled low-contrast shimmer layers, shallow-bank to deeper-center mountain jade-teal grading, restrained shoreline eddy foam, and feathered translucent bank integration (`render_priority = -2`, `y = 0.025`, 10-subdivision spline).

### Verification, Before/After Visual Evidence & Telemetry
- **Automated Tests:** **34 / 34 PASS (`FAIL=0`)**, including upgraded `tests/test_a2_production_world.gd` (`BRIDGE_STRESS_4WAY crossed=4/4 max_elev_err=0.0000 max_rail_err=0.0000 yields=359`, `failures=0`), `tests/test_a2_concept.gd` (`40/40` opposing bridge crossings, `0.0000 m` height error, `0` non-A2 texture leaks), and real windowed F5 boot (`EXIT=0`, 0 stderr).
- **Before vs After GPU OpenGL Compatibility Telemetry (NVIDIA RTX 3050 Ti, `720×1280`):**
  - Before: `104 FPS`, `399` draw calls, `49,108` primitives, `45.21 MB` static RAM.
  - After: **`155 FPS` (+49%)**, **`321` draw calls (-20%)**, **`35,456` primitives (-28%)**, **`44.01 MB` static RAM**.
- **Matched Before/After & Bridge Motion Captures (`docs/a2/screenshots/before_after/`):** `before_01..06` vs `after_01..06` plus 3 sequential bridge traversal & river flow frames (`after_07_bridge_motion_t0.png` → `after_08_bridge_motion_t1.png` → `after_09_bridge_motion_t2.png`).
- **Remaining Limitations:** Physical Android device QA not executed on this desktop workstation; `ffmpeg` is not installed so runtime movement proof was captured as sequential rendered PNG frames rather than a newly encoded MP4; remaining 13 Concept A2 animal sheets and licensed audio files await external asset delivery.

## Concept A2 Major Gameplay, World Layout & Idle Tycoon Simulation Rework — Completed (2026-12-18)

### 1. Rebuilt Multi-Bridge Village Layout & 18 Multi-Instance Facilities (`scenes/a2/concept_a_slice.tscn`, `scripts/a2/concept_slice.gd`, `data/buildings.json`)
- **Spacious Two-Bridge Connected Valley:** Expanded seamless watercolor meadow to `220m × 220m` (`rendered_world_bounds_uv = Rect2(-22, -23, 44, 50)`, baked NavMesh `[-36, +36]`) with **two arched wooden bridges** (`Bridge_A1_Wood` and new `Bridge_East_Wood`) creating natural circular walking loops across the valley stream while preserving 100% Concept A2 art purity (`0` non-A2 textures leaked).
- **Unobstructed Reception Plaza with 3 Outgoing Routes:** Reception sits openly in the south-central forecourt with three wide branching walkways (West Commercial/Ramen, Center Main Bridge/Onsen, East Koi/Tea/East Bridge).
- **18 Independent Multi-Instance Facilities:** Upgraded `data/buildings.json` and `BuildingManager` to support 2–3 independent instances of every core service type (`reception` ×2, `public_onsen` ×2, `private_bath` ×3, `ramen` ×2, `tea` ×2, `souvenir` ×2, `massage` ×2, `inn` ×2, plus `watermill`). 8 starter instances begin `ACTIVE`; 10 expansion sites show Concept A2 garden plot markers and instantaneously build into full facilities with NavMesh rebaking on `BuildingManager.building_constructed`.

### 2. Navigation, Bridge Corner Fix, Velocity-Driven Locomotion & Coherent Guest Simulation (`scripts/living_artwork/animal_behavior_controller_3d.gd`, `scripts/systems/facility_registry_3d.gd`)
- **Root Cause & Fix for Bridge Stalls:** Identified and resolved the 45°-rotated Recast NavMesh corner trap on bridge spans (`map_get_closest_point` clamping diagonal voxel walls against `clamp_to_safe_corridor`); added clean bridge-centerline guidance across active bridge spans and tightened river exclusion margins (`1.20 m`) right up to bridge railings.
- **Zero Walk-in-Place Animation:** Implemented EMA velocity-driven locomotion animation (`WALK_ENTER_SPEED_MPS = 0.26`, `WALK_EXIT_SPEED_MPS = 0.12`) so waiting, yielding, or stationary guests cleanly hold `idle` instead of walking in place.
- **Zero Mid-Map Despawning:** Removed navigation-failure despawn from `_recover_from_stuck()`; guests only despawn upon physically reaching `exit_main`.
- **Central `FacilityRegistry3D` & Active Small Baths:** Atomic reservations (`SERVICE` / `QUEUE`), automatic queue promotion, invariant auditing (`validate_invariants()`), and utilization-balanced activity selection ensure all unlocked facilities—including active in-tub soaking inside all 3 Private Bamboo Baths—are continuously visited.

### 3. Cats & Soup-Inspired Idle Economy, Unlimited Instant Upgrades, Arbitrary-Scale `BigNumber` & Save v4
- **Arbitrary-Scale `BigNumber` (`scripts/core/big_number.gd`):** Normalized `(mantissa, exponent)` math beyond int64/float64 with NaN/Inf/negative sanitization, O(1) geometric series bulk cost & MAX affordability solvers, and pure algorithmic bijective base-26 alphabetical currency suffixes (`a..z`, `aa..az`, `ba..zz`, `aaa`, rollover normalization `1000z → 1aa`).
- **Decoupled Idle Production & Unlimited Instant Upgrades (`data/game_balance.json`, `scripts/systems/gameplay_balance.gd`, `scripts/managers/building_manager.gd`, `scripts/managers/economy_manager.gd`, `scripts/managers/offline_progress_manager.gd`, `scripts/managers/save_manager.gd`):**
  - Removed all building construction/upgrade wait timers and the Lv. 20 cap (`max_building_level = 0`, periodic `×2` milestone boost every 25 levels).
  - Added atomic `x1`, `x10`, `x100`, and `MAX` bulk upgrades (`upgrade_bulk()` + `get_bulk_upgrade_preview()`).
  - Added decoupled continuous passive idle income ticking (`0.5s` interval) independent of guest movement, `BigNumber` offline production calculations, and non-destructive **Save v4** migration (`v0/v1/v2/v3 → v4` preserving balances into `balances_bn` and auto-completing legacy v3 timers).
- **Idle Tycoon UI Rework & Dev `F3` Overlay (`scripts/systems/ui_integration_api.gd`, `yumori_ui/hud.gd`, `scripts/a2/concept_hud.gd`, `scripts/a2/world_debug_overlay_3d.gd`):**
  - Top HUD displays alphabetical Coins + live `+income/s` badge; Page 1 (`Công trình`) and new direct tap **Facility Inspection / Upgrade Card** feature `x1 | x10 | x100 | MAX` selectors, instant build/upgrade buttons (zero timer text), and post-upgrade `+income/s` previews.
  - Added dev-only `F3` `WorldDebugOverlay3D` showing live nav routes, bridge corridors, guest states/speeds/stuck counters, facility occupancy, and economy rate.

### 4. Verification, Stress Telemetry & Visual Evidence
- **Automated Verification Suite:** **36 / 36 PASS (`FAIL = 0`)**, including new `tests/test_big_number_and_idle_economy.gd` (BigNumber ops, `a..z..aa..az..ba..zz..aaa`, `1000z → 1aa` rollover, O(1) bulk math, levels `1..10,000+`, multi-instance independence, offline BigNumber, v3 → v4 migration) and `tests/test_simulation_stress.gd`:
  - Baseline (25s): `walk_in_place = 2060 frames (68%)`, `stuck_recoveries = 5`, `visits = { service_reception: 2 }`.
  - After rework (60s, 10 concurrent guests, `13,912` animal frames): **`walk_in_place = 0 (0.00%)`**, **`stuck_recoveries = 0`**, **`unexpected_despawns = 0`**, **`bridge_main = 8` + `bridge_east = 11` crossings**, **`completed_services = 11`**, **`private_bath_visits = 3`**, **all 10 unlocked facilities used**, `validate_invariants() == []`, `coins_delta = +9.22a`.
- **Real GPU OpenGL Compatibility QA (`docs/a2/screenshots/rework/01..09_*.png`) & Windowed F5 Boot:** Verified `F5` boot (`EXIT=0`, 0 stderr) and visually inspected portrait overview + HUD, East Bridge & Watermill, Reception 3-route courtyard, active capybara soaking in Private Bamboo Tub, Buildings bulk modal (`x1/x10/x100/MAX`), direct facility upgrade card, `F3` debug overlay, 4-frame sequential motion proof, and wide `1280×720` max-zoom bounds (`0` exposed borders).
- **Remaining Limitations:** Physical Android device touch/performance QA not executed on this desktop workstation; `ffmpeg` is not installed locally so runtime motion evidence was captured as sequential rendered PNG frames rather than MP4; remaining 13 Concept A2 animal sheets and licensed audio tracks remain external assets.

## Concept A2 Guest Distribution, Queue Management & Interaction Polish — Completed (2026-12-18)

### 1. Bridge Traffic vs Queue Separation & Perimeter Clearance (`scripts/master_world/master_bridge_3d.gd`, `scripts/a2/concept_slice.gd`)
- **Root Causes Identified:**
  1. `MainOnsen` queue slot 1 and approach slot 2 overlapped the west bridge-head of `Bridge_A1_Wood`, while `MasterRiver3D.get_water_exclusion_polygons()` opened a circular gap around the bridge center that let Recast route animals sideways directly through the bridge's front railing (`(3.135, 2.689) → (2.75, 2.0) → (0.5, 2.25)`), pinning guests against solid railing colliders.
  2. `MainOnsenPool3D`'s NavMesh carve radius (`0.34 * pool_width = 2.45 m`) barely grazed its `0.36 * pool_width = 2.59 m` `OnsenPerimeterCollision` cylinder, and several approach slots sat `< 3.0 m` from pool center, causing occasional long-run perimeter pinches at `(-5.98, 0.63)`.
- **Fixes:**
  - Added `MasterBridge3D.get_railing_nav_obstructions()` to carve explicit solid Recast NavMesh barriers along Rear (`-Z`) and Front (`+Z`) railings for both `Bridge_A1_Wood` and `Bridge_East_Wood`, forcing all traffic cleanly through the East/West bridge-heads.
  - Moved `MainOnsen` entrance (`U=-5.4, V=-0.4`), `main_onsen.entry_point`, all 4 approach slots, and 3 uniquely spaced waiting queue positions (`U=-6.4..-6.9, V=-0.4..-2.9`) onto the dedicated West-North terrace (`>= 3.4 m` from both pool center and bridge-head), and widened `MainOnsen` NavMesh carve radius to `0.39 * pool_width` (`2.81 m`).

### 2. Dynamic Capacity-Aware Guest Distribution & Utilization Monitor (`scripts/systems/facility_registry_3d.gd`, `scripts/a2/concept_slice.gd`, `scripts/a2/world_debug_overlay_3d.gd`)
- Upgraded `FacilityRegistry3D` with full per-facility telemetry (`unlocked`, `operational`, `staff_available`, `reachable`, `normalized_occupancy`, `estimated_wait_sec`, `recent_utilization`, `time_since_last_visit_sec`, `failed_reservations`, `nav_failures`, and `get_recent_selection_diagnostics()`).
- Replaced first-match / nearest-facility selection with normalized-occupancy + staleness + underutilization + reachability scoring (with gentle distance weighting, controlled randomness, and atomic reservation with next-best fallback), so Mountain Onsen no longer monopolizes bathers and Bamboo Tubs, secondary baths, and newly unlocked facilities receive regular visitors.
- Expanded dev-only `F3` `WorldDebugOverlay3D` (`540×520`) to display per-facility `occ/cap`, `res`, `q/qcap`, `vis`, `w`, `stale`, `stf`, `nf`, and live `RECENT SELECTIONS`.

### 3. Newly Unlocked Facility Activation & Staff Initialization (`scripts/a2/concept_slice.gd`)
- Upgraded `_build_reception_secondary()` (`reception_2`) from a static empty card to a full layered `ReceptionBooth3D` (`concept_art = true`) with an animated 4-frame bowing Otter clerk behind the counter and `ticket_issued` signal hook.
- Added Concept A2 staff actors (`tanuki`, `cat`, `bear`, `rabbit`) to staffed expansion facilities (`souvenir_shop`, `souvenir_shop_2`, `food_stall_2`, `tea_house_2`, `massage_house`, `massage_house_2`) and unified `_sync_facility_visual_and_registry()` so both live unlocks and loaded saves activate visuals, staff, slots, queues, navigation, economy, and registry atomically.

### 4. Visual Interaction & Environment Polish (`scripts/master_world/walkable_tea_pavilion_3d.gd`, `shaders/master_world/concept_tub_water.gdshader`, `shaders/master_world/concept_koi_pond.gdshader`, `scenes/a2/concept_a_slice.tscn`)
- **Riverside Tea Cushion Placement & Flicker Fix:** Pulled Seat 2 squarely onto the wooden pavilion deck (`z = 0.96`, inside the `z = +1.15` floor edge), laid both `TeaCushion_1/2` flat on the planks (`rotation.x = -PI/2`, `y = 0.065`), seated guests cleanly at `y = 0.095` with `contact_shadow` disabled while seated and restored on exit/cancel — eliminating both overhang and coplanar Z-fighting flicker.
- **Koi Pond Underwater Containment:** Measured the irregular interior water basin of `koi_pond.png`, constrained both swimming Koi strictly inside the 10-vertex `_KOI_WATER_POLY` below the water plane, and added `shaders/master_world/concept_koi_pond.gdshader` (`layer_mode = 0` pond base + ripples; `layer_mode = 1` lily pads, foreground shore rocks, and subtle translucent surface glaze drawn over the Koi).
- **Relocated Village Exit & Clear Fox Shrine:** Relocated `Exit_A1` (`exit_main`) to `(18.67, 0.0, 12.16)` (`U=4.6, V=21.8`) on an unobstructed South-East Departure Boulevard (removing the obstructing east fence beside `EntranceGate_A2`), and shifted `FoxShrine_A2` + NE bamboo clusters so shrine stairs and Torii are clear of the waterfall and foliage.
- **Bamboo Tub 3-Layer Immersion & Species Alignment:** Upgraded `shaders/master_world/concept_tub_water.gdshader` to 2 layers (`layer_mode = 0` back wall + animated interior water at `z = -0.16`; `layer_mode = 1` front cedar rim & staves at `z = +0.20`), placing bathers in between with species-aware `_TUB_SPECIES_OFFSETS` (`capybara`, `rabbit`, `otter`, `tanuki`, `shiba`, `cat`, `bear`) and gentle buoyancy bob.

### 5. Verification, Before-vs-After Utilization & Visual Evidence
- **Before vs After Utilization Comparison (12 Unlocked Facilities):**
  - **Before (`90f187b`, 60s baseline, 10–12 guests):** `completed = 4` (`visited = 3/12`: `reception=2, main_onsen=1, souvenir_shop=1`; **0 visits** to `private_bath/2/3`, `main_onsen_2`, `reception_2`, `food_stall`, `tea_house`, `guest_house`, `massage_house`), with `guest_3_rabbit` stuck 7× beside `Bridge_A1_Wood`.
  - **After — `LOW` (4 guests, 75s / 1800 frames):** `completed = 9`, `visited = 9/12`, `main_onsen = 1`, `bamboo_tubs = 2`, `wip = 0`, `bridge_q = 0`, `despawns = 0`.
  - **After — `NORMAL` (8 guests, 75s / 1800 frames):** `completed = 12`, `visited = 9/12`, `main_onsen = 2`, `bamboo_tubs = 2`, `wip = 0`, `bridge_q = 0`, `despawns = 0`.
  - **After — `HIGH` (14 guests, 75s / 1800 frames):** `completed = 16`, `visited = 10/12`, `main_onsen = 2`, `bamboo_tubs = 3` (all 3 tubs visited), `wip = 0`, `bridge_q = 0`, `despawns = 0`.
  - **After — `tests/test_guest_distribution_and_polish.gd` (12–14 guests, 75s / 1800 frames, `23,678` animal frames):** **`completed = 21`**, **`visited = 12/12` (100%)**, `main_onsen = 3`, `bamboo_tubs = 4`, `crossings = {main: 8, east: 2}`, `wip = 0 (0.00%)`, `bridge_q = 0`, `despawns = 0`.
- **Full Automated Regression Suite:** **37 / 37 PASS (`FAIL = 0`)** (`test_guest_distribution_and_polish.gd`, `test_a2_production_world.gd` 4-way bridge stress `4/4` `0.0000 m` elev/rail error, `test_a2_concept.gd` `0` non-A2 texture leaks, `test_simulation_stress.gd`, `test_big_number_and_idle_economy.gd`, plus all 32 manager/world/UI/save/audio/tutorial suites).
- **Windowed F5 Runtime Boot & Real GPU Visual QA (`docs/a2/screenshots/polish/01..08_*.png`):** F5 boot exited `0` with `0` stderr; inspected 10 GPU-rendered captures covering bridge & Onsen queue separation, 3 sequential zero-flicker Riverside Tea frames, underwater Koi containment, open South-East Exit Boulevard, immersed Capybara & Rabbit in Bamboo Tubs, Reception #2 with animated Otter clerk, clear Fox Shrine stairs, and live `F3` utilization diagnostics.
- **Remaining Limitations:** Physical Android device touch/performance QA not executed on this desktop workstation; `ffmpeg` is not installed locally so runtime motion verification used sequential rendered PNG frames instead of MP4; remaining 13 Concept A2 animal sheets and licensed audio tracks remain external assets.

## Concept A2 Facility Completion, Smart Quick Upgrade, Responsive UI & Dynamic Guest Turnover — Completed (2026-12-18)

### 1. Complete Facility Visuals & Variation (`scripts/a2/concept_slice.gd`, `data/buildings.json`)
- **Root Causes:** Secondary facilities (`food_stall_2`, `tea_house_2`) had only placed bare post-and-roof frames without floors, counters, or kitchen/tea interiors; `souvenir_shop` and `souvenir_shop_2` duplicated the generic reception desk; `massage_house_2` duplicated `massage_house`; and two foreground Sakura trees obstructed the SW shops and East Tea Pavilion.
- **Completed Using 100% Approved Concept A2 Assets (`res://assets/concept_a/`):**
  - **Riverside Ramen #2 (`food_stall_2`):** Full wooden floor deck (`ramen_floor`), shoji bowl-shelf back wall (`ramen_back_wall_shelves`), prep bench, stove hearth, counter with steaming ramen bowls & tray, 3 wooden stools, red noren, swinging lantern, and Cat Chef staff actor.
  - **Village Souvenirs #1 (`souvenir_shop`):** Distinct wooden boutique deck, twin stocked craft shelves (`building/shelves`) displaying baskets, yuzu, towels, and tea trays, shop counter, sakura noren, hanging lantern, and Tanuki shopkeeper.
  - **Shrine Charms #2 (`souvenir_shop_2`, new `_build_shrine_charms_shop`):** Dedicated Shrine Charm Pavilion combining ornate `village/shrine` sanctuary backdrop, wooden veranda deck, charm display shelves, ema wish-plaque board (`garden/notice_board`), crimson noren, stone lanterns, swaying wind chime, blessing counter, and Otter shrine attendant.
  - **Koi Garden Tea #2 (`tea_house_2`):** Raised wooden pavilion deck (`tea_pavilion_floor`), roof & posts, back tea shelf, brew table with hinged kettle & rising steam, guest low tea table with tray & full cup, two flat zero-flicker floor cushions (`y=0.065`), wind chime, stone lantern, and Bear tea server.
  - **Forest Spa #2 (`massage_house_2`):** Distinct timber spa lodge (`village/ryokan`) with bamboo privacy fences, indigo onsen noren, herbal steam, bucket/towels, flat wellness cushions, and Bear therapist (distinct from Zen Massage #1's bathhouse + Rabbit therapist).
  - Shifted obstructing SW/East Sakura trees cleanly clear of shops/Tea #2, tucked `creek_patch` into the waterfall plunge pool, and added a solid collider + `2.25 m` NavMesh carve to `water/falls_rocks_static`.

### 2. Representative Facility Icons & Bamboo Tub Alignment (`scripts/a2/concept_hud.gd`, `yumori_ui/hud.gd`, `scripts/a2/concept_slice.gd`)
- Audited all 18 facilities and replaced every unrelated prop icon (`building/basket` on Shrine Charms / Village Souvenirs, `garden/yuzu` on Zen Massage / Forest Spa, bare sticks on Ramen/Tea) with consistent `ConceptHUD._make_facility_thumb()` building thumbnails (`village/shrine` for Shrine Charms, `village/ryokan` + pine for Forest Spa, `village/bathhouse` + cushion for Zen Massage, `ramen_back_wall_shelves` + ramen bowl for Ramen Kitchens, `tea_pavilion_posts_roof` + tea tray for Tea Pavilions, `reception_roof` + `shelves` for Village Souvenirs).
- Fine-tuned Bamboo Tub `_TUB_SPECIES_OFFSETS` slightly upward (`+0.12..0.14 m` to `y = 0.82..0.92`, strictly between `TubBackAndWater z=-0.16` and `TubFrontRim z=+0.20`) across all 3 tubs and 7 species so heads and upper shoulders sit comfortably above the water while front cedar staves naturally occlude the lower body.

### 3. Persistent Smart Quick Upgrade Bar & Container-Based Responsive Modals (`scripts/managers/building_manager.gd`, `scripts/systems/ui_integration_api.gd`, `yumori_ui/hud.gd`, `scripts/a2/concept_hud.gd`)
- **Smart Quick Upgrade Engine (`BuildingManager.get_quick_upgrade_quote()`, `execute_quick_upgrade()`):**
  - Evaluates all unlocked, `ACTIVE`, income-generating facilities using exact `BigNumber` 1-level cost (deterministic tie-break: lowest 1-level `BigNumber` cost → lower level → stable order; never converts large currency to float).
  - Automatically picks the largest affordable bulk tier among **`x1000`, `x100`, `x10`, `x1`** via O(1) geometric series (`BigNumber`), or displays `x1` disabled when unaffordable.
  - Validates quote signature before executing (rejects & refreshes stale quotes instead of silently buying a different target), deducts the exact displayed `BigNumber` cost, immediately recalculates income & saves state, and rotates straight to the next cheapest facility.
  - Rendered persistently directly above the bottom navigation bar (`QuickUpgradeBar`, `y=994..1100`, `MOUSE_FILTER_STOP`) with thumbnail, name, `Lv. X → Lv. Y`, `+income/s`, and one-tap upgrade button while preserving full manual `x1 / x10 / x100 / MAX` upgrades.
- **Complete Modal Layout Redesign (All 10 Modals + Facility Detail Card):**
  - Replaced fragile manual pixel offsets with proper `MarginContainer → VBoxContainer → Header HBoxContainer (Title + dedicated ModalCloseButton) → Subtabs/Bulk HBoxContainer → ScrollContainer (SIZE_EXPAND_FILL) → VBoxContainer / GridContainer rows → optional Toast footer`, eliminating close-button overlaps, clipped rows, and wasted vertical whitespace across portrait `720×1280`, narrow mobile, tall mobile, and resized desktop viewports.

### 4. Relocated Village Exit, Immediate Despawn & Progression-Aware Guest Turnover (`scenes/a2/concept_a_slice.tscn`, `scripts/living_artwork/animal_behavior_controller_3d.gd`, `scripts/living_artwork/guest_spawner_3d.gd`, `scripts/a2/concept_slice.gd`)
- Relocated `Exit_A1` (`exit_main`) to the wide-open sunlit South-East Meadow Exit Plaza at `(15.56, 0.0, 9.90)` (`U=4.0, V=18.0`, `> 12 m` clear of waterfall rocks, framed by stepping stones & low stone lanterns) with wide sandy avenues directly from Reception & Koi Pond.
- Updated `LEAVING` arrival handling (`effective_arrival = 1.05 m`) so guests immediately complete their visit lifecycle, release all reservations/slots, remove themselves from active registries, and despawn cleanly without waiting or walking into scenery (`0` nav-failure despawns).
- Implemented `GuestSpawner3D.apply_progression_demand()` synced to facility unlocks, levels, capacity, staff ratio, and queue congestion (sub-linear `log(levels)` scaling capped at sustainable `dynamic_guest_hard_cap = 16`, staggered 5-lane entrance spawn offsets, and prompt replacement dispatch `0.65–1.65 s` after exits).

### 5. Verification, Before/After Screenshots & Regression Suite
- **Full Automated Regression Suite:** **38 / 38 PASS (`FAIL = 0`)**, including new `tests/test_quick_upgrade_and_completion.gd`:
  - Smart Quick Upgrade exact-cost check (`deducted == quoted`), tier selection (`x1 / x10 / x100 / x1000`), target rotation (`reception → tea_house`), stale-quote safety, and beyond-`z` scale (`1e100` coins → `tea_house` `x1000` to `Lv. 1001`, spent `20.58l`).
  - Demand scaling across progression tiers (`low=11 (2.87s) → med=16 (1.67s) → adv=16 (1.44s) <= cap 16`).
  - Turnover & utilization simulation (`TURNOVER_SIM departed=1 replaced=8 active=16/16 visits=25 distinct=15 unexpected_despawns=0`), plus `test_guest_distribution_and_polish.gd` (`completed=23, visited=12/12, wip=0, bridge_q=0, despawns=0`) and `test_ui_integration.gd` (`ALL CHECKS PASSED`).
- **Windowed F5 Runtime Boot:** Exited `0` with `0` stderr.
- **Matched Before/After GPU OpenGL Screenshots (`docs/a2/screenshots/polish2/`):** `before_01..04_*.png` vs `after_01..08_*.png` covering Smart Quick Upgrade bar, rebuilt container modals & corrected icons, completed Riverside Ramen #2 / Village Souvenirs #1 / Shrine Charms #2 / Koi Garden Tea #2 / Forest Spa #2, fine-tuned Bamboo Tub alignment, and open South-East Exit Plaza.
- **Remaining Limitations:** Physical Android device QA not executed on this desktop workstation; `ffmpeg` is not installed locally; remaining 13 Concept A2 animal sheets and licensed audio files await external delivery.

## Phase A7: Complete Guest Animation Integration & Quality Assurance (A7.1 → A7.7) — Completed (2026-12-18)

### 1. Asset Inventory, Technical & Visual QA (`docs/a7/ASSET_INVENTORY.md`, `docs/a7/COVERAGE.csv`, `docs/a7/ARTWORK_FIX_REQUESTS.md`)
- Audited all **20 official guest species × 10 required animations = 200 sprite sheets / 800 frames** (`1024×256` RGBA, 4 × `256×256`) in `assets/concept_a/animals/` (8 staff sheets preserved cleanly in separate namespace; 0 stray files; 0 duplicate SHA-256 sheets).
- Verified `chr_capybara_happy.png` is approved A1.1–A1.3-v2 (`SHA256 = 7a8da57017b1b1d228589ebea3b5da36ee527b9a25e34697e92fece2beef6a36`, clean 2 arms + 2 legs).
- Generated & visually inspected 5 full-roster contact sheets (`docs/a7/screenshots/contact_sheets/cs_01..05_*.png`).
- **A7.3 Technical Fix:** Fixed `assets/concept_a/animals/chr_deer_idle.png` frame 3 (removed 146 disconnected floating speck pixels and recentered `dx = -28 px`, cutting `cx_span` from `28.4 px` to `1.1 px`), re-imported cleanly, and verified `200/200 VALID`, `flagged = 0`. Logged 0 blocking art defects and 2 non-blocking LOW/INFO artist notes in `docs/a7/ARTWORK_FIX_REQUESTS.md`.

### 2. Unified Guest Animation Manifest & Shared Cache (`data/guest_animation_manifest.json`, `scripts/systems/guest_animation_manifest.gd`)
- Centralized all 20 species × 10 actions (paths, frame size, FPS, loop flags, pivot margin, scale, facing, baked ripple/shadow flags, per-species service anchors, and `ticket_handover_frame = 2`) into `data/guest_animation_manifest.json` + `GuestAnimationManifest`.
- Implemented static process-wide `Texture2D` & `SpriteFrames` caching so guests of the same species share a single `SpriteFrames` reference (`cached_sprite_frames = 20`, `cache_builds = 20`, `cache_hits = 76`, `+0.5 MB` RAM delta from 4 → 14 guests).
- Wired `HybridAnimal3D`, `GuestSpawner3D`, and `ConceptSlice` directly to `GuestAnimationManifest`; added `cancel_one_shot()` cleanup in `HybridAnimal3D._exit_tree()`.

### 3. Standalone Godot Animation Inspector (`tools/animation_inspector/animation_inspector.tscn`, `animation_inspector.gd`)
- Built an independent Godot 4 inspector scene with 20-species & 10-animation dropdowns, Play/Pause, Prev/Next Frame, Frame Index, Speed slider, Loop toggle, Zoom `+/-`, Pivot/BBox/Ground overlays, Light/Dark/Checkerboard background, Texture Path & Coverage status, **9 real Concept A2 Service Preview modes**, live calibration controls (Pos X/Y/Z, Scale, Pivot, Flip H, Depth Z, Occlusion), and `Export Calibration JSON`.

### 4. Complete Gameplay Integration & Despawn Safety (`scripts/a2/concept_slice.gd`, `scripts/master_world/main_onsen_pool_3d.gd`, `walkable_tea_pavilion_3d.gd`, `walkable_ramen_kitchen_3d.gd`)
- Wired Souvenir Shop (`souvenir_shop`, `souvenir_shop_2`) purchase completion to play `receive` (once) → `happy` (once) while keeping revenue strictly once on completion and safe on cancel/despawn.
- Fixed 3 mid-service guest-despawn freed-object bugs uncovered by A7.7 testing across `MainOnsenPool3D` (`_process` cast + tween callback `instance_from_id` + tween cleanup), `WalkableTeaPavilion3D`, and `WalkableRamenKitchen3D` → `0 B` stderr on mid-service despawn.

### 5. Verification, Benchmarks & Reports (`tests/test_a7_guest_animation_qa.gd`, `docs/a7/`)
- **Permanent A7 QA Suite (`tests/test_a7_guest_animation_qa.gd`):** **740 / 740 checks PASS (`0 B` stderr)** covering 20 species, 200 sheets, 800 frames, shared cache identity, Animation Inspector smoke + JSON export, all 18 facilities, Souvenir `receive→happy`, cancel/despawn safety, save/load & collection compatibility, and density benchmarks:
  - `LOW (4)`: `2.030 ms/frame`, `mem = 406.4→406.4 MB`, `wip = 0`, `inv_errs = 0`
  - `NORMAL (8)`: `2.796 ms/frame`, `mem = 406.6→406.6 MB`, `wip = 0`, `inv_errs = 0`
  - `HIGH (14)`: `4.160 ms/frame`, `mem = 406.8→406.9 MB`, `wip = 0`, `inv_errs = 0`
- **Full Regression Suite:** **41 / 41 PASS (`FAIL = 0`)** (`test_simulation_stress.gd`: `wip=0`, `despawns=0`; `test_guest_distribution_and_polish.gd`: `visited=12/12`, `wip=0`; `test_quick_upgrade_and_completion.gd`: `departed=5`, `distinct=16`, `despawns=0`; `verify_a2_balance.gd`: PASS).
- **Desktop GPU Visual QA (OpenGL 3.3.0 Compatibility):** Real 9:16 F5 GPU boot (`720×1280`, 180 frames) exited `0` with `0 B` stderr; inspected 6 live GPU captures (`docs/a7/screenshots/01..06_*.png`) across `1280×720` Inspector, `20:9` (`720×1600`), and `9:16` (`720×1280`).
- **Remaining Limitations:** Physical Android device QA not executed on this desktop workstation; licensed audio tracks still pending external delivery.

## Phase B1: Reception & Bath Attendant Staff Integration — Completed (2026-12-18)

### 1. Asset Verification & A7 Audit Reconciliation (`assets/concept_a/staff/`, `docs/b1/manifest.csv`, `docs/b1/B1_QA_REPORT.md`)
- Verified F5 boot path (`project.godot` → `scenes/boot/boot.tscn` → `SceneManager` → `scenes/a2/concept_a_slice.tscn`) while preserving all 200 guest sheets, `GuestAnimationManifest` + shared cache, Save v3, `BigNumber` economy/hearts, upgrades, and UI.
- Verified 6/6 SHA-256 hashes and visually inspected all 4 frames of each new B1 staff sheet in `assets/concept_a/staff/` (`chr_staff_otter_idle/handover`, `chr_staff_rabbit_idle/prepare/care/clean`).
- Reconciled the A7 inventory note: the 8 non-guest PNGs in `assets/concept_a/animals/` at `0553182` are actually `chr_bear_pour`, `chr_bear_serve`, `chr_cat_prep`, `chr_cat_serve`, `chr_cat_work`, `chr_reception_bow`, `chr_reception_walk`, and `chr_tanuki_soup`.

### 2. Reception Clerks & Bath Attendants (`scripts/master_world/reception_booth_3d.gd`, `scripts/a2/bath_attendant.gd`, `scripts/a2/concept_slice.gd`, `scripts/master_world/main_onsen_pool_3d.gd`, `scripts/living_artwork/animal_behavior_controller_3d.gd`)
- **Reception (`reception`, `reception_2`):** Both desks use the pink-kimono Otter clerk (`chr_reception_bow` + `chr_staff_otter_idle/handover`) with offset blink phases & periods, while preserving `staff_bear_reception` in `data/buildings.json`. Unified `reception_2` to 1 active service slot + queue promotion + busy-desk wait handling. Projected ticket grip along the `-35°` isometric view ray (`z = 0.66 > desk z = 0.60`) so the single ticket remains visible throughout `offer → transfer` for every species (including `ticket_handover_frame = 2` species such as Capybara) and hides strictly at `ticket_handover_frame` (`1` for Shiba/Bear, `2` for the other 18 species). Economy payout stays decoupled from `animation_finished`.
- **Bath Attendants (`main_onsen`, `main_onsen_2`, `private_bath`, `private_bath_2`, `private_bath_3`):** Added 5 visual-only teal-kimono Rabbit attendants under `built_vis` (empty `staff_id`, zero hire cost) driven strictly by real seat occupancy (`welcome` / `depart`): sequential `prepare → care` towel service for all occupants, `clean` only after the last bather leaves, immediate `clean → prepare` interrupt on new arrival, separated guest positions & proper waterline submersion (`y = -0.26`) at `main_onsen_2`, and fence/prop clearance at all 3 bamboo tubs.
- **Cancellation, Despawn & Redirect Safety:** Added `destination_commanded` signal cleanup plus `_cancel_post_service_handover()` so redirecting or despawning a guest before OR after `ticket_issued` cleanly cancels one-shots, hides stale counter tickets only for matching `visit_id`, releases bookings, and prevents duplicate rewards.

### 3. Verification, A/B Regression Investigation & GPU Visual QA (`tests/test_b1_staff.gd`, `docs/b1/B1_QA_REPORT.md`)
- **Regression Investigation (`test_guest_distribution_and_polish.gd`):** Ran isolated A/B batches (`--headless --fixed-fps 24`, isolated `APPDATA`): B1 passed **16 / 16** (`east` avg `5.13`, `visited = 12/12`, `wip = 0`, `bridge_q = 0`, `despawns = 0`), while clean `dev` (`0553182`) scored **9 / 10** with run `[7]` failing identically on `east = 1` (`east` avg `3.30`) — confirming pre-existing RNG tail variance rather than a B1 regression. Also verified `test_a2_production_world.gd` **6 / 6 PASS** (`4/4` bridge stress, `0.0000` err) and `test_simulation_stress.gd` **4 / 4 PASS** (`wip = 0`, `stuck = 0`, `despawns = 0`).
- **Full Regression Suite (`tests/*.gd`, isolated `APPDATA`, `--fixed-fps 24`):** **42 / 42 PASS (`FAIL = 0`)**, including `test_b1_staff.gd` (**225 checks PASS, 13 payments, `0 B` stderr**) and `test_a7_guest_animation_qa.gd` (**740 / 740 PASS, `0 B` stderr**).
- **Desktop GPU Visual QA (OpenGL 3.3.0 Compatibility):** Real F5 boot (`180` frames) and `test_b1_staff.gd` GPU captures (`35` PNGs each at `%TEMP%\yumori_b1\verify1280` and `verify1600`) passed with `EXIT = 0, 0 B stderr` at both `720×1280` and `720×1600`; visually verified all 7 stations across idle, busy, ticket handover, care, clean, and `main_onsen_2` waterline submersion.
- **Remaining Limitations:** Physical Android device QA not yet executed; licensed audio assets and Phases B2–B6 remain upcoming.

## Phases B2–B6: Resort Staff Animations Integration (Ramen, Tea, Massage/Ryokan, Souvenir/Shrine, Watermill) — Completed (2026-12-18)

### 1. Asset Verification & Dedicated Staff Registry (`assets/concept_a/staff/`, `scripts/systems/staff_animation_registry.gd`, `docs/b2_b6/COVERAGE_B2_B6.csv`)
- Verified 34/34 new PNGs (`136` frames, `1024×256` RGBA) from `Yumori-B2-B6/manifest.csv` and 7/7 existing entries (`6` reuse + `1` `reference_only`) from `REUSE.csv` against SHA-256 with `0` conflicts (preserved all 6 B1 sheets and all 200 A7 guest sheets).
- Built `StaffAnimationRegistry` (`8` roles, `40` actions, `160` frames, `8` shared cached `SpriteFrames`, `pivot = (128, 241)`, `blink_once` / `once` / `pingpong_once` / `while_active`) strictly separated from `GuestAnimationManifest`.

### 2. Full B2–B6 Runtime Wiring (`scripts/master_world/{staff_actor_3d,walkable_ramen_kitchen_3d,walkable_tea_pavilion_3d}.gd`, `scripts/a2/{facility_staff_actor_3d,concept_slice}.gd`)
- **B2 (`food_stall`, `food_stall_2` — `cat_ramen`):** Walkable `StaffActor3D` and secondary `FacilityStaffActor3D` resolve `walk`/`prep`/`work`/`serve`/`pass` (F3 bowl placement, no duplicate bowls)/`clear` (F1 bowl pickup)/`wipe` (blue cloth) with mid-cancel callback invalidation.
- **B3 (`tea_house`, `tea_house_2` — `bear_tea`):** `walk`/`brew`/`serve`/`pour` (empty paws + single hinged `tea_kettle_hinged` + aimed `tea_stream`; hides static brew kettle on `tea_house_2`, never uses `chr_bear_pour`)/`give` (F0–2 tabletop cup hidden, F3 placed)/`bow` (`pingpong_once` 7-frame)/`clear` (F0 hide).
- **B4 (`massage_house` `rabbit_spa`, `massage_house_2` `bear_spa`, `guest_house` 1–2 `rabbit_inn`):** Visit-bound `towel → massage → clean` (never massages empty space) and Ryokan `linen → bed → pillow` on open terrace clear of stairs and sleeping guests.
- **B5 (`souvenir_shop` `tanuki_shop`, `souvenir_shop_2` `otter_shrine`):** `wrap → give (F0–2 prop, F3 released) → bow` (`pingpong_once` for Tanuki, `once` for Otter); guest completion stops `receive` before `ticket_handover_frame` so yellow reception tickets never appear at souvenir/shrine counters.
- **B6 (`Buildings/Watermill_A1` — `otter_mill`):** Local visual-only maintenance schedule (`idle → inspect → repair → oil → idle`) on dry bank (`Vector3(0.72, 0.02, 0.56)`) clear of rotating `WatermillWheelHinge` and bridge rail, with zero economy/queue/service side effects.

### 3. Verification, GPU Visual QA & Regression (`tests/test_b2_b6_staff.gd`, `docs/b2_b6/B2_B6_QA_REPORT.md`)
- **Full Automated Regression (`tests/*.gd`, isolated `APPDATA`, `--fixed-fps 24`):** **43 / 43 PASS (`FAIL = 0`)**, including `test_b2_b6_staff.gd` (**288 checks PASS, 10 payments, 8 shared SpriteFrames builds, `0 B` stderr**), `test_b1_staff.gd` (**225 PASS, `0 B` stderr**), `test_a7_guest_animation_qa.gd` (**740/740 PASS, `0 B` stderr**), `test_a1_slice_and_service.gd` (**PASS, `0 B` stderr**), `test_quick_upgrade_and_completion.gd` (**PASS, `0 B` stderr**), and `verify_a2_balance.gd` (**PASS, `0 B` stderr**).
- **Desktop GPU Visual QA (OpenGL 3.3.0 Compatibility, `720×1280` & `720×1600`):** Real F5 boot (`180` frames) and `test_b2_b6_staff.gd` GPU captures (`38` PNGs each at `%TEMP%\yumori_b2_b6\gpu1280` and `gpu1600`) passed with `EXIT = 0, 0 B stderr`; visually inspected and refined Ryokan stairs clearance, `massage_house_2` roof clearance, and Watermill dry-bank placement.
- **Remaining Limitations:** Physical Android device QA not yet executed; Phase B7, C1–C6, and D remain unstarted.

## Phases C1–C6 Props Integration & Core Fixes (Locomotion, Hold-to-Upgrade, Private Tub Centering) — Completed (2026-12-18)

### 1. Fix 1 — Genuine Step-Based Locomotion (`hybrid_animal_3d.gd`, `animal_behavior_controller_3d.gd`, `staff_actor_3d.gd`, `facility_staff_actor_3d.gd`, `main_onsen_pool_3d.gd`, `walkable_ramen_kitchen_3d.gd`, `walkable_tea_pavilion_3d.gd`, `concept_slice.gd`)
- Removed all CSS-like position tweens (`_tween_guest_position`, `_guest_bath_tweens`, `FacilityStaffActor3D._pos_tween`, `MainOnsenPool3D` `0.38s` tween), arrival snaps, and `exit_pos` teleports across both primary and secondary facilities.
- Enforced a single locomotion owner per actor with delta-speed-limited steps and stride-coupled walk frame advancement (`begin_walk_step` / `advance_walk_stride` / `plant_feet_idle`), entering walk pose before horizontal displacement and never snapping the final residual distance.
- Replaced horizontal bath entry/exit gliding with step-to-entry + vertical-only lower/raise + step-out; kept stationary staff roles without walk sheets (`rabbit_spa`, `bear_spa`, `rabbit_inn`, `tanuki_shop`, `otter_shrine`, `otter_mill`, `bath_attendant`) strictly planted on their feet with no guest-sprite substitution (missing walk sheet specs documented in `docs/c/C1_C6_AND_FIXES_QA_REPORT.md`).

### 2. Fix 2 — Press-and-Hold Continuous Upgrade Controller (`yumori_ui/hud.gd`, `tests/test_hold_upgrade_ui.gd`)
- Added a centralized HUD-level press-and-hold controller (`350 ms` initial delay, `140 ms → 80 ms` smooth ramp over 8 steps) wired strictly to `QuickUpgradeButton`, `BuildingActionBtn_*` (`building_upgrade_bulk` only), `FacilityCardUpgradeButton`, and `StaffUpgradeBtn_*`.
- Preserved exact `+1` single tap, zero post-release extra click, drag-to-scroll cancel (`> 14 px`), multi-touch / emulated mouse / focus-loss / pause / page-switch / target-switch / lag-spike burst guards, suppressed repeat SFX/toast spam, and survived `render()` container redraws without breaking hold continuity.
- Never repeats on batch toggles (`x1/x10/x100/x1000/MAX`), unlock/build actions, reward claims, tabs, close, or fold controls; zero economy/price/save changes (`diff_ratio = 0.000000`).

### 3. Fix 3 — Private Bamboo Tub Visible-Water Centering (`private_tub_water_geometry.gd`, `private_tub_water_debug_overlay.gd`, `concept_slice.gd`)
- Replaced the legacy hardcoded `+ Vector3(0, 0.24, -0.10)` offset with a shared ellipse/rim geometry helper matching `shaders/master_world/concept_tub_water.gdshader` bit-for-bit.
- Computes the exact empty-tub visible water centroid (`opening ∩ water − projected front cedar rim`) under live `Camera3D` projection (cached, zero GPU readback) and aligns each species' measured 4-frame bath waterline anchor to that centroid with per-frame pose drift compensation (`main_onsen` untouched).
- Verified **960 / 960** combinations (`20` species × `3` tubs × `4` frames × `720×1280` & `720×1600` × gameplay & overview zoom): `max_dx = 0.000%`, `max_dy = 0.003%` (requirement `≤ 5%`). Added toggleable `F8` debug overlay (`PrivateTubWaterDebugOverlay`).

### 4. Integration C1–C6 — 36 Static Hand-Painted Props (`assets/concept_a/props/`, `scripts/a2/concept_props_catalog.gd`, `docs/c/COVERAGE.csv`, `docs/c/C1_C6_AND_FIXES_QA_REPORT.md`)
- Verified SHA-256 of all **36 / 36** PNGs (`512×512` RGBA8, `hframes = 1`, pivot `(256, 480)`) from `Yumori-C1-C6-v2/manifest.csv` (`0` conflicts) and imported cleanly into `res://assets/concept_a/props/`.
- Integrated all 6 sets with visual-only nodes (no collision from sprite bounds), zero prop duplication, and strict handover/clear/cancel/load cleanup:
  - **C1 (Onsen & Reception):** `prop_onsen_ticket` replacing procedural ticket rect (preserving B1 single-ticket timing), counter `prop_onsen_seal` + `prop_onsen_locker_key`, and bathhouse/onsen/private-tub props (`bucket`, `ladle`, `towel_fold`, `soap`, `yuzu_basket`, `milk_bottle`, `mirror_comb`, `slippers`).
  - **C2 (Ramen):** `prop_ramen_half` / `prop_ramen_empty` (uniform `0.44m` width, no double bowl), `prop_ramen_clear_tray`, `prop_ramen_condiments`, `prop_ramen_chopsticks`, `prop_ramen_spoon` across `food_stall` & `food_stall_2`.
  - **C3 (Tea House):** `prop_tea_canister`, `prop_tea_scoop`, `prop_tea_whisk` & `prop_tea_matcha` (hidden during `brew`), and paired `prop_tea_wagashi` / `prop_tea_sweets_plate` across `tea_house` & `tea_house_2`.
  - **C4 (Massage & Ryokan):** `prop_spa_mat`, `prop_spa_bolster`, `prop_spa_oil` on `massage_house` 1–2; `prop_spa_futon`, `prop_spa_pillow`, `prop_spa_quilt` coordinated with `rabbit_inn` on `guest_house` 1–2 (preserving `ServiceProp` tea tray).
  - **C5 (Souvenir & Shrine):** `prop_shop_box`, release-only `prop_shop_furoshiki` (visible strictly at `give` F3), `prop_shop_bag` on `souvenir_shop`; `prop_shop_display` (replacing old tea tray), `prop_shop_ema`, release-only `prop_shop_omamori` (strictly at `give` F3) on `souvenir_shop_2`.
  - **C6 (Watermill):** All 6 dry-bank decorative props (`prop_mill_mallet` hides during `repair`, `prop_mill_oiler` hides during `oil`; zero economy/service impact).

### 5. Verification & GPU Visual QA (`tests/test_locomotion_and_tub_centering.gd`, `tests/test_hold_upgrade_ui.gd`, `tests/test_c1_c6_props.gd`, `docs/c/C1_C6_AND_FIXES_QA_REPORT.md`)
- **Automated Test Suites (`--headless --fixed-fps 24`, isolated `APPDATA`):** **15 / 15 PASS (`FAIL = 0`)**, including `test_locomotion_and_tub_centering.gd` (`960/960` tub checks), `test_hold_upgrade_ui.gd` (`26/26` checks), `test_c1_c6_props.gd` (`27/27` checks, `36/36` active props), `test_b1_staff.gd` (`225`), `test_b2_b6_staff.gd` (`289`), `test_a7_guest_animation_qa.gd` (`740/740`), `test_a1_slice_and_service.gd`, `test_a2_concept.gd`, `test_a2_production_world.gd`, `test_guest_distribution_and_polish.gd`, `test_quick_upgrade_and_completion.gd`, `test_big_number_and_idle_economy.gd`, `verify_a2_balance.gd`, `test_ui_integration.gd`, and `test_save_migration.gd`.
- **Desktop GPU Visual QA (NVIDIA RTX 3050 Ti, OpenGL 3.3.0 Compatibility):** Inspected 10 live renders at `720×1280` & `720×1600` (saved outside repo in `%TEMP%\yumori_c1_c6\`) and refined Ramen bowl placement, Tea canister clearance, Watermill dry-bank spacing, and Ryokan `rabbit_inn` stairs clearance.
- **Status & Remaining Limitations:** **Phase B7** and **Phase D** are **NOT started** and remain pending. Physical Android device touch/performance QA was NOT run on this desktop workstation.

## Phases B7.1 + B7.2 & HUD Heart/Reward Polish — Completed (2026-12-18)

### 1. Asset Import & B7.1 Staff Walk Animations (`assets/concept_a/staff/`, `assets/concept_a/ui/heart.png`, `staff_animation_registry.gd`, `bath_attendant.gd`, `facility_staff_actor_3d.gd`)
- Verified SHA-256 of all **8 / 8 PNGs** from `Yumori-B7-HUD/manifest.csv` (`0` conflicts) and imported cleanly into `res://assets/concept_a/`.
- Registered `"walk"` (`1024×256`, 4×`256×256`, pivot `(128, 241)`, `5 fps`, cozy `78312bf` stride pace) for all 6 previously stationary B2–B6 roles (`rabbit_spa`, `bear_spa`, `rabbit_inn`, `tanuki_shop`, `otter_shrine`, `otter_mill`) in `StaffAnimationRegistry`, and wired `chr_staff_rabbit_walk.png` into B1 `BathAttendant` (strictly separate from guest `chr_rabbit_walk.png` and A7 cache).

### 2. B7.2 Service-Route Synchronization (`concept_slice.gd`, `facility_staff_actor_3d.gd`, `bath_attendant.gd`)
- Wired genuine physical walk → work → clear/return routes for `bath_attendant` (dry-bank approach), `massage_house` 1–2 (`rabbit_spa` / `bear_spa`), `guest_house` 1–2 (`rabbit_inn`), `souvenir_shop` 1–2 (`tanuki_shop` / `otter_shrine`, preserving strict C5 `give` F3 release), and `watermill` (`otter_mill`, dry-bank maintenance with zero economy impact), with mid-walk cancel callback invalidation and walk-home recovery.

### 3. HUD Top-Bar Hearts & Icon-Only Floating Service Rewards (`yumori_ui/hud.gd`, `scripts/a2/concept_hud.gd`, `scripts/systems/ui_integration_api.gd`, `scripts/a2/concept_slice.gd`)
- Promoted Hearts to the main top HUD bar as 3 equal top-level pills (**Coins, Gems, Hearts**), always visible including `0`, live-updated via `EconomyManager.get_balance_formatted("hearts")`, using `res://assets/concept_a/ui/heart.png` (fixing `heart`/`ui_heart` mapping and replacing the glyph badge), and removed the duplicate small heart pill.
- Replaced `Label3D` `"+... xu"` / `"+... tim"` service rewards in `_show_guest_rewards()` with a non-blocking 2-row icon+number floating overlay (`ui/coin.png` + `+coins`, `ui/heart.png` + `+hearts`), zero `"xu"`/`"tim"`/emoji/glyphs, auto-freed on finish.
- **Targeted Verification (`tests/test_b7_and_hud.gd`):** PASS (`0` fails, `0 B` stderr) covering all 7 walk strips, walk→serve→return & mid-walk cancel, HUD 3-pill rects at `720×1280` & `720×1600` (`0` & long numbers), and floating icon reward validation. Physical Android QA and Phase D remain pending.

## Phase D2.6 — Original Audio Integration (Godot 4.4.1) — Completed (2026-12-18)

- **Controlled Import (`assets/audio/`, `data/audio_catalog.json`):** Verified SHA-256 of all **34 / 34** assets (`11` Ogg Vorbis loops with `loop=true` + `23` WAV PCM one-shots with `loop=false`, `0` conflicts) from `Yumori-D2-Audio/manifest.csv`. Preserved all `21` existing catalog IDs and registered `13` new IDs under `gameplay` (`step_wood_01..03`, `step_stone_01..03`, `step_grass_01..03`, `sfx_tea_pour`, `sfx_bath_splash`, `sfx_massage_cloth`, `sfx_hearts_earn`).
- **Music & Spatial Ambience (`scripts/managers/audio_manager.gd`, `scripts/master_world/world_spatial_audio_3d.gd`):**
  - Anchored all 8 spatial emitters to real A2 scene nodes (`0` `Vector3.ZERO` fallbacks), enabled continuous Ogg looping, enforced `max_concurrent_sources = 4` strictly during transitions with `1.0 m` hysteresis and `220 ms` fade releasing evicted slots first, and preserved `1.5 s` day/night crossfade without restarting on `0.35 s` phase polls. `menu` (`bgm_menu_cozy.ogg`) is imported & cataloged but currently unused (no standalone menu screen).
- **One-Shot SFX & UI Audio (`animal_behavior_controller_3d.gd`, `walkable_tea_pavilion_3d.gd`, `main_onsen_pool_3d.gd`, `concept_slice.gd`, `yumori_ui/hud.gd`):**
  - Wired surface-aware footsteps (`wood`/`stone`/`grass` from real bridges/decks/paths/terrain, ground-contact frames `F0`/`F2` strictly while XZ moves, `260 ms` per-actor & `85 ms` global cooldown, max 2 closest actors, non-repeating `01..03`).
  - Wired `sfx_tea_pour` on OFF→ON kettle pour, `sfx_bath_splash` on actual water entry (`MainOnsenPool3D`, private tubs, `main_onsen_2`), `sfx_massage_cloth` on massage `towel` step (deduped per visit and cleared on exit/cancel), `sfx_hearts_earn` staggered `~100 ms` after coins on positive `service_paid_at`, idempotent `bind_gameplay_signals()`, and hold-to-upgrade audio (single tap → `sfx_upgrade`, hold repeat → soft `ui_click` `-5 dB` throttled `250 ms`, zero sound on release/out-of-coins/cancel/error).
- **Targeted Verification:** Verified headless in Godot 4.4.1 (`0` missing stems, `11/11` Ogg loop, `23/23` WAV no-loop, real A2 anchors, `<= 4` active spatial voices across day/night switch, service SFX & dedupe, footsteps & cooldown, hold-upgrade & mute, and zero duplicate signals on reload). Physical Android device audio QA has not been run yet.

## Phase D2.7 — Fine Volume Controls, Quiet Mode & Per-Sound Toggles — Completed (2026-12-18)

- **Settings & Persistence (`scripts/managers/audio_manager.gd`, `scripts/managers/settings_manager.gd`, `scripts/managers/save_manager.gd`, `scripts/managers/game_manager.gd`):**
  - Separated `Master`, `Music`, `Ambience`, `SFX`, and `UI` volumes (`set_sfx_volume` no longer overwrites `UI`; added `master_volume` & `ui_volume` with `preview_bus_volume` / `commit_bus_volume`).
  - Consolidated audio volumes, mutes, `sound_toggles`, `quiet_mode_active`, and `quiet_mode_backup` into a single canonical save location (`settings.audio`), preserving legacy saves (`bgm_volume` alias, missing `ui_volume` inheriting saved `sfx_volume`, new toggles defaulting ON, never resetting missing buses to 100%).
- **Per-Sound Gating, 600 ms Reward Coalescing & Spatial Filtering (`audio_manager.gd`, `world_spatial_audio_3d.gd`):**
  - Added shared declarative `SOUND_TOGGLE_DEFS` (19 toggles in 4 groups: `Thưởng`, `Hoạt động`, `Giao diện`, `Thiên nhiên và công trình`) gating `_play_catalog_sfx`, world/service/footstep SFX, and `hold_upgrade` separately from normal `ui_click`.
  - Added generation-tagged soft-fade stop when turning a toggle OFF, `REWARD_COALESCE_MS = 600` separately for coins/hearts, immediate hearts playback when coins are disabled, and timer invalidation when hearts are disabled mid-stagger.
  - Filtered disabled emitters immediately in `WorldSpatialAudio3D._refresh_active_voices` with fade-out slot release and `<= 4` concurrent cap without restarting music.
- **Settings Page 7 UI (`yumori_ui/hud.gd`):**
  - Built unified warm paper audio frame with `Tắt tất cả` + `Yên tĩnh` (with backup/restore & manual-edit exit semantics), 5 Yumori-themed `0..100` (`step = 1`) sliders with `−`/`+` buttons (`>= 48` UI units, live bus update, debounced/drag-end/close/background commit, zero HUD rebuild or click spam), and collapsible `Âm thanh nâng cao` preserving open state & scroll.
- **Targeted Verification:** Verified headless in Godot 4.4.1 (`verify_d2_7_audio_settings.gd` + `tests/test_ui_integration.gd`). Physical Android device audio/touch QA has not been run yet.

## Phase D3.2–D3.6 — A2 Economy Balance, Expansion Gating & Offline Progression — Completed (2026-12-18)

- **Save Preservation & Rule-Set Versioning (`data/d3_balance_override.json`, `save_manager.gd`, `game_manager.gd`, `gameplay_balance.gd`):**
  - Separated `meta.balance_version` (`"D3-v1"` for new saves, `"legacy"` for pre-D3 saves without the key) from `save_version`. Applied active balance overrides across `EconomyManager`, `BuildingManager`, `ResortProgressionManager`, `StaffManager`, and `OfflineProgressManager` before state load/offline/HUD without mutating shared caches or altering legacy high-level saves.
- **D3.2 Buildings & Formulas (`building_data.gd`, `building_manager.gd`, `economy_manager.gd`):**
  - Merged D3 facility fields (`base_income_per_sec`, `base_revenue`, `construction_cost`, `upgrade_base_cost`, `income_growth = 1.0721523584`, `cost_growth = 1.14`, `unlock_resort_level`, `required_guests_served`, `required_zone`) per `building_id` while leaving `watermill` untouched as a non-revenue landmark. Starting 7 facilities yield `89.5 xu/s`; all 17 revenue facilities at L1/staff L1 yield `787.5 xu/s`.
- **D3.3 Staff & Hearts (`staff_manager.gd`, `economy_manager.gd`, `yumori_ui/hud.gd`):**
  - Applied D3 staff table (`45 * 1.21^(L-1)` hearts, 19 upgrades = `7,800` hearts, `2.5%/lvl` up to `47.5%`, `speed_bonus = 0.0`, real `BigNumber` balance check on spend) and capped `satisfaction_for` variable coin term at `0.5` via `BigNumber` comparison (`<= 2.5` hearts/visit). Marked `watermill` staff clearly as non-revenue on Page 2.
- **D3.4 Offline (`offline_progress_manager.gd`):**
  - Applied D3 offline config (`min = 60 s`, `max = 28,800 s`, `25%` efficiency), persisted unclaimed `pending_summary` across reload, guarded `evaluate_offline_progress` against wiping pending rewards, required `ad_reward_confirmed` for 2x, and validated credit before marking claimed.
- **D3.5 Zone/Branch Gating & HUD (`building_manager.gd`, `resort_progression_manager.gd`, `ui_integration_api.gd`, `yumori_ui/hud.gd`):**
  - Default-unlocked `zone_east` in D3, applied `zone_northwest` (Lv3, 52 served, 5,500 xu) and `zone_northeast` (Lv12, 710 served, 75,000 xu) without blocking starter `private_bath`/`watermill`, enforced level/served/zone/coins in `can_construct` & `start_construction`, surfaced Vietnamese blocker reasons + direct `"Khu vực"` / `"Tới trang Mở khu"` links to Page 9.
- **D3.6 Verification:**
  - Targeted unit/boundary suite (`verify_d3_balance.gd`): **47 / 47 PASS (`fails=0`)** across pricing (`450`, x10 `8701.783`, L100 `193.5m`, L1000 `317.1e57`), MAX boundary, offline (`59s=0`, `60s=1342.5`, `1h=80550`, `8h/12h=644400`), staff `7800` hearts & `2.5` hearts cap, gating boundaries, `787.5 xu/s`, and legacy save preservation.
  - 180 s A2 headless telemetry (`--fixed-fps 10`, D3-v1): `33` visits served, `Lv.4`, `5,310` guest coins, `16,163` passive coins, `21,883.5` total coins, `34.67` hearts, `massage_house` ready at `110.6 s`; logged `5` stuck recoveries including `2` `no_progress` near `(-6.31, 0, 0.50)` / `(-6.19, 0, 0.50)` for future pathing polish. Physical Android QA has not been run yet.

## Phase D4.1–D4.6 — Navigation Corner Fix, HUD Partial Updates & Audio Teardown — Completed (2026-12-18)

- **D4.1–D4.2 Navigation & Bridge Optimization (`animal_behavior_controller_3d.gd`, `guest_spawner_3d.gd`, `concept_slice.gd`):**
  - Switched `path_desired_distance` dynamically to `0.56` on normal walking (`_active_bridge == null and not _yielding_for_bridge`) and `1.15` when crossing/yielding on a bridge (assigned only on state change; `path_height_offset = 0.0`, `target_desired_distance`, and `arrival_distance` unchanged). Prevented bridge-yield timeout from walking head-on into occupied oncoming traffic.
  - Replaced hot-path `get_nodes_in_group("master_bridges_3d")` lookups in `_check_bridge_traffic_permission` and `_sample_walkable_elevation` with a per-world cached bridge provider from `GuestSpawner3D` (instance-scoped, zero static retention across reloads).
- **D4.3 HUD Lazy View-Models & In-Place Patching (`yumori_ui/hud.gd`):**
  - Fetched modal view-models (`buildings_vm`, `profile_data`, `staff_vm`, `collection_vm`, `quests_vm`, `offline_vm`, `zones_vm`, `settings_vm`, `tutorial_vm`) lazily only for the active page; `_render_facility_card` reads fresh `get_building_details(id)`.
  - Split numeric signals (`currency_changed`, `currency_bn_changed`, `statistics_changed`, `total_income_changed`, `resort_exp_changed`, `resort_level_up`) from structural signals, patching top-bar pills, EXP fill, income/s, offline dot, and Page 1 button text/reasons in-place without tearing down `canvas`.
- **D4.4–D4.5 Audio Teardown & `.gdignore` (`world_spatial_audio_3d.gd`, `audio_manager.gd`, `Yumori-D3.2-D3.6/.gdignore`):**
  - Added guarded `teardown()` / `_exit_tree()` in `WorldSpatialAudio3D` (kills fade tweens, stops & clears `AudioStreamPlayer3D` streams, disconnects `sound_toggle_changed`, calls `AudioManager.cleanup_world_sfx()`).
  - Separated `cleanup_world_sfx()` (world unload: cancels pending `0.10 s` hearts timer & clears SFX while keeping music/settings) from `shutdown_all_audio()` (app exit: stops music decks, UI/SFX pools, kills tweens, clears stream cache).
  - Added `Yumori-D3.2-D3.6/.gdignore` (verified zero runtime references; `data/d3_balance_override.json` unaffected) and re-imported via Godot 4.4.1 headless.
- **D4.6 Before/After Verification (`--fixed-fps 30`, 120 s per seed, isolated temp saves):**
  - **Seed 41:** `stuck_total 17 → 7` (`no_progress 13 → 4`, `0` riverbank `(-6.25, 0, 0.50)` stalls), `visits 44 → 46`, `departures 5 → 8`, `inv_viol = 0`; HUD refresh closed `p50 26.36 → 1.02 ms` (`p95 30.51 → 1.28 ms`), Page 1 `p50 52.03 → 8.41 ms` (`p95 58.75 → 11.63 ms`).
  - **Seed 73:** `stuck_total 17 → 3` (`no_progress 14 → 2`, `0` riverbank `(-6.25, 0, 0.50)` stalls), `visits 47 → 48`, `departures 7 → 9`, `inv_viol = 0`; HUD refresh closed `p50 24.28 → 0.50 ms` (`p95 27.03 → 0.69 ms`), Page 1 `p50 52.74 → 4.54 ms` (`p95 55.63 → 4.98 ms`).
  - **Functional & Teardown (`verify_d4_functional.gd`):** **12 / 12 PASS**, exit retained resources reduced from `14 → 2`. Remaining isolated `no_progress` near East bridge approach `(-0.45, 0, -4.75)` and `(4.81, 0, -9.01)` logged for future polish. GPU rendering & physical Android FPS remain pending D5.

## Phase D4.7 — Audio Slider Drag Preservation, Fair Bridge Queue & Shutdown Verification — Completed (2026-12-18)

- **1. Audio Slider Drag Preservation (`yumori_ui/hud.gd`):**
  - Guarded `refresh()` on Page 7 while `_slider_dragging.values().has(true)`: updates only top-bar HUD values via `_patch_top_bar_in_place()`, sets `_deferred_refresh_after_drag = true` (preserving structural dirty state), and returns before `render()`. Numeric-only ticks on Page 7 also patch the top bar in-place without rebuilding sliders or losing scroll/focus.
  - Cleared `_slider_dragging.erase(key)` on `drag_ended` (flushing deferred refresh once all sliders release) and cleared `_slider_dragging` BEFORE the early return in `_flush_pending_volume_commits()` (including focus-out, pause, page switch, and `WM_CLOSE_REQUEST`).
- **2. Fair Bridge Queue, Progress Tracking & Corner Recovery (`master_bridge_3d.gd`, `animal_behavior_controller_3d.gd`):**
  - Added per-bridge FIFO `_wait_queue` using simulation-time staleness (`_sim_time_sec`) and explicit `cancel_wait()` on grant/leave/dir-change/cancel/despawn/unload, preventing newer same-direction arrivals from cutting ahead of older opposite-direction waiters, with offset wait slots on the bank.
  - Added `report_crosser_progress()` (`+0.20 m` forward step along bridge local X × dir) and `has_recent_crossing_progress(2.0)` shared with waiters so valid bridge waits (bounded to `18 s`) do not falsely trigger `bridge_congestion` or `state_timeout`, while mid-bridge active crossers are never cut mid-deck.
  - Added gentle riverbank corner recovery (`i > 1`, `0.055 < d_xz < 0.85`, `0.5 s` slow-progress threshold, `1.8 s` cooldown, canceled on target/path change or bridge entry).
- **3. App Exit & Audio Shutdown Verification (`hud.gd`, `audio_manager.gd`, `world_spatial_audio_3d.gd`):**
  - Verified `AudioManager.shutdown_all_audio()` runs only on app close (`WM_CLOSE_REQUEST`, `PREDELETE`, `_exit_tree`), never on pause/scene-switch/background/Back; added `WM_CLOSE_REQUEST` slider flush in `hud.gd`.
- **4. Targeted Verification (`--fixed-fps 30`, isolated saves):**
  - **Unit Suite (`verify_d4_7_units.gd`):** **38 / 38 PASS (`fails=0`)** — all 5 sliders kept exact `instance_id` across 35 frames under `schedule_refresh(true)` then committed `38%`, mid-drag close at `44%` flushed & cleared flags, tap-without-change + focus-out cleared drag flag, ±1% UI/SFX independence & save/load, fair bridge A/B/C + B-cancel ghost-ticket check, and world unload→reload keeping day music.
  - **2 × 120 s Benchmarks (vs `0cee9ce` baseline):**
    - **Seed 41:** `total 6 → 3` (`bridge_cong 2 → 0`, `no_prog 2 → 2`, `timeout 2 → 1`), `pay 43 → 44`, `dep 7 → 8`, `inv = 0`, `max_sp = 4`, `max_wait (+1/-1) = (6.20 s, 10.37 s)`, `end_wait = 0`.
    - **Seed 73:** `total 8 → 4` (`bridge_cong 3 → 0`, `no_prog 4 → 3`, `timeout 1 → 1`), `pay 45 → 43`, `dep 6 → 6`, `inv = 0`, `max_sp = 4`, `max_wait (+1/-1) = (8.03 s, 11.07 s)`, `end_wait = 2`.
  - Remaining isolated `no_progress` near `(4.81, 0, -9.01)` and `(-1.0, 0, 3.2)` noted for future nav polish. Physical Android touch/audio QA remains pending D5.

## Phase D5.1 — Android Test Build & Export Setup — Completed (2026-12-18)

- **Environment Setup:** Verified Godot `4.4.1.stable.official.49a5bc7b6`, Android SDK (`C:/Users/duong/AppData/Local/Android/Sdk`, `build-tools 36.0.0`, `platform-tools/adb.exe`, `platforms/android-37.0`), Android Studio JBR (`C:/Program Files/Android/Android Studio/jbr`, OpenJDK `25.0.4.1`; system Java unchanged), generated standard debug keystore (`~/.android/debug.keystore`), configured `editor_settings-4.4.tres`, and installed official Godot `4.4.1.stable` Android debug export template (`android_debug.apk` + `version.txt`).
- **Export Preset & Git Safety (`export_presets.cfg`, `.gitignore`):**
  - Created `"Android Debug"` preset (`com.yumori.resort.debug`, `Yumori Debug`, `0.1.0` / `versionCode 1`, `arm64-v8a`, non-Gradle APK, zero extra permissions, zero credentials/personal paths).
  - Configured `include_filter` (`data/*.json, yumori_resort/*.json`) and `exclude_filter` excluding dev folders (`docs/`, `tests/`, `tools/`, `artwork_3d/`, `Yumori_A1/`, `Yumori-*`, demo/preview files, archives/docs).
  - Updated `.gitignore` to allow tracking root `export_presets.cfg` while ignoring `export_credentials.cfg`, `.godot/`, `builds/`, `*.apk`, `*.aab`, `*.keystore`, `*.jks`.
- **APK Export & Verification (`builds/android/Yumori-D5.1-debug.apk` — PASS):**
  - Exported cleanly via Godot 4.4.1 headless CLI (`191.59 MB`, `200,897,419` bytes, `0` export/import/parse errors).
  - Verified with `aapt2 dump badging` (`com.yumori.resort.debug`, `0.1.0` / `1`, `minSdk 21`, `targetSdk 34`, `arm64-v8a`) and `apksigner verify` (v1/v2/v3 PASS, `CN=Android Debug`).
  - Verified APK contents (`2,190` entries): `17/17` `data/*.json` (including `d3_balance_override.json`, `audio_catalog.json`, `guest_animation_manifest.json`), `yumori_resort/catalog.json`, `34/34` audio imports, `19` shaders, `default_bus_layout.tres.remap`, `boot.tscn.remap`, `concept_a_slice.tscn.remap`, `0` case mismatches across `788` `res://` paths, and `0` dev/pack leaks.
- **Status:** Physical Android device installation and on-device testing have NOT been executed yet (pending D5.2).

## Phase D5.2 — Android Emulator Testing (`Medium_Phone_API_37.0`, `x86_64`) — Completed (2026-12-18)

- **Environment & Acceleration:** Verified `emulator -accel-check` → `WHPX(10.0.26300)` usable; booted existing AVD `Medium_Phone_API_37.0` (`emulator-5554`, `1080×2400`, `420 dpi`) with `-gpu host` (OpenGL ES 3.1 on host NVIDIA GPU; note default SwiftShader fell back to `GL_MAX_FRAGMENT_UNIFORM_VECTORS = 261` and failed GLES3 shader linking).
- **Export / Install / Launch:**
  - **Export (`Android Emulator Debug` → `builds/android/Yumori-D5.2-emulator.apk`):** **PASS** (`194.29 MB`, `x86_64`, `com.yumori.resort.debug`, `apksigner` v2 PASS; `"Android Debug"` ARM64 preset untouched).
  - **Install (`adb -s emulator-5554 install -r`):** **PASS** (`Success`).
  - **Launch (`com.yumori.resort.debug/com.godot.game.GodotApp`):** **PASS** (`OnGodotMainLoopStarted`, GL Compatibility / OpenGL ES 3.1, `AudioSystem` / `libOpenSLES` initialized, `0` crash / missing-resource / shader / GDScript errors).
- **Smoke Test Checklist (Emulator, no save cheating):**
  - Portrait display (`1080×2400`): **PASS**
  - World, Concept A2 artwork, and animals visible: **PASS**
  - Guests spawning and moving (reception, baths, bridge, entrance): **PASS**
  - HUD clear of Android status/navigation system bars: **PASS**
  - Open/close main menus (`Xây dựng`, `Đội ngũ`, `Cài đặt` via modal `×`): **PASS**
  - Drag volume slider (`Nhạc nền` `100%` → `50%`): **PASS**
  - Hold Quick Upgrade (`South Reception #1` `Lv. 1 → Lv. 4`, `+89.5/s → +90.3/s`, `Cấp 4 → Cấp 5`): **PASS**
  - Home → Resume (same PID `4288` retained cleanly): **PASS**
  - Close (`am force-stop`) → Relaunch (new PID `5252`): **PASS** (`Cấp 5`, `South Reception #1 Lv. 4`, coins/hearts persisted).
- **Android / Logcat Findings:**
  - Pressing Android hardware/system `KEYCODE_BACK` while a modal is open exits the app because Godot Android defaults `quit_on_go_back = true` (logs `ERROR: Condition "!is_inside_tree()" is true` during shutdown); closing modals via the UI `×` button works cleanly.
  - One benign startup notice on cold launch: `WARNING: Failed to load cached shader, recompiling.` (expected on fresh shader cache).
  - Physical Android device testing (ARM64 `Yumori-D5.1-debug.apk`) has **NOT** been executed yet.

## Phase D5.2.1 — Responsive HUD & Android Safe Area — Completed (2026-12-18)

- **Root Cause Fixed (`yumori_ui/hud.gd`, `scripts/a2/concept_hud.gd`):**
  - Replaced the 16:9-centered `canvas` scaling in `fit()` with a true responsive virtual canvas (`canvas.size = usable_rect.size / ui_scale`, `canvas.position = usable_rect.position`, uniform width-referenced scale bounded on short/wide screens).
  - Split the HUD into 6 independent `Control` groups (`TopHUDGroup`, `RightActionsGroup`, `BottomNavGroup`, `QuickUpgradeGroup`, `TutorialBannerGroup`, `ModalLayerGroup`) positioned in-place by `_apply_responsive_layout()` on viewport/safe-area changes and Android resume (`NOTIFICATION_APPLICATION_RESUMED` / `NOTIFICATION_APPLICATION_FOCUS_IN`) without rebuilding HUD nodes or breaking active slider drags / hold-to-upgrade.
  - Anchored Top HUD (`12` logical px top padding) and Right-side actions to the top/right of the usable safe area; anchored Bottom Nav (`14` logical px bottom padding), Quick Upgrade Bar + Toggle (`12` logical px above Bottom Nav), and Tutorial Banner dynamically to the bottom of the usable safe area.
  - Centered modals (`ModalRoot`) and bounded `FacilityCardRoot` within the usable safe area with full-viewport backdrop shading covering outside safe insets as well.
  - Converted `DisplayServer.get_display_safe_area()` via `Rect2i(win_pos, win_size).intersection(safe)` scaled into logical viewport coordinates to avoid double-counting system insets when the OS window already excludes bars.
- **Verification:**
  - **Godot Headless Multi-Aspect Suite:** **14 / 14 PASS (`fails=0`)** across `720×1280 (16:9)`, `1080×2160 (18:9)`, `1080×2340 (19.5:9)`, `1080×2400 (20:9)`, `1080×2520 (21:9)`, `1080×2400 Immersive`, 6 modal pages (`1, 2, 3, 4, 6, 7`), `FacilityCardRoot`, and in-place `fit()` preserving active `Slider_music_volume` `instance_id`.
  - **Android Emulator Live Test (`Medium_Phone_API_37.0`, `1080×2400`):** Re-exported `builds/android/Yumori-D5.2-emulator.apk` (`194.29 MB`, `EXIT 0`), installed via `adb install -r` (`Success`), and visually verified:
    - Real Android Logcat: `vp=(720.0, 1600.0)`, `win=[0, 0, 1080, 2400]`, `safe=[0, 0, 1080, 2400]` (Godot immersive fullscreen hides status/nav bars on this AVD), `usable=[0, 0, 720, 1600]`.
    - Top HUD and Bottom Nav sit cleanly at top/bottom edges with no 16:9 center-gap; Quick Upgrade hold (`+120/s → +122/s`), Settings slider drag (`50% → 81%`), and Building modal (`Công trình`) all verified with accurate hitboxes and zero clipping.

## Phase D6 — Android Launcher Icon V2 & Branded Boot Splash — Completed (2026-12-18)

- **Source Verification & Asset Generation (`res://assets/branding/`):**
  - Verified both original PNGs in Downloads (`Yumori Capybara Onsen Logo.png`: `1536×1024`, `2,854,970` bytes, genuine transparent RGBA with clean alpha on both `#FFF4DD` and `#1C1410`; `Sunny kawaii capybara yuzu onsen.png`: `1254×1254`, `2,262,152` bytes, opaque full-bleed V2 icon). Originals kept untouched outside runtime assets.
  - Exported `res://assets/branding/yumori_icon.png` (`512×512`, PNG RGBA8 sRGB, `462.4 KB` < `1024 KB`, full background, no rounded corners/shadow, Lanczos downscale).
  - Exported `res://assets/branding/yumori_boot_splash.png` (`1200×800` exact 3:2 transparent RGBA8 with Lanczos-scaled `936×624` logo centered at `78%` width so Godot `fullsize=true` renders cleanly at `78%` safe width across 720p/1080p/1440p portrait screens with ample notch/camera clearance).
- **Configuration (`project.godot`, `export_presets.cfg`):**
  - Configured `config/icon="res://assets/branding/yumori_icon.png"` (kept `res://icon.svg` intact) and Godot Boot Splash (`bg_color=#FFF4DD`, `show_image=true`, `fullsize=true`, `use_filter=true`, `image="res://assets/branding/yumori_boot_splash.png"`), preserving `scripts/core/boot.gd` (`GameManager.initialize_app()` + `SceneManager.change_scene_deferred`) with zero extra splash scene or artificial delay.
  - Configured `launcher_icons/main_192x192="res://assets/branding/yumori_icon.png"` in both `"Android Debug"` (`arm64-v8a`) and `"Android Emulator Debug"` (`x86_64`); kept adaptive foreground/background/monochrome empty (`""`) per D6 rules; excluded untracked root original PNGs from APK packaging.
- **Emulator & `aapt2` Verification (`Medium_Phone_API_37.0`, `x86_64`):**
  - Exported `builds/android/Yumori-D5.2-emulator.apk` (`197.82 MB`, `EXIT 0`), verified `aapt2 dump badging` (`com.yumori.resort.debug`, `x86_64`, `application-icon` mipmaps packaged), installed with `adb -s emulator-5554 install -r` (`Success`), and verified cold launch (`PID 5196`) from branded `#FFF4DD` Boot Splash straight into the live responsive world with `0` GDScript/shader/resource errors and intact save data.
  - **Known Non-Blocking Notes:**
    - `aapt2` emits Godot 4.4.1's standard prebuilt-template warning `warn: resource com.godot.game:mipmap/themed_icon for config 'anydpi-v26' is a file reference to 'res/mipmap-anydpi-v26/themed_icon.xml' but no such path exists.` because `adaptive_monochrome_432x432` is intentionally unset.
    - On Android's circular adaptive launcher mask, the capybara's eyes, cheeks, and laughing mouth are crisp and clear, while the top of the yuzu leaf and left waving paw are slightly cropped by the circular mask because V2 is a flat full-bleed square image. A separate 2-layer adaptive icon (`adaptive_foreground_432x432` transparent PNG with mascot inside the `264 px` center circle + `adaptive_background_432x432` water layer) is recommended for final Play Store polish.

## Phase D5.4.2 — Tiệm Tạp Hóa Tanuki (Shop UI & Artwork Integration) — Completed (2026-12-18)

- **Artwork Import & Typed Registry (`res://assets/shop/`, `scripts/systems/shop_asset_registry.gd`):**
  - Copied all `25` alpha PNGs from `Yumori-D5.4.2-Shop/assets/shop/` into `res://assets/shop/` and imported cleanly via Godot 4.4.1 (`25/25` `.import` generated; excluded untracked root `Yumori-D5.4.2-Shop/*` in `export_presets.cfg`; zero preview/prompt/ZIP files in `res://`).
  - Added typed `ShopAssetRegistry` preloading all `25` textures directly in GDScript (no runtime dependency on external JSON paths inside APK); kept `ticket_heart_6h` strictly as a reserve asset excluded from the sellable ticket catalog.
- **Decoupled ViewModel & Preview-Debug Guard (`scripts/systems/shop_view_model.gd`):**
  - Separated UI presentation data from future purchase/claim/ticket/ad backend logic (`D5.4.3–D5.4.5`).
  - When `ShopManager` backend is absent, Shop entry is visible only in debug/demo builds (`preview_mode = true`), all unhooked actions are `disabled` with `"Sắp có"`, no red dot is shown without real free gifts, and no fake rewards, ads, D3 changes, or save schema changes occur.
  - Gold ticket estimates use `EconomyManager.get_income_per_second_bn().mul_float(seconds).format()` via `BigNumber`; heart tickets display duration only (never estimating hearts from coin income/balance).
- **HUD Entry & 4-Tab Modal (`yumori_ui/hud.gd`):**
  - Added `shop_bag` as the 4th button in `RightActionsGroup` using the existing HUD circular button skin and dynamic vertical spacing so all 4 buttons stay clear of Top HUD, Tutorial Banner, Quick Upgrade Bar, notch, and Bottom Nav.
  - Added Page `10` (`Tiệm Tạp Hóa Tanuki`) with `merchant_tanuki` on the left of the header, title plank, `×` close button on the right, live top currency bar visible above (no duplicate currency HUD), 4 fixed tabs (`Quà tặng`, `Vé`, `Ưu đãi`, `Túi đồ`) with jade/teal active accent and independent per-tab scroll preservation, horizontal item cards (`100–112` art on left, Vietnamese labels in center, action button on right wrapping on narrow widths), `action_video` exclusively on voluntary ad rows, `cooldown_clock` only when real cooldown `> 0`, and empty inventory state with `shop_stall`, Vietnamese message, and active button to switch to tab `Vé`.
  - Updated `_sync_android_back_behavior()` (`set_quit_on_go_back(not is_popup_open())`) so Android Back closes any open modal first instead of exiting the app.
- **Verification:**
  - **Godot Headless Suite (`verify_d542_shop.gd`):** **PASS (`fails=0`)** — `25/25` textures loaded, `ticket_heart_6h` excluded (`count=7`), `BigNumber` 6h estimate (`2.5e18/s → '54sx xu'`), 4 right-side buttons non-overlapping at `720×1280` and `720×1600 (20:9)`, all 4 tabs, per-tab scroll preservation (`120`), empty inventory `shop_stall` + button, and `NOTIFICATION_WM_GO_BACK_REQUEST` closing modal first.
  - **x86_64 APK Export & Packaging (`builds/android/Yumori-D5.2-emulator.apk`):** **PASS** (`201.35 MB`, `EXIT 0`, `25/25` `assets/shop/*.import` packaged, `0` leaks from `Yumori-D5.4.2-Shop/`).
  - **Live Emulator Run:** **NOT TESTED** (no active emulator attached in `adb devices` at verification time).

## Phase D5.4.1 — Tutorial Fix & Onboarding Polish — Completed (2026-12-18)

- **Root Causes Fixed:**
  1. **Step 2 (`CAMERA_PAN_ZOOM`) soft-lock:** `scripts/a2/concept_slice.gd` (`_on_camera_interacted`) called non-existent `TutorialManager.notify_camera_interacted()` while `TutorialManager.notify_event()` waited for `"camera_moved"` or `"camera_zoomed"`; meanwhile `scripts/hybrid_3d/hybrid_camera_3d.gd` only emitted `camera_interacted("pan")` and never emitted `"zoom"` for pinch or mouse wheel.
     - Fixed `HybridCamera3D` to emit `camera_interacted("pan")` strictly from real user 1-finger touch drag / mouse drag (`from_user_input=true`, never from programmatic pan/auto-focus) and `camera_interacted("zoom")` strictly from real 2-finger pinch (`|curr_dist - prev_dist| >= 2.0`) or mouse wheel up/down.
     - Fixed `concept_slice.gd` `_on_camera_interacted(kind)` to route `"pan"` → `notify_event("camera_moved")` and `"zoom"` → `notify_event("camera_zoomed")` (single pan OR single zoom completes Step 2 without double-advancing).
  2. **Camera focus signal mismatch:** `TutorialManager.tutorial_focus_requested` emitted 1 argument (`target_key`) while `concept_slice.gd` `_on_tutorial_focus_requested(target_key, instant)` required 2 arguments. Fixed default parameter `instant: bool = false` so `"reception"` and `"main_onsen"` focus smoothly without runtime errors.
  3. **Onsen event match & 10-second anti-soft-lock fallback (`tutorial_manager.gd`, `ui_integration_api.gd`, `hud.gd`):**
     - Accepted both `"service_main_onsen"` and `"main_onsen*"` service IDs for `onsen_used`.
     - Added `STEP_FALLBACK_DELAY_SEC = 10.0`, `tutorial_step_fallback_ready` signal, and `skip_current_step()` so after 10s on any uncompleted action step, the banner reveals `"Qua bước này"` (skips ONLY the current step, never the entire tutorial, never fakes gameplay/coins/upgrades), while keeping `"Bỏ qua"` separate.
     - Polished tutorial banner UX: `"Bước X / 9"` + warm progress bar, Android touch-native copy for Step 2, non-blocking golden highlight ring + gentle bouncing `▼` arrow (`MOUSE_FILTER_IGNORE`, tween bound to `arrow_pill` so freeing on modal switch emits zero warnings), aligned inside `BottomNavGroup` for responsive layouts.
- **Verification:**
  - **Godot Headless Isolated Suite (`verify_d541_tutorial.gd`):** **19 / 19 PASS (`fails=0`, `0` runtime/tween errors)** — programmatic focus/zoom/pan emits `0` interaction events; mouse wheel, 2-finger pinch, and 1-finger drag emit exact `"zoom"`/`"pan"`; pan-only and zoom-only each complete Step 2 once; full 10-step flow reaches `COMPLETED` without skip; `reception` & `main_onsen` focus signals succeed; isolated save/load restores mid-tutorial (Step 5) and preserves `completed`/`skipped`; 10s fallback unlocks `"Qua bước này"` and skips only 1 step; opening/closing Tanuki Shop during active tutorial succeeds cleanly.
  - **x86_64 APK Export (`builds/android/Yumori-D5.2-emulator.apk`):** **PASS (`EXIT 0`)**.
  - **Live Emulator Run:** **NOT TESTED** (`adb install -r` hit host ADB `tcp:5037` socket contention `connect error for write: closed`).

## Phase D5.4.3 — Shop Backend & Ticket Inventory — Completed (2026-12-18)

- **Data-Driven Catalog (`data/shop_catalog.json`):**
  - Defined all 7 sellable tickets (`ticket_gold_15m=5`, `1h=15`, `3h=40`, `6h=70`; `ticket_heart_15m=8`, `1h=25`, `3h=60` gems) with duration, resource type, icon ID, and `sellable` flag; kept `ticket_heart_6h` as `sellable=false, reserve=true`.
  - Stored configurable `heart_rate_config` (`rolling_window_sec=300`, `min_effective_window_sec=120`, `min_samples_for_full_live=5`, fallback facility/staff weights, `min_hearts_per_sec=0.02`, `max_hearts_per_sec_multiplier_over_fallback=4.0`) and quantity limits (`max_purchase_quantity=999`, `max_inventory_stack=99999`).
- **ShopManager Backend (`scripts/managers/shop_manager.gd`, `project.godot`, `game_manager.gd`, `save_manager.gd`, `economy_manager.gd`):**
  - Added typed `EconomyManager.service_hearts_earned(service_id, hearts_bn, visit_id)` signal emitted strictly on valid guest service completion (never parses formatted strings, never counts shop/quest/ads/ticket hearts).
  - Implemented `ShopManager` autoload with separated catalog, atomic purchase (`purchase_ticket`), stacked inventory + future `grant_ticket(ticket_id, quantity, source, tx_id)` API, live BigNumber reward calculation (`calculate_ticket_reward_bn`), atomic use (`use_ticket`), transaction-ID / re-entrancy guards, and save/load compatibility (`state.shop`; old saves initialize empty inventory without affecting currency/buildings/tutorial).
  - Gold ticket reward: `EconomyManager.get_income_per_second_bn() × duration_seconds × quantity` (100% duration, evaluated live at use time, refuses to consume if base income is 0).
  - Heart ticket reward: 5-minute active-foreground rolling average from `service_hearts_earned` BigNumber samples blended smoothly during warm-up with a facility/staff-based fallback (never converts gold income to hearts; pauses clock while backgrounded; caps burst spikes at `4×` fallback).
- **Shop UI Wiring (`scripts/systems/shop_view_model.gd`, `yumori_ui/hud.gd`):**
  - Enabled `Vé` and `Túi đồ` tabs via `ShopManager` while keeping `Quà tặng` and `Ưu đãi` disabled (`"Sắp có"`).
  - Added A2-styled Buy Confirmation Popup (`- / +`, `x1 / x5 / x10 / Tối đa`, unit price, owned, current gems, total cost, remaining gems or shortfall warning), Use Confirmation Popup (`- / +`, `x1 / x5 / x10 / Tất cả`, live total reward preview), and Reward Feedback Popup (`reward_gold` / `reward_hearts` + 5 lightweight fly-to-HUD icons respecting `reduced_motion` + existing audio SFX).
- **Verification:**
  - **Godot Headless Isolated Suite (`verify_d543_shop_backend.gd`):** **17 / 17 PASS (`fails=0`, `0` script/runtime errors)** — all 7 tickets purchased (`-223` gems), `ticket_heart_6h` rejected, insufficient gems guarded, bulk buy `x15` no auto-use, use `x1/x5/x10/all` + over-use rejected, live post-upgrade gold ticket recalculation (`322.2k → 327.6k`), huge BigNumber (`21.6sp`), heart rolling average unaffected by ticket use & paused in background, duplicate `tx_id` blocked, save/load & legacy save compatibility, responsive Buy/Use/Reward popups at `720×1280` & `720×1600`, and Tutorial D5.4.1 intact.
  - **Android Emulator / Physical Device Live Run:** **NOT TESTED** in this pass.

## Phase D5.4.3.1 — Shop UI Polish — Completed (2026-12-18)

- **ShopViewModel Metadata (`scripts/systems/shop_view_model.gd`):**
  - Added typed `tx_kind` (`"ad"`, `"gem_buy"`, `"free"`, `"use"`, `"coming_soon"`), `resource_type` (`"coins"`, `"hearts"`, `"gems"`, `"buff"`), direct catalog `price_gems`, live `can_afford`, `coming_soon`, and `quantity` so HUD never parses prices or colors from display strings.
- **Shop Item Card & Transaction Button Polish (`yumori_ui/hud.gd`):**
  - **Advertisement Play Button:** Replaced rectangular ad button with a pure circular `TextureButton` (`88×88`) using `res://assets/shop/action_video.png` directly (zero rectangular background/border/text, never stretched on narrow screens; dimmed & disabled when unhooked with `"Sắp có"` badge inside the content column).
  - **Gem Purchase Button:** Cozy A2 rounded pill (`164×82`, warm brown border, subtle shadow) showing `"Mua"` + `price_gems` (`22px`) + real top-HUD `gem` icon (`32×32`, zero emoji, zero `"đá quý"` text). Insufficient gems keeps full price & icon with coral-red price (`#c93b3b`) on softly dimmed pill while still allowing Buy Popup inspection (where confirm is disabled & shortfall is shown).
  - **Cooldown, Offers & Inventory:** Cooldown renders `cooldown_clock.png` + remaining time without extra rectangular frames; Offers auto-select transaction button type or show compact `"Sắp có"` badge; Inventory displays `×N` badge at the bottom-right corner of the `110×110` artwork + jade/teal `"Sử dụng"` pill without gem icon.
  - **Card Polish & Interactions:** Removed nested redundant borders, color-coded values by resource (gold-brown coins, rose-red hearts, purple gems), added unified `0.09s` press scale tween bound to each button (zero layout shift, respects `reduced_motion`, UI click SFX), and preserved scroll position across balance refreshes via `_shop_afford_cache`.
- **Verification:**
  - **Godot Headless Suite (`verify_d5431_shop_ui.gd`):** **15 / 15 PASS (`fails=0`)** across `720×1280`, `720×1600`, and `Narrow 420×900` covering all 4 tabs, square `88×88` circular Play button, sufficient/insufficient gem buttons + Buy popup confirm guard, Offers `"Sắp có"` badge, and Inventory corner `×N` badge + jade `"Sử dụng"` button.
  - **x86_64 Emulator APK Export (`builds/android/Yumori-D5.2-emulator.apk`):** **PASS (`EXIT 0`)**.
  - **Live Emulator Run:** **NOT TESTED** (no emulator attached in `adb devices`).

## Phase D5.4.4 — Free Gifts & Rewarded Ads Foundation — Completed (2026-12-18)

- **Reward Configuration (`data/shop_rewards.json`):**
  - Defined all 5 gift/ad rewards: `gift_daily_free` (`300s` gold, `14400s` cd, `6/day`, no ad), `gift_video_gold` (`1800s` gold, `900s` cd, `8/day`), `gift_video_hearts` (`1200s` hearts, `1200s` cd, `6/day`), `gift_video_gems` (`5` gems, `3600s` cd, `3/day`), `gift_video_ticket_gold_1h` (`1` `ticket_gold_1h`, `0s` cd, `1/day`), with UTC calendar-day daily reset.
- **Rewarded Ads Architecture (`rewarded_ad_provider.gd`, `mock_rewarded_ad_provider.gd`, `rewarded_ads_manager.gd`):**
  - Created decoupled `RewardedAdsManager` autoload (`UNAVAILABLE`, `LOADING`, `READY`, `SHOWING`, `FAILED`) enforcing strictly 1 active request at a time.
  - Isolated `MockRewardedAdProvider` strictly for debug/test builds (`OS.is_debug_build()`); release builds NEVER attach the mock provider (remain `UNAVAILABLE` until production AdMob SDK is integrated).
- **ShopManager Free Gifts, Cooldowns & Transaction Safety (`scripts/managers/shop_manager.gd`):**
  - Calculates live BigNumber rewards (`EconomyManager.get_income_per_second_bn() × duration`, `ShopManager.get_heart_income_per_second_bn() × duration`, `EconomyManager.add_currency_bn` for gems, `ShopManager.grant_ticket` for tickets — never inflating heart rolling average).
  - Locks exact reward snapshot upon ad confirmation; grants reward strictly on valid `reward_earned(request_id)` (never on `ad_closed` alone), supports out-of-order late `reward_earned` after `ad_closed`, blocks duplicate/replay callbacks and double taps, and never deducts daily count or starts cooldown on early close / ad failure.
  - Persists timestamp-based cooldowns, daily count, UTC reset date, and monotonic `highest_seen_unix` under `state.shop.rewards` (backward compatible with old saves; protects against device clock rollback).
- **Shop UI Integration (`scripts/systems/shop_view_model.gd`, `yumori_ui/hud.gd`):**
  - Wired `"Nhận ngay"` green pill for free gifts, `88×88` circular `action_video.png` for ready ads, `"Đã nhận hết hôm nay"` + UTC reset countdown, `"Chưa có quảng cáo"` / `"Đang tải..."` status tags, 1s in-place cooldown timer (`_on_shop_cooldown_tick`) preserving scroll position, red dot ONLY when a non-ad free gift is claimable (on Shop entry button & Gifts tab), unified A2 reward popup + fly-to-HUD icons, and debug `"Quảng cáo thử nghiệm"` overlay.
- **Verification (`verify_d544_rewards_ads.gd`, isolated save + simulated UTC clock):**
  - **19 / 19 PASS (`fails=0`, `0` script/runtime errors)** — free gift claim + red dot hide, all 4 ad rewards, early close, double tap, duplicate callback, late/out-of-order callback, restart cooldown persistence, `-50000s` clock rollback protection, `+86400s` UTC daily reset, huge BigNumber (`180sx`), release build disabling mock provider, and 1s in-place countdown preserving Shop `ScrollContainer` (`scroll_vertical=80`).
  - **Live Emulator / Physical Device Run:** **NOT TESTED** in this pass.

## Phase D5.4.5 — Special Offers, Income Buffs & Starter Chest — Completed (2026-12-18)

- **D5.4.4 Pending-Ad Grace Window Fix (`scripts/managers/shop_manager.gd`):**
  - Added bounded `PENDING_AD_GRACE_SEC = 15` (`PENDING_AD_ORPHAN_SEC = 300`) and `_prune_expired_pending_ad_requests()`.
  - Blocks duplicate requests for the same `reward_id` while a closed-unearned request is still inside its 15s grace window, allows valid late `reward_earned` within grace (re-checking cooldown & daily limit atomically), and discards expired requests so stale callbacks never mutate newer requests.
- **Offer Catalog & BuffManager (`data/shop_offers.json`, `scripts/managers/buff_manager.gd`, `project.godot`, `game_manager.gd`, `save_manager.gd`):**
  - Defined `buff_tea` (`x2` gold, `900s`, `3` gems), `buff_sakura` (`x2` service hearts — fixed description, no guest-count claim, `900s`, `4` gems), `buff_festival` (`x2` gold & hearts, `600s` each, `5` gems), and `chest_starter` (free one-time after tutorial: `15` gems + `2× ticket_gold_15m` + `1× ticket_gold_1h` + `1× ticket_heart_15m`).
  - Implemented `BuffManager` autoload managing independent `gold` & `heart` channels (`1.0x → 2.0x`, never `4.0x`, extends duration up to `3600s` cap, pauses countdown during app background, focus-out, tree pause, rewarded ad showing, or uninitialized world; saves exact `remaining_active_seconds`, never wall-clock expiry).
- **Exact Economy Buff Integration (`scripts/managers/economy_manager.gd`, `scripts/systems/ui_integration_api.gd`):**
  - Preserved pure unbuffed `get_income_per_second_bn()` for tickets, rewarded ads, free gifts, offline income, quests, collection, and starter chest.
  - Added `get_effective_income_per_second_bn()` and exact mid-tick expiry allocation (`BuffManager.compute_gold_effective_seconds(elapsed_sec)`) in `_tick_idle_facility_income()`.
  - In `record_service_completed()`, computes `base_hearts_bn` strictly from unbuffed `base_revenue_bn` (so gold buff never inflates hearts), applies `gold_mult` to coins and `heart_mult` to hearts, and emits `base_hearts_bn` on `service_hearts_earned` so heart tickets never compound.
- **Offers UI, Starter Chest & Active Buff HUD (`scripts/systems/shop_view_model.gd`, `yumori_ui/hud.gd`):**
  - Activated Tab `Ưu đãi` with live gem buttons, active remaining time, Offer Buy confirmation popup (before → after duration preview, `"Hiệu ứng chỉ tính thời gian khi bạn đang chơi."`, shortfall/cap guards), Starter Chest preview & multi-item reward popup (atomic full-inventory pre-check, never resets on restart/tutorial reset), and red dots on Shop & `Ưu đãi` tab when Starter Chest is claimable.
  - Added responsive `ActiveBuffHUDGroup` beneath `TopHUDGroup` (max 2 indicators `buff_tea` / `buff_sakura`, `x2` badge, `MM:SS` 1s in-place countdown turning coral orange `#e0632c` under 60s, tap-for-info popup with Festival icon & `"Mở Ưu đãi"`, fade-out on expiry) + clear `x2` effective income display on `TopIncomePerSecPill`.
- **Verification:**
  - **Godot Headless Isolated Suite (`verify_d545_offers_buffs.gd`):** **22 / 22 PASS (`fails=0`, `0` script/runtime errors)** covering all 3 buffs, insufficient gems, duration extension (`8m+15m=23m`, Festival `13m/5m+10m`), `3600s` cap, exact mid-tick expiry (`1.4s`), background/ad pause, `2x` online idle & service coins/hearts while tickets/ads/offline/rolling-hearts stay `1x`, save/load remaining time, starter chest one-time/restart/tutorial-reset/full-inventory/legacy-save guards, 15s pending-ad grace pruning, and responsive Active Buff HUD + Offers popups at `720×1280` & `720×1600`.
  - **x86_64 Emulator APK Export (`builds/android/Yumori-D5.2-emulator.apk`):** **PASS (`EXIT 0`)**.
  - **Live Emulator Run:** **NOT TESTED** (no emulator attached in `adb devices`).

## Phase D5.4.6 — Economy Simulation & Balance Audit — Completed (2026-12-18)

- **Headless Runtime Economy Simulator (`tools/economy_simulation/` — excluded from APK via `tools/*`):**
  - Built `run_economy_sim.gd` running directly against Yumori's live Godot 4.4.1 autoload managers (`D3-v1`, zero duplicated formulas, zero writes to `user://` saves) across 5 fixed seeds (`101..505`) for 30 simulated days.
  - Simulated 6 player profiles (`A_CASUAL_FREE`, `B_REGULAR_FREE`, `C_LIGHT_ADS`, `D_ACTIVE_ADS`, `E_POWER_PLAYER`, `F_NO_SHOP_BASELINE`), 5 gem spending strategies (`hoard`, `tickets_only`, `buffs_only`, `hybrid`, `hoard_tickets_burst`), and temporary in-memory previews for Balance Option B (Light Tuning) and Option C (Long-Term Progression).
  - Generated measurement deliverables in `docs/balance/D5.4.6/`: `ECONOMY_REPORT.md`, `balance_recommendations.md`, `simulation_results.csv`, `progression_milestones.csv`, and `income_breakdown.csv`.
  - **Production Balance Mutation:** **None** (`data/*.json` untouched, pending owner review).
- **Section 9 Buff-Tick Timing Bug Found & Fixed (`scripts/managers/buff_manager.gd`, `scripts/managers/economy_manager.gd`):**
  - Identified mid-tick under-credit (buff expiring before 0.5s idle tick fired) and mid-tick over-credit (buff activated late inside 0.5s tick).
  - Fixed by accumulating exact per-frame buffed seconds (`_gold_buffed_accum_sec`) inside `BuffManager.advance_active_playtime(dt)` and consuming via `consume_gold_effective_seconds(elapsed_sec)` in `EconomyManager._tick_idle_facility_income()`.
  - Verified with `tests/test_d546_buff_timing.gd` in Godot 4.4.1 headless: **6 / 6 PASS (`fails=0`, `EXIT 0`)** across mid-tick activation, mid-tick expiry (`0.3s`, `0.1s`), 30/60 FPS parity (`22.0000s` exact), and pause/ad/background freezes.

## Phase D5.4.7 — Economy Final Tuning (Option B2) — Completed (2026-12-19)

- **Simulator Accuracy Fixes (`tools/economy_simulation/run_economy_sim.gd`):**
  - Eliminated bogus pre-session offline reward on Session 0 (new saves start at `first_session_unix` with `has_completed_first_session` guard).
  - Replaced hardcoded gem thresholds with live offer/ticket price lookups, actual `EconomyManager` gem deltas, and smart `Festival → Tea → Sakura` fallback.
  - Switched income breakdown to 5-seed normalized mean across all 5 consistent seeds (`101..505`), added `Day 21`, Heart source/surplus tracking, and `staff_maxed_day` / `all_18_day`.
- **Corrected Baseline, Shop Candidates & Late-Game Experiments (`docs/balance/D5.4.7/` — excluded from APK via `docs/*`):**
  - Generated `baseline_corrected.csv`, `shop_options_comparison.csv` (Options A, B, B2 across 5 seeds), `progression_experiments.csv` (Current vs `PROG_EXP1_GUEST_LEVEL` hitting Day 22 for 18/18 vs `PROG_EXP2_HYBRID_COST`), `FINAL_BALANCE_REPORT.md`, `heart_economy_report.md`, and `final_production_changes.md`.
  - Preserved all D5.4.6 data untouched; late-game progression experiments & Heart sink proposals remain simulation/report only pending owner review.
- **Production Shop Tuning — Option B2 Applied (`data/shop_offers.json`, `scripts/managers/shop_manager.gd`):**
  - Updated `buff_tea.price_gems = 4`, `buff_sakura.price_gems = 6`, `buff_festival.price_gems = 8`, `chest_starter.rewards.gems = 10`, and `chest_starter.effect_label = "10 đá quý + 4 vé thu hoạch"` (with dynamic fallback in `ShopManager.get_offers_view_model()`).
  - Preserved all Rewarded Ads (`gift_video_gold = 1800s`), Tickets, Offline (`0.25 / 8h`), Staff, and D3-v1 progression unchanged.
- **Targeted Verification (`tests/test_d547_option_b2.gd`):**
  - Executed in Godot 4.4.1 headless → **11 / 11 PASS (`fails=0`, `EXIT 0`)** covering Tea/Sakura/Festival exact deductions, insufficient gem guards, 10-gem + 4-ticket Starter Chest, legacy saves, zero clawback on previously claimed 15-gem chests, active buff & inventory preservation, unchanged Ad/Ticket/Offline configs, and UI ViewModel price consistency.

## Phase D5.5.1 — Resort Progression & Expansion UX — Completed (2026-12-19)

- **Production Progression Config (`data/d3_balance_override.json`):**
  - Applied owner-approved `PROG_EXP1_GUEST_LEVEL` directly to production: `food_stall_2` (`1350` / Lv 17), `main_onsen_2` (`2500` / Lv 20), `souvenir_shop_2` (`4800` / Lv 23), `massage_house_2` (`8800` / Lv 26), `guest_house_2` (`13500` / Lv 28), `reception_2` (`20000` / Lv 30), and `zones.zone_northeast` (`4200` / Lv 22). All costs, revenues, growth, initial 7 facilities, Shop B2, Offline, and Staff configs preserved untouched.
  - Verified `ResortStatistics.total_guests_served` increments strictly 1:1 on deduplicated `EconomyManager.record_service_completed()` (matching simulator semantics; UI labeled `"Lượt phục vụ"`).
- **Save-Safe Progression APIs (`scripts/managers/resort_progression_manager.gd`, `building_manager.gd`, `ui_integration_api.gd`):**
  - Added `ResortProgressionManager.get_zone_unlock_blockers(zone_id)`, save-safe `seen_unlock_notifications` persistence, and `CONSTRUCTING` zone protection on legacy save load.
  - Added `UIIntegrationAPI.get_next_expansion_goal(root)` (3-tier priority: ready+affordable → ready+missing coins → closest unmet goal) and `get_expansion_readiness_snapshot(root)`.
- **Expansion UX in `yumori_ui/hud.gd` (Concept A2 Watercolor, Zero Emoji, Zero Per-Frame Polling):**
  - Upgraded unlocked/unbuilt Building Unlock Cards (`AVAILABLE`) with separate clamped A2 progress bars for `Cấp resort` & `Lượt phục vụ`, green tick badges for met conditions, warm amber/brown for missing, zone link button, and in-place patching via `_try_patch_page1_in_place()`.
  - Added compact `"Mục tiêu tiếp theo"` banner inside Tab Xây dựng with artwork thumbnail, remaining condition, progress bar, `"Xem"` scroll+highlight jump, and completed celebration state.
  - Upgraded Tab Bản đồ (`_render_page_9_zones`) with full Zone Unlock progress bars, prerequisite building status, cost row, and in-place patching (`_try_patch_page9_in_place()`).
  - Implemented non-blocking A2 Unlock Notification Toast (with Gấu Lễ Tân portrait, tap-to-view, 3s auto-dismiss, multi-unlock coalescing, and silent seeding on save load so legacy/reloaded saves never spam).
  - Added `BuildReadyDot` & `MapReadyDot` on bottom nav buttons (only lighting for newly affordable expansion targets, never normal upgrades, clearing when viewed).
- **Production Simulation Verification (`docs/balance/D5.5.1/`):**
  - Ran `tools/economy_simulation/run_production_progression_d551.gd` with **zero overrides** across 6 profiles × 5 seeds (`Casual Free` extended to Day 45) → **exact 0.0% drift match with EXP1** (`B_REGULAR_FREE`: Day 1=12, Day 3=14, Day 7=15, Day 14=16, Day 21=17, **Day 22=18/18**; `A_CASUAL_FREE`: **Day 33=18/18**; `E_POWER_PLAYER`: Day 6=18/18).
- **Targeted Verification (`tests/test_d551_progression_ux.gd`):**
  - Executed in Godot 4.4.1 headless → **8 / 8 PASS (`fails=0`, `EXIT 0`)** covering all 6 buildings & `zone_northeast` at threshold `-1 / exact / +1`, missing zone / building / coins, zero double-charge, legacy save keeping owned `reception_2` (Lv 42→43) & `CONSTRUCTING` `guest_house_2` & `zone_northeast`, Red Dot filtering & clear, Toast single-fire dedupe, Next Goal scroll, and responsive layout at `720×1280` & `720×1600`.
  - **Live Emulator / Physical Device Run:** **NOT TESTED** in this pass.

## Phase D5.5.2 — Sổ tay nghề (Staff Mastery) — Completed (2026-12-19)

- **Assets & Config Imported (`assets/staff_mastery/`, `data/staff_mastery.json`, `scripts/systems/staff_mastery_asset_registry.gd`, `export_presets.cfg`):**
  - Imported 15 Concept A2 PNGs (7 profession badges, 6 rank medals, `ui_heart`, `ui_keys`) with `.import` metadata and typed preload registry (`StaffMasteryAssetRegistry`) for Android APK bundling.
  - Added `Yumori-D5.5.2-Staff/*` to `exclude_filter` in both Android export presets so the unpacked source folder is never bundled.
- **StaffManager Mastery Engine & Save Safety (`scripts/managers/staff_manager.gd`):**
  - Extended existing `_staff` entries with `mastery_rank` (default `0`, clamped `0..6`), `export_save_data()`, `load_from_save()`, `reset_to_defaults()`, and `get_staff()` view model.
  - Added `load_mastery_config()` (fail-safe: missing/corrupt config locks training without overwriting saved `mastery_rank`), `get_mastery_quote(staff_id)`, `promote_mastery(staff_id, expected_rank)` (re-entry lock, unique `tx_id`, exact Heart deduction via `EconomyManager.spend_currency_bn`, atomic save), `staff_mastery_changed` signal, and `get_mastery_collection_progress()` (`0..42`).
  - Added `get_service_mastery_bonus_pct(service_point_id)` applying strictly 1 specialty per paid service completion: `building.staff_id` for 6 professions (including secondary branches), and explicit water scope (`main_onsen`, `main_onsen_2`, `private_bath`, `private_bath_2`, `private_bath_3`) for `staff_otter_mill` while keeping `watermill` at `0` revenue. Preserved `get_revenue_bonus()` (idle) and `get_speed_bonus()` (`0.0`) untouched.
- **Economy Integration (`scripts/managers/economy_manager.gd`, `scripts/systems/ui_integration_api.gd`):**
  - Applied `R × (1 + total_service_bonus_pct / 100) × gold_buff_mult` in BigNumber inside `record_service_completed()` while computing `satisfaction_for()` strictly from unbuffed base `R` (zero heart inflation, zero idle/offline/ticket/ad/speed mutation).
- **Đội ngũ Mastery UX (`yumori_ui/hud.gd`):**
  - Updated `_render_page_2_staff` with `Sổ tay nghề: X / 42 bậc` header, 48px profession badge beside name (never overlapping portrait), 56px rank medal when rank ≥ 1, `ui_keys` + `"Mở tay nghề ở cấp 20"` before Lv20 (allowing Otter to level 1→20), `"Tay nghề"` button at Lv20, and `_try_patch_page2_in_place()`.
  - Built A2 Mastery Detail modal (`_render_mastery_detail_popup`) with 3×2 rank medal grid (achieved full color, next gold border, future dimmed, tap-to-preview), single-tap promotion (no hold-to-buy), shortfall messaging, 0.28s pop animation + SFX, and Android Back closing detail popup before Page 2.
- **Verification & Simulation:**
  - **Targeted Tests (`tests/test_d552_staff_mastery.gd`):** **7 / 7 PASS (`fails=0`, `EXIT 0`)** — 15 textures, 7 staff × 6 ranks = 42, Lv19/locked/shortfall-1/exact/stale/over-max, corrupt config safety, legacy save & restart, all 7 professions + branches + Otter scope + watermill=0, exact `R×(1+pct)×buff` & BigNumber precision & unchanged hearts/idle/speed, UI Page 2 + Android Back + `720×1280` / `720×1600`.
  - **30/45-Day Simulation (`tools/economy_simulation/run_mastery_sim_d552.gd`, `docs/balance/D5.5.2/`):** **PASS (`EXIT 0`)** — absorbs `89.5%` heart surplus for Regular Free (`10/42` ranks, Rank 1 Day 26), `89.9%` for Casual Free by Day 45 (`10/42` ranks, Rank 1 Day 39), `95.5%` for Active Ads (`33/42` ranks, Rank 1 Day 9), and `70.1%` for Power Player (`42/42` ranks, `7/7` maxed) with `0.0%` coin inflation for Free players and identical 18-building unlock days.
  - **Live Emulator / Physical Device APK Run:** **NOT TESTED** in this pass (headless verification only).

## Next Steps

Visual/touch review of D5.5.1 & D5.5.2 on Android emulator or physical device, then proceed to production AdMob Android plugin integration.

---

## Phase D5.5.3 — Sổ dấu suối nóng (30-Day Cumulative Attendance Stamp Book) (2026-12-19)

### Summary
Implemented a cumulative 30-day Attendance Stamp Book (`Sổ dấu suối nóng`) integrated into Tiệm Tạp Hóa Tanuki (`Quà tặng` tab), with strict UTC day reset, rollback protection, atomic batch transactions, and responsive A2 UI.

### Key Changes
- **Assets & Config:**
  - Imported 12 attendance PNGs (`calendar`, `chest_30`, `chest_open`, `claimed`, `gift_07`, `gift_14`, `gift_21`, `gift_28`, `lock`, `mascot`, `stamp`, `today`) into `assets/attendance/` with Godot `.import` files.
  - Added `data/attendance_rewards.json` (exact 30-day totals: `3,600s` unbuffed base coins, `250` fixed hearts, `10` fixed gems, `5` tickets).
  - Created typed preload registry `scripts/systems/attendance_asset_registry.gd`.
  - Excluded unpacked `Yumori-D5.5.3-Attendance/*` folder from Android APK presets in `export_presets.cfg`.
- **Backend & Save Integration:**
  - Created `AttendanceManager` (`scripts/managers/attendance_manager.gd`) and registered autoload in `project.godot`.
  - Wired `AttendanceManager` load/save in `scripts/managers/game_manager.gd` and default `"attendance": {}` section in `scripts/managers/save_manager.gd`.
  - Added `ShopManager.grant_ticket_batch_no_save()` and updated `ShopManager.has_any_shop_red_dot()` + `ShopViewModel.build()` so Shop & Quà tặng red dots independently OR in `AttendanceManager.has_claimable_stamp()` without ever lighting for ad-only rewards.
  - Enforced strict UTC day reset, monotonic `highest_seen_unix` + `last_claim_utc_date` anti-rollback guard, unbuffed base IPS for coin rewards, signal-isolated fixed hearts, and full atomic rollback on full inventory or save failure.
- **UI (`yumori_ui/hud.gd`):**
  - Added `AttendanceEntryCard` at top of Tiệm Tanuki → `Quà tặng` tab (accessible even without ads).
  - Added `Sổ dấu suối nóng` modal with `mascot.png` header, 5×6 scrollable stamp grid (auto-scrolls to today), cell preview without out-of-order claiming, fixed bottom action bar inside Android safe area, 0.30s position/alpha `stamp.png` drop tween, Day 30 multi-item chest reward popup, in-place 1s countdown updates, and Android Back priority handling.
- **Verification:**
  - Targeted headless suite `tests/test_d553_attendance.gd`: **189 PASSED, 0 FAILED** (zero script errors).
  - Quick OFF vs ON economy simulation `tools/economy_simulation/run_attendance_sim_d553.gd` (`B_REGULAR_FREE`, `D_ACTIVE_ADS`, 5 seeds, 30 days) → `docs/balance/D5.5.3/attendance_sim_comparison.csv` & `docs/balance/D5.5.3/ATTENDANCE_REPORT.md` (zero disruption to EXP1 / Mastery milestones).
  - Live Android emulator/device smoke test: **NOT TESTED** in this pass (headless UI layout verified at `720×1280` and `720×1600` with safe area insets).

---

## Phase D5.5.3.1 — Save & Atomic Transaction Hotfix (2026-12-19)

### Summary
Hardened immediate persistence and full atomic rollback for both **Staff Mastery** (`StaffManager.promote_mastery()`) and **Attendance Stamp Book** (`AttendanceManager.claim_today()`) using clean internal transaction snapshot/restore APIs across `EconomyManager` and `ShopManager`.

### Key Changes
- **Clean Internal Transaction APIs:**
  - `scripts/managers/economy_manager.gd`: Added `capture_transaction_snapshot()`, `restore_transaction_snapshot()`, `add_currency_bn_silent()`, `spend_currency_bn_silent()`, `emit_currency_committed()`, and `mark_clean_after_save()` covering balances, `_total_earned_bn`, `_session_earned_bn`, `_transaction_history`, `_processed_tx_ids`, `_tx_id_order`, `_dirty`, and `_autosave_timer`.
  - `scripts/managers/shop_manager.gd`: Added `capture_transaction_snapshot()`, `restore_transaction_snapshot()`, and `emit_batch_committed()` covering `_inventory`, `_processed_tx_ids`, and `_tx_id_order`.
- **Staff Mastery Save & Rollback (`scripts/managers/staff_manager.gd`):**
  - Replaced nonexistent `save_current_game()` call with `GameManager.save_current_state() -> bool`.
  - Requires initialized `GameManager` in runtime; deducts hearts silently, persists immediately, rolls back hearts + mastery rank + economy transaction state on any save failure with zero success/currency signals emitted, and returns `save_failed: true`.
- **Attendance Atomic Rollback (`scripts/managers/attendance_manager.gd`):**
  - Replaced cross-manager private field mutation with `EconomyManager` and `ShopManager` snapshot/restore & silent mutation APIs.
  - Captures `highest_seen_unix` before clock evaluation so failed/rejected claims leave zero side effects.
  - Defers all currency, inventory, rewards, and stamp signals until `GameManager.save_current_state()` returns `true`; returns `save_failed: true` for any real save failure or uninitialized `GameManager`.
- **Verification:**
  - `tests/test_d553_1_save_transactions.gd`: **114 PASSED, 0 FAILED** (immediate reload after promote, forced & real disk save failure rollbacks for Mastery, Day 1 coins incl. `_session_earned_bn`, Day 30 chest, reload + retry, duplicate tx guard, zero signals on failure, uninitialized `GameManager` guard).
  - `tests/test_d553_attendance.gd`: **189 PASSED, 0 FAILED**.

---

## Phase D5.5.4 — Bộ sưu tập 16 huy chương (2026-12-19)

### Gameplay and saves

- Compared against `dev` at `1c4495b`. `data/quests.json` remains the only runtime definition source. The first eight IDs retain their original English titles, objectives and rewards. The eight additions grant up to 130 one-time gems. No income or speed modifiers were added.
- `QuestManager` reconciles absolute progress after all managers load and on relevant events. Service counts and revenue come from completed services. One successful bulk upgrade still counts as one purchase. The upgrade counter starts from the old medal progress when absent. Completion persists independently of claiming. Load reconciliation grants no currency and queues no unlock notifications.
- The resort cap is 50, with 18 buildings, 9 zones, 20 species in the guest manifest and 7 distinct staff eligible for level 20. Mastery starts at 0 and reaches 6 per staff member, giving 42 ranks. Attendance starts at cycle 1 and counts 30 × (cycle − 1) + valid stamps. No unreachable target was found. Completing the other 15 medals unlocks Linh hồn Yumori and its profile title before any claims.
- Quest claims stage wallet changes and XP, including level-dependent quest and medal changes, before saving. Re-entry stays blocked through notification delivery. Failed currency or disk writes restore the wallet, XP, quest flags, progress and staged save cache. Attendance and mastery saves include the updated medal flags before their success signals.
- A2 displays a scrollable four-column collection, three columns on narrow screens, progress details, pending dots, claimed ticks, three-second queued unlocks and one optional `featured_achievement_id` in the quest save section. Back returns to the previous grid position.

### Day 30 gem impact

Compared claims for the new eight disabled and enabled using a temporary copy of the D5.5.3 simulator, both with attendance on, initialized game saves, completed-service revenue tracked up to the old targets, and seeds 101, 202, 303, 404 and 505. Values below are median gross gems earned, including the simulator's starting balance. Players claim eligible rewards and follow the existing spending profiles.

| Profile | New milestones reached in every seed | Without | With | Added |
| --- | --- | ---: | ---: | ---: |
| B_REGULAR_FREE | Resort 30, 18 active buildings, 7 staff at 20, 30 stamps | 275 | 320 | 45 |
| D_ACTIVE_ADS | Same four plus 21 mastery ranks | 725 | 785 | 60 |

Both profiles reached resort level 32 and 28,068–28,438 completed services. With claims enabled they reached 14–15 and 34 mastery ranks respectively. Neither qualified for 50,000 services, 42 ranks or the final title in 30 days. These are simulated outcomes with 30 valid stamps.

### Targeted verification on Godot 4.4.1

- **PASS** — 16 unique PNGs and lossless import files. All ID mappings matched the supplied reference and all 16 imported RGBA buffers matched their source pixels. The preview, prompt and reference JSON stayed outside game assets.
- **PASS** — `tests/test_achievements.gd` 104 checks, including legacy claims, thresholds, day 30 → 31, unclaimed completion, pin/unpin and reload, nested and repeated taps, second-currency rejection, disk failure, retry, trophy dot and toast queue.
- **PASS** — `tests/test_quests.gd` daily/progression claims and reload, and `tests/test_d553_1_save_transactions.gd` 114/114. Deliberately invalid temporary paths produce expected save errors. The latter suite also logged a Godot resource cleanup warning on exit.
- **PASS** — desktop OpenGL A2 renders at 720×1280 and 720×1600, simulated safe insets, pointer selection, headless scroll and Back checks, and 540×1200 three-column layout.
- **NOT TESTED** — physical Android touch, system Back, cutouts and system bars, Android emulator and full regression. No APK build or release.

---

## Phase D5.5.4.1 — Achievement cleanup and Vietnamese titles (2026-12-19)

- Compared against `dev` at `1bd3cbe`. Only the eight original achievement titles changed in `data/quests.json`. A full JSON comparison confirmed that the other eight medals and all remaining fields stayed identical. No changes to scripts, scenes, rewards, progression or the save format.
- All 16 extracted PNGs matched the official files by name and SHA-256. No source, scene or runtime configuration referenced the nested package. Moved the entire tracked directory `Yumori-D5.5.3-Attendance/assets/attendance/Yumori-D5.5.4-Achievements/` outside the repository and verified all 19 files at the destination. The 16 official textures and 16 import files under `assets/achievements/` are unchanged.
- Proposed `/Yumori-D5.*/` for root-level unpacked folders in `.gitignore`. Verified the pattern separately and left the file unchanged. Existing tracked files remain tracked.
- **PASS** — Godot 4.4.1 `tests/test_achievements.gd` completed 104/104 checks, including texture loading, legacy progress and claimed flags, reload and duplicate reward prevention. Both intentional save failures exercised rollback and retry.
- **PASS** — 128/128 desktop OpenGL layout checks across 16 Vietnamese names, four views (grid, detail, profile and unlock toast) and two sizes (720×1280 and 720×1600). Reviewed rendered screens and checked that titles fit without overlapping medal artwork.
- **NOT TESTED** — physical Android, full regression and APK export.

---

## Phase D5.5.5 — Weekly activities and reward chests (2026-12-19)

Implemented on `dev` from `4f4b3bb` using the supplied D5.5.5 Weekly package. Its local brief, test vectors and preview were kept outside the project. Only the nine PNGs under `assets/weekly/` and `data/weekly_quests.json` were copied into the game.

- `scripts/systems/weekly_quests.gd` and `scripts/managers/quest_manager.gd` store progress, completed IDs, date keys and claimed chests in `state.quests.weekly`. All six tasks advance independently. The score is the sum of completed task points. A bulk upgrade counts once. A daily counts on completion even if its reward is never collected.
- Weeks start Monday at 00:00 UTC. The shop clock and saved Monday prevent reopening old weeks. A new week discards unused points and unclaimed chests. Old saves start empty. `game_manager.gd` reconciles the clock after all managers load. Paid visits and successful upgrades follow the existing dirty/autosave path.
- `attendance_manager.gd` stages a date-deduplicated stamp with its existing save and rolls it back on failure. Weekly previews reuse its unbuffed income and ticket validation. Each independent manual claim saves currency, tickets, transaction IDs and the claim flag together. A changed quote requires another confirmation. Weekly claims grant no quest XP or service stats.
- `scripts/systems/ui_integration_api.gd` and `yumori_ui/hud.gd` add the Tuần tab, local deadline, countdown, reward dots, chest previews and six scrollable tasks. Progress can reach 120 while the bar caps at the last configured chest. Back closes the detail first.

### Targeted checks on Godot 4.4.1

- **PASS** — `tests/test_weekly_quests.gd`, 96 checks in headless and desktop OpenGL runs. All five supplied vectors matched. Coverage includes simultaneous thresholds, daily deduplication, real service and bulk upgrade events, stamp and reward rollback, immediate reload, stale quotes, ticket capacity, repeated and nested claims, year boundaries, resume, clock rollback and skipped weeks. The invalid temporary paths in rollback tests intentionally produce save errors.
- **PASS** — all nine lossless imports matched the source RGBA buffers. Reviewed the task list and closed/open detail screens at 720×1280 and 720×1600 with simulated insets, refresh, scroll restoration, rollover and Back.
- **PASS** — `test_quests.gd`, `test_achievements.gd` (104), `test_d553_attendance.gd` (189) and `test_d553_1_save_transactions.gd` (114). The attendance suites logged resource cleanup warnings on exit.
- **NOT TESTED** — Android device or emulator, actual system Back and cutouts, full regression and export.

### 30-day comparison

`tools/economy_simulation/run_weekly_sim_d555.gd` reuses the attendance simulator session loop with the simulated UTC day, attendance, medal claims and hybrid spending enabled in both arms. Each profile ran seeds 101, 202, 303, 404 and 505 with weekly off and on. See [20 runs](balance/D5.5.5/runs.csv) and [100 weekly records](balance/D5.5.5/weeks.csv). Values below are medians across five seeds. Currency columns measure earnings, with final balances recorded separately in the run file.

| Profile | Weekly | Daily completed | Chests | Coins (billions) | Hearts | Gems | Tickets in / used / left | Resort | Mastery ranks |
| --- | --- | ---: | ---: | ---: | ---: | ---: | --- | ---: | ---: |
| B_REGULAR_FREE | Off | 80 | 0 | 150.782 | 73,531 | 341 | 10 / 10 / 0 | 32 | 15 |
| B_REGULAR_FREE | On | 80 | 15 | 163.036 | 75,455 | 366 | 21 / 21 / 0 | 32 | 15 |
| D_ACTIVE_ADS | Off | 80 | 0 | 344.340 | 225,013 | 806 | 41 / 41 / 0 | 32 | 34 |
| D_ACTIVE_ADS | On | 80 | 15 | 364.582 | 232,237 | 831 | 51 / 51 / 0 | 32 | 35 |

The run spanned five UTC Mondays starting 2026-12-14, including partial first and last weeks. Daily completions by week were 9, 20, 18, 18 and 15. Each enabled run recorded three successful claims per week at 120 final points. All runs collected 30 stamps. Medal claims stayed at 12 for B and 13 for D. Direct weekly rewards totaled 25 gems, five heart tickets, five coin tickets and median coins of 1.504 billion for B or 2.344 billion for D. The ticket totals also include other grants and purchases. Ticket value enters earnings only upon use.

Median coin earnings rose 8.1% for B and 5.9% for D, including reinvestment. Hearts rose 2.6% and 3.2%. Resort level stayed flat. D gained one median mastery rank and B gained one rank on seed 303 only. Keep the supplied values for now. Both profiles consistently cleared the final threshold, so these runs provide no evidence for increasing rewards. They model three daily sessions, calibrated service batches split across active facilities, simulated ads and immediate attempts to claim eligible rewards after spending. Missed sessions, real guest routing and player decisions to defer claims remain unmeasured.


## D5.5.6 — Six VIP visitors (dev, base 17d69f1)

The A2 demand timer is the only source of VIP candidates. After D1 plans a route, the journal reads its stops and checks the live registry and active BuildingData. The species pool, capacity, reservations, movement, service timers and animation sets are unchanged. All six species occur in GuestAnimationManifest. The capybara unlock uses hot_spring (main_onsen) level 5. Public onsen excludes private baths. Payment uses the actual branch service ID, including service_souvenir and service_souvenir_2.

The separate RNG, minimum level, pity, daily cap, active cooldown and gifts come from data/vip_guests.json. The world binds the actual visit only around normal service settlement. Only a matching positive EconomyManager signal creates a package. A skipped request expires without a bonus. A live visit ends on world exit and a reload starts its departure cooldown. The saved journal has no world references. Failed writes keep the result in memory for retry. A process killed before any successful write cannot recover that unsaved result.

Sổ khách has independent species and VIP tabs, a served counter, silhouettes, portraits, keepsakes and individual claims. A projected charm ignores pointer input and uses the camera's existing tap decision. Thanks are non-modal. Manual claims use the frozen base-income BigNumber or a ticket and the one-time gems. GameManager restores staged save data on failure alongside VIP, wallet and shop rollback.

### Focused verification

Godot 4.4.1 on Windows, isolated temporary saves. The ZIP was extracted outside the project. Only the 12 textures and JSON were taken from the package. The pre-existing untracked source folder under scripts/master_world was left untouched. Test scripts, sample logs and captures stayed outside the repo.

- PASS — All 12 alpha textures loaded with lossless import mode 0. Old collection 20/20 and VIP 0/6. Level 2, tutorial, initial and forced arrivals, demo, locked species pool, unavailable facilities, missing targets, 14 misses then selection on eligible arrival 15. Registry RNG unchanged by selection.
- PASS — Wrong guest, wrong service, rejected payment, duplicate callback, all six reroutes to second branches, public bath alias, world teardown. Hana at 8/s yielded 960 + 2 gems then 960 after a level change. Mugi yielded one unused 15-minute heart ticket + 2 gems. Lifetime bonus capped at 12. Injected temp-file failures during settlement and claims, retry without replay, full inventory, repeated claim, cache rollback, reload, pause, UTC cap and rollback passed.
- PASS — Rendered 720×1280 and 720×1600. Checked silhouettes, Vietnamese text, completion marks, dot, camera pan/zoom, charm tap, Back, independent scroll restoration and non-blocking thanks. A controlled 180 s pair with no initial guests, seeded controller speeds/stay draws, global random stream reset each physics tick and audio disabled matched all 25 routes, speeds and caps (16) and all 181 one-second position/speed samples rounded to 0.01. Kaede waited in queue, crossed the bridge and bathed with the marker, then paid at 87.6 s. This controlled comparison is excluded from frequency estimates.
- FAIL — Clean engine logs. Both sides of the controlled pair emitted two freed-lambda-capture errors. Some runs also reported resources in use at shutdown. The expanded natural run logged a navigation recovery for guest_51_penguin. No D1 changes were made to suppress these diagnostics.
- NOT TESTED — Physical Android, device cutouts, real app suspension, every possible bridge contention pattern and long-run natural frequency. No full regression or APK export.

### Natural arrivals

Two 1,500 s headless A2 samples at 15 fixed FPS with normal initial population, tutorial complete, resort starting at level 3. Seed 101 was applied to spawner, planner, journey and VIP after world setup. Initial positions and per-controller randomization remain variable. The starter had default buildings and levels. The expanded resort had all facilities active at level 5. No forced arrivals. Counts are matching species and operational route / eligible rolls after gameplay gates / VIP arrivals / paid targets. Example routes came from a separate seeded D1 planner probe with concurrent soft reservations.

| Visitor | Example route after reception | Starter, 131 arrivals | Expanded, 139 arrivals |
|---|---|---|---|
| Hana (rabbit) | main_onsen → private_bath_3 | 9 / 0 / 0 / 0 | 5 / 2 / 1 / 0 |
| Mugi (cat) | tea_house_2 → massage_house_2 | 7 / 2 / 0 / 0 | 2 / 0 / 0 / 0 |
| Kaede (shiba) | main_onsen → massage_house | 3 / 1 / 1 / 0 | 3 / 1 / 0 / 0 |
| Akari (fox) | tea_house → food_stall_2 | 0 / 0 / 0 / 0 | 1 / 1 / 1 / 1 |
| Yuzu (capybara) | food_stall → main_onsen_2 | 0 / 0 / 0 / 0 | 1 / 0 / 0 / 0 |
| Nagi (penguin) | tea_house → souvenir_shop | 5 / 1 / 1 / 1 | 3 / 0 / 0 / 0 |

Starter selected Kaede at 3.9 s, departed unpaid at 186.9 s. Nagi arrived at 967.2 s (180.3 s after cooldown), paid at 992.2 s and left at 1,151.8 s. Yuzu was locked. Akari was available but had no matching itinerary. Expanded selected Akari at 0.9 s, paid at 31.6 s and departed at 136.6 s. Hana arrived at 834.4 s (97.7 s after cooldown) and left unpaid at 966.8 s. Each sample had four eligible rolls, with hits on 1 and 4. One paid target per run is insufficient to infer sustained rates.

### 30-day economy estimate

The D5.5.5 batch simulator lacks guest routes. The enabled scenario assumes one success per eligible UTC day, rotating available visitors in JSON order and immediately claiming after spending. All enabled runs received 30 packages, including 10 heart tickets and 12 first-time gems. No extra service events were simulated. Each pair kept weekly, attendance, medals, spending and sessions enabled identically. All runs claimed 15 weekly chests and 30 stamps, with 12 medals for B and 13 for D. Medians over seeds 101, 202, 303, 404, 505 follow. Coins include reinvestment. Ticket counts cover all sources.

| Profile | VIP | Coins earned (billions) | Hearts earned | Gems earned | Tickets in / used / left | Level | Mastery |
|---|---|---:|---:|---:|---:|---:|---:|
| B_REGULAR_FREE | Off | 163.036 | 75,455 | 366 | 21 / 21 / 0 | 32 | 15 |
| B_REGULAR_FREE | On | 166.314 | 86,026 | 378 | 31 / 31 / 0 | 32 | 18 |
| D_ACTIVE_ADS | Off | 364.582 | 232,237 | 831 | 51 / 51 / 0 | 32 | 35 |
| D_ACTIVE_ADS | On | 366.116 | 242,554 | 843 | 61 / 61 / 0 | 32 | 35 |

Median coins increased about 2.0% for B and 0.4% for D. Hearts increased 14.0% and 4.4%. B gained 3–4 mastery ranks by seed. D stayed flat. These figures depend on the assumed daily success and ticket use. Reward values remain as supplied.

## D5.5.6.1 — VIP guest animation (dev, base 128d99a, 2026-12-20)

### Files and behavior

- Imported only the six animation manifests and 60 full-body sheets from `Yumori-D5.5.6.1-VIP-Full.zip`. For each name below the files are `data/vip_<name>_animation.json` and `assets/vip/<name>/chr_vip_<name>_<action>.png` plus the 60 Godot `.png.import` sidecars. Actions are idle, walk, sit, happy, receive, drink, eat, bath, massage and sleep.

| VIP | Base species | Name in path |
|---|---|---|
| vip_hana | rabbit | hana |
| vip_mugi | cat | mugi |
| vip_kaede | shiba | kaede |
| vip_akari | fox | akari |
| vip_yuzu | capybara | yuzu |
| vip_nagi | penguin | nagi |

- `scripts/systems/guest_animation_manifest.gd` validates and caches a complete variant per species and VIP on first use. Four original cells per action. The existing A2 idle hold repeats F0 for indices 4–7 to preserve playback during swaps. Rest, relax, greet and browse reference VIP idle cells. Kaede's supplied receive event was 1 like Shiba. Only the VIP JSON was corrected to 2 because the first painted ticket is on F2 for all six.
- `scripts/hybrid_3d/hybrid_animal_3d.gd`, `scripts/a2/concept_slice.gd`, `scripts/managers/vip_visitors.gd` and `scripts/master_world/reception_booth_3d.gd` handle the selected actor, silent swap, load/exit cleanup, charm, grip and bolster. When the controller requests idle on the same tick as souvenir receive, the VIP holds the open hands at F1 until the existing fallback timer starts happy. No extra service callback. Marker visibility and claiming a gift are independent of appearance.
- `scripts/a2/private_tub_water_geometry.gd` and `shaders/master_world/concept_tub_water.gdshader` project the back water onto the front of an occupied VIP tub. Billboard offsets compensate for the base bath anchor. The seat, movement and normal tub rendering stay unchanged.
- `tools/animation_inspector/animation_inspector.gd` lists six extra previews and isolates loop overrides on a copy. `docs/PROGRESS.md` records this review. No base image, portrait, charm, collection, save format, RNG or economy changes.
- The shared prompt, QA scripts, captures and isolated saves stayed outside the project. The pre-existing untracked package under `scripts/living_artwork/` and the old package under `scripts/master_world/` stayed in place. A separate Godot editor session generated untracked import sidecars in the source packages and `scripts/managers/vip_visitors.gd.uid`. These are outside the intended file list.

### Focused verification

Godot 4.4.1 on Windows, OpenGL Compatibility and headless, isolated APPDATA and save paths. Frame numbers start at zero.

- PASS — 60/60 PNGs byte-identical to the ZIP. All 240 RGBA cells contain artwork and transparent margins. Each 1024×256 row reads left to right, 4 × 256×256, facing right, pivot (128, 241). All 60 imports match A2 rabbit lossless mode 0 with alpha-border repair. Metadata matches base actions except the intentional Kaede event.
- PASS — Inspector rendered all 6 × 10 × 4 cells. Same-species normal and VIP actors stayed independent. Verified shared reuse, paused stride, idle hold, progress, speed, flip, offsets, transform, layers, material, submersion, callback count, hidden marker, reconfiguration, live load, despawn, teardown and two world reloads. Missing manifest, wrong species and wrong-size Hana sleep texture each fell back as a unit with one warning per failed key.
- PASS — 720×1280 world captures at ortho size 7.5, plus Hana and Nagi at 26. All walk F0–F3 contact edges end at y=241 exclusive. Checked mirrored steps, shadows, ears, wings, tails, towels, yuzu, charm, public pool and all 24 private bath frames. No persistent foot or waterline drift observed. All six reception transfers hide the counter ticket on F2. Its illustration changes from the loose prop on F1 to the painted ticket on F2. Nagi's ticket is horizontal. No double ticket. Nagi souvenir showed receive F0–F1 then happy F0–F3. Checked cup, food, massage bolster removal/restoration and inn bedding.
- PASS — Controlled 180 s A2 run, seed 101, no initial guests, fixed 15 FPS, seeded controller draws. All 25 routes and speeds plus 181 one-second trajectory hashes matched 128d99a. Natural arrival guest_3_shiba became Kaede, crossed the bridge with charm, bathed and paid 120 once at 87.63 s for main_onsen. One gift, one claim, gems 10 → 12, duplicate claim rejected, VIP still visible after claim.
- FAIL (also on 128d99a) — At the default 3.4 s in the focused second-branch probe, tea_house_2 and food_stall_2 could finish during staff preparation before drink/eat F0. No gameplay timing change. PASS with 8.5 s in the isolated probe only, both actions played and the corresponding cup/bowl was hidden.
- FAIL (also on 128d99a) — Clean engine logs. The paired verbose route runs each emitted two freed-lambda-capture errors and the same eight audio resources in use at shutdown. Other probes varied at shutdown. No VIP texture or SpriteFrames appeared in the verbose leak lists. Logs remained enabled.
- NOT TESTED — Physical Android, every device/zoom/seat combination, full regression and APK export.

## D5.5.6.2 — Service animation and cleanup (dev, base a32374d, 2026-12-20)

### Changes

- `scripts/a2/concept_slice.gd`, `scripts/a2/facility_staff_actor_3d.gd`, `scripts/living_artwork/animal_behavior_controller_3d.gd` — Travel and preparation used up the service clock. A late sit could replace drink, and work for one seat could cancel the other. Budget staff walks and work steps at tea_house_2 and food_stall_2, with a timed final approach to the tea cushion only. Overlapping orders share preparation. Each seated guest starts drink/eat once after give/pass, with the matching cup/bowl hidden. A stalled server releases the batch at two thirds of the service clock. The existing controller still completes service, pays and releases the seat. Both durations remain 3.4 s. Pricing, queue policy and the economic service clock are unchanged.
- `yumori_ui/hud.gd` — Verbose tracing in a temporary copy localized both freed captures to the same unlock toast timeout (old line 6190, frames 891 and 2458). A HUD refresh freed the panel before the 3 s callback. Preserve the toast during redraw, parent its one-shot timer to the panel and clear only the exiting panel's ID.
- `scripts/managers/audio_manager.gd`, `scripts/managers/game_manager.gd`, `scripts/master_world/world_spatial_audio_3d.gd` — The eight historical resources were `amb_onsen_water.ogg`, `amb_day_birds.ogg`, `svc_tea_kettle.ogg` and `svc_ramen_simmer.ogg`, each an AudioStreamOggVorbis with an OggPacketSequence. A baseline run with music and footsteps also retained the day music pair and a stone step WAV. Stopping a player can leave playback references in the mixer. Disconnect world signals, cancel fades and detach streams. On window close, save once, pause and wait for playback weak references to expire across frames before quitting. A 500 ms limit logs a warning if the driver stalls.
- `.gitignore` now excludes `Yumori-D5.*/` at any depth. Moved `scripts/living_artwork/Yumori-D5.5.6.1-VIP-Full/` (133 files) and `scripts/master_world/Yumori-D5.5.6-VIP/` (29 files) intact to `D:/Project/yumori-package-backups/D5.5.6.2-a32374d/`. Git shows the tracked files leaving the tree. No runtime references to either path or the 73 package import UIDs were found. 78 payload files matched official hashes. The remaining Kaede manifest matches after accounting for the official ticket handover correction from frame 1 to 2. The backup includes all sidecars, previews and notes.
- `docs/PROGRESS.md` records the results. Test scripts, logs and saves stayed outside the repository.

### Focused verification

Godot 4.4.1 on Windows with isolated APPDATA and saves, verbose logging enabled.

- PASS — At 15, 24, 30 and 60 fixed FPS, 32/32 normal and VIP visits across simultaneous and staggered seats showed drink/eat F0–F3 before one payment per visit. Staff finished handover before the fallback deadline. All seats cleared and 16 queued reservations were promoted. Configured duration was 3.4 s throughout. Wall time varies with controller ticks and the existing delta cap.
- PASS — Two three-guest runs at 30 FPS. Mugi and Kaede joined the queues after 2 s, walked to the freed slots and finished alongside four normal visits. Six full animations, six single payments and no remaining bookings. Guests waiting beyond the existing 2 s patience window can reselect a facility. Also checked cancelling both orders, cancelling the first seat only and hiding the server at both branches. Cancelled visits earned nothing and surviving guests completed.
- PASS — Verbose 180 s A2 route (seed 101) with both unlock toasts, Kaede crossing, one onsen payment of 120, one gift and duplicate claim rejected. No freed captures. Two world re-entries retained four spatial voices and one shutdown connection per world. Verified toast redraw, replacement, expiry and teardown during fades. Both headless close notification and native Windows WM_CLOSE during a music fade (OpenGL Compatibility, WASAPI) exited without errors, warnings, leaked instances or orphan names.
- PASS — Verified all 162 SHA-256 hashes after moving the packages. The six official manifests still resolve to 60 distinct 1024×256 RGBA sheets with 240 nonempty cells and transparent pixels, pivot (128, 241) and 60 lossless alpha-border imports. No changes under `assets/vip/` or `data/`.
- FAIL — A diagnostic script calling `SceneTree.quit()` directly bypasses the window-close drain. An early probe retained the day music pair. The final forced-quit probe reported an orphan `Ambience` StringName. The game uses the managed close path. Logs remain enabled.
- NOT TESTED — Physical Android, long-run throughput benchmarking, full regression and APK export.

## D5.5.6.3 — Android Back and safe shutdown (dev, base 6a42395)

### Changes

- `scripts/managers/game_manager.gd` owns OS Back and window close. Both automatic quit flags stay off. Back synchronously asks the visible HUD to consume one layer and returns immediately on success. An unconsumed Back or window close calls `request_shutdown()`. The guard precedes the save and prevents repeat saves during audio shutdown. Pause, await `AudioManager.finish_shutdown()`, then quit with the requested exit code. Reviewed `scripts/managers/audio_manager.gd` and retained its 500 ms timeout and warning. Background and resume notifications remain separate.
- `yumori_ui/hud.gd` shares `consume_back()` with keyboard cancel. The HUD no longer toggles engine quit flags while processing notifications. Shop overlays, attendance rewards, mastery, weekly chests and medals return to their underlying layer. VIP detail opened from the world marker returns to the world, matching its close button.
- `tests/test_achievements.gd`, `tests/test_weekly_quests.gd` and `tests/test_ui_integration.gd` propagate Back from the root and use managed shutdown with test exit codes. The UI test locates ModalRoot under the actual modal layer and still checks NinePatchRect. It prevents test data from being saved into restored paths. The only runtime SceneTree quit call is in GameManager. Other direct quit calls belong to separate test, simulation and legacy check scripts. Those runners can still bypass audio draining.
- `docs/PROGRESS.md` records the focused verification. No gameplay or save format changes.

### Focused verification

Godot 4.4.1 on Windows, isolated APPDATA and saves, verbose logs enabled.

- PASS — Simulated Back for shop chest and shop, VIP card, medal detail and list, weekly chest and quests, settings and building card. Zero saves and zero audio shutdowns while closing these layers. Simulated application pause/resume paused and resumed audio. World unload and re-entry kept audio available with four spatial voices.
- PASS — Repeated Back from the world during music fade, another shutdown request, close and pause yielded one successful save and one audio shutdown. A fresh process loaded the saved 37% music volume. Native Windows WM_CLOSE during fade with pending settings also saved once, drained once and exited with code 0. No leaked instances, audio resources, orphan names or timeout warnings in the final probes.
- PASS — Medals 104/104 and weekly quests 96/96. Four intentional temporary-file failures from save rollback tests remained visible. The UI integration assertions passed using an external copy that omitted deletion of test files. Initial direct test exits retained audio resources. All three managed reruns finished without resource warnings.
- NOT TESTED — Physical Android, device Back gestures, real Home/background/resume, full regression and APK export.

## D5.5.7 — VIP Discovery & Interaction (dev, base 7755206)

### Changes

- A2 shows one portrait notice after a successful natural VIP selection. Its six-second timer pauses behind a popup or tutorial and survives HUD redraws. The existing charm remains available through the scenic leg until departure. Tap handling uses the camera's ground tap, checks the billboard frame alpha and tests nearer guests only on a VIP pixel hit.
- Find closes the collection if needed and targets the live guest position once. HybridCamera3D adds an optional 0.65 s smooth transition within existing bounds. Pan, pinch, zoom or departure cancels it. Existing focus calls retain their defaults.
- The VIP journal keeps greeting and service status in memory only. The collection shows the active plan outside reception and uses the existing successful payment flag for satisfaction. Greeting displays a happy frame and the guest's line from data/vip_guests.json in the card. It never changes actor playback, controllers, service callbacks or rewards.
- Bound the modal opening tween to the modal and the shared thanks/medal expiry timer to its panel. This resolved freed tween targets during immediate Back and a retained SceneTreeTimer on teardown during a departure notice. No changes to managed shutdown, save schema, spawn rules, pity, cooldown, caps or payment logic.

### Targeted verification

Godot 4.4.1 Windows headless, isolated APPDATA and saves, fixed 60 FPS, verbose logs. Probes stayed outside the repository.

- PASS — All six variants at both 720×1280 and 720×1600 with simulated safe insets. Verified arrival bounds against HUD groups, redraw identity, offscreen find, zoom and bounds, pan/pinch interruption, body and charm taps, popup priority, simulated OS Back, repeated find and greeting, disabled second greeting, dialogue, unchanged economy export and VIP journal, collection close and departure cleanup. Also tested a nearer overlapping rabbit and the main onsen tap.
- PASS — Forced arrivals, demo suppression, live state cleared on load, stale find feedback and teardown with a notice visible. Final input tests used Godot input parsing for touch-to-mouse emulation on buttons. Direct viewport touch injection alone bypassed that emulation.
- PASS — Natural Akari route, seed 101 with facilities unlocked. Arrival lasted 361 physics ticks. Observed seeking and in-service states, greeted during drink and retried on the bridge. One tea payment of 355, one private bath payment of 348, one VIP gift, duplicate claim rejected and departure at 94.75 s. A separate ungreeted run also granted one gift.
- PASS — Final managed exits had empty stderr and no freed captures, tween warnings, leaked instances or orphan names. Git diff whitespace check passed.
- FAIL — No outstanding failures in the targeted checks.
- NOT TESTED — Physical Android, visual review on a rendered device, natural selection of each of the other five VIPs, full regression and APK export.

## D5.5.8 — VIP friendship and postcards (dev, base c43efa3)

### Changes

- Added data/vip_friendship.json and six original 615×410 PNGs in assets/vip/postcards/ with Godot lossless import sidecars. Verified the seven source hashes against the extracted archive. The HTML, overview, prompt and archive remain outside the repository.
- scripts/managers/vip_visitors.gd reads the optional tier table and guest text once. The visit remembers its initial tier for greetings. Until GameManager confirms the existing save, the journal excludes the one pending increment, even after departure. A newly earned tier joins the existing thanks once. No second save, persistent friendship fields or change to gift creation.
- scripts/systems/ui_integration_api.gd derives unlocked text, next goals and postcard totals from individual records by ID. yumori_ui/hud.gd adds Kỷ niệm to met guests and a scrollable reader with on-demand aspect-preserving art. Close and Back restore the VIP list or marker card. No changes to the camera, world, animation, managed shutdown or medal rules.

### Targeted verification

Windows desktop, Godot 4.4.1, isolated APPDATA, verbose logs and external probes. Final headless runs passed 695/695 checks at 720×1280 including transactions and 368/368 at 720×1600 for data and UI. The two suites overlap.

- PASS — All six IDs unseen and met at 0, 1, 2, 3, 4, 5 and 6. Verified Mới gặp, Khách quen, Bạn thân and Tri kỷ, note retention, letter, image, PS, remaining goals and both counters through 0/6–6/6. Reloaded a legacy-format fixture with Hana at 3, Mugi at 8 and one pending ticket gift. No new gifts or load announcements. Checked missing configuration and missing art with the gift still claimable. Species count stayed at 20 and the 16 medal entries matched before and after the matrix.
- PASS — For each guest compared 0→1, 2→3 and 4→5 against the VIP manager from c43efa3. Matched records including first_created, pending gift payloads, daily count, pity, cooldown, balances and ticket inventory. Tested wrong facility/service, zero payment, duplicate callbacks, repeated greetings and claims, reload, unchanged in-visit greeting and the next visit’s special line. Hana 5→6 produced ordinary thanks only.
- PASS — Four intentional temporary-file errors covered payment retry, failure through departure and claim rollback. No premature tier, duplicate notice or extra increment. Managed shutdown logs had no unexpected errors, freed captures, orphan names or leaks.
- PASS — Both simulated safe areas, list scroll restoration, close and Back, marker → memory → card → world, guest departure while reading, and the D5.5.7 discovery input probe. Reviewed OpenGL desktop captures of the list, Hana letter and active card at 720×1280. Verified 3:2 layout for all six images at both sizes.
- FAIL — No outstanding failures in the executed game checks.
- NOT TESTED — Interactive Preview.html controls. Browser policy blocked file:// navigation. Inspected the HTML source and exercised the thresholds in Godot. No physical Android, full regression, long benchmark, APK export or release.

## D5.5.9 — VIP postcard album and profile covers (dev, base f27442b)

### Changes

- Added data/vip_album.json and assets/vip/postcards/festival.png with its Godot .import sidecar. Verified both source hashes against the package. The 1536×1024 image uses the same lossless parameters as Hana. Both export presets already include data/*.json. The six personal postcards and friendship text are unchanged.
- scripts/managers/vip_visitors.gd validates the six distinct catalog IDs once, resolves artwork from committed friendship tiers and normalizes the optional state.vip.featured_postcard_id on load. A cover change uses one existing GameManager save, restores the previous ID on failure and only signals success after the write. No save version change, bonus flag, new VIP or additional reward.
- scripts/systems/ui_integration_api.gd builds the ordered tiles from unlocked memories, exposes the shared letter at 6/6, resolves the profile cover and routes selection through the VIP manager.
- yumori_ui/hud.gd adds the album inside the existing collection or profile panel, reuses the reader and keeps the default guest house when there is no usable cover. Back and Quay lại share navigation. Defer redraw until the touch finishes and restore scroll after proportional images have acquired their layout heights.

### Targeted verification

Godot 4.4.1 on Windows with isolated APPDATA and saves, external probes and verbose logging.

- PASS — Headless 92/92 at each of 720×1280 and 720×1600 at both 60 and 30 fixed FPS. Legacy 0/6, 5/6 and 6/6, all six at three successes, invalid cover types and IDs, reversed ordering, missing, malformed, empty and duplicate catalogs, hidden guests and lock guidance. Missing texture fixture kept the default profile image and disabled selection.
- PASS — Nagi 2→3 remained at 5/6 through failed save and departure. Retry and reload gave 6/6 with one ordinary gift. A pending gift allowed selection. Tested claim guard, duplicate taps, Hana → festival → reload → remove → reload, one save per change, cache and UI rollback and unchanged featured medal. Each album run intentionally failed four temporary-file writes. No unexpected errors or leaks at managed shutdown.
- PASS — Simulated touch input reached the last tile, cover and profile controls. Verified Back from album, profile and marker, clearing the stack on close, and returning to list offset 250 and album offsets 425/282 after a failed save and reopening. Earlier synchronous redraw and premature scroll restoration failed these probes. Final reruns passed. D5.5.8 data and layout probe passed 368/368 at 720×1280.
- PASS — Reviewed desktop OpenGL captures at 720×1280 for locked and complete grids, festival artwork, letter and profile. Static export-filter check only.
- FAIL — No outstanding failures in the executed checks.
- NOT TESTED — Android emulator, physical Android, full regression or packaged APK. No release or video.

## 2026-12-20 — A2.1 northern landscape pilot, local review

Base dev and remote dev 521d718f9323d4edd661f19d0e8e006b921d060d. Working tree initially clean. No commit or push. Stop for visual review before expanding.

- The north courts use procedural warm flagstones, flush stair detailing, two interrupted rows of bevelled stone meshes with projected nav obstructions, moss, planted pockets and contact shadows. Walking elevation stays flat. The stairs are a surface treatment. Existing art supplies the rock faces and the narrow bamboo pour. Rear pool stones are taller than the front rim. The retaining walls remain partly hidden by the tub plantings.
- Replaced the periodic perimeter trees and extra randomized pine grid with fixed clusters. Tree carves follow the remaining trunks. The distant meadow continues behind the sparse perimeter. No changes to the layout JSON, 18 IDs, bridges, camera, economy, service, save or movement code.
- The upper stream uses longitudinal UV from the falls through C2 and blends back downstream. Bath and private tub shaders are separate. Koi unchanged. GL Compatibility showed the concept_stream override and advancing sim_time. In the 720×1280 debug sequence, mean RGB at x354..367, y435..539 went from (109,175,139) for bed to (93,161,140) with tint, unchanged to rounding with glints and foam, then (98,158,133) after alpha. Tint reduced brightness and alpha introduced the ground colour. No evidence of a source_color defect. Frames were sequential with moving water.
- External review folder C:/Users/duong/Documents/ChatGPT/yumori/ contains Yumori-A21.html, original1280/1600, after1280/1600, probe scripts and logs. Godot 4.4.1 Windows OpenGL Compatibility, isolated APPDATA and 18 active buildings forced in memory. 14 matched views at each size, including day, night, HUD, four corners and zoom levels. Map uses debug ortho 130. Structure hides foliage and CPU particles. Other comparison frames retain gameplay. The original folders also contain the five debug water passes.
- PASS — PNG sizes, render logs, wheel and koi movement checks, bathers, six connected nav queries including both directions over C2, synthetic camera pan and touch projection with HUD hidden at both sizes. C2 opposing pair crossed 2/2 with zero reported deck and rail error. Full bath queue reservation checks passed in the forced-active B1 run.
- FAIL — 30 FPS production stress, C1 2/4 and adapted C2 1/4. With the original concept_slice script loaded into the same scene both reached 2/4. Both script versions also failed the legacy 540×1200 max zoom assertion. These are script comparisons, not a pristine second checkout. B1 at 24 FPS reported the same 16 distinct failures in 141 checks with each script. Forcing all sites active produced 225 checks with failures including a missed main bath towel, cancellation, payment and cleaning recovery. Some headless probes reported resource leaks at exit. Gameplay fixes remain outside this pilot.
- NOT TESTED — physical devices, APK, HUD touch routing, full visual coverage of all queued guests, long-run performance and full regression. Visual match to V2 pending review. Far corners remain sparse.

### Art follow-up for the pilot

Use village U right and V down, light from upper left. Opaque seamless warm stone 4×4 m tile, UV origin upper left. Moss transition 2×0.6 m and soft contact shadow 2×1 m use centred flat RGBA decals. Modular wall top, face, base, corner and end caps need 1 m matching edges, 0.9 m depth and heights 0.65 and 1.1 m, bottom centre pivot. Wide stairs 2.75×1.85 m with five treads and matching side caps need flush bottom centre alignment. Waterfall cliff wings 4×3 m and wet shore rocks 1.5×0.85 m need bottom centre pivots and transparent silhouettes. Match adjacent ends and keep foam independent. Existing stone_deck is arched, the garden stair is a perspective sprite, and terrain/steps is a set of loose stones. These are not final modular assets.

### A2.1 follow-up — flower flicker, torii and both riverbanks

Separated coplanar edge flowers, rock groups and the waterfall backdrop. Removed the extra garden stair cutout in front of the torii while keeping the shrine artwork. Replaced alternating isolated stones with four static MultiMesh batches along both mesh edges across the river. Narrowed the muddy ground mask and kept the bridge decks clear. No change to the water collision, navigation cuts or building positions.

Windows GL Compatibility 720×1280 and 720×1600, external gallery Yumori-Banks.html. Inspected both bridges, shrine, upper and lower reaches. Eight-frame pan sequences and close zoom at both edge flower clusters, south sakura and waterfall. No recurring stripes observed in sampled regions. Six navigation queries returned paths. Physical device rendering and repeat full gameplay stress tests not covered by this follow-up.

### A2.1 follow-up — ryokan facade and main bath turnover

Removed the detached stair sprite from both inns and enlarged their facades by 12% with the lantern anchor following the artwork. The bedding, staff, service points and navigation are unchanged. Disabled the three preview animals by default and gated them behind a disabled guest spawner. Previously they reserved physical seats without a booking or checkout. No economy, timer or save changes.

Godot 4.4.1 GL Compatibility 720×1280 renders in inn1280. Separate headless run using the normal guest spawner and isolated APPDATA at 30 FPS for 4,500 frames recorded 8 entries and 8 exits by 7 distinct guests, 150–159 frames per visit, no reserved seats at start or end. The headless run reported leaked objects and 8 resources at shutdown. See rotation1280.log in the external review folder.

### A2.1 follow-up — walking clearance and west inn blossoms

Replaced the small circular building cuts with chamfered footprints derived from the active layout, retaining small signs on unbuilt plots. Added clearance around garden stones, retaining stones, bank rocks, shrine posts, bathhouse and koi. The river margin tapers at bridge approaches. Service animations still own the final steps into a seat. Shifted the west cherry trunk 0.72 m behind the inn, separated its layers and synchronized blossom motion. Gusts affect amplitude while the canopy phase rate stays stable.

External walkFinal.log, Godot 4.4.1 headless at 30 FPS with all facilities active. 11/11 controlled guests reached their targets within 540 frames, including one on each bridge. Paths from the entrance reached 70/70 entry, exit and queue markers within 0.30 m horizontally. In navlive1280.log seven main bath visits entered and left in 150 simulated seconds. Headless teardown still reports leaked resources. Yumori-Walk.html shows sampled GL Compatibility frames of the west inn detour and 12 blossom frames at wind time 3600 s. The shorter render sequence is for visual inspection only. Simultaneous bridge stress and physical devices were not retested.

### A2.1 follow-up — guest cadence and facility card

Kept the normal 0.88 m walk cycle through the final approach, precision steps and bridge yielding. Travel speed, service clocks and payment rules are unchanged. The direct facility panel now refits when wrapped labels propagate their measured minimum height.

Windows Godot 4.4.1, isolated test profiles. The same 4 m Shiba approach at 30 FPS formerly changed leg frames every tick at the end. After the change the intervals stayed at 6–8 ticks. A 0.30 m precision step changed frames once instead of six times. Guest locomotion checks and 960 tub projections passed at both 30 and 60 FPS. Three A5 assertions expected stationary staff at the inn, souvenir shop and mill despite registered walk actions. Headless teardown reported resource leaks. GL Compatibility 720×1280 and 720×1600 showed Maple Tub #2 level 308 at 280 px high instead of the earlier 1567 px. Tested all four quantity modes, closing, a construction card and a simulated x10 purchase to level 318 with 314 px confirmation height. External captures in paid1280 and cardAfter1600.

### A2.1 follow-up — mill maintenance

Reduced and aligned the local bank stones around the wheel axle to reveal the mill doorway. The otter now walks from its layout home to a single repair stance facing the fixed wooden paddle at the lower right of the wheel, then inspects, hammers, oils and walks home. The wheel keeps rotating. No layout or economy change.

Godot 4.4.1 GL Compatibility 720×1280 at 30 fixed FPS, isolated profile. Captured all four frames of each maintenance action in millAfter. Observed return to idle at frame 277 and minimum horizontal axle clearance of 1.35 m with no payments. The contact point is on the stationary timber, clear of the rotating blades.

### UI follow-up — staff rank and completion banner

Wrapped flow labels now expand horizontally into the remaining row width beside icons. Windows GL Compatibility at 720×1280 and 720×1600 showed the untrained status and completed expansion goal on one line. Also reviewed mixed ranks, incomplete goals and zone requirements using isolated state. External captures in labels1280 and labels1600. D5.5.1 passed 8/8. D5.5.2 passed 3/7, with the same failures 2, 3, 4 and 7 when rerun against the pre-change label helper. No mastery or economy logic changes.

### Việt hóa giao diện và dữ liệu hiển thị

- Dịch tên, mô tả và nhãn của 18 công trình, 7 nhân viên, 20 loài khách, 9 khu vực cùng các dịch vụ, nhiệm vụ và phần thưởng. Giữ tên riêng của khách. Các màn mở rộng và yêu cầu mở khóa dùng chung tên khu vực từ dữ liệu.
- Việt hóa bảng nâng cấp, hồ sơ, hướng dẫn, cài đặt, tiệm, khách quý và thông báo. Lượt chơi mới mặc định dùng tiếng Việt. Giữ lựa chọn ngôn ngữ trong bản lưu cũ.
- Đối chiếu 10 tệp JSON với Git, chỉ 144 chuỗi hiển thị thay đổi. Kiểm tra trên Godot 4.4.1 Windows với hồ sơ riêng, chụp 12 màn và thẻ ở 720×1280 trong thư mục kiểm tra viet1280 ngoài dự án. Bộ D5.5.1 đạt 8/8, gồm tương thích bản lưu cũ và bố cục 720×1280, 720×1600.

### A2.2 · Thung lũng onsen theo Concept V2

Triển khai trên dev từ a1f628a. Giữ nguyên 18 vị trí công trình, hai cầu, camera chơi, kinh tế, lưu game, tốc độ và nhịp dịch vụ. D5.6 vẫn hoãn. Gói nguồn có sẵn giữ nguyên. Chép 24 PNG cùng 24 tệp import vào assets/concept_a/a22 cho cảnh mặc định.

- A2.2.1 và A2.2.2 — data/world_layout_a21.json, scripts/master_world/master_river_3d.gd, scripts/a2/concept_slice.gd và shaders/master_world/concept_stream.gdshader. Dùng 35 điểm gốc, 434 mẫu theo chiều dài cung, một cache cho mặt nước, bờ, va chạm, mask và navigation. Giữ nguyên tim suối tại cầu, thu khoảng khoét theo nửa bề rộng mặt cầu 0,90 m. Pha dòng chảy tích phân theo tốc độ, đáy neo theo thế giới, bọt theo khúc cua, vòng loang tại thác và bánh cối.
- A2.2.3 — THỬ NGHIỆM, preview_north_steps tắt mặc định. Một lối ở U −11, V −11,24 với bốn bậc 0,15 × 0,40 m và chiếu nghỉ, dốc trở về nền. Dùng chung cao độ cho ramp bake và chân khách. Đã nắn lỗi phép chiếu xuống navmesh kéo khách khỏi dốc trong scripts/living_artwork/animal_behavior_controller_3d.gd. shaders/master_world/concept_ground.gdshader bỏ sọc tại lối thử khi bật. Chưa nâng hai sân, chưa đồng bộ toàn bộ root, nhân viên, marker, phục vụ, hit test và chiếu chạm theo Y. Bản chơi vẫn dùng nền phẳng ngoài cầu.
- A2.2.4 — Cụm cây và vách theo vùng, đồi 3D, MultiMesh, phên hoa, khăn, guốc, vòi tre, giỏ yuzu, củi và đèn. Bỏ cụm đá và carve đồng loạt hai bên cửa, lùi tre khỏi mái cối, hạ đá quanh trục, làm tối đá sau thác vào đêm.

Kiểm tra Godot 4.4.1 Windows GL Compatibility, RTX 3050 Ti Laptop, hồ sơ tạm riêng khởi tạo cùng kịch bản. Ảnh ngoài repo tại Downloads/Yumori-A2.2-Godot-4views.png. Khung trên phải dùng camera QA nhìn nghiêng và đặt khách trên bậc thử. Lượt đi bộ được đo riêng. Nhật ký trong %TEMP%/yumoriA22check.

- PASS — Trước và sau đều đạt 70/70 đường từ cổng đến entry, exit và Q với sai số ngang cuối ≤ 0,30 m. Bốn khách đối hướng qua hai cầu đều tới đích, mỗi khách qua một lần ở 30 FPS mô phỏng. Không phát hiện mép gập. Hai tâm rộng 2,65 m, trị tuyệt đối tích vô hướng tiếp tuyến với trục cầu < 0,000001. Bốn đầu cầu |Y| < 0,000001 m. Cửa ra guest_house_2 cách nước 1,70 m.
- PASS — Một khách vào bể, ngồi ổn định, rời bể. Rái cá đi kiểm tra, sửa, tra dầu và trở về nghỉ, cách mép nước tối thiểu 1,08 m. Gọi xử lý chạm tại nhà trọ mở popup. Đổi zoom và bốn góc mặc định/xa trong giới hạn, khởi đầu và đủ công trình ở 720×1280, 720×1600. Biên nhìn xa nhất đo được U ±33,875 và V −70,31 đến 72.
- PASS cục bộ — Khách đi hai chiều qua lối thử, đỉnh Y 0,60 m, sai số so với ramp < 0,001 m. FAIL tiêu chí toàn cảnh cao độ, giữ cờ tắt. Chưa xác minh tiếp xúc chân trên từng mép bậc trong mọi hoạt ảnh.
- Đã render 24 ảnh so sánh thác/cối, C2, hồ và C1/cổng ngày và đêm tại sim_time 0, 30, 3600 s. Các ảnh thay đổi và độ sáng trung bình mỗi nhóm chênh dưới 0,3/255. NOT TESTED — chạy liên tục một giờ, nhấp nháy giữa mọi khung, chạm trên thiết bị và Android thật.
- Góc hồ 720×1280 cùng zoom, tắt VSync, 45 khung làm nóng và 90 khung đo. Trước → sau lần lượt 233 → 260 draw calls, bộ nhớ tĩnh Godot 71,44 → 72,95 MB, trung vị khoảng thời gian giữa hai process_frame 2,449 → 3,069 ms, p95 12,821 → 13,581 ms. Đây là một lượt đo trên Windows, không đo riêng GPU.

### A2.2.3 R2 · Hai sân phía Bắc trong bản chơi mặc định

Bản sửa trên nhánh dev từ 3785577 thay thế phần thử nghiệm A2.2.3 ở trên. Cảnh chính dùng địa hình mới ngay khi tải, đã bỏ cờ preview và mặt phẳng dẫn đường xuyên dưới hai sân. Giữ UV của 18 công trình, dữ liệu suối 35 điểm, cầu, đường bờ, nhịp chơi, save và giao diện. D5.6 tiếp tục hoãn.

- `terraced_ground.gd` lấy tim lối từ lane_02 và đầu cầu Đông từ layout. Hai lối rộng 3,26 m, bậc sâu 0,40 m. Lối dưới ở UV (−10,4133 / −11,24) có 4 bậc × 0,15 m. Lối trên ở (−11 / −22,32) có 5 bậc × 0,144 m. Đường lane_03 về Y 0 ở U 3,87 trước đầu cầu U 4,20. Mặt bậc và collider trùng nhau. Chân khách đi theo dốc liên tục, chênh tối đa 0,075 m so với từng mặt bậc.
- `concept_slice.gd` tách tọa độ ngang khỏi cao độ, dùng chung mặt đất cho công trình, ô chưa xây, hàng chờ, điểm phục vụ và đạo cụ. Navmesh dùng ramp, chặn vách, lấy lại Y theo mặt sân sau khi bake với cell_height 0,05 m. Khách và nhân viên dùng truy vấn theo world, giữ độ cao riêng khi trên cầu hoặc sử dụng dịch vụ. Camera bắt tia vào collider địa hình và bù độ cao khi lấy nét.
- Kè đá xếp lệch có rêu và bóng chân. Phía Nam có đế lát, rãnh và bồn cây thấp ngoài lối. Đã bỏ sọc bậc giả và gò SphereMesh. `valley_rim.gd` nối các dải sườn quanh thung lũng, chừa khoảng ở thác, cửa suối và cổng. Cụm cây và đá a22 dùng MultiMesh theo vùng, chân đặt tại đỉnh lưới trên sườn với bóng cục bộ.

Kiểm tra bằng Godot 4.4.1 Windows GL Compatibility. Khởi động trực tiếp main scene riêng cho save mới 8 công trình và bản sao save tạm A2.2 đủ 18 công trình, cả hai đều chạy không có lỗi. Các lượt đo tiếp theo dùng công cụ ngoài repo để tải cùng cảnh chính, chọn đích, gửi sự kiện chạm và ghi vị trí. Không đổi tốc độ, khoảng kết thúc, góc camera hay zoom chơi.

| Vị trí | Y nền và gốc công trình hoặc ô đất (m) | Y entry, exit, điểm phục vụ (m) |
| --- | ---: | ---: |
| main_onsen | 0,00 | 0,00 |
| private_bath, private_bath_2, private_bath_3 | 0,60 | 0,60 |
| guest_house, reception_2, guest_house_2 | 1,32 | 1,32 |

- PASS — Theo dõi cùng một thỏ đi từ sân hồ (0,00 m), qua giữa lối dưới (0,299 m), tới private_bath_2 và ra khỏi bồn (0,600 m), qua giữa lối trên (0,953–0,968 m), tới và rời guest_house (1,320 m). Lúc xuống đo được 0,963 m và 0,303 m ở giữa hai lối rồi 0,00 m tại sân hồ. Tắm và ngủ đều hoàn tất. Gốc nhân vật theo tư thế riêng khi tắm (mẫu 2,429 m) và ngủ (1,350 m). Sprite3D của thỏ có Y cục bộ 0 m và offset hình −15 px. Sáu chặng đi bộ kiểm tra riêng đều tới đích.
- PASS — Mỗi save đạt 70/70 đường từ cổng tới entry, exit và hàng chờ. Sai số ngang cuối lớn nhất lần lượt 0,00161 m và 0,000075 m, giới hạn 0,30 m. Sai số Y cuối của navmesh lần lượt ≤ 0,06781 m và ≤ 0,00436 m. Lấy mẫu dọc đường cách nhau tối đa 0,06 m, không thấy lối ngầm hoặc đường cắt vách. Nội suy của navmesh trên dốc còn lệch mặt đất từ −0,071 tới +0,096 m trên save mới. Chân khách lấy Y từ địa hình. Cả 10 lần mở thêm từng công trình và bake lại đều giữ 70/70.
- PASS — Bốn khách qua hai cầu theo cả hai chiều, mỗi khách hoàn tất một lượt. Bốn đầu cầu có |Y| < 0,000001 m. Trục cối quay từ 0,264 tới 0,660 rad trong lượt đo.
- PASS — Chạm bằng InputEventScreenTouch ở 720×1280 và 720×1600. HUD chọn đúng cả hai nhà trọ, private_bath và private_bath_3 trên mỗi kích thước. Nâng guest_house từ cấp 5 lên 6 trong save tạm, lưu và nạp lại đúng cấp, Y cửa vẫn 1,32 m.
- Ảnh ghép ngoài repo ở `Downloads/Yumori-A2.2.3-R2-Godot.png`. Theo thứ tự đọc là khách đang đi ở bậc dưới và bậc trên, rìa cây và hồ nhìn về chân kè. Cả bốn ảnh dùng camera chơi 720×1280, size 21,5. Nhật ký ở `%TEMP%/yumoriA22check/R2`. Chưa kiểm trên Android thật hoặc chạy hồi quy toàn bộ.

### A2.3 · Ba mạch nước ngoài rìa

Nhánh dev từ 1617518. Giữ nguyên UV trong `data/rim_springs.json`. Mỗi khe lấy Y từ tam giác sườn R2 tại các mốc, hạ mặt nước 0,035 m rồi tạo lòng, bậc rơi và hõm cục bộ. Không cộng thêm Y của sân. Cắt bớt cây che khuất sau khi tính transform để giữ chuỗi số ngẫu nhiên của rừng. Dời ba cụm trang trí có sẵn dọc trục U, giữ nguyên V. Vách Bắc từ (−13 / −36,91) tới (−16,4 / −36,91), tuyết tùng từ (−8 / −39,73) tới (−6,5 / −39,73), cây lá vàng phía Đông từ (23 / 11,31) tới (21,6 / 11,31).

| Khe | Y mặt nước tại các mốc từ nguồn xuống chân dốc (m) | Loop từ 0 | Mức gần |
| --- | --- | ---: | ---: |
| Bắc · Tuyết tùng | 3,888 → 3,163 → 2,101 → 1,984 → 1,350 | 19 s | −10 dB |
| Tây · Hoa anh đào | 2,199 → 1,953 → 1,267 → 0,920 → 0,511 | 23 s | −12 dB |
| Đông · Rừng tre | 2,018 → 1,204 → 0,526 → 0,141 | 17 s | −13 dB |

- `valley_rim.gd` và `rim_spring.gd` chia nhỏ tam giác gần dòng, tạo hai bậc đá phiến phía Bắc, lạch nông có hoa và cánh trôi phía Tây, tia mảnh cạnh diên vĩ phía Đông. Shader dùng chiều dài 3D, đáy neo theo thế giới, hai lớp gợn, vệt bọt và vòng nước tại chân bậc. Dùng sim_time, night, giảm chuyển động và chất lượng đồ họa của game.
- `rim_spring_audio.gd` dùng tối đa hai player trên bus Ambience, một nguồn chính và một nguồn đang tắt. Đo từ tâm nhìn tới đoạn UV gần nhất mỗi 0,125 s. Giữ mức gần tới 3 m, giảm dần về 0 ở 11 m, chuyển trong 0,9 s. Dùng chung công tắc Suối và thác. Ba OGG mono 44,1 kHz và JSON khớp gói gốc. Thư mục gói người dùng đặt sẵn trong repo được giữ lại với .gdignore và mục loại trừ trong .gitignore. Không import MP3 hoặc tài liệu.

Kiểm tra Godot 4.4.1 Windows GL Compatibility, dùng hồ sơ tạm và công cụ ngoài repo trong `%TEMP%/yumoriA22check/A23`.

- PASS hình học — Mẫu dọc tim và ở 60% bán kính hai bên đều trên lòng, không có đoạn tăng Y. Mép ngoài lồng vào đất tại bờ. Khoảng cách nhỏ nhất từ đỉnh lưới nước tới vùng đi bộ lần lượt 0,957 / 0,905 / 0,922 m. Sai số UV sau biến đổi dưới 0,000005 m. Không thêm collider hoặc vùng dẫn đường.
- PASS hình ảnh — Đã kéo bằng InputEventScreenDrag ở 720×1280 và 720×1600 tới UV (−10,7 / −40), (−26 / 11,4), (25 / 10,4). Góc và mức zoom mặc định. Hai khung cách nhau 14 bước mô phỏng có chuyển động trên cả ba dòng. Lấy năm điểm mỗi mặt cắt, nhận diện màu nước ở 82/97, 72/97 và 41/73 mặt cắt sau khi kéo trên cả hai kích thước. Đã xem khe tre ban đêm. Ảnh ghép cắt từ ba khung 720×1280 ở `Downloads/Yumori-A2.3-Springs-Godot.png`.
- PASS âm thanh — Nghe bản thu bus Master và thử phát sát cuối mỗi loop, cả ba đều chạy tiếp qua điểm nối. Khe tre gần −13 dB, ở 7 m còn −19 dB, giữa làng không còn nguồn khe hoạt động. Tắt và bật Ambience, đổi âm lượng, tắt và bật Suối và thác, tạm dừng game và mô phỏng thông báo Home/resume. Sau tháo world còn 0 player của khe, vào lại có 2 player dùng luân phiên và 1 nguồn phát khi ở gần.
- PASS R2 — 70/70 đích ở save mới và 70/70 ở bản sao save đủ 18 công trình. Sai số ngang cuối lớn nhất dưới 0,002 m. Cao độ sân hồ, bồn và trọ vẫn là 0 / 0,60 / 1,32 m. Bốn lượt đi hai chiều qua hai cầu thành công, cả bốn đầu cầu có |Y| dưới 0,000001 m. Cối vẫn quay. Không đổi sông chính 35 điểm, camera, kinh tế, tốc độ hoặc save. D5.6 tiếp tục hoãn.
- Phạm vi kiểm tra giới hạn ở desktop. Chưa chạy trên Android thật hoặc chạy hồi quy toàn bộ.

### A2.3 · Bỏ viền nâu đen ở ba khe nước

Đã gỡ màu nâu ở đỉnh lưới và lớp sỏi tối trong shader nền. Cỏ sườn đồi giữ màu tới mép nước. Hình học, đá trang trí, chuyển động nước và âm thanh giữ nguyên. Đã render cả ba khe ở 720×1280 và 720×1600 trên Windows, kiểm tra thêm khe tre ban đêm. Ảnh ghép mới ở `Downloads/Yumori-A2.3-Green-Banks.png`.

### A2.4.1 · Hậu tố tiền sau hàng tỷ

- `scripts/core/big_number.gd` chỉ đổi hai dòng cuối của format(). Giữ ngưỡng 100000, độ chính xác và làm tròn trước khi chọn hậu tố. Sau b là c, d, e… z, aa… zz, aaa. Hai hậu tố k và m lặp lại ở 10^36 và 10^42 theo yêu cầu.
- Đã rà HUD, tiền bay, mua và nâng cấp hàng loạt, shop, offline, hồ sơ và thưởng. Các chuỗi rút gọn dùng chung BigNumber. Không thấy bảng hậu tố cũ riêng cần thay. Không sửa toán, giao dịch, giá, tiến trình hay định dạng save.
- PASS — Godot 4.4.1 Windows headless, `tests/test_big_number_and_idle_economy.gd` trên hồ sơ tạm. Đủ 17 mốc, 5 ca làm tròn sang bậc kế, dấu âm, /s và lưu/nạp. Số dư 9,99999 × 10^2108 và giá 10^2109 cùng hiện 1zz. Giao dịch bị từ chối và số dư gốc giữ nguyên khi nạp lại. Đã bổ sung điều kiện mở private_bath_2 theo dữ liệu game vào hồ sơ kiểm thử cũ và chờ AudioManager đóng trước khi thoát.

### A2.4.2 · Ánh sáng và chu kỳ ngày đêm trong gameplay

- `scenes/a2/concept_a_slice.tscn` bật tự chạy 900 giây theo xác nhận mới. Bình minh 0–120 giây, ngày 120–540, hoàng hôn 540–720 và đêm 720–900. Vào lại cảnh bắt đầu ở ban ngày (giây 315). Không lưu giờ vào save. Không sửa kinh tế, tốc độ, camera, HUD, âm thanh hoặc cao độ R2.
- `scripts/hybrid_3d/hybrid_environment_3d.gd` giữ tín hiệu đổi pha và nội suy ánh sáng. `scripts/a2/concept_slice.gd` lưu sẵn tham chiếu và đồng bộ vật liệu khi hệ số đổi, khoảng 10 lần/giây trong lúc chuyển sáng. `scripts/a2/valley_light_mask.gd` dùng chung một mặt nạ 512×768 cho bóng chân, tán, hiên và đèn. Chỉ cập nhật lại khi trạng thái xây thay đổi. LOW và giảm chuyển động giữ đốm nắng tĩnh.
- `shaders/master_world/` cập nhật concept_ground, concept_stream, rim_spring, concept_bath, concept_tub_water và concept_koi_pond. Thêm valley_facade cho cửa sổ, đèn vàng và valley_water để mô phỏng màu trời, ánh đèn trên nước. Không thêm đèn động riêng cho từng nhà.
- PASS — Godot 4.4.1 Windows GL Compatibility, hồ sơ thử riêng. Đã xem hồ chính và sân Bắc ở cùng góc và zoom qua bốn pha. Ảnh `Downloads/Yumori-A2.4-Godot.png` theo thứ tự bình minh, ngày, hoàng hôn, đêm. Đã thử chuyển từ ngày sang hoàng hôn trong gameplay, nạp cảnh giữa hoàng hôn (hệ số 0,5), pan/zoom, LOW, giảm chuyển động và bóng trước/sau xây trên GL. Kiểm tra đọc lại texture sau xây dùng GL vì renderer giả headless trả dữ liệu cũ.
- PASS — Mô phỏng 9.000 bước 0,1 giây, số bước từng pha 1.200 / 4.200 / 1.800 / 1.800. Về đúng bình minh ở giây 900. Sai lệch hệ số đêm giữa môi trường và 21 vật liệu bằng 0. Ban ngày ổn định không gửi lại hệ số.
- PASS — Đo cùng góc hồ chính ban ngày, 720×1280, zoom 21,5, RTX 3050 Ti Laptop, tắt VSync, bước mô phỏng cố định, lấy 120 khung sau 45 khung làm nóng. Trung vị lệnh vẽ 338 → 285, khoảng cách thời gian giữa hai khung trung vị 5,22 → 3,29 ms, p95 19,65 → 13,44 ms. Kết quả chỉ đại diện cho lượt đo trên máy này.
- NOT TESTED — Android thực tế, APK và hồi quy toàn bộ. D5.6 vẫn hoãn. Dừng ở A2.4.2, chỉ thay đổi local trên dev.

### A2.5 · Đêm ở thung lũng

- Làm trên dev từ `8068acd`. Giữ nguyên gói người dùng trong `Yumori-A2.5-Night/`, thêm `.gdignore` ở đó để Godot bỏ qua bản nguồn, hai ảnh tham khảo và prompt. Đã đưa 12 PNG RGBA và thiết lập import vào `assets/night25/` (lọc linear, sửa viền alpha, mipmap). `data/night25.json` lưu điểm thực tế. Preset đã gồm all_resources và data/*.json.
- `scripts/a2/concept_slice.gd`, `night_garden.gd`, `valley_light_mask.gd`, `valley_rim.gd` và `forest_fireflies.gd` quản lý đèn, vùng sáng sân và đom đóm. Shader trong `shaders/master_world/` gồm concept_bath, concept_ground, valley_water, valley_facade, paper_lantern, lantern_halo và forest_fireflies. Giữ nguyên sprite khách và nhân viên vốn đã rõ. Không sửa thời lượng 900 giây, giao dịch, save, camera, UI, âm thanh, địa hình hay điều hướng.
- Đếm trong cảnh đã mở 18 công trình được 54 đèn riêng, gồm 26 đèn sân trên mặt R2, 4 đèn trụ cầu, 9 đèn hiên, 2 đèn đỏ trên cổng và 13 đèn cũ được dùng lại. Không tính đèn vẽ liền trong ảnh nhà. Giữ 26/36 điểm gợi ý sau khi dời hoặc bỏ điểm gần hàng chờ, bụi cây, đèn cũ và mép đường. Ở hồ sơ mới có 20 đèn đứng kể cả cầu và 6 đèn treo của bộ A2.5. Đèn và dấu sáng theo nhà chỉ hiện khi đã xây. Một MultiMesh đom đóm cho 6 cụm trên lưới rìa thực, 30 con ở HIGH, 12 ở LOW. Ban ngày ẩn và giảm chuyển động thì đứng yên.
- PASS — Godot 4.4.1 GL Compatibility Windows, 720×1280, hồ sơ tạm. Đã xem hồ chính, sân Bắc, hai cầu, quầy Nam và mép suối. Bốn khách vào tắm, ổn định rồi rời hồ. Mô phỏng đủ 900 giây theo 9.000 bước, thử chuyển ngày sang chiều khi chạy, LOW, giảm chuyển động, pan/zoom, kích hoạt guest_house_2 bằng sự kiện xây trong hồ sơ thử và nạp cảnh lúc đêm. Chỉ có một node đom đóm khi nạp lại. Không có lỗi shader hay script trong log cuối.
- PASS — Sửa nhấp nháy ở chân đèn cầu ngang do hai bề mặt trùng độ sâu. Dịch đèn 6 cm về phía camera theo trục nhìn, giữ ảnh chiếu tại nắp trụ. Đo lại 300 khung với khách được ẩn riêng cho phép đo, kéo theo bước pixel và dừng ở zoom 11, 16 và 21,5 cả ngày lẫn đêm. Sau căn chỉnh, kênh xanh lá tại hai chân đèn lệch tối đa 1/255 giữa hai khung liên tiếp. Đã xem riêng lúc khách qua cầu.
- Ảnh `Downloads/Yumori-A2.5-Night.png` ghép bản 8068acd bên trái và A2.5 bên phải, cùng góc, zoom 21,5 và bốn khách tắm. Độ sáng trung bình theo luma 8-bit của vùng khách và hồ (144,628)–(575,759) tăng khoảng 21%, vùng rừng phía Bắc giảm khoảng 3%. Tại hồ, ẩn HUD khi đo 60 khung sau khởi động, trung vị lệnh vẽ 231 → 243. Số đo chỉ đại diện cho cảnh và máy thử.
- Không còn lỗi đã tái hiện trong phạm vi trên. NOT TESTED — thiết bị Android, export và hồi quy toàn bộ. Chỉ thay đổi local, dừng ở A2.5.

### A2.9 · Khoảnh khắc bên suối

- Từ dev b34c9ed. Giải nén ngoài repo, giữ nguyên thư mục nguồn người dùng và thêm .gdignore. Nhập 24 PNG RGBA với mipmap, JSON, module, shader include và test. Preset all_resources và data/*.json đã bao gồm tài nguyên động.
- `scripts/a2/life/moments.gd` nối trực tiếp tín hiệu FSM trong concept_slice, dùng quiet_actions với tối đa 3/1 hoạt động. Năm vị trí nhân viên đủ gần bàn hoặc sân. Bỏ đầu bếp chính đứng ngoài bàn, ghế và xô thừa. Hai loại actor báo work_started trước khi làm việc. Thêm một bếp cá có khói, dango, ấm và chậu hoa ở trà chính. Không thay đổi lượt khách, thời gian, thưởng hoặc animation phục vụ.
- PASS GL 4.4.1 Windows, hồ sơ riêng. Dùng khách thử và chuyển trạng thái có kiểm soát ở ghế koi, thấy watch, tea và chat cách nhau 1,25 m. Một người rời thì số overlay còn 0. Ngắt lau bàn quầy mì bằng sequence phục vụ thử, visit nhận ngay và đạo cụ ẩn cùng khung. Chưa đo tần suất tự nhiên dài hạn.

### A2.7 · Nước và suối khoáng

- `life/baths.gd`, bath_rings, concept_bath, main_onsen_pool_3d và concept_slice dùng hai bộ vòng độc lập tại thời điểm xuống nước và rời ghế. Giới hạn 4/2, hết sau 1,65 giây. Chưa thêm vòng cho bồn riêng vì bồn có mask và đường nước VIP riêng. Năm emitter hơi hồ và bồn giữ số hạt, dùng hai dải opacity theo tuổi hạt, LOW một dải. Hai điểm bọt theo đá thực trong master_river_3d và concept_stream, giữ impacts của thác và cối xay.
- Thay một trong hai cá, neo hai tranh theo đầu và hướng bơi. Chuyển ghế có sẵn sát rest_koi_bench vì hoa sau ghế che cá. Dời một cây trang trí và thu gọn một số tán tiền cảnh phía nam trong valley_rim để thấy hồ, giữ nguyên công thức tách độ sâu b34c9ed, địa hình, va chạm và nav.
- PASS GL Windows, bốn khách thử vào hồ chính kể cả sprite VIP Hana, không lan vòng sang hồ phụ. Bốn lần ra có cường độ 0,45 rồi reset. LOW giới hạn 2 và giảm chuyển động xóa vòng ở hồ phụ bằng kích hoạt thử. Xem hồ chính, bồn, cầu, thác và koi. Chưa chạy trọn tuyến VIP tự nhiên.

### A2.6 · Gió, lá trôi và động vật

- `scripts/a2/life/wildlife.gd`, `valley_motion.gd` và concept_slice dùng chung thời gian mô phỏng với gió. Đồng bộ 49 material qua life_wind.gdshaderinc cho nền, cây, rèm và suối. Hai MultiMesh lấy điểm rơi từ 12 cây anh đào và 5 cây phong. LOW giữ hiệu ứng cánh hoa cũ trên nước. Hai cặp điểm đậu ở mái nhà trọ phía bắc và lễ tân, cùng hai quầy mì.
- PASS Godot 4.4.1 headless tests/test_valley_life.gd với 7 hành động, hủy, hồi chiêu, giới hạn vòng, mốc 1,65 giây, 1.800 bước, 4 tư thế và ban đêm. GL Compatibility Windows chuyển HIGH → LOW thấy 14+5 → 5+2 lá, 4+3 → 2+1 bướm và chuồn chuồn, 2 → 1 chim. Lần cuối ghi nhận lá trôi trong 72 khung. Giảm chuyển động ẩn cả ba nhóm và khói. Đêm ẩn chim và côn trùng ban ngày, giữ 6 cụm đom đóm. Pan qua hồ, cầu, quầy, mái và rìa. Pause dừng chuyển động, reload không nhân đôi.
- Chạy lại thử nghiệm nhân viên A2.9 sau khi sửa tra cứu đạo cụ theo pivot khi Godot đổi tên node. Phục vụ ngắt lau bàn ngay, ba quầy tiếp theo nhận việc. Có cảnh báo WANDERING state_timeout của khách trong phiên thử nhân viên, chưa xác định nguyên nhân. Phiên kiểm tra đổi chế độ và reload không có cảnh báo.
- Trung vị draw calls trước và sau là 247 và 245 tại hồ chính ban đêm, zoom 21,5, 720×1280, ẩn HUD, 18 công trình hoạt động (đính chính A2.9.1), 60 khung sau 35 khung làm nóng. Khách di chuyển nên không kết luận tăng hiệu năng. Chưa thử điện thoại Android, export hay hồi quy toàn bộ.

### A2.9.1 · Mật độ khách theo tiến trình

- Trên dev 0c3c614. Số 18 của phép đo A2.6 đến từ BuildingManager.get_active_building_count(). Trong 18 nhà có 17 cơ sở D1 có thu nhập, tính cả hai lễ tân, loại cối nước và nhà chưa xây. Scene A2 đặt initial 7 và max 9. Không thấy preset/debug nâng cap. _sync_progression_guest_demand gọi apply_progression_demand ghi đè max, hard cap vẫn 16. Khi vào cảnh sau setup, hai hồ sơ có 7 khách với target/max 13 và 16. Sau 20 giây làm nóng, active/target lần lượt 10/10 và 16/16.
- Đã đối chiếu planner, dispatcher D1, _facility_active_visits và cleanup. Không thấy khóa sinh, thiếu controller hoặc reservation mồ côi trong mẫu. Ghế đặt trước khi khách tới, lượt đi dài nên có lúc nhiều chỗ đặt nhưng ít người ngồi. Không đổi luật chọn dịch vụ, thời gian, VIP, hàng chờ, kinh tế hay quyền cầu.
- scripts/a2/concept_slice.gd nối scripts/a2/life/resort_crowd.gd với thế giới. scripts/living_artwork/guest_spawner_3d.gd tách tạo hình, dùng loài mở và RNG riêng. Sau tutorial, mỗi 2,3 s trừ max(active D1, target D1) khỏi mốc HIGH 7/12/18/25/33, LOW tổng mềm 22. Thử 24 trước (trung bình 7,98 khách phụ, khung hồ 5,56), rồi 33. Chưa thử 36–42. Tối đa một bạn theo khách thường khi còn chỗ ở cổng ngoài khung. Sáu vùng với giới hạn riêng, đi cùng bờ theo navmesh và độ cao R2, giới hạn một truy vấn tuyến mới mỗi tick. Khách phụ nhường đường, dừng xem cảnh, dùng photo/chat A2.9 rồi rời ngoài khung. Hạ cấu hình cho khách rời dần.
- Godot 4.4.1 Windows, hai profile APPDATA tạm, seed 614 cho bài thử và RNG điều phối trong bộ chạy tạm, không ép số khách. 30 fps cố định, 45 mẫu mỗi 2 s trong 90 s sau làm nóng. Số trong khung là tâm thân khách hiện trong hình chiếu camera dọc 720×1280 zoom 21,5 tại UV (-2,-5), (-12,-24), (0,19), không kiểm tra che khuất từng pixel. Các cột mật độ là trung bình. Đi và chờ có thể trùng nhau.

| Hồ sơ | Chính / target / phụ | Hồ / Bắc / Nam | Đi / chờ cầu / xếp hàng | Đang dùng / giữ chỗ | Ngắm / rời | Vào / ra D1 | Lượt trả tiền / xu / tim | Thụ động¹ | no_progress / timeout |
|---|---|---|---|---|---|---|---|---|---|
| 3 trước | 10,93 / 10,98 / 0 | 2,24 / 0,71 / 3,22 | 8,44 / 0,31 / 0,24 | 2,20 / 3,04 | 0,20 / 0,56 | 3 / 2 | 20 / 2290 / 20 | 2197 | 1 / 0 |
| 3 sau | 10,91 / 10,91 / 0 | 2,44 / 0,64 / 2,96 | 8,89 / 0,13 / 0,27 | 2,00 / 3,31 | 0,11 / 0,53 | 3 / 2 | 18 / 2075 / 18 | 2197 | 0 / 0 |
| 17 trước | 16 / 16 / 0 | 3,22 / 3,91 / 3,67 | 14,20 / 0,40 / 1,11 | 1,29 / 6,87 | 0,18 / 0,47 | 0 / 0 | 23 / 10968 / 23 | 91598 | 4 / 0 |
| 17 sau | 15,98 / 16 / 16,64 | 7,84 / 6,73 / 6,04 | 14,00 / 0,38 / 1,11 | 1,42 / 7,07 | 0,29 / 0,56 | 1 / 1 | 24 / 11052 / 24 | 91598 | 2 / 0 |

¹ Tổng số hiển thị idle_income_ticked, đã làm tròn từng tick. Cùng seed vẫn có dao động, kể cả đầu game có 0 khách phụ. Lượt chạy sau khác cũng ghi 19 và 23 lượt. Không suy ra thay đổi thu nhập dài hạn. Lúc khởi động có target_unreachable tự phục hồi ngoài cửa sổ đo.

- scripts/living_artwork/animal_behavior_controller_3d.gd thêm log debug giới hạn 3 lần mỗi khách. Không gặp WANDERING timeout khi D1 nối bình thường. Tái hiện khi ngắt guest_spawned như bài thử nhân viên A2.9, khách đi dạo thiếu allow_long_routes, còn tới 45,77 m và vẫn đi khi hết 26 s. Đo tuyến hiện có một lần cho riêng WANDERING concept art dự phòng, dùng độ dài/tốc độ × 1,25 + 4 s, giới hạn 26–120 s trước bù chờ cầu. Thử lại 70 s tách D1 giảm 5 → 0 timeout WANDERING. Cả hai lần vẫn có 5 timeout ARRIVING 24 s khi cố ý tách điều phối, giữ nguyên nhánh này. Không đổi no_progress, cảnh báo hoặc thu hồi slot.
- PASS tests/test_resort_crowd.gd và tests/test_valley_life.gd. Chạy riêng 90 s khi ngừng D1, 26 khách phụ luân phiên, 17 đồng thời, có chat và photo. Không phát tín hiệu trả tiền, đến, rời D1. Booking, số lượt hoàn tất, kinh tế, bộ sưu tập và nhiệm vụ không đổi. Thử cổng có bạn xuất hiện sau 1,14 s. Pause dừng, HIGH → LOW và reduced còn 6 phụ, 0 đạo cụ. Thoát còn 0 khách phụ và điểm giữ, reload khởi tạo một bộ 6 vùng.
- GL Compatibility RTX 3050 Ti Laptop, hồ chính, 720×1280 zoom 21,5 ẩn HUD, 60 khung sau 66 s mô phỏng, tắt VSync. Trước 16 chính, sau 16 chính và 17 phụ. p95 thời gian giữa khung 13,804 → 14,200 ms, trung vị draw calls 253 → 279. Giữ HIGH 33 trên cơ sở thử ngắn này. Chưa đo điện thoại Android, export hoặc hồi quy toàn bộ.

## A2.10.1 • Tải khu nghỉ dưỡng và độ ổn định trên Windows

Đo trên Godot 4.4.1.stable.official.49a5bc7b6, GL Compatibility, GeForce RTX 3050 Ti Laptop, HIGH, HUD bật, giới hạn 60 FPS, tắt VSync ở cả hai bản. Mốc trước là `13e7473`. Dùng bản sao đã import với thư mục user riêng. Hồ sơ thử đặt 18 công trình ACTIVE cấp 20 và hoàn tất hướng dẫn. Trước khi đo, đưa số khách tới 16 chính + 17 phụ bằng spawner của game. Không đổi ngân sách 33/22 hoặc nhịp gameplay trong mã phát hành.

Mỗi kích thước có bốn lượt 10 giây. Đứng tại hồ, kéo từ hồ qua cầu về phía quầy kết hợp zoom 21,5 → 12,5 → 21,5 rồi quay lại, lặp lại vào ban đêm. Đo bằng đồng hồ đơn điệu giữa hai khung hình, tách khởi động và thời gian tạo thêm khách. Kiểm tra kích thước bằng ảnh framebuffer thực. Đọc Godot Performance Monitor và log, chạy riêng Godot Script Profiler (`-d --profiling`) vì in profile mỗi giây làm tăng p95. CPU tính từ thời gian CPU của tiến trình Windows, 100% tương ứng một luồng logic. RAM là working set của tiến trình, MiB. Báo trung bình bốn cửa sổ cho CPU và RAM, khoảng trung vị draw calls và p95 lớn nhất. Các khách có đường đi ngẫu nhiên nên số đối tượng nhìn thấy có thể khác. Không suy ra kết quả Android hoặc FPS không giới hạn.

| Kích thước | Bản | Mở lại | FPS | p50 ms | p95 cao nhất ms | CPU % một luồng | RAM MiB | Draw calls | Khung >50 / >100 ms |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 720×1280 | Trước | 6,06 s | ≈60 | 16,67 | 16,81 | 36,2 | 344,4 | 186–351 | 0 / 0 |
| 720×1280 | Sau | 5,19 s | ≈60 | 16,67 | 16,84 | 31,9 | 349,2 | 190–362 | 0 / 0 |
| 1080×1920 | Trước | 5,91 s | ≈60 | 16,67 | 16,93 | 33,7 | 365,0 | 195–354 | 0 / 0 |
| 1080×1920 | Sau | 4,93 s | ≈60 | 16,67 | 16,88 | 33,5 | 376,1 | 190–352 | 0 / 0 |

Mỗi lượt bắt đầu với 33 khách. Khi kéo ban đêm ở 720×1280, lượt cuối có lúc còn 32 rồi trở lại 33 theo luân chuyển. Lượt đo bổ sung trước chỉnh HUD giữ đủ 33 suốt cả hai độ phân giải. CPU và draw calls không giảm ở mọi góc. RAM tăng khoảng 5–11 MiB.

- Thời gian mở dùng đồng hồ Godot đến khung đầu thế giới có nav và hết chặn input, gồm thời gian trước autoload. Đây là các lần mở lại, không đo từ lúc nhấp biểu tượng Windows. Ghi riêng hai lượt đầu 720×1280 trong bản sao đã import, trước 5,88 s và sau 5,34 s khi tạo cache mask. Không xóa cache hệ điều hành. Thời gian từ autoload đầu tiên của probe nằm trong CSV.
- Tại 720×1280 trước sửa, chuyển scene đồng bộ tốn 1.387 ms, phần khởi tạo A1 trong A2 khoảng 626 ms và dựng cảnh quan 460 ms. Sau sửa, giai đoạn tải nền và dựng instance đến lúc bắt đầu cảnh quan khoảng 1,62 s, khởi tạo A1 200 ms và ánh sáng 85 ms. Cảnh quan còn 82 ms. Không cộng dồn các mốc lồng nhau. Nhóm khách đầu từ 193 ms còn 10 ms. Một lượt bake lúc mở. Khi xây thêm bồn riêng có đúng một lượt bake, map iteration từ 1 lên 2, có đủ hai cầu và hai dãy bậc.
- Giữ nút nâng cấp lễ tân 3 giây trên cùng hồ sơ xây thử tăng cấp 20 → 51 cả hai lần. Riêng thay đổi gom cập nhật HUD làm p95 giảm 27,44 → 16,77 ms, khung dài nhất 54,01 → 40,91 ms. Chuyển LOW → HIGH, tiếp tục sau tạm dừng và tải lại scene thành công.
- `boot.gd`, `scene_manager.gd` và `resort_loading.gd` giữ logo, hiển thị tiến độ thật và nút thử lại. Tải nền PackedScene cùng các texture tạo động. Dựng node vẫn đồng bộ trên luồng chính. Không thêm UI benchmark. `concept_slice.gd` lưu 4 MiB RGBA8 ngoài save, kiểm tra đầu vào và checksum, tự tính lại khi thiếu hoặc hỏng. So 4.194.304 byte với mask gốc khớp hoàn toàn. Khi mở lại mask giảm 132 → 5 ms. `rim_spring.gd` bỏ tính toán ngoài phạm vi bờ suối, `wildlife.gd` dùng vùng camera có đệm cho cá, chim và côn trùng, `animal_behavior_controller_3d.gd` dùng lại trạng thái bản đồ và danh sách cầu trong một bước di chuyển. `yumori_ui/hud.gd` bỏ cập nhật lặp sau khi đã vẽ đồng bộ.
- PASS test_resort_crowd, test_valley_life và test_save_migration. Cả bản trước và sau đều gặp ba nhóm lỗi có sẵn. test_offline_progress sai khoản thưởng quảng cáo ×2, test_hold_upgrade_ui dừng ở T8 vì nút nâng nhanh bị ẩn khi chưa xong tutorial, test_quick_upgrade_and_completion có cùng 26 lỗi mở khóa, UI và lượt khách. Có log khách tự tìm lại đường và cảnh báo ObjectDB khi thoát bài đo tự động ở cả hai bản. Không sửa luật mở khóa, trả thưởng hay hành trình khách để ép test qua.
- Bản sao bài test giữ nâng cấp đặt đúng điều kiện đã hoàn tất tutorial chạy qua T1–T9 với 0 lỗi. Giả lập lỗi yêu cầu tải một lần trong bản sao khác, bấm thử lại vào được ConceptASlice, một lần khởi tạo, HUD hiện và nav iteration 1. Các cảnh báo tài nguyên khi thoát tự động chưa được xử lý.
- Kết quả cục bộ trong `builds/performance/A2.10.1/benchmark.csv`, cùng log, profiler và ảnh. Tên biến `Ready_ms` đo từ đồng hồ Godot, `FromAutoload_ms` từ probe. Cột draw calls, objects và Godot_MiB là trung vị qua từng cửa sổ. Dùng kích thước PNG đọc lại để xác nhận framebuffer vì ViewportTexture.get_size() của lượt 1080 báo giá trị đã nhân tỷ lệ canvas.

## A2.10.2 — Chi phí mỗi khung hình ở LOW trên PC

Đo trên Windows với Godot 4.4.1 GL Compatibility, RTX 3050 Ti Laptop, bản sao riêng từ `acc6f92` và code mới. Không chạy Android. Hai bản cùng seed 2102, 18 công trình, HUD bật, 40 khung trước và 40 khung sau khi lấp khách, thêm 20 khung trước khi đo. Camera chạy hai vòng sân Bắc → hồ → cầu → sân Bắc, zoom 21,5–14,5. Mỗi cửa sổ ngày (0,35) và đêm (0,93) dài 8 giây theo đồng hồ thực. Tắt VSync trong bản đo, đặt max_fps = 0 sau khi áp dụng cấu hình cho lượt chẩn đoán. Các lượt có giới hạn dùng chính setter FPS. Đếm khách D1 + phụ mỗi khung.

### 1080×1920

Mỗi ô thời gian ghi p50 / p95 / p99 tính bằng ms. Render CPU và GPU là trung vị do RenderingServer đo trên viewport. Cột script chỉ tính `_process` của gốc A2, không đại diện toàn bộ script. Không cộng các bộ đếm này vào thời gian giữa hai khung. Lượt HIGH trước dùng probe ban đầu, chưa bật ba đồng hồ riêng.

| Bản, cấu hình | Buổi | Khách | FPS | Khung ms | >50 / >100 | Script | CPU / GPU | Draw calls / primitives | Texture MiB |
|---|---|---|---:|---|---|---:|---|---|---:|
| Cũ LOW mở | Ngày | 16 + 6 | 263.74 | 3.595 / 4.963 / 7.611 | 0 / 0 | 0.206 | 1.330 / 0.803 | 239 / 60190 | 599.4 |
| Cũ LOW mở | Đêm | 16 + 6 | 278.79 | 3.419 / 4.575 / 6.598 | 0 / 0 | 0.161 | 1.314 / 0.778 | 229 / 57790 | 600.3 |
| Mới LOW mở | Ngày | 16 + 6 | 269.65 | 3.572 / 4.777 / 7.140 | 0 / 0 | 0.212 | 1.312 / 0.802 | 239 / 60408 | 599.4 |
| Mới LOW mở | Đêm | 16 + 6 | 279.49 | 3.398 / 4.497 / 6.731 | 0 / 0 | 0.167 | 1.343 / 0.766 | 228 / 57794 | 600.3 |
| Cũ LOW 30 | Ngày | 16 + 6 | 30.12 | 33.337 / 33.519 / 33.623 | 0 / 0 | 0.256 | 1.372 / 2.165 | 240 / 60392 | 599.7 |
| Cũ LOW 30 | Đêm | 16 + 6 | 30.01 | 33.329 / 33.561 / 33.654 | 0 / 0 | 0.207 | 1.358 / 2.231 | 231 / 57970 | 600.3 |
| Mới LOW 30 | Ngày | 16 + 6 | 30.12 | 33.334 / 33.457 / 33.558 | 0 / 0 | 0.271 | 1.466 / 2.137 | 239 / 60366 | 599.7 |
| Mới LOW 30 | Đêm | 16 + 6 | 30.01 | 33.329 / 33.483 / 33.604 | 0 / 0 | 0.217 | 1.467 / 2.262 | 234 / 57974 | 600.3 |
| Mới MEDIUM 60 | Ngày | 16 + 17 | 60.13 | 16.665 / 16.785 / 17.112 | 0 / 0 | 0.414 | 1.481 / 1.575 | 250 / 60444 | 626.0 |
| Mới MEDIUM 60 | Đêm | 16 + 17 | 60.02 | 16.663 / 16.770 / 17.024 | 0 / 0 | 0.325 | 1.395 / 1.641 | 238 / 58042 | 627.0 |
| Cũ HIGH 60 | Ngày | 16 + 17 | 60.13 | 16.663 / 16.798 / 16.969 | 0 / 0 | N/A | N/A | 249 / 60452 | 626.0 |
| Cũ HIGH 60 | Đêm | 16 + 17 | 60.02 | 16.665 / 16.848 / 17.006 | 0 / 0 | N/A | N/A | 237 / 57942 | 627.0 |
| Mới HIGH 60 | Ngày | 16 + 17 | 60.13 | 16.666 / 16.779 / 16.994 | 0 / 0 | 0.381 | 1.397 / 1.506 | 249 / 60452 | 626.0 |
| Mới HIGH 60 | Đêm | 16 + 17 | 60.02 | 16.664 / 16.801 / 16.960 | 0 / 0 | 0.313 | 1.377 / 1.571 | 237 / 57942 | 627.0 |

- LOW không giới hạn giảm p95 khoảng 3,7% ban ngày và 1,7% ban đêm. P50 giảm chưa tới 1%. P99 ban đêm tăng 0,133 ms. Lượt thử trước khi chốt thứ tự khởi tạo có p95 đêm 6,53 ms. Một lượt thăm dò cũ gặp một khung >100 ms khi sang đêm. Dao động giữa các lượt lớn hơn một số chênh lệch đo được. Chưa đủ bằng chứng kết luận hết giật.
- Trên bản mới, p50 từ sân tới hồ, từ hồ tới cầu và lúc quay về là 3,55 / 3,75 / 3,34 ms ở vòng ngày đầu và 3,10 / 3,72 / 3,94 ms khi lặp. Ban đêm lần lượt 3,51 / 3,36 / 3,47 và 3,99 / 3,03 / 3,29 ms. Không thấy lần kéo đầu luôn chậm hơn.
- Đối chiếu LOW cũ 720×1280 và 1080×1920 cùng probe ban đầu cho p50 ngày 3,44 và 3,60 ms, đêm 3,06 và 3,44 ms. Không giảm độ phân giải 3D. Chưa có bằng chứng cần chia MultiMesh, đổi số hạt hoặc giãn cập nhật khách phụ. Trong một mẫu Godot Script Profiler, sáu lần `resort_crowd.advance` tốn tổng 0,122 ms, riêng hàm 0,033 ms. Giữ nguyên hành trình, nhịp di chuyển, số khách và ưu tiên D1.

### Thay đổi và phép kiểm tra

- Bộ đếm ghi nhận 0 lần cập nhật thung lũng cho 20 lần chỉnh âm lượng. LOW → MEDIUM → HIGH → LOW, bật và tắt giảm chuyển động đều cập nhật đúng một lần mỗi thao tác. Không chặn tín hiệu chung hoặc đổi khóa save.
- Dùng vùng nhìn có đệm và hai ngưỡng ra vào để tạm dừng xử lý hạt bằng process_mode. Trung vị giảm từ 27 xuống 8 bộ phát đang chạy. Khi ẩn rồi hiện built_vis của hồ riêng, hơi nước nghỉ rồi chạy lại. Nhảy nhanh giữa thác và hồ hai vòng, cả sương thác và hơi hồ đều hoạt động khi tới nơi. Hơi hồ chạy lại sau pause.
- Sân bỏ tính lát đá khi trọng số bằng 0. LOW giữ một lớp bóng lá tĩnh, MEDIUM giữ một lớp chuyển động. LOW dùng một mẫu phản sáng dòng nước, bỏ vệt và xoáy phụ. MEDIUM giữ hai mẫu, bớt bọt. HIGH giữ nguyên các lớp. Kiểm tra ảnh thực tế ban ngày, đêm, hồ và thác trên GL.
- A/B riêng từng shader trong cùng cảnh LOW, cố định camera và tạm dừng mô phỏng với 16 + 6 khách. Đổi code cũ → mới → mới → cũ, bỏ 36 khung mỗi lượt rồi đo 160 khung. GPU p50 toàn viewport ở sân ngày 0,778 → 0,771 ms, đêm 0,769 → 0,765 ms. Ở thác ngày 0,863 → 0,855 ms, đêm 0,860 → 0,849 ms. Mức giảm nhỏ, chưa có lý do bake texture mới.

### Khởi động và bộ nhớ

Thời điểm sẵn sàng tính khi màn tải đóng và bản đồ điều hướng có iteration. Working set của tiến trình Windows lấy mẫu mỗi 100 ms. Đỉnh trước khi kéo gồm cả khởi động, lấp khách và làm nóng. Cột cuối là trung bình lúc kéo, bỏ năm mẫu cuối. Không so trực tiếp working set với bộ nhớ texture.

| Bản, cấu hình | Từ lúc Godot chạy (ms) | Từ autoload (ms) | Đỉnh trước kéo (MiB) | Khi kéo (MiB) |
|---|---:|---:|---:|---:|
| Cũ LOW mở | 5238 | 2550 | 370.8 | 376.0 |
| Mới LOW mở | 4936 | 2481 | 367.5 | 374.7 |
| Cũ LOW 30 | 5136 | 2450 | 371.1 | 363.4 |
| Mới LOW 30 | 4889 | 2499 | 381.2 | 371.8 |
| Mới MEDIUM 60 | 4818 | 2535 | 371.8 | 377.6 |
| Cũ HIGH 60 | 4891 | 2454 | 370.6 | 368.3 |
| Mới HIGH 60 | 5038 | 2359 | 373.6 | 371.7 |

- Cặp LOW mở giới hạn dùng `old1080` và `new1080`. Đọc save và chuẩn bị tới lúc xếp danh sách mất 235 → 226 ms từ autoload. Từ đó tới khi PackedScene sẵn sàng mất 1.669 → 1.601 ms. Cả hai còn 0 request chờ, kiểm tra hàng đợi mất 1,76 → 1,90 ms. Từ lúc xong hàng đợi tới khi có world mất 581 → 590 ms. Bước “Chuẩn bị đón khách” tới lúc ẩn màn tải mất 32,4 → 31,9 ms. Không đổi điều kiện mở input, khởi tạo offline hay cache mask.
- Bản cũ yêu cầu 264 đường dẫn khác nhau, còn 252 texture có tham chiếu sau khi xóa mảng và vẽ. Đây là số còn sống, không phải bộ đếm mọi lần đọc. Bản mới liệt kê 182 ảnh dựng cảnh lúc chạy theo đường dẫn cùng 70 sheet của 7 loài đầu, tối đa 48 yêu cầu ảnh đồng thời. 252 yêu cầu và 252 ảnh còn sống trong lượt đo, bỏ qua ảnh có sẵn trong cache. Bộ nhớ tĩnh Godot trước khi clear và sau khi vẽ là 81,975 → 81,962 MiB ở bản cũ và 82,059 → 82,056 MiB ở bản mới. Chưa thấy RAM hoặc thời gian mở giảm ổn định giữa các lượt.
- Giả lập thư mục không trả về .import trên bản cũ chỉ nạp trước 70 ảnh, mất 1.207 ms từ lúc xong hàng đợi tới khi có world. Danh sách mới độc lập với phép quét này. Khi thay asset cần kiểm lại danh sách. Các đạo cụ dùng sau bữa ăn vốn đã mất tham chiếu khi màn tải đóng.
- Đo riêng lần đầu dựng SpriteFrames cho 9 loài kế tiếp, ngoài cửa sổ kéo. Nạp song song tối đa 10 sheet của đúng loài được yêu cầu, nhận hết kết quả rồi ghép theo thứ tự manifest. Trung vị giảm từ 37,43 xuống 10,40 ms, khoảng đo từ 34,81–39,92 xuống 8,49–12,21 ms. Đây vẫn là chi phí chờ trên luồng chính.

### Kiểm thử và phạm vi

- PASS `test_valley_life`, `test_resort_crowd`. Xây công trình thứ 18, nav 1 → 2, ô đất ẩn. Giữ nâng cấp lễ tân 3 giây tăng từ 20 lên 46 trong hồ sơ thử. Reload trả OK, vào lại ConceptASlice với nav 3. Giả lập một lỗi sau khi thu hết yêu cầu, bấm thử lại thành công, chỉ khởi tạo ứng dụng một lần. Cảnh báo ObjectDB khi thoát tự động và log khách tìm lại đường có từ trước, chưa xác định chủ sở hữu để sửa.
- Log, ảnh, probe và `benchmark.csv` ở `builds/performance/A2.10.2/` trên máy thử. MEDIUM đo trên lượt trước khi chuyển đăng ký hạt xuống sau khi tạo thác để giữ thứ tự khởi tạo cũ. Máy còn chạy editor và một phiên game khác. Kết quả tương đối trên PC, chưa xác nhận 30 FPS trên thiết bị yếu hoặc Android. Không chạy toàn bộ regression.

## A2.10.4 — Tinh chỉnh cảnh quan thung lũng

Đối chiếu với `f66ac2c` trên Windows, Godot 4.4.1 GL Compatibility, RTX 3050 Ti Laptop. Boot vẫn chạy `scenes/a2/concept_a_slice.tscn` và chu kỳ tự động 900 giây. Không có đường chạy A3 trong bản gốc. Giữ nguyên gói A3 cục bộ. Dùng hồ sơ thử riêng, không export APK.

### Cảnh quan và camera

- Hai bờ dùng seed riêng và cụm 2–4 vật thể. Đá lớn ở cua ngoài, thác và cối. Các đoạn thoáng xen sỏi, gỗ, hoa và dương xỉ. Dùng chiều cao mặt đất, tỷ lệ gốc của ảnh và mặt nạ đất ướt trên mesh sẵn có. Tách 12 vị trí bọt khỏi RNG trang trí, giữ hai hướng xoáy và shader dòng nước. Bỏ nạp trước `bank_stumps` đã hết dùng.
- Giới hạn tâm ở zoom gần theo khu hoạt động, thu góc phía cửa sông và đền. Tính phần khung nhìn bằng `get_uv_half_extents_for_size()`, mở thêm tại thác và ba khe suối theo hình chiếu cao độ. Giữ zoom cơ sở 7,5 / 21,5 / 28 và hệ số màn hình dọc. Lọc hình chữ nhật chiếu của từng tán cây, bụi hoa và đá theo vùng camera có đệm 0,85 m. Giữ đủ các hàng mesh đến 42 m, gồm cả các tam giác dùng cho suối và đom đóm.

| Số instance khởi tạo | Trước | Sau | Giảm |
|---|---:|---:|---:|
| Đá và sỏi sông chính | 230 | 117 | 49,1% |
| Riêng `bank_pebbles` | 134 | 45 | 66,4% |
| Toàn bộ trang trí hai bờ sông chính | 329 | 210 | 36,2% |
| MultiMesh trên bốn sườn núi | 476 | 187 | 60,7% |
| Tổng rìa gồm 58 hình cố định và 2 Sprite3D phía tây | 536 | 247 | 53,9% |

Đếm từng hình trong MultiMesh, loại hạt, đom đóm và lá bay khỏi bảng. Nhóm đá gồm đá rêu, đá thác, đá cặp, đá phiến, đá rễ và sỏi. Các hàng con đã tính trong tổng.

### Đo trực tiếp trên PC

HIGH, 720×1280, HUD bật, 18 công trình, 16 khách chính và 15–17 khách phụ. Thứ tự cũ → mới → mới → cũ. Tắt VSync và giới hạn FPS, bước mô phỏng cố định 1/60 giây, đo thời gian thực giữa các khung. Mỗi buổi bỏ 120 khung, đo 1.400 khung qua hai vòng từ cối qua hai cầu, cửa sông, bờ tây và sân Bắc, zoom 14,5–21,5. Dùng cùng lệnh lấy nét, giới hạn pan khác nhau giữa hai bản.

| Lượt | Draw calls ngày p50 | Khung ngày p50 / p95 (ms) | Draw calls đêm p50 | Khung đêm p50 / p95 (ms) |
|---|---:|---:|---:|---:|
| Cũ a1 | 227 | 4,543 / 8,824 | 217 | 4,098 / 8,793 |
| Mới b1 | 222 | 4,446 / 6,741 | 211 | 5,740 / 11,587 |
| Mới b2 | 219 | 4,781 / 7,390 | 210 | 4,172 / 9,101 |
| Cũ a2 | 231 | 5,034 / 7,633 | 217 | 4,154 / 7,965 |

Draw calls trung vị giảm cả ngày lẫn đêm. P95 ban ngày giảm, p95 ban đêm tăng ở cả hai lượt mới. Chưa thể kết luận thời gian khung hình cải thiện chung. Đo trực tiếp cảnh A2, kiểm tra riêng đường boot sau khi bỏ nạp trước ảnh gốc cây. Log cục bộ ở `builds/performance/A2.10.4/`.

### Kiểm tra và giới hạn

- 72/72 tổ hợp bốn cạnh và bốn góc × ba mức zoom × 720×1280, 720×1560 và 720×1600 nằm trong vùng dựng. Không thấy nền trống. Kiểm tra hình chiếu tâm 18 công trình, các mốc và từng điểm suối. Xem ảnh hai cầu, thác, cối, cổng, hồ koi, đền và hai bờ. Thử thêm kéo và cuộn zoom qua boot. Cối quay, đồng hồ nước chạy, ba nguồn âm phát đúng khe suối, đom đóm ẩn ban ngày và hiện ban đêm.
- Hash mặt sông, 417 khối va chạm, đỉnh và đa giác điều hướng trùng với bản gốc. Khách qua hai cầu hai chiều 4/4, 22 phép kiểm đặt chỗ và hàng chờ đạt. Một khách hoàn tất tắm ở `private_bath_2` rồi ngủ ở `guest_house` và quay về. Cả hai bản đạt 69/70 đích với ngưỡng 0,30 m. Điểm chờ thứ hai của `souvenir_shop_2` lệch khoảng 0,384 m. Không đổi đường hoặc tọa độ để bù.
- Trên cả hai bản, lần đầu nhảy tức thời từ cổng tới thác có vệt đen tại chân thác ở khung 1, 5 và 15, đã hết ở khung 60 và 89. Không thấy ở lượt nhảy thứ hai hay ảnh sau khi pan mượt. Giữ nguyên hiệu ứng nước. Vẫn có log khách tự tìm lại đường và cảnh báo ObjectDB khi thoát một số bài thử. Chưa chạy toàn bộ hồi quy.

## A2.10.5 — Đầu kè trên và bờ suối

Đối chiếu `aa13b1d` trên dev, Godot 4.4.1 Windows GL Compatibility, 720×1280, HIGH, hồ sơ thử riêng đủ 18 công trình. Giữ giới hạn camera A2.10.4, chu kỳ sáng tối, ba suối phụ và cảnh A2.

- Tắt tạm `NorthRetainingStones` khi kiểm tra ở zoom 7,5 và 21,5 cho thấy tam giác nâu nằm trên mặt nối địa hình. `scripts/a2/concept_slice.gd` nối hai hàng đá bằng các đoạn bo cạnh trong cùng mesh, đo cả hai cao độ ở từng tiết diện, tách tại BANK và thu về TOE. `shaders/master_world/concept_ground.gdshader` chiếu vân đá rêu theo cao độ ở dải dốc phía thác. Đầu kè dưới không lộ lỗi tương tự. Giữ nguyên `terraced_ground.gd`, bậc thang và đoạn hạ cốt vào cầu.
- `scripts/master_world/master_river_3d.gd` dùng chiều dài riêng từng bờ, nhớ mẫu đã đặt và hai cụm gần nhất, tránh cặp đảo thứ tự và đối xứng. Kiểm tra lại chân sau khi tách độ sâu và dịch sát cối. Dùng lại bóng tiếp xúc trên mặt đất. Không đổi `_build_bank_foam`.
- `assets/concept_a/bank105/` có PNG 1024×1024 lossless, fix alpha border, JSON, helper và metadata Godot. Lật UV để hai hướng nhận sáng như nhau. `export_presets.cfg` thêm JSON cho cả hai preset và loại thư mục gói gốc khỏi export. Không nhập riêng từng ảnh. Chỉ kiểm tra cấu hình, không xuất APK.

### Kiểm tra lại sau `d697f4d`

- Ở zoom 7,5, một số viên đá có tâm chân đúng cao độ nhưng mép ngoài chìa ra trên nước. `master_river_3d.gd` kiểm tra bề rộng chân theo pháp tuyến bờ, dịch dọc mặt phẳng sprite rồi thử các cỡ nhỏ hơn nếu hai mép lệch cao quá 8 cm. Bỏ vị trí không đủ chỗ. Chỉ ghi độ sâu của hình đã đặt. Giữ vị trí riêng cạnh cối và mũ kè, đo lại chân trước khi đưa vào batch.
- `concept_slice.gd` tính UV mũ kè theo độ cao so với chân tại từng tiết diện để vân đá thu dần về TOE. `concept_ground.gdshader` giữ bóng tiếp xúc trên cát ướt. Không đổi đèn hoặc chu kỳ sáng tối.
- Thêm `Yumori-A2.10.5/.gdignore` để Godot bỏ qua gói nguồn có sẵn trong repo, gồm cả ảnh rời và bản sao atlas. PNG và JSON đang dùng trùng với gói tải về. Giữ nguyên tệp nguồn và metadata có sẵn.

### Số đo sau khi dựng

Đọc các transform MultiMesh và nhận diện từng hình atlas từ UV của sáu đỉnh. Chiếu chân thực lên đường biên từng bờ để đo khoảng lặp, gộp cả hai hướng lật. Trái và phải tính theo màn hình tại thác rồi lần theo dòng. Mỗi ô mẫu ghi số hình và khoảng lặp ngắn nhất theo mét.

| Bờ | Tổng | root_rock | slate | pebbles | Ngắn nhất mọi mẫu |
|---|---:|---:|---:|---:|---:|
| Trái | 80 | 3 / 13,07 | 4 / 17,57 | 4 / 13,17 | 8,81 m |
| Phải | 98 | 5 / 11,52 | 3 / 14,19 | 8 / 8,67 | 8,21 m |

Tổng 210 ở `aa13b1d`, 181 ở `d697f4d` và 178 sau khi kiểm tra bề rộng chân, gồm 62 hình trong MultiMesh cũ và 116 hình trong một mesh atlas. So với `aa13b1d`, `root_rock` 17 → 8, `slate` 43 → 7, `pebbles` 45 → 12. Từ thác qua cối, bờ trái không có `root_rock`, bờ phải có một. Khoảng lặp đo thẳng nhỏ nhất lần lượt 8,45 và 8,26 m. Chân hình sau bố trí cách mặt đất 0,016 m theo thiết kế.

### Kiểm tra PC

- Pan qua 11 vị trí từ thác tới cửa sông ở hai mức zoom. Không thấy tam giác nâu, cỏ kéo vệt hay đá lơ lửng ở các góc đã xem. Cối quay, màu kè chuyển đêm. Tạm dừng mô phỏng và pan 12 bước ngang một pixel tại đầu kè. Sau bù dịch chuyển, không có điểm mẫu nào trong vùng kiểm tra lệch kênh xanh lá quá 0,15.
- Hash trước và sau trùng nhau cho mặt sông (458011041), 417 khối va chạm (1908668055), đỉnh và đa giác nav (217179581 và 1517050389). Cả 12 điểm bọt và hai hướng xoáy khớp. Khách qua hai cầu hai chiều 4/4, 22 kiểm tra đặt chỗ và hàng chờ đạt.
- Vẫn có điểm chờ `souvenir_shop_2` lệch 0,384 m như A2.10.4, đạt 69/70 đích theo ngưỡng 0,30 m. Ảnh đầu khi nhảy tới thác ở zoom 7,5 còn vệt đen dưới bọt nước, ảnh quay lại cùng vị trí đã hết. Không sửa hiệu ứng thác. Khi thoát probe với audio Dummy, Godot báo ObjectDB và 8 tài nguyên âm thanh còn được giữ. Không chạy hồi quy toàn bộ. Log và ảnh tại `builds/performance/A2.10.5/` trên máy thử, lượt kiểm tra suối `accept-29eab9.log`.

### Sửa khe giữa các viên kè theo hai ảnh cận cảnh

- Trong `scripts/a2/concept_slice.gd`, giữ bề rộng tới sát đỉnh ở hai cạnh tiếp giáp, bo các góc ngoài, thay đổi vùng lấy vân đá theo từng viên và đặt hoa trước chân kè. Đo cao độ tại các góc đá ở dốc vào cầu. Thu bóng tiếp xúc theo chân kè dưới. Không sửa lưới địa hình hoặc bậc thang.
- Ở zoom 7,5, tạm đánh dấu riêng mặt nối địa hình phía sau kè, loại trừ bậc thang. Không có pixel đánh dấu lộ ra trong các vùng kiểm tra ở 20 góc nhìn. Pan ngang 12 bước một pixel tại mỗi vị trí trong hai ảnh, không ghi nhận mẫu lệch kênh xanh lá quá 0,15 sau bù dịch chuyển. Xem thêm toàn cảnh ở zoom 21,5 và kiểm tra kè ban đêm. Hash mặt nước, va chạm và điều hướng giữ nguyên. Ảnh và log cục bộ `builds/performance/A2.10.5/c516ae-*`.

## D5.6.1 — Góc nghỉ trong vườn A2

### Đặt đồ và khách tự ghé

- Trong **Xây dựng → Trang trí**, chọn một trong 16 món của `ResortCatalog`, chạm đất hoặc kéo để xem trước, rồi bấm Đặt. Chọn từng bản trong danh sách hoặc chạm vật khác khi chỉnh sửa để di chuyển hay cất. Back và mất focus hủy bản xem trước. Giữ ảnh gốc, tên Việt, số lượng, vị trí cuộn và sự kiện `decor_tab_opened`.
- Đặt trực tiếp trên bãi cỏ ở mọi khu A2 đã mở, theo bước 0,25 m. 11 mốc trong `data/garden_a2.json` dùng cho tên khu, tiến độ và nút **Gợi ý**. Chạm hoặc kéo để xem vòng xanh hay đỏ và lý do. Chuông vẫn treo ở hai móc trên mái cổng vào.
- `garden_layout.gd` kiểm tra đáy, tán, đường đất, mép sông, địa hình, công trình và lối tiếp cận. Khi xác nhận, `garden_navigation.gd` cắt phần chân vật khỏi lưới đi lại gốc. Trước khi lưu, game thử đường đi trên bản sao. Cất món cuối cùng trả lại lưới gốc. `garden_manager.gd` kiểm tra lại khi nav đồng bộ, lưu theo `instance_id` trong `state.decor` và `state.decor_inventory`. Khôi phục cả giao dịch nếu ghi lỗi. Vật ở hệ tọa độ cũ hoặc thiếu ảnh được trả về kho kèm lý do.
- Ở stage 3, khách cùng bờ có thể ngồi ghế, uống trà trên hai đệm riêng, ngồi thảm, nghỉ dưới ô, ngắm hồ, thác đá, vườn cát hoặc tượng tanuki. Chuông chỉ rung khi khách tới gần và cho phép chuyển động. Cổng để trống lối đi giữa hai trụ. Giữ tuyến ngắm cảnh cũ, lịch dịch vụ và kinh tế.

### Kiểm tra PC với save cô lập

- `test_a2_garden.gd` đạt 911/911 kiểm tra, bao gồm kéo ghế ra ngoài khung cũ, đặt và cất ở 10 điểm trên bản đồ, di chuyển qua vị trí cũ và tải lại. Log và ảnh dọc tại `builds/performance/D5.6.1/garden-6mgpu0/`.
- Chạy riêng với `GARDEN_SURVEY=1`, `GARDEN_ROUTES=1` và `--headless` để thử 3.619 điểm cách nhau 1 m cho từng món, khi đã mở đủ khu. Ghế có 263 điểm hợp lệ (trước đây 13), bàn trà 247 (14), bonsai 579 (28). Bonsai đặt được ở cả 24 phần của lưới đo. Mỗi lần chỉ thử một món trên bản đồ trống. Log tại `builds/performance/D5.6.1/garden-nf4xzc/`.
- Dùng Godot 4.4.1, đặt `APPDATA` và `OUT` cùng trỏ tới một thư mục mới. Chạy `--audio-driver Dummy --fixed-fps 30 --resolution 720x1280 --disable-vsync -s res://tests/test_a2_garden.gd` với `GARDEN_CAPTURE=1` để kiểm tra ảnh. Ba lỗi mở tệp tạm do test chủ động gây ra khi di chuyển, cất chuông và chuyển đổi save.
- Đã thử hai ghế cùng loại, hủy, đặt lại đúng ID, reload hai lần, pan, pinch, Back, mất focus, tranh chỗ, đổi lệnh khi đang đi và đang ngồi, hết hạn, despawn và rời world. Kiểm tra capybara và thỏ trước/sau ghế bằng ảnh render tại zoom 7,5 và 21,5. Đã xem tư thế trên ghế, hai đệm trà và thảm cả khi lật.
- So từng đích của cùng làng trước và sau khi đặt 11 món. Giữ 69/70 đích trong 0,30 m, Q2 của `souvenir_shop_2` vẫn lệch 0,38443 m. Giữ 494/494 cặp điểm có đường của khách đi dạo. Hai cầu hai chiều 4/4. Đặt, di chuyển, cất và xem trước gây 0 lần bake. Tắt và mở lại `tea_house_2` gây đúng 2 lần bake. Hàng chờ tiến đúng chỗ, ramen và trà thu tiền mỗi lượt một lần rồi trả ghế trống.
- `test_resort_upgrades_and_decor.gd` đạt trên world cũ. `test_a2_concept.gd` còn 40 lỗi trùng với lần chạy đối chứng `d697f4d` ở 24 FPS, gồm 39 ảnh ngoài `assets/concept_a` và kiểm tra ramen hết thời gian khi dọn bàn. Không đổi tiêu chí các kiểm tra này. Godot còn cảnh báo ObjectDB khi thoát. Chưa thử thiết bị thật hoặc mọi loài khách, không chạy toàn bộ hồi quy hay xuất APK.

## D5.6.2–D5.6.4 — Cánh hoa anh đào trong vườn A2

### Cách chơi và lưu dữ liệu

- Vào **Xây dựng → Trang trí** để xem Tiệm, Kho và Bộ sưu tập. Chạm số dư để xem các nguồn nhận. Giá, giới hạn và mốc thưởng nằm trong `data/garden_sakura.json`. Bốn ảnh trong `assets/ui/sakura/` là RGBA 256×256, import lossless, lọc tuyến tính trong UI. Cả hai preset dùng `all_resources` và đã có `data/*.json` trong `include_filter`.
- `scripts/managers/garden_sakura.gd` và `game_manager.gd` giữ một ví `state.garden_sakura` mỗi phiên. Lần lưu chung tính phần thưởng từ ba nhiệm vụ đang hoạt động và số lượt phục vụ VIP sắp ghi. `quest_manager.gd` thêm Sakura vào báo giá và giao dịch rương tuần. `shop_manager.gd` dùng lại hạn mức, mã yêu cầu và callback video, giữ thưởng đã xem trong phiên để thử lưu lại nếu ghi lỗi.
- `scripts/a2/garden_manager.gd` kiểm tra hai danh sách đồ trước khi bù ghế và cẩm tú cầu. Mua trừ ví và thêm bản vào kho cùng lần lưu. `concept_hud.gd` và `garden_editor.gd` phân biệt ID trong kho với ID đang di chuyển. Đồ cũ vượt giới hạn vẫn dùng được.
- `garden_visits.gd` tính lượt sau khi khách dùng xong và rời chỗ. `garden_letters.gd` chiếu tối đa ba phong bì theo camera. Thư gộp theo món và có thể thu bằng chạm, Nhận tất cả, hết 45 giây, cất món, qua UTC, chạy nền hoặc rời world. Thư còn trên đĩa được thu khi nạp lại.

### Kiểm tra PC trên Godot 4.4.1

Dùng thư mục trống riêng cho mỗi lần chạy, đặt `APPDATA` và `OUT` cùng trỏ tới đó. Chạy `--headless --audio-driver Dummy --fixed-fps 30 --resolution 720x1280 --disable-vsync -s res://tests/<tên tệp>`. Ảnh và log cục bộ ở `builds/performance/D5.6.4/sakura-1797847715076/`.

- `test_garden_sakura.gd` mới đạt **42/42**. Hai nhiệm vụ xong cùng lúc nhận 6, đủ ba nhận 10. Sáu VIP đạt 54 sau lần ghi lỗi và retry. Rương 5/10/15 đi cùng quà gốc. Chín lượt sinh năm thư. Kiểm tra chạm trùng, pause, tải lại thư mất vật, qua UTC, lùi giờ, đóng sớm, callback muộn/trùng, retry video đã earned và mô phỏng release thiếu provider.
- `test_a2_garden.gd` bổ sung kho mẫu và đạt **887/887** ở chế độ headless. Có ca ghế khu đầu, save cũ có ghế, vượt hạn mức, thiếu một cánh, mua bàn trà 65 − 45 = 20, xác nhận trùng, giữ ID sau cất và reload, giới hạn hai chuông, đổi world, hủy khi đang dùng và hai khách cùng bàn. Lỗi lưu thư không giữ khách lại. Giữ 494/494 tuyến đi dạo và 4/4 lượt qua cầu, 0 lần bake do trang trí. Hai lần bake khi đổi trạng thái công trình. Vẫn 69/70 đích trong 0,30 m, Q2 của `souvenir_shop_2` lệch 0,38443 m như D5.6.1.
- `test_weekly_quests.gd` đạt **96/96**, `test_quests.gd` đạt. Các lỗi mở tệp tạm trong log do test chủ động gây ra để kiểm tra rollback. Godot còn cảnh báo ObjectDB khi thoát.
- Chạy lại `test_a2_garden.gd` với `--windowed` thay `--headless`, `GARDEN_CAPTURE=1` và `GARDEN_UI_ONLY=1`. **0 lỗi** ở 720×1280 và 720×1600. Kiểm tra số dư 12 chữ số, giá hai chữ số, xác nhận mua, Đặt ngay rồi Back, video mock, chạm phong bì và tua đồng hồ 46 giây để thử tự thu. Kéo, pinch, Back, mất focus và preview hợp lệ/sai có trong lượt headless.
- Chưa thử điện thoại, tai thỏ thực tế hoặc quảng cáo thật. Chưa chạy toàn bộ hồi quy hay xuất APK.

### Thanh tiền và nơi mua đồ trang trí

- Thanh tiền tách riêng đá quý, xu, tim và Sakura. Ô xu sáng ở giữa có thêm thu nhập mỗi giây. Các số dư giữ độ sáng khi mở cửa sổ.
- **Xây dựng → Công trình** hiển thị cả xây mới lẫn nâng cấp. Thẻ trên bản đồ và mục tiêu mở rộng dùng lại luồng xây dựng.
- **Tiệm tạp hóa → Trang trí** bán đồ bằng Sakura. **Xây dựng → Trang trí** giữ Kho, Bộ sưu tập, thao tác đặt, di chuyển và cất đồ. Nút Đến Tiệm mở danh mục mua.
- Kiểm tra trên PC với hồ sơ riêng ở 720×1280 và 720×1600. Ảnh và nhật ký tại `builds/performance/D5.6.4/shop-1797849125716/`.

### D5.6.4.1 · Hiệu ứng nhận thưởng, hồ sơ và huy chương

- Dùng lớp RewardFlights riêng cho quà đã nhận, lưu tâm nguồn trước khi dựng lại HUD, tìm lại đích theo từng khung hình. Vé còn nguyên về avatar, dùng vé về ô tiền tương ứng. Bỏ thông báo thành công trùng lặp, giữ lỗi và banner mở khóa. Căn lại avatar, bìa, chỉ số hồ sơ và chi tiết huy chương.
- PC Godot 4.4.1, APPDATA và OUT cùng trỏ tới thư mục mới cho mỗi lần chạy. test_reward_hud.gd chạy cửa sổ 720×1280 và 720×1600 với --fixed-fps 30, 0 lỗi kiểm tra. Tiêu đề lệch 0 px, 45 icon kết thúc cách tâm đích 0 px. Đã thử ach_species_20, sunrise, điểm danh ngày 30, rương tân thủ, VIP, quà miễn phí, vé tim, xu offline, hủy và lặp earned video mock, bấm nhanh, đổi trang, refresh, lỗi ghi, giảm chuyển động và mất focus.
- test_a2_garden.gd (GARDEN_UI_ONLY=1, GARDEN_CAPTURE=1) đạt, gồm thư trên map, nhận tất cả và tự thu. Huy chương 104/104, tuần 96/96, Sakura 42/42, điểm danh 189/189, test_quests.gd đạt.
- Các lỗi ghi tệp tạm trong fixture là chủ động. Giữ hành vi lưu hiện có của Tiệm, lỗi ghi sau khi dùng vé vẫn có thể để lại thay đổi trong bộ nhớ, HUD báo lỗi và bỏ hiệu ứng. Một số lượt headless còn cảnh báo ObjectDB khi thoát. Chưa thử điện thoại hoặc quảng cáo thật.

### D5.6.4.2 · Hoàn tác khi Tiệm không lưu được thưởng

- Đã tái hiện cả 5 ca trên 1198a2f với lỗi ghi thật trong hồ sơ riêng. Dùng vé, quà miễn phí, rương và quà video nay chụp trạng thái Tiệm và ví, cộng tiền im lặng, ghi một lần rồi mới phát tín hiệu. Nếu ghi lỗi, khôi phục cả hai bên. Popup giữ nút thử lại và hiện lỗi. Không đổi định dạng save, giá, hạn mức, mua vé hay buff.
- Video đã xem đủ giữ ID và giá trị ban đầu trong RAM. Khi ghi lỗi, thử lại sau mỗi 3 giây lúc trò chơi hoạt động. Đóng quảng cáo hoặc đổi trang không xóa quyền nhận. Nếu tắt hẳn game khi vẫn chưa ghi được, quà chờ có thể mất.
- PC Godot 4.4.1, mỗi lượt dùng thư mục APPDATA và OUT mới, cùng đường dẫn. Backend 110/110 với thu nhập khóa 1 xu/giây. Kiểm tra cùng ID, thứ tự tín hiệu, lượt và hồi chiêu, lần lưu khác, đọc lại từ đĩa, video hủy, earned lặp/muộn, lỗi ghi liên tiếp và Sakura. Video xu vẫn cấp 1.800 xu sau khi tăng thu nhập lên 9 xu/giây.
- HUD cửa sổ 720×1280 và 720×1600 đều 0 lỗi, mỗi lượt đo 49 icon lệch 0 px. Đã thử thông báo lỗi, thử lại vé và rương, quà miễn phí và video vé khi đổi trang. Tiệm 11/11, buff 6/6, Sakura 42/42, điểm danh 189/189, tuần 96/96, giao diện vườn A2 0 lỗi. Một số lượt headless báo ObjectDB và tài nguyên còn dùng khi thoát. Lỗi mở tệp tạm do fixture cố ý gây ra. Chưa thử điện thoại hay quảng cáo thật.
- Log trong builds/performance/D5.6.4.2/ tại log.txt của từng thư mục. Trước sửa dùng before-1797852315502. Sau sửa dùng backend-1797852737755, hud1280-1797852684704, hud1600-1797852694027, test_d547_option_b2-1797852688493, test_d546_buff_timing-1797852696336, test_garden_sakura-1797852689684, test_d553_attendance-1797852690935, test_weekly_quests-1797852693380 và garden-1797852720151.

## D5.6.5 · APK debug thử quảng cáo có thưởng

- Trên dev tại 07c7fa9, thêm preset Android AdMob Test trong export_presets.cfg. Giữ nguyên hai preset cũ. Loại builds/* và sáu thư mục tài nguyên nguồn khỏi preset mới để tránh đóng gói ảnh kiểm thử. Không đổi UI, giá, phần thưởng hay giới hạn.
- scripts/managers/rewarded_ads_manager.gd chọn provider theo cờ yumori_admob_test và tự tải lại khi lỗi. scripts/systems/yumori_admob_test.gd chuyển callback theo mã yêu cầu. tests/test_yumori_admob_bridge.gd kiểm tra callback mô phỏng. Giữ hai tệp .gd.uid tương ứng. tools/yumori_admob/prepare.py tạo android/yumori_test riêng và chép tools/yumori_admob/YumoriTestAds.java vào template. Bản thử dùng ID mẫu Google, không chuyển sang mock khi thiếu plugin.
- Godot và android_source.zip 4.4.1 stable, Python 3.14.11, JDK 17 trong %TEMP%/yumori565kit, Android SDK 36, Build Tools 35.0.0, Gradle 8.13, AGP 8.13.2, Kotlin 2.3.0, Google Mobile Ads 25.6.0. Khi xuất lại dùng cấu hình Godot trỏ đến JDK 17. Bản build này dùng APPDATA riêng ở %TEMP%/yumori565kit/export để giữ nguyên cấu hình Java 25 của máy.
- PC với hồ sơ riêng trong builds/performance/D5.6.5/ đạt bridge 17/17, rollback 110/110, HUD 720×1280 và 720×1600 mỗi lượt 49 icon lệch 0 px. Tiệm 11/11, buff 6/6, Sakura 42/42, điểm danh 189/189, tuần 96/96. Fixture cố ý gây lỗi ghi tạm và cảnh báo show/load. Một số lượt headless báo ObjectDB và tài nguyên còn dùng lúc thoát. Không thấy lỗi script.
- Xuất debug thành công tại builds/android/Yumori-AdMob-Test.apk, 297.198.001 byte. SHA-256 `23F2DF659EB5831D520DB7EB5D5D80107B7391F53711087EBA2C73926CF5C159`. Godot chọn Build Tools 35.0.0 và bỏ qua project con cũ. Gradle đóng gói nguyên hai thư viện native do không strip được.
- apksigner xác nhận chữ ký v2. aapt xác nhận Yumori Ad Test 0.1.0 (1), com.yumori.resort.adtest, debuggable, arm64-v8a, min 24, target 35, INTERNET, ACCESS_NETWORK_STATE, plugin v2 YumoriTestAds và app ID mẫu ca-app-pub-3940256099942544~3347511713. DEX có đúng một định nghĩa mỗi lớp YumoriTestAds và MobileAds cùng ID video mẫu ca-app-pub-3940256099942544/5224354917. Đã kiểm tra CRC, cờ tính năng và loại thư mục kiểm thử khỏi APK.
- adb devices -l không có thiết bị. Chưa cài hay chạy trên điện thoại. Cần thử video demo Google, nhận thưởng từng loại, đóng sớm, bấm liên tiếp, đổi trang, chuyển nền, mất mạng và kết nối lại, âm thanh, input, safe area và lưu trên máy. Chỉ dùng APK này để thử nội bộ.

## D5.6.6 · Thử AdMob trên OPPO CPH2363

- PASS kết nối ADB Wi-Fi, Android 13 (API 33), arm64-v8a. APK com.yumori.resort.adtest phiên bản 1 đã cài trùng SHA-256 với bản debug D5.6.5 đã kiểm chữ ký v2 và ID mẫu. Không cài lại. SHA-256 `23F2DF659EB5831D520DB7EB5D5D80107B7391F53711087EBA2C73926CF5C159`.
- PASS khởi động nguội từ launcher. FAIL khởi tạo provider trong game. Mở Yumori Ad Test và theo dõi log của tiến trình. Lúc 19:19:26.304 có “Completed initialization for Godot plugin YumoriTestAds”, sau đó 19:19:28.718 có “YumoriTestAds missing. Check Gradle and merged manifest.” Không thấy callback loaded. Log đã lọc ở builds/performance/D5.6.6/20261221-191919/bridge.log.
- Nghi vấn cần kiểm chứng bằng bản debug mới là has_method trong scripts/systems/yumori_admob_test.gd. Godot 4.4.1 tra phương thức JNI qua method_map trong callp. Log hiện tại chưa phân biệt được nhánh kiểm tra singleton, signal hay method thất bại.
- Ca 1 CHƯA THỬ đóng trước earned. Ca 2 CHƯA THỬ xu, tim, đá quý, vé xu 1 giờ và Sakura.
- Ca 3 FAIL ở bước sẵn sàng tải quảng cáo. CHƯA THỬ hiển thị demo, earned, đóng, tải tiếp, bấm nhanh, âm thanh, Back, cảm ứng, vùng an toàn và chuyển nền.
- Ca 4 CHƯA THỬ mất mạng và tải lại. Ca 5 CHƯA THỬ lưu và mở lại sau nhận quà. Không bấm quảng cáo hoặc thay đổi mạng.

## D5.6.6.1 · Kết nối AdMob trên OPPO CPH2363

- scripts/systems/yumori_admob_test.gd chỉ kiểm tra has_method với đối tượng thử được truyền vào. Với singleton của engine, kiểm tra đối tượng, signal test_ads_event và kết quả connect. scripts/managers/rewarded_ads_manager.gd báo rõ nguyên nhân khi khởi tạo lỗi. Mở rộng tests/test_yumori_admob_bridge.gd. Giữ nguyên Java, template, ID mẫu và luồng cấp quà.
- PC PASS với Godot 4.4.1 và hồ sơ riêng. Bridge 21/21 gồm mô phỏng Node, hai cảnh báo fixture có chủ đích. Hoàn tác phần thưởng 110/110. Log trong builds/performance/D5.6.6.1/.
- APK debug builds/android/Yumori-AdMob-Test-D5.6.6.1.apk, 297.198.505 byte, SHA-256 `FD9816D69F97EE6E16D57D4903C2FAC250ABD3A47DE936274CF89B8220ED1C4B`. PASS chữ ký v2, cùng chứng thư D5.6.5, com.yumori.resort.adtest, arm64-v8a, min 24, target 35, cờ yumori_admob_test, plugin và hai ID mẫu Google.
- OPPO CPH2363 Android 13 PASS cập nhật giữ dữ liệu qua adb install -r. Hash APK đã cài khớp bản mới. PASS khởi động nguội, gọi JNI và tải quảng cáo demo. Log lọc ở builds/performance/D5.6.6.1/oppo/bridge-7528.log. Lúc 19:28:00.778 có “bridge connected class=JNISingleton” và “requesting loadTest”, lúc 19:28:12.341 có “loaded demo”. Không còn lỗi missing.
- Trước thao tác video, save có 20 đá quý và chưa ghi lượt video. Túi đá quý dự kiến cộng 5, dùng 1/3 lượt và chờ 3.600 giây.
- Ca 1 PASS đóng sớm. Lúc 19:30:23.204 có shown, 19:30:30.308 closed, không có earned. Qua thời gian chờ 15 giây vẫn chỉ 3 giao dịch video, không trừ thêm lượt. Đã tải video mới lúc 19:30:32.068.
- Ca 2 PASS đá quý 20 → 25, 1/3 lượt đã dùng, chờ 3.600 giây. PASS vé xu 1 giờ trong túi 1 → 2, dùng 1/1 lượt. Tim có 1 earned, lưu 1/6 lượt, chờ 1.200 giây, số dư 123 → 294 gồm cả thu nhập nền. Chưa đối chiếu riêng giá trị tim hiển thị trước khi xem.
- Ca 3 PASS thứ tự shown → earned → closed → loaded demo cho 3 lượt trên. Giờ earned tương ứng 19:29:28.667, 19:29:53.975 và 19:30:19.862. Đối chiếu dữ liệu save đã lọc trong builds/performance/D5.6.6.1/oppo/rewards.log.
- Ca 5 PASS sau khởi động nguội lại. Vẫn 25 đá, 2 vé xu 1 giờ, 3 giao dịch video. Lượt dùng và thời điểm hết chờ không đổi. Không cấp trùng. Tiến trình mới báo loaded demo lúc 19:31:31.603.
- CHỜ THỬ video xu và Sakura (ca 2), nhãn demo trên màn hình, bấm nhanh, âm thanh, cảm ứng, Back, vùng an toàn và chuyển nền thủ công (ca 3), ngắt mạng trước khi tải và kết nối lại (ca 4). Không tự bấm quảng cáo hay thay đổi mạng điện thoại.

## D5.6.6.2 · Đối chiếu video trên OPPO và dung lượng APK

- 21/12/2026, từ 20:23 giờ Việt Nam. CPH2363 kết nối ADB không dây. SHA-256 của base.apk trùng bản AdMob Test D5.6.6.1. Chỉ đọc logcat và save, không build, cài lại, ghi save, bấm quảng cáo hay đổi mạng. Bằng chứng lọc lưu tại `builds/performance/D5.6.6.2/` (before.json, save.jsonl, bridge.log).
- Mốc ban đầu có 179.551 xu, 337 tim, 25 đá quý, 6 cánh Sakura và 3 giao dịch video đã xử lý.
- **Xác nhận số tim lượt cũ** lúc 19:30:19. Giao dịch `shop:ad:gift_video_hearts:134236494:3` có delta +169 và balance_after 292, tức 123 → 292. Mốc 294 trước đây bao gồm 2 tim ngoài giao dịch. Chưa có ảnh hoặc số hiển thị để so khớp. Lượt mới phụ thuộc tốc độ tim tại thời điểm tính thưởng × 1.200 giây.
- **Chờ thử xu và Sakura.** Tám công trình ACTIVE cấp 1, nhân viên cấp 1, tốc độ cơ bản 89,5 xu/giây. Nếu giữ nguyên, dự kiến +161.100 xu (× 1.800 giây, không nhân buff), chờ 900 giây, tối đa 8 lượt/ngày. Sakura dự kiến +5 (6 → 11 nếu không phát sinh khoản khác), tối đa 2 lượt/ngày, không chờ. Đối chiếu từng earned với giao dịch và số lượt để tránh tính cả thu nhập nền.
- **Chờ thử mất mạng và giao diện.** Mã đặt thời gian thử lại 3, 6, 12, 24, 48 rồi 60 giây sau lỗi tải. Cần quan sát load_error → requesting loadTest → loaded demo khi mạng trở lại. Chưa xác nhận chuyển nền, âm thanh, Back, cảm ứng và vùng an toàn sau quảng cáo trên máy.
- **Đã kiểm tra APK** 297.198.505 byte. Texture chiếm 198,55 MB. 30 tài nguyên lớn nhất chiếm 48,41 MB. Có 55 cặp trùng nội dung import (6,48 MB bản lặp), 57 nhóm trùng tại nguồn và 7 ứng viên chưa thấy tham chiếu (1,31 MB). Các nhóm có thể giao nhau. Chưa xóa hay giảm chất lượng asset. Xem [báo cáo](D5.6.6.2-APK.md) và [danh mục 1.110 tài nguyên](D5.6.6.2-assets.csv).

### D5.6.6.2 · Mốc kiểm tra lại trên OPPO ngày 21/12/2026

- 20:32:18–20:41:43 (UTC+7), logcat lọc theo PID của com.yumori.resort.adtest. Mất kết nối hoặc đọc ADB gián đoạn lúc 20:36:11–14, 20:38:01, 20:39:41 và 20:41:20. Đã đọc bù từ mốc đầu theo PID sau khi kết nối lại. Không có sự kiện quảng cáo mới trong log còn lưu. Không coi gián đoạn ADB là bằng chứng thử mất mạng.
- Save đọc lúc 20:32:20 và 20:41:43 không đổi, 179.551 xu, 337 tim, 25 đá, 6 Sakura, 3 giao dịch video. Cả 8 công trình hoạt động và 7 nhân viên cấp 1. Thu nhập cơ bản tính từ save là 89,5 xu/giây. Chưa xem được giá trị hiển thị trên điện thoại. Giỏ xu chưa ghi lượt (0/8, không có thời điểm chờ), dự kiến +161.100 nếu tốc độ lúc yêu cầu vẫn vậy, sau đó 1/8 và 900 giây. Sakura 0/2, không chờ, dự kiến +5 tách riêng thu thư. Tim 1/6, đã hết chờ, lượt cũ +169.
- **CHỜ THỬ** xu, Sakura qua số dư trong Trang trí, số tim hiển thị trước lượt mới, nhãn demo, bấm nhanh, chuyển nền, âm thanh, Back, cảm ứng, safe area và chuỗi load_error → requesting loadTest → loaded demo. Giữ nguyên APK D5.6.6.1 trên OPPO và chỉ đọc save.

## D5.7.1 · Thử lọc tài nguyên trên PC

- dev tại 60d61ee. Giữ nguyên preset chính, bổ sung Android AdMob Test D5.7.1 Size không runnable. Bản đối chứng cũ 297.198.505 byte đúng hash. Xuất thêm control 297.198.601 byte do cache UID của CSV tài liệu thay đổi. Bản onsen 285.251.510 byte, master 283.415.662 byte, gộp 271.468.555 byte. Giảm thực 25.730.046 byte (8,6575%) so với control.
- Bản thử nhỏ nhất `builds/android/Yumori-D5.7.1-size.apk`, SHA-256 `f5311527c8b01d4156f616ae5d8094f9a5bee71b00dd9d23e21ddf61673a9b45`. CRC, chữ ký v2, manifest và ID mẫu đã kiểm tra. ZIP loại đúng 58 mục, 1.043 texture còn lại giữ nguyên SHA-256. Không sửa asset nguồn, shader, UID hay map.
- Staging thiếu 27 texture và 2 scene 2D cũ. PASS boot A2, tutorial bước 2, ảnh ngày đêm, bridge 21/21, rollback 110/110, HUD, Trang trí 887/887, Sakura 42/42, huy chương 104/104. Ảnh album VIP và huy chương khớp từng pixel. Còn lỗi trên cả staging đầy đủ và đã lọc ở test_a2_production_world, test_a2_concept và test_d552_staff_mastery. Chưa xác minh APK thử trên Android. Xem [số đo, danh sách giữ và loại, lỗi test và cách tái tạo](D5.7.1-APK.md) và [công cụ so APK](../tools/compare_apk.py).

## D5.7.2 · Cầu, Sổ tay nghề và hồi quy A2

- 21/12/2026, dev từ 1f7c376. [Báo cáo QA](D5.7.2-QA.md). Godot 4.4.1 trên hai staging D5.7.1 full và cut, kiểm tra cùng mã và hồ sơ PC riêng. Không đổi asset, preset, APK, save điện thoại hoặc quảng cáo.
- Sửa runtime cầu. Vị trí chờ thứ hai 4,37 m nằm ngoài cổng 3,95 m làm mất lượt FIFO khi lùi. Giữ vé trong vùng chờ cho đúng hướng đã đăng ký, trả vé khi hủy để đứng chờ hoặc tương tác. Kiểm tra đổi đích, hủy và despawn. Fixture cũ đo 12 giây và lẫn khách nền. Giữ ngưỡng qua 3,70 m và kiểm tra slot thật, không đổi tốc độ, va chạm hay lan can.
- PASS cả hai bản, seed 572/573/574. Đơn 1/1, cùng chiều 2/2, ngược chiều 2/2, bốn khách 4/4 và đợt kế 4/4 trong 26,07–27,23 giây. Cao độ và vượt hành lang 0,0000 m. Test cặp lặp 20/20 mỗi hướng. Ảnh OpenGL của cầu giống nhau trên full và cut. Log và ảnh trong builds/performance/D5.7.2/.
- Sửa fixture Sổ tay nghề, khởi tạo thực qua GameManager, giữ chốt lưu production. PASS 46/46 mỗi bản gồm lỗi ghi, hoàn tác, thử lại, đọc đĩa, Back và huy hiệu ở hai kích thước. Sửa kiểm tra Drift_petal, Drift_maple, zoom 20:9, vùng an toàn, phạm vi ảnh HUD và môi trường. Ramen trả tiền một lần ở 16,08 giây và dọn xong ở 21,33 giây. PASS tutorial 2 → 3, HUD, bridge 21/21 và rollback 110/110. Còn cảnh báo khi thoát và renderer dummy được ghi trong báo cáo.
- OPPO D5.6.6.1 chỉ đọc. Video xu ghi +161.100 theo giao dịch, khớp HUD 89,5/s × 1.800, lượt 1/8 chờ 900 giây. Tim mới +149, lượt 2/6 chờ 1.200 giây. Đá +5. Ghi nhận show_error expired_or_unavailable rồi tự yêu cầu tải lại và loaded demo. CHỜ THỬ Sakura, đối chiếu giá trị hiển thị trên nút, thao tác giao diện và phục hồi sau mất mạng thật. Có log can_process khi node ngoài cây chưa rõ nguồn. Chưa chạy mã D5.7.2 trên điện thoại.

## D5.7.3 · Android Size và Video Sakura

- 21/12/2026, dev từ cd60722. [Báo cáo, hash, cách thử và giới hạn](D5.7.3-Android.md). R2 debug đã cài trên OPPO CPH2363 Android 13 bằng install -r, base.apk khớp, save không đổi qua hai lần cập nhật. Bản cuối `builds/android/Yumori-D5.7.3-r2-size.apk` SHA-256 `799c12d446d3d7a3fad16a9b8b4e0e2532a1631d3e0f319b1e312c42e9b2c7f6`. Control 297.200.593 → Size 271.470.543 byte, giảm 25.730.050 (8,66%). Đúng 58 mục loại, 1.043 texture nguyên vẹn. Giữ preset và ID demo.
- Tách lý do show_error, làm mới quảng cáo hết hạn khi READY và resume, khóa nút Sakura khi tải/lỗi. Sửa HUD gỡ nút giữa lần nhả tay. PC 17/17 cả full và cut, bridge 21/21, rollback 110/110, HUD, Sakura 42/42, Garden 887/887, cầu hai đợt 4/4 và 20/20 mỗi hướng. Nhấn giữ không lỗi, Sổ tay nghề 46/46.
- OPPO D5.6.6.1 có lỗi show gộp. Size đầu xác nhận ngày đêm, quán mì, cầu và người chơi tự xem +5 Sakura, 6 → 11, còn 1/2, không cooldown, không thu thư, một giao dịch. Đường vào là Tiệm → Trang trí → Nhận Sakura. R2 mở lại giữ 11 Sakura, Đội ngũ, Tiệm, Trang trí, album VIP, Back, chuyển nền và resume đạt, không còn can_process trong hai phiên. Đã thoát game.
- CHỜ THỬ phục hồi mất mạng thật, 4 khách đối hướng trên máy và kiểm tra video thực trên r2 gồm nhãn, âm thanh, hiệu ứng, bấm nhanh và đóng sớm. Không dùng kết quả mock làm xác nhận Android.

## D5.7.4 · Release AAB đo nội bộ và hiệu năng OPPO R2

- 21/12/2026, dev từ 7cd76c4. [Báo cáo, hash, lệnh tái tạo và ba ưu tiên](D5.7.4-Release-Measure.md). Hai AAB unsigned ngoài repo, Control 237.019.697 → Size 211.287.832 byte (−10,86%). Ước tính tải OPPO 236.274.738 → 210.554.423 byte gồm installTime. Loại đúng 58 mục, chỉ đổi thêm chỉ mục installTime/assets.pb, 1.043 texture giữ nguyên. Thêm tools/prepare_574.py và tools/audit_574.py.
- Chưa đạt 16 KB. ZIP qua zipalign nhưng libc++_shared.so và libgodot_android.so từ AAR release Godot 4.4.1 có LOAD 4 KB. Thử NDK r27d riêng cho Size giảm thêm 1.395.065 byte tải OPPO, không đổi căn chỉnh ELF. Không cài gói đo, không phát hành.
- OPPO CPH2363 Android 13 giữ APK debug R2. Trung vị Activity 2.076 ms, kiểm tra chạm HUD thành công muộn nhất theo trung vị 19,82 giây gồm trễ chụp ADB. Ba mẫu SurfaceView 60 giây đạt 9,52 FPS đứng yên, 11,03 kéo/zoom và 8,88 khi lặp Tiệm → Trang trí. PSS 883.074 kB sau 5 vòng. Chưa đo tốc độ release.
- R2 video Sakura cuối +5, 12 → 17, một giao dịch mới, còn 0/2, không cooldown, không thu thư. Người chơi báo thao tác ổn. Đã thoát bằng Back. Bỏ qua đóng sớm theo yêu cầu. CHỜ THỬ mạng thật, bốn khách ngược chiều và resume sau hơn 55 phút.

## D5.7.5 · 21–22/12/2026 · Godot 4.5.2 trên bản sao

- [Báo cáo native và hiệu năng](D5.7.5-Native-Perf.md) · [Diff tương thích Garden](D5.7.5-compat.patch). Giữ repo ở 4.4.1. Trên staging, sửa cập nhật region giúp Garden từ 22 lỗi còn 0/887. Cầu ba seed qua 4/4 cả hai đợt, 20/20 mỗi hướng. Tutorial 2 → 3, D573 17/17, bridge 21/21, rollback 110/110, mastery 46/46, Garden Sakura 42/42 và HUD đạt.
- Hai ELF ARM64 và ZIP đạt căn chỉnh 16 KB. RELRO có cuối vùng lẻ, làm tròn không chồng LOAD tiếp theo. Runtime 16 KB CHỜ THỬ. Size giảm 25.728.579 byte AAB, giảm 25.718.873 byte tải OPPO, giữ nguyên 1.043 texture.
- OPPO CPH2363 trang 4 KB, bản đo riêng cấp 3 HIGH 7 khách. Trung vị Activity 796 ms, onCreate → HUD 8.506 ms. Release 60 s tĩnh / kéo / Tiệm đạt 11,83 / 11,22 / 11,17 FPS, debug cùng engine 11,90 / 11,25 / 11,02. PSS release tăng 3.021 kB sau 5 vòng UI.
- Profile release riêng, ba cặp giảm tạm scale 3D còn 0,70 cho 11,67 → 18,83 FPS (+61,4%), còn răng cưa, chưa đạt 30 FPS. Không áp dụng vào game chính. Giữ R2 và save riêng. CHỜ THỬ mạng thật và resume dài trên R2.

## D5.7.6 – D5.7.7 · 22/12/2026 · Thử nghiệm 2D Isometric độc lập & Environment Polish (`experiment/2d-isometric`)

- Phát triển độc lập trên worktree `D:/Project/yumori-2d` (branch `experiment/2d-isometric`), giữ nguyên `dev` và toàn bộ source 3D tại `D:/Project/yumori` (`eda5e7f`).
- **D5.7.6 & D5.7.6.1 ([D5.7.6-2D-vs-3D.md](D5.7.6-2D-vs-3D.md)):** Dựng thế giới 2D thuần (`Node2D` + `Camera2D`, `disable_3d=true`, 0 node 3D), 25 tile nền tĩnh chiếu trực giao, cầu cong 16 đoạn, 7 khách `AnimatedSprite2D`, `ConceptHUD` gốc. Đo 18 lượt SurfaceFlinger A/B trên OPPO CPH2363 (`1080×2400`): 2D đạt **59,67 / 46,35 / 48,60 FPS** (Idle / Pan / Shop) so với 3D **11,23 / 10,85 / 10,70 FPS**, giảm ~10–12,6% RAM PSS. Kiểm thử PC bắt buộc `verify_2d_pc.gd` đạt 100% với tutorial thực tế (`trace=[0,1,2,3,5]`) và 120/120 lượt cầu.
- **D5.7.7 ([D5.7.7-Environment-Polish.md](D5.7.7-Environment-Polish.md)):** Nâng cấp shader sông pastel turquoise 2-noise (`river_2d.gdshader`), khôi phục 65 chi tiết hai bờ sông, bóng cầu & 10 đèn lồng (trụ cầu + cổng vào), 12 cụm rìa cây `ValleyRim`, 21 bóng tiếp xúc, 5 cá koi bơi có bóng trong ao, gợn nước onsen/chân cầu, 14 cánh hoa anh đào rơi thưa và tối ưu batching còn 3 `ShaderMaterial` gió dùng chung. Đo 9 lượt SurfaceFlinger trên OPPO (`com.yumori.resort.ab2d577b`): **Idle 59,67 FPS** (`p95 = 17,05 ms`), **Pan 54,28 FPS** (`p95 = 33,53 ms`), **Shop/UI 43,33 FPS** (`p95 = 33,72 ms`), PSS `~613–629 MB`. Chưa merge vào `dev`.
- **D5.7.7.1 ([D5.7.7.1-Bridge-Paths-Patch.md](D5.7.7.1-Bridge-Paths-Patch.md)):** Áp bản vá cầu `ArrayMesh` 16 đoạn chuẩn UV, lưới đường đi chung `AStar2D` (`ResortPaths` — 42/42 tuyến, 240/240 lượt qua 2 cầu ngược chiều), đệm bờ ao koi `0,24 m` và tạm ẩn hạt/gợn khi mở modal. Đo 9 lượt SurfaceFlinger trên OPPO (`com.yumori.resort.ab2d5771`): **Idle 55,80 FPS**, **Pan 48,38 FPS**, **Shop/UI 45,53 FPS**, `p95 ≤ 33,75 ms`, PSS `~611–615 MB` — đạt trọn vẹn mọi mục tiêu. Chưa merge vào `dev`.
- **D5.7.7.2 ([D5.7.7.2-Animal-Navigation.md](D5.7.7.2-Animal-Navigation.md)):** Tái sử dụng `FacilityRegistry3D` cho 2D (vòng đời đủ 5 giai đoạn từ cổng đến rời khu, capacity, hàng chờ `Q1..Q3`, slots không chồng chéo), nâng cấp `ResortPaths` (cắt đủ thân cây/đá/hàng rào/Decor, ưu tiên đường đất, rebuild động sạch), thêm `SpatialHash2D` tránh va chạm cục bộ, sửa khít khe lan can xa – mặt ván cầu. Integration test A–E đạt 100% (7/15/30 khách × 10 phút, xây công trình động, 42/42 tuyến đi bộ thực tế — **0** xuyên vật cản/rơi nước/kẹt/teleport/vượt capacity/thưởng trùng). Quay video PC 60 giây, build APK `ab2d5772` và đo OPPO Idle đạt **55,35 FPS** (`p95 = 33,51 ms`, PSS `~608 MB`); các lượt `pan`/`ui`/15/30 khách chờ nối lại ADB. Chưa merge vào `dev`.
- **D5.7.7.3 ([D5.7.7.3-Service-Motion.md](D5.7.7.3-Service-Motion.md)):** Siết ngân sách chuyển động từng tick (`move_speed * dt + 0,0001`), khách đi bộ thực đến mọi vị trí phục vụ/hàng chờ/lối ra/cổng, tách riêng bước vào bồn tắm hợp lệ ở một tick độc lập (`allow_occupy` trong `_route_to_service`) và đi bộ ra khỏi bồn có giới hạn tốc độ, giữ nguyên FPS dùng chung của `SpriteFrames` (`7.0 -> 7.0`). PC pass 100%: `test_nav_parity_5772.gd` (Tests A–E + `service_motion_30_60_120`, `teleport_events=0`, `INT_EXIT=0`), `verify_2d_pc.gd` (240/240 lượt qua cầu đi bộ thực, `VERIFY_EXIT=0`), quay clip cận cảnh 35s PC + 4 ảnh kiểm chứng. Build APK `com.yumori.resort.ab2d5773` và hoàn tất đủ 13 lượt SurfaceFlinger trên OPPO CPH2363: **7 khách Idle 59,63 / Pan 55,12 / Shop 50,52 FPS** (`p95 ≤ 33,66 ms`, PSS `~598 MB`), **15 khách 59,59 FPS**, **30 khách 59,37 FPS** (`p95 = 17,14 ms`). Chưa merge vào `dev`.
- **D5.7.8 ([D5.7.8-Decor-Placement.md](D5.7.8-Decor-Placement.md)):** Dọn 7 APK benchmark/profiling cũ trên OPPO CPH2363 (giải phóng `~1,78 GB`), cố định 1 package thử nghiệm 2D duy nhất `com.yumori.resort.ab2d5773` (`Yumori 2D Test`, cập nhật bằng `adb install -r`). Triển khai hoàn chỉnh `DecorManager2D` + `GardenEditor2D` (preview xanh/đỏ + footprint isometric, kéo 1 ngón bù lệch tay, nhấn giữ sửa/lật/thu hồi theo `instance_id` riêng, kiểm tra thông tuyến không rebuild graph khi kéo, lưu/tải qua `SaveManager`), hoàn thiện Building Placement 2D (preview plot cố định, dựng sprite công trình + nhân viên thật, đăng ký facility & lưu), ánh xạ `soak -> bath` và giảm `stuck_events` Test A về `0`. PC pass 100% (`test_decor_building_578.gd`, `test_nav_parity_5772.gd`, `verify_2d_pc.gd`). Benchmark 13 lượt OPPO CPH2363: **Idle 59,67 / Pan 54,90 / Shop 50,43 / Placement 58,07 / 30 khách + 50 Decor 59,41 FPS** (`p95 ≤ 33,55 ms`). Chưa merge vào `dev`.
- **D5.7.8.1 ([D5.7.8.1-Visual-Alignment.md](D5.7.8.1-Visual-Alignment.md)):** Khôi phục chuẩn hình ảnh và bố cục 3D trên renderer 2D: port shader nước 2 lớp bồn tắm riêng (`private_tub_2d.gdshader`, loại bỏ đáy gỗ khô và viền đôi, giữ cao độ ngâm ngang ngực cho `private_bath`/`2`/`3`), dùng đúng tọa độ ghế thực (`TeaCushion_1..2`, `Stool_1..3`, quay mặt về bàn, bật đồ ăn/trà khi phục vụ), xuất hình học 3D chiếu 2D `NorthRetainingStones` (3.576 tam giác) & `MarketStonework` (210 tam giác) kèm chặn vách đá và mở lối cầu thang chuyển tầng, sửa lỗi 5 cá koi khởi tạo trên cỏ (`environment_polish_2d.gd`). Kiểm chứng đủ 11 ảnh cận cảnh + video PC 60s, pass 100% cả 3 bộ hồi quy PC (`NAV_EXIT=0`, `DECOR_EXIT=0`, `VERIFY_EXIT=0`), cập nhật `Yumori 2D Test` (`versionCode=8`) lên OPPO bằng `adb install -r` đạt **Idle 59,56 / Pan 55,00 / Shop 50,41 / Placement 57,78 FPS** (`p95 ≤ 33,56 ms`). Chưa merge vào `dev`.
- **D5.7.8.2 ([D5.7.8.2-Facility-Interior.md](D5.7.8.2-Facility-Interior.md)):** Dựng lại hệ thống nội thất & chỗ ngồi 2D dùng chung (`FacilityInterior2D`, `FacilitySeat2D`, `facility_interiors.json`) cho toàn bộ **17/17** công trình (gốc + mở rộng), loại bỏ hoàn toàn offset giả định từ `entry_p`. Quán trà (`tea_house`/`tea_house_2`) thay `service_table.png` (có tô mì) bằng bàn tròn gỗ `table.png`, đặt 2 đệm cân đối trong cột, hạ ấm trà/matcha/dango bám mặt bàn, chỉ hiện bánh wagashi khi phục vụ; quán mì (`food_stall`/`food_stall_2`) nâng mượt `visual_root` lên mặt ghế đẩu (`+0,28 m`, không mutate `world_pos`, 0 teleport) và bỏ trùng tô mì; khôi phục nhân viên hoạt hình sau quầy (`chr_staff_bear_tea_idle`, `chr_staff_cat_ramen_idle`, `spa`/`inn`/`shop`); thay thế bờ đá `NorthRetainingStones` bị cắt hình chữ nhật bằng đá rêu xếp lớp tự nhiên có cỏ mép trên & bóng chân đá. Kiểm tra đủ **20/20** loài, chụp **15 ảnh** gameplay thực tế (`2/2` Tea House, `3/3` Ramen, `2/2` Expanded Tea, Expanded Ramen, Private Bath) + **2 ảnh debug anchor** + **3 GIF động** + **video PC 60s** + `ASSET_REQUEST.md`; pass 100% cả 4 bộ kiểm thử PC; cập nhật `Yumori 2D Test` (`versionCode=9`) bằng `adb install -r` và đo 10 lượt SurfaceFlinger OPPO CPH2363 đạt **Idle 59,63 / Pan 55,31 / Shop 52,19 / Placement 56,36 / Stress 30+50 Decor 59,28 FPS** (`p95 ≤ 33,56 ms`). Chưa merge vào `dev`.
- **D5.7.8.3 ([D5.7.8.3-Back-Facing.md](D5.7.8.3-Back-Facing.md)):** Tích hợp hệ thống hướng ngồi (`facing_mode="back"` trên `FacilitySeat2D` & `facility_interiors.json`, tự động nạp `sit_back`/`eat_back` trong `GuestAnimationManifest` và fallback an toàn không lỗi cho các loài chưa có). Tạo và tích hợp 4 artwork RGBA mới đúng chuẩn: `chr_shiba_eat_back.png` (`1024×256`, pivot `128,241`), `chr_rabbit_eat_back.png` (`1024×256`, pivot `128,241`), quầy pha trà chữ nhật `tea_brew_counter.png` (`512×384`, pivot `256,352`) và đĩa bánh wagashi `prop_tea_set_served.png` (`256×256`, pivot `128,224`, không trùng tách trà) cho cả `tea_house` & `tea_house_2`; ghi nhận trung thực 4 sheet bị giới hạn quota sinh ảnh (`chr_shiba_sit_back`, `chr_capybara_eat_back`, `chr_capybara_sit_back`, `chr_rabbit_sit_back`) đang fallback mượt. Pass 100% `test_d5783_back_facing.gd` (`food_stall` 3/3, `food_stall_2` 3/3, `tea_house` 2/2, `tea_house_2` 2/2, 20/20 loài, 0 teleport), `test_nav_parity_5772.gd` và `verify_2d_pc.gd`. Cập nhật `Yumori 2D Test` (`versionCode=10`) bằng `adb install -r` và đo 10 lượt SurfaceFlinger OPPO CPH2363 đạt **Idle 59,70 / Pan 55,86 / Shop 52,49 / Placement 56,22 / Stress 30+50 Decor 53,54 FPS** (`p95 ≤ 33,59 ms`). Chưa merge vào `dev`.
- **D5.7.8.4 ([D5.7.8.4-Dining-Parity.md](D5.7.8.4-Dining-Parity.md)):** Tạo nhánh thử `experiment/2d-d5784` từ `bf54e02`, áp bản vá `yumori_5784.py` đưa 2 quán trà & 2 quán mì về chuẩn 3D (`dev` @ `eda5e7f`, dùng `service_table.png` subregion `(0,335,512,177)`, `DiningStaff2D` đi phục vụ/dọn bàn, khách ngồi chờ `sit` → nhận món `eat`/`drink`, `food_stall_2` 2 chỗ `CounterSpot_0..1`, dùng nguyên bộ sprite 3D gốc không tạo sheet mới). Bổ sung hiệu ứng ấm rót bản lề + dòng trà (`tea_kettle_hinged.png`, `tea_stream.png`), sửa lỗi scale Gấu pha trà ở `idle` đầu tiên và bổ sung tick `DiningStaff2D` trong `test_nav_parity_5772.gd`. Pass 100% `test_d5784_dining_parity.gd`, `test_nav_parity_5772.gd` (kể cả `service_motion_30_60_120`), và `verify_2d_pc.gd` (240/240 cầu, thưởng 1 lần). Cập nhật `Yumori 2D Test` (`versionCode=11`) lên OPPO CPH2363 bằng `adb install -r` đạt **Idle 59,63 / Pan 55,21 / Shop 52,21 / Placement 56,26 / Stress 30+50 Decor 59,39 FPS** (`p95 ≤ 33,56 ms`). Chưa merge vào `dev`.
