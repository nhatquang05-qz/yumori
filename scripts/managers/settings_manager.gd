extends Node

## Settings Foundation Manager (Phase 4.0).
## Persists and applies Music/SFX volume, Graphics Quality, FPS limit (30/60),
## Language, Vibration, and Reduced Motion without requiring final UI yet.

signal settings_changed(key: String, value: Variant)

const VALID_QUALITIES: Array[String] = ["LOW", "MEDIUM", "HIGH"]
const VALID_FPS: Array[int] = [30, 60]
const VALID_LANGUAGES: Array[String] = ["en", "vi", "ja"]

var music_volume: float = 1.0
var sfx_volume: float = 1.0
var ambience_volume: float = 1.0
var muted: bool = false
var graphics_quality: String = "HIGH"
var fps_limit: int = 60
var language: String = "en"
var vibration_enabled: bool = true
var reduced_motion: bool = false


func set_music_volume(val: float) -> void:
	music_volume = clampf(val, 0.0, 1.0)
	var am: Node = _get_autoload("AudioManager")
	if am != null and am.has_method("set_bus_volume"):
		am.call("set_bus_volume", "Music", music_volume)
	settings_changed.emit("music_volume", music_volume)


func set_sfx_volume(val: float) -> void:
	sfx_volume = clampf(val, 0.0, 1.0)
	var am: Node = _get_autoload("AudioManager")
	if am != null and am.has_method("set_bus_volume"):
		am.call("set_bus_volume", "SFX", sfx_volume)
		am.call("set_bus_volume", "UI", sfx_volume)
	settings_changed.emit("sfx_volume", sfx_volume)


func set_ambience_volume(val: float) -> void:
	ambience_volume = clampf(val, 0.0, 1.0)
	var am: Node = _get_autoload("AudioManager")
	if am != null and am.has_method("set_bus_volume"):
		am.call("set_bus_volume", "Ambience", ambience_volume)
	settings_changed.emit("ambience_volume", ambience_volume)


func set_muted(is_muted: bool) -> void:
	muted = is_muted
	var am: Node = _get_autoload("AudioManager")
	if am != null and am.has_method("set_bus_muted"):
		am.call("set_bus_muted", "Master", muted)
	settings_changed.emit("muted", muted)


func set_graphics_quality(quality: String) -> void:
	var q: String = quality.to_upper()
	if not VALID_QUALITIES.has(q):
		return
	graphics_quality = q
	settings_changed.emit("graphics_quality", graphics_quality)


func set_fps_limit(limit: int) -> void:
	fps_limit = 30 if limit <= 30 else 60
	Engine.max_fps = fps_limit
	settings_changed.emit("fps_limit", fps_limit)


func set_language(lang: String) -> void:
	var l: String = lang.to_lower()
	if not VALID_LANGUAGES.has(l):
		return
	language = l
	settings_changed.emit("language", language)


func set_vibration_enabled(enabled: bool) -> void:
	vibration_enabled = enabled
	settings_changed.emit("vibration_enabled", vibration_enabled)


func set_reduced_motion(enabled: bool) -> void:
	reduced_motion = enabled
	settings_changed.emit("reduced_motion", reduced_motion)


func export_settings() -> Dictionary:
	return {
		"music_volume": music_volume,
		"sfx_volume": sfx_volume,
		"ambience_volume": ambience_volume,
		"muted": muted,
		"graphics_quality": graphics_quality,
		"fps_limit": fps_limit,
		"language": language,
		"vibration_enabled": vibration_enabled,
		"reduced_motion": reduced_motion,
	}


func apply_settings(data: Dictionary) -> void:
	if data.is_empty():
		return
	set_music_volume(float(data.get("music_volume", 1.0)))
	set_sfx_volume(float(data.get("sfx_volume", 1.0)))
	set_ambience_volume(float(data.get("ambience_volume", 1.0)))
	set_muted(bool(data.get("muted", false)))
	set_graphics_quality(str(data.get("graphics_quality", "HIGH")))
	set_fps_limit(int(data.get("fps_limit", 60)))
	set_language(str(data.get("language", "en")))
	set_vibration_enabled(bool(data.get("vibration_enabled", true)))
	set_reduced_motion(bool(data.get("reduced_motion", false)))


func _get_autoload(name_str: String) -> Node:
	if get_tree() == null:
		return null
	return get_tree().get_root().get_node_or_null(name_str)
