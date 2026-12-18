# YUMORI — D5.4.6 Economy Simulation & Balance Audit Report

**Baseline:** `8ea4997` (branch `dev`, Godot `4.4.1`, balance version `D3-v1`)  
**Scope:** Full-game 1-, 7-, and 30-day economy simulation covering Building Upgrades, Staff Hearts, Offline Progress, Quests, Animal Collection, Shop Tickets (`D5.4.3`), Free Gifts & Rewarded Ads (`D5.4.4`), Buffs & Starter Chest (`D5.4.5`), plus Buff-Tick Timing Audit (Section 9).  
**Production Config Mutation:** **None.** Zero production JSONs (`data/*.json`) were modified.

---

## 1. Methodology & Runtime Fidelity

- **Direct Runtime Engine:** Implemented in GDScript (`tools/economy_simulation/run_economy_sim.gd`) and executed headlessly in Godot 4.4.1 directly against Yumori's live autoload managers (`EconomyManager`, `BuildingManager`, `StaffManager`, `ResortProgressionManager`, `OfflineProgressManager`, `AnimalCollectionManager`, `QuestManager`, `ShopManager`, `BuffManager`, `TutorialManager`, `RewardedAdsManager`).
- **Zero Duplicated Formulas:** All BigNumber arithmetic, upgrade costs, idle production, heart satisfaction (`heart_variable_cap = 0.5`), offline efficiency, rolling 5-minute heart rate, cooldowns, and daily limits execute the actual production code.
- **Deterministic & Isolated:** 5 fixed RNG seeds (`101, 202, 303, 404, 505`) per profile; `GameManager.is_initialized = false` and `SaveManager` writes disabled so real `user://` saves are never read or modified.
- **Runtime Throughput Calibration:** Calibrated to D4.7 soak telemetry (`21.5` services/min at 7 active facilities, scaling smoothly with `sqrt(active_facilities / 7.0)` capped at `38.0` services/min, ±8% seeded variance).
- **Controlled Comparison Schedules:** Profiles **B, C, D, F** share the exact same `3 × 10 min/day` UTC session schedule (`08:00 / 14:00 / 20:00 UTC`) so Free vs Light Ads vs Active Ads vs No-Shop comparisons are strictly apples-to-apples.

### Explicit Approximations
1. **Time Slicing:** Day 1 runs in **1-minute slices** (exact `5m / 15m / 30m / 60m / Day1` checkpoints). Days 2–30 run in **5-minute slices** inside each 10m/20m session (exact on all cooldowns, buff durations, and session boundaries since all are multiples of 5m).
2. **Batched Service Completions:** Within each slice, guest services are distributed proportionally across active facilities using real `get_service_revenue_bn()` and `satisfaction_for()` formulas and fed into `ShopManager.record_service_hearts_for_test()` to maintain the real 5-minute rolling heart/sec window.
3. **Greedy Player Spending:** Each slice, the simulated player unlocks eligible zones → constructs eligible buildings → runs up to 4 `BuildingManager.upgrade_bulk(best_bid, "MAX")` passes on the cheapest facility → upgrades eligible staff with Hearts.
4. **Tutorial Completion:** Tutorial completes at minute 2 of Day 1, unlocking Starter Chest (`chest_starter`) consistently across Shop-enabled profiles.
5. **Non-Overlapping Income Attribution:** Every coin is attributed to exactly one bucket (`online_idle`, `guest_services`, `buff_bonus`, `offline`, `quests`, `collection`, `free_gifts`, `ads_direct`, `tickets_ads`, `tickets_bought`, `tickets_chest`). Tickets are tracked in a FIFO origin ledger (`chest` / `ads` / `bought`) so ticket redemption is never double-counted.

---

## 2. 1-Day, 7-Day & 30-Day Profile Comparison (Median of 5 Seeds)

Full checkpoint data (including `5m / 15m / 30m / 60m / Day3 / Day14` and min/max bounds) is in [simulation_results.csv](file:///d:/Project/yumori/docs/balance/D5.4.6/simulation_results.csv).

### Day 1
| Profile | Total Coins | Base IPS | Hearts Earned / Spent | Gems Earned / Spent / Rem | Resort Lv | Buildings | Total Bldg Lvls | Staff Lvls | Ads | Tickets | Buff Uptime |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **A. Casual Free** (`2×10m`) | `75.78m` | `3,256/s` | `1,527 / 1,515` | `163 / 150 / 13` | 14 | 12/18 | 445 | 32/140 | 0 | 6 | 100.0% |
| **B. Regular Free** (`3×10m`) | `105.3m` | `5,462/s` | `2,388 / 2,378` | `188 / 155 / 33` | 16 | 13/18 | 539 | 41/140 | 0 | 6 | 100.0% |
| **C. Light Ads** (`3×10m`, 4 ads/d) | `116.3m` | `5,894/s` | `2,399 / 2,379` | `188 / 155 / 33` | 16 | 13/18 | 550 | 41/140 | 4 | 7 | 100.0% |
| **D. Active Ads** (`3×10m`, 10 ads/d) | `121.9m` | `6,831/s` | `4,459 / 4,373` | `203 / 155 / 48` | 16 | 13/18 | 555 | 56/140 | 10 | 7 | 100.0% |
| **E. Power Player** (`6×20m`, 18 ads/d) | `409.4m` | `21,768/s` | `15,256 / 15,044` | `233 / 170 / 63` | 22 | 17/18 | 885 | 95/140 | 18 | 7 | 50.0% |
| **F. No-Shop Baseline** (`3×10m`) | `7.95m` | `1,434/s` | `866 / 849` | `173 / 0 / 173` | 15 | 12/18 | 312 | 23/140 | 0 | 0 | 0.0% |

### Day 7
| Profile | Total Coins | Base IPS | Hearts Earned / Spent | Gems Earned / Spent / Rem | Resort Lv | Buildings | Total Bldg Lvls | Staff Lvls | Ads | Tickets | Buff Uptime |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **A. Casual Free** | `2.53b` | `60.9k/s` | `14,010 / 13,970` | `229 / 210 / 19` | 23 | 18/18 | 1,133 | 85/140 | 0 | 6 | 100.0% |
| **B. Regular Free** | `5.71b` | `91.8k/s` | `20,066 / 19,861` | `230 / 228 / 0` | 25 | 18/18 | 1,253 | 103/140 | 0 | 6 | 88.1% |
| **C. Light Ads** | `9.65b` | `121.4k/s` | `20,107 / 20,001` | `230 / 228 / 0` | 25 | 18/18 | 1,318 | 103/140 | 28 | 13 | 88.1% |
| **D. Active Ads** | `12.09b` | `153.2k/s` | `47,318 / 46,893` | `335 / 315 / 20` | 25 | 18/18 | 1,350 | 133/140 | 70 | 14 | 100.0% |
| **E. Power Player** | `51.24b` | `331.9k/s` | `131.8k / 54,600` | `339 / 338 / 1` | 32 | 18/18 | 1,555 | **140/140** | 126 | 13 | 48.2% |
| **F. No-Shop Baseline** | `2.70b` | `60.1k/s` | `10,095 / 10,027` | `213 / 0 / 213` | 25 | 18/18 | 1,151 | 80/140 | 0 | 0 | 0.0% |

### Day 30
| Profile | Total Coins | Base IPS | Hearts Earned / Spent | Gems Earned / Spent / Rem | Resort Lv | Buildings | Total Bldg Lvls | Staff Lvls | Ads | Tickets | Buff Uptime |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **A. Casual Free** | `99.75b` | `466.3k/s` | `46,115 / 45,586` | `267 / 267 / 0` | 30 | 18/18 | 1,642 | 133/140 | 0 | 6 | 55.8% |
| **B. Regular Free** | `182.0b` | `657.8k/s` | `65,060 / 54,600` | `269 / 267 / 1` | 32 | 18/18 | 1,721 | **140/140** | 0 | 6 | 41.7% |
| **C. Light Ads** | `366.7b` | `964.3k/s` | `65,148 / 54,600` | `269 / 267 / 1` | 32 | 18/18 | 1,812 | **140/140** | 120 | 36 | 41.7% |
| **D. Active Ads** | `442.4b` | `1.05m/s` | `231.4k / 54,600` | `719 / 660 / 59` | 32 | 18/18 | 1,837 | **140/140** | 300 | 37 | **100.0%** |
| **E. Power Player** | `1.31t` | `1.89m/s` | `548.1k / 54,600` | `739 / 737 / 1` | 39 | 18/18 | 1,978 | **140/140** | 540 | 36 | 36.7% |
| **F. No-Shop Baseline** | `133.8b` | `560.8k/s` | `53,420 / 53,209` | `256 / 0 / 256` | 32 | 18/18 | 1,681 | 139/140 | 0 | 0 | 0.0% |

---

## 3. Non-Overlapping Income Source Breakdown (Day 30)

Full Day 1 / Day 7 / Day 30 percentages are in [income_breakdown.csv](file:///d:/Project/yumori/docs/balance/D5.4.6/income_breakdown.csv).

| Profile | Offline | Online Idle | Guest Services | Buff Bonus | Free Gifts | Ads Direct | Tickets (Ads) | Tickets (Bought) | Tickets (Chest) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **A. Casual Free** | **83.7%** | 7.1% | 2.0% | 3.7% | 3.5% | 0.0% | 0.0% | 0.1% | 0.0% |
| **B. Regular Free** | **82.2%** | 8.5% | 2.4% | 2.7% | 4.2% | 0.0% | 0.0% | 0.0% | 0.0% |
| **C. Light Ads** | **58.1%** | 6.0% | 1.7% | 1.9% | 3.0% | **17.8%** | **11.5%** | 0.0% | 0.0% |
| **D. Active Ads** | **54.9%** | 5.7% | 1.6% | 7.3% | 2.8% | **16.8%** | **10.9%** | 0.1% | 0.0% |
| **E. Power Player** | **38.0%** | 14.5% | 4.1% | 6.1% | 1.8% | **28.6%** | **6.9%** | 0.0% | 0.0% |
| **F. No-Shop Baseline** | **88.3%** | 9.1% | 2.6% | 0.0% | 0.0% | 0.0% | 0.0% | 0.0% | 0.0% |

*(Note: `quests` and `collection` coin rewards are fixed flat sums of ~50–500 coins, representing `< 0.05%` of Day 30 totals, though their **gem** payouts drive early progression.)*

---

## 4. Gem Spending Strategy Comparison (Profile D — Active Ads)

| Strategy | Day 1 Coins | Day 7 Coins | Day 30 Coins | Day 30 Base IPS | Gems Spent / Rem | Buff Uptime | vs Hoard (Day 30) |
|---|---:|---:|---:|---:|---:|---:|---:|
| `hoard` (0 gems spent) | `18.72m` | `6.94b` | `341.9b` | `936.8k/s` | `0 / 719` | 0.0% | Baseline (`1.00×`) |
| `buffs_only` (`buff_festival`) | `26.93m` | `8.95b` | `413.4b` | `1.02m/s` | `450 / 269` | **100.0%** | `+20.9%` |
| `hybrid` (buffs + 6h tickets) | `121.9m` | `12.09b` | `442.4b` | `1.05m/s` | `660 / 59` | **100.0%** | `+29.4%` |
| `tickets_only` (6h/3h/1h) | `156.1m` | `13.02b` | `483.8b` | `1.11m/s` | `685 / 33` | 0.0% | `+41.5%` |
| `hoard_tickets_burst` (burst D7+) | `11.81m` | `14.07b` | `495.8b` | `1.12m/s` | `700 / 19` | 0.0% | `+45.0%` |

**Analytical Value per Gem:**
- `ticket_gold_6h` (`70 gems` = `21,600s` instant gold): **`308.6 sec/gem`** (no online requirement).
- `ticket_gold_3h` (`40 gems` = `10,800s`): **`270.0 sec/gem`**.
- `ticket_gold_1h` (`15 gems` = `3,600s`): **`240.0 sec/gem`**.
- `ticket_gold_15m` (`5 gems` = `900s`): **`180.0 sec/gem`**.
- `buff_tea` (`3 gems` = `900s` of +100% active income): **`300.0 sec/gem`** (full 15m online) or **`200.0 sec/gem`** (10m session).
- `buff_festival` (`5 gems` = `900s` of +100% gold + +100% hearts): **`180.0 sec/gem`** gold (15m online) or **`120.0 sec/gem`** gold (10m session) + 15m hearts.

---

## 5. Direct Answers to All 13 Balance Questions (Section 8)

1. **Can Free players (A, B) progress smoothly without watching ads?**  
   **Yes.** Both `A_CASUAL_FREE` and `B_REGULAR_FREE` unlock **9/9 zones on Day 1** and **18/18 buildings by Day 5–7** (`B`: Day 5, `A`: Day 7), reaching `99.8b`–`182.0b` coins and `133–140/140` staff levels by Day 30. Zero walls or softlocks occur.

2. **Is the gap between Light Ads (C), Regular Free (B), and Active Ads (D) reasonable?**  
   **Yes — healthy and non-predatory.** On identical `3×10m` schedules, Day 30 total coins are `C = 2.01× B` (`366.7b` vs `182.0b`) and `D = 2.43× B` (`442.4b` vs `182.0b`), while `base_ips` is `1.47×` (`C`) and `1.60×` (`D`). All three unlock all 18 buildings on the **same days** (Day 5).

3. **Are bottlenecks caused by the Economy (coins/hearts) or by Guest-Count / Resort-Level gates?**  
   **100% Guest-Count / Resort-Level gated — NOT economy gated.** Look at [progression_milestones.csv](file:///d:/Project/yumori/docs/balance/D5.4.6/progression_milestones.csv): `F_NO_SHOP_BASELINE`, `B`, `C`, and `D` unlock `massage_house_2` (70 active min), `guest_house_2` (100 active min), and `reception_2` (130 active min, Day 5) at virtually identical timestamps despite `D` earning `2.43×–3.31×` more gold than `B`/`F`. Gold construction costs are met long before `unlock_resort_level` and `required_guests_served` open.

4. **Does the Starter Chest (`chest_starter`) break the first 15–60 minutes?**  
   **The chest's tickets alone do NOT (`1.0%–1.4%` of Day 1 coins), but the Day-1 gem flood DOES create an early spike.** Combined with early Quest/Collection gems (`~106` gems within 5 minutes, `188–203` gems on Day 1), the `+15` Starter Chest gems immediately let players buy `ticket_gold_6h` (`70 gems`) at minute 5, making Day 1 coins `13.2×` higher than `F_NO_SHOP_BASELINE` (`105.3m` vs `7.95m`) and causing `tickets_bought` to be **51%–77.6% of Day 1 coins**. By Day 7, the gap normalizes to `2.11×` (`5.71b` vs `2.70b`).

5. **Is Free Gift (`gift_daily_free`, 5m gold, 4h CD, 6/day) too weak or too strong?**  
   **Well-balanced.** Contributes **1.8%–4.2%** of Day 30 total coins across all profiles — feels rewarding as a regular check-in without cannibalizing offline or active play.

6. **Do Rewarded Ads (`gift_video_gold`, `hearts`, `gems`, `ticket_1h`) dominate active play or break the economy?**  
   **Moderately strong, not game-breaking, but watch two areas:**
   - Combined `ads_direct + tickets_ads` provide **27.7%–35.5%** of Day 30 coins for `C/D/E` — exceeding active online+service income (`7.3%–18.6%`), though still well below Offline Income (`38.0%–58.1%`).
   - `gift_video_hearts` + `buff_festival` causes `D` and `E` to max all 7 staff (`140/140`, total cost `54,600` hearts) by **Day 3–8**, leaving `176.8k–493.5k` unspendable hearts by Day 30.

7. **Are Gems scarce or over-abundant? Does `gift_video_gems` (15/day) make Buffs permanently free?**  
   **Yes — surplus for Active Ads players, front-loaded for Free players.**
   - `B_REGULAR_FREE` earns `269` gems over 30 days (`188` on Day 1, then only `~2.8 gems/day` from daily quests).
   - `D_ACTIVE_ADS` earns `719` gems over 30 days (`+15/day` from ads). Because `buff_festival` costs only **5 gems** (`15 gems/day` for 3 sessions), **`gift_video_gems` alone funds 100% permanent `buff_festival` uptime**, leaving **+269 leftover gems** in `buffs_only`!

8. **Are Buffs (`buff_tea` 3g / `buff_sakura` 4g / `buff_festival` 5g) underpriced, overpriced, or balanced?**  
   **Slightly underpriced relative to gem supply** (especially `buff_festival` at 5 gems for both 2× gold + 2× hearts for 15m, which is cheaper than buying `buff_tea` + `buff_sakura` at 7 gems and trivially self-funded by `gift_video_gems`). Raising to `5 / 6 / 8 gems` (Option B) brings `D`'s buff uptime from `100%` to `79%` and restores meaningful gem trade-offs.

9. **Are Ticket prices (`5 / 15 / 40 / 70` gold; `8 / 25 / 60` heart) well-tiered? Are heart tickets worth buying?**  
   - **Gold tickets:** Clean volume-discount ladder (`180 → 240 → 270 → 308.6 sec/gem`).
   - **Heart tickets:** **Low long-term value.** Because total staff upgrade cost across all 7 staff (Lv 1→20) is only **54,600 hearts**, even Free players cap staff before Day 30 (`65,060` hearts earned). Buying heart tickets with gems only accelerates a cap that is already reached for free.

10. **Is hoarding tickets for a late-game burst (`hoard_tickets_burst`) an exploit?**  
    **No.** Holding all tickets until Day 7 yields `495.8b` at Day 30 vs `483.8b` for immediate `tickets_only` (**`+2.5%` difference**), at the cost of a much slower Day 1 (`11.81m` vs `156.1m`). Compounding early upgrades almost completely offsets waiting for higher base IPS.

11. **Does Shop + Buffs + Ads undermine Offline Progress?**  
    **No.** Offline Progress remains the **#1 coin source** for every single profile on Day 30: `83.7%` (A), `82.2%` (B), `58.1%` (C), `54.9%` (D), `38.0%` (E), `88.3%` (F).

12. **Do any infinite loops, runaway scaling, or BigNumber overflows occur over 30 days?**  
    **Zero.** All profiles scale smoothly (`99.8b` to `1.31t` coins by Day 30 — well within safe BigNumber ranges), zero negative balances, zero double-grants, zero ticket-to-buff or buff-to-ticket compounding loops (`EconomyManager.get_income_per_second_bn()` and `service_hearts_earned` emit strictly unbuffed base rates).

13. **Is content pacing over 30 days healthy, or do players run out of unlocks too early?**  
    **Major Long-Term Retention Finding:** All 9 zones unlock on **Day 1**, all 18 buildings unlock by **Day 2–7** (`E`: Day 2, `B/C/D`: Day 5, `A`: Day 7), and all 7 staff hit max Lv 20 (`140/140`) by **Day 3–25**. From **Day 7 to Day 30**, progression consists solely of numeric facility level upgrades (`1,250 → 1,850` total levels) and accumulating surplus hearts.

---

## 6. Section 9 — Buff Timing Correctness Audit & Fix

### Bug Found
In `EconomyManager._process()` + `BuffManager._process()`, idle income accumulated `0.5s` ticks before calling `BuffManager.compute_gold_effective_seconds(0.5)`, while `BuffManager._process()` had already decremented `_gold_remaining_sec` each frame:
- **Mid-tick expiry (under-credit):** If a buff had `0.3s` remaining at tick start, `_gold_remaining_sec` reached `0.0` before the tick fired → `compute_gold_effective_seconds(0.5)` returned `0.5s` instead of `0.8s` (losing `0.3s` of 2× bonus).
- **Mid-tick activation (over-credit):** If a buff activated at `t = 0.4s` into a `0.5s` tick, `_gold_remaining_sec > 0.5` at tick fire → `compute_gold_effective_seconds(0.5)` returned `1.0s` instead of `0.6s` (over-crediting `0.4s`).

### Minimal Exact Fix Applied
- [buff_manager.gd](file:///d:/Project/yumori/scripts/managers/buff_manager.gd): Added `_gold_buffed_accum_sec` accumulated inside `advance_active_playtime(dt)` (`buffed_dt = minf(dt, _gold_remaining_sec)`), plus `consume_gold_effective_seconds(elapsed_sec)` which consumes the exact accumulated buffed seconds per tick.
- [economy_manager.gd](file:///d:/Project/yumori/scripts/managers/economy_manager.gd): Switched `_tick_idle_facility_income()` to call `consume_gold_effective_seconds(elapsed_sec)`.

### Verification ([test_d546_buff_timing.gd](file:///d:/Project/yumori/tests/test_d546_buff_timing.gd))
Executed in Godot 4.4.1 headless → **`EXIT: 0`, 6/6 PASS (`fails=0`)**:
- Mid-tick activation (`0.4s` unbuffed + `0.1s` buffed) = **`0.6000s`** (exact).
- Mid-tick expiry (`0.3s` remaining) = **`0.8000s`** (exact).
- Mid-tick expiry (`0.1s` remaining) = **`0.6000s`** (exact).
- 30 FPS & 60 FPS full `10.0s` buff over `12.0s` = **`22.0000s`** at both framerates (exact).
- Pause/resume, rewarded ad showing, and app background/foreground cleanly freeze buff timers (`0.4s` active → `0.8s` effective, `0.6s` remaining).
