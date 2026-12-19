# YUMORI — D5.5.2 Sổ tay nghề (Staff Mastery) Economy Report

**Baseline:** `bc2598e` (branch `dev`, Godot `4.4.1`, `D3-v1` EXP1 + Shop B2 + Staff Mastery `D5.5.2-proposal`)  
**Simulator:** `tools/economy_simulation/run_mastery_sim_d552.gd` (`5 seeds: 101, 202, 303, 404, 505`, `MASTERY_OFF` vs `MASTERY_ON`).  
**CSV Data:** [mastery_sim_comparison.csv](file:///d:/Project/yumori/docs/balance/D5.5.2/mastery_sim_comparison.csv)

---

## 1. Simulation Methodology & Roster Note

- **Full 7-Staff Roster Included (Including Otter):** Unlike older UI that disabled Otter upgrades, both gameplay UI (`_render_page_2_staff`) and the simulator upgrade **all 7 staff** (`staff_bear_reception`, `staff_cat_tea`, `staff_shiba_chef`, `staff_rabbit_inn`, `staff_panda_masseur`, `staff_tanuki_shop`, `staff_otter_mill`) from Lv 1 → Lv 20 (`54,600` total normal hearts).
- **Simulation-Only Spending Strategy:** Prioritizes Lv 1 → 20 normal upgrades first, reserves the cheapest pending Lv 1 → 20 upgrade cost while any staff is below Lv 20, and spends surplus Hearts on the cheapest eligible Mastery rank (`1..6`, total `45,000` hearts/staff = `315,000` hearts across 7 staff).
- **Strict Scope Fidelity:** Mastery bonus (`+2% .. +12%`) is applied **exclusively to per-building service coins** (`R × (1 + pct/100) × gold_buff_mult`), matching `EconomyManager.record_service_completed()`. Idle/s, Offline, Tickets, Ads, Free Gifts, Base Hearts, and Speed are **100% untouched**. Watermill remains scenic (`0` revenue); Otter's `Thủy lợi` mastery applies strictly to `main_onsen`, `main_onsen_2`, `private_bath`, `private_bath_2`, and `private_bath_3`.

---

## 2. OFF vs ON Comparison (Median of 5 Seeds)

| Profile | Horizon | First Lv20 | First Rank 1 | Hearts Earned | Normal Spent | Mastery Spent | **Surplus (OFF → ON)** | **Ranks / 42** | Maxed (R6) | Coins (OFF → ON, Δ) | All 18 Bldgs |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **A. Casual Free** (`2×10m`) | Day 30 | Day 29 | Day 39 | `44,069` | `43,954` | `0` | `662 → 662` | `0 / 42` | `0/7` | `62.1b → 62.1b` (`0.0%`) | Day 33 |
| **A. Casual Free** (`2×10m`) | **Day 45** | Day 29 | Day 39 | `63,823` | `54,600` | **`8,000`** | **`9,223 → 929`** (`-89.9%`) | **`10 / 42`** | `0/7` | `190.9b → 190.9b` (`0.0%`) | Day 33 |
| **B. Regular Free** (`3×10m`) | **Day 30** | Day 19 | Day 26 | `63,537` | `54,600` | **`8,000`** | **`8,937 → 937`** (`-89.5%`) | **`10 / 42`** | `0/7` | `133.0b → 133.0b` (`0.0%`) | Day 22 |
| **D. Active Ads** (`3×10m`) | **Day 30** | Day 4 | Day 9 | `210,358` | `54,600` | **`150,000`** | **`128,905 → 5,758`** (`-95.5%`) | **`33 / 42`** | `0/7` | `364.8b → 329.1b` (`-9.8%`*) | Day 22 |
| **E. Power Player** (`6×20m`) | **Day 30** | Day 2 | Day 4 | `497,000` | `54,600` | **`315,000`** | **`426,644 → 127,400`** (`-70.1%`) | **`42 / 42`** | **`7/7`** | `1.31t → 1.25t` (`-4.6%`*) | Day 6 |

*\*Why Active Ads & Power Player show `-4.6% to -9.8%` coins under `MASTERY_ON`:* Because Mastery gives Hearts real late-game value, the simulated `hybrid` gem strategy continues investing in `buff_festival` (`8` gems, `2×` gold+hearts) instead of switching early to `buff_tea` (`4` gems) + `ticket_gold_6h` (`70` gems). For Free players (`A`, `B`) who do not have infinite gem ads, coin progression is **`0.0%` delta** — confirming zero economy inflation.

---

## 3. Key Findings & Recommendations

1. **Heart Surplus Problem Solved Cleanly:**
   - **Regular Free** reaches Rank 1 on **Day 26** and achieves **10/42 ranks** by Day 30 (reducing surplus from `8,937` → `937`), with zero ad requirement.
   - **Casual Free** reaches Rank 1 on **Day 39** and **10/42 ranks** by Day 45 (`9,223` → `929` surplus).
   - **Active Ads** absorbs **95.5%** of Day-30 heart surplus (`128.9k` → `5.8k`, **33/42 ranks**), maintaining a meaningful 30–60 day chase!
   - **Power Player** completes all **42/42 ranks (7/7 Thái dương)** by Day 30, absorbing `315,000` hearts (`-70.1%` surplus).
2. **Zero Disruption to D5.5.1 Progression:** All 18-building unlock days (`Casual`: Day 33, `Regular/Active`: Day 22, `Power`: Day 6) are **100% identical** between `MASTERY_OFF` and `MASTERY_ON`.
3. **No D3 Balance Changes Needed:** The proposed `500 / 1,500 / 3,500 / 7,000 / 12,500 / 20,000` heart curve (`45k`/staff, `315k` total) hits the exact sweet spot across all 4 player profiles.
4. **Difference vs Real Device Testing:** Headless simulation validates exact BigNumber math and 30/45-day heart flow, but does not measure touch ergonomics, portrait visual readability of the 3×2 medal grid, or frame pacing on a physical Android screen.
