# YUMORI — D5.4.7 Final Production Changes (Option B2)

**Status:** Applied & Verified (`11/11 PASS`, `EXIT: 0`)  
**Scope:** Production Shop offers (`data/shop_offers.json`) and dynamic fallback label (`scripts/managers/shop_manager.gd`) ONLY.

---

## 1. Exact Production Parameter Changes

### `data/shop_offers.json` (`D5.4.5-v1` → `D5.4.7-v1`)
| Offer ID | Field | Before (D5.4.5) | After (D5.4.7 / Option B2) |
|---|---|---:|---:|
| `buff_tea` | `price_gems` | `3` | **`4`** |
| `buff_sakura` | `price_gems` | `4` | **`6`** |
| `buff_festival` | `price_gems` | `5` | **`8`** |
| `chest_starter` | `rewards.gems` | `15` | **`10`** |
| `chest_starter` | `effect_label` | `"15 đá quý + 4 vé thu hoạch"` | **`"10 đá quý + 4 vé thu hoạch"`** |

### `scripts/managers/shop_manager.gd`
- Replaced hardcoded fallback `"15 đá quý + 4 vé thu hoạch"` in `get_offers_view_model()` with a dynamically formatted fallback computed from `od["rewards"]["gems"]` and total ticket quantities (`"%d đá quý + %d vé thu hoạch"`).

---

## 2. Unchanged Systems (Explicitly Preserved)

- **Rewarded Ads (`data/shop_rewards.json`):** `gift_video_gold = 1800s` (30m, 8/day), `gift_video_hearts = 1200s` (20m, 6/day), `gift_video_gems = 5 gems` (3/day), `gift_video_ticket_gold_1h = 1 ticket` (1/day), `gift_daily_free = 300s` (6/day) — **100% unchanged**.
- **Buff Durations & Cap:** `buff_tea = 900s`, `buff_sakura = 900s`, `buff_festival = 600s` each, `max_buff_duration_seconds = 3600s` — **100% unchanged**.
- **Ticket Catalog (`data/shop_catalog.json`):** All gold & heart ticket prices and durations — **100% unchanged**.
- **Offline Progress & D3-v1 Progression (`data/d3_balance_override.json`):** `offline_efficiency = 0.25`, `max_offline_seconds = 28800` (8h), all building/zone/staff costs & unlock requirements — **100% unchanged**.
- **Save Safety:**
  - Players who previously claimed `chest_starter` under D5.4.5 keep all `15` gems (zero clawback) and cannot claim again.
  - Existing active buffs and ticket inventories load verbatim with zero loss.
  - Legacy saves without `shop` / `buffs` keys load cleanly and can claim the `10`-gem Starter Chest once tutorial is completed.

---

## 3. Targeted Verification Results (`tests/test_d547_option_b2.gd`)

Executed in Godot 4.4.1 headless (`EXIT: 0`, **11 / 11 PASS, `fails=0`**):
1. Buy `buff_tea` = `4` gems exact deduction & `+900s` gold buff.
2. Buy `buff_sakura` = `6` gems exact deduction & `+900s` heart buff.
3. Buy `buff_festival` = `8` gems exact deduction & `+600s` gold & heart buff.
4. Insufficient gems rejected cleanly (`3 < 4`, `5 < 6`, `7 < 8`) with `0` deduction and `0` buff mutation.
5. `chest_starter` grants exact `10` gems + `4` tickets (`2× 15m gold`, `1× 1h gold`, `1× 15m heart`).
6. Legacy save loads cleanly and claims `10`-gem Starter Chest.
7. Previously claimed D5.4.5 chest keeps all `15` gems (zero clawback), blocks re-claim, preserves inventory.
8. Existing active buffs (`512.5s` gold, `420.0s` heart) preserved verbatim on reload.
9. `gift_video_gold` verified unchanged at `1800s` (30m) and `8/day`.
10. Ticket prices/durations (`ticket_gold_6h = 70g / 21600s`, `ticket_gold_1h = 15g / 3600s`) and Offline config (`0.25` / `28800s`) verified unchanged.
11. `ShopViewModel.build()` UI data verified consistent (`Tea=4`, `Sakura=6`, `Festival=8`, `Chest='10 đá quý + 4 vé thu hoạch'`).
