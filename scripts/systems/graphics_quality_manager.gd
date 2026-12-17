class_name GraphicsQualityManager
extends Node

## Centralized Android-first graphics & performance quality manager.
## Coordinates FPS caps, shader toggles, DirectionalLight2D/LightOccluder2D shadows,
## and particle budgets across all Dynamic World managers.

signal quality_profile_changed(profile: Dictionary)

enum QualityTier {
	LOW,
	MEDIUM,
	HIGH,
}

enum TargetFPS {
	FPS_60 = 60,
	POWER_SAVER_30 = 30,
}

@export var quality_tier: QualityTier = QualityTier.HIGH:
	set(value):
		quality_tier = value
		_apply_and_emit()

@export var target_fps: TargetFPS = TargetFPS.FPS_60:
	set(value):
		target_fps = value
		Engine.max_fps = int(target_fps)
		_apply_and_emit()

const PROFILES: Dictionary = {
	QualityTier.LOW: {
		"tier_name": "low",
		"wind_enabled": false,
		"water_shader_enabled": true,
		"directional_shadows": false,
		"occluders_enabled": false,
		"max_point_lights": 4,
		"particle_scale": 0.5,
	},
	QualityTier.MEDIUM: {
		"tier_name": "medium",
		"wind_enabled": true,
		"water_shader_enabled": true,
		"directional_shadows": false,
		"occluders_enabled": true,
		"max_point_lights": 8,
		"particle_scale": 0.8,
	},
	QualityTier.HIGH: {
		"tier_name": "high",
		"wind_enabled": true,
		"water_shader_enabled": true,
		"directional_shadows": true,
		"occluders_enabled": true,
		"max_point_lights": 16,
		"particle_scale": 1.0,
	},
}


func _ready() -> void:
	Engine.max_fps = int(target_fps)


func get_profile() -> Dictionary:
	var base: Dictionary = (PROFILES.get(quality_tier, PROFILES[QualityTier.HIGH]) as Dictionary).duplicate(true)
	base["target_fps"] = int(target_fps)
	return base


func apply_to_environment_manager(env_mgr: EnvironmentManager) -> void:
	if env_mgr == null:
		return
	match quality_tier:
		QualityTier.LOW:
			env_mgr.graphics_quality = EnvironmentManager.GraphicsQuality.LOW
		QualityTier.MEDIUM:
			env_mgr.graphics_quality = EnvironmentManager.GraphicsQuality.MEDIUM
		_:
			env_mgr.graphics_quality = EnvironmentManager.GraphicsQuality.HIGH

	env_mgr.performance_mode = (
		EnvironmentManager.PerformanceMode.POWER_SAVER_30
		if target_fps == TargetFPS.POWER_SAVER_30
		else EnvironmentManager.PerformanceMode.FPS_60
	)


func _apply_and_emit() -> void:
	quality_profile_changed.emit(get_profile())
