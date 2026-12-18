# YUMORI — PHASE A7 PERFORMANCE & MEMORY REPORT

- **Benchmark Harness:** [test_a7_guest_animation_qa.gd](file:///d:/Project/yumori/tests/test_a7_guest_animation_qa.gd) (`Godot 4.4.1 --headless --fixed-fps 24`)
- **Comparison Baselines:** `docs/PROGRESS.md`, `test_simulation_stress.gd`, `test_guest_distribution_and_polish.gd`, `test_quick_upgrade_and_completion.gd`

## 1. Multi-Density Runtime Benchmark (A7 Shared Cache Active)

Each density tier runs 600 fixed simulation ticks (`25.0s` simulated time at 24 fps) across all 18 unlocked facilities with randomized 20-species rotation:

| Density Tier | Concurrent Guests | Avg Frame Time (ms) | Equiv. Sim Headroom | Static RAM Start → End (Delta) | Animal Frames | Walk-in-Place | Visits Completed | Distinct Facilities | Invariant Errors |
|---|---:|---:|---:|---|---:|---:|---:|---:|---:|
| **LOW** | 4 | **2.030 ms** | ~492 fps CPU budget | `406.4 → 406.4 MB` (**+0.0 MB**) | 2,400 | **0 (0.00%)** | 5 | 5 | **0** |
| **NORMAL** | 8 | **2.796 ms** | ~358 fps CPU budget | `406.6 → 406.6 MB` (**+0.0 MB**) | 4,800 | **0 (0.00%)** | 12 | 8 | **0** |
| **HIGH** | 14 | **4.160 ms** | ~240 fps CPU budget | `406.8 → 406.9 MB` (**+0.1 MB**) | 8,400 | **0 (0.00%)** | 17 | 8 | **0** |

## 2. Shared Animation Resource Cache Efficiency

Measured after loading all 20 species + running Animation Inspector + spawning 30+ guests across LOW/NORMAL/HIGH tiers:

| Metric | Measured Value | Significance |
|---|---:|---|
| `cached_textures` | **206** | 200 guest sheets + 6 shared/staff sheets loaded once per process |
| `cached_sprite_frames` | **20** | Exactly 1 shared `SpriteFrames` per guest species (never duplicated per guest) |
| `cache_builds` | **20** | Built once per species across the entire run |
| `cache_hits` | **76** | 100% cache hit rate on every repeated species spawn / reload |
| RAM Growth (`LOW → HIGH`, 4 → 14 guests) | **+0.5 MB total** | Confirms zero texture/SpriteFrames duplication and zero leak on despawn/respawn |

## 3. Baseline Regression Comparison

| Suite | Pre-A7 Baseline (`docs/PROGRESS.md`) | Post-A7 Measured | Status |
|---|---|---|---|
| `test_simulation_stress.gd` | `wip=0`, `stuck_recoveries=0`, `despawns=0` | `frames=1440`, `animal_frames=15682`, `wip=0 (0.00%)`, `stuck_recoveries=0`, `unexpected_despawns=0`, `completed_services=14` | **MATCH / PASS** |
| `test_guest_distribution_and_polish.gd` | `visited=12/12`, `wip=0`, `despawns=0` | `frames=1800`, `animal_frames=25700`, `wip=0 (0.00%)`, `bridge_q=0`, `despawns=0`, `visited=12/12`, `bamboo_tubs=4`, `main_onsen=4` | **MATCH / PASS** |
| `test_quick_upgrade_and_completion.gd` | `departed=4–8`, `distinct=15–16`, `despawns=0` | `departed=5`, `replaced=11`, `active=15/16`, `visits=40`, `distinct=16`, `unexpected_despawns=0` | **MATCH / PASS** |
| Real 9:16 GPU Boot (`720×1280`, OpenGL3) | Clean boot | `EXIT=0`, `0B stderr` (180 frames, NVIDIA RTX 3050 Ti GL Compatibility) | **PASS** |

## 4. Notes & Mobile Android Caveats

- Static memory (`~406 MB` in headless full-asset QA test) reflects the test harness intentionally preloading **all 200 full-res `1024×256` PNG sheets** into RAM simultaneously to validate all 20 species + 800 frames in one run. In normal gameplay, `GuestAnimationManifest` loads species lazily on first spawn (`get_or_build_sprite_frames(species_id)`), keeping early-game VRAM/RAM footprint proportional to active unlocked species.
- **Physical Android device profiling (mid-range ARM GPU, thermal throttling, VRAM budget) has NOT been executed** on this desktop machine and should be measured on target Android hardware prior to release.
