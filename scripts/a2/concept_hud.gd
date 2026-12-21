extends "res://yumori_ui/hud.gd"

## Concept A2 Production HUD — Warm Rounded Watercolor Styling & 100% Concept A2 Asset Mapping.
## Garden cards show the actual catalog texture. HUD icons, building previews and portraits
## resolve strictly to res://assets/concept_a/ (preserving Concept A2 visual purity across all modals).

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
	"ui_calendar": "ui/scroll",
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
	"shop": "ramen/ramen_back_wall_shelves",
	"souvenir_shop": "building/shelves",
	"shrine": "village/shrine",
	"massage": "village/bathhouse",
	"forest_spa": "village/ryokan",
	"watermill": "village/mill_house",
	"bag": "building/shelves",
	"water": "building/private_tub",
	"heart": "ui/heart",
	"ui_tea_house": "village/tea_pavilion_posts_roof",
	"ui_shop": "ramen/ramen_back_wall_shelves",
	"ui_souvenir_shop": "building/shelves",
	"ui_shrine": "village/shrine",
	"ui_massage": "village/bathhouse",
	"ui_forest_spa": "village/ryokan",
	"ui_watermill": "village/mill_house",
	"ui_bag": "building/shelves",
	"ui_water": "building/private_tub",
	"ui_heart": "ui/heart",
}

const A2_ANIMAL_SHEETS: PackedStringArray = [
	"capybara", "rabbit", "cat", "bear", "shiba", "otter", "tanuki",
	"hamster", "duck", "squirrel", "hedgehog", "fox", "red_panda",
	"panda", "koala", "deer", "penguin", "arctic_fox", "polar_bear", "lop_rabbit",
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
	"food": "ramen/ramen_back_wall_shelves",
	"ramen": "ramen/ramen_back_wall_shelves",
	"massage": "village/bathhouse",
	"souvenir": "building/shelves",
}

var _style_cache: Dictionary = {}


func _skin(parent: Control, key: String, x: float, y: float, w: float, h: float) -> Control:
	if key == "avatar":
		return super._skin(parent, key, x, y, w, h)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", _get_watercolor_style(key, h))
	return _put(parent, panel, x, y, w, h)


func _make_box_style(key: String, radius: int = 16) -> StyleBox:
	var h_hint: float = 20.0 if radius <= 10 else (56.0 if radius <= 18 else 140.0)
	return _get_watercolor_style(key, h_hint)


func _get_watercolor_style(key: String, height_px: float) -> StyleBoxFlat:
	var radius: int = 8 if height_px <= 22.0 else (16 if height_px <= 76.0 else 22)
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
		"quick":  [Color("fff3d4"), Color("7a4c2e"), 3],
		"muted":  [Color("dfd3bd"), Color("9e8a71"), 2],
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
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	if key in ["panel", "cream", "paper", "green", "gold", "rose", "plank", "quick"]:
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
	for token: String in A2_DECOR_MAP.keys():
		if key.contains(token):
			return ConceptArt.texture(str(A2_DECOR_MAP[token]))
	return ConceptArt.texture("ui/build")


func _make_facility_thumb(bid: String, size_px: float = 76.0) -> Control:
	## Builds a consistent, recognizable Concept A2 building thumbnail (ZERO unrelated props like yuzu/basket!).
	var box := Control.new()
	box.name = "FacilityThumb_" + bid
	box.custom_minimum_size = Vector2(size_px, size_px)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var add_layer := func(tex_key: String, pad_x: float, pad_y: float, w_frac: float, h_frac: float) -> void:
		var tr := TextureRect.new()
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture = ConceptArt.texture(tex_key)
		tr.position = Vector2(size_px * pad_x, size_px * pad_y)
		tr.size = Vector2(size_px * w_frac, size_px * h_frac)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(tr)

	match bid:
		"reception", "reception_2":
			add_layer.call("village/reception", 0.04, 0.04, 0.92, 0.92)
		"main_onsen", "main_onsen_2":
			add_layer.call("village/bathhouse", 0.04, 0.04, 0.92, 0.92)
		"private_bath", "private_bath_2", "private_bath_3":
			add_layer.call("building/private_tub", 0.06, 0.06, 0.88, 0.88)
		"food_stall", "food_stall_2":
			add_layer.call("ramen/ramen_back_wall_shelves", 0.02, 0.06, 0.96, 0.78)
			add_layer.call("food/food_ramen", 0.48, 0.46, 0.48, 0.48)
		"tea_house", "tea_house_2":
			add_layer.call("village/tea_pavilion_posts_roof", 0.04, 0.02, 0.92, 0.88)
			add_layer.call("food/tea_tray", 0.24, 0.48, 0.52, 0.46)
		"souvenir_shop":
			add_layer.call("building/shelves", 0.16, 0.34, 0.68, 0.60)
			add_layer.call("building/reception_roof", 0.02, 0.02, 0.96, 0.72)
		"souvenir_shop_2":
			add_layer.call("village/shrine", 0.04, 0.04, 0.92, 0.92)
		"massage_house":
			add_layer.call("village/bathhouse", 0.04, 0.02, 0.90, 0.88)
			add_layer.call("garden/cushion", 0.54, 0.56, 0.42, 0.38)
		"massage_house_2":
			add_layer.call("village/ryokan", 0.04, 0.02, 0.90, 0.88)
			add_layer.call("garden/pine", 0.56, 0.50, 0.40, 0.44)
		"guest_house", "guest_house_2":
			add_layer.call("village/ryokan", 0.04, 0.04, 0.92, 0.92)
		"watermill":
			add_layer.call("village/mill_house", 0.04, 0.04, 0.92, 0.92)
		_:
			var icon_k: String = str(BUILDING_ICONS.get(bid, "hammer"))
			var mapped: String = str(A2_UI_ICONS.get("ui_" + icon_k, A2_UI_ICONS.get(icon_k, "ui/build")))
			add_layer.call(mapped, 0.06, 0.06, 0.88, 0.88)

	return box


func _make_icon_rect(key: String, size_px: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(size_px, size_px)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	return icon


func _icon(parent: Control, key: String, x: float, y: float, w: float, h: float) -> TextureRect:
	if key == "capybara" and (parent == canvas or (parent != null and parent.name == "TopHUDGroup")):
		var portrait := TextureRect.new()
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture = ConceptArt.texture("ui/portrait")
		_put(parent, portrait, x, y, w, h)
		return portrait
	if key == "bear" and (parent == canvas or (parent != null and parent.name == "TutorialBannerGroup") or page == 8):
		var guide := TextureRect.new()
		guide.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		guide.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		guide.texture = _animal_portrait_atlas("bear")
		_put(parent, guide, x, y, w, h)
		return guide

	var icon := _make_icon_rect(key, minf(w, h))
	_put(parent, icon, x, y, w, h)
	return icon


func _animal_portrait_atlas(species_id: String) -> AtlasTexture:
	var pose := AtlasTexture.new()
	pose.atlas = ConceptArt.texture("animals/chr_%s_walk" % species_id)
	pose.region = Rect2(256, 0, 256, 256)
	pose.filter_clip = true
	return pose


func _make_heart_badge(parent: Control, x: float, y: float, size_px: float) -> Control:
	## Authentic Concept A2 heart icon (res://assets/concept_a/ui/heart.png) with preserved aspect ratio & zero extra border.
	var tr := TextureRect.new()
	tr.name = "HeartIconBadge"
	tr.texture = ConceptArt.texture("ui/heart")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return _put(parent, tr, x, y, size_px, size_px)

const GardenEditor := preload("res://scripts/a2/garden_editor.gd")
var _garden_editor: GardenEditor


func _render_page_1_decor_subtab(body: VBoxContainer) -> void:
	var dm := _get_decor_manager()
	if not dm or not dm.get("layout"):
		super._render_page_1_decor_subtab(body)
		return
	if not dm.decor_changed.is_connected(_garden_changed):
		dm.decor_changed.connect(_garden_changed)
	var sc := _make_scroll_in(body)
	var list := _make_scroll_list(sc, 10)
	var counts := {}
	for record in dm.get_recalled_inventory():
		counts[record.id] = counts.get(record.id, 0) + 1
	for item in resort_catalog.get_all_decor_items():
		var id: String = item.id
		var spec: Dictionary = dm.layout.specs[id]
		var card := _make_panel_container("paper", 16, 12, 10)
		list.add_child(card)
		var stack := VBoxContainer.new()
		card.get_node("Margin").add_child(stack)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		stack.add_child(row)
		var thumb := TextureRect.new()
		thumb.set_meta("garden_catalog_id", id)
		thumb.custom_minimum_size = Vector2(78, 78)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if spec.available:
			thumb.texture = load(item.texture_path)
		row.add_child(thumb)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(info)
		info.add_child(_make_flow_label(item.display_name, 19))
		info.add_child(
			_make_flow_label(
				"Trong kho %d   ·   Đã đặt %d" % [counts.get(id, 0), dm.get_placed_count_for_id(id)], 16
			)
		)
		if spec.has("action"):
			info.add_child(
				_make_flow_label(
					"Khách có thể dùng  ·  " + spec.action, 16, HORIZONTAL_ALIGNMENT_LEFT, "38623b", true
				)
			)
		elif spec.attach_hook or spec.dual_pillar:
			info.add_child(
				_make_flow_label("Treo trên mái cổng" if spec.attach_hook else "Có lối đi giữa hai trụ", 16)
			)
		var place := _make_styled_button(
			"Đặt" if spec.available else "Thiếu ảnh",
			"green",
			_open_garden.bind(id, ""),
			spec.available and dm._loaded,
			18,
			Vector2(118, 50)
		)
		place.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(place)
		var n := 0
		for iid in dm.records:
			if dm.records[iid].id != id:
				continue
			n += 1
			var area: String = dm.sites[iid].get("bed", {}).get("name", "Cổng vào")
			var action := "Khách đang dùng" if dm.visits.busy(iid) else "Chỉnh sửa"
			stack.add_child(
				_make_styled_button(
					"%02d   ·   %s     —     %s" % [n, area, action],
					"gold",
					_open_garden.bind(id, iid),
					true,
					16,
					Vector2(0, 46)
				)
			)
	_restore_scroll(sc)
	_sync_shop_cooldown_timer()


func _garden_changed() -> void:
	if page == 1 and build_subtab == 1 and not _garden_editor and is_inside_tree():
		render(false)


func _open_garden(id: String, iid: String) -> void:
	if _garden_editor:
		return
	cancel_hold_upgrade(true)
	_save_current_scroll()
	_garden_editor = GardenEditor.new()
	_garden_editor.theme = canvas.theme
	add_child(_garden_editor)
	canvas.hide()
	_garden_editor.open(self, _get_decor_manager(), id, iid)


func _close_garden() -> void:
	if not _garden_editor:
		return
	_garden_editor.close()
	_garden_editor = null
	canvas.show()
	render(false)


func consume_back() -> bool:
	if _garden_editor:
		_close_garden()
		return true
	return super.consume_back()
