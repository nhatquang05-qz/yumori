class_name BuildingMilestoneVisuals
extends Node

## Manages Phase 4.2 Building Milestone Upgrade Visuals (Lv.5 / 10 / 15 / 20) in MasterOnsenWorld.
## - Uses AtlasTexture cropping ONLY the roof crest / eaves / back-rim ornamentation from the
##   single-piece milestone PNGs so counters, staff, noren, water shaders, 8 bath seats,
##   foreground rocks, footprints, and colliders are NEVER covered or altered.
## - Stores explicit per-building, per-milestone transforms aligned to roof edges / rim anchors.
## - Keeps watermill and levels 1-4 untouched.
## - Updates strictly via BuildingManager.building_upgraded signal and on initial load (zero polling).

var catalog: ResortCatalog = ResortCatalog.new()
var _world: Node3D = null
var _overlays: Dictionary = {} # building_id -> Sprite3D

## Per-building alignment specs:
##  node_path: target building node under Buildings/
##  pivot_path: camera-facing visual child inside target node (or "" to create local 45-deg pivot)
##  crop_bottom: fraction of PNG height kept from top (roof/crest/rim only -> NEVER covers staff/counter/water!)
##  transforms: per-tier { "pos": Vector3, "pixel_size": float }
const MILESTONE_SPECS: Dictionary = {
	"reception": {
		"node_path": "Buildings/ReceptionBooth3D",
		"pivot_path": "LayeredVisuals",
		"crop_bottom": 0.28,
		"transforms": {
			5:  {"pos": Vector3(0.0, 3.65, 0.014), "pixel_size": 0.0066},
			10: {"pos": Vector3(0.0, 3.68, 0.014), "pixel_size": 0.0068},
			15: {"pos": Vector3(0.0, 3.72, 0.014), "pixel_size": 0.0070},
			20: {"pos": Vector3(0.0, 3.76, 0.014), "pixel_size": 0.0072},
		},
	},
	"main_onsen": {
		"node_path": "Buildings/MainOnsenPool3D",
		"pivot_path": "",
		"crop_bottom": 0.34,
		"transforms": {
			5:  {"pos": Vector3(0.0, 0.72, -1.80), "pixel_size": 0.0110},
			10: {"pos": Vector3(0.0, 0.76, -1.80), "pixel_size": 0.0114},
			15: {"pos": Vector3(0.0, 0.80, -1.80), "pixel_size": 0.0118},
			20: {"pos": Vector3(0.0, 0.84, -1.80), "pixel_size": 0.0122},
		},
	},
	"tea_house": {
		"node_path": "Buildings/TeaHouse3D",
		"pivot_path": "LayeredVisuals",
		"crop_bottom": 0.28,
		"transforms": {
			5:  {"pos": Vector3(0.0, 3.82, 0.015), "pixel_size": 0.0066},
			10: {"pos": Vector3(0.0, 3.86, 0.015), "pixel_size": 0.0068},
			15: {"pos": Vector3(0.0, 3.90, 0.015), "pixel_size": 0.0070},
			20: {"pos": Vector3(0.0, 3.94, 0.015), "pixel_size": 0.0072},
		},
	},
	"food_stall": {
		"node_path": "Buildings/FoodStall3D",
		"pivot_path": "LayeredVisuals",
		"crop_bottom": 0.28,
		"transforms": {
			5:  {"pos": Vector3(0.0, 3.82, 0.015), "pixel_size": 0.0066},
			10: {"pos": Vector3(0.0, 3.86, 0.015), "pixel_size": 0.0068},
			15: {"pos": Vector3(0.0, 3.90, 0.015), "pixel_size": 0.0070},
			20: {"pos": Vector3(0.0, 3.94, 0.015), "pixel_size": 0.0072},
		},
	},
	"souvenir_shop": {
		"node_path": "Buildings/SouvenirShop_SW",
		"pivot_path": "VisualPivot",
		"crop_bottom": 0.38,
		"transforms": {
			5:  {"pos": Vector3(0.0, 2.65, 0.014), "pixel_size": 0.0042},
			10: {"pos": Vector3(0.0, 2.68, 0.014), "pixel_size": 0.0043},
			15: {"pos": Vector3(0.0, 2.72, 0.014), "pixel_size": 0.0044},
			20: {"pos": Vector3(0.0, 2.75, 0.014), "pixel_size": 0.0045},
		},
	},
	"private_bath": {
		"node_path": "Buildings/PrivateBath_NW",
		"pivot_path": "VisualPivot",
		"crop_bottom": 0.36,
		"transforms": {
			5:  {"pos": Vector3(0.0, 2.35, -0.02), "pixel_size": 0.0044},
			10: {"pos": Vector3(0.0, 2.38, -0.02), "pixel_size": 0.0045},
			15: {"pos": Vector3(0.0, 2.42, -0.02), "pixel_size": 0.0046},
			20: {"pos": Vector3(0.0, 2.45, -0.02), "pixel_size": 0.0047},
		},
	},
	"massage_house": {
		"node_path": "Buildings/MassageHouse_East",
		"pivot_path": "",
		"crop_bottom": 0.42,
		"transforms": {
			5:  {"pos": Vector3(0.0, 2.85, 0.02), "pixel_size": 0.0052},
			10: {"pos": Vector3(0.0, 2.88, 0.02), "pixel_size": 0.0053},
			15: {"pos": Vector3(0.0, 2.92, 0.02), "pixel_size": 0.0054},
			20: {"pos": Vector3(0.0, 2.96, 0.02), "pixel_size": 0.0055},
		},
	},
	"guest_house": {
		"node_path": "Buildings/Ryokan_East",
		"pivot_path": "",
		"crop_bottom": 0.40,
		"transforms": {
			5:  {"pos": Vector3(0.0, 4.15, 0.02), "pixel_size": 0.0076},
			10: {"pos": Vector3(0.0, 4.20, 0.02), "pixel_size": 0.0078},
			15: {"pos": Vector3(0.0, 4.25, 0.02), "pixel_size": 0.0080},
			20: {"pos": Vector3(0.0, 4.30, 0.02), "pixel_size": 0.0082},
		},
	},
}


func setup(world: Node3D) -> void:
	_world = world
	catalog.load_catalog()

	var bm: Node = get_tree().get_root().get_node_or_null("BuildingManager") if get_tree() != null else null
	if bm != null:
		if bm.has_signal("building_upgraded") and not bm.building_upgraded.is_connected(_on_building_upgraded):
			bm.building_upgraded.connect(_on_building_upgraded)
		apply_all_from_manager(bm)


func apply_all_from_manager(bm: Node) -> void:
	if bm == null or not bm.has_method("get_all_buildings"):
		return
	for bd: BuildingData in bm.call("get_all_buildings"):
		apply_building_level(bd.building_id, bd.current_level)


func _on_building_upgraded(building_id: String, new_level: int, _milestone: int) -> void:
	apply_building_level(building_id, new_level)


func apply_building_level(building_id: String, level: int) -> int:
	## Applies the highest milestone <= level (0 for Lv.1-4 or watermill). Returns applied tier.
	if _world == null or not MILESTONE_SPECS.has(building_id):
		return 0

	var tier: int = ResortCatalog.resolve_milestone_tier(level)
	var existing: Sprite3D = _overlays.get(building_id, null) as Sprite3D

	if tier < 5:
		if existing != null and is_instance_valid(existing):
			existing.visible = false
		return 0

	var tex_path: String = catalog.get_building_milestone_path(building_id, level)
	if tex_path.is_empty() or not ResourceLoader.exists(tex_path):
		return 0
	var full_tex: Texture2D = load(tex_path) as Texture2D
	if full_tex == null:
		return 0

	var spec: Dictionary = MILESTONE_SPECS[building_id] as Dictionary
	var crop_bottom: float = float(spec.get("crop_bottom", 0.40))
	var atlas := AtlasTexture.new()
	atlas.atlas = full_tex
	atlas.region = Rect2(0.0, 0.0, float(full_tex.get_width()), float(full_tex.get_height()) * crop_bottom)

	if existing == null or not is_instance_valid(existing):
		var target_node: Node3D = _world.get_node_or_null(str(spec["node_path"])) as Node3D
		if target_node == null:
			return 0
		var parent_3d: Node3D = target_node
		var pivot_path: String = str(spec.get("pivot_path", ""))
		if not pivot_path.is_empty():
			var pv: Node3D = target_node.get_node_or_null(pivot_path) as Node3D
			if pv != null:
				parent_3d = pv
		else:
			var pv_name: String = "MilestonePivot"
			var pv: Node3D = target_node.get_node_or_null(pv_name) as Node3D
			if pv == null:
				pv = Node3D.new()
				pv.name = pv_name
				pv.rotation_degrees = Vector3(0.0, 45.0, 0.0)
				target_node.add_child(pv)
			parent_3d = pv

		existing = Sprite3D.new()
		existing.name = "MilestoneCrownOverlay"
		existing.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		existing.alpha_scissor_threshold = 0.42
		existing.render_priority = 0
		existing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent_3d.add_child(existing)
		_overlays[building_id] = existing

	var tmap: Dictionary = spec.get("transforms", {}) as Dictionary
	var tf: Dictionary = tmap.get(tier, {"pos": Vector3(0.0, 2.6, 0.02), "pixel_size": 0.0046}) as Dictionary
	existing.texture = atlas
	existing.position = tf["pos"]
	existing.pixel_size = float(tf["pixel_size"])
	existing.visible = true
	return tier


func get_active_overlay(building_id: String) -> Sprite3D:
	return _overlays.get(building_id, null) as Sprite3D
