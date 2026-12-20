extends Node

## Offline-first local save manager using user:// storage.
## Supports atomic-style writes, backup fallback, and sequential save version migration.

const CURRENT_SAVE_VERSION: int = 4
const BALANCE_VERSION_LEGACY: String = "legacy"
const BALANCE_VERSION_D3: String = "D3-v1"
const DEFAULT_SAVE_DIR: String = "user://saves"
const DEFAULT_SAVE_FILE: String = "user://saves/save_data.json"
const DEFAULT_BACKUP_FILE: String = "user://saves/save_data.bak"
const DEFAULT_TEMP_FILE: String = "user://saves/save_data.tmp"

var save_dir_path: String = DEFAULT_SAVE_DIR
var save_file_path: String = DEFAULT_SAVE_FILE
var backup_file_path: String = DEFAULT_BACKUP_FILE
var temp_file_path: String = DEFAULT_TEMP_FILE

var _data: Dictionary = {}
var _is_loaded: bool = false


func _ready() -> void:
	_ensure_save_directory()


func has_save() -> bool:
	return FileAccess.file_exists(save_file_path) or FileAccess.file_exists(backup_file_path)


func is_loaded() -> bool:
	return _is_loaded


func get_data() -> Dictionary:
	if not _is_loaded:
		_data = create_default_data()
	return _data


func get_section(section_name: String) -> Dictionary:
	var current: Dictionary = get_data()
	if current.has(section_name) and current[section_name] is Dictionary:
		return current[section_name]
	return {}


func set_section(section_name: String, value: Dictionary) -> void:
	var current: Dictionary = get_data()
	current[section_name] = value.duplicate(true)
	_data = current


func create_default_data() -> Dictionary:
	var now_unix: int = int(Time.get_unix_time_from_system())
	var app_version: String = str(ProjectSettings.get_setting("application/config/version", "0.1.0"))
	return {
		"meta": {
			"save_version": CURRENT_SAVE_VERSION,
			"balance_version": BALANCE_VERSION_D3,
			"created_at_unix": now_unix,
			"updated_at_unix": now_unix,
			"app_version": app_version,
		},
		"settings": {
			"audio": {
				"master_volume": 1.0,
				"music_volume": 1.0,
				"bgm_volume": 1.0,
				"ambience_volume": 1.0,
				"sfx_volume": 1.0,
				"ui_volume": 1.0,
				"master_muted": false,
				"music_muted": false,
				"bgm_muted": false,
				"ambience_muted": false,
				"sfx_muted": false,
				"ui_muted": false,
				"sound_toggles": {},
				"quiet_mode_active": false,
				"quiet_mode_backup": {},
			},
			"preferences": {
				"graphics_quality": "HIGH",
				"fps_limit": 60,
				"language": "vi",
				"vibration_enabled": true,
				"reduced_motion": false,
			},
		},
		"state": {
			"economy": _create_default_economy_state(),
			"buildings": {},
			"progression": {"resort_level": 1, "resort_exp": 0, "unlocked_zones": []},
			"offline": {"last_active_unix": 0, "last_save_unix": 0, "claimed_session_ids": []},
			"collection": {},
			"staff": {},
			"quests": {},
			"tutorial": {"step": 0, "skipped": false},
			"buffs": {"gold_remaining_sec": 0.0, "gold_source": "", "heart_remaining_sec": 0.0, "heart_source": ""},
			"attendance": {},
			"shop": {"inventory": {}, "processed_tx_ids": [], "offers": {"starter_chest_claimed": false}},
			"decor": [],
		},
	}


func _create_default_economy_state() -> Dictionary:
	return {
		"initialized": true,
		"balances": {
			"coins": 500,
			"gems": 10,
		},
		"balances_bn": {
			"coins": BigNumber.from_int(500).to_dict(),
			"gems": BigNumber.from_int(10).to_dict(),
		},
		"total_earned_bn": BigNumber.zero().to_dict(),
		"statistics": {
			"total_revenue_coins": 0,
			"revenue_by_service": {},
			"total_guests_served": 0,
			"usage_count_by_service": {},
		},
	}


func load_game() -> Dictionary:
	_ensure_save_directory()

	var loaded_raw: Variant = null
	var loaded_from_backup: bool = false

	if FileAccess.file_exists(save_file_path):
		loaded_raw = _read_json_file(save_file_path)

	if loaded_raw == null and FileAccess.file_exists(backup_file_path):
		push_warning("SaveManager: Primary save unreadable, falling back to backup.")
		loaded_raw = _read_json_file(backup_file_path)
		loaded_from_backup = loaded_raw != null

	if loaded_raw == null or not (loaded_raw is Dictionary):
		_data = create_default_data()
		_is_loaded = true
		save_game(_data)
		EventBus.save_loaded.emit(_data)
		return _data

	var parsed: Dictionary = loaded_raw
	# Distinguish genuine legacy saves (pre-D3 without balance_version) BEFORE filling defaults!
	if not parsed.has("meta") or not (parsed["meta"] is Dictionary):
		parsed["meta"] = {}
	var raw_meta: Dictionary = parsed["meta"] as Dictionary
	if not raw_meta.has("balance_version") or str(raw_meta["balance_version"]).is_empty():
		raw_meta["balance_version"] = BALANCE_VERSION_LEGACY
	var original_version: int = _extract_save_version(parsed)
	var migrated: Dictionary = migrate_save_data(parsed)

	_data = migrated
	_is_loaded = true

	if loaded_from_backup or original_version < CURRENT_SAVE_VERSION:
		save_game(_data)

	EventBus.save_loaded.emit(_data)
	return _data


func get_balance_version_from_data(data: Dictionary) -> String:
	if data.has("meta") and data["meta"] is Dictionary:
		var bv: String = str((data["meta"] as Dictionary).get("balance_version", ""))
		if bv == BALANCE_VERSION_D3 or bv == BALANCE_VERSION_LEGACY:
			return bv
	return BALANCE_VERSION_LEGACY


func get_active_balance_version() -> String:
	return get_balance_version_from_data(_data)


func save_game(data_override: Dictionary = {}) -> bool:
	_ensure_save_directory()

	if not data_override.is_empty():
		_data = data_override.duplicate(true)
	elif _data.is_empty():
		_data = create_default_data()

	_refresh_meta(_data)

	var json_text: String = JSON.stringify(_data, "\t")
	var temp_file: FileAccess = FileAccess.open(temp_file_path, FileAccess.WRITE)
	if temp_file == null:
		push_error("SaveManager: Failed to open temp save file for writing: %s" % temp_file_path)
		EventBus.save_completed.emit(false)
		return false

	temp_file.store_string(json_text)
	temp_file.flush()
	temp_file.close()

	var abs_save: String = ProjectSettings.globalize_path(save_file_path)
	var abs_backup: String = ProjectSettings.globalize_path(backup_file_path)
	var abs_temp: String = ProjectSettings.globalize_path(temp_file_path)

	if FileAccess.file_exists(save_file_path):
		if FileAccess.file_exists(backup_file_path):
			DirAccess.remove_absolute(abs_backup)
		var backup_err: Error = DirAccess.rename_absolute(abs_save, abs_backup)
		if backup_err != OK:
			push_warning("SaveManager: Could not rotate backup file (error %d)." % backup_err)

	var commit_err: Error = DirAccess.rename_absolute(abs_temp, abs_save)
	if commit_err != OK:
		push_error("SaveManager: Failed to commit save file (error %d)." % commit_err)
		EventBus.save_completed.emit(false)
		return false

	_is_loaded = true
	EventBus.save_completed.emit(true)
	return true


func reset_save() -> bool:
	_remove_file_if_exists(save_file_path)
	_remove_file_if_exists(backup_file_path)
	_remove_file_if_exists(temp_file_path)
	_data = create_default_data()
	_is_loaded = true
	return save_game(_data)


func migrate_save_data(raw_data: Dictionary) -> Dictionary:
	var working: Dictionary = raw_data.duplicate(true)
	# Preserve legacy rule-set if an existing save predates balance_version.
	if not working.has("meta") or not (working["meta"] is Dictionary):
		working["meta"] = {}
	var pre_meta: Dictionary = working["meta"] as Dictionary
	if not pre_meta.has("balance_version") or str(pre_meta["balance_version"]).is_empty():
		pre_meta["balance_version"] = BALANCE_VERSION_LEGACY
	var from_version: int = _extract_save_version(working)
	var version: int = from_version

	if version > CURRENT_SAVE_VERSION:
		push_warning(
			"SaveManager: Save version (%d) is newer than supported (%d). Preserving data without downgrade."
			% [version, CURRENT_SAVE_VERSION]
		)
		return working

	while version < CURRENT_SAVE_VERSION:
		working = _migrate_step(working, version)
		version += 1

	working = _ensure_required_structure(working)
	if working["meta"] is Dictionary:
		working["meta"]["save_version"] = CURRENT_SAVE_VERSION

	if from_version < CURRENT_SAVE_VERSION:
		EventBus.save_migrated.emit(from_version, CURRENT_SAVE_VERSION)

	return working


func _migrate_step(data: Dictionary, from_version: int) -> Dictionary:
	var updated: Dictionary = data.duplicate(true)
	match from_version:
		0:
			# Normalize legacy/unversioned payloads into v1 schema.
			updated = _ensure_required_structure(updated)
			updated["meta"]["save_version"] = 1
		1:
			# Migrate v1 -> v2: seed economy state ONLY if missing (never overwrite existing balances).
			updated = _ensure_required_structure(updated)
			if not (updated["state"] is Dictionary):
				updated["state"] = {}
			var st: Dictionary = updated["state"]
			if not st.has("economy") or not (st["economy"] is Dictionary):
				st["economy"] = _create_default_economy_state()
			updated["meta"]["save_version"] = 2
		2:
			# Migrate v2 -> v3: add Phase 3.4-4.0 containers non-destructively (never resets existing progress).
			updated = _ensure_required_structure(updated)
			updated["meta"]["save_version"] = 3
		3:
			# Migrate v3 -> v4: promote integer balances into authoritative BigNumber format non-destructively
			# and auto-complete any stale v3 construction/upgrade timers for instant tycoon progression.
			updated = _ensure_required_structure(updated)
			if updated.has("state") and updated["state"] is Dictionary:
				var st3: Dictionary = updated["state"] as Dictionary
				if st3.has("economy") and st3["economy"] is Dictionary:
					var econ3: Dictionary = st3["economy"] as Dictionary
					var leg_bal: Dictionary = econ3.get("balances", {}) as Dictionary
					if not econ3.has("balances_bn") or not (econ3["balances_bn"] is Dictionary):
						var c_int: int = maxi(0, int(leg_bal.get("coins", 500)))
						var g_int: int = maxi(0, int(leg_bal.get("gems", 10)))
						econ3["balances_bn"] = {
							"coins": BigNumber.from_int(c_int).to_dict(),
							"gems": BigNumber.from_int(g_int).to_dict(),
						}
					if not econ3.has("total_earned_bn"):
						var stats3: Dictionary = econ3.get("statistics", {}) as Dictionary
						econ3["total_earned_bn"] = BigNumber.from_int(maxi(0, int(stats3.get("total_revenue_coins", 0)))).to_dict()
				if st3.has("buildings") and st3["buildings"] is Dictionary:
					var blds3: Dictionary = st3["buildings"] as Dictionary
					for bid: Variant in blds3.keys():
						if blds3[bid] is Dictionary:
							var bd3: Dictionary = blds3[bid] as Dictionary
							var s_str: String = str(bd3.get("state", "ACTIVE")).to_upper()
							if s_str == "CONSTRUCTING" or s_str == "UPGRADING":
								if s_str == "UPGRADING":
									bd3["level"] = maxi(1, int(bd3.get("level", 1))) + 1
								bd3["state"] = "ACTIVE"
								bd3["timer_remaining_sec"] = 0.0
								bd3["timer_total_sec"] = 0.0
			updated["meta"]["save_version"] = 4
		_:
			push_warning("SaveManager: No explicit migration handler for version %d." % from_version)
	return updated


func _ensure_required_structure(data: Dictionary) -> Dictionary:
	var defaults: Dictionary = create_default_data()
	var result: Dictionary = data.duplicate(true)

	for top_key: String in defaults.keys():
		if not result.has(top_key) or typeof(result[top_key]) != typeof(defaults[top_key]):
			result[top_key] = defaults[top_key].duplicate(true)

	# Ensure nested meta keys exist.
	var meta: Dictionary = result["meta"]
	var default_meta: Dictionary = defaults["meta"]
	for meta_key: String in default_meta.keys():
		if not meta.has(meta_key):
			meta[meta_key] = default_meta[meta_key]

	# Ensure nested audio & preferences dictionaries exist while preserving legacy values before defaults.
	var settings: Dictionary = result["settings"]
	var default_settings: Dictionary = defaults["settings"]
	if not settings.has("preferences") or not (settings["preferences"] is Dictionary):
		settings["preferences"] = default_settings["preferences"].duplicate(true)
	var pref_dict: Dictionary = settings["preferences"]

	if not settings.has("audio") or not (settings["audio"] is Dictionary):
		settings["audio"] = default_settings["audio"].duplicate(true)
	var audio_dict: Dictionary = settings["audio"]
	# Migrate legacy keys cleanly before filling any truly missing defaults (never overwrite real saved values with 1.0).
	if not audio_dict.has("music_volume"):
		if audio_dict.has("bgm_volume"):
			audio_dict["music_volume"] = float(audio_dict["bgm_volume"])
		elif pref_dict.has("music_volume"):
			audio_dict["music_volume"] = float(pref_dict["music_volume"])
	if not audio_dict.has("ambience_volume") and pref_dict.has("ambience_volume"):
		audio_dict["ambience_volume"] = float(pref_dict["ambience_volume"])
	if not audio_dict.has("sfx_volume") and pref_dict.has("sfx_volume"):
		audio_dict["sfx_volume"] = float(pref_dict["sfx_volume"])
	if not audio_dict.has("ui_volume"):
		if audio_dict.has("sfx_volume"):
			audio_dict["ui_volume"] = float(audio_dict["sfx_volume"])
		elif pref_dict.has("sfx_volume"):
			audio_dict["ui_volume"] = float(pref_dict["sfx_volume"])
	if not audio_dict.has("master_muted") and pref_dict.has("muted"):
		audio_dict["master_muted"] = bool(pref_dict["muted"])
	if not audio_dict.has("music_muted") and audio_dict.has("bgm_muted"):
		audio_dict["music_muted"] = bool(audio_dict["bgm_muted"])

	var default_audio: Dictionary = default_settings["audio"]
	for audio_key: String in default_audio.keys():
		if not audio_dict.has(audio_key):
			audio_dict[audio_key] = default_audio[audio_key].duplicate(true) if (default_audio[audio_key] is Dictionary) else default_audio[audio_key]

	# Ensure state containers exist without overwriting existing player data.
	var state_dict: Dictionary = result["state"]
	var default_state: Dictionary = defaults["state"]
	for sk: String in default_state.keys():
		if not state_dict.has(sk) or typeof(state_dict[sk]) != typeof(default_state[sk]):
			state_dict[sk] = default_state[sk].duplicate(true)

	return result


func _extract_save_version(data: Dictionary) -> int:
	if data.has("meta") and data["meta"] is Dictionary:
		var meta: Dictionary = data["meta"]
		if meta.has("save_version"):
			return int(meta["save_version"])
	if data.has("save_version"):
		return int(data["save_version"])
	return 0


func _refresh_meta(data: Dictionary) -> void:
	var now_unix: int = int(Time.get_unix_time_from_system())
	var app_version: String = str(ProjectSettings.get_setting("application/config/version", "0.1.0"))
	if not data.has("meta") or not (data["meta"] is Dictionary):
		data["meta"] = {}
	var meta: Dictionary = data["meta"]
	if not meta.has("created_at_unix"):
		meta["created_at_unix"] = now_unix
	meta["save_version"] = CURRENT_SAVE_VERSION
	meta["updated_at_unix"] = now_unix
	meta["app_version"] = app_version


func _read_json_file(path: String) -> Variant:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var text: String = file.get_as_text()
	file.close()
	if text.strip_edges().is_empty():
		return null

	var json := JSON.new()
	var parse_err: Error = json.parse(text)
	if parse_err != OK:
		push_warning("SaveManager: JSON parse error in %s at line %d." % [path, json.get_error_line()])
		return null
	return json.data


func _ensure_save_directory() -> void:
	var abs_dir: String = ProjectSettings.globalize_path(save_dir_path)
	if not DirAccess.dir_exists_absolute(abs_dir):
		var err: Error = DirAccess.make_dir_recursive_absolute(abs_dir)
		if err != OK:
			push_error("SaveManager: Failed to create save directory %s (error %d)." % [save_dir_path, err])


func _remove_file_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
