# Yumori A1 — Visual, Gameplay, Recovery & Performance QA Report (`QA_REPORT.md`)

Evaluated strictly against `Yumori_A1/QA.md`, `WORLD.md`, `SERVICE.md`, and `PROMPT.md`.

## 1. Environment & Provenance
- **Branch / Base Commit**: `dev` (on top of `HEAD cff59b5`, uncommitted local work, NOT pushed)
- **Engine**: `Godot 4.4.1.stable.official`
- **Renderer**: OpenGL 3.3 Compatibility (`--rendering-method gl_compatibility`, NVIDIA GeForce RTX 3050 Ti Laptop GPU)
- **Resolutions Tested**: Portrait `720×1280` (9:16) and `540×960` (9:16 scaled check for `1080×1920`)
- **Official Gameplay Scene Preserved**: `SceneManager.MAIN_SCENE_PATH` remains `res://scenes/master_world/master_onsen_world.tscn` (per Step 5: do NOT replace main scene before missing Concept A watercolor architectural art layers are delivered).
- **Contiguous A1 Sample Slice**: `res://scenes/a1/a1_sample_slice.tscn`

---

## 2. QA Matrix (`QA.md`) — Verified Results vs. Unverified Scope

| QA Category | Verified Result | Evidence / Measured Data | Status |
|---|---|---|---|
| **Mỹ thuật (Concept A & Master Map)** | Live OpenGL captures of A1 Slice (`720×1280`, 9:16) & `master_onsen_world.tscn` before/after. Capybara+yuzu, Shiba, Rabbit, Otter, Cat Chef, Bear Server clearly readable; HUD does not block service points; zero placeholders substituted for missing watercolor kitchen walls (formally listed in `ASSET_AUDIT.md`). | [before_01_overview.png](screenshots/before_01_overview.png), [before_02_play_zoom.png](screenshots/before_02_play_zoom.png), [after_01_a1_slice_720x1280.png](screenshots/after_01_a1_slice_720x1280.png), [after_05_master_world_overview.png](screenshots/after_05_master_world_overview.png), [after_07_a1_slice_1080x1920.png](screenshots/after_07_a1_slice_1080x1920.png) | **PASS (Architecture & Slice); Pending Concept A Art Pack** |
| **Cầu (≥20 lượt mỗi chiều, đối đầu, chân-ván)** | **40 crossings (`20 W→E` + `20 E→W`)** + head-on oncoming yield (`yields = 1`, `can_pass_head_on = false`), safe corridor `±0.45m` strictly inside `±0.70m` rails. **`max_foot_err = 0.0000m`**, **`drops = 0`**, **`rail_clips = 0`**, **`stuck = 0`**. | [before_03_bridge_debug_path.png](screenshots/before_03_bridge_debug_path.png), [after_02_a1_bridge_debug.png](screenshots/after_02_a1_bridge_debug.png), [after_06_master_world_bridge_debug.png](screenshots/after_06_master_world_bridge_debug.png), `tests/test_a1_slice_and_service.gd` | **PASS** |
| **Gió, nước & Pause/Resume** | All 7 environmental shaders upgraded to pause-aware `sim_time` driven by `WindManager`. Live OpenGL Pause/Resume verified: `before = 7.140s → paused (1.5s wall-clock) = 7.140s (0.000s drift!) → resumed (1.5s) = 8.640s`. Added `HingedMechanism3D` (wheel, hanging lantern, door, sliding door), Onsen bamboo spout ripples, river boulder collision foam, and watermill paddle spray. Zero flipbook/GIF/video for environment. | `a1_after_qa.json` (`pause_resume_ok: true`), `WindManager`, `HingedMechanism3D`, `MainOnsenPool3D`, `MasterRiver3D` | **PASS** |
| **Bếp Ramen mở (3 ghế + hàng chờ + actor đi bộ)** | Independent `Cat` `StaffActor3D` physically walks `21.8m` across `Entry → Prep → Cook (pot steam boost) → Pass → Seat 1..3 → Clear` (zero teleport!). 3 seats filled simultaneously, 4th guest blocked cleanly to external `Queue_Outside`. Bowl placed on tabletop `Prop_Seat_i` BEFORE guest starts eating. Economy paid strictly ONCE per completed guest (`+70 Coins` for 2 completed). | [after_03_ramen_kitchen_active.png](screenshots/after_03_ramen_kitchen_active.png), `tests/test_a1_slice_and_service.gd` (`RAMEN_QA`) | **PASS** |
| **Quán Trà (tuyến pha, rót, dọn)** | Independent `Bear` `StaffActor3D` walks `6.1m` (`KettleShelf → Brew → AroundTable → ServePoint`, never cutting through table!), sets cup on tabletop, tilts `PourKettleHinge` with live green tea pour stream visible strictly while aimed at cup (`saw_stream = true`), guest drinks, pays strictly ONCE (`+17 Coins`), Bear returns to clear cup & free seat. | [after_04_tea_pavilion_active.png](screenshots/after_04_tea_pavilion_active.png), `tests/test_a1_slice_and_service.gd` (`TEA_QA`) | **PASS** |
| **Phục hồi & Save v3** | Mid-wait cancel (`r_v3`) & mid-cook cancel (`r_cancel_mid`) release seat/route locks, hide tabletop props, ignore stale callbacks, and pay `0 Coins`. Save v3 round-trip preserves exact Coins/Gems/buildings/progression. | `tests/test_a1_slice_and_service.gd`, `tests/test_save_migration.gd`, `tests/test_economy.gd` | **PASS** |
| **Hiệu năng (Same Overview Camera BEFORE vs AFTER)** | Desktop OpenGL 3.3 Compatibility (`720×1280`, RTX 3050 Ti):<br>• **BEFORE (`cff59b5`)**: `57.85 FPS` avg, `p95 = 16.813 ms`, `215.4` draw calls, `44.85 MB` static RAM.<br>• **AFTER (A1 upgrades)**: **`60.33 FPS`** avg, `p95 = 16.939 ms`, `217.65` draw calls, `47.03 MB` static RAM.<br>(Prior 5-minute continuous live run on `master_onsen_world.tscn`: `59.28 FPS` avg across `17,735` frames.) | `a1_before_baseline.json` vs `a1_after_qa.json` | **PASS (Desktop GL Compatibility)** |
| **Regression Suite** | **32 / 32 automated test suites PASSED** across `tests/test_*.gd` (`test_a1_slice_and_service.gd` + all 31 existing suites). | `task-1352` full run log | **PASS (32/32)** |

---

## 3. Unverified Items & Explicit Limitations (Honest Disclosure)
1. **Physical Android Device**: Not yet tested on a real Android phone (desktop OpenGL 3.3 Compatibility at 9:16 portrait was measured; Android thermal/GPU draw-call profiling and real multi-touch feel remain unverified).
2. **Runtime MP4 Video Clips**: `ffmpeg` is not installed on this workstation, so MP4 video recordings (clean + debug path) were not encoded; real rendered OpenGL PNG snapshots (clean + debug overlay) and live execution logs are provided instead.
3. **Missing Concept A Watercolor Separated Art Layers**: As explicitly stated in `Yumori_A1/README.md`, the 3 reference PNGs are flat illustrations without separated sprites/masks. Until the art layers specified in [ASSET_AUDIT.md](ASSET_AUDIT.md) (open-wall watercolor ramen kitchen floor/walls/posts/prep/stove/counter, watercolor tea pavilion, watercolor bath rim/stream bed/bridge/grass tufts, and `work`/`serve`/`drink` animal sheets) are supplied, `a1_sample_slice.tscn` uses existing official repo props for its walkable kitchen/tea actors and `master_onsen_world.tscn` remains the official main gameplay scene.
4. **Other Service Stalls (`Reception`, `Souvenir`, `Massage`, `Inn`)**: Walkable independent-actor service architecture is proven on `WalkableRamenKitchen3D` and `WalkableTeaPavilion3D` first per Step 4 ("Áp dụng nguyên tắc này cho các quán khác sau khi mẫu đạt"); migrating Reception/Souvenir/Massage/Inn awaits visual QA sign-off and separated interior artwork layers.
