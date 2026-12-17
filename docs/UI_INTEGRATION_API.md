# Yumori — UI Integration API Contract (Phase 4.0)

Future official UI screens should consume read-only view-models from `UIIntegrationAPI` (`res://scripts/systems/ui_integration_api.gd`), subscribe to manager signals (zero per-frame polling), and invoke manager command methods directly.

## 1. View-Model Getters (`UIIntegrationAPI`)

| Screen / Panel | Static Getter | Key Fields Returned |
| --- | --- | --- |
| **Main HUD** | `UIIntegrationAPI.get_hud_view_model(root)` | `coins`, `gems`, `session_revenue`, `current_guests`, `resort_level`, `resort_exp`, `resort_exp_required`, `has_offline_rewards` |
| **Building Details** | `UIIntegrationAPI.get_building_details(root, building_id)` | `building_id`, `display_name`, `description`, `state`, `level`, `max_level`, `capacity`, `max_physical_capacity`, `effective_revenue`, `effective_duration`, `upgrade_cost`, `can_upgrade`, `can_construct`, `timer_remaining_sec`, `staff_id` |
| **Building List** | `UIIntegrationAPI.get_all_buildings_view_model(root)` | Array of building detail dicts |
| **Staff Management** | `UIIntegrationAPI.get_staff_view_model(root)` | Array of `{staff_id, display_name, assigned_building, level, exp, exp_required, upgrade_cost, revenue_bonus, speed_bonus, portrait_asset_ref}` |
| **Animal Collection** | `UIIntegrationAPI.get_collection_view_model(root)` | `discovered`, `total`, `entries[]` (`discovered`, `first_visit_timestamp`, `total_visits`, `completed_services`, `favorite_services`, `reward_claimed`, `portrait_asset_id`) |
| **Quests & Achievements** | `UIIntegrationAPI.get_quests_view_model(root)` | `day_key`, `daily[]`, `progression[]`, `achievements[]` (`id`, `title`, `progress`, `target`, `completed`, `claimed`, `reward_coins`, `reward_gems`) |
| **Resort Profile** | `UIIntegrationAPI.get_resort_profile_view_model(root)` | `resort_level`, `resort_exp`, `exp_required`, `fame_score`, `zones_unlocked`, `zones_total`, `buildings_active`, `total_building_levels`, `total_revenue_coins`, `total_guests_served`, `overall_utilization` |
| **Zone Unlock** | `UIIntegrationAPI.get_zones_view_model(root)` | Array of `{zone_id, display_name, unlock_resort_level, unlock_cost_coins, required_guests_served, required_buildings, unlocked, can_unlock}` |
| **Offline Rewards** | `UIIntegrationAPI.get_offline_summary_view_model(root)` | `eligible`, `clamped_elapsed_sec`, `capped`, `estimated_coins`, `doubled_coins`, `buildings_completed[]`, `claimed` |
| **Settings** | `UIIntegrationAPI.get_settings_view_model(root)` | `music_volume`, `sfx_volume`, `graphics_quality`, `fps_limit`, `language`, `vibration_enabled`, `reduced_motion` |
| **Tutorial** | `UIIntegrationAPI.get_tutorial_view_model(root)` | `step`, `step_name`, `completed`, `skipped` |

## 2. Signals to Subscribe (Event-Driven UI Updates)

- `EconomyManager`: `currency_changed(currency, new_balance, delta, reason)`, `service_revenue_earned(service_id, amount, visit_id, world_pos)`, `statistics_changed()`
- `BuildingManager`: `building_state_changed(building_id, new_state)`, `building_constructed(building_id)`, `building_upgraded(building_id, new_level, artwork_milestone)`
- `ResortProgressionManager`: `resort_exp_changed(current_exp, required_exp, delta)`, `resort_level_up(new_level)`, `zone_unlocked(zone_id)`
- `OfflineProgressManager`: `offline_summary_ready(summary)`, `offline_rewards_claimed(coins_earned, doubled, session_tx_id)`
- `AnimalCollectionManager`: `animal_discovered(species_id, display_name, rarity)`, `collection_reward_claimed(species_id, coins, gems)`, `collection_updated()`
- `QuestManager`: `quest_progress_updated(category, quest_id, progress, target)`, `quest_completed(category, quest_id)`, `quest_reward_claimed(category, quest_id, coins, gems)`, `daily_quests_refreshed(day_key)`
- `StaffManager`: `staff_exp_changed(staff_id, current_exp, required_exp)`, `staff_leveled_up(staff_id, new_level)`
- `SettingsManager`: `settings_changed(key, value)`
- `TutorialManager`: `tutorial_step_changed(step, step_name)`, `tutorial_finished(skipped)`

## 3. Command Methods

- `BuildingManager.unlock_building(id)`, `start_construction(id)`, `start_upgrade(id)`
- `ResortProgressionManager.unlock_zone(zone_id)`
- `OfflineProgressManager.claim_offline_rewards(double_via_ad: bool = false)`
- `AnimalCollectionManager.claim_discovery_reward(species_id)`
- `QuestManager.claim_reward(category, quest_id)`
- `StaffManager.upgrade_staff(staff_id)`
- `SettingsManager.set_music_volume()`, `set_sfx_volume()`, `set_graphics_quality()`, `set_fps_limit()`, `set_language()`, `set_vibration_enabled()`, `set_reduced_motion()`
- `TutorialManager.advance_step()`, `skip_tutorial()`

## 4. Artwork & UI Assets Needed for Next Phase (UI Production)

- Hand-painted Japanese cozy wooden/washi-paper 9-slice frames (`NinePatchRect`), parchment modal backgrounds, and warm gold/coral buttons.
- Currency icons (hand-painted Coin, Gem, Resort Star/Fame badge, Guest silhouette).
- Navigation bar icons (Buildings, Staff, Encyclopedia/Collection, Quests, Zones/Map, Settings).
- Building upgrade milestone artwork variants (`Lv.5 / 10 / 15 / 20`) if visual evolution is desired in Master World.
- Offline welcome-back banner illustration & Rewarded Ad button icon (when AdMob phase begins).
- Tutorial speech bubble & pointer hand icon.
