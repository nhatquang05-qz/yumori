extends Node

## Phase 4.4 Production Audio Manager for Yumori.
## - 5 Audio Buses: Master, Music, Ambience, SFX, UI (with backward-compatible "BGM" alias -> "Music")
## - Dual-deck seamless looping Background Music (day / night / menu) with smooth crossfade
## - Never restarts music when UI modals open/close
## - Event-driven UI & Gameplay SFX via fixed player pools (zero runtime allocation spikes)
## - Supports .ogg and .wav via data/audio_catalog.json
## - Silent-safe fallback: missing audio files never spam warnings or crash; zero placeholder beeps
## - Automatically pauses audio when app goes to background and resumes on foreground

signal music_state_changed(state_name: String)
signal sfx_triggered(event_id: String, stream_loaded: bool)

const BUS_MASTER: String = "Master"
const BUS_MUSIC: String = "Music"
const BUS_BGM: String = "Music" # Legacy alias preserved for Phase 1.1 compatibility
const BUS_AMBIENCE: String = "Ambience"
const BUS_SFX: String = "SFX"
const BUS_UI: String = "UI"
const AUDIO_CATALOG_PATH: String = "res://data/audio_catalog.json"
const SFX_POOL_SIZE: int = 8
const UI_POOL_SIZE: int = 4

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
var _signals_bound: bool = false
var _last_sfx_time_ms: Dictionary = {}        # event_id -> ticks_msec (anti-overlap throttle)
var _last_coins_burst_ms: int = -1000         # 150ms burst coalesce for coins
var _last_hearts_burst_ms: int = -1000        # 150ms burst coalesce for hearts
var _hold_upgrade_active: bool = false
var _last_hold_tick_sfx_ms: int = -1000
var _step_last_actor_ms: Dictionary = {}      # actor_id -> ticks_msec (260ms per-actor cooldown)
var _step_last_global_ms: int = -1000         # 85ms global footstep cooldown
var _step_last_surface_idx: Dictionary = {}   # surface -> 1..3 (never repeats same variant twice)
var _step_recent_actors: Dictionary = {}      # actor_id -> { "dist": float, "ms": int } (max 2 closest)
var _service_sfx_fired: Dictionary = {}       # dedupe_key -> true (prevents duplicate action SFX)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_audio_buses()
	_setup_players()
	load_catalog()
	bind_gameplay_signals()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			set_background_paused(true)
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			set_background_paused(false)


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
	if _current_music_state == norm:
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
	if stream == null:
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
			var tw: Tween = create_tween()
			tw.tween_property(deck, "volume_db", -40.0, fade_out_sec)
			tw.tween_callback(deck.stop)
		else:
			deck.stop()


func play_ui_sfx(event_id: String, extra_db: float = 0.0) -> bool:
	return _play_catalog_sfx("ui", event_id, _ui_players, true, extra_db)


func play_gameplay_sfx(event_id: String, extra_db: float = 0.0) -> bool:
	return _play_catalog_sfx("gameplay", event_id, _sfx_players, false, extra_db)


func play_world_sfx(event_id: String, world_pos: Vector3, max_dist: float = 18.0, min_throttle_ms: int = 65) -> bool:
	## Distance-attenuated 2D-pool one-shot for world events (resets player gain cleanly on every reuse).
	var listener_pos: Vector3 = _get_listener_world_pos()
	var dist: float = Vector2(world_pos.x - listener_pos.x, world_pos.z - listener_pos.z).length()
	if dist > max_dist:
		return false
	var ratio: float = clampf(dist / maxf(max_dist, 0.1), 0.0, 1.0)
	var atten_db: float = lerpf(0.0, -18.0, ratio * ratio)
	return _play_catalog_sfx("gameplay", event_id, _sfx_players, false, atten_db, min_throttle_ms)


func play_footstep_sfx(actor_id: String, surface: String, world_pos: Vector3) -> bool:
	## Surface-aware footstep one-shot: non-repeating 01..03, max 2 closest actors, 260ms/actor & 85ms global cooldown.
	if surface.is_empty() or _is_background_paused:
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
	if stream == null or _sfx_players.is_empty() or _is_background_paused:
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
	min_throttle_ms: int = 65
) -> bool:
	# Throttle identical rapid SFX to prevent harsh overlapping
	var now_ms: int = Time.get_ticks_msec()
	var prev_ms: int = int(_last_sfx_time_ms.get(event_id, -1000))
	if now_ms - prev_ms < min_throttle_ms:
		return false
	_last_sfx_time_ms[event_id] = now_ms

	var sec: Dictionary = _catalog.get(category, {}) as Dictionary
	var entry: Dictionary = sec.get(event_id, {}) as Dictionary
	var stem: String = str(entry.get("path_stem", ""))
	var vol_db: float = float(entry.get("volume_db", -4.0)) + extra_db
	var stream: AudioStream = resolve_stream_for_stem(stem)

	sfx_triggered.emit(event_id, stream != null)
	if stream == null or _is_background_paused or pool.is_empty():
		return false

	var player: AudioStreamPlayer = _acquire_player(pool, is_ui)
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
	if amt <= 0:
		return
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_coins_burst_ms < 150:
		return
	_last_coins_burst_ms = now_ms
	play_gameplay_sfx("sfx_coins")


func _on_service_paid_at(coins_val: Variant, hearts_val: Variant, _at_pos: Vector3) -> void:
	var now_ms: int = Time.get_ticks_msec()
	var fired_coins: bool = false
	if _is_positive_amount_str(coins_val) and (now_ms - _last_coins_burst_ms >= 150):
		_last_coins_burst_ms = now_ms
		play_gameplay_sfx("sfx_coins")
		fired_coins = true
	if _is_positive_amount_str(hearts_val) and (now_ms - _last_hearts_burst_ms >= 150):
		_last_hearts_burst_ms = now_ms
		if fired_coins or (now_ms - _last_coins_burst_ms < 120):
			# Stagger hearts chime ~100ms after coins on the same service payout
			if get_tree() != null:
				get_tree().create_timer(0.10).timeout.connect(func() -> void: play_gameplay_sfx("sfx_hearts_earn"))
		else:
			play_gameplay_sfx("sfx_hearts_earn")


func _on_building_upgraded(_bid: String, _lvl: int, _m: int) -> void:
	if _hold_upgrade_active:
		# Continuous hold: gentle soft UI click max once per 250ms, never stacking sfx_upgrade!
		var now_ms: int = Time.get_ticks_msec()
		if now_ms - _last_hold_tick_sfx_ms >= 250:
			_last_hold_tick_sfx_ms = now_ms
			play_ui_sfx("ui_click", -5.0)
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
	set_bus_volume(BUS_MASTER, float(audio_settings.get("master_volume", 1.0)))
	set_bus_volume(BUS_MUSIC, float(audio_settings.get("music_volume", audio_settings.get("bgm_volume", 1.0))))
	set_bus_volume(BUS_AMBIENCE, float(audio_settings.get("ambience_volume", 1.0)))
	set_bus_volume(BUS_SFX, float(audio_settings.get("sfx_volume", 1.0)))
	set_bus_volume(BUS_UI, float(audio_settings.get("ui_volume", audio_settings.get("sfx_volume", 1.0))))
	set_bus_muted(BUS_MASTER, bool(audio_settings.get("master_muted", false)))
	set_bus_muted(BUS_MUSIC, bool(audio_settings.get("music_muted", audio_settings.get("bgm_muted", false))))
	set_bus_muted(BUS_AMBIENCE, bool(audio_settings.get("ambience_muted", false)))
	set_bus_muted(BUS_SFX, bool(audio_settings.get("sfx_muted", false)))
	set_bus_muted(BUS_UI, bool(audio_settings.get("ui_muted", audio_settings.get("sfx_muted", false))))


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
