extends Node

## Mobile-friendly audio manager foundation.
## Manages Master, BGM, and SFX buses with a fixed SFX player pool to avoid runtime allocation spikes.

const BUS_MASTER: String = "Master"
const BUS_BGM: String = "BGM"
const BUS_SFX: String = "SFX"
const SFX_POOL_SIZE: int = 6

var _bgm_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _bgm_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_audio_buses()
	_setup_players()


func play_bgm(stream: AudioStream, fade_in_sec: float = 0.0) -> void:
	if stream == null:
		return
	if _bgm_player.stream == stream and _bgm_player.playing:
		return

	_kill_bgm_tween()
	_bgm_player.stream = stream

	if fade_in_sec > 0.0:
		_bgm_player.volume_db = -40.0
		_bgm_player.play()
		_bgm_tween = create_tween()
		_bgm_tween.tween_property(_bgm_player, "volume_db", 0.0, fade_in_sec)
	else:
		_bgm_player.volume_db = 0.0
		_bgm_player.play()


func stop_bgm(fade_out_sec: float = 0.0) -> void:
	if not _bgm_player.playing:
		return

	_kill_bgm_tween()
	if fade_out_sec > 0.0:
		_bgm_tween = create_tween()
		_bgm_tween.tween_property(_bgm_player, "volume_db", -40.0, fade_out_sec)
		_bgm_tween.tween_callback(_bgm_player.stop)
	else:
		_bgm_player.stop()


func play_sfx(stream: AudioStream, volume_db: float = 0.0) -> void:
	if stream == null or _sfx_players.is_empty():
		return

	var player: AudioStreamPlayer = _acquire_sfx_player()
	player.stream = stream
	player.volume_db = volume_db
	player.play()


func set_bus_volume(bus_name: String, linear: float) -> void:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx == -1:
		push_warning("AudioManager: Bus '%s' not found." % bus_name)
		return

	var clamped: float = clampf(linear, 0.0, 1.0)
	var db: float = linear_to_db(clamped) if clamped > 0.0001 else -80.0
	AudioServer.set_bus_volume_db(bus_idx, db)
	EventBus.audio_settings_changed.emit(bus_name, clamped, AudioServer.is_bus_mute(bus_idx))


func get_bus_volume(bus_name: String) -> float:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx == -1:
		return 1.0
	var db: float = AudioServer.get_bus_volume_db(bus_idx)
	if db <= -79.0:
		return 0.0
	return clampf(db_to_linear(db), 0.0, 1.0)


func set_bus_muted(bus_name: String, muted: bool) -> void:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx == -1:
		push_warning("AudioManager: Bus '%s' not found." % bus_name)
		return
	AudioServer.set_bus_mute(bus_idx, muted)
	EventBus.audio_settings_changed.emit(bus_name, get_bus_volume(bus_name), muted)


func is_bus_muted(bus_name: String) -> bool:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx == -1:
		return false
	return AudioServer.is_bus_mute(bus_idx)


func apply_settings(audio_settings: Dictionary) -> void:
	set_bus_volume(BUS_MASTER, float(audio_settings.get("master_volume", 1.0)))
	set_bus_volume(BUS_BGM, float(audio_settings.get("bgm_volume", 1.0)))
	set_bus_volume(BUS_SFX, float(audio_settings.get("sfx_volume", 1.0)))
	set_bus_muted(BUS_MASTER, bool(audio_settings.get("master_muted", false)))
	set_bus_muted(BUS_BGM, bool(audio_settings.get("bgm_muted", false)))
	set_bus_muted(BUS_SFX, bool(audio_settings.get("sfx_muted", false)))


func export_settings() -> Dictionary:
	return {
		"master_volume": get_bus_volume(BUS_MASTER),
		"bgm_volume": get_bus_volume(BUS_BGM),
		"sfx_volume": get_bus_volume(BUS_SFX),
		"master_muted": is_bus_muted(BUS_MASTER),
		"bgm_muted": is_bus_muted(BUS_BGM),
		"sfx_muted": is_bus_muted(BUS_SFX),
	}


func _ensure_audio_buses() -> void:
	for bus_name: String in [BUS_BGM, BUS_SFX]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var new_idx: int = AudioServer.bus_count
			AudioServer.add_bus(new_idx)
			AudioServer.set_bus_name(new_idx, bus_name)
			AudioServer.set_bus_send(new_idx, BUS_MASTER)


func _setup_players() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BGMPlayer"
	_bgm_player.bus = BUS_BGM
	add_child(_bgm_player)

	for i: int in range(SFX_POOL_SIZE):
		var sfx_player := AudioStreamPlayer.new()
		sfx_player.name = "SFXPlayer_%d" % i
		sfx_player.bus = BUS_SFX
		add_child(sfx_player)
		_sfx_players.append(sfx_player)


func _acquire_sfx_player() -> AudioStreamPlayer:
	for player: AudioStreamPlayer in _sfx_players:
		if not player.playing:
			return player
	var recycled: AudioStreamPlayer = _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	return recycled


func _kill_bgm_tween() -> void:
	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()
	_bgm_tween = null
