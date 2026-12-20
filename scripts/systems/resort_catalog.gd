class_name ResortCatalog
extends RefCounted

## Reads res://yumori_resort/catalog.json (paths resolved relative to res://yumori_resort/).
## Provides:
##  - 4.2 Building Milestone resolution (highest milestone in [5, 10, 15, 20] <= level; 0 for Lv.1-4 & watermill)
##  - 4.3 16-item Decor catalog with pivot, motion, physical footprint, Torii dual-pillar flag, and hook requirements.

const BASE_DIR: String = "res://yumori_resort/"
const CATALOG_PATH: String = "res://yumori_resort/catalog.json"
const MILESTONES: Array[int] = [5, 10, 15, 20]
const UPGRADEABLE_BUILDINGS: Array[String] = [
	"reception",
	"main_onsen",
	"tea_house",
	"food_stall",
	"souvenir_shop",
	"private_bath",
	"massage_house",
	"guest_house",
]

const DECOR_DISPLAY_NAMES: Dictionary = {
	"sakura": "Cây hoa anh đào",
	"bonsai": "Cây cảnh nhỏ",
	"bamboo": "Bụi tre xanh",
	"maple": "Cây phong đỏ",
	"hydrangea": "Bụi cẩm tú cầu",
	"stone_lantern": "Đèn đá cổ",
	"torii": "Cổng Torii",
	"tanuki": "Tượng chó gấu",
	"bench": "Ghế gỗ nghỉ",
	"tea_table": "Bàn trà thấp",
	"parasol": "Ô che nắng đỏ",
	"picnic": "Thảm dã ngoại",
	"pond": "Hồ nước tiểu cảnh",
	"waterfall": "Thác đá mini",
	"zen": "Vườn cát Zen",
	"chime": "Chuông gió Furin",
}

## Real-world dimensions & collision rules for the 16 decor items (measured in world meters, not pixel guesses).
const DECOR_SPECS: Dictionary = {
	"sakura":        {"width": 3.8, "radius": 0.65, "blocks_nav": true,  "dual_pillar": false, "attach_hook": false, "lay_flat": false},
	"bonsai":        {"width": 1.6, "radius": 0.45, "blocks_nav": true,  "dual_pillar": false, "attach_hook": false, "lay_flat": false},
	"bamboo":        {"width": 3.4, "radius": 0.65, "blocks_nav": true,  "dual_pillar": false, "attach_hook": false, "lay_flat": false},
	"maple":         {"width": 3.6, "radius": 0.65, "blocks_nav": true,  "dual_pillar": false, "attach_hook": false, "lay_flat": false},
	"hydrangea":     {"width": 1.9, "radius": 0.45, "blocks_nav": true,  "dual_pillar": false, "attach_hook": false, "lay_flat": false},
	"stone_lantern": {"width": 1.5, "radius": 0.35, "blocks_nav": true,  "dual_pillar": false, "attach_hook": false, "lay_flat": false},
	"torii":         {"width": 3.6, "radius": 0.38, "blocks_nav": true,  "dual_pillar": true,  "attach_hook": false, "lay_flat": false, "pillar_offset_x": 1.25},
	"tanuki":        {"width": 1.5, "radius": 0.40, "blocks_nav": true,  "dual_pillar": false, "attach_hook": false, "lay_flat": false},
	"bench":         {"width": 2.2, "radius": 0.55, "blocks_nav": true,  "dual_pillar": false, "attach_hook": false, "lay_flat": false},
	"tea_table":     {"width": 2.3, "radius": 0.60, "blocks_nav": true,  "dual_pillar": false, "attach_hook": false, "lay_flat": false},
	"parasol":       {"width": 2.5, "radius": 0.40, "blocks_nav": true,  "dual_pillar": false, "attach_hook": false, "lay_flat": false},
	"picnic":        {"width": 2.6, "radius": 0.0,  "blocks_nav": false, "dual_pillar": false, "attach_hook": false, "lay_flat": true},
	"pond":          {"width": 3.2, "radius": 1.10, "blocks_nav": true,  "dual_pillar": false, "attach_hook": false, "lay_flat": false},
	"waterfall":     {"width": 3.0, "radius": 1.00, "blocks_nav": true,  "dual_pillar": false, "attach_hook": false, "lay_flat": false},
	"zen":           {"width": 2.8, "radius": 0.0,  "blocks_nav": false, "dual_pillar": false, "attach_hook": false, "lay_flat": true},
	"chime":         {"width": 0.75,"radius": 0.0,  "blocks_nav": false, "dual_pillar": false, "attach_hook": true,  "lay_flat": false},
}

var _raw: Dictionary = {}
var _loaded: bool = false


func load_catalog() -> bool:
	if _loaded and not _raw.is_empty():
		return true
	if not FileAccess.file_exists(CATALOG_PATH):
		push_warning("ResortCatalog: Missing %s" % CATALOG_PATH)
		return false
	var f: FileAccess = FileAccess.open(CATALOG_PATH, FileAccess.READ)
	if f == null:
		return false
	var json := JSON.new()
	var err: Error = json.parse(f.get_as_text())
	f.close()
	if err != OK or not (json.data is Dictionary):
		return false
	_raw = (json.data as Dictionary).duplicate(true)
	_loaded = true
	return true


static func resolve_milestone_tier(level: int) -> int:
	## Returns highest completed milestone in [5, 10, 15, 20] <= level; returns 0 for Lv.1..4.
	if level < 5:
		return 0
	var best: int = 0
	for m: int in MILESTONES:
		if level >= m:
			best = m
	return best


static func get_next_milestone_tier(level: int) -> int:
	for m: int in MILESTONES:
		if level < m:
			return m
	return 0


func get_building_milestone_path(building_id: String, level: int) -> String:
	load_catalog()
	if not UPGRADEABLE_BUILDINGS.has(building_id):
		return ""
	var tier: int = resolve_milestone_tier(level)
	if tier <= 0 or not _raw.has(building_id):
		return ""
	var entry: Variant = _raw[building_id]
	if entry is Dictionary and (entry as Dictionary).has(str(tier)):
		return BASE_DIR + str((entry as Dictionary)[str(tier)])
	return ""


func get_building_next_milestone_info(building_id: String, level: int) -> Dictionary:
	load_catalog()
	if not UPGRADEABLE_BUILDINGS.has(building_id) or not _raw.has(building_id):
		return {}
	var next_tier: int = get_next_milestone_tier(level)
	if next_tier <= 0:
		return {}
	var entry: Variant = _raw[building_id]
	if entry is Dictionary and (entry as Dictionary).has(str(next_tier)):
		return {
			"tier": next_tier,
			"path": BASE_DIR + str((entry as Dictionary)[str(next_tier)]),
		}
	return {}


func get_decor_ids() -> Array[String]:
	load_catalog()
	var out: Array[String] = []
	for k: String in DECOR_SPECS.keys():
		if _raw.has(k):
			out.append(k)
	return out


func get_decor_info(decor_id: String) -> Dictionary:
	load_catalog()
	if not _raw.has(decor_id) or not DECOR_SPECS.has(decor_id):
		return {}
	var cat_entry: Dictionary = _raw[decor_id] as Dictionary
	var spec: Dictionary = DECOR_SPECS[decor_id] as Dictionary
	return {
		"id": decor_id,
		"display_name": str(DECOR_DISPLAY_NAMES.get(decor_id, decor_id.capitalize())),
		"texture_path": BASE_DIR + str(cat_entry.get("file", "")),
		"pivot": cat_entry.get("pivot", [0.5, 1.0]),
		"motion": str(cat_entry.get("motion", "none")),
		"width": float(spec["width"]),
		"radius": float(spec["radius"]),
		"blocks_nav": bool(spec["blocks_nav"]),
		"dual_pillar": bool(spec["dual_pillar"]),
		"attach_hook": bool(spec["attach_hook"]),
		"lay_flat": bool(spec["lay_flat"]),
		"pillar_offset_x": float(spec.get("pillar_offset_x", 1.2)),
	}


func get_all_decor_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for did: String in get_decor_ids():
		out.append(get_decor_info(did))
	return out
