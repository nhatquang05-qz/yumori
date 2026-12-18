# YUMORI — D5.4.6 Balance Recommendations (For Owner Review)

> **Important:** Per D5.4.6 rules, **NO production balance files (`data/*.json`) have been modified.** All Option B and Option C numbers below were measured using temporary in-memory overrides inside the headless simulator (`tools/economy_simulation/run_economy_sim.gd`, 3 seeds per scenario).

---

## Executive Diagnosis

The current D3-v1 + D5.4 economy is **structurally sound** (zero exploits, zero runaway scaling, Offline Income remains #1, Free players unlock 100% of content by Day 5–7, and Ad players have a healthy `2.0×–2.4×` coin lead).

However, four concrete tuning opportunities emerged from the 30-day audit:
1. **`buff_festival` (5 gems) is slightly underpriced:** `gift_video_gems` (15 gems/day) self-funds **100% permanent `buff_festival` uptime** for `3×10m` Active Ads players with `+269` gems left over.
2. **Gold Ad (`gift_video_gold`, 30m × 8/day) + `ticket_1h` Ad** supply `28%–36%` of Day 30 coins — noticeably exceeding active online gameplay (`7%–19%`).
3. **Day-1 Gem Spike:** Early quests + collection + Starter Chest (`+15 gems`) put `188–203` gems in players' hands on Day 1, letting them immediately buy `ticket_gold_6h` (`70 gems`) and jump `13×` over No-Shop Baseline on Day 1.
4. **Hearts & Content Cap (Post-Day 7):** All 18 buildings unlock by Day 5–7 and all 7 staff cap at Lv 20 (`54,600` total hearts) by Day 3–25, leaving `176k–493k` unspendable hearts by Day 30 (structural content/sink gap, beyond simple Shop pricing).

---

## Option A — Keep Current Values (Ship As-Is for Soft-Launch Telemetry)

### Parameters
No changes to `data/shop_catalog.json`, `data/shop_rewards.json`, `data/shop_offers.json`, or `data/d3_balance_override.json`.

### Rationale
- Zero risk to existing tuned D3-v1 + D5.4.5 behavior.
- Generous early Day-1 feeling (high retention in first session) and very cozy, non-punishing Free experience.
- Real player behavior (fewer than 100% optimal `ticket_gold_6h` purchases, irregular session lengths) will naturally be less extreme than a greedy simulator.

### Measured Metrics (Current Baseline)
| Profile | Day 1 Coins | Day 7 Coins | Day 30 Coins | Day 30 IPS | Day 30 Buff Uptime |
|---|---:|---:|---:|---:|---:|
| **B. Regular Free** | `105.3m` | `5.71b` | `182.0b` | `657.8k/s` | `41.7%` |
| **D. Active Ads** | `121.9m` | `12.09b` | `442.4b` | `1.05m/s` | `100.0%` |
| **D / B Ratio** | `1.16×` | `2.12×` | `2.43×` | `1.60×` | — |

---

## Option B — Light Tuning (Recommended Before Public Launch)

Targeted, minimal Shop/Offer price adjustments that preserve Free-player friendliness while tightening `buff_festival` self-funding and bringing Gold Ad share closer to active play.

### Proposed Parameter Changes
| Config File | Key / Field | Current | Proposed (Option B) | Rationale |
|---|---|---:|---:|---|
| `data/shop_rewards.json` | `gift_video_gold.duration_seconds` | `1800` (30m) | **`1200` (20m)** | Reduces Ad dominance (`28%–36%` → `~20%–26%`) while remaining clearly stronger than Free Gift (5m). |
| `data/shop_offers.json` | `buff_tea.price_gems` | `3` | **`5`** | Aligns 15m buff (`180s/gem` full online) with `ticket_gold_15m` (`180s/gem`). |
| `data/shop_offers.json` | `buff_sakura.price_gems` | `4` | **`6`** | Keeps heart buff slightly above gold buff without making it trivial. |
| `data/shop_offers.json` | `buff_festival.price_gems` | `5` | **`8`** | Prevents `gift_video_gems` (15/day) from giving 100% permanent uptime (`24 gems/day` needed for 3 sessions). Still cheaper than `5+6=11`. |
| `data/shop_offers.json` | `chest_starter.rewards.gems` | `15` | **`10`** | Mildly softens Day-1 gem surge while keeping Starter Chest exciting (still includes 2×15m + 1×1h gold + 1×15m heart tickets). |

### Before vs After (Simulated, 3 Seeds)
| Metric | B (Current) | B (Option B) | Delta | D (Current) | D (Option B) | Delta |
|---|---:|---:|---:|---:|---:|---:|
| **Day 1 Coins** | `105.3m` | `128.0m`* | `+21%` (ticket timing) | `121.9m` | `116.5m` | `-4.4%` |
| **Day 7 Coins** | `5.71b` | `5.08b` | **`-11.0%`** | `12.09b` | `9.71b` | **`-19.7%`** |
| **Day 30 Coins** | `182.0b` | `169.4b` | **`-6.9%`** | `442.4b` | `365.0b` | **`-17.5%`** |
| **Day 30 Base IPS** | `657.8k/s` | `632.2k/s` | `-3.9%` | `1.05m/s` | `963.5k/s` | `-8.2%` |
| **Day 30 Buff Uptime** | `41.7%` | `17.0%` | More selective | `100.0%` | **`79.0%`** | No longer 100% free |
| **D / B Coin Ratio (Day 30)** | `2.43×` | — | — | **`2.15×`** | — | Tighter, fairer gap |

*\*On Day 1, higher buff cost causes `B` to buy `ticket_gold_6h` slightly earlier when buff reserve is lower; by Day 7 and Day 30 both `B` and `D` are cleanly tempered.*

---

## Option C — Long-Term Progression & Economy Tightening

Stronger Shop restraint designed for a 60–90+ day live-ops cadence (ideally paired with future content updates such as Staff Lv 21–30 or new Heart sinks).

### Proposed Parameter Changes
| Config File | Key / Field | Current | Proposed (Option C) | Rationale |
|---|---|---:|---:|---|
| `data/shop_rewards.json` | `gift_video_gold.duration_seconds` | `1800` (30m) | **`900` (15m)** | Keeps ads as a helpful boost rather than a primary income replacement. |
| `data/shop_rewards.json` | `gift_video_gold.daily_limit` | `8` | **`5`** | Caps daily gold-ad farming for Power Players (`75m` max/day vs `240m`). |
| `data/shop_offers.json` | `buff_tea.price_gems` | `3` | **`8`** | Makes buffs a deliberate burst-session choice. |
| `data/shop_offers.json` | `buff_sakura.price_gems` | `4` | **`10`** | Matches high heart-boost value during early/mid staff leveling. |
| `data/shop_offers.json` | `buff_festival.price_gems` | `5` | **`12`** | Cuts Active Ads buff uptime to ~50% (choosing which sessions to boost). |
| `data/shop_offers.json` | `chest_starter.rewards` | `15 gems + 2×15m + 1×1h gold + 1×15m heart` | **`10 gems + 2×15m gold + 1×15m heart`** (drop `1h` ticket) | Removes Day-1 1-hour burst from Starter Chest. |

### Before vs After (Simulated, 3 Seeds)
| Metric | B (Current) | B (Option C) | Delta | D (Current) | D (Option C) | Delta |
|---|---:|---:|---:|---:|---:|---:|
| **Day 1 Coins** | `105.3m` | `100.6m` | `-4.5%` | `121.9m` | `136.7m` | `+12%` |
| **Day 7 Coins** | `5.71b` | `4.53b` | **`-20.7%`** | `12.09b` | `8.63b` | **`-28.6%`** |
| **Day 30 Coins** | `182.0b` | `163.7b` | **`-10.1%`** | `442.4b` | `326.1b` | **`-26.3%`** |
| **Day 30 Base IPS** | `657.8k/s` | `628.1k/s` | `-4.5%` | `1.05m/s` | `894.5k/s` | `-14.8%` |
| **Day 30 Buff Uptime** | `41.7%` | `11.0%` | Rare burst | `100.0%` | **`52.0%`** | Meaningful choice |
| **D / B Coin Ratio (Day 30)** | `2.43×` | — | — | **`1.99×`** | — | Balanced 2× cap |

---

## Prioritized Non-Shop Structural Recommendations (Future Phases)

1. **P1 — Add a Post-Cap Heart Sink (or Raise Staff Max Level):** All 7 staff cap at Lv 20 (`54,600` total hearts) by Day 3–25, making `gift_video_hearts`, `buff_sakura`, and `ticket_heart_*` obsolete after Week 2. Options: raise `max_staff_level` to `30–40` with steeper heart curve, or add repeatable Heart-for-Decor / Resort Prestige exchanges.
2. **P2 — Spread Early Gem Rewards Across Week 1–2:** Currently `~188` gems are earned on Day 1 (mostly one-time achievements + animal discoveries), then only `~2.8/day` for Free players. Shifting some early achievement gems into Day 3–14 milestones smooths the Day-1 spike and gives Free players a steady Week 2–4 gem cadence.
3. **P3 — Keep Current Guest-Count / Resort-Level Pacing (or Stretch `reception_2` / `guest_house_2` Slightly for 30-Day Depth):** Since all 18 buildings unlock by Day 5 for regular players, adding Tier-3 expansion facilities or seasonal zones in Phase E will give Days 7–30 tangible visual milestones beyond numeric levels.
