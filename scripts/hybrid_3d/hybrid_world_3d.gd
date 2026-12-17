class_name HybridWorld3D
extends Node3D

## Isolated Hybrid 3D Vertical Slice World Controller (branch: experiment/hybrid-3d).
## Demonstrates:
##   - Orthographic Isometric Camera3D with mobile pan/zoom
##   - 3D Terrain MeshInstance3D + StaticBody3D + baked NavigationRegion3D
##   - Continuous 3D Water shader & 3D Steam CPUParticles3D
##   - DirectionalLight3D + WorldEnvironment + Night OmniLight3D + Emissive PBR materials
##   - Real 2D animated animals integrated via AnimatedSprite3D + NavigationAgent3D
##   - Dev-only DebugTestGeometry clearly separated from official artwork

const HYBRID_ANIMAL_SCENE: String = "res://scenes/hybrid_3d/hybrid_animal_3d.tscn"
const WATER_3D_SHADER: String = "res://shaders/hybrid_3d/water_3d.gdshader"

@export var show_debug_test_geometry: bool = true

@onready var camera_rig: HybridCamera3D = $HybridCamera3D
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var env_3d: HybridEnvironment3D = $HybridEnvironment3D
@onready var nav_region: NavigationRegion3D = $NavigationRegion3D
@onready var terrain_mesh: MeshInstance3D = $NavigationRegion3D/TerrainMesh
@onready var terrain_body: StaticBody3D = $NavigationRegion3D/TerrainMesh/TerrainBody
@onready var water_mesh: MeshInstance3D = $WaterMesh
@onready var debug_test_geometry: Node3D = $DebugTestGeometry
@onready var animals_root: Node3D = $AnimalsRoot
@onready var ui_layer: CanvasLayer = $UILayer

var asset_registry: AssetRegistry = AssetRegistry.new()
var animal_database: AnimalDatabase = AnimalDatabase.new()
var spawned_animals: Array[HybridAnimal3D] = []

var _wander_points: Array[Vector3] = [
	Vector3(-5.0, 0.0, 4.0),
	Vector3(0.0, 0.0, 5.5),
	Vector3(5.5, 0.0, 3.5),
	Vector3(-4.5, 0.0, -3.5),
	Vector3(1.0, 0.0, -2.0),
	Vector3(5.0, 0.0, -4.5),
]


func _ready() -> void:
	asset_registry.load_from_json()
	animal_database.load_from_json()

	_setup_terrain_and_water()
	_setup_debug_test_geometry()
	_bake_navigation_3d()

	env_3d.setup(sun_light, world_env)
	env_3d.create_steam_particles(Vector3(0.5, 0.35, -3.5))

	_spawn_sample_hybrid_animals()


func spawn_hybrid_animal(species_id: String, world_pos: Vector3, start_ai: bool = true) -> HybridAnimal3D:
	var sp: AnimalSpeciesData = animal_database.get_species(species_id)
	if sp == null or not ResourceLoader.exists(HYBRID_ANIMAL_SCENE):
		return null
	var packed: PackedScene = load(HYBRID_ANIMAL_SCENE) as PackedScene
	if packed == null:
		return null

	var entity: HybridAnimal3D = packed.instantiate() as HybridAnimal3D
	entity.position = world_pos
	animals_root.add_child(entity)
	if not entity.configure(sp, asset_registry, "idle"):
		entity.queue_free()
		return null

	if start_ai:
		entity.start_wander_ai(_wander_points)
	spawned_animals.append(entity)
	return entity


func _setup_terrain_and_water() -> void:
	# Technical ground mesh for NavigationRegion3D & Collision verification (replaced by Blender GLB).
	if terrain_mesh.mesh == null:
		var plane := PlaneMesh.new()
		plane.size = Vector2(28.0, 28.0)
		plane.subdivide_width = 8
		plane.subdivide_depth = 8
		terrain_mesh.mesh = plane

		var ground_mat := StandardMaterial3D.new()
		ground_mat.albedo_color = Color(0.58, 0.66, 0.44, 1.0)
		ground_mat.roughness = 0.92
		terrain_mesh.material_override = ground_mat

	# Ensure StaticBody3D collision shape matches terrain.
	if terrain_body.get_child_count() == 0:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(28.0, 0.2, 28.0)
		col.shape = box
		col.position = Vector3(0.0, -0.1, 0.0)
		terrain_body.add_child(col)

	# Continuous 3D water surface mesh using water_3d.gdshader.
	if water_mesh.mesh == null:
		var wplane := PlaneMesh.new()
		wplane.size = Vector2(5.5, 4.0)
		wplane.subdivide_width = 12
		wplane.subdivide_depth = 12
		water_mesh.mesh = wplane
		water_mesh.position = Vector3(0.5, 0.04, -3.5)

	if ResourceLoader.exists(WATER_3D_SHADER):
		var wmat := ShaderMaterial.new()
		wmat.shader = load(WATER_3D_SHADER) as Shader
		water_mesh.material_override = wmat


func _setup_debug_test_geometry() -> void:
	# Strictly dev-only technical test geometry for verifying 3D occlusion, shadows,
	# emissive PBR material, and OmniLight3D night glow (never shipped as official art).
	var active: bool = OS.is_debug_build() and show_debug_test_geometry
	debug_test_geometry.visible = active
	if not active:
		return

	# Emissive lantern test post + OmniLight3D.
	var lantern_light := OmniLight3D.new()
	lantern_light.name = "DebugLanternLight3D"
	lantern_light.position = Vector3(-2.6, 1.4, -1.8)
	lantern_light.light_color = Color("#ffd280")
	lantern_light.omni_range = 6.5
	lantern_light.light_energy = 0.0
	debug_test_geometry.add_child(lantern_light)
	env_3d.register_night_light(lantern_light)

	var emissive_mat := StandardMaterial3D.new()
	emissive_mat.albedo_color = Color("#ffe5a8")
	emissive_mat.emission_enabled = true
	emissive_mat.emission = Color("#ffbe55")
	emissive_mat.emission_energy_multiplier = 0.0
	env_3d.register_emissive_material(emissive_mat)

	var lamp_head := MeshInstance3D.new()
	lamp_head.name = "DebugEmissiveLantern"
	var lamp_mesh := BoxMesh.new()
	lamp_mesh.size = Vector3(0.45, 0.55, 0.45)
	lamp_head.mesh = lamp_mesh
	lamp_head.material_override = emissive_mat
	lamp_head.position = Vector3(-2.6, 1.25, -1.8)
	debug_test_geometry.add_child(lamp_head)


func _bake_navigation_3d() -> void:
	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = 0.5
	nav_mesh.agent_height = 1.5
	nav_mesh.cell_size = 0.25
	nav_mesh.cell_height = 0.25

	# Build CPU-side faces directly (avoids GPU->CPU RenderingServer mesh readback warning).
	var source := NavigationMeshSourceGeometryData3D.new()
	var h: float = 14.0
	var faces := PackedVector3Array([
		Vector3(-h, 0.0, -h), Vector3(h, 0.0, -h), Vector3(h, 0.0, h),
		Vector3(-h, 0.0, -h), Vector3(h, 0.0, h), Vector3(-h, 0.0, h),
	])
	source.add_faces(faces, Transform3D.IDENTITY)
	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source)
	nav_region.navigation_mesh = nav_mesh


func _spawn_sample_hybrid_animals() -> void:
	spawn_hybrid_animal("capybara", Vector3(-1.5, 0.0, 2.0), true)
	spawn_hybrid_animal("shiba", Vector3(2.2, 0.0, 1.5), true)
	spawn_hybrid_animal("rabbit", Vector3(-3.2, 0.0, -1.0), true)
	spawn_hybrid_animal("red_panda", Vector3(3.5, 0.0, -2.5), true)
