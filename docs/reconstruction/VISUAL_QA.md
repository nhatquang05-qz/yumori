# Yumori — Visual QA & Live Gameplay Verification (`VISUAL_QA.md`)

## 1. Real Rendered Environment & Test Configuration
- **Engine**: Godot `4.4.1.stable.official`
- **Renderer**: OpenGL 3.3 Compatibility (`--rendering-method gl_compatibility`, NVIDIA GeForce RTX 3050 Ti Laptop GPU)
- **Viewport**: Windowed portrait `720×1280` (9:16 Android vertical ratio)
- **Scene**: `res://scenes/master_world/master_onsen_world.tscn`
- **Synthetic Service Calls**: **0** — all screenshots and telemetry were captured from genuine autonomous AI gameplay.

---

## 2. Visual QA Screenshot Audit (All 8 Required Views)

| # | Screenshot | Verified Live Visual Contents | Status |
|---|---|---|---|
| 1 | [01_resort_overview.png](screenshots/01_resort_overview.png) | Full valley view with official `YumoriUI` (`Cấp 1`, `824 Coins` earned live from `500`, `10 Gems`); multi-surface Voronoi stepping-stone walkways, moss-ochre valley floor, flowing mountain river with pebble banks under Wooden & Red bridges, Bear Reception, Main Onsen with soaking hamster, walking guests, Tea House. | **PASS** |
| 2 | [02_onsen_bathing.png](screenshots/02_onsen_bathing.png) | 3 guests simultaneously soaking inside turquoise hot spring (2 hamsters + white rabbit) cleanly clipped along a true horizontal Z-buffer waterline with concentric ripples, water droplet badge, zero contact shadows on water, and a Shiba stepping out onto the stone courtyard with a red heart badge. | **PASS** |
| 3 | [03_reception_active.png](screenshots/03_reception_active.png) | Bear Clerk actively holding up paw-print ticket inside counter (not obscured by counter foreground), Rabbit celebrating receipt with scroll badge, 2 hamsters queued behind on the warm stepping-stone forecourt. | **PASS** |
| 4 | [04_tea_house_active.png](screenshots/04_tea_house_active.png) | Cat Tea Master inside layered Tea House on cedar deck; Otter guest seated on cushion behind unobstructed wooden table with green matcha teacup on tabletop and heart badge; Zen Garden behind and Koi Pond with swimming Koi below. | **PASS** |
| 5 | [05_food_stall_active.png](screenshots/05_food_stall_active.png) | Shiba Chef inside red Ramen Food Stall on cedar deck; Shiba guest seated happily at wooden table with steaming ramen bowl centered on tabletop and floating heart badge; Souvenir Shop cleanly separated to the southeast. | **PASS** |
| 6 | [06_bridge_crossing.png](screenshots/06_bridge_crossing.png) | Fox and Cat walking cleanly on top of the arched Red Lacquer Bridge planks (`loc.z = -0.02`, `elev = 0.45m`), sandwiched naturally between `Rear` railing behind and `Front` railing in front over the flowing blue river. | **PASS** |
| 7 | [07_koi_pond_closeup.png](screenshots/07_koi_pond_closeup.png) | Clean `pond.png` basin clear of river east shore; both whole intact orange-and-white Koi (`hframes = 1`, `vframes = 1`) swimming inside the emerald water under `KoiWaterSurfaceGlint`, framed by Weeping Sakura and stepping stones. | **PASS** |
| 8 | [08_waterfall_river_head.png](screenshots/08_waterfall_river_head.png) | Three North cliff walls framing the multi-tier cascading waterfall pouring straight into the sparkling teal mountain river with plunge foam and wet pebble banks flowing directly under the arched Stone Bridge. | **PASS** |

---

## 3. Defects Caught by Live Visual QA & Fixed Before Sign-Off
Every defect below was discovered by inspecting actual rendered OpenGL frames and re-verified visually after fixing:
1. **Grey-brown river occlusion (Pass 1 → Fixed)**: Transparent `RiverBankShoulder` sorted in front of `RiverSurface`. Removed `RiverBankShoulder` and relied on `master_terrain.gdshader`'s opaque wet pebble/earth channel beneath `RiverSurface`.
2. **Diagonal bather clipping (Pass 1 → Fixed)**: `material_override` on `AnimatedSprite3D` disabled native `BILLBOARD_FIXED_Y` and interfered with `AtlasTexture` frames. Kept `material_override = null` and lowered `Seat_1..8` to `y = -0.30` under opaque `PoolWaterSurface` (`y = 0.08`) + foam water collar for crisp horizontal Z-buffer clipping.
3. **Dry-stone `bath` sprite during Onsen step-in (Pass 2 → Fixed)**: `AnimalBehaviorController3D._enter_state()` played `preferred_animation` after `transition_to()`, showing bath puddles on the stone steps during the 0.38s entry walk. Reordered animation setup and deferred `"bath"` + ripples/collar until settled inside water.
4. **Uniform rectangular flagstone grid (Pass 1 → Fixed)**: Upgraded `sample_flagstone()` in `master_terrain.gdshader` to organic jittered Voronoi Japanese stepping stones with warm sandy-moss crevices.
5. **Spatial crowding & NavMesh blockage (Pass 1–3 → Fixed)**:
   - Separated `KoiPond_SE` from river east edge (`(14.2, 10.6)`), `Bridge_North_Stone` from Main Onsen rim (`(5.0, -9.2)`), `MassageInterior_East` from `TeaHouse3D`'s dining table (`(18.6, 4.2)`), and `FoodStall3D` (`(-13.2, 8.2)`) from `SouvenirShop_SW` (`(-6.8, 11.4)`).
   - Fixed `AnimalBehaviorController3D` `NavigationAgent3D` vertical mismatch (`path_height_offset = 0.0`, preserving Recast `safe_target.y`) that previously caused `is_target_reachable()` to fail (`1.00m > 0.85m`) on distant stations and bridges!
   - Tightened bridge river carve clearance (`1.55m`) and calibrated `MasterBridge3D` `Rear`/`Deck`/`Front` layers so crossing guests walk dead-center on top of bridge planks (`loc.z ≈ -0.02`) strictly between railings.

---

## 4. Measured Continuous 5-Minute Live Run + Post-Fix Verification
### A. Continuous 5-Minute Real-Time OpenGL Run (`300.009s`, Fresh Isolated Save)
- **Frames Rendered**: `17,735` frames (`59.28 FPS` average; `0` stderr errors)
- **Existing Save Preservation**: Verified pre-existing `save_version = 3` save intact (`5,720 Coins`, `13 Gems`, `9 buildings`, untouched)
- **Live Autonomous Economy (`0` synthetic calls)**: `500 → 2,276 Coins` (`+1,776 Coins`), verified cold save/reload `2276 == 2276`
- **Guest Lifecycle**: `41` guests spawned, `32` full resort visits departed cleanly, up to `3` simultaneous settled bathers
- **Service Completions**: Main Onsen (`33`), Souvenir (`4`), Reception (`3`), Tea House (`3`), Ryokan Inn (`3`), Massage (`3`), Private Bath (`3`)
- **Spatial & Water Invariants**: `0` river water intrusion frames; `0` Koi out-of-bounds frames (`koi_hframes_ok = true`)

### B. Post-NavAgent & Bridge-Centerline Live OpenGL Verification (`56s`)
- **Two-Way Bridge Crossings**: **`10` real live crossings in 56 seconds** (`4` West→East, `6` East→West across `Bridge_Center` and `Bridge_SouthEast_Red`), walking dead-center (`loc.z = -0.02`, `elev = 0.45m`) between railings
- **Active Dining Confirmed Visually**: Both `TeaHouse3D` (`04_tea_house_active.png`) and `FoodStall3D` (`05_food_stall_active.png`) naturally reached `DINING` state with guests seated at unobstructed tables beside matcha cup & steaming ramen bowl
- **Completions in 56s**: Main Onsen (`7`), Reception (`6`), Massage (`3`), Souvenir (`2`), Inn (`1`), plus live Tea & Ramen dining

---

## 5. Honest Scope & Unverified Platform Limitations
- **Physical Android Device**: **Not yet tested on physical Android hardware** (desktop OpenGL 3.3 Compatibility at portrait `720×1280` 9:16 was used; on-device touch latency, safe-area cutouts, and thermal FPS profiling remain to be checked on a real Android phone).
- **Gameplay Video Recording**: No 60–120s MP4 video was produced because `ffmpeg` is not installed on this workstation; all 8 live OpenGL screenshots and full 300s telemetry logs are archived as direct visual/runtime evidence.
- **Audio Assets**: Audio files listed in `docs/AUDIO_ASSET_CATALOG.md` are still pending licensed supply (`AudioManager` verified running cleanly in silent-safe mode).
