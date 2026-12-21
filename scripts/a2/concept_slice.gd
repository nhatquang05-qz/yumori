extends A1SampleSliceWorld

## Yumori — Rebuilt Authoritative Concept A2 Playable Onsen Village (Idle Tycoon & Multi-Bridge Rework).
## Preserves 100% Concept A2 watercolor art direction while delivering:
##  - Spacious 220m x 220m valley with TWO arched wooden bridges (Main + East) creating connected walking loops
##  - Unobstructed Reception Plaza with 3 outgoing walkways (West Dining/Market, Center Bridge/Onsen, East Koi/Tea/East Bridge)
##  - 18 independent multi-instance facilities (8 starter ACTIVE + 10 instant-unlock expansion plots) across 8 service types
##  - Central FacilityRegistry3D with atomic reservations, queues, utilization balancing, and real Private Bath soaking
##  - Full guest lifecycle (ARRIVE -> CHECK_IN -> SELECT_ACTIVITY -> RESERVE -> WALK -> WAIT -> USE -> COMPLETE -> NEXT -> REST -> EXIT)
##  - Direct tap-to-inspect facility upgrade card + dev-only F3 WorldDebugOverlay3D.

## Preview-only bathers have no booking or checkout. Never mix them with live guests.
@export var populate_bath: bool = false

@onready var bridge_east: MasterBridge3D = get_node_or_null("WaterSystem/Bridges/Bridge_East_Wood") as MasterBridge3D

@onready var _valley_settings := get_node("/root/SettingsManager")
var _wildlife := preload("res://scripts/a2/life/wildlife.gd").new()
var _baths := preload("res://scripts/a2/life/baths.gd").new()
var _crowd := preload("res://scripts/a2/life/resort_crowd.gd").new()
var _moments := preload("res://scripts/a2/life/moments.gd").new()
var _night_garden := preload("res://scripts/a2/night_garden.gd").new()
var _light_mask := preload("res://scripts/a2/valley_light_mask.gd").new()
var _light_materials: Array[ShaderMaterial] = []
var _pool_rim: Array[Sprite3D] = []
var _unlit_scenery: Array[Sprite3D] = []
const STATIC_SCENERY := [
	"sakura_trunk", "maple_trunk", "sakura_branch", "bath_rim_back", "bath_rim_front",
	"bath_spout_bamboo", "bamboo_stems", "moss_rock", "azalea", "bamboo_fence", "onsen_screen"
]
var _rim := preload("res://scripts/a2/valley_rim.gd").new()
var foliage: Array[MeshInstance3D] = []
var visit_sequence: int = 0
var _vip: RefCounted
var _vip_marker: TextureRect
var _vip_animal: HybridAnimal3D
var visitors: Dictionary = {}
var spatial_audio: WorldSpatialAudio3D = null
var facility_registry: FacilityRegistry3D = null
var debug_overlay: WorldDebugOverlay3D = null
var tub_water_debug_overlay: PrivateTubWaterDebugOverlay = null

var _koi_entries: Array[Dictionary] = []
var _koi_time: float = 0.0
var _scenery_bases: Array[Rect2] = [] # UV footprints without overhanging branches.
var _nav_carve_circles: Array[Dictionary] = [] # { pos: Vector3, radius: float }
var _landmark_nodes: Dictionary = {}           # key -> Node3D
var _facility_nodes: Dictionary = {}           # building_id -> { root, plot_vis, built_vis, pos, type, soak_pos }

## Guest lifecycle state (active when guest_spawner.spawning_enabled == true)
## Stages:
##   0 = CHECK_IN (Reception)
##   1 = PRIMARY_ACTIVITY (Onsen / Private Bath / Dining / Shop / Wellness)
##   2 = SECONDARY_ACTIVITY (Different facility type for rich variety)
##   3 = REST_OR_EXPLORE (Scenic / Koi / Shrine / East Garden across bridges)
##   4 = EXIT_VILLAGE
var _guest_stage: Dictionary = {}             # guest_id -> int
var _guest_visited_types: Dictionary = {}     # guest_id -> Array[String]
var _guest_visited_instances: Dictionary = {} # guest_id -> Array[String]
var _guest_failed_instances: Dictionary = {}  # guest_id -> Array[String]
var _guest_active_plan: Dictionary = {}       # guest_id -> Dictionary
var _visit_to_guest: Dictionary = {}          # visit_id -> guest_id
var _active_tub_bathers: Dictionary = {}      # guest_id -> { animal, base_pos, phase }
var _reception_2: ReceptionBooth3D = null
var _journey_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _nav_rebake_queued: bool = false
var _demand_sync_timer: float = 0.0

## Measured 10-vertex irregular interior turquoise water polygon of koi_pond.png (in KoiPond_A2/Visuals XZ space, safe margin from rocks & lily pads)
const _KOI_WATER_POLY: PackedVector2Array = [
	Vector2(-0.22, 0.16), Vector2( 0.42, 0.18), Vector2( 0.62, 0.42),
	Vector2( 0.68, 0.74), Vector2( 0.56, 1.06), Vector2( 0.24, 1.26),
	Vector2(-0.18, 1.24), Vector2(-0.66, 1.06), Vector2(-1.02, 0.74),
	Vector2(-0.82, 0.36),
]

## Species-aware Bamboo Tub soaking offsets (in PrivateBath/Visuals local space, strictly between Back z=-0.16 & Front Rim z=+0.20).
## Fine-tuned slightly upward so head & upper chest remain comfortably visible above the water while front cedar rim occludes lower body.
const _TUB_SPECIES_OFFSETS: Dictionary = {
	"capybara":   Vector3(0.0, 0.68, 0.02),
	"rabbit":     Vector3(0.0, 0.74, 0.02),
	"otter":      Vector3(0.0, 0.78, 0.02),
	"tanuki":     Vector3(0.0, 0.88, 0.02),
	"shiba":      Vector3(0.0, 0.89, 0.02),
	"cat":        Vector3(0.0, 0.90, 0.02),
	"bear":       Vector3(0.0, 0.82, 0.02),
	"hamster":    Vector3(0.0, 0.90, 0.02),
	"duck":       Vector3(0.0, 0.89, 0.02),
	"squirrel":   Vector3(0.0, 0.88, 0.02),
	"hedgehog":   Vector3(0.0, 0.90, 0.02),
	"fox":        Vector3(0.0, 0.86, 0.02),
	"red_panda":  Vector3(0.0, 0.87, 0.02),
	"panda":      Vector3(0.0, 0.82, 0.02),
	"koala":      Vector3(0.0, 0.87, 0.02),
	"deer":       Vector3(0.0, 0.84, 0.02),
	"penguin":    Vector3(0.0, 0.88, 0.02),
	"arctic_fox": Vector3(0.0, 0.86, 0.02),
	"polar_bear": Vector3(0.0, 0.80, 0.02),
	"lop_rabbit": Vector3(0.0, 0.88, 0.02),
}


const BathAttendant := preload("res://scripts/a2/bath_attendant.gd")
const FacilityStaffActor := preload("res://scripts/a2/facility_staff_actor_3d.gd")
var bath_attendants: Dictionary = {}
var facility_staff_actors: Dictionary = {} # building_id -> FacilityStaffActor3D (B2-B6)
var _facility_active_visits: Dictionary = {} # building_id -> Array[Dictionary] {guest_id, visit_id, slot_idx}
var _tea2_kettle_hinge: HingedMechanism3D = null
var _tea2_stream_mesh: MeshInstance3D = null
var _walkway_segments: Array[Array] = []
var _tea2_pour_target: Vector3 = Vector3.ZERO
var _tea2_vis: Node3D = null
var _active_handover_tickets: Dictionary = {} # guest_id -> { "booth": ReceptionBooth3D, "visit_id": String }
var _reward_overlay_layer: CanvasLayer = null


func _setup_bath_staff() -> void:
	# Local X points along the rim. Attendants live under the built visuals so
	# an unopened plot never displays an employee or an additional bath prop.
	var anchors := {
		"main_onsen": Vector3(2.94, 0.02, 0.52),
		"main_onsen_2": Vector3(-2.1, 0.02, 0.46),
		"private_bath": Vector3(1.71, 0.04, 0.25),
		"private_bath_2": Vector3(-1.34, 0.04, 0.34),
		"private_bath_3": Vector3(-1.66, 0.04, 0.24),
	}
	for bid: String in anchors:
		var actor := BathAttendant.new()
		actor.setup(anchors[bid], bath_attendants.size())
		bath_attendants[bid] = actor
		if bid == "main_onsen":
			actor.position = actor.position.rotated(Vector3.UP, PI / 4)
			actor.rotation.y = PI / 4
			main_onsen.add_child(actor)
			main_onsen.bath_entered.connect(actor.welcome)
			main_onsen.bath_left.connect(actor.depart)
		else:
			_facility_nodes[bid].built_vis.add_child(actor)


func _ready() -> void:
	_journey_rng.randomize()

	facility_registry = FacilityRegistry3D.new()
	facility_registry.name = "FacilityRegistry3D"
	add_child(facility_registry)

	guest_spawner.ground_height = _ground.world_height
	camera_rig.terrain_mask = _ground.TERRAIN_LAYER
	river_3d.bank_height = _ground.world_height
	river_3d.bank_return = river_3d.to_local(_world(Vector2(_ground.TOE + 0.13, _ground.flights[1].center.y + 0.45)))
	river_3d.bank_contact = _bank_contact
	river_3d.profile = _layout.river if _layout.river[0].size() == 4 else []
	river_3d.river_waypoints = _stream_waypoints()
	_rim.configure_view(camera_rig, _uv(_layout.river[0]))
	_build_landscape()
	var start_time := env_3d.time_normalized
	super._ready()
	# The A1 setup forces a daylight preset. Restore this world's clock.
	env_3d.set_time_normalized(start_time)
	_register_all_facilities_in_registry()
	_moments.setup(self)
	_crowd.setup(self)
	_baths.setup(self)
	main_onsen.surface_contact.connect(func(pos: Vector3, entering: bool): _baths.touch(true,pos,entering))
	_setup_valley_lighting()
	_wildlife.setup(self)
	_valley_settings.settings_changed.connect(_update_valley_effects)
	_update_valley_effects()
	_setup_bath_staff()
	_setup_waterfall_and_mill_effects()
	_wildlife.track_ambient($Buildings, river_3d)
	_setup_production_integrations()
	var wallet := get_node_or_null("/root/EconomyManager")
	if wallet != null and wallet.has_signal("service_paid_at"):
		wallet.connect("service_paid_at",_show_guest_rewards)

	debug_overlay = WorldDebugOverlay3D.new()
	debug_overlay.name = "WorldDebugOverlay3D"
	add_child(debug_overlay)
	debug_overlay.setup(self)

	tub_water_debug_overlay = PrivateTubWaterDebugOverlay.new()
	tub_water_debug_overlay.name = "PrivateTubWaterDebugOverlay"
	add_child(tub_water_debug_overlay)
	tub_water_debug_overlay.setup(self)

	camera_rig.ground_tapped.connect(_on_ground_tapped)
	for station in [ramen_kitchen, tea_pavilion]:
		station.service_completed.connect(_on_diner_finished)
		station.service_cancelled.connect(_on_diner_cancelled)
	if reception_booth != null and not reception_booth.ticket_issued.is_connected(_on_reception_ticket_issued):
		reception_booth.ticket_issued.connect(_on_reception_ticket_issued)
	if _reception_2 != null and not _reception_2.ticket_issued.is_connected(_on_reception_ticket_issued):
		_reception_2.ticket_issued.connect(_on_reception_ticket_issued)

	_connect_building_manager_signals()
	garden.name = "DecorManager"
	add_child(garden)
	garden.attach(self,garden_layout)

	if guest_spawner != null and guest_spawner.has_method("set_world_bridges"):
		var world_bridges: Array = []
		if bridge_wood != null:
			world_bridges.append(bridge_wood)
		if bridge_east != null:
			world_bridges.append(bridge_east)
		guest_spawner.call("set_world_bridges", world_bridges)

	if guest_spawner != null and guest_spawner.spawning_enabled:
		_vip = get_node("/root/GameManager").vip
		_wire_autonomous_guest_journey()

	if populate_bath and not guest_spawner.spawning_enabled:
		for species: String in ["capybara", "rabbit", "otter"]:
			var bather: HybridAnimal3D = _make_guest(species)
			bather.global_position = main_onsen.entry_point.global_position
			main_onsen.enter_bath("bath_" + species, bather)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kc: Key = (event as InputEventKey).keycode
		if kc == KEY_F3:
			set_debug_overlay(not _debug_enabled)
			get_viewport().set_input_as_handled()
		elif kc == KEY_F8:
			set_tub_water_debug_enabled(tub_water_debug_overlay != null and not tub_water_debug_overlay.visible)
			get_viewport().set_input_as_handled()


func set_tub_water_debug_enabled(enabled: bool) -> void:
	if tub_water_debug_overlay != null:
		tub_water_debug_overlay.set_enabled(enabled)


func set_debug_overlay(enabled: bool) -> void:
	super.set_debug_overlay(enabled)
	if bridge_east != null:
		bridge_east.set_debug_overlay(enabled)
	if debug_overlay != null:
		debug_overlay.set_enabled(enabled)


func _process(delta: float) -> void:
	if get_tree() != null and get_tree().paused:
		return
	var dt: float = minf(delta, 0.05)
	if _vip != null:
		_vip.tick(delta)
	_wildlife.tick(dt)
	_baths.advance(delta)
	_moments.tick(delta)
	_crowd.tick(delta)
	_koi_time += dt
	_update_tea2_pour_stream()
	_update_dining_guests(dt)
	if _wildlife.pond_in_view:
		_update_swimming_koi()
	_update_tub_bather_bob()
	if _vip_marker != null:
		_position_vip_marker()
		_sync_vip_status()
	_demand_sync_timer += dt
	if _demand_sync_timer >= 2.0:
		_demand_sync_timer = 0.0
		_sync_progression_guest_demand()


func _make_guest(species: String) -> HybridAnimal3D:
	var animal := preload("res://scenes/hybrid_3d/hybrid_animal_3d.tscn").instantiate() as HybridAnimal3D
	animal.concept_art = true
	animals_root.add_child(animal)
	animal.configure(animal_database.get_species(species), asset_registry)
	return animal


func _on_ground_tapped(world_pos: Vector3, _screen: Vector2) -> void:
	if garden.is_preview_active():
		return
	if yumori_ui != null and yumori_ui.has_method("is_popup_open") and bool(yumori_ui.call("is_popup_open")):
		return
	if _hits_vip(_screen):
		yumori_ui.call("open_vip_card", _vip.active_id)
		return
	# Find closest interactive facility within tap radius and open its direct upgrade/unlock card
	var best_bid: String = ""
	var best_dist: float = 3.2
	for bid: String in _facility_nodes.keys():
		var info: Dictionary = _facility_nodes[bid]
		var fpos: Vector3 = info.get("pos", Vector3.ZERO) as Vector3
		var d: float = Vector2(world_pos.x - fpos.x, world_pos.z - fpos.z).length()
		var hit_r: float = float(info.get("tap_radius", 2.8))
		if d < hit_r and d < best_dist:
			best_dist = d
			best_bid = bid
	if best_bid.is_empty() and world_pos.distance_to(_on_ground(_site("watermill"))) < 2.55:
		best_bid = "watermill"
	if not best_bid.is_empty():
		if yumori_ui != null and yumori_ui.has_method("open_facility_card"):
			yumori_ui.call("open_facility_card", best_bid)
		return
	# Fallback quick station interaction when tapping dining / reception directly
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
	if visitors.has(ticket):
		var animal: HybridAnimal3D = visitors.get(ticket)
		if is_instance_valid(animal):
			animal.queue_free()
		visitors.erase(ticket)
	if _visit_to_guest.has(ticket):
		var gid: String = str(_visit_to_guest[ticket])
		_visit_to_guest.erase(ticket)
		var plan: Dictionary = _guest_active_plan.get(gid, {})
		var bid: String = str(plan.get("building_id", ""))
		var ftype: String = str(plan.get("facility_type", ""))
		_guest_active_plan.erase(gid)
		if facility_registry != null and not bid.is_empty():
			facility_registry.mark_service_completed(bid, gid)
		_play_happy_then_advance(gid, ftype, bid)


func _on_diner_cancelled(ticket: String, _seat: int) -> void:
	if visitors.has(ticket):
		var animal: HybridAnimal3D = visitors.get(ticket)
		if is_instance_valid(animal):
			animal.queue_free()
		visitors.erase(ticket)
	if _visit_to_guest.has(ticket):
		var gid: String = str(_visit_to_guest[ticket])
		_visit_to_guest.erase(ticket)
		_guest_active_plan.erase(gid)
		if facility_registry != null:
			facility_registry.release_guest(gid)
		var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers.get(gid, null) as AnimalBehaviorController3D if guest_spawner != null else null
		if ctrl != null and is_instance_valid(ctrl):
			var animal_c: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D
			if animal_c != null and is_instance_valid(animal_c):
				animal_c.set_state("idle", true)
			ctrl.start_lifecycle(AnimalStateMachine3D.State.IDLE)
			_plan_autonomous_step(gid, ctrl)


func _on_service_revenue_earned(_sid: String, _amount: int, _vid: String, _world_pos: Vector3) -> void:
	## Suppressed in Concept A2: _show_guest_rewards() renders unified +xu and +tim labels above buildings.
	pass


# ==============================================================================
# TERRAIN, TWO-BRIDGE STREAM & NAVIGATION (220m VALLEY — ZERO EXPOSED EDGES)
# ==============================================================================

var _layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_layout_a21.json"))


var _ground := preload("res://scripts/a2/terraced_ground.gd").new(_layout)
var garden_layout := preload("res://scripts/a2/garden_layout.gd").new()
var garden_bakes := 0
var garden := preload("res://scripts/a2/garden_manager.gd").new()
var _garden_fallback := {}
var _previous_cell_height := 0.0


func _on_ground(uv: Vector2, offset := 0.0) -> Vector3:
	return _world(uv, _ground.height(uv) + offset)


func _uv(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])


func _world(uv: Vector2, height := 0.0) -> Vector3:
	return _uv_to_world(uv.x, uv.y, height)


func _site(id: String, marker := "") -> Vector2:
	var site: Dictionary = _layout.sites[id]
	var center := _uv(site.center)
	return center if marker.is_empty() else center + _uv(site.local[marker])


func _land(id: String) -> Vector2:
	return _uv(_layout.landmarks[id])


func _queue(id: String) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for key in ["Q1", "Q2", "Q3"]:
		if _layout.sites[id].local.has(key):
			points.append(_on_ground(_site(id, key)))
	return points


func _enter_tree() -> void:
	# Place scene roots before their _ready builds seats, collision, staff and bridge rails.
	var roots := {"MainOnsenPool3D": "main_onsen", "Watermill_A1": "watermill",
		"WalkableRamenKitchen3D": "food_stall", "WalkableTeaPavilion3D": "tea_house",
		"ReceptionBooth3D": "reception"}
	for key: String in roots:
		get_node("Buildings/" + key).position = _on_ground(_site(roots[key]))
	$Buildings/Bathhouse_A1.position = _on_ground(_site("main_onsen", "backdrop"))
	$Buildings/StoneLantern_A1.position = _world(_land("lantern"))
	var points := {"Entrance_A1": "entrance", "Exit_A1": "exit", "Scenic_Waterfall": "falls_rest",
		"Wander_BridgeWest": "west_rest", "Wander_BridgeEast": "east_rest", "Wander_Plaza": "plaza"}
	for key: String in points:
		get_node("InterestPoints/" + key).position = _on_ground(_land(points[key]))
	for key: String in _layout.bridges:
		var br := get_node("WaterSystem/Bridges/" + key) as MasterBridge3D
		var spec: Dictionary = _layout.bridges[key]
		var axis := _world(_uv(spec.B) - _uv(spec.A))
		br.position = _world(_uv(spec.mid))
		br.isometric_yaw_deg = rad_to_deg(atan2(-axis.z, axis.x))
		br.rotation_degrees.y = br.isometric_yaw_deg
	$HybridCamera3D.position = _on_ground(_site("reception"))


func _stream_waypoints() -> PackedVector3Array:
	var points := PackedVector3Array()
	for control: Array in _layout.river:
		points.append(_world(_uv(control), 0.04))
	return points


func _bank_contact(world: Vector3, width: float) -> void:
	var local := $Vegetation.to_local(world) as Vector3
	_light_mask.contact(Vector2(local.x, local.z + 0.04), width * 1.12, width * 0.48, 0.74)


func _bank_distance(u: float, v: float) -> float:
	var p := _uv_to_world(u, v, 0.04)
	var nearest := INF
	for sample in river_3d.get_dense_river_samples():
		nearest = minf(nearest, p.distance_to(sample.world_pos) - sample.width * 0.5)
	return nearest


func _update_valley_effects(key: String = "", _value: Variant = null) -> void:
	if key != "" and key != "graphics_quality" and key != "reduced_motion":
		return
	var settings := _valley_settings
	# Same order as SettingsManager.VALID_QUALITIES and the two world shaders.
	var detail: int = settings.VALID_QUALITIES.find(settings.graphics_quality)
	var low := detail == 0
	var strength := 0.18 if settings.reduced_motion else (0.55 if low else 1.0)
	_rim.water.set_shader_parameter("motion",strength)
	_moments.settings(low,settings.reduced_motion)
	_baths.settings(low,settings.reduced_motion,detail)
	_wildlife.settings(low,settings.reduced_motion)
	_night_garden.sync_fireflies(env_3d.night_factor,settings)
	if _terrain_shader_mat != null:
		_terrain_shader_mat.set_shader_parameter("detail_level",detail)
		_terrain_shader_mat.set_shader_parameter("leaf_motion",not settings.reduced_motion and not low)


func _cache_painted_lighting() -> void:
	# Only inspect static artwork during setup. Keep character, guest and HUD
	# materials untouched, and reuse the same shader for repeated lanterns.
	var materials := {}
	var kinds := {"bathhouse":1, "ryokan":2, "ramen_posts_roof":0, "stone_lantern":3, "lantern_hanging":3,
		"onsen_lantern":3, "mill_house":0, "reception_roof":0, "tea_pavilion_posts_roof":0}
	for root_node in [$Buildings,$Vegetation]:
		for obj: GeometryInstance3D in root_node.find_children("*","GeometryInstance3D",true,false):
			var mat := obj.material_override as ShaderMaterial
			if mat != null:
				if mat.shader in [preload("res://shaders/master_world/master_staff_noren.gdshader"),preload("res://shaders/living_artwork/living_vegetation_25d.gdshader")]:
					_wildlife.wind_materials.append(mat)
				if mat.shader != null and mat.shader in [
					preload("res://shaders/master_world/concept_bath.gdshader"),
					preload("res://shaders/master_world/concept_tub_water.gdshader"),
					preload("res://shaders/master_world/concept_koi_pond.gdshader")]:
					if mat.shader == preload("res://shaders/master_world/concept_bath.gdshader"):
						_baths.register(obj,main_onsen.is_ancestor_of(obj))
						if main_onsen.is_ancestor_of(obj):
							mat.set_shader_parameter("main_pool",1.0)
					_light_materials.append(mat)
				continue
			var tex: Texture2D
			if obj is Sprite3D:
				tex = obj.texture
			elif obj.material_override is StandardMaterial3D:
				tex = obj.material_override.albedo_texture
			if tex == null:
				continue
			var key := tex.resource_path.get_file().get_basename()
			if obj is Sprite3D and key in ["bath_rim_back","bath_rim_front","bath_spout_bamboo"] and main_onsen.is_ancestor_of(obj):
				_pool_rim.append(obj)
			elif obj is Sprite3D and not obj.shaded and key in STATIC_SCENERY:
				_unlit_scenery.append(obj)
			if not kinds.has(key):
				continue
			if key in ["stone_lantern","onsen_lantern"] and obj.get_parent().name != &"ExpansionPlot":
				_register_existing_lamp(obj,key)
			if not materials.has(tex):
				var lit := ShaderMaterial.new()
				lit.shader = preload("res://shaders/master_world/valley_facade.gdshader")
				lit.set_shader_parameter("paint",tex)
				lit.set_shader_parameter("kind",kinds[key])
				materials[tex] = lit
				_light_materials.append(lit)
			obj.material_override = materials[tex]


func _register_existing_lamp(obj: GeometryInstance3D, key: String) -> void:
	# The standalone mesh and the three A2.2 lanterns already have shadows.
	var at: Vector3 = $Vegetation.to_local(obj.global_position)
	var site := ""
	for id: String in _facility_nodes:
		if _facility_nodes[id].root.is_ancestor_of(obj):
			site = id
			break
	var foot := 0.34 if obj is Sprite3D and key == "stone_lantern" else 0.0
	_light_mask.lamp(Vector2(at.x,at.z),1.88,0.63,site,foot)


func _setup_valley_lighting() -> void:
	_night_garden.build($Vegetation,$Buildings,$WaterSystem/Bridges,_facility_nodes,_ground,_light_mask)
	_cache_painted_lighting()
	_light_materials.append(_rim.water)
	if _terrain_shader_mat != null:
		_light_materials.append(_terrain_shader_mat)
		_refresh_light_mask()
		_terrain_shader_mat.set_shader_parameter("light_mask",_light_mask.texture)
		_terrain_shader_mat.set_shader_parameter("light_extent",Vector2(_light_mask.SIZE)/_light_mask.DENSITY)
	if river_3d.concept_art and river_3d.river_mesh_instance != null:
		var stream := river_3d.river_mesh_instance.material_override as ShaderMaterial
		if stream != null:
			_light_materials.append(stream)
	var channels := get_node_or_null("Vegetation/RimSprings")
	if channels != null:
		for channel in channels.get_children():
			for rock: Sprite3D in channel.get_children():
				_unlit_scenery.append(rock)
	env_3d.lighting_changed.connect(_sync_ground_light)
	_sync_ground_light(env_3d.night_factor,env_3d.twilight_warmth)


func _sync_ground_light(night: float, warmth: float) -> void:
	_wildlife.motion.night = night
	_moments.night = night
	_night_garden.sync(night,warmth,_valley_settings)
	_rim.sync_forest_light(night)
	for mat in _light_materials:
		mat.set_shader_parameter("night",night)
		mat.set_shader_parameter("twilight",warmth)
	# Keep the bath stones in the pool of warm light between the four posts.
	var rim_tint := Color.WHITE.lerp(Color(0.91,0.90,0.91),night)
	for sprite in _pool_rim:
		sprite.modulate = rim_tint
	var tint := Color.WHITE.lerp(Color(0.57,0.65,0.80),night)
	for sprite in _unlit_scenery:
		sprite.modulate = tint


func _refresh_light_mask() -> void:
	var active := {"watermill": true}
	for id: String in _facility_nodes:
		var built := _facility_nodes[id].get("built_vis") as Node3D
		active[id] = built == null or built.visible
	_night_garden.update_sites(active)
	_light_mask.update(_layout,active)


func _setup_terrain() -> void:
	terrain_mesh.mesh = _ground.build_mesh()
	terrain_body.collision_layer |= _ground.TERRAIN_LAYER
	var col := CollisionShape3D.new()
	var surface := terrain_mesh.mesh.create_trimesh_shape()
	surface.backface_collision = true
	col.shape = surface
	terrain_body.add_child(col)

	if ResourceLoader.exists(terrain_shader) and ResourceLoader.exists(woodland_texture) and ResourceLoader.exists(moss_ochre_texture):
		_terrain_shader_mat = ShaderMaterial.new()
		_terrain_shader_mat.shader = load(terrain_shader) as Shader
		_terrain_shader_mat.set_shader_parameter("woodland_texture", load(woodland_texture))
		_terrain_shader_mat.set_shader_parameter("moss_ochre_texture", load(moss_ochre_texture))
		_terrain_shader_mat.set_shader_parameter("ledge_stone", ConceptArt.texture("terrain/moss_rock"))
		_terrain_shader_mat.set_shader_parameter("ledge", Vector4(_ground.BANK, _ground.TOE,
			_ground.flights[1].center.y, _ground.NORTH))
		_terrain_shader_mat.set_shader_parameter("layout_mask", _build_slice_layout_mask())
		_terrain_shader_mat.set_shader_parameter("mask_world_extent", 68.0)
		_terrain_shader_mat.set_shader_parameter("world_uv_scale", 0.09)
		_terrain_shader_mat.set_shader_parameter("wind_strength", 1.0)
		terrain_mesh.material_override = _terrain_shader_mat
		_rim.build($Vegetation, _ground, _terrain_shader_mat)


func _build_slice_layout_mask() -> ImageTexture:
	const RES: int = 1024
	const EXT: float = 68.0
	# Build the live walkways even on a cache hit. Only the immutable RGBA
	# strokes are cached, never navigation, lighting or save state.
	var circles: Array[Array] = []
	var lines: Array[Array] = []

	var segs: Array[Array] = []
	for lane: Array in _layout.lanes.values():
		for i in range(1, lane.size()):
			segs.append([_world(_uv(lane[i - 1])), _world(_uv(lane[i])), 1.18])
	var trunk_count := segs.size()
	segs.append([_world(_land("entrance")), _queue("reception").back(), 0.90])
	for id: String in _layout.sites:
		var mark := "staff" if id == "watermill" else "entry"
		var entry := _world(_site(id, mark))
		var nearest := Vector3.INF
		for i in trunk_count:
			var node := Geometry3D.get_closest_point_to_segment(entry, segs[i][0], segs[i][1])
			if entry.distance_squared_to(node) < entry.distance_squared_to(nearest):
				nearest = node
		if entry.distance_to(nearest) > 0.01:
			segs.append([entry, nearest, 0.92])
		if id != "watermill":
			segs.append([entry, _world(_site(id, "exit")), 0.9])
			var last := entry
			for q in _queue(id):
				segs.append([last, q, 0.84])
				last = q
			circles.append([Vector2(entry.x, entry.z), 1.94, 0, 0.9])
		var center := _world(_site(id))
		circles.append([Vector2(center.x, center.z), _uv(_layout.sites[id].size).x * 0.84, 1, 0.95])
		if id != "watermill":
			lines.append([Vector2(center.x, center.z), Vector2(entry.x, entry.z), 3.25, 1])
	for seg: Array in segs:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		lines.append([Vector2(a.x, a.z), Vector2(b.x, b.z), float(seg[2]), 0])
	_walkway_segments = segs

	# Spacious welcoming Reception Forecourt
	var rec_plaza: Vector3 = _world(_site("reception", "entry"))
	circles.append([Vector2(rec_plaza.x, rec_plaza.z), 3.0, 0, 0.92])
	# Central Plaza hub
	var center_plaza: Vector3 = _world(_site("main_onsen", "exit"))
	circles.append([Vector2(center_plaza.x, center_plaza.z), 2.5, 0, 0.85])

	if ramen_kitchen != null:
		circles.append([Vector2(ramen_kitchen.global_position.x, ramen_kitchen.global_position.z), 3.4, 1, 0.95])
	if tea_pavilion != null:
		circles.append([Vector2(tea_pavilion.global_position.x, tea_pavilion.global_position.z), 3.2, 1, 0.92])

	if river_3d != null:
		var samples: Array[Dictionary] = river_3d.get_dense_river_samples(6)
		for i: int in range(samples.size() - 1):
			var p0: Vector3 = samples[i]["world_pos"]
			var p1: Vector3 = samples[i + 1]["world_pos"]
			var w: float = float(samples[i]["width"]) * 0.5 + 0.53
			lines.append([Vector2(p0.x, p0.z), Vector2(p1.x, p1.z), w, 2])

	const CACHE := "user://valley_layout_v1.rgba"
	var key := hash([RES, EXT, Color(0, 0, 0, 0), circles, lines])
	if FileAccess.file_exists(CACHE):
		var cached := FileAccess.open(CACHE, FileAccess.READ)
		if cached and cached.get_length() == RES * RES * 4 + 8 and cached.get_32() == key:
			var checksum := cached.get_32()
			var bytes := cached.get_buffer(RES * RES * 4)
			if bytes.size() == RES * RES * 4 and hash(bytes) == checksum:
				return ImageTexture.create_from_image(Image.create_from_data(RES, RES, false, Image.FORMAT_RGBA8, bytes))

	var img := Image.create(RES, RES, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# Per-channel max is independent of stroke order.
	for c in circles:
		_paint_circle(img, RES, EXT, c[0], c[1], c[2], c[3])
	for line in lines:
		_paint_seg(img, RES, EXT, line[0], line[1], line[2], line[3])
	var output := FileAccess.open(CACHE, FileAccess.WRITE)
	if output:
		var pixels := img.get_data()
		output.store_32(key)
		output.store_32(hash(pixels))
		output.store_buffer(pixels)
	return ImageTexture.create_from_image(img)


func _exclude_footprint(source: NavigationMeshSourceGeometryData3D, center: Vector2, half: Vector2) -> void:
	# Village axes follow the facade. Chamfer corners so guests turn around the
	# building without clipping its side or cutting across the counter.
	var cut := minf(half.x * 0.5, minf(0.48, half.y * 0.35))
	var x := half.x
	var z := half.y
	var points := PackedVector3Array()
	for offset: Vector2 in [
		Vector2(-x + cut, -z), Vector2(x - cut, -z), Vector2(x, -z + cut), Vector2(x, z - cut),
		Vector2(x - cut, z), Vector2(-x + cut, z), Vector2(-x, z - cut), Vector2(-x, -z + cut)]:
		points.append(_world(center + offset))
	source.add_projected_obstruction(points, -0.5, 2.5, true)


func _exit_tree() -> void:
	_crowd.clear()
	if _previous_cell_height > 0.0:
		NavigationServer3D.map_set_cell_height(get_world_3d().navigation_map, _previous_cell_height)


func _bake_slice_navigation() -> void:
	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = 0.50
	nav_mesh.agent_height = 1.50
	nav_mesh.agent_max_slope = 42.0
	nav_mesh.cell_size = 0.25
	nav_mesh.cell_height = 0.05
	nav_mesh.agent_max_climb = 0.25
	nav_mesh.detail_sample_distance = 2.0
	nav_mesh.detail_sample_max_error = 0.5
	if _previous_cell_height == 0.0:
		var map := get_world_3d().navigation_map
		_previous_cell_height = NavigationServer3D.map_get_cell_height(map)
		NavigationServer3D.map_set_cell_height(map, nav_mesh.cell_height)

	var source := NavigationMeshSourceGeometryData3D.new()
	_ground.add_navigation(source)

	var bridge_centers: Array[Vector3] = []
	for br: MasterBridge3D in [bridge_wood, bridge_east]:
		if br != null:
			bridge_centers.append(br.global_position)
			# The terrain already meets the deck. Trim the extended nav apron
			# at C2 to avoid laying a flat floor beneath the west approach.
			var deck := br.get_walkable_nav_faces()
			if br == bridge_east:
				for i in deck.size():
					var local := br.to_local(deck[i])
					local.x = clampf(local.x,-br.span_length*0.5,br.span_length*0.5)
					deck[i] = br.to_global(local)
			source.add_faces(deck, Transform3D.IDENTITY)
			# Carve solid railing barriers so Recast NEVER shortcuts sideways through bridge railings!
			for rail_poly: PackedVector3Array in br.get_railing_nav_obstructions():
				source.add_projected_obstruction(rail_poly, -0.5, 2.5, true)

	if river_3d != null:
		if not is_instance_valid(river_3d.river_collision_body):
			river_3d.build_shoreline_rocks_and_collision(bridge_centers, bridge_wood.deck_width * 0.5, true, $Buildings/Watermill_A1/WatermillWheelHinge)
		for wp: PackedVector3Array in river_3d.get_water_exclusion_polygons(bridge_centers, bridge_wood.deck_width * 0.5, 0.72):
			source.add_projected_obstruction(wp, -0.5, 2.5, true)

	# Projected cuts are applied after agent erosion, so include clearance here.
	# Keep queue and entrance markers outside. Service steps still own the last
	# short movement from the entrance to a reserved seat.
	for id: String in _layout.sites:
		var plot := _facility_nodes.get(id, {}).get("plot_vis") as Node3D
		if is_instance_valid(plot) and plot.visible:
			_exclude_footprint(source, _site(id) + Vector2(0, -0.35), Vector2(1.05, 0.65))
			_carve_circle(source, _world(_site(id) + Vector2(1.15, 0.25)), 0.73)
			continue
		var half := _uv(_layout.sites[id].size) * 0.5 + Vector2(0.32, 0.32)
		if id == "main_onsen":
			half = Vector2(4.05, 3.04)
		_exclude_footprint(source, _site(id), half)
	_exclude_footprint(source, _site("main_onsen", "backdrop"), Vector2(2.75, 1.6))
	_exclude_footprint(source, _land("shrine"), Vector2(2.2, 1.55))
	_exclude_footprint(source, _land("koi"), Vector2(2.42, 1.65))
	for u in [-1.15, 0.85]:
		_carve_circle(source, _world(_land("shrine") + Vector2(u, 2.55)), 0.46)
	for side in [-1, 1]:
		_carve_circle(source, _world(_land("entrance") + Vector2(side * 1.45, 0)), 0.50)

	# Props use the same screen-aligned axes as their artwork. Fixed cuts are
	# baked once per layout, shared by D1 and the sightseeing route cache.
	for base in _scenery_bases:
		_exclude_footprint(source, base.get_center(), base.size * 0.5)
	for pin: Dictionary in _night_garden.standing_lamps():
		var site: String = pin.get("site", "")
		var built := _facility_nodes.get(site, {}).get("built_vis") as Node3D
		if built == null or built.visible:
			_carve_circle(source, _world(_uv(pin.uv)), 0.68)
	_carve_circle(source, _world(_land("lantern")), 0.75)
	_exclude_footprint(source, _land("entrance") + Vector2(-3.85, 0.25), Vector2(1.4, 0.64))
	_exclude_footprint(source, _land("entrance") + Vector2(-5.5, -1.75), Vector2(1.12, 0.64))
	for side in [-1, 1]:
		_carve_circle(source, _world(_land("exit") + Vector2(side * 2.15, 0.25)), 0.75)
	_exclude_footprint(source, _land("exit") + Vector2(2.85, -0.55), Vector2(0.98, 0.68))
	_carve_circle(source, _world(_land("east_bench") + Vector2(1.5, -0.3)), 0.72)
	for c: Dictionary in _nav_carve_circles:
		_carve_circle(source, c["pos"] as Vector3, float(c["radius"]))
	garden_layout.reserve(self, source)
	garden_bakes += 1
	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source)
	# Remove the Recast voxel offset, including at the ends of a ramp. Deck
	# traversal still uses the bridge's own piecewise arch, not the flat nav lane.
	var vertices := nav_mesh.vertices
	for i in vertices.size():
		vertices[i].y = _ground.world_height(vertices[i])
	nav_mesh.vertices = vertices
	nav_region.navigation_mesh = nav_mesh


func _queue_nav_rebake() -> void:
	if _nav_rebake_queued:
		return
	_nav_rebake_queued = true
	call_deferred("_flush_nav_rebake")


func _flush_nav_rebake() -> void:
	_nav_rebake_queued = false
	_bake_slice_navigation()
	if garden.is_inside_tree():
		garden.resync()


# ==============================================================================
# COMPLETE CONCEPT A2 VILLAGE LANDSCAPE & ALL 18 FACILITY INSTANCES
# ==============================================================================

func _build_landscape() -> void:
	_nav_carve_circles.clear()
	_scenery_bases.clear()
	_koi_entries.clear()
	_landmark_nodes.clear()
	_facility_nodes.clear()

	var garden: Node3D = $Vegetation
	garden.rotation.y = PI / 4.0
	_build_valley_edges(garden)

	_build_north_courts(garden)
	_build_market_edges(garden)
	for at in [Vector3(-6.7,0,-8.5), Vector3(20,0,14), Vector3(-19,0,24), Vector3(11,0,35), Vector3(-6,0,29), Vector3(-21,0,14), Vector3(21,0,26), Vector3(-7,0,37), Vector3(-20,0,-30.72)]:
		_add_sakura_tree(garden, at + Vector3.UP * _ground.height(Vector2(at.x,at.z)), 0.95, 0.78)
	for at in [Vector3(-20,0,-8), Vector3(20,0,4), Vector3(-5,0,4), Vector3(11,0,-27)]:
		_add_maple_tree(garden, at, 0.92, 0.8)
	for id in ["private_bath", "private_bath_2", "private_bath_3"]:
		var uv := _site(id) + Vector2(-1.4, -1.7)
		var spot := Vector3(uv.x, _ground.height(uv), uv.y)
		var grass := ConceptArt.card(garden, "terrain/grass_patch", 2.45,
			spot + Vector3(0, 0.012, 0.24), Vector2(0.5, 0.58))
		grass.rotation.x = -PI * 0.5
		grass.scale.y = 0.72
		if id == "private_bath":
			for offset in [-0.5, 0.6]:
				var bp := spot + Vector3(offset, 0, 0)
				_light_mask.tree(bp,1.48)
				ConceptArt.card(garden, "nature/bamboo_stems", 4.0, bp)
				foliage.append(ConceptArt.cloth_or_foliage(garden, "nature/bamboo_leaves", Vector2(2.8, 2.9), bp + Vector3(0,1.7,0.08)))
		elif id == "private_bath_2":
			_add_maple_tree(garden, spot, 0.82, 0.65)
		else:
			_add_sakura_tree(garden, spot, 0.78, 0.65)
	var top := _uv(_layout.river[0])
	var cliff := Vector3(top.x, 0, top.y)
	ConceptArt.card(garden, "water/falls_rocks_static", 5.8, cliff).shaded = true
	ConceptArt.blocker(garden, "WaterfallRocksCollision", cliff + Vector3.UP, Vector3(4,2,2.2))
	_register_uv_obstacle(top.x, top.y, 2.25)
	var falls := ConceptArt.card(garden, "water/falls_sheet", 4.2, cliff + Vector3(0,0.09,0.4))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/living_artwork/living_water_25d.gdshader")
	mat.set_shader_parameter("albedo_texture", falls.texture)
	mat.set_shader_parameter("waterfall_mode", true)
	falls.material_override = mat

	# --- 6. WATERMILL WITH CONTINUOUSLY ROTATING WHEEL + B6 MAINTENANCE OTTER ---
	var mill: Node3D = $Buildings/Watermill_A1
	mill.rotation.y = PI / 4.0
	ConceptArt.card(mill, "village/mill_house", 3.6, Vector3.ZERO)
	var wheel := HingedMechanism3D.new()
	wheel.name = "WatermillWheelHinge"
	wheel.mode = HingedMechanism3D.Mode.WHEEL
	wheel.radians_per_sec = 0.66
	wheel.position = Vector3(-1.92, 0.84, 0.22)
	mill.add_child(wheel)
	ConceptArt.card(wheel, "village/mill_wheel", 1.95, Vector3.ZERO, Vector2(0.5, 0.5))
	# Rest by the path, then walk up to the stationary timber beside the rim.
	var home := mill.to_local(_on_ground(_site("watermill", "staff"), 0.02))
	var mill_staff := _add_b2_b6_staff("watermill", mill, "otter_mill", home, true)
	var brace := wheel.position + Vector3(0.79, -0.55, 0.12)
	# Keep maintenance tools on the dry bank.
	ConceptPropsCatalog.make_prop(mill, "prop_mill_toolbox", 0.54, Vector3(1.36, 0.02, 0.56), "MillProp_Toolbox")
	var mill_mallet := ConceptPropsCatalog.make_prop(mill, "prop_mill_mallet", 0.36, Vector3(1.02, 0.02, 0.74), "MillProp_Mallet")
	var mill_oiler := ConceptPropsCatalog.make_prop(mill, "prop_mill_oiler", 0.34, Vector3(1.62, 0.02, 0.72), "MillProp_Oiler")
	ConceptPropsCatalog.make_prop(mill, "prop_mill_paddle", 0.78, brace, "MillProp_Paddle", Vector2(0.5, 0.5), false)
	ConceptPropsCatalog.make_prop(mill, "prop_mill_pegs", 0.38, Vector3(1.18, 0.02, 1.02), "MillProp_Pegs")
	ConceptPropsCatalog.make_prop(mill, "prop_mill_grain", 0.64, Vector3(1.94, 0.02, 0.88), "MillProp_Grain")
	if mill_staff != null:
		mill_staff.action_changed.connect(func(_r: String, act: String) -> void:
			if is_instance_valid(mill_mallet):
				mill_mallet.visible = (act != "repair")
			if is_instance_valid(mill_oiler):
				mill_oiler.visible = (act != "oil")
		)
		# The left-facing repair strip lands the mallet 0.54 m left of the feet.
		var stance := Vector3(brace.x + 0.54, home.y, brace.z + 0.12)
		mill_staff.enable_watermill_schedule(stance, 1.2)
	_landmark_nodes["watermill"] = mill

	# --- 7. CORE & MULTI-INSTANCE VILLAGE FACILITIES + LANDMARKS ---
	_build_bathhouse_details()
	_build_ryokan_inn("guest_house", "RyokanInn_A2", _site("guest_house"), _site("guest_house", "entry"), true)
	_build_private_bamboo_bath("private_bath", "PrivateBath_A2", _site("private_bath"), _site("private_bath", "entry"), true)
	_build_souvenir_stall("souvenir_shop", "SouvenirShop_A2", _site("souvenir_shop"), _site("souvenir_shop", "entry"), true)

	# 10 Expansion Multi-Instance Facility Sites (plot markers until unlocked -> instant full A2 facility!)
	_build_reception_secondary("reception_2", "ReceptionDesk2_A2", _site("reception_2"), _site("reception_2", "entry"))
	_build_onsen_secondary("main_onsen_2", "MapleOnsen2_A2", _site("main_onsen_2"), _site("main_onsen_2", "entry"))
	_build_private_bamboo_bath("private_bath_2", "PrivateBath2_A2", _site("private_bath_2"), _site("private_bath_2", "entry"), false)
	_build_private_bamboo_bath("private_bath_3", "PrivateBath3_A2", _site("private_bath_3"), _site("private_bath_3", "entry"), false)
	_build_ramen_secondary("food_stall_2", "RamenStall2_A2", _site("food_stall_2"), _site("food_stall_2", "entry"))
	_build_tea_secondary("tea_house_2", "TeaGazebo2_A2", _site("tea_house_2"), _site("tea_house_2", "entry"))
	_build_shrine_charms_shop("souvenir_shop_2", "SouvenirShop2_A2", _site("souvenir_shop_2"), _site("souvenir_shop_2", "entry"))
	_build_massage_pavilion("massage_house", "MassageHouse_A2", _site("massage_house"), _site("massage_house", "entry"))
	_build_massage_pavilion("massage_house_2", "MassageHouse2_A2", _site("massage_house_2"), _site("massage_house_2", "entry"))
	_build_ryokan_inn("guest_house_2", "RyokanInn2_A2", _site("guest_house_2"), _site("guest_house_2", "entry"), false)

	# Landmarks & Scenic Areas (including East Garden across Bridge_East_Wood!)
	_build_fox_shrine_and_torii()
	_build_koi_pond_and_bench()
	_build_east_and_west_garden_benches()
	_build_south_entrance_and_plaza()
	_add_valley_details(garden)


func _add_valley_details(garden: Node3D) -> void:
	# Standalone scenery. Keep the queue lanes and the moving props unobstructed.
	for item: Array in [
			["towels",-6.9,0.48,1.26], ["wash",-5.85,0.4,0.8],
			["geta",-17.92,-28.44,1.22], ["yuzu",2.18,30.64,0.87],
			["firewood",18.15,-6.65,1.65], ["lantern",3.28,-11.62,0.85],
			["lantern",-4.75,34.1,0.85], ["lantern",6.32,25.8,0.85]]:
		var at := Vector3(item[1],_ground.height(Vector2(item[1],item[2])),item[2])
		var prop := ConceptArt.card(garden,"a22/onsen_"+item[0],item[3],at,Vector2(0.5,1))
		ConceptPropsCatalog.add_contact_shadow(prop,item[3])
		if item[0] == "lantern":
			prop.shaded = false
		if item[0] in ["firewood","towels","lantern","wash","geta","yuzu"]:
			_register_uv_obstacle(at.x,at.z,item[3]*0.34+0.39)


func _build_north_courts(garden: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 211
	_add_sakura_tree(garden, Vector3(-14,_ground.INN,-35.6), 1.02, 0.74)
	_add_sakura_tree(garden, Vector3(0,_ground.INN,-35.9), 0.88, 0.64)

	# Two offset masonry courses follow the same openings as the ramp mesh.
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for flight in _ground.flights:
		var v := flight.center.y
		_light_mask.stairs(flight.center,_ground.HALF_WIDTH,flight.run)
		# Sample just outside the stair run so end stones meet the jambs.
		var lip := _ground.HALF_WIDTH + 0.003
		var east := _ground.BANK - 0.03 if flight.high == _ground.INN else _ground.approach_end - 0.04
		for span in [Vector2(-24,flight.center.x-lip),Vector2(flight.center.x+lip,east)]:
			# The last low stones recede into the bridge approach.
			if flight.high == _ground.BATH and is_equal_approx(span.y, east):
				_light_mask.wall(span.x, east - 1.05, v)
				_light_mask.contact(Vector2(east - 0.56, v + 0.30), 1.54, 0.62, 0.68)
			else:
				_light_mask.wall(span.x,span.y,v)
			for row in 2:
				var x: float = span.x
				while x < span.y - 0.01:
					var width := minf(span.y-x, rng.randf_range(0.84,1.47))
					if span.y-x-width < 0.52:
						width = span.y-x
					var u := x+width*0.5
					var foot := _ground.height(Vector2(u,v+0.05))
					_wall_stone(mesh, Vector3(u, foot, v), width, row, rng)
					if row == 0 and rng.randf() < 0.17 and width > 1.03:
						# Clear the outermost belly of the lower course.
						var flower := Vector2(u, v + 0.67)
						ConceptArt.card(garden,"terrain/azalea",1.08,Vector3(u,_ground.height(flower),flower.y))
						_light_mask.contact(flower, 1.02, 0.38)
					x += width
		if flight.high == _ground.INN:
			_wall_return(mesh, v)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = ConceptArt.texture("terrain/moss_rock")
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.generate_normals()
	mesh.set_material(mat)
	var wall := MeshInstance3D.new()
	wall.name = "NorthRetainingStones"
	wall.mesh = mesh.commit()
	garden.add_child(wall)
	for bank in [Vector3(-18,1.32,-19), Vector3(-14.3,1.1,-20), Vector3(-8.85,1.55,-19.8),
			Vector3(-5.25,1.1,-19), Vector3(2.94,1.4,-19.5), Vector3(3.1,1,-18.9),
			Vector3(-5,1.9,-5.1), Vector3(-3.95,1.55,-5.55), Vector3(-2.6,1.22,-5.6),
			Vector3(-0.35,1.48,-5.36), Vector3(0.8,2.1,-5.1), Vector3(1.55,1.4,-4.35)]:
		_register_uv_obstacle(bank.x, bank.z, bank.y * 0.43 + 0.32)
		ConceptArt.card(garden, "terrain/moss_rock", bank.y, Vector3(bank.x,_ground.height(Vector2(bank.x,bank.z)),bank.z))
		_light_mask.contact(Vector2(bank.x,bank.z),bank.y*1.25,bank.y*0.65)
		if bank.y > 1.52:
			ConceptArt.card(garden, "terrain/azalea", bank.y*0.68, Vector3(bank.x-0.51,_ground.height(Vector2(bank.x,bank.z)),bank.z+0.21))


# Return the two courses down the river side of the upper terrace. Each
# section follows both floor levels, including the break in slope at BANK.
func _wall_return(st: SurfaceTool, v: float) -> void:
	var bank := _ground.BANK
	var toe := _ground.TOE
	for row in 2:
		var joint := lerpf(bank, toe, 0.55 if row == 0 else 0.38)
		for span: Vector2 in [Vector2(bank - 0.18, joint + 0.018), Vector2(joint - 0.018, toe)]:
			var sections := PackedFloat32Array([span.x, span.x + 0.065, (span.x + span.y)*0.5, span.y - 0.065, span.y])
			if span.x < bank:
				sections.append(bank)
				sections.sort()
			var previous := PackedVector3Array()
			var previous_bottom := 0.0
			for u in sections:
				var bottom := _ground.height(Vector2(u, v + 0.05))
				var top := _ground.height(Vector2(u, v - 0.05))
				var rise := top - bottom
				var roundness := smoothstep(0.0, 0.066, minf(u - span.x, span.y - u))
				var taper := clampf((toe - u) / (toe - bank), 0.0, 1.0)
				var lip := (0.43 - row * 0.12 + roundness * 0.105) * sqrt(taper)
				var base := bottom + rise * row * 0.46 - 0.035
				var crown := bottom + rise * (0.52 + row * 0.49 + roundness * 0.072)
				crown += 0.075 * roundness * smoothstep(0.0, 0.18, u - bank) * smoothstep(0.0, 0.16, toe - u)
				var section := PackedVector3Array([
					Vector3(u, base, v + lip * 0.91),
					Vector3(u, lerpf(base, crown, 0.33), v + lip),
					Vector3(u, lerpf(base, crown, 0.77), v + lip * 0.91),
					Vector3(u, crown, v + lip * 0.62),
					Vector3(u, crown - 0.025, v - 0.10 * taper),
				])
				if is_equal_approx(u, toe):
					section.fill(Vector3(toe, bottom, v))
				if not previous.is_empty():
					for j in range(section.size() - 1):
						var points := [previous[j], section[j], section[j+1], previous[j+1]]
						# The final strip converges to the terrain at the toe.
						var indices := [0,1,3] if is_equal_approx(u,toe) else [0,1,2,0,2,3]
						for k in indices:
							var point: Vector3 = points[k]
							var band := j + int(k >= 2)
							var tint := Color("bfae94") if row == 0 else Color("d6c5a1")
							st.set_color(tint * [0.48,0.86,1.0,1.14,0.96][band])
							# Keep the grain in metres as the courses narrow to a point.
							var tex_u := 0.34 + (point.x - span.x) * 0.60 + (point.z - v) * 0.12
							var floor_y := previous_bottom if k == 0 or k == 3 else bottom
							var tex_v := 0.78 - (point.y - floor_y) * 0.39
							st.set_uv(Vector2(tex_u, tex_v + (point.z - v) * 0.12))
							st.add_vertex(point)
				previous = section
				previous_bottom = bottom


func _wall_stone(st: SurfaceTool, at: Vector3, width: float, row: int, rng: RandomNumberGenerator) -> void:
	# Keep the full width across the joint. Only the exposed corners recede.
	# Heights in these rings are fractions of the local terrace rise.
	var base := -0.05 if row == 0 else 0.43
	var top := rng.randf_range(0.54, 0.61) if row == 0 else rng.randf_range(1.05, 1.11)
	var tone := rng.randf()
	var color := Color("b2a59e").lerp(Color("e9cfb1"), tone)
	var bottom := PackedVector3Array()
	var shoulder := PackedVector3Array()
	var crown := PackedVector3Array()
	for i in 8:
		var angle := (i + 0.5) * TAU / 8.0
		var side := absf(cos(angle)) > 0.8
		var depth := rng.randf_range(0.42, 0.54)
		var x := signf(cos(angle)) * width * (0.505 if side else depth * 0.57)
		var z := sin(angle) * depth
		bottom.append(Vector3(x * 1.025, base, z))
		shoulder.append(Vector3(x * 1.04, lerpf(base, top, 0.74), z * 0.95))
		var bevel := 0.035 if side else 0.0
		crown.append(Vector3(x if side else x * 0.86, top - bevel, z * 0.64))

	# The bridge slope starts partway across a stone. Sample each ring
	# at its actual corners, keeping the ends outside the stair run.
	var rises := {}
	var outward := 0.11 - row * 0.12
	var mirror := -1.0 if tone < 0.5 else 1.0
	var grain := sin(at.x * 3.7 + row * 2.3)
	for i in 8:
		var next := (i + 1) % 8
		var a := bottom[i]
		var b := bottom[next]
		var c := shoulder[next]
		var d := shoulder[i]
		var e := crown[next]
		var f := crown[i]
		var tint := color * rng.randf_range(0.88,1.04)
		tint.a = 1.0
		for p: Vector3 in [a,b,c,a,c,d,d,c,e,d,e,f,f,e,Vector3.UP * (top + 0.02)]:
			var level := inverse_lerp(base, top, p.y)
			var shade := tint.darkened(0.51) if level < 0.01 else tint.lightened(0.26 * level)
			st.set_color(shade.darkened(0.22 * smoothstep(0.34, 0.53, absf(p.x) / width)))
			var tex_u := 0.51 + mirror * p.x * 0.27 + grain * 0.10
			var tex_v := 0.78 - level * (0.25 - p.z * 0.27) + (tone - 0.5) * 0.09
			st.set_uv(Vector2(tex_u, tex_v))
			if not rises.has(p.x):
				var u := at.x + clampf(p.x, -width * 0.5, width * 0.5)
				rises[p.x] = _ground.height(Vector2(u, at.z - 0.05)) - at.y
			var rise: float = rises[p.x]
			var depth_scale := sqrt(clampf(rise / 0.22, 0.0, 1.0))
			st.add_vertex(at + Vector3(p.x, p.y * rise, (p.z + outward) * depth_scale))


func _build_market_edges(garden: Node3D) -> void:
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Reuse the three existing clusters on planted beds, off the main lanes.
	for bed in [Vector3(-9.0,2.4,13.10),Vector3(8.45,2.0,14.75),Vector3(-7,2.2,30.55)]:
		var middle := Vector3(bed.x,0,bed.z)
		_coping(stone,middle,bed.y,0.94,0.19,Color("736245"))
		for j in 4:
			var width: float = bed.y*0.25
			_coping(stone,middle+Vector3((j-1.5)*width,0,0.48),width-0.02,0.23,0.25)
		for side: float in [-1.0,1.0]:
			_coping(stone,middle+Vector3(side*bed.y*0.5,0,-0.08),0.22,0.9,0.25)
			_register_uv_obstacle(bed.x+side*bed.y*0.25,bed.z,0.87)
		var key := "a22/edge_gold" if bed.x == -9 else "a22/edge_azalea"
		ConceptArt.card(garden,key,4.2 if bed.x == -9 else 2.4,middle+Vector3.UP*0.17,Vector2(0.5,1))
		_light_mask.contact(Vector2(bed.x,bed.z+0.20),bed.y+0.95,1.74)
	_add_stonework(garden, stone, "MarketStonework")


func _add_plot_border(plot: Node3D, half: float) -> void:
	# Plot-local so the edging disappears together with the construction sign.
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var x := side * half
		for j in 5:
			var at := Vector3(x, 0, -1.40 + j * 0.59)
			_coping(stone, at + Vector3(-side * 0.10, 0, 0), 0.27, 0.57, 0.105)
			_coping(stone, at + Vector3(side * 0.2, 0, 0), 0.12, 0.57, 0.065)
			_coping(stone, at + Vector3(side * 0.09, 0, 0), 0.116, 0.59, 0.018, Color("655749"))
		for j in 2:
			_coping(stone, Vector3(x - side * (0.32 + j * 0.63), 0, 1.48), 0.61, 0.40, 0.092)
	_add_stonework(plot, stone, "PlotBorder")


func _add_stonework(parent: Node3D, stone: SurfaceTool, label: String) -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = ConceptArt.texture("terrain/sand")
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	stone.set_material(mat)
	stone.generate_normals()
	var plinths := MeshInstance3D.new()
	plinths.name = label
	plinths.mesh = stone.commit()
	parent.add_child(plinths)


func _coping(st: SurfaceTool, at: Vector3, width: float, depth: float, h: float, tint := Color("dbc6b0")) -> void:
	var corners := [Vector3(-width,0,-depth),Vector3(width,0,-depth),Vector3(width,0,depth),Vector3(-width,0,depth)]
	var bottom := PackedVector3Array()
	var top := PackedVector3Array()
	for offset: Vector3 in corners:
		bottom.append(at+offset*0.5)
		top.append(at+offset*0.47+Vector3.UP*h)
	for i in 5:
		var j := (i+1)%4
		var face := top if i==4 else PackedVector3Array([bottom[i],bottom[j],top[j],top[i]])
		for k in [0,1,2,0,2,3]:
			var p := face[k]
			st.set_color(tint if i==4 else tint.darkened(0.38 if k<2 else 0.17))
			st.set_uv(Vector2(p.x,p.z)*0.64)
			st.add_vertex(p)


func _build_valley_edges(garden: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 215
	# Upright cutouts that overlap must have distinct V depths, including across batches.
	# Fixed silhouettes beyond the valley. Each triple is (U, canvas width, V).
	var layers := {
		"garden/pine": [Vector3(-24,7,-38), Vector3(-18,5,-40), Vector3(1,6,-41), Vector3(17,7,-39)],
		"terrain/moss_rock": [
			Vector3(-25,7,-34), Vector3(-18,9,-36), Vector3(-13,6,-36.62),
			Vector3(-4,8,-38.35), Vector3(1,9,-37.45), Vector3(5,6,-37.18),
			Vector3(10,8,-37.64), Vector3(15,10,-36.42), Vector3(21,7,-34),
			Vector3(24,5,-30.21), Vector3(24,4,-8.28), Vector3(25,6,8),
			Vector3(-25,5,-14.24), Vector3(-26,4,7), Vector3(-24,6,21),
			Vector3(-8,4,39), Vector3(10,3,40)],
		"terrain/azalea": [
			Vector3(-9,3,38), Vector3(-6,2,39.23), Vector3(-5,1.6,38),
			Vector3(9,2.3,38), Vector3(11,3.1,39.29), Vector3(12,2,37),
			Vector3(23,2,-8), Vector3(22,2.8,9), Vector3(-23,3,-14),
			Vector3(-15,3,-33), Vector3(3,2,-34.75), Vector3(12,3,-33.82)]
	}
	# Near clusters follow the measured pan limits. Keep the western outlet open.
	for item: Array in [
			["cliff",-16.4,8,-36.91],["cedars",-6.5,9,-39.73],["pine",0,6,-36.85],
			["cliff",5,6,-37.82],["cedars",4,9,-39.13],["pine",9,7,-39.35],["cedars",11,8,-38.55],["cliff",16,7,-36.93],
			["sakura",-22,6,-25.37],["azalea",-21,3,-22.71],["sakura",-24,7,-6.13],
			["gold",-22,5,10.42],["sakura",-22,6,18.23],["azalea",-21,3,20.43],
			["bamboo",21,5,-28.62],["maple",23,6,-15.78],["bamboo",22,6,-4.74],
			["gold",21.6,5,11.31],["maple",22,5,24.79],["sakura",-17,7,36.12],
			# Keep the departure point at (6, 36) clear.
			["azalea",6,2.7,38.55],["azalea",-4,2.3,37.65],["sakura",21.2,5.4,39.44],
			["bamboo",13.9,3.7,-23.84],["azalea",14,2,-21.53],
			["maple",8.35,4.3,22.84]]:
		var key: String = "a22/edge_" + item[0]
		if not layers.has(key):
			layers[key] = []
		if _bank_distance(item[1],item[3]) > item[2]*0.26:
			layers[key].append(Vector3(item[1],item[2]*rng.randf_range(0.95,1.07),item[3]))
	# Broad painted boulders only block the ground at their base.
	for rock: Vector3 in layers["terrain/moss_rock"]:
		_register_uv_obstacle(rock.x, rock.z, rock.y * 0.23 + 0.32)

	for key: String in layers:
		var texture := ConceptArt.texture(key)
		var aspect := float(texture.get_height()) / texture.get_width()
		var transforms: Array[Transform3D] = []
		for p: Vector3 in layers[key]:
			# MultiMesh cutouts have no physics bodies. Block the rock bed,
			# not the transparent margins or the entire canopy.
			if key.begins_with("a22/edge_") or key == "terrain/azalea":
				var spread := 0.29 if key.ends_with("maple") or key.ends_with("sakura") else 0.39
				var half := Vector2(p.y * spread + 0.42, clampf(p.y * 0.18 + 0.4, 0.72, 1.6))
				var foot := Vector2(p.x, p.z - half.y * 0.32)
				_scenery_bases.append(Rect2(foot - half, half * 2.0))
			# Keep navigation footprints independent of art size and camera travel.
			var uv := Vector2(p.x,p.z)
			var width := p.y
			if key == "terrain/moss_rock":
				width = minf(width, 5.3 if p.z < -32.0 else 4.2)
			var size := Vector3(width, width * aspect, 1)
			var center := Vector3(p.x, _ground.height(uv) + size.y * (0.5 if key.begins_with("a22/") else 0.44), p.z)
			if not _rim.card_visible(center, size.x, size.y):
				continue
			if key == "terrain/moss_rock":
				_light_mask.contact(uv,width,width*0.37)
			transforms.append(Transform3D(Basis.from_scale(size), center))
		if transforms.is_empty():
			continue
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = texture
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.36
		var quad := QuadMesh.new()
		quad.material = mat
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = quad
		batch.instance_count = transforms.size()
		for i in transforms.size():
			batch.set_instance_transform(i, transforms[i])
		var group := MultiMeshInstance3D.new()
		group.multimesh = batch
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		garden.add_child(group)


func _add_sakura_tree(parent: Node3D, trunk_pos: Vector3, scale_f: float, carve_radius: float) -> void:
	_wildlife.trees[0].append({"base":trunk_pos,"height":2.85*scale_f})
	_light_mask.tree(trunk_pos,2.95*scale_f)
	ConceptArt.card(parent, "nature/sakura_trunk", 5.2 * scale_f, trunk_pos)
	ConceptArt.card(parent, "nature/sakura_branch", 2.55 * scale_f, trunk_pos + Vector3(1.05, 2.58, 0.05) * scale_f)
	# Keep both blossom layers behind the eaves at the west inn. They share
	# a phase so their overlapping silhouettes do not flutter independently.
	var back := ConceptArt.cloth_or_foliage(parent, "nature/sakura_canopy_back",
		Vector2(5.9, 4.1) * scale_f, trunk_pos + Vector3(0.0, 2.55, -0.21) * scale_f)
	var front := ConceptArt.cloth_or_foliage(parent, "nature/sakura_canopy_front",
		Vector2(4.6, 3.0) * scale_f, trunk_pos + Vector3(0.5, 2.85, 0.22) * scale_f)
	for canopy: MeshInstance3D in [back, front]:
		var material := canopy.material_override as ShaderMaterial
		material.set_shader_parameter("random_phase", trunk_pos.x + trunk_pos.z)
		material.set_shader_parameter("flutter_amplitude", 0.001)
		material.set_shader_parameter("sway_amplitude", 0.012)
		canopy.add_to_group(&"sakura_canopies")
		foliage.append(canopy)
	if carve_radius > 0.0:
		_register_uv_obstacle(trunk_pos.x, trunk_pos.z, carve_radius + 0.30)


func _add_maple_tree(parent: Node3D, trunk_pos: Vector3, scale_f: float, carve_radius: float) -> void:
	_wildlife.trees[1].append({"base":trunk_pos,"height":2.3*scale_f})
	_light_mask.tree(trunk_pos,2.45*scale_f)
	ConceptArt.card(parent, "building/maple_trunk", 4.4 * scale_f, trunk_pos)
	foliage.append(ConceptArt.cloth_or_foliage(parent, "building/maple_canopy", Vector2(4.9, 3.6) * scale_f, trunk_pos + Vector3(0.0, 2.25, 0.08) * scale_f))
	if carve_radius > 0.0:
		_register_uv_obstacle(trunk_pos.x, trunk_pos.z, carve_radius + 0.30)


func _build_bathhouse_details() -> void:
	var bathhouse: Node3D = get_node_or_null("Buildings/Bathhouse_A1") as Node3D
	if bathhouse == null:
		return
	var detail := Node3D.new()
	detail.name = "BathhouseDetails"
	detail.rotation.y = PI / 4.0
	bathhouse.add_child(detail)
	ConceptArt.card(detail, "garden/towel", 0.52, Vector3(-1.75, 0.0, 0.72))
	ConceptArt.card(detail, "garden/bucket", 0.62, Vector3(1.85, 0.0, 0.70))
	# C1 Main Onsen / Bathhouse props: clean towel basket (supply), soap (dry shelf), linen bin (return)
	ConceptPropsCatalog.make_prop(detail, "prop_onsen_towel_basket", 0.54, Vector3(-2.22, 0.0, 0.66), "OnsenProp_TowelBasket")
	ConceptPropsCatalog.make_prop(detail, "prop_onsen_soap", 0.32, Vector3(-1.22, 0.0, 0.76), "OnsenProp_Soap")
	ConceptPropsCatalog.make_prop(detail, "prop_onsen_linen_bin", 0.58, Vector3(2.34, 0.0, 0.66), "OnsenProp_LinenBin")


func _make_expansion_plot(parent: Node3D) -> Node3D:
	## Cozy Concept A2 wooden plot sign showing where an unlockable facility can be built instantaneously.
	var plot := Node3D.new()
	plot.name = "ExpansionPlot"
	plot.rotation.y = PI / 4.0
	parent.add_child(plot)
	var steps := ConceptArt.card(plot, "terrain/steps", 1.85, Vector3(0.0, 0.025, 0.0))
	steps.rotation.x = -PI * 0.5
	ConceptArt.card(plot, "garden/notice_board", 1.55, Vector3(0.0, 0.0, -0.35))
	ConceptArt.card(plot, "village/stone_lantern", 1.05, Vector3(1.15, 0.0, 0.25))
	return plot


func _is_building_active_in_manager(building_id: String, default_active: bool) -> bool:
	if get_tree() == null:
		return default_active
	var bm: Node = get_tree().get_root().get_node_or_null("BuildingManager")
	if bm == null or not bm.has_method("get_building"):
		return default_active
	var bd: BuildingData = bm.call("get_building", building_id) as BuildingData
	if bd == null:
		return default_active
	return bd.is_unlocked_and_active()


func _register_facility_visual(
	bid: String,
	root_node: Node3D,
	plot_vis: Node3D,
	built_vis: Node3D,
	ftype: String,
	entrance_uv: Vector2,
	tap_radius: float = 2.8,
	soak_pos_world: Vector3 = Vector3.ZERO
) -> void:
	var active_now: bool = _is_building_active_in_manager(bid, plot_vis == null)
	if built_vis != null:
		built_vis.visible = active_now
	if plot_vis != null:
		plot_vis.visible = not active_now
		if bid in ["food_stall_2", "souvenir_shop_2", "tea_house_2", "massage_house_2"]:
			_add_plot_border(plot_vis, _uv(_layout.sites[bid].size).x * 0.5)
	if ftype == "souvenir":
		for i in 2:
			var spot := Marker3D.new()
			spot.name = "CounterSpot_%d" % i
			spot.position = Vector3(-0.86 if i == 0 else 0.86, 0.0, 1.30)
			built_vis.add_child(spot)
	_landmark_nodes[bid] = root_node
	_facility_nodes[bid] = {
		"root": root_node,
		"plot_vis": plot_vis,
		"built_vis": built_vis,
		"pos": root_node.position,
		"entrance_pos": _on_ground(entrance_uv),
		"type": ftype,
		"tap_radius": tap_radius,
		"soak_pos": soak_pos_world,
	}


func _build_ryokan_inn(bid: String, node_name: String, uv_pos: Vector2, entrance_uv: Vector2, starter: bool) -> void:
	var root_n := Node3D.new()
	root_n.name = node_name
	root_n.position = _on_ground(uv_pos)
	$Buildings.add_child(root_n)

	var plot_vis: Node3D = null if starter else _make_expansion_plot(root_n)
	var vis := Node3D.new()
	vis.name = "Visuals"
	vis.rotation.y = PI / 4.0
	root_n.add_child(vis)

	# Scale only the facade and its hanging lantern, leaving the service area unchanged.
	const FACADE_SCALE := 1.12
	ConceptArt.card(vis, "village/ryokan", 5.8 * FACADE_SCALE, Vector3.ZERO)
	var lantern := HingedMechanism3D.new()
	lantern.name = "RyokanLantern"
	lantern.mode = HingedMechanism3D.Mode.LANTERN
	lantern.axis = Vector3.BACK
	lantern.radians_per_sec = 1.05
	lantern.reach_degrees = 4.2
	lantern.phase = 0.4
	lantern.position = Vector3(-1.75, 2.15, 0.55) * FACADE_SCALE
	vis.add_child(lantern)
	ConceptArt.card(lantern, "building/lantern_hanging", 0.68, Vector3.ZERO, Vector2(0.5, 0.04))
	var inn_tray := ConceptArt.card(vis, "food/tea_tray", 0.44, Vector3(-0.35, 0.14, 0.92))
	inn_tray.name = "ServiceProp"
	ConceptArt.card(vis, "garden/towel", 0.46, Vector3(1.18, 0.04, 0.92))
	_add_b2_b6_staff(bid, vis, "rabbit_inn", Vector3(1.52, 0.08, 1.18), true)
	for si: int in range(2):
		var sx_inn: float = -1.35 if si == 0 else 1.45
		var sm := Marker3D.new()
		sm.name = "SleepSpot_%d" % si
		sm.position = Vector3(sx_inn, 0.052, 1.74)
		vis.add_child(sm)
		# C4 Ryokan bedding props: futon under sleeper, pillow snugly on futon head, quilt over body (leaving face clear!)
		var futon := ConceptPropsCatalog.make_prop(vis, "prop_spa_futon", 1.28, Vector3(sx_inn, 0.036, 1.55), "InnFuton_%d" % si, Vector2(0.5, 0.5), false)
		futon.rotation.x = -PI * 0.5
		var pil := ConceptPropsCatalog.make_prop(vis, "prop_spa_pillow", 0.42, Vector3(sx_inn, 0.052, 1.46), "InnPillow_%d" % si, Vector2(0.5, 0.5), false)
		pil.rotation.x = -PI * 0.5
		var qlt := ConceptPropsCatalog.make_prop(vis, "prop_spa_quilt", 0.96, Vector3(sx_inn, 0.068, 1.66), "InnQuilt_%d" % si, Vector2(0.5, 0.5), false)
		qlt.rotation.x = -PI * 0.5
		qlt.visible = false
	ConceptArt.blocker(vis, "RyokanFootprint", Vector3(0.0, 1.1, -0.15), Vector3(4.2, 2.2, 2.0))

	_register_facility_visual(bid, root_n, plot_vis, vis, "inn", entrance_uv, 3.1)

	var ip := InterestPoint3D.new()
	ip.name = node_name + "_IP"
	ip.point_id = "service_" + bid
	ip.point_type = InterestPoint3D.PointType.SERVICE_POINT
	ip.capacity = 2
	ip.interaction_duration_min = 4.2
	ip.interaction_duration_max = 6.0
	ip.preferred_animation = "idle"
	ip.position = _on_ground(entrance_uv) - root_n.position
	root_n.add_child(ip)


func _build_private_bamboo_bath(bid: String, node_name: String, uv_pos: Vector2, entrance_uv: Vector2, starter: bool) -> void:
	var p_bath := Node3D.new()
	p_bath.name = node_name
	p_bath.position = _on_ground(uv_pos)
	$Buildings.add_child(p_bath)

	var plot_vis: Node3D = null if starter else _make_expansion_plot(p_bath)
	var vis := Node3D.new()
	vis.name = "Visuals"
	vis.rotation.y = PI / 4.0
	p_bath.add_child(vis)

	# Set the screens behind the cedar rim and towel handoff.
	var left_z := -1.57
	ConceptArt.card(vis, "garden/bamboo_fence", 1.95, Vector3(-2.05, 0.0, left_z))
	if bid == "private_bath_2":
		ConceptArt.card(vis,"a22/onsen_screen",1.95,Vector3(2.05,0,left_z),Vector2(0.5,1))
	else:
		ConceptArt.card(vis, "garden/bamboo_fence", 1.95, Vector3(2.05, 0.0, left_z))
	ConceptArt.cloth_or_foliage(vis, "building/noren_onsen", Vector2(0.54, 0.65), Vector3(-2.05, 0.88, left_z + 0.09), true)

	# 2-Layer Composite Cedar Tub:
	#   1) Back wall + animated interior water (z = -0.16, layer_mode = 0)
	#   2) Bathing animal placed strictly between z=-0.16 and z=+0.20 (species-aware height!)
	#   3) Front cedar rim & lower staves occluder (z = +0.20, layer_mode = 1)
	var tub_back := ConceptArt.card(vis, "building/private_tub", 3.5, Vector3(0.0, 0.0, PrivateTubWaterGeometry.TUB_BACK_Z))
	tub_back.name = "private_tub"
	var tub_back_mat := ShaderMaterial.new()
	tub_back_mat.shader = preload("res://shaders/master_world/concept_tub_water.gdshader")
	tub_back_mat.set_shader_parameter("tub_tex", ConceptArt.texture("building/private_tub"))
	tub_back_mat.set_shader_parameter("water_tex", ConceptArt.texture("onsen/bath_surface"))
	PrivateTubWaterGeometry.apply_shader_params(tub_back_mat, 0)
	tub_back.material_override = tub_back_mat

	var tub_front := ConceptArt.card(vis, "building/private_tub", 3.5, Vector3(0.0, 0.0, PrivateTubWaterGeometry.TUB_FRONT_Z))
	tub_front.name = "TubFrontRim"
	var tub_front_mat := ShaderMaterial.new()
	tub_front_mat.shader = preload("res://shaders/master_world/concept_tub_water.gdshader")
	tub_front_mat.set_shader_parameter("tub_tex", ConceptArt.texture("building/private_tub"))
	tub_front_mat.set_shader_parameter("water_tex", ConceptArt.texture("onsen/bath_surface"))
	PrivateTubWaterGeometry.apply_shader_params(tub_front_mat, 1)
	tub_front.material_override = tub_front_mat

	ConceptArt.card(vis, "garden/towel", 0.52, Vector3(1.50, 0.0, 0.82))
	ConceptArt.card(vis, "garden/bucket", 0.60, Vector3(-2.31, 0.0, 0.82))
	ConceptArt.card(vis, "building/basket", 0.65, Vector3(2.40, 0.0, 0.46))
	# C1 Private Bamboo Tub props (clean supply side, dry soap ledge, towel-return side — zero collision!)
	ConceptPropsCatalog.make_prop(vis, "prop_onsen_towel_basket", 0.50, Vector3(1.96, 0.0, 0.78), "TubProp_TowelBasket")
	ConceptPropsCatalog.make_prop(vis, "prop_onsen_soap", 0.30, Vector3(-1.62, 0.0, 0.86), "TubProp_Soap")
	ConceptPropsCatalog.make_prop(vis, "prop_onsen_linen_bin", 0.54, Vector3(-2.55, 0.0, 0.46), "TubProp_LinenBin")
	vis.add_child(_make_a2_steam_particles("PrivateBathSteam_" + bid, Vector3(0.0, 1.50, 0.05), 5, 0.92))
	ConceptArt.blocker(vis, "PrivateTubCollision", Vector3(0.0, 0.7, 0.0), Vector3(2.9, 1.4, 1.7))

	var soak_world: Vector3 = PrivateTubWaterGeometry.compute_bather_world_position(vis, camera_rig.camera if camera_rig != null else null, "capybara", 0, false)
	_register_facility_visual(bid, p_bath, plot_vis, vis, "private_bath", entrance_uv, 2.7, soak_world)

	var ip := InterestPoint3D.new()
	ip.name = node_name + "_IP"
	ip.point_id = "service_" + bid
	ip.point_type = InterestPoint3D.PointType.SERVICE_POINT
	ip.capacity = 2
	ip.interaction_duration_min = 4.2
	ip.interaction_duration_max = 6.0
	ip.preferred_animation = "bath"
	ip.position = _on_ground(entrance_uv) - p_bath.position
	p_bath.add_child(ip)


func _add_b2_b6_staff(bid: String, vis: Node3D, role_id: String, local_pos: Vector3, default_flip_h: bool = false) -> FacilityStaffActor3D:
	## Instantiates a single authentic B2-B6 FacilityStaffActor3D using StaffAnimationRegistry (0 guest idle fallback!).
	var actor := FacilityStaffActor.new()
	if not actor.setup(role_id, local_pos, facility_staff_actors.size(), default_flip_h):
		actor.queue_free()
		return null
	vis.add_child(actor)
	facility_staff_actors[bid] = actor
	return actor


func _set_tea2_pouring(pouring: bool, local_kettle_pos: Vector3 = Vector3.ZERO) -> void:
	if _tea2_vis != null and is_instance_valid(_tea2_vis):
		var brew_k: Node3D = _tea2_vis.get_node_or_null("tea_kettle_hinged") as Node3D
		if brew_k != null:
			brew_k.visible = not pouring
	if _tea2_kettle_hinge == null or not is_instance_valid(_tea2_kettle_hinge):
		return
	var was_pouring: bool = _tea2_kettle_hinge.visible
	if pouring:
		_tea2_kettle_hinge.position = local_kettle_pos
		_tea2_kettle_hinge.visible = true
		_tea2_kettle_hinge.set_opened(true)
		if not was_pouring:
			var am: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null
			if am != null and am.has_method("play_world_sfx"):
				am.call("play_world_sfx", "sfx_tea_pour", _tea2_kettle_hinge.global_position, 18.0, 260)
	else:
		_tea2_kettle_hinge.set_opened(false)
		_tea2_kettle_hinge.visible = false
		if _tea2_stream_mesh != null and is_instance_valid(_tea2_stream_mesh):
			_tea2_stream_mesh.visible = false


func get_footstep_surface_at(world_pos: Vector3) -> String:
	for br: MasterBridge3D in [bridge_wood, bridge_east]:
		if br != null and is_instance_valid(br):
			var bl: Vector3 = br.to_local(world_pos)
			if absf(bl.x) <= br.span_length * 0.5 + 0.35 and absf(bl.z) <= br.deck_width * 0.65:
				return "wood"
	var p2 := Vector2(world_pos.x, world_pos.z)
	for wood_node: Node3D in [ramen_kitchen, tea_pavilion, reception_booth]:
		if wood_node != null and is_instance_valid(wood_node):
			var d_wood: float = p2.distance_to(Vector2(wood_node.global_position.x, wood_node.global_position.z))
			if d_wood <= 1.65:
				return "wood"
	var rec_plaza: Vector3 = _on_ground(_site("reception", "entry"))
	if p2.distance_to(Vector2(rec_plaza.x, rec_plaza.z)) <= 3.0:
		return "stone"
	var center_plaza: Vector3 = _on_ground(_site("main_onsen", "exit"))
	if p2.distance_to(Vector2(center_plaza.x, center_plaza.z)) <= 2.5:
		return "stone"
	for seg: Array in _walkway_segments:
		var a3: Vector3 = seg[0] as Vector3
		var b3: Vector3 = seg[1] as Vector3
		var a2 := Vector2(a3.x, a3.z)
		var b2 := Vector2(b3.x, b3.z)
		var ab: Vector2 = b2 - a2
		var len_sq: float = ab.length_squared()
		var t: float = clampf((p2 - a2).dot(ab) / maxf(len_sq, 0.0001), 0.0, 1.0)
		var closest: Vector2 = a2 + ab * t
		if p2.distance_to(closest) <= float(seg[2]):
			return "stone"
	if absf(world_pos.x) <= 34.0 and absf(world_pos.z) <= 34.0:
		return "grass"
	return ""


func _update_tea2_pour_stream() -> void:
	if _tea2_kettle_hinge == null or _tea2_stream_mesh == null or _tea2_vis == null:
		return
	if not is_instance_valid(_tea2_kettle_hinge) or not is_instance_valid(_tea2_stream_mesh) or not is_instance_valid(_tea2_vis):
		return
	var show_stream: bool = _tea2_kettle_hinge.visible and (absf(_tea2_kettle_hinge.angle) > deg_to_rad(14.0))
	_tea2_stream_mesh.visible = show_stream
	if show_stream:
		var lip: Vector3 = _tea2_vis.to_local(_tea2_kettle_hinge.to_global(Vector3(0.32, 0.05, 0.0)))
		var delta_to_lip: Vector3 = lip - _tea2_pour_target
		_tea2_stream_mesh.position = (_tea2_pour_target + lip) * 0.5
		_tea2_stream_mesh.rotation.z = atan2(-delta_to_lip.x, delta_to_lip.y)
		_tea2_stream_mesh.scale.y = maxf(delta_to_lip.length(), 0.05)


# A single cook/server can prepare both occupied seats in one batch. Only
# presentation lives here. The controller still owns the original service clock.
const DINING_BRANCHES := ["food_stall_2", "tea_house_2"]


func _reset_tea2_station() -> void:
	_set_tea2_pouring(false)
	if is_instance_valid(_tea2_vis):
		for prop_name: String in ["Tea2Prop_Whisk", "Tea2Prop_Matcha"]:
			var prop := _tea2_vis.get_node_or_null(prop_name) as Node3D
			if prop != null:
				prop.visible = true


func _handover_meals(bid: String, batch: String) -> void:
	for visit: Dictionary in _facility_active_visits.get(bid, []):
		if visit.batch == batch:
			visit.ready = true


func _update_dining_guests(dt: float) -> void:
	for bid: String in DINING_BRANCHES:
		if not _facility_active_visits.has(bid):
			continue
		for visit: Dictionary in _facility_active_visits[bid]:
			if visit.consuming:
				continue
			visit.until_handover -= dt
			# A hidden or interrupted server must not strand the seated guest.
			if not visit.ready:
				if visit.until_handover > 0.0:
					continue
				# Invalidate a stalled sequence before it can resume with stale props.
				var server := facility_staff_actors.get(bid) as FacilityStaffActor3D
				if is_instance_valid(server):
					server.cancel_if_visit(visit.batch)
				if bid == "tea_house_2":
					_reset_tea2_station()
				_handover_meals(bid, visit.batch)
			var plan: Dictionary = _guest_active_plan.get(visit.guest_id, {})
			if plan.get("visit_id") != visit.visit_id or not plan.get("seated", false):
				continue
			var guest := visit.animal.get_ref() as HybridAnimal3D
			if not is_instance_valid(guest) or guest.is_queued_for_deletion():
				continue
			visit.consuming = true
			var tea := bid == "tea_house_2"
			var room := _facility_nodes.get(bid, {}).get("built_vis") as Node3D
			if is_instance_valid(room):
				var prop := room.get_node_or_null("Tea2Cup_0" if tea else "Ramen2Bowl_%d" % visit.slot_idx) as Node3D
				if prop != null:
					prop.visible = false
			guest.set_state("drink" if tea else "eat", true)


func _start_facility_staff_visit(bid: String, ftype: String, guest_id: String, visit_id: String, slot_idx: int, dur: float, animal: HybridAnimal3D) -> void:
	_moments.stop("staff/"+bid)
	var actor: FacilityStaffActor3D = facility_staff_actors.get(bid, null) as FacilityStaffActor3D
	if not is_instance_valid(actor) and bid not in DINING_BRANCHES:
		return
	var list: Array = _facility_active_visits.get(bid, []) as Array
	for i: int in range(list.size() - 1, -1, -1):
		if str((list[i] as Dictionary).get("guest_id", "")) == guest_id:
			list.remove_at(i)
	var visit := {"guest_id": guest_id, "visit_id": visit_id, "slot_idx": slot_idx, "animal": weakref(animal)}
	if bid in DINING_BRANCHES:
		# Reserve the last third of the service clock for the guest even if staff is unavailable.
		visit.merge({"batch": visit_id, "ready": false, "consuming": false, "until_handover": dur * 2.0 / 3.0})
		for other: Dictionary in list:
			if not other.ready and not other.consuming and is_instance_valid(actor) and actor.active_visit_id == other.batch:
				visit.batch = other.batch
				break
	list.append(visit)
	_facility_active_visits[bid] = list
	if not is_instance_valid(actor) or (bid in DINING_BRANCHES and visit.batch != visit_id):
		return

	var vis: Node3D = _facility_nodes.get(bid, {}).get("built_vis", null) as Node3D
	match bid:
		"food_stall_2":
			var pass_x: float = -0.82 if (slot_idx % 2) == 0 else 0.82
			# A new order can interrupt the previous clear step at either seat.
			for bowl_name: String in ["Ramen2Bowl_0", "Ramen2Bowl_1"]:
				var bowl := vis.get_node_or_null(bowl_name) as Sprite3D if is_instance_valid(vis) else null
				if bowl != null:
					bowl.visible = false
			actor.start_sequence(visit_id, guest_id, [
				{"action": "prep", "duration": 0.32, "local_pos": Vector3(-0.54, 0.06, -0.45), "flip_h": true, "walk_seconds": 0.26},
				{"action": "work", "duration": 0.34, "local_pos": Vector3(0.43, 0.06, -0.45), "flip_h": false, "walk_seconds": 0.36},
				{"action": "pass", "duration": 0.42, "local_pos": Vector3(pass_x, 0.06, 0.05),
					"flip_h": false, "walk_anim": "serve", "walk_seconds": 0.36,
					"on_done": _handover_meals.bind(bid, visit_id)},
			])
		"tea_house_2":
			var cup_node: Node3D = vis.get_node_or_null("Tea2Cup_0") as Node3D if is_instance_valid(vis) else null
			var sw2_node: Sprite3D = vis.get_node_or_null("Tea2SweetsPlate_0") as Sprite3D if is_instance_valid(vis) else null
			var w2_prop: Node3D = vis.get_node_or_null("Tea2Prop_Whisk") as Node3D if is_instance_valid(vis) else null
			var m2_prop: Node3D = vis.get_node_or_null("Tea2Prop_Matcha") as Node3D if is_instance_valid(vis) else null
			if cup_node != null:
				cup_node.visible = false
			if sw2_node != null:
				sw2_node.visible = false
			_tea2_pour_target = cup_node.position + Vector3.UP * 0.04 if cup_node != null else Vector3.ZERO
			var t2_brew_start := func() -> void:
				if w2_prop != null and is_instance_valid(w2_prop): w2_prop.visible = false
				if m2_prop != null and is_instance_valid(m2_prop): m2_prop.visible = false
			var t2_brew_done := func() -> void:
				if w2_prop != null and is_instance_valid(w2_prop): w2_prop.visible = true
				if m2_prop != null and is_instance_valid(m2_prop): m2_prop.visible = true
			var t2_pour_start := func() -> void:
				if actor.active_visit_id == visit_id:
					if cup_node != null and is_instance_valid(cup_node):
						(cup_node as Sprite3D).texture = ConceptArt.texture("food/tea_cup_empty")
						cup_node.visible = true
					_set_tea2_pouring(true, _tea2_pour_target + Vector3(-0.26, 0.34, 0.0))
			var t2_pour_done := func() -> void:
				_set_tea2_pouring(false)
			var t2_give_start := func() -> void:
				if cup_node != null and is_instance_valid(cup_node):
					(cup_node as Sprite3D).texture = ConceptArt.texture("food/tea_cup_full")
					cup_node.visible = false # Cup is in Bear's hands on F0-F2!
			var t2_give_frame := func(f_idx: int) -> void:
				if f_idx >= 3 and actor.active_visit_id == visit_id:
					if cup_node != null and is_instance_valid(cup_node):
						cup_node.visible = true
					if sw2_node != null and is_instance_valid(sw2_node):
						var wtex: Texture2D = ConceptPropsCatalog.get_texture("prop_tea_wagashi")
						sw2_node.texture = wtex
						sw2_node.pixel_size = 0.34 / maxf(float(wtex.get_width()), 1.0)
						sw2_node.visible = true
			actor.start_sequence(visit_id, guest_id, [
				{"action": "brew", "duration": 0.36, "walk_seconds": 0.28, "local_pos": Vector3(-0.62, 0.06, -0.25), "flip_h": true, "walk_anim": "walk", "on_start": t2_brew_start, "on_done": t2_brew_done},
				{
					"action": "pour",
					"duration": 0.42,
					"walk_seconds": 0.42,
					"local_pos": Vector3(-0.04, 0.06, 0.08),
					"flip_h": false,
					"walk_anim": "serve",
					"on_start": t2_pour_start,
					"on_done": t2_pour_done,
				},
				{
					"action": "give",
					"duration": 0.46,
					"local_pos": Vector3(-0.04, 0.06, 0.08),
					"flip_h": false,
					"on_start": t2_give_start,
					"on_frame": t2_give_frame,
					"on_done": _handover_meals.bind(bid, visit_id),
				},
				{
					"action": "bow",
					"duration": 0.72,
					"local_pos": Vector3(-0.04, 0.06, 0.08),
					"flip_h": false,
				},
			])
		"massage_house", "massage_house_2":
			_dispatch_massage_staff(bid, guest_id, visit_id, slot_idx, dur)
		"guest_house", "guest_house_2":
			# B7.1/B7.2: Walk smoothly on the open terrace to the active futon side (clear of the sleeper), then linen -> bed -> pillow!
			var is_left_inn: bool = (slot_idx % 2) == 0
			var face_left: bool = is_left_inn
			var inn_spot: Vector3 = Vector3(-0.62, 0.08, 1.32) if is_left_inn else Vector3(1.18, 0.08, 1.32)
			var pil_n: Node3D = vis.get_node_or_null("InnPillow_%d" % (slot_idx % 2)) as Node3D if is_instance_valid(vis) else null
			var qlt_n: Node3D = vis.get_node_or_null("InnQuilt_%d" % (slot_idx % 2)) as Node3D if is_instance_valid(vis) else null
			var inn_linen_start := func() -> void:
				if qlt_n != null and is_instance_valid(qlt_n): qlt_n.visible = false
			var inn_pil_start := func() -> void:
				if pil_n != null and is_instance_valid(pil_n): pil_n.visible = false
			var inn_pil_done := func() -> void:
				if pil_n != null and is_instance_valid(pil_n): pil_n.visible = true
				if qlt_n != null and is_instance_valid(qlt_n) and actor.active_visit_id == visit_id: qlt_n.visible = true
			actor.start_sequence(visit_id, guest_id, [
				{"action": "linen",  "duration": 0.56, "local_pos": inn_spot, "flip_h": face_left, "on_start": inn_linen_start},
				{"action": "bed",    "duration": 0.58, "local_pos": inn_spot, "flip_h": face_left, "on_start": inn_linen_start},
				{"action": "pillow", "duration": 0.56, "local_pos": inn_spot, "flip_h": face_left, "on_start": inn_pil_start, "on_done": inn_pil_done},
			])
		"souvenir_shop", "souvenir_shop_2":
			var bow_dur: float = 0.85 if bid == "souvenir_shop" else 0.70
			var box_n: Node3D = vis.get_node_or_null("ShopProp_Box") as Node3D if is_instance_valid(vis) else null
			var hand_prop_name: String = "ShopProp_Furoshiki" if bid == "souvenir_shop" else "ShrineProp_Omamori"
			var hand_n: Node3D = vis.get_node_or_null(hand_prop_name) as Node3D if is_instance_valid(vis) else null
			if hand_n != null:
				hand_n.visible = false
			var sh_wrap_start := func() -> void:
				if box_n != null and is_instance_valid(box_n): box_n.visible = false
				if hand_n != null and is_instance_valid(hand_n): hand_n.visible = false
			var sh_give_frame := func(f_idx: int) -> void:
				# C5 strict release timing: furoshiki / omamori appears ONLY at/after give F3 release!
				if f_idx >= 3 and actor.active_visit_id == visit_id and hand_n != null and is_instance_valid(hand_n):
					hand_n.visible = true
			var sh_bow_done := func() -> void:
				if box_n != null and is_instance_valid(box_n): box_n.visible = true
			# B7.1/B7.2: Short behind-counter step to wrap station -> counter handover spot -> bow -> walk home
			var wrap_pos: Vector3 = Vector3(-0.28, 0.08, -0.10)
			var give_pos: Vector3 = Vector3(0.06, 0.08, -0.04)
			actor.start_sequence(visit_id, guest_id, [
				{"action": "wrap", "duration": 0.80, "local_pos": wrap_pos, "flip_h": false, "on_start": sh_wrap_start},
				{"action": "give", "duration": 0.75, "local_pos": give_pos, "flip_h": false, "on_frame": sh_give_frame},
				{"action": "bow",  "duration": bow_dur, "local_pos": give_pos, "flip_h": false, "on_done": sh_bow_done},
			])


func _dispatch_massage_staff(bid: String, guest_id: String, visit_id: String, slot_idx: int, dur: float) -> void:
	var actor: FacilityStaffActor3D = facility_staff_actors.get(bid, null) as FacilityStaffActor3D
	if actor == null or not is_instance_valid(actor):
		return
	var vis: Node3D = _facility_nodes.get(bid, {}).get("built_vis", null) as Node3D
	var towel_prop: Node3D = vis.get_node_or_null("ServiceProp") as Node3D if is_instance_valid(vis) else null
	# B7.1/B7.2: Walk smoothly to the safe side beside the active massage mat, face guest, then towel -> massage!
	var is_left_slot: bool = (slot_idx % 2) == 0
	var face_left: bool = is_left_slot
	var spa_spot: Vector3 = Vector3(-0.34 if is_left_slot else 0.34, 0.05, 1.10)
	var massage_dur: float = maxf(dur - 0.65, 1.6)
	var tw_start := func() -> void:
		if towel_prop != null and is_instance_valid(towel_prop):
			towel_prop.visible = false
		var am_m: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null
		if am_m != null and am_m.has_method("play_service_event_sfx") and is_instance_valid(actor):
			am_m.call("play_service_event_sfx", "sfx_massage_cloth", "massage:%s:%s:%s" % [bid, guest_id, visit_id], actor.global_position, 18.0)
	var tw_done := func() -> void:
		if towel_prop != null and is_instance_valid(towel_prop):
			towel_prop.visible = true
	actor.start_sequence(visit_id, guest_id, [
		{
			"action": "towel",
			"duration": 0.68,
			"local_pos": spa_spot,
			"flip_h": face_left,
			"on_start": tw_start,
			"on_done": tw_done,
		},
		{
			"action": "massage",
			"duration": massage_dur,
			"local_pos": spa_spot,
			"flip_h": face_left,
		},
	])


func _finish_facility_staff_visit(bid: String, guest_id: String, visit_id: String, slot_idx: int, completed: bool) -> void:
	var actor: FacilityStaffActor3D = facility_staff_actors.get(bid, null) as FacilityStaffActor3D
	var list: Array = _facility_active_visits.get(bid, []) as Array
	var had_entry: bool = false
	for i: int in range(list.size() - 1, -1, -1):
		var e: Dictionary = list[i] as Dictionary
		if str(e.get("guest_id", "")) == guest_id:
			list.remove_at(i)
			had_entry = true
	_facility_active_visits[bid] = list
	var vis: Node3D = _facility_nodes.get(bid, {}).get("built_vis", null) as Node3D

	# A departing seat must not cancel another seat's preparation or start
	# a competing cleanup animation on the shared staff actor.
	if bid in DINING_BRANCHES and (not had_entry or not list.is_empty()):
		return

	if bid == "tea_house_2":
		_reset_tea2_station()
	if bid in ["massage_house", "massage_house_2"] and is_instance_valid(vis):
		var am_mc: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null
		if am_mc != null and am_mc.has_method("clear_service_sfx_prefix"):
			am_mc.call("clear_service_sfx_prefix", "massage:%s:%s" % [bid, guest_id])
		var tp: Node3D = vis.get_node_or_null("ServiceProp") as Node3D
		if tp != null:
			tp.visible = true
	if bid in ["guest_house", "guest_house_2"] and is_instance_valid(vis):
		var q_r: Node3D = vis.get_node_or_null("InnQuilt_%d" % (slot_idx % 2)) as Node3D
		var p_r: Node3D = vis.get_node_or_null("InnPillow_%d" % (slot_idx % 2)) as Node3D
		if q_r != null: q_r.visible = false
		if p_r != null: p_r.visible = true
	if bid == "souvenir_shop" and is_instance_valid(vis):
		var b_r: Node3D = vis.get_node_or_null("ShopProp_Box") as Node3D
		var f_r: Node3D = vis.get_node_or_null("ShopProp_Furoshiki") as Node3D
		if b_r != null: b_r.visible = true
		if f_r != null: f_r.visible = false
	if bid == "souvenir_shop_2" and is_instance_valid(vis):
		var o_r: Node3D = vis.get_node_or_null("ShrineProp_Omamori") as Node3D
		if o_r != null: o_r.visible = false

	if actor == null or not is_instance_valid(actor):
		return

	if not completed:
		# Cancelled mid-visit: invalidate stale callbacks, clean props, never massage empty space!
		if bid == "food_stall_2" and is_instance_valid(vis):
			var b_c: Node3D = vis.get_node_or_null("Ramen2Bowl_%d" % (slot_idx % 2)) as Node3D
			if b_c != null:
				b_c.visible = false
		elif bid == "tea_house_2" and is_instance_valid(vis):
			var c_c: Node3D = vis.get_node_or_null("Tea2Cup_0") as Node3D
			if c_c != null:
				c_c.visible = false
			var sw_c: Node3D = vis.get_node_or_null("Tea2SweetsPlate_0") as Node3D
			if sw_c != null:
				sw_c.visible = false
		if bid in DINING_BRANCHES or actor.active_visit_id == visit_id or actor.active_guest_id == guest_id:
			if bid in ["massage_house", "massage_house_2"]:
				if not list.is_empty():
					var nxt: Dictionary = list[0] as Dictionary
					_dispatch_massage_staff(bid, str(nxt["guest_id"]), str(nxt["visit_id"]), int(nxt["slot_idx"]), 3.0)
				elif had_entry:
					actor.start_sequence(visit_id + "#clean", "", [{"action": "clean", "duration": 1.15}])
				else:
					actor.cancel_sequence(true)
			else:
				actor.cancel_sequence(true)
		return

	# Completed service: run post-guest clear/wipe/clean/reset steps!
	match bid:
		"food_stall_2":
			var bowl_name: String = "Ramen2Bowl_%d" % (slot_idx % 2)
			var pass_x: float = -0.82 if (slot_idx % 2) == 0 else 0.82
			var b_node: Sprite3D = vis.get_node_or_null(bowl_name) as Sprite3D if is_instance_valid(vis) else null
			if b_node != null:
				var etex: Texture2D = ConceptPropsCatalog.get_texture("prop_ramen_empty")
				b_node.texture = etex
				b_node.pixel_size = 0.44 / maxf(float(etex.get_width()), 1.0)
				b_node.visible = true
			var r2_clr_frame := func(f_idx: int) -> void:
				if f_idx >= 1 and b_node != null and is_instance_valid(b_node):
					b_node.visible = false
			var r2_clr_done := func() -> void:
				if b_node != null and is_instance_valid(b_node):
					b_node.visible = false
			actor.start_sequence(visit_id + "#clear", "", [
				{
					"action": "clear",
					"duration": 0.68,
					"local_pos": Vector3(pass_x, 0.06, 0.05),
					"flip_h": false,
					"on_frame": r2_clr_frame,
					"on_done": r2_clr_done,
				},
				{"action": "wipe", "duration": 0.72, "local_pos": Vector3(pass_x, 0.06, 0.05), "flip_h": false},
			])
		"tea_house_2":
			var cup_node: Node3D = vis.get_node_or_null("Tea2Cup_0") as Node3D if is_instance_valid(vis) else null
			var sw_node: Sprite3D = vis.get_node_or_null("Tea2SweetsPlate_0") as Sprite3D if is_instance_valid(vis) else null
			if cup_node != null:
				(cup_node as Sprite3D).texture = ConceptArt.texture("food/tea_cup_empty")
				cup_node.visible = true
			if sw_node != null:
				var eptex: Texture2D = ConceptPropsCatalog.get_texture("prop_tea_sweets_plate")
				sw_node.texture = eptex
				sw_node.pixel_size = 0.34 / maxf(float(eptex.get_width()), 1.0)
				sw_node.visible = true
			var t2_clr_frame := func(f_idx: int) -> void:
				if f_idx >= 0:
					if cup_node != null and is_instance_valid(cup_node): cup_node.visible = false
					if sw_node != null and is_instance_valid(sw_node): sw_node.visible = false
			var t2_clr_done := func() -> void:
				if cup_node != null and is_instance_valid(cup_node): cup_node.visible = false
				if sw_node != null and is_instance_valid(sw_node): sw_node.visible = false
			actor.start_sequence(visit_id + "#clear", "", [
				{
					"action": "clear",
					"duration": 0.68,
					"local_pos": Vector3(-0.04, 0.06, 0.08),
					"flip_h": false,
					"on_frame": t2_clr_frame,
					"on_done": t2_clr_done,
				},
			])
		"massage_house", "massage_house_2":
			if not list.is_empty():
				var nxt2: Dictionary = list[0] as Dictionary
				_dispatch_massage_staff(bid, str(nxt2["guest_id"]), str(nxt2["visit_id"]), int(nxt2["slot_idx"]), 3.0)
			else:
				actor.start_sequence(visit_id + "#clean", "", [
					{"action": "clean", "duration": 1.25},
				])
		"guest_house", "guest_house_2":
			if list.is_empty():
				actor.start_sequence(visit_id + "#tidy", "", [
					{"action": "linen",  "duration": 0.65},
					{"action": "bed",    "duration": 0.68},
					{"action": "pillow", "duration": 0.65},
				])
		"souvenir_shop", "souvenir_shop_2":
			if not actor.is_busy():
				var bow_d: float = 0.85 if bid == "souvenir_shop" else 0.70
				actor.start_sequence(visit_id + "#bow", "", [{"action": "bow", "duration": bow_d, "flip_h": false}])


func _build_souvenir_stall(bid: String, node_name: String, uv_pos: Vector2, entrance_uv: Vector2, starter: bool) -> void:
	## Complete Village Souvenirs boutique: raised veranda deck, twin stocked craft shelves,
	## wooden counter, sakura noren, hanging lantern, wind chime, craft displays, and Tanuki shopkeeper!
	var root_n := Node3D.new()
	root_n.name = node_name
	root_n.position = _on_ground(uv_pos)
	$Buildings.add_child(root_n)

	var plot_vis: Node3D = null if starter else _make_expansion_plot(root_n)
	var vis := Node3D.new()
	vis.name = "Visuals"
	vis.rotation.y = PI / 4.0
	root_n.add_child(vis)

	var deck := ConceptArt.card(vis, "ramen/ramen_floor", 4.35, Vector3(0.0, 0.028, 1.02), Vector2(0.5, 0.88))
	deck.rotation.x = -PI * 0.5
	deck.scale.y = 1.48
	ConceptArt.card(vis, "building/shelves", 1.55, Vector3(-1.18, 0.04, -1.16))
	ConceptArt.card(vis, "building/shelves", 1.55, Vector3( 1.18, 0.04, -1.16))
	ConceptArt.card(vis, "building/basket", 0.56, Vector3(-1.30, 0.62, -1.06))
	ConceptArt.card(vis, "garden/towel", 0.44, Vector3(-0.92, 1.02, -1.06))
	ConceptArt.card(vis, "food/tea_tray", 0.48, Vector3(1.12, 0.64, -1.06))
	ConceptArt.card(vis, "garden/yuzu", 0.42, Vector3(1.42, 1.02, -1.06))
	_add_b2_b6_staff(bid, vis, "tanuki_shop", Vector3(0.0, 0.08, -0.18), false)
	var counter := ConceptArt.card(vis, "ramen/ramen_counter_front", 3.65, Vector3(0.0, 0.04, 0.54), Vector2(0.5, 0.92))
	counter.scale.y = 0.52
	var s_basket := ConceptArt.card(vis, "building/basket", 0.54, Vector3(-1.00, 0.37, 0.58), ConceptPropsCatalog.PIVOT_UV)
	s_basket.name = "ServiceProp"
	ConceptPropsCatalog.add_contact_shadow(s_basket, 0.54)
	# C5 Village Souvenirs props seated squarely ON wooden counter surface (y=0.37, clear of both pillars!)
	ConceptPropsCatalog.make_prop(vis, "prop_shop_box", 0.34, Vector3(-0.46, 0.37, 0.59), "ShopProp_Box")
	var sh_furo := ConceptPropsCatalog.make_prop(vis, "prop_shop_furoshiki", 0.36, Vector3(0.02, 0.38, 0.60), "ShopProp_Furoshiki")
	sh_furo.visible = false
	ConceptPropsCatalog.make_prop(vis, "prop_shop_bag", 0.40, Vector3(0.54, 0.37, 0.59), "ShopProp_Bag")
	var s_yuzu := ConceptArt.card(vis, "garden/yuzu", 0.38, Vector3(0.98, 0.37, 0.58), ConceptPropsCatalog.PIVOT_UV)
	ConceptPropsCatalog.add_contact_shadow(s_yuzu, 0.38)
	ConceptArt.card(vis, "building/reception_roof", 4.65, Vector3(0.0, 0.0, 0.22))
	ConceptArt.cloth_or_foliage(vis, "building/noren_sakura", Vector2(0.72, 0.72), Vector3(-0.78, 2.02, 0.42), true)
	ConceptArt.cloth_or_foliage(vis, "building/noren_sakura", Vector2(0.72, 0.72), Vector3( 0.78, 2.02, 0.42), true)
	var lantern := HingedMechanism3D.new()
	lantern.name = "SouvenirLantern"
	lantern.mode = HingedMechanism3D.Mode.LANTERN
	lantern.axis = Vector3.BACK
	lantern.radians_per_sec = 1.1
	lantern.reach_degrees = 4.2
	lantern.position = Vector3(-1.85, 2.28, 0.46)
	vis.add_child(lantern)
	ConceptArt.card(lantern, "building/lantern_hanging", 0.64, Vector3.ZERO, Vector2(0.5, 0.04))
	ConceptArt.card(vis, "garden/bucket", 0.54, Vector3(1.88, 0.0, 0.74))
	ConceptArt.blocker(vis, "SouvenirFootprint", Vector3(0.0, 0.9, -0.1), Vector3(3.5, 1.8, 1.85))

	_register_facility_visual(bid, root_n, plot_vis, vis, "souvenir", entrance_uv, 2.9)

	var ip := InterestPoint3D.new()
	ip.name = node_name + "_IP"
	ip.point_id = "service_" + bid
	ip.point_type = InterestPoint3D.PointType.SERVICE_POINT
	ip.capacity = 2
	ip.interaction_duration_min = 3.2
	ip.interaction_duration_max = 4.6
	ip.preferred_animation = "idle"
	ip.position = _on_ground(entrance_uv) - root_n.position
	root_n.add_child(ip)


func _build_shrine_charms_shop(bid: String, node_name: String, uv_pos: Vector2, entrance_uv: Vector2) -> void:
	## Dedicated Shrine Charms Pavilion — unmistakable shrine sanctuary architecture with wooden deck,
	## ornate Fox Shrine backdrop, charm shelves, ema wish-plaque board, crimson noren, lanterns,
	## blessing counter, and Otter shrine attendant (NEVER a gate alone or a copy of Village Souvenirs!).
	var root_n := Node3D.new()
	root_n.name = node_name
	root_n.position = _on_ground(uv_pos)
	$Buildings.add_child(root_n)

	var plot_vis: Node3D = _make_expansion_plot(root_n)
	var vis := Node3D.new()
	vis.name = "Visuals"
	vis.rotation.y = PI / 4.0
	root_n.add_child(vis)

	var deck := ConceptArt.card(vis, "village/tea_pavilion_floor", 4.55, Vector3(0.0, 0.03, 1.25), Vector2(0.5, 0.88))
	deck.rotation.x = -PI * 0.5
	ConceptArt.card(vis, "village/shrine", 3.65, Vector3(0.0, 0.02, -1.25))
	ConceptArt.card(vis, "building/shelves", 1.32, Vector3(-1.36, 0.04, -0.35))
	ConceptArt.card(vis, "garden/notice_board", 1.38, Vector3( 1.48, 0.04, -0.22))
	_add_b2_b6_staff(bid, vis, "otter_shrine", Vector3(0.0, 0.08, -0.16), false)

	# Wooden charm blessing counter (clean wooden table base cutout + lucky charm displays)
	var tbl := ConceptArt.card(vis, "ramen/service_table", 2.25, Vector3(0.0, 0.04, 0.56))
	tbl.region_enabled = true
	tbl.region_rect = Rect2(0, 335, 512, 177)
	tbl.offset.y = 57
	tbl.scale.y = 1.30
	# C5 Shrine Charms props seated squarely ON blessing counter surface (y=0.50, z=0.60)!
	var sh_disp := ConceptPropsCatalog.make_prop(vis, "prop_shop_display", 0.62, Vector3(-0.42, 0.50, 0.60), "ServiceProp")
	sh_disp.name = "ServiceProp"
	var sh_oma := ConceptPropsCatalog.make_prop(vis, "prop_shop_omamori", 0.30, Vector3(0.18, 0.50, 0.61), "ShrineProp_Omamori")
	sh_oma.visible = false
	ConceptPropsCatalog.make_prop(vis, "prop_shop_ema", 0.42, Vector3(1.48, 0.76, -0.14), "ShrineProp_Ema", ConceptPropsCatalog.PIVOT_UV, false)
	var sh_bsk := ConceptArt.card(vis, "building/basket", 0.46, Vector3(0.68, 0.50, 0.59), ConceptPropsCatalog.PIVOT_UV)
	ConceptPropsCatalog.add_contact_shadow(sh_bsk, 0.46)

	ConceptArt.card(vis, "village/tea_pavilion_posts_roof", 4.55, Vector3(0.0, 0.0, 0.45), Vector2(0.5, 0.88))
	ConceptArt.cloth_or_foliage(vis, "building/noren_red", Vector2(0.70, 0.72), Vector3(-0.74, 2.08, 0.52), true)
	ConceptArt.cloth_or_foliage(vis, "building/noren_red", Vector2(0.70, 0.72), Vector3( 0.74, 2.08, 0.52), true)
	var chime := HingedMechanism3D.new()
	chime.name = "ShrineCharmChime"
	chime.mode = HingedMechanism3D.Mode.LANTERN
	chime.axis = Vector3.BACK
	chime.radians_per_sec = 1.35
	chime.reach_degrees = 5.5
	chime.position = Vector3(1.88, 2.38, 0.48)
	vis.add_child(chime)
	ConceptArt.card(chime, "garden/wind_chime", 0.56, Vector3.ZERO, Vector2(0.5, 0.08))
	ConceptArt.card(vis, "village/stone_lantern", 1.18, Vector3( 2.12, 0.0, 0.88))
	ConceptArt.blocker(vis, "ShrineCharmsFootprint", Vector3(0.0, 1.0, -0.1), Vector3(3.6, 2.0, 1.95))

	_register_facility_visual(bid, root_n, plot_vis, vis, "souvenir", entrance_uv, 3.0)

	var ip := InterestPoint3D.new()
	ip.name = node_name + "_IP"
	ip.point_id = "service_" + bid
	ip.point_type = InterestPoint3D.PointType.SERVICE_POINT
	ip.capacity = 2
	ip.interaction_duration_min = 3.2
	ip.interaction_duration_max = 4.6
	ip.preferred_animation = "idle"
	ip.position = _on_ground(entrance_uv) - root_n.position
	root_n.add_child(ip)


func _build_massage_pavilion(bid: String, node_name: String, uv_pos: Vector2, entrance_uv: Vector2) -> void:
	var root_n := Node3D.new()
	root_n.name = node_name
	root_n.position = _on_ground(uv_pos)
	$Buildings.add_child(root_n)

	var plot_vis: Node3D = _make_expansion_plot(root_n)
	var vis := Node3D.new()
	vis.name = "Visuals"
	vis.rotation.y = PI / 4.0
	root_n.add_child(vis)

	var is_forest_spa: bool = (bid == "massage_house_2")
	if is_forest_spa:
		# Distinct Forest Spa #2: tranquil timber spa lodge with bamboo privacy wings, onsen noren, herbal steam & Bear therapist
		ConceptArt.card(vis, "village/ryokan", 4.75, Vector3.ZERO)
		ConceptArt.card(vis, "garden/bamboo_fence", 1.75, Vector3(-2.25, 0.0, 0.35))
		ConceptArt.card(vis, "garden/bamboo_fence", 1.75, Vector3( 2.25, 0.0, 0.35))
		ConceptArt.cloth_or_foliage(vis, "building/noren_onsen", Vector2(0.60, 0.70), Vector3(-2.15, 0.92, 0.44), true)
		_add_b2_b6_staff(bid, vis, "bear_spa", Vector3(0.0, 0.05, 0.98), false)
		ConceptArt.card(vis, "garden/bucket", 0.56, Vector3(-1.45, 0.0, 0.95))
		var m2_towel := ConceptArt.card(vis, "garden/towel", 0.52, Vector3( 1.45, 0.0, 0.95))
		m2_towel.name = "ServiceProp"
		vis.add_child(_make_a2_steam_particles("ForestSpaSteam", Vector3(0.0, 1.35, 0.35), 4, 0.80))
	else:
		# Zen Massage #1: warm bathhouse sanctuary with flat wellness cushions, stone lantern & Rabbit therapist
		ConceptArt.card(vis, "village/bathhouse", 4.6, Vector3.ZERO)
		_add_b2_b6_staff(bid, vis, "rabbit_spa", Vector3(0.0, 0.05, 0.96), false)
		var m1_towel := ConceptArt.card(vis, "garden/towel", 0.52, Vector3(-1.55, 0.0, 0.75))
		m1_towel.name = "ServiceProp"
		ConceptArt.card(vis, "village/stone_lantern", 1.15, Vector3(1.85, 0.0, 0.72))

	# C4 Massage props: floor massage mats, head bolsters & side aroma oil bottle (zero collision!)
	ConceptPropsCatalog.make_prop(vis, "prop_spa_oil", 0.34, Vector3(-1.62 if is_forest_spa else 1.52, 0.02, 1.05), "SpaProp_Oil")
	for mi: int in range(2):
		var mx: float = -0.75 if mi == 0 else 0.75
		var mat_sp := ConceptPropsCatalog.make_prop(vis, "prop_spa_mat", 1.12, Vector3(mx, 0.046, 1.28), "SpaMat_%d" % mi, Vector2(0.5, 0.5), false)
		mat_sp.rotation.x = -PI * 0.5
		var bol_sp := ConceptPropsCatalog.make_prop(vis, "prop_spa_bolster", 0.40, Vector3(mx, 0.060, 1.18), "SpaBolster_%d" % mi, Vector2(0.5, 0.5), false)
		bol_sp.rotation.x = -PI * 0.5
		var mm := Marker3D.new()
		mm.name = "MassageSpot_%d" % mi
		mm.position = Vector3(mx, 0.058, 1.50)
		vis.add_child(mm)
	ConceptArt.blocker(vis, "MassageFootprint", Vector3(0.0, 1.0, 0.0), Vector3(3.4, 2.0, 1.8))

	_register_facility_visual(bid, root_n, plot_vis, vis, "massage", entrance_uv, 2.9)

	var ip := InterestPoint3D.new()
	ip.name = node_name + "_IP"
	ip.point_id = "service_" + bid
	ip.point_type = InterestPoint3D.PointType.SERVICE_POINT
	ip.capacity = 2
	ip.interaction_duration_min = 4.2
	ip.interaction_duration_max = 5.8
	ip.preferred_animation = "idle"
	ip.position = _on_ground(entrance_uv) - root_n.position
	root_n.add_child(ip)


func _build_reception_secondary(bid: String, node_name: String, uv_pos: Vector2, entrance_uv: Vector2) -> void:
	## Instantiates a real ReceptionBooth3D (concept_art = true) with layered roof, animated 4-frame
	## bowing Otter clerk, and foreground counter so newly unlocked receptions ALWAYS have staff!
	var root_n := Node3D.new()
	root_n.name = node_name
	root_n.position = _on_ground(uv_pos)
	$Buildings.add_child(root_n)

	var plot_vis: Node3D = _make_expansion_plot(root_n)
	var booth := preload("res://scenes/master_world/reception_booth_3d.tscn").instantiate() as ReceptionBooth3D
	booth.name = "ReceptionBooth2_Actor"
	booth.concept_art = true
	booth.booth_width = 4.4
	root_n.add_child(booth)
	_reception_2 = booth

	_register_facility_visual(bid, root_n, plot_vis, booth, "reception", entrance_uv, 2.7)


func _build_onsen_secondary(bid: String, node_name: String, uv_pos: Vector2, entrance_uv: Vector2) -> void:
	var root_n := Node3D.new()
	root_n.name = node_name
	root_n.position = _on_ground(uv_pos)
	$Buildings.add_child(root_n)

	var plot_vis: Node3D = _make_expansion_plot(root_n)
	var vis := Node3D.new()
	vis.name = "Visuals"
	vis.rotation.y = PI / 4.0
	root_n.add_child(vis)

	var pool := ConceptArt.card(vis, "onsen/bath_surface", 5.2, Vector3(0.0, 0.06, 0.0), Vector2(0.5, 0.53))
	pool.rotation.x = -PI * 0.5
	pool.scale.y = 1.31
	var bath := ShaderMaterial.new()
	bath.shader = preload("res://shaders/master_world/concept_bath.gdshader")
	bath.set_shader_parameter("paint",pool.texture)
	bath.set_shader_parameter("surface_mask",ConceptArt.texture("onsen/bath_surface_mask"))
	pool.material_override = bath
	for rim in ["onsen/bath_rim_back", "onsen/bath_rim_front"]:
		var stones := ConceptArt.card(vis, rim, 5.15, Vector3(0, 0.09, 0), Vector2(0.5, 0.54))
		stones.rotation.x = -PI * 0.5
	ConceptArt.card(vis, "terrain/moss_rock", 1.65, Vector3(-2.1, 0.0, -0.9))
	ConceptArt.card(vis, "terrain/moss_rock", 1.55, Vector3( 2.0, 0.0, -0.8))
	ConceptArt.card(vis, "garden/bamboo_fence", 2.1, Vector3(0.0, 0.0, -1.65))
	# C1 Secondary Onsen props: clean towel basket, dry-ledge soap, towel-return linen bin
	ConceptPropsCatalog.make_prop(vis, "prop_onsen_towel_basket", 0.52, Vector3(2.22, 0.0, 0.48), "Onsen2Prop_TowelBasket")
	ConceptPropsCatalog.make_prop(vis, "prop_onsen_soap", 0.30, Vector3(-1.78, 0.0, 0.72), "Onsen2Prop_Soap")
	ConceptPropsCatalog.make_prop(vis, "prop_onsen_linen_bin", 0.54, Vector3(-2.45, 0.0, 0.28), "Onsen2Prop_LinenBin")
	vis.add_child(_make_a2_steam_particles("Onsen2Steam", Vector3(0.0, 0.85, 0.0), 6, 1.15))
	ConceptArt.blocker(vis, "Onsen2Footprint", Vector3(0.0, 0.5, 0.0), Vector3(4.0, 1.0, 2.6))

	var soak_world: Vector3 = root_n.position + Vector3(0.0, -0.26, 0.0)
	_register_facility_visual(bid, root_n, plot_vis, vis, "public_onsen", entrance_uv, 3.1, soak_world)


func _build_ramen_secondary(bid: String, node_name: String, uv_pos: Vector2, entrance_uv: Vector2) -> void:
	## Complete Riverside Ramen #2 kitchen using full Concept A2 ramen kit:
	## wooden floor deck, shoji bowl-shelf wall, prep bench, stove hearth, counter, stools,
	## steaming ramen bowls, red noren, swinging lantern, and Cat Chef behind the counter!
	var root_n := Node3D.new()
	root_n.name = node_name
	root_n.position = _on_ground(uv_pos)
	$Buildings.add_child(root_n)

	var plot_vis: Node3D = _make_expansion_plot(root_n)
	var vis := Node3D.new()
	vis.name = "Visuals"
	vis.rotation.y = PI / 4.0
	root_n.add_child(vis)

	var deck := ConceptArt.card(vis, "ramen/ramen_floor", 4.9, Vector3(0.0, 0.028, 1.15), Vector2(0.5, 0.88))
	deck.rotation.x = -PI * 0.5
	deck.scale.y = 1.65
	ConceptArt.card(vis, "ramen/ramen_back_wall_shelves", 4.75, Vector3(0.0, 0.0, -1.62), Vector2(0.5, 0.84))
	ConceptArt.card(vis, "ramen/ramen_prep_bench", 1.45, Vector3(-1.18, 0.0, -1.02), Vector2(0.5, 0.88))
	ConceptArt.card(vis, "ramen/ramen_stove_hearth", 1.38, Vector3( 1.02, 0.0, -1.02), Vector2(0.5, 0.88))
	ConceptArt.card(vis, "food/food_vegetables", 0.44, Vector3(-1.55, 1.18, -1.52), Vector2(0.5, 0.55))
	ConceptArt.card(vis, "food/food_noodles_raw", 0.38, Vector3(-1.05, 1.18, -1.52), Vector2(0.5, 0.55))
	ConceptArt.card(vis, "food/food_ladle", 0.32, Vector3(1.52, 0.84, -0.95), Vector2(0.5, 0.55))
	_add_b2_b6_staff(bid, vis, "cat_ramen", Vector3(-0.12, 0.06, -0.28), false)

	var counter := ConceptArt.card(vis, "ramen/ramen_counter_front", 4.05, Vector3(0.0, 0.0, 0.58), Vector2(0.5, 0.92))
	counter.scale.y = 0.55
	var bowl0 := ConceptArt.card(vis, "food/food_ramen", 0.42, Vector3(-0.88, 0.48, 0.63), ConceptPropsCatalog.PIVOT_UV)
	bowl0.name = "Ramen2Bowl_0"
	ConceptPropsCatalog.add_contact_shadow(bowl0, 0.42)
	bowl0.visible = false
	var bowl1 := ConceptArt.card(vis, "food/food_ramen", 0.42, Vector3( 0.88, 0.48, 0.63), ConceptPropsCatalog.PIVOT_UV)
	bowl1.name = "Ramen2Bowl_1"
	ConceptPropsCatalog.add_contact_shadow(bowl1, 0.42)
	bowl1.visible = false
	# C2 Ramen #2 counter props seated squarely ON wooden counter surface (y=0.48, z=0.63!)
	ConceptPropsCatalog.make_prop(vis, "prop_ramen_clear_tray", 0.44, Vector3(0.0, 0.48, 0.62), "Ramen2ClearTray")
	ConceptPropsCatalog.make_prop(vis, "prop_ramen_condiments", 0.28, Vector3(-0.38, 0.48, 0.63), "Ramen2Condiments_1")
	ConceptPropsCatalog.make_prop(vis, "prop_ramen_condiments", 0.28, Vector3( 0.38, 0.48, 0.63), "Ramen2Condiments_2")
	for bx: float in [-0.88, 0.88]:
		ConceptPropsCatalog.make_prop(vis, "prop_ramen_chopsticks", 0.24, Vector3(bx - 0.26, 0.48, 0.64), "Ramen2Chopsticks_%d" % (0 if bx < 0.0 else 1))
		ConceptPropsCatalog.make_prop(vis, "prop_ramen_spoon", 0.22, Vector3(bx + 0.26, 0.48, 0.64), "Ramen2Spoon_%d" % (0 if bx < 0.0 else 1))
	for sx: float in [-1.15, 0.0, 1.15]:
		var stool := ConceptArt.card(vis, "ramen/ramen_stool", 0.52, Vector3(sx, 0.02, 1.16))
		if sx != 0.0:
			stool.name = "CounterSpot_0" if sx < 0 else "CounterSpot_1"

	var roof := ConceptArt.card(vis, "ramen/ramen_posts_roof", 4.95, Vector3(0.0, 0.0, 0.42), Vector2(0.5, 0.95))
	roof.scale.y = 1.38
	for i: int in range(3):
		ConceptArt.cloth_or_foliage(vis, "building/noren_red", Vector2(0.68, 0.70), Vector3(-0.82 + float(i) * 0.82, 2.48, 0.46), true)
	var lantern := HingedMechanism3D.new()
	lantern.name = "Ramen2Lantern"
	lantern.mode = HingedMechanism3D.Mode.LANTERN
	lantern.axis = Vector3.BACK
	lantern.radians_per_sec = 1.18
	lantern.reach_degrees = 4.6
	lantern.position = Vector3(-1.95, 2.58, 0.46)
	vis.add_child(lantern)
	ConceptArt.card(lantern, "building/lantern_hanging", 0.72, Vector3.ZERO, Vector2(0.5, 0.04))
	vis.add_child(_make_a2_steam_particles("Ramen2Steam", Vector3(1.02, 1.22, -0.92), 5, 0.78))
	ConceptArt.blocker(vis, "Ramen2Footprint", Vector3(0.0, 1.0, -0.15), Vector3(4.2, 2.0, 2.15))

	_register_facility_visual(bid, root_n, plot_vis, vis, "ramen", entrance_uv, 3.1)


func _build_tea_secondary(bid: String, node_name: String, uv_pos: Vector2, entrance_uv: Vector2) -> void:
	## Complete Koi Garden Tea #2 pavilion: raised wooden floor deck, tea pavilion roof & posts,
	## tea shelf, brew table with kettle & steam, low guest tea table with cups & tray,
	## flat zero-flicker floor cushions, swaying wind chime, and Bear tea server!
	var root_n := Node3D.new()
	root_n.name = node_name
	root_n.position = _on_ground(uv_pos)
	$Buildings.add_child(root_n)

	var plot_vis: Node3D = _make_expansion_plot(root_n)
	var vis := Node3D.new()
	vis.name = "Visuals"
	vis.rotation.y = PI / 4.0
	root_n.add_child(vis)

	var deck := ConceptArt.card(vis, "village/tea_pavilion_floor", 4.75, Vector3(0.0, 0.03, 1.50), Vector2(0.5, 0.88))
	deck.rotation.x = -PI * 0.5
	ConceptArt.card(vis, "building/shelves", 1.24, Vector3(-1.38, 0.04, -1.08))
	# Brew counter & Guest tea table (wooden base cutout matching primary tea pavilion, pulled cleanly inside deck!)
	for at_t: Vector3 in [Vector3(-0.62, 0.04, -0.82), Vector3(0.74, 0.04, 0.06)]:
		var tbl := ConceptArt.card(vis, "ramen/service_table", 1.44, at_t)
		tbl.region_enabled = true
		tbl.region_rect = Rect2(0, 335, 512, 177)
		tbl.offset.y = 57
		tbl.scale.y = 1.30
	var brew_k := ConceptArt.card(vis, "food/tea_kettle_hinged", 0.42, Vector3(-0.78, 0.50, -0.78), ConceptPropsCatalog.PIVOT_UV)
	brew_k.name = "tea_kettle_hinged"
	ConceptPropsCatalog.add_contact_shadow(brew_k, 0.42)
	var t2_tray := ConceptArt.card(vis, "food/tea_tray", 0.42, Vector3(0.68, 0.50, 0.10), ConceptPropsCatalog.PIVOT_UV)
	ConceptPropsCatalog.add_contact_shadow(t2_tray, 0.42)
	var cup0 := ConceptArt.card(vis, "food/tea_cup_full", 0.26, Vector3(0.69, 0.50, 0.11), ConceptPropsCatalog.PIVOT_UV)
	cup0.name = "Tea2Cup_0"
	ConceptPropsCatalog.add_contact_shadow(cup0, 0.26)
	cup0.visible = false
	# C3 Tea #2 brew-station & paired wagashi/plate props seated squarely ON table surface (y=0.50)!
	ConceptPropsCatalog.make_prop(vis, "prop_tea_canister", 0.28, Vector3(-1.26, 0.62, -1.02), "Tea2Prop_Canister")
	ConceptPropsCatalog.make_prop(vis, "prop_tea_scoop", 0.24, Vector3(-0.96, 0.50, -0.78), "Tea2Prop_Scoop")
	ConceptPropsCatalog.make_prop(vis, "prop_tea_whisk", 0.24, Vector3(-0.30, 0.50, -0.78), "Tea2Prop_Whisk")
	ConceptPropsCatalog.make_prop(vis, "prop_tea_matcha", 0.28, Vector3(-0.54, 0.50, -0.76), "Tea2Prop_Matcha")
	var sw2 := ConceptPropsCatalog.make_prop(vis, "prop_tea_wagashi", 0.28, Vector3(0.42, 0.50, 0.11), "Tea2SweetsPlate_0")
	sw2.visible = false
	_add_b2_b6_staff(bid, vis, "bear_tea", Vector3(-0.58, 0.06, -0.10), false)

	# Hinged pouring kettle + matcha tea stream for B3 Koi Garden Tea #2 (1 kettle only: hides Tea2BrewKettle while pouring!)
	_tea2_vis = vis
	_tea2_kettle_hinge = HingedMechanism3D.new()
	_tea2_kettle_hinge.name = "Tea2PourKettleHinge"
	_tea2_kettle_hinge.mode = HingedMechanism3D.Mode.DOOR
	_tea2_kettle_hinge.axis = Vector3.FORWARD
	_tea2_kettle_hinge.reach_degrees = 32.0
	_tea2_kettle_hinge.radians_per_sec = 3.2
	_tea2_kettle_hinge.visible = false
	vis.add_child(_tea2_kettle_hinge)
	var t2_kettle := ConceptArt.card(_tea2_kettle_hinge, "food/tea_kettle_hinged", 0.46, Vector3.ZERO, Vector2(0.22, 0.45))
	t2_kettle.flip_h = true

	_tea2_stream_mesh = MeshInstance3D.new()
	_tea2_stream_mesh.name = "Tea2PourStream"
	var t2_rib := QuadMesh.new()
	t2_rib.size = Vector2(0.075, 1.0)
	_tea2_stream_mesh.mesh = t2_rib
	var t2_mat := StandardMaterial3D.new()
	t2_mat.albedo_texture = ConceptArt.texture("water/tea_stream")
	t2_mat.uv1_scale = Vector3(0.3, 0.87, 1.0)
	t2_mat.uv1_offset = Vector3(0.35, 0.06, 0.0)
	t2_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	t2_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	t2_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tea2_stream_mesh.material_override = t2_mat
	_tea2_stream_mesh.visible = false
	vis.add_child(_tea2_stream_mesh)

	# Keep both faces lateral to the server and clear of the pour line.
	for tci: int in range(2):
		var c_pos := Vector3(1.19 if tci == 0 else -1.09, 0.048, 0.97)
		var tc := ConceptArt.card(vis, "garden/cushion", 0.66, c_pos, Vector2(0.5, 0.5))
		tc.name = "Tea2Cushion_%d" % (tci + 1)
		tc.rotation.x = -PI * 0.5
		var tmk := Marker3D.new()
		tmk.name = "Tea2Seat_%d" % tci
		tmk.position = Vector3(c_pos.x, 0.068, c_pos.z)
		vis.add_child(tmk)

	ConceptArt.card(vis, "village/tea_pavilion_posts_roof", 4.65, Vector3(0.0, 0.0, 0.54), Vector2(0.5, 0.88))
	var chime := HingedMechanism3D.new()
	chime.name = "Tea2WindChime"
	chime.mode = HingedMechanism3D.Mode.LANTERN
	chime.axis = Vector3.BACK
	chime.radians_per_sec = 1.4
	chime.reach_degrees = 6.2
	chime.position = Vector3(1.92, 2.38, 0.54)
	vis.add_child(chime)
	ConceptArt.card(chime, "garden/wind_chime", 0.54, Vector3.ZERO, Vector2(0.5, 0.08))
	ConceptArt.card(vis, "village/stone_lantern", 1.12, Vector3(-2.12, 0.0, 0.92))
	vis.add_child(_make_a2_steam_particles("Tea2Steam", Vector3(-0.78, 1.05, -0.78), 3, 0.55))
	ConceptArt.blocker(vis, "Tea2Footprint", Vector3(0.0, 1.0, -0.1), Vector3(3.6, 2.0, 1.95))

	_register_facility_visual(bid, root_n, plot_vis, vis, "tea", entrance_uv, 3.0)


func _build_fox_shrine_and_torii() -> void:
	var shrine := Node3D.new()
	shrine.name = "FoxShrine_A2"
	shrine.position = _world(_land("shrine"))
	$Buildings.add_child(shrine)
	_landmark_nodes["fox_shrine"] = shrine

	var vis := Node3D.new()
	vis.name = "Visuals"
	vis.rotation.y = PI / 4.0
	shrine.add_child(vis)

	ConceptArt.card(vis, "village/shrine", 4.4, Vector3.ZERO)
	ConceptArt.card(vis, "village/torii", 3.3, Vector3(-0.15, 0.0, 2.55))
	ConceptArt.blocker(vis, "ToriiPillarLeft", Vector3(-1.15, 1.1, 2.55), Vector3(0.32, 2.2, 0.32))
	ConceptArt.blocker(vis, "ToriiPillarRight", Vector3(0.85, 1.1, 2.55), Vector3(0.32, 2.2, 0.32))
	ConceptArt.card(vis, "village/stone_lantern", 1.35, Vector3(-1.85, 0.0, 2.75))
	ConceptArt.card(vis, "village/stone_lantern", 1.35, Vector3( 1.55, 0.0, 2.75))
	ConceptArt.blocker(vis, "ShrineCollision", Vector3(0.0, 1.0, -0.2), Vector3(3.4, 2.0, 1.8))
	_register_uv_obstacle(_land("shrine").x, _land("shrine").y, 1.85)

	var ip := InterestPoint3D.new()
	ip.name = "FoxShrineScenicPoint"
	ip.point_id = "scenic_fox_shrine"
	ip.point_type = InterestPoint3D.PointType.SCENIC_POINT
	ip.capacity = 2
	ip.interaction_duration_min = 3.0
	ip.interaction_duration_max = 4.8
	ip.preferred_animation = "idle"
	ip.position = _world(_land("shrine") + Vector2(0, 3.1)) - shrine.position
	shrine.add_child(ip)


func _build_koi_pond_and_bench() -> void:
	var pond := Node3D.new()
	pond.name = "KoiPond_A2"
	pond.position = _world(_land("koi"))
	$Buildings.add_child(pond)
	_landmark_nodes["koi_pond"] = pond

	var vis := Node3D.new()
	vis.name = "Visuals"
	vis.rotation.y = PI / 4.0
	pond.add_child(vis)

	# 2-Layer Underwater Koi Pond:
	#   1) Pond base & animated water bed (y = 0.05)
	#   2) Koi fish swimming strictly inside measured irregular water polygon (y = 0.068)
	#   3) Foreground rocks, lily pads & translucent water glaze occluder (y = 0.088)
	var pond_tex: Texture2D = ConceptArt.texture("village/koi_pond")
	var pond_base := ConceptArt.card(vis, "village/koi_pond", 5.2, Vector3(0.0, 0.05, 0.0), Vector2(0.5, 0.54))
	pond_base.name = "KoiPondBase"
	pond_base.rotation.x = -PI * 0.5
	pond_base.scale.y = 1.15
	var base_mat := ShaderMaterial.new()
	base_mat.shader = preload("res://shaders/master_world/concept_koi_pond.gdshader")
	base_mat.set_shader_parameter("pond_tex", pond_tex)
	base_mat.set_shader_parameter("layer_mode", 0)
	pond_base.material_override = base_mat

	var pond_fg := ConceptArt.card(vis, "village/koi_pond", 5.2, Vector3(0.0, 0.088, 0.0), Vector2(0.5, 0.54))
	pond_fg.name = "KoiPondSurfaceFG"
	pond_fg.rotation.x = -PI * 0.5
	pond_fg.scale.y = 1.15
	pond_fg.render_priority = 2
	var fg_mat := ShaderMaterial.new()
	fg_mat.shader = preload("res://shaders/master_world/concept_koi_pond.gdshader")
	fg_mat.set_shader_parameter("pond_tex", pond_tex)
	fg_mat.set_shader_parameter("layer_mode", 1)
	fg_mat.render_priority = 2
	pond_fg.material_override = fg_mat

	# Two smoothly curving Koi strictly centered inside the measured water interior (z in +0.16..+1.26, x in -1.02..+0.68)!
	var koi_cfgs: Array[Dictionary] = [
		{"rx": 0.50, "rz": 0.28, "speed": 0.42, "phase": 0.3, "scale": 0.80, "center": Vector3(-0.14, 0.068, 0.72)},
		{"rx": 0.42, "rz": 0.24, "speed": -0.36, "phase": 3.5, "scale": 0.72, "center": Vector3(-0.08, 0.070, 0.66)},
	]
	for ki: int in range(koi_cfgs.size()):
		var cfg: Dictionary = koi_cfgs[ki]
		var koi := ConceptArt.card(vis, "garden/koi", float(cfg["scale"]), cfg["center"] as Vector3, Vector2(0.5, 0.5))
		koi.name = "SwimmingKoi_%d" % (ki + 1)
		koi.rotation.x = -PI * 0.5
		koi.modulate = Color(0.95, 0.99, 0.98, 0.97) # Clear natural underwater visibility beneath water glaze
		koi.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		koi.render_priority = 1
		_koi_entries.append({
			"node": koi,
			"center": cfg["center"],
			"rx": float(cfg["rx"]),
			"rz": float(cfg["rz"]),
			"speed": float(cfg["speed"]),
			"phase": float(cfg["phase"]),
		})

	ConceptArt.card(vis, "village/bench", 2.35, Vector3(-3.32, 0.0, -0.19))
	ConceptArt.card(vis, "village/stone_lantern", 1.35, Vector3(-1.95, 0.0, -0.95))
	ConceptArt.blocker(vis, "KoiPondWaterCollision", Vector3(0.0, 0.4, 0.0), Vector3(3.6, 0.8, 2.2))
	_register_uv_obstacle(_land("koi").x, _land("koi").y, 2.05)

	var ip := InterestPoint3D.new()
	ip.name = "KoiPondRestPoint"
	ip.point_id = "rest_koi_bench"
	ip.point_type = InterestPoint3D.PointType.REST_POINT
	ip.capacity = 2
	ip.interaction_duration_min = 3.2
	ip.interaction_duration_max = 5.0
	ip.preferred_animation = "sit"
	ip.position = _world(_land("koi") + Vector2(-3.0, 0)) - pond.position
	pond.add_child(ip)


func _build_east_and_west_garden_benches() -> void:
	## Peaceful scenic benches on the East Bank (across Bridge_East_Wood) & West Sakura Meadow
	## so guests naturally traverse BOTH bridges in continuous village loops!
	var east_bench := Node3D.new()
	east_bench.name = "EastGardenOverlook_A2"
	east_bench.position = _world(_land("east_bench"))
	$Buildings.add_child(east_bench)
	var ev := Node3D.new()
	ev.rotation.y = PI / 4.0
	east_bench.add_child(ev)
	ConceptArt.card(ev, "village/bench", 2.2, Vector3.ZERO)
	ConceptArt.card(ev, "village/stone_lantern", 1.2, Vector3(1.5, 0.0, -0.3))
	_register_uv_obstacle(_land("east_bench").x, _land("east_bench").y, 0.9)

	var ip_e := InterestPoint3D.new()
	ip_e.name = "ScenicEastGardenIP"
	ip_e.point_id = "scenic_east_garden"
	ip_e.point_type = InterestPoint3D.PointType.SCENIC_POINT
	ip_e.capacity = 2
	ip_e.interaction_duration_min = 3.0
	ip_e.interaction_duration_max = 4.6
	ip_e.preferred_animation = "idle"
	ip_e.position = _world(_land("east_bench") + Vector2(0, 2)) - east_bench.position
	east_bench.add_child(ip_e)

	var west_bench := Node3D.new()
	west_bench.name = "WestSakuraBench_A2"
	west_bench.position = _world(_land("west_bench"))
	$Buildings.add_child(west_bench)
	var wv := Node3D.new()
	wv.rotation.y = PI / 4.0
	west_bench.add_child(wv)
	ConceptArt.card(wv, "village/bench", 2.2, Vector3.ZERO)
	_register_uv_obstacle(_land("west_bench").x, _land("west_bench").y, 0.9)

	var ip_w := InterestPoint3D.new()
	ip_w.name = "RestWestSakuraIP"
	ip_w.point_id = "rest_west_sakura"
	ip_w.point_type = InterestPoint3D.PointType.REST_POINT
	ip_w.capacity = 2
	ip_w.interaction_duration_min = 3.0
	ip_w.interaction_duration_max = 4.5
	ip_w.preferred_animation = "sit"
	ip_w.position = _world(_land("west_bench") + Vector2(0, 2)) - west_bench.position
	west_bench.add_child(ip_w)


func _build_south_entrance_and_plaza() -> void:
	var gate := Node3D.new()
	gate.name = "EntranceGate_A2"
	gate.position = _world(_land("entrance"))
	$Buildings.add_child(gate)
	_landmark_nodes["entrance"] = gate

	var vis := Node3D.new()
	vis.name = "Visuals"
	vis.rotation.y = PI / 4.0
	gate.add_child(vis)

	ConceptArt.card(vis, "building/entry_frame", 4.2, Vector3.ZERO)
	ConceptArt.cloth_or_foliage(vis, "building/noren_sakura", Vector2(0.70, 0.82), Vector3(-0.46, 2.48, 0.08), true)
	ConceptArt.cloth_or_foliage(vis, "building/noren_red", Vector2(0.70, 0.82), Vector3( 0.46, 2.48, 0.08), true)
	ConceptArt.blocker(vis, "GatePillarLeft", Vector3(-1.45, 1.2, 0.0), Vector3(0.32, 2.4, 0.32))
	ConceptArt.blocker(vis, "GatePillarRight", Vector3(1.45, 1.2, 0.0), Vector3(0.32, 2.4, 0.32))
	ConceptArt.card(vis, "garden/bamboo_fence", 2.1, Vector3(-3.85, 0.0, 0.25))
	# Keep east side of entrance completely open for the relocated South-East Departure Boulevard!
	ConceptArt.card(vis, "garden/notice_board", 1.78, Vector3(-5.5, 0.0, -1.75))
	# Separate departure court east of the entrance.
	# Wide unobstructed sandy meadow with flanking low stone lanterns & flat stepping stones — zero waterfall/rocks!
	var exit_plaza := Node3D.new()
	exit_plaza.name = "VillageExitPlaza_A2"
	exit_plaza.position = _world(_land("exit"))
	$Buildings.add_child(exit_plaza)
	_landmark_nodes["exit"] = exit_plaza
	var ev_exit := Node3D.new()
	ev_exit.rotation.y = PI / 4.0
	exit_plaza.add_child(ev_exit)
	var ex_steps := ConceptArt.card(ev_exit, "terrain/steps", 1.75, Vector3(0.0, 0.03, 0.0))
	ex_steps.rotation.x = -PI * 0.5
	ConceptArt.card(ev_exit, "village/stone_lantern", 1.15, Vector3(-2.15, 0.0, 0.25))
	ConceptArt.card(ev_exit, "village/stone_lantern", 1.15, Vector3( 2.15, 0.0, 0.25))
	ConceptArt.card(ev_exit, "garden/notice_board", 1.45, Vector3(2.85, 0.0, -0.55))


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
		var special: bool = koi == _koi_entries[0].node
		if special:
			a += 0.069*sin(_koi_time*1.45)
			rx *= 0.72
			rz *= 0.62
		var pt2 := Vector2(center.x + cos(a) * rx, center.z + sin(a) * rz + sin(a * 2.0) * (rz * 0.14))
		pt2 = _clamp_point_inside_koi_water(pt2, Vector2(center.x, center.z))
		var dx: float = -sin(a) * rx * spd
		var dz: float = (cos(a) * rz + cos(a * 2.0) * (rz * 0.28)) * spd
		koi.position = Vector3(pt2.x, center.y, pt2.y)
		var heading: float = atan2(dx, -dz)
		if special:
			_baths.koi_pose(koi,_koi_time,-heading)
			continue
		koi.rotation.y = heading + sin(_koi_time * 5.2 + ph) * 0.08


func _clamp_point_inside_koi_water(pt: Vector2, interior_center: Vector2) -> Vector2:
	if Geometry2D.is_point_in_polygon(pt, _KOI_WATER_POLY):
		return pt
	var best: Vector2 = interior_center
	var best_d: float = INF
	var n: int = _KOI_WATER_POLY.size()
	for i: int in range(n):
		var seg_pt: Vector2 = Geometry2D.get_closest_point_to_segment(pt, _KOI_WATER_POLY[i], _KOI_WATER_POLY[(i + 1) % n])
		var d: float = seg_pt.distance_squared_to(pt)
		if d < best_d:
			best_d = d
			best = seg_pt
	return best.lerp(interior_center, 0.12)


func _clear_vip_water(gid: String) -> void:
	var rec: Dictionary = _active_tub_bathers.get(gid, {})
	if rec.has("vip_water"):
		rec.vip_water.set_shader_parameter("vip_center", Vector2.ZERO)
		rec.erase("vip_water")
		if is_instance_valid(rec.animal) and rec.animal.current_state == "bath":
			rec.animal.sprite_3d.offset = rec.bath_offset
		rec.erase("bath_offset")


func _remove_tub_bather(gid: String) -> void:
	_clear_vip_water(gid)
	var bather: Dictionary = _active_tub_bathers.get(gid,{})
	if bather.get("settled",false) and bather.building_id=="main_onsen_2":
		_baths.touch(false,bather.base_pos,false)
	_active_tub_bathers.erase(gid)


func _update_tub_bather_bob() -> void:
	var cam: Camera3D = camera_rig.camera if (camera_rig != null and is_instance_valid(camera_rig)) else null
	for gid: Variant in _active_tub_bathers.keys():
		var rec: Dictionary = _active_tub_bathers[gid] as Dictionary
		if not is_instance_valid(rec.get("animal")):
			_cleanup_autonomous_visit(gid, false)
			continue
		var anim := rec.animal as HybridAnimal3D
		if anim == null:
			continue
		if bool(rec.get("settled", false)):
			var bid: String = str(rec.get("building_id", ""))
			var ph: float = float(rec.get("phase", 0.0))
			if bid in ["private_bath", "private_bath_2", "private_bath_3"]:
				# Compensate per-frame pose drift across bath F0..F3 using exact visible-water geometry + subtle bob (< 1.5% height)!
				var f_idx: int = anim.sprite_3d.frame if anim.sprite_3d != null else 0
				var fh: bool = anim.sprite_3d.flip_h if anim.sprite_3d != null else false
				var exact_bp: Vector3 = get_tub_soak_world_position(bid, anim.species_id, f_idx, fh)
				if anim.has_vip_variant() and anim.current_state == "bath":
					# VIP bath art has centered feet, no painted water ring. Compensate
					# only on the billboard for the base species' per-frame anchor.
					if not rec.has("vip_water"):
						var vis := _facility_nodes[bid].built_vis as Node3D
						var region := PrivateTubWaterGeometry.get_visible_water_region(vis, cam)
						var rim := vis.get_node("TubFrontRim") as Sprite3D
						var mat := rim.material_override as ShaderMaterial
						mat.set_shader_parameter("vip_center", region.water_center_uv)
						mat.set_shader_parameter("front_to_back_uv", region.front_to_back_uv)
						rec.vip_water = mat
						rec.bath_offset = anim.sprite_3d.offset
					var anchor := PrivateTubWaterGeometry.get_species_waterline_px(anim.species_id, f_idx)
					var dx := (anchor.x - 128.0) * (-1.0 if fh else 1.0)
					anim.sprite_3d.offset = rec.bath_offset + Vector2(dx, 190.0 - anchor.y)
				rec["base_pos"] = exact_bp
				anim.global_position = Vector3(exact_bp.x, exact_bp.y + sin(_koi_time * 1.65 + ph) * 0.012, exact_bp.z)
			else:
				var bp: Vector3 = rec.get("base_pos", anim.global_position) as Vector3
				anim.global_position.y = bp.y + sin(_koi_time * 1.65 + ph) * 0.018


func get_tub_soak_world_position(building_id: String, species_id: String, frame_idx: int = 0, flip_h: bool = false) -> Vector3:
	## Computes exact bather root world position so the guest's measured waterline contact anchor
	## projects directly onto the true visible-water centroid of the empty cedar tub (<= 5% X/Y error!).
	var finfo: Dictionary = _facility_nodes.get(building_id, {}) as Dictionary
	var vis: Node3D = finfo.get("built_vis", null) as Node3D
	var cam: Camera3D = camera_rig.camera if (camera_rig != null and is_instance_valid(camera_rig)) else null
	if vis != null and is_instance_valid(vis):
		return PrivateTubWaterGeometry.compute_bather_world_position(vis, cam, species_id, frame_idx, flip_h)
	return finfo.get("soak_pos", Vector3.ZERO) as Vector3


func _setup_waterfall_and_mill_effects() -> void:
	if river_3d == null:
		return
	var foam := _uv(_layout.river[0]) + Vector2(0, 0.62)
	var axle := $Buildings/Watermill_A1/WatermillWheelHinge as Node3D
	var wheel := Vector3(axle.global_position.x, 0.0, axle.global_position.z)
	var stream := river_3d.river_mesh_instance.material_override as ShaderMaterial
	var impact := _world(foam)
	stream.set_shader_parameter("impacts", Vector4(impact.x, impact.z, wheel.x, wheel.z))
	var plunge := river_3d.get_node_or_null("WaterfallPlungeFoam") as Node3D
	if plunge != null:
		plunge.position = _world(foam, 0.18)
	for splash_at: Vector3 in [_world(foam, 0.09), wheel + Vector3.UP * 0.08]:
		var spray := river_3d._create_rock_collision_foam(splash_at)
		spray.mesh.material.albedo_texture = ConceptArt.texture("water/falls_spray")
		spray.mesh.size = Vector2(0.95, 0.95)
		spray.mesh.material.albedo_color = Color.WHITE
		river_3d.add_child(spray)

	river_3d.add_child(_make_a2_particle_emitter(
		"WaterfallMist", "water/mist", _world(foam, 0.32),
		Vector3(0.85, 0.25, 0.65), 5, 2.6, Vector3(0.0, 0.42, 0.0), Vector3(0.03, 0.08, 0.0), Vector2(1.25, 1.25), 0.32
	))
	river_3d.add_child(_make_a2_particle_emitter(
		"WatermillPaddleFoam", "water/foam", wheel + Vector3.UP * 0.12,
		Vector3(0.45, 0.10, 0.45), 6, 1.4, Vector3(0.0, 0.22, 0.0), Vector3(-0.08, -0.05, 0.04), Vector2(0.75, 0.75), 0.45
	))


func _make_a2_steam_particles(pname: String, local_pos: Vector3, count: int, sz: float) -> CPUParticles3D:
	return _make_a2_particle_emitter(
		pname, "terrain/steam", local_pos, Vector3(0.85, 0.12, 0.55),
		count, 3.0, Vector3(0.0, 0.38, 0.0), Vector3(0.04, 0.10, 0.02), Vector2(sz, sz), 0.26
	)


func _make_a2_particle_emitter(
	pname: String, tex_key: String, pos: Vector3, extents: Vector3, count: int,
	life: float, dir: Vector3, grav: Vector3, quad_size: Vector2, alpha: float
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
# FACILITY REGISTRY & BUILDING MANAGER LIVE SYNCHRONIZATION
# ==============================================================================

func _register_all_facilities_in_registry() -> void:
	if facility_registry == null:
		return
	facility_registry.clear_all()
	if not facility_registry.facility_slot_freed.is_connected(_on_facility_slot_freed):
		facility_registry.facility_slot_freed.connect(_on_facility_slot_freed)
		facility_registry.queue_advanced.connect(_on_queue_advanced)

	# Core scene facilities (already present in concept_a_slice.tscn)
	if reception_booth != null:
		var rec_ent := _on_ground(_site("reception", "entry"))
		var rec_q := _queue("reception")
		facility_registry.register_facility({
			"instance_id": "reception", "facility_type": "reception", "world_node": reception_booth,
			"world_pos": reception_booth.global_position,
			"service_point_id": "service_reception", "entrance_pos": rec_ent,
			"exit_pos": _on_ground(_site("reception", "exit")),
			"queue_positions": rec_q,
			"service_slots": [{"pos": reception_booth.global_position + _uv_to_world(1.1, 1.68), "anim": "idle", "seat_idx": 0}],
			"service_duration": 2.4, "unlocked": true,
		})
		_facility_nodes["reception"] = {"root": reception_booth, "pos": reception_booth.global_position, "type": "reception", "tap_radius": 2.7}

	if main_onsen != null:
		var ons_ent := _on_ground(_site("main_onsen", "entry"))
		main_onsen.entry_point.global_position = ons_ent
		var ons_q := _queue("main_onsen")
		var ons_slots: Array[Dictionary] = []
		for i in 4: # Four concurrent admissions, eight physical bath seats.
			ons_slots.append({"pos": ons_ent + _uv_to_world(0, (i - 1.5) * 0.68), "anim": "bath", "seat_idx": i})
		facility_registry.register_facility({
			"instance_id": "main_onsen", "facility_type": "public_onsen", "world_node": main_onsen,
			"world_pos": main_onsen.global_position,
			"service_point_id": "service_main_onsen", "entrance_pos": ons_ent, "exit_pos": _on_ground(_site("main_onsen", "exit")),
			"queue_positions": ons_q, "service_slots": ons_slots,
			"service_duration": 5.2, "unlocked": true, "staff_available": true,
		})
		_facility_nodes["main_onsen"] = {"root": main_onsen, "pos": main_onsen.global_position, "type": "public_onsen", "tap_radius": 3.4}

	if ramen_kitchen != null:
		var r_slots: Array[Dictionary] = []
		for si: int in range(ramen_kitchen.seat_points.size()):
			var sp: InterestPoint3D = ramen_kitchen.seat_points[si]
			if sp != null:
				r_slots.append({"pos": sp.global_position, "anim": "idle", "seat_idx": si})
		var r_ent := _on_ground(_site("food_stall", "entry"))
		var r_q := _queue("food_stall")
		facility_registry.register_facility({
			"instance_id": "food_stall", "facility_type": "ramen", "world_node": ramen_kitchen,
			"world_pos": ramen_kitchen.global_position,
			"service_point_id": "service_food_stall", "entrance_pos": r_ent, "exit_pos": _on_ground(_site("food_stall", "exit")),
			"queue_positions": r_q, "service_slots": r_slots,
			"service_duration": 5.0, "unlocked": true,
		})
		_facility_nodes["food_stall"] = {"root": ramen_kitchen, "pos": ramen_kitchen.global_position, "type": "ramen", "tap_radius": 3.2}

	if tea_pavilion != null:
		var t_slots: Array[Dictionary] = []
		for si: int in range(tea_pavilion.seat_points.size()):
			var sp: InterestPoint3D = tea_pavilion.seat_points[si]
			if sp != null:
				t_slots.append({"pos": sp.global_position, "anim": "idle", "seat_idx": si})
		var t_ent := _on_ground(_site("tea_house", "entry"))
		var t_q := _queue("tea_house")
		facility_registry.register_facility({
			"instance_id": "tea_house", "facility_type": "tea", "world_node": tea_pavilion,
			"world_pos": tea_pavilion.global_position,
			"service_point_id": "service_tea_house", "entrance_pos": t_ent, "exit_pos": _on_ground(_site("tea_house", "exit")),
			"queue_positions": t_q, "service_slots": t_slots,
			"service_duration": 4.8, "unlocked": true,
		})
		_facility_nodes["tea_house"] = {"root": tea_pavilion, "pos": tea_pavilion.global_position, "type": "tea", "tap_radius": 3.2}

	# All built & expansion facilities (private_bath 1-3, souvenir_shop 1-2, guest_house 1-2, massage 1-2, etc.)
	for bid: String in _facility_nodes.keys():
		if bid in ["reception", "main_onsen", "food_stall", "tea_house"]:
			continue
		var info: Dictionary = _facility_nodes[bid]
		var ent: Vector3 = info.get("entrance_pos", Vector3.ZERO) as Vector3
		var ftype: String = str(info.get("type", "service"))
		var unlocked_now: bool = _is_building_active_in_manager(bid, info.get("plot_vis", null) == null)
		var anim_s: String = "bath" if ftype in ["private_bath", "public_onsen"] else "idle"
		var slots: Array[Dictionary] = [{"pos": ent, "anim": anim_s, "seat_idx": 0}]
		if ftype == "reception":
			slots[0].pos = _on_ground(_site(bid) + Vector2(1.1, 1.68))
		elif ftype != "private_bath":
			slots = [
				{"pos": ent + _uv_to_world(-0.65, 0.0, 0.0), "anim": anim_s, "seat_idx": 0},
				{"pos": ent + _uv_to_world( 0.65, 0.0, 0.0), "anim": anim_s, "seat_idx": 1},
			]
		var q_slots := _queue(bid)
		var dur: float = 4.4 if ftype in ["private_bath", "public_onsen", "massage", "inn"] else 3.4
		facility_registry.register_facility({
			"instance_id": bid, "facility_type": ftype, "world_node": info.get("root", null),
			"world_pos": info.get("pos", ent),
			"service_point_id": "service_" + bid, "entrance_pos": ent,
			"exit_pos": _on_ground(_site(bid, "exit")),
			"queue_positions": q_slots, "service_slots": slots,
			"service_duration": dur, "unlocked": unlocked_now, "operational": unlocked_now,
			"staff_available": true,
		})


func _on_queue_advanced(id: String, gid: String) -> void:
	var plan: Dictionary = _guest_active_plan.get(gid, {})
	var booking := facility_registry.get_guest_booking(gid)
	if plan.get("building_id") != id or booking.get("mode") != "QUEUE":
		return
	plan.slot_index = booking.slot_idx
	plan.target_pos = booking.target_pos
	var ctrl := guest_spawner.active_controllers.get(gid) as AnimalBehaviorController3D
	if is_instance_valid(ctrl) and not plan.has("joining"):
		ctrl.command_go_to_world_position(plan.target_pos, "fac_" + id)


func _on_facility_slot_freed(instance_id: String, promoted_guest_id: String) -> void:
	if not _guest_active_plan.has(promoted_guest_id):
		return
	var plan: Dictionary = _guest_active_plan[promoted_guest_id]
	if str(plan.get("building_id", "")) != instance_id:
		return
	var booking: Dictionary = facility_registry.get_guest_booking(promoted_guest_id)
	if booking.is_empty() or str(booking.get("mode", "")) != "SERVICE":
		return
	plan.erase("joining")
	plan["slot_type"] = "service"
	plan["slot_index"] = int(booking.get("slot_idx", 0))
	plan["target_pos"] = booking.get("target_pos", plan["target_pos"])
	_guest_active_plan[promoted_guest_id] = plan
	var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers.get(promoted_guest_id, null) as AnimalBehaviorController3D
	if ctrl != null and is_instance_valid(ctrl) and not bool(plan.get("started_service", false)):
		ctrl.command_go_to_world_position(plan["target_pos"] as Vector3, "fac_" + instance_id)


func _connect_building_manager_signals() -> void:
	if get_tree() == null:
		return
	var bm: Node = get_tree().get_root().get_node_or_null("BuildingManager")
	if bm == null:
		return
	if bm.has_signal("building_constructed") and not bm.building_constructed.is_connected(_on_building_constructed):
		bm.building_constructed.connect(_on_building_constructed)
	if bm.has_signal("building_state_changed") and not bm.building_state_changed.is_connected(_on_building_state_changed):
		bm.building_state_changed.connect(_on_building_state_changed)
	if bm.has_signal("building_upgraded") and not bm.building_upgraded.is_connected(_on_building_upgraded_demand):
		bm.building_upgraded.connect(_on_building_upgraded_demand)
	if guest_spawner != null:
		guest_spawner.dynamic_demand_enabled = true
		_sync_progression_guest_demand()


func _on_building_upgraded_demand(_building_id: String, _new_level: int, _milestone: int) -> void:
	_sync_progression_guest_demand()


func _sync_progression_guest_demand() -> void:
	## Progression-aware scalable guest demand & turnover sync.
	if guest_spawner == null or not guest_spawner.dynamic_demand_enabled or get_tree() == null:
		return
	var bm: Node = get_tree().get_root().get_node_or_null("BuildingManager")
	var unlocked_cnt: int = 8
	var total_lvls: int = 8
	var total_cap: int = 16
	if bm != null and bm.has_method("get_all_buildings"):
		unlocked_cnt = 0
		total_lvls = 0
		total_cap = 0
		for bd: BuildingData in bm.call("get_all_buildings"):
			if bd.is_unlocked_and_active() and bd.base_income_per_sec > 0.0:
				unlocked_cnt += 1
				total_lvls += maxi(1, bd.current_level)
				total_cap += maxi(1, bd.get_effective_capacity())
	var occ_ratio: float = 0.0
	var q_pressure: float = 0.0
	var staff_ratio: float = 1.0
	if facility_registry != null:
		var tot_s_cap: int = 0
		var tot_s_occ: int = 0
		var tot_q_cap: int = 0
		var tot_q_occ: int = 0
		var staffed_n: int = 0
		var open_n: int = 0
		for iid: String in facility_registry.get_all_facility_ids():
			var f: Dictionary = facility_registry.get_facility(iid)
			if not bool(f.get("unlocked", false)) or not bool(f.get("operational", false)):
				continue
			open_n += 1
			if bool(f.get("staff_available", true)):
				staffed_n += 1
			tot_s_cap += int(f.get("capacity", 1))
			tot_s_occ += int(f.get("occupancy", 0))
			tot_q_cap += int(f.get("queue_capacity", 0))
			tot_q_occ += int(f.get("queue_occupancy", 0))
		occ_ratio = float(tot_s_occ) / float(maxi(1, tot_s_cap))
		q_pressure = float(tot_q_occ) / float(maxi(1, tot_q_cap))
		staff_ratio = float(staffed_n) / float(maxi(1, open_n))
	var empty_n: int = 0
	if facility_registry != null:
		for iid_e: String in facility_registry.get_all_facility_ids():
			if facility_registry.is_facility_operational(iid_e):
				var o_e: Dictionary = facility_registry.get_occupancy_info(iid_e)
				if int(o_e.get("occupied", 0)) + int(o_e.get("reserved", 0)) == 0:
					empty_n += 1
	_crowd.open_count = unlocked_cnt
	guest_spawner.apply_progression_demand(unlocked_cnt, total_cap, total_lvls, occ_ratio, q_pressure, staff_ratio, empty_n)


func _on_building_constructed(building_id: String) -> void:
	_sync_facility_visual_and_registry(building_id, true)


func _on_building_state_changed(building_id: String, new_state: String) -> void:
	_sync_facility_visual_and_registry(building_id, new_state in ["ACTIVE", "UPGRADING"])


func _sync_facility_visual_and_registry(building_id: String, is_active: bool) -> void:
	## Complete 10-step newly-unlocked facility activation lifecycle:
	## activates visuals + staff actor, registers operational & staff state, rebakes NavMesh, refreshes UI.
	if _facility_nodes.has(building_id):
		var info: Dictionary = _facility_nodes[building_id]
		var built_vis: Node3D = info.get("built_vis", null) as Node3D
		var plot_vis: Node3D = info.get("plot_vis", null) as Node3D
		var changed := (built_vis != null and built_vis.visible != is_active) or (plot_vis != null and plot_vis.visible == is_active)
		if built_vis != null:
			built_vis.visible = is_active
			if is_active and built_vis is ReceptionBooth3D:
				var clerk_sp: Node = built_vis.get_node_or_null("LayeredVisuals/Clerk")
				if clerk_sp is CanvasItem or clerk_sp is Node3D:
					(clerk_sp as Node3D).visible = true
		if plot_vis != null:
			plot_vis.visible = not is_active
		if changed:
			_wildlife.sample_timer = 0.0
			_refresh_light_mask()
		if plot_vis != null and changed:
			_queue_nav_rebake()
	if facility_registry != null:
		facility_registry.set_facility_unlocked(building_id, is_active)
		facility_registry.set_facility_staff_available(building_id, is_active)
		facility_registry.set_facility_reachable(building_id, true)
	if yumori_ui != null and yumori_ui.has_method("schedule_refresh"):
		yumori_ui.call("schedule_refresh")
	_sync_progression_guest_demand()


# ==============================================================================
# PRODUCTION INTEGRATIONS: SPATIAL AUDIO, TUTORIAL, WIND
# ==============================================================================

func _setup_production_integrations() -> void:
	_landmark_nodes["reception"] = reception_booth
	_landmark_nodes["main_onsen"] = main_onsen
	_landmark_nodes["food_stall"] = ramen_kitchen
	_landmark_nodes["tea_house"] = tea_pavilion

	var econ: Node = get_tree().get_root().get_node_or_null("EconomyManager")
	if econ != null:
		econ.set("idle_production_enabled", true)

	spatial_audio = WorldSpatialAudio3D.new()
	spatial_audio.name = "WorldSpatialAudio3D"
	add_child(spatial_audio)
	spatial_audio.setup(self)
	var brooks := preload("res://scripts/a2/rim_spring_audio.gd").new()
	brooks.name = "RimSpringAudio"
	spatial_audio.add_child(brooks)
	brooks.setup(camera_rig,$Vegetation,_rim.springs.values())

	if camera_rig != null and not camera_rig.camera_interacted.is_connected(_on_camera_interacted):
		camera_rig.camera_interacted.connect(_on_camera_interacted)
	var tut: Node = get_tree().get_root().get_node_or_null("TutorialManager")
	if tut != null and tut.has_signal("tutorial_focus_requested") and not tut.tutorial_focus_requested.is_connected(_on_tutorial_focus_requested):
		tut.tutorial_focus_requested.connect(_on_tutorial_focus_requested)


func _on_camera_interacted(kind: String) -> void:
	var tut: Node = get_tree().get_root().get_node_or_null("TutorialManager")
	if tut == null or not tut.has_method("notify_event"):
		return
	if kind == "zoom":
		tut.call("notify_event", "camera_zoomed")
	elif kind == "pan":
		tut.call("notify_event", "camera_moved")


func _on_tutorial_focus_requested(target_key: String, instant: bool = false) -> void:
	if camera_rig == null:
		return
	var node: Node3D = _landmark_nodes.get(target_key, null) as Node3D
	if node != null and is_instance_valid(node):
		camera_rig.focus_world_position(_visible_focus(node.global_position), instant)


# ==============================================================================
# COHERENT MULTI-FACILITY GUEST LIFECYCLE (ZERO WALK-IN-PLACE, ZERO MID-MAP DESPAWN)
# ==============================================================================

func _wire_autonomous_guest_journey() -> void:
	if not guest_spawner.guest_spawned.is_connected(_on_autonomous_guest_spawned):
		guest_spawner.guest_spawned.connect(_on_autonomous_guest_spawned)
	if not guest_spawner.guest_left.is_connected(_on_autonomous_guest_left):
		guest_spawner.guest_left.connect(_on_autonomous_guest_left)

	var idx: int = 0
	var initial_stages: Array[int] = [0, 1, 1, 1, 2, 2, 3]
	for gid: String in guest_spawner.active_controllers.keys():
		var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers[gid] as AnimalBehaviorController3D
		if ctrl != null and is_instance_valid(ctrl):
			var animal: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D
			if animal != null:
				_record_species_visit(animal.species_id)
			_hook_autonomous_controller(ctrl)
			_guest_stage[gid] = initial_stages[idx % initial_stages.size()]
			_guest_visited_types[gid] = []
			_guest_visited_instances[gid] = []
			_guest_failed_instances[gid] = []
			_plan_autonomous_step(gid, ctrl)
		idx += 1
	_sync_guest_count_stat()


func _on_autonomous_guest_spawned(guest_id: String, species_id: String) -> void:
	_record_species_visit(species_id)
	_sync_guest_count_stat()
	var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers.get(guest_id, null) as AnimalBehaviorController3D
	if ctrl != null and is_instance_valid(ctrl):
		_hook_autonomous_controller(ctrl)
		_guest_stage[guest_id] = 0
		_guest_visited_types[guest_id] = []
		_guest_visited_instances[guest_id] = []
		_guest_failed_instances[guest_id] = []
		# D1: Plan full multi-stop itinerary immediately at spawn with soft reservations (no hard seat lock!)
		var animal_s: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D
		if facility_registry != null and animal_s != null:
			facility_registry.plan_guest_itinerary(guest_id, animal_s.global_position, species_id, 1.05)
			if guest_spawner.natural_arrival and guest_spawner.concept_art and yumori_ui != null and not yumori_ui.get("demo"):
				var entry: Dictionary = _vip.consider(guest_id, species_id, facility_registry)
				if not entry.is_empty():
					_mark_vip(guest_id, animal_s, entry)
					yumori_ui.call("show_vip_arrival", entry, guest_id)
		if guest_spawner.natural_arrival and animal_s != _vip_animal:
			_crowd.invite(animal_s)
		_plan_autonomous_step(guest_id, ctrl)


func _mark_vip(gid: String, animal: HybridAnimal3D, entry: Dictionary) -> void:
	_vip_animal = animal
	animal.apply_vip_variant(entry.id)
	_vip.live_cleared.connect(_clear_vip_visuals, CONNECT_ONE_SHOT)
	animal.tree_exiting.connect(_release_vip.bind(gid), CONNECT_ONE_SHOT)
	_vip_marker = TextureRect.new()
	_vip_marker.name = "VIPCharm"
	_vip_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vip_marker.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vip_marker.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_vip_marker.size = Vector2(42, 42)
	_vip_marker.texture = load(entry.charm)
	_ensure_reward_overlay_layer().add_child(_vip_marker)
	_position_vip_marker()


func _visible_focus(point: Vector3) -> Vector3:
	if not is_instance_valid(yumori_ui):
		return point
	var metrics: Dictionary = yumori_ui.get_layout_metrics()
	var area: Rect2 = metrics.usable_rect_vp
	for key in ["top_rect_vp", "bottom_rect_vp", "tutorial_rect_vp", "facility_card_rect_vp", "right_rect_vp", "quick_rect_vp", "modal_panel_rect_vp"]:
		var block := area.intersection(metrics[key])
		if not block.has_area():
			continue
		var best := Rect2()
		for candidate: Rect2 in [
			Rect2(area.position, Vector2(area.size.x, block.position.y - area.position.y)),
			Rect2(Vector2(area.position.x, block.end.y), Vector2(area.size.x, area.end.y - block.end.y)),
			Rect2(area.position, Vector2(block.position.x - area.position.x, area.size.y)),
			Rect2(Vector2(block.end.x, area.position.y), Vector2(area.end.x - block.end.x, area.size.y))]:
			if candidate.get_area() > best.get_area():
				best = candidate
		if best.has_area():
			area = best
	var center := get_viewport().get_visible_rect().get_center()
	return point + camera_rig.screen_to_ground_xz(center, 0.0) - camera_rig.screen_to_ground_xz(area.get_center(), 0.0)


func focus_vip(gid: String) -> bool:
	if _vip == null or gid != _vip.guest_id or not is_instance_valid(_vip_animal) \
			or not _vip_animal.is_inside_tree() or _vip_animal.is_queued_for_deletion() \
			or not is_instance_valid(camera_rig):
		return false
	camera_rig.focus_world_position(_visible_focus(_vip_animal.global_position), false, 0.65)
	return true


func _hits_vip(screen: Vector2) -> bool:
	if not is_instance_valid(_vip_marker) or not _vip_marker.visible or not is_instance_valid(_vip_animal):
		return false
	if _vip_marker.get_rect().has_point(screen):
		return true
	var cam := camera_rig.camera
	if not _vip_animal.hits_visible_pixel(cam, screen):
		return false
	# An overlapping guest closer to the camera keeps the original tap path.
	var depth := cam.global_basis.z.dot(_vip_animal.sprite_3d.global_position)
	for other: HybridAnimal3D in guest_spawner.active_animals:
		if is_instance_valid(other) and other != _vip_animal and cam.global_basis.z.dot(other.sprite_3d.global_position) > depth:
			if other.hits_visible_pixel(cam, screen):
				return false
	return true


func _sync_vip_status() -> void:
	var status := ""
	if not _vip.served_this_visit and _guest_active_plan.has(_vip.guest_id):
		var plan: Dictionary = _guest_active_plan[_vip.guest_id]
		if plan.facility_type != "reception":
			status = "Đang trải nghiệm" if plan.started_service else "Đang tìm dịch vụ"
	if _vip.service_status != status:
		_vip.service_status = status
		if yumori_ui.page == 3:
			yumori_ui.call("schedule_refresh", true)


func _position_vip_marker() -> void:
	if not is_instance_valid(_vip_marker) or not is_instance_valid(_vip_animal):
		return
	var sprite := _vip_animal.sprite_3d
	var cam := camera_rig.camera
	_vip_marker.visible = sprite.is_visible_in_tree() and not cam.is_position_behind(sprite.global_position)
	if _vip_marker.visible:
		var frame := sprite.sprite_frames.get_frame_texture(sprite.animation, 0)
		var height := (frame.get_height() + sprite.offset.y - _vip_animal.get_charm_top_padding()) * sprite.pixel_size
		var top := sprite.global_position + Vector3.UP * height
		_vip_marker.position = cam.unproject_position(top) - Vector2(21, 45)


func _hide_vip_marker(gid: String) -> void:
	if _vip != null and gid == _vip.guest_id and is_instance_valid(_vip_marker):
		_vip_marker.queue_free()
		_vip_marker = null


func _release_vip(gid: String) -> void:
	if _vip == null or gid != _vip.guest_id:
		return
	_vip.leave(gid)


func _clear_vip_visuals() -> void:
	# Loading a save clears live identity even if the old world still exists.
	if is_instance_valid(camera_rig):
		camera_rig.cancel_timed_focus()
	if is_instance_valid(yumori_ui):
		yumori_ui.call("dismiss_vip_arrival")
		if yumori_ui.page == 3:
			yumori_ui.call("schedule_refresh", true)
	_hide_vip_marker(_vip.guest_id)
	_clear_vip_water(_vip.guest_id)
	if is_instance_valid(_vip_animal):
		var release := _release_vip.bind(_vip.guest_id)
		if _vip_animal.tree_exiting.is_connected(release):
			_vip_animal.tree_exiting.disconnect(release)
		_vip_animal.clear_vip_variant()
	_vip_animal = null


func _on_autonomous_guest_left(guest_id: String) -> void:
	garden.visits.cancel(guest_id)
	_garden_fallback.erase(guest_id)
	_moments.forget("guest/"+guest_id)
	_release_vip(guest_id)
	_cleanup_autonomous_visit(guest_id, false)
	if facility_registry != null:
		facility_registry.clear_guest_itinerary(guest_id)
	_guest_stage.erase(guest_id)
	_guest_visited_types.erase(guest_id)
	_guest_visited_instances.erase(guest_id)
	_guest_failed_instances.erase(guest_id)
	_sync_guest_count_stat()


func _hook_autonomous_controller(ctrl: AnimalBehaviorController3D) -> void:
	_moments.hook(ctrl)
	ctrl.allow_long_routes = true
	ctrl.journey_planner = Callable(self, "_plan_autonomous_step")
	if not ctrl.destination_commanded.is_connected(_on_destination_commanded):
		ctrl.destination_commanded.connect(_on_destination_commanded)
	if not ctrl.behavior_state_changed.is_connected(_on_autonomous_state_changed):
		ctrl.behavior_state_changed.connect(_on_autonomous_state_changed)
	if not ctrl.service_interaction_completed.is_connected(_on_autonomous_interaction_completed):
		ctrl.service_interaction_completed.connect(_on_autonomous_interaction_completed)
	if not ctrl.world_destination_arrived.is_connected(_on_guest_world_destination_arrived):
		ctrl.world_destination_arrived.connect(_on_guest_world_destination_arrived)
	if not ctrl.stuck_recovered.is_connected(_on_guest_stuck_recovered):
		ctrl.stuck_recovered.connect(_on_guest_stuck_recovered)


func _on_destination_commanded(guest_id: String, destination_tag: String) -> void:
	garden.visits.commanded(guest_id,destination_tag)
	# A new explicit destination supersedes a pending queue promotion, active visit, or post-ticket one-shot.
	var plan: Dictionary = _guest_active_plan.get(guest_id, {})
	if not plan.is_empty():
		if destination_tag != "fac_" + str(plan.get("building_id", "")):
			_cleanup_autonomous_visit(guest_id, false)
	else:
		_cancel_post_service_handover(guest_id)


func _cancel_post_service_handover(guest_id: String) -> void:
	if _active_handover_tickets.has(guest_id):
		var h: Dictionary = _active_handover_tickets[guest_id] as Dictionary
		_active_handover_tickets.erase(guest_id)
		var rb: Variant = h.get("booth", null)
		if rb != null and is_instance_valid(rb) and (rb as ReceptionBooth3D).current_visit_id == str(h.get("visit_id", "")):
			(rb as ReceptionBooth3D).hide_counter_ticket()
	if is_instance_valid(guest_spawner):
		var ctrl_h: Variant = guest_spawner.active_controllers.get(guest_id, null)
		if ctrl_h != null and is_instance_valid(ctrl_h):
			var anim_h: HybridAnimal3D = (ctrl_h as AnimalBehaviorController3D).get_parent() as HybridAnimal3D
			if anim_h != null and is_instance_valid(anim_h):
				anim_h.cancel_one_shot()


func _plan_autonomous_step(guest_id: String, ctrl: AnimalBehaviorController3D) -> bool:
	if ctrl == null or not is_instance_valid(ctrl) or facility_registry == null:
		return false
	var animal: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D
	if animal == null or not is_instance_valid(animal):
		return false

	# Ensure any previous reservation is cleanly released before planning the next activity
	if _guest_active_plan.has(guest_id):
		_cleanup_autonomous_visit(guest_id, false)

	var stage: int = int(_guest_stage.get(guest_id, 0))
	var visited: Array = _guest_visited_types.get(guest_id, [])

	match stage:
		0: # CHECK_IN at any unlocked Reception desk
			if _reserve_and_dispatch_facility(guest_id, ctrl, animal, ["reception"], []):
				return true
			_guest_stage[guest_id] = 1
			return _plan_autonomous_step(guest_id, ctrl)
		1, 2: # SELECT_ACTIVITY across ALL unlocked service types (balanced utilization!)
			var candidate_types: Array[String] = [
				"private_bath", "public_onsen", "ramen", "tea", "souvenir", "inn", "massage",
			]
			if _reserve_and_dispatch_facility(guest_id, ctrl, animal, candidate_types, visited):
				return true
			# Fallback allowing repeats if all unvisited types are full
			if _reserve_and_dispatch_facility(guest_id, ctrl, animal, candidate_types, []):
				return true
			_guest_stage[guest_id] = 3
			return _plan_autonomous_step(guest_id, ctrl)
		3: # REST_OR_EXPLORE scenic spots (including across BOTH bridges!)
			if not _garden_fallback.erase(guest_id) and garden.visits.try_visit(guest_id,ctrl):
				return true
			var scenic_pool: Array[String] = [
				"scenic_east_garden", "rest_koi_bench", "scenic_fox_shrine",
				"rest_west_sakura", "scenic_waterfall", "wander_a1_west", "wander_a1_east",
			]
			scenic_pool.shuffle()
			for pid: String in scenic_pool:
				if ctrl.command_go_to_point(pid):
					return true
			_guest_stage[guest_id] = 4
			return _plan_autonomous_step(guest_id, ctrl)
		_: # EXIT_VILLAGE cleanly through South Entrance Gate
			ctrl.command_leave()
			return true


func _reserve_and_dispatch_facility(
	guest_id: String,
	ctrl: AnimalBehaviorController3D,
	animal: HybridAnimal3D,
	allowed_types: Array[String],
	excluded_types: Array
) -> bool:
	var ex_typed: Array[String] = []
	for t: Variant in excluded_types:
		ex_typed.append(str(t))
	var recent_inst: Array[String] = []
	for ri: Variant in _guest_visited_instances.get(guest_id, []):
		recent_inst.append(str(ri))
	var failed_inst: Array[String] = []
	for fi: Variant in _guest_failed_instances.get(guest_id, []):
		failed_inst.append(str(fi))
	var nav_map: RID = get_world_3d().navigation_map if is_inside_tree() else RID()
	var stage_i: int = int(_guest_stage.get(guest_id, 0))
	var res: Dictionary = facility_registry.dispatch_next_for_guest(
		guest_id, animal.global_position, allowed_types, ex_typed, recent_inst,
		animal.species_id, failed_inst, 1.05, [], stage_i, nav_map
	)
	if not bool(res.get("ok", false)):
		return false

	var bid: String = str(res.get("instance_id", ""))
	var target_pos: Vector3 = res.get("target_pos", res.get("entrance_pos", Vector3.ZERO)) as Vector3
	var slot_type: String = "queue" if str(res.get("mode", "SERVICE")) == "QUEUE" else "service"
	visit_sequence += 1
	var vid: String = "%s#v%d" % [guest_id, visit_sequence]

	_guest_active_plan[guest_id] = {
		"building_id": bid,
		"facility_type": str(res.get("facility_type", "")),
		"service_id": str(res.get("service_point_id", "service_" + bid)),
		"slot_type": slot_type,
		"slot_index": int(res.get("slot_idx", 0)),
		"target_pos": target_pos,
		"visit_id": vid,
		"started_service": false,
		"station": null,
	}

	if slot_type == "queue":
		var tail := _queue(bid).back() as Vector3
		if tail.distance_to(target_pos) > 0.1:
			_guest_active_plan[guest_id]["joining"] = true
			target_pos = tail
	if ctrl.command_go_to_world_position(target_pos, "fac_" + bid):
		return true

	# Destination unreachable right now -> record nav failure & release reservation cleanly
	facility_registry.record_nav_failure(bid)
	facility_registry.release_guest(guest_id)
	_guest_active_plan.erase(guest_id)
	return false


func _on_guest_world_destination_arrived(guest_id: String, label: String) -> void:
	if label.begins_with("garden_"):
		garden.visits.arrived(guest_id,label)
		return
	if not _guest_active_plan.has(guest_id):
		var exiting := guest_spawner.active_controllers.get(guest_id) as AnimalBehaviorController3D
		if label.begins_with("exit_") and is_instance_valid(exiting):
			_plan_autonomous_step(guest_id, exiting)
		return
	var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers.get(guest_id, null) as AnimalBehaviorController3D
	if ctrl == null or not is_instance_valid(ctrl):
		return
	var animal: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D
	if animal == null or not is_instance_valid(animal):
		return

	var plan: Dictionary = _guest_active_plan[guest_id]
	var slot_type: String = str(plan.get("slot_type", "service"))
	if slot_type == "queue":
		if plan.erase("joining") and ctrl.command_go_to_world_position(plan.target_pos, "fac_" + str(plan.building_id)):
			return
		# Check if already promoted while walking to queue
		var booking: Dictionary = facility_registry.get_guest_booking(guest_id)
		if str(booking.get("mode", "")) == "SERVICE":
			plan["slot_type"] = "service"
			plan["slot_index"] = int(booking.get("slot_idx", 0))
			plan["target_pos"] = booking.get("target_pos", plan["target_pos"])
			_guest_active_plan[guest_id] = plan
			if ctrl.command_go_to_world_position(plan["target_pos"] as Vector3, "fac_" + str(plan.get("building_id", ""))):
				return
		# Wait calmly seated (sit if available, else idle — NEVER walk in place!) until slot frees
		var wait_anim: String = "sit" if (animal.sprite_3d != null and animal.sprite_3d.sprite_frames != null and animal.sprite_3d.sprite_frames.has_animation(&"sit")) else "idle"
		ctrl.command_wait_in_place(2.0, wait_anim)
		return

	# Walk the last few steps inside the carve before starting the existing service clock.
	if plan.started_service:
		return
	var room := _facility_nodes[plan.building_id].get("built_vis") as Node3D
	if room != null:
		var mark := room.get_node_or_null("CounterSpot_%d" % plan.slot_index) as Node3D
		if mark != null:
			plan.return_pos = animal.global_position
			var target := mark.global_position
			target.y = _ground.world_height(target)
			ctrl.command_step_to_world_position(target, _at_counter.bind(guest_id, plan.visit_id))
			return
	_begin_facility_service(guest_id, ctrl, animal, plan)


func _at_counter(gid: String, visit: String) -> void:
	var plan: Dictionary = _guest_active_plan.get(gid, {})
	var ctrl := guest_spawner.active_controllers.get(gid) as AnimalBehaviorController3D
	if not is_instance_valid(ctrl) or plan.get("visit_id") != visit or plan.started_service:
		return
	_begin_facility_service(gid, ctrl, ctrl.get_parent() as HybridAnimal3D, plan)


func _on_staff_guest_exit(guest_id: String) -> void:
	if is_queued_for_deletion() or not is_inside_tree():
		return
	if _guest_active_plan.has(guest_id) and is_instance_valid(facility_registry):
		_cleanup_autonomous_visit(guest_id, false)


func _resume_check_in(guest_id: String, visit_id: String) -> void:
	var pending: Dictionary = _guest_active_plan.get(guest_id, {})
	if pending.get("visit_id") == visit_id and not pending.get("started_service", false):
		pending.erase("waiting_for_clerk")
		_on_guest_world_destination_arrived(guest_id, "")


func _begin_facility_service(
	guest_id: String,
	ctrl: AnimalBehaviorController3D,
	animal: HybridAnimal3D,
	plan: Dictionary
) -> void:
	var bid: String = str(plan.get("building_id", ""))
	var ftype: String = str(plan.get("facility_type", ""))
	var vid: String = str(plan.get("visit_id", ""))
	var rec: Dictionary = facility_registry.get_facility(bid)
	var dur: float = float(rec.get("service_duration", 4.0))

	if bid in DINING_BRANCHES or ftype in ["reception", "public_onsen", "private_bath"]:
		var release := _on_staff_guest_exit.bind(guest_id)
		if not animal.tree_exiting.is_connected(release):
			animal.tree_exiting.connect(release, CONNECT_ONE_SHOT)
	# A promoted visitor can reach the counter during the preceding bow.
	# Wait for this clerk instead of falling through to a generic paid timer.
	var desk := reception_booth if bid == "reception" else _reception_2
	if ftype == "reception" and desk != null and desk.busy:
		if not plan.get("waiting_for_clerk", false):
			plan["waiting_for_clerk"] = true
			ctrl.command_wait_in_place(3.0, "idle")
			desk.ready_for_next_guest.connect(_resume_check_in.bind(guest_id, vid), CONNECT_ONE_SHOT)
		return
	facility_registry.occupy_reserved_slot(bid, guest_id)
	facility_registry.report_service_started(bid, guest_id, dur)
	plan["started_service"] = true
	var counter := _facility_nodes.get(bid,{}).get("built_vis") as Node3D

	# 1. Reception #1 or Reception #2 (both have real animated bowing Otter clerk!)
	if (bid == "reception" or bid == "reception_2") and desk != null:
		if desk.start_serving(vid):
			_visit_to_guest[vid] = guest_id
			plan["station"] = desk
			plan["return_pos"] = animal.global_position
			_guest_active_plan[guest_id] = plan
			var mark := desk.global_position + _uv_to_world(1.10, 1.02)
			desk.align_handover(animal, mark)
			ctrl.command_interact_in_place(2.8, "idle")
			var anim_id_r: int = animal.get_instance_id()
			var desk_id_r: int = desk.get_instance_id()
			# Guest genuinely walks with footsteps right up to the counter mark during clerk's 0.85s welcome bow!
			ctrl.command_step_to_world_position(mark, func() -> void:
				var a_obj: Object = instance_from_id(anim_id_r)
				var d_obj: Object = instance_from_id(desk_id_r)
				if a_obj != null and is_instance_valid(a_obj) and d_obj != null and is_instance_valid(d_obj):
					(d_obj as ReceptionBooth3D).align_handover(a_obj as HybridAnimal3D, (a_obj as HybridAnimal3D).global_position)
			, 1.15)
		return

	# 2. Main Onsen #1 (animated soaking seats in main pool)
	if bid == "main_onsen" and main_onsen != null and main_onsen.has_free_seat(guest_id):
		ctrl.command_interact_in_place(dur, "idle")
		if main_onsen.enter_bath(guest_id, animal):
			plan["station"] = main_onsen
			_guest_active_plan[guest_id] = plan
			return

	# 3. Walkable Ramen Kitchen #1 (Cat chef prepares & serves bowl)
	if bid == "food_stall" and ramen_kitchen != null and ramen_kitchen.has_free_seat():
		ctrl.stop_lifecycle()
		if ramen_kitchen.place_order(vid, animal):
			_visit_to_guest[vid] = guest_id
			plan["station"] = ramen_kitchen
			_guest_active_plan[guest_id] = plan
			return
		ctrl.start_lifecycle(AnimalStateMachine3D.State.IDLE)

	# 4. Walkable Tea Pavilion #1 (Bear server pours & carries tea tray)
	if bid == "tea_house" and tea_pavilion != null and tea_pavilion.has_free_seat():
		ctrl.stop_lifecycle()
		if tea_pavilion.place_tea_order(vid, animal):
			_visit_to_guest[vid] = guest_id
			plan["station"] = tea_pavilion
			_guest_active_plan[guest_id] = plan
			return
		ctrl.start_lifecycle(AnimalStateMachine3D.State.IDLE)

	# 5. Private Bamboo Baths (1, 2, 3) & Secondary Onsen #2 — genuine step-in + vertical soak (ZERO horizontal glide!)
	if ftype == "private_bath" or bid == "main_onsen_2":
		var soak_pos: Vector3 = get_tub_soak_world_position(bid, animal.species_id) if ftype == "private_bath" else (_facility_nodes.get(bid, {}).get("soak_pos", Vector3.ZERO) as Vector3)
		if bid == "main_onsen_2":
			var side := -0.75 if int(plan.get("slot_index", 0)) == 0 else 0.75
			soak_pos += _uv_to_world(side, 0.0)
		if soak_pos != Vector3.ZERO:
			bath_attendants[bid].welcome(guest_id, animal)
			plan["return_pos"] = animal.global_position
			plan["soak_pos"] = soak_pos
			var vis_b: Node3D = _facility_nodes.get(bid, {}).get("built_vis", null) as Node3D
			var entry_step: Vector3 = vis_b.to_global(Vector3(0.0, 0.0, 0.96)) if (ftype == "private_bath" and vis_b != null and is_instance_valid(vis_b)) else Vector3(soak_pos.x, 0.0, soak_pos.z)
			plan["bath_entry_step"] = entry_step
			_guest_active_plan[guest_id] = plan
			var bather_rec: Dictionary = {"animal": animal, "base_pos": soak_pos, "phase": _journey_rng.randf() * TAU, "settled": false, "building_id": bid}
			_active_tub_bathers[guest_id] = bather_rec
			var use_bath_anim: bool = animal.sprite_3d != null and animal.sprite_3d.sprite_frames.has_animation(&"bath")
			var anim_id_b: int = animal.get_instance_id()
			var ctrl_id_b: int = ctrl.get_instance_id()
			var on_in_water := func() -> void:
				var cur_p: Dictionary = _guest_active_plan.get(guest_id, {})
				var a_o: Object = instance_from_id(anim_id_b)
				var c_o: Object = instance_from_id(ctrl_id_b)
				if str(cur_p.get("visit_id", "")) != vid or a_o == null or not is_instance_valid(a_o) or c_o == null or not is_instance_valid(c_o):
					return
				var a_b := a_o as HybridAnimal3D
				var c_b := c_o as AnimalBehaviorController3D
				if bid == "main_onsen_2":
					if not bather_rec.settled:
						_baths.touch(false,a_b.global_position,true)
					a_b.set_waterline_submersion(true, 0.29)
				elif a_b.contact_shadow != null:
					a_b.contact_shadow.visible = false
				if _active_tub_bathers.has(guest_id):
					(_active_tub_bathers[guest_id] as Dictionary)["base_pos"] = a_b.global_position
					(_active_tub_bathers[guest_id] as Dictionary)["settled"] = true
				var am_b: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null
				if am_b != null and am_b.has_method("play_service_event_sfx"):
					am_b.call("play_service_event_sfx", "sfx_bath_splash", "bath:%s:%s:%s" % [bid, guest_id, vid], a_b.global_position, 20.0)
				c_b.command_interact_in_place(dur, "bath" if use_bath_anim else "idle")
			if ftype == "private_bath":
				# Walk to cedar step -> step up to rim level -> step over rim -> lower vertically into water!
				var rim_y: float = soak_pos.y + 0.14
				var on_over_rim := func() -> void:
					var a_o: Object = instance_from_id(anim_id_b)
					var c_o: Object = instance_from_id(ctrl_id_b)
					if str(_guest_active_plan.get(guest_id, {}).get("visit_id", "")) != vid or c_o == null or not is_instance_valid(c_o):
						return
					if a_o != null and is_instance_valid(a_o) and (a_o as HybridAnimal3D).contact_shadow != null:
						(a_o as HybridAnimal3D).contact_shadow.visible = false
					(c_o as AnimalBehaviorController3D).command_vertical_transition(soak_pos.y, 2.2, on_in_water)
				var on_at_rim_h := func() -> void:
					var c_o: Object = instance_from_id(ctrl_id_b)
					if str(_guest_active_plan.get(guest_id, {}).get("visit_id", "")) != vid or c_o == null or not is_instance_valid(c_o):
						return
					(c_o as AnimalBehaviorController3D).command_step_to_world_position(Vector3(soak_pos.x, rim_y, soak_pos.z), on_over_rim, 1.05)
				var on_at_step := func() -> void:
					var c_o: Object = instance_from_id(ctrl_id_b)
					if str(_guest_active_plan.get(guest_id, {}).get("visit_id", "")) != vid or c_o == null or not is_instance_valid(c_o):
						return
					(c_o as AnimalBehaviorController3D).command_vertical_transition(rim_y, 3.8, on_at_rim_h)
				ctrl.command_step_to_world_position(entry_step, on_at_step, 1.15)
			else:
				# Main Onsen #2 flat water pool: step to seat XZ at deck level -> lower vertically into pool!
				var on_at_pool_xz := func() -> void:
					var c_o: Object = instance_from_id(ctrl_id_b)
					if str(_guest_active_plan.get(guest_id, {}).get("visit_id", "")) != vid or c_o == null or not is_instance_valid(c_o):
						return
					(c_o as AnimalBehaviorController3D).command_vertical_transition(soak_pos.y, 2.2, on_in_water)
				ctrl.command_step_to_world_position(Vector3(soak_pos.x, 0.0, soak_pos.z), on_at_pool_xz, 1.15)
			return

	# 6. All other active facilities & multi-instance buildings (Souvenir 1-2, Inn 1-2, Massage 1-2, Ramen 2, Tea 2)
	var s_idx: int = int(plan.get("slot_index", 0))
	var has_sf: bool = animal.sprite_3d != null and animal.sprite_3d.sprite_frames != null
	var action: String = "idle"
	match ftype:
		"inn":
			action = "sleep" if (has_sf and animal.sprite_3d.sprite_frames.has_animation(&"sleep")) else "rest"
		"massage":
			action = "massage" if (has_sf and animal.sprite_3d.sprite_frames.has_animation(&"massage")) else "relax"
		"souvenir":
			action = "browse"
		"reception":
			action = "greet"
		"ramen":
			# Wait seated until food_stall_2 cat_ramen passes bowl at F3 (switches guest to eat!)
			action = "sit" if (bid == "food_stall_2" and has_sf and animal.sprite_3d.sprite_frames.has_animation(&"sit")) else "eat"
		"tea":
			# Wait seated until tea_house_2 bear_tea pours & gives cup (switches guest to drink!)
			action = "sit" if (bid == "tea_house_2" and has_sf and animal.sprite_3d.sprite_frames.has_animation(&"sit")) else "drink"
		"public_onsen", "private_bath":
			action = "bath"

	var spot_marker: Node3D = null
	if is_instance_valid(counter):
		if ftype == "inn":
			spot_marker = counter.get_node_or_null("SleepSpot_%d" % (s_idx % 2)) as Node3D
		elif ftype == "massage":
			spot_marker = counter.get_node_or_null("MassageSpot_%d" % (s_idx % 2)) as Node3D
		elif bid == "tea_house_2":
			spot_marker = counter.get_node_or_null("Tea2Seat_%d" % (s_idx % 2)) as Node3D

	if bid in DINING_BRANCHES:
		plan["seated"] = spot_marker == null
	_guest_active_plan[guest_id] = plan
	if spot_marker != null:
		plan["return_pos"] = animal.global_position
		_guest_active_plan[guest_id] = plan
		var spot_pos: Vector3 = spot_marker.global_position
		var sp_id_m: String = animal.species_data.id if (animal.species_data != null) else ""
		var settled_y: float = maxf(spot_pos.y + ConceptPropsCatalog.get_sit_surface_y_offset(sp_id_m, action), 0.032)
		var anim_id_m: int = animal.get_instance_id()
		var ctrl_id_m: int = ctrl.get_instance_id()
		# Staff prepares towel/linen as the guest genuinely walks across the veranda onto the mat/futon/cushion;
		# guest ONLY switches into 'sleep' / 'massage' / 'sit' AFTER stepping onto the spot and planting feet!
		_start_facility_staff_visit(bid, ftype, guest_id, vid, s_idx, dur, animal)
		ctrl.command_interact_in_place(dur, "idle")
		var on_at_mat := func() -> void:
			var a_o: Object = instance_from_id(anim_id_m)
			var c_o: Object = instance_from_id(ctrl_id_m)
			if str(_guest_active_plan.get(guest_id, {}).get("visit_id", "")) != vid or a_o == null or not is_instance_valid(a_o) or c_o == null or not is_instance_valid(c_o):
				return
			var a_m := a_o as HybridAnimal3D
			if a_m.contact_shadow != null:
				a_m.contact_shadow.visible = false
			if a_m.sprite_3d != null:
				a_m.sprite_3d.flip_h = false
			if action == "massage" and a_m.has_vip_variant():
				# The VIP holds a bolster. Existing finish/cancel paths restore the seat prop.
				var room := _facility_nodes[bid].built_vis as Node3D
				var bolster := room.get_node_or_null("SpaBolster_%d" % (s_idx % 2)) as Node3D
				if bolster != null and bolster.visible:
					bolster.visible = false
					_guest_active_plan[guest_id]["hidden_prop"] = bolster
			a_m.set_state(action, true)
			if bid == "tea_house_2":
				_guest_active_plan[guest_id]["seated"] = true
		var on_at_mat_xz := func() -> void:
			var c_o: Object = instance_from_id(ctrl_id_m)
			if str(_guest_active_plan.get(guest_id, {}).get("visit_id", "")) != vid or c_o == null or not is_instance_valid(c_o):
				return
			(c_o as AnimalBehaviorController3D).command_vertical_transition(settled_y, 1.1, on_at_mat)
		ctrl.command_step_to_world_position(Vector3(spot_pos.x, _ground.world_height(spot_pos), spot_pos.z), on_at_mat_xz, 0.85, dur * 0.52 if bid == "tea_house_2" else 0.0)
		return

	_start_facility_staff_visit(bid, ftype, guest_id, vid, s_idx, dur, animal)
	ctrl.command_interact_in_place(dur, action)


func _on_reception_ticket_issued(visit_id: String) -> void:
	if not _visit_to_guest.has(visit_id):
		return
	var gid: String = str(_visit_to_guest[visit_id])
	_visit_to_guest.erase(visit_id)
	var plan: Dictionary = _guest_active_plan.get(gid, {})
	if plan.get("visit_id") != visit_id:
		return
	var bid: String = str(plan.get("building_id", ""))
	if bid == "reception" or bid == "reception_2":
		var r_booth: ReceptionBooth3D = reception_booth if bid == "reception" else _reception_2
		var r_pos := _reward_origin(bid, gid)
		# Award economy revenue strictly here (NEVER driven by animation_finished!)
		_award_economy_revenue("service_" + bid, visit_id, r_pos)
		facility_registry.mark_service_completed(bid, gid)
		_guest_active_plan.erase(gid)
		var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers.get(gid, null) as AnimalBehaviorController3D if guest_spawner != null else null
		var animal: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D if (ctrl != null and is_instance_valid(ctrl)) else null
		if ctrl != null and is_instance_valid(ctrl) and animal != null and is_instance_valid(animal) and animal.sprite_3d != null and animal.sprite_3d.sprite_frames != null and animal.sprite_3d.sprite_frames.has_animation(&"receive"):
			ctrl.stop_lifecycle()
			_active_handover_tickets[gid] = {"booth": r_booth, "visit_id": visit_id}
			var t_frame: int = animal.get_receive_ticket_frame()
			var on_frame := func(f_idx: int) -> void:
				if f_idx >= t_frame and is_instance_valid(r_booth) and r_booth.current_visit_id == visit_id:
					r_booth.hide_counter_ticket()
					_active_handover_tickets.erase(gid)
			var on_done := func() -> void:
				_active_handover_tickets.erase(gid)
				if is_instance_valid(r_booth) and r_booth.current_visit_id == visit_id:
					r_booth.hide_counter_ticket()
				_play_happy_then_advance(gid, "reception", bid)
			animal.play_once_then("receive", on_done, on_frame)
		else:
			if r_booth != null and is_instance_valid(r_booth):
				r_booth.hide_counter_ticket()
			_play_happy_then_advance(gid, "reception", bid)


func _on_autonomous_state_changed(guest_id: String, state_name: String) -> void:
	if state_name == "LEAVING":
		garden.visits.cancel(guest_id)
		_cleanup_autonomous_visit(guest_id, false)
	elif state_name == "IDLE" and _guest_active_plan.has(guest_id):
		# Guest finished waiting in queue -> check if promoted or pick another open facility so nobody stalls!
		var plan: Dictionary = _guest_active_plan[guest_id]
		if str(plan.get("slot_type", "")) == "queue" and not bool(plan.get("started_service", false)):
			var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers.get(guest_id, null) as AnimalBehaviorController3D
			if ctrl == null or not is_instance_valid(ctrl):
				return
			var booking: Dictionary = facility_registry.get_guest_booking(guest_id)
			if str(booking.get("mode", "")) == "SERVICE":
				plan["slot_type"] = "service"
				plan["slot_index"] = int(booking.get("slot_idx", 0))
				plan["target_pos"] = booking.get("target_pos", plan["target_pos"])
				_guest_active_plan[guest_id] = plan
				ctrl.command_go_to_world_position(plan["target_pos"] as Vector3, "fac_" + str(plan.get("building_id", "")))
				return
			facility_registry.release_guest(guest_id)
			_guest_active_plan.erase(guest_id)
			_plan_autonomous_step(guest_id, ctrl)


func _on_autonomous_interaction_completed(guest_id: String, point_id: String) -> void:
	var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers.get(guest_id, null) as AnimalBehaviorController3D
	var animal: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D if (ctrl != null and is_instance_valid(ctrl)) else null

	if _guest_active_plan.has(guest_id):
		var plan: Dictionary = _guest_active_plan[guest_id]
		var bid: String = str(plan.get("building_id", ""))
		var ftype: String = str(plan.get("facility_type", ""))
		var sid: String = str(plan.get("service_id", "service_" + bid))
		var vid: String = str(plan.get("visit_id", ""))
		if ftype == "reception":
			return # Only the desk ticket signal can pay a reception visit.
		var st: Variant = plan.get("station", null)
		_guest_active_plan.erase(guest_id)
		_visit_to_guest.erase(vid)

		_remove_tub_bather(guest_id)
		if bath_attendants.has(bid):
			bath_attendants[bid].depart(guest_id)
		if facility_staff_actors.has(bid) or bid in DINING_BRANCHES:
			_finish_facility_staff_visit(bid, guest_id, vid, int(plan.get("slot_index", 0)), true)
		var h_prop: Node3D = plan.get("hidden_prop", null) as Node3D
		if h_prop != null and is_instance_valid(h_prop):
			h_prop.visible = true
		var pos_v := _reward_origin(bid, guest_id)
		var manager := get_node_or_null("/root/BuildingManager")
		if manager != null:
			var facility := manager.call("get_building",bid) as BuildingData
			if facility != null and not facility.service_point_id.is_empty():
				sid = facility.service_point_id
		# Bind only during the synchronous payment of the actual occupied leg.
		var vip_leg: bool = _vip != null and guest_id == _vip.guest_id and plan.started_service
		if vip_leg:
			_vip.bind_payment(guest_id, bid, sid, vid, facility_registry)
		_award_economy_revenue(sid, vid, pos_v)
		if vip_leg:
			_vip.unbind_payment()
		if facility_registry != null and not bid.is_empty():
			facility_registry.mark_service_completed(bid, guest_id)

		var finish_exit_and_celebrate := func() -> void:
			# Souvenir/Shrine handover: stop guest receive BEFORE yellow reception ticket frame so guests never hold a ticket instead of a gift/charm!
			if ftype == "souvenir" and ctrl != null and is_instance_valid(ctrl) and animal != null and is_instance_valid(animal) and animal.sprite_3d != null and animal.sprite_3d.sprite_frames != null and animal.sprite_3d.sprite_frames.has_animation(&"receive"):
				ctrl.stop_lifecycle()
				var t_frame_s: int = maxi(1, animal.get_receive_ticket_frame())
				var animal_id_s: int = animal.get_instance_id()
				var transitioned := [false]
				var to_happy := func() -> void:
					if transitioned[0]:
						return
					transitioned[0] = true
					_play_happy_then_advance(guest_id, ftype, bid)
				var on_souv_frame := func(f_idx: int) -> void:
					if f_idx >= t_frame_s and not transitioned[0]:
						var obj_s: Object = instance_from_id(animal_id_s)
						if obj_s != null and is_instance_valid(obj_s):
							(obj_s as HybridAnimal3D).cancel_one_shot()
						to_happy.call()
				animal.play_once_then("receive", to_happy, on_souv_frame)
			else:
				_play_happy_then_advance(guest_id, ftype, bid)

		if st == main_onsen and main_onsen != null:
			if ctrl != null and is_instance_valid(ctrl):
				ctrl.stop_lifecycle()
			main_onsen.leave_bath(guest_id, animal, finish_exit_and_celebrate)
			return
		if plan.has("return_pos") and animal != null and is_instance_valid(animal) and ctrl != null and is_instance_valid(ctrl):
			if animal.is_submerged_in_bath:
				animal.set_waterline_submersion(false)
			if animal.contact_shadow != null:
				animal.contact_shadow.visible = true
			var ret_pos: Vector3 = plan["return_pos"]
			ctrl.stop_lifecycle()
			if ftype == "private_bath":
				# Rise vertically out of water -> step back over cedar rim -> lower to ground -> step to return_pos!
				var entry_step_ex: Vector3 = plan.get("bath_entry_step", ret_pos) as Vector3
				var rim_y_ex: float = animal.global_position.y + 0.14
				var on_ground := func() -> void:
					if is_instance_valid(ctrl):
						ctrl.command_step_to_world_position(ret_pos, finish_exit_and_celebrate, 0.90)
				var on_off_rim := func() -> void:
					if is_instance_valid(ctrl):
						ctrl.command_vertical_transition(entry_step_ex.y, 2.2, on_ground)
				var on_risen_tub := func() -> void:
					if is_instance_valid(ctrl):
						ctrl.command_step_to_world_position(Vector3(entry_step_ex.x, rim_y_ex, entry_step_ex.z), on_off_rim, 0.78)
				ctrl.command_vertical_transition(rim_y_ex, 1.45, on_risen_tub)
			elif absf(animal.global_position.y-ret_pos.y) > 0.001:
				var on_flat := func() -> void:
					if is_instance_valid(ctrl):
						ctrl.command_step_to_world_position(ret_pos, finish_exit_and_celebrate, 0.90)
				ctrl.command_vertical_transition(ret_pos.y, 1.55, on_flat)
			else:
				ctrl.command_step_to_world_position(ret_pos, finish_exit_and_celebrate, 0.90)
			return
		finish_exit_and_celebrate.call()
		return

	# Completed a scenic / rest point -> ready to depart cleanly!
	if point_id in ["scenic_east_garden", "rest_koi_bench", "scenic_fox_shrine", "rest_west_sakura", "scenic_waterfall", "wander_a1_west", "wander_a1_east"]:
		_guest_stage[guest_id] = 4


func _play_happy_then_advance(guest_id: String, completed_type: String, completed_bid: String = "") -> void:
	## Plays 'happy' ONCE upon genuine service completion (decoupled from economy rewards!) then advances lifecycle.
	var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers.get(guest_id, null) as AnimalBehaviorController3D if guest_spawner != null else null
	var animal: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D if (ctrl != null and is_instance_valid(ctrl)) else null
	if ctrl != null and is_instance_valid(ctrl) and animal != null and is_instance_valid(animal) and animal.sprite_3d != null and animal.sprite_3d.sprite_frames != null and animal.sprite_3d.sprite_frames.has_animation(&"happy"):
		ctrl.stop_lifecycle()
		animal.play_once_then("happy", func() -> void:
			_advance_guest_after_facility(guest_id, completed_type, completed_bid)
		)
	else:
		_advance_guest_after_facility(guest_id, completed_type, completed_bid)


func _advance_guest_after_facility(guest_id: String, completed_type: String, completed_bid: String = "") -> void:
	var visited: Array = _guest_visited_types.get(guest_id, [])
	if not completed_type.is_empty() and not visited.has(completed_type):
		visited.append(completed_type)
		_guest_visited_types[guest_id] = visited
	var visited_i: Array = _guest_visited_instances.get(guest_id, [])
	if not completed_bid.is_empty() and not visited_i.has(completed_bid):
		visited_i.append(completed_bid)
		_guest_visited_instances[guest_id] = visited_i

	var cur_stage: int = int(_guest_stage.get(guest_id, 0))
	if cur_stage <= 0:
		_guest_stage[guest_id] = 1
	elif cur_stage == 1:
		_guest_stage[guest_id] = 2
	elif cur_stage == 2:
		_guest_stage[guest_id] = 3
	else:
		_guest_stage[guest_id] = 4

	var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers.get(guest_id, null) as AnimalBehaviorController3D
	if ctrl != null and is_instance_valid(ctrl):
		var animal: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D
		if animal != null and is_instance_valid(animal):
			animal.set_state("idle", true)
		ctrl.start_lifecycle(AnimalStateMachine3D.State.IDLE)
		if _layout.sites.has(completed_bid) and ctrl.command_go_to_world_position(_on_ground(_site(completed_bid, "exit")), "exit_" + completed_bid):
			return
		_plan_autonomous_step(guest_id, ctrl)


func _on_guest_stuck_recovered(guest_id: String, _reason: String, _pos: Vector3, _target: Vector3) -> void:
	if garden.visits.guests.has(guest_id):
		garden.visits.cancel(guest_id)
		_garden_fallback[guest_id] = true
		return # Controller invokes its planner once after this signal.
	## Never despawn stuck guests! Record nav failure, release reservations, and pick a fresh reachable destination.
	var ctrl: AnimalBehaviorController3D = guest_spawner.active_controllers.get(guest_id, null) as AnimalBehaviorController3D
	if ctrl != null and is_instance_valid(ctrl) and ctrl.current_point != null and ctrl.current_point.point_id.begins_with("bridge_stress_"):
		return
	if _guest_active_plan.has(guest_id):
		var failed_bid: String = str((_guest_active_plan[guest_id] as Dictionary).get("building_id", ""))
		if not failed_bid.is_empty():
			if facility_registry != null:
				facility_registry.record_nav_failure(failed_bid)
				facility_registry.record_guest_facility_cooldown(guest_id, failed_bid)
			var fl: Array = _guest_failed_instances.get(guest_id, [])
			if not fl.has(failed_bid):
				fl.append(failed_bid)
				_guest_failed_instances[guest_id] = fl
	_cleanup_autonomous_visit(guest_id, false)
	if ctrl != null and is_instance_valid(ctrl):
		_plan_autonomous_step(guest_id, ctrl)


func _cleanup_autonomous_visit(guest_id: String, completed: bool) -> void:
	_cancel_post_service_handover(guest_id)
	_remove_tub_bather(guest_id)
	var ctrl_c: AnimalBehaviorController3D
	if is_instance_valid(guest_spawner) and is_instance_valid(guest_spawner.active_controllers.get(guest_id)):
		ctrl_c = guest_spawner.active_controllers[guest_id]
	if ctrl_c != null and is_instance_valid(ctrl_c):
		ctrl_c.cancel_precision_motion()
	var anim_c: HybridAnimal3D = ctrl_c.get_parent() as HybridAnimal3D if (ctrl_c != null and is_instance_valid(ctrl_c)) else null
	if anim_c != null and is_instance_valid(anim_c):
		anim_c.cancel_one_shot()
		if anim_c.is_submerged_in_bath:
			anim_c.set_waterline_submersion(false)
		if anim_c.contact_shadow != null:
			anim_c.contact_shadow.visible = true
	if not _guest_active_plan.has(guest_id):
		if facility_registry != null:
			facility_registry.release_guest(guest_id)
		return
	var plan: Dictionary = _guest_active_plan[guest_id]
	_guest_active_plan.erase(guest_id)
	var bid: String = str(plan.get("building_id", ""))
	var am_clr_p: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null
	if am_clr_p != null and am_clr_p.has_method("clear_service_sfx_prefix"):
		am_clr_p.call("clear_service_sfx_prefix", "bath:%s:%s" % [bid, guest_id])
		am_clr_p.call("clear_service_sfx_prefix", "massage:%s:%s" % [bid, guest_id])
	if bath_attendants.has(bid):
		bath_attendants[bid].depart(guest_id)
	var vid: String = str(plan.get("visit_id", ""))
	if (facility_staff_actors.has(bid) or bid in DINING_BRANCHES) and not completed:
		_finish_facility_staff_visit(bid, guest_id, vid, int(plan.get("slot_index", 0)), false)
	var h_prop_c: Node3D = plan.get("hidden_prop", null) as Node3D
	if h_prop_c != null and is_instance_valid(h_prop_c):
		h_prop_c.visible = true
	if not completed and anim_c != null and is_instance_valid(anim_c) and not anim_c.is_queued_for_deletion():
		# Never teleport back on cancel: plant feet and smoothly return to ground elevation if elevated in a tub!
		anim_c.plant_feet_idle("idle")
		var ground_y := _ground.world_height(anim_c.global_position)
		if is_instance_valid(ctrl_c) and absf(anim_c.global_position.y-ground_y) > 0.001:
			ctrl_c.command_vertical_transition(ground_y, 2.0)
	_visit_to_guest.erase(vid)
	if facility_registry != null and not completed:
		facility_registry.release_guest(guest_id)
	if completed:
		return
	var st: Variant = plan.get("station", null)
	if st == main_onsen and main_onsen != null:
		main_onsen.leave_bath(guest_id, anim_c)
	elif st is ReceptionBooth3D:
		(st as ReceptionBooth3D).cancel_serving(vid)
	elif st != null and is_instance_valid(st) and st.has_method("cancel_visit"):
		st.call("cancel_visit", vid)


func _ensure_reward_overlay_layer() -> CanvasLayer:
	if _reward_overlay_layer != null and is_instance_valid(_reward_overlay_layer):
		return _reward_overlay_layer
	_reward_overlay_layer = CanvasLayer.new()
	_reward_overlay_layer.name = "ServiceRewardOverlayLayer"
	_reward_overlay_layer.layer = 5
	add_child(_reward_overlay_layer)
	return _reward_overlay_layer


func _reward_origin(bid: String, gid: String) -> Vector3:
	var ctrl := guest_spawner.active_controllers.get(gid) as AnimalBehaviorController3D
	return (ctrl.get_parent() as Node3D).global_position if is_instance_valid(ctrl) and ctrl.get_parent() is Node3D else _on_ground(_site(bid))


func _show_guest_rewards(coins: String, hearts: String, at: Vector3) -> void:
	## Floating service-completion rewards using authentic ui/coin.png & ui/heart.png icons + formatted "+number".
	## Strictly ZERO "xu"/"tim" suffixes, emojis, or font glyphs; non-blocking and auto-freed with icons & labels!
	var layer: CanvasLayer = _ensure_reward_overlay_layer()
	var cam: Camera3D = camera_rig.camera if (camera_rig != null and is_instance_valid(camera_rig)) else get_viewport().get_camera_3d()
	var world_anchor: Vector3 = at + Vector3.UP * 1.9
	var screen_pos: Vector2 = Vector2(360.0, 460.0)
	if cam != null and is_instance_valid(cam):
		screen_pos = cam.unproject_position(world_anchor)

	var group := VBoxContainer.new()
	group.name = "ServiceRewardGroup"
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.add_theme_constant_override("separation", 4)
	layer.add_child(group)

	var rows: Array[Dictionary] = [
		{"key": "coins",  "tex": ConceptArt.texture("ui/coin"),  "text": "+" + coins,  "color": Color("ffdb62")},
		{"key": "hearts", "tex": ConceptArt.texture("ui/heart"), "text": "+" + hearts, "color": Color("ff97aa")},
	]
	for r: Dictionary in rows:
		var hb := HBoxContainer.new()
		hb.name = "RewardRow_" + str(r["key"])
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override("separation", 6)

		var ico := TextureRect.new()
		ico.name = "RewardIcon_" + str(r["key"])
		ico.texture = r["tex"] as Texture2D
		ico.custom_minimum_size = Vector2(26.0, 26.0)
		ico.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(ico)

		var lbl := Label.new()
		lbl.name = "RewardLabel_" + str(r["key"])
		lbl.text = str(r["text"])
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 24)
		lbl.add_theme_color_override("font_color", r["color"] as Color)
		lbl.add_theme_color_override("font_outline_color", Color("512d23"))
		lbl.add_theme_constant_override("outline_size", 6)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(lbl)

		group.add_child(hb)

	var min_sz: Vector2 = group.get_combined_minimum_size()
	group.size = min_sz
	var vp_rect: Rect2 = get_viewport().get_visible_rect()
	group.position = screen_pos - min_sz * 0.5
	if not vp_rect.intersects(group.get_rect()):
		group.queue_free()
		return

	for other in layer.get_children():
		if other != group and other is Control and group.get_rect().intersects(other.get_rect().grow(4.0)):
			group.position.y = other.position.y - min_sz.y - 6.0
	var rise: Tween = group.create_tween().set_parallel()
	rise.tween_property(group, "position:y", group.position.y - 76.0, 1.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	rise.tween_property(group, "modulate:a", 0.0, 0.60).set_delay(0.95)
	rise.chain().tween_callback(group.queue_free)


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
			# The shader multiplies speed by elapsed time. Modulating that speed
			# with every gust makes long-running sessions jump between phases.
			var rate := wind_manager.wind_speed_scale if mesh.is_in_group(&"sakura_canopies") else speed
			mat.set_shader_parameter("wind_speed", rate)
			mat.set_shader_parameter("wind_strength", strength)
