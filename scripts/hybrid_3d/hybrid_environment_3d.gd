class_name HybridEnvironment3D
extends Node3D

## Dynamic 3D Environment controller for Yumori Hybrid 3D Vertical Slice.
## Drives DirectionalLight3D Day/Night cycle, WorldEnvironment ambient lighting,
## night OmniLight3D lanterns, emissive PBR materials, 3D CPUParticles3D steam,
## and registered AnimationPlayer tracks for animated 3D building parts.

signal time_phase_changed(phase_name: String)

enum TimePhase {
	MORNING,
	DAY,
	DUSK,
	NIGHT,
}

@export_range(10.0, 1200.0, 5.0) var cycle_duration_sec: float = 180.0
@export var auto_advance_time: bool = true

var time_normalized: float = 0.35
var current_phase: TimePhase = TimePhase.DAY
var night_factor: float = 0.0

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
		_update_lighting_from_time(false)


func set_time_phase(phase: TimePhase) -> void:
	match phase:
		TimePhase.MORNING:
			time_normalized = 0.12
		TimePhase.DAY:
			time_normalized = 0.40
		TimePhase.DUSK:
			time_normalized = 0.72
		TimePhase.NIGHT:
			time_normalized = 0.90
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
	var sun_col: Color
	var sun_energy: float
	var ambient_col: Color
	var ambient_energy: float
	var new_phase: TimePhase

	if t < 0.25:
		var w: float = t / 0.25
		sun_col = Color("#ffdfb8").lerp(Color("#fff6e8"), w)
		sun_energy = lerpf(0.45, 0.62, w)
		ambient_col = Color("#9aa8cc").lerp(Color("#bfd0e4"), w)
		ambient_energy = lerpf(0.30, 0.38, w)
		night_factor = lerpf(0.30, 0.0, w)
		new_phase = TimePhase.MORNING
	elif t < 0.60:
		sun_col = Color("#fff8ec")
		sun_energy = 0.65
		ambient_col = Color("#c8d8ea")
		ambient_energy = 0.38
		night_factor = 0.0
		new_phase = TimePhase.DAY
	elif t < 0.80:
		var w: float = (t - 0.60) / 0.20
		sun_col = Color("#ffbfa0").lerp(Color("#c97686"), w)
		sun_energy = lerpf(0.58, 0.28, w)
		ambient_col = Color("#b892a8").lerp(Color("#5b649c"), w)
		ambient_energy = lerpf(0.36, 0.32, w)
		night_factor = lerpf(0.15, 0.90, w)
		new_phase = TimePhase.DUSK
	else:
		sun_col = Color("#7486cc")
		sun_energy = 0.22
		ambient_col = Color("#4d5894")
		ambient_energy = 0.34
		night_factor = 1.0
		new_phase = TimePhase.NIGHT

	if _sun_light != null:
		_sun_light.light_color = sun_col
		_sun_light.light_energy = sun_energy
		var pitch: float = lerpf(-38.0, -62.0, sin(clampf(t, 0.0, 0.8) / 0.8 * PI))
		var yaw: float = lerpf(-40.0, 80.0, t)
		_sun_light.rotation_degrees = Vector3(pitch, yaw, 0.0)

	if _world_env != null and _world_env.environment != null:
		_world_env.environment.ambient_light_color = ambient_col
		_world_env.environment.ambient_light_energy = ambient_energy

	_sync_night_elements()

	if new_phase != current_phase or force_emit:
		current_phase = new_phase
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
