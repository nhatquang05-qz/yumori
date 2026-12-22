class_name YumoriWorld2D
extends Node2D

const IsoProjection2D := preload("res://prototype_2d/scripts/iso_projection_2d.gd")
const Camera2DRig := preload("res://prototype_2d/scripts/camera_2d_rig.gd")
const Bridge2D := preload("res://prototype_2d/scripts/bridge_2d.gd")
const GuestActor2D := preload("res://prototype_2d/scripts/guest_actor_2d.gd")
const DecorManager2D := preload("res://prototype_2d/scripts/decor_manager_2d.gd")
const EnvironmentPolish2D := preload("res://prototype_2d/scripts/environment_polish_2d.gd")
const SpatialHash2D := preload("res://prototype_2d/scripts/spatial_hash_2d.gd")
const FacilityInterior2D := preload("res://prototype_2d/scripts/facility_interior_2d.gd")

## Yumori D5.7.6 — True 2D Isometric World (Node2D + Camera2D, ZERO 3D rendering).
## Reconstructs the full Concept A2 resort from the offline 3D layout manifest &
## regional orthographic terrain tiles, preserving:
##  - Exact orthographic camera projection, bounds, 1-finger pan & 2-finger pinch-zoom
##  - Pure canvas_item river shader, foliage wind sway shader, and bath water shader
##  - Foot-anchored Y-sorting, bridge far/near rail occlusion, and arched bridge paths
##  - 7 live frame-by-frame animated guests simulated on world XZ plane
##  - Shared autoload economy/building/progression/tutorial/quest/shop managers & ConceptHUD

const MANIFEST_PATH := "res://prototype_2d/data/world_manifest.json"
const EXTRAS_PATH := "res://prototype_2d/data/d5781_extras.json"
const INTERIORS_PATH := "res://prototype_2d/data/facility_interiors.json"
const TEA_CHABUDAI_TEX := "res://assets/master_world/dining/table.png"
const TEA_BREW_COUNTER_TEX := "res://assets/concept_a/tea/tea_brew_counter.png"
const TEA_SERVED_SWEETS_TEX := "res://assets/concept_a/tea/prop_tea_set_served.png"
const TILES_META_PATH := "res://prototype_2d/data/terrain_tiles.json"
const FACILITY_STAFF_TEX := {
	"tea_house": "res://assets/concept_a/staff/chr_staff_bear_tea_idle.png",
	"tea_house_2": "res://assets/concept_a/staff/chr_staff_bear_tea_idle.png",
	"food_stall": "res://assets/concept_a/staff/chr_staff_cat_ramen_idle.png",
	"food_stall_2": "res://assets/concept_a/staff/chr_staff_cat_ramen_idle.png",
	"massage_house": "res://assets/concept_a/staff/chr_staff_bear_spa_idle.png",
	"massage_house_2": "res://assets/concept_a/staff/chr_staff_bear_spa_idle.png",
	"guest_house": "res://assets/concept_a/staff/chr_staff_rabbit_inn_idle.png",
	"guest_house_2": "res://assets/concept_a/staff/chr_staff_rabbit_inn_idle.png",
	"souvenir_shop": "res://assets/concept_a/staff/chr_staff_tanuki_shop_idle.png",
	"souvenir_shop_2": "res://assets/concept_a/staff/chr_staff_tanuki_shop_idle.png",
}
const RIVER_SHADER_PATH := "res://prototype_2d/shaders/river_2d.gdshader"
const WIND_SHADER_PATH := "res://prototype_2d/shaders/foliage_wind_2d.gdshader"
const BATH_SHADER_PATH := "res://prototype_2d/shaders/bath_water_2d.gdshader"
const PRIVATE_TUB_SHADER_PATH := "res://prototype_2d/shaders/private_tub_2d.gdshader"

const CONCEPT_GUESTS: Array[String] = [
	"shiba", "capybara", "rabbit", "otter", "tanuki", "cat", "bear",
	"hamster", "duck", "squirrel", "hedgehog", "fox", "red_panda",
	"panda", "koala", "deer", "penguin", "arctic_fox", "polar_bear", "lop_rabbit",
]

var proj: IsoProjection2D = IsoProjection2D.new()
var spatial_hash: SpatialHash2D = SpatialHash2D.new()
var facility_registry: FacilityRegistry3D = null
var camera_rig: Camera2DRig = null
var yumori_ui: CanvasLayer = null
var decor_manager: DecorManager2D = null
var duplicate_rewards: int = 0
var queue_overflows: int = 0

var _manifest: Dictionary = {}
var _extras: Dictionary = {}
var _interiors: Dictionary = {} # bid -> FacilityInterior2D
var _seat_food_sprites: Dictionary = {} # "bid:seat_idx" -> Array[Node2D]
var _staff_sprites: Array[Sprite2D] = []
var _staff_spawned: Dictionary = {}
var _staff_anim_acc: float = 0.0
var debug_interior_overlay: bool = false
var _debug_overlay_canvas: CanvasLayer = null
var _debug_overlay_ctrl: Control = null
var _terrain_heights: Dictionary = {}
var paths := preload("res://prototype_2d/scripts/resort_paths.gd").new()
var _bridges: Array[Bridge2D] = []
var _river_segments: Array[Dictionary] = []
var _facilities: Dictionary = {}
var _wander_points: Array[Vector3] = []
var _guests: Array[GuestActor2D] = []

var _ground_layer: Node2D = null
var _river_layer: Node2D = null
var _water_fx_layer: Node2D = null
var _bridge_deck_layer: Node2D = null
var _shadow_layer: Node2D = null
var _world_ysort: Node2D = null
var _effects_layer: Node2D = null
var _day_night_modulate: CanvasModulate = null
var _polish: EnvironmentPolish2D = EnvironmentPolish2D.new()

var _river_mat: ShaderMaterial = null
var _wind_mats: Array[ShaderMaterial] = []
var _shared_wind_canopy: ShaderMaterial = null
var _shared_wind_grass: ShaderMaterial = null
var _shared_wind_lantern: ShaderMaterial = null
var _bath_mats: Array[ShaderMaterial] = []
var _night_glow_sprites: Array[Sprite2D] = []
var _watermill_wheels: Array[Sprite2D] = []
var _koi_entries: Array[Dictionary] = []

var sim_time: float = 0.0
var time_normalized: float = 0.35
var auto_advance_time: bool = true
var cycle_duration_sec: float = 900.0
var night_factor: float = 0.0
var _wind_strength: float = 0.55

const FACILITY_NODE_MAP := {
	"main_onsen": "Buildings/MainOnsen_A2",
	"main_onsen_2": "Buildings/MapleOnsen2_A2",
	"massage_house": "Buildings/MassageHouse_A2",
	"massage_house_2": "Buildings/MassageHouse2_A2",
	"private_bath": "Buildings/PrivateBath_A2",
	"private_bath_2": "Buildings/PrivateBath2_A2",
	"private_bath_3": "Buildings/PrivateBath3_A2",
	"food_stall": "Buildings/WalkableRamenKitchen3D",
	"food_stall_2": "Buildings/RamenStall2_A2",
	"reception": "Buildings/ReceptionBooth3D",
	"reception_2": "Buildings/ReceptionDesk2_A2",
	"guest_house": "Buildings/RyokanInn_A2",
	"guest_house_2": "Buildings/RyokanInn2_A2",
	"souvenir_shop": "Buildings/SouvenirShop_A2",
	"souvenir_shop_2": "Buildings/SouvenirShop2_A2",
	"tea_house": "Buildings/WalkableTeaPavilion3D",
	"tea_house_2": "Buildings/TeaGazebo2_A2",
}

var _facility_plot_nodes: Dictionary = {}   # bid -> Array[Node2D]
var _facility_built_nodes: Dictionary = {}  # bid -> Array[Node2D]
var _building_preview_nodes: Array[Node2D] = []
var _building_preview_bid: String = ""

var _texture_cache: Dictionary = {}
var _facility_visit_seq: int = 0
var _reward_paid_count: int = 0

# Runtime 3D audit counters (must all be 0 in 2D!)
var audit_cam3d: int = 0
var audit_mesh3d: int = 0
var audit_svp3d: int = 0
var stats_sprite2d_count: int = 0
var stats_wind_sprite_count: int = 0
var stats_tile_count: int = 0


func _ready() -> void:
	# Strictly disable 3D rendering on the root viewport!
	var vp := get_viewport()
	if vp != null:
		vp.disable_3d = true

	_load_manifest()
	_build_layers()
	_setup_camera()
	_build_terrain_tiles()
	_build_retaining_meshes_2d()
	_build_river()
	var wind_sh := load(WIND_SHADER_PATH) as Shader
	if wind_sh != null:
		_shared_wind_canopy = ShaderMaterial.new()
		_shared_wind_canopy.shader = wind_sh
		_shared_wind_canopy.set_shader_parameter("sway_px", 6.5)
		_shared_wind_canopy.set_shader_parameter("sway_freq", 1.35)
		_shared_wind_grass = ShaderMaterial.new()
		_shared_wind_grass.shader = wind_sh
		_shared_wind_grass.set_shader_parameter("sway_px", 2.8)
		_shared_wind_grass.set_shader_parameter("sway_freq", 1.55)
		_shared_wind_lantern = ShaderMaterial.new()
		_shared_wind_lantern.shader = wind_sh
		_shared_wind_lantern.set_shader_parameter("pivot_top", 1.0)
		_shared_wind_lantern.set_shader_parameter("sway_px", 2.6)
		_shared_wind_lantern.set_shader_parameter("sway_freq", 1.35)
		_wind_mats = [_shared_wind_canopy, _shared_wind_grass, _shared_wind_lantern]
	_build_bridges_and_sprites()
	_build_foliage_and_meshes()
	_build_steam_and_koi()
	_polish.build_all(
		self, proj, _manifest, _bridges, _facilities,
		_shared_wind_canopy, _shared_wind_grass, _shared_wind_lantern,
		_shadow_layer, _water_fx_layer, _world_ysort, _effects_layer,
		_night_glow_sprites
	)
	_setup_decor_and_hud()
	_sync_saved_buildings_from_manager()
	_spawn_all_built_facility_staff()
	var initial_obs: Array = decor_manager.get_collider_obstacles() if decor_manager != null else []
	paths.build(_manifest, _bridges, initial_obs)
	_setup_facility_registry()
	_spawn_guests(7, 575)
	_apply_day_night(time_normalized)
	_connect_manager_signals()
	_audit_zero_3d()


func _load_manifest() -> void:
	var f := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if f == null:
		push_error("World2D: Missing manifest " + MANIFEST_PATH)
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		_manifest = parsed as Dictionary
	if FileAccess.file_exists(EXTRAS_PATH):
		var ex_parsed = JSON.parse_string(FileAccess.get_file_as_string(EXTRAS_PATH))
		if ex_parsed is Dictionary:
			_extras = ex_parsed as Dictionary
	if FileAccess.file_exists(INTERIORS_PATH):
		var fi_parsed = JSON.parse_string(FileAccess.get_file_as_string(INTERIORS_PATH))
		if fi_parsed is Dictionary:
			var idict: Dictionary = (fi_parsed as Dictionary).get("interiors", {}) as Dictionary
			for bid: String in idict.keys():
				_interiors[bid] = FacilityInterior2D.from_dict(bid, idict[bid] as Dictionary)
	var ppu: float = float(_manifest.get("ppu", 64.0))
	proj.configure_from_dict(_manifest.get("camera", {}), ppu)
	_terrain_heights = _manifest.get("terrain_heights", {})
	_facilities = _manifest.get("facilities", {})
	for ip: Dictionary in _manifest.get("interest_points", []):
		_wander_points.append(IsoProjection2D._to_v3(ip.get("pos", [0, 0, 0])))


func _build_layers() -> void:
	_day_night_modulate = CanvasModulate.new()
	_day_night_modulate.name = "DayNightModulate"
	add_child(_day_night_modulate)

	_ground_layer = Node2D.new()
	_ground_layer.name = "GroundLayer"
	_ground_layer.z_index = -20
	add_child(_ground_layer)

	_river_layer = Node2D.new()
	_river_layer.name = "RiverLayer"
	_river_layer.z_index = -10
	add_child(_river_layer)

	_water_fx_layer = Node2D.new()
	_water_fx_layer.name = "WaterFxLayer"
	_water_fx_layer.z_index = -8
	add_child(_water_fx_layer)

	_bridge_deck_layer = Node2D.new()
	_bridge_deck_layer.name = "BridgeDeckLayer"
	_bridge_deck_layer.z_index = -5
	add_child(_bridge_deck_layer)

	_shadow_layer = Node2D.new()
	_shadow_layer.name = "ShadowLayer"
	_shadow_layer.z_index = -3
	add_child(_shadow_layer)

	_world_ysort = Node2D.new()
	_world_ysort.name = "WorldYSort"
	_world_ysort.y_sort_enabled = true
	_world_ysort.z_index = 0
	add_child(_world_ysort)

	_effects_layer = Node2D.new()
	_effects_layer.name = "EffectsLayer"
	_effects_layer.z_index = 25
	add_child(_effects_layer)


func _setup_camera() -> void:
	camera_rig = Camera2DRig.new()
	camera_rig.name = "Camera2DRig"
	add_child(camera_rig)
	camera_rig.setup(proj, _manifest.get("camera", {}))
	camera_rig.ground_tapped.connect(_on_ground_tapped)
	camera_rig.ground_long_pressed.connect(_on_ground_long_pressed)
	camera_rig.camera_interacted.connect(_on_camera_interacted)


func _build_terrain_tiles() -> void:
	var f := FileAccess.open(TILES_META_PATH, FileAccess.READ)
	if f == null:
		push_warning("World2D: Missing terrain_tiles.json")
		return
	var meta = JSON.parse_string(f.get_as_text())
	f.close()
	if not (meta is Dictionary):
		return
	var tiles: Array = meta.get("tiles", [])
	for t: Dictionary in tiles:
		var path: String = str(t.get("path", ""))
		var tex := _get_tex(path)
		if tex == null:
			continue
		var sp := Sprite2D.new()
		sp.name = "Tile_%d_%d" % [int(t.get("row", 0)), int(t.get("col", 0))]
		sp.texture = tex
		sp.centered = true
		var cx: float = float(t.get("cam_x", 0.0)) * proj.ppu
		var cy: float = float(t.get("cam_y_down", 0.0)) * proj.ppu
		var size_m: float = float(t.get("size_m", 14.0))
		var px: float = maxf(float(t.get("px", 1024)), 1.0)
		var sc: float = (size_m * proj.ppu) / px
		# Slight overlap prevents any sub-pixel seam between regional tiles at 1080x2400
		sp.position = Vector2(cx, cy)
		sp.scale = Vector2(sc * 1.0025, sc * 1.0025)
		_ground_layer.add_child(sp)
		stats_tile_count += 1


func _build_retaining_meshes_2d() -> void:
	## D5.7.8.2: Keeps MarketStonework mesh and replaces clamped rectangular NorthRetainingStones
	## quads with organic hand-painted moss boulders, base contact shadows, and overhanging grass tufts!
	var meshes_2d: Dictionary = _extras.get("meshes_2d", {}) as Dictionary
	if meshes_2d.has("MarketStonework"):
		var md: Dictionary = meshes_2d["MarketStonework"] as Dictionary
		var tex := _get_tex(str(md.get("tex", "")))
		var v_arr: Array = md.get("verts", [])
		var uv_arr: Array = md.get("uvs", [])
		var c_arr: Array = md.get("colors", [])
		var v_count := v_arr.size() / 2
		if v_count >= 3:
			var verts := PackedVector2Array()
			verts.resize(v_count)
			var uvs := PackedVector2Array()
			uvs.resize(v_count)
			var cols := PackedColorArray()
			cols.resize(v_count)
			for i in range(v_count):
				verts[i] = Vector2(float(v_arr[i * 2]), float(v_arr[i * 2 + 1]))
				uvs[i] = Vector2(float(uv_arr[i * 2]), float(uv_arr[i * 2 + 1]))
				cols[i] = Color(float(c_arr[i * 4]), float(c_arr[i * 4 + 1]), float(c_arr[i * 4 + 2]), float(c_arr[i * 4 + 3]))
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_TEX_UV] = uvs
			arrays[Mesh.ARRAY_COLOR] = cols
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var mi := MeshInstance2D.new()
			mi.name = "Mesh2D_MarketStonework"
			mi.mesh = mesh
			mi.texture = tex
			mi.z_index = -6
			_bridge_deck_layer.add_child(mi)
	_build_organic_retaining_walls_2d()


func _build_organic_retaining_walls_2d() -> void:
	var walls: Array = _extras.get("retaining_walls", [])
	if walls.is_empty():
		return
	var rock_a := _get_tex("res://assets/concept_a/terrain/moss_rock.png")
	var rock_b := _get_tex("res://assets/concept_a/terrain/bank_root_rock.png")
	var grass_a := _get_tex("res://assets/concept_a/terrain/grass_patch_a.png")
	var grass_b := _get_tex("res://assets/concept_a/terrain/grass_patch_b.png")
	var shadow_tex := GuestActor2D._get_shadow_texture()
	if rock_a == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 57821
	var wall_root := Node2D.new()
	wall_root.name = "OrganicRetainingWalls2D"
	wall_root.z_index = -4
	_bridge_deck_layer.add_child(wall_root)

	for rw: Dictionary in walls:
		var u0: float = float(rw.get("u0", 0.0))
		var u1: float = float(rw.get("u1", 0.0))
		var v_w: float = float(rw.get("v", 0.0))
		var h_low: float = float(rw.get("low_y", 0.0))
		var h_high: float = float(rw.get("high_y", 0.64))
		var span: float = absf(u1 - u0)
		var dir_u: float = 1.0 if u1 >= u0 else -1.0
		var count: int = maxi(2, int(roundf(span / 1.15)))
		for i in range(count):
			var t: float = (float(i) + 0.5) / float(count)
			var u: float = lerpf(u0, u1, t) + rng.randf_range(-0.18, 0.18) * dir_u
			var v: float = v_w + rng.randf_range(-0.08, 0.10)
			var base_wp := paths.world(Vector2(u, v))
			base_wp.y = h_low
			var base_2d := proj.world_to_2d(base_wp)

			# Soft contact shadow beneath stone base
			var sh := Sprite2D.new()
			sh.texture = shadow_tex
			sh.position = base_2d + Vector2(0.0, 7.0)
			sh.scale = Vector2(rng.randf_range(2.2, 3.0), rng.randf_range(0.65, 0.90))
			sh.modulate = Color(0.14, 0.12, 0.09, 0.34)
			_shadow_layer.add_child(sh)

			# Lower primary moss boulder
			var use_b := rock_b != null and (i % 3 == 1)
			var sp := Sprite2D.new()
			sp.texture = rock_b if use_b else rock_a
			sp.flip_h = rng.randf() < 0.5
			var sc_x := rng.randf_range(0.20, 0.28)
			var sc_y := sc_x * rng.randf_range(0.82, 1.02)
			sp.scale = Vector2(sc_x, sc_y)
			sp.position = base_2d + Vector2(0.0, -14.0)
			var tint := rng.randf_range(0.88, 1.02)
			sp.modulate = Color(tint, tint * 0.99, tint * 0.95, 1.0)
			wall_root.add_child(sp)

			# Secondary upper stone course for taller terraces
			if (h_high - h_low) > 0.50:
				var sp2 := Sprite2D.new()
				sp2.texture = rock_a
				sp2.flip_h = not sp.flip_h
				var sc2 := rng.randf_range(0.14, 0.20)
				sp2.scale = Vector2(sc2, sc2 * 0.78)
				sp2.position = base_2d + Vector2(rng.randf_range(-10.0, 10.0), -28.0)
				sp2.modulate = Color(0.95, 0.97, 0.92, 1.0)
				wall_root.add_child(sp2)

			# Overhanging top grass/moss tuft softening the upper terrace lip
			var gtex := grass_a if (i % 2 == 0) else grass_b
			if gtex != null:
				var gsp := Sprite2D.new()
				gsp.texture = gtex
				gsp.flip_h = rng.randf() < 0.5
				var gsc := rng.randf_range(0.12, 0.17)
				gsp.scale = Vector2(gsc, gsc * 0.75)
				gsp.position = proj.world_to_2d(Vector3(base_wp.x, h_high, base_wp.z)) + Vector2(rng.randf_range(-8.0, 8.0), -4.0)
				gsp.modulate = Color(0.94, 0.98, 0.90, 0.95)
				wall_root.add_child(gsp)


func _build_river() -> void:
	var river_data: Dictionary = _manifest.get("river", {})
	var samples: Array = river_data.get("samples", [])
	if samples.size() < 2:
		return

	# Build river centerline segments for guest crossing detection (stride 8 for speed)
	_river_segments.clear()
	var stride := 8
	for i: int in range(0, samples.size() - 1, stride):
		var j: int = mini(i + stride, samples.size() - 1)
		var p0 := IsoProjection2D._to_v3(samples[i]["pos"])
		var p1 := IsoProjection2D._to_v3(samples[j]["pos"])
		_river_segments.append({
			"a": Vector2(p0.x, p0.z),
			"b": Vector2(p1.x, p1.z),
			"half_w": float(samples[i].get("width", 2.65)) * 0.5,
		})

	# Build pure 2D ArrayMesh river ribbon clipped strictly to river channel banks
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	for i: int in range(samples.size()):
		var s: Dictionary = samples[i]
		var wp := IsoProjection2D._to_v3(s["pos"])
		var r_vec := IsoProjection2D._to_v3(s["right"]).normalized()
		var half_w: float = float(s.get("width", 2.65)) * 0.52
		var dist: float = float(s.get("dist", float(i) * 0.25))

		var left_2d: Vector2 = proj.world_to_2d(wp - r_vec * half_w)
		var right_2d: Vector2 = proj.world_to_2d(wp + r_vec * half_w)
		verts.append(left_2d)
		verts.append(right_2d)
		uvs.append(Vector2(dist, 0.0))
		uvs.append(Vector2(dist, 1.0))

		if i > 0:
			var base := (i - 1) * 2
			indices.append(base)
			indices.append(base + 1)
			indices.append(base + 2)
			indices.append(base + 1)
			indices.append(base + 3)
			indices.append(base + 2)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mi2d := MeshInstance2D.new()
	mi2d.name = "RiverRibbon2D"
	mi2d.mesh = mesh

	var sh := load(RIVER_SHADER_PATH) as Shader
	if sh != null:
		_river_mat = ShaderMaterial.new()
		_river_mat.shader = sh
		_river_mat.set_shader_parameter("flow_speed", float(river_data.get("flow_speed", 0.88)))
		mi2d.material = _river_mat
	_river_layer.add_child(mi2d)


func _build_bridges_and_sprites() -> void:
	# 1. Construct Bridge2D logical models + 16-segment arched wooden deck meshes!
	_bridges.clear()
	var deck_tex := _get_tex("res://assets/concept_a/bridge/bridge_wood_deck.png")
	for bd: Dictionary in _manifest.get("bridges", []):
		var b := Bridge2D.new()
		b.configure_from_dict(bd)
		_bridges.append(b)
		_build_bridge_deck_mesh_2d(b, deck_tex)

	var bath_shader := load(BATH_SHADER_PATH) as Shader
	var tub_shader := load(PRIVATE_TUB_SHADER_PATH) as Shader
	var bath_surf_tex := _get_tex("res://assets/concept_a/onsen/bath_surface.png")
	var wind_shader := load(WIND_SHADER_PATH) as Shader

	# 2. Reconstruct all visible Sprite3D cards from manifest into exact 2D layers
	#    (plus initially-hidden ServedCup / TeaSweetsPlate / ServedBowl props toggled on service!)
	var sprites: Array = _manifest.get("sprites", [])
	for sd: Dictionary in sprites:
		var sp_name: String = str(sd.get("name", ""))
		var path_str: String = str(sd.get("path", ""))
		var is_served_prop := (
			sp_name.begins_with("ServedCup_")
			or sp_name.begins_with("TeaSweetsPlate_")
			or sp_name.begins_with("ServedBowl_")
		)
		if not bool(sd.get("visible", false)) and not is_served_prop:
			continue
		var tex_path: String = str(sd.get("tex", ""))
		if tex_path.is_empty() or tex_path.contains("/bridge/bridge_rail_") or tex_path.ends_with("/bridge_abutments.png"):
			continue
		var tex := _get_tex(tex_path)
		if tex == null:
			continue

		var wp := IsoProjection2D._to_v3(sd.get("pos", [0, 0, 0]))
		var sp_bx := IsoProjection2D._to_v3(sd.get("basis_x", [1, 0, 0]))
		var sp_by := IsoProjection2D._to_v3(sd.get("basis_y", [0, 1, 0]))
		var sp_bz := IsoProjection2D._to_v3(sd.get("basis_z", [0, 0, 1]))
		var scale_3d := IsoProjection2D._to_v3(sd.get("scale", [1, 1, 1]))
		var px_size: float = float(sd.get("pixel_size", 0.01))
		var billboard: int = int(sd.get("billboard", 0))
		var axis: int = int(sd.get("axis", 2))
		var mod_arr: Array = sd.get("modulate", [1, 1, 1, 1])
		var shader_str: String = str(sd.get("shader", ""))

		var xform: Transform2D = proj.compute_sprite_transform_2d(
			sp_bx, sp_by, sp_bz, px_size, scale_3d, billboard, axis
		)

		var sp := Sprite2D.new()
		sp.name = str(sd.get("id", sp_name))
		sp.texture = tex
		sp.centered = bool(sd.get("centered", true))
		sp.flip_h = bool(sd.get("flip_h", false))
		sp.flip_v = bool(sd.get("flip_v", false))
		var off_arr: Array = sd.get("offset", [0, 0])
		sp.offset = Vector2(float(off_arr[0]), -float(off_arr[1]))
		sp.modulate = Color(float(mod_arr[0]), float(mod_arr[1]), float(mod_arr[2]), float(mod_arr[3]))
		sp.hframes = maxi(1, int(sd.get("hframes", 1)))
		sp.vframes = maxi(1, int(sd.get("vframes", 1)))
		sp.frame = clampi(int(sd.get("frame", 0)), 0, sp.hframes * sp.vframes - 1)

		# Apply specialized 2D shaders where appropriate
		if tub_shader != null and shader_str.contains("concept_tub_water"):
			var tm := ShaderMaterial.new()
			tm.shader = tub_shader
			if bath_surf_tex != null:
				tm.set_shader_parameter("water_tex", bath_surf_tex)
			tm.set_shader_parameter("layer_mode", 1 if sp_name == "TubFrontRim" else 0)
			sp.material = tm
			_bath_mats.append(tm)
		elif bath_shader != null and (shader_str.contains("bath") or shader_str.contains("tub_water") or shader_str.contains("koi_pond") or shader_str.contains("water_25d")):
			var bm := ShaderMaterial.new()
			bm.shader = bath_shader
			sp.material = bm
			_bath_mats.append(bm)
		elif _shared_wind_grass != null and (tex_path.contains("grass_patch") or tex_path.contains("bank_fern") or tex_path.contains("azalea") or tex_path.contains("bamboo_leaves")):
			sp.material = _shared_wind_grass
			stats_wind_sprite_count += 1

		# Track rotating watermill wheel (enforce centered pivot)
		if tex_path.contains("mill_wheel"):
			sp.centered = true
			sp.offset = Vector2.ZERO
			_watermill_wheels.append(sp)

		# Choose layer based on role:
		# - Bridge deck & abutments go on BridgeDeckLayer (above river, below Y-sorted guests!)
		# - Ground flats (steps, floor, koi_pond) go on BridgeDeckLayer or low z_index
		# - Bridge rails, buildings, trees, props go in WorldYSort anchored at their ground foot!
		var is_bridge_deck := tex_path.contains("bridge_wood_deck") or tex_path.contains("bridge_abutments") or sp_name.to_lower().contains("deck")
		var is_flat_floor := tex_path.contains("ramen_floor") or tex_path.contains("tea_pavilion_floor") or tex_path.contains("bath_surface") or tex_path.contains("koi_pond") or tex_path.contains("steps")

		var placed_node: Node2D = sp
		if is_bridge_deck:
			sp.transform = xform
			sp.position = proj.world_to_2d(wp)
			_bridge_deck_layer.add_child(sp)
		elif is_flat_floor:
			sp.transform = xform
			sp.position = proj.world_to_2d(wp)
			sp.z_index = -4
			_bridge_deck_layer.add_child(sp)
		else:
			# Foot-anchored wrapper inside WorldYSort!
			# Ground foot (wp.x, 0, wp.z) determines Y-sort order; child holds height offset & xform.
			var anchor := Node2D.new()
			anchor.name = "A_" + sp.name
			var adj: Dictionary = _apply_interior_sprite_adjustments(sp, sp_name, path_str, tex_path, wp, xform)
			var use_wp: Vector3 = adj["wp"] as Vector3
			var use_xform: Transform2D = adj["xform"] as Transform2D
			var foot_y_bias: float = float(adj["foot_y_bias"])
			if sp_name == "private_tub" or sp_name == "TubFrontRim":
				# Align back & front cedar tub passes to the exact same screen center (zero double-rim seam!)
				for pb_key: String in ["private_bath", "private_bath_2", "private_bath_3"]:
					if _facilities.has(pb_key):
						var fp := IsoProjection2D._to_v3(_facilities[pb_key]["pos"])
						if Vector2(wp.x - fp.x, wp.z - fp.z).length() < 1.2:
							use_wp = fp
							break
			if tex_path.contains("bath_rim_back") or sp_name == "private_tub":
				foot_y_bias = -14.0
			elif tex_path.contains("bath_rim_front") or sp_name == "TubFrontRim":
				foot_y_bias = 18.0
			anchor.position = proj.world_ground_to_2d(use_wp.x, use_wp.z) + Vector2(0.0, foot_y_bias)
			sp.transform = use_xform
			sp.position = Vector2(0.0, proj.height_offset_y(use_wp.y) - foot_y_bias)
			anchor.add_child(sp)
			_world_ysort.add_child(anchor)
			placed_node = anchor
		if is_served_prop:
			placed_node.visible = false
			# Only show wagashi sweets on tea table when guest sits; skip duplicate cups/bowls already held by drink/eat sprites!
			if sp_name.begins_with("TeaSweetsPlate_"):
				var seat_n := int(sp_name.get_slice("_", 1)) - 1
				var f_key := "tea_house:%d" % seat_n
				var s_arr: Array = _seat_food_sprites.get(f_key, [])
				s_arr.append(placed_node)
				_seat_food_sprites[f_key] = s_arr

		# Track plot sprites so dynamic construction hides the plot cleanly
		for bid_key: String in FACILITY_NODE_MAP.keys():
			var prefix: String = str(FACILITY_NODE_MAP[bid_key]) + "/ExpansionPlot"
			if path_str.begins_with(prefix):
				var arr: Array = _facility_plot_nodes.get(bid_key, [])
				arr.append(placed_node)
				_facility_plot_nodes[bid_key] = arr
				break

		stats_sprite2d_count += 1


func _build_foliage_and_meshes() -> void:
	var wind_shader := load(WIND_SHADER_PATH) as Shader
	var meshes: Array = _manifest.get("meshes", [])
	for md: Dictionary in meshes:
		if not bool(md.get("visible", false)):
			continue
		var shader_str: String = str(md.get("shader", ""))
		var tex_path: String = str(md.get("tex", ""))
		var m_name: String = str(md.get("name", ""))

		# Reconstruct animated 2.5D foliage & noren meshes as 2D wind-swaying sprites!
		if shader_str.contains("living_vegetation_25d") or shader_str.contains("master_staff_noren") or shader_str.contains("valley_facade"):
			if tex_path.is_empty():
				continue
			var tex := _get_tex(tex_path)
			if tex == null:
				continue
			var wp := IsoProjection2D._to_v3(md.get("pos", [0, 0, 0]))
			var aabb_sz := IsoProjection2D._to_v3(md.get("aabb_size", [2.0, 2.0, 0.1]))
			var sc3 := IsoProjection2D._to_v3(md.get("scale", [1, 1, 1]))
			var world_w: float = maxf(aabb_sz.x * sc3.x, 0.5)
			var world_h: float = maxf(aabb_sz.y * sc3.y, 0.5)
			var tex_sz: Vector2 = tex.get_size()

			var anchor := Node2D.new()
			anchor.name = "M_" + str(md.get("id", m_name))
			anchor.position = proj.world_ground_to_2d(wp.x, wp.z)

			var sp := Sprite2D.new()
			sp.texture = tex
			sp.centered = true
			sp.scale = Vector2(
				(world_w * proj.ppu) / maxf(tex_sz.x, 1.0),
				(world_h * proj.basis_y.y * proj.ppu) / maxf(tex_sz.y, 1.0)
			)
			sp.position = Vector2(0.0, proj.height_offset_y(wp.y + world_h * 0.5))

			if _shared_wind_canopy != null and (shader_str.contains("living_vegetation_25d") or shader_str.contains("noren")):
				sp.material = _shared_wind_canopy if tex_path.contains("canopy") else _shared_wind_grass
				stats_wind_sprite_count += 1

			anchor.add_child(sp)
			_world_ysort.add_child(anchor)
			stats_sprite2d_count += 1

		# Add warm night glow halos for PaperLantern positions
		elif m_name == "PaperLantern":
			var wp := IsoProjection2D._to_v3(md.get("pos", [0, 0, 0]))
			var glow := Sprite2D.new()
			glow.name = "LanternGlow"
			glow.texture = GuestActor2D._get_shadow_texture()
			glow.modulate = Color(1.0, 0.78, 0.36, 0.0)
			glow.scale = Vector2(2.8, 2.8)
			glow.position = proj.world_to_2d(wp)
			var bm := CanvasItemMaterial.new()
			bm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			glow.material = bm
			_effects_layer.add_child(glow)
			_night_glow_sprites.append(glow)


func _build_steam_and_koi() -> void:
	# Hot spring steam CPUParticles2D over Main Onsen & Private Baths
	var steam_tex := _get_tex("res://assets/concept_a/terrain/steam.png")
	if steam_tex == null:
		steam_tex = GuestActor2D._get_shadow_texture()
	for bid: String in ["main_onsen", "private_bath"]:
		if not _facilities.has(bid):
			continue
		var fpos := IsoProjection2D._to_v3(_facilities[bid].get("soak_pos", _facilities[bid].get("pos", [0, 0, 0])))
		var p := CPUParticles2D.new()
		p.name = "Steam2D_" + bid
		p.position = proj.world_to_2d(fpos + Vector3(0.0, 0.5, 0.0))
		p.texture = steam_tex
		p.amount = 10
		p.lifetime = 3.2
		p.preprocess = 1.2
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		p.emission_rect_extents = Vector2(68.0, 26.0)
		p.direction = Vector2(0.15, -1.0)
		p.spread = 18.0
		p.gravity = Vector2(4.0, -14.0)
		p.initial_velocity_min = 12.0
		p.initial_velocity_max = 24.0
		p.scale_amount_min = 0.25
		p.scale_amount_max = 0.55
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
		grad.colors = PackedColorArray([
			Color(1, 1, 1, 0.0),
			Color(1, 0.99, 0.96, 0.28),
			Color(1, 1, 1, 0.0),
		])
		p.color_ramp = grad
		_effects_layer.add_child(p)


func _setup_decor_and_hud() -> void:
	decor_manager = DecorManager2D.new()
	decor_manager.name = "DecorManager"
	add_child(decor_manager)
	decor_manager.setup(self, proj, _world_ysort, _bridge_deck_layer, _shared_wind_grass)
	decor_manager.decor_changed.connect(_on_decor_changed)

	var hud_script = load("res://scripts/a2/concept_hud.gd")
	if hud_script != null:
		yumori_ui = CanvasLayer.new()
		yumori_ui.name = "YumoriUI"
		yumori_ui.layer = 35
		yumori_ui.set_script(hud_script)
		add_child(yumori_ui)


func _spawn_guests(count: int, base_seed: int) -> void:
	for g_old: GuestActor2D in _guests:
		if is_instance_valid(g_old):
			g_old.release_all_resources()
			g_old.queue_free()
	_guests.clear()
	for i: int in range(count):
		var sp_id: String = CONCEPT_GUESTS[i % CONCEPT_GUESTS.size()]
		var start_pos: Vector3
		if i == 0:
			start_pos = paths.entrance_pos
		elif i < _wander_points.size():
			start_pos = _wander_points[(i * 3) % _wander_points.size()]
		else:
			start_pos = paths.entrance_pos + Vector3(float(i % 5 - 2) * 1.1, 0.0, float((i / 5) % 3) * 0.9)
		start_pos = paths.snap(start_pos)
		start_pos.y = sample_terrain_height(start_pos)
		var g := GuestActor2D.new()
		var ok: bool = g.setup(
			"guest_%d_%s" % [i + 1, sp_id],
			sp_id,
			start_pos,
			proj,
			_bridges,
			_river_segments,
			_facilities,
			_wander_points,
			Callable(self, "sample_terrain_height"),
			base_seed + i,
			paths,
			facility_registry,
			spatial_hash
		)
		if ok:
			g.service_completed.connect(_on_guest_service_completed)
			g.service_started.connect(_on_guest_service_started)
			g.service_ended.connect(_on_guest_service_ended)
			_world_ysort.add_child(g)
			_guests.append(g)


func _on_guest_service_started(_gid: String, bid: String, seat_idx: int) -> void:
	var key := "%s:%d" % [bid, seat_idx]
	for n in _seat_food_sprites.get(key, []):
		if is_instance_valid(n):
			(n as Node2D).visible = true


func _on_guest_service_ended(_gid: String, bid: String, seat_idx: int) -> void:
	var key := "%s:%d" % [bid, seat_idx]
	for n in _seat_food_sprites.get(key, []):
		if is_instance_valid(n):
			(n as Node2D).visible = false


func set_guest_count(count: int, base_seed: int = 575) -> void:
	_spawn_guests(maxi(1, count), base_seed)


func _sync_saved_buildings_from_manager() -> void:
	var bmgr := get_node_or_null("/root/BuildingManager")
	if bmgr == null or not bmgr.has_method("get_building"):
		return
	for bid: String in _facilities.keys():
		var bd = bmgr.call("get_building", bid)
		if bd != null and bd.has_method("is_unlocked_and_active") and bool(bd.call("is_unlocked_and_active")):
			var f: Dictionary = _facilities[bid] as Dictionary
			if not bool(f.get("built_visible", false)):
				f["built_visible"] = true
				f["plot_visible"] = false
				_facilities[bid] = f
				_spawn_built_facility_sprites(bid, false)
	_manifest["facilities"] = _facilities


func _spawn_built_facility_sprites(bid: String, as_preview: bool, can_build: bool = true) -> Array[Node2D]:
	var spawned: Array[Node2D] = []
	var node_prefix: String = str(FACILITY_NODE_MAP.get(bid, ""))
	if node_prefix.is_empty():
		return spawned
	if not as_preview:
		# Hide plot sprites for this facility
		for pn in _facility_plot_nodes.get(bid, []):
			if is_instance_valid(pn):
				(pn as Node2D).visible = false
		if _facility_built_nodes.has(bid):
			return _facility_built_nodes[bid]

	var bath_shader := load(BATH_SHADER_PATH) as Shader
	var tub_shader := load(PRIVATE_TUB_SHADER_PATH) as Shader
	var bath_surf_tex := _get_tex("res://assets/concept_a/onsen/bath_surface.png")
	var plot_prefix := node_prefix + "/ExpansionPlot"
	var sprites: Array = _manifest.get("sprites", [])
	for sd: Dictionary in sprites:
		var path_str: String = str(sd.get("path", ""))
		if not path_str.begins_with(node_prefix + "/") or path_str.begins_with(plot_prefix):
			continue
		if bool(sd.get("visible", false)) and not as_preview:
			continue
		var tex_path: String = str(sd.get("tex", ""))
		if tex_path.is_empty():
			continue
		var tex := _get_tex(tex_path)
		if tex == null:
			continue
		var wp := IsoProjection2D._to_v3(sd.get("pos", [0, 0, 0]))
		var sp_bx := IsoProjection2D._to_v3(sd.get("basis_x", [1, 0, 0]))
		var sp_by := IsoProjection2D._to_v3(sd.get("basis_y", [0, 1, 0]))
		var sp_bz := IsoProjection2D._to_v3(sd.get("basis_z", [0, 0, 1]))
		var scale_3d := IsoProjection2D._to_v3(sd.get("scale", [1, 1, 1]))
		var px_size: float = float(sd.get("pixel_size", 0.01))
		var billboard: int = int(sd.get("billboard", 0))
		var axis: int = int(sd.get("axis", 2))
		var mod_arr: Array = sd.get("modulate", [1, 1, 1, 1])
		var shader_str: String = str(sd.get("shader", ""))
		var xform: Transform2D = proj.compute_sprite_transform_2d(sp_bx, sp_by, sp_bz, px_size, scale_3d, billboard, axis)

		var sp := Sprite2D.new()
		sp.name = ("Prev_" if as_preview else "Built_") + str(sd.get("id", sd.get("name", bid)))
		sp.texture = tex
		sp.centered = bool(sd.get("centered", true))
		sp.flip_h = bool(sd.get("flip_h", false))
		sp.flip_v = bool(sd.get("flip_v", false))
		var off_arr: Array = sd.get("offset", [0, 0])
		sp.offset = Vector2(float(off_arr[0]), -float(off_arr[1]))
		if as_preview:
			sp.modulate = Color(0.68, 1.0, 0.72, 0.72) if can_build else Color(1.0, 0.54, 0.48, 0.70)
		else:
			sp.modulate = Color(float(mod_arr[0]), float(mod_arr[1]), float(mod_arr[2]), float(mod_arr[3]))
		sp.hframes = maxi(1, int(sd.get("hframes", 1)))
		sp.vframes = maxi(1, int(sd.get("vframes", 1)))
		sp.frame = clampi(int(sd.get("frame", 0)), 0, sp.hframes * sp.vframes - 1)
		var sd_name: String = str(sd.get("name", ""))
		if not as_preview and tub_shader != null and shader_str.contains("concept_tub_water"):
			var tm := ShaderMaterial.new()
			tm.shader = tub_shader
			if bath_surf_tex != null:
				tm.set_shader_parameter("water_tex", bath_surf_tex)
			tm.set_shader_parameter("layer_mode", 1 if sd_name == "TubFrontRim" else 0)
			sp.material = tm
			_bath_mats.append(tm)
		elif not as_preview and bath_shader != null and (shader_str.contains("bath") or shader_str.contains("tub_water")):
			var bm := ShaderMaterial.new()
			bm.shader = bath_shader
			sp.material = bm
			_bath_mats.append(bm)

		var is_flat := tex_path.contains("ramen_floor") or tex_path.contains("tea_pavilion_floor") or tex_path.contains("bath_surface") or tex_path.contains("steps")
		if is_flat and not as_preview:
			sp.transform = xform
			sp.position = proj.world_to_2d(wp)
			sp.z_index = -4
			_bridge_deck_layer.add_child(sp)
			spawned.append(sp)
		else:
			var anchor := Node2D.new()
			anchor.name = ("PrevA_" if as_preview else "BuiltA_") + sp.name
			var adj: Dictionary = _apply_interior_sprite_adjustments(sp, sd_name, path_str, tex_path, wp, xform)
			var use_wp: Vector3 = adj["wp"] as Vector3
			var use_xform: Transform2D = adj["xform"] as Transform2D
			var b_bias: float = float(adj["foot_y_bias"])
			if not as_preview:
				if sd_name == "private_tub" or sd_name == "TubFrontRim":
					if _facilities.has(bid):
						use_wp = IsoProjection2D._to_v3(_facilities[bid]["pos"])
				if sd_name == "private_tub" or tex_path.contains("bath_rim_back"):
					b_bias = -14.0
				elif sd_name == "TubFrontRim" or tex_path.contains("bath_rim_front"):
					b_bias = 18.0
			anchor.position = proj.world_ground_to_2d(use_wp.x, use_wp.z) + Vector2(0.0, b_bias)
			if as_preview:
				anchor.z_index = 5
			sp.transform = use_xform
			sp.position = Vector2(0.0, proj.height_offset_y(use_wp.y) - b_bias)
			anchor.add_child(sp)
			_world_ysort.add_child(anchor)
			spawned.append(anchor)
	if not as_preview:
		_facility_built_nodes[bid] = spawned
	return spawned


func show_building_preview(bid: String) -> bool:
	clear_building_preview()
	if not _facilities.has(bid) or bool((_facilities[bid] as Dictionary).get("built_visible", false)):
		return false
	var bmgr := get_node_or_null("/root/BuildingManager")
	var can_build := true
	if bmgr != null and bmgr.has_method("can_construct"):
		can_build = bool(bmgr.call("can_construct", bid))
	_building_preview_bid = bid
	_building_preview_nodes = _spawn_built_facility_sprites(bid, true, can_build)
	return not _building_preview_nodes.is_empty()


func clear_building_preview() -> void:
	for n: Node2D in _building_preview_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_building_preview_nodes.clear()
	_building_preview_bid = ""


func build_facility_dynamic(bid: String) -> bool:
	## Dynamically constructs/unlocks a facility at runtime, spawns its real sprites & staff,
	## rebuilds ResortPaths cleanly, updates FacilityRegistry3D, and safely re-routes walkers!
	if not _facilities.has(bid):
		return false
	if _building_preview_bid == bid:
		clear_building_preview()
	var f: Dictionary = _facilities[bid] as Dictionary
	f["built_visible"] = true
	f["plot_visible"] = false
	_facilities[bid] = f
	_manifest["facilities"] = _facilities
	_spawn_built_facility_sprites(bid, false)
	_spawn_facility_staff(bid)
	if bid == "tea_house_2":
		_ensure_tea2_served_sweets()
	rebuild_navigation_dynamic()
	if facility_registry != null:
		_register_single_facility(bid, f)
		facility_registry.set_facility_unlocked(bid, true)
	return true


func rebuild_navigation_dynamic() -> void:
	var extra_obs: Array = decor_manager.get_collider_obstacles() if decor_manager != null else []
	paths.build(_manifest, _bridges, extra_obs)
	for g: GuestActor2D in _guests:
		if is_instance_valid(g):
			g.notify_navigation_rebuilt()


func _on_decor_changed() -> void:
	rebuild_navigation_dynamic()


func _setup_facility_registry() -> void:
	if facility_registry == null:
		facility_registry = FacilityRegistry3D.new()
		facility_registry.name = "FacilityRegistry3D"
		add_child(facility_registry)
	facility_registry.clear_all()
	for bid: String in _facilities.keys():
		_register_single_facility(bid, _facilities[bid] as Dictionary)


func _register_single_facility(bid: String, info: Dictionary) -> void:
	var fpos := IsoProjection2D._to_v3(info.get("pos", [0, 0, 0]))
	var soak_pos := IsoProjection2D._to_v3(info.get("soak_pos", info.get("pos", [0, 0, 0])))
	var entry_p: Vector3 = paths.entries.get(bid, paths.snap(fpos + Vector3(0.0, 0.0, 2.5))) as Vector3
	var exit_p: Vector3 = paths.exits.get(bid, entry_p) as Vector3
	var q_list: Array = paths.queues.get(bid, [entry_p]) as Array
	var ftype: String = str(info.get("type", bid))
	var unlocked: bool = bool(info.get("built_visible", false))

	var slots: Array[Dictionary] = []
	if _interiors.has(bid):
		slots = (_interiors[bid] as FacilityInterior2D).to_registry_slots()
	else:
		# Fallback only if a brand-new facility ID is missing from facility_interiors.json
		slots.append({"pos": entry_p, "face_pos": fpos, "surface_height": 0.0, "anim": "idle", "seat_idx": 0, "sort_bias_px": 0.0})

	facility_registry.register_facility({
		"instance_id": bid,
		"facility_type": ftype,
		"service_point_id": "service_" + bid,
		"display_name": bid,
		"world_pos": fpos,
		"entrance_pos": entry_p,
		"exit_pos": exit_p,
		"queue_positions": q_list,
		"service_slots": slots,
		"unlocked": unlocked,
		"operational": unlocked,
		"reachable": paths.entries.has(bid),
	})


func _process(delta: float) -> void:
	if get_tree() != null and get_tree().paused:
		return
	var dt: float = minf(delta, 0.05)
	sim_time += dt

	# Continuous wind gust curve matching WindManager
	_wind_strength = clampf(0.55 + (0.5 + 0.5 * sin(sim_time * 0.22 * TAU)) * 0.25, 0.0, 2.0)

	if _river_mat != null:
		_river_mat.set_shader_parameter("sim_time", sim_time)
		_river_mat.set_shader_parameter("night_factor", night_factor)
	for wm: ShaderMaterial in _wind_mats:
		if is_instance_valid(wm):
			wm.set_shader_parameter("sim_time", sim_time)
			wm.set_shader_parameter("wind_strength", _wind_strength)
	for bm: ShaderMaterial in _bath_mats:
		if is_instance_valid(bm):
			bm.set_shader_parameter("sim_time", sim_time)
			bm.set_shader_parameter("night_factor", night_factor)
	for wheel: Sprite2D in _watermill_wheels:
		if is_instance_valid(wheel):
			wheel.rotation += dt * 0.75
	_staff_anim_acc += dt
	if _staff_anim_acc >= 0.28:
		_staff_anim_acc = 0.0
		for st: Sprite2D in _staff_sprites:
			if is_instance_valid(st) and st.hframes > 1:
				st.frame = (st.frame + 1) % st.hframes
	if debug_interior_overlay and _debug_overlay_ctrl != null:
		_debug_overlay_ctrl.queue_redraw()

	# Rebuild O(N) spatial hash once per frame for local crowd avoidance
	spatial_hash.clear()
	for g: GuestActor2D in _guests:
		if is_instance_valid(g):
			spatial_hash.insert(g, g.world_pos)

	# Tick bridges, live guests, and D5.7.7 living environment (camera-culled)
	for b: Bridge2D in _bridges:
		b.tick(dt)
	for g: GuestActor2D in _guests:
		if is_instance_valid(g):
			g.tick(delta)
	var cam_rect_2d := _get_visible_2d_rect()
	_polish.modal_open = yumori_ui != null and yumori_ui.has_method("is_popup_open") and bool(yumori_ui.call("is_popup_open"))
	_polish.tick(dt, sim_time, cam_rect_2d, night_factor)

	# Day/night cycle
	if auto_advance_time and cycle_duration_sec > 0.0:
		time_normalized = fposmod(time_normalized + dt / cycle_duration_sec, 1.0)
		_apply_day_night(time_normalized)


func set_time_normalized(t: float) -> void:
	time_normalized = fposmod(t, 1.0)
	_apply_day_night(time_normalized)


func _apply_day_night(t: float) -> void:
	# Match HybridEnvironment3D phase_weights (2:7:3:3) -> dawn 0..0.133, day 0.133..0.60, dusk 0.60..0.80, night 0.80..1.0
	var mod_color := Color(1.0, 1.0, 1.0, 1.0)
	if t < 0.133:
		var k := t / 0.133
		night_factor = 1.0 - k
		mod_color = Color(0.76, 0.78, 0.90).lerp(Color(1.0, 0.96, 0.90), k)
	elif t < 0.60:
		night_factor = 0.0
		mod_color = Color(1.0, 1.0, 1.0)
	elif t < 0.80:
		var k := (t - 0.60) / 0.20
		night_factor = k
		mod_color = Color(1.0, 0.95, 0.86).lerp(Color(0.62, 0.66, 0.82), k)
	else:
		night_factor = 1.0
		mod_color = Color(0.58, 0.63, 0.80)

	if _day_night_modulate != null:
		_day_night_modulate.color = mod_color
	for glow: Sprite2D in _night_glow_sprites:
		if is_instance_valid(glow):
			glow.modulate.a = clampf(night_factor * 0.55, 0.0, 0.55)


func _on_ground_tapped(world_pos: Vector3, _screen_pos: Vector2) -> void:
	if yumori_ui != null and yumori_ui.has_method("is_popup_open") and bool(yumori_ui.call("is_popup_open")):
		return
	var best_bid: String = ""
	var best_dist: float = 3.4
	for bid: String in _facilities.keys():
		var info: Dictionary = _facilities[bid]
		var fpos := IsoProjection2D._to_v3(info.get("pos", [0, 0, 0]))
		var d: float = Vector2(world_pos.x - fpos.x, world_pos.z - fpos.z).length()
		var r: float = float(info.get("tap_radius", 2.8))
		if d < r and d < best_dist:
			best_dist = d
			best_bid = bid
	if not best_bid.is_empty() and yumori_ui != null and yumori_ui.has_method("open_facility_card"):
		var finfo: Dictionary = _facilities[best_bid] as Dictionary
		if not bool(finfo.get("built_visible", false)):
			show_building_preview(best_bid)
		yumori_ui.call("open_facility_card", best_bid)
	elif not _building_preview_bid.is_empty():
		clear_building_preview()


func _on_ground_long_pressed(_world_pos: Vector3, screen_pos: Vector2) -> void:
	if yumori_ui != null and yumori_ui.has_method("is_popup_open") and bool(yumori_ui.call("is_popup_open")):
		return
	if decor_manager == null or decor_manager.is_preview_active():
		return
	var iid := decor_manager.pick_placed_at_screen(screen_pos)
	if not iid.is_empty() and yumori_ui != null and yumori_ui.has_method("_open_garden"):
		var did := str((decor_manager.records[iid] as Dictionary).get("id", ""))
		yumori_ui.call("_open_garden", did, iid, "", false)


func _on_camera_interacted(kind: String) -> void:
	var tut := get_node_or_null("/root/TutorialManager")
	if tut != null and tut.has_method("notify_camera_interacted"):
		tut.call("notify_camera_interacted", kind)


func _on_guest_service_completed(guest_id: String, building_id: String, world_pos: Vector3, custom_tx_id: String = "") -> void:
	_facility_visit_seq += 1
	var visit_id := custom_tx_id if not custom_tx_id.is_empty() else "v2d_%d_%s" % [_facility_visit_seq, guest_id]
	var econ := get_node_or_null("/root/EconomyManager")
	var bmgr := get_node_or_null("/root/BuildingManager")
	var amount: int = 25
	if bmgr != null and bmgr.has_method("get_building_income"):
		amount = maxi(10, int(bmgr.call("get_building_income", building_id)))
	if econ != null and econ.has_method("add_currency_bn"):
		var paid: bool = bool(econ.call("add_currency_bn", "coins", BigNumber.from_int(amount), "service_" + building_id, visit_id))
		if paid:
			_reward_paid_count += 1
			_spawn_reward_float(world_pos, "+%d" % amount)
	var tut := get_node_or_null("/root/TutorialManager")
	if tut != null and tut.has_method("notify_event"):
		if building_id.begins_with("main_onsen") or building_id.begins_with("private_bath"):
			tut.call("notify_event", "onsen_used")
		tut.call("notify_event", "revenue_earned")


func _build_bridge_deck_mesh_2d(b: Bridge2D, deck_tex: Texture2D) -> void:
	var steps := 16
	var half_w: float = b.deck_width * 0.5
	var span_eff: float = b.span_length
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps)
		var lx: float = (t - 0.5) * span_eff
		# Extend far deck edge by 0.07m so it seats flush beneath the far railing (zero water gap!)
		var p_far: Vector3 = b.local_xz_to_world(lx, -half_w - 0.07)
		var p_near: Vector3 = b.local_xz_to_world(lx, half_w + 0.03)
		verts.append(proj.world_to_2d(p_far))
		verts.append(proj.world_to_2d(p_near))
		# Sample the painted wood, excluding alpha padding and source perspective.
		# The 3D arch is already applied to the vertices by local_xz_to_world.
		var bend := pow(t * 2.0 - 1.0, 2.0)
		uvs.append(Vector2(lerpf(178, 848, t) / 1024.0, (79 + 60 * bend) / 512.0))
		uvs.append(Vector2(lerpf(109, 915, t) / 1024.0, (415 + 58 * bend) / 512.0))
		if i > 0:
			var base := (i - 1) * 2
			indices.append(base)
			indices.append(base + 1)
			indices.append(base + 2)
			indices.append(base + 1)
			indices.append(base + 3)
			indices.append(base + 2)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance2D.new()
	mi.name = "Deck2D_" + b.id
	mi.mesh = mesh
	mi.texture = deck_tex
	_bridge_deck_layer.add_child(mi)
	_build_edge(b, -1.0, "far")
	_build_edge(b, 1.0, "near")


func _build_edge(b: Bridge2D, side: float, label: String) -> void:
	var tex := _get_tex("res://assets/concept_a/bridge/bridge_rail_" + label + ".png")
	if tex == null:
		return
	# Register the centres of the painted post feet, not the transparent canvas.
	var front := side > 0.0
	var left := 154.0 if front else 195.0
	var right := 870.0 if front else 829.0
	var bottom := 464.0 if front else 234.0
	var height := 244.0 if front else 214.0
	var sag := 70.0 if front else 55.0
	var anchor := Node2D.new()
	anchor.name = b.id + "_" + label
	var z := side * b.deck_width * 0.5
	var start := proj.world_to_2d(b.local_xz_to_world(-b.span_length * 0.5, z))
	var end_pt := proj.world_to_2d(b.local_xz_to_world(b.span_length * 0.5, z))
	anchor.position = (start + end_pt) * 0.5
	anchor.position.y += side * (absf(end_pt.y - start.y) * 0.5 + 1.0)
	_world_ysort.add_child(anchor)
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in range(-1, 18):
		var t := float(i) / 16.0
		var x := lerpf(left, right, t)
		var foot := proj.world_to_2d(b.local_xz_to_world((t - 0.5) * b.span_length, z))
		var curve := sag * (1.0 - pow(clampf(t, 0.0, 1.0) * 2.0 - 1.0, 2.0))
		for y in [0.0, 512.0]:
			var rise := (bottom - curve - float(y)) / height
			verts.append(foot - anchor.position + Vector2(0, proj.height_offset_y(rise * 1.08)))
			uvs.append(Vector2(x / 1024.0, float(y) / 512.0))
		if i >= 0:
			var k := i * 2
			indices.append_array(PackedInt32Array([k, k+1, k+2, k+1, k+3, k+2]))
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = verts
	data[Mesh.ARRAY_TEX_UV] = uvs
	data[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	var rail := MeshInstance2D.new()
	rail.texture = tex
	rail.mesh = mesh
	anchor.add_child(rail)


func _spawn_reward_float(world_pos: Vector3, text_val: String) -> void:
	var lbl := Label.new()
	lbl.text = text_val
	lbl.position = proj.world_to_2d(world_pos + Vector3(0.0, 1.8, 0.0)) + Vector2(-18.0, -10.0)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.42))
	lbl.add_theme_color_override("font_outline_color", Color(0.32, 0.18, 0.08))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.add_theme_font_size_override("font_size", 22)
	_effects_layer.add_child(lbl)
	var tw := create_tween()
	tw.tween_property(lbl, "position:y", lbl.position.y - 44.0, 0.95)
	tw.parallel().tween_property(lbl, "modulate:a", 0.0, 0.95)
	tw.tween_callback(lbl.queue_free)


func _connect_manager_signals() -> void:
	var tut := get_node_or_null("/root/TutorialManager")
	if tut != null and tut.has_signal("tutorial_focus_requested"):
		tut.connect("tutorial_focus_requested", _on_tutorial_focus)
	var bmgr := get_node_or_null("/root/BuildingManager")
	if bmgr != null and bmgr.has_signal("building_constructed") and not bmgr.is_connected("building_constructed", _on_building_constructed):
		bmgr.connect("building_constructed", _on_building_constructed)


func _on_building_constructed(bid: String) -> void:
	build_facility_dynamic(bid)
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("save_current_state"):
		gm.call("save_current_state")


func _on_tutorial_focus(target_key: String) -> void:
	if _facilities.has(target_key) and camera_rig != null:
		var fpos := IsoProjection2D._to_v3(_facilities[target_key].get("pos", [0, 0, 0]))
		camera_rig.focus_world_position(fpos, false, 0.45)


func sample_terrain_height(wp: Vector3) -> float:
	if _terrain_heights.is_empty():
		return 0.0
	var h_min: float = float(_terrain_heights.get("min", -36))
	var h_step: float = maxf(float(_terrain_heights.get("step", 2)), 0.1)
	var grid: Array = _terrain_heights.get("grid", [])
	if grid.is_empty():
		return 0.0
	var gx: int = clampi(int(roundf((wp.x - h_min) / h_step)), 0, (grid[0] as Array).size() - 1)
	var gz: int = clampi(int(roundf((wp.z - h_min) / h_step)), 0, grid.size() - 1)
	return float((grid[gz] as Array)[gx])


func get_active_guest_count() -> int:
	return _guests.size()


func get_bridges() -> Array[Bridge2D]:
	return _bridges


func get_guests() -> Array[GuestActor2D]:
	return _guests


func focus_vip(_gid: String) -> bool:
	return false


func _audit_zero_3d() -> void:
	var root_node: Node = get_tree().root if get_tree() != null else self
	audit_cam3d = root_node.find_children("*", "Camera3D", true, false).size()
	audit_mesh3d = root_node.find_children("*", "MeshInstance3D", true, false).size()
	audit_svp3d = 0
	for svp in root_node.find_children("*", "SubViewport", true, false):
		if not (svp as SubViewport).disable_3d:
			audit_svp3d += 1
	print("Y2D_AUDIT cam3d=%d mesh3d=%d svp3d=%d disable_3d=%s sprites=%d wind=%d tiles=%d guests=%d bank=%d rim=%d lanterns=%d koi=%d petals=%d ripples=%d shadows=%d" % [
		audit_cam3d, audit_mesh3d, audit_svp3d, str(get_viewport().disable_3d),
		stats_sprite2d_count, stats_wind_sprite_count, stats_tile_count, _guests.size(),
		_polish.stats_bank_props, _polish.stats_rim_props, _polish.stats_lanterns,
		_polish.stats_koi, _polish.stats_petals, _polish.stats_ripples, _polish.stats_shadows
	])


func _get_visible_2d_rect() -> Rect2:
	if camera_rig == null or camera_rig.camera == null:
		return Rect2(-1200.0, -1200.0, 2400.0, 2400.0)
	var vp := get_viewport().get_visible_rect().size
	var zm: float = maxf(camera_rig.camera.zoom.x, 0.001)
	var sz: Vector2 = vp / zm
	return Rect2(camera_rig.camera.position - sz * 0.5, sz)


func _apply_interior_sprite_adjustments(sp: Sprite2D, sp_name: String, path_str: String, tex_path: String, wp: Vector3, xform: Transform2D) -> Dictionary:
	var use_wp := wp
	var use_xform := xform
	var foot_y_bias: float = 0.0
	var is_tea1 := path_str.contains("WalkableTeaPavilion3D")
	var is_tea2 := path_str.contains("TeaGazebo2_A2")
	var is_ramen1 := path_str.contains("WalkableRamenKitchen3D")
	var is_ramen2 := path_str.contains("RamenStall2_A2")

	# 1. Tea House & Tea House 2 — rectangular tea_brew_counter.png for brew station, round chabudai table.png for guests
	if (is_tea1 or is_tea2) and tex_path.ends_with("/service_table.png"):
		var bid := "tea_house" if is_tea1 else "tea_house_2"
		if sp_name == "service_table":
			var brew_tbl := _get_tex(TEA_BREW_COUNTER_TEX)
			if brew_tbl != null:
				sp.texture = brew_tbl
				sp.centered = true
				# 512x384 with pivot (256, 352) -> offset.y = -(352 - 192) = -160
				sp.offset = Vector2(0.0, -160.0)
				var bsc := 0.255 if is_tea1 else 0.225
				use_xform = Transform2D(0.0, Vector2(bsc, bsc), 0.0, Vector2.ZERO)
		else:
			var clean_tbl := _get_tex(TEA_CHABUDAI_TEX)
			if clean_tbl != null:
				sp.texture = clean_tbl
				sp.centered = true
				sp.offset = Vector2(0.0, -142.0)
				var sc := 0.255 if is_tea1 else 0.225
				use_xform = Transform2D(0.0, Vector2(sc, sc), 0.0, Vector2.ZERO)
			if _interiors.has(bid):
				var fi: FacilityInterior2D = _interiors[bid]
				if fi.has_table:
					use_wp = Vector3(fi.table_center.x, fi.floor_y, fi.table_center.z)
		foot_y_bias = 0.0

	# 2. Tea House cushions — snap visual cushion to exact FacilityInterior2D seat world_pos & sort beneath guest
	elif sp_name == "TeaCushion_1" or sp_name == "TeaCushion_2" or sp_name == "Tea2Cushion_1" or sp_name == "Tea2Cushion_2":
		var bid := "tea_house" if is_tea1 else "tea_house_2"
		var sidx := 0 if sp_name.ends_with("_1") else 1
		if _interiors.has(bid):
			var seat = (_interiors[bid] as FacilityInterior2D).get_seat(sidx)
			if seat != null:
				use_wp = Vector3(seat.world_pos.x, seat.world_pos.y + 0.04, seat.world_pos.z)
		foot_y_bias = -6.0

	# 3. Tea House tabletop props — seat flush onto brew/customer tabletops (zero floating!)
	elif (is_tea1 or is_tea2) and (
		sp_name == "Life_kettle"
		or sp_name == "Life_dango"
		or sp_name == "tea_tray"
		or sp_name == "tea_kettle_hinged"
		or sp_name.begins_with("TeaProp_")
		or sp_name.begins_with("Tea2Prop_")
		or sp_name.begins_with("TeaSweetsPlate_")
		or sp_name == "Tea2Cup_0"
		or sp_name == "Tea2SweetsPlate_0"
	):
		var bid := "tea_house" if is_tea1 else "tea_house_2"
		if sp_name == "Life_dango" and _interiors.has(bid) and (_interiors[bid] as FacilityInterior2D).has_table:
			var tc: Vector3 = (_interiors[bid] as FacilityInterior2D).table_center
			use_wp = Vector3(tc.x + 0.05, 0.50, tc.z - 0.05)
		elif sp_name.begins_with("TeaSweetsPlate_") and _interiors.has(bid):
			var sw_tex := _get_tex(TEA_SERVED_SWEETS_TEX)
			if sw_tex != null:
				sp.texture = sw_tex
				sp.centered = true
				# 256x256 with pivot (128, 224) -> offset.y = -96
				sp.offset = Vector2(0.0, -96.0)
				use_xform = Transform2D(0.0, Vector2(0.115, 0.115), 0.0, Vector2.ZERO)
			var sidx := int(sp_name.get_slice("_", 1)) - 1
			var seat = (_interiors[bid] as FacilityInterior2D).get_seat(sidx)
			if seat != null and seat.has_food_anchor:
				use_wp = Vector3(seat.food_anchor.x, 0.46, seat.food_anchor.z)
			return {"wp": use_wp, "xform": use_xform, "foot_y_bias": 10.0}
		else:
			use_wp.y = 0.62
		sp.offset = Vector2(0.0, clampf(sp.offset.y, -95.0, 0.0))
		foot_y_bias = 10.0

	# 4. Ramen stools — always sort cleanly underneath seated animal (animal has sort_bias_px = +4, surface_height = 0.28m)
	elif (is_ramen1 or is_ramen2) and (sp_name.begins_with("Stool_") or tex_path.contains("ramen_stool")):
		foot_y_bias = -6.0

	return {"wp": use_wp, "xform": use_xform, "foot_y_bias": foot_y_bias}


func _spawn_all_built_facility_staff() -> void:
	for bid: String in FACILITY_STAFF_TEX.keys():
		if _facilities.has(bid) and bool((_facilities[bid] as Dictionary).get("built_visible", false)):
			_spawn_facility_staff(bid)
	if _facilities.has("tea_house_2") and bool((_facilities["tea_house_2"] as Dictionary).get("built_visible", false)):
		_ensure_tea2_served_sweets()


func _ensure_tea2_served_sweets() -> void:
	if _seat_food_sprites.has("tea_house_2:0") or not _interiors.has("tea_house_2"):
		return
	var sw_tex := _get_tex(TEA_SERVED_SWEETS_TEX)
	if sw_tex == null:
		return
	var fi: FacilityInterior2D = _interiors["tea_house_2"]
	for s in fi.seats:
		if not s.has_food_anchor:
			continue
		var anchor := Node2D.new()
		anchor.name = "A_Tea2SweetsServed_%d" % (int(s.seat_idx) + 1)
		var wp: Vector3 = Vector3(s.food_anchor.x, 0.46, s.food_anchor.z)
		var bias: float = 10.0
		anchor.position = proj.world_ground_to_2d(wp.x, wp.z) + Vector2(0.0, bias)
		var sp := Sprite2D.new()
		sp.texture = sw_tex
		sp.centered = true
		sp.offset = Vector2(0.0, -96.0)
		sp.scale = Vector2(0.105, 0.105)
		sp.position = Vector2(0.0, proj.height_offset_y(wp.y) - bias)
		anchor.add_child(sp)
		anchor.visible = false
		_world_ysort.add_child(anchor)
		_seat_food_sprites["tea_house_2:%d" % int(s.seat_idx)] = [anchor]


func _spawn_facility_staff(bid: String) -> void:
	if _staff_spawned.has(bid) or not FACILITY_STAFF_TEX.has(bid) or not _interiors.has(bid):
		return
	var tex := _get_tex(str(FACILITY_STAFF_TEX[bid]))
	if tex == null:
		return
	var fi: FacilityInterior2D = _interiors[bid]
	var anchor := Node2D.new()
	anchor.name = "Staff2D_" + bid
	var swp := fi.staff_anchor
	# Bias slightly behind counter/table so staff stands cleanly behind the counter!
	var staff_bias: float = -4.0
	anchor.position = proj.world_ground_to_2d(swp.x, swp.z) + Vector2(0.0, staff_bias)

	var shadow := Sprite2D.new()
	shadow.texture = GuestActor2D._get_shadow_texture()
	shadow.modulate = Color(0.18, 0.14, 0.10, 0.30)
	shadow.scale = Vector2(0.55, 0.30)
	shadow.position = Vector2(0.0, proj.height_offset_y(swp.y) - staff_bias)
	shadow.z_index = -1
	anchor.add_child(shadow)

	var sp := Sprite2D.new()
	sp.name = "StaffSprite"
	sp.texture = tex
	sp.hframes = 4
	sp.vframes = 1
	sp.frame = 0
	sp.centered = true
	var sc_2d: float = 0.0058 * proj.ppu
	sp.scale = Vector2(sc_2d, sc_2d * proj.basis_y.y)
	sp.offset = Vector2(0.0, -112.0)
	sp.position = Vector2(0.0, proj.height_offset_y(swp.y) - staff_bias)
	anchor.add_child(sp)
	_world_ysort.add_child(anchor)
	_staff_sprites.append(sp)
	_staff_spawned[bid] = anchor


func set_debug_interior_overlay(enabled: bool) -> void:
	debug_interior_overlay = enabled
	if enabled and _debug_overlay_canvas == null:
		_debug_overlay_canvas = CanvasLayer.new()
		_debug_overlay_canvas.name = "QAInteriorDebugLayer"
		_debug_overlay_canvas.layer = 34
		add_child(_debug_overlay_canvas)
		_debug_overlay_ctrl = Control.new()
		_debug_overlay_ctrl.name = "QAInteriorDebugDraw"
		_debug_overlay_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
		_debug_overlay_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_debug_overlay_ctrl.draw.connect(_on_debug_overlay_draw)
		_debug_overlay_canvas.add_child(_debug_overlay_ctrl)
	if _debug_overlay_canvas != null:
		_debug_overlay_canvas.visible = enabled
		if enabled and _debug_overlay_ctrl != null:
			_debug_overlay_ctrl.queue_redraw()


func _on_debug_overlay_draw() -> void:
	if not debug_interior_overlay or _debug_overlay_ctrl == null or camera_rig == null:
		return
	for bid: String in _interiors.keys():
		if not _facilities.has(bid) or not bool((_facilities[bid] as Dictionary).get("built_visible", false)):
			continue
		var fi: FacilityInterior2D = _interiors[bid]
		var ent_pos: Vector3 = paths.entries.get(bid, fi.origin) as Vector3
		fi.draw_debug_overlay(_debug_overlay_ctrl, proj, camera_rig, ent_pos)


func _get_tex(path: String) -> Texture2D:
	if _texture_cache.has(path):
		return _texture_cache[path] as Texture2D
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path) as Texture2D
	if t == null and FileAccess.file_exists(path):
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var img := Image.new()
			if img.load_png_from_buffer(bytes) == OK and not img.is_empty():
				t = ImageTexture.create_from_image(img)
	if t != null:
		_texture_cache[path] = t
	return t
