# YUMORI — D5.4.7 Heart Economy Audit & Future Sink Proposals

**Scope:** Non-overlapping 30-day Heart source & surplus analysis across all 6 player profiles (`5 seeds: 101..505`, corrected D5.4.7 baseline).  
**Production Changes:** **None.** Staff max level (`20`), staff upgrade costs (`54,600` total hearts across 7 staff), and heart income rates are untouched.

---

## 1. Staff Max-Out Timing & Heart Surplus (Day 7, 14, 21, 30)

Total cost to upgrade all 7 staff from Lv 1 → Lv 20 (`140/140` total staff levels) under `D3-v1`: **`54,600` Hearts**.

| Profile | Staff Maxed (5/5) | Day 7 Surplus | Day 14 Surplus | Day 21 Surplus | Day 30 Earned / Spent | **Day 30 Surplus** |
|---|---|---:|---:|---:|---:|---:|
| **A. Casual Free** (`2×10m`) | Not maxed (`133/140`) | `30` | `96` | `219` | `45,383 / 45,104` | `505` |
| **B. Regular Free** (`3×10m`) | **Day 25** (`5/5`) | `69` | `394` | `492` | `65,001 / 54,600` | **`10,401`** |
| **C. Light Ads** (`3×10m`) | **Day 25** (`5/5`) | `137` | `394` | `693` | `65,125 / 54,600` | **`10,525`** |
| **D. Active Ads** (`3×10m`) | **Day 8** (`5/5`) | `278` | **`36,903`** | **`79,014`** | `187,528 / 54,600` | **`132,928`** |
| **E. Power Player** (`6×20m`) | **Day 4** (`5/5`) | **`63,997`** | **`176,295`** | **`288,510`** | `487,265 / 54,600` | **`432,665`** |
| **F. No-Shop Baseline** (`3×10m`) | Not maxed (`139/140`) | `104` | `191` | `634` | `53,227 / 53,209` | `323` |

*(Note: After fixing the D5.4.7 smart gem strategy to stop buying `buff_festival` once all 7 staff are maxed, `D_ACTIVE_ADS` Day 30 surplus moved from `176.8k` → `132.9k` — still `2.43×` the entire lifetime staff upgrade cost!)*

---

## 2. Day 30 Heart Source Breakdown (Median of 5 Seeds)

| Profile | Total Earned | Guest Services (Base) | Buff Bonus (`2×`) | Rewarded Ads (`gift_video_hearts`) | Starter Chest Ticket | Bought Heart Tickets |
|---|---:|---:|---:|---:|---:|---:|
| **A. Casual Free** | `45,383` | `35,814` (`78.9%`) | `9,304` (`20.5%`) | `0` (`0.0%`) | `238` (`0.5%`) | `0` |
| **B. Regular Free** | `65,001` | `55,591` (`85.5%`) | `9,165` (`14.1%`) | `0` (`0.0%`) | `238` (`0.4%`) | `0` |
| **C. Light Ads** | `65,125` | `55,624` (`85.4%`) | `8,754` (`13.4%`) | `0` (`0.0%`) | `239` (`0.4%`) | `0` |
| **D. Active Ads** | `187,528` | `57,621` (`30.7%`) | `13,821` (`7.4%`) | **`115,833` (`61.8%`)** | `246` (`0.1%`) | `0` |
| **E. Power Player** | `487,265` | `236,366` (`48.5%`) | `11,185` (`2.3%`) | **`239,379` (`49.1%`)** | `246` (`0.1%`) | `0` |
| **F. No-Shop Baseline** | `53,227` | `53,227` (`100.0%`) | `0` (`0.0%`) | `0` (`0.0%`) | `0` (`0.0%`) | `0` |

### Key Diagnosis
1. **Before Day 8–25, Heart Economy works great:** Regular Free players spend hearts continuously for 25 days to level all 7 staff to Lv 20 (`+47.5%` revenue bonus each).
2. **After Staff Cap, Hearts have ZERO sinks:** For Active Ads (`Day 8+`) and Power Players (`Day 4+`), `gift_video_hearts` (`61.8%` / `49.1%` of total hearts) and ongoing service hearts pile up with nothing to spend them on, making `ticket_heart_15m/1h/3h` and `buff_sakura` unattractive in mid/late game.

---

## 3. Recommended Long-Term Heart Sinks (For Future Phase Design — Not Implemented Here)

Without nerfing heart income or inflating existing staff costs, future phases can add **optional, cozy late-game Heart sinks**:

1. **P1 — Cozy Decor & Seasonal Garden Craft (Heart Shop / Tanuki Exchange):**
   - Allow purchasing exclusive decorative items (lantern sets, koi garden ornaments, seasonal sakura/maple trees) or duplicate decor placements using Hearts (`2,000 – 25,000` hearts per piece), giving `10k–400k` surplus hearts an immediate emotional & aesthetic payoff.
2. **P2 — Animal Guest Friendship / VIP Hospitality Tiers:**
   - Spend Hearts (`500 → 15,000` per species across 20 species = `~150,000–250,000` total heart sink) to raise Friendship Levels for each of the 20 guest animal species, unlocking cute lore notes, small `+1%–2%` permanent service tip bonuses, or favorite-facility badges.
3. **P3 — Resort Hospitality Prestige / Onsen Blessing (Repeatable Sink):**
   - A repeatable "Onsen Hospitality Blessing" (e.g., `10,000` hearts → `+1%` permanent resort charm or a `30-minute` cozy lantern ambience + small coin bonus) so Power Players (`432k+` surplus) never hit a dead currency ceiling.
4. **P4 — Future Branch Staff Expansion (When Tier-3 Facilities Ship):**
   - Adding dedicated upgradeable staff for secondary/new zones in Phase E naturally absorbs `+50k–100k` hearts while keeping existing Lv 1–20 staff untouched.
