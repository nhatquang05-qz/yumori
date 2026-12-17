# Yumori — Economy & Gameplay Balance Report (Phase 3.10)

> **Note:** All parameters below are initial tuning values stored in `res://data/game_balance.json`, `res://data/economy_config.json`, and `res://data/buildings.json`. Final balance requires real player playtesting on Android devices; this system is **not** declared final-balanced prior to playtest.

## 1. Core Formulas & Safety Bounds (`data/game_balance.json`)

- **Initial Balances (new save only):** `500` Coins, `10` Gems.
- **Upgrade Cost:** $\text{Cost}(L) = \text{BaseCost} \times 1.35^{L - 1}$ (clamped to `[1, 100_000_000]`).
- **Service Revenue:** $\text{Rev}(L) = \text{BaseRev} \times \min(1.12^{L - 1},\ 10.0) \times (1 + \text{StaffRevBonus})$ where $\text{StaffRevBonus} \le 0.40$.
- **Service Duration:** $\text{Dur}(L) = \max\big(1.8\text{s},\ \text{BaseDur} \times \max(0.55,\ 1 - 0.018(L-1)) \times (1 - \text{StaffSpeedBonus})\big)$ where $\text{StaffSpeedBonus} \le 0.30$.
- **Max Building Level:** `20` (artwork milestone tiers: `1, 5, 10, 15, 20`).
- **Physical Capacity Caps:** Upgrading never exceeds real physical seats/tubs (`Main Onsen: 4 → 8`; all single-station services remain `1`).
- **Offline Progression:** Max `8 hours` (`28,800s`), `60%` efficiency (`0.60`), minimum `60s`, active unlocked buildings only.

## 2. Base Service Revenue Table (`data/economy_config.json`)

| Service ID | Display Name | Base Coins | Base Duration | Revenue Enabled |
| --- | --- | ---: | ---: | :---: |
| `service_reception` | Resort Entrance Ticket | 10 | 2.6s | Yes |
| `service_main_onsen` | Main Onsen | 25 | 6.5s | Yes |
| `service_private_bath` | Private Onsen | 60 | 5.5s | Yes |
| `service_tea_house` | Tea House | 15 | 8.5s | Yes |
| `service_food_stall` | Food Stall | 30 | 8.5s | Yes |
| `service_inn` | Guest House | 80 | 5.5s | Yes |
| `service_massage` | Massage House | 50 | 5.5s | Yes |
| `service_souvenir` | Souvenir Shop | 40 | 5.5s | Yes |
| `service_watermill` / `rest_picnic_expansion` / `scenic_koi_pond` / `scenic_shrine` | Scenic / Rest | 0 | 4.5–5.5s | No |

## 3. Multi-Horizon Simulation Results (`tests/test_game_balance.gd`)

Simulated via `GameplayBalance.simulate_economy_horizons()` starting with `500` Coins (active play in first hour, mixed `15%` active + `45% × 60%` offline capped thereafter, greedy cheapest-upgrade policy):

| Horizon | Total Earned (Coins) | Coins On Hand | Est. Coins/Min | Upgrades Bought | Total Building Levels |
| --- | ---: | ---: | ---: | ---: | ---: |
| **5m** | 674 | 1,054 | 135.1 | 1 | 10 |
| **15m** | 2,029 | 2,087 | 136.5 | 3 | 12 |
| **30m** | 4,123 | 3,546 | 141.8 | 6 | 15 |
| **1h** | 8,521 | 6,310 | 151.9 | 12 | 21 |
| **8h** | 43,249 | 16,246 | 257.6 | 48 | 57 |
| **24h** | 201,636 | 5,484 | 508.9 | 96 | 105 |
| **7d** | 3,827,909 | 2,046,165 | 1,160.3 | 152 | 161 |

## 4. Growth Analysis, Bottlenecks & Inflation Risks

- **Early Game (0–30m):** First upgrade is affordable within the first 5 minutes (`1` upgrade at 5m, `6` by 30m), hitting the early cozy feedback targets cleanly.
- **Mid Game Bottleneck (8h–24h):** Because upgrade costs grow at `1.35^(L-1)` while revenue grows at `1.12^(L-1)`, Coins On Hand tighten around 24h (`5,484` on hand after `96` upgrades), creating a natural pacing pause where unlocking new zones (`zone_northwest`, `zone_east`, `zone_northeast`) and leveling staff provide meaningful spikes.
- **Late Game Inflation Risk (Day 5–7+):** Once most buildings approach Level 18–20 (`152` upgrades out of `152–160` max), Coins accumulate (`2.04M` on hand at 7d) because there are no late-game coin sinks yet (decorations, future expansions, or prestige milestones). This is expected for Phase 3.10 and should be addressed when later content phases introduce additional sinks.
