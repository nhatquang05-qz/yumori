# YUMORI — PHASE A7 QUALITY ASSURANCE REPORT

- **Engine:** Godot 4.4.1 stable (`49a5bc7b6`), OpenGL 3.3.0 Compatibility (NVIDIA GeForce RTX 3050 Ti Laptop GPU on Windows 11)
- **Repository / Branch:** `nhatquang05-qz/yumori` — `dev` (`HEAD = f006b5b`, changes uncommitted as instructed)
- **Scope:** Phase A7.1 → A7.7 (20 guest species × 10 animations = 200 sheets / 800 frames, unified manifest/cache, standalone Animation Inspector, full 18-facility gameplay integration, regression & GPU visual QA)

---

## 1. Verification Tiers (Strict Separation)

| Verification Tier | Executed? | Scope & Result |
|---|---|---|
| **1. Headless Pixel & Technical Asset QA** | **YES — PASS** | Audited all 200 PNG sheets / 800 frames (`1024×256` RGBA, 4×`256×256`, alpha, bbox, drift, SHA-256 duplicates, `capybara_happy` A1 v2 hash). 1 technical issue (`chr_deer_idle.png` frame 3) fixed in A7.3 → post-fix `200/200 VALID`, `flagged = 0`. |
| **2. Automated Gameplay & Regression Suite** | **YES — PASS (41/41)** | All **41 / 41** Godot test scripts in `tests/*.gd` passed (`FAIL = 0`), including new permanent suite `tests/test_a7_guest_animation_qa.gd` (**740 / 740 checks PASS, 0B stderr**). |
| **3. Desktop GPU Visual QA (OpenGL3 Compatibility)** | **YES — PASS** | Real GPU boot (`F5`, `720×1280`, 180 frames, `EXIT=0`, `0B stderr`) + 6 GPU visual QA screenshots inspected visually (`1280×720` Inspector, `720×1600` 20:9, `720×1280` 9:16) + 5 full-roster contact sheets inspected visually. |
| **4. Physical Android Device Testing** | **NOT RUN** | No physical Android hardware or ADB device connected to this desktop workstation. Mobile portrait aspect ratios (`9:16` = `720×1280`, `20:9` = `720×1600`) and GL Compatibility renderer were verified on desktop GPU only. |

---

## 2. Bugs Found & Fixed During Phase A7

| # | Area | Bug Found During QA | Fix Applied | Verification |
|---|---|---|---|---|
| 1 | Asset Technical QA (A7.2/A7.3) | `assets/concept_a/animals/chr_deer_idle.png` frame 3 had a `+28.4 px` horizontal drift and a disconnected `146 px` floating brown speck in upper-left. | Removed the 146 stray speck pixels and recentered frame 3 (`dx = -28 px`) to match frames 0–2 (`cx_span = 1.1 px`). | Visually inspected fixed PNG + re-ran pixel QA (`flagged = 0`). |
| 2 | Cancel / Despawn Safety (A7.7) | Mid-service guest despawn test caught 3 freed-object runtime errors (`SCRIPT ERROR: Trying to cast a freed object` in `main_onsen_pool_3d.gd:75`, `walkable_tea_pavilion_3d.gd:185`, and freed lambda capture in `main_onsen_pool_3d.gd:132`). | Replaced raw dictionary `as HybridAnimal3D` casts with `is_instance_valid()` pre-checks across `main_onsen_pool_3d.gd`, `walkable_tea_pavilion_3d.gd`, and `walkable_ramen_kitchen_3d.gd`; replaced captured `animal` node in `MainOnsenPool3D.enter_bath` tween callback with `instance_from_id(animal_id)` + tween cleanup in `leave_bath()`. | Re-ran `test_a7_guest_animation_qa.gd` → `740/740 PASS`, `ERR_BYTES = 0`! |
| 3 | Souvenir Service Flow (A7.6) | Souvenir Shop (`souvenir_shop`, `souvenir_shop_2`) previously transitioned straight out of browsing without playing `receive → happy`. | Wired Souvenir completion in `concept_slice.gd` to play `receive` (once) → `happy` (once) while keeping revenue strictly once on completion and safe on cancel/despawn. | Verified in `test_a7_guest_animation_qa.gd` (`souvenir_receive_and_happy`). |

---

## 3. Automated Test Suite Results (41 / 41 PASS)

| Category | Key Tests | Result | Notes |
|---|---|---|---|
| **Phase A7 Guest Animation QA** | `tests/test_a7_guest_animation_qa.gd` | **PASS (740/740, 0B stderr)** | 20 species, 200 sheets, 800 frames, shared `SpriteFrames` cache, Inspector smoke + export JSON, 18 facilities, Souvenir `receive→happy`, cancel/despawn safety, save/load & collection compatibility, LOW/NORMAL/HIGH stress benchmarks. |
| **Concept A2 & World Integrity** | `test_a2_concept.gd`, `test_a2_production_world.gd`, `test_quick_upgrade_and_completion.gd` | **PASS (0B stderr)** | Texture purity 100%, F5 boot clean, turnover `departed=5, distinct=16, unexpected_despawns=0`. |
| **Simulation & Distribution** | `test_simulation_stress.gd`, `test_guest_distribution_and_polish.gd` | **PASS** | `walk_in_place = 0 (0.00%)`, `stuck_recoveries = 0`, `unexpected_despawns = 0`, `visited = 12/12`, `bridge_q = 0`. |
| **Economy & Balance (Untouched)** | `verify_a2_balance.gd`, `test_big_number_and_idle_economy.gd`, `test_economy.gd`, `test_game_balance.gd` | **PASS (0B stderr)** | Zero changes to economy formulas, prices, or heart rates. |
| **UI, Save, Audio, Tutorial, All Other Systems** | Remaining 31 tests in `tests/*.gd` | **PASS (31/31)** | Zero regressions across Save v3 migration, UI integration, Audio, Tutorial, Staff, Quests, Achievements, Collection, Offline Progress. |
| **Real 9:16 F5 GPU Boot** | `Godot --rendering-driver opengl3 --resolution 720x1280 --quit-after 180` | **PASS (`EXIT=0, 0B stderr`)** | Boot → `concept_a_slice.tscn` renders cleanly for 180 real GPU frames. |

---

## 4. Visual QA Evidence Gallery

- **Contact Sheets (All 20 Species × 10 Animations):**
  - [cs_01_sp01_05.png](file:///d:/Project/yumori/docs/a7/screenshots/contact_sheets/cs_01_sp01_05.png) (`capybara`, `rabbit`, `otter`, `shiba`, `cat`)
  - [cs_02_sp06_10.png](file:///d:/Project/yumori/docs/a7/screenshots/contact_sheets/cs_02_sp06_10.png) (`bear`, `tanuki`, `hamster`, `duck`, `squirrel`)
  - [cs_03_sp11_15.png](file:///d:/Project/yumori/docs/a7/screenshots/contact_sheets/cs_03_sp11_15.png) (`hedgehog`, `fox`, `red_panda`, `panda`, `koala`)
  - [cs_04_sp16_20.png](file:///d:/Project/yumori/docs/a7/screenshots/contact_sheets/cs_04_sp16_20.png) (`deer`, `penguin`, `arctic_fox`, `polar_bear`, `lop_rabbit`)
  - [cs_05_high_risk_focus.png](file:///d:/Project/yumori/docs/a7/screenshots/contact_sheets/cs_05_high_risk_focus.png) (Zoomed check of high-risk silhouettes & `capybara_happy` v2)
- **Live GPU Runtime Captures (OpenGL 3.3.0 Compatibility):**
  - [01_animation_inspector_tub_mode.png](file:///d:/Project/yumori/docs/a7/screenshots/01_animation_inspector_tub_mode.png) — Standalone Animation Inspector (`1280×720`, `deer` `bath` in Bamboo Tub with guides + calibration JSON)
  - [02_portrait_20_9_multi_guest_resort.png](file:///d:/Project/yumori/docs/a7/screenshots/02_portrait_20_9_multi_guest_resort.png) — `20:9` (`720×1600`) live resort, HUD + Quick Upgrade + bridge crossing
  - [03_all_20_species_walk_idle_9_16.png](file:///d:/Project/yumori/docs/a7/screenshots/03_all_20_species_walk_idle_9_16.png) — `9:16` (`720×1280`) all 20 species rendered in-world simultaneously
  - [04_full_resort_services_9_16.png](file:///d:/Project/yumori/docs/a7/screenshots/04_full_resort_services_9_16.png) — `9:16` (`720×1280`) Reception `receive`, `happy`, Tea `drink`, Ramen `sit/eat`, Souvenir, Onsen
  - [05_tubs_and_ryokan_sleep_9_16.png](file:///d:/Project/yumori/docs/a7/screenshots/05_tubs_and_ryokan_sleep_9_16.png) — `9:16` (`720×1280`) Bamboo Tubs (`otter`, `arctic_fox`), Ryokan `sleep` (`koala`, `penguin`), Main Onsen (`polar_bear`, `capybara`, `deer`, `lop_rabbit`)
  - [06_massage_hedgehog_squirrel_9_16.png](file:///d:/Project/yumori/docs/a7/screenshots/06_massage_hedgehog_squirrel_9_16.png) — `9:16` (`720×1280`) Massage House (`hedgehog`, `squirrel`) + East Garden & Shrine
