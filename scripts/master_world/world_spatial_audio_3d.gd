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

const HYSTERESIS_M: float = 1.0
const VOICE_FADE_SEC: float = 0.22
const SILENT_DB: float = -45.0

var listener: AudioListener3D = null
var _world: Node3D = null
var _sources: Array[Dictionary] = [] # [{ "id", "player", "filter", "max_distance", "base_volume_db", "target_node", "fade_tween", "fading_out" }]
var _update_accum: float = 0.0
var _is_night: bool = false
var _music_synced_once: bool = false
var _tearing_down: bool = false


func setup(world: Node3D) -> void:
	_tearing_down = false
	_world = world
	_setup_listener()
	_register_world_emitters()
	var am: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null
	if am != null and am.has_signal("sound_toggle_changed") and not am.is_connected("sound_toggle_changed", _on_sound_toggle_changed):
		am.connect("sound_toggle_changed", _on_sound_toggle_changed)
	if am != null and not am.shutdown_started.is_connected(teardown):
		am.shutdown_started.connect(teardown)
	_sync_time_phase()
	_refresh_active_voices()


func _exit_tree() -> void:
	teardown()


func teardown() -> void:
	if _tearing_down:
		return
	_tearing_down = true
	set_process(false)
	var am: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null
	if am != null:
		if am.shutdown_started.is_connected(teardown):
			am.shutdown_started.disconnect(teardown)
		if am.has_signal("sound_toggle_changed") and am.is_connected("sound_toggle_changed", _on_sound_toggle_changed):
			am.disconnect("sound_toggle_changed", _on_sound_toggle_changed)
		if am.has_method("cleanup_world_sfx"):
			am.call("cleanup_world_sfx")
	for s: Dictionary in _sources:
		var tw: Tween = s.get("fade_tween", null) as Tween
		if tw != null and is_instance_valid(tw):
			tw.kill()
		s["fade_tween"] = null
		s["fading_out"] = false
		var p: AudioStreamPlayer3D = s.get("player", null) as AudioStreamPlayer3D
		if p != null and is_instance_valid(p):
			if am != null:
				am.stop_and_release_player(p)
			else:
				p.stop()
				p.stream = null
	_sources.clear()
	if listener != null and is_instance_valid(listener):
		listener.clear_current()
	listener = null
	_world = null


func _on_sound_toggle_changed(_toggle_key: String, _enabled: bool) -> void:
	if _tearing_down:
		return
	_refresh_active_voices()


func _process(delta: float) -> void:
	if _tearing_down or _world == null:
		return
	var rig: Node3D = _world.get("camera_rig") as Node3D
	if listener != null and rig != null:
		# Place isometric listener at camera rig focal position (slightly elevated at y=2.5m)
		listener.global_position = rig.global_position + Vector3(0.0, 2.5, 0.0)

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


func get_source_positions() -> Dictionary:
	var out: Dictionary = {}
	for s: Dictionary in _sources:
		var p: AudioStreamPlayer3D = s["player"] as AudioStreamPlayer3D
		if p != null:
			out[str(s["id"])] = p.global_position
	return out


func _setup_listener() -> void:
	listener = AudioListener3D.new()
	listener.name = "IsometricAudioListener3D"
	add_child(listener)
	listener.make_current()


func _resolve_anchor_node(node_paths: Array) -> Node3D:
	if _world == null:
		return null
	for raw_path in node_paths:
		var npath: String = str(raw_path)
		if npath == "@first_vegetation_landmark":
			var veg: Node3D = _world.get_node_or_null("Vegetation") as Node3D
			if veg != null:
				for ch: Node in veg.get_children():
					var n3: Node3D = ch as Node3D
					if n3 != null and n3.global_position.length_squared() > 0.25:
						return n3
			continue
		var target: Node3D = _world.get_node_or_null(npath) as Node3D
		if target != null and is_instance_valid(target):
			return target
	return null


func _register_world_emitters() -> void:
	var specs: Array[Dictionary] = [
		{"id": "amb_stream",    "cat": "ambience", "nodes": ["Vegetation/WaterfallRocksCollision", "WaterSystem/Waterfall_NorthMid", "InterestPoints/Scenic_Waterfall", "WaterSystem/Bridges/Bridge_A1_Wood"], "filter": "any"},
		{"id": "amb_onsen",     "cat": "ambience", "nodes": ["Buildings/MainOnsenPool3D"],                                   "filter": "any"},
		{"id": "svc_tea_house", "cat": "services", "nodes": ["Buildings/WalkableTeaPavilion3D", "Buildings/TeaHouse3D"],     "filter": "any"},
		{"id": "svc_food_stall","cat": "services", "nodes": ["Buildings/WalkableRamenKitchen3D", "Buildings/FoodStall3D"],   "filter": "any"},
		{"id": "svc_watermill", "cat": "services", "nodes": ["Buildings/Watermill_A1", "Buildings/Watermill_NW"],            "filter": "any"},
		{"id": "svc_chime",     "cat": "services", "nodes": ["Buildings/ReceptionBooth3D"],                                  "filter": "any"},
		{"id": "amb_birds_day", "cat": "ambience", "nodes": ["Vegetation/Sakura_CenterOnsen", "@first_vegetation_landmark", "Buildings/Bathhouse_A1"], "filter": "day"},
		{"id": "amb_night_env", "cat": "ambience", "nodes": ["Buildings/KoiPond_A2", "WaterSystem/KoiPond_SE"],              "filter": "night"},
	]
	var am: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null
	var cat: Dictionary = am.call("get_catalog") if (am != null and am.has_method("get_catalog")) else {}

	for sp: Dictionary in specs:
		var target: Node3D = _resolve_anchor_node(sp["nodes"] as Array)
		# Never place an emitter at Vector3.ZERO when its real scene anchor does not exist.
		if target == null:
			continue
		var pos: Vector3 = target.global_position
		var sec: Dictionary = cat.get(str(sp["cat"]), {}) as Dictionary
		var entry: Dictionary = sec.get(str(sp["id"]), {}) as Dictionary
		var stem: String = str(entry.get("path_stem", ""))
		var stream: AudioStream = am.call("resolve_stream_for_stem", stem) if (am != null and am.has_method("resolve_stream_for_stem")) else null
		if stream != null and bool(entry.get("loop", true)) and am != null and am.has_method("enable_loop_if_supported"):
			am.call("enable_loop_if_supported", stream)

		var base_db: float = float(entry.get("volume_db", -12.0))
		var p := AudioStreamPlayer3D.new()
		p.name = "Spatial_%s" % str(sp["id"])
		p.bus = str(entry.get("bus", "Ambience"))
		p.unit_size = 5.5
		p.max_distance = float(entry.get("max_distance", 16.0))
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.volume_db = base_db
		p.stream = stream
		add_child(p)
		p.global_position = pos + Vector3(0.0, 1.0, 0.0)

		_sources.append({
			"id": str(sp["id"]),
			"player": p,
			"filter": str(sp["filter"]),
			"max_distance": p.max_distance,
			"base_volume_db": base_db,
			"target_node": target,
			"fade_tween": null,
			"fading_out": false,
		})


func _sync_time_phase() -> void:
	if _world == null:
		return
	var env_node: Node = _world.get("env_3d") as Node
	if env_node == null:
		env_node = _world.get_node_or_null("HybridEnvironment3D")
	var night_now: bool = false
	if env_node != null and env_node.get("current_phase") != null:
		var phase: int = int(env_node.get("current_phase"))
		night_now = (phase == HybridEnvironment3D.TimePhase.NIGHT or phase == HybridEnvironment3D.TimePhase.DUSK)
	_is_night = night_now
	var am: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null
	if am != null and am.has_method("play_music_state"):
		am.call("play_music_state", "night" if night_now else "day", 1.5)
		_music_synced_once = true


func _fade_in_source(s: Dictionary) -> void:
	if _tearing_down:
		return
	var p: AudioStreamPlayer3D = s["player"] as AudioStreamPlayer3D
	if p == null or p.stream == null:
		return
	var prev_tw: Tween = s.get("fade_tween", null) as Tween
	if prev_tw != null and is_instance_valid(prev_tw):
		prev_tw.kill()
	s["fading_out"] = false
	var target_db: float = float(s.get("base_volume_db", -12.0))
	if not p.playing:
		p.volume_db = SILENT_DB
		p.play()
	var tw: Tween = create_tween()
	tw.tween_property(p, "volume_db", target_db, VOICE_FADE_SEC)
	s["fade_tween"] = tw


func _fade_out_source(s: Dictionary) -> void:
	if _tearing_down:
		return
	var p: AudioStreamPlayer3D = s["player"] as AudioStreamPlayer3D
	if p == null or not p.playing:
		s["fading_out"] = false
		return
	if bool(s.get("fading_out", false)):
		return
	var prev_tw: Tween = s.get("fade_tween", null) as Tween
	if prev_tw != null and is_instance_valid(prev_tw):
		prev_tw.kill()
	s["fading_out"] = true
	var tw: Tween = create_tween()
	tw.tween_property(p, "volume_db", SILENT_DB, VOICE_FADE_SEC)
	tw.tween_callback(func() -> void:
		if _tearing_down:
			return
		if is_instance_valid(p):
			p.stop()
			p.volume_db = float(s.get("base_volume_db", -12.0))
		s["fading_out"] = false
		s["fade_tween"] = null
		# Immediately allow any waiting closer source to claim the newly freed slot.
		_refresh_active_voices()
	)
	s["fade_tween"] = tw


func _refresh_active_voices() -> void:
	if _tearing_down or listener == null:
		return
	var lpos: Vector3 = listener.global_position
	var candidates: Array[Dictionary] = []
	var am: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null

	for s: Dictionary in _sources:
		var p: AudioStreamPlayer3D = s["player"] as AudioStreamPlayer3D
		if p == null or p.stream == null:
			continue
		var tnode: Node3D = s.get("target_node", null) as Node3D
		if tnode != null and is_instance_valid(tnode):
			p.global_position = tnode.global_position + Vector3(0.0, 1.0, 0.0)
		var filt: String = str(s["filter"])
		var toggle_ok: bool = (am == null or not am.has_method("is_sound_enabled") or bool(am.call("is_sound_enabled", str(s["id"]))))
		var allowed: bool = toggle_ok and ((filt == "any") or (filt == "night" and _is_night) or (filt == "day" and not _is_night))
		var dist: float = p.global_position.distance_to(lpos)
		var was_active: bool = p.playing and not bool(s.get("fading_out", false))
		var max_d: float = float(s["max_distance"]) + (HYSTERESIS_M if was_active else 0.0)
		if allowed and dist <= max_d:
			# Apply ~1m hysteresis advantage to currently active voices so camera jitter never flaps slots.
			var eff_dist: float = maxf(0.0, dist - (HYSTERESIS_M if was_active else 0.0))
			candidates.append({"source": s, "eff_dist": eff_dist})
		elif p.playing:
			_fade_out_source(s)

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["eff_dist"]) < float(b["eff_dist"]))

	var desired_ids: Dictionary = {}
	var limit: int = mini(candidates.size(), max_concurrent_sources)
	for i: int in range(limit):
		var s: Dictionary = candidates[i]["source"] as Dictionary
		desired_ids[str(s["id"])] = true

	# Pass 1: Evict sources outside top-K first so slots are freed before new sources start.
	for i: int in range(limit, candidates.size()):
		var s: Dictionary = candidates[i]["source"] as Dictionary
		var p: AudioStreamPlayer3D = s["player"] as AudioStreamPlayer3D
		if p != null and p.playing:
			_fade_out_source(s)

	# Pass 2: Activate desired sources ONLY while total playing voices stays strictly <= max_concurrent_sources.
	var playing_now: int = get_active_spatial_count()
	for i: int in range(limit):
		var s: Dictionary = candidates[i]["source"] as Dictionary
		var p: AudioStreamPlayer3D = s["player"] as AudioStreamPlayer3D
		if p == null:
			continue
		if p.playing:
			if bool(s.get("fading_out", false)):
				# Reclaim a voice that was mid fade-out without increasing active count.
				_fade_in_source(s)
		elif playing_now < max_concurrent_sources:
			_fade_in_source(s)
			playing_now += 1
