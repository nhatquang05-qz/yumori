class_name SakuraTree3D
extends Node3D

## Production Hybrid 3D Sakura Tree controller — Yumori Stylized Organic 3D Vegetation Standard.
## Features:
## - Dual-LOD (LOD0 high-craft + LOD1 Android-optimized) with automatic camera-based switching
## - Smooth looping WindSway skeletal animation with per-tree randomized start phase
## - Live WindManager integration (speed, strength, 3D direction)
## - Falling sakura petals via GPUParticles3D with shared GPU resources
## - Dynamic shadow casting + Alpha Scissor / Alpha Hash material control
## - Trunk StaticBody3D collision + NavigationObstacle3D for 3D animal pathfinding

enum AlphaMode {
	ALPHA_SCISSOR = 0,
	ALPHA_HASH = 1,
}

enum LodMode {
	AUTO = 0,
	FORCE_LOD0 = 1,
	FORCE_LOD1 = 2,
}

const DEFAULT_ANIM_NAME: String = "WindSway"
const LOD_CHECK_INTERVAL_SEC: float = 0.25

@export_group("Wind & Animation")
@export var randomize_start_phase: bool = true
@export_range(0.0, 2.5, 0.05) var local_wind_speed_multiplier: float = 1.0
@export_range(0.0, 2.0, 0.05) var local_wind_strength_multiplier: float = 1.0

@export_group("Rendering & Materials")
@export var blossom_alpha_mode: AlphaMode = AlphaMode.ALPHA_SCISSOR:
	set(value):
		blossom_alpha_mode = value
		if is_node_ready():
			apply_blossom_alpha_mode(blossom_alpha_mode)
@export_range(0.1, 0.9, 0.01) var alpha_scissor_threshold: float = 0.45
@export_range(0.2, 2.0, 0.05) var alpha_hash_scale: float = 1.0
@export var cast_dynamic_shadows: bool = true

@export_group("Falling Petals (GPUParticles3D)")
@export var petals_enabled: bool = true
@export_range(0, 32, 1) var petal_amount_lod0: int = 10
@export_range(0, 16, 1) var petal_amount_lod1: int = 5

@export_group("LOD (Android Optimization)")
@export var lod_mode: LodMode = LodMode.AUTO:
	set(value):
		lod_mode = value
		if is_node_ready():
			_update_lod(true)
@export_range(8.0, 35.0, 0.5) var lod1_ortho_size_threshold: float = 18.5
@export_range(12.0, 60.0, 1.0) var lod1_distance_threshold: float = 26.0

@onready var lod0_root: Node3D = $LOD0
@onready var lod1_root: Node3D = $LOD1
@onready var petals_particles: GPUParticles3D = $SakuraPetals3D
@onready var trunk_collision: StaticBody3D = $TrunkCollision
@onready var nav_obstacle: NavigationObstacle3D = $NavObstacle

var active_lod: int = 0
var start_phase_sec: float = 0.0
var current_wind_speed: float = 1.0
var current_wind_strength: float = 1.0
var current_wind_dir: Vector3 = Vector3(1.0, 0.0, 0.35)

var _anim_lod0: AnimationPlayer = null
var _anim_lod1: AnimationPlayer = null
var _blossom_materials: Array[StandardMaterial3D] = []
var _petal_process_mat: ParticleProcessMaterial = null
var _wind_manager: Node = null
var _lod_timer: float = 0.0

static var _shared_petal_mesh: QuadMesh = null


func _ready() -> void:
	_setup_animations()
	_configure_meshes_and_materials()
	_setup_petals_particles()
	_update_lod(true)
	_auto_bind_wind_manager()


func _exit_tree() -> void:
	if _wind_manager != null and is_instance_valid(_wind_manager) and _wind_manager.has_method("unregister_foliage_3d"):
		_wind_manager.call("unregister_foliage_3d", self)
	_wind_manager = null


func _process(delta: float) -> void:
	if lod_mode == LodMode.AUTO:
		_lod_timer += delta
		if _lod_timer >= LOD_CHECK_INTERVAL_SEC:
			_lod_timer = 0.0
			_update_lod(false)


func bind_wind_manager(wm: Node) -> void:
	if _wind_manager != null and is_instance_valid(_wind_manager) and _wind_manager.has_method("unregister_foliage_3d"):
		_wind_manager.call("unregister_foliage_3d", self)
	_wind_manager = wm
	if _wind_manager != null and _wind_manager.has_method("register_foliage_3d"):
		_wind_manager.call("register_foliage_3d", self)


func apply_wind_state(speed_scale: float, strength: float, direction: Vector3) -> void:
	current_wind_speed = maxf(0.0, speed_scale * local_wind_speed_multiplier)
	current_wind_strength = maxf(0.0, strength * local_wind_strength_multiplier)
	if direction.length_squared() > 0.0001:
		current_wind_dir = direction.normalized()

	var effective_anim_speed: float = current_wind_speed * clampf(0.55 + current_wind_strength * 0.45, 0.0, 2.5)
	if current_wind_strength <= 0.001:
		effective_anim_speed = 0.0

	var active_player: AnimationPlayer = get_active_animation_player()
	if active_player != null:
		active_player.speed_scale = effective_anim_speed

	if _petal_process_mat != null:
		var wind_push: Vector3 = current_wind_dir * (0.28 + 0.55 * current_wind_strength)
		_petal_process_mat.gravity = Vector3(wind_push.x, -0.44, wind_push.z)
		_petal_process_mat.initial_velocity_min = 0.12 + 0.22 * current_wind_strength
		_petal_process_mat.initial_velocity_max = 0.28 + 0.45 * current_wind_strength


func apply_blossom_alpha_mode(mode: AlphaMode) -> void:
	for mat: StandardMaterial3D in _blossom_materials:
		if not is_instance_valid(mat):
			continue
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
		if mode == AlphaMode.ALPHA_HASH:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
			mat.alpha_hash_scale = alpha_hash_scale
		else:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			mat.alpha_scissor_threshold = alpha_scissor_threshold


func get_active_animation_player() -> AnimationPlayer:
	return _anim_lod0 if active_lod == 0 else _anim_lod1


func get_blossom_materials() -> Array[StandardMaterial3D]:
	return _blossom_materials


func set_lod_level(level: int) -> void:
	var target: int = 1 if level >= 1 else 0
	if target == active_lod and lod0_root.visible == (target == 0) and lod1_root.visible == (target == 1):
		return

	# Sync animation playback position seamlessly across LOD0 <-> LOD1
	var prev_player: AnimationPlayer = get_active_animation_player()
	var sync_pos: float = prev_player.current_animation_position if (prev_player != null and prev_player.is_playing()) else start_phase_sec

	active_lod = target
	lod0_root.visible = (active_lod == 0)
	lod1_root.visible = (active_lod == 1)

	if _anim_lod0 != null:
		_anim_lod0.active = (active_lod == 0)
		if active_lod == 0:
			_ensure_playing_at(_anim_lod0, sync_pos)
	if _anim_lod1 != null:
		_anim_lod1.active = (active_lod == 1)
		if active_lod == 1:
			_ensure_playing_at(_anim_lod1, sync_pos)

	if petals_particles != null:
		var target_amount: int = petal_amount_lod0 if active_lod == 0 else petal_amount_lod1
		petals_particles.emitting = petals_enabled and target_amount > 0
		if target_amount > 0 and petals_particles.amount != target_amount:
			petals_particles.amount = target_amount

	apply_wind_state(current_wind_speed / maxf(local_wind_speed_multiplier, 0.001), current_wind_strength / maxf(local_wind_strength_multiplier, 0.001), current_wind_dir)


func _setup_animations() -> void:
	_anim_lod0 = _find_animation_player(lod0_root)
	_anim_lod1 = _find_animation_player(lod1_root)

	var anim_len: float = _configure_anim_loop(_anim_lod0)
	var len1: float = _configure_anim_loop(_anim_lod1)
	if anim_len <= 0.0:
		anim_len = len1

	if randomize_start_phase and anim_len > 0.05:
		var rng := RandomNumberGenerator.new()
		var seed_val: int = int(get_instance_id()) ^ int(roundf(global_position.x * 131.0)) ^ int(roundf(global_position.z * 257.0))
		rng.seed = seed_val
		start_phase_sec = rng.randf_range(0.0, anim_len)
	else:
		start_phase_sec = 0.0

	if _anim_lod0 != null:
		_ensure_playing_at(_anim_lod0, start_phase_sec)
	if _anim_lod1 != null:
		_ensure_playing_at(_anim_lod1, start_phase_sec)
		_anim_lod1.active = false


func _configure_anim_loop(player: AnimationPlayer) -> float:
	if player == null:
		return 0.0
	var anim_list: PackedStringArray = player.get_animation_list()
	if anim_list.is_empty():
		return 0.0
	var target_name: String = DEFAULT_ANIM_NAME if anim_list.has(DEFAULT_ANIM_NAME) else anim_list[0]
	var anim: Animation = player.get_animation(target_name)
	if anim != null:
		anim.loop_mode = Animation.LOOP_LINEAR
		return anim.length
	return 0.0


func _ensure_playing_at(player: AnimationPlayer, time_sec: float) -> void:
	if player == null:
		return
	var anim_list: PackedStringArray = player.get_animation_list()
	if anim_list.is_empty():
		return
	var target_name: String = DEFAULT_ANIM_NAME if anim_list.has(DEFAULT_ANIM_NAME) else anim_list[0]
	player.play(target_name)
	var anim: Animation = player.get_animation(target_name)
	if anim != null and anim.length > 0.0:
		player.seek(fposmod(time_sec, anim.length), true)


func _configure_meshes_and_materials() -> void:
	_blossom_materials.clear()
	_configure_meshes_recursive(lod0_root)
	_configure_meshes_recursive(lod1_root)
	apply_blossom_alpha_mode(blossom_alpha_mode)


func _configure_meshes_recursive(node: Node) -> void:
	if node == null:
		return
	if node is GeometryInstance3D:
		var gi: GeometryInstance3D = node as GeometryInstance3D
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_dynamic_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var sm: StandardMaterial3D = mat as StandardMaterial3D
					var mname: String = sm.resource_name.to_lower()
					if mname.contains("blossoms") and not mname.contains("core"):
						# Duplicate once per tree so alpha mode toggles don't mutate unrelated instances unexpectedly
						var unique_sm: StandardMaterial3D = sm.duplicate() as StandardMaterial3D
						unique_sm.resource_name = sm.resource_name
						unique_sm.emission_enabled = false
						unique_sm.roughness = 0.86
						unique_sm.metallic_specular = 0.08
						mi.set_surface_override_material(s, unique_sm)
						_blossom_materials.append(unique_sm)
					elif mname.contains("blossom_core"):
						sm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
						sm.cull_mode = BaseMaterial3D.CULL_BACK
						sm.emission_enabled = false
						sm.roughness = 0.88
						sm.metallic_specular = 0.08
					else:
						sm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
						sm.cull_mode = BaseMaterial3D.CULL_BACK
	for child: Node in node.get_children():
		_configure_meshes_recursive(child)


func _setup_petals_particles() -> void:
	if petals_particles == null:
		return
	if _shared_petal_mesh == null:
		_shared_petal_mesh = _create_shared_petal_mesh()

	_petal_process_mat = ParticleProcessMaterial.new()
	_petal_process_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_petal_process_mat.emission_sphere_radius = 1.85
	_petal_process_mat.direction = Vector3(0.6, -0.8, 0.25)
	_petal_process_mat.spread = 38.0
	_petal_process_mat.gravity = Vector3(0.45, -0.44, 0.16)
	_petal_process_mat.initial_velocity_min = 0.20
	_petal_process_mat.initial_velocity_max = 0.48
	_petal_process_mat.angular_velocity_min = -95.0
	_petal_process_mat.angular_velocity_max = 95.0
	_petal_process_mat.damping_min = 0.15
	_petal_process_mat.damping_max = 0.35
	_petal_process_mat.scale_min = 0.08
	_petal_process_mat.scale_max = 0.14

	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.94, 0.97, 0.0))
	grad.add_point(0.18, Color(1.0, 0.88, 0.94, 0.95))
	grad.add_point(0.80, Color(0.98, 0.72, 0.84, 0.90))
	grad.set_color(3, Color(0.96, 0.65, 0.78, 0.0))
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	_petal_process_mat.color_ramp = grad_tex

	petals_particles.process_material = _petal_process_mat
	petals_particles.draw_pass_1 = _shared_petal_mesh
	petals_particles.amount = maxi(petal_amount_lod0, 1)
	petals_particles.lifetime = 4.2
	petals_particles.preprocess = 1.8
	petals_particles.fixed_fps = 30
	petals_particles.visibility_aabb = AABB(Vector3(-3.8, -3.5, -3.8), Vector3(7.6, 7.0, 7.6))
	petals_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	petals_particles.emitting = petals_enabled and petal_amount_lod0 > 0


static func _create_shared_petal_mesh() -> QuadMesh:
	const SIZE: int = 32
	var img: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var half: float = (float(SIZE) - 1.0) * 0.5
	for y: int in range(SIZE):
		var ny: float = (float(y) - half) / half  # -1..1
		for x: int in range(SIZE):
			var nx: float = (float(x) - half) / half  # -1..1
			# Soft stylized notched sakura petal shape
			var width_at_y: float = 0.68 * sqrt(maxf(0.0, 1.0 - ny * ny)) * (0.85 - 0.18 * ny)
			var notch: float = 0.24 * exp(-pow(nx / 0.22, 2.0)) if ny < -0.25 else 0.0
			var inside_y: float = (1.0 - notch) - absf(ny)
			var inside_x: float = width_at_y - absf(nx)
			var alpha: float = clampf(minf(inside_x, inside_y) * 5.0, 0.0, 1.0)
			var t: float = clampf((ny + 1.0) * 0.5, 0.0, 1.0)
			var col: Color = Color(1.0, 0.94, 0.97, alpha).lerp(Color(0.98, 0.62, 0.78, alpha), t)
			img.set_pixel(x, y, col)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.75
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.82, 0.90)
	mat.emission_energy_multiplier = 0.25

	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = mat
	return quad


func _update_lod(force: bool) -> void:
	if lod_mode == LodMode.FORCE_LOD0:
		set_lod_level(0)
		return
	if lod_mode == LodMode.FORCE_LOD1:
		set_lod_level(1)
		return

	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam == null:
		if force:
			set_lod_level(0)
		return

	var use_lod1: bool = false
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		use_lod1 = cam.size >= lod1_ortho_size_threshold
	else:
		use_lod1 = cam.global_position.distance_to(global_position) >= lod1_distance_threshold

	set_lod_level(1 if use_lod1 else 0)


func _auto_bind_wind_manager() -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var managers: Array[Node] = tree.get_nodes_in_group("wind_manager")
	if not managers.is_empty():
		bind_wind_manager(managers[0])


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node == null:
		return null
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child: Node in node.get_children():
		var found: AnimationPlayer = _find_animation_player(child)
		if found != null:
			return found
	return null
