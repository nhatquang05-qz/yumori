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
var _last_sfx_time_ms: Dictionary = {} # event_id -> ticks_msec (anti-overlap throttle)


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


func play_ui_sfx(event_id: String) -> bool:
	return _play_catalog_sfx("ui", event_id, _ui_players, true)


func play_gameplay_sfx(event_id: String) -> bool:
	return _play_catalog_sfx("gameplay", event_id, _sfx_players, false)


func play_sfx(stream: AudioStream, volume_db: float = 0.0) -> void:
	if stream == null or _sfx_players.is_empty() or _is_background_paused:
		return
	var player: AudioStreamPlayer = _acquire_player(_sfx_players, false)
	player.stream = stream
	player.volume_db = volume_db
	player.play()


func _play_catalog_sfx(category: String, event_id: String, pool: Array[AudioStreamPlayer], is_ui: bool) -> bool:
	# Throttle identical rapid SFX (< 65ms) to prevent harsh overlapping
	var now_ms: int = Time.get_ticks_msec()
	var prev_ms: int = int(_last_sfx_time_ms.get(event_id, -1000))
	if now_ms - prev_ms < 65:
		return false
	_last_sfx_time_ms[event_id] = now_ms

	var sec: Dictionary = _catalog.get(category, {}) as Dictionary
	var entry: Dictionary = sec.get(event_id, {}) as Dictionary
	var stem: String = str(entry.get("path_stem", ""))
	var vol_db: float = float(entry.get("volume_db", -4.0))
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
	if _signals_bound or get_tree() == null:
		return
	_signals_bound = true
	var root: Window = get_tree().get_root()

	var econ: Node = root.get_node_or_null("EconomyManager")
	if econ != null and econ.has_signal("service_revenue_earned"):
		econ.service_revenue_earned.connect(func(_sid: String, _amt: int, _vid: String, _pos: Vector3) -> void: play_gameplay_sfx("sfx_coins"))

	var bm: Node = root.get_node_or_null("BuildingManager")
	if bm != null and bm.has_signal("building_upgraded"):
		bm.building_upgraded.connect(func(_bid: String, _lvl: int, _m: int) -> void: play_gameplay_sfx("sfx_upgrade"))

	var rp: Node = root.get_node_or_null("ResortProgressionManager")
	if rp != null and rp.has_signal("zone_unlocked"):
		rp.zone_unlocked.connect(func(_zid: String) -> void: play_gameplay_sfx("sfx_zone_unlock"))

	var qm: Node = root.get_node_or_null("QuestManager")
	if qm != null and qm.has_signal("quest_completed"):
		qm.quest_completed.connect(func(_cat: String, _qid: String) -> void: play_gameplay_sfx("sfx_quest_complete"))

	var cm: Node = root.get_node_or_null("AnimalCollectionManager")
	if cm != null and cm.has_signal("animal_discovered"):
		cm.animal_discovered.connect(func(_sid: String, _dn: String, _r: String) -> void: play_gameplay_sfx("sfx_animal_discover"))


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


func _enable_loop_if_supported(stream: AudioStream) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD


func _kill_music_tween() -> void:
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = null
