# YUMORI — D5.4.7 Final Economy Balance Report

**Baseline:** `e423c22` (branch `dev`, Godot `4.4.1`, balance version `D3-v1` + Shop `D5.4.7-v1`)  
**Seeds:** Consistent 5 fixed seeds (`101, 202, 303, 404, 505`) across corrected baseline, Shop options (`A`, `B`, `B2`), and Late-Game Progression experiments.  
**Data Files:**
- [baseline_corrected.csv](file:///d:/Project/yumori/docs/balance/D5.4.7/baseline_corrected.csv)
- [shop_options_comparison.csv](file:///d:/Project/yumori/docs/balance/D5.4.7/shop_options_comparison.csv)
- [progression_experiments.csv](file:///d:/Project/yumori/docs/balance/D5.4.7/progression_experiments.csv)
- [heart_economy_report.md](file:///d:/Project/yumori/docs/balance/D5.4.7/heart_economy_report.md)
- [final_production_changes.md](file:///d:/Project/yumori/docs/balance/D5.4.7/final_production_changes.md)

---

## 1. Simulator Accuracy Fixes (D5.4.6 → D5.4.7)

Five accuracy defects in the D5.4.6 simulator (`tools/economy_simulation/run_economy_sim.gd`) were fixed prior to evaluating balance options:

1. **First-Session Offline Reward Eliminated:** New saves now initialize `last_active_unix`, `last_save_unix`, `last_session_end_unix`, and `clock_override_unix` at Session 0's exact start timestamp (`first_session_unix`) with a `has_completed_first_session` guard. Session 0 of Day 1 now strictly receives **0 offline coins** (previously received 8 hours of invalid offline income from `00:00 → 08:00 UTC`).
2. **Dynamic Gem Prices & Fallback Strategy:** Removed all hardcoded gem thresholds (`>= 5`, `>= 3`, `>= 70`, `>= 40`, `>= 15`, `+= 15`) from `_apply_gem_strategy()` and Starter Chest accounting. Prices are read live from `_shop._offer_defs_by_id` and `_shop._catalog_by_id` after overrides, gems spent/earned are measured strictly via `EconomyManager.get_balance("gems")` deltas, and strategy cleanly falls back `Festival → Tea → Sakura` (and skips heart buffs once all 7 staff reach Lv 20).
3. **5-Seed Mean Income Breakdown:** Replaced single-seed `runs[n/2]` sampling with normalized 5-seed mean shares across all 11 non-overlapping buckets (`online_idle`, `guest_services`, `buff_bonus`, `offline`, `quests`, `collection`, `free_gifts`, `ads_direct`, `tickets_ads`, `tickets_bought`, `tickets_chest`) summing to `100.0%`.
4. **Consistent 5-Seed Execution:** All baselines, Shop options (`A`, `B`, `B2`), and Progression experiments execute on the exact same 5 seeds (`101..505`).
5. **Expanded Telemetry:** Added `Day 21` checkpoint, `hearts_surplus_med`, `staff_maxed_day`, `all_18_day`, and non-overlapping Heart source breakdown.

### Impact of Simulator Fixes (D5.4.6 vs D5.4.7 Corrected Baseline)
| Profile | Metric | D5.4.6 (Before Fix) | D5.4.7 (Corrected) | Delta & Root Cause |
|---|---|---:|---:|---|
| **F. No-Shop** | 5m Coins / Bldg Lvls | `731.6k` / `93` | **`53.5k`** / **`44`** | **`-92.7%`** — removed bogus 8h pre-session offline windfall |
| **F. No-Shop** | Day 1 Coins | `7.95m` | **`4.75m`** | **`-40.3%`** — true Day-1 curve |
| **F. No-Shop** | Day 30 Coins | `133.8b` | **`133.0b`** | `-0.6%` — long-term convergence preserved |
| **B. Regular Free** | Day 1 Coins | `105.3m` | **`84.95m`** | **`-19.3%`** — cleaner Day 1 without Session 0 offline |
| **B. Regular Free** | Day 30 Coins | `182.0b` | **`180.3b`** | `-0.9%` |
| **D. Active Ads** | Day 30 Coins | `442.4b` | **`496.2b`** | `+12.2%` — smart post-cap switch from Festival (5g) → Tea (3g) freed gems for extra 6h tickets |
| **D. Active Ads** | Day 30 Hearts Earned | `231.4k` | **`187.5k`** | `-19.0%` — no longer wasting `buff_festival` hearts after staff Lv 20 cap |

### Remaining Approximations (Documented)
- Day 1 uses 1-minute slices; Days 2–30 use 5-minute slices inside each session (exact on all cooldowns/buffs/sessions since all are multiples of 5m).
- Guest throughput uses D4.7 calibrated formula (`21.5 × sqrt(active_fac / 7)` services/min, capped at `38.0/min`, ±8% seeded variance) batched per slice.
- Construction is instantaneous in D3-v1 runtime (`BuildingManager.start_construction` completes immediately); simulator mirrors this directly.
- Greedy spending policy runs up to 4 `upgrade_bulk("MAX")` passes per slice on the cheapest facility.

---

## 2. Shop Balance Candidates Comparison: Option A vs Option B vs Option B2 (Preferred)

All 3 options simulated across 5 seeds (`101..505`) on identical `3×10m/day` UTC schedules (`B`, `C`, `D`) plus `A` (`2×10m`) and `E` (`6×20m`).

| Option | Gold Ad | Tea / Sakura / Festival | Starter Chest Gems |
|---|---:|---:|---:|
| **Option A (Current)** | `1800s` (30m) | `3 / 4 / 5` | `15` |
| **Option B (D5.4.6 Light)** | `1200s` (20m) | `5 / 6 / 8` | `10` |
| **Option B2 (Preferred)** | **`1800s` (30m)** | **`4 / 6 / 8`** | **`10`** |

### Day 1 / Day 7 / Day 14 / Day 30 Comparison (Median of 5 Seeds)

#### B. Regular Free (`3×10m/day`, 0 ads)
| Option | Day 1 Coins | Day 7 Coins | Day 14 Coins | Day 30 Coins | Day 30 IPS | Day 30 Buff Uptime |
|---|---:|---:|---:|---:|---:|---:|
| **Option A** | `84.95m` | `5.31b` | `29.27b` | `180.3b` | `652.5k/s` | `41.7%` |
| **Option B** | `106.0m` | `4.93b` | `27.34b` | `170.8b` | `635.7k/s` | `26.7%` |
| **Option B2** | `106.0m` | `5.00b` | `27.41b` | **`171.7b`** | **`641.9k/s`** | **`30.0%`** |

#### C. Light Ads (`3×10m/day`, 4 ads/day)
| Option | Day 1 Coins | Day 7 Coins | Day 14 Coins | Day 30 Coins | Day 30 IPS | C / B Coin Ratio (D30) | Buff Uptime (D30) |
|---|---:|---:|---:|---:|---:|---:|---:|
| **Option A** | `111.8m` | `9.49b` | `56.60b` | `365.5b` | `950.5k/s` | `2.03×` | `42.2%` |
| **Option B** | `133.4m` | `8.02b` | `47.50b` | `309.2b` | `873.8k/s` | `1.81×` | `26.7%` |
| **Option B2** | `136.4m` | `9.10b` | `54.46b` | **`353.9b`** | **`942.2k/s`** | **`2.06×`** | **`30.0%`** |

#### D. Active Ads (`3×10m/day`, 10 ads/day)
| Option | Day 1 Coins | Day 7 Coins | Day 14 Coins | Day 30 Coins | Day 30 IPS | D / B Coin Ratio (D30) | Buff Uptime (D30) |
|---|---:|---:|---:|---:|---:|---:|---:|
| **Option A** | `114.8m` | `11.29b` | `77.39b` | `496.2b` | `1.12m/s` | `2.75×` | `100.0%` |
| **Option B** | `131.0m` | `9.57b` | `59.86b` | `416.1b` | `1.02m/s` | `2.44×` | `100.0%` |
| **Option B2** | `148.4m` | `10.96b` | `69.52b` | **`473.2b`** | **`1.09m/s`** | **`2.76×`** | **`100.0%`*** |

#### E. Power Player (`6×20m/day`, 18 ads/day)
| Option | Day 1 Coins | Day 7 Coins | Day 14 Coins | Day 30 Coins | Day 30 IPS | Buff Uptime (D30) |
|---|---:|---:|---:|---:|---:|---:|
| **Option A** | `396.3m` | `52.75b` | `269.0b` | `1.49t` | `2.04m/s` | `72.4%` |
| **Option B** | `366.9m` | `39.78b` | `196.4b` | `1.08t` | `1.72m/s` | `43.2%` |
| **Option B2** | `434.3m` | `49.97b` | `250.3b` | **`1.38t`** | **`1.96m/s`** | **`52.8%`** |

*\*Why `D` still reaches 100% buff uptime under B2:* Once all 7 staff cap at Lv 20 on Day 8, `D` switches from `buff_festival` (`8 gems`) to `buff_tea` (`4 gems`), which costs `12 gems/day` across 3 sessions (`<= 15 gems/day` from `gift_video_gems`). However, **during Days 1–8 (`buff_festival = 8 gems`, `24 gems/day` needed) and for Power Players (`52.8%` vs `72.4%`) and Free/Light-Ads (`30.0%` vs `41.7%`), infinite buff spam is cleanly curbed** while preserving the full `30-minute` rewarded gold ad value (`2.06×` Light Ads, `2.76×` Active Ads).

---

## 3. Late-Game Progression Experiments (Simulated ONLY — Not Applied)

Tested on `B_REGULAR_FREE` and `D_ACTIVE_ADS` under Option B2 (5 seeds), leaving all 7 starting buildings untouched:

| Experiment | Day 1 Bldgs | Day 3 Bldgs | Day 7 Bldgs | Day 14 Bldgs | Day 21 Bldgs | Day 30 Bldgs | All 18/18 Unlocked |
|---|---:|---:|---:|---:|---:|---:|---:|
| **Current D3-v1** (`B` & `D`) | 13 | 16 | 18 | 18 | 18 | 18 | **Day 5** |
| **Exp 1: Guest + Level Pacing** (`B` & `D`) | **12** | **14** | **15** | **16** | **17** | **18** | **Day 22** (5/5 seeds) |
| **Exp 2: Hybrid Guest + Cost** (`B`) | 12 | 13 | 13 | 14 | 14 | 15 | **Never** (0/5 seeds) |
| **Exp 2: Hybrid Guest + Cost** (`D`) | 12 | 13 | 14 | 15 | 16 | 16 | **Never** (0/5 seeds) |

### Key Conclusions on Progression
- **Exp 1 (`PROG_EXP1_GUEST_LEVEL`) hits every target window for Regular Free** (`Day 1: 12`, `Day 3: 14`, `Day 7: 15`, `Day 14: 16`, `Day 21: 17`, `Day 22: 18/18`) with smooth unlock cadence: `Day 1 (4 unlocks) → Day 2 (food_stall_2) → Day 3 (main_onsen_2) → Day 6 (souvenir_shop_2 + zone_northeast) → Day 10 (massage_house_2) → Day 15 (guest_house_2) → Day 22 (reception_2)`. Zero dependency cycles, continuous facility & staff upgrades during intervals, and `100%` achievable for both Free and Ad players.
- **Exp 2 (`PROG_EXP2_HYBRID_COST`)** scaled construction costs (`6B / 18B / 45B`) too aggressively, causing `B` to stall at `15/18` and `D` at `16/18` by Day 30 — proving that **late-game unlock pacing should primarily use `required_guests_served` + `unlock_resort_level`** (with modest coin costs ≤ `1–5%` of expected Day-N cumulative coins), NOT giant coin walls.
- **Save Safety Note:** Any future adoption of Exp 1 must preserve `BuildingData.State.ACTIVE` for buildings already owned in existing saves (already guaranteed by `BuildingManager.load_from_save()`, which restores saved `state` directly without re-locking owned buildings).
