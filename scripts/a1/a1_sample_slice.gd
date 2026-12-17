class_name A1SampleSliceWorld
extends Node3D

## Yumori A1 — Contiguous Playable Sample Slice (Art/01_Concept_A.png + WORLD.md + SERVICE.md).
## Reuses 100% of Yumori's production systems (zero parallel systems!):
##  - HybridCamera3D, WindManager (pause-synced sim_time), MasterRiver3D (top-right falls -> mill -> bridge -> left exit)
##  - MasterBridge3D (single-lane oncoming yield + safe corridor + debug overlay)
##  - MainOnsenPool3D (bamboo spout ripples + contact ripples + horizontal waterline)
##  - WalkableRamenKitchen3D (open walkable floor, Entry/Prep/Cook/Pass/Seat 1-3/Clear, independent walking Cat chef)
##  - WalkableTeaPavilion3D (independent walking Bear server, kettle pour stream, 2 tea seats)
##  - Full SaveManager v3, EconomyManager, BuildingManager, ResortProgressionManager, QuestManager, YumoriUI (demo=false).
##
## NOTE (Step 5): Does NOT replace SceneManager.MAIN_SCENE_PATH (master_onsen_world.tscn) until missing
## Concept A watercolor art layers listed in docs/a1/ASSET_AUDIT.md are delivered & signed off.

@export_file("*.gdshader") var terrain_shader: String = "res://shaders/master_world/master_terrain.gdshader"
@export_file("*.png") var woodland_texture: String = "res://assets/master_world/terrain/woodland_floor.png"
@export_file("*.png") var moss_ochre_texture: String = "res://assets/master_world/terrain/moss_ochre_ground.png"

@onready var camera_rig: HybridCamera3D = $HybridCamera3D
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var env_3d: HybridEnvironment3D = $HybridEnvironment3D
@onready var wind_manager: WindManager = $WindManager
@onready var interest_point_registry: InterestPointRegistry3D = $InterestPointRegistry3D
@onready var guest_spawner: GuestSpawner3D = $GuestSpawner3D
@onready var nav_region: NavigationRegion3D = $NavigationRegion3D
@onready var terrain_mesh: MeshInstance3D = $NavigationRegion3D/TerrainMesh
@onready var terrain_body: StaticBody3D = $NavigationRegion3D/TerrainMesh/TerrainBody
@onready var river_3d: MasterRiver3D = $WaterSystem/MasterRiver3D
@onready var bridge_wood: MasterBridge3D = $WaterSystem/Bridges/Bridge_A1_Wood
@onready var main_onsen: MainOnsenPool3D = $Buildings/MainOnsenPool3D
@onready var ramen_kitchen: WalkableRamenKitchen3D = $Buildings/WalkableRamenKitchen3D
@onready var tea_pavilion: WalkableTeaPavilion3D = $Buildings/WalkableTeaPavilion3D
@onready var reception_booth: ReceptionBooth3D = $Buildings/ReceptionBooth3D
@onready var animals_root: Node3D = $AnimalsRoot
@onready var effects_root: Node3D = $EffectsRoot
@onready var yumori_ui: CanvasLayer = get_node_or_null("YumoriUI") as CanvasLayer

var asset_registry: AssetRegistry = AssetRegistry.new()
var animal_database: AnimalDatabase = AnimalDatabase.new()
var _terrain_shader_mat: ShaderMaterial = null
var _debug_enabled: bool = false


func _ready() -> void:
	asset_registry.load_from_json()
	animal_database.load_from_json()

	_setup_concept_a_stream()
	_setup_terrain()
	_bake_slice_navigation()

	env_3d.setup(sun_light, world_env)
	env_3d.set_time_phase(HybridEnvironment3D.TimePhase.DAY)
	_apply_concept_a_warm_daylight()

	# Setup independent walking staff actors inside Ramen Kitchen & Tea Pavilion
	if ramen_kitchen != null:
		ramen_kitchen.setup_staff(asset_registry, animal_database)
	if tea_pavilion != null:
		tea_pavilion.setup_staff(asset_registry, animal_database)

	if wind_manager != null:
		wind_manager.register_foliage_3d(self)
		wind_manager.scan_and_register_sim_time_materials(self)

	interest_point_registry.scan_container(self)
	guest_spawner.setup(animals_root, interest_point_registry, asset_registry, animal_database)

	# Connect EconomyManager floating coin feedback
	var econ: Node = get_tree().get_root().get_node_or_null("EconomyManager")
	if econ != null and econ.has_signal("service_revenue_earned"):
		if not econ.service_revenue_earned.is_connected(_on_service_revenue_earned):
			econ.service_revenue_earned.connect(_on_service_revenue_earned)

	if yumori_ui != null:
		yumori_ui.set("demo", false)
		if yumori_ui.has_method("refresh"):
			yumori_ui.call_deferred("refresh", get_tree().root)


func set_debug_overlay(enabled: bool) -> void:
	_debug_enabled = enabled
	if bridge_wood != null:
		bridge_wood.set_debug_overlay(enabled)


func apply_wind_state(_speed_scale: float, strength: float, _direction: Vector3) -> void:
	if _terrain_shader_mat != null:
		_terrain_shader_mat.set_shader_parameter("wind_strength", maxf(0.0, strength))


func _uv_to_world(u: float, v: float, y: float = 0.0) -> Vector3:
	## Maps Concept A screen-aligned coordinates (U=screen-right, V=screen-down) into Yaw=+45 world XZ.
	const INV_SQRT2: float = 0.70710678
	return Vector3((u + v) * INV_SQRT2, y, (v - u) * INV_SQRT2)


func _setup_concept_a_stream() -> void:
	## Curves from Top-Right Waterfall -> around Onsen right bank & Watermill -> perpendicular under Wooden Bridge -> Left Exit!
	if river_3d == null:
		return
	river_3d.river_width = 2.65
	river_3d.flow_speed = 0.88
	river_3d.river_waypoints = _stream_waypoints()
	river_3d.build_river_mesh()
	var plunge: Node3D = river_3d.get_node_or_null("WaterfallPlungeFoam") as Node3D
	if plunge != null:
		plunge.position = _uv_to_world(5.0, -5.6, 0.25)


func _stream_waypoints() -> PackedVector3Array:
	return PackedVector3Array([
		_uv_to_world( 5.4, -7.2, 0.04),
		_uv_to_world( 5.0, -4.8, 0.04),
		_uv_to_world( 4.6, -2.0, 0.04), # Touches Watermill wheel on right!
		_uv_to_world( 2.2, -0.3, 0.04),
		_uv_to_world( 0.0,  0.2, 0.04), # Exact +V tangent approaching bridge!
		_uv_to_world( 0.0,  1.6, 0.04), # Bridge_A1_Wood center (90 deg perpendicular!)
		_uv_to_world( 0.0,  3.0, 0.04), # Exact +V tangent exiting bridge!
		_uv_to_world(-3.8,  3.5, 0.04),
		_uv_to_world(-8.5,  3.8, 0.04),
		_uv_to_world(-14.5, 4.2, 0.04), # Exits cleanly off left margin!
	])


func _setup_terrain() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(64.0, 64.0)
	plane.subdivide_width = 16
	plane.subdivide_depth = 16
	terrain_mesh.mesh = plane

	if ResourceLoader.exists(terrain_shader) and ResourceLoader.exists(woodland_texture) and ResourceLoader.exists(moss_ochre_texture):
		_terrain_shader_mat = ShaderMaterial.new()
		_terrain_shader_mat.shader = load(terrain_shader) as Shader
		_terrain_shader_mat.set_shader_parameter("woodland_texture", load(woodland_texture))
		_terrain_shader_mat.set_shader_parameter("moss_ochre_texture", load(moss_ochre_texture))
		_terrain_shader_mat.set_shader_parameter("layout_mask", _build_slice_layout_mask())
		_terrain_shader_mat.set_shader_parameter("mask_world_extent", 32.0)
		_terrain_shader_mat.set_shader_parameter("world_uv_scale", 0.09)
		_terrain_shader_mat.set_shader_parameter("wind_strength", 1.0)
		terrain_mesh.material_override = _terrain_shader_mat

	if terrain_body.get_child_count() == 0:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(64.0, 0.2, 64.0)
		col.shape = box
		col.position = Vector3(0.0, -0.1, 0.0)
		terrain_body.add_child(col)


func _build_slice_layout_mask() -> ImageTexture:
	const RES: int = 256
	const EXT: float = 32.0
	var img: Image = Image.create(RES, RES, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	# Concept A natural warm dirt/stepping-stone walkways connecting Entrance -> Reception -> Ramen/Tea -> Bridge -> Onsen -> Changing
	var segs: Array[Array] = [
		[_uv_to_world(-0.5, 11.5), _uv_to_world(0.5, 7.2),  1.4], # Entrance -> Plaza
		[_uv_to_world(0.5, 7.2),   _uv_to_world(-2.8, 6.8), 1.3], # Plaza -> Ramen Front
		[_uv_to_world(0.5, 7.2),   _uv_to_world(3.4, 6.0),  1.3], # Plaza -> Tea Pavilion
		[_uv_to_world(0.5, 7.2),   _uv_to_world(1.8, 2.2),  1.35],# Plaza -> Bridge East End
		[_uv_to_world(-1.8, 1.4),  _uv_to_world(-3.2, 0.2), 1.35],# Bridge West End -> Onsen Path
		[_uv_to_world(-3.2, 0.2),  _uv_to_world(-1.2, -1.8),1.4], # Path -> Main Onsen Steps
		[_uv_to_world(-3.2, 0.2),  _uv_to_world(-4.2, -4.5),1.25],# Outer path around pool to Changing/Ryokan
		[_uv_to_world(-4.2, -4.5), _uv_to_world(0.6, -5.0), 1.25],# Back path to Changing Room
	]
	for seg: Array in segs:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		_paint_seg(img, RES, EXT, Vector2(a.x, a.z), Vector2(b.x, b.z), float(seg[2]), 0)

	# Cedar wood floors for Walkable Ramen Kitchen & Tea Pavilion (G channel)
	if ramen_kitchen != null:
		_paint_circle(img, RES, EXT, Vector2(ramen_kitchen.global_position.x, ramen_kitchen.global_position.z), 3.4, 1, 0.95)
	if tea_pavilion != null:
		_paint_circle(img, RES, EXT, Vector2(tea_pavilion.global_position.x, tea_pavilion.global_position.z), 3.2, 1, 0.92)

	# Riverbank pebbles directly from unified stream spline (B channel)
	if river_3d != null:
		var samples: Array[Dictionary] = river_3d.get_dense_river_samples(6)
		for i: int in range(samples.size() - 1):
			var p0: Vector3 = samples[i]["world_pos"]
			var p1: Vector3 = samples[i + 1]["world_pos"]
			var w: float = float(samples[i]["width"]) * 0.5 + 1.15
			_paint_seg(img, RES, EXT, Vector2(p0.x, p0.z), Vector2(p1.x, p1.z), w, 2)

	return ImageTexture.create_from_image(img)


func _bake_slice_navigation() -> void:
	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = 0.50
	nav_mesh.agent_height = 1.50
	nav_mesh.agent_max_climb = 0.50
	nav_mesh.agent_max_slope = 42.0
	nav_mesh.cell_size = 0.25
	nav_mesh.cell_height = 0.25

	var source := NavigationMeshSourceGeometryData3D.new()
	var h: float = 18.0
	source.add_faces(PackedVector3Array([
		Vector3(-h, 0.0, -h), Vector3(h, 0.0, -h), Vector3(h, 0.0, h),
		Vector3(-h, 0.0, -h), Vector3(h, 0.0, h), Vector3(-h, 0.0, h),
	]), Transform3D.IDENTITY)

	var bridge_centers: Array[Vector3] = []
	if bridge_wood != null:
		bridge_centers.append(bridge_wood.global_position)
		source.add_faces(bridge_wood.get_walkable_nav_faces(), Transform3D.IDENTITY)

	if river_3d != null:
		river_3d.build_shoreline_rocks_and_collision(bridge_centers, 2.2)
		for wp: PackedVector3Array in river_3d.get_water_exclusion_polygons(bridge_centers, 1.55):
			source.add_projected_obstruction(wp, -0.5, 2.5, true)

	if main_onsen != null:
		_carve_circle(source, main_onsen.global_position, main_onsen.pool_width * 0.34)
	if reception_booth != null:
		_carve_circle(source, reception_booth.global_position, 1.15)

	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source)
	nav_region.navigation_mesh = nav_mesh


func _carve_circle(source: NavigationMeshSourceGeometryData3D, center: Vector3, radius: float) -> void:
	var pts := PackedVector3Array()
	for i: int in range(8):
		var a: float = (float(i) / 8.0) * TAU
		pts.append(Vector3(center.x + cos(a) * radius, 0.0, center.z + sin(a) * radius))
	source.add_projected_obstruction(pts, -0.5, 2.5, true)


func _apply_concept_a_warm_daylight() -> void:
	## Concept A warm cream watercolor daylight — zero neon glare, soft warm contact shadows.
	if sun_light != null:
		sun_light.light_color = Color(1.0, 0.97, 0.92, 1.0)
		sun_light.light_energy = 0.44
		sun_light.shadow_opacity = 0.32
	if world_env != null and world_env.environment != null:
		var env: Environment = world_env.environment
		env.ambient_light_color = Color(0.98, 0.96, 0.92, 1.0)
		env.ambient_light_energy = 0.48
		env.tonemap_exposure = 0.97
		env.glow_enabled = false


func _on_service_revenue_earned(_sid: String, amount: int, _vid: String, world_pos: Vector3) -> void:
	if amount <= 0 or effects_root == null:
		return
	var lbl := Label3D.new()
	lbl.text = "+%d Coins" % amount
	lbl.font_size = 34
	lbl.pixel_size = 0.0085
	lbl.outline_size = 8
	lbl.modulate = Color(1.0, 0.90, 0.42, 1.0)
	lbl.outline_modulate = Color(0.24, 0.15, 0.08, 0.92)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.render_priority = 12
	lbl.position = world_pos + Vector3(0.0, 2.2, 0.0)
	effects_root.add_child(lbl)
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y + 1.05, 1.1)
	tw.tween_property(lbl, "modulate:a", 0.0, 1.1)
	tw.chain().tween_callback(lbl.queue_free)


func _paint_circle(img: Image, res: int, ext: float, center: Vector2, radius: float, chan: int, strength: float) -> void:
	var scale: float = float(res) / (ext * 2.0)
	var cx: float = (center.x + ext) * scale
	var cy: float = (center.y + ext) * scale
	var r_px: float = radius * scale
	for py: int in range(clampi(int(floor(cy - r_px)) - 1, 0, res - 1), clampi(int(ceil(cy + r_px)) + 1, 0, res - 1) + 1):
		for px: int in range(clampi(int(floor(cx - r_px)) - 1, 0, res - 1), clampi(int(ceil(cx + r_px)) + 1, 0, res - 1) + 1):
			var d: float = Vector2(float(px) - cx, float(py) - cy).length() / maxf(r_px, 0.001)
			if d >= 1.0:
				continue
			var v: float = smoothstep(1.0, 0.35, d) * strength
			var c: Color = img.get_pixel(px, py)
			if chan == 0: c.r = maxf(c.r, v)
			elif chan == 1: c.g = maxf(c.g, v)
			elif chan == 2: c.b = maxf(c.b, v)
			else: c.a = maxf(c.a, v)
			img.set_pixel(px, py, c)


func _paint_seg(img: Image, res: int, ext: float, a: Vector2, b: Vector2, half_w: float, chan: int) -> void:
	var scale: float = float(res) / (ext * 2.0)
	var pa := Vector2((a.x + ext) * scale, (a.y + ext) * scale)
	var pb := Vector2((b.x + ext) * scale, (b.y + ext) * scale)
	var r_px: float = half_w * scale
	var ab: Vector2 = pb - pa
	var ab_len2: float = maxf(ab.length_squared(), 0.0001)
	for py: int in range(clampi(int(floor(minf(pa.y, pb.y) - r_px)) - 1, 0, res - 1), clampi(int(ceil(maxf(pa.y, pb.y) + r_px)) + 1, 0, res - 1) + 1):
		for px: int in range(clampi(int(floor(minf(pa.x, pb.x) - r_px)) - 1, 0, res - 1), clampi(int(ceil(maxf(pa.x, pb.x) + r_px)) + 1, 0, res - 1) + 1):
			var p := Vector2(float(px), float(py))
			var t: float = clampf((p - pa).dot(ab) / ab_len2, 0.0, 1.0)
			var d: float = p.distance_to(pa + ab * t) / maxf(r_px, 0.001)
			if d >= 1.0:
				continue
			var v: float = smoothstep(1.0, 0.42, d)
			var c: Color = img.get_pixel(px, py)
			if chan == 0: c.r = maxf(c.r, v)
			elif chan == 1: c.g = maxf(c.g, v)
			elif chan == 2: c.b = maxf(c.b, v)
			else: c.a = maxf(c.a, v)
			img.set_pixel(px, py, c)
