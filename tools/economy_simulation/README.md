# Yumori D5.4.6 Economy Simulation Tool

Standalone headless Godot 4.4.1 simulator that executes directly against Yumori's real runtime managers (`EconomyManager`, `BuildingManager`, `StaffManager`, `ResortProgressionManager`, `OfflineProgressManager`, `AnimalCollectionManager`, `QuestManager`, `ShopManager`, `BuffManager`, `TutorialManager`, `RewardedAdsManager`, `BigNumber`) and live `res://data/*.json` configs without rendering the 3D world or touching user saves.

## How to Run

From the repository root (`D:/Project/yumori`):

```powershell
& "C:\Users\duong\Desktop\Godot.exe" --headless --path "D:\Project\yumori" --script "res://tools/economy_simulation/run_economy_sim.gd"
```

## Outputs

Writes fresh audit artifacts to `docs/balance/D5.4.6/`:
- `simulation_results.csv` — median & [min..max] metrics at 5m, 15m, 30m, 60m active gameplay + Days 1, 3, 7, 14, 30 across Profiles A–F and gem-spending strategies.
- `progression_milestones.csv` — median active minutes & day to unlock every building and zone.
- `income_breakdown.csv` — non-overlapping Day 1 / Day 7 / Day 30 coin source attribution (% of total coins).

## Packaging Safety

`tools/*` and `docs/*` are excluded in `export_presets.cfg`, so neither the simulator nor its reports are ever packaged into Android APKs.
