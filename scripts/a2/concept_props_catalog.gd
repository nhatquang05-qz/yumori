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


static var _shadow_tex: ImageTexture = null
static var _sit_y_offset_cache: Dictionary = {}


static func get_sit_surface_y_offset(species_id: String, anim_action: String = "sit") -> float:
	## Computes a gentle species-aware Y sink offset from the actual sit/sleep/massage sprite's
	## opaque bottom pixel vs stand foot_margin so guests settle naturally INTO cushions/mats/futons.
	var key: String = "%s:%s" % [species_id, anim_action]
	if _sit_y_offset_cache.has(key):
		return float(_sit_y_offset_cache[key])
	var spec: Dictionary = GuestAnimationManifest.get_animation_entry(species_id, anim_action)
	var path: String = str(spec.get("path", ""))
	var foot_margin: float = float(spec.get("foot_margin_px", 15.0))
	var sink_m: float = -0.022
	if not path.is_empty() and ResourceLoader.exists(path):
		var tex: Texture2D = GuestAnimationManifest.get_cached_texture(path)
		if tex != null:
			var img: Image = tex.get_image()
			if img != null and img.get_width() >= 256 and img.get_height() >= 256:
				var fh: int = img.get_height()
				var fw: int = mini(256, img.get_width())
				var max_y: int = 0
				for y: int in range(fh - 1, 0, -2):
					var found: bool = false
					for x: int in range(0, fw, 4):
						if img.get_pixel(x, y).a > 0.25:
							max_y = y
							found = true
							break
					if found:
						break
				var actual_margin_px: float = float(fh - 1 - max_y)
				# Extra transparent padding below sit pose -> lower slightly so bottom touches cushion center
				var extra_pad_px: float = clampf(actual_margin_px - foot_margin, -8.0, 26.0)
				var px_size: float = GuestAnimationManifest.get_render_scale(species_id, 1.0) * GuestAnimationManifest.get_base_pixel_size()
				sink_m = -0.018 - extra_pad_px * px_size
	sink_m = clampf(sink_m, -0.10, 0.02)
	_sit_y_offset_cache[key] = sink_m
	return sink_m


static func _get_contact_shadow_tex() -> ImageTexture:
	if _shadow_tex != null:
		return _shadow_tex
	const W: int = 48
	const H: int = 24
	var img: Image = Image.create(W, H, false, Image.FORMAT_RGBA8)
	var cx: float = (float(W) - 1.0) * 0.5
	var cy: float = (float(H) - 1.0) * 0.5
	for y: int in range(H):
		for x: int in range(W):
			var dx: float = (float(x) - cx) / maxf(cx * 0.92, 1.0)
			var dy: float = (float(y) - cy) / maxf(cy * 0.88, 1.0)
			var d2: float = dx * dx + dy * dy
			var a: float = 0.0 if d2 >= 1.0 else pow(1.0 - d2, 1.65) * 0.26
			img.set_pixel(x, y, Color(0.27, 0.18, 0.12, a))
	_shadow_tex = ImageTexture.create_from_image(img)
	return _shadow_tex


static func add_contact_shadow(prop_sprite: Sprite3D, width_m: float, depth_ratio: float = 0.42, y_offset: float = 0.004) -> Sprite3D:
	## Adds a subtle warm watercolor contact shadow directly under a prop's bottom anchor (no render_priority hack).
	if prop_sprite == null:
		return null
	var sh := Sprite3D.new()
	sh.name = "ContactShadow"
	var tex: ImageTexture = _get_contact_shadow_tex()
	sh.texture = tex
	sh.pixel_size = (width_m * 0.72) / maxf(float(tex.get_width()), 1.0)
	sh.scale = Vector3(1.0, depth_ratio / 0.5, 1.0)
	sh.rotation.x = -PI * 0.5
	sh.position = Vector3(0.0, y_offset, -0.004)
	sh.shaded = false
	sh.transparent = true
	sh.no_depth_test = false
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop_sprite.add_child(sh)
	return sh


static func make_prop(
	parent: Node3D,
	prop_id: String,
	width_m: float,
	local_pos: Vector3,
	node_name: String = "",
	pivot: Vector2 = PIVOT_UV,
	with_shadow: bool = true
) -> Sprite3D:
	var sp: Sprite3D = ConceptArt.card(parent, "props/" + prop_id, width_m, local_pos, pivot)
	sp.name = prop_id if node_name.is_empty() else node_name
	sp.hframes = 1
	sp.vframes = 1
	# Add subtle contact shadow for upright surface/floor props (skip flat rotated mats/futons where pivot is center)
	if with_shadow and pivot.y > 0.75:
		add_contact_shadow(sp, width_m)
	return sp
