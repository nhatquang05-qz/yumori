extends Node

## Phase 4.4 Production Audio Manager for Yumori.
## - 5 Audio Buses: Master, Music, Ambience, SFX, UI (with backward-compatible "BGM" alias -> "Music")
## - Dual-deck seamless looping Background Music (day / night / menu) with smooth crossfade
## - Never restarts music when UI modals open/close
## - Event-driven UI & Gameplay SFX via fixed player pools (zero runtime allocation spikes)
## - Supports .ogg and .wav via data/audio_catalog.json
## - Silent-safe fallback: missing audio files never spam warnings or crash; zero placeholder beeps
## - Automatically pauses audio when app goes to background and resumes on foreground

signal shutdown_started
signal music_state_changed(state_name: String)
signal sfx_triggered(event_id: String, stream_loaded: bool)
signal sound_toggle_changed(toggle_key: String, enabled: bool)
signal quiet_mode_changed(active: bool)

const BUS_MASTER: String = "Master"
const BUS_MUSIC: String = "Music"
const BUS_BGM: String = "Music" # Legacy alias preserved for Phase 1.1 compatibility
const BUS_AMBIENCE: String = "Ambience"
const BUS_SFX: String = "SFX"
const BUS_UI: String = "UI"
const AUDIO_CATALOG_PATH: String = "res://data/audio_catalog.json"
const SFX_POOL_SIZE: int = 8
const UI_POOL_SIZE: int = 4
const REWARD_COALESCE_MS: int = 600
const QUIET_MODE_KEYS: PackedStringArray = ["coins", "hearts", "footsteps", "hold_upgrade"]

const SOUND_TOGGLE_DEFS: Array[Dictionary] = [
	{"key": "coins",         "group": "Thưởng",                  "label": "Nhận xu",             "ids": ["sfx_coins"]},
	{"key": "hearts",        "group": "Thưởng",                  "label": "Nhận tim",            "ids": ["sfx_hearts_earn"]},
	{"key": "zone_quest",    "group": "Thưởng",                  "label": "Mở khu và nhiệm vụ",  "ids": ["sfx_zone_unlock", "sfx_quest_complete"]},
	{"key": "discover",      "group": "Thưởng",                  "label": "Gặp thú mới",         "ids": ["sfx_animal_discover"]},
	{"key": "footsteps",     "group": "Hoạt động",               "label": "Bước chân",           "ids": ["step_wood_01", "step_wood_02", "step_wood_03", "step_stone_01", "step_stone_02", "step_stone_03", "step_grass_01", "step_grass_02", "step_grass_03"]},
	{"key": "tea_pour",      "group": "Hoạt động",               "label": "Rót trà",             "ids": ["sfx_tea_pour"]},
	{"key": "bath_splash",   "group": "Hoạt động",               "label": "Vào hồ",              "ids": ["sfx_bath_splash"]},
	{"key": "massage_cloth", "group": "Hoạt động",               "label": "Khăn massage",        "ids": ["sfx_massage_cloth"]},
	{"key": "upgrade",       "group": "Hoạt động",               "label": "Nâng cấp",            "ids": ["sfx_upgrade"]},
	{"key": "hold_upgrade",  "group": "Hoạt động",               "label": "Nhịp giữ nâng cấp",   "ids": [], "context": "hold_upgrade"},
	{"key": "decor",         "group": "Hoạt động",               "label": "Trang trí",           "ids": ["sfx_decor_place", "sfx_decor_recall"]},
	{"key": "ui_click",      "group": "Giao diện",               "label": "Bấm nút",             "ids": ["ui_click"]},
	{"key": "ui_modal",      "group": "Giao diện",               "label": "Mở và đóng bảng",     "ids": ["ui_modal_open", "ui_modal_close"]},
	{"key": "amb_stream",    "group": "Thiên nhiên và công trình", "label": "Suối và thác",       "ids": ["amb_stream"]},
	{"key": "amb_onsen",     "group": "Thiên nhiên và công trình", "label": "Nước hồ",            "ids": ["amb_onsen"]},
	{"key": "amb_wildlife",  "group": "Thiên nhiên và công trình", "label": "Chim và dế",         "ids": ["amb_birds_day", "amb_night_env"]},
	{"key": "svc_kitchen",   "group": "Thiên nhiên và công trình", "label": "Ấm trà và nồi ramen", "ids": ["svc_tea_house", "svc_food_stall"]},
	{"key": "svc_watermill", "group": "Thiên nhiên và công trình", "label": "Guồng nước",         "ids": ["svc_watermill"]},
	{"key": "svc_chime",     "group": "Thiên nhiên và công trình", "label": "Chuông gió",         "ids": ["svc_chime"]},
]

var _catalog: Dictionary = {}
var _stream_cache: Dictionary = {}   # id -> AudioStream (or null if missing)
var _missing_logged: Dictionary = {} # path_stem -> true (prevents repeated log spam)

var _music_a: AudioStreamPlayer = null
var _music_b: AudioStreamPlayer = null
var _active_music_deck: int = 0
var _current_music_state: String = ""
var _music_tween: Tween = null

var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _ui_players: Array[AudioStreamPlayer] = []
var _ui_cursor: int = 0

var _is_background_paused: bool = false
var _tearing_down: bool = false
var _stopping_voices: Array[WeakRef] = []
var _signals_bound: bool = false
var _last_sfx_time_ms: Dictionary = {}        # event_id -> ticks_msec (anti-overlap throttle)
var _last_coins_burst_ms: int = -1000         # REWARD_COALESCE_MS burst coalesce for coins
var _last_hearts_burst_ms: int = -1000        # REWARD_COALESCE_MS burst coalesce for hearts
var _hearts_timer_gen: int = 0                # Invalidates pending delayed hearts callback on disable
var _hold_upgrade_active: bool = false
var _last_hold_tick_sfx_ms: int = -1000
var _step_last_actor_ms: Dictionary = {}      # actor_id -> ticks_msec (260ms per-actor cooldown)
var _step_last_global_ms: int = -1000         # 85ms global footstep cooldown
var _step_last_surface_idx: Dictionary = {}   # surface -> 1..3 (never repeats same variant twice)
var _step_recent_actors: Dictionary = {}      # actor_id -> { "dist": float, "ms": int } (max 2 closest)
var _service_sfx_fired: Dictionary = {}       # dedupe_key -> true (prevents duplicate action SFX)

var _event_to_toggle_key: Dictionary = {}     # event_id -> toggle_key
var _sound_toggles: Dictionary = {}           # toggle_key -> bool (default true)
var _quiet_mode_active: bool = false
var _quiet_mode_backup: Dictionary = {}       # quiet_key -> bool prior to enabling quiet mode
var _play_gen_counter: int = 0
var _player_meta: Dictionary = {}             # player_instance_id -> { "gen": int, "toggle_key": String, "fade_tween": Tween }


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_init_sound_toggles()
	_ensure_audio_buses()
	_setup_players()
	load_catalog()
	bind_gameplay_signals()


func _init_sound_toggles() -> void:
	_event_to_toggle_key.clear()
	for d: Dictionary in SOUND_TOGGLE_DEFS:
		var k: String = str(d.get("key", ""))
		if k.is_empty():
			continue
		if not _sound_toggles.has(k):
			_sound_toggles[k] = true
		for eid in (d.get("ids", []) as Array):
			_event_to_toggle_key[str(eid)] = k


func get_sound_toggle_defs() -> Array[Dictionary]:
	return SOUND_TOGGLE_DEFS


func resolve_toggle_key(event_id: String, context: String = "") -> String:
	if context == "hold_upgrade":
		return "hold_upgrade"
	return str(_event_to_toggle_key.get(event_id, ""))


func is_sound_enabled(event_id: String, context: String = "") -> bool:
	var key: String = resolve_toggle_key(event_id, context)
	if key.is_empty():
		return true
	return bool(_sound_toggles.get(key, true))


func get_sound_toggle(toggle_key: String) -> bool:
	return bool(_sound_toggles.get(toggle_key, true))


func get_sound_toggles_copy() -> Dictionary:
	return _sound_toggles.duplicate(true)


func is_quiet_mode_active() -> bool:
	return _quiet_mode_active


func is_quiet_display_active() -> bool:
	if _quiet_mode_active:
		return true
	for k: String in QUIET_MODE_KEYS:
		if bool(_sound_toggles.get(k, true)):
			return false
	return true


func get_quiet_mode_backup_copy() -> Dictionary:
	return _quiet_mode_backup.duplicate(true)


func set_sound_toggle(toggle_key: String, enabled: bool, from_quiet_batch: bool = false) -> void:
	if toggle_key.is_empty() or not _sound_toggles.has(toggle_key):
		return
	var prev: bool = bool(_sound_toggles.get(toggle_key, true))
	_sound_toggles[toggle_key] = enabled

	# Manual edit of any Quiet Mode key exits Quiet Mode while keeping current flag values.
	if not from_quiet_batch and _quiet_mode_active and (toggle_key in QUIET_MODE_KEYS):
		_quiet_mode_active = false
		_quiet_mode_backup.clear()
		quiet_mode_changed.emit(false)

	if not enabled:
		if toggle_key == "hearts":
			_hearts_timer_gen += 1
		_soft_stop_toggle_players(toggle_key)

	if prev != enabled:
		sound_toggle_changed.emit(toggle_key, enabled)


func set_quiet_mode(enable: bool) -> void:
	if enable:
		if _quiet_mode_active:
			return
		# If all four flags are already manually off without a backup, stay in manual state (no batch overwrite).
		var any_on: bool = false
		for k: String in QUIET_MODE_KEYS:
			if bool(_sound_toggles.get(k, true)):
				any_on = true
				break
		if not any_on:
			return
		_quiet_mode_backup.clear()
		for k: String in QUIET_MODE_KEYS:
			_quiet_mode_backup[k] = bool(_sound_toggles.get(k, true))
		_quiet_mode_active = true
		for k: String in QUIET_MODE_KEYS:
			set_sound_toggle(k, false, true)
		quiet_mode_changed.emit(true)
	else:
		if not _quiet_mode_active or _quiet_mode_backup.is_empty():
			# Manual all-off state without backup: do NOT batch-enable flags.
			_quiet_mode_active = false
			return
		var restore: Dictionary = _quiet_mode_backup.duplicate(true)
		_quiet_mode_active = false
		_quiet_mode_backup.clear()
		for k: String in QUIET_MODE_KEYS:
			set_sound_toggle(k, bool(restore.get(k, true)), true)
		quiet_mode_changed.emit(false)


func toggle_quiet_mode() -> void:
	if _quiet_mode_active:
		set_quiet_mode(false)
	else:
		set_quiet_mode(true)


func _soft_stop_toggle_players(toggle_key: String) -> void:
	for pool: Array[AudioStreamPlayer] in [_sfx_players, _ui_players]:
		for p: AudioStreamPlayer in pool:
			if p == null or not p.playing:
				continue
			var pid: int = p.get_instance_id()
			var meta: Dictionary = _player_meta.get(pid, {}) as Dictionary
			if str(meta.get("toggle_key", "")) != toggle_key:
				continue
			var expected_gen: int = int(meta.get("gen", -1))
			var prev_tw: Tween = meta.get("fade_tween", null) as Tween
			if prev_tw != null and is_instance_valid(prev_tw):
				prev_tw.kill()
			var tw: Tween = create_tween()
			meta["fade_tween"] = tw
			_player_meta[pid] = meta
			tw.tween_property(p, "volume_db", -45.0, 0.06)
			tw.tween_callback(func() -> void:
				if not is_instance_valid(p):
					return
				var cur_meta: Dictionary = _player_meta.get(pid, {}) as Dictionary
				if int(cur_meta.get("gen", -2)) == expected_gen:
					p.stop()
					cur_meta["fade_tween"] = null
					_player_meta[pid] = cur_meta
			)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			set_background_paused(true)
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			set_background_paused(false)
		NOTIFICATION_PREDELETE:
			shutdown_all_audio()


func _exit_tree() -> void:
	shutdown_all_audio()


func cleanup_world_sfx() -> void:
	## Called on world unload/scene switch: clears transient SFX & pending hearts timers while preserving music & settings.
	_hearts_timer_gen += 1
	_service_sfx_fired.clear()
	_step_recent_actors.clear()
	_stop_pool_players(_sfx_players)


func stop_and_release_player(player: Node) -> void:
	# The mixer may still own a playback after the player drops its stream.
	if _tearing_down and player.has_stream_playback():
		_stopping_voices.append(weakref(player.get_stream_playback()))
	player.stop()
	player.stream = null


func finish_shutdown() -> void:
	shutdown_all_audio()
	# Keep processing frames so the audio server can retire stopped playbacks.
	# A suspended audio driver must never prevent the application from closing.
	var deadline := Time.get_ticks_msec() + 500
	while not _stopping_voices.is_empty() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		for i in range(_stopping_voices.size() - 1, -1, -1):
			if _stopping_voices[i].get_ref() == null:
				_stopping_voices.remove_at(i)
	if not _stopping_voices.is_empty():
		push_warning("Audio shutdown timed out with %d pending playbacks" % _stopping_voices.size())


func shutdown_all_audio() -> void:
	## Called on full application exit: stops music decks, UI/SFX pools, kills tweens, and releases stream references.
	if _tearing_down:
		return
	_tearing_down = true
	shutdown_started.emit()
	_hearts_timer_gen += 1
	_kill_music_tween()
	for deck: AudioStreamPlayer in [_music_a, _music_b]:
		if deck != null and is_instance_valid(deck):
			stop_and_release_player(deck)
	_stop_pool_players(_sfx_players)
	_stop_pool_players(_ui_players)
	_player_meta.clear()
	_stream_cache.clear()


func _stop_pool_players(pool: Array[AudioStreamPlayer]) -> void:
	for p: AudioStreamPlayer in pool:
		if p == null or not is_instance_valid(p):
			continue
		var pid: int = p.get_instance_id()
		var meta: Dictionary = _player_meta.get(pid, {}) as Dictionary
		var tw: Tween = meta.get("fade_tween", null) as Tween
		if tw != null and is_instance_valid(tw):
			tw.kill()
		_player_meta.erase(pid)
		stop_and_release_player(p)


func load_catalog(path: String = AUDIO_CATALOG_PATH) -> bool:
	_catalog.clear()
	_stream_cache.clear()
	if not FileAccess.file_exists(path):
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var json := JSON.new()
	var err: Error = json.parse(f.get_as_text())
	f.close()
	if err != OK or not (json.data is Dictionary):
		return false
	_catalog = (json.data as Dictionary).duplicate(true)
	return true


func get_catalog() -> Dictionary:
	return _catalog.duplicate(true)


func resolve_stream_for_stem(path_stem: String) -> AudioStream:
	## Resolves .ogg or .wav safely. Returns null silently if file is not yet supplied.
	if path_stem.is_empty():
		return null
	if _stream_cache.has(path_stem):
		return _stream_cache[path_stem] as AudioStream

	for ext: String in [".ogg", ".wav"]:
		var full_path: String = path_stem + ext
		if ResourceLoader.exists(full_path):
			var st: AudioStream = load(full_path) as AudioStream
			if st != null:
				_stream_cache[path_stem] = st
				return st

	_stream_cache[path_stem] = null
	_missing_logged[path_stem] = true
	return null


func get_missing_asset_stems() -> Array[String]:
	var out: Array[String] = []
	for cat_key: String in ["music", "ambience", "services", "ui", "gameplay"]:
		var section: Variant = _catalog.get(cat_key, {})
		if not (section is Dictionary):
			continue
		for item_id: Variant in (section as Dictionary).keys():
			var d: Dictionary = (section as Dictionary)[item_id] as Dictionary
			var stem: String = str(d.get("path_stem", ""))
			if not stem.is_empty() and resolve_stream_for_stem(stem) == null:
				out.append(stem)
	return out


func play_music_state(state_name: String, crossfade_sec: float = 1.4) -> void:
	## Plays day / night / menu music with seamless looping & crossfade.
	## Calling again with the same state NEVER restarts the track (safe when opening modals!).
	var norm: String = state_name.to_lower()
	if _tearing_down or _current_music_state == norm:
		return
	_current_music_state = norm
	music_state_changed.emit(norm)

	var music_sec: Dictionary = _catalog.get("music", {}) as Dictionary
	var entry: Dictionary = music_sec.get(norm, {}) as Dictionary
	var stem: String = str(entry.get("path_stem", ""))
	var target_db: float = float(entry.get("volume_db", -6.0))
	var stream: AudioStream = resolve_stream_for_stem(stem)
	if stream == null:
		# Silent-safe: stop any old deck smoothly if switching to missing track
		stop_bgm(minf(crossfade_sec, 0.5))
		return

	_enable_loop_if_supported(stream)
	crossfade_music_stream(stream, target_db, crossfade_sec)


func get_current_music_state() -> String:
	return _current_music_state


func crossfade_music_stream(stream: AudioStream, target_db: float = 0.0, crossfade_sec: float = 1.4) -> void:
	if _tearing_down or stream == null:
		return
	var cur: AudioStreamPlayer = _music_a if _active_music_deck == 0 else _music_b
	var nxt: AudioStreamPlayer = _music_b if _active_music_deck == 0 else _music_a
	if cur.stream == stream and cur.playing:
		return

	_kill_music_tween()
	nxt.stream = stream
	nxt.stream_paused = _is_background_paused
	_active_music_deck = 1 - _active_music_deck

	if crossfade_sec > 0.05:
		nxt.volume_db = -40.0
		if not _is_background_paused:
			nxt.play()
		_music_tween = create_tween()
		_music_tween.set_parallel(true)
		_music_tween.tween_property(nxt, "volume_db", target_db, crossfade_sec)
		if cur.playing:
			_music_tween.tween_property(cur, "volume_db", -40.0, crossfade_sec)
			_music_tween.chain().tween_callback(cur.stop)
	else:
		cur.stop()
		nxt.volume_db = target_db
		if not _is_background_paused:
			nxt.play()


func play_bgm(stream: AudioStream, fade_in_sec: float = 0.0) -> void:
	crossfade_music_stream(stream, 0.0, fade_in_sec)


func stop_bgm(fade_out_sec: float = 0.0) -> void:
	_kill_music_tween()
	for deck: AudioStreamPlayer in [_music_a, _music_b]:
		if deck == null or not deck.playing:
			continue
		if fade_out_sec > 0.05:
			if _music_tween == null:
				_music_tween = create_tween().set_parallel(true)
			_music_tween.tween_property(deck, "volume_db", -40.0, fade_out_sec)
			_music_tween.tween_callback(deck.stop).set_delay(fade_out_sec)
		else:
			deck.stop()


func play_ui_sfx(event_id: String, extra_db: float = 0.0, context: String = "") -> bool:
	return _play_catalog_sfx("ui", event_id, _ui_players, true, extra_db, 65, context)


func play_gameplay_sfx(event_id: String, extra_db: float = 0.0, context: String = "") -> bool:
	return _play_catalog_sfx("gameplay", event_id, _sfx_players, false, extra_db, 65, context)


func play_world_sfx(event_id: String, world_pos: Vector3, max_dist: float = 18.0, min_throttle_ms: int = 65) -> bool:
	## Distance-attenuated 2D-pool one-shot for world events (resets player gain cleanly on every reuse).
	if _tearing_down or not is_sound_enabled(event_id):
		return false
	var listener_pos: Vector3 = _get_listener_world_pos()
	var dist: float = Vector2(world_pos.x - listener_pos.x, world_pos.z - listener_pos.z).length()
	if dist > max_dist:
		return false
	var ratio: float = clampf(dist / maxf(max_dist, 0.1), 0.0, 1.0)
	var atten_db: float = lerpf(0.0, -18.0, ratio * ratio)
	return _play_catalog_sfx("gameplay", event_id, _sfx_players, false, atten_db, min_throttle_ms)


func play_footstep_sfx(actor_id: String, surface: String, world_pos: Vector3) -> bool:
	## Surface-aware footstep one-shot: non-repeating 01..03, max 2 closest actors, 260ms/actor & 85ms global cooldown.
	if _tearing_down or surface.is_empty() or _is_background_paused or not is_sound_enabled("step_wood_01"):
		return false
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _step_last_global_ms < 85:
		return false
	if now_ms - int(_step_last_actor_ms.get(actor_id, -1000)) < 260:
		return false
	var lpos: Vector3 = _get_listener_world_pos()
	var dist: float = Vector2(world_pos.x - lpos.x, world_pos.z - lpos.z).length()
	if dist > 16.0:
		return false

	# Keep at most 2 closest recently-stepping actors to avoid crowd footstep chatter
	for k: Variant in _step_recent_actors.keys():
		if now_ms - int((_step_recent_actors[k] as Dictionary).get("ms", 0)) > 900:
			_step_recent_actors.erase(k)
	_step_recent_actors[actor_id] = {"dist": dist, "ms": now_ms}
	var closer_count: int = 0
	for k2: Variant in _step_recent_actors.keys():
		if str(k2) != actor_id and float((_step_recent_actors[k2] as Dictionary).get("dist", 999.0)) < dist:
			closer_count += 1
	if closer_count >= 2:
		return false

	var prev_idx: int = int(_step_last_surface_idx.get(surface, 0))
	var choices: Array[int] = []
	for idx: int in [1, 2, 3]:
		if idx != prev_idx:
			choices.append(idx)
	var pick: int = choices[randi() % choices.size()]
	_step_last_surface_idx[surface] = pick
	_step_last_actor_ms[actor_id] = now_ms
	_step_last_global_ms = now_ms
	var sfx_id: String = "step_%s_%02d" % [surface, pick]
	return play_world_sfx(sfx_id, world_pos, 16.0, 45)


func play_service_event_sfx(event_id: String, dedupe_key: String, world_pos: Vector3, max_dist: float = 18.0) -> bool:
	## Plays a service action SFX strictly once per (guest, visit, action) key.
	if not is_sound_enabled(event_id):
		return false
	if not dedupe_key.is_empty():
		if _service_sfx_fired.has(dedupe_key):
			return false
		_service_sfx_fired[dedupe_key] = true
		if _service_sfx_fired.size() > 160:
			_service_sfx_fired.clear()
			_service_sfx_fired[dedupe_key] = true
	return play_world_sfx(event_id, world_pos, max_dist, 80)


func clear_service_sfx_prefix(prefix: String) -> void:
	if prefix.is_empty():
		return
	for k: Variant in _service_sfx_fired.keys():
		if str(k).begins_with(prefix):
			_service_sfx_fired.erase(k)


func set_hold_upgrade_active(active: bool) -> void:
	_hold_upgrade_active = active
	if not active:
		_last_hold_tick_sfx_ms = -1000


func _get_listener_world_pos() -> Vector3:
	if get_tree() != null:
		var vp: Viewport = get_tree().get_root()
		if vp != null:
			var l3d: AudioListener3D = vp.get_audio_listener_3d()
			if l3d != null and is_instance_valid(l3d):
				return l3d.global_position
			var cam: Camera3D = vp.get_camera_3d()
			if cam != null and is_instance_valid(cam):
				return cam.global_position
	return Vector3.ZERO


func play_sfx(stream: AudioStream, volume_db: float = 0.0) -> void:
	if _tearing_down or stream == null or _sfx_players.is_empty() or _is_background_paused:
		return
	var player: AudioStreamPlayer = _acquire_player(_sfx_players, false)
	player.stream = stream
	player.volume_db = volume_db
	player.play()


func _play_catalog_sfx(
	category: String,
	event_id: String,
	pool: Array[AudioStreamPlayer],
	is_ui: bool,
	extra_db: float = 0.0,
	min_throttle_ms: int = 65,
	context: String = ""
) -> bool:
	if _tearing_down or not is_sound_enabled(event_id, context):
		return false
	# Throttle identical rapid SFX to prevent harsh overlapping
	var now_ms: int = Time.get_ticks_msec()
	var throttle_key: String = "%s|%s" % [event_id, context] if not context.is_empty() else event_id
	var prev_ms: int = int(_last_sfx_time_ms.get(throttle_key, -1000))
	if now_ms - prev_ms < min_throttle_ms:
		return false
	_last_sfx_time_ms[throttle_key] = now_ms

	var sec: Dictionary = _catalog.get(category, {}) as Dictionary
	var entry: Dictionary = sec.get(event_id, {}) as Dictionary
	var stem: String = str(entry.get("path_stem", ""))
	var vol_db: float = float(entry.get("volume_db", -4.0)) + extra_db
	var stream: AudioStream = resolve_stream_for_stem(stem)

	sfx_triggered.emit(event_id, stream != null)
	if stream == null or _is_background_paused or pool.is_empty():
		return false

	var player: AudioStreamPlayer = _acquire_player(pool, is_ui)
	var pid: int = player.get_instance_id()
	var old_meta: Dictionary = _player_meta.get(pid, {}) as Dictionary
	var old_tw: Tween = old_meta.get("fade_tween", null) as Tween
	if old_tw != null and is_instance_valid(old_tw):
		old_tw.kill()
	_play_gen_counter += 1
	_player_meta[pid] = {
		"gen": _play_gen_counter,
		"toggle_key": resolve_toggle_key(event_id, context),
		"fade_tween": null,
	}
	player.stream = stream
	player.volume_db = vol_db
	player.play()
	return true


func set_background_paused(paused: bool) -> void:
	if _is_background_paused == paused:
		return
	_is_background_paused = paused
	for deck: AudioStreamPlayer in [_music_a, _music_b]:
		if deck != null:
			deck.stream_paused = paused
	for p: AudioStreamPlayer in _sfx_players:
		p.stream_paused = paused
	for p: AudioStreamPlayer in _ui_players:
		p.stream_paused = paused


func is_background_paused() -> bool:
	return _is_background_paused


func bind_gameplay_signals() -> void:
	## Idempotent signal binding — safe across scene reloads (never double-connects!).
	if get_tree() == null:
		return
	var root: Window = get_tree().get_root()
	if root == null:
		return
	_signals_bound = true

	var econ: Node = root.get_node_or_null("EconomyManager")
	if econ != null:
		if econ.has_signal("service_revenue_earned") and not econ.is_connected("service_revenue_earned", _on_service_revenue_earned):
			econ.connect("service_revenue_earned", _on_service_revenue_earned)
		if econ.has_signal("service_paid_at") and not econ.is_connected("service_paid_at", _on_service_paid_at):
			econ.connect("service_paid_at", _on_service_paid_at)

	var bm: Node = root.get_node_or_null("BuildingManager")
	if bm != null and bm.has_signal("building_upgraded") and not bm.is_connected("building_upgraded", _on_building_upgraded):
		bm.connect("building_upgraded", _on_building_upgraded)

	var rp: Node = root.get_node_or_null("ResortProgressionManager")
	if rp != null and rp.has_signal("zone_unlocked") and not rp.is_connected("zone_unlocked", _on_zone_unlocked):
		rp.connect("zone_unlocked", _on_zone_unlocked)

	var qm: Node = root.get_node_or_null("QuestManager")
	if qm != null and qm.has_signal("quest_completed") and not qm.is_connected("quest_completed", _on_quest_completed):
		qm.connect("quest_completed", _on_quest_completed)

	var cm: Node = root.get_node_or_null("AnimalCollectionManager")
	if cm != null and cm.has_signal("animal_discovered") and not cm.is_connected("animal_discovered", _on_animal_discovered):
		cm.connect("animal_discovered", _on_animal_discovered)


func _is_positive_amount_str(val: Variant) -> bool:
	var s: String = str(val).strip_edges().to_lower()
	if s.is_empty():
		return false
	for i: int in range(s.length()):
		var ch: String = s[i]
		if ch >= "1" and ch <= "9":
			return true
	return false


func _on_service_revenue_earned(_sid: String, amt: int, _vid: String, _pos: Vector3) -> void:
	if amt <= 0 or not is_sound_enabled("sfx_coins"):
		return
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_coins_burst_ms < REWARD_COALESCE_MS:
		return
	if play_gameplay_sfx("sfx_coins"):
		_last_coins_burst_ms = now_ms


func _on_service_paid_at(coins_val: Variant, hearts_val: Variant, _at_pos: Vector3) -> void:
	var now_ms: int = Time.get_ticks_msec()
	var fired_coins: bool = false
	if _is_positive_amount_str(coins_val) and is_sound_enabled("sfx_coins") and (now_ms - _last_coins_burst_ms >= REWARD_COALESCE_MS):
		if play_gameplay_sfx("sfx_coins"):
			_last_coins_burst_ms = now_ms
			fired_coins = true
	if _is_positive_amount_str(hearts_val) and is_sound_enabled("sfx_hearts_earn") and (now_ms - _last_hearts_burst_ms >= REWARD_COALESCE_MS):
		var coins_just_fired: bool = fired_coins or (is_sound_enabled("sfx_coins") and (now_ms - _last_coins_burst_ms < 120))
		if coins_just_fired and get_tree() != null:
			_last_hearts_burst_ms = now_ms
			var expected_gen: int = _hearts_timer_gen
			get_tree().create_timer(0.10).timeout.connect(func() -> void:
				if _hearts_timer_gen != expected_gen or _is_background_paused:
					return
				if not is_sound_enabled("sfx_hearts_earn"):
					return
				play_gameplay_sfx("sfx_hearts_earn")
			)
		else:
			if play_gameplay_sfx("sfx_hearts_earn"):
				_last_hearts_burst_ms = now_ms


func _on_building_upgraded(_bid: String, _lvl: int, _m: int) -> void:
	if _hold_upgrade_active:
		# Continuous hold: gentle soft UI click max once per 250ms, gated by hold_upgrade toggle (not general ui_click)!
		if not is_sound_enabled("ui_click", "hold_upgrade"):
			return
		var now_ms: int = Time.get_ticks_msec()
		if now_ms - _last_hold_tick_sfx_ms >= 250:
			if play_ui_sfx("ui_click", -5.0, "hold_upgrade"):
				_last_hold_tick_sfx_ms = now_ms
		return
	play_gameplay_sfx("sfx_upgrade")


func _on_zone_unlocked(_zid: String) -> void:
	play_gameplay_sfx("sfx_zone_unlock")


func _on_quest_completed(_cat: String, _qid: String) -> void:
	play_gameplay_sfx("sfx_quest_complete")


func _on_animal_discovered(_sid: String, _dn: String, _r: String) -> void:
	play_gameplay_sfx("sfx_animal_discover")


func _resolve_bus_name(bus_name: String) -> String:
	if bus_name == "BGM":
		return BUS_MUSIC
	return bus_name


func set_bus_volume(bus_name: String, linear: float) -> void:
	var resolved: String = _resolve_bus_name(bus_name)
	var bus_idx: int = AudioServer.get_bus_index(resolved)
	if bus_idx == -1:
		return
	var clamped: float = clampf(linear, 0.0, 1.0)
	var db: float = linear_to_db(clamped) if clamped > 0.0001 else -80.0
	AudioServer.set_bus_volume_db(bus_idx, db)
	EventBus.audio_settings_changed.emit(resolved, clamped, AudioServer.is_bus_mute(bus_idx))


func get_bus_volume(bus_name: String) -> float:
	var resolved: String = _resolve_bus_name(bus_name)
	var bus_idx: int = AudioServer.get_bus_index(resolved)
	if bus_idx == -1:
		return 1.0
	var db: float = AudioServer.get_bus_volume_db(bus_idx)
	if db <= -79.0:
		return 0.0
	return clampf(db_to_linear(db), 0.0, 1.0)


func set_bus_muted(bus_name: String, muted: bool) -> void:
	var resolved: String = _resolve_bus_name(bus_name)
	var bus_idx: int = AudioServer.get_bus_index(resolved)
	if bus_idx == -1:
		return
	AudioServer.set_bus_mute(bus_idx, muted)
	EventBus.audio_settings_changed.emit(resolved, get_bus_volume(resolved), muted)


func is_bus_muted(bus_name: String) -> bool:
	var resolved: String = _resolve_bus_name(bus_name)
	var bus_idx: int = AudioServer.get_bus_index(resolved)
	if bus_idx == -1:
		return false
	return AudioServer.is_bus_mute(bus_idx)


func apply_settings(audio_settings: Dictionary) -> void:
	if audio_settings.is_empty():
		return
	if audio_settings.has("master_volume"):
		set_bus_volume(BUS_MASTER, float(audio_settings["master_volume"]))
	if audio_settings.has("music_volume"):
		set_bus_volume(BUS_MUSIC, float(audio_settings["music_volume"]))
	elif audio_settings.has("bgm_volume"):
		set_bus_volume(BUS_MUSIC, float(audio_settings["bgm_volume"]))
	if audio_settings.has("ambience_volume"):
		set_bus_volume(BUS_AMBIENCE, float(audio_settings["ambience_volume"]))
	if audio_settings.has("sfx_volume"):
		set_bus_volume(BUS_SFX, float(audio_settings["sfx_volume"]))
	if audio_settings.has("ui_volume"):
		set_bus_volume(BUS_UI, float(audio_settings["ui_volume"]))
	elif audio_settings.has("sfx_volume"):
		# Legacy save without ui_volume inherits saved sfx_volume
		set_bus_volume(BUS_UI, float(audio_settings["sfx_volume"]))

	if audio_settings.has("master_muted"):
		set_bus_muted(BUS_MASTER, bool(audio_settings["master_muted"]))
	elif audio_settings.has("muted"):
		set_bus_muted(BUS_MASTER, bool(audio_settings["muted"]))
	if audio_settings.has("music_muted"):
		set_bus_muted(BUS_MUSIC, bool(audio_settings["music_muted"]))
	elif audio_settings.has("bgm_muted"):
		set_bus_muted(BUS_MUSIC, bool(audio_settings["bgm_muted"]))
	if audio_settings.has("ambience_muted"):
		set_bus_muted(BUS_AMBIENCE, bool(audio_settings["ambience_muted"]))
	if audio_settings.has("sfx_muted"):
		set_bus_muted(BUS_SFX, bool(audio_settings["sfx_muted"]))
	if audio_settings.has("ui_muted"):
		set_bus_muted(BUS_UI, bool(audio_settings["ui_muted"]))
	elif audio_settings.has("sfx_muted"):
		set_bus_muted(BUS_UI, bool(audio_settings["sfx_muted"]))

	# Restore per-sound toggles (new keys default to true so player choices are never overwritten)
	_init_sound_toggles()
	var saved_toggles: Dictionary = audio_settings.get("sound_toggles", {}) as Dictionary
	for k: String in _sound_toggles.keys():
		var en: bool = bool(saved_toggles.get(k, true))
		_sound_toggles[k] = en
		sound_toggle_changed.emit(k, en)

	_quiet_mode_backup.clear()
	var raw_backup: Variant = audio_settings.get("quiet_mode_backup", {})
	if raw_backup is Dictionary:
		for qk: String in QUIET_MODE_KEYS:
			if (raw_backup as Dictionary).has(qk):
				_quiet_mode_backup[qk] = bool((raw_backup as Dictionary)[qk])
	_quiet_mode_active = bool(audio_settings.get("quiet_mode_active", false)) and not _quiet_mode_backup.is_empty()
	quiet_mode_changed.emit(_quiet_mode_active)


func export_settings() -> Dictionary:
	var m_vol: float = get_bus_volume(BUS_MUSIC)
	var m_mute: bool = is_bus_muted(BUS_MUSIC)
	return {
		"master_volume": get_bus_volume(BUS_MASTER),
		"music_volume": m_vol,
		"bgm_volume": m_vol,
		"ambience_volume": get_bus_volume(BUS_AMBIENCE),
		"sfx_volume": get_bus_volume(BUS_SFX),
		"ui_volume": get_bus_volume(BUS_UI),
		"master_muted": is_bus_muted(BUS_MASTER),
		"music_muted": m_mute,
		"bgm_muted": m_mute,
		"ambience_muted": is_bus_muted(BUS_AMBIENCE),
		"sfx_muted": is_bus_muted(BUS_SFX),
		"ui_muted": is_bus_muted(BUS_UI),
		"sound_toggles": _sound_toggles.duplicate(true),
		"quiet_mode_active": _quiet_mode_active,
		"quiet_mode_backup": _quiet_mode_backup.duplicate(true),
	}


func _ensure_audio_buses() -> void:
	for bus_name: String in [BUS_MUSIC, BUS_AMBIENCE, BUS_SFX, BUS_UI]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var new_idx: int = AudioServer.bus_count
			AudioServer.add_bus(new_idx)
			AudioServer.set_bus_name(new_idx, bus_name)
			AudioServer.set_bus_send(new_idx, BUS_MASTER)


func _setup_players() -> void:
	_music_a = AudioStreamPlayer.new()
	_music_a.name = "MusicDeckA"
	_music_a.bus = BUS_MUSIC
	add_child(_music_a)

	_music_b = AudioStreamPlayer.new()
	_music_b.name = "MusicDeckB"
	_music_b.bus = BUS_MUSIC
	add_child(_music_b)

	for i: int in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SFXPlayer_%d" % i
		p.bus = BUS_SFX
		add_child(p)
		_sfx_players.append(p)

	for i: int in range(UI_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "UIPlayer_%d" % i
		p.bus = BUS_UI
		add_child(p)
		_ui_players.append(p)


func _acquire_player(pool: Array[AudioStreamPlayer], is_ui: bool) -> AudioStreamPlayer:
	for p: AudioStreamPlayer in pool:
		if not p.playing:
			return p
	if is_ui:
		var r: AudioStreamPlayer = pool[_ui_cursor]
		_ui_cursor = (_ui_cursor + 1) % pool.size()
		return r
	var r2: AudioStreamPlayer = pool[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % pool.size()
	return r2


func enable_loop_if_supported(stream: AudioStream) -> void:
	_enable_loop_if_supported(stream)


func _enable_loop_if_supported(stream: AudioStream) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD


func _kill_music_tween() -> void:
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = null
