extends Node

## Settings Foundation Manager (Phase 4.0).
## Persists and applies Music/SFX volume, Graphics Quality, FPS limit (30/60),
## Language, Vibration, and Reduced Motion without requiring final UI yet.

signal settings_changed(key: String, value: Variant)

const VALID_QUALITIES: Array[String] = ["LOW", "MEDIUM", "HIGH"]
const VALID_FPS: Array[int] = [30, 60]
const VALID_LANGUAGES: Array[String] = ["en", "vi", "ja"]

var master_volume: float = 1.0
var music_volume: float = 1.0
var ambience_volume: float = 1.0
var sfx_volume: float = 1.0
var ui_volume: float = 1.0
var muted: bool = false
var graphics_quality: String = "HIGH"
var fps_limit: int = 60
var language: String = "en"
var vibration_enabled: bool = true
var reduced_motion: bool = false


func set_master_volume(val: float) -> void:
	master_volume = clampf(val, 0.0, 1.0)
	var am: Node = _get_autoload("AudioManager")
	if am != null and am.has_method("set_bus_volume"):
		am.call("set_bus_volume", "Master", master_volume)
	settings_changed.emit("master_volume", master_volume)


func set_music_volume(val: float) -> void:
	music_volume = clampf(val, 0.0, 1.0)
	var am: Node = _get_autoload("AudioManager")
	if am != null and am.has_method("set_bus_volume"):
		am.call("set_bus_volume", "Music", music_volume)
	settings_changed.emit("music_volume", music_volume)


func set_ambience_volume(val: float) -> void:
	ambience_volume = clampf(val, 0.0, 1.0)
	var am: Node = _get_autoload("AudioManager")
	if am != null and am.has_method("set_bus_volume"):
		am.call("set_bus_volume", "Ambience", ambience_volume)
	settings_changed.emit("ambience_volume", ambience_volume)


func set_sfx_volume(val: float) -> void:
	sfx_volume = clampf(val, 0.0, 1.0)
	var am: Node = _get_autoload("AudioManager")
	if am != null and am.has_method("set_bus_volume"):
		am.call("set_bus_volume", "SFX", sfx_volume)
	settings_changed.emit("sfx_volume", sfx_volume)


func set_ui_volume(val: float) -> void:
	ui_volume = clampf(val, 0.0, 1.0)
	var am: Node = _get_autoload("AudioManager")
	if am != null and am.has_method("set_bus_volume"):
		am.call("set_bus_volume", "UI", ui_volume)
	settings_changed.emit("ui_volume", ui_volume)


func preview_bus_volume(key: String, val: float) -> void:
	## Live-updates the audio bus without emitting settings_changed or writing disk (zero slider drag jitter).
	var clamped: float = clampf(val, 0.0, 1.0)
	var am: Node = _get_autoload("AudioManager")
	match key:
		"master_volume":
			master_volume = clamped
			if am != null and am.has_method("set_bus_volume"):
				am.call("set_bus_volume", "Master", clamped)
		"music_volume":
			music_volume = clamped
			if am != null and am.has_method("set_bus_volume"):
				am.call("set_bus_volume", "Music", clamped)
		"ambience_volume":
			ambience_volume = clamped
			if am != null and am.has_method("set_bus_volume"):
				am.call("set_bus_volume", "Ambience", clamped)
		"sfx_volume":
			sfx_volume = clamped
			if am != null and am.has_method("set_bus_volume"):
				am.call("set_bus_volume", "SFX", clamped)
		"ui_volume":
			ui_volume = clamped
			if am != null and am.has_method("set_bus_volume"):
				am.call("set_bus_volume", "UI", clamped)


func commit_bus_volume(key: String, val: float) -> void:
	preview_bus_volume(key, val)
	var gm: Node = _get_autoload("GameManager")
	if gm != null and gm.has_method("save_current_state"):
		gm.call("save_current_state")
	settings_changed.emit(key, get(key))


func set_muted(is_muted: bool) -> void:
	muted = is_muted
	var am: Node = _get_autoload("AudioManager")
	if am != null and am.has_method("set_bus_muted"):
		am.call("set_bus_muted", "Master", muted)
	var gm: Node = _get_autoload("GameManager")
	if gm != null and gm.has_method("save_current_state"):
		gm.call("save_current_state")
	settings_changed.emit("muted", muted)


func set_sound_toggle(toggle_key: String, enabled: bool) -> void:
	var am: Node = _get_autoload("AudioManager")
	if am != null and am.has_method("set_sound_toggle"):
		am.call("set_sound_toggle", toggle_key, enabled)
	var gm: Node = _get_autoload("GameManager")
	if gm != null and gm.has_method("save_current_state"):
		gm.call("save_current_state")
	settings_changed.emit("sound_toggle:" + toggle_key, enabled)


func toggle_quiet_mode() -> void:
	var am: Node = _get_autoload("AudioManager")
	if am != null and am.has_method("toggle_quiet_mode"):
		am.call("toggle_quiet_mode")
	var gm: Node = _get_autoload("GameManager")
	if gm != null and gm.has_method("save_current_state"):
		gm.call("save_current_state")
	var active: bool = bool(am.call("is_quiet_mode_active")) if (am != null and am.has_method("is_quiet_mode_active")) else false
	settings_changed.emit("quiet_mode", active)


func sync_from_audio_manager() -> void:
	var am: Node = _get_autoload("AudioManager")
	if am == null:
		return
	if am.has_method("get_bus_volume"):
		master_volume = float(am.call("get_bus_volume", "Master"))
		music_volume = float(am.call("get_bus_volume", "Music"))
		ambience_volume = float(am.call("get_bus_volume", "Ambience"))
		sfx_volume = float(am.call("get_bus_volume", "SFX"))
		ui_volume = float(am.call("get_bus_volume", "UI"))
	if am.has_method("is_bus_muted"):
		muted = bool(am.call("is_bus_muted", "Master"))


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


func export_preferences_only() -> Dictionary:
	return {
		"graphics_quality": graphics_quality,
		"fps_limit": fps_limit,
		"language": language,
		"vibration_enabled": vibration_enabled,
		"reduced_motion": reduced_motion,
	}


func export_settings() -> Dictionary:
	var am: Node = _get_autoload("AudioManager")
	var toggles: Dictionary = am.call("get_sound_toggles_copy") if (am != null and am.has_method("get_sound_toggles_copy")) else {}
	var q_active: bool = bool(am.call("is_quiet_mode_active")) if (am != null and am.has_method("is_quiet_mode_active")) else false
	var q_display: bool = bool(am.call("is_quiet_display_active")) if (am != null and am.has_method("is_quiet_display_active")) else false
	return {
		"master_volume": master_volume,
		"music_volume": music_volume,
		"ambience_volume": ambience_volume,
		"sfx_volume": sfx_volume,
		"ui_volume": ui_volume,
		"muted": muted,
		"sound_toggles": toggles,
		"quiet_mode_active": q_active,
		"quiet_display_active": q_display,
		"graphics_quality": graphics_quality,
		"fps_limit": fps_limit,
		"language": language,
		"vibration_enabled": vibration_enabled,
		"reduced_motion": reduced_motion,
	}


func apply_non_audio_preferences(data: Dictionary) -> void:
	if data.is_empty():
		return
	if data.has("graphics_quality"):
		set_graphics_quality(str(data["graphics_quality"]))
	if data.has("fps_limit"):
		set_fps_limit(int(data["fps_limit"]))
	if data.has("language"):
		set_language(str(data["language"]))
	if data.has("vibration_enabled"):
		set_vibration_enabled(bool(data["vibration_enabled"]))
	if data.has("reduced_motion"):
		set_reduced_motion(bool(data["reduced_motion"]))


func apply_settings(data: Dictionary) -> void:
	if data.is_empty():
		return
	if data.has("master_volume"):
		set_master_volume(float(data["master_volume"]))
	if data.has("music_volume"):
		set_music_volume(float(data["music_volume"]))
	elif data.has("bgm_volume"):
		set_music_volume(float(data["bgm_volume"]))
	if data.has("ambience_volume"):
		set_ambience_volume(float(data["ambience_volume"]))
	if data.has("sfx_volume"):
		set_sfx_volume(float(data["sfx_volume"]))
	if data.has("ui_volume"):
		set_ui_volume(float(data["ui_volume"]))
	elif data.has("sfx_volume"):
		set_ui_volume(float(data["sfx_volume"]))
	if data.has("muted"):
		set_muted(bool(data["muted"]))
	elif data.has("master_muted"):
		set_muted(bool(data["master_muted"]))
	apply_non_audio_preferences(data)


func _get_autoload(name_str: String) -> Node:
	if get_tree() == null:
		return null
	return get_tree().get_root().get_node_or_null(name_str)
