class_name WorldSpatialAudio3D
extends Node3D

## Spatial 3D Audio Controller for MasterOnsenWorld (Phase 4.4).
## - Mounts an AudioListener3D tracking the isometric camera focal point on the ground plane
##   so distance attenuation feels natural and balanced (never overly distant from orthographic camera).
## - Places AudioStreamPlayer3D emitters for River/Waterfall, Main Onsen, Tea House, Food Stall,
##   Watermill, Wind Chimes, and Day/Night environmental ambience.
## - Enforces a strict concurrent voice cap (max_concurrent_sources = 4) by prioritizing the
##   closest sources to the listener, preventing noisy overlap.
## - Silent-safe when audio files are not yet supplied (zero error spam).

@export_range(1, 8, 1) var max_concurrent_sources: int = 4

var listener: AudioListener3D = null
var _world: MasterOnsenWorld = null
var _sources: Array[Dictionary] = [] # [{ "id", "category", "player": AudioStreamPlayer3D, "time_filter": "any"|"day"|"night" }]
var _update_accum: float = 0.0
var _is_night: bool = false


func setup(world: MasterOnsenWorld) -> void:
	_world = world
	_setup_listener()
	_register_world_emitters()
	_sync_time_phase()
	_refresh_active_voices()


func _process(delta: float) -> void:
	if _world == null:
		return
	if listener != null and _world.camera_rig != null:
		# Place isometric listener at camera rig focal position (slightly elevated at y=2.5m)
		listener.global_position = _world.camera_rig.global_position + Vector3(0.0, 2.5, 0.0)

	_update_accum += minf(delta, 0.05)
	if _update_accum >= 0.35:
		_update_accum = 0.0
		_sync_time_phase()
		_refresh_active_voices()


func get_active_spatial_count() -> int:
	var c: int = 0
	for s: Dictionary in _sources:
		var p: AudioStreamPlayer3D = s["player"] as AudioStreamPlayer3D
		if p != null and p.playing:
			c += 1
	return c


func get_registered_source_count() -> int:
	return _sources.size()


func _setup_listener() -> void:
	listener = AudioListener3D.new()
	listener.name = "IsometricAudioListener3D"
	add_child(listener)
	listener.make_current()


func _register_world_emitters() -> void:
	var specs: Array[Dictionary] = [
		{"id": "amb_stream",    "cat": "ambience", "node": "WaterSystem/Waterfall_NorthMid", "filter": "any"},
		{"id": "amb_onsen",     "cat": "ambience", "node": "Buildings/MainOnsenPool3D",      "filter": "any"},
		{"id": "svc_tea_house", "cat": "services", "node": "Buildings/TeaHouse3D",           "filter": "any"},
		{"id": "svc_food_stall","cat": "services", "node": "Buildings/FoodStall3D",          "filter": "any"},
		{"id": "svc_watermill", "cat": "services", "node": "Buildings/Watermill_NW",         "filter": "any"},
		{"id": "svc_chime",     "cat": "services", "node": "Buildings/ReceptionBooth3D",     "filter": "any"},
		{"id": "amb_birds_day", "cat": "ambience", "node": "Vegetation/Sakura_CenterOnsen",  "filter": "day"},
		{"id": "amb_night_env", "cat": "ambience", "node": "WaterSystem/KoiPond_SE",         "filter": "night"},
	]
	var am: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null
	var cat: Dictionary = am.call("get_catalog") if (am != null and am.has_method("get_catalog")) else {}

	for sp: Dictionary in specs:
		var target: Node3D = _world.get_node_or_null(str(sp["node"])) as Node3D
		var pos: Vector3 = target.global_position if target != null else Vector3.ZERO
		var sec: Dictionary = cat.get(str(sp["cat"]), {}) as Dictionary
		var entry: Dictionary = sec.get(str(sp["id"]), {}) as Dictionary
		var stem: String = str(entry.get("path_stem", ""))
		var stream: AudioStream = am.call("resolve_stream_for_stem", stem) if (am != null and am.has_method("resolve_stream_for_stem")) else null

		var p := AudioStreamPlayer3D.new()
		p.name = "Spatial_%s" % str(sp["id"])
		p.bus = str(entry.get("bus", "Ambience"))
		p.unit_size = 5.5
		p.max_distance = float(entry.get("max_distance", 16.0))
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.volume_db = float(entry.get("volume_db", -12.0))
		p.stream = stream
		p.position = pos + Vector3(0.0, 1.0, 0.0)
		add_child(p)

		_sources.append({
			"id": str(sp["id"]),
			"player": p,
			"filter": str(sp["filter"]),
			"max_distance": p.max_distance,
		})


func _sync_time_phase() -> void:
	if _world == null or _world.env_3d == null:
		return
	var night_now: bool = _world.env_3d.current_phase == HybridEnvironment3D.TimePhase.NIGHT or _world.env_3d.current_phase == HybridEnvironment3D.TimePhase.DUSK
	_is_night = night_now
	var am: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null
	if am != null and am.has_method("play_music_state"):
		am.call("play_music_state", "night" if night_now else "day", 1.5)


func _refresh_active_voices() -> void:
	if listener == null:
		return
	var lpos: Vector3 = listener.global_position
	var candidates: Array[Dictionary] = []

	for s: Dictionary in _sources:
		var p: AudioStreamPlayer3D = s["player"] as AudioStreamPlayer3D
		if p == null or p.stream == null:
			continue
		var filt: String = str(s["filter"])
		var allowed: bool = (filt == "any") or (filt == "night" and _is_night) or (filt == "day" and not _is_night)
		var dist: float = p.global_position.distance_to(lpos)
		if allowed and dist <= float(s["max_distance"]):
			candidates.append({"player": p, "dist": dist})
		elif p.playing:
			p.stop()

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist"]) < float(b["dist"]))

	for i: int in range(candidates.size()):
		var p: AudioStreamPlayer3D = candidates[i]["player"] as AudioStreamPlayer3D
		if i < max_concurrent_sources:
			if not p.playing:
				p.play()
		else:
			if p.playing:
				p.stop()
