# YUMORI — D5.5.1 Production Progression Validation Report

**Baseline:** `a20ebec` (branch `dev`, Godot `4.4.1`)  
**Production Config Verified:** Live `data/d3_balance_override.json` (EXP1 applied) + live `data/shop_offers.json` (Option B2) — **ZERO simulation overrides.**  
**Simulator:** `tools/economy_simulation/run_production_progression_d551.gd` (`5 seeds: 101, 202, 303, 404, 505`, `Casual Free` extended to Day 45).  
**CSV Outputs:**
- [production_progression.csv](file:///d:/Project/yumori/docs/balance/D5.5.1/production_progression.csv)
- [unlock_milestones.csv](file:///d:/Project/yumori/docs/balance/D5.5.1/unlock_milestones.csv)

---

## 1. Production vs D5.4.7 EXP1 Comparison (`B_REGULAR_FREE` & `D_ACTIVE_ADS`)

| Profile | Checkpoint | D5.4.7 EXP1 (Simulated) | D5.5.1 Production (Live Data) | Match |
|---|---|---:|---:|---|
| **B. Regular Free** | Day 1 | `12` bldgs · `32.74m` · `2,941/s` | **`12` bldgs · `32.74m` · `2,941/s`** | Exact (`0.0%` delta) |
| **B. Regular Free** | Day 3 | `14` bldgs · `336.1m` · `12,063/s` | **`14` bldgs · `336.1m` · `12,063/s`** | Exact (`0.0%` delta) |
| **B. Regular Free** | Day 7 | `15` bldgs · `2.92b` · `48,352/s` | **`15` bldgs · `2.92b` · `48,352/s`** | Exact (`0.0%` delta) |
| **B. Regular Free** | Day 14 | `16` bldgs · `16.84b` · `143.4k/s` | **`16` bldgs · `16.84b` · `143.4k/s`** | Exact (`0.0%` delta) |
| **B. Regular Free** | Day 21 | `17` bldgs · `49.92b` · `293.0k/s` | **`17` bldgs · `49.92b` · `293.0k/s`** | Exact (`0.0%` delta) |
| **B. Regular Free** | All 18/18 | **Day 22** (`5/5`) | **Day 22** (`5/5`) | Exact |
| **B. Regular Free** | Day 30 | `18` bldgs · `133.0b` · `557.5k/s` | **`18` bldgs · `133.0b` · `557.5k/s`** | Exact (`0.0%` delta) |
| **D. Active Ads** | All 18/18 | **Day 22** (`5/5`) | **Day 22** (`5/5`) | Exact |
| **D. Active Ads** | Day 30 | `18` bldgs · `364.8b` · `962.0k/s` | **`18` bldgs · `364.8b` · `962.0k/s`** | Exact (`0.0%` delta) |

**Result:** **Zero drift** between D5.4.7 EXP1 experiment and live D5.5.1 production config.

---

## 2. All 6 Profiles — Production Progression Summary (Median of 5 Seeds)

| Profile | Day 1 | Day 3 | Day 7 | Day 14 | Day 21 | Day 30 (Coins / IPS) | All 18/18 Unlocked |
|---|---:|---:|---:|---:|---:|---:|---:|
| **A. Casual Free** (`2×10m`, 45d) | 12 | 13 | 14 | 15 | 16 | 17 (`62.1b` / `328.9k/s`) | **Day 33** (`5/5`, Day 45: `190.9b`, `140/140` staff) |
| **B. Regular Free** (`3×10m`) | **12** | **14** | **15** | **16** | **17** | **18** (`133.0b` / `557.5k/s`) | **Day 22** (`5/5`) |
| **C. Light Ads** (`3×10m`, 4 ads/d) | 12 | 14 | 15 | 16 | 17 | 18 (`272.0b` / `804.9k/s`) | **Day 22** (`5/5`) |
| **D. Active Ads** (`3×10m`, 10 ads/d) | 12 | 14 | 15 | 16 | 17 | 18 (`364.8b` / `962.0k/s`) | **Day 22** (`5/5`) |
| **E. Power Player** (`6×20m`, 18 ads/d) | 14 | 16 | 18 | 18 | 18 | 18 (`1.31t` / `1.89m/s`) | **Day 6** (`5/5`) |
| **F. No-Shop Baseline** (`3×10m`) | 12 | 14 | 15 | 16 | 17 | 18 (`102.2b` / `482.2k/s`) | **Day 22** (`5/5`) |

### Unlock Cadence for Regular Free (`B`)
- **Day 1:** `massage_house`, `private_bath_2`, `tea_house_2`, `private_bath_3`, `zone_northwest` (12 buildings, 8 zones)
- **Day 2:** `food_stall_2` (13 buildings)
- **Day 3:** `main_onsen_2` (14 buildings)
- **Day 5:** `zone_northeast` (9/9 zones!)
- **Day 6:** `souvenir_shop_2` (15 buildings)
- **Day 10:** `massage_house_2` (16 buildings)
- **Day 15:** `guest_house_2` (17 buildings)
- **Day 22:** `reception_2` (18/18 buildings!)

### Ads / Free Ratios Under Live D5.5.1 Production (Day 30)
- `C_LIGHT_ADS / B_REGULAR_FREE`: **`2.05×`** coins (`272.0b` vs `133.0b`), **`1.44×`** IPS (`804.9k/s` vs `557.5k/s`).
- `D_ACTIVE_ADS / B_REGULAR_FREE`: **`2.74×`** coins (`364.8b` vs `133.0b`), **`1.73×`** IPS (`962.0k/s` vs `557.5k/s`).
- `A_CASUAL_FREE` reaches **18/18 buildings cleanly on Day 33** and maxes all 7 staff (`140/140`) before Day 45 — zero walls or deadlocks.
