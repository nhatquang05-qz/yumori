# Yumori D5.5.3 — Sổ dấu suối nóng (30-Day Attendance) Balance & Simulation Report

## 1. Cycle Totals (per 30 claims, from `data/attendance_rewards.json`)
- **Unbuffed Base Coins:** `3,600s` (paid directly via `EconomyManager.get_income_per_second_bn()`; no gold buff, no offline efficiency)
- **Fixed Hearts:** `250` (never emits `service_hearts_earned`, never affects rolling heart rate, guests served, EXP, or quests)
- **Fixed Gems:** `10` (`+1` on Days 3, 10, 17, 24; `+1` on Day 29? No: `+1` on 5 days + `+5` in Day 30 Chest = `10` total)
- **Tickets:** `5` (`ticket_gold_15m` Day 7, `ticket_heart_15m` Day 14, `ticket_gold_1h` Day 21, `ticket_heart_1h` Day 28, `ticket_gold_3h` Day 30 Chest)

## 2. Quick OFF vs ON Simulation (5 seeds `101..505`, 30 days, live D3-v1 + EXP1 + Shop B2 + Mastery ON)

Source: `docs/balance/D5.5.3/attendance_sim_comparison.csv`

| Profile | Mode | Day 30 Hearts Earned (med) | Day 30 Hearts Surplus (med) | Day 30 Gems Earned (med) | Day 30 Gems Bal (med) | Day 30 Tickets Rem | Day 30 Mastery Ranks | First Rank 1 Day | All-18 Buildings Day |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `B_REGULAR_FREE` | `ATTENDANCE_OFF` | 63,508 | 889 | 266 | 1 | 0 | 10 | 26 | 22 |
| `B_REGULAR_FREE` | `ATTENDANCE_ON` | 69,260 (+9.1%) | 660 | 276 (+10) | 2 | 0 | 14 (+4) | 26 | 22 |
| `D_ACTIVE_ADS` | `ATTENDANCE_OFF` | 210,512 | 5,912 | 716 | 1 | 0 | 33 | 9 | 22 |
| `D_ACTIVE_ADS` | `ATTENDANCE_ON` | 216,851 (+3.0%) | 11,778 | 726 (+10) | 1 | 0 | 33 | 9 | 22 |

## 3. Conclusion
- **Zero disruption to EXP1 & Mastery milestones:** `All-18 Buildings Day` stays at Day 22 for both profiles, and `First Mastery Rank 1 Day` stays at Day 26 (`B_REGULAR_FREE`) and Day 9 (`D_ACTIVE_ADS`).
- **Gentle retention lift for free players:** `B_REGULAR_FREE` gains `+9.1%` hearts and `+10` gems over 30 consecutive logins (`+4` extra mastery ranks by Day 30) without breaking the economy or requiring tuning changes.
- **No ad cannibalization:** `D_ACTIVE_ADS` impact is `+3.0%` hearts and `+1.4%` gems, preserving the full value of rewarded ads and Shop B2 pricing.
