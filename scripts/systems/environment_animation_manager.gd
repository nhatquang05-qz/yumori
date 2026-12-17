class_name EnvironmentAnimationManager
extends Node

## Top-level coordinator for continuous environmental animations across the Dynamic World.
## Connects GraphicsQualityManager, WindManager, WaterManager, LightingManager,
## EnvironmentManager, and registered continuous AnimationPlayer / particle tracks.

var _quality_manager: GraphicsQualityManager = null
var _wind_manager: WindManager = null
var _water_manager: WaterManager = null
var _lighting_manager: LightingManager = null
var _env_manager: EnvironmentManager = null
var _animation_players: Dictionary = {}


func setup(
	quality_manager: GraphicsQualityManager,
	wind_manager: WindManager,
	water_manager: WaterManager,
	lighting_manager: LightingManager,
	env_manager: EnvironmentManager
) -> void:
	_quality_manager = quality_manager
	_wind_manager = wind_manager
	_water_manager = water_manager
	_lighting_manager = lighting_manager
	_env_manager = env_manager

	if _quality_manager != null and not _quality_manager.quality_profile_changed.is_connected(_on_quality_profile_changed):
		_quality_manager.quality_profile_changed.connect(_on_quality_profile_changed)
		_on_quality_profile_changed(_quality_manager.get_profile())


func register_animation_player(track_id: String, player: AnimationPlayer) -> void:
	if track_id.is_empty() or player == null:
		return
	_animation_players[track_id] = player


func unregister_animation_player(track_id: String) -> void:
	_animation_players.erase(track_id)


func set_all_paused(paused: bool) -> void:
	for player: AnimationPlayer in _animation_players.values():
		if is_instance_valid(player):
			player.active = not paused
	if _env_manager != null:
		_env_manager.effects_enabled = not paused


func _on_quality_profile_changed(profile: Dictionary) -> void:
	if _wind_manager != null:
		_wind_manager.apply_quality_profile(profile)
	if _water_manager != null:
		_water_manager.apply_quality_profile(profile)
	if _lighting_manager != null:
		_lighting_manager.apply_quality_profile(profile)
	if _quality_manager != null and _env_manager != null:
		_quality_manager.apply_to_environment_manager(_env_manager)
