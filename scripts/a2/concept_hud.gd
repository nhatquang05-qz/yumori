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
		"sky":    [Color("b9dfe6"), Color("578593"), 2],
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
	if key in ["panel", "cream", "paper", "sky", "green", "gold", "rose", "plank", "quick"]:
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


var _garden_tab := 1
var _garden_detail := ""
var _garden_stock := ""
var _garden_scroll := {}
var _garden_focus := ""
var _garden_return := ""


func _make_attendance_art_rect(asset_id: String, size_px: float) -> TextureRect:
	if asset_id != "petal_bundle":
		return super._make_attendance_art_rect(asset_id, size_px)
	var art := TextureRect.new()
	art.texture = preload("res://assets/ui/sakura/petal_bundle.png")
	art.custom_minimum_size = Vector2.ONE * size_px
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	return art


func _claim_weekly(id: String, key: String, quote: String) -> void:
	var result: Dictionary = _bound_root.get_node("QuestManager").claim_weekly_chest(id, key, quote)
	if result.ok:
		_bound_root.get_node("AudioManager").play_ui_sfx("ui_click")
		_show_toast("Đã nhận quà tuần!  " + result.items.back().label, true)
	else:
		_show_toast(result.reason, false)
	schedule_refresh(true)


func _render_page_4_quests(body: VBoxContainer) -> void:
	super._render_page_4_quests(body)
	if _toast_text.begins_with("Đã nhận quà tuần!"):
		body.add_child(_make_attendance_art_rect("petal_bundle", 42))


func _garden_button(parent: Control, caption: String, action: Callable, style := "cream", active := true, icon := "", leading: Texture2D = null) -> Button:
	var button := _make_styled_button(caption if icon.is_empty() and not leading else "", style, action, active, 18, Vector2(0, 52))
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	if icon.is_empty() and not leading:
		return button
	var row := HBoxContainer.new()
	row.name = "Content"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8 if leading else 5)
	button.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := _make_flow_label(caption, 18)
	label.name = "Caption"
	label.clip_text = false
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	row.add_child(label)
	var art := TextureRect.new()
	art.texture = leading if leading else load("res://assets/ui/sakura/" + icon + ".png")
	art.custom_minimum_size = Vector2(30, 30)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(art)
	if leading:
		row.move_child(art, 0)
	if not active:
		row.modulate.a = 0.6
	return button


func _price_button(parent: Control, caption: String, price: int, action: Callable, active := true) -> Button:
	return _garden_button(parent, "%s   %d" % [caption, price], action, "green", active, "petal")


func _in_decor_shop() -> bool:
	return page == 10 and shop_tab == ShopViewModel.DECOR_TAB


func _in_garden() -> bool:
	return _in_decor_shop() or (page == 1 and build_subtab == 1)


func _garden_view(tab: int, detail := "", stock := "") -> void:
	if is_instance_valid(_active_scroll) and _garden_detail.is_empty():
		_garden_scroll[_garden_tab] = _active_scroll.scroll_vertical
	if (tab == 0) != _in_decor_shop():
		_close_garden_mock()
	_garden_tab = tab
	_garden_detail = detail
	_garden_stock = stock
	_active_scroll = null
	var offset := int(_garden_scroll.get(tab, 0)) if detail.is_empty() else 0
	if tab == 0:
		_shop_scroll_positions[ShopViewModel.DECOR_TAB] = offset
		if not _in_decor_shop():
			shop_tab = ShopViewModel.DECOR_TAB
			super.show_page(10)
			return
	else:
		_scroll_positions["decor"] = offset
		if page != 1:
			build_subtab = 1
			super.show_page(1)
			return
	render(false)


func _garden_wallet_changed() -> void:
	if not _in_garden() or _garden_editor:
		return
	if not _garden_detail.is_empty():
		render(false)


func _decor_navigation(body: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.name = "DecorNavigation"
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	var titles := ["Đến Tiệm  ›", "Kho", "Bộ sưu tập"]
	for tab in [1, 2, 0]:
		if tab == 0:
			var spacer := Control.new()
			spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(spacer)
		var active: bool = tab == _garden_tab
		var button := Button.new()
		button.text = titles[tab]
		button.custom_minimum_size = Vector2(76, 38)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_size_override("font_size", 16)
		var color := Color("47632e") if active else Color("935224" if tab == 0 else "76583e")
		button.add_theme_color_override("font_color", color)
		button.add_theme_color_override("font_hover_color", color.darkened(0.2))
		button.add_theme_color_override("font_pressed_color", color.darkened(0.3))
		var line := StyleBoxFlat.new()
		line.bg_color = Color.TRANSPARENT
		line.border_color = color
		line.border_width_bottom = 3 if active else 0
		line.content_margin_left = 10
		line.content_margin_right = 10
		line.content_margin_bottom = 3
		button.add_theme_stylebox_override("normal", line)
		var hover := line.duplicate() as StyleBoxFlat
		hover.bg_color = Color(color, 0.08)
		hover.set_corner_radius_all(6)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", hover)
		button.pressed.connect(_garden_view.bind(tab))
		row.add_child(button)


func _render_page_1_decor_subtab(body: VBoxContainer) -> void:
	var shopping := _in_decor_shop()
	if shopping != (_garden_tab == 0):
		_garden_tab = 0 if shopping else 1
		_garden_detail = ""
		_garden_stock = ""
	var dm := _get_decor_manager()
	if not dm or not dm.get("layout"):
		if shopping:
			body.add_child(_make_flow_label("Hãy mở khu vườn để mua đồ trang trí.", 18))
			return
		super._render_page_1_decor_subtab(body)
		return
	if not dm.decor_changed.is_connected(_garden_changed):
		dm.decor_changed.connect(_garden_changed)
	if not dm._loaded or dm._restore_pending or not dm.layout.synced:
		body.add_child(_make_flow_label("Đang chuẩn bị khu vườn…", 20))
		return
	var wallet = dm.wallet
	if not wallet.enabled:
		body.add_child(_make_flow_label("Chưa tải được Sakura. Bạn vẫn có thể dùng đồ trong kho.", 18))
		if shopping:
			return
		_garden_tab = 1
		_garden_detail = ""
	else:
		if not wallet.changed.is_connected(_garden_wallet_changed):
			wallet.changed.connect(_garden_wallet_changed)
		if _garden_detail.is_empty():
			if shopping:
				_garden_button(body, "Nhận Sakura", _sources, "cream", true, "pouch")
			else:
				_decor_navigation(body)
		else:
			_garden_button(body, "Quay lại", _garden_back)
	var sc := _make_scroll_in(body)
	var list := _make_scroll_list(sc, 10)
	var catalog := {}
	var collected := 0
	for item in resort_catalog.get_all_decor_items():
		catalog[item.id] = item
		collected += int(dm.owned(item.id) > 0)
	if _garden_detail == "sources":
		_render_sources(list, wallet)
	elif not _garden_detail.is_empty():
		_offer(list, dm, catalog[_garden_detail])
	elif _garden_tab == 1:
		_inventory(list, dm, catalog)
	else:
		if _garden_tab == 2:
			list.add_child(_make_flow_label("Đã sở hữu  %d / %d" % [collected, catalog.size()], 20, HORIZONTAL_ALIGNMENT_CENTER))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		list.add_child(grid)
		for item in catalog.values():
			var card := _garden_card(grid, dm, item)
			var id: String = item.id
			var placed: int = dm.get_placed_count_for_id(id)
			var owned: int = dm.owned(id)
			card.add_child(_make_flow_label("Kho %d   ·   Đã đặt %d" % [owned - placed, placed], 16, HORIZONTAL_ALIGNMENT_CENTER))
			var spec: Dictionary = dm.layout.specs[id]
			if spec.available and not spec.get("slots", []).is_empty():
				card.add_child(_make_flow_label("Khách có thể dùng", 16, HORIZONTAL_ALIGNMENT_CENTER, "38623b"))
			var full: bool = owned >= wallet.items[id].max_owned or (id == "chime" and owned >= dm.layout.hooks.size())
			var buy: Button
			if full and _garden_tab == 0:
				buy = _garden_button(card, "Đã đủ", Callable(), "green", false)
			else:
				var caption := "Mua" if _garden_tab == 0 else "Xem"
				buy = _price_button(card, caption, wallet.items[id].price, _garden_view.bind(_garden_tab, id), spec.available)
			buy.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
			if _garden_tab == 2:
				var art := card.get_child(0) as TextureRect
				art.mouse_filter = Control.MOUSE_FILTER_PASS
				art.gui_input.connect(_collection_tap.bind(id))
			if _garden_focus == id:
				_garden_focus = ""
				_focus_offer.call_deferred(sc, buy)
	_restore_scroll(sc)
	_sync_shop_cooldown_timer()


func _collection_tap(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_garden_view(2, id)


func _focus_offer(sc: ScrollContainer, buy: Button) -> void:
	await get_tree().process_frame
	if is_instance_valid(buy) and is_instance_valid(sc):
		sc.ensure_control_visible(buy.get_parent())
		buy.grab_focus()


func _garden_card(parent: Control, dm: Node, item: Variant) -> VBoxContainer:
	var card := _make_panel_container("paper", 16, 10, 10)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var stack := VBoxContainer.new()
	card.get_node("Margin").add_child(stack)
	stack.add_child(_garden_thumbnail(dm, item))
	stack.add_child(_make_flow_label(item.display_name, 19, HORIZONTAL_ALIGNMENT_CENTER))
	return stack


func _garden_thumbnail(dm: Node, item: Variant) -> TextureRect:
	var thumb := TextureRect.new()
	thumb.set_meta("garden_catalog_id", item.id)
	thumb.custom_minimum_size = Vector2(78, 94)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if dm.layout.specs[item.id].available:
		thumb.texture = load(item.texture_path)
	if _garden_tab == 2 and dm.owned(item.id) == 0:
		thumb.modulate = Color(0.2, 0.15, 0.1, 0.42)
	return thumb


func _inventory(list: Control, dm: Node, catalog: Dictionary) -> void:
	if dm.get_recalled_inventory().is_empty() and dm.get_placed_decor_list().is_empty():
		list.add_child(_make_flow_label("Kho đang trống. Bạn có thể mua đồ trang trí trong Tiệm.", 18, HORIZONTAL_ALIGNMENT_CENTER, "65472c", true))
	var index := {}
	for copy in dm.get_recalled_inventory() + dm.get_placed_decor_list():
		var id: String = copy.id
		if not catalog.has(id):
			list.add_child(_make_flow_label("%s · %s" % [id, copy.get("reason", "Thiếu ảnh")], 16))
			continue
		var iid: String = copy.instance_id
		var panel := _make_panel_container("paper", 16, 14, 10)
		list.add_child(panel)
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 8)
		panel.get_node("Margin").add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		card.add_child(row)
		var thumb := _garden_thumbnail(dm, catalog[id])
		thumb.custom_minimum_size = Vector2(88, 76)
		row.add_child(thumb)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(info)
		info.add_child(_make_flow_label(catalog[id].display_name, 19, HORIZONTAL_ALIGNMENT_LEFT, "4a2b18", true))
		index[id] = index.get(id, 0) + 1
		var placed: bool = dm.records.has(iid)
		var location: String = copy.get("reason", "Trong kho")
		if placed:
			location = dm.sites[iid].get("bed", {}).get("name", "Cổng vào")
		info.add_child(_make_flow_label("Bản %d  ·  %s" % [index[id], location], 15, HORIZONTAL_ALIGNMENT_LEFT, "80634a", true))
		if placed:
			var actions := HBoxContainer.new()
			actions.add_theme_constant_override("separation", 12)
			card.add_child(actions)
			_inventory_action(actions, "Tìm vị trí", "sky", preload("res://assets/ui/garden/locate.svg"), _open_garden.bind(id, iid))
			_inventory_action(actions, "Di chuyển", "green", preload("res://assets/ui/garden/move.svg"), _open_garden.bind(id, iid, "", true))
			_inventory_action(actions, "Cất đi", "gold", preload("res://assets/ui/garden/store.svg"), _store_decor.bind(iid))
		else:
			var place := _garden_button(row, "Đặt", _open_garden.bind(id, "", iid), "green", dm.layout.specs[id].available)
			place.custom_minimum_size = Vector2(116, 48)
			place.size_flags_horizontal = Control.SIZE_SHRINK_END
			place.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _inventory_action(row: HBoxContainer, title: String, style: String, icon: Texture2D, action: Callable) -> void:
	var button := _garden_button(row, title, action, style, true, "", icon)
	button.name = "Garden_" + icon.resource_path.get_file().get_basename()
	button.custom_minimum_size.y = 50
	var normal := button.get_theme_stylebox("normal") as StyleBoxFlat
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = normal.bg_color.darkened(0.12)
	pressed.shadow_size = 0
	button.add_theme_stylebox_override("pressed", pressed)
	_attach_shop_press_feedback(button)


func _store_decor(iid: String) -> void:
	var dm := _get_decor_manager()
	_save_current_scroll()
	if dm.recall_decor(iid):
		_show_toast("Đã cất vào kho", true)
	else:
		_show_toast(dm.message, false)
	render(false)


func _offer(list: Control, dm: Node, item: Variant) -> void:
	var card := _garden_card(list, dm, item)
	var id: String = item.id
	var price := int(dm.wallet.items[id].price)
	var balance := int(dm.wallet.state.balance)
	var has_site: bool = not dm.suggestions(id).is_empty()
	if _garden_stock != "":
		card.add_child(_make_flow_label("Đã thêm vào kho", 19, HORIZONTAL_ALIGNMENT_CENTER, "38623b"))
		_garden_button(card, "Đặt ngay" if has_site else "Tìm vị trí", _place_purchase.bind(id, _garden_stock), "green")
		_garden_button(card, "Để trong kho", _garden_view.bind(1))
		return
	card.add_child(_make_flow_label("Giá %d Sakura  ·  Đã có %d / %d" % [price, dm.owned(id), dm.wallet.items[id].max_owned], 19, HORIZONTAL_ALIGNMENT_CENTER))
	if _garden_tab == 2:
		_garden_button(card, "Đến Tiệm", _find_offer.bind(id), "gold")
		return
	var condition := "Cần bãi cỏ bằng phẳng trong khu đã mở và chừa lối đi cho khách. Nếu chưa có chỗ, món sẽ ở trong kho."
	if not has_site:
		condition = "Chưa có vị trí gợi ý phù hợp. " + condition
	if id == "chime":
		condition = "Chỉ treo được ở mái cổng vào. Còn %d móc trống." % (dm.layout.hooks.size() - dm._hook_occupants.size())
	card.add_child(_make_flow_label(condition, 18, HORIZONTAL_ALIGNMENT_CENTER, "65472c", true))
	if balance < price:
		_garden_button(card, "Cần thêm %d Sakura" % (price - balance), _sources, "gold", true, "pouch")
	else:
		card.add_child(_make_flow_label("Sau khi mua còn %d Sakura" % (balance - price), 19, HORIZONTAL_ALIGNMENT_CENTER))
		_price_button(card, "Xác nhận mua", price, _buy_copy.bind(id, dm.wallet.state.next_seq))


func _find_offer(id: String) -> void:
	_garden_focus = id
	_garden_view(0)


func _buy_copy(id: String, seq: int) -> void:
	var dm := _get_decor_manager()
	var stock: String = dm.buy(id, seq)
	if stock.is_empty():
		_show_toast("Không mua được. Hãy kiểm tra lại kho và số dư.", false)
		render(false)
	else:
		_garden_view(0, id, stock)


func _place_purchase(id: String, stock: String) -> void:
	_garden_view(1)
	_open_garden(id, "", stock)


func _sources() -> void:
	if _garden_detail != "sources":
		_garden_return = _garden_detail
		_garden_view(_garden_tab, "sources", _garden_stock)


func _close_garden_mock() -> void:
	var ads := get_node("/root/RewardedAdsManager")
	if ads.is_mock_mode() and ads.is_showing() and ads.get_active_placement_id() == "garden_sakura":
		ads.get_provider().close_early()


func show_page(n: int) -> void:
	if _in_garden() and page != n:
		_close_garden_mock()
	if (_in_garden() and page != n and not (page == 1 and n == 9)) or (_zones_from_build and n != 1):
		_garden_detail = ""
		_garden_stock = ""
	super.show_page(n)


func set_shop_tab(idx: int) -> void:
	if _in_decor_shop() and idx != shop_tab:
		_close_garden_mock()
		_garden_detail = ""
		_garden_stock = ""
	super.set_shop_tab(idx)


func _set_build_subtab(idx: int) -> void:
	if idx != 1 and build_subtab == 1:
		_close_garden_mock()
		_garden_detail = ""
		_garden_stock = ""
	super._set_build_subtab(idx)


func _garden_back() -> void:
	if _garden_detail == "sources":
		_close_garden_mock()
		_garden_view(_garden_tab, _garden_return, _garden_stock)
	else:
		_garden_view(_garden_tab)


func _render_sources(list: Control, wallet: RefCounted) -> void:
	var r: Dictionary = wallet.rewards
	var st: Dictionary = wallet.state
	var shop: Node = wallet.shop
	var ads := get_node("/root/RewardedAdsManager")
	list.add_child(_make_flow_label("Nhận cánh hoa anh đào", 22, HORIZONTAL_ALIGNMENT_CENTER))
	var paid := 0
	var maximum := 0
	for i in r.daily_completion_by_order.size():
		maximum += int(r.daily_completion_by_order[i])
		if i < st.daily_paid_count:
			paid = maximum
	_garden_button(list, "Nhiệm vụ ngày   %d / %d" % [paid, maximum], _quests_for_petals.bind(false), "cream", true, "petal_bundle")
	var weekly := 0
	var limit := 0
	for id in r.weekly_chests:
		limit += int(r.weekly_chests[id])
		if get_node("/root/QuestManager").weekly.state.claimed.get(id, false):
			weekly += int(r.weekly_chests[id])
	_garden_button(list, "Rương tuần   %d / %d" % [weekly, limit], _quests_for_petals.bind(true), "cream", true, "petal_bundle")
	var vip := 0
	var cap := 0
	for key in r.vip_by_min_served:
		cap += int(r.vip_by_min_served[key]) * wallet.gm.vip.rules.guests.size()
		for level in st.vip_paid.values():
			if int(level) >= int(key):
				vip += int(r.vip_by_min_served[key])
	var thresholds := ", ".join(r.vip_by_min_served.keys())
	list.add_child(_make_flow_label("Tình bạn VIP   %d / %d  ·  Lần phục vụ %s" % [vip, cap, thresholds], 18))
	var earned := 0
	for milestone in r.garden.completed_visits:
		if st.visits >= milestone:
			earned += int(r.garden.petals_each)
	list.add_child(_make_flow_label("Thư khách hôm nay   %d / %d" % [earned, r.garden.daily_cap], 18))
	_garden_button(list, "Nhận tất cả (%d)" % st.letters.size(), _collect_letters, "green", not st.letters.is_empty(), "thank_you")
	var ad: Dictionary = r.rewarded
	var left: int = shop.get_reward_daily_remaining(ad.id)
	var row := HBoxContainer.new()
	list.add_child(row)
	var play := _garden_button(row, "▶", _watch_petals, "green", left > 0 and ads.is_available() and not shop.has_pending_sakura())
	play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	play.custom_minimum_size = Vector2(56, 56)
	var circle := play.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
	circle.set_corner_radius_all(28)
	play.add_theme_stylebox_override("normal", circle)
	row.add_theme_constant_override("separation", 14)
	var label := "Video  +%d Sakura   ·   Còn %d / %d lượt" % [ad.amount, left, ad.daily_limit]
	if not ads.is_available():
		label = "Chưa có quảng cáo"
	elif shop.has_pending_sakura():
		label = "Đang thử lưu lại phần thưởng…"
	var info := _make_flow_label(label, 18, HORIZONTAL_ALIGNMENT_LEFT, "4a2b18", true)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(info)
	if ads.is_mock_mode() and ads.is_showing() and ads.get_active_placement_id() == ad.placement_id:
		play.disabled = true
		_render_shop_mock_ad_popup(list)


func _collect_letters() -> void:
	var amount: int = _get_decor_manager().wallet.collect()
	_show_toast("+%d Sakura" % amount if amount else "Chưa lưu được thư", amount > 0)
	render(false)


func _quests_for_petals(week: bool) -> void:
	_garden_detail = ""
	_weekly_tab = week
	show_page(4)


func _watch_petals() -> void:
	var result: Dictionary = get_node("/root/ShopManager").request_ad_reward("gift_video_sakura")
	if not result.ok:
		_show_toast(result.reason, false)
	render(false)


func _on_shop_gift_reward_claimed(id: String, kind: String, amount: String, art: String, tx: String) -> void:
	if kind == "sakura_petals":
		_show_toast(amount, true)
		return
	super._on_shop_gift_reward_claimed(id, kind, amount, art, tx)


func _garden_changed() -> void:
	if _in_garden() and not _garden_editor and is_inside_tree():
		render(false)


func _open_garden(id: String, iid: String, stock := "", moving := false) -> void:
	if _garden_editor:
		return
	cancel_hold_upgrade(true)
	_save_current_scroll()
	_garden_editor = GardenEditor.new()
	_garden_editor.theme = canvas.theme
	add_child(_garden_editor)
	canvas.hide()
	_garden_editor.open(self, _get_decor_manager(), id, iid, stock, moving)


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
	if _in_garden() and not _garden_detail.is_empty():
		_garden_back()
		return true
	return super.consume_back()
