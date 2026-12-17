# Yumori A1 — Step 1 Architecture Audit & Bridge Root-Cause Evidence (`BRIDGE_ROOT_CAUSE.md`)

Measured on branch `dev` at commit `cff59b5` (`Godot 4.4.1.stable.official`, OpenGL 3.3 Compatibility, `720×1280`).

---

## 1. Actual Production Scene & Script Map (Zero Parallel Systems)

| Domain | Production Scene / Script | Role |
|---|---|---|
| **Official World** | `scenes/master_world/master_onsen_world.tscn` + `scripts/master_world/master_onsen_world.gd` | Official `SceneManager.MAIN_SCENE_PATH` gameplay scene |
| **Camera** | `scripts/hybrid_3d/hybrid_camera_3d.gd` | Orthographic isometric (`pitch = -35.264°`, `yaw = +45°`), touch pan/pinch, modal input blocking |
| **Depth & Rendering** | Hardware Z-buffer (`ALPHA_CUT_DISCARD`, `render_priority = 0`) across `HybridAnimal3D`, `MasterBridge3D`, `LivingArtworkProp3D`, `MainOnsenPool3D` | True 3D depth sorting by world foot/anchor position |
| **Navigation** | `NavigationRegion3D` baked via `MasterOnsenWorld._bake_master_navigation_3d()` + `NavigationAgent3D` per animal | Multi-surface courtyard + bridge deck corridors + river/obstacle obstructions |
| **Bridges** | `scenes/master_world/master_bridge_3d.tscn` + `scripts/master_world/master_bridge_3d.gd` | Unified `Yaw = +45°` `Rear`/`Deck`/`Front` visuals + 16-segment arched `ConcavePolygonShape3D` + `get_deck_elevation_at()` |
| **Guest AI** | `scripts/living_artwork/guest_spawner_3d.gd`, `animal_behavior_controller_3d.gd`, `animal_state_machine_3d.gd`, `interest_point_3d.gd`, `interest_point_registry_3d.gd` | 8-state FSM, staggered ticks, separation, stuck recovery |
| **Director & Services** | `scripts/master_world/master_resort_director_3d.gd`, `main_onsen_pool_3d.gd`, `reception_booth_3d.gd`, `dining_stall_3d.gd`, `expansion_station_3d.gd` | Purposeful Guest Journey + service lifecycle + `EconomyManager` integration |
| **Environment Motion** | `scripts/systems/wind_manager.gd`, `living_sakura_25d.gd`, `living_artwork_prop_3d.gd`, `master_river_3d.gd`, `shaders/living_artwork/*`, `shaders/master_world/*` | Vertex wind, water/river flow, particles |
| **Economy, Staff & Save** | `scripts/managers/economy_manager.gd`, `building_manager.gd`, `resort_progression_manager.gd`, `staff_manager.gd`, `offline_progress_manager.gd`, `quest_manager.gd`, `save_manager.gd` (v3), `yumori_ui/hud.gd` | All autoloads & official UI (`demo = false`) |

---

## 2. Measured BEFORE Baseline & Reproduced Issues (`before_03_bridge_debug_path.png`)

Visual debug evidence captured before A1 modifications:
- [before_01_overview.png](screenshots/before_01_overview.png)
- [before_02_play_zoom.png](screenshots/before_02_play_zoom.png)
- [before_03_bridge_debug_path.png](screenshots/before_03_bridge_debug_path.png)

### Issue A — Bridge Oncoming-Guest Width & Head-On Yield Gap
Measured on `Bridge_Center` (`span_length = 5.6m`, `deck_width = 2.6m`, `agent_radius = 0.50m`):
- `nav_half_w = 0.95m` → after Recast `agent_radius` erosion (`0.50m` each side), **effective walkable width = `0.90m`** (`|local.z| <= 0.45m`).
- Two oncoming guests passing side-by-side require at least `2 × 0.50m + 0.24m safety = 1.24m`.
- **`0.90m < 1.24m`**, AND `MasterBridge3D` had **`has_oncoming_yield_controller = false`**! When two guests enter from opposite banks simultaneously, neighbor separation pushes them laterally toward the red railing boundaries (`z = ±0.70m`), risking rail clipping or falling outside `get_deck_elevation_at()`.
- **Foot Projection Across Zooms (Verified on `before_03_bridge_debug_path.png`)**:
  - `arch_y` vs `get_deck_elevation_at()` error: `< 0.001m` (single elevation confirmed; zero double-elevation).
  - At `ortho = 8.5`: peak foot projects to screen `(434.0, 572.4)` vs `Deck` center `(434.0, 584.6)` (feet sit directly on top of painted wooden planks, between `Rear` `-0.70` and `Front` `+0.70` red debug curves).
  - At `ortho = 16.0`: peak foot `(434.0, 604.1)` vs `Deck` center `(434.0, 610.6)` — scales linearly with orthographic zoom.
- **Required Fix (Step 2)**: Add single-lane oncoming-guest traffic reservation & bridge-head waiting (`request_crossing`, `release_crossing`, `get_wait_point`) directly inside `MasterBridge3D` + `AnimalBehaviorController3D`, plus toggleable in-world debug overlay (`set_debug_overlay(true)`).

### Issue B — Environment Shaders Ignore `SceneTree.paused`
All 6 production environmental shaders used raw GPU `TIME` instead of a game-clock `sim_time` uniform:
1. `res://shaders/living_artwork/living_sakura_unified.gdshader`
2. `res://shaders/living_artwork/living_vegetation_25d.gdshader`
3. `res://shaders/living_artwork/living_water_25d.gdshader`
4. `res://shaders/master_world/master_river_flow.gdshader`
5. `res://shaders/master_world/master_staff_noren.gdshader`
6. `res://shaders/master_world/master_terrain.gdshader`

**Required Fix (Step 3)**: Drive a pause-synchronized `sim_time` accumulator from `WindManager._process(delta)` (automatically stops when `get_tree().paused = true`) and push it to all registered foliage/water/river/noren/terrain materials, plus add `HingedMechanism3D` (wheel, swinging lantern, sliding door) and pool contact ripples + stream collision foam.

### Issue C — Static Fixed-Center Staff Sandwiched Inside `FoodStall3D` & `TeaHouse3D`
- Baseline check confirmed `ramen_staff_is_static_quad = true` and `tea_staff_is_static_quad = true`: both `FoodStall3D` and `TeaHouse3D` pinned a static `MeshInstance3D` quad (`Staff`) between `InteriorAndRoof` and `CounterForeground`, with only 1 guest seat and timer-driven frame swapping instead of an independent walking actor traversing `Entry → Prep → Cook → Pass → Seat 1–3 → Clear`.
- **Required Fix (Step 4)**: Implement `ServiceRouteStateMachine`, `StaffActor3D`, `WalkableRamenKitchen3D`, and `WalkableTeaPavilion3D` on real walkable floors with distinct foot stand markers & tabletop prop anchors, genuine walking navigation, cancellation/reload cleanup, and single-payout `EconomyManager` integration.

### Baseline Performance Snapshot (`cff59b5`, `720×1280` Overview Camera)
- **Avg FPS**: `57.85 FPS`
- **p95 Frame Time**: `16.813 ms`
- **Avg Draw Calls**: `215.4`
- **Static Memory**: `44.85 MB`
