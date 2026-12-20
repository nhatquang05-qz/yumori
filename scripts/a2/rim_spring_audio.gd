extends Node
## Two screen-space voices. Only the UV distance controls loudness, the
## orthographic camera height never enters the calculation.

const FADE_SECONDS := 0.90
const UPDATE_SECONDS := 0.125
var _rig: HybridCamera3D
var _garden: Node3D
var _springs: Array
var _audio: Node
var _voices: Array[Dictionary] = []
var _timer := 0.0


func setup(rig: HybridCamera3D, garden: Node3D, springs: Array) -> void:
	_rig = rig
	_garden = garden
	_springs = springs
	_audio = get_node("/root/AudioManager")
	_audio.shutdown_started.connect(teardown)
	_audio.sound_toggle_changed.connect(_on_toggle)
	for i in 2:
		var player := AudioStreamPlayer2D.new()
		player.name = "SpringVoice%d" % i
		player.bus = "Ambience"
		player.max_distance = 4096.0
		player.attenuation = 0.001
		player.panning_strength = 0.55
		add_child(player)
		_voices.append({"player":player,"id":"","gain":0.0,"from":0.0,"target":0.0,"age":0.0})


func _on_toggle(key: String, enabled: bool) -> void:
	if key == "amb_stream":
		_timer = 0.0
		if not enabled:
			for voice in _voices:
				_release(voice)


func _release(voice: Dictionary) -> void:
	if voice.id != "":
		_audio.stop_and_release_player(voice.player)
		voice.id = ""
		voice.gain = 0.0
		voice.target = 0.0


func _exit_tree() -> void:
	teardown()


func teardown() -> void:
	set_process(false)
	if is_instance_valid(_audio):
		if _audio.shutdown_started.is_connected(teardown):
			_audio.shutdown_started.disconnect(teardown)
			_audio.sound_toggle_changed.disconnect(_on_toggle)
		for voice in _voices:
			_release(voice)
	_voices.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		for voice in _voices:
			voice.player.stream_paused = true


func _process(delta: float) -> void:
	var suspended: bool = _audio.is_background_paused()
	for voice in _voices:
		if voice.player.stream_paused != suspended:
			voice.player.stream_paused = suspended
	if suspended:
		return
	_timer -= delta
	if _timer <= 0:
		_timer = UPDATE_SECONDS
		_refresh()
	for voice in _voices:
		if voice.id == "":
			continue
		voice.age = minf(FADE_SECONDS,voice.age+delta)
		voice.gain = lerpf(voice.from,voice.target,smoothstep(0,FADE_SECONDS,voice.age))
		voice.player.volume_db = linear_to_db(maxf(0.00001,voice.gain))
		if voice.age >= FADE_SECONDS and voice.target == 0.0:
			_release(voice)


func _refresh() -> void:
	var center := get_viewport().get_visible_rect().get_center()
	var local := _garden.to_local(_rig.screen_to_ground_xz(center,0.0))
	var focus := Vector2(local.x,local.z)
	var nearest := 11.0
	var source: Dictionary = {}
	var screen_x := center.x
	if _audio.is_sound_enabled("amb_stream"):
		for spring in _springs:
			var line: PackedVector2Array = spring.points
			for i in line.size()-1:
				var p := Geometry2D.get_closest_point_to_segment(focus,line[i],line[i+1])
				var d := focus.distance_to(p)
				if d < nearest:
					nearest = d
					source = spring.spec
					var pos := _garden.to_global(Vector3(p.x,0,p.y))
					screen_x = _rig.camera.unproject_position(pos).x
	var id: String = source.get("id","")
	var available: Dictionary = {}
	for voice in _voices:
		if voice.id == id:
			available = voice
		elif voice.id == "":
			if available.is_empty():
				available = voice
		else:
			_fade(voice,0.0)
	# A third jump during a crossfade waits for the first voice to retire.
	if id.is_empty() or available.is_empty():
		return
	var player: AudioStreamPlayer2D = available.player
	player.position = center + Vector2(clampf(screen_x-center.x,-center.x,center.x)*0.40,0)
	if available.id == "":
		available.id = id
		player.stream = load(source.file)
		player.volume_db = -100.0
		player.play()
	_fade(available,db_to_linear(source.max_db)*(1.0-smoothstep(3.0,11.0,nearest)))


func _fade(voice: Dictionary, target: float) -> void:
	if is_equal_approx(voice.target,target):
		return
	voice.from = voice.gain
	voice.target = target
	voice.age = 0.0
