# YUMORI — C1–C6 Props Integration & Core Fixes QA Report

- **Branch:** `dev` (based on verified `HEAD = 1bae8c1cf9f9b154f11ba244686eae3e710afdfd`)
- **Engine:** Godot 4.4.1.stable (OpenGL 3.3.0 Compatibility, NVIDIA GeForce RTX 3050 Ti Laptop GPU)
- **Scope:** 3 Mandatory Fixes (Step-Based Locomotion, Press-and-Hold Continuous Upgrade, Private Bamboo Tub Visible-Water Centering) + Integration C1–C6 (36 static props)
- **Phase Status Note:** **B7** and **Phase D** are **NOT started** and **NOT marked complete**. Economy formulas, prices, save schema, service durations, and single-payment rules are **unchanged**.

---

## 1. Fix 1 — Step-Based Locomotion for All Guests & Staff (No Gliding / No Snapping)

### Root Causes Identified at `1bae8c1`
1. `scripts/a2/concept_slice.gd`: `_tween_guest_position()` used fixed-duration `0.25/0.35/0.38s` `Tween` glides for Reception, Private Baths, Secondary Onsen, Massage, and Ryokan, and `_cleanup_autonomous_visit()` teleported `anim_c.global_position = Vector3(rp.x, 0.0, rp.z)`.
2. `scripts/a2/facility_staff_actor_3d.gd`: `move_to_local()` used `Tween` + `< 0.02` snap, and moved stationary roles (`rabbit_spa`, `bear_spa`, `rabbit_inn`) that had no walk sheets.
3. `scripts/master_world/staff_actor_3d.gd`: snapped `global_position = target` when `dist <= arrival_tolerance` (`0.14m`) and kept playing walk when blocked by doors.
4. `scripts/master_world/main_onsen_pool_3d.gd`: `enter_bath()` used a `0.38s` `Tween` glide and `leave_bath()` teleported `animal.global_position = exit_pos`.
5. `scripts/master_world/walkable_ramen_kitchen_3d.gd` & `walkable_tea_pavilion_3d.gd`: snapped `animal.global_position = seat_points[idx]` on order placement.
6. `scripts/living_artwork/animal_behavior_controller_3d.gd`: bridge shoulder waiting moved `_animal.position` while forcing `"idle"` (sliding while idle).

### Changes Implemented
- **`HybridAnimal3D` (`scripts/hybrid_3d/hybrid_animal_3d.gd`):** Added stride-coupled locomotion API (`begin_walk_step`, `advance_walk_stride`, `plant_feet_idle`, `is_walk_stride_active`, `get_walk_frame_advances`). Leg animation frames advance strictly proportionally to real horizontal distance traveled, with scaled stride length for ultra-short steps (`0.04m–0.56m`).
- **`AnimalBehaviorController3D` (`scripts/living_artwork/animal_behavior_controller_3d.gd`):** Single locomotion owner per guest; added `command_step_to_world_position` (ultra-short & precision walking with zero arrival snap, `0.0005m` numerical epsilon kept in place without jumping) and `command_vertical_transition` (vertical-only elevation for bath entry/exit & cushions). Fixed bridge shoulder wait to step with stride-coupled walk frames and plant feet when stationary.
- **`StaffActor3D` (`scripts/master_world/staff_actor_3d.gd`):** Removed arrival snap; speed-limited per-delta steps with stride-coupled walk/serve frames; plants feet immediately when blocked.
- **`FacilityStaffActor3D` (`scripts/a2/facility_staff_actor_3d.gd`):** Removed `_pos_tween` and `move_to_local` completely. Mobile roles with real walk/serve strips (`cat_ramen`, `bear_tea`) step physically to each workstation & back home on cancel. Stationary roles without walk strips keep feet strictly planted (zero gliding, zero guest-sprite substitution) and turn via `flip_h`.
- **`MainOnsenPool3D`, `WalkableRamenKitchen3D`, `WalkableTeaPavilion3D`, `concept_slice.gd`:** Deleted `_tween_guest_position` & `_guest_bath_tweens`; replaced all bath/seat/counter/mat transitions with genuine step-based approach + vertical-only tub/pool/cushion transitions and non-teleport cancel recovery.

### Missing Staff Walk Sheets (Required Only If Stationary Roles Should Walk Between Slots in Future)
All stationary roles currently stay planted within arm's reach (no gliding, no fake guest-walk reuse). If future updates want cross-slot walking for these roles, the following sheets are missing:

| Role | Missing Action | Direction | Costume / Props | Spec |
|---|---|---|---|---|
| `rabbit_spa` | `walk` | Side-facing 3/4 (+X default, mirrored via `flip_h`) | Teal/cream spa kimono & headband, empty paws | `1024×256` RGBA8, 4 frames (`256×256`), pivot `(128, 241)` |
| `bear_spa` | `walk` | Side-facing 3/4 (+X default) | Forest spa tunic & belt, empty paws | `1024×256` RGBA8, 4 frames (`256×256`), pivot `(128, 241)` |
| `rabbit_inn` | `walk` | Side-facing 3/4 (+X default) | Pink Ryokan kimono & apron, empty paws | `1024×256` RGBA8, 4 frames (`256×256`), pivot `(128, 241)` |
| `bath_attendant` (B1) | `walk` | Side-facing 3/4 (+X default) | Teal bath attendant kimono & headband, empty paws | `1024×256` RGBA8, 4 frames (`256×256`), pivot `(128, 241)` |
| `tanuki_shop` | `walk` | Side-facing 3/4 (+X default) | Straw hat & souvenir shop happi/apron | `1024×256` RGBA8, 4 frames (`256×256`), pivot `(128, 241)` |
| `otter_shrine` | `walk` | Side-facing 3/4 (+X default) | Shrine miko/hakama attire | `1024×256` RGBA8, 4 frames (`256×256`), pivot `(128, 241)` |
| `otter_mill` | `walk` | Side-facing 3/4 (+X default) | Dark indigo carpenter samue & headband | `1024×256` RGBA8, 4 frames (`256×256`), pivot `(128, 241)` |

---

## 2. Fix 2 — Press-and-Hold Continuous Upgrade Controller

- **Implementation:** Persistent HUD-level hold state machine in `yumori_ui/hud.gd` (inherited by `scripts/a2/concept_hud.gd`), surviving `render()` rebuilds via logical key `(action, id, mode)` + deferred container-layout rect preservation (`_hold_layout_pending_frame`).
- **Centralized Timing Constants:** `HOLD_INITIAL_DELAY_SEC = 0.35`, `HOLD_REPEAT_START_SEC = 0.14`, `HOLD_REPEAT_MIN_SEC = 0.08`, `HOLD_RAMP_STEPS = 8`, `HOLD_DRAG_CANCEL_PX = 14.0`.
- **Covered Repeatable Buttons Only:** `QuickUpgradeButton` (`quick_upgrade`), Building List upgrade buttons (`building_upgrade_bulk`), Facility Detail Card upgrade button (`building_upgrade_bulk`), and Staff List upgrade buttons (`staff_upgrade`). Mode toggles (`x1/x10/x100/x1000/MAX`, `QuickBatchButton`), unlock, construct, claims, tabs, and close buttons **never** repeat.
- **Safety & UX Guarantees Verified (`tests/test_hold_upgrade_ui.gd` — 26/26 PASS):**
  - Single tap = strictly +1 upgrade; 1.6s hold = 11 continuous upgrades with `0.000000` cost difference vs manual sum; release stops immediately with **0** trailing click.
  - Lag spike (`delta = 2.5s`) causes **0** burst catch-up (clamped `dt`, max 1 transaction/frame).
  - Scroll drag (`> 14px` or scroll offset delta) cancels both hold & click (**0** accidental purchases).
  - Pointer exit, focus loss (`NOTIFICATION_APPLICATION_FOCUS_OUT`), 2nd finger touch, modal/page/mode change, disabled/max/unaffordable, and Quick Upgrade target-building switch all stop hold immediately.
  - Toast & SFX spam suppressed during continuous repeat ticks.

---

## 3. Fix 3 — Private Bamboo Tub Visible-Water Centering & Debug Overlay

- **Root Cause:** `concept_slice.gd` placed guests with an arbitrary `+ Vector3(0, 0.24, -0.10)` offset (`y ≈ 1.12m`), whereas the empty tub's truly visible water centroid under the `-35.264°` isometric camera sits near `y ≈ 1.65–1.85m` (`z = +0.02` between `TubBack z = -0.16` and `TubFrontRim z = +0.20`).
- **Implementation:**
  - `scripts/a2/private_tub_water_geometry.gd`: Single source of truth sharing exact ellipse & front-lip constants with `shaders/master_world/concept_tub_water.gdshader`. Computes the visible water region (`opening ∩ water − projected front cedar rim`) on the empty tub under real `Camera3D` projection (cached, auto-invalidated on camera/viewport/transform change, zero GPU readback), measures each species' per-frame waterline contact anchor across all 4 `bath` frames, and solves the exact root position on `z = +0.02` so the guest's waterline anchor projects directly onto the visible-water centroid (compensating per-frame pose drift in `_update_tub_bather_bob()`). `main_onsen` remains untouched.
  - `scripts/a2/private_tub_water_debug_overlay.gd`: Toggleable (`F8` or `set_tub_water_debug_enabled(bool)`) overlay showing cyan visible-water outline, green target centroid crosshair, magenta guest waterline anchor, and live `dX% / dY%` readout.
- **Automated Verification (`tests/test_locomotion_and_tub_centering.gd`):**
  - Evaluated **960 / 960** combinations (`20 species × 3 tubs × 4 bath frames × 2 portrait resolutions [720×1280, 720×1600] × 2 zooms [14.5, 24.0]`).
  - **Max projected error:** `dX = 0.000%`, `dY = 0.003%` (strictly `≤ 5.0%`).
- **GPU Visual Verification:** Direct match against `QA_REFERENCE/private_bath_before.png` confirmed Lop Rabbit (`dX=0.0% dY=0.6%` with gentle bob), Hamster (`dX=0.0% dY=0.8%`), and Polar Bear (`dX=0.0% dY=0.0%`) sit centered in the visible water with open turquoise water wrapping both front and back.

---

## 4. Integration C1–C6 (All 36 Static Props)

- Verified **36 / 36** SHA-256 checksums from `Yumori-C1-C6-v2/manifest.csv` (`copied=36, skipped=0, conflicts=0, bad=0`).
- Imported all 36 `512×512` RGBA8 PNGs (`hframes=1`, pivot `(256, 480)`) into `res://assets/concept_a/props/` via `ConceptPropsCatalog` (`scripts/a2/concept_props_catalog.gd`) with zero collision geometry from sprite bounds and zero texture-purity violations.
- Full item-by-item inventory and evidence recorded in [`docs/c/COVERAGE.csv`](COVERAGE.csv).

---

## 5. Automated & GPU Test Summary

### Headless Automated Suites (Godot 4.4.1 `--headless --fixed-fps 24`, isolated `APPDATA` per suite)
| Suite | Result | Key Metrics |
|---|---|---|
| `tests/test_locomotion_and_tub_centering.gd` | **PASS (`EXIT=0`)** | `fails=0`, `960/960` tub checks, `max_dx=0.000%`, `max_dy=0.003%` |
| `tests/test_hold_upgrade_ui.gd` | **PASS (`EXIT=0`)** | `fails=0`, `26/26` checks, `diff_ratio=0.000000` |
| `tests/test_c1_c6_props.gd` | **PASS (`EXIT=0`)** | `fails=0`, `27/27` checks, `36/36` props active |
| `tests/test_a1_slice_and_service.gd` | **PASS (`EXIT=0`)** | Bridge 40 crossings `0.0000m` err, Ramen + Tea walkable OK |
| `tests/test_a2_concept.gd` | **PASS (`EXIT=0`)** | `crossings=[20, 20]`, `max height error=0.0`, `failures=[]` |
| `tests/test_a2_production_world.gd` | **PASS (`EXIT=0`)** | `failures=0`, `guests=12` |
| `tests/test_a7_guest_animation_qa.gd` | **PASS (`EXIT=0`)** | `ALL 740 CHECKS PASSED`, `wip=0` |
| `tests/test_b1_staff.gd` | **PASS (`EXIT=0`)** | `checks=225`, `payments=13`, `failures=[]` |
| `tests/test_b2_b6_staff.gd` | **PASS (`EXIT=0`)** | `checks=289`, `payments=10`, `failures=[]` |
| `tests/test_guest_distribution_and_polish.gd` | **PASS (`EXIT=0`)** | `ALL CHECKS PASSED` |
| `tests/test_quick_upgrade_and_completion.gd` | **PASS (`EXIT=0`)** | `ALL CHECKS PASSED` |
| `tests/test_big_number_and_idle_economy.gd` | **PASS (`EXIT=0`)** | `ALL CHECKS PASSED` |
| `tests/verify_a2_balance.gd` | **PASS (`EXIT=0`)** | `Balance and units OK` |
| `tests/test_ui_integration.gd` | **PASS (`EXIT=0`)** | `ALL OFFICIAL YUMORI UI INTEGRATION CHECKS PASSED` |
| `tests/test_save_migration.gd` | **PASS (`EXIT=0`)** | `ALL SAVE MIGRATION & RECOVERY CHECKS PASSED` |

### Real GPU Visual QA (OpenGL 3.3.0 Compatibility, RTX 3050 Ti — saved outside repo in `%TEMP%\yumori_c1_c6\`)
- Captured & visually inspected 10 screenshots across `720×1280` and `720×1600`:
  - `01_tub_after_lop_rabbit_720x1280.png`, `02_tub_after_lop_rabbit_debug_720x1280.png`, `03_tub_hamster_polar_bear_720x1600.png`
  - `04_c1_reception_ticket_desk_720x1280.png`, `05_c2_ramen_props_720x1280.png`, `06_c3_tea_props_720x1280.png`
  - `07_c4_ryokan_bedding_720x1280.png`, `08_c5_souvenir_shrine_props_720x1280.png`, `09_c6_watermill_props_720x1280.png`
  - `10_full_hud_village_720x1600.png`
- Visual issues caught and fixed during GPU inspection: elevated `ServedBowl_1..3` onto counter front (`z=0.73`), repositioned `rabbit_inn` clear of stone stairs (`x=1.52`), nudged `TeaProp_Canister` clear of left lantern post (`x=-1.18`), and separated Watermill mallet/oiler/toolbox spacing.

### Explicitly Unverified Environments
- **Physical Android device testing (real touchscreen multi-touch, APK build, Android GPU driver, device safe area) was NOT run** — all verification above was performed on Windows 11 desktop (headless + real OpenGL 3.3 GPU at portrait `720×1280` and `720×1600`).
