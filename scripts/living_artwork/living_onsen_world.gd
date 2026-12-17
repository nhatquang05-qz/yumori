class_name LivingOnsenWorld
extends Node3D

## Phase 2.7 — Hand-Painted 2.5D Living Artwork Onsen World (Cats & Soup-inspired, 100% Yumori Master Artboard).
## Retains Hybrid3D core systems:
##  - HybridCamera3D (fixed isometric orthographic camera with pan & zoom)
##  - 3D world coordinates, StaticBody3D collision, NavigationRegion3D + NavigationObstacle3D
##  - True 3D Z-buffer depth sorting & building placement slots
##  - Official 2D animated animals via HybridAnimal3D (untouched artwork & animations)
## Replaces environment visuals with independent HD hand-painted artworks in 3D space:
##  - Hand-painted tileable meadow grass with subtle wind wave shimmer (living_grass_ground.gdshader)
##  - Multi-layer LivingSakura25D (decomposed verbatim from dec_sakura.png, exact rest pose at wind=0)
##  - Living Maple (with falling leaves), Bamboo, Hydrangea, Waterfall, Creek, Hot Spring, Reception, Tea House, Guest House
##  - Continuous GPUParticles3D (sakura petals, maple leaves, ambient fireflies) + soft steam CPUParticles3D
##  - Soft lighting, dynamic shadows, and Day/Dusk/Night cycle (HybridEnvironment3D)

const HYBRID_ANIMAL_SCENE: String = "res://scenes/hybrid_3d/hybrid_animal_3d.tscn"
const LIVING_SAKURA_SCENE: String = "res://scenes/living_artwork/living_sakura_25d.tscn"
const GRASS_TILE_TEX: String = "res://assets/living_artwork/terrain/grass_meadow_tile.png"
const GRASS_GROUND_SHADER: String = "res://shaders/living_artwork/living_grass_ground.gdshader"

@onready var camera_rig: HybridCamera3D = $HybridCamera3D
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var env_3d: HybridEnvironment3D = $HybridEnvironment3D
@onready var wind_manager: WindManager = $WindManager
@onready var nav_region: NavigationRegion3D = $NavigationRegion3D
@onready var terrain_mesh: MeshInstance3D = $NavigationRegion3D/TerrainMesh
@onready var terrain_body: StaticBody3D = $NavigationRegion3D/TerrainMesh/TerrainBody
@onready var buildings_root: Node3D = $BuildingsRoot
@onready var water_root: Node3D = $WaterRoot
@onready var vegetation_root: Node3D = $VegetationRoot
@onready var props_root: Node3D = $PropsRoot
@onready var animals_root: Node3D = $AnimalsRoot
@onready var effects_root: Node3D = $EffectsRoot
@onready var hud_label: Label = $UILayer/HudLabel

var asset_registry: AssetRegistry = AssetRegistry.new()
var animal_database: AnimalDatabase = AnimalDatabase.new()
var spawned_animals: Array[HybridAnimal3D] = []
var living_sakuras: Array[LivingSakura25D] = []
var living_props: Array[LivingArtworkProp3D] = []
var building_slots: Dictionary = {}

var _grass_shader_mat: ShaderMaterial = null
var _fireflies: GPUParticles3D = null
var _phase_cycle_idx: int = 1  # DAY

var _wander_points: Array[Vector3] = [
	Vector3(-2.5, 0.0, 0.8),
	Vector3(1.8, 0.0, 0.6),
	Vector3(-1.4, 0.0, 3.4),
	Vector3(3.4, 0.0, 3.2),
	Vector3(-3.8, 0.0, -1.6),
	Vector3(3.8, 0.0, -1.8),
	Vector3(0.0, 0.0, 6.2),
]


func _ready() -> void:
	asset_registry.load_from_json()
	animal_database.load_from_json()

	_setup_handpainted_ground()
	_setup_living_water_features()
	_setup_buildings()
	_setup_living_vegetation()
	_setup_props_and_lanterns()
	_bake_navigation_3d()

	env_3d.setup(sun_light, world_env)
	env_3d.set_time_phase(HybridEnvironment3D.TimePhase.DAY)
	_apply_soft_daylight_calibration()
	env_3d.create_steam_particles(Vector3(0.4, 0.75, -3.2))
	_setup_ambient_fireflies()

	if wind_manager != null:
		wind_manager.register_foliage_3d(self)

	_spawn_resort_animals()
	_refresh_hud()


func _process(_delta: float) -> void:
	if _fireflies != null and env_3d != null:
		# Ambient fireflies gently appear during dusk & night (subtle low-count in daytime)
		_fireflies.emitting = env_3d.night_factor > 0.15 or env_3d.current_phase == HybridEnvironment3D.TimePhase.DUSK


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var ke: InputEventKey = event as InputEventKey
		match ke.keycode:
			KEY_1:
				# Wind = 0.0 -> verifies exact original hand-painted Sakura artwork at rest!
				wind_manager.set_wind_strength(0.0)
				wind_manager.set_wind_speed(0.0)
				_refresh_hud()
			KEY_2:
				wind_manager.set_wind_strength(1.0)
				wind_manager.set_wind_speed(1.0)
				_refresh_hud()
			KEY_3:
				wind_manager.set_wind_strength(1.8)
				wind_manager.set_wind_speed(1.65)
				_refresh_hud()
			KEY_T:
				_phase_cycle_idx = (_phase_cycle_idx + 1) % 4
				env_3d.set_time_phase(_phase_cycle_idx as HybridEnvironment3D.TimePhase)
				if _phase_cycle_idx == int(HybridEnvironment3D.TimePhase.DAY):
					_apply_soft_daylight_calibration()
				_refresh_hud()


func apply_wind_state(speed_scale: float, strength: float, direction: Vector3) -> void:
	if _grass_shader_mat != null:
		_grass_shader_mat.set_shader_parameter("wind_speed", maxf(0.0, speed_scale))
		_grass_shader_mat.set_shader_parameter("wind_strength", maxf(0.0, strength))
		_grass_shader_mat.set_shader_parameter("wind_dir_xz", Vector2(direction.x, direction.z))


func _setup_handpainted_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(30.0, 30.0)
	plane.subdivide_width = 12
	plane.subdivide_depth = 12
	terrain_mesh.mesh = plane

	if ResourceLoader.exists(GRASS_GROUND_SHADER) and ResourceLoader.exists(GRASS_TILE_TEX):
		_grass_shader_mat = ShaderMaterial.new()
		_grass_shader_mat.shader = load(GRASS_GROUND_SHADER) as Shader
		_grass_shader_mat.set_shader_parameter("grass_texture", load(GRASS_TILE_TEX))
		_grass_shader_mat.set_shader_parameter("uv_tile", Vector2(7.5, 7.5))
		_grass_shader_mat.set_shader_parameter("wind_strength", 1.0)
		_grass_shader_mat.set_shader_parameter("wind_speed", 1.0)
		terrain_mesh.material_override = _grass_shader_mat

	if terrain_body.get_child_count() == 0:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(30.0, 0.2, 30.0)
		col.shape = box
		col.position = Vector3(0.0, -0.1, 0.0)
		terrain_body.add_child(col)


func _setup_living_water_features() -> void:
	# Cascading waterfall at back of resort (upright rock cliff with continuous waterfall shader)
	_spawn_prop(
		water_root, "Waterfall", "res://assets/environment/water/env_water_falls.png",
		Vector3(-1.8, 0.0, -8.2), 5.2, LivingArtworkProp3D.LivingMode.LIVING_WATERFALL,
		false, true, 1.5, 1.8
	)
	# Flowing stone creek laid cleanly on the ground plane so animals are NEVER sliced by a vertical wall
	var creek := _spawn_prop(
		water_root, "FlowingCreek", "res://assets/environment/water/env_water_creek.png",
		Vector3(1.2, 0.0, 5.2), 5.8, LivingArtworkProp3D.LivingMode.LIVING_WATER,
		true, false, 0.0, 0.0
	)
	if creek.mesh_instance != null:
		creek.mesh_instance.position.y = 0.024

	# Koi pond laid cleanly on the ground plane beside Tea House
	var koi := _spawn_prop(
		water_root, "KoiPond", "res://assets/environment/water/env_water_koi.png",
		Vector3(6.8, 0.0, 4.2), 3.8, LivingArtworkProp3D.LivingMode.LIVING_WATER,
		true, false, 0.9, 1.1
	)
	if koi.mesh_instance != null:
		koi.mesh_instance.position.y = 0.026

	# Official wooden bridge laid cleanly over the creek so animals walk naturally across it
	var bridge := _spawn_prop(
		water_root, "WoodenBridge", "res://assets/decorations/dec_bridge.png",
		Vector3(1.2, 0.0, 4.9), 3.8, LivingArtworkProp3D.LivingMode.STATIC_ARTWORK,
		true, false, 0.0, 0.0
	)
	if bridge.mesh_instance != null:
		bridge.mesh_instance.position.y = 0.048


func _setup_buildings() -> void:
	# Independent HD official buildings placed at 3D building slots with collision + NavObstacle + night glow
	var specs: Array[Dictionary] = [
		{
			"id": "hot_spring",
			"path": "res://assets/buildings/bld_hot_spring_lv10.png",
			"pos": Vector3(0.4, 0.0, -3.8),
			"width": 5.8,
			"mode": LivingArtworkProp3D.LivingMode.LIVING_WATER,
			"col": 1.6,
			"nav": 2.1,
			"light_offset": Vector3(1.2, 1.8, 0.4),
		},
		{
			"id": "reception",
			"path": "res://assets/buildings/bld_reception_lv10.png",
			"pos": Vector3(-5.6, 0.0, 2.0),
			"width": 5.0,
			"mode": LivingArtworkProp3D.LivingMode.STATIC_ARTWORK,
			"col": 1.5,
			"nav": 1.9,
			"light_offset": Vector3(0.4, 1.6, 0.8),
		},
		{
			"id": "tea_house",
			"path": "res://assets/buildings/bld_tea_house_lv10.png",
			"pos": Vector3(5.8, 0.0, 0.8),
			"width": 4.8,
			"mode": LivingArtworkProp3D.LivingMode.STATIC_ARTWORK,
			"col": 1.4,
			"nav": 1.8,
			"light_offset": Vector3(-0.3, 1.6, 0.8),
		},
		{
			"id": "guest_house",
			"path": "res://assets/buildings/bld_guest_house_lv10.png",
			"pos": Vector3(6.2, 0.0, -5.4),
			"width": 5.4,
			"mode": LivingArtworkProp3D.LivingMode.STATIC_ARTWORK,
			"col": 1.6,
			"nav": 2.0,
			"light_offset": Vector3(0.0, 1.9, 0.9),
		},
	]

	for s: Dictionary in specs:
		var prop: LivingArtworkProp3D = _spawn_prop(
			buildings_root, "Building_" + str(s["id"]), str(s["path"]),
			s["pos"] as Vector3, float(s["width"]), int(s["mode"]) as LivingArtworkProp3D.LivingMode,
			false, true, float(s["col"]), float(s["nav"])
		)
		if str(s["id"]) == "hot_spring":
			var cs: Node = prop.get_node_or_null("ContactShadow")
			if cs != null:
				cs.queue_free()
		building_slots[str(s["id"])] = prop
		_attach_night_lantern_light(prop, s["light_offset"] as Vector3, 6.2)


func _setup_living_vegetation() -> void:
	# 4 Multi-layer LivingSakura25D trees (verbatim decomposed dec_sakura.png)
	var sakura_packed: PackedScene = load(LIVING_SAKURA_SCENE) as PackedScene
	var sakura_specs: Array[Dictionary] = [
		{"name": "Sakura_BackLeft", "pos": Vector3(-6.2, 0.0, -5.6), "w": 4.8},
		{"name": "Sakura_BackRight", "pos": Vector3(2.4, 0.0, -7.8), "w": 4.4},
		{"name": "Sakura_FrontLeft", "pos": Vector3(-5.8, 0.0, 6.4), "w": 4.2},
		{"name": "Sakura_East", "pos": Vector3(8.6, 0.0, -2.2), "w": 4.5},
	]
	if sakura_packed != null:
		for s: Dictionary in sakura_specs:
			var tree: LivingSakura25D = sakura_packed.instantiate() as LivingSakura25D
			tree.name = str(s["name"])
			tree.position = s["pos"] as Vector3
			tree.tree_width = float(s["w"])
			vegetation_root.add_child(tree)
			living_sakuras.append(tree)

	# 2 Living Red Maples with falling autumn leaves
	for m_spec: Dictionary in [
		{"name": "Maple_SE", "pos": Vector3(7.4, 0.0, 6.2), "w": 4.3},
		{"name": "Maple_W", "pos": Vector3(-8.4, 0.0, -1.8), "w": 4.1},
	]:
		var maple := _spawn_prop(
			vegetation_root, str(m_spec["name"]), "res://assets/decorations/dec_maple.png",
			m_spec["pos"] as Vector3, float(m_spec["w"]), LivingArtworkProp3D.LivingMode.LIVING_FOLIAGE,
			false, true, 0.48, 0.78, true
		)
		maple.sway_amplitude = 0.08

	# 3 Living Bamboo groves (continuous root-anchored bend along global wind, zero rubbery bobbing)
	for b_spec: Dictionary in [
		{"name": "Bamboo_NW", "pos": Vector3(-5.0, 0.0, -9.0), "w": 3.8},
		{"name": "Bamboo_W", "pos": Vector3(-8.6, 0.0, -6.2), "w": 3.5},
		{"name": "Bamboo_NE", "pos": Vector3(5.4, 0.0, -8.8), "w": 3.8},
	]:
		_spawn_prop(
			vegetation_root, str(b_spec["name"]), "res://assets/decorations/dec_bamboo.png",
			b_spec["pos"] as Vector3, float(b_spec["w"]), LivingArtworkProp3D.LivingMode.LIVING_BAMBOO,
			false, true, 0.45, 0.65
		)

	# 4 Living Hydrangea bushes (base & lower stems fixed, only ultra-gentle upper flower-tip sway)
	for h_spec: Dictionary in [
		{"name": "Hydrangea_1", "pos": Vector3(-3.0, 0.0, -2.4), "w": 1.8},
		{"name": "Hydrangea_2", "pos": Vector3(3.4, 0.0, -3.2), "w": 1.9},
		{"name": "Hydrangea_3", "pos": Vector3(-3.6, 0.0, 5.2), "w": 1.7},
		{"name": "Hydrangea_4", "pos": Vector3(4.6, 0.0, 4.4), "w": 1.8},
	]:
		_spawn_prop(
			vegetation_root, str(h_spec["name"]), "res://assets/decorations/dec_hydrangea.png",
			h_spec["pos"] as Vector3, float(h_spec["w"]), LivingArtworkProp3D.LivingMode.LIVING_BUSH,
			false, true, 0.0, 0.0
		)


func _setup_props_and_lanterns() -> void:
	# Cozy Japanese garden stone lanterns with night OmniLight3D
	for l_spec: Dictionary in [
		{"name": "StoneLantern_1", "path": "res://assets/decorations/dec_stone_lantern.png", "pos": Vector3(-2.6, 0.0, -0.8), "w": 1.45},
		{"name": "StoneLantern_2", "path": "res://assets/decorations/dec_stone_lantern.png", "pos": Vector3(3.0, 0.0, 2.2), "w": 1.45},
		{"name": "HangingLantern_1", "path": "res://assets/decorations/dec_lantern.png", "pos": Vector3(-2.8, 0.0, 4.2), "w": 1.35},
	]:
		var lamp := _spawn_prop(
			props_root, str(l_spec["name"]), str(l_spec["path"]),
			l_spec["pos"] as Vector3, float(l_spec["w"]), LivingArtworkProp3D.LivingMode.STATIC_ARTWORK,
			false, true, 0.30, 0.45
		)
		_attach_night_lantern_light(lamp, Vector3(0.0, 1.15, 0.25), 5.2)

	# Rocks, Bench, Fence, Jizo
	_spawn_prop(props_root, "GardenRocks_1", "res://assets/decorations/dec_rocks.png", Vector3(-4.6, 0.0, -3.4), 2.2, LivingArtworkProp3D.LivingMode.STATIC_ARTWORK, false, true, 0.5, 0.7)
	_spawn_prop(props_root, "WoodenBench", "res://assets/decorations/dec_bench.png", Vector3(3.6, 0.0, -0.4), 2.0, LivingArtworkProp3D.LivingMode.STATIC_ARTWORK, false, true, 0.45, 0.65)
	_spawn_prop(props_root, "BambooFence", "res://assets/decorations/dec_fence.png", Vector3(-0.6, 0.0, 7.6), 3.0, LivingArtworkProp3D.LivingMode.STATIC_ARTWORK, false, true, 0.0, 0.0)
	_spawn_prop(props_root, "JizoStatue", "res://assets/decorations/dec_jizo.png", Vector3(-4.2, 0.0, -6.2), 1.5, LivingArtworkProp3D.LivingMode.STATIC_ARTWORK, false, true, 0.35, 0.5)


func _spawn_prop(
	parent: Node3D,
	node_name: String,
	tex_path: String,
	pos: Vector3,
	width: float,
	mode: LivingArtworkProp3D.LivingMode,
	flat: bool,
	shadow: bool,
	col_r: float,
	nav_r: float,
	leaves: bool = false
) -> LivingArtworkProp3D:
	var prop := LivingArtworkProp3D.new()
	prop.name = node_name
	prop.position = pos
	prop.texture_path = tex_path
	prop.world_width = width
	prop.living_mode = mode
	prop.lay_flat_on_ground = flat
	prop.cast_dynamic_shadow = shadow
	prop.collision_radius = col_r
	prop.nav_obstacle_radius = nav_r
	prop.emit_falling_leaves = leaves
	parent.add_child(prop)
	living_props.append(prop)
	return prop


func _attach_night_lantern_light(parent: Node3D, offset: Vector3, range_m: float) -> void:
	var light := OmniLight3D.new()
	light.position = offset
	light.light_color = Color("#ffd07a")
	light.omni_range = range_m
	light.light_energy = 0.0
	parent.add_child(light)
	env_3d.register_night_light(light)


func _setup_ambient_fireflies() -> void:
	_fireflies = GPUParticles3D.new()
	_fireflies.name = "AmbientFireflies3D"
	_fireflies.position = Vector3(0.0, 1.5, 0.0)

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(8.5, 1.2, 7.5)
	pmat.direction = Vector3(0.0, 1.0, 0.0)
	pmat.spread = 180.0
	pmat.gravity = Vector3(0.0, 0.03, 0.0)
	pmat.initial_velocity_min = 0.12
	pmat.initial_velocity_max = 0.32
	pmat.damping_min = 0.2
	pmat.damping_max = 0.5
	pmat.scale_min = 0.10
	pmat.scale_max = 0.18

	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.96, 0.58, 0.0))
	grad.add_point(0.35, Color(1.0, 0.94, 0.52, 0.95))
	grad.add_point(0.75, Color(0.95, 0.86, 0.42, 0.85))
	grad.set_color(3, Color(0.92, 0.80, 0.35, 0.0))
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	pmat.color_ramp = grad_tex

	# Soft glowing circular firefly quad
	const SIZE: int = 32
	var img: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var c: float = (float(SIZE) - 1.0) * 0.5
	for y: int in range(SIZE):
		for x: int in range(SIZE):
			var d: float = sqrt(pow(float(x) - c, 2.0) + pow(float(y) - c, 2.0)) / (c * 0.9)
			var a: float = clampf(pow(maxf(0.0, 1.0 - d), 2.2), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.97, 0.72, a))
	var fmat := StandardMaterial3D.new()
	fmat.albedo_texture = ImageTexture.create_from_image(img)
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.vertex_color_use_as_albedo = true
	fmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var fquad := QuadMesh.new()
	fquad.size = Vector2(1.0, 1.0)
	fquad.material = fmat

	_fireflies.process_material = pmat
	_fireflies.draw_pass_1 = fquad
	_fireflies.amount = 14
	_fireflies.lifetime = 4.5
	_fireflies.preprocess = 2.0
	_fireflies.fixed_fps = 30
	_fireflies.visibility_aabb = AABB(Vector3(-12.0, -2.0, -12.0), Vector3(24.0, 6.0, 24.0))
	_fireflies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fireflies.emitting = false
	effects_root.add_child(_fireflies)


func _apply_soft_daylight_calibration() -> void:
	# Soft, clear, neutral daylight that preserves 100% original hand-painted artwork colors
	# without harsh direct sunlight, yellow screen tint, bloom, or blown-out white highlights.
	if sun_light != null:
		sun_light.light_color = Color(0.99, 0.99, 1.0, 1.0)
		sun_light.light_energy = 0.40
		sun_light.shadow_enabled = true
		sun_light.shadow_opacity = 0.36
		sun_light.shadow_blur = 2.2
	if world_env != null and world_env.environment != null:
		var env: Environment = world_env.environment
		env.ambient_light_color = Color(0.95, 0.97, 1.0, 1.0)
		env.ambient_light_energy = 0.42
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.tonemap_exposure = 0.96
		env.glow_enabled = false
		env.adjustment_enabled = false


func _bake_navigation_3d() -> void:
	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = 0.5
	nav_mesh.agent_height = 1.5
	nav_mesh.cell_size = 0.25
	nav_mesh.cell_height = 0.25

	var source := NavigationMeshSourceGeometryData3D.new()
	var h: float = 14.5
	var faces := PackedVector3Array([
		Vector3(-h, 0.0, -h), Vector3(h, 0.0, -h), Vector3(h, 0.0, h),
		Vector3(-h, 0.0, -h), Vector3(h, 0.0, h), Vector3(-h, 0.0, h),
	])
	source.add_faces(faces, Transform3D.IDENTITY)

	# Carve true 3D footprints of all trunks, buildings, rocks, lanterns, and ponds so animals never clip!
	for tree: LivingSakura25D in living_sakuras:
		_add_circular_obstruction(source, tree.position, 0.85)
	for prop: LivingArtworkProp3D in living_props:
		if prop.nav_obstacle_radius > 0.05:
			_add_circular_obstruction(source, prop.position, prop.nav_obstacle_radius)

	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source)
	nav_region.navigation_mesh = nav_mesh


func _add_circular_obstruction(source: NavigationMeshSourceGeometryData3D, center: Vector3, radius: float) -> void:
	var pts := PackedVector3Array()
	const SEGS: int = 8
	for i: int in range(SEGS):
		var a: float = (float(i) / float(SEGS)) * TAU
		pts.append(Vector3(center.x + cos(a) * radius, 0.0, center.z + sin(a) * radius))
	source.add_projected_obstruction(pts, -0.5, 2.5, true)


func _spawn_resort_animals() -> void:
	var guests: Array[Dictionary] = [
		{"id": "capybara", "pos": Vector3(-1.4, 0.0, 1.6)},
		{"id": "shiba", "pos": Vector3(2.2, 0.0, 1.2)},
		{"id": "rabbit", "pos": Vector3(-3.0, 0.0, 0.2)},
		{"id": "red_panda", "pos": Vector3(3.2, 0.0, -1.6)},
		{"id": "cat", "pos": Vector3(-0.6, 0.0, 3.6)},
		{"id": "duck", "pos": Vector3(1.8, 0.0, 3.8)},
	]
	if not ResourceLoader.exists(HYBRID_ANIMAL_SCENE):
		return
	var packed: PackedScene = load(HYBRID_ANIMAL_SCENE) as PackedScene
	if packed == null:
		return
	for g: Dictionary in guests:
		var sp: AnimalSpeciesData = animal_database.get_species(str(g["id"]))
		if sp == null:
			continue
		var entity: HybridAnimal3D = packed.instantiate() as HybridAnimal3D
		entity.position = g["pos"] as Vector3
		animals_root.add_child(entity)
		if entity.configure(sp, asset_registry, "idle"):
			entity.start_wander_ai(_wander_points)
			spawned_animals.append(entity)
		else:
			entity.queue_free()


func _refresh_hud() -> void:
	if hud_label == null or wind_manager == null or env_3d == null:
		return
	var phases: Array[String] = ["MORNING", "DAY", "DUSK", "NIGHT"]
	var p_name: String = phases[clampi(int(env_3d.current_phase), 0, 3)]
	hud_label.text = (
		"Yumori Living Artwork 2.5D Onsen — Drag: Pan | Wheel/Pinch: Zoom | 1/2/3: Wind (1=Rest) | T: Time\n"
		+ "Wind: strength=%.2f speed=%.2f | Time: %s | Sakuras: %d | Guests: %d" % [
			wind_manager.base_strength, wind_manager.wind_speed_scale, p_name, living_sakuras.size(), spawned_animals.size()
		]
	)
