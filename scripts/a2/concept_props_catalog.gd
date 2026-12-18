class_name ConceptPropsCatalog
extends RefCounted

## Authoritative catalog for all 36 Concept A2 Static Props (Phases C1–C6).
## Every texture is a 512x512 RGBA8 PNG (hframes=1, pivot=(256,480) -> UV(0.5, 0.9375))
## loaded strictly via ConceptArt.texture("props/<id>") with zero collision geometry.

const PIVOT_UV: Vector2 = Vector2(0.5, 0.9375)

const ALL_PROPS: Array[Dictionary] = [
	# C1 — Reception & Bath (6)
	{"id": "prop_onsen_ticket",       "phase": "C1", "role": "Reception handover ticket (single-ticket B1 timing)", "facilities": ["reception", "reception_2"]},
	{"id": "prop_onsen_seal",         "phase": "C1", "role": "Wooden reception stamp on desk",                     "facilities": ["reception", "reception_2"]},
	{"id": "prop_onsen_locker_key",   "phase": "C1", "role": "Wooden locker key tag on desk",                      "facilities": ["reception", "reception_2"]},
	{"id": "prop_onsen_towel_basket", "phase": "C1", "role": "Clean folded towels on supply side",                 "facilities": ["main_onsen", "main_onsen_2", "private_bath", "private_bath_2", "private_bath_3"]},
	{"id": "prop_onsen_soap",         "phase": "C1", "role": "Bath soap bar on dry shelf beside tubs/pools",       "facilities": ["main_onsen", "main_onsen_2", "private_bath", "private_bath_2", "private_bath_3"]},
	{"id": "prop_onsen_linen_bin",    "phase": "C1", "role": "Used towel return hamper",                           "facilities": ["main_onsen", "main_onsen_2", "private_bath", "private_bath_2", "private_bath_3"]},

	# C2 — Ramen Kitchen (6)
	{"id": "prop_ramen_half",         "phase": "C2", "role": "Half-eaten ramen bowl (matches full/empty rim)",     "facilities": ["food_stall", "food_stall_2"]},
	{"id": "prop_ramen_empty",        "phase": "C2", "role": "Empty ramen bowl before clear F1",                   "facilities": ["food_stall", "food_stall_2"]},
	{"id": "prop_ramen_chopsticks",   "phase": "C2", "role": "Counter chopsticks rest",                            "facilities": ["food_stall", "food_stall_2"]},
	{"id": "prop_ramen_spoon",        "phase": "C2", "role": "Ceramic soup renge spoon on counter",                "facilities": ["food_stall", "food_stall_2"]},
	{"id": "prop_ramen_condiments",   "phase": "C2", "role": "Counter shichimi & soy condiment set",               "facilities": ["food_stall", "food_stall_2"]},
	{"id": "prop_ramen_clear_tray",   "phase": "C2", "role": "Counter busing/collection tray",                     "facilities": ["food_stall", "food_stall_2"]},

	# C3 — Tea Pavilion (6)
	{"id": "prop_tea_canister",       "phase": "C3", "role": "Tea caddy canister on brew shelf",                   "facilities": ["tea_house", "tea_house_2"]},
	{"id": "prop_tea_scoop",          "phase": "C3", "role": "Bamboo chashaku scoop on brew counter",              "facilities": ["tea_house", "tea_house_2"]},
	{"id": "prop_tea_whisk",          "phase": "C3", "role": "Bamboo chasen whisk (hidden during brew)",           "facilities": ["tea_house", "tea_house_2"]},
	{"id": "prop_tea_matcha",         "phase": "C3", "role": "Matcha chawan bowl (hidden during brew)",            "facilities": ["tea_house", "tea_house_2"]},
	{"id": "prop_tea_wagashi",        "phase": "C3", "role": "Wagashi sweets on plate during service",             "facilities": ["tea_house", "tea_house_2"]},
	{"id": "prop_tea_sweets_plate",   "phase": "C3", "role": "Empty sweets plate before clear F0",                 "facilities": ["tea_house", "tea_house_2"]},

	# C4 — Massage & Ryokan (6)
	{"id": "prop_spa_mat",            "phase": "C4", "role": "Floor massage mat under MassageSpot",                "facilities": ["massage_house", "massage_house_2"]},
	{"id": "prop_spa_bolster",        "phase": "C4", "role": "Massage head bolster cushion",                       "facilities": ["massage_house", "massage_house_2"]},
	{"id": "prop_spa_oil",            "phase": "C4", "role": "Aroma massage oil bottle beside mats",               "facilities": ["massage_house", "massage_house_2"]},
	{"id": "prop_spa_futon",          "phase": "C4", "role": "Ryokan futon mattress under SleepSpot",              "facilities": ["guest_house", "guest_house_2"]},
	{"id": "prop_spa_pillow",         "phase": "C4", "role": "Ryokan head pillow (hidden during pillow step)",     "facilities": ["guest_house", "guest_house_2"]},
	{"id": "prop_spa_quilt",          "phase": "C4", "role": "Ryokan quilt over sleeper (hidden during linen/bed)","facilities": ["guest_house", "guest_house_2"]},

	# C5 — Souvenir & Shrine Charms (6)
	{"id": "prop_shop_box",           "phase": "C5", "role": "Pre-wrap gift box (hidden during wrap/give)",        "facilities": ["souvenir_shop"]},
	{"id": "prop_shop_furoshiki",     "phase": "C5", "role": "Wrapped furoshiki gift (shown strictly on give F3)", "facilities": ["souvenir_shop"]},
	{"id": "prop_shop_bag",           "phase": "C5", "role": "Paper souvenir bag display",                         "facilities": ["souvenir_shop"]},
	{"id": "prop_shop_display",       "phase": "C5", "role": "Wooden 4-charm shrine display rack (replaces tray)", "facilities": ["souvenir_shop_2"]},
	{"id": "prop_shop_ema",           "phase": "C5", "role": "Wooden ema wish plaque beside shrine board",         "facilities": ["souvenir_shop_2"]},
	{"id": "prop_shop_omamori",       "phase": "C5", "role": "Single omamori charm (shown strictly on give F3)",   "facilities": ["souvenir_shop_2"]},

	# C6 — Watermill Landmark (6)
	{"id": "prop_mill_toolbox",       "phase": "C6", "role": "Dry-bank carpentry toolbox",                         "facilities": ["watermill"]},
	{"id": "prop_mill_mallet",        "phase": "C6", "role": "Wooden mallet (hidden while otter_mill repairs)",    "facilities": ["watermill"]},
	{"id": "prop_mill_oiler",         "phase": "C6", "role": "Oil can (hidden while otter_mill oils)",             "facilities": ["watermill"]},
	{"id": "prop_mill_paddle",        "phase": "C6", "role": "Spare wooden wheel paddle on dry bank",              "facilities": ["watermill"]},
	{"id": "prop_mill_pegs",          "phase": "C6", "role": "Spare wooden joinery pegs beside toolbox",           "facilities": ["watermill"]},
	{"id": "prop_mill_grain",         "phase": "C6", "role": "Rice/grain sack on dry bank",                        "facilities": ["watermill"]},
]


static func get_all_prop_ids() -> Array[String]:
	var ids: Array[String] = []
	for e: Dictionary in ALL_PROPS:
		ids.append(str(e["id"]))
	return ids


static func get_prop_path(prop_id: String) -> String:
	return "res://assets/concept_a/props/%s.png" % prop_id


static func get_texture(prop_id: String) -> Texture2D:
	return ConceptArt.texture("props/" + prop_id)


static func make_prop(
	parent: Node3D,
	prop_id: String,
	width_m: float,
	local_pos: Vector3,
	node_name: String = "",
	pivot: Vector2 = PIVOT_UV
) -> Sprite3D:
	var sp: Sprite3D = ConceptArt.card(parent, "props/" + prop_id, width_m, local_pos, pivot)
	sp.name = prop_id if node_name.is_empty() else node_name
	sp.hframes = 1
	sp.vframes = 1
	return sp
