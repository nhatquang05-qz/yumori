class_name MasterOnsenWorld
extends Node3D

## Yumori — Official Master Map Reconstruction (2.5D Living Artwork in 3D Isometric Space).
## Expansive multi-zone Japanese Mountain Onsen Resort matching vast_japanese_mountain_onsen_world_map.png:
##  - Center: Main 8-Seat Onsen Pool + Bear Reception Booth
##  - North: Multi-tier Waterfall & Mountain Cliffs feeding the wide River
##  - Northwest: Bamboo Forest & Private Bath Pavilion
##  - Northeast: Fox Shrine, Torii Gate & Autumn Maple Woods
##  - West: Sakura Garden & Relaxation Zone
##  - East: Ryokan Inn & Zen Rock Garden + Massage Pavilion
##  - Southwest: Food Stall (Shiba Chef) & Shopping Lane
##  - Southeast: Koi Pond & Tea House (Cat Tea Master)
##  - South: Main Onsen Entrance Gate & Welcoming Plaza
##
## All buildings, bridges, rivers, vegetation, props, and InterestPoint3D markers live as
## Editor-editable modular scenes in master_onsen_world.tscn (zero hardcoded world layouts in GDScript).

const MASTER_TERRAIN_SHADER: String = "res://shaders/master_world/master_terrain.gdshader"
const WOODLAND_TEX: String = "res://assets/master_world/terrain/woodland_floor.png"
const MOSS_OCHRE_TEX: String = "res://assets/master_world/terrain/moss_ochre_ground.png"
const EXPANSION_BELL_TEX: String = "res://yumori_expansion/art/bell.png"
const EXPANSION_KOI_TEX: String = "res://yumori_expansion/art/koi.png"

@onready var camera_rig: HybridCamera3D = $HybridCamera3D
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var env_3d: HybridEnvironment3D = $HybridEnvironment3D
@onready var wind_manager: WindManager = $WindManager
@onready var interest_point_registry: InterestPointRegistry3D = $InterestPointRegistry3D
@onready var guest_spawner: GuestSpawner3D = $GuestSpawner3D
@onready var resort_director: MasterResortDirector3D = $MasterResortDirector3D
@onready var nav_region: NavigationRegion3D = $NavigationRegion3D
@onready var terrain_mesh: MeshInstance3D = $NavigationRegion3D/TerrainMesh
@onready var terrain_body: StaticBody3D = $NavigationRegion3D/TerrainMesh/TerrainBody
@onready var river_3d: MasterRiver3D = $WaterSystem/MasterRiver3D
@onready var bridges_root: Node3D = $WaterSystem/Bridges
@onready var buildings_root: Node3D = $Buildings
@onready var vegetation_root: Node3D = $Vegetation
@onready var props_root: Node3D = $Props
@onready var animals_root: Node3D = $AnimalsRoot
@onready var effects_root: Node3D = $EffectsRoot
@onready var hud_label: Label = $UILayer/HudLabel
@onready var yumori_ui: CanvasLayer = get_node_or_null("YumoriUI") as CanvasLayer

var _terrain_shader_mat: ShaderMaterial = null
var _fireflies: GPUParticles3D = null
var _phase_cycle_idx: int = 1
var _shrine_bell: Sprite3D = null
var _koi_sprites: Array[Sprite3D] = []
var _expansion_anim_t: float = 0.0
var _nav_rebake_queued: bool = false
var milestone_visuals: BuildingMilestoneVisuals = null
var decor_manager: DecorManager = null
var spatial_audio: WorldSpatialAudio3D = null
var asset_registry: AssetRegistry = AssetRegistry.new()
var animal_database: AnimalDatabase = AnimalDatabase.new()


func _ready() -> void:
	asset_registry.load_from_json()
	animal_database.load_from_json()

	_setup_multi_tier_terrain()
	_augment_shrine_bell()
	_augment_koi_pond_fish()
	_register_scene_night_lights()
	_bake_master_navigation_3d()

	env_3d.setup(sun_light, world_env)
	env_3d.set_time_phase(HybridEnvironment3D.TimePhase.DAY)
	_apply_soft_daylight_calibration()
	_setup_ambient_fireflies()

	if wind_manager != null:
		wind_manager.register_foliage_3d(self)

	# Scan ALL Editor-placed InterestPoint3D nodes across the entire Master World (buildings + plazas!)
	interest_point_registry.scan_container(self)
	_sync_interest_point_locks()

	guest_spawner.guest_spawned.connect(func(_id: String, _sp: String) -> void: _refresh_hud())
	guest_spawner.guest_left.connect(func(_id: String) -> void: _refresh_hud())
	guest_spawner.setup(animals_root, interest_point_registry, asset_registry, animal_database)

	var reception: ReceptionBooth3D = buildings_root.get_node_or_null("ReceptionBooth3D") as ReceptionBooth3D
	var onsen: MainOnsenPool3D = buildings_root.get_node_or_null("MainOnsenPool3D") as MainOnsenPool3D
	var tea: DiningStall3D = buildings_root.get_node_or_null("TeaHouse3D") as DiningStall3D
	var ramen: DiningStall3D = buildings_root.get_node_or_null("FoodStall3D") as DiningStall3D
	var exp_stations: Array[ExpansionStation3D] = []
	for n: Node in get_tree().get_nodes_in_group("master_expansion_stations"):
		if n is ExpansionStation3D:
			exp_stations.append(n as ExpansionStation3D)
	resort_director.setup(guest_spawner, interest_point_registry, reception, onsen, tea, ramen, exp_stations)
	_connect_economy_signals()

	# Phase 4.2 Building Milestone Visuals (event-driven on building_upgraded + initial load)
	milestone_visuals = BuildingMilestoneVisuals.new()
	milestone_visuals.name = "BuildingMilestoneVisuals"
	add_child(milestone_visuals)
	milestone_visuals.setup(self)

	# Phase 4.3 Modular Resort DecorManager (preview, place, move, recall, batched NavMesh, SaveManager)
	decor_manager = DecorManager.new()
	decor_manager.name = "DecorManager"
	add_child(decor_manager)
	decor_manager.setup(self)
	if camera_rig != null and not camera_rig.ground_tapped.is_connected(_on_ground_tapped):
		camera_rig.ground_tapped.connect(_on_ground_tapped)
	if camera_rig != null and not camera_rig.camera_interacted.is_connected(_on_camera_interacted):
		camera_rig.camera_interacted.connect(_on_camera_interacted)

	var tut: Node = get_tree().get_root().get_node_or_null("TutorialManager")
	if tut != null and tut.has_signal("tutorial_focus_requested") and not tut.tutorial_focus_requested.is_connected(_on_tutorial_focus_requested):
		tut.tutorial_focus_requested.connect(_on_tutorial_focus_requested)

	# Phase 4.4 Spatial 3D Audio (isometric listener + capped 3D emitters + day/night music)
	spatial_audio = WorldSpatialAudio3D.new()
	spatial_audio.name = "WorldSpatialAudio3D"
	add_child(spatial_audio)
	spatial_audio.setup(self)

	if hud_label != null:
		hud_label.visible = false # Dev debug overlay toggled via F3
	if yumori_ui != null:
		yumori_ui.set("demo", false)
		if yumori_ui.has_method("refresh"):
			yumori_ui.call_deferred("refresh", get_tree().root)
	_refresh_hud()


func _process(delta: float) -> void:
	_expansion_anim_t += minf(delta, 0.05)
	if _fireflies != null and env_3d != null:
		_fireflies.emitting = env_3d.night_factor > 0.15 or env_3d.current_phase == HybridEnvironment3D.TimePhase.DUSK
	if _shrine_bell != null:
		_shrine_bell.rotation.z = sin(_expansion_anim_t * 1.45) * 0.065
	_update_koi_pond_fish()


func _unhandled_input(event: InputEvent) -> void:
	if decor_manager != null and decor_manager.is_preview_active() and camera_rig != null:
		if event is InputEventMouseMotion:
			var hit: Dictionary = camera_rig.raycast_ground((event as InputEventMouseMotion).position)
			if bool(hit.get("hit", false)):
				decor_manager.update_preview_world_pos(hit["position"] as Vector3)
		elif event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
			decor_manager.cancel_preview()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke: InputEventKey = event as InputEventKey
		match ke.keycode:
			KEY_1:
				wind_manager.set_wind_strength(0.0)
				wind_manager.set_wind_speed(0.0)
				_refresh_hud()
			KEY_2:
				wind_manager.set_wind_strength(1.0)
				wind_manager.set_wind_speed(1.0)
				_refresh_hud()
			KEY_3:
				wind_manager.set_wind_strength(1.7)
				wind_manager.set_wind_speed(1.5)
				_refresh_hud()
			KEY_T:
				_phase_cycle_idx = (_phase_cycle_idx + 1) % 4
				env_3d.set_time_phase(_phase_cycle_idx as HybridEnvironment3D.TimePhase)
				if _phase_cycle_idx == int(HybridEnvironment3D.TimePhase.DAY):
					_apply_soft_daylight_calibration()
				_refresh_hud()
			KEY_F3:
				if OS.is_debug_build() and hud_label != null:
					hud_label.visible = not hud_label.visible


func apply_wind_state(_speed_scale: float, strength: float, _direction: Vector3) -> void:
	if _terrain_shader_mat != null:
		_terrain_shader_mat.set_shader_parameter("wind_strength", maxf(0.0, strength))


func _setup_multi_tier_terrain() -> void:
	# Expansive 88m x 88m hand-painted terrain (far beyond camera pan bounds so sky edges NEVER show!)
	var plane := PlaneMesh.new()
	plane.size = Vector2(88.0, 88.0)
	plane.subdivide_width = 24
	plane.subdivide_depth = 24
	terrain_mesh.mesh = plane

	if ResourceLoader.exists(MASTER_TERRAIN_SHADER) and ResourceLoader.exists(WOODLAND_TEX) and ResourceLoader.exists(MOSS_OCHRE_TEX):
		_terrain_shader_mat = ShaderMaterial.new()
		_terrain_shader_mat.shader = load(MASTER_TERRAIN_SHADER) as Shader
		_terrain_shader_mat.set_shader_parameter("woodland_texture", load(WOODLAND_TEX))
		_terrain_shader_mat.set_shader_parameter("moss_ochre_texture", load(MOSS_OCHRE_TEX))
		_terrain_shader_mat.set_shader_parameter("world_uv_scale", 0.085)
		_terrain_shader_mat.set_shader_parameter("wind_strength", 1.0)
		terrain_mesh.material_override = _terrain_shader_mat

	if terrain_body.get_child_count() == 0:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(88.0, 0.2, 88.0)
		col.shape = box
		col.position = Vector3(0.0, -0.1, 0.0)
		terrain_body.add_child(col)


func _bake_master_navigation_3d() -> void:
	## Builds a true 3D NavigationMesh from:
	##  1. Walkable courtyard ground (with river & building/tree/onsen footprints carved out)
	##  2. Real elevated arched bridge decks (MasterBridge3D) seamlessly connecting both river banks!
	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = 0.50
	nav_mesh.agent_height = 1.50
	nav_mesh.agent_max_climb = 0.50
	nav_mesh.agent_max_slope = 42.0
	nav_mesh.cell_size = 0.25
	nav_mesh.cell_height = 0.25

	var source := NavigationMeshSourceGeometryData3D.new()
	var h: float = 24.0
	var ground_faces := PackedVector3Array([
		Vector3(-h, 0.0, -h), Vector3(h, 0.0, -h), Vector3(h, 0.0, h),
		Vector3(-h, 0.0, -h), Vector3(h, 0.0, h), Vector3(-h, 0.0, h),
	])
	source.add_faces(ground_faces, Transform3D.IDENTITY)

	# Add elevated arched bridge decks so NavigationAgent3D climbs smoothly across the river
	var bridge_centers: Array[Vector3] = []
	if bridges_root != null:
		for child: Node in bridges_root.get_children():
			if child is MasterBridge3D:
				var br: MasterBridge3D = child as MasterBridge3D
				bridge_centers.append(br.global_position)
				source.add_faces(br.get_walkable_nav_faces(), Transform3D.IDENTITY)

	# Carve non-walkable river water (leaving wide clear openings under every bridge!)
	if river_3d != null:
		var water_polys: Array[PackedVector3Array] = river_3d.get_water_exclusion_polygons(bridge_centers, 4.0)
		for wp: PackedVector3Array in water_polys:
			source.add_projected_obstruction(wp, -0.5, 2.5, true)

	# Carve real physical obstacles from buildings, Main Onsen, and vegetation
	_carve_scene_obstacles_recursive(self, source)

	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source)
	nav_region.navigation_mesh = nav_mesh


func schedule_navmesh_rebake() -> void:
	if _nav_rebake_queued:
		return
	_nav_rebake_queued = true
	call_deferred("_flush_navmesh_rebake")


func _flush_navmesh_rebake() -> void:
	_nav_rebake_queued = false
	_bake_master_navigation_3d()


func _on_ground_tapped(world_pos: Vector3, _screen_pos: Vector2) -> void:
	if decor_manager != null and decor_manager.is_preview_active():
		decor_manager.confirm_preview_at(world_pos)


func _on_camera_interacted(kind: String) -> void:
	var tut: Node = get_tree().get_root().get_node_or_null("TutorialManager") if get_tree() != null else null
	if tut != null and tut.has_method("notify_event"):
		tut.call("notify_event", "camera_zoomed" if kind == "zoom" else "camera_moved")


func _on_tutorial_focus_requested(target_key: String) -> void:
	if camera_rig == null:
		return
	var set_mgr: Node = get_tree().get_root().get_node_or_null("SettingsManager") if get_tree() != null else null
	var instant: bool = set_mgr != null and bool(set_mgr.get("reduced_motion"))
	var target_node: Node3D = null
	if target_key == "reception":
		target_node = buildings_root.get_node_or_null("ReceptionBooth3D") as Node3D
	elif target_key == "main_onsen":
		target_node = buildings_root.get_node_or_null("MainOnsenPool3D") as Node3D
	if target_node != null:
		camera_rig.focus_world_position(target_node.global_position, instant)


func _carve_scene_obstacles_recursive(node: Node, source: NavigationMeshSourceGeometryData3D) -> void:
	if node is MainOnsenPool3D:
		var pool: MainOnsenPool3D = node as MainOnsenPool3D
		_add_circle_carve(source, pool.global_position, pool.pool_width * 0.34)
	elif node is ReceptionBooth3D:
		_add_circle_carve(source, (node as Node3D).global_position, 1.55)
	elif node is DiningStall3D:
		_add_circle_carve(source, (node as Node3D).global_position, 1.55)
	elif node is LivingSakura25D:
		_add_circle_carve(source, (node as Node3D).global_position, 0.85)
	elif node is DecorProp3D:
		for c: Dictionary in (node as DecorProp3D).get_nav_carve_circles():
			_add_circle_carve(source, c["center"] as Vector3, float(c["radius"]))
		return
	elif node is ExpansionStation3D:
		var st: ExpansionStation3D = node as ExpansionStation3D
		if st.nav_obstacle_radius > 0.05:
			_add_circle_carve(source, st.global_position, st.nav_obstacle_radius)
		return
	elif node is LivingArtworkProp3D:
		var prop: LivingArtworkProp3D = node as LivingArtworkProp3D
		if prop.nav_obstacle_radius > 0.05:
			_add_circle_carve(source, prop.global_position, prop.nav_obstacle_radius)
		return
	for child: Node in node.get_children():
		_carve_scene_obstacles_recursive(child, source)


func _add_circle_carve(source: NavigationMeshSourceGeometryData3D, center: Vector3, radius: float) -> void:
	var pts := PackedVector3Array()
	const SEGS: int = 8
	for i: int in range(SEGS):
		var a: float = (float(i) / float(SEGS)) * TAU
		pts.append(Vector3(center.x + cos(a) * radius, 0.0, center.z + sin(a) * radius))
	source.add_projected_obstruction(pts, -0.5, 2.5, true)


func _register_scene_night_lights() -> void:
	for b: Node in buildings_root.get_children():
		if b.has_method("get_night_light"):
			var l: OmniLight3D = b.call("get_night_light") as OmniLight3D
			if l != null:
				env_3d.register_night_light(l)


func _augment_shrine_bell() -> void:
	# Reuses the existing FoxShrine_NE artwork and attaches the swaying expansion bell directly (no duplicate shrine).
	var shrine: Node3D = buildings_root.get_node_or_null("FoxShrine_NE") as Node3D
	if shrine == null or not ResourceLoader.exists(EXPANSION_BELL_TEX):
		return
	if shrine.get_node_or_null("ShrineBellPivot") != null:
		return
	var pivot := Node3D.new()
	pivot.name = "ShrineBellPivot"
	pivot.rotation_degrees = Vector3(0.0, 45.0, 0.0)
	shrine.add_child(pivot)

	var bell := Sprite3D.new()
	bell.name = "ShrineBell"
	bell.texture = load(EXPANSION_BELL_TEX) as Texture2D
	bell.pixel_size = 0.0052
	bell.position = Vector3(0.0, 2.35, 0.04)
	bell.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	bell.alpha_scissor_threshold = 0.42
	bell.render_priority = 0
	bell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(bell)
	_shrine_bell = bell


func _augment_koi_pond_fish() -> void:
	# Keeps ONLY the single existing KoiPond_SE background and places 2 koi swimming horizontally in XZ inside the rim.
	var pond: Node3D = get_node_or_null("WaterSystem/KoiPond_SE") as Node3D
	if pond == null or not ResourceLoader.exists(EXPANSION_KOI_TEX):
		return
	if pond.get_node_or_null("Koi0") != null:
		return
	var koi_tex: Texture2D = load(EXPANSION_KOI_TEX) as Texture2D
	_koi_sprites.clear()
	for i: int in range(2):
		var koi := Sprite3D.new()
		koi.name = "Koi%d" % i
		koi.texture = koi_tex
		koi.hframes = 4
		koi.frame = i * 2
		koi.pixel_size = 0.0036
		koi.axis = Vector3.AXIS_Y
		koi.position = Vector3(0.0, 0.09, 0.0)
		koi.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		koi.alpha_scissor_threshold = 0.42
		koi.render_priority = 0
		koi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pond.add_child(koi)
		_koi_sprites.append(koi)
	_update_koi_pond_fish()


func _update_koi_pond_fish() -> void:
	if _koi_sprites.is_empty():
		return
	# Two gentle elliptical orbits in horizontal XZ inside KoiPond_SE shoreline (world_width=6.2 -> usable radius ~1.4m)
	var radii_x: Array[float] = [1.35, 0.92]
	var radii_z: Array[float] = [0.88, 0.62]
	var speeds: Array[float] = [0.42, -0.54]
	for i: int in range(_koi_sprites.size()):
		var koi: Sprite3D = _koi_sprites[i]
		if koi == null or not is_instance_valid(koi):
			continue
		var phase: float = _expansion_anim_t * speeds[i] + float(i) * PI
		var rx: float = radii_x[i]
		var rz: float = radii_z[i]
		var px: float = cos(phase) * rx
		var pz: float = sin(phase) * rz
		var vx: float = -sin(phase) * rx * speeds[i]
		var vz: float = cos(phase) * rz * speeds[i]
		koi.position = Vector3(px, 0.09, pz)
		koi.rotation.y = atan2(-vz, vx)
		koi.frame = int(_expansion_anim_t * 6.0 + float(i) * 2.0) % 4


func _apply_soft_daylight_calibration() -> void:
	if sun_light != null:
		sun_light.light_color = Color(0.99, 0.99, 1.0, 1.0)
		sun_light.light_energy = 0.42
		sun_light.shadow_enabled = true
		sun_light.shadow_opacity = 0.35
		sun_light.shadow_blur = 2.2
	if world_env != null and world_env.environment != null:
		var env: Environment = world_env.environment
		env.ambient_light_color = Color(0.95, 0.97, 1.0, 1.0)
		env.ambient_light_energy = 0.44
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.tonemap_exposure = 0.96
		env.glow_enabled = false


func _setup_ambient_fireflies() -> void:
	_fireflies = GPUParticles3D.new()
	_fireflies.name = "AmbientFireflies3D"
	_fireflies.position = Vector3(0.0, 1.6, 0.0)
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(18.0, 1.4, 18.0)
	pmat.direction = Vector3(0.0, 1.0, 0.0)
	pmat.spread = 180.0
	pmat.gravity = Vector3(0.0, 0.03, 0.0)
	pmat.initial_velocity_min = 0.12
	pmat.initial_velocity_max = 0.30
	pmat.scale_min = 0.12
	pmat.scale_max = 0.20

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.35, 0.75, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 0.96, 0.58, 0.0),
		Color(1.0, 0.94, 0.52, 0.95),
		Color(0.95, 0.86, 0.42, 0.85),
		Color(0.92, 0.80, 0.35, 0.0),
	])
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	pmat.color_ramp = grad_tex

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
	_fireflies.amount = 18
	_fireflies.lifetime = 4.5
	_fireflies.preprocess = 2.0
	_fireflies.fixed_fps = 30
	_fireflies.visibility_aabb = AABB(Vector3(-24.0, -2.0, -24.0), Vector3(48.0, 6.0, 48.0))
	_fireflies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fireflies.emitting = false
	effects_root.add_child(_fireflies)


func _connect_economy_signals() -> void:
	var econ: Node = get_tree().get_root().get_node_or_null("EconomyManager")
	if econ == null:
		return
	if econ.has_signal("currency_changed") and not econ.currency_changed.is_connected(_on_economy_currency_changed):
		econ.currency_changed.connect(_on_economy_currency_changed)
	if econ.has_signal("statistics_changed") and not econ.statistics_changed.is_connected(_on_economy_stats_changed):
		econ.statistics_changed.connect(_on_economy_stats_changed)
	if econ.has_signal("service_revenue_earned") and not econ.service_revenue_earned.is_connected(_on_service_revenue_earned):
		econ.service_revenue_earned.connect(_on_service_revenue_earned)

	var rp: Node = get_tree().get_root().get_node_or_null("ResortProgressionManager")
	if rp != null:
		if rp.has_signal("zone_unlocked") and not rp.zone_unlocked.is_connected(_on_zone_or_building_changed):
			rp.zone_unlocked.connect(_on_zone_or_building_changed)
		if rp.has_signal("resort_level_up") and not rp.resort_level_up.is_connected(_on_resort_level_changed):
			rp.resort_level_up.connect(_on_resort_level_changed)
	var bm: Node = get_tree().get_root().get_node_or_null("BuildingManager")
	if bm != null and bm.has_signal("building_state_changed") and not bm.building_state_changed.is_connected(_on_building_state_changed):
		bm.building_state_changed.connect(_on_building_state_changed)


func _on_zone_or_building_changed(_id: String) -> void:
	_sync_interest_point_locks()
	_refresh_hud()


func _on_building_state_changed(_building_id: String, _new_state: String) -> void:
	_sync_interest_point_locks()
	_refresh_hud()


func _on_resort_level_changed(_new_level: int) -> void:
	_refresh_hud()


func _sync_interest_point_locks() -> void:
	if interest_point_registry == null or get_tree() == null:
		return
	var rp: Node = get_tree().get_root().get_node_or_null("ResortProgressionManager")
	var bm: Node = get_tree().get_root().get_node_or_null("BuildingManager")
	for pt: InterestPoint3D in interest_point_registry.get_all_points():
		if pt == null:
			continue
		if pt.point_type == InterestPoint3D.PointType.ENTRANCE or pt.point_type == InterestPoint3D.PointType.EXIT or pt.point_type == InterestPoint3D.PointType.WANDER_POINT:
			pt.enabled = true
			continue
		var zone_ok: bool = true
		if rp != null and rp.has_method("is_service_point_unlocked"):
			zone_ok = bool(rp.call("is_service_point_unlocked", pt.point_id))
		var bld_ok: bool = true
		if bm != null and bm.has_method("get_building_by_service_id"):
			var bd: BuildingData = bm.call("get_building_by_service_id", pt.point_id) as BuildingData
			if bd != null:
				bld_ok = (bd.state == BuildingData.State.ACTIVE)
		pt.enabled = zone_ok and bld_ok


func _on_economy_currency_changed(_currency: String, _new_balance: int, _delta: int, _reason: String) -> void:
	_refresh_hud()


func _on_economy_stats_changed() -> void:
	_refresh_hud()


func _on_service_revenue_earned(_service_id: String, amount: int, _visit_id: String, world_pos: Vector3) -> void:
	if amount <= 0 or effects_root == null:
		return
	_spawn_floating_coins_popup(amount, world_pos)


func _spawn_floating_coins_popup(amount: int, world_pos: Vector3) -> void:
	var lbl := Label3D.new()
	lbl.text = "+%d Coins" % amount
	lbl.font_size = 34
	lbl.pixel_size = 0.0085
	lbl.outline_size = 8
	lbl.modulate = Color(1.0, 0.90, 0.42, 1.0)
	lbl.outline_modulate = Color(0.20, 0.12, 0.05, 0.92)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.render_priority = 12
	lbl.position = world_pos + Vector3(0.0, 2.35, 0.0)
	effects_root.add_child(lbl)

	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y + 1.15, 1.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 1.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(lbl, "outline_modulate:a", 0.0, 1.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(lbl.queue_free)


func _refresh_hud() -> void:
	if hud_label == null or wind_manager == null or env_3d == null:
		return
	var phases: Array[String] = ["MORNING", "DAY", "DUSK", "NIGHT"]
	var p_name: String = phases[clampi(int(env_3d.current_phase), 0, 3)]
	var coins: int = 0
	var gems: int = 0
	var session_rev: int = 0
	var econ: Node = get_tree().get_root().get_node_or_null("EconomyManager")
	if econ != null and econ.has_method("get_balance"):
		coins = int(econ.call("get_balance", "coins"))
		gems = int(econ.call("get_balance", "gems"))
		if "stats" in econ and econ.stats != null:
			session_rev = int(econ.stats.session_revenue_coins)
	hud_label.text = (
		"Coins: %d | Gems: %d | Guests: %d / %d | Session: +%d Coins\n"
		+ "Time: %s | Wind: %.1f — Drag: Pan | Wheel/Pinch: Zoom | 1/2/3: Wind | T: Time"
	) % [
		coins, gems, guest_spawner.get_active_guest_count(), guest_spawner.max_concurrent_guests, session_rev,
		p_name, wind_manager.base_strength
	]
