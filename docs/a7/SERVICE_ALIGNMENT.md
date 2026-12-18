# YUMORI — PHASE A7.5 / A7.6 SERVICE ALIGNMENT & CALIBRATION

## 1. Standalone Animation Inspector

- **Scene:** [animation_inspector.tscn](file:///d:/Project/yumori/tools/animation_inspector/animation_inspector.tscn)
- **Script:** [animation_inspector.gd](file:///d:/Project/yumori/tools/animation_inspector/animation_inspector.gd)
- **Screenshot (GPU 1280×720):** [01_animation_inspector_tub_mode.png](file:///d:/Project/yumori/docs/a7/screenshots/01_animation_inspector_tub_mode.png)
- **Capabilities:**
  - Browse all 20 species × 10 animations from `GuestAnimationManifest`.
  - Play / Pause, Prev / Next Frame, Frame Index readout, Loop toggle, Speed slider (`0.25×` – `2.5×`), Zoom `+/-`.
  - Visual guides: Pivot crosshair, Bounding Box, Ground Line, and Background switcher (`Light`, `Dark`, `Checkerboard`).
  - Live metadata & coverage readout (`VALID` status, phase, scale, texture path, FPS, loop, ticket handover frame, baked ripple/shadow flags).
  - **9 Real Concept A2 Service Preview Modes:**
    1. `Ground`
    2. `Main onsen`
    3. `Small bamboo tub`
    4. `Ramen seat`
    5. `Tea cushion`
    6. `Massage mat`
    7. `Inn bed`
    8. `Reception counter`
    9. `Souvenir counter`
  - Live calibration controls (`Pos X`, `Pos Y / Waterline`, `Pos Z`, `Scale`, `Pivot Margin px`, `Front Depth Z`, `Flip H`, `Front Occlusion`) + `Export Calibration JSON` button.

## 2. Full 18-Facility Service Animation Lifecycle

Every service type in `ConceptSlice` ([concept_slice.gd](file:///d:/Project/yumori/scripts/a2/concept_slice.gd)) is wired to canonical manifest animations without duplicating props or ripples:

| Service Category | Active Facility IDs (18 Total) | Pre-Service / Wait | Active Service Animation | Completion One-Shot | Prop / Occlusion Rules |
|---|---|---|---|---|---|
| **Reception** | `reception`, `reception_2` | `sit` / `idle` in queue | `receive` (`ticket_handover_frame = 2`) | `happy` (once) | Counter ticket hides precisely on frame 2 (`ticket_frame` signal) and resets cleanly on cancel. |
| **Main Onsen** | `main_onsen`, `main_onsen_2` | `sit` / `idle` on shore | `bath` | `happy` (once) | `set_waterline_submersion(true, 0.29)`. Procedural ripple ring skipped when `has_baked_bath_ripple == true` (13 A2–A6 species + A1 species with baked ring) to prevent double ripples. |
| **Private Bamboo Tub** | `private_bath`, `private_bath_2`, `private_bath_3` | `idle` at entrance | `bath` | `happy` (once) | Per-species `service_anchors.bamboo_tub` Y-offset from manifest (`0.78`–`0.90`), front rim occlusion via separate front-rim card, no double ripples. |
| **Ramen Kitchen** | `food_stall`, `food_stall_2` | `sit` at counter stool | `eat` (starts ONLY when chef serves bowl) | `happy` (once) | Separate tabletop bowl & stool hide while guest plays `eat` and restore cleanly on completion or cancel. |
| **Tea Pavilion** | `tea_house`, `tea_house_2` | `sit` on cushion (`y = 0.095`) | `drink` (starts ONLY after server pours tea) | `happy` (once) | Separate tabletop cup hides while guest plays `drink` and restores cleanly on completion or cancel. |
| **Ryokan Inn** | `guest_house`, `guest_house_2` | `idle` at porch | `sleep` | `happy` (once) | Guest rests at tatami/futon anchor with proper ground depth sorting. |
| **Massage House** | `massage_house`, `massage_house_2` | `idle` at approach | `massage` | `happy` (once) | Guest aligns onto pink massage tatami cushions (`06_massage_hedgehog_squirrel_9_16.png`). |
| **Souvenir & Shrine Charms** | `souvenir_shop`, `souvenir_shop_2` | `idle` browsing counter | `browse` → `receive` (once) | `happy` (once) | Added full `receive → happy` purchase completion chain in A7.6; revenue paid strictly once on completion, decoupled from animation end. |
| **Waiting / Bench / Queue** | Resort benches & facility queues | `sit` (fallback `idle`) | — | — | Zero walk-in-place (`wip = 0`). |

## 3. Per-Species Bamboo Tub Alignment Table

Stored in [guest_animation_manifest.json](file:///d:/Project/yumori/data/guest_animation_manifest.json) under `species.<id>.service_anchors.bamboo_tub` (`[x, y, z]`):

| Species | `bamboo_tub` Offset | Render Scale | `has_baked_bath_ripple` | `has_baked_happy_shadow` |
|---|---|---:|---|---|
| `capybara` | `(0.00, 0.80, 0.02)` | 1.08 | `false` | `false` |
| `rabbit` | `(0.00, 0.86, 0.02)` | 0.90 | `false` | `false` |
| `otter` | `(0.00, 0.82, 0.02)` | 0.96 | `false` | `false` |
| `shiba` | `(0.00, 0.82, 0.02)` | 0.98 | `false` | `false` |
| `cat` | `(0.00, 0.82, 0.02)` | 0.94 | `false` | `false` |
| `bear` | `(0.00, 0.78, 0.02)` | 1.12 | `false` | `false` |
| `tanuki` | `(0.00, 0.84, 0.02)` | 0.96 | `false` | `false` |
| `hamster` | `(0.00, 0.88, 0.02)` | 0.80 | `true` | `true` |
| `duck` | `(0.00, 0.86, 0.02)` | 0.86 | `true` | `true` |
| `squirrel` | `(0.00, 0.86, 0.02)` | 0.84 | `true` | `true` |
| `hedgehog` | `(0.00, 0.90, 0.02)` | 0.82 | `true` | `true` |
| `fox` | `(0.00, 0.84, 0.02)` | 0.98 | `true` | `true` |
| `red_panda` | `(0.00, 0.84, 0.02)` | 0.94 | `true` | `true` |
| `panda` | `(0.00, 0.80, 0.02)` | 1.08 | `true` | `true` |
| `koala` | `(0.00, 0.86, 0.02)` | 0.92 | `true` | `true` |
| `deer` | `(0.00, 0.84, 0.02)` | 1.06 | `true` | `true` |
| `penguin` | `(0.00, 0.84, 0.02)` | 0.92 | `true` | `true` |
| `arctic_fox` | `(0.00, 0.84, 0.02)` | 0.98 | `true` | `true` |
| `polar_bear` | `(0.00, 0.78, 0.02)` | 1.14 | `true` | `true` |
| `lop_rabbit` | `(0.00, 0.86, 0.02)` | 0.90 | `true` | `true` |

## 4. Visual Verification Evidence

- **All 20 species in Bamboo Tubs (prior & current GPU passes):**
  - `docs/a7/screenshots/01_animation_inspector_tub_mode.png` (Deer in Inspector Bamboo Tub mode)
  - `docs/a7/screenshots/05_tubs_and_ryokan_sleep_9_16.png` (Otter & Arctic Fox in Bamboo Tubs + Koala & Penguin sleeping at Ryokan + Polar Bear, Capybara, Deer & Lop Rabbit soaking in Main Onsen)
  - `docs/a7/screenshots/06_massage_hedgehog_squirrel_9_16.png` (Hedgehog & Squirrel receiving Massage + East Resort)
  - `docs/a2/screenshots/a2_patch/`, `a1_a23/`, `a4_a56/` (legacy per-batch 20-species tub checks preserved intact)
