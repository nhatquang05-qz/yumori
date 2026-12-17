class_name LivingSakura25D
extends Node3D

## Phase 2.7 Living Artwork Sakura Tree — Unified Natural Wind Field (Cats & Soup calm breeze).
## Uses Yumori's official dec_sakura.png decomposed verbatim into 5 depth-layered subdivided
## textured meshes (16x16 quads) that share ONE unified deformation field:
##  - Root displacement strictly 0.0 (locked to ground)
##  - Smooth monotonic cantilever bend from root to canopy (0.5-1.5% tree height, ~0.5-1.5 deg)
##  - Slow calm sway period (5-8s, default 6.5s)
##  - Zero independent layer animation, zero inter-layer phase offset, zero scale/squash/float
##  - Random phase ONLY between different trees (never between layers of the same tree)
##  - Exact original artwork when wind_strength == 0.0
##  - Independent GPUParticles3D falling petals, soft dynamic ground shadows, collision & NavObstacle.

const UNIFIED_SHADER_PATH: String = "res://shaders/living_artwork/living_sakura_unified.gdshader"

const LAYER_CONFIGS: Array[Dictionary] = [
	{
		"name": "Layer0_TrunkGround",
		"path": "res://assets/living_artwork/sakura/sakura_layer0_trunk_ground.png",
		"z_offset": 0.0,
		"shadow": true,
	},
	{
		"name": "Layer1_CanopyBack",
		"path": "res://assets/living_artwork/sakura/sakura_layer1_canopy_back.png",
		"z_offset": -0.012,
		"shadow": true,
	},
	{
		"name": "Layer2_BranchLeft",
		"path": "res://assets/living_artwork/sakura/sakura_layer2_branch_left.png",
		"z_offset": 0.008,
		"shadow": true,
	},
	{
		"name": "Layer3_BranchRight",
		"path": "res://assets/living_artwork/sakura/sakura_layer3_branch_right.png",
		"z_offset": 0.012,
		"shadow": true,
	},
	{
		"name": "Layer4_CanopyFront",
		"path": "res://assets/living_artwork/sakura/sakura_layer4_canopy_front.png",
		"z_offset": 0.018,
		"shadow": false,
	},
]

@export var tree_width: float = 4.4
@export var isometric_yaw_deg: float = 45.0
@export var randomize_phase: bool = true
@export_range(0.005, 0.015, 0.001) var canopy_displacement_ratio: float = 0.011
@export_range(5.0, 8.0, 0.25) var sway_period_sec: float = 6.5
@export_range(0.65, 0.85, 0.01) var root_anchor_uv_y: float = 0.76
@export var petals_enabled: bool = true
@export_range(0, 24, 1) var petal_amount: int = 10

@onready var layers_root: Node3D = $LayersRoot
@onready var petals_particles: GPUParticles3D = $SakuraPetals3D
@onready var trunk_collision: StaticBody3D = $TrunkCollision
@onready var nav_obstacle: NavigationObstacle3D = $NavObstacle

var random_phase: float = 0.0
var layer_meshes: Array[MeshInstance3D] = []
var layer_materials: Array[ShaderMaterial] = []

var _wind_manager: Node = null
var _petal_process_mat: ParticleProcessMaterial = null

static var _shared_petal_mesh: QuadMesh = null
static var _shared_shadow_mat: StandardMaterial3D = null


func _ready() -> void:
	_init_random_phase()
	_build_layers()
	_setup_contact_shadow()
	_setup_petals()
	_auto_bind_wind_manager()


func _exit_tree() -> void:
	if _wind_manager != null and is_instance_valid(_wind_manager) and _wind_manager.has_method("unregister_foliage_3d"):
		_wind_manager.call("unregister_foliage_3d", self)
	_wind_manager = null


func apply_wind_state(speed_scale: float, strength: float, direction: Vector3) -> void:
	var s: float = maxf(0.0, speed_scale)
	var st: float = maxf(0.0, strength)
	var dir_sign: float = -1.0 if direction.x < -0.05 else 1.0
	for mat: ShaderMaterial in layer_materials:
		if is_instance_valid(mat):
			mat.set_shader_parameter("wind_speed", s)
			mat.set_shader_parameter("wind_strength", st)
			mat.set_shader_parameter("wind_dir_sign", dir_sign)
	if _petal_process_mat != null:
		var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.001 else Vector3.RIGHT
		var push: Vector3 = dir * (0.28 + 0.52 * st)
		_petal_process_mat.gravity = Vector3(push.x, -0.42, push.z)


func set_wind_override(strength: float, speed: float = 1.0) -> void:
	apply_wind_state(speed, strength, Vector3(1.0, 0.0, 0.35))


func _init_random_phase() -> void:
	if not randomize_phase:
		random_phase = 0.0
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(get_instance_id()) ^ int(roundf(global_position.x * 131.0)) ^ int(roundf(global_position.z * 257.0))
	random_phase = rng.randf_range(0.0, PI * 1.2)


func _build_layers() -> void:
	layers_root.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)
	layer_meshes.clear()
	layer_materials.clear()

	var shader: Shader = load(UNIFIED_SHADER_PATH) as Shader

	# Original dec_sakura.png aspect ratio: 288 x 260
	# Build subdivided 16x16 mesh directly at real world size (scale = 1, 1, 1)
	# so shader displacement matches exact % of tree_height with zero scale amplification.
	var tree_height: float = tree_width * (260.0 / 288.0)
	var unified_mesh: ArrayMesh = LivingArtworkProp3D.build_subdivided_quad(tree_width, tree_height, 16, 16)

	for cfg: Dictionary in LAYER_CONFIGS:
		var path: String = str(cfg["path"])
		if not ResourceLoader.exists(path):
			push_warning("LivingSakura25D: Missing layer texture %s" % path)
			continue
		var tex: Texture2D = load(path) as Texture2D
		if tex == null:
			continue

		var mi := MeshInstance3D.new()
		mi.name = str(cfg["name"])
		mi.mesh = unified_mesh
		mi.scale = Vector3.ONE
		mi.position = Vector3(0.0, 0.0, float(cfg["z_offset"]))
		mi.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if bool(cfg["shadow"])
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)

		# Unified wind parameters: IDENTICAL across every layer of this tree (zero inter-layer slip!)
		var smat := ShaderMaterial.new()
		smat.shader = shader
		smat.set_shader_parameter("albedo_texture", tex)
		smat.set_shader_parameter("wind_strength", 1.0)
		smat.set_shader_parameter("wind_speed", 1.0)
		smat.set_shader_parameter("wind_dir_sign", 1.0)
		smat.set_shader_parameter("tree_height", tree_height)
		smat.set_shader_parameter("canopy_displacement_ratio", canopy_displacement_ratio)
		smat.set_shader_parameter("sway_period_sec", sway_period_sec)
		smat.set_shader_parameter("random_phase", random_phase)
		smat.set_shader_parameter("horizontal_phase_lag", 0.0)
		smat.set_shader_parameter("root_anchor_uv_y", root_anchor_uv_y)
		smat.set_shader_parameter("alpha_scissor", 0.42)

		mi.material_override = smat
		layers_root.add_child(mi)
		layer_meshes.append(mi)
		layer_materials.append(smat)

	if petals_particles != null:
		petals_particles.position = Vector3(0.0, tree_height * 0.68, 0.0)


func _setup_contact_shadow() -> void:
	if get_node_or_null("ContactShadow") != null:
		return
	if _shared_shadow_mat == null:
		_shared_shadow_mat = LivingArtworkProp3D.create_soft_contact_shadow_material()
	var sh := MeshInstance3D.new()
	sh.name = "ContactShadow"
	var quad := PlaneMesh.new()
	quad.size = Vector2(tree_width * 0.85, tree_width * 0.56)
	sh.mesh = quad
	sh.material_override = _shared_shadow_mat
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sh.position = Vector3(0.0, 0.02, 0.0)
	sh.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)
	add_child(sh)


func _setup_petals() -> void:
	if petals_particles == null:
		return
	if _shared_petal_mesh == null:
		_shared_petal_mesh = SakuraTree3D._create_shared_petal_mesh()

	_petal_process_mat = ParticleProcessMaterial.new()
	_petal_process_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_petal_process_mat.emission_sphere_radius = tree_width * 0.38
	_petal_process_mat.direction = Vector3(0.65, -0.75, 0.25)
	_petal_process_mat.spread = 38.0
	_petal_process_mat.gravity = Vector3(0.45, -0.42, 0.16)
	_petal_process_mat.initial_velocity_min = 0.18
	_petal_process_mat.initial_velocity_max = 0.44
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
	petals_particles.amount = maxi(petal_amount, 1)
	petals_particles.lifetime = 4.2
	petals_particles.preprocess = 1.8
	petals_particles.fixed_fps = 30
	petals_particles.visibility_aabb = AABB(Vector3(-3.8, -3.5, -3.8), Vector3(7.6, 7.0, 7.6))
	petals_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	petals_particles.emitting = petals_enabled and petal_amount > 0


func _auto_bind_wind_manager() -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var managers: Array[Node] = tree.get_nodes_in_group("wind_manager")
	if not managers.is_empty():
		_wind_manager = managers[0]
		if _wind_manager.has_method("register_foliage_3d"):
			_wind_manager.call("register_foliage_3d", self)
