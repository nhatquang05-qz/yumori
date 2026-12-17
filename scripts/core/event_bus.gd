extends Node

## Centralized event bus for decoupled cross-system communication.
## Only foundation-level lifecycle and infrastructure signals belong here.

signal app_initialized
signal app_paused(is_paused: bool)
signal app_focus_changed(has_focus: bool)

signal scene_change_requested(scene_path: String)
signal scene_changed(scene_path: String)

signal save_completed(success: bool)
signal save_loaded(data: Dictionary)
signal save_migrated(from_version: int, to_version: int)

signal audio_settings_changed(bus_name: String, volume_linear: float, muted: bool)

signal world_tapped(world_position: Vector2)
signal building_slot_selected(slot_id: String)
signal environment_time_phase_changed(phase_name: String)

signal animal_spawned(instance_id: String, species_id: String)
signal animal_despawned(instance_id: String, species_id: String)
signal animal_interacted(instance_id: String, species_id: String, state: String)
signal animal_state_changed(instance_id: String, new_state: String)
signal animal_ai_state_changed(instance_id: String, new_ai_state: String)
