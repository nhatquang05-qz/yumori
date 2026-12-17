# Yumori — Core Gameplay Systems (Phase 3.3 → Phase 4.0)

All core gameplay systems are implemented as modular, event-driven, data-driven autoload managers in `res://scripts/managers/` backed by JSON configs in `res://data/`. They layer cleanly onto **Master World (`scenes/master_world/master_onsen_world.tscn`)** and **Living Artwork 2.5D** without duplicating systems or altering artwork/animations/collision/navigation.

## Autoload Architecture & Dependency Order

| Autoload | Script | Config / Data | Responsibility |
| --- | --- | --- | --- |
| `EventBus` | `scripts/core/event_bus.gd` | — | Foundation lifecycle & cross-system signals |
| `SaveManager` | `scripts/managers/save_manager.gd` | `user://saves/save_data.json` | Atomic `.tmp/.bak` local save, `v0/v1/v2 → v3` migration |
| `EconomyManager` | `scripts/managers/economy_manager.gd` | `data/economy_config.json` | Coins & Gems, non-negative guard, `tx_id` deduplication, bounded history, `ResortStatistics` |
| `BuildingManager` | `scripts/managers/building_manager.gd` | `data/buildings.json` | Building states (`LOCKED/AVAILABLE/CONSTRUCTING/ACTIVE/UPGRADING`), Lv.1–20 upgrades, milestones `1/5/10/15/20`, physical capacity caps |
| `ResortProgressionManager` | `scripts/managers/resort_progression_manager.gd` | `data/zones.json` | Resort Level `1..50`, EXP, Fame, 9-Zone Unlock System |
| `OfflineProgressManager` | `scripts/managers/offline_progress_manager.gd` | `data/game_balance.json` | 8h-capped / 60%-efficiency offline earnings, offline build/upgrade timers, clock-rollback guard, atomic claim + future 2x Rewarded Ad hook |
| `AnimalCollectionManager` | `scripts/managers/animal_collection_manager.gd` | `data/animals.json` | 20-species discovery tracking, visit/service counters, one-time discovery rewards, rarity-gated weighted spawning |
| `QuestManager` | `scripts/managers/quest_manager.gd` | `data/quests.json` | 3 unlocked-only Daily Quests (UTC day-key reset), Progression Quests, Long-Term Achievements, one-time reward claims |
| `StaffManager` | `scripts/managers/staff_manager.gd` | `data/staff.json` | 7 existing cozy staff (Bear, Cat, Shiba, Rabbit, Panda, Tanuki, Otter), service EXP, level-up speed/revenue bonuses (no salaries/fatigue/firing/gacha) |
| `SettingsManager` | `scripts/managers/settings_manager.gd` | Save `settings.preferences` | Music/SFX volume, graphics quality, 30/60 FPS cap, language, vibration, reduced motion |
| `TutorialManager` | `scripts/managers/tutorial_manager.gd` | Save `state.tutorial` | 8-step state machine with skip & persistence |
| `GameManager` | `scripts/managers/game_manager.gd` | — | Coordinates ordered startup load, offline evaluation, pause/background/quit atomic saves |

## Service Lifecycle & Event Flow

```text
GuestSpawner3D (weighted by AnimalCollectionManager)
  └─> Guest arrives -> AnimalCollectionManager.record_animal_visit() -> QuestManager / ResortProgressionManager
        └─> MasterResortDirector3D: AVAILABLE -> RESERVED -> SERVING -> COMPLETED -> AVAILABLE
              ├─ AI timer synced via AnimalBehaviorController3D.sync_service_duration()
              ├─ On CANCELLED / early leave -> 0 Coins, station released cleanly
              └─ On COMPLETED -> EconomyManager.record_service_completed() (unique tx_id)
                    ├─ Coins += base * building_mult * staff_bonus
                    ├─ ResortStatistics updated
                    ├─ ResortProgressionManager.grant_event_exp("service_completed")
                    ├─ StaffManager.record_service_completed()
                    ├─ QuestManager.notify_event("service_completed" & "coins_earned")
                    ├─ MasterOnsenWorld HUD updated via signal + floating "+Coins" Label3D
                    └─ EconomyManager marks dirty (debounced 15s autosave, never per-frame)
```

## Zone Locking Rules

- All 9 Master Map zones are defined in `data/zones.json`.
- Locked zones remain visually visible in `master_onsen_world.tscn` while `MasterOnsenWorld._sync_interest_point_locks()` sets `enabled = false` on their service/scenic `InterestPoint3D` nodes so AI never routes to locked services and locked zones produce `0` active/offline revenue.
- Navigation across active zones and bridges is never broken.
- Legacy saves with player-owned active buildings in a zone automatically keep that zone unlocked.
