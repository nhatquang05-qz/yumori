class_name LivingArtworkProp3D
extends Node3D

## Reusable 2.5D Living Artwork node for placing independent official HD Yumori artworks
## inside 3D Isometric Orthographic space (HybridCamera3D compatible).
## Preserves 100% original silhouette, colors, and proportions while adding:
##  - True 3D depth sorting (Z-buffer) & world coordinates
##  - Optional subdivided vertex-shader wind deformation (Maple, Bamboo, Hydrangea)
##  - Optional continuous water ripple/flow/waterfall shader (Creek, Falls, Hot Spring)
##  - Optional falling autumn leaf GPUParticles3D (for Maple)
##  - Dynamic shadow casting + soft ground contact shadow
##  - Optional StaticBody3D collision & NavigationObstacle3D

enum LivingMode {
	STATIC_ARTWORK = 0,
	LIVING_FOLIAGE = 1,    # Preserved untouched for Red Maple
	LIVING_WATER = 2,
	LIVING_WATERFALL = 3,
	LIVING_BAMBOO = 4,     # Continuous root-anchored stalk bend along shared wind
	LIVING_BUSH = 5,       # Fixed lower stems, ultra-gentle flower-tip motion
}

const VEG_SHADER_PATH: String = "res://shaders/living_artwork/living_vegetation_25d.gdshader"
const UNIFIED_SHADER_PATH: String = "res://shaders/living_artwork/living_sakura_unified.gdshader"
const WATER_SHADER_PATH: String = "res://shaders/living_artwork/living_water_25d.gdshader"

@export var texture_path: String = ""
@export var world_width: float = 3.2
@export var living_mode: LivingMode = LivingMode.STATIC_ARTWORK
@export var isometric_yaw_deg: float = 45.0
@export var lay_flat_on_ground: bool = false
@export var cast_dynamic_shadow: bool = true
@export var add_contact_shadow: bool = true
@export var contact_shadow_scale: float = 1.0
@export var collision_radius: float = 0.0
@export var nav_obstacle_radius: float = 0.0
@export var sway_amplitude: float = 0.07
@export var root_anchor_uv_y: float = 0.78
@export var emit_falling_leaves: bool = false
@export var leaf_color: Color = Color(0.92, 0.32, 0.16, 1.0)

var mesh_instance: MeshInstance3D = null
var shader_material: ShaderMaterial = null
var leaf_particles: GPUParticles3D = null
var random_phase: float = 0.0

var _wind_manager: Node = null
var _leaf_process_mat: ParticleProcessMaterial = null

static var _shared_contact_shadow_mat: StandardMaterial3D = null
static var _shared_leaf_mesh: QuadMesh = null


func _ready() -> void:
	if not texture_path.is_empty():
		setup_from_exports()


func _exit_tree() -> void:
	if _wind_manager != null and is_instance_valid(_wind_manager) and _wind_manager.has_method("unregister_foliage_3d"):
		_wind_manager.call("unregister_foliage_3d", self)
	_wind_manager = null


func setup_from_exports() -> bool:
	if texture_path.is_empty() or not ResourceLoader.exists(texture_path):
		push_warning("LivingArtworkProp3D: Missing artwork texture: %s" % texture_path)
		return false

	var tex: Texture2D = load(texture_path) as Texture2D
	if tex == null:
		return false

	var tex_w: float = maxf(float(tex.get_width()), 1.0)
	var tex_h: float = maxf(float(tex.get_height()), 1.0)
	var world_h: float = world_width * (tex_h / tex_w)

	if mesh_instance == null:
		mesh_instance = MeshInstance3D.new()
		mesh_instance.name = "ArtworkMesh"
		add_child(mesh_instance)

	var is_subdivided: bool = (
		living_mode == LivingMode.LIVING_FOLIAGE
		or living_mode == LivingMode.LIVING_BAMBOO
		or living_mode == LivingMode.LIVING_BUSH
	)
	var sub_x: int = 14 if is_subdivided else 2
	var sub_y: int = 16 if is_subdivided else 2

	if lay_flat_on_ground:
		var pmesh := PlaneMesh.new()
		pmesh.size = Vector2(world_width, world_h)
		pmesh.subdivide_width = 4
		pmesh.subdivide_depth = 4
		mesh_instance.mesh = pmesh
		mesh_instance.position = Vector3(0.0, 0.03, 0.0)
		mesh_instance.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)
	else:
		mesh_instance.mesh = build_subdivided_quad(world_width, world_h, sub_x, sub_y)
		mesh_instance.position = Vector3.ZERO
		mesh_instance.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)

	mesh_instance.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if (cast_dynamic_shadow and not lay_flat_on_ground)
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)

	var rng := RandomNumberGenerator.new()
	rng.seed = int(get_instance_id()) ^ int(roundf(global_position.x * 97.0)) ^ int(roundf(global_position.z * 193.0))
	random_phase = rng.randf_range(0.0, PI * 1.2)

	match living_mode:
		LivingMode.LIVING_FOLIAGE:
			var smat := ShaderMaterial.new()
			smat.shader = load(VEG_SHADER_PATH) as Shader
			smat.set_shader_parameter("albedo_texture", tex)
			smat.set_shader_parameter("use_wind_mask", false)
			smat.set_shader_parameter("wind_strength", 1.0)
			smat.set_shader_parameter("wind_speed", 1.0)
			smat.set_shader_parameter("sway_amplitude", sway_amplitude)
			smat.set_shader_parameter("flutter_amplitude", sway_amplitude * 0.25)
			smat.set_shader_parameter("random_phase", random_phase)
			smat.set_shader_parameter("root_anchor_uv_y", root_anchor_uv_y)
			smat.set_shader_parameter("alpha_cutoff", 0.42)
			shader_material = smat
			mesh_instance.material_override = smat
			_auto_bind_wind_manager()
		LivingMode.LIVING_BAMBOO:
			var smat := ShaderMaterial.new()
			smat.shader = load(UNIFIED_SHADER_PATH) as Shader
			smat.set_shader_parameter("albedo_texture", tex)
			smat.set_shader_parameter("wind_strength", 1.0)
			smat.set_shader_parameter("wind_speed", 1.0)
			smat.set_shader_parameter("wind_dir_sign", 1.0)
			smat.set_shader_parameter("tree_height", world_h)
			smat.set_shader_parameter("canopy_displacement_ratio", 0.013)
			smat.set_shader_parameter("sway_period_sec", 6.2)
			smat.set_shader_parameter("random_phase", random_phase)
			smat.set_shader_parameter("horizontal_phase_lag", 0.28)
			smat.set_shader_parameter("root_anchor_uv_y", 0.86)
			smat.set_shader_parameter("alpha_scissor", 0.42)
			shader_material = smat
			mesh_instance.material_override = smat
			_auto_bind_wind_manager()
		LivingMode.LIVING_BUSH:
			var smat := ShaderMaterial.new()
			smat.shader = load(UNIFIED_SHADER_PATH) as Shader
			smat.set_shader_parameter("albedo_texture", tex)
			smat.set_shader_parameter("wind_strength", 1.0)
			smat.set_shader_parameter("wind_speed", 1.0)
			smat.set_shader_parameter("wind_dir_sign", 1.0)
			smat.set_shader_parameter("tree_height", world_h)
			smat.set_shader_parameter("canopy_displacement_ratio", 0.0045)
			smat.set_shader_parameter("sway_period_sec", 7.2)
			smat.set_shader_parameter("random_phase", random_phase)
			smat.set_shader_parameter("horizontal_phase_lag", 0.0)
			smat.set_shader_parameter("root_anchor_uv_y", 0.50)
			smat.set_shader_parameter("alpha_scissor", 0.42)
			shader_material = smat
			mesh_instance.material_override = smat
			_auto_bind_wind_manager()
		LivingMode.LIVING_WATER, LivingMode.LIVING_WATERFALL:
			var smat := ShaderMaterial.new()
			smat.shader = load(WATER_SHADER_PATH) as Shader
			smat.set_shader_parameter("albedo_texture", tex)
			smat.set_shader_parameter("waterfall_mode", living_mode == LivingMode.LIVING_WATERFALL)
			smat.set_shader_parameter("flow_speed", 1.35 if living_mode == LivingMode.LIVING_WATERFALL else 1.05)
			smat.set_shader_parameter("ripple_strength", 0.0052 if living_mode == LivingMode.LIVING_WATERFALL else 0.0038)
			smat.set_shader_parameter("shimmer_strength", 0.14 if living_mode == LivingMode.LIVING_WATERFALL else 0.10)
			smat.set_shader_parameter("alpha_cutoff", 0.42)
			shader_material = smat
			mesh_instance.material_override = smat
		_:
			var std := StandardMaterial3D.new()
			std.albedo_texture = tex
			std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			std.alpha_scissor_threshold = 0.42
			std.cull_mode = BaseMaterial3D.CULL_DISABLED
			std.roughness = 0.90
			std.metallic_specular = 0.04
			std.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			mesh_instance.material_override = std

	if add_contact_shadow and not lay_flat_on_ground and get_node_or_null("ContactShadow") == null:
		_create_contact_shadow(world_width * 0.42 * contact_shadow_scale)

	if collision_radius > 0.05 and get_node_or_null("PropCollision") == null:
		var body := StaticBody3D.new()
		body.name = "PropCollision"
		var shape_node := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = collision_radius
		cyl.height = maxf(world_h * 0.55, 1.4)
		shape_node.shape = cyl
		shape_node.position = Vector3(0.0, cyl.height * 0.5, 0.0)
		body.add_child(shape_node)
		add_child(body)

	if nav_obstacle_radius > 0.05 and get_node_or_null("NavObstacle") == null:
		var obs := NavigationObstacle3D.new()
		obs.name = "NavObstacle"
		obs.radius = nav_obstacle_radius
		obs.height = 2.0
		obs.affect_navigation_mesh = true
		obs.carve_navigation_mesh = true
		obs.avoidance_enabled = true
		obs.position = Vector3(0.0, 0.5, 0.0)
		add_child(obs)

	if emit_falling_leaves and leaf_particles == null:
		_setup_falling_leaves(world_h)

	return true


func apply_wind_state(speed_scale: float, strength: float, direction: Vector3) -> void:
	if shader_material != null and (
		living_mode == LivingMode.LIVING_FOLIAGE
		or living_mode == LivingMode.LIVING_BAMBOO
		or living_mode == LivingMode.LIVING_BUSH
	):
		shader_material.set_shader_parameter("wind_speed", maxf(0.0, speed_scale))
		shader_material.set_shader_parameter("wind_strength", maxf(0.0, strength))
		if living_mode == LivingMode.LIVING_BAMBOO or living_mode == LivingMode.LIVING_BUSH:
			var sgn: float = -1.0 if direction.x < -0.05 else 1.0
			shader_material.set_shader_parameter("wind_dir_sign", sgn)
	if _leaf_process_mat != null:
		var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.001 else Vector3.RIGHT
		var push: Vector3 = dir * (0.28 + 0.50 * strength)
		_leaf_process_mat.gravity = Vector3(push.x, -0.46, push.z)


func _auto_bind_wind_manager() -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var managers: Array[Node] = tree.get_nodes_in_group("wind_manager")
	if not managers.is_empty():
		_wind_manager = managers[0]
		if _wind_manager.has_method("register_foliage_3d"):
			_wind_manager.call("register_foliage_3d", self)


func _create_contact_shadow(radius: float) -> void:
	if _shared_contact_shadow_mat == null:
		_shared_contact_shadow_mat = create_soft_contact_shadow_material()
	var sh := MeshInstance3D.new()
	sh.name = "ContactShadow"
	var quad := PlaneMesh.new()
	quad.size = Vector2(radius * 2.1, radius * 1.45)
	sh.mesh = quad
	sh.material_override = _shared_contact_shadow_mat
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sh.position = Vector3(0.0, 0.018, 0.0)
	sh.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)
	add_child(sh)


func _setup_falling_leaves(world_h: float) -> void:
	if _shared_leaf_mesh == null:
		_shared_leaf_mesh = _create_shared_leaf_mesh()
	leaf_particles = GPUParticles3D.new()
	leaf_particles.name = "FallingLeaves3D"
	leaf_particles.position = Vector3(0.0, world_h * 0.68, 0.0)
	_leaf_process_mat = ParticleProcessMaterial.new()
	_leaf_process_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_leaf_process_mat.emission_sphere_radius = world_width * 0.36
	_leaf_process_mat.direction = Vector3(0.65, -0.75, 0.2)
	_leaf_process_mat.spread = 35.0
	_leaf_process_mat.gravity = Vector3(0.45, -0.46, 0.16)
	_leaf_process_mat.initial_velocity_min = 0.18
	_leaf_process_mat.initial_velocity_max = 0.42
	_leaf_process_mat.angular_velocity_min = -110.0
	_leaf_process_mat.angular_velocity_max = 110.0
	_leaf_process_mat.scale_min = 0.09
	_leaf_process_mat.scale_max = 0.15

	var grad := Gradient.new()
	grad.set_color(0, Color(leaf_color.r, leaf_color.g, leaf_color.b, 0.0))
	grad.add_point(0.18, Color(leaf_color.r, leaf_color.g, leaf_color.b, 0.95))
	grad.add_point(0.80, Color(leaf_color.r * 0.9, leaf_color.g * 0.85, leaf_color.b * 0.8, 0.88))
	grad.set_color(3, Color(leaf_color.r * 0.8, leaf_color.g * 0.7, leaf_color.b * 0.6, 0.0))
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	_leaf_process_mat.color_ramp = grad_tex

	leaf_particles.process_material = _leaf_process_mat
	leaf_particles.draw_pass_1 = _shared_leaf_mesh
	leaf_particles.amount = 7
	leaf_particles.lifetime = 4.4
	leaf_particles.preprocess = 1.6
	leaf_particles.fixed_fps = 30
	leaf_particles.visibility_aabb = AABB(Vector3(-3.5, -3.5, -3.5), Vector3(7.0, 7.0, 7.0))
	leaf_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(leaf_particles)


static func build_subdivided_quad(width: float, height: float, sub_x: int, sub_y: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: int = maxi(sub_x, 1)
	var rows: int = maxi(sub_y, 1)
	var half_w: float = width * 0.5

	for iy: int in range(rows):
		var v0: float = float(iy) / float(rows)
		var v1: float = float(iy + 1) / float(rows)
		var y0: float = (1.0 - v0) * height
		var y1: float = (1.0 - v1) * height
		for ix: int in range(cols):
			var u0: float = float(ix) / float(cols)
			var u1: float = float(ix + 1) / float(cols)
			var x0: float = -half_w + u0 * width
			var x1: float = -half_w + u1 * width

			# Triangle 1
			st.set_normal(Vector3(0.0, 0.35, 0.937).normalized())
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(Vector3(x0, y0, 0.0))
			st.set_normal(Vector3(0.0, 0.35, 0.937).normalized())
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(Vector3(x1, y0, 0.0))
			st.set_normal(Vector3(0.0, 0.35, 0.937).normalized())
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(Vector3(x1, y1, 0.0))

			# Triangle 2
			st.set_normal(Vector3(0.0, 0.35, 0.937).normalized())
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(Vector3(x0, y0, 0.0))
			st.set_normal(Vector3(0.0, 0.35, 0.937).normalized())
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(Vector3(x1, y1, 0.0))
			st.set_normal(Vector3(0.0, 0.35, 0.937).normalized())
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(Vector3(x0, y1, 0.0))

	return st.commit()


static func create_soft_contact_shadow_material() -> StandardMaterial3D:
	const SIZE: int = 64
	var img: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var center: float = (float(SIZE) - 1.0) * 0.5
	var max_r: float = float(SIZE) * 0.46
	for y: int in range(SIZE):
		var dy: float = float(y) - center
		for x: int in range(SIZE):
			var dx: float = float(x) - center
			var d: float = sqrt(dx * dx + dy * dy) / max_r
			var a: float = 0.0 if d >= 1.0 else (1.0 - d) * (1.0 - d) * 0.22
			img.set_pixel(x, y, Color(0.10, 0.14, 0.10, a))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return mat


static func _create_shared_leaf_mesh() -> QuadMesh:
	const SIZE: int = 32
	var img: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var half: float = (float(SIZE) - 1.0) * 0.5
	for y: int in range(SIZE):
		var ny: float = (float(y) - half) / half
		for x: int in range(SIZE):
			var nx: float = (float(x) - half) / half
			var r: float = sqrt(nx * nx + ny * ny)
			var ang: float = atan2(ny, nx)
			# Stylized 5-point autumn maple leaf silhouette
			var lobe: float = 0.58 + 0.32 * cos(ang * 5.0)
			var alpha: float = clampf((lobe - r) * 5.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.80
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = mat
	return quad
