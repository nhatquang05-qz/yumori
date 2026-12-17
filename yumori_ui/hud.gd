extends CanvasLayer

## Official Yumori Cozy UI HUD & 10-Page Modal System (Godot 4.4 / Portrait-first Android).
## - Preserves hand-painted PNG art, yumori.tres theme, and Open Sans Vietnamese font.
## - Uses NinePatchRect for stretchable frames so sakura flower corners never distort.
## - 100% signal-driven with per-frame coalescing (zero _process polling).
## - Emits stable action codes via `requested(action, id)` and executes verified manager calls.
## - Blocks world camera pan/zoom while any popup is open; supports Android Back & touch scroll.

signal requested(action: String, id: String)
signal action_feedback(action: String, id: String, success: bool, message: String)

@export var demo: bool = false

const ART: String = "res://yumori_ui/art/"
const THEME_RES: Theme = preload("res://yumori_ui/yumori.tres")
const BASE_W: float = 720.0
const BASE_H: float = 1280.0

const PETS: PackedStringArray = [
	"capybara", "rabbit", "cat", "panda", "fox",
	"bear", "shiba", "duck", "penguin", "otter",
	"koala", "polar_bear", "lop_rabbit", "tanuki", "red_panda",
	"squirrel", "hedgehog", "hamster", "arctic_fox", "deer",
]

const TITLES: PackedStringArray = [
	"Khu nghỉ dưỡng",
	"Công trình",
	"Nhân viên",
	"Sổ khách",
	"Nhiệm vụ",
	"Thành tựu",
	"Thu nhập vắng mặt",
	"Cài đặt",
	"Hướng dẫn",
	"Mở rộng",
]

const BUILDING_ICONS: Dictionary = {
	"reception": "reception",
	"reception_2": "reception",
	"main_onsen": "bathhouse",
	"main_onsen_2": "bathhouse",
	"tea_house": "tea_house",
	"tea_house_2": "tea_house",
	"food_stall": "shop",
	"food_stall_2": "shop",
	"souvenir_shop": "bag",
	"souvenir_shop_2": "bag",
	"private_bath": "water",
	"private_bath_2": "water",
	"private_bath_3": "water",
	"massage_house": "heart",
	"massage_house_2": "heart",
	"guest_house": "ryokan",
	"guest_house_2": "ryokan",
	"watermill": "watermill",
}

const STAFF_ICONS: Dictionary = {
	"staff_bear_reception": "bear",
	"staff_cat_tea": "cat",
	"staff_shiba_chef": "shiba",
	"staff_rabbit_inn": "rabbit",
	"staff_panda_masseur": "panda",
	"staff_tanuki_shop": "tanuki",
	"staff_otter_mill": "otter",
}

const TUTORIAL_TEXTS: PackedStringArray = [
	"Chào mừng bạn đến với Yumori! Mình là Mugi, hướng dẫn viên suối nước nóng.",
	"Hãy quan sát những vị khách động vật đầu tiên bước qua cổng khu nghỉ dưỡng.",
	"Khách sẽ tự chọn dịch vụ tại Quầy lễ tân, Suối nước nóng hoặc Trà quán.",
	"Khi dịch vụ hoàn tất, bạn sẽ tự động nhận doanh thu xu để phát triển làng.",
	"Mở mục Xây dựng để xem chi tiết và nâng cấp các công trình yêu thích.",
	"Ghé Sổ khách để sưu tầm 20 loài động vật và nhận phần thưởng khám phá.",
	"Xem mục Nhiệm vụ mỗi ngày và Thành tựu để nhận thêm xu và đá quý nhé!",
	"Bạn đã hoàn thành hướng dẫn! Chúc bạn xây dựng khu nghỉ dưỡng thật ấm áp.",
]

## NinePatchRect is used for large stretchable frames so sakura flower corners never distort;
## small pre-proportioned pill buttons/bars (green, gold, rose, bar, cream) render via scaled TextureRect
## so their 407x179 source art scales down cleanly without 1:1 margin pinching.
const NINE_PATCH_MARGINS: Dictionary = {
	"panel": [145, 138, 145, 138],
	"paper": [48, 48, 48, 48],
	"plank": [70, 42, 70, 42],
}

var page: int = -1
var build_subtab: int = 0 # 0 = Công trình (4.2), 1 = Trang trí (4.3)
var upgrade_mode: String = "x1" # "x1", "x10", "x100", "MAX"
var selected_building_id: String = "" # Floating direct facility tap card
var resort_catalog: ResortCatalog = ResortCatalog.new()
var canvas: Control = null
var data: Dictionary = {}
var profile_data: Dictionary = {}
var buildings_vm: Array[Dictionary] = []
var staff_vm: Array[Dictionary] = []
var collection_vm: Dictionary = {}
var quests_vm: Dictionary = {}
var offline_vm: Dictionary = {}
var zones_vm: Array[Dictionary] = []
var settings_vm: Dictionary = {}
var tutorial_vm: Dictionary = {}

var _bound_root: Node = null
var _signals_bound: bool = false
var _refresh_queued: bool = false
var _action_in_flight: bool = false
var _scroll_positions: Dictionary = {} # page -> int
var _active_scroll: ScrollContainer = null
var _toast_text: String = ""
var _toast_ok: bool = true
var _toast_timer: SceneTreeTimer = null
var _tex_cache: Dictionary = {}


func _ready() -> void:
	canvas = Control.new()
	canvas.name = "YumoriUICanvas"
	canvas.theme = THEME_RES
	canvas.size = Vector2(BASE_W, BASE_H)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)

	get_viewport().size_changed.connect(fit)
	fit()

	if not demo:
		call_deferred("_auto_bind_and_refresh")
	else:
		render()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if not selected_building_id.is_empty():
			close_facility_card()
		elif page >= 0:
			show_page(-1)


func _unhandled_input(event: InputEvent) -> void:
	if page < 0 and selected_building_id.is_empty():
		return
	if event.is_action_pressed("ui_cancel"):
		if not selected_building_id.is_empty():
			close_facility_card()
		else:
			show_page(-1)
		get_viewport().set_input_as_handled()
		return
	# Block pan/zoom/tap from reaching HybridCamera3D while any modal popup or facility card is open
	if event is InputEventMouseButton or event is InputEventMouseMotion or event is InputEventScreenTouch or event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()


func is_popup_open() -> bool:
	return page >= 0 or not selected_building_id.is_empty()


func open_facility_card(building_id: String) -> void:
	if building_id.is_empty():
		return
	page = -1
	selected_building_id = building_id
	_toast_text = ""
	if not demo and _bound_root != null:
		refresh(_bound_root)
	else:
		render(false)


func close_facility_card() -> void:
	if selected_building_id.is_empty():
		return
	selected_building_id = ""
	_toast_text = ""
	render(false)


func set_upgrade_mode(mode: String) -> void:
	var clean: String = mode if mode in ["x1", "x10", "x100", "MAX"] else "x1"
	if upgrade_mode == clean:
		return
	upgrade_mode = clean
	if not demo and _bound_root != null:
		refresh(_bound_root)
	else:
		render(false)


func fit() -> void:
	if canvas == null or get_viewport() == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return

	# Respect portrait safe area ONLY on mobile devices where safe area is inside window bounds
	var usable_pos: Vector2 = Vector2.ZERO
	var usable_size: Vector2 = vp
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		var safe: Rect2i = DisplayServer.get_display_safe_area()
		var win_size: Vector2i = DisplayServer.window_get_size()
		if safe.size.x > 0 and safe.size.y > 0 and win_size.x > 0 and win_size.y > 0 and safe.size.x <= win_size.x and safe.size.y <= win_size.y:
			var sx: float = vp.x / float(win_size.x)
			var sy: float = vp.y / float(win_size.y)
			usable_pos = Vector2(safe.position.x * sx, safe.position.y * sy)
			usable_size = Vector2(safe.size.x * sx, safe.size.y * sy)

	var f: float = minf(usable_size.x / BASE_W, usable_size.y / BASE_H)
	canvas.scale = Vector2.ONE * f
	canvas.position = usable_pos + (usable_size - canvas.size * f) * 0.5


func _auto_bind_and_refresh() -> void:
	if get_tree() == null:
		return
	var root: Node = get_tree().root
	bind_managers(root)
	refresh(root)


func bind_managers(root: Node) -> void:
	if root == null:
		return
	_bound_root = root
	if _signals_bound:
		return
	_signals_bound = true

	_connect_sig(root, "EconomyManager", "currency_changed", _on_any_4)
	_connect_sig(root, "EconomyManager", "currency_bn_changed", _on_any_4)
	_connect_sig(root, "EconomyManager", "statistics_changed", _on_any_0)
	_connect_sig(root, "BuildingManager", "building_state_changed", _on_any_2)
	_connect_sig(root, "BuildingManager", "building_constructed", _on_any_1)
	_connect_sig(root, "BuildingManager", "building_upgraded", _on_any_3)
	_connect_sig(root, "BuildingManager", "total_income_changed", _on_any_1)
	_connect_sig(root, "ResortProgressionManager", "resort_exp_changed", _on_any_3)
	_connect_sig(root, "ResortProgressionManager", "resort_level_up", _on_any_1)
	_connect_sig(root, "ResortProgressionManager", "zone_unlocked", _on_any_1)
	_connect_sig(root, "OfflineProgressManager", "offline_summary_ready", _on_any_1)
	_connect_sig(root, "OfflineProgressManager", "offline_rewards_claimed", _on_any_3)
	_connect_sig(root, "AnimalCollectionManager", "animal_discovered", _on_any_3)
	_connect_sig(root, "AnimalCollectionManager", "collection_updated", _on_any_0)
	_connect_sig(root, "QuestManager", "quest_progress_updated", _on_any_4)
	_connect_sig(root, "QuestManager", "quest_completed", _on_any_2)
	_connect_sig(root, "QuestManager", "quest_reward_claimed", _on_any_4)
	_connect_sig(root, "QuestManager", "daily_quests_refreshed", _on_any_1)
	_connect_sig(root, "StaffManager", "staff_exp_changed", _on_any_3)
	_connect_sig(root, "StaffManager", "staff_leveled_up", _on_any_2)
	_connect_sig(root, "SettingsManager", "settings_changed", _on_any_2)
	_connect_sig(root, "TutorialManager", "tutorial_step_changed", _on_any_2)
	_connect_sig(root, "TutorialManager", "tutorial_finished", _on_any_1)


func _connect_sig(root: Node, mgr_name: String, sig_name: String, cb: Callable) -> void:
	var mgr: Node = root.get_node_or_null(mgr_name)
	if mgr != null and mgr.has_signal(sig_name) and not mgr.is_connected(sig_name, cb):
		mgr.connect(sig_name, cb)


func _on_any_0() -> void:
	schedule_refresh()

func _on_any_1(_a: Variant) -> void:
	schedule_refresh()

func _on_any_2(_a: Variant, _b: Variant) -> void:
	schedule_refresh()

func _on_any_3(_a: Variant, _b: Variant, _c: Variant) -> void:
	schedule_refresh()

func _on_any_4(_a: Variant, _b: Variant, _c: Variant, _d: Variant) -> void:
	schedule_refresh()


func schedule_refresh() -> void:
	if demo or _refresh_queued:
		return
	_refresh_queued = true
	call_deferred("_flush_refresh")


func _flush_refresh() -> void:
	_refresh_queued = false
	var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
	if root != null:
		refresh(root)


func refresh(root: Node) -> void:
	if demo or root == null:
		return
	_bound_root = root
	bind_managers(root)

	data = UIIntegrationAPI.get_hud_view_model(root)
	profile_data = UIIntegrationAPI.get_resort_profile_view_model(root)
	buildings_vm = UIIntegrationAPI.get_all_buildings_view_model(root, upgrade_mode)
	staff_vm = UIIntegrationAPI.get_staff_view_model(root)
	collection_vm = UIIntegrationAPI.get_collection_view_model(root)
	quests_vm = UIIntegrationAPI.get_quests_view_model(root)
	offline_vm = UIIntegrationAPI.get_offline_summary_view_model(root)
	zones_vm = UIIntegrationAPI.get_zones_view_model(root)
	settings_vm = UIIntegrationAPI.get_settings_view_model(root)
	tutorial_vm = UIIntegrationAPI.get_tutorial_view_model(root)

	render(false)


func show_page(n: int) -> void:
	var p_prev: int = page
	_save_current_scroll()
	var opening_new: bool = (n >= 0 and page != n)
	selected_building_id = ""
	page = n
	_toast_text = ""

	# Event-driven UI audio (never restarts background music!)
	var am: Node = _bound_root.get_node_or_null("AudioManager") if _bound_root != null else null
	if am != null and am.has_method("play_ui_sfx"):
		if n >= 0 and p_prev < 0:
			am.call("play_ui_sfx", "ui_modal_open")
		elif n < 0 and p_prev >= 0:
			am.call("play_ui_sfx", "ui_modal_close")
		elif n != p_prev:
			am.call("play_ui_sfx", "ui_click")

	# Notify TutorialManager on page views (event-driven, zero polling)
	var tut: Node = _bound_root.get_node_or_null("TutorialManager") if _bound_root != null else null
	if tut != null and tut.has_method("notify_event"):
		if n == 3:
			tut.call("notify_event", "collection_opened")
		elif n == 4:
			tut.call("notify_event", "quests_opened")

	if not demo and _bound_root != null:
		refresh(_bound_root)
		if opening_new:
			_animate_modal_open()
	else:
		render(opening_new)


func _save_current_scroll() -> void:
	if page >= 0 and _active_scroll != null and is_instance_valid(_active_scroll):
		_scroll_positions[page] = _active_scroll.scroll_vertical


func dispatch_action(action: String, id: String, extra: Variant = null) -> bool:
	## Executes a stable UI action code against real game managers with double-tap protection.
	if _action_in_flight:
		return false
	_action_in_flight = true
	requested.emit(action, id)
	var am_act: Node = _bound_root.get_node_or_null("AudioManager") if _bound_root != null else null
	if am_act != null and am_act.has_method("play_ui_sfx"):
		am_act.call("play_ui_sfx", "ui_click")

	var ok: bool = false
	var msg: String = ""
	var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)

	if not demo and root != null:
		var bm: Node = root.get_node_or_null("BuildingManager")
		var sm: Node = root.get_node_or_null("StaffManager")
		var cm: Node = root.get_node_or_null("AnimalCollectionManager")
		var qm: Node = root.get_node_or_null("QuestManager")
		var off: Node = root.get_node_or_null("OfflineProgressManager")
		var rp: Node = root.get_node_or_null("ResortProgressionManager")
		var set_mgr: Node = root.get_node_or_null("SettingsManager")
		var tut: Node = root.get_node_or_null("TutorialManager")

		match action:
			"building_unlock":
				ok = bm != null and bool(bm.call("unlock_building", id))
				msg = "Đã mở khóa công trình!" if ok else "Chưa thể mở khóa"
			"building_construct":
				ok = bm != null and bool(bm.call("start_construction", id))
				msg = "Đã xây công trình mới!" if ok else "Không đủ xu hoặc chưa sẵn sàng"
			"building_upgrade":
				ok = bm != null and bool(bm.call("start_upgrade", id, false))
				msg = "Đã nâng cấp công trình!" if ok else "Không đủ xu"
			"building_upgrade_bulk":
				var mode_s: String = str(extra) if extra != null else upgrade_mode
				var added: int = int(bm.call("upgrade_bulk", id, mode_s)) if (bm != null and bm.has_method("upgrade_bulk")) else 0
				ok = added > 0
				var bd_after: BuildingData = bm.call("get_building", id) as BuildingData if bm != null else null
				var new_lvl: int = bd_after.current_level if bd_after != null else 1
				msg = ("Đã nâng +%d cấp (Lv.%d)!" % [added, new_lvl]) if ok else "Không đủ xu để nâng cấp"
			"staff_upgrade":
				ok = sm != null and bool(sm.call("upgrade_staff", id))
				msg = "Đã nâng cấp nhân viên!" if ok else "Không đủ xu hoặc đã tối đa"
			"collection_claim":
				ok = cm != null and bool(cm.call("claim_discovery_reward", id))
				msg = "Đã nhận thưởng khám phá!" if ok else "Đã nhận hoặc chưa khám phá"
			"quest_daily_claim":
				ok = qm != null and bool(qm.call("claim_reward", "daily", id))
				msg = "Đã nhận thưởng nhiệm vụ!" if ok else "Chưa hoàn thành hoặc đã nhận"
			"quest_prog_claim":
				ok = qm != null and bool(qm.call("claim_reward", "progression", id))
				msg = "Đã nhận thưởng tiến trình!" if ok else "Chưa hoàn thành hoặc đã nhận"
			"achievement_claim":
				ok = qm != null and bool(qm.call("claim_reward", "achievement", id))
				msg = "Đã nhận thưởng thành tựu!" if ok else "Chưa đạt hoặc đã nhận"
			"offline_claim":
				if off != null and off.has_method("claim_offline_rewards_bn"):
					var paid_bn: BigNumber = off.call("claim_offline_rewards_bn", false) as BigNumber
					ok = paid_bn != null and paid_bn.is_positive()
					msg = ("Đã nhận +%s xu!" % paid_bn.format()) if ok else "Không có thưởng vắng mặt"
				else:
					var paid: int = int(off.call("claim_offline_rewards", false)) if off != null else 0
					ok = paid > 0
					msg = ("Đã nhận +%s xu!" % fmt_num(paid)) if ok else "Không có thưởng vắng mặt"
			"zone_unlock":
				ok = rp != null and bool(rp.call("unlock_zone", id))
				msg = "Đã mở khóa khu vực mới!" if ok else "Chưa đủ cấp, khách hoặc xu"
			"decor_preview":
				var dm: Node = _get_decor_manager()
				if dm != null and dm.has_method("start_placement_preview"):
					ok = bool(dm.call("start_placement_preview", id))
					if ok:
						show_page(-1)
						msg = "Chạm lên bãi đất hoặc móc treo để đặt!"
			"decor_recall":
				var dm_r: Node = _get_decor_manager()
				if dm_r != null and dm_r.has_method("get_first_instance_id_for_decor"):
					var iid: String = str(dm_r.call("get_first_instance_id_for_decor", id))
					if not iid.is_empty():
						ok = bool(dm_r.call("recall_decor", iid))
						msg = "Đã thu hồi trang trí!" if ok else "Không thể thu hồi"
			"decor_cancel":
				var dm_c: Node = _get_decor_manager()
				if dm_c != null and dm_c.has_method("cancel_preview"):
					dm_c.call("cancel_preview")
					ok = true
			"setting_music":
				if set_mgr != null:
					set_mgr.call("set_music_volume", clampf(float(extra), 0.0, 1.0))
					ok = true
			"setting_sfx":
				if set_mgr != null:
					set_mgr.call("set_sfx_volume", clampf(float(extra), 0.0, 1.0))
					ok = true
			"setting_ambience":
				if set_mgr != null and set_mgr.has_method("set_ambience_volume"):
					set_mgr.call("set_ambience_volume", clampf(float(extra), 0.0, 1.0))
					ok = true
			"setting_muted":
				if set_mgr != null and set_mgr.has_method("set_muted"):
					set_mgr.call("set_muted", not bool(set_mgr.get("muted")))
					ok = true
			"setting_quality":
				if set_mgr != null:
					var cur_q: String = str(set_mgr.get("graphics_quality"))
					var next_q: String = "MEDIUM" if cur_q == "HIGH" else ("LOW" if cur_q == "MEDIUM" else "HIGH")
					set_mgr.call("set_graphics_quality", next_q)
					ok = true
			"setting_fps":
				if set_mgr != null:
					var next_fps: int = 30 if int(set_mgr.get("fps_limit")) >= 60 else 60
					set_mgr.call("set_fps_limit", next_fps)
					ok = true
			"setting_language":
				if set_mgr != null:
					var cur_l: String = str(set_mgr.get("language"))
					var next_l: String = "en" if cur_l == "vi" else ("ja" if cur_l == "en" else "vi")
					set_mgr.call("set_language", next_l)
					ok = true
			"setting_vibration":
				if set_mgr != null:
					set_mgr.call("set_vibration_enabled", not bool(set_mgr.get("vibration_enabled")))
					ok = true
			"setting_reduced_motion":
				if set_mgr != null:
					set_mgr.call("set_reduced_motion", not bool(set_mgr.get("reduced_motion")))
					ok = true
			"tutorial_next":
				if tut != null:
					if bool(tut.call("is_completed")):
						show_page(-1)
						ok = true
					else:
						ok = bool(tut.call("advance_step"))
						if bool(tut.call("is_completed")):
							msg = "Đã hoàn thành hướng dẫn!"
			"tutorial_skip":
				if tut != null:
					tut.call("skip_tutorial")
					ok = true
					show_page(-1)

	if not msg.is_empty():
		_show_toast(msg, ok)

	action_feedback.emit(action, id, ok, msg)
	_action_in_flight = false
	schedule_refresh()
	return ok


func _show_toast(text: String, is_ok: bool) -> void:
	_toast_text = text
	_toast_ok = is_ok
	if get_tree() != null:
		_toast_timer = get_tree().create_timer(2.2)
		_toast_timer.timeout.connect(func() -> void:
			if _toast_text == text:
				_toast_text = ""
				schedule_refresh()
		)


static func fmt_num(value: Variant) -> String:
	return BigNumber.format_value(value)


static func fmt_duration_vn(seconds: int) -> String:
	var s: int = maxi(0, seconds)
	var h: int = int(s / 3600)
	var m: int = int((s % 3600) / 60)
	if h > 0:
		return "%d giờ %d phút" % [h, m]
	if m > 0:
		return "%d phút" % m
	return "%d giây" % s


func _load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var t: Texture2D = load(path) as Texture2D
		_tex_cache[path] = t
		return t
	return null


func _put(parent: Control, ctrl: Control, x: float, y: float, w: float, h: float) -> Control:
	parent.add_child(ctrl)
	ctrl.position = Vector2(x, y)
	ctrl.size = Vector2(w, h)
	ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ctrl


func _skin(parent: Control, key: String, x: float, y: float, w: float, h: float) -> Control:
	var tex: Texture2D = _load_tex(ART + key + ".png")
	if NINE_PATCH_MARGINS.has(key) and tex != null:
		var np := NinePatchRect.new()
		np.texture = tex
		var m: Array = NINE_PATCH_MARGINS[key]
		np.patch_margin_left = mini(int(m[0]), int(w * 0.45))
		np.patch_margin_top = mini(int(m[1]), int(h * 0.45))
		np.patch_margin_right = mini(int(m[2]), int(w * 0.45))
		np.patch_margin_bottom = mini(int(m[3]), int(h * 0.45))
		return _put(parent, np, x, y, w, h)
	var tr := TextureRect.new()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.texture = tex
	return _put(parent, tr, x, y, w, h)


func _icon(parent: Control, key: String, x: float, y: float, w: float, h: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if PETS.has(key):
		var sheet: Texture2D = _load_tex(ART + "chr_" + key + "_idle.png")
		if sheet != null:
			var a := AtlasTexture.new()
			a.atlas = sheet
			a.region = Rect2(0, 0, sheet.get_width() / 4.0, sheet.get_height())
			tr.texture = a
	else:
		var direct: String = ART + key + ".png"
		var prefixed: String = ART + "ui_" + key + ".png"
		tr.texture = _load_tex(direct if ResourceLoader.exists(direct) else prefixed)
	_put(parent, tr, x, y, w, h)
	return tr


func _label(
	parent: Control,
	text_val: Variant,
	x: float,
	y: float,
	w: float,
	h: float,
	fs: int = 22,
	light: bool = false,
	align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER,
	wrap: bool = false
) -> Label:
	var l := Label.new()
	l.text = str(text_val)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", fs)
	if light:
		l.add_theme_color_override("font_color", Color("fff6da"))
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	else:
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_put(parent, l, x, y, w, h)
	return l


func _hit(parent: Control, x: float, y: float, w: float, h: float, cb: Callable, enabled: bool = true) -> Button:
	var b := Button.new()
	_put(parent, b, x, y, w, h)
	b.flat = true
	b.disabled = not enabled
	for k: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	if enabled:
		b.pressed.connect(cb)
	return b


func _btn(parent: Control, skin_key: String, text_val: String, x: float, y: float, w: float, h: float, cb: Callable, enabled: bool = true, fs: int = 19) -> void:
	var bg: Control = _skin(parent, skin_key, x, y, w, h)
	var lbl: Label = _label(parent, text_val, x + 6, y - 2, w - 12, h, fs, false)
	if not enabled:
		bg.modulate = Color(0.76, 0.74, 0.72, 0.85)
		lbl.modulate = Color(0.42, 0.36, 0.32, 0.9)
	_hit(parent, x, y, w, h, cb, enabled)


func _animate_modal_open() -> void:
	if bool(settings_vm.get("reduced_motion", false)):
		return
	var modal: Control = canvas.get_node_or_null("ModalRoot") as Control
	if modal == null:
		return
	modal.pivot_offset = Vector2(BASE_W * 0.5, BASE_H * 0.5)
	modal.scale = Vector2(0.95, 0.95)
	modal.modulate.a = 0.0
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(modal, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(modal, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func render(animate_open: bool = false) -> void:
	if canvas == null:
		return
	_save_current_scroll()
	_active_scroll = null

	for c: Node in canvas.get_children():
		canvas.remove_child(c)
		c.queue_free()

	var p: Control = canvas

	# --- TOP HUD BAR ---
	_skin(p, "cream", 28, 44, 216, 70)
	_skin(p, "avatar", 15, 19, 104, 104)
	_icon(p, "capybara", 29, 29, 77, 79)
	_hit(p, 15, 19, 228, 108, show_page.bind(0))
	_label(p, "Cấp %d" % int(data.get("resort_level", 1)), 112, 48, 118, 36, 20)
	_skin(p, "bar", 119, 85, 96, 16)
	var exp_ratio: float = clampf(
		float(data.get("resort_exp", 0)) / maxf(1.0, float(data.get("resort_exp_required", 1))),
		0.0,
		1.0
	)
	if exp_ratio > 0.02:
		_skin(p, "green", 120, 86, maxf(10.0, 94.0 * exp_ratio), 13)

	var currency_keys: Array[String] = ["coins", "gems"]
	var currency_str_keys: Array[String] = ["coins_str", "gems_str"]
	var currency_icons: Array[String] = ["coin", "gem"]
	for i: int in range(2):
		var cx: float = 255.0 + float(i) * 179.0
		_skin(p, "bar", cx, 47, 169, 58)
		_icon(p, currency_icons[i], cx - 4, 46, 58, 58)
		var disp_val: String = str(data.get(currency_str_keys[i], ""))
		if disp_val.is_empty():
			disp_val = fmt_num(int(data.get(currency_keys[i], 0)))
		_label(p, disp_val, cx + 52, 48, 108, 53, 20, true)

	# Live Idle Income/sec badge directly beneath Coins pill (Cats & Soup style)
	var ips_text: String = str(data.get("income_per_sec_str", "0/s"))
	_skin(p, "cream", 268, 110, 148, 32)
	_label(p, "+%s" % ips_text, 272, 110, 140, 32, 15, false)

	_icon(p, "settings", 633, 41, 65, 65)
	_hit(p, 625, 33, 80, 80, show_page.bind(7))

	# --- RIGHT SIDE SHORTCUTS (Offline, Achievements, Tutorial) ---
	var side_icons: Array[String] = ["gift", "trophy", "leaf"]
	var side_pages: Array[int] = [6, 5, 8]
	for i: int in range(3):
		var sy: float = 152.0 + 107.0 * float(i)
		_skin(p, "avatar", 610, sy, 90, 90)
		_icon(p, side_icons[i], 625, sy + 15, 60, 60)
		if i == 0 and bool(data.get("has_offline_rewards", false)):
			var dot := _skin(p, "rose", 674, sy + 4, 24, 24)
			_label(dot, "!", 0, -2, 24, 24, 15, true)
		_hit(p, 610, sy, 90, 90, show_page.bind(side_pages[i]))

	# --- BOTTOM NAVIGATION BAR ---
	var nav_icons: Array[String] = ["hammer", "friends", "collection", "quest", "map"]
	var nav_labels: Array[String] = ["Xây dựng", "Đội ngũ", "Sổ khách", "Nhiệm vụ", "Bản đồ"]
	var nav_pages: Array[int] = [1, 2, 3, 4, 9]
	for i: int in range(5):
		var nx: float = 15.0 + 139.0 * float(i)
		_skin(p, "avatar", nx, 1112, 135, 137)
		_icon(p, nav_icons[i], nx + 29, 1126, 77, 68)
		_label(p, nav_labels[i], nx + 3, 1192, 129, 36, 18)
		_hit(p, nx, 1112, 135, 137, show_page.bind(nav_pages[i]))

	# Non-blocking Bear Receptionist guided tutorial banner when active & no modal open
	if page < 0 and selected_building_id.is_empty() and not demo and not bool(tutorial_vm.get("completed", true)):
		_render_guided_tutorial_banner(p)

	# Direct Facility Tap Upgrade / Unlock Card (Cats & Soup style bottom sheet!)
	if page < 0 and not selected_building_id.is_empty():
		_render_facility_card(p)
		return

	if page < 0 or page >= TITLES.size():
		return

	# --- MODAL BACKDROP (blocks camera pan/zoom completely) ---
	var shade := ColorRect.new()
	shade.name = "ModalShade"
	_put(p, shade, -2000, -2000, 4720, 5280)
	shade.color = Color("22140e99")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP

	var modal := Control.new()
	modal.name = "ModalRoot"
	_put(p, modal, 0, 0, BASE_W, BASE_H)
	modal.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_skin(modal, "panel", 23, 155, 674, 949)
	_skin(modal, "plank", 135, 123, 450, 128)
	_label(modal, TITLES[page], 152, 144, 418, 85, 28, true)
	_btn(modal, "rose", "×", 577, 219, 69, 62, show_page.bind(-1), true, 24)

	match page:
		0:
			_render_page_0_profile(modal)
		1:
			_render_page_1_buildings(modal)
		2:
			_render_page_2_staff(modal)
		3:
			_render_page_3_collection(modal)
		4:
			_render_page_4_quests(modal)
		5:
			_render_page_5_achievements(modal)
		6:
			_render_page_6_offline(modal)
		7:
			_render_page_7_settings(modal)
		8:
			_render_page_8_tutorial(modal)
		9:
			_render_page_9_zones(modal)

	if not _toast_text.is_empty():
		var toast_skin: String = "green" if _toast_ok else "rose"
		_skin(modal, toast_skin, 110, 996, 500, 56)
		_label(modal, _toast_text, 122, 998, 476, 50, 18, not _toast_ok)

	if animate_open:
		_animate_modal_open()


func _make_scroll(modal: Control) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.name = "PageScroll"
	_put(modal, sc, 88, 290, 544, 682)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.follow_focus = false
	sc.mouse_filter = Control.MOUSE_FILTER_STOP
	_active_scroll = sc
	return sc


func _restore_scroll(sc: ScrollContainer) -> void:
	if _scroll_positions.has(page):
		var saved_v: int = int(_scroll_positions[page])
		sc.call_deferred("set_v_scroll", saved_v)


func _render_page_0_profile(modal: Control) -> void:
	_icon(modal, "ryokan", 172, 292, 376, 260)
	var lvl: int = int(profile_data.get("resort_level", data.get("resort_level", 1)))
	var exp_cur: int = int(profile_data.get("resort_exp", data.get("resort_exp", 0)))
	var exp_req: int = int(profile_data.get("exp_required", data.get("resort_exp_required", 100)))
	var fame: int = int(profile_data.get("fame_score", 0))
	var guests_now: int = int(data.get("current_guests", 0))
	var guests_total: int = int(profile_data.get("total_guests_served", 0))
	var rev_total: int = int(profile_data.get("total_revenue_coins", 0))
	var z_open: int = int(profile_data.get("zones_unlocked", 0))
	var z_tot: int = int(profile_data.get("zones_total", 9))

	_label(modal, "Yumori  •  Cấp %d" % lvl, 90, 558, 540, 48, 28)
	_skin(modal, "bar", 150, 612, 420, 26)
	var r: float = clampf(float(exp_cur) / maxf(1.0, float(exp_req)), 0.0, 1.0)
	if r > 0.02:
		_skin(modal, "green", 154, 616, maxf(14.0, 412.0 * r), 18)
	_label(modal, "EXP: %s / %s" % [fmt_num(exp_cur), fmt_num(exp_req)], 90, 644, 540, 36, 19)
	_label(modal, "Danh tiếng: %s   •   Khu vực: %d / %d" % [fmt_num(fame), z_open, z_tot], 88, 690, 544, 38, 19)
	_label(modal, "Khách hiện tại: %d   •   Đã phục vụ: %s" % [guests_now, fmt_num(guests_total)], 88, 734, 544, 38, 19)
	var rev_s: String = str(profile_data.get("total_revenue_str", fmt_num(rev_total)))
	var ips_s: String = str(profile_data.get("income_per_sec_str", data.get("income_per_sec_str", "0/s")))
	_label(modal, "Tổng doanh thu: %s xu  •  +%s" % [rev_s, ips_s], 88, 778, 544, 38, 18)
	_btn(modal, "green", "Mở bản đồ khu vực", 196, 858, 328, 78, show_page.bind(9), true, 21)


func _render_page_1_buildings(modal: Control) -> void:
	# Sub-tab bar: Công trình vs Trang trí (16)
	_btn(modal, "green" if build_subtab == 0 else "gold", "Công trình", 104, 232, 214, 42, _set_build_subtab.bind(0), true, 17)
	_btn(modal, "green" if build_subtab == 1 else "gold", "Trang trí (16)", 334, 232, 214, 42, _set_build_subtab.bind(1), true, 17)

	if build_subtab == 1:
		_render_page_1_decor_subtab(modal)
		return

	# Bulk Upgrade Quantity Selector: x1 | x10 | x100 | MAX
	var modes: Array[String] = ["x1", "x10", "x100", "MAX"]
	for mi: int in range(modes.size()):
		var m_str: String = modes[mi]
		var mx: float = 104.0 + float(mi) * 116.0
		_btn(modal, "green" if upgrade_mode == m_str else "cream", m_str, mx, 282, 108, 38, set_upgrade_mode.bind(m_str), true, 16)

	var sc: ScrollContainer = _make_scroll(modal)
	sc.position.y = 328.0
	sc.size.y = 644.0
	var list := Control.new()
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(list)

	if buildings_vm.is_empty():
		list.custom_minimum_size = Vector2(520, 240)
		_label(list, "Chưa có dữ liệu công trình", 0, 90, 520, 60, 21)
		return

	const ROW_H: float = 166.0
	list.custom_minimum_size = Vector2(524, float(buildings_vm.size()) * ROW_H + 12.0)
	for i: int in range(buildings_vm.size()):
		var b: Dictionary = buildings_vm[i]
		var bid: String = str(b.get("building_id", ""))
		var lvl: int = int(b.get("level", 1))
		var y: float = float(i) * ROW_H
		_skin(list, "paper", 0, y, 524, 156)

		var cur_tex_path: String = resort_catalog.get_building_milestone_path(bid, lvl)
		if not cur_tex_path.is_empty() and ResourceLoader.exists(cur_tex_path):
			var tr := TextureRect.new()
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.texture = _load_tex(cur_tex_path)
			_put(list, tr, 16, y + 24, 88, 92)
		else:
			_icon(list, str(BUILDING_ICONS.get(bid, "hammer")), 18, y + 26, 86, 88)

		var title_s: String = "%s (Lv.%d)" % [str(b.get("display_name", bid)), lvl]
		_label(list, title_s, 110, y + 12, 238, 34, 17, false, HORIZONTAL_ALIGNMENT_LEFT)

		var ips_s: String = str(b.get("income_per_sec_str", "0/s"))
		var cap: int = int(b.get("capacity", 1))
		var stats_s: String = "+%s • Sức chứa %d" % [ips_s, cap]
		_label(list, stats_s, 110, y + 48, 240, 30, 15, false, HORIZONTAL_ALIGNMENT_LEFT)

		var st_str: String = str(b.get("state", "ACTIVE"))
		var prev: Dictionary = b.get("bulk_preview", {}) as Dictionary
		var sub_s: String = _translate_building_state(st_str)
		if st_str == "ACTIVE" and not prev.is_empty():
			sub_s = "Sau nâng: +%s" % str(prev.get("next_ips_str", ips_s))
		_label(list, sub_s, 110, y + 84, 240, 32, 14, false, HORIZONTAL_ALIGNMENT_LEFT)

		var btn_label: String = ""
		var btn_action: String = ""
		var btn_enabled: bool = false
		var btn_skin: String = "green"
		var btn_extra: Variant = null
		if st_str == "LOCKED":
			btn_label = "Mở khóa"
			btn_action = "building_unlock"
			btn_enabled = true
			btn_skin = "gold"
		elif st_str == "AVAILABLE":
			btn_label = "Mở • %s" % str(b.get("construction_cost_str", fmt_num(int(b.get("construction_cost", 0)))))
			btn_action = "building_construct"
			btn_enabled = bool(b.get("can_construct", false))
			btn_skin = "gold"
		else:
			var cnt: int = int(prev.get("count", 1))
			var cost_s: String = str(prev.get("cost_str", b.get("upgrade_cost_str", "0")))
			var tag_cnt: String = "+%d" % cnt if cnt > 0 else upgrade_mode
			btn_label = "Nâng %s\n%s" % [tag_cnt, cost_s]
			btn_action = "building_upgrade_bulk"
			btn_extra = upgrade_mode
			btn_enabled = bool(prev.get("can_afford", false)) and cnt > 0

		_btn(list, btn_skin, btn_label, 354, y + 36, 156, 82, dispatch_action.bind(btn_action, bid, btn_extra), btn_enabled, 15)
	_restore_scroll(sc)


func _render_facility_card(p: Control) -> void:
	## Direct Facility Selection Card (instant build/upgrade with x1 / x10 / x100 / MAX, zero timers).
	var b: Dictionary = {}
	for row: Dictionary in buildings_vm:
		if str(row.get("building_id", "")) == selected_building_id:
			b = row
			break
	if b.is_empty() and _bound_root != null:
		b = UIIntegrationAPI.get_building_details(_bound_root, selected_building_id, upgrade_mode)
	if b.is_empty():
		selected_building_id = ""
		return

	var shade := ColorRect.new()
	shade.name = "CardBackdrop"
	_put(p, shade, -2000, -2000, 4720, 5280)
	shade.color = Color("180e0a55")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_hit(p, 0, 0, BASE_W, 740, close_facility_card, true)

	var card := Control.new()
	card.name = "FacilityCardRoot"
	_put(p, card, 28, 742, 664, 352)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	_skin(card, "panel", 0, 0, 664, 352)
	_btn(card, "rose", "×", 590, 16, 56, 50, close_facility_card, true, 22)

	var bid: String = str(b.get("building_id", selected_building_id))
	var lvl: int = int(b.get("level", 1))
	var st_str: String = str(b.get("state", "ACTIVE"))
	var ips_s: String = str(b.get("income_per_sec_str", "0/s"))
	var cap: int = int(b.get("capacity", 1))

	_skin(card, "avatar", 26, 28, 108, 108)
	_icon(card, str(BUILDING_ICONS.get(bid, "hammer")), 40, 42, 80, 80)
	_label(card, "%s  •  Lv.%d" % [str(b.get("display_name", bid)), lvl], 148, 28, 430, 38, 21, false, HORIZONTAL_ALIGNMENT_LEFT)
	_label(card, "Thu nhập: +%s   •   Sức chứa: %d" % [ips_s, cap], 148, 70, 440, 32, 16, false, HORIZONTAL_ALIGNMENT_LEFT)
	_label(card, str(b.get("description", "")), 148, 102, 480, 44, 14, false, HORIZONTAL_ALIGNMENT_LEFT, true)

	# Quantity selector x1 | x10 | x100 | MAX
	var modes: Array[String] = ["x1", "x10", "x100", "MAX"]
	for mi: int in range(modes.size()):
		var m_str: String = modes[mi]
		_btn(card, "green" if upgrade_mode == m_str else "cream", m_str, 34.0 + float(mi) * 152.0, 164, 140, 44, set_upgrade_mode.bind(m_str), true, 16)

	var prev: Dictionary = b.get("bulk_preview", {}) as Dictionary
	if st_str == "AVAILABLE":
		var c_str: String = str(b.get("construction_cost_str", fmt_num(int(b.get("construction_cost", 0)))))
		_btn(card, "gold", "Mở công trình ngay • %s xu" % c_str, 64, 232, 536, 76, dispatch_action.bind("building_construct", bid), bool(b.get("can_construct", false)), 20)
	elif st_str == "LOCKED":
		_btn(card, "gold", "Mở khóa công trình", 64, 232, 536, 76, dispatch_action.bind("building_unlock", bid), true, 20)
	else:
		var cnt: int = int(prev.get("count", 1))
		var cost_s: String = str(prev.get("cost_str", b.get("upgrade_cost_str", "0")))
		var next_ips: String = str(prev.get("next_ips_str", ips_s))
		var btn_txt: String = "Nâng +%d cấp (%s xu)  →  +%s" % [cnt, cost_s, next_ips] if cnt > 0 else "Chưa đủ xu (%s)" % cost_s
		_btn(card, "green", btn_txt, 48, 232, 568, 76, dispatch_action.bind("building_upgrade_bulk", bid, upgrade_mode), bool(prev.get("can_afford", false)) and cnt > 0, 18)

	if not _toast_text.is_empty():
		_label(card, _toast_text, 40, 314, 584, 30, 15, false)


func _set_build_subtab(idx: int) -> void:
	build_subtab = clampi(idx, 0, 1)
	if build_subtab == 1 and _bound_root != null:
		var tut: Node = _bound_root.get_node_or_null("TutorialManager")
		if tut != null and tut.has_method("notify_event"):
			tut.call("notify_event", "decor_tab_opened")
	render(false)


func _get_decor_manager() -> Node:
	var p: Node = get_parent()
	if p != null:
		return p.get_node_or_null("DecorManager")
	return null


func _render_page_1_decor_subtab(modal: Control) -> void:
	var sc: ScrollContainer = _make_scroll(modal)
	var list := Control.new()
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(list)

	var items: Array[Dictionary] = resort_catalog.get_all_decor_items()
	if items.is_empty():
		list.custom_minimum_size = Vector2(520, 240)
		_label(list, "Chưa có dữ liệu trang trí", 0, 90, 520, 60, 21)
		return

	var dm: Node = _get_decor_manager()
	const ROW_H: float = 148.0
	list.custom_minimum_size = Vector2(524, float(items.size()) * ROW_H + 12.0)

	for i: int in range(items.size()):
		var item: Dictionary = items[i]
		var did: String = str(item.get("id", ""))
		var y: float = float(i) * ROW_H
		_skin(list, "paper", 0, y, 524, 138)

		var tr := TextureRect.new()
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture = _load_tex(str(item.get("texture_path", "")))
		_put(list, tr, 18, y + 20, 86, 92)

		var placed_cnt: int = int(dm.call("get_placed_count_for_id", did)) if (dm != null and dm.has_method("get_placed_count_for_id")) else 0
		_label(list, str(item.get("display_name", did)), 112, y + 16, 232, 36, 18, false, HORIZONTAL_ALIGNMENT_LEFT)
		var tag: String = "Gắn móc mái" if bool(item.get("attach_hook", false)) else ("Không chặn đường" if not bool(item.get("blocks_nav", true)) else "Đặt trên đất")
		_label(list, "%s • Đã đặt: %d" % [tag, placed_cnt], 112, y + 58, 236, 32, 14, false, HORIZONTAL_ALIGNMENT_LEFT)

		_btn(list, "green", "Đặt", 354, y + 18, 152, 48, dispatch_action.bind("decor_preview", did), true, 16)
		if placed_cnt > 0:
			_btn(list, "gold", "Thu hồi", 354, y + 74, 152, 46, dispatch_action.bind("decor_recall", did), true, 15)
	_restore_scroll(sc)


func _render_page_2_staff(modal: Control) -> void:
	var sc: ScrollContainer = _make_scroll(modal)
	var list := Control.new()
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(list)

	if staff_vm.is_empty():
		list.custom_minimum_size = Vector2(520, 240)
		_label(list, "Chưa có dữ liệu nhân viên", 0, 90, 520, 60, 21)
		return

	const ROW_H: float = 154.0
	list.custom_minimum_size = Vector2(524, float(staff_vm.size()) * ROW_H + 12.0)
	var sm_mgr: Node = _bound_root.get_node_or_null("StaffManager") if _bound_root != null else null

	for i: int in range(staff_vm.size()):
		var s: Dictionary = staff_vm[i]
		var sid: String = str(s.get("staff_id", ""))
		var y: float = float(i) * ROW_H
		_skin(list, "paper", 0, y, 524, 144)
		_icon(list, str(STAFF_ICONS.get(sid, "friends")), 18, y + 24, 86, 88)

		_label(list, "%s (Lv.%d)" % [str(s.get("display_name", sid)), int(s.get("level", 1))], 110, y + 14, 242, 36, 18, false, HORIZONTAL_ALIGNMENT_LEFT)
		_label(list, "Phụ trách: %s" % str(s.get("assigned_building", "")).capitalize(), 110, y + 52, 242, 32, 15, false, HORIZONTAL_ALIGNMENT_LEFT)
		var spd_pct: int = int(round(float(s.get("speed_bonus", 0.0)) * 100.0))
		var rev_pct: int = int(round(float(s.get("revenue_bonus", 0.0)) * 100.0))
		_label(list, "Tốc độ +%d%% • Xu +%d%%" % [spd_pct, rev_pct], 110, y + 88, 242, 32, 15, false, HORIZONTAL_ALIGNMENT_LEFT)

		var upg_cost: int = int(s.get("upgrade_cost", 0))
		var can_up: bool = sm_mgr != null and bool(sm_mgr.call("can_upgrade_staff", sid))
		var b_txt: String = "Tối đa" if upg_cost <= 0 else ("Nâng • %s" % fmt_num(upg_cost))
		_btn(list, "green", b_txt, 354, y + 38, 156, 66, dispatch_action.bind("staff_upgrade", sid), can_up, 17)
	_restore_scroll(sc)


func _render_page_3_collection(modal: Control) -> void:
	var disc: int = int(collection_vm.get("discovered", 0))
	var tot: int = int(collection_vm.get("total", 20))
	_label(modal, "Đã khám phá: %d / %d loài" % [disc, tot], 90, 250, 540, 34, 18)

	var sc: ScrollContainer = _make_scroll(modal)
	var list := Control.new()
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(list)

	var entries: Array = collection_vm.get("entries", [])
	if entries.is_empty():
		list.custom_minimum_size = Vector2(520, 240)
		_label(list, "Chưa có dữ liệu sổ khách", 0, 90, 520, 60, 21)
		return

	const CELL_W: float = 129.0
	const CELL_H: float = 202.0
	var rows_cnt: int = int(ceil(float(entries.size()) / 4.0))
	list.custom_minimum_size = Vector2(520, float(rows_cnt) * CELL_H + 16.0)

	for i: int in range(entries.size()):
		var a: Dictionary = entries[i] as Dictionary
		var sp_id: String = str(a.get("species_id", ""))
		var found: bool = bool(a.get("discovered", false))
		var visits: int = int(a.get("total_visits", 0))
		var claimed: bool = bool(a.get("reward_claimed", false))
		var x: float = 4.0 + float(i % 4) * CELL_W
		var y: float = float(floori(float(i) / 4.0)) * CELL_H

		_skin(list, "avatar", x, y, 122, 122)
		_icon(list, sp_id if found else "leaf", x + 15, y + 12, 92, 94)
		var disp: String = str(a.get("display_name", sp_id.capitalize())) if found else "???"
		_label(list, disp, x, y + 120, 122, 26, 14)
		_label(list, "%d lượt" % visits if found else "Chưa gặp", x, y + 144, 122, 22, 13)
		if found and not claimed:
			_btn(list, "gold", "Nhận", x + 12, y + 166, 98, 32, dispatch_action.bind("collection_claim", sp_id), true, 14)
	_restore_scroll(sc)


func _render_page_4_quests(modal: Control) -> void:
	var sc: ScrollContainer = _make_scroll(modal)
	var list := Control.new()
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(list)

	var combined: Array[Dictionary] = []
	for dq: Variant in quests_vm.get("daily", []):
		if dq is Dictionary:
			var c: Dictionary = (dq as Dictionary).duplicate(true)
			c["_cat"] = "daily"
			c["_tag"] = "Hằng ngày"
			combined.append(c)
	for pq: Variant in quests_vm.get("progression", []):
		if pq is Dictionary:
			var c: Dictionary = (pq as Dictionary).duplicate(true)
			c["_cat"] = "progression"
			c["_tag"] = "Tiến trình"
			combined.append(c)

	if combined.is_empty():
		list.custom_minimum_size = Vector2(520, 240)
		_label(list, "Chưa có nhiệm vụ nào", 0, 90, 520, 60, 21)
		return

	const ROW_H: float = 152.0
	list.custom_minimum_size = Vector2(524, float(combined.size()) * ROW_H + 12.0)
	for i: int in range(combined.size()):
		var q: Dictionary = combined[i]
		var qid: String = str(q.get("id", ""))
		var cat: String = str(q.get("_cat", "daily"))
		var y: float = float(i) * ROW_H
		_skin(list, "paper", 0, y, 524, 142)
		_icon(list, "quest" if cat == "daily" else "calendar", 18, y + 26, 80, 82)
		_label(list, "[%s] %s" % [str(q["_tag"]), str(q.get("title", qid))], 106, y + 14, 246, 52, 16, false, HORIZONTAL_ALIGNMENT_LEFT, true)
		var prog: int = int(q.get("progress", 0))
		var targ: int = maxi(1, int(q.get("target", 1)))
		var r_c: int = int(q.get("reward_coins", 0))
		var r_g: int = int(q.get("reward_gems", 0))
		_label(list, "%d / %d  •  +%s xu +%d gem" % [prog, targ, fmt_num(r_c), r_g], 106, y + 80, 246, 36, 14, false, HORIZONTAL_ALIGNMENT_LEFT)

		var done: bool = bool(q.get("completed", false))
		var claimed: bool = bool(q.get("claimed", false))
		var act_code: String = "quest_daily_claim" if cat == "daily" else "quest_prog_claim"
		if claimed:
			_btn(list, "gold", "Đã nhận", 356, y + 38, 152, 64, Callable(), false, 16)
		elif done:
			_btn(list, "green", "Nhận", 356, y + 38, 152, 64, dispatch_action.bind(act_code, qid), true, 18)
		else:
			_btn(list, "gold", "%d%%" % int(round(100.0 * float(prog) / float(targ))), 356, y + 38, 152, 64, Callable(), false, 16)
	_restore_scroll(sc)


func _render_page_5_achievements(modal: Control) -> void:
	var sc: ScrollContainer = _make_scroll(modal)
	var list := Control.new()
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(list)

	var achs: Array = quests_vm.get("achievements", [])
	if achs.is_empty():
		list.custom_minimum_size = Vector2(520, 240)
		_label(list, "Chưa có thành tựu nào", 0, 90, 520, 60, 21)
		return

	const ROW_H: float = 152.0
	list.custom_minimum_size = Vector2(524, float(achs.size()) * ROW_H + 12.0)
	for i: int in range(achs.size()):
		var a: Dictionary = achs[i] as Dictionary
		var aid: String = str(a.get("id", ""))
		var y: float = float(i) * ROW_H
		_skin(list, "paper", 0, y, 524, 142)
		_icon(list, "trophy", 18, y + 26, 80, 82)
		_label(list, str(a.get("title", aid)), 106, y + 14, 246, 52, 16, false, HORIZONTAL_ALIGNMENT_LEFT, true)
		var prog: int = int(a.get("progress", 0))
		var targ: int = maxi(1, int(a.get("target", 1)))
		_label(list, "%s / %s  •  +%s xu +%d gem" % [fmt_num(prog), fmt_num(targ), fmt_num(int(a.get("reward_coins", 0))), int(a.get("reward_gems", 0))], 106, y + 80, 246, 36, 14, false, HORIZONTAL_ALIGNMENT_LEFT)

		var done: bool = bool(a.get("completed", false))
		var claimed: bool = bool(a.get("claimed", false))
		if claimed:
			_btn(list, "gold", "Đã nhận", 356, y + 38, 152, 64, Callable(), false, 16)
		elif done:
			_btn(list, "green", "Nhận", 356, y + 38, 152, 64, dispatch_action.bind("achievement_claim", aid), true, 18)
		else:
			_btn(list, "gold", "%d%%" % int(round(100.0 * float(prog) / float(targ))), 356, y + 38, 152, 64, Callable(), false, 16)
	_restore_scroll(sc)


func _render_page_6_offline(modal: Control) -> void:
	_icon(modal, "gift", 256, 310, 208, 208)
	var eligible: bool = bool(offline_vm.get("eligible", false))
	var claimed: bool = bool(offline_vm.get("claimed", false))
	if not eligible or claimed:
		_label(modal, "Chưa có thu nhập vắng mặt", 90, 560, 540, 54, 24)
		_label(modal, "Khu nghỉ dưỡng vẫn tiếp tục hoạt động tối đa 8 giờ khi bạn vắng mặt.", 96, 622, 528, 86, 18, false, HORIZONTAL_ALIGNMENT_CENTER, true)
		return

	var elapsed_s: int = int(offline_vm.get("clamped_elapsed_sec", 0))
	var coins_str: String = str(offline_vm.get("estimated_coins_str", fmt_num(int(offline_vm.get("estimated_coins", 0)))))
	var ips_str: String = str(offline_vm.get("income_per_sec_str", data.get("income_per_sec_str", "0/s")))
	_label(modal, "Vắng mặt: %s" % fmt_duration_vn(elapsed_s), 90, 540, 540, 44, 23)
	_label(modal, "Thu nhập tích lũy: +%s xu" % coins_str, 90, 592, 540, 50, 26)
	_label(modal, "Tốc độ làng: +%s (60%% khi vắng mặt)" % ips_str, 90, 650, 540, 38, 17)
	_btn(modal, "green", "Nhận • %s xu" % coins_str, 180, 754, 360, 84, dispatch_action.bind("offline_claim", "offline"), true, 22)


func _render_page_7_settings(modal: Control) -> void:
	var sc: ScrollContainer = _make_scroll(modal)
	var list := Control.new()
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(list)

	const ROW_H: float = 114.0
	list.custom_minimum_size = Vector2(524, 9.0 * ROW_H + 16.0)

	# Row 0: Music Volume Slider
	_render_slider_row(list, 0, "Nhạc nền", float(settings_vm.get("music_volume", 1.0)), "setting_music")
	# Row 1: SFX Volume Slider
	_render_slider_row(list, 1, "Âm thanh hiệu ứng", float(settings_vm.get("sfx_volume", 1.0)), "setting_sfx")
	# Row 2: Ambience Volume Slider
	_render_slider_row(list, 2, "Môi trường tự nhiên", float(settings_vm.get("ambience_volume", 1.0)), "setting_ambience")
	# Row 3: Master Mute Toggle
	_render_toggle_row(list, 3, "Tắt toàn bộ âm thanh", "Bật" if bool(settings_vm.get("muted", false)) else "Tắt", "setting_muted")
	# Row 4: Graphics Quality
	var q_map: Dictionary = {"HIGH": "Cao", "MEDIUM": "Trung bình", "LOW": "Thấp"}
	_render_toggle_row(list, 4, "Chất lượng đồ họa", str(q_map.get(str(settings_vm.get("graphics_quality", "HIGH")), "Cao")), "setting_quality")
	# Row 5: FPS Limit
	_render_toggle_row(list, 5, "Giới hạn FPS", "%d FPS" % int(settings_vm.get("fps_limit", 60)), "setting_fps")
	# Row 6: Language
	var l_map: Dictionary = {"vi": "Tiếng Việt", "en": "English", "ja": "日本語"}
	_render_toggle_row(list, 6, "Ngôn ngữ", str(l_map.get(str(settings_vm.get("language", "en")), "English")), "setting_language")
	# Row 7: Vibration
	_render_toggle_row(list, 7, "Rung phản hồi", "Bật" if bool(settings_vm.get("vibration_enabled", true)) else "Tắt", "setting_vibration")
	# Row 8: Reduced Motion
	_render_toggle_row(list, 8, "Giảm chuyển động", "Bật" if bool(settings_vm.get("reduced_motion", false)) else "Tắt", "setting_reduced_motion")

	_restore_scroll(sc)


func _render_slider_row(list: Control, idx: int, title: String, val: float, action: String) -> void:
	var y: float = float(idx) * 114.0
	_skin(list, "paper", 0, y, 524, 104)
	_label(list, "%s (%d%%)" % [title, int(round(val * 100.0))], 24, y + 12, 300, 36, 18, false, HORIZONTAL_ALIGNMENT_LEFT)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = clampf(val, 0.0, 1.0)
	_put(list, sl, 26, y + 54, 470, 36)
	sl.mouse_filter = Control.MOUSE_FILTER_STOP
	sl.drag_ended.connect(func(_changed: bool) -> void: dispatch_action(action, action, sl.value))


func _render_toggle_row(list: Control, idx: int, title: String, btn_text: String, action: String) -> void:
	var y: float = float(idx) * 114.0
	_skin(list, "paper", 0, y, 524, 104)
	_label(list, title, 24, y + 26, 300, 52, 19, false, HORIZONTAL_ALIGNMENT_LEFT)
	_btn(list, "gold", btn_text, 344, y + 20, 162, 62, dispatch_action.bind(action, action), true, 17)


func _render_guided_tutorial_banner(p: Control) -> void:
	## Bear Receptionist guided first-time banner using official UI artwork (non-blocking, never covers targets).
	var tut: Node = _bound_root.get_node_or_null("TutorialManager") if _bound_root != null else null
	if tut == null or not tut.has_method("get_step_meta"):
		return
	var meta: Dictionary = tut.call("get_step_meta") as Dictionary
	var step_idx: int = int(tutorial_vm.get("step", 0))
	var hl_nav: int = int(meta.get("highlight_nav", -1))

	# Highlight target bottom nav button cleanly without blocking clicks
	if hl_nav >= 0 and hl_nav < 5:
		var hx: float = 15.0 + 139.0 * float(hl_nav)
		var ring: Control = _skin(p, "gold", hx - 4, 1104, 143, 18)
		_label(ring, "▼", 0, -4, 143, 22, 15, false)

	# Cozy Bear Receptionist speech card positioned safely above bottom bar (y=918..1084)
	_skin(p, "paper", 26, 916, 668, 174)
	_skin(p, "avatar", 38, 938, 122, 122)
	_icon(p, "bear", 50, 948, 98, 98)
	_label(p, "Gấu Lễ Tân  •  Bước %d / 10" % (step_idx + 1), 168, 926, 360, 32, 16, false, HORIZONTAL_ALIGNMENT_LEFT)
	_label(p, str(meta.get("text", "")), 168, 958, 496, 68, 16, false, HORIZONTAL_ALIGNMENT_LEFT, true)

	var can_next: bool = bool(meta.get("can_manual_next", false))
	if can_next:
		_btn(p, "green", "Tiếp tục", 374, 1030, 150, 46, dispatch_action.bind("tutorial_next", "next"), true, 16)
	_btn(p, "gold", "Bỏ qua", 534, 1030, 134, 46, dispatch_action.bind("tutorial_skip", "skip"), true, 15)


func _render_page_8_tutorial(modal: Control) -> void:
	var tut: Node = _bound_root.get_node_or_null("TutorialManager") if _bound_root != null else null
	var meta: Dictionary = tut.call("get_step_meta") as Dictionary if (tut != null and tut.has_method("get_step_meta")) else {}
	var step_idx: int = clampi(int(tutorial_vm.get("step", 0)), 0, 9)
	var done: bool = bool(tutorial_vm.get("completed", false))
	_icon(modal, "bear", 220, 298, 280, 260)
	_label(modal, "Gấu Lễ Tân  •  Bước %d / 10" % (step_idx + 1), 90, 566, 540, 38, 18)
	_label(modal, str(meta.get("text", "Chào mừng bạn đến với Yumori!")), 86, 612, 548, 146, 21, false, HORIZONTAL_ALIGNMENT_CENTER, true)
	if done:
		_btn(modal, "green", "Đóng", 214, 800, 292, 78, show_page.bind(-1), true, 22)
	else:
		_btn(modal, "green", "Tiếp tục", 120, 800, 232, 78, dispatch_action.bind("tutorial_next", "next"), true, 21)
		_btn(modal, "gold", "Bỏ qua", 374, 800, 224, 78, dispatch_action.bind("tutorial_skip", "skip"), true, 21)


func _render_page_9_zones(modal: Control) -> void:
	var sc: ScrollContainer = _make_scroll(modal)
	var list := Control.new()
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(list)

	if zones_vm.is_empty():
		list.custom_minimum_size = Vector2(520, 240)
		_label(list, "Chưa có dữ liệu khu vực", 0, 90, 520, 60, 21)
		return

	const ROW_H: float = 152.0
	list.custom_minimum_size = Vector2(524, float(zones_vm.size()) * ROW_H + 12.0)
	for i: int in range(zones_vm.size()):
		var z: Dictionary = zones_vm[i]
		var zid: String = str(z.get("zone_id", ""))
		var unlocked: bool = bool(z.get("unlocked", false))
		var can_u: bool = bool(z.get("can_unlock", false))
		var y: float = float(i) * ROW_H
		_skin(list, "paper", 0, y, 524, 142)
		_icon(list, "map", 18, y + 26, 80, 82)
		_label(list, str(z.get("display_name", zid)), 106, y + 16, 244, 46, 17, false, HORIZONTAL_ALIGNMENT_LEFT, true)

		if unlocked:
			_label(list, "Đang hoạt động", 106, y + 76, 244, 34, 15, false, HORIZONTAL_ALIGNMENT_LEFT)
			_btn(list, "gold", "Đã mở", 356, y + 38, 152, 64, Callable(), false, 16)
		else:
			var req_lvl: int = int(z.get("unlock_resort_level", 1))
			var req_g: int = int(z.get("required_guests_served", 0))
			var cost: int = int(z.get("unlock_cost_coins", 0))
			_label(list, "Cấp %d • %d khách • %s xu" % [req_lvl, req_g, fmt_num(cost)], 106, y + 76, 244, 36, 14, false, HORIZONTAL_ALIGNMENT_LEFT)
			_btn(list, "green", "Mở • %s" % fmt_num(cost), 356, y + 38, 152, 64, dispatch_action.bind("zone_unlock", zid), can_u, 16)
	_restore_scroll(sc)


func _translate_building_state(st: String) -> String:
	match st:
		"LOCKED":
			return "Chưa mở khóa"
		"AVAILABLE":
			return "Sẵn sàng xây dựng"
		"CONSTRUCTING":
			return "Đang xây dựng"
		"UPGRADING":
			return "Đang nâng cấp"
		_:
			return "Đang hoạt động"
