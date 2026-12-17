# Yumori — Core World & Gameplay Reconstruction Report (`RECONSTRUCTION_REPORT.md`)

## 1. Executive Summary
The Core World & Gameplay Reconstruction transformed `scenes/master_world/master_onsen_world.tscn` from disconnected sprites over a flat grass plane into a cohesive, living Japanese mountain onsen valley resort while preserving 100% of Yumori's 2D HD Hand-painted Living Artwork 2.5D style, approved animal artwork, player save files, and Phase 3.3–4.5 management systems.

- **Automated Regression Verification**: **31 / 31 test suites PASSED** (`tests/test_*.gd`, including new `tests/test_reconstruction_validation.gd`).
- **Live Real-Time OpenGL Validation**: Passed a continuous **300.009-second (5-minute)** live GL Compatibility run (`59.28 FPS` avg, `+1,776` real autonomous Coins, `0` river intrusions, `0` Koi OOB frames, save/reload intact) plus a post-fix **56-second** live check verifying `10` two-way bridge crossings and seated Tea House & Ramen dining.
- **Branch & Safety**: All changes live cleanly on `dev` (no auto-commit, no auto-push, Phase 5 / AdMob paused).

---

## 2. Key Architectural Changes Implemented

### World, Terrain & Environment (Reconstruction 01–02)
- **`shaders/master_world/master_terrain.gdshader`** + **`scripts/master_world/master_onsen_world.gd`**: Replaced uniform grass with a single-source `256×256` RGBA `layout_mask` blending woodland moss/ochre valley grass, organic Voronoi Japanese stepping-stone walkways & plazas (`R`), cedar wooden dining/building decks (`G`), spline-derived wet pebble riverbanks (`B`), and grounding contact AO (`A`).
- **`scenes/master_world/master_onsen_world.tscn`**: Rebalanced resort spacing across all zones (North cliffs + dual-tier waterfall, Center Main Onsen + Reception + single-file Queue, West Sakura Garden, SW Food Stall + Souvenir Shop cleanly separated, Waterside 3 bridges + Tea House + Koi Pond clear of river, East Ryokan + Massage + Zen Garden, South Gate).

### Unified Water, Bridges & Koi Pond (Reconstruction 03 & 07)
- **`scripts/master_world/master_river_3d.gd`** + **`shaders/master_world/master_river_flow.gdshader`**: Unified spline drives serene natural teal water surface (removed alpha-conflicting `RiverBankShoulder`), shoreline rock sprites, `WaterfallPlungeFoam`, `RiverWaterCollision`, and tight NavMesh water exclusion (`1.55m` clearance strictly under bridge decks).
- **`scripts/master_world/master_bridge_3d.gd`**: Unified `Node3D` rotation (`Yaw = +45°`, `BridgeVisuals.rotation = 0`) perpendicular to the river so `Rear`/`Deck`/`Front` sprites, 16-segment arched collider, sloped guardrails, and centerline NavMesh (`half_w = 0.95m`) share one exact coordinate frame with single elevation (`get_deck_elevation_at()`).
- **`scripts/master_world/master_onsen_world.gd`** + **`shaders/master_world/koi_underwater.gdshader`**: Fixed sliced/flying Koi by using clean `pond.png`, setting `hframes = 1, vframes = 1` (intact whole fish), constraining orbits inside the `+45°` rotated inner water basin (`max_r <= 0.82m`), and placing `KoiWaterSurfaceGlint` above the fish.

### Living Onsen, Purposeful Guest Journey & Active Buildings (Reconstruction 04–08)
- **`scripts/master_world/main_onsen_pool_3d.gd`** + **`scripts/hybrid_3d/hybrid_animal_3d.gd`**: Added `changing_main_onsen`, `BuildingManager` seat capacity enforcement (`4→8`), smooth step-in walk followed by official species `bath` animation, clean horizontal Z-buffer waterline clipping (`Seat_i.y = -0.30` beneath opaque `PoolWaterSurface` at `y = 0.08`, preserving `BILLBOARD_FIXED_Y` & hiding ground shadow), bubbly water collar + expanding ripples, and subtle diegetic status badges.
- **`scripts/living_artwork/animal_behavior_controller_3d.gd`** & **`animal_state_machine_3d.gd`**: Fixed two critical root bugs:
  1. Added `service_interaction_completed` emitted before `transition_to(IDLE)` (fixed Main Onsen 0-revenue timer-reset bug).
  2. Fixed `NavigationAgent3D` `path_height_offset = 0.0` and preserved Recast `safe_target.y` (fixed silent `is_target_reachable() == false` abort on distant stations and bridges).
  3. Ordered `_play_animal_anim()` before `fsm.transition_to()` so station-controlled animations are never overwritten.
- **`scripts/master_world/master_resort_director_3d.gd`**, **`reception_booth_3d.gd`**, **`dining_stall_3d.gd`**, **`interest_point_3d.gd`**: Implemented staged `JourneyStage` planning (`NEED_TICKET -> NEED_CHANGING -> NEED_ONSEN -> NEED_DINING_OR_SERVICE -> NEED_RELAXATION -> READY_TO_DEPART`), single-file isometric Reception queue with `ready_for_next_guest` auto-advance, smooth `OrderPoint -> SeatPoint` dining seating beside steaming matcha/ramen dishes (with soft radial steam puffs), and widened NavMesh clearance around all service counters.
- **`scripts/managers/decor_manager.gd`**: Added non-destructive save migration (`state.decor_inventory`) so saved decor rendered invalid by the reconstructed river/layout is returned safely to player inventory instead of deleted or placed in water.

---

## 3. Files Created & Modified
- **Created**:
  - `shaders/master_world/master_terrain.gdshader`
  - `shaders/master_world/koi_underwater.gdshader`
  - `shaders/master_world/animal_waterline.gdshader` *(kept as shader utility; Onsen uses clean hardware Z-buffer horizontal waterline to preserve native `AnimatedSprite3D` billboard + atlas frames)*
  - `tests/test_reconstruction_validation.gd`
  - `docs/reconstruction/WORLD_LAYOUT.md`
  - `docs/reconstruction/GUEST_JOURNEY.md`
  - `docs/reconstruction/WATER_AND_BRIDGE.md`
  - `docs/reconstruction/VISUAL_QA.md`
  - `docs/reconstruction/RECONSTRUCTION_REPORT.md`
  - `docs/reconstruction/screenshots/01_resort_overview.png` .. `08_waterfall_river_head.png`
- **Modified**:
  - `scenes/master_world/master_onsen_world.tscn`
  - `scripts/master_world/master_onsen_world.gd`
  - `scripts/master_world/master_river_3d.gd`
  - `shaders/master_world/master_river_flow.gdshader`
  - `scripts/master_world/master_bridge_3d.gd`
  - `scripts/master_world/main_onsen_pool_3d.gd`
  - `scripts/master_world/reception_booth_3d.gd`
  - `scripts/master_world/dining_stall_3d.gd`
  - `scripts/master_world/expansion_station_3d.gd`
  - `scripts/master_world/master_resort_director_3d.gd`
  - `scripts/hybrid_3d/hybrid_animal_3d.gd`
  - `scripts/living_artwork/animal_behavior_controller_3d.gd`
  - `scripts/living_artwork/animal_state_machine_3d.gd`
  - `scripts/living_artwork/interest_point_3d.gd`
  - `scripts/managers/decor_manager.gd`
  - `tests/test_master_world.gd`
  - `tests/test_economy.gd`
  - `docs/PROGRESS.md`

---

## 4. Verification Matrix & Remaining Items
- **Automated Tests**: `31 / 31 PASSED` (`test_reconstruction_validation`, `test_master_world`, `test_economy`, `test_ui_integration`, `test_resort_upgrades_and_decor`, `test_audio_manager`, `test_tutorial_flow`, `test_first_time_experience`, `test_core_gameplay`, `test_building_management`, `test_resort_progression`, `test_offline_progress`, `test_animal_collection`, `test_quests`, `test_achievements`, `test_staff_management`, `test_game_balance`, `test_save_migration`, `test_animal_behavior_3d`, `test_living_artwork`, `test_hybrid_3d`, `test_foundation`, + 9 foundation/artwork suites).
- **Live OpenGL Validation**: 300.009s continuous run + 56s post-NavAgent fix check; all 8 screenshots visually verified in `docs/reconstruction/VISUAL_QA.md`.
- **Remaining / Outside This Pass**: Physical Android device touch & performance profiling, optional gameplay video recording (`ffmpeg` unavailable on host), licensed `.ogg`/`.wav` audio assets for `docs/AUDIO_ASSET_CATALOG.md`, and Phase 5 / AdMob (explicitly paused).
