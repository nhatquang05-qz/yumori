extends SceneTree

## Phase 4.4 Verification: AudioManager (5 Buses, Music State Crossfade, Silent-Safe Missing Assets,
## Background Pause, SettingsManager Integration, Event-Driven SFX & Spatial Audio 3D).

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Phase 4.4 Audio System Verification ===")
	var root: Window = get_root()
	var am: Node = root.get_node_or_null("AudioManager")
	var set_mgr: Node = root.get_node_or_null("SettingsManager")
	var econ: Node = root.get_node_or_null("EconomyManager")
	_assert(am != null and set_mgr != null and econ != null, "Missing AudioManager, SettingsManager, or EconomyManager.")
	if am == null or set_mgr == null or econ == null:
		_finish()
		return

	# 1. Verify all 5 audio buses exist
	for bname: String in ["Master", "Music", "Ambience", "SFX", "UI"]:
		_assert(AudioServer.get_bus_index(bname) != -1, "Missing audio bus: %s" % bname)

	# 2. Verify catalog loaded & silent-safe handling of missing OGG/WAV files
	var cat: Dictionary = am.call("get_catalog")
	_assert(cat.has("music") and cat.has("ambience") and cat.has("services") and cat.has("ui") and cat.has("gameplay"), "Audio catalog missing required categories.")
	var missing: Array[String] = am.call("get_missing_asset_stems")
	_assert(missing.size() >= 18, "Expected missing audio stems list to be populated accurately (got %d)." % missing.size())

	# 3. Music state transitions & no restart when same state is requested again (e.g. opening modal)
	var music_events: Array[String] = []
	am.music_state_changed.connect(func(st: String) -> void: music_events.append(st))
	am.call("play_music_state", "day", 0.5)
	am.call("play_music_state", "day", 0.5) # duplicate call must NOT re-emit or restart!
	am.call("play_music_state", "night", 0.5)
	am.call("play_music_state", "menu", 0.5)
	_assert(music_events == ["day", "night", "menu"], "Music state transitions mismatch: %s" % str(music_events))

	# 4. Event-driven UI & Gameplay SFX triggers
	var sfx_log: Array[String] = []
	am.sfx_triggered.connect(func(ev: String, _loaded: bool) -> void: sfx_log.append(ev))
	am.call("play_ui_sfx", "ui_click")
	am.call("play_ui_sfx", "ui_modal_open")
	am.call("play_ui_sfx", "ui_modal_close")
	econ.reset_to_new_game_defaults()
	econ.record_service_completed("service_reception", "aud_v1", Vector3.ZERO)
	_assert(sfx_log.has("ui_click") and sfx_log.has("ui_modal_open") and sfx_log.has("ui_modal_close"), "UI SFX events not triggered.")
	_assert(sfx_log.has("sfx_coins"), "EconomyManager service_revenue_earned did not trigger sfx_coins.")

	# 5. SettingsManager volume & mute integration + export/apply roundtrip
	set_mgr.call("set_music_volume", 0.55)
	set_mgr.call("set_sfx_volume", 0.70)
	set_mgr.call("set_ambience_volume", 0.40)
	set_mgr.call("set_muted", true)
	_assert(absf(float(am.call("get_bus_volume", "Music")) - 0.55) < 0.03, "Music bus volume mismatch.")
	_assert(absf(float(am.call("get_bus_volume", "Ambience")) - 0.40) < 0.03, "Ambience bus volume mismatch.")
	_assert(bool(am.call("is_bus_muted", "Master")), "Master mute not applied.")
	set_mgr.call("set_muted", false)
	_assert(not bool(am.call("is_bus_muted", "Master")), "Master unmute failed.")

	# 6. Background pause / resume
	am.call("set_background_paused", true)
	_assert(bool(am.call("is_background_paused")), "Background pause state not set.")
	am.call("set_background_paused", false)
	_assert(not bool(am.call("is_background_paused")), "Background resume state not cleared.")

	# 7. Spatial Audio 3D in MasterOnsenWorld
	var packed: PackedScene = load("res://scenes/master_world/master_onsen_world.tscn") as PackedScene
	var world: MasterOnsenWorld = packed.instantiate() as MasterOnsenWorld
	root.add_child(world)
	await physics_frame
	await process_frame
	_assert(world.spatial_audio != null and world.spatial_audio.listener != null, "WorldSpatialAudio3D or AudioListener3D missing.")
	_assert(world.spatial_audio.get_registered_source_count() >= 8, "Expected >= 8 spatial 3D audio emitters.")
	_assert(world.spatial_audio.get_active_spatial_count() <= world.spatial_audio.max_concurrent_sources, "Spatial concurrent voice cap violated!")

	world.queue_free()
	await process_frame
	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL PHASE 4.4 AUDIO SYSTEM CHECKS PASSED.")
		quit(0)
	else:
		printerr("AUDIO SYSTEM FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
		quit(1)
