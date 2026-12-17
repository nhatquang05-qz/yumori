extends A1SampleSliceWorld

## Yumori — Complete Authoritative Concept A2 Playable Onsen Village.
## Promotes the approved Concept A2 watercolor art direction into the full production world:
##  - 180m x 180m seamlessly tiled watercolor meadow + full walkway network + dense valley forest framing
##  - Complete village landmarks: Main Onsen, Bathhouse, Ryokan Inn, Private Bamboo Bath, Fox Shrine & Torii,
##    Waterfall & Rotating Watermill, Arched Wooden Bridge, Walkable Ramen Kitchen, Walkable Tea Pavilion,
##    Koi Pond with smoothly swimming Koi, Reception Booth, and South Welcome Gate
##  - Continuous runtime environmental animation (wind-deformed canopies/bamboo/grass, flowing stream & waterfall,
##    falling sakura petals & maple leaves, rising steam & waterfall mist, swinging lanterns & wind chime,
##    top-pinned swaying noren, rotating watermill wheel, sliding kitchen door, swimming koi)
##  - Autonomous guest journey (Arrival -> Reception -> Onsen/Private Bath -> Ramen/Tea -> Relax -> Departure)
##    integrated with SaveManager v3, EconomyManager, BuildingManager, AnimalCollectionManager, QuestManager,
##    TutorialManager, WorldSpatialAudio3D, and ConceptHUD (100% Concept A2 art purity).

@export var populate_bath: bool = true

var foliage: Array[MeshInstance3D] = []
var visit_sequence: int = 0
var visitors: Dictionary = {}
var spatial_audio: WorldSpatialAudio3D = null

var _koi_entries: Array[Dictionary] = []
var _koi_time: float = 0.0
var _petal_particles: CPUParticles3D = null
var _maple_particles: CPUParticles3D = null
var _nav_carve_circles: Array[Dictionary] = [] # { pos: Vector3, radius: float }
var _landmark_nodes: Dictionary = {} # key -> Node3D for TutorialManager focus & HUD

## Autonomous guest journey state (active when guest_spawner.spawning_enabled == true)
var _guest_stage: Dictionary = {}        # guest_id -> int (0=Reception, 1=Bath, 2=Dine, 3=Relax, 4=Depart)
var _guest_active_visit: Dictionary = {} # guest_id -> { kind, visit_id, station, service_id, point_id }
var _visit_to_guest: Dictionary = {}     # visit_id -> guest_id
var _journey_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_journey_rng.randomize()
	_build_landscape()
	super._ready()
	_setup_waterfall_and_mill_effects()
	_setup_falling_nature_particles()
	_setup_production_integrations()

	camera_rig.ground_tapped.connect(_on_ground_tapped)
	for station in [ramen_kitchen, tea_pavilion]:
		station.service_completed.connect(_on_diner_finished)
		station.service_cancelled.connect(_on_diner_finished)
	if reception_booth != null and not reception_booth.ticket_issued.is_connected(_on_reception_ticket_issued):
		reception_booth.ticket_issued.connect(_on_reception_ticket_issued)

	if guest_spawner != null and guest_spawner.spawning_enabled:
		_wire_autonomous_guest_journey()

	if populate_bath:
		for species: String in ["capybara", "rabbit", "otter"]:
			var bather: HybridAnimal3D = _make_guest(species)
			bather.global_position = main_onsen.entry_point.global_position
			main_onsen.enter_bath("bath_" + species, bather)


func _process(delta: float) -> void:
	if get_tree() != null and get_tree().paused:
		return
	var dt: float = minf(delta, 0.05)
	_koi_time += dt
	_update_swimming_koi()


func _make_guest(species: String) -> HybridAnimal3D:
	var animal := preload("res://scenes/hybrid_3d/hybrid_animal_3d.tscn").instantiate() as HybridAnimal3D
	animal.concept_art = true
	animals_root.add_child(animal)
	animal.configure(animal_database.get_species(species), asset_registry)
	return animal


func _on_ground_tapped(world_pos: Vector3, _screen: Vector2) -> void:
	for station in [ramen_kitchen, tea_pavilion]:
		if station.global_position.distance_to(world_pos) < 3.3 and station.has_free_seat():
			order_at(station == tea_pavilion)
			return
	if reception_booth.global_position.distance_to(world_pos) < 2.6:
		reception_booth.start_serving("reception_%d" % Time.get_ticks_msec())


func order_at(tea: bool) -> String:
	visit_sequence += 1
	var ticket := "a2_%d_%d_%d" % [int(Time.get_unix_time_from_system() * 1000), get_instance_id(), visit_sequence]
	var diner: HybridAnimal3D = _make_guest("tanuki")
	var placed: bool = tea_pavilion.place_tea_order(ticket, diner) if tea else ramen_kitchen.place_order(ticket, diner)
	if not placed:
		diner.queue_free()
		return ""
	visitors[ticket] = diner
	return ticket


func _on_diner_finished(ticket: String, _seat: int) -> void:
	# Manual tap/QA diner cleanup
	if visitors.has(ticket):
		var animal: HybridAnimal3D = visitors.get(ticket)
		if is_instance_valid(animal):
			animal.queue_free()
		visitors.erase(ticket)
	# Autonomous guest journey handback
	if _visit_to_guest.has(ticket):
		var gid: String = str(_visit_to_guest[ticket])
		_visit_to_guest.erase(ticket)
		_guest_active_visit.erase(gid)
		var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers.get(gid, null) as AnimalBehaviorController3D
		if ctrl != null and is_instance_valid(ctrl):
			var animal2: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D
			if animal2 != null and is_instance_valid(animal2):
				animal2.set_state("idle", true)
			_guest_stage[gid] = 3 # Proceed to Relax / Scenic
			ctrl.start_lifecycle(AnimalStateMachine3D.State.IDLE)
			_plan_autonomous_step(gid, ctrl)


# ==============================================================================
# TERRAIN, STREAM & NAVIGATION (EXPANDED VALLEY — ZERO EXPOSED EDGES)
# ==============================================================================

func _stream_waypoints() -> PackedVector3Array:
	var points := PackedVector3Array()
	for p: Vector2 in [
		Vector2(5.4, -8.8), Vector2(5.4, -7.2), Vector2(5.1, -5.4), Vector2(4.9, -3.65),
		Vector2(4.38, -2.17), Vector2(3.22, -1.12), Vector2(1.68, -0.66),
		Vector2(0.50, 0.20), Vector2(0.0, 1.6), Vector2(-0.36, 2.70),
		Vector2(-1.2, 3.43), Vector2(-2.36, 3.65), Vector2(-4.55, 3.72),
		Vector2(-8.5, 3.85), Vector2(-14.5, 4.25), Vector2(-21.5, 4.75), Vector2(-29.0, 5.25),
	]:
		points.append(_uv_to_world(p.x, p.y, 0.04))
	return points


func _setup_terrain() -> void:
	## Expansive 180m x 180m seamless mirrored watercolor meadow so camera corners NEVER see an edge.
	var plane := PlaneMesh.new()
	plane.size = Vector2(180.0, 180.0)
	plane.subdivide_width = 32
	plane.subdivide_depth = 32
	terrain_mesh.mesh = plane

	if ResourceLoader.exists(terrain_shader) and ResourceLoader.exists(woodland_texture) and ResourceLoader.exists(moss_ochre_texture):
		_terrain_shader_mat = ShaderMaterial.new()
		_terrain_shader_mat.shader = load(terrain_shader) as Shader
		_terrain_shader_mat.set_shader_parameter("woodland_texture", load(woodland_texture))
		_terrain_shader_mat.set_shader_parameter("moss_ochre_texture", load(moss_ochre_texture))
		_terrain_shader_mat.set_shader_parameter("layout_mask", _build_slice_layout_mask())
		_terrain_shader_mat.set_shader_parameter("mask_world_extent", 36.0)
		_terrain_shader_mat.set_shader_parameter("world_uv_scale", 0.09)
		_terrain_shader_mat.set_shader_parameter("wind_strength", 1.0)
		terrain_mesh.material_override = _terrain_shader_mat

	if terrain_body.get_child_count() == 0:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(180.0, 0.2, 180.0)
		col.shape = box
		col.position = Vector3(0.0, -0.1, 0.0)
		terrain_body.add_child(col)


func _build_slice_layout_mask() -> ImageTexture:
	const RES: int = 512
	const EXT: float = 36.0
	var img: Image = Image.create(RES, RES, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	# Full cohesive village walkway network matching Art/02_Master_Map.png
	var segs: Array[Array] = [
		[_uv_to_world(-1.8, 20.5), _uv_to_world(-1.6, 15.2), 1.45], # South Gate -> Reception
		[_uv_to_world(-1.6, 15.2), _uv_to_world(0.5, 11.4),  1.40], # Reception -> South Plaza
		[_uv_to_world(0.5, 11.4),  _uv_to_world(0.5, 7.2),   1.45], # South Plaza -> Center Plaza
		[_uv_to_world(0.5, 11.4),  _uv_to_world(4.2, 14.8),  1.25], # South Plaza -> Koi Pond & Bench
		[_uv_to_world(0.5, 7.2),   _uv_to_world(-2.8, 7.6),  1.35], # Center Plaza -> Ramen Front
		[_uv_to_world(0.5, 7.2),   _uv_to_world(3.4, 7.4),   1.35], # Center Plaza -> Tea Pavilion
		[_uv_to_world(3.4, 7.4),   _uv_to_world(4.8, 12.2),  1.20], # Tea Pavilion -> Koi Pond
		[_uv_to_world(0.5, 7.2),   _uv_to_world(2.1, 2.0),   1.40], # Center Plaza -> Bridge East End
		[_uv_to_world(-2.1, 1.5),  _uv_to_world(-3.5, 0.2),  1.40], # Bridge West End -> Onsen Approach
		[_uv_to_world(-3.5, 0.2),  _uv_to_world(-1.4, -1.8), 1.40], # Approach -> Main Onsen Steps
		[_uv_to_world(-3.5, 0.2),  _uv_to_world(-4.6, -5.2), 1.30], # West Sakura Path -> Bathhouse
		[_uv_to_world(-4.6, -5.2), _uv_to_world(-1.5, -5.6), 1.35], # Bathhouse Courtyard
		[_uv_to_world(-1.5, -5.6), _uv_to_world(2.2, -5.6),  1.25], # Bathhouse -> Waterfall Overlook
		[_uv_to_world(-4.6, -5.2), _uv_to_world(-5.0, -10.8),1.30], # Path North -> Ryokan Terrace
		[_uv_to_world(-5.0, -10.8),_uv_to_world(0.2, -10.6), 1.30], # Ryokan -> Private Bamboo Bath
		[_uv_to_world(0.2, -10.6), _uv_to_world(5.2, -9.8),  1.25], # Private Bath -> Shrine Stairs
		[_uv_to_world(5.2, -9.8),  _uv_to_world(5.6, -13.2), 1.25], # Shrine Stairs -> Torii -> Fox Shrine
	]
	for seg: Array in segs:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		_paint_seg(img, RES, EXT, Vector2(a.x, a.z), Vector2(b.x, b.z), float(seg[2]), 0)

	if ramen_kitchen != null:
		_paint_circle(img, RES, EXT, Vector2(ramen_kitchen.global_position.x, ramen_kitchen.global_position.z), 3.4, 1, 0.95)
	if tea_pavilion != null:
		_paint_circle(img, RES, EXT, Vector2(tea_pavilion.global_position.x, tea_pavilion.global_position.z), 3.2, 1, 0.92)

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
	var h: float = 28.0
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
		_carve_circle(source, reception_booth.global_position, 1.25)
	var bathhouse: Node3D = get_node_or_null("Buildings/Bathhouse_A1") as Node3D
	if bathhouse != null:
		_carve_circle(source, bathhouse.global_position, 1.95)
	var mill: Node3D = get_node_or_null("Buildings/Watermill_A1") as Node3D
	if mill != null:
		_carve_circle(source, mill.global_position, 1.75)

	# Carve all added A2 village buildings, ponds, and hero trunks (keep bridge banks & doorways open!)
	for c: Dictionary in _nav_carve_circles:
		_carve_circle(source, c["pos"] as Vector3, float(c["radius"]))

	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source)
	nav_region.navigation_mesh = nav_mesh


# ==============================================================================
# COMPLETE CONCEPT A2 VILLAGE LANDSCAPE & CONTINUOUS ENVIRONMENTAL ANIMATIONS
# ==============================================================================

func _build_landscape() -> void:
	_nav_carve_circles.clear()
	_koi_entries.clear()
	_landmark_nodes.clear()

	var garden: Node3D = $Vegetation
	garden.rotation.y = PI / 4.0

	# --- 1. HERO & VILLAGE SAKURA TREES (anchored trunks + wind-deformed back/front canopies) ---
	var sakura_specs: Array[Dictionary] = [
		{"pos": Vector3(-5.0, 0.0, -3.8),  "scale": 1.00, "carve": 0.95}, # Hero Onsen Sakura
		{"pos": Vector3(-9.6, 0.0, -9.4),  "scale": 1.05, "carve": 0.95}, # West Ryokan Sakura
		{"pos": Vector3(-8.4, 0.0,  7.6),  "scale": 0.96, "carve": 0.90}, # Southwest Ramen Sakura
		{"pos": Vector3(-6.2, 0.0, 17.8),  "scale": 1.02, "carve": 0.95}, # South-West Gate Sakura
		{"pos": Vector3( 1.4, 0.0, 20.4),  "scale": 0.96, "carve": 0.95}, # South-East Gate Sakura (clear of Koi Pond!)
		{"pos": Vector3( 9.8, 0.0,  6.4),  "scale": 1.04, "carve": 0.95}, # East Tea Sakura
		{"pos": Vector3( 9.6, 0.0, 15.2),  "scale": 0.95, "carve": 0.90}, # Far-SE Koi Sakura
		{"pos": Vector3(-11.8, 0.0, -0.4), "scale": 1.08, "carve": 0.0},  # West Valley Frame
		{"pos": Vector3(-12.6, 0.0, 12.6), "scale": 1.06, "carve": 0.0},  # SW Valley Frame
		{"pos": Vector3(12.4, 0.0, -0.6),  "scale": 1.05, "carve": 0.0},  # East Valley Frame
		{"pos": Vector3(-2.6, 0.0, -18.2), "scale": 1.02, "carve": 0.0},  # North Ridge Sakura
	]
	for spec: Dictionary in sakura_specs:
		_add_sakura_tree(garden, spec["pos"] as Vector3, float(spec["scale"]), float(spec["carve"]))

	# --- 2. AUTUMN MAPLE TREES (anchored trunks + wind-swaying maple canopies around NE Shrine & Cliffs) ---
	var maple_specs: Array[Dictionary] = [
		{"pos": Vector3( 8.6, 0.0, -13.4), "scale": 1.05, "carve": 0.85}, # NE Shrine Maple
		{"pos": Vector3( 2.8, 0.0, -15.6), "scale": 0.96, "carve": 0.80}, # North Cliff Maple
		{"pos": Vector3(10.6, 0.0,  -6.4), "scale": 1.02, "carve": 0.85}, # East Watermill Maple
		{"pos": Vector3(13.2, 0.0, -11.8), "scale": 1.08, "carve": 0.0},  # Outer NE Frame Maple
		{"pos": Vector3(-13.4, 0.0, -14.2),"scale": 1.00, "carve": 0.0},  # Outer NW Frame Maple
	]
	for mspec: Dictionary in maple_specs:
		_add_maple_tree(garden, mspec["pos"] as Vector3, float(mspec["scale"]), float(mspec["carve"]))

	# --- 3. BAMBOO GROVES (anchored stems + flexible wind-driven leaves framing the valley) ---
	var bamboo_positions: Array[Vector3] = [
		# Waterfall & North-East bamboo (shifted clear of Fox Shrine Torii gate!)
		Vector3(7.4, 0, -9.6), Vector3(8.6, 0, -9.4), Vector3(9.6, 0, -9.6),
		# Dense North mountain ridge behind Ryokan / Private Bath / Shrine
		Vector3(-9.8, 0, -16.8), Vector3(-7.6, 0, -17.4), Vector3(-5.2, 0, -17.8),
		Vector3(-1.8, 0, -17.2), Vector3( 0.6, 0, -17.6), Vector3( 3.0, 0, -17.8),
		Vector3( 7.6, 0, -17.4), Vector3( 9.8, 0, -16.8), Vector3(11.8, 0, -15.6),
		# West valley bamboo screen (dry land north & south of stream)
		Vector3(-10.8, 0, -13.6), Vector3(-11.4, 0, -6.2), Vector3(-12.2, 0, 1.0),
		Vector3(-11.6, 0, 9.6), Vector3(-10.6, 0, 17.8), Vector3(-8.8, 0, 21.4),
		# East valley bamboo screen
		Vector3(10.6, 0, -9.8), Vector3(11.8, 0, -3.4), Vector3(11.8, 0, 2.8),
		Vector3(12.2, 0, 10.6), Vector3(11.0, 0, 18.8), Vector3(8.2, 0, 21.6),
		# South valley border clusters
		Vector3(-5.2, 0, 22.0), Vector3(1.2, 0, 22.2), Vector3(5.2, 0, 21.8),
	]
	for bp: Vector3 in bamboo_positions:
		ConceptArt.card(garden, "nature/bamboo_stems", 4.1, bp)
		foliage.append(ConceptArt.cloth_or_foliage(garden, "nature/bamboo_leaves", Vector2(2.85, 2.95), bp + Vector3(0.0, 1.72, 0.08)))

	# --- 4. JAPANESE PINES (framing cliffs, shrine hillside, and outer valley rim — zero bare horizon!) ---
	var pine_positions: Array[Vector4] = [
		# (u, v, width, carve_radius)
		Vector4(-13.8, -17.8, 4.4, 0.0), Vector4(-14.6, -9.6, 4.5, 0.0), Vector4(-15.2, -2.6, 4.6, 0.0),
		Vector4(-15.0,   6.4, 4.5, 0.0), Vector4(-14.4, 15.2, 4.4, 0.0), Vector4(-11.6, 22.2, 4.6, 0.0),
		Vector4( 14.0, -17.6, 4.5, 0.0), Vector4( 14.8, -8.4, 4.6, 0.0), Vector4( 15.2,  0.4, 4.5, 0.0),
		Vector4( 14.8,   9.6, 4.5, 0.0), Vector4( 13.8, 17.8, 4.4, 0.0), Vector4( 10.8, 22.4, 4.6, 0.0),
		Vector4( -6.8, -20.8, 4.8, 0.0), Vector4(  0.0, -21.2, 4.8, 0.0), Vector4(  6.8, -20.8, 4.8, 0.0),
		Vector4( -4.2,  24.2, 4.6, 0.0), Vector4(  4.2,  24.2, 4.6, 0.0), Vector4(  0.0,  24.8, 4.6, 0.0),
		Vector4(  8.8,  -9.2, 3.3, 0.75), # Scenic pine near waterfall ridge
		Vector4( -8.4,  -1.8, 3.2, 0.75), # Scenic pine west of Onsen
	]
	for pp: Vector4 in pine_positions:
		var p_loc := Vector3(pp.x, 0.0, pp.y)
		ConceptArt.card(garden, "garden/pine", pp.z, p_loc)
		if pp.w > 0.0:
			_register_uv_obstacle(pp.x, pp.y, pp.w)

	# --- 5. GROUND COVER: GRASS TUFTS (wind-bending), GRASS/PATH/CREEK PATCHES, AZALEAS, ROCKS, FERNS ---
	for i: int in range(44):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var foot := Vector3(side * (7.2 + 3.4 * absf(sin(i * 2.13))), 0.0, -16.5 + float(i) * 0.88)
		foliage.append(ConceptArt.cloth_or_foliage(garden, "nature/grass_tuft_%02d" % (i % 3 + 1), Vector2(1.05, 1.05), foot))

	for gp: Vector3 in [
		Vector3(-7.4, 0.02, 12.2), Vector3(7.4, 0.02, 11.4), Vector3(-6.8, 0.02, -9.2),
		Vector3(2.8, 0.02, -8.8), Vector3(-7.6, 0.02, 1.8), Vector3(7.2, 0.02, 1.8),
		Vector3(2.4, 0.02, 16.4), Vector3(-5.8, 0.02, 14.8),
	]:
		var gpatch := ConceptArt.card(garden, "terrain/grass_patch", 2.3, gp, Vector2(0.5, 0.5))
		gpatch.rotation.x = -PI * 0.5

	for ppath: Vector3 in [Vector3(0.4, 0.025, 13.8), Vector3(-2.6, 0.025, -10.8), Vector3(3.2, 0.025, -10.2)]:
		var pp_card := ConceptArt.card(garden, "terrain/path_patch", 2.6, ppath, Vector2(0.5, 0.5))
		pp_card.rotation.x = -PI * 0.5

	# Subtle creek water-edge patch feeding into the western stream bend
	var creek_p := ConceptArt.card(garden, "terrain/creek_patch", 2.4, Vector3(-11.2, 0.032, 4.1), Vector2(0.5, 0.5))
	creek_p.rotation.x = -PI * 0.5

	for foot: Vector3 in [
		Vector3(-5.4, 0, 4.7), Vector3(3.7, 0, 3.1), Vector3(-2.4, 0, -6.4), Vector3(6.65, 0, 10.4),
		Vector3(-7.8, 0, -11.4), Vector3(3.4, 0, -12.6), Vector3(7.6, 0, -11.2), Vector3(7.2, 0, 15.2),
		Vector3(-4.6, 0, 16.4), Vector3(1.4, 0, 17.6), Vector3(-8.6, 0, 4.2), Vector3(8.4, 0, 4.6),
	]:
		ConceptArt.card(garden, "terrain/azalea", 1.38, foot)

	# Waterfall rocks & continuous animated water sheet
	ConceptArt.card(garden, "water/falls_rocks_static", 4.6, Vector3(5.45, 0, -7.55))
	var falls := ConceptArt.card(garden, "water/falls_sheet", 3.6, Vector3(5.4, 0.09, -7.15))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/living_artwork/living_water_25d.gdshader")
	mat.set_shader_parameter("albedo_texture", falls.texture)
	mat.set_shader_parameter("waterfall_mode", true)
	falls.material_override = mat

	for at: Vector3 in [
		Vector3(-4.7, 0, -6.6), Vector3(1.6, 0, -7.1), Vector3(3.2, 0, -5.6),
		Vector3(-5.8, 0, 5.5), Vector3(3.9, 0, 4.8), Vector3(-4.45, 0, 13.6), Vector3(4.5, 0, 13.9),
		Vector3(-8.2, 0, -12.6), Vector3(2.8, 0, -13.4), Vector3(8.0, 0, -10.8),
		Vector3(7.6, 0, 12.8), Vector3(-5.4, 0, 18.6), Vector3(2.2, 0, 19.2),
	]:
		ConceptArt.card(garden, "terrain/moss_rock", 1.55, at)
		ConceptArt.card(garden, "water/bank_fern", 1.7, at + Vector3(0.27, 0, 0.3))

	for at: Vector3 in [
		Vector3(0.3, 0.03, 12.8), Vector3(1.0, 0.03, 7.2), Vector3(-3.7, 0.03, 0.8),
		Vector3(-1.0, 0.03, -5.55), Vector3(-1.8, 0.03, 16.4), Vector3(-4.4, 0.03, -9.8),
		Vector3(2.8, 0.03, 14.4),
	]:
		var steps := ConceptArt.card(garden, "terrain/steps", 1.45, at)
		steps.rotation.x = -PI * 0.5

	# --- 6. WATERMILL WITH CONTINUOUSLY ROTATING WHEEL ---
	var mill: Node3D = $Buildings/Watermill_A1
	mill.rotation.y = PI / 4.0
	ConceptArt.card(mill, "village/mill_house", 3.6, Vector3.ZERO)
	var wheel := HingedMechanism3D.new()
	wheel.name = "WatermillWheelHinge"
	wheel.mode = HingedMechanism3D.Mode.WHEEL
	wheel.radians_per_sec = 0.66
	wheel.position = Vector3(-1.35, 0.84, 0.22)
	mill.add_child(wheel)
	ConceptArt.card(wheel, "village/mill_wheel", 1.95, Vector3.ZERO, Vector2(0.5, 0.5))
	_landmark_nodes["watermill"] = mill

	# --- 7. COMPLETE VILLAGE LANDMARKS (RYOKAN, PRIVATE BATH, FOX SHRINE & TORII, KOI POND, GATE, BATHHOUSE PROPS) ---
	_build_bathhouse_details()
	_build_ryokan_inn()
	_build_private_bamboo_bath()
	_build_fox_shrine_and_torii()
	_build_koi_pond_and_bench()
	_build_south_entrance_and_plaza()


func _add_sakura_tree(parent: Node3D, trunk_pos: Vector3, scale_f: float, carve_radius: float) -> void:
	ConceptArt.card(parent, "nature/sakura_trunk", 5.2 * scale_f, trunk_pos)
	ConceptArt.card(parent, "nature/sakura_branch", 2.55 * scale_f, trunk_pos + Vector3(1.05, 2.58, 0.05) * scale_f)
	foliage.append(ConceptArt.cloth_or_foliage(parent, "nature/sakura_canopy_back", Vector2(5.9, 4.1) * scale_f, trunk_pos + Vector3(0.0, 2.55, -0.1) * scale_f))
	foliage.append(ConceptArt.cloth_or_foliage(parent, "nature/sakura_canopy_front", Vector2(4.6, 3.0) * scale_f, trunk_pos + Vector3(0.5, 2.85, 0.12) * scale_f))
	if carve_radius > 0.0:
		_register_uv_obstacle(trunk_pos.x, trunk_pos.z, carve_radius)


func _add_maple_tree(parent: Node3D, trunk_pos: Vector3, scale_f: float, carve_radius: float) -> void:
	ConceptArt.card(parent, "building/maple_trunk", 4.4 * scale_f, trunk_pos)
	foliage.append(ConceptArt.cloth_or_foliage(parent, "building/maple_canopy", Vector2(4.9, 3.6) * scale_f, trunk_pos + Vector3(0.0, 2.25, 0.08) * scale_f))
	if carve_radius > 0.0:
		_register_uv_obstacle(trunk_pos.x, trunk_pos.z, carve_radius)


func _build_bathhouse_details() -> void:
	var bathhouse: Node3D = get_node_or_null("Buildings/Bathhouse_A1") as Node3D
	if bathhouse == null:
		return
	var detail := Node3D.new()
	detail.name = "BathhouseDetails"
	detail.rotation.y = PI / 4.0
	bathhouse.add_child(detail)
	# Wooden tub & folded towel accents beside Bathhouse entrance (bathhouse.png already has its own painted blue noren)
	ConceptArt.card(detail, "garden/towel", 0.52, Vector3(-1.75, 0.0, 0.72))
	ConceptArt.card(detail, "garden/bucket", 0.62, Vector3(1.85, 0.0, 0.70))


func _build_ryokan_inn() -> void:
	var bldg_root: Node3D = $Buildings
	var ryokan := Node3D.new()
	ryokan.name = "RyokanInn_A2"
	ryokan.position = _uv_to_world(-5.4, -13.4, 0.0)
	bldg_root.add_child(ryokan)
	_landmark_nodes["guest_house"] = ryokan

	var vis := Node3D.new()
	vis.name = "Visuals"
	vis.rotation.y = PI / 4.0
	ryokan.add_child(vis)

	ConceptArt.card(vis, "village/ryokan", 6.2, Vector3.ZERO)
	var lantern := HingedMechanism3D.new()
	lantern.name = "RyokanLantern"
	lantern.mode = HingedMechanism3D.Mode.LANTERN
	lantern.axis = Vector3.BACK
	lantern.radians_per_sec = 1.05
	lantern.reach_degrees = 4.2
	lantern.phase = 0.4
	lantern.position = Vector3(-1.85, 2.25, 0.58)
	vis.add_child(lantern)
	ConceptArt.card(lantern, "building/lantern_hanging", 0.72, Vector3.ZERO, Vector2(0.5, 0.04))

	# Stone stairs leading down from Ryokan terrace to garden walkway
	var stairs := ConceptArt.card(vis, "garden/stairs", 2.1, Vector3(0.2, 0.02, 2.15))
	stairs.rotation.x = -PI * 0.25

	ConceptArt.blocker(vis, "RyokanFootprint", Vector3(0.0, 1.1, -0.15), Vector3(4.6, 2.2, 2.2))
	_register_uv_obstacle(-5.4, -13.4, 2.35)

	var ip := InterestPoint3D.new()
	ip.name = "RyokanServicePoint"
	ip.point_id = "service_guest_house"
	ip.point_type = InterestPoint3D.PointType.SERVICE_POINT
	ip.capacity = 2
	ip.interaction_duration_min = 4.5
	ip.interaction_duration_max = 6.5
	ip.preferred_animation = "idle"
	ip.position = _uv_to_world(-5.4, -10.5, 0.0) - ryokan.position
	ryokan.add_child(ip)


func _build_private_bamboo_bath() -> void:
	var bldg_root: Node3D = $Buildings
	var p_bath := Node3D.new()
	p_bath.name = "PrivateBath_A2"
	p_bath.position = _uv_to_world(0.4, -13.0, 0.0)
	bldg_root.add_child(p_bath)
	_landmark_nodes["private_bath"] = p_bath

	var vis := Node3D.new()
	vis.name = "Visuals"
	vis.rotation.y = PI / 4.0
	p_bath.add_child(vis)

	# Flanking bamboo privacy fences + swaying onsen banner hung directly on the top bamboo rail
	ConceptArt.card(vis, "garden/bamboo_fence", 2.1, Vector3(-2.15, 0.0, -0.35))
	ConceptArt.card(vis, "garden/bamboo_fence", 2.1, Vector3( 2.15, 0.0, -0.35))
	ConceptArt.cloth_or_foliage(vis, "building/noren_onsen", Vector2(0.56, 0.68), Vector3(-2.15, 0.92, -0.26), true)
	# Cedar Private Tub + animated surface water neatly tucked inside the upper wooden rim + steam
	ConceptArt.card(vis, "building/private_tub", 3.6, Vector3.ZERO)
	var water := ConceptArt.card(vis, "onsen/bath_surface", 2.15, Vector3(0.0, 1.48, 0.14), Vector2(0.5, 0.53))
	water.rotation.x = -PI * 0.5
	water.scale.y = 0.62
	var bmat := ShaderMaterial.new()
	bmat.shader = preload("res://shaders/master_world/concept_bath.gdshader")
	bmat.set_shader_parameter("paint", water.texture)
	bmat.set_shader_parameter("surface_mask", ConceptArt.texture("onsen/bath_surface_mask"))
	water.material_override = bmat

	ConceptArt.card(vis, "garden/towel", 0.54, Vector3(1.55, 0.0, 0.85))
	ConceptArt.card(vis, "garden/bucket", 0.62, Vector3(-1.55, 0.0, 0.85))
	ConceptArt.card(vis, "building/basket", 0.68, Vector3(1.95, 0.0, 0.45))

	var steam := _make_a2_steam_particles("PrivateBathSteam", Vector3(0.0, 1.65, 0.0), 5, 1.05)
	vis.add_child(steam)

	ConceptArt.blocker(vis, "PrivateTubCollision", Vector3(0.0, 0.7, 0.0), Vector3(3.1, 1.4, 1.8))
	_register_uv_obstacle(0.4, -13.0, 1.85)

	var ip := InterestPoint3D.new()
	ip.name = "PrivateBathServicePoint"
	ip.point_id = "service_private_bath"
	ip.point_type = InterestPoint3D.PointType.SERVICE_POINT
	ip.capacity = 1
	ip.interaction_duration_min = 4.5
	ip.interaction_duration_max = 6.5
	ip.preferred_animation = "bath"
	ip.position = _uv_to_world(0.4, -10.4, 0.0) - p_bath.position
	p_bath.add_child(ip)


func _build_fox_shrine_and_torii() -> void:
	var bldg_root: Node3D = $Buildings
	var shrine := Node3D.new()
	shrine.name = "FoxShrine_A2"
	shrine.position = _uv_to_world(5.8, -14.2, 0.0)
	bldg_root.add_child(shrine)
	_landmark_nodes["fox_shrine"] = shrine

	var vis := Node3D.new()
	vis.name = "Visuals"
	vis.rotation.y = PI / 4.0
	shrine.add_child(vis)

	ConceptArt.card(vis, "village/shrine", 4.4, Vector3.ZERO)
	# Vermilion Torii gate cleanly in front with 2 separate pillar colliders so guests walk through!
	ConceptArt.card(vis, "village/torii", 3.3, Vector3(-0.15, 0.0, 2.55))
	ConceptArt.blocker(vis, "ToriiPillarLeft", Vector3(-1.15, 1.1, 2.55), Vector3(0.32, 2.2, 0.32))
	ConceptArt.blocker(vis, "ToriiPillarRight", Vector3(0.85, 1.1, 2.55), Vector3(0.32, 2.2, 0.32))
	# Stone lanterns flanking Torii + stairs descending toward valley path
	ConceptArt.card(vis, "village/stone_lantern", 1.35, Vector3(-1.85, 0.0, 2.75))
	ConceptArt.card(vis, "village/stone_lantern", 1.35, Vector3( 1.55, 0.0, 2.75))
	var stairs := ConceptArt.card(vis, "garden/stairs", 2.35, Vector3(-0.2, 0.02, 4.25))
	stairs.rotation.x = -PI * 0.28

	ConceptArt.blocker(vis, "ShrineCollision", Vector3(0.0, 1.0, -0.2), Vector3(3.4, 2.0, 1.8))
	_register_uv_obstacle(5.8, -14.2, 1.85)

	var ip := InterestPoint3D.new()
	ip.name = "FoxShrineScenicPoint"
	ip.point_id = "scenic_fox_shrine"
	ip.point_type = InterestPoint3D.PointType.SCENIC_POINT
	ip.capacity = 2
	ip.interaction_duration_min = 3.0
	ip.interaction_duration_max = 5.0
	ip.preferred_animation = "idle"
	ip.position = _uv_to_world(5.6, -10.8, 0.0) - shrine.position
	shrine.add_child(ip)


func _build_koi_pond_and_bench() -> void:
	var bldg_root: Node3D = $Buildings
	var pond := Node3D.new()
	pond.name = "KoiPond_A2"
	pond.position = _uv_to_world(5.2, 13.6, 0.0)
	bldg_root.add_child(pond)
	_landmark_nodes["koi_pond"] = pond

	var vis := Node3D.new()
	vis.name = "Visuals"
	vis.rotation.y = PI / 4.0
	pond.add_child(vis)

	# Flat hand-painted watercolor koi pond surface
	var pond_card := ConceptArt.card(vis, "village/koi_pond", 5.2, Vector3(0.0, 0.05, 0.0), Vector2(0.5, 0.54))
	pond_card.rotation.x = -PI * 0.5
	pond_card.scale.y = 1.15

	# Two whole intact A2 Koi fish swimming smoothly in curved ellipses strictly INSIDE the pond water!
	var koi_cfgs: Array[Dictionary] = [
		{"rx": 0.96, "rz": 0.46, "speed": 0.46, "phase": 0.2, "scale": 0.92, "center": Vector3(-0.18, 0.13, 0.05)},
		{"rx": 0.80, "rz": 0.40, "speed": -0.39, "phase": 3.4, "scale": 0.80, "center": Vector3(0.24, 0.135, -0.06)},
	]
	for ki: int in range(koi_cfgs.size()):
		var cfg: Dictionary = koi_cfgs[ki]
		var koi := ConceptArt.card(vis, "garden/koi", float(cfg["scale"]), cfg["center"] as Vector3, Vector2(0.5, 0.5))
		koi.name = "SwimmingKoi_%d" % (ki + 1)
		koi.rotation.x = -PI * 0.5
		koi.render_priority = 1
		_koi_entries.append({
			"node": koi,
			"center": cfg["center"],
			"rx": float(cfg["rx"]),
			"rz": float(cfg["rz"]),
			"speed": float(cfg["speed"]),
			"phase": float(cfg["phase"]),
		})

	# Rest bench & stone lantern framing the Koi Pond (matching Art/02_Master_Map.png)
	ConceptArt.card(vis, "village/bench", 2.35, Vector3(-0.2, 0.0, 2.25))
	ConceptArt.card(vis, "village/stone_lantern", 1.35, Vector3(-1.95, 0.0, -0.95))

	ConceptArt.blocker(vis, "KoiPondWaterCollision", Vector3(0.0, 0.4, 0.0), Vector3(3.6, 0.8, 2.2))
	_register_uv_obstacle(5.2, 13.6, 2.05)

	var ip := InterestPoint3D.new()
	ip.name = "KoiPondRestPoint"
	ip.point_id = "rest_koi_bench"
	ip.point_type = InterestPoint3D.PointType.REST_POINT
	ip.capacity = 2
	ip.interaction_duration_min = 3.5
	ip.interaction_duration_max = 5.5
	ip.preferred_animation = "idle"
	ip.position = _uv_to_world(4.8, 16.5, 0.0) - pond.position
	pond.add_child(ip)


func _build_south_entrance_and_plaza() -> void:
	var bldg_root: Node3D = $Buildings
	var gate := Node3D.new()
	gate.name = "EntranceGate_A2"
	gate.position = _uv_to_world(-1.8, 19.8, 0.0)
	bldg_root.add_child(gate)
	_landmark_nodes["entrance"] = gate

	var vis := Node3D.new()
	vis.name = "Visuals"
	vis.rotation.y = PI / 4.0
	gate.add_child(vis)

	# Wooden entrance arch with 2 separate pillar colliders so arriving/departing guests walk RIGHT THROUGH!
	ConceptArt.card(vis, "building/entry_frame", 4.3, Vector3.ZERO)
	ConceptArt.cloth_or_foliage(vis, "building/noren_sakura", Vector2(0.72, 0.84), Vector3(-0.46, 2.52, 0.08), true)
	ConceptArt.cloth_or_foliage(vis, "building/noren_red", Vector2(0.72, 0.84), Vector3( 0.46, 2.52, 0.08), true)
	ConceptArt.blocker(vis, "GatePillarLeft", Vector3(-1.45, 1.2, 0.0), Vector3(0.32, 2.4, 0.32))
	ConceptArt.blocker(vis, "GatePillarRight", Vector3(1.45, 1.2, 0.0), Vector3(0.32, 2.4, 0.32))
	ConceptArt.card(vis, "village/stone_lantern", 1.35, Vector3(-2.35, 0.0, 0.65))
	ConceptArt.card(vis, "village/stone_lantern", 1.35, Vector3( 2.35, 0.0, 0.65))
	ConceptArt.card(vis, "garden/bamboo_fence", 2.2, Vector3(-3.85, 0.0, 0.25))
	ConceptArt.card(vis, "garden/bamboo_fence", 2.2, Vector3( 3.85, 0.0, 0.25))

	# Notice board & cozy stump near Reception plaza
	ConceptArt.card(vis, "garden/notice_board", 1.85, Vector3(-3.25, 0.0, -3.45))
	ConceptArt.card(vis, "garden/stump", 1.15, Vector3(3.15, 0.0, -2.65))


func _register_uv_obstacle(u: float, v: float, radius: float) -> void:
	_nav_carve_circles.append({"pos": _uv_to_world(u, v, 0.0), "radius": radius})


func _update_swimming_koi() -> void:
	for entry: Dictionary in _koi_entries:
		var koi: Sprite3D = entry["node"] as Sprite3D
		if koi == null or not is_instance_valid(koi):
			continue
		var center: Vector3 = entry["center"] as Vector3
		var rx: float = float(entry["rx"])
		var rz: float = float(entry["rz"])
		var spd: float = float(entry["speed"])
		var ph: float = float(entry["phase"])
		var a: float = _koi_time * spd + ph
		var x: float = cos(a) * rx
		var z: float = sin(a) * rz + sin(a * 2.0) * (rz * 0.16)
		var dx: float = -sin(a) * rx * spd
		var dz: float = (cos(a) * rz + cos(a * 2.0) * (rz * 0.32)) * spd
		koi.position = Vector3(center.x + x, center.y, center.z + z)
		# Smoothly align koi head with swim tangent + gentle tail wiggle
		var heading: float = atan2(dx, -dz)
		koi.rotation.y = heading + sin(_koi_time * 5.2 + ph) * 0.08


func _setup_waterfall_and_mill_effects() -> void:
	if river_3d == null:
		return
	var plunge := river_3d.get_node_or_null("WaterfallPlungeFoam") as Node3D
	if plunge != null:
		plunge.position = _uv_to_world(5.4, -7.0, 0.18)
	for splash_at: Vector3 in [_uv_to_world(5.35, -7.0, 0.09), _uv_to_world(5.05, -3.68, 0.08)]:
		var spray := river_3d._create_rock_collision_foam(splash_at)
		spray.mesh.material.albedo_texture = ConceptArt.texture("water/falls_spray")
		spray.mesh.size = Vector2(0.95, 0.95)
		spray.mesh.material.albedo_color = Color.WHITE
		river_3d.add_child(spray)

	# Continuous waterfall mist rising gently at plunge pool (water/mist.png)
	var mist := _make_a2_particle_emitter(
		"WaterfallMist",
		"water/mist",
		_uv_to_world(5.35, -6.75, 0.32),
		Vector3(0.85, 0.25, 0.65),
		5,
		2.6,
		Vector3(0.0, 0.42, 0.0),
		Vector3(0.03, 0.08, 0.0),
		Vector2(1.25, 1.25),
		0.32
	)
	river_3d.add_child(mist)

	# Watermill paddle splash foam (water/foam.png) where wheel blades dip into stream
	var wheel_foam := _make_a2_particle_emitter(
		"WatermillPaddleFoam",
		"water/foam",
		_uv_to_world(5.15, -3.95, 0.12),
		Vector3(0.45, 0.10, 0.45),
		6,
		1.4,
		Vector3(0.0, 0.22, 0.0),
		Vector3(-0.08, -0.05, 0.04),
		Vector2(0.75, 0.75),
		0.45
	)
	river_3d.add_child(wheel_foam)


func _setup_falling_nature_particles() -> void:
	if effects_root == null:
		return
	# Gentle falling Sakura petals drifting across the valley (building/sakura_petal.png)
	_petal_particles = _make_a2_particle_emitter(
		"SakuraPetalsParticles",
		"building/sakura_petal",
		_uv_to_world(-4.5, -2.5, 4.8),
		Vector3(9.5, 0.8, 12.0),
		18,
		6.2,
		Vector3(0.42, -0.58, 0.18),
		Vector3(0.06, -0.04, 0.02),
		Vector2(0.24, 0.24),
		0.88
	)
	_petal_particles.angle_min = -180.0
	_petal_particles.angle_max = 180.0
	_petal_particles.angular_velocity_min = -45.0
	_petal_particles.angular_velocity_max = 45.0
	effects_root.add_child(_petal_particles)

	# Gentle falling Autumn Maple leaves drifting around NE Shrine & Cliffs (garden/maple_leaf.png)
	_maple_particles = _make_a2_particle_emitter(
		"MapleLeavesParticles",
		"garden/maple_leaf",
		_uv_to_world(6.8, -11.8, 4.6),
		Vector3(5.5, 0.7, 5.5),
		9,
		5.8,
		Vector3(0.28, -0.55, 0.16),
		Vector3(0.05, -0.04, 0.02),
		Vector2(0.32, 0.32),
		0.85
	)
	_maple_particles.angle_min = -180.0
	_maple_particles.angle_max = 180.0
	_maple_particles.angular_velocity_min = -35.0
	_maple_particles.angular_velocity_max = 35.0
	effects_root.add_child(_maple_particles)


func _make_a2_steam_particles(pname: String, local_pos: Vector3, count: int, sz: float) -> CPUParticles3D:
	return _make_a2_particle_emitter(
		pname,
		"terrain/steam",
		local_pos,
		Vector3(0.85, 0.12, 0.55),
		count,
		3.0,
		Vector3(0.0, 0.38, 0.0),
		Vector3(0.04, 0.10, 0.02),
		Vector2(sz, sz),
		0.26
	)


func _make_a2_particle_emitter(
	pname: String,
	tex_key: String,
	pos: Vector3,
	extents: Vector3,
	count: int,
	life: float,
	dir: Vector3,
	grav: Vector3,
	quad_size: Vector2,
	alpha: float
) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = pname
	p.position = pos
	p.amount = count
	p.lifetime = life
	p.preprocess = life * 0.45
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extents
	p.direction = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.UP
	p.spread = 24.0
	p.gravity = grav
	p.initial_velocity_min = dir.length() * 0.65
	p.initial_velocity_max = dir.length() * 1.15
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ConceptArt.texture(tex_key)
	mat.albedo_color = Color(1.0, 1.0, 1.0, alpha)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.particles_anim_h_frames = 1
	mat.particles_anim_v_frames = 1
	mat.particles_anim_loop = false
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.vertex_color_use_as_albedo = false

	var q := QuadMesh.new()
	q.size = quad_size
	q.material = mat
	p.mesh = q
	return p


# ==============================================================================
# PRODUCTION SYSTEMS: SPATIAL AUDIO, TUTORIAL FOCUS, WIND & GUEST JOURNEY
# ==============================================================================

func _setup_production_integrations() -> void:
	_landmark_nodes["reception"] = reception_booth
	_landmark_nodes["main_onsen"] = main_onsen
	_landmark_nodes["food_stall"] = ramen_kitchen
	_landmark_nodes["tea_house"] = tea_pavilion

	# Isometric 3D Spatial Audio (gracefully silent if audio files not yet supplied)
	spatial_audio = WorldSpatialAudio3D.new()
	spatial_audio.name = "WorldSpatialAudio3D"
	add_child(spatial_audio)
	spatial_audio.setup(self)

	# Tutorial camera focus & camera pan/zoom progression
	if camera_rig != null and not camera_rig.camera_interacted.is_connected(_on_camera_interacted):
		camera_rig.camera_interacted.connect(_on_camera_interacted)
	var tut: Node = get_tree().get_root().get_node_or_null("TutorialManager")
	if tut != null and tut.has_signal("tutorial_focus_requested") and not tut.tutorial_focus_requested.is_connected(_on_tutorial_focus_requested):
		tut.tutorial_focus_requested.connect(_on_tutorial_focus_requested)


func _on_camera_interacted(_kind: String) -> void:
	var tut: Node = get_tree().get_root().get_node_or_null("TutorialManager")
	if tut != null and tut.has_method("notify_camera_interacted"):
		tut.call("notify_camera_interacted")


func _on_tutorial_focus_requested(target_key: String, instant: bool) -> void:
	if camera_rig == null:
		return
	var node: Node3D = _landmark_nodes.get(target_key, null) as Node3D
	if node != null and is_instance_valid(node):
		camera_rig.focus_world_position(node.global_position, instant)


func _wire_autonomous_guest_journey() -> void:
	if not guest_spawner.guest_spawned.is_connected(_on_autonomous_guest_spawned):
		guest_spawner.guest_spawned.connect(_on_autonomous_guest_spawned)
	if not guest_spawner.guest_left.is_connected(_on_autonomous_guest_left):
		guest_spawner.guest_left.connect(_on_autonomous_guest_left)

	var idx: int = 0
	var initial_stages: Array[int] = [0, 1, 2, 2, 3] # Reception, Onsen, Ramen/Tea, Tea/Ramen, Koi/Shrine
	for gid: String in guest_spawner.active_controllers.keys():
		var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers[gid] as AnimalBehaviorController3D
		if ctrl != null and is_instance_valid(ctrl):
			var animal: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D
			if animal != null:
				_record_species_visit(animal.species_id)
			_hook_autonomous_controller(ctrl)
			_guest_stage[gid] = initial_stages[idx % initial_stages.size()]
			_plan_autonomous_step(gid, ctrl)
		idx += 1
	_sync_guest_count_stat()


func _on_autonomous_guest_spawned(guest_id: String, species_id: String) -> void:
	_record_species_visit(species_id)
	_sync_guest_count_stat()
	var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers.get(guest_id, null) as AnimalBehaviorController3D
	if ctrl != null and is_instance_valid(ctrl):
		_hook_autonomous_controller(ctrl)
		_guest_stage[guest_id] = 0 # Start at Reception
		_plan_autonomous_step(guest_id, ctrl)


func _on_autonomous_guest_left(guest_id: String) -> void:
	_cleanup_autonomous_visit(guest_id, false)
	_guest_stage.erase(guest_id)
	_sync_guest_count_stat()


func _hook_autonomous_controller(ctrl: AnimalBehaviorController3D) -> void:
	ctrl.journey_planner = Callable(self, "_plan_autonomous_step")
	if not ctrl.behavior_state_changed.is_connected(_on_autonomous_state_changed):
		ctrl.behavior_state_changed.connect(_on_autonomous_state_changed)
	if not ctrl.service_interaction_completed.is_connected(_on_autonomous_interaction_completed):
		ctrl.service_interaction_completed.connect(_on_autonomous_interaction_completed)


func _plan_autonomous_step(guest_id: String, ctrl: AnimalBehaviorController3D) -> bool:
	if ctrl == null or interest_point_registry == null:
		return false
	var stage: int = int(_guest_stage.get(guest_id, 0))
	var animal: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D
	var sp_id: String = animal.species_id if animal != null else ""

	match stage:
		0: # Reception ticket check-in
			if reception_booth != null and not reception_booth.busy and ctrl.command_go_to_point("service_reception"):
				return true
			if ctrl.command_go_to_point("queue_reception"):
				return true
			_guest_stage[guest_id] = 1
			return _plan_autonomous_step(guest_id, ctrl)
		1: # Main Onsen or Private Bamboo Bath
			var can_bath: bool = sp_id in ["capybara", "rabbit", "otter"]
			if can_bath and main_onsen != null and main_onsen.has_free_seat(guest_id):
				if ctrl.command_go_to_point("service_main_onsen"):
					return true
			if _journey_rng.randf() < 0.45 and ctrl.command_go_to_point("service_private_bath"):
				return true
			_guest_stage[guest_id] = 2
			return _plan_autonomous_step(guest_id, ctrl)
		2: # Walkable Ramen Kitchen or Walkable Tea Pavilion
			var prefer_tea: bool = _journey_rng.randf() < 0.5
			var tea_pts: Array[String] = ["service_tea_house_seat_1", "service_tea_house_seat_2"]
			var ramen_pts: Array[String] = ["service_food_stall_seat_1", "service_food_stall_seat_2", "service_food_stall_seat_3"]
			var dining_pts: Array[String] = []
			if prefer_tea:
				dining_pts.append_array(tea_pts)
				dining_pts.append_array(ramen_pts)
			else:
				dining_pts.append_array(ramen_pts)
				dining_pts.append_array(tea_pts)
			for pid: String in dining_pts:
				if ctrl.command_go_to_point(pid):
					return true
			_guest_stage[guest_id] = 3
			return _plan_autonomous_step(guest_id, ctrl)
		3: # Relax & Sightsee (Koi Pond bench, Fox Shrine, Ryokan, Waterfall, Bridge)
			var scenic_pool: Array[String] = ["rest_koi_bench", "scenic_fox_shrine", "service_guest_house", "scenic_waterfall", "wander_a1_west", "wander_a1_east"]
			scenic_pool.shuffle()
			for pid: String in scenic_pool:
				if ctrl.command_go_to_point(pid):
					return true
			_guest_stage[guest_id] = 4
			return _plan_autonomous_step(guest_id, ctrl)
		_: # Depart cleanly through South Entrance Gate
			ctrl.command_leave()
			return true


func _on_autonomous_state_changed(guest_id: String, state_name: String) -> void:
	var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers.get(guest_id, null) as AnimalBehaviorController3D
	if ctrl == null or not is_instance_valid(ctrl):
		return
	var animal: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D
	if animal == null or not is_instance_valid(animal):
		return

	if state_name == "INTERACTING" or state_name == "RELAXING":
		var pt: InterestPoint3D = ctrl.current_point
		if pt == null:
			return
		var pid: String = pt.point_id
		visit_sequence += 1
		var vid: String = "%s#v%d" % [guest_id, visit_sequence]

		if pid == "service_reception" and reception_booth != null:
			if reception_booth.start_serving(vid):
				_guest_active_visit[guest_id] = {"kind": "reception", "visit_id": vid, "service_id": "service_reception", "pos": reception_booth.global_position}
				_visit_to_guest[vid] = guest_id
		elif pid == "service_main_onsen" and main_onsen != null:
			if main_onsen.enter_bath(guest_id, animal):
				_guest_active_visit[guest_id] = {"kind": "onsen", "visit_id": vid, "service_id": "service_main_onsen", "pos": main_onsen.global_position}
		elif pid.begins_with("service_food_stall_seat_") and ramen_kitchen != null:
			if ramen_kitchen.has_free_seat():
				ctrl.stop_lifecycle()
				if ramen_kitchen.place_order(vid, animal):
					_guest_active_visit[guest_id] = {"kind": "ramen", "visit_id": vid, "station": ramen_kitchen}
					_visit_to_guest[vid] = guest_id
				else:
					_guest_stage[guest_id] = 3
					ctrl.start_lifecycle(AnimalStateMachine3D.State.IDLE)
		elif pid.begins_with("service_tea_house_seat_") and tea_pavilion != null:
			if tea_pavilion.has_free_seat():
				ctrl.stop_lifecycle()
				if tea_pavilion.place_tea_order(vid, animal):
					_guest_active_visit[guest_id] = {"kind": "tea", "visit_id": vid, "station": tea_pavilion}
					_visit_to_guest[vid] = guest_id
				else:
					_guest_stage[guest_id] = 3
					ctrl.start_lifecycle(AnimalStateMachine3D.State.IDLE)
		elif pid == "service_private_bath" or pid == "service_guest_house":
			_guest_active_visit[guest_id] = {"kind": "facility", "visit_id": vid, "service_id": pid, "pos": pt.global_position}
	elif state_name == "LEAVING":
		_cleanup_autonomous_visit(guest_id, false)


func _on_reception_ticket_issued(visit_id: String) -> void:
	if not _visit_to_guest.has(visit_id):
		return
	var gid: String = str(_visit_to_guest[visit_id])
	_visit_to_guest.erase(visit_id)
	var rec: Dictionary = _guest_active_visit.get(gid, {})
	if str(rec.get("kind", "")) == "reception":
		_guest_active_visit.erase(gid)
		_award_economy_revenue("service_reception", visit_id, rec.get("pos", reception_booth.global_position) as Vector3)
		_guest_stage[gid] = 1


func _on_autonomous_interaction_completed(guest_id: String, point_id: String) -> void:
	var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers.get(guest_id, null) as AnimalBehaviorController3D
	var animal: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D if ctrl != null and is_instance_valid(ctrl) else null
	var rec: Dictionary = _guest_active_visit.get(guest_id, {})

	if str(rec.get("kind", "")) == "onsen" and main_onsen != null:
		main_onsen.leave_bath(guest_id, animal)
		_award_economy_revenue("service_main_onsen", str(rec.get("visit_id", "")), rec.get("pos", main_onsen.global_position) as Vector3)
		_guest_active_visit.erase(guest_id)
		_guest_stage[guest_id] = 2
	elif str(rec.get("kind", "")) == "facility":
		var sid: String = str(rec.get("service_id", ""))
		_award_economy_revenue(sid, str(rec.get("visit_id", "")), rec.get("pos", Vector3.ZERO) as Vector3)
		_guest_active_visit.erase(guest_id)
		_guest_stage[guest_id] = 2 if sid == "service_private_bath" else 4
	elif point_id == "service_reception":
		_guest_stage[guest_id] = 1
	elif point_id in ["rest_koi_bench", "scenic_fox_shrine", "scenic_waterfall", "wander_a1_west", "wander_a1_east"]:
		_guest_stage[guest_id] = 4 # Ready to depart after scenic enjoyment!


func _cleanup_autonomous_visit(guest_id: String, completed: bool) -> void:
	if not _guest_active_visit.has(guest_id):
		return
	var rec: Dictionary = _guest_active_visit[guest_id]
	_guest_active_visit.erase(guest_id)
	var kind: String = str(rec.get("kind", ""))
	var vid: String = str(rec.get("visit_id", ""))
	_visit_to_guest.erase(vid)
	if completed:
		return
	if kind == "onsen" and main_onsen != null:
		var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers.get(guest_id, null) as AnimalBehaviorController3D
		var animal: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D if ctrl != null and is_instance_valid(ctrl) else null
		main_onsen.leave_bath(guest_id, animal)
	elif kind == "reception" and reception_booth != null:
		reception_booth.cancel_serving(vid)
	elif (kind == "ramen" or kind == "tea") and rec.has("station"):
		var st: Node = rec["station"] as Node
		if st != null and is_instance_valid(st) and st.has_method("cancel_visit"):
			st.call("cancel_visit", vid)


func _award_economy_revenue(service_id: String, visit_id: String, world_pos: Vector3) -> void:
	if get_tree() == null or service_id.is_empty() or visit_id.is_empty():
		return
	var econ: Node = get_tree().get_root().get_node_or_null("EconomyManager")
	if econ != null and econ.has_method("record_service_completed"):
		econ.call("record_service_completed", service_id, visit_id, world_pos)


func _record_species_visit(species_id: String) -> void:
	if get_tree() == null or species_id.is_empty():
		return
	var cm: Node = get_tree().get_root().get_node_or_null("AnimalCollectionManager")
	if cm != null and cm.has_method("record_animal_visit"):
		cm.call("record_animal_visit", species_id)


func _sync_guest_count_stat() -> void:
	if get_tree() == null or guest_spawner == null:
		return
	var econ: Node = get_tree().get_root().get_node_or_null("EconomyManager")
	if econ != null and econ.has_method("set_active_guest_count"):
		econ.call("set_active_guest_count", guest_spawner.get_active_guest_count())


func apply_wind_state(speed: float, strength: float, direction: Vector3) -> void:
	super.apply_wind_state(speed, strength, direction)
	for mesh: MeshInstance3D in foliage:
		if mesh == null or not is_instance_valid(mesh):
			continue
		var mat := mesh.material_override as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("wind_speed", speed)
			mat.set_shader_parameter("wind_strength", strength)
	if _petal_particles != null:
		_petal_particles.emitting = strength > 0.01
	if _maple_particles != null:
		_maple_particles.emitting = strength > 0.01
