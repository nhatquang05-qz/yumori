extends "res://yumori_ui/hud.gd"

## Concept A2 Production HUD — Warm Rounded Watercolor Styling & 100% Concept A2 Asset Mapping.
## All HUD icons, building previews, decor thumbnails, and animal portraits resolve strictly to
## res://assets/concept_a/ (preserving Concept A2 visual purity across all 10 modal pages).

const A2_UI_ICONS: Dictionary = {
	"avatar": "ui/blank",
	"capybara": "ui/portrait",
	"ui_coin": "ui/coin",
	"ui_gem": "ui/gem",
	"ui_settings": "ui/settings",
	"ui_gift": "ui/gift",
	"ui_trophy": "ui/trophy",
	"ui_leaf": "ui/leaf",
	"ui_hammer": "ui/build",
	"ui_friends": "ui/team",
	"ui_collection": "ui/journal",
	"ui_quest": "ui/scroll",
	"ui_map": "ui/map",
	"ui_close": "ui/close",
	"ui_plus": "ui/plus",
	"ui_paw": "ui/paw",
	"close": "ui/close",
	"plus": "ui/plus",
	"paw": "ui/paw",
	"ryokan": "village/ryokan",
	"bathhouse": "village/bathhouse",
	"reception": "village/reception",
	"tea_house": "village/tea_pavilion_posts_roof",
	"shop": "ramen/ramen_posts_roof",
	"watermill": "village/mill_house",
	"bag": "building/basket",
	"water": "building/private_tub",
	"heart": "garden/yuzu",
	"ui_tea_house": "village/tea_pavilion_posts_roof",
	"ui_shop": "ramen/ramen_posts_roof",
	"ui_watermill": "village/mill_house",
	"ui_bag": "building/basket",
	"ui_water": "building/private_tub",
	"ui_heart": "garden/yuzu",
}

const A2_ANIMAL_SHEETS: PackedStringArray = [
	"capybara", "rabbit", "cat", "bear", "shiba", "otter", "tanuki",
]

const A2_DECOR_MAP: Dictionary = {
	"private_bath": "building/private_tub",
	"private": "building/private_tub",
	"sakura": "nature/sakura_canopy_front",
	"maple": "building/maple_canopy",
	"bamboo": "nature/bamboo_stems",
	"pine": "garden/pine",
	"lantern": "village/stone_lantern",
	"torii": "village/torii",
	"bench": "village/bench",
	"pond": "village/koi_pond",
	"koi": "village/koi_pond",
	"chime": "garden/wind_chime",
	"bell": "garden/wind_chime",
	"fence": "garden/bamboo_fence",
	"rock": "terrain/moss_rock",
	"flower": "terrain/azalea",
	"azalea": "terrain/azalea",
	"tub": "building/private_tub",
	"shrine": "village/shrine",
	"mat": "garden/cushion",
	"cushion": "garden/cushion",
	"bucket": "garden/bucket",
	"towel": "garden/towel",
	"stump": "garden/stump",
	"board": "garden/notice_board",
	"steps": "terrain/steps",
	"ryokan": "village/ryokan",
	"onsen": "village/bathhouse",
	"bath": "village/bathhouse",
	"reception": "village/reception",
	"tea": "village/tea_pavilion_posts_roof",
	"food": "ramen/ramen_posts_roof",
	"ramen": "ramen/ramen_posts_roof",
	"massage": "village/ryokan",
	"souvenir": "building/basket",
}

var _style_cache: Dictionary = {}


func _skin(parent: Control, key: String, x: float, y: float, w: float, h: float) -> Control:
	if key == "avatar":
		return super._skin(parent, key, x, y, w, h)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", _get_watercolor_style(key, h))
	return _put(parent, panel, x, y, w, h)


func _get_watercolor_style(key: String, height_px: float) -> StyleBoxFlat:
	var radius: int = 8 if height_px <= 22.0 else (18 if height_px <= 76.0 else 22)
	var cache_key: String = "%s_%d" % [key, radius]
	if _style_cache.has(cache_key):
		return _style_cache[cache_key] as StyleBoxFlat

	var palette: Dictionary = {
		"bar":    [Color("845235"), Color("5a341e"), 2],
		"green":  [Color("bfd48e"), Color("6c8242"), 2],
		"gold":   [Color("fbd68d"), Color("a67432"), 2],
		"plank":  [Color("8b5034"), Color("552f1b"), 2],
		"rose":   [Color("e89780"), Color("9d5642"), 2],
		"paper":  [Color("fff7e3"), Color("b79067"), 2],
		"panel":  [Color("fcf1d6"), Color("784b2e"), 3],
		"cream":  [Color("fae9c8"), Color("b58f65"), 2],
	}
	var spec: Array = palette.get(key, [Color("f9e7c6"), Color("9d734b"), 2])
	var sb := StyleBoxFlat.new()
	sb.bg_color = spec[0] as Color
	sb.border_color = spec[1] as Color
	var bw: int = int(spec[2])
	sb.border_width_left = bw
	sb.border_width_top = bw
	sb.border_width_right = bw
	sb.border_width_bottom = bw
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	if key in ["panel", "cream", "paper", "green", "gold", "rose", "plank"]:
		sb.shadow_color = Color(0.24, 0.14, 0.08, 0.16)
		sb.shadow_size = 3
		sb.shadow_offset = Vector2(0, 2)
	_style_cache[cache_key] = sb
	return sb


func _load_tex(path: String) -> Texture2D:
	if path.begins_with(ConceptArt.ROOT):
		return super._load_tex(path)
	var key: String = path.get_file().get_basename().to_lower()
	if A2_UI_ICONS.has(key):
		return ConceptArt.texture(str(A2_UI_ICONS[key]))
	# Map building upgrade & decor thumbnails strictly onto authentic Concept A2 art
	for token: String in A2_DECOR_MAP.keys():
		if key.contains(token):
			return ConceptArt.texture(str(A2_DECOR_MAP[token]))
	return ConceptArt.texture("ui/build")


func _icon(parent: Control, key: String, x: float, y: float, w: float, h: float) -> TextureRect:
	if key == "capybara" and parent == canvas:
		var portrait := TextureRect.new()
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture = ConceptArt.texture("ui/portrait")
		_put(parent, portrait, x, y, w, h)
		return portrait
	if key == "bear" and (parent == canvas or page == 8):
		var guide := TextureRect.new()
		guide.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		guide.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		guide.texture = _animal_portrait_atlas("bear")
		_put(parent, guide, x, y, w, h)
		return guide

	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if PETS.has(key):
		if A2_ANIMAL_SHEETS.has(key):
			icon.texture = _animal_portrait_atlas(key)
		else:
			icon.texture = ConceptArt.texture("ui/paw")
			icon.modulate = Color(0.62, 0.50, 0.38, 0.72)
	else:
		var lookup_key: String = "ui_" + key if A2_UI_ICONS.has("ui_" + key) else key
		if A2_UI_ICONS.has(lookup_key):
			icon.texture = ConceptArt.texture(str(A2_UI_ICONS[lookup_key]))
		else:
			icon.texture = _load_tex(ART + key + ".png")
	_put(parent, icon, x, y, w, h)
	return icon


func _animal_portrait_atlas(species_id: String) -> AtlasTexture:
	var pose := AtlasTexture.new()
	pose.atlas = ConceptArt.texture("animals/chr_%s_walk" % species_id)
	pose.region = Rect2(256, 0, 256, 256)
	pose.filter_clip = true
	return pose
