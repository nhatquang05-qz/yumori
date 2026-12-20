class_name HybridEnvironment3D
extends Node3D

## Dynamic 3D Environment controller for Yumori Hybrid 3D Vertical Slice.
## Drives DirectionalLight3D Day/Night cycle, WorldEnvironment ambient lighting,
## night OmniLight3D lanterns, emissive PBR materials, 3D CPUParticles3D steam,
## and registered AnimationPlayer tracks for animated 3D building parts.

signal time_phase_changed(phase_name: String)
signal lighting_changed(night: float, warmth: float)

enum TimePhase {
	MORNING,
	DAY,
	DUSK,
	NIGHT,
}

@export_range(10.0, 1200.0, 5.0) var cycle_duration_sec: float = 180.0
@export var auto_advance_time: bool = true

## Relative lengths of dawn, day, dusk and night. A2 assigns 2:7:3:3.
@export var phase_weights := Vector4(25,35,20,20):
	set(value):
		phase_weights = value.max(Vector4.ONE * 0.001)
@export_range(0.0,1.0,0.001) var time_normalized: float = 0.35
var current_phase: TimePhase = TimePhase.DAY
var night_factor: float = 0.0
var twilight_warmth := 0.0

var _light_elapsed := 0.0
var _sun_light: DirectionalLight3D = null
var _world_env: WorldEnvironment = null
var _night_lights: Array[OmniLight3D] = []
var _emissive_materials: Array[StandardMaterial3D] = []
var _building_anim_players: Array[AnimationPlayer] = []
var _steam_particles: CPUParticles3D = null


func setup(sun_light: DirectionalLight3D, world_env: WorldEnvironment) -> void:
	_sun_light = sun_light
	_world_env = world_env
	_update_lighting_from_time(true)


func _process(delta: float) -> void:
	if auto_advance_time and cycle_duration_sec > 0.0:
		time_normalized = fposmod(time_normalized + delta / cycle_duration_sec, 1.0)
		# Round a nearly complete cycle to midnight after repeated small deltas.
		if time_normalized > 1.0 - 1e-12:
			time_normalized = 0.0
		# Limit lighting changes to 10 Hz on the long gameplay cycle.
		# Keep the exact clock and phase boundaries even on short preview cycles.
		_light_elapsed += delta
		if _light_elapsed >= minf(0.10,cycle_duration_sec/9000.0) or _phase_at(time_normalized) != current_phase:
			_update_lighting_from_time(false)


func _phase_at(t: float) -> TimePhase:
	var pos := t * phase_weights.dot(Vector4.ONE) + 1e-10  # Ignore accumulated sub-frame error at a boundary.
	if pos < phase_weights.x:
		return TimePhase.MORNING
	if pos < phase_weights.x+phase_weights.y:
		return TimePhase.DAY
	if pos < phase_weights.x+phase_weights.y+phase_weights.z:
		return TimePhase.DUSK
	return TimePhase.NIGHT


func set_time_normalized(value: float) -> void:
	time_normalized = fposmod(value,1.0)
	_update_lighting_from_time(false)


func set_time_phase(phase: TimePhase) -> void:
	var w := phase_weights
	var start := 0.0
	for i in int(phase):
		start += w[i]
	var progress: float = [0.48,3.0/7.0,0.60,0.50][phase]
	time_normalized = (start + w[phase]*progress) / w.dot(Vector4.ONE)
	_update_lighting_from_time(false)


func register_night_light(light: OmniLight3D) -> void:
	if light != null and not _night_lights.has(light):
		_night_lights.append(light)
		_sync_night_elements()


func register_emissive_material(mat: StandardMaterial3D) -> void:
	if mat != null and not _emissive_materials.has(mat):
		mat.emission_enabled = true
		_emissive_materials.append(mat)
		_sync_night_elements()


func register_building_animation(player: AnimationPlayer) -> void:
	if player != null and not _building_anim_players.has(player):
		_building_anim_players.append(player)


func create_steam_particles(spawn_pos: Vector3) -> CPUParticles3D:
	if _steam_particles != null and is_instance_valid(_steam_particles):
		_steam_particles.position = spawn_pos
		return _steam_particles

	var particles := CPUParticles3D.new()
	particles.name = "HotSpringSteam3D"
	particles.position = spawn_pos
	particles.amount = 14
	particles.lifetime = 3.2
	particles.preprocess = 1.0
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = 1.1
	particles.direction = Vector3(0.0, 1.0, 0.0)
	particles.spread = 16.0
	particles.gravity = Vector3(0.08, 0.12, 0.0)
	particles.initial_velocity_min = 0.35
	particles.initial_velocity_max = 0.65

	var quad := QuadMesh.new()
	quad.size = Vector2(1.1, 1.1)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _create_soft_steam_texture()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.vertex_color_use_as_albedo = true
	quad.material = mat
	particles.mesh = quad

	var color_ramp := Gradient.new()
	color_ramp.offsets = PackedFloat32Array([0.0, 0.28, 1.0])
	color_ramp.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 0.99, 0.97, 0.34),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	particles.color = Color(1.0, 0.99, 0.97, 1.0)
	particles.color_ramp = color_ramp
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	add_child(particles)
	_steam_particles = particles
	return particles


func _update_lighting_from_time(force_emit: bool) -> void:
	var t: float = time_normalized
	_light_elapsed = 0.0
	var total := phase_weights.dot(Vector4.ONE)
	var dawn_end := phase_weights.x / total
	var dusk_start := (phase_weights.x+phase_weights.y) / total
	var dusk_end := 1.0 - phase_weights.w / total
	var previous_night := night_factor
	var previous_warmth := twilight_warmth
	var new_phase := _phase_at(t)
	# Transitions meet the same day and night endpoints, including at midnight.
	night_factor = 1.0 - smoothstep(0.0,dawn_end,t) + smoothstep(dusk_start,dusk_end,t)
	twilight_warmth = 4.0*night_factor*(1.0-night_factor)
	if new_phase == TimePhase.MORNING:
		twilight_warmth *= 0.45

	var sun_col := Color("fff8ec").lerp(Color("91a6dc"),night_factor).lerp(Color("ffbd87"),twilight_warmth)
	var sun_energy := lerpf(0.65,0.32,night_factor) + twilight_warmth*0.045
	var ambient_col := Color("c8d8ea").lerp(Color("848fba"),night_factor).lerp(Color("e7c4b4"),twilight_warmth*0.63)
	var ambient_energy := lerpf(0.38,0.48,night_factor)

	if _sun_light != null:
		_sun_light.light_color = sun_col
		_sun_light.light_energy = sun_energy
		var pitch: float = lerpf(-38.0, -62.0, sin(minf(t,dusk_end) / dusk_end * PI))
		var yaw := lerpf(-40.0,56.0,t/dusk_end) if t < dusk_end else lerpf(56.0,-40.0,smoothstep(dusk_end,1.0,t))
		_sun_light.rotation_degrees = Vector3(pitch, yaw, 0.0)

	if _world_env != null and _world_env.environment != null:
		_world_env.environment.ambient_light_color = ambient_col
		_world_env.environment.ambient_light_energy = ambient_energy

	var phase_changed := new_phase != current_phase
	current_phase = new_phase
	if force_emit or night_factor != previous_night or twilight_warmth != previous_warmth:
		_sync_night_elements()
		lighting_changed.emit(night_factor,twilight_warmth)

	if phase_changed or force_emit:
		time_phase_changed.emit(_phase_to_name(current_phase))


func _sync_night_elements() -> void:
	var glow: float = smoothstep(0.20, 0.85, night_factor)
	for light: OmniLight3D in _night_lights:
		if is_instance_valid(light):
			light.visible = glow > 0.01
			light.light_energy = glow * 2.2
	for mat: StandardMaterial3D in _emissive_materials:
		if is_instance_valid(mat):
			mat.emission_energy_multiplier = glow * 2.4


func _create_soft_steam_texture() -> ImageTexture:
	const SIZE: int = 64
	var img: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var center: float = (float(SIZE) - 1.0) * 0.5
	var max_r: float = float(SIZE) * 0.45
	for y: int in range(SIZE):
		var dy: float = float(y) - center
		for x: int in range(SIZE):
			var dx: float = float(x) - center
			var d: float = sqrt(dx * dx + dy * dy) / max_r
			var a: float = 0.0 if d >= 1.0 else (1.0 - d) * (1.0 - d) * (3.0 - 2.0 * (1.0 - d))
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func _phase_to_name(phase: TimePhase) -> String:
	match phase:
		TimePhase.MORNING:
			return "morning"
		TimePhase.DAY:
			return "day"
		TimePhase.DUSK:
			return "dusk"
		TimePhase.NIGHT:
			return "night"
	return "day"
