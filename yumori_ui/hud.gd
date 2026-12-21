extends CanvasLayer

## Official Yumori Cozy UI HUD, Persistent Smart Quick Upgrade Bar & Container-Based 10-Page Modal System.
## - Preserves hand-painted PNG art, yumori.tres theme, and Open Sans Vietnamese font.
## - Uses NinePatchRect for stretchable frames in base HUD and warm watercolor StyleBoxFlat in Concept A2 HUD.
## - Uses proper Godot Container architecture (MarginContainer / VBoxContainer / HBoxContainer / PanelContainer / ScrollContainer)
##   so headers, close buttons, tabs, bulk buttons, and scrollable lists NEVER overlap or clip.
## - 100% signal-driven with per-frame coalescing (zero _process polling).
## - Blocks world camera pan/zoom while any modal/card is open and consumes pointer events on persistent HUD panels.

signal requested(action: String, id: String)
signal action_feedback(action: String, id: String, success: bool, message: String)

@export var demo: bool = false

const ART: String = "res://yumori_ui/art/"
const THEME_RES: Theme = preload("res://yumori_ui/yumori.tres")
const BASE_W: float = 720.0
const BASE_H: float = 1280.0
const EDGE_PAD_TOP: float = 12.0
const EDGE_PAD_BOTTOM: float = 14.0
const EDGE_PAD_SIDE: float = 16.0
const BOTTOM_STACK_GAP: float = 12.0
const TOP_HUD_HEIGHT: float = 120.0
const RIGHT_ACTIONS_WIDTH: float = 96.0
const RIGHT_ACTIONS_HEIGHT: float = 304.0
const BOTTOM_NAV_HEIGHT: float = 137.0
const QUICK_BAR_HEIGHT: float = 106.0
const TUTORIAL_BANNER_HEIGHT: float = 174.0
const MODAL_MIN_HEIGHT: float = 520.0
const MODAL_MAX_HEIGHT: float = 1120.0

const PETS: PackedStringArray = [
	"capybara", "rabbit", "cat", "panda", "fox",
	"bear", "shiba", "duck", "penguin", "otter",
	"koala", "polar_bear", "lop_rabbit", "tanuki", "red_panda",
	"squirrel", "hedgehog", "hamster", "arctic_fox", "deer",
]

const TITLES: PackedStringArray = [
	"Hồ sơ khu nghỉ",
	"Công trình",
	"Nhân viên",
	"Sổ khách",
	"Nhiệm vụ",
	"Thành tựu",
	"Thu nhập vắng mặt",
	"Cài đặt",
	"Hướng dẫn",
	"Mở rộng",
	"Tiệm tạp hóa",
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
	"souvenir_shop": "souvenir_shop",
	"souvenir_shop_2": "shrine",
	"private_bath": "water",
	"private_bath_2": "water",
	"private_bath_3": "water",
	"massage_house": "massage",
	"massage_house_2": "forest_spa",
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

const NINE_PATCH_MARGINS: Dictionary = {
	"panel": [145, 138, 145, 138],
	"paper": [48, 48, 48, 48],
	"plank": [70, 42, 70, 42],
}

## Centralized press-and-hold continuous upgrade timing (configurable constants)
const HOLD_INITIAL_DELAY_SEC: float = 0.30
const HOLD_REPEAT_START_SEC: float = 0.12
const HOLD_REPEAT_MIN_SEC: float = 0.075
const HOLD_RAMP_STEPS: int = 8
const HOLD_DRAG_CANCEL_PX: float = 14.0
const REPEATABLE_UPGRADE_ACTIONS: PackedStringArray = [
	"quick_upgrade",
	"building_upgrade",
	"building_upgrade_bulk",
	"staff_upgrade",
]

var page: int = -1
var _zones_from_build := false
var build_subtab: int = 0 # 0 = Công trình (4.2), 1 = Trang trí (4.3)
var shop_tab: int = 0 # 0 = Quà tặng, 1 = Vé, 2 = Ưu đãi, 3 = Túi đồ, 4 = Trang trí
var shop_preview_override: bool = false
var upgrade_mode: String = "x1" # "x1", "x10", "x100", "MAX"
var selected_building_id: String = "" # Floating direct facility tap card
var resort_catalog: ResortCatalog = ResortCatalog.new()
var canvas: Control = null
var data: Dictionary = {}
var profile_data: Dictionary = {}
var buildings_vm: Array[Dictionary] = []
var quick_folded := false
var quick_upgrade_vm: Dictionary = {}
var staff_vm: Array[Dictionary] = []
var collection_vm: Dictionary = {}
var quests_vm: Dictionary = {}
var _vip_tab := false
var _vip_claimed_rows := {}
var _vip_scroll := 0
var _vip_detail := ""
var _vip_memory := ""
var _vip_memory_scroll := 0
var _vip_album_open := false
var _vip_album_scroll := 0
var _vip_album_hint := ""
var _cover_ready_ms := 0
var _vip_detail_scroll := 0
var _vip_arrival: PanelContainer
var _weekly_tab := false
var _weekly_detail := ""
var _weekly_scroll := 0
var _medal_detail_id := ""
var _medal_toasts: Array[Dictionary] = []
var _medal_banner: PanelContainer
var _failed_reward_id := ""
var offline_vm: Dictionary = {}
var zones_vm: Array[Dictionary] = []
var settings_vm: Dictionary = {}
var tutorial_vm: Dictionary = {}
var shop_vm: Dictionary = {}

var _bound_root: Node = null
var _signals_bound: bool = false
var _refresh_queued: bool = false
var _action_in_flight: bool = false
var _scroll_positions: Dictionary = {} # page -> int
var _active_scroll: ScrollContainer = null
var _scroll_restore_pending: bool = false
var _toast_text: String = ""
var _toast_ok: bool = true
var _toast_timer: SceneTreeTimer = null
var _tex_cache: Dictionary = {}
var _base_style_cache: Dictionary = {}

## Persistent HUD-level Press-and-Hold Continuous Upgrade Controller (survives render() redraws!)
var _hold_targets: Array[Dictionary] = []
var _hold_active: bool = false
var _hold_pointer_kind: String = "" # "mouse" | "touch"
var _hold_pointer_id: int = -1
var _hold_used_real_mouse: bool = false
var _hold_touch_ids: Dictionary = {}
var _hold_action: String = ""
var _hold_id: String = ""
var _hold_mode: String = ""
var _hold_in_scroll: bool = false
var _hold_press_pos: Vector2 = Vector2.ZERO
var _hold_curr_pos: Vector2 = Vector2.ZERO
var _hold_last_valid_rect: Rect2 = Rect2()
var _hold_layout_pending_frame: int = -1
var _hold_scroll_start_v: int = 0
var _hold_elapsed: float = 0.0
var _hold_next_fire_at: float = 0.0
var _hold_repeat_count: int = 0
var _hold_suppress_until_frame: int = -1
var _hold_silent_dispatch: bool = false

## D2.7 Fine Audio Settings UI state (preserves collapse state, scroll & debounced commits)
var _advanced_audio_expanded: bool = false
var _pending_volume_commits: Dictionary = {} # key -> { "val": float, "gen": int }
var _volume_commit_gen: int = 0
var _slider_dragging: Dictionary = {}        # key -> true (erased on release/cancel)
var _deferred_refresh_after_drag: bool = false
var _slider_grabber_tex: Texture2D = null
var _slider_grabber_hl_tex: Texture2D = null
var _slider_grabber_dis_tex: Texture2D = null

## D4.3 Partial HUD update state (avoids full canvas teardown on numeric/idle ticks)
var _hud_structure_dirty: bool = true
var _selected_building_vm: Dictionary = {}
var _live_refs: Dictionary = {}
var _last_rendered_page: int = -99
var _last_rendered_selected_bid: String = ""
var _last_rendered_quick_bid: String = ""
var _last_rendered_quick_valid: bool = false
var _last_rendered_quick_folded: bool = false
var _last_rendered_quick_afford: bool = false
var _last_rendered_quick_sig: String = ""
var _last_rendered_tut_vis: bool = false
var _last_rendered_tut_step: int = -1
var _last_rendered_tut_fallback: bool = false

## D5.2.1 Responsive layout & Android safe area state (in-place group positioning without full rebuilds)
var _ui_scale: float = 1.0
var _usable_rect_vp: Rect2 = Rect2(0.0, 0.0, BASE_W, BASE_H)
var _last_layout_vp: Vector2 = Vector2.ZERO
var _last_layout_safe: Rect2i = Rect2i()
var _last_layout_win: Rect2i = Rect2i()
var _debug_viewport_override: Vector2 = Vector2.ZERO
var _debug_safe_area_override: Rect2i = Rect2i()
var _debug_window_size_override: Vector2i = Vector2i.ZERO
var _top_group: Control = null
var _buff_group: Control = null
var _right_group: Control = null
var _bottom_group: Control = null
var _quick_group: Control = null
var _tutorial_group: Control = null
var _modal_layer: Control = null
var _modal_root: Control = null
var _modal_shade: ColorRect = null
var _modal_panel_bg: Control = null
var _modal_margin: MarginContainer = null
var _modal_panel_rect: Rect2 = Rect2(20, 134, 680, 964)
var _card_backdrop: ColorRect = null
var _card_dismiss_hit: Button = null
var _facility_card_root: PanelContainer = null
var _right_action_slots: Array[Control] = []
var _shop_scroll_positions: Dictionary = {} # shop_tab -> int
var _shop_value_labels: Dictionary = {} # item_id -> Label (in-place BigNumber refresh)
var _shop_afford_cache: Dictionary = {} # item_id -> bool (detect affordability transition without scroll loss)
var _shop_cooldown_labels: Dictionary = {} # reward_id -> Label (in-place 1s countdown)
var _shop_reset_labels: Dictionary = {} # reward_id -> Label (in-place daily reset countdown)
var _shop_cd_timer: Timer = null
var _buff_hud_timer: Timer = null
var _buff_hud_labels: Dictionary = {} # "gold" | "heart" -> Label
var _buff_hud_slots: Dictionary = {} # "gold" | "heart" -> Control
var _buff_info_type: String = "" # "" | "gold" | "heart"
var _shop_reward_error := ""
var _shop_popup_mode: String = "" # "" | "buy" | "use" | "mock_ad" | "offer_buy" | "chest_preview" | "buff_info"
var _shop_popup_ticket_id: String = ""
var _shop_popup_qty: int = 1
var _fx := preload("res://yumori_ui/reward_flights.gd").new()
var _shop_popup_overlay: Control = null

# D5.5.1 Progression & Expansion UX state (zero per-frame polling, save-safe dedupe)
var next_goal_vm: Dictionary = {}
var _expansion_readiness: Dictionary = {}
var _expansion_seeded: bool = false
var _known_prereq_ready: Dictionary = {}
var _dismissed_red_dot_targets: Dictionary = {}
var _pending_focus_target_type: String = ""
var _pending_focus_target_id: String = ""
var _unlock_toast_panel: PanelContainer = null
var _unlock_toast_active_key: String = ""
var _unlock_toast_count_shown: int = 0

# D5.5.2 Staff Mastery UX state
var staff_mastery_overview: Dictionary = {}
var _mastery_popup_staff_id: String = ""
var _mastery_preview_rank: int = 0
var _mastery_just_promoted_rank: int = 0

# D5.5.3 Sổ dấu suối nóng (30-Day Attendance Stamp Book) UX state
var _attendance_popup_open: bool = false
var _attendance_preview_day: int = 0
var _attendance_just_claimed_day: int = 0
var _attendance_countdown_lbl: Label = null
var _attendance_overlay: Control = null
var _mastery_popup_overlay: Control = null


func _ready() -> void:
	add_to_group(&"yumori_hud")
	canvas = Control.new()
	canvas.name = "YumoriUICanvas"
	canvas.theme = THEME_RES
	canvas.size = Vector2(BASE_W, BASE_H)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	add_child(_fx)

	get_viewport().size_changed.connect(fit)
	fit()
	set_process(false)

	if not demo:
		call_deferred("_auto_bind_and_refresh")
	else:
		render()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		cancel_hold_upgrade(true)
		if is_instance_valid(_fx):
			_fx.clear()
		_flush_pending_volume_commits()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		call_deferred("fit")


func get_hold_timing_config() -> Dictionary:
	return {
		"initial_delay_sec": HOLD_INITIAL_DELAY_SEC,
		"repeat_start_sec": HOLD_REPEAT_START_SEC,
		"repeat_min_sec": HOLD_REPEAT_MIN_SEC,
		"ramp_steps": HOLD_RAMP_STEPS,
		"drag_cancel_px": HOLD_DRAG_CANCEL_PX,
	}


func is_hold_upgrade_active() -> bool:
	return _hold_active


func get_hold_repeat_count() -> int:
	return _hold_repeat_count


func cancel_hold_upgrade(suppress_click: bool = false) -> void:
	var was_repeated: bool = _hold_repeat_count > 0
	_hold_active = false
	_hold_pointer_kind = ""
	_hold_pointer_id = -1
	_hold_used_real_mouse = false
	_hold_action = ""
	_hold_id = ""
	_hold_mode = ""
	_hold_in_scroll = false
	_hold_elapsed = 0.0
	_hold_next_fire_at = 0.0
	if suppress_click or was_repeated:
		_hold_suppress_until_frame = Engine.get_process_frames() + 1
	var am_h: Node = _bound_root.get_node_or_null("AudioManager") if _bound_root != null else (get_tree().root.get_node_or_null("AudioManager") if get_tree() != null else null)
	if am_h != null and am_h.has_method("set_hold_upgrade_active"):
		am_h.call("set_hold_upgrade_active", false)
	set_process(false)


func _register_hold_upgrade_button(
	btn: Button,
	action: String,
	id: String,
	mode_key: String,
	extra: Variant,
	in_scroll: bool
) -> void:
	if btn == null or not (action in REPEATABLE_UPGRADE_ACTIONS):
		return
	var entry: Dictionary = {
		"btn": btn,
		"action": action,
		"id": id,
		"mode": mode_key,
		"extra": extra,
		"in_scroll": in_scroll,
	}
	_hold_targets.append(entry)
	if not btn.disabled:
		btn.button_down.connect(_on_hold_button_down.bind(btn, action, id, mode_key, in_scroll))


func _on_hold_button_down(btn: Button, action: String, id: String, mode_key: String, in_scroll: bool) -> void:
	## Starts HUD-level hold directly from Godot's own GUI hit-test (100% accurate across all stretch/DPI modes!).
	if btn == null or not is_instance_valid(btn) or btn.disabled:
		return
	if _hold_active and _hold_action == action and _hold_id == id and _hold_mode == mode_key:
		return
	if _hold_touch_ids.size() > 1:
		return
	var vp: Viewport = get_viewport()
	var pos: Vector2 = vp.get_mouse_position() if vp != null else Vector2.ZERO
	var kind: String = "touch" if not _hold_touch_ids.is_empty() else "mouse"
	var pid: int = -1
	if kind == "touch":
		for k: Variant in _hold_touch_ids.keys():
			pid = int(k)
			pos = _hold_touch_ids[k] as Vector2
			break
	_begin_hold_from_target({
		"btn": btn,
		"action": action,
		"id": id,
		"mode": mode_key,
		"in_scroll": in_scroll,
	}, kind, pid, pos)


func _on_upgrade_button_pressed(action: String, id: String, extra: Variant = null) -> void:
	if Engine.get_process_frames() <= _hold_suppress_until_frame:
		_hold_suppress_until_frame = -1
		return
	if _hold_active and _hold_repeat_count > 0:
		return
	cancel_hold_upgrade(false)
	dispatch_action(action, id, extra)


func _get_button_screen_rect(btn: Button) -> Rect2:
	## Computes the button's exact viewport-logical rect (matches InputEventMouseButton/ScreenTouch.position
	## under stretch/mode="canvas_items" AND includes canvas.position & canvas.scale!).
	if btn == null or not is_instance_valid(btn):
		return Rect2()
	var xform: Transform2D = btn.get_global_transform()
	var p0: Vector2 = xform * Vector2.ZERO
	var p1: Vector2 = xform * btn.size
	return Rect2(
		Vector2(minf(p0.x, p1.x), minf(p0.y, p1.y)),
		Vector2(absf(p1.x - p0.x), absf(p1.y - p0.y))
	)


func _is_pos_inside_button(btn: Button, screen_pos: Vector2) -> bool:
	if btn == null or not is_instance_valid(btn) or not btn.is_visible_in_tree():
		return false
	# Right after render() destroys & recreates container children, Container._sort_children() and deferred
	# _restore_scroll() settle over the next 1-2 frames. Keep last laid-out screen rect until layout settles!
	if Engine.get_process_frames() <= _hold_layout_pending_frame:
		if _hold_last_valid_rect.size.x > 1.0 and _hold_last_valid_rect.size.y > 1.0:
			return _hold_last_valid_rect.has_point(screen_pos)
	var r: Rect2 = _get_button_screen_rect(btn)
	if r.size.x > 1.0 and r.size.y > 1.0:
		_hold_last_valid_rect = r
		return r.grow(6.0).has_point(screen_pos)
	if _hold_last_valid_rect.size.x > 1.0 and _hold_last_valid_rect.size.y > 1.0:
		return _hold_last_valid_rect.grow(6.0).has_point(screen_pos)
	return false


func _find_hold_target_at(screen_pos: Vector2) -> Dictionary:
	for i: int in range(_hold_targets.size() - 1, -1, -1):
		var t: Dictionary = _hold_targets[i]
		var b: Button = t.get("btn", null) as Button
		if b != null and is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled:
			if _get_button_screen_rect(b).has_point(screen_pos):
				return t
	return {}


func _find_live_hold_target(action: String, id: String, mode_key: String) -> Dictionary:
	for t: Dictionary in _hold_targets:
		var t_act: String = str(t.get("action", ""))
		if t_act != action:
			continue
		# Penguin Isle-style on-screen Quick Upgrade follows the live recommended building continuously while held!
		var matched: bool = (action == "quick_upgrade") or (str(t.get("id", "")) == id and str(t.get("mode", "")) == mode_key)
		if matched:
			var b: Button = t.get("btn", null) as Button
			if b != null and is_instance_valid(b) and b.is_visible_in_tree():
				return t
	return {}


func _begin_hold_from_target(t: Dictionary, pointer_kind: String, pointer_id: int, pos: Vector2) -> void:
	_hold_active = true
	_hold_pointer_kind = pointer_kind
	_hold_pointer_id = pointer_id
	_hold_used_real_mouse = (pointer_kind == "mouse" and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	_hold_action = str(t.get("action", ""))
	_hold_id = str(t.get("id", ""))
	_hold_mode = str(t.get("mode", ""))
	_hold_in_scroll = bool(t.get("in_scroll", false))
	_hold_press_pos = pos
	_hold_curr_pos = pos
	var init_btn: Button = t.get("btn", null) as Button
	_hold_last_valid_rect = _get_button_screen_rect(init_btn) if (init_btn != null and is_instance_valid(init_btn)) else Rect2()
	_hold_scroll_start_v = _active_scroll.scroll_vertical if (_active_scroll != null and is_instance_valid(_active_scroll)) else 0
	_hold_elapsed = 0.0
	_hold_next_fire_at = HOLD_INITIAL_DELAY_SEC
	_hold_repeat_count = 0
	_hold_suppress_until_frame = -1
	set_process(true)


func _input(event: InputEvent) -> void:
	if not visible or canvas == null or not canvas.is_visible_in_tree():
		if _hold_active:
			cancel_hold_upgrade(true)
		return
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		# Ignore mouse-emulated touch events on desktop (pointing/emulate_touch_from_mouse=true) so mouse holds never conflict!
		if te.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if te.canceled:
			_hold_touch_ids.erase(te.index)
			if _hold_active:
				cancel_hold_upgrade(true)
			return
		if te.pressed:
			_hold_touch_ids[te.index] = te.position
			if _hold_touch_ids.size() > 1:
				# Multi-finger touch immediately cancels hold (no accidental repeat during pinch/gesture!)
				cancel_hold_upgrade(true)
				return
			var hit_t: Dictionary = _find_hold_target_at(te.position)
			if not hit_t.is_empty():
				_begin_hold_from_target(hit_t, "touch", te.index, te.position)
		else:
			_hold_touch_ids.erase(te.index)
			if _hold_active and _hold_pointer_kind == "touch" and _hold_pointer_id == te.index:
				cancel_hold_upgrade(_hold_repeat_count > 0)
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if de.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _hold_touch_ids.has(de.index):
			_hold_touch_ids[de.index] = de.position
		if _hold_active and _hold_pointer_kind == "touch" and _hold_pointer_id == de.index:
			_handle_hold_pointer_move(de.position)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		# Ignore emulated mouse events when real touch is active so tap/hold never double-fires!
		if not _hold_touch_ids.is_empty() or mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var hit_m: Dictionary = _find_hold_target_at(mb.position)
				if not hit_m.is_empty():
					_begin_hold_from_target(hit_m, "mouse", -1, mb.position)
			else:
				if _hold_active and _hold_pointer_kind == "mouse":
					cancel_hold_upgrade(_hold_repeat_count > 0)
		elif _hold_active and mb.pressed:
			# Any secondary mouse button / wheel scroll cancels active hold immediately
			cancel_hold_upgrade(true)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if not _hold_touch_ids.is_empty() or mm.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _hold_active and _hold_pointer_kind == "mouse":
			_handle_hold_pointer_move(mm.position)


func _handle_hold_pointer_move(pos: Vector2) -> void:
	_hold_curr_pos = pos
	if _hold_in_scroll:
		var moved_px: float = _hold_curr_pos.distance_to(_hold_press_pos)
		var scroll_changed: bool = false
		if Engine.get_process_frames() > _hold_layout_pending_frame and _active_scroll != null and is_instance_valid(_active_scroll):
			scroll_changed = absi(_active_scroll.scroll_vertical - _hold_scroll_start_v) >= 2
		if moved_px > HOLD_DRAG_CANCEL_PX or scroll_changed:
			cancel_hold_upgrade(true)
			return
	var live: Dictionary = _find_live_hold_target(_hold_action, _hold_id, _hold_mode)
	if live.is_empty() or not _is_pos_inside_button(live.get("btn", null) as Button, _hold_curr_pos):
		cancel_hold_upgrade(true)


func _process(delta: float) -> void:
	if not _hold_active:
		set_process(false)
		return
	if get_tree() == null or get_tree().paused or not visible or canvas == null or not canvas.is_visible_in_tree():
		cancel_hold_upgrade(true)
		return
	if _hold_pointer_kind == "mouse" and _hold_used_real_mouse and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		cancel_hold_upgrade(_hold_repeat_count > 0)
		return
	if _hold_in_scroll and Engine.get_process_frames() > _hold_layout_pending_frame and _active_scroll != null and is_instance_valid(_active_scroll):
		if absi(_active_scroll.scroll_vertical - _hold_scroll_start_v) >= 2:
			cancel_hold_upgrade(true)
			return

	var live: Dictionary = _find_live_hold_target(_hold_action, _hold_id, _hold_mode)
	if live.is_empty():
		cancel_hold_upgrade(true)
		return
	var btn: Button = live.get("btn", null) as Button
	if btn == null or btn.disabled or not _is_pos_inside_button(btn, _hold_curr_pos):
		cancel_hold_upgrade(true)
		return

	# Clamped delta guarantees NO catch-up burst after FPS drops (strictly at most 1 transaction per frame!)
	var dt: float = minf(delta, 0.05)
	_hold_elapsed += dt
	if _hold_elapsed < _hold_next_fire_at:
		return

	var ramp_t: float = clampf(float(_hold_repeat_count) / float(HOLD_RAMP_STEPS), 0.0, 1.0)
	var next_interval: float = lerpf(HOLD_REPEAT_START_SEC, HOLD_REPEAT_MIN_SEC, ramp_t)
	_hold_next_fire_at = _hold_elapsed + next_interval

	var root: Node = _bound_root if _bound_root != null else get_tree().root
	var am_hold: Node = root.get_node_or_null("AudioManager") if root != null else null
	var ok: bool = false
	_hold_silent_dispatch = true
	if am_hold != null and am_hold.has_method("set_hold_upgrade_active"):
		am_hold.call("set_hold_upgrade_active", true)
	match _hold_action:
		"quick_upgrade":
			var bm: Node = root.get_node_or_null("BuildingManager") if root != null else null
			if bm == null or not bm.has_method("get_quick_upgrade_quote"):
				_hold_silent_dispatch = false
				cancel_hold_upgrade(true)
				return
			var fresh_q: Dictionary = bm.call("get_quick_upgrade_quote") as Dictionary
			var q_bid: String = str(fresh_q.get("building_id", ""))
			var q_cnt: int = int(fresh_q.get("count", 0))
			var q_tier: String = str(fresh_q.get("tier_label", "x%d" % q_cnt))
			if q_bid.is_empty() or q_cnt <= 0 or not bool(fresh_q.get("can_afford", false)):
				# No affordable quick upgrade remaining -> STOP immediately!
				_hold_silent_dispatch = false
				cancel_hold_upgrade(true)
				return
			# Follow live recommended facility continuously while held (Penguin Isle style)!
			_hold_id = q_bid
			_hold_mode = q_tier
			ok = dispatch_action("quick_upgrade", q_bid, {
				"count": q_cnt,
				"quote_signature": str(fresh_q.get("quote_signature", "")),
			})
		"building_upgrade_bulk":
			ok = dispatch_action("building_upgrade_bulk", _hold_id, _hold_mode)
		"building_upgrade":
			ok = dispatch_action("building_upgrade", _hold_id)
		"staff_upgrade":
			ok = dispatch_action("staff_upgrade", _hold_id)
	_hold_silent_dispatch = false
	if am_hold != null and am_hold.has_method("set_hold_upgrade_active"):
		am_hold.call("set_hold_upgrade_active", false)

	if not ok:
		cancel_hold_upgrade(true)
		return

	_hold_repeat_count += 1
	_hold_suppress_until_frame = Engine.get_process_frames() + 1
	# Quick upgrade refreshes synchronously in dispatch_action. Other hold
	# actions need the fresh button now, before validating the next repeat.
	if root != null and not demo and _hold_action != "quick_upgrade":
		refresh(root)
	# Verify after redraw that the button is still visible & affordable (stops instantly when coins run out or popup closes!)
	var after_live: Dictionary = _find_live_hold_target(_hold_action, _hold_id, _hold_mode)
	if after_live.is_empty():
		cancel_hold_upgrade(true)
		return
	var after_btn: Button = after_live.get("btn", null) as Button
	if after_btn == null or after_btn.disabled or not _is_pos_inside_button(after_btn, _hold_curr_pos):
		cancel_hold_upgrade(true)


func _unhandled_input(event: InputEvent) -> void:
	if not is_popup_open():
		return
	if event.is_action_pressed("ui_cancel"):
		if consume_back():
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton or event is InputEventMouseMotion or event is InputEventScreenTouch or event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()


func is_popup_open() -> bool:
	return page >= 0 or not selected_building_id.is_empty() or _shop_popup_mode == "buff_info"


func consume_back() -> bool:
	# Match the visible overlay order in render(). GameManager owns OS Back.
	if not is_popup_open():
		return false
	cancel_hold_upgrade(true)
	if not selected_building_id.is_empty():
		close_facility_card()
	elif page == 9 and _zones_from_build:
		show_page(1)
	elif page == 10 and _attendance_popup_open:
		_close_attendance_popup()
	elif (page == 10 or page < 0) and not _shop_popup_mode.is_empty():
		_close_shop_popup()
	elif page == 2 and not _mastery_popup_staff_id.is_empty():
		_close_mastery_popup()
	elif not _vip_memory.is_empty():
		_open_vip_memory("")
	elif _vip_album_open:
		_show_vip_album(false)
	elif page == 4 and not _weekly_detail.is_empty():
		_open_weekly_chest("")
	elif page == 5 and not _medal_detail_id.is_empty():
		_open_medal("")
	else:
		# A VIP card opens directly from its world marker, like a facility card.
		show_page(-1)
	return true


func open_facility_card(building_id: String) -> void:
	if building_id.is_empty():
		return
	var was_open: bool = is_popup_open()
	var changed: bool = selected_building_id != building_id
	cancel_hold_upgrade(true)
	page = -1
	selected_building_id = building_id
	_toast_text = ""
	var am: Node = _bound_root.get_node_or_null("AudioManager") if _bound_root != null else null
	if changed and am != null and am.has_method("play_ui_sfx"):
		am.call("play_ui_sfx", "ui_click" if was_open else "ui_modal_open")
	if not demo and _bound_root != null:
		_hud_structure_dirty = true
		refresh(_bound_root)
	else:
		render(false)


func close_facility_card() -> void:
	if selected_building_id.is_empty():
		return
	cancel_hold_upgrade(true)
	selected_building_id = ""
	_selected_building_vm.clear()
	_toast_text = ""
	var am: Node = _bound_root.get_node_or_null("AudioManager") if _bound_root != null else null
	if am != null and am.has_method("play_ui_sfx"):
		am.call("play_ui_sfx", "ui_modal_close")
	if not demo and _bound_root != null:
		_hud_structure_dirty = true
		refresh(_bound_root)
	else:
		render(false)


func set_upgrade_mode(mode: String) -> void:
	var clean: String = mode if mode in ["x1", "x10", "x100", "MAX"] else "x1"
	if upgrade_mode == clean:
		return
	cancel_hold_upgrade(true)
	upgrade_mode = clean
	if not demo and _bound_root != null:
		_hud_structure_dirty = true
		refresh(_bound_root)
	else:
		render(false)


func set_layout_simulation_override(vp_size: Vector2, win_size: Vector2i = Vector2i.ZERO, safe_area: Rect2i = Rect2i()) -> void:
	## Deterministic layout verification hook for multi-aspect & safe-area testing without mutating project settings.
	_debug_viewport_override = vp_size
	_debug_window_size_override = win_size
	_debug_safe_area_override = safe_area
	fit()


func clear_layout_simulation_override() -> void:
	_debug_viewport_override = Vector2.ZERO
	_debug_window_size_override = Vector2i.ZERO
	_debug_safe_area_override = Rect2i()
	fit()


func get_layout_metrics() -> Dictionary:
	return {
		"viewport_size": _last_layout_vp,
		"usable_rect_vp": _usable_rect_vp,
		"ui_scale": _ui_scale,
		"canvas_pos": canvas.position if canvas != null else Vector2.ZERO,
		"canvas_size": canvas.size if canvas != null else Vector2.ZERO,
		"safe_area_px": _last_layout_safe,
		"window_rect_px": _last_layout_win,
		"top_rect_vp": _control_vp_rect(_top_group),
		"right_rect_vp": _control_vp_rect(_right_group),
		"bottom_rect_vp": _control_vp_rect(_bottom_group),
		"quick_rect_vp": _control_vp_rect(_quick_group),
		"tutorial_rect_vp": _control_vp_rect(_tutorial_group),
		"modal_panel_rect_vp": _control_vp_rect(_modal_panel_bg),
		"facility_card_rect_vp": _control_vp_rect(_facility_card_root),
	}


func _control_vp_rect(ctrl: Control) -> Rect2:
	if ctrl == null or not is_instance_valid(ctrl) or not ctrl.is_visible_in_tree():
		return Rect2()
	var xform: Transform2D = ctrl.get_global_transform()
	var p0: Vector2 = xform * Vector2.ZERO
	var p1: Vector2 = xform * ctrl.size
	return Rect2(
		Vector2(minf(p0.x, p1.x), minf(p0.y, p1.y)),
		Vector2(absf(p1.x - p0.x), absf(p1.y - p0.y))
	)


func _compute_usable_safe_rect(vp: Vector2) -> Rect2:
	var usable_pos: Vector2 = Vector2.ZERO
	var usable_size: Vector2 = vp
	var use_sim: bool = (_debug_safe_area_override.size.x > 0 and _debug_safe_area_override.size.y > 0)
	var is_mobile: bool = OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
	var safe: Rect2i = Rect2i()
	var win_pos: Vector2i = Vector2i.ZERO
	var win_size: Vector2i = Vector2i.ZERO

	if use_sim:
		safe = _debug_safe_area_override
		win_size = _debug_window_size_override if (_debug_window_size_override.x > 0 and _debug_window_size_override.y > 0) else Vector2i(int(roundf(vp.x)), int(roundf(vp.y)))
	elif is_mobile:
		safe = DisplayServer.get_display_safe_area()
		win_pos = DisplayServer.window_get_position()
		win_size = DisplayServer.window_get_size()

	var win_rect := Rect2i(win_pos, win_size)
	var changed_diag: bool = (vp != _last_layout_vp or safe != _last_layout_safe or win_rect != _last_layout_win)
	_last_layout_vp = vp
	_last_layout_safe = safe
	_last_layout_win = win_rect

	if (use_sim or is_mobile) and safe.size.x > 0 and safe.size.y > 0 and win_size.x > 0 and win_size.y > 0:
		# Intersect display safe area with the actual window rect so we never double-count insets
		# if the OS window already excludes status/navigation bars.
		var clipped: Rect2i = win_rect.intersection(safe)
		if clipped.size.x >= int(float(win_size.x) * 0.5) and clipped.size.y >= int(float(win_size.y) * 0.5):
			var rel_pos := Vector2(clipped.position - win_pos)
			var rel_size := Vector2(clipped.size)
			var sx: float = vp.x / float(win_size.x)
			var sy: float = vp.y / float(win_size.y)
			usable_pos = Vector2(clampf(rel_pos.x * sx, 0.0, vp.x * 0.45), clampf(rel_pos.y * sy, 0.0, vp.y * 0.45))
			usable_size = Vector2(
				clampf(rel_size.x * sx, vp.x * 0.5, vp.x - usable_pos.x),
				clampf(rel_size.y * sy, vp.y * 0.5, vp.y - usable_pos.y)
			)

	if is_mobile and changed_diag:
		print("[YumoriHUD] Responsive layout vp=%s win=%s safe=%s usable=%s" % [
			str(vp), str(win_rect), str(safe), str(Rect2(usable_pos, usable_size))
		])
	return Rect2(usable_pos, usable_size)


func fit() -> void:
	if canvas == null or get_viewport() == null:
		return
	var vp: Vector2 = _debug_viewport_override if (_debug_viewport_override.x > 1.0 and _debug_viewport_override.y > 1.0) else get_viewport().get_visible_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return

	_usable_rect_vp = _compute_usable_safe_rect(vp)
	# Scale uniformly by design width, bounded by design height on short/wide displays.
	var f: float = minf(_usable_rect_vp.size.x / BASE_W, _usable_rect_vp.size.y / BASE_H)
	_ui_scale = maxf(0.25, f)
	canvas.scale = Vector2.ONE * _ui_scale
	canvas.position = _usable_rect_vp.position
	canvas.size = _usable_rect_vp.size / _ui_scale
	_apply_responsive_layout()


func _apply_responsive_layout() -> void:
	if canvas == null:
		return
	var cw: float = maxf(BASE_W, canvas.size.x)
	var ch: float = maxf(BASE_H, canvas.size.y)
	var center_x: float = (cw - BASE_W) * 0.5
	if is_instance_valid(_medal_banner):
		_position_notice(center_x)
	if is_instance_valid(_vip_arrival):
		_layout_vip_arrival(center_x)
	var grid := _live_refs.get("medal_grid") as GridContainer
	if is_instance_valid(grid):
		grid.columns = 3 if _usable_rect_vp.size.x < 600 else 4

	# 1. Top HUD anchored to top of usable safe area
	if _top_group != null and is_instance_valid(_top_group):
		_top_group.position = Vector2(center_x, EDGE_PAD_TOP)
		_top_group.size = Vector2(BASE_W, TOP_HUD_HEIGHT)

	# 1b. Active Buff HUD cluster tucked cleanly beneath TopHUDGroup on the left (never overlaps TopHUD, RightActions, or notch)
	if _buff_group != null and is_instance_valid(_buff_group):
		_buff_group.position = Vector2(center_x + 14.0, EDGE_PAD_TOP + TOP_HUD_HEIGHT + 8.0)
		_buff_group.size = Vector2(260.0, 76.0)

	# 2. Right-side actions pinned to right edge, safely beneath Top HUD (adapts cleanly for 3 or 4 buttons)
	var top_bottom_y: float = EDGE_PAD_TOP + TOP_HUD_HEIGHT
	var bottom_nav_y: float = ch - EDGE_PAD_BOTTOM - BOTTOM_NAV_HEIGHT
	var quick_y: float = bottom_nav_y - BOTTOM_STACK_GAP - QUICK_BAR_HEIGHT
	var tut_vis_now: bool = (_tutorial_group != null and is_instance_valid(_tutorial_group) and _tutorial_group.visible)
	var stack_top_y: float = bottom_nav_y
	if tut_vis_now:
		var tut_anchor: float = bottom_nav_y - 26.0
		stack_top_y = maxf(top_bottom_y + 8.0, tut_anchor - BOTTOM_STACK_GAP - TUTORIAL_BANNER_HEIGHT)
	elif _quick_group != null and is_instance_valid(_quick_group) and _quick_group.visible:
		stack_top_y = quick_y

	if _right_group != null and is_instance_valid(_right_group):
		var slot_count: int = maxi(1, _right_action_slots.size())
		var btn_sz: float = 90.0
		var default_gap: float = 14.0
		var avail_right_h: float = maxf(240.0, stack_top_y - (top_bottom_y + 10.0) - 8.0)
		var gap: float = default_gap
		if slot_count > 1:
			var needed_h: float = btn_sz * float(slot_count) + gap * float(slot_count - 1)
			if needed_h > avail_right_h:
				gap = maxf(4.0, (avail_right_h - btn_sz * float(slot_count)) / float(slot_count - 1))
		var step_y: float = btn_sz + gap
		var total_h: float = btn_sz * float(slot_count) + gap * float(maxi(0, slot_count - 1))
		var right_x: float = maxf(center_x + 610.0, cw - RIGHT_ACTIONS_WIDTH - 14.0)
		right_x = minf(right_x, cw - RIGHT_ACTIONS_WIDTH - 6.0)
		_right_group.position = Vector2(right_x, top_bottom_y + 10.0)
		_right_group.size = Vector2(RIGHT_ACTIONS_WIDTH, total_h)
		for idx: int in range(_right_action_slots.size()):
			var slot: Control = _right_action_slots[idx]
			if slot != null and is_instance_valid(slot):
				slot.position = Vector2(0.0, step_y * float(idx))
				slot.size = Vector2(btn_sz, btn_sz)

	# 3. Bottom navigation anchored to bottom of usable safe area
	if _bottom_group != null and is_instance_valid(_bottom_group):
		_bottom_group.position = Vector2(center_x, bottom_nav_y)
		_bottom_group.size = Vector2(BASE_W, BOTTOM_NAV_HEIGHT)

	# 4. Quick upgrade bar stacked directly above bottom navigation
	if _quick_group != null and is_instance_valid(_quick_group):
		_quick_group.position = Vector2(center_x, quick_y)
		_quick_group.size = Vector2(BASE_W, QUICK_BAR_HEIGHT)

	# Keep the tutorial banner clear of the navigation arrow.
	if _tutorial_group != null and is_instance_valid(_tutorial_group):
		var tut_anchor_bottom: float = bottom_nav_y - 26.0
		var tut_y: float = maxf(top_bottom_y + 8.0, tut_anchor_bottom - BOTTOM_STACK_GAP - TUTORIAL_BANNER_HEIGHT)
		_tutorial_group.position = Vector2(center_x, tut_y)
		_tutorial_group.size = Vector2(BASE_W, TUTORIAL_BANNER_HEIGHT)

	# 6. Modal layer & full-viewport backdrop (covers outside safe area too)
	var vp: Vector2 = _last_layout_vp if (_last_layout_vp.x > 1.0 and _last_layout_vp.y > 1.0) else (get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(BASE_W, BASE_H))
	var full_pos: Vector2 = (-_usable_rect_vp.position / _ui_scale) - Vector2(64.0, 64.0)
	var full_size: Vector2 = (vp / _ui_scale) + Vector2(128.0, 128.0)

	if _modal_layer != null and is_instance_valid(_modal_layer):
		_modal_layer.position = Vector2.ZERO
		_modal_layer.size = Vector2(cw, ch)

	if _shop_popup_overlay != null and is_instance_valid(_shop_popup_overlay):
		_shop_popup_overlay.position = Vector2.ZERO
		_shop_popup_overlay.size = Vector2(cw, ch)

	if _attendance_overlay != null and is_instance_valid(_attendance_overlay):
		_attendance_overlay.position = Vector2.ZERO
		_attendance_overlay.size = Vector2(cw, ch)

	if _modal_shade != null and is_instance_valid(_modal_shade):
		_modal_shade.position = full_pos
		_modal_shade.size = full_size

	if _modal_root != null and is_instance_valid(_modal_root):
		_modal_root.position = Vector2.ZERO
		_modal_root.size = Vector2(cw, ch)
		var modal_w: float = minf(680.0, cw - EDGE_PAD_SIDE * 2.0)
		var modal_top_limit: float = top_bottom_y + 8.0
		var modal_bottom_limit: float = bottom_nav_y - 12.0
		var avail_modal_h: float = maxf(MODAL_MIN_HEIGHT, modal_bottom_limit - modal_top_limit)
		var modal_h: float = clampf(avail_modal_h, MODAL_MIN_HEIGHT, minf(MODAL_MAX_HEIGHT, ch - EDGE_PAD_TOP - EDGE_PAD_BOTTOM))
		if page == 5 and not _medal_detail_id.is_empty():
			modal_h = minf(modal_h, 980)
		if page == 0 and not _vip_album_open:
			modal_h = minf(modal_h, 800 if profile_data.get("featured_achievement", {}).is_empty() else 860)
		if _vip_album_open and _vip_memory.is_empty():
			modal_h = minf(modal_h, 994)
		elif not _vip_detail.is_empty() and _vip_memory.is_empty():
			modal_h = minf(modal_h, 490.0)
			modal_w = minf(modal_w, 614.0)
		var modal_x: float = (cw - modal_w) * 0.5
		var modal_y: float = modal_top_limit + maxf(0.0, (avail_modal_h - modal_h) * 0.5)
		modal_y = clampf(modal_y, EDGE_PAD_TOP, maxf(EDGE_PAD_TOP, ch - EDGE_PAD_BOTTOM - modal_h))
		_modal_panel_rect = Rect2(modal_x, modal_y, modal_w, modal_h)
		if _modal_panel_bg != null and is_instance_valid(_modal_panel_bg):
			_modal_panel_bg.position = _modal_panel_rect.position
			_modal_panel_bg.size = _modal_panel_rect.size
		if _modal_margin != null and is_instance_valid(_modal_margin):
			_modal_margin.position = _modal_panel_rect.position
			_modal_margin.size = _modal_panel_rect.size

	if _card_backdrop != null and is_instance_valid(_card_backdrop):
		_card_backdrop.position = full_pos
		_card_backdrop.size = full_size

	if _card_dismiss_hit != null and is_instance_valid(_card_dismiss_hit):
		_card_dismiss_hit.position = full_pos
		_card_dismiss_hit.size = full_size

	_layout_facility_card()


func _layout_facility_card() -> void:
	if not is_instance_valid(_facility_card_root) or not is_instance_valid(canvas):
		return
	# Wrapped labels report a provisional height before the HBox assigns their
	# width. Refit after the container propagates the final minimum size.
	var cw := maxf(BASE_W, canvas.size.x)
	var ch := maxf(BASE_H, canvas.size.y)
	var width := minf(680.0, cw - EDGE_PAD_SIDE * 2.0)
	var bottom := ch - EDGE_PAD_BOTTOM - BOTTOM_NAV_HEIGHT - BOTTOM_STACK_GAP
	var card := _facility_card_root
	card.size = Vector2(width, card.get_combined_minimum_size().y)
	card.position = Vector2((cw - card.size.x) * 0.5, maxf(EDGE_PAD_TOP + TOP_HUD_HEIGHT + 10.0, bottom - card.size.y))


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
	var vip: RefCounted = root.get_node("GameManager").vip
	vip.changed.connect(_on_any_0)
	vip.thanked.connect(_vip_thanks)

	_connect_sig(root, "EconomyManager", "currency_changed", _on_numeric_4)
	_connect_sig(root, "EconomyManager", "currency_bn_changed", _on_numeric_4)
	_connect_sig(root, "EconomyManager", "statistics_changed", _on_numeric_0)
	_connect_sig(root, "BuildingManager", "building_state_changed", _on_any_2)
	_connect_sig(root, "BuildingManager", "building_constructed", _on_any_1)
	_connect_sig(root, "BuildingManager", "building_upgraded", _on_any_3)
	_connect_sig(root, "BuildingManager", "total_income_changed", _on_numeric_1)
	_connect_sig(root, "ResortProgressionManager", "resort_exp_changed", _on_numeric_3)
	_connect_sig(root, "ResortProgressionManager", "resort_level_up", _on_numeric_1)
	_connect_sig(root, "ResortProgressionManager", "zone_unlocked", _on_any_1)
	_connect_sig(root, "OfflineProgressManager", "offline_summary_ready", _on_any_1)
	_connect_sig(root, "OfflineProgressManager", "offline_rewards_claimed", _on_any_3)
	_connect_sig(root, "AnimalCollectionManager", "animal_discovered", _on_any_3)
	_connect_sig(root, "AnimalCollectionManager", "collection_updated", _on_any_0)
	_connect_sig(root, "QuestManager", "quest_progress_updated", _on_quest_progress)
	_connect_sig(root, "QuestManager", "quest_completed", _on_quest_completed)
	_connect_sig(root, "QuestManager", "quest_reward_claimed", _quest_paid)
	_connect_sig(root, "AnimalCollectionManager", "collection_reward_claimed", _collection_paid)
	_connect_sig(root, "ShopManager", "ticket_used", _ticket_used)
	_connect_sig(root, "QuestManager", "daily_quests_refreshed", _on_any_1)
	_connect_sig(root, "QuestManager", "weekly_changed", _on_weekly_changed)
	_connect_sig(root, "StaffManager", "staff_exp_changed", _on_any_3)
	_connect_sig(root, "StaffManager", "staff_leveled_up", _on_any_2)
	_connect_sig(root, "StaffManager", "staff_mastery_changed", _on_any_3)
	_connect_sig(root, "SettingsManager", "settings_changed", _on_settings_changed)
	_connect_sig(root, "TutorialManager", "tutorial_step_changed", _on_any_2)
	_connect_sig(root, "TutorialManager", "tutorial_step_fallback_ready", _on_any_1)
	_connect_sig(root, "TutorialManager", "tutorial_finished", _on_any_1)
	_connect_sig(root, "ShopManager", "inventory_changed", _on_any_0)
	_connect_sig(root, "ShopManager", "rewards_state_changed", _on_any_0)
	_connect_sig(root, "ShopManager", "gift_reward_claimed", _on_shop_gift_reward_claimed)
	_connect_sig(root, "ShopManager", "starter_chest_claimed", _on_shop_starter_chest_claimed)
	_connect_sig(root, "ShopManager", "ad_reward_not_earned", _on_shop_ad_not_earned)
	_connect_sig(root, "ShopManager", "ad_reward_pending", _on_shop_ad_pending)
	_connect_sig(root, "BuffManager", "buffs_changed", _on_any_0)
	_connect_sig(root, "BuffManager", "buff_expired", _on_buff_expired)
	_connect_sig(root, "AttendanceManager", "attendance_state_changed", _on_any_0)


func _connect_sig(root: Node, mgr_name: String, sig_name: String, cb: Callable) -> void:
	var mgr: Node = root.get_node_or_null(mgr_name)
	if mgr != null and mgr.has_signal(sig_name) and not mgr.is_connected(sig_name, cb):
		mgr.connect(sig_name, cb)


func _on_numeric_0() -> void:
	schedule_refresh(false)

func _on_numeric_1(_a: Variant) -> void:
	schedule_refresh(false)

func _on_numeric_3(_a: Variant, _b: Variant, _c: Variant) -> void:
	schedule_refresh(false)

func _on_numeric_4(_a: Variant, _b: Variant, _c: Variant, _d: Variant) -> void:
	schedule_refresh(false)


func _on_any_0() -> void:
	schedule_refresh(true)

func _on_any_1(_a: Variant) -> void:
	schedule_refresh(true)

func _on_any_2(_a: Variant, _b: Variant) -> void:
	schedule_refresh(true)


func _on_settings_changed(key: Variant, val: Variant) -> void:
	var k: String = str(key)
	if page == 7 and k in ["master_volume", "music_volume", "ambience_volume", "sfx_volume", "ui_volume"]:
		settings_vm[k] = float(val)
		return
	schedule_refresh(true)

func _on_any_3(_a: Variant, _b: Variant, _c: Variant) -> void:
	schedule_refresh(true)

func _quest_paid(_category: String, id: String, coins: int, gems: int) -> void:
	_collection_paid(id, coins, gems)


func _collection_paid(_id: String, coins: int, gems: int) -> void:
	_fx.play([{"kind": "coins", "amount": coins}, {"kind": "gems", "amount": gems}])
	schedule_refresh(true)


func _ticket_used(_id: String, _quantity: int, kind: String, amount: BigNumber, tx: String) -> void:
	_shop_paid(tx, [{"kind": kind, "amount_bn": amount}], _fx.origins)


func schedule_refresh(structural: bool = true) -> void:
	if structural:
		_hud_structure_dirty = true
	if demo or _refresh_queued:
		return
	_refresh_queued = true
	call_deferred("_flush_refresh")


func _flush_refresh() -> void:
	if not _refresh_queued:
		return
	_refresh_queued = false
	var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
	if root != null:
		refresh(root)


func refresh(root: Node) -> void:
	if demo or root == null:
		return
	# A synchronous refresh also consumes changes queued earlier this frame.
	_refresh_queued = false
	_bound_root = root
	bind_managers(root)

	# Never tear down Page 7 sliders while the user is actively dragging one!
	if page == 7 and _last_rendered_page == 7 and _slider_dragging.values().has(true):
		data = UIIntegrationAPI.get_hud_view_model(root)
		_patch_top_bar_in_place()
		_deferred_refresh_after_drag = true
		return

	data = UIIntegrationAPI.get_hud_view_model(root)
	# Rebuilding PageScroll cancels an active swipe and its inertia.
	if _vip_album_open and _vip_memory.is_empty() and _last_rendered_page == page \
			and _live_refs.has("album_hint") and is_instance_valid(_active_scroll):
		if _hud_structure_dirty:
			collection_vm = UIIntegrationAPI.get_collection_view_model(root)
		var album: Dictionary = collection_vm.get("vip", {})
		if _live_refs.album_content == [album.get("tiles"), album.get("bonus"), album.get("cover")] \
				and _patch_top_bar_in_place():
			_hud_structure_dirty = false
			return
	_expansion_readiness = UIIntegrationAPI.get_expansion_readiness_snapshot(root)
	_sync_expansion_notifications(root)
	if settings_vm.is_empty() or page == 7:
		settings_vm = UIIntegrationAPI.get_settings_view_model(root)

	var base_only: bool = (page < 0 and selected_building_id.is_empty())
	if base_only:
		quick_upgrade_vm = UIIntegrationAPI.get_quick_upgrade_view_model(root)
		tutorial_vm = UIIntegrationAPI.get_tutorial_view_model(root)
		if ShopViewModel.is_shop_accessible(root, demo, shop_preview_override):
			shop_vm = ShopViewModel.build(root, demo)
	elif not selected_building_id.is_empty():
		_selected_building_vm = UIIntegrationAPI.get_building_details(root, selected_building_id, upgrade_mode)
	else:
		match page:
			0:
				profile_data = UIIntegrationAPI.get_resort_profile_view_model(root)
				if _vip_album_open:
					collection_vm = UIIntegrationAPI.get_collection_view_model(root)
			1:
				tutorial_vm = UIIntegrationAPI.get_tutorial_view_model(root)
				buildings_vm = UIIntegrationAPI.get_all_buildings_view_model(root, upgrade_mode)
				next_goal_vm = UIIntegrationAPI.get_next_expansion_goal(root)
			2:
				staff_vm = UIIntegrationAPI.get_staff_view_model(root)
				staff_mastery_overview = UIIntegrationAPI.get_staff_mastery_overview(root)
			3:
				collection_vm = UIIntegrationAPI.get_collection_view_model(root)
			4, 5:
				quests_vm = UIIntegrationAPI.get_quests_view_model(root)
			6:
				offline_vm = UIIntegrationAPI.get_offline_summary_view_model(root)
			8:
				tutorial_vm = UIIntegrationAPI.get_tutorial_view_model(root)
			9:
				zones_vm = UIIntegrationAPI.get_zones_view_model(root)
			10:
				shop_vm = ShopViewModel.build(root, demo)

	if not _hud_structure_dirty and _last_rendered_page == page and _last_rendered_selected_bid == selected_building_id:
		if base_only and _try_patch_base_hud_in_place():
			return
		if page == 1 and build_subtab == 0 and _try_patch_page1_in_place():
			return
		if page == 2 and _try_patch_page2_in_place():
			return
		if page == 4 and _patch_top_bar_in_place():
			if _weekly_tab:
				_patch_weekly_rows()
			return
		if page == 5 and _patch_top_bar_in_place():
			_patch_medal_progress()
			return
		if page == 7 and _patch_top_bar_in_place():
			return
		if page == 9 and _try_patch_page9_in_place():
			return
		if page == 10 and _try_patch_page10_shop_in_place():
			return

	_hud_structure_dirty = false
	_deferred_refresh_after_drag = false
	render(false)


func _hud_balance(wallet: Node, key: String) -> String:
	if wallet and wallet.has_method("get_balance_bn"):
		var balance: BigNumber = wallet.call("get_balance_bn", key)
		return balance.format(2, true)
	var fallback := str(data.get(key + "_str", ""))
	if not fallback.is_empty() and not fallback.is_valid_int():
		return fallback
	return BigNumber.from_variant(data.get(key, 0) if fallback.is_empty() else fallback).format(2, true)


func _set_currency_text(label: Label, value: String) -> void:
	label.text = value
	var font := label.get_theme_font("font")
	var fs := 18
	while fs > 11 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > label.size.x:
		fs -= 1
	label.add_theme_font_size_override("font_size", fs)
	var icon := label.get_meta("currency_icon") as TextureRect
	var text_width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	icon.position.x = floorf((label.get_parent().size.x - icon.size.x - 5 - text_width) * 0.5)
	label.position.x = icon.position.x + icon.size.x + 5


func _update_sakura_balance() -> void:
	var label := _live_refs.get("val_sakura_petals") as Label
	var gm := get_node_or_null("/root/GameManager")
	if is_instance_valid(label) and gm and gm.sakura.enabled:
		var amount := int(gm.sakura.state.get("balance", 0))
		_set_currency_text(label, BigNumber.from_int(amount).format(2, true))


func _patch_top_bar_in_place() -> bool:
	var lvl_lbl: Label = _live_refs.get("top_level_lbl", null) as Label
	var ips_lbl: Label = _live_refs.get("top_ips_lbl", null) as Label
	var c_lbl: Label = _live_refs.get("val_coins", null) as Label
	var g_lbl: Label = _live_refs.get("val_gems", null) as Label
	var h_lbl: Label = _live_refs.get("val_hearts", null) as Label
	if not (is_instance_valid(lvl_lbl) and is_instance_valid(ips_lbl) and is_instance_valid(c_lbl) and is_instance_valid(g_lbl) and is_instance_valid(h_lbl)):
		return false

	lvl_lbl.text = "Cấp %d" % int(data.get("resort_level", 1))
	var exp_fill: Control = _live_refs.get("top_exp_fill", null) as Control
	if is_instance_valid(exp_fill):
		var exp_ratio: float = clampf(float(data.get("resort_exp", 0)) / maxf(1.0, float(data.get("resort_exp_required", 1))), 0.0, 1.0)
		exp_fill.visible = exp_ratio > 0.02
		if exp_fill.visible:
			exp_fill.size.x = maxf(8.0, 82.0 * exp_ratio)

	var wallet: Node = _bound_root.get_node_or_null("EconomyManager") if _bound_root != null else get_node_or_null("/root/EconomyManager")
	for ckey: String in ["coins", "gems", "hearts"]:
		var lbl := _live_refs["val_" + ckey] as Label
		var disp_val := _hud_balance(wallet, ckey)
		if lbl.text != disp_val:
			_set_currency_text(lbl, disp_val)

	var ips_base_txt: String = str(data.get("income_per_sec_str", "0/s"))
	var ips_gold_buff: bool = bool(data.get("gold_buff_active", false))
	var ips_str: String = "+%s  x2" % ips_base_txt if ips_gold_buff else "+%s" % ips_base_txt
	if ips_lbl.text != ips_str:
		ips_lbl.text = ips_str
	ips_lbl.add_theme_color_override("font_color", Color("2c6e3b") if ips_gold_buff else Color("4a2b18"))

	var off_dot: Control = _live_refs.get("offline_dot", null) as Control
	var medal_dot := _live_refs.get("medal_dot") as Control
	if _live_refs.has("vip_dot"):
		_live_refs.vip_dot.visible = bool(data.get("has_vip_reward", false))
	if _live_refs.has("weekly_dot"):
		_live_refs.weekly_dot.visible = bool(data.get("has_weekly_reward", false))
	if is_instance_valid(medal_dot):
		medal_dot.visible = bool(data.get("has_medal_reward", false))
	if is_instance_valid(off_dot):
		off_dot.visible = bool(data.get("has_offline_rewards", false))
	var shop_dot: Control = _live_refs.get("shop_dot", null) as Control
	if is_instance_valid(shop_dot):
		var sm_d: Node = _bound_root.get_node_or_null("ShopManager") if _bound_root != null else null
		shop_dot.visible = (sm_d != null and sm_d.has_method("has_any_shop_red_dot") and bool(sm_d.call("has_any_shop_red_dot")))
	_patch_expansion_red_dots_in_place()
	return true


func _show_quick_bar() -> bool:
	return page < 0 and selected_building_id.is_empty() and (demo or bool(tutorial_vm.get("completed", true))) and bool(quick_upgrade_vm.get("valid", false))


func _try_patch_base_hud_in_place() -> bool:
	if not _patch_top_bar_in_place():
		return false
	var show_quick := _show_quick_bar()
	var q_bid: String = str(quick_upgrade_vm.get("building_id", ""))
	var q_afford: bool = bool(quick_upgrade_vm.get("can_afford", false))
	var q_sig: String = str(quick_upgrade_vm.get("quote_signature", ""))
	var tut_vis: bool = (not demo and not bool(tutorial_vm.get("completed", true)))
	var tut_step: int = int(tutorial_vm.get("step", -1))
	var tut_fb: bool = bool(tutorial_vm.get("step_fallback_ready", false))
	if show_quick != _last_rendered_quick_valid or quick_folded != _last_rendered_quick_folded or tut_vis != _last_rendered_tut_vis or tut_step != _last_rendered_tut_step or tut_fb != _last_rendered_tut_fallback:
		return false
	if show_quick and not quick_folded:
		if q_bid != _last_rendered_quick_bid or q_afford != _last_rendered_quick_afford or q_sig != _last_rendered_quick_sig:
			return false
	return true


func _try_patch_page1_in_place() -> bool:
	if int(tutorial_vm.get("step", -1)) != _last_rendered_tut_step:
		return false
	if not _patch_top_bar_in_place():
		return false
	_patch_expansion_red_dots_in_place()
	var b_refs: Dictionary = _live_refs.get("page1_btns", {}) as Dictionary
	if b_refs.size() != buildings_vm.size():
		return false
	# Patch Next Expansion Goal banner in-place if target unchanged
	var ng_ref: Dictionary = _live_refs.get("next_goal_ref", {}) as Dictionary
	if not ng_ref.is_empty():
		var ng_id: String = str(next_goal_vm.get("target_id", ""))
		if ng_id != str(ng_ref.get("target_id", "")) or bool(next_goal_vm.get("all_completed", false)) != bool(ng_ref.get("all_completed", false)):
			return false
		var ng_lbl: Label = ng_ref.get("lbl", null) as Label
		var ng_bar: ProgressBar = ng_ref.get("bar", null) as ProgressBar
		if is_instance_valid(ng_lbl):
			ng_lbl.text = str(next_goal_vm.get("primary_label", ""))
		if is_instance_valid(ng_bar):
			ng_bar.value = clampf(float(next_goal_vm.get("primary_ratio", 0.0)) * 100.0, 0.0, 100.0)
	for b: Dictionary in buildings_vm:
		var bid: String = str(b.get("building_id", ""))
		var rec: Dictionary = b_refs.get(bid, {}) as Dictionary
		var btn: Button = rec.get("btn", null) as Button
		if not is_instance_valid(btn):
			return false
		var st_str: String = str(b.get("state", "ACTIVE"))
		if st_str != str(rec.get("state", "")):
			return false
		if st_str == "AVAILABLE":
			var can_c: bool = bool(b.get("can_construct", false))
			if can_c != (not btn.disabled):
				return false
			if bool(b.get("prereqs_met", false)) != bool(rec.get("prereqs_met", false)):
				return false
			if bool(b.get("missing_zone", false)) != bool(rec.get("missing_zone", false)):
				return false
			var lvl_lbl: Label = rec.get("lvl_lbl", null) as Label
			var lvl_bar: ProgressBar = rec.get("lvl_bar", null) as ProgressBar
			var cur_l: int = int(b.get("resort_level", 1))
			var req_l: int = maxi(1, int(b.get("unlock_resort_level", 1)))
			if is_instance_valid(lvl_lbl):
				lvl_lbl.text = "%d / %d" % [cur_l, req_l]
			if is_instance_valid(lvl_bar):
				lvl_bar.value = clampf(float(cur_l) / float(req_l) * 100.0, 0.0, 100.0)
			var g_lbl: Label = rec.get("g_lbl", null) as Label
			var g_bar: ProgressBar = rec.get("g_bar", null) as ProgressBar
			var cur_g: int = int(b.get("guests_served", 0))
			var req_g: int = maxi(0, int(b.get("required_guests_served", 0)))
			if is_instance_valid(g_lbl) and req_g > 0:
				g_lbl.text = "%d / %d" % [cur_g, req_g]
			if is_instance_valid(g_bar) and req_g > 0:
				g_bar.value = clampf(float(cur_g) / float(req_g) * 100.0, 0.0, 100.0)
		elif st_str == "ACTIVE":
			var prev: Dictionary = b.get("bulk_preview", {}) as Dictionary
			var cnt: int = int(prev.get("count", 1))
			var can_up: bool = bool(prev.get("can_afford", false)) and cnt > 0
			if can_up != (not btn.disabled):
				return false
			var cost_s: String = str(prev.get("cost_str", b.get("upgrade_cost_str", "0")))
			var tag_cnt: String = "+%d" % cnt if cnt > 0 else ("Tối đa" if upgrade_mode == "MAX" else upgrade_mode)
			var want_txt: String = "Nâng %s\n%s" % [tag_cnt, cost_s]
			if btn.text != want_txt:
				btn.text = want_txt
	return true


func _try_patch_page9_in_place() -> bool:
	if not _patch_top_bar_in_place():
		return false
	_patch_expansion_red_dots_in_place()
	var z_refs: Dictionary = _live_refs.get("page9_zones", {}) as Dictionary
	if z_refs.size() != zones_vm.size():
		return false
	for z: Dictionary in zones_vm:
		var zid: String = str(z.get("zone_id", ""))
		var rec: Dictionary = z_refs.get(zid, {}) as Dictionary
		if rec.is_empty():
			return false
		var unlocked: bool = bool(z.get("unlocked", false))
		if unlocked != bool(rec.get("unlocked", false)):
			return false
		if unlocked:
			continue
		var btn: Button = rec.get("btn", null) as Button
		if not is_instance_valid(btn):
			return false
		var can_u: bool = bool(z.get("can_unlock", false))
		if can_u != (not btn.disabled):
			return false
		var lvl_lbl: Label = rec.get("lvl_lbl", null) as Label
		var lvl_bar: ProgressBar = rec.get("lvl_bar", null) as ProgressBar
		var cur_l: int = int(z.get("resort_level", 1))
		var req_l: int = maxi(1, int(z.get("unlock_resort_level", 1)))
		if is_instance_valid(lvl_lbl):
			lvl_lbl.text = "%d / %d" % [cur_l, req_l]
		if is_instance_valid(lvl_bar):
			lvl_bar.value = clampf(float(cur_l) / float(req_l) * 100.0, 0.0, 100.0)
		var g_lbl: Label = rec.get("g_lbl", null) as Label
		var g_bar: ProgressBar = rec.get("g_bar", null) as ProgressBar
		var cur_g: int = int(z.get("guests_served", 0))
		var req_g: int = maxi(0, int(z.get("required_guests_served", 0)))
		if is_instance_valid(g_lbl) and req_g > 0:
			g_lbl.text = "%d / %d" % [cur_g, req_g]
		if is_instance_valid(g_bar) and req_g > 0:
			g_bar.value = clampf(float(cur_g) / float(req_g) * 100.0, 0.0, 100.0)
	return true


func show_page(n: int) -> void:
	_weekly_detail = ""
	_medal_detail_id = ""
	_failed_reward_id = ""
	cancel_hold_upgrade(true)
	var p_prev: int = page
	var returning_to_build := _zones_from_build and n == 1
	_zones_from_build = n == 9 and (page == 1 or _zones_from_build)
	if p_prev == 7 and n != 7:
		_flush_pending_volume_commits()
	_save_current_scroll()
	if _vip_album_open or not _vip_memory.is_empty():
		_active_scroll = null
		_vip_album_open = false
		_vip_album_scroll = 0
		_vip_album_hint = ""
		_vip_memory = ""
		_vip_memory_scroll = 0
	if page != n:
		_active_scroll = null
	var opening_new: bool = (n >= 0 and page != n and not returning_to_build and not _zones_from_build)
	if page == 10 and n != 10:
		_shop_reward_error = ""
		_shop_popup_mode = ""
		_shop_popup_ticket_id = ""
	if page == 2 and n != 2:
		_mastery_popup_staff_id = ""
		_mastery_preview_rank = 0
		_mastery_just_promoted_rank = 0
	selected_building_id = ""
	if n != 3:
		_vip_claimed_rows.clear()
		_vip_detail = ""
		_vip_memory = ""
	page = n
	_toast_text = ""

	# D5.5.1: Opening Build (1) or Map/Zones (9) acknowledges currently affordable expansion red dots
	if n == 1:
		for bid_a: Variant in (_expansion_readiness.get("affordable_buildings", []) as Array):
			_dismissed_red_dot_targets["b:" + str(bid_a)] = true
	elif n == 9:
		for zid_a: Variant in (_expansion_readiness.get("affordable_zones", []) as Array):
			_dismissed_red_dot_targets["z:" + str(zid_a)] = true

	var am: Node = _bound_root.get_node_or_null("AudioManager") if _bound_root != null else null
	if am != null and am.has_method("play_ui_sfx"):
		if n >= 0 and p_prev < 0:
			am.call("play_ui_sfx", "ui_modal_open")
		elif n < 0 and p_prev >= 0:
			am.call("play_ui_sfx", "ui_modal_close")
		elif n != p_prev:
			am.call("play_ui_sfx", "ui_click")

	var tut: Node = _bound_root.get_node_or_null("TutorialManager") if _bound_root != null else null
	if tut != null and tut.has_method("notify_event"):
		if n == 3:
			tut.call("notify_event", "collection_opened")
		elif n == 4:
			tut.call("notify_event", "quests_opened")

	if not demo and _bound_root != null:
		_hud_structure_dirty = true
		refresh(_bound_root)
		if opening_new:
			_animate_modal_open()
	else:
		render(opening_new)


func _save_current_scroll() -> void:
	if _scroll_restore_pending:
		return
	if page >= 0 and _active_scroll != null and is_instance_valid(_active_scroll):
		if not _vip_memory.is_empty():
			_vip_memory_scroll = _active_scroll.scroll_vertical
		elif _vip_album_open:
			_vip_album_scroll = _active_scroll.scroll_vertical
		elif page == 3 and not _vip_detail.is_empty():
			_vip_detail_scroll = _active_scroll.scroll_vertical
		elif page == 3 and _vip_tab:
			_vip_scroll = _active_scroll.scroll_vertical
		elif page == 5 and not _medal_detail_id.is_empty():
			_scroll_positions["medal_detail"] = _active_scroll.scroll_vertical
		elif page == 4 and _weekly_tab:
			_weekly_scroll = _active_scroll.scroll_vertical
		elif page == 1 and build_subtab == 1:
			_scroll_positions["decor"] = _active_scroll.scroll_vertical
		elif page == 10:
			_shop_scroll_positions[shop_tab] = _active_scroll.scroll_vertical
		else:
			_scroll_positions[page] = _active_scroll.scroll_vertical


func _try_patch_page10_shop_in_place() -> bool:
	if not _patch_top_bar_in_place():
		return false
	# Keep active shop tab and scroll untouched while updating dynamic gold-ticket estimates in-place
	var lists: Array = [
		shop_vm.get("gifts", []),
		shop_vm.get("tickets", []),
		shop_vm.get("offers", []),
		shop_vm.get("inventory", []),
	]
	for raw_list: Variant in lists:
		if not (raw_list is Array):
			continue
		for raw_item: Variant in (raw_list as Array):
			if not (raw_item is Dictionary):
				continue
			var item: Dictionary = raw_item as Dictionary
			var iid: String = str(item.get("id", ""))
			if _shop_afford_cache.has(iid) and bool(_shop_afford_cache[iid]) != bool(item.get("can_afford", false)):
				return false
			var lbl: Label = _shop_value_labels.get(iid, null) as Label
			if lbl != null and is_instance_valid(lbl):
				var vtxt: String = str(item.get("value_text", ""))
				if lbl.text != vtxt:
					lbl.text = vtxt
	return true


func dispatch_action(action: String, id: String, extra: Variant = null) -> bool:
	## Executes a stable UI action code against real game managers with rapid-tap protection.
	if _action_in_flight:
		return false
	_action_in_flight = true
	requested.emit(action, id)
	var quest_claim := action in ["quest_daily_claim", "quest_prog_claim", "achievement_claim"]
	var shop_reward := action in ["shop_confirm_use", "shop_confirm_chest", "shop_claim_free", "shop_watch_ad", "attendance_claim"]
	var direct_claim := quest_claim or action in ["collection_claim", "offline_claim", "attendance_claim"]
	var am_act: Node = _bound_root.get_node_or_null("AudioManager") if _bound_root != null else null
	var is_purchase_action: bool = action in [
		"building_upgrade", "building_upgrade_bulk", "quick_upgrade", "staff_upgrade", "building_construct", "zone_unlock",
		"setting_master", "setting_music", "setting_ambience", "setting_sfx", "setting_ui", "setting_muted",
		"setting_quiet_mode", "setting_sound_toggle",
	]
	if not shop_reward and not quest_claim and not _hold_silent_dispatch and not is_purchase_action and am_act != null and am_act.has_method("play_ui_sfx"):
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
			"quick_upgrade":
				if bm != null and bm.has_method("execute_quick_upgrade"):
					var q_cnt: int = int(extra.get("count", 1)) if (extra is Dictionary) else int(quick_upgrade_vm.get("count", 1))
					var q_sig: String = str(extra.get("quote_signature", "")) if (extra is Dictionary) else str(quick_upgrade_vm.get("quote_signature", ""))
					var res: Dictionary = bm.call("execute_quick_upgrade", id, q_cnt, q_sig) as Dictionary
					ok = bool(res.get("ok", false))
					if ok:
						quick_upgrade_vm = res.get("next_quote", bm.call("get_quick_upgrade_quote")) as Dictionary
						msg = ""
					elif bool(res.get("stale", false)):
						quick_upgrade_vm = res.get("quote", bm.call("get_quick_upgrade_quote")) as Dictionary
						msg = ""
					else:
						msg = "Không đủ xu để nâng cấp"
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
				msg = ("Đã tăng %d cấp, hiện ở cấp %d!" % [added, new_lvl]) if ok else "Không đủ xu để nâng cấp"
			"staff_upgrade":
				ok = sm != null and bool(sm.call("upgrade_staff", id))
				msg = "Đã nâng cấp nhân viên!" if ok else "Không đủ tim hoặc đã tối đa"
			"staff_open_mastery":
				_open_mastery_popup(id)
				ok = not _mastery_popup_staff_id.is_empty()
			"staff_promote_mastery":
				if sm != null and sm.has_method("promote_mastery"):
					var exp_r: int = int(extra) if extra != null else 0
					var p_res: Dictionary = sm.call("promote_mastery", id, exp_r) as Dictionary
					ok = bool(p_res.get("ok", false))
					if ok:
						var nr: int = int(p_res.get("new_rank", exp_r + 1))
						_mastery_just_promoted_rank = nr
						_mastery_preview_rank = mini(nr + 1, int(sm.call("get_max_mastery_rank")))
						msg = "Đã đạt bậc %d · %s!" % [nr, str(p_res.get("new_rank_label", ""))]
						if am_act != null and am_act.has_method("play_gameplay_sfx"):
							am_act.call("play_gameplay_sfx", "sfx_upgrade")
					else:
						msg = str(p_res.get("reason", "Chưa thể đào tạo tay nghề"))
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
				msg = "Đã nhận thưởng huy chương!" if ok else "Không thể nhận thưởng. Hãy thử lại."
			"achievement_feature":
				ok = qm != null and qm.set_featured_achievement(id)
				msg = ("Đã bỏ ghim" if id.is_empty() else "Đã ghim vào hồ sơ") if ok else "Không thể lưu. Hãy thử lại."
			"offline_claim":
				if off != null and off.has_method("claim_offline_rewards_bn"):
					var paid_bn: BigNumber = off.call("claim_offline_rewards_bn", false) as BigNumber
					ok = paid_bn != null and paid_bn.is_positive()
					if ok:
						_fx.play([{"kind": "coins", "amount": paid_bn}])
					msg = ("Đã nhận +%s xu!" % paid_bn.format()) if ok else "Không có thưởng vắng mặt"
				else:
					var paid: int = int(off.call("claim_offline_rewards", false)) if off != null else 0
					ok = paid > 0
					if ok:
						_fx.play([{"kind": "coins", "amount": paid}])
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
			"setting_master":
				if set_mgr != null and set_mgr.has_method("set_master_volume"):
					set_mgr.call("set_master_volume", clampf(float(extra), 0.0, 1.0))
					ok = true
			"setting_music":
				if set_mgr != null:
					set_mgr.call("set_music_volume", clampf(float(extra), 0.0, 1.0))
					ok = true
			"setting_sfx":
				if set_mgr != null:
					set_mgr.call("set_sfx_volume", clampf(float(extra), 0.0, 1.0))
					ok = true
			"setting_ui":
				if set_mgr != null and set_mgr.has_method("set_ui_volume"):
					set_mgr.call("set_ui_volume", clampf(float(extra), 0.0, 1.0))
					ok = true
			"setting_ambience":
				if set_mgr != null and set_mgr.has_method("set_ambience_volume"):
					set_mgr.call("set_ambience_volume", clampf(float(extra), 0.0, 1.0))
					ok = true
			"setting_muted":
				if set_mgr != null and set_mgr.has_method("set_muted"):
					set_mgr.call("set_muted", not bool(set_mgr.get("muted")))
					ok = true
			"setting_quiet_mode":
				if set_mgr != null and set_mgr.has_method("toggle_quiet_mode"):
					set_mgr.call("toggle_quiet_mode")
					ok = true
			"setting_sound_toggle":
				if set_mgr != null and set_mgr.has_method("set_sound_toggle"):
					var cur_toggles: Dictionary = settings_vm.get("sound_toggles", {}) as Dictionary
					var next_en: bool = not bool(cur_toggles.get(id, true))
					set_mgr.call("set_sound_toggle", id, next_en)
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
			"tutorial_skip_step":
				if tut != null and tut.has_method("skip_current_step"):
					ok = bool(tut.call("skip_current_step"))
					if bool(tut.call("is_completed")):
						msg = "Đã hoàn thành hướng dẫn!"
			"tutorial_skip":
				if tut != null:
					tut.call("skip_tutorial")
					ok = true
					show_page(-1)
			"shop_open_buy":
				var sm_b: Node = root.get_node_or_null("ShopManager") if root != null else null
				if sm_b != null and sm_b.has_method("is_sellable_ticket") and bool(sm_b.call("is_sellable_ticket", id)):
					_shop_popup_mode = "buy"
					_shop_popup_ticket_id = id
					_shop_popup_qty = 1
					_hud_structure_dirty = true
					ok = true
			"shop_open_use":
				var sm_u: Node = root.get_node_or_null("ShopManager") if root != null else null
				if sm_u != null and sm_u.has_method("get_ticket_count") and int(sm_u.call("get_ticket_count", id)) > 0:
					_shop_popup_mode = "use"
					_shop_popup_ticket_id = id
					_shop_popup_qty = 1
					_hud_structure_dirty = true
					ok = true
			"shop_confirm_buy":
				var sm_cb: Node = root.get_node_or_null("ShopManager") if root != null else null
				if sm_cb != null and sm_cb.has_method("purchase_ticket"):
					var buy_qty: int = int(extra) if extra != null else _shop_popup_qty
					var res_b: Dictionary = sm_cb.call("purchase_ticket", id, buy_qty) as Dictionary
					ok = bool(res_b.get("ok", false))
					if ok:
						var td_b: Dictionary = sm_cb.call("get_ticket_def", id) as Dictionary
						msg = "Đã mua ×%d %s vào Túi đồ!" % [buy_qty, str(td_b.get("display_name", id))]
						_shop_popup_mode = ""
						_shop_popup_ticket_id = ""
						_hud_structure_dirty = true
						if am_act != null and am_act.has_method("play_ui_sfx"):
							am_act.call("play_ui_sfx", "ui_click")
					else:
						msg = str(res_b.get("reason", "Không thể mua vé"))
			"shop_confirm_use":
				var sm_cu: Node = root.get_node_or_null("ShopManager") if root != null else null
				if sm_cu != null and sm_cu.has_method("use_ticket"):
					var use_qty: int = int(extra) if extra != null else _shop_popup_qty
					var res_u: Dictionary = sm_cu.call("use_ticket", id, use_qty) as Dictionary
					ok = bool(res_u.get("ok", false))
					if ok:
						_shop_reward_error = ""
						_shop_popup_mode = ""
						_hud_structure_dirty = true
					else:
						msg = str(res_u.get("reason", "Không thể sử dụng vé"))
			"shop_claim_free":
				var sm_fg: Node = root.get_node_or_null("ShopManager") if root != null else null
				if sm_fg != null and sm_fg.has_method("claim_free_gift"):
					var res_fg: Dictionary = sm_fg.call("claim_free_gift", id) as Dictionary
					ok = bool(res_fg.get("ok", false))
					if not ok:
						msg = str(res_fg.get("reason", "Không thể nhận quà"))
			"shop_watch_ad":
				var sm_ad: Node = root.get_node_or_null("ShopManager") if root != null else null
				if sm_ad != null and sm_ad.has_method("request_ad_reward"):
					var res_ad: Dictionary = _request_reward_ad(sm_ad, id)
					ok = bool(res_ad.get("ok", false))
					if ok:
						var ads_m: Node = root.get_node_or_null("RewardedAdsManager") if root != null else null
						if ads_m != null and bool(ads_m.call("is_mock_mode")) and bool(ads_m.call("is_showing")):
							_shop_popup_mode = "mock_ad"
							_shop_popup_ticket_id = id
							_hud_structure_dirty = true
					else:
						msg = str(res_ad.get("reason", "Chưa có quảng cáo"))
			"shop_open_offer":
				var sm_of: Node = root.get_node_or_null("ShopManager") if root != null else null
				if sm_of != null and sm_of.has_method("get_offer_def") and not (sm_of.call("get_offer_def", id) as Dictionary).is_empty():
					_shop_popup_mode = "offer_buy"
					_shop_popup_ticket_id = id
					_hud_structure_dirty = true
					ok = true
			"shop_confirm_offer":
				var sm_cof: Node = root.get_node_or_null("ShopManager") if root != null else null
				if sm_cof != null and sm_cof.has_method("purchase_buff_offer"):
					var res_of: Dictionary = sm_cof.call("purchase_buff_offer", id) as Dictionary
					ok = bool(res_of.get("ok", false))
					if ok:
						var od_f: Dictionary = sm_cof.call("get_offer_def", id) as Dictionary
						msg = "Đã kích hoạt %s!" % str(od_f.get("display_name", id))
						_shop_popup_mode = ""
						_shop_popup_ticket_id = ""
						_hud_structure_dirty = true
						if am_act != null and am_act.has_method("play_ui_sfx"):
							am_act.call("play_ui_sfx", "ui_click")
					else:
						msg = str(res_of.get("reason", "Không thể mua ưu đãi"))
			"shop_open_chest":
				var sm_ch: Node = root.get_node_or_null("ShopManager") if root != null else null
				if sm_ch != null and sm_ch.has_method("can_claim_starter_chest"):
					_shop_popup_mode = "chest_preview"
					_shop_popup_ticket_id = "chest_starter"
					_hud_structure_dirty = true
					ok = true
			"shop_confirm_chest":
				var sm_cch: Node = root.get_node_or_null("ShopManager") if root != null else null
				if sm_cch != null and sm_cch.has_method("claim_starter_chest"):
					var res_ch: Dictionary = sm_cch.call("claim_starter_chest") as Dictionary
					ok = bool(res_ch.get("ok", false))
					if not ok:
						msg = str(res_ch.get("reason", "Không thể nhận Rương tân thủ"))
			"attendance_open":
				_attendance_popup_open = true
				_attendance_preview_day = 0
				_attendance_just_claimed_day = 0
				_hud_structure_dirty = true
				ok = true
				if am_act != null and am_act.has_method("play_ui_sfx"):
					am_act.call("play_ui_sfx", "ui_modal_open")
			"attendance_claim":
				var att_m: Node = root.get_node_or_null("AttendanceManager") if root != null else null
				if att_m != null and att_m.has_method("claim_today"):
					var qsig: String = str(extra) if extra != null else ""
					var res_att: Dictionary = att_m.call("claim_today", qsig) as Dictionary
					ok = bool(res_att.get("ok", false))
					if ok:
						var cday: int = int(res_att.get("day", 0))
						_attendance_just_claimed_day = cday
						_attendance_preview_day = cday
						_hud_structure_dirty = true
						_reward_sound()
						_fx.play(res_att.items)
					else:
						msg = str(res_att.get("reason", "Không thể nhận dấu hôm nay"))

	if quest_claim:
		_failed_reward_id = "" if ok else id
		if ok and am_act != null:
			am_act.call("play_ui_sfx", "ui_click")
	if action in ["shop_confirm_use", "shop_confirm_chest"] and _shop_popup_mode in ["use", "chest_preview"]:
		_shop_reward_error = msg
		_hud_structure_dirty = true
	elif ok and direct_claim:
		_toast_text = ""
	elif not msg.is_empty() and not _hold_silent_dispatch and not quest_claim:
		_show_toast(msg, ok)

	action_feedback.emit(action, id, ok, msg)
	_action_in_flight = false
	if action == "quick_upgrade" and root != null and not demo:
		refresh(root)
	else:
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


func _make_box_style(key: String, radius: int = 16) -> StyleBox:
	var ckey: String = "%s_%d" % [key, radius]
	if _base_style_cache.has(ckey):
		return _base_style_cache[ckey] as StyleBox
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
	_base_style_cache[ckey] = sb
	return sb


func _make_panel_container(style_key: String, radius: int = 16, pad_h: int = 10, pad_v: int = 8) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _make_box_style(style_key, radius))
	pc.mouse_filter = Control.MOUSE_FILTER_PASS
	var mc := MarginContainer.new()
	mc.name = "Margin"
	mc.add_theme_constant_override("margin_left", pad_h)
	mc.add_theme_constant_override("margin_right", pad_h)
	mc.add_theme_constant_override("margin_top", pad_v)
	mc.add_theme_constant_override("margin_bottom", pad_v)
	mc.mouse_filter = Control.MOUSE_FILTER_PASS
	pc.add_child(mc)
	return pc


func _make_styled_button(
	text_val: String,
	style_key: String,
	cb: Callable,
	enabled: bool = true,
	fs: int = 16,
	min_size: Vector2 = Vector2(0, 44),
	light_text: bool = false
) -> Button:
	var b := Button.new()
	b.text = text_val
	b.disabled = not enabled
	b.custom_minimum_size = min_size
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.add_theme_font_size_override("font_size", fs)
	var col: Color = Color("fff6da") if light_text else Color("4a2b18")
	var dis_col: Color = Color("6b5d4e")
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", col)
	b.add_theme_color_override("font_pressed_color", col)
	b.add_theme_color_override("font_disabled_color", dis_col)
	var r: int = 14 if min_size.y <= 48.0 else 16
	var active_sb: StyleBox = _make_box_style(style_key if enabled else "muted", r)
	for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, active_sb)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	if enabled and cb.is_valid():
		b.pressed.connect(cb)
	return b


func _make_reward_button(caption: String, style: String, action: Callable, enabled: bool, fs: int, minimum: Vector2) -> Button:
	var button := _make_styled_button(caption, style, Callable(), enabled, fs, minimum)
	if enabled:
		button.pressed.connect(_fx.invoke.bind(button, action))
	return button


func _make_flow_label(
	text_val: Variant,
	fs: int = 16,
	align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
	color_hex: String = "4a2b18",
	wrap: bool = false
) -> Label:
	var l := Label.new()
	l.text = str(text_val)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", Color(color_hex))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		# A wrapped label has almost no intrinsic width. In an HBox it needs
		# the space left by the fixed icon and action button before wrapping.
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l


func _make_icon_rect(key: String, size_px: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(size_px, size_px)
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	return tr


func _make_facility_thumb(bid: String, size_px: float = 76.0) -> Control:
	## Base HUD facility thumbnail (overridden in ConceptHUD with 100% Concept A2 building thumbnails).
	var icon_key: String = str(BUILDING_ICONS.get(bid, "hammer"))
	var tr: TextureRect = _make_icon_rect(icon_key, size_px)
	tr.name = "FacilityThumb_" + bid
	return tr


func _icon(parent: Control, key: String, x: float, y: float, w: float, h: float) -> TextureRect:
	var tr: TextureRect = _make_icon_rect(key, minf(w, h))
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
	var l: Label = _make_flow_label(text_val, fs, align, "fff6da" if light else "4a2b18", wrap)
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
	var modal: Control = _modal_root if (_modal_root != null and is_instance_valid(_modal_root)) else (canvas.get_node_or_null("ModalRoot") as Control)
	if modal == null:
		return
	modal.pivot_offset = _modal_panel_rect.get_center()
	modal.scale = Vector2(0.95, 0.95)
	modal.modulate.a = 0.0
	var tw: Tween = modal.create_tween()
	tw.set_parallel(true)
	tw.tween_property(modal, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(modal, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _make_hud_group(group_name: String) -> Control:
	var g := Control.new()
	g.name = group_name
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(g)
	return g


func render(animate_open: bool = false) -> void:
	# The emulated mouse release can fire pressed before Godot dispatches the
	# matching touch release. Keep its target in the tree until dispatch ends.
	if not _hold_touch_ids.is_empty():
		_render_canvas.call_deferred(animate_open)
		return
	_render_canvas(animate_open)


func _render_canvas(animate_open: bool) -> void:
	if canvas == null or not is_inside_tree():
		return
	_save_current_scroll()
	_active_scroll = null
	_hold_targets.clear()
	_live_refs.clear()
	_top_group = null
	_buff_group = null
	_right_group = null
	_bottom_group = null
	_quick_group = null
	_tutorial_group = null
	_modal_layer = null
	_modal_root = null
	_modal_shade = null
	_modal_panel_bg = null
	_modal_margin = null
	_card_backdrop = null
	_card_dismiss_hit = null
	_facility_card_root = null
	_shop_popup_overlay = null
	_right_action_slots.clear()
	_shop_value_labels.clear()
	_shop_afford_cache.clear()
	_shop_cooldown_labels.clear()
	_shop_reset_labels.clear()
	_buff_hud_labels.clear()
	_buff_hud_slots.clear()
	_sync_shop_cooldown_timer()
	_hold_layout_pending_frame = Engine.get_process_frames() + 2
	_last_rendered_page = page
	_last_rendered_selected_bid = selected_building_id
	_last_rendered_quick_valid = _show_quick_bar()
	_last_rendered_quick_folded = quick_folded
	_last_rendered_quick_bid = str(quick_upgrade_vm.get("building_id", ""))
	_last_rendered_quick_afford = bool(quick_upgrade_vm.get("can_afford", false))
	_last_rendered_quick_sig = str(quick_upgrade_vm.get("quote_signature", ""))
	_last_rendered_tut_vis = (page < 0 and selected_building_id.is_empty() and not demo and not bool(tutorial_vm.get("completed", true)))
	_last_rendered_tut_step = int(tutorial_vm.get("step", -1))
	_last_rendered_tut_fallback = bool(tutorial_vm.get("step_fallback_ready", false))

	if is_instance_valid(_unlock_toast_panel):
		_unlock_toast_panel.visible = not is_popup_open()
	for c: Node in canvas.get_children():
		if c == _medal_banner or c == _unlock_toast_panel or c == _vip_arrival:
			continue
		canvas.remove_child(c)
		c.queue_free()

	# --- 1. TOP HUD GROUP (anchored to top of usable safe area; internal coordinates shifted by -22 so y=0 is top edge) ---
	_top_group = _make_hud_group("TopHUDGroup")
	var tg: Control = _top_group
	var profile := _put(tg, Control.new(), 0, 0, 206, 98)
	profile.z_index = 2
	var base := Panel.new()
	var plate := _make_box_style("cream", 16).duplicate() as StyleBoxFlat
	plate.corner_radius_top_left = 0
	plate.corner_radius_bottom_left = 0
	base.add_theme_stylebox_override("panel", plate)
	_put(profile, base, 60, 15, 144, 66)
	var avatar := TextureRect.new()
	avatar.name = "TopProfileAvatar"
	var face := AtlasTexture.new()
	face.atlas = ConceptArt.texture("ui/portrait")
	# Exclude the portrait's transparent padding.
	face.region = Rect2(18, 17, 219, 223)
	avatar.texture = face
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_live_refs.avatar = _put(profile, avatar, 12, 0, 96, 96)
	_hit(tg, 12, 0, 194, 98, show_page.bind(0))
	_live_refs["top_level_lbl"] = _label(profile, "Cấp %d" % int(data.get("resort_level", 1)), 104, 25, 94, 32, 18)
	_skin(profile, "bar", 109, 60, 84, 15)
	var exp_ratio: float = clampf(
		float(data.get("resort_exp", 0)) / maxf(1.0, float(data.get("resort_exp_required", 1))),
		0.0,
		1.0
	)
	var exp_fill: Control = _skin(profile, "green", 110, 61, maxf(8.0, 82.0 * exp_ratio), 12)
	exp_fill.visible = exp_ratio > 0.02
	_live_refs["top_exp_fill"] = exp_fill

	var wallet: Node = _bound_root.get_node_or_null("EconomyManager") if _bound_root != null else get_node_or_null("/root/EconomyManager")
	# Keep wallet and portrait above modal shading. Input still belongs to the modal.
	var strip := Control.new()
	strip.name = "CurrencyStrip"
	_put(tg, strip, 0, 0, BASE_W, TOP_HUD_HEIGHT)
	strip.z_index = 2

	var gm := get_node_or_null("/root/GameManager")
	var keys := ["gems", "coins", "hearts"]
	if gm and gm.sakura.enabled:
		keys.append("sakura_petals")
		if not gm.sakura.changed.is_connected(_update_sakura_balance):
			gm.sakura.changed.connect(_update_sakura_balance)
	var textures := {
		"coins": preload("res://assets/ui/ui_coin.png"),
		"gems": preload("res://assets/ui/ui_gem.png"),
		"sakura_petals": preload("res://assets/ui/sakura/petal.png"),
	}
	# The taller coin panel keeps income with the balance.
	var widths := [88, 126, 96, 96] if keys.size() == 4 else [128, 150, 136]
	var cx := 210.0
	var coin_x := cx + float(widths[0]) + 8.0
	for i in keys.size():
		var ckey: String = keys[i]
		var primary := ckey == "coins"
		var width := float(widths[i])
		var pill := _skin(strip, "cream" if primary else "bar", cx, 14 if primary else 27, width, 78 if primary else 52)
		pill.name = "TopCurrencyPill_" + ckey
		pill.mouse_filter = Control.MOUSE_FILTER_STOP
		var art := _make_icon_rect("heart", 40) if ckey == "hearts" else TextureRect.new()
		art.name = "TopCurrencyIcon_" + ckey
		if textures.has(ckey):
			art.texture = textures[ckey]
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var icon_size := 40 if primary else 34
		var center_y := 25 if primary else 26
		_put(pill, art, 4, center_y - icon_size / 2.0, icon_size, icon_size)
		var value := _label(pill, "", icon_size + 9, center_y - 18, width - icon_size - 15, 36, 18, not primary, HORIZONTAL_ALIGNMENT_LEFT)
		value.set_meta("currency_icon", art)
		cx += width + 8
		value.name = "TopCurrencyValue_" + ckey
		_live_refs["val_" + ckey] = value
		if ckey == "sakura_petals":
			_update_sakura_balance()
		else:
			_set_currency_text(value, _hud_balance(wallet, ckey))

	var pill_w := float(widths[1])
	# Live Idle Income/sec badge directly beneath Coins pill (shows clear x2 indicator when Gold Buff active!)
	var ips_text: String = str(data.get("income_per_sec_str", "0/s"))
	var ips_gold_on: bool = bool(data.get("gold_buff_active", false))
	var ips_pill := _put(strip, Control.new(), coin_x, 57, pill_w, 30)
	ips_pill.name = "TopIncomePerSecPill"
	ips_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	var ips_disp: String = "+%s  x2" % ips_text if ips_gold_on else "+%s" % ips_text
	var ips_l: Label = _label(strip, ips_disp, coin_x + 2, 57, pill_w - 4.0, 30, 13 if ips_gold_on else 14, false)
	if ips_gold_on:
		ips_l.add_theme_color_override("font_color", Color("2c6e3b"))
	_live_refs["top_ips_lbl"] = ips_l

	var set_ico: TextureRect = _icon(tg, "settings", 646, 23, 60, 60)
	set_ico.name = "TopSettingsIcon"
	_hit(tg, 640, 15, 72, 76, show_page.bind(7))

	# --- 1b. ACTIVE BUFF HUD CLUSTER (beneath TopHUDGroup on left, max 2 indicators, 1s in-place countdown) ---
	_render_active_buff_hud_group()

	# --- 2. RIGHT SIDE SHORTCUTS GROUP (pinned to right edge below Top HUD; 3 or 4 buttons with shop_bag) ---
	_right_group = _make_hud_group("RightActionsGroup")
	var rg: Control = _right_group
	var side_icons: Array[String] = ["gift", "trophy", "leaf"]
	var side_pages: Array[int] = [6, 5, 8]
	for i: int in range(3):
		var slot := Control.new()
		slot.name = "RightActionSlot_%d" % i
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rg.add_child(slot)
		_right_action_slots.append(slot)
		_skin(slot, "avatar", 0, 0, 90, 90)
		_icon(slot, side_icons[i], 15, 15, 60, 60)
		if i == 0:
			var dot := _skin(slot, "rose", 64, 4, 24, 24)
			_label(dot, "!", 0, -2, 24, 24, 15, true)
			dot.visible = bool(data.get("has_offline_rewards", false))
			_live_refs["offline_dot"] = dot
		elif i == 1:
			var reward_dot := _skin(slot, "rose", 64, 4, 24, 24)
			reward_dot.name = "MedalRewardDot"
			reward_dot.visible = bool(data.get("has_medal_reward", false))
			_live_refs["medal_dot"] = reward_dot
		_hit(slot, 0, 0, 90, 90, show_page.bind(side_pages[i]))

	var shop_visible: bool = ShopViewModel.is_shop_accessible(_bound_root, demo, shop_preview_override)
	if shop_visible:
		var shop_slot := Control.new()
		shop_slot.name = "RightActionSlot_Shop"
		shop_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rg.add_child(shop_slot)
		_right_action_slots.append(shop_slot)
		_skin(shop_slot, "avatar", 0, 0, 90, 90)
		var bag_tr := TextureRect.new()
		bag_tr.name = "ShopBagIcon"
		bag_tr.texture = ShopAssetRegistry.get_texture("shop_bag")
		bag_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bag_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		bag_tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_put(shop_slot, bag_tr, 13, 13, 64, 64)
		# Red badge ONLY when a non-ad free gift or starter chest is ready to claim (never lights for ads!)
		var sdot := _skin(shop_slot, "rose", 64, 4, 24, 24)
		sdot.name = "ShopFreeGiftDot"
		_label(sdot, "!", 0, -2, 24, 24, 15, true)
		sdot.visible = bool(shop_vm.get("has_shop_red_dot", shop_vm.get("has_free_gift", false)))
		_live_refs["shop_dot"] = sdot
		var shop_hit: Button = _hit(shop_slot, 0, 0, 90, 90, show_page.bind(10))
		shop_hit.name = "ShopEntryButton"

	# --- 3. BOTTOM NAVIGATION GROUP (anchored to bottom of usable safe area; 5 evenly distributed circular buttons) ---
	_bottom_group = _make_hud_group("BottomNavGroup")
	var bg: Control = _bottom_group
	var nav_icons: Array[String] = ["hammer", "friends", "collection", "quest", "map"]
	var nav_labels: Array[String] = ["Xây dựng", "Đội ngũ", "Sổ khách", "Nhiệm vụ", "Bản đồ"]
	var nav_pages: Array[int] = [1, 2, 3, 4, 9]
	for i: int in range(5):
		var nx: float = 15.0 + 139.0 * float(i)
		_skin(bg, "avatar", nx, 0, 135, 137)
		_icon(bg, nav_icons[i], nx + 29, 14, 77, 68)
		_label(bg, nav_labels[i], nx + 3, 80, 129, 36, 18)
		if i == 0:
			var bdot := _skin(bg, "rose", nx + 98, 4, 24, 24)
			bdot.name = "BuildReadyDot"
			_label(bdot, "!", 0, -2, 24, 24, 15, true)
			bdot.visible = _has_unseen_build_red_dot()
			_live_refs["build_dot"] = bdot
		elif i == 2:
			var vip_dot := _skin(bg, "rose", nx + 98, 4, 24, 24)
			vip_dot.name = "VIPReadyDot"
			vip_dot.visible = bool(data.get("has_vip_reward", false))
			_live_refs.vip_dot = vip_dot
		elif i == 3:
			var dot := _skin(bg, "rose", nx + 98, 4, 24, 24)
			dot.name = "WeeklyReadyDot"
			dot.visible = bool(data.get("has_weekly_reward", false))
			_live_refs.weekly_dot = dot
		elif i == 4:
			var mdot := _skin(bg, "rose", nx + 98, 4, 24, 24)
			mdot.name = "MapReadyDot"
			_label(mdot, "!", 0, -2, 24, 24, 15, true)
			mdot.visible = _has_unseen_map_red_dot()
			_live_refs["map_dot"] = mdot
		_hit(bg, nx, 0, 135, 137, show_page.bind(nav_pages[i]))

	# --- 4. PERSISTENT SMART QUICK UPGRADE GROUP (stacked above BottomNavGroup) ---
	var show_quick: bool = _show_quick_bar()
	if show_quick:
		_quick_group = _make_hud_group("QuickUpgradeGroup")
		if not quick_folded:
			_render_quick_upgrade_bar(_quick_group)
		var toggle_btn: Button = _make_styled_button("›" if quick_folded else "‹", "gold", _toggle_quick, true, 28, Vector2(58, 80), false)
		toggle_btn.name = "QuickToggleButton"
		toggle_btn.position = Vector2(6, 13)
		toggle_btn.size = Vector2(58, 80)
		_quick_group.add_child(toggle_btn)

	# --- 5. GUIDED TUTORIAL BANNER GROUP (stacked above QuickUpgradeGroup or BottomNavGroup) ---
	if page < 0 and selected_building_id.is_empty() and not demo and not bool(tutorial_vm.get("completed", true)):
		_tutorial_group = _make_hud_group("TutorialBannerGroup")
		_render_guided_tutorial_banner(_tutorial_group, _bottom_group)

	# --- 6. MODAL / FACILITY CARD LAYER ---
	_modal_layer = _make_hud_group("ModalLayerGroup")

	# Direct Facility Tap Upgrade / Unlock Card
	if page < 0 and not selected_building_id.is_empty():
		_render_facility_card(_modal_layer)
		_apply_responsive_layout()
		return

	if page < 0 or page >= TITLES.size():
		_apply_responsive_layout()
		if _shop_popup_mode == "buff_info":
			_render_shop_sub_popup(_modal_layer)
			_apply_responsive_layout()
		return

	# --- MODAL BACKDROP (blocks camera pan/zoom completely across full viewport) ---
	var shade := ColorRect.new()
	shade.name = "ModalShade"
	_put(_modal_layer, shade, -2000, -2000, 4720, 5280)
	shade.color = Color("22140e99")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_shade = shade

	var modal := Control.new()
	modal.name = "ModalRoot"
	_put(_modal_layer, modal, 0, 0, BASE_W, BASE_H)
	modal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_root = modal

	# Panel backdrop (NinePatchRect in base HUD, warm rounded watercolor Panel in ConceptHUD)
	var modal_rect := Rect2(20, 134, 680, 964)
	var panel_bg: Control = _skin(modal, "panel", modal_rect.position.x, modal_rect.position.y, modal_rect.size.x, modal_rect.size.y)
	panel_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_panel_bg = panel_bg

	# Responsive Container Hierarchy inside ModalRect: MarginContainer -> VBoxContainer
	var margin := MarginContainer.new()
	margin.name = "ModalMargin"
	margin.position = modal_rect.position
	margin.size = modal_rect.size
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	modal.add_child(margin)
	_modal_margin = margin

	var body_vbox := VBoxContainer.new()
	body_vbox.name = "ModalVBox"
	body_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_vbox.add_theme_constant_override("separation", 12)
	body_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(body_vbox)

	# 1. DEDICATED MODAL HEADER (Title pill + non-overlapping Close button; merchant_tanuki on left for Page 10)
	var header := HBoxContainer.new()
	header.name = "ModalHeader"
	header.custom_minimum_size = Vector2(0, 76 if page == 10 else 62)
	header.add_theme_constant_override("separation", 10)
	header.mouse_filter = Control.MOUSE_FILTER_PASS
	body_vbox.add_child(header)

	# Give the two ends equal space, even when only one has a control.
	var nested := _vip_album_open or not _vip_memory.is_empty()
	var zones_back := page == 9 and _zones_from_build
	var left := HBoxContainer.new()
	left.custom_minimum_size.x = 62
	header.add_child(left)
	if nested or zones_back:
		var back := _make_styled_button("Quay lại", "cream", consume_back, true, 18, Vector2(112, 62))
		back.name = "ZonesBack" if zones_back else "ModalBackButton"
		left.add_child(back)
	elif page == 10:
		var merchant_pc: PanelContainer = _make_panel_container("cream", 18, 4, 4)
		merchant_pc.name = "ShopMerchantFrame"
		merchant_pc.custom_minimum_size = Vector2(76, 76)
		merchant_pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		merchant_pc.get_node("Margin").add_child(_make_shop_art_rect("merchant_tanuki", 66.0))
		left.add_child(merchant_pc)

	var title_box: PanelContainer = _make_panel_container("plank", 18, 14, 8)
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var title := "Xây dựng" if page == 1 or (page == 9 and _zones_from_build) else str(TITLES[page])
	var title_lbl: Label = _make_flow_label(title, 23 if page == 10 else 25, HORIZONTAL_ALIGNMENT_CENTER, "fff6da", false)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	title_box.get_node("Margin").add_child(title_lbl)
	_live_refs["modal_title"] = title_lbl
	header.add_child(title_box)

	var close_action := show_page.bind(-1) if _medal_detail_id.is_empty() else _open_medal.bind("")
	if not _weekly_detail.is_empty():
		close_action = _open_weekly_chest.bind("")
	var right := HBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_END
	right.custom_minimum_size.x = left.get_combined_minimum_size().x
	header.add_child(right)
	var close_btn := _make_styled_button("×", "rose", close_action, true, 26, Vector2(62, 62), true)
	close_btn.name = "ModalCloseButton"
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.add_child(close_btn)

	# 2. PAGE CONTENT (fills all remaining vertical space cleanly!)
	match page:
		0:
			_render_page_0_profile(body_vbox)
		1:
			_render_page_1_buildings(body_vbox)
		2:
			_render_page_2_staff(body_vbox)
		3:
			_render_page_3_collection(body_vbox)
		4:
			_render_page_4_quests(body_vbox)
		5:
			_render_page_5_achievements(body_vbox)
		6:
			_render_page_6_offline(body_vbox)
		7:
			_render_page_7_settings(body_vbox)
		8:
			_render_page_8_tutorial(body_vbox)
		9:
			_render_page_9_zones(body_vbox)
		10:
			_render_page_10_shop(body_vbox)

	# 3. OPTIONAL FOOTER TOAST (never overlaps scrolled content!)
	if not _toast_text.is_empty():
		var toast_pc: PanelContainer = _make_panel_container("green" if _toast_ok else "rose", 14, 14, 8)
		toast_pc.name = "ModalToast"
		toast_pc.custom_minimum_size = Vector2(0, 46)
		var toast_lbl: Label = _make_flow_label(_toast_text, 16, HORIZONTAL_ALIGNMENT_CENTER, "fff6da" if not _toast_ok else "334c1c", false)
		toast_pc.get_node("Margin").add_child(toast_lbl)
		body_vbox.add_child(toast_pc)

	_apply_responsive_layout()
	if page == 10 and _attendance_popup_open:
		_render_attendance_popup(_modal_layer)
		_apply_responsive_layout()
	elif page == 10 and not _shop_popup_mode.is_empty():
		_render_shop_sub_popup(_modal_layer)
		_apply_responsive_layout()
	elif page == 2 and not _mastery_popup_staff_id.is_empty():
		_render_mastery_detail_popup(_modal_layer)
		_apply_responsive_layout()
	if animate_open:
		_animate_modal_open()


func _toggle_quick() -> void:
	cancel_hold_upgrade(true)
	quick_folded = not quick_folded
	render()

func _cycle_quick() -> void:
	cancel_hold_upgrade(true)
	var manager := get_node_or_null("/root/BuildingManager")
	if manager == null:
		return
	var batches := [1,10,100,1000]
	var current := int(manager.get("quick_batch"))
	manager.set("quick_batch",batches[(batches.find(current)+1)%batches.size()])
	schedule_refresh()

func _render_quick_upgrade_bar(p: Control) -> void:
	## Persistent Smart Quick Upgrade Bar positioned cleanly above the bottom navigation bar (y = 992..1100).
	var bid: String = str(quick_upgrade_vm.get("building_id", ""))
	if bid.is_empty():
		return
	var disp: String = str(quick_upgrade_vm.get("display_name", bid))
	var lvl_before: int = int(quick_upgrade_vm.get("level_before", 1))
	var lvl_after: int = int(quick_upgrade_vm.get("level_after", lvl_before + 1))
	var cnt: int = int(quick_upgrade_vm.get("count", 1))
	var tier_lbl: String = str(quick_upgrade_vm.get("tier_label", "x%d" % cnt))
	var cost_str: String = str(quick_upgrade_vm.get("cost_str", "0"))
	var delta_str: String = str(quick_upgrade_vm.get("income_delta_str", "0/s"))
	var can_afford: bool = bool(quick_upgrade_vm.get("can_afford", false))
	var quote_sig: String = str(quick_upgrade_vm.get("quote_signature", ""))

	var bar := Panel.new()
	bar.name = "QuickUpgradeBar"
	bar.position = Vector2(69, 0)
	bar.size = Vector2(636, QUICK_BAR_HEIGHT)
	bar.clip_contents = true
	bar.add_theme_stylebox_override("panel", _make_box_style("quick", 20))
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	p.add_child(bar)

	var mc := MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	mc.add_theme_constant_override("margin_left", 10)
	mc.add_theme_constant_override("margin_right", 10)
	mc.add_theme_constant_override("margin_top", 8)
	mc.add_theme_constant_override("margin_bottom", 8)
	mc.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.add_child(mc)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	mc.add_child(row)

	# Thumbnail frame
	var thumb_pc: PanelContainer = _make_panel_container("cream", 14, 4, 4)
	thumb_pc.custom_minimum_size = Vector2(76, 76)
	thumb_pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	thumb_pc.get_node("Margin").add_child(_make_facility_thumb(bid, 64.0))
	row.add_child(thumb_pc)

	# Info column (Name, Lv X -> Lv Y, Income +delta/s)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 2)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)

	var name_lbl: Label = _make_flow_label(disp, 17, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", false)
	info.add_child(name_lbl)
	var lvl_lbl: Label = _make_flow_label("Cấp %d → %d" % [lvl_before, lvl_after], 14, HORIZONTAL_ALIGNMENT_LEFT, "6e472b", false)
	info.add_child(lvl_lbl)
	var inc_lbl: Label = _make_flow_label("+%s" % delta_str, 14, HORIZONTAL_ALIGNMENT_LEFT, "386c2a", false)
	info.add_child(inc_lbl)

	var batch_btn: Button = _make_styled_button(tier_lbl, "gold", _cycle_quick, true, 15, Vector2(74, 72))
	batch_btn.name = "QuickBatchButton"
	batch_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(batch_btn)
	# Smart Quick Upgrade Button (scales font smoothly for very long cost labels!)
	var payload: Dictionary = {"count": cnt, "quote_signature": quote_sig}
	var btn_text: String = "Nâng %s\n%s xu" % [tier_lbl, cost_str]
	var cost_fs: int = 13 if cost_str.length() >= 8 else 15
	var upg_btn: Button = _make_styled_button(
		btn_text,
		"green",
		_on_upgrade_button_pressed.bind("quick_upgrade", bid, payload),
		can_afford,
		cost_fs,
		Vector2(162, 72),
		false
	)
	upg_btn.name = "QuickUpgradeButton"
	upg_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(upg_btn)
	_register_hold_upgrade_button(upg_btn, "quick_upgrade", bid, tier_lbl, payload, false)


func _make_heart_badge(parent: Control, x: float, y: float, size_px: float) -> Control:
	var heart := TextureRect.new()
	heart.texture = _load_tex(ART + "ui_heart.png")
	heart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	heart.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return _put(parent, heart, x, y, size_px, size_px)


func _make_scroll_in(parent: Control) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.name = "PageScroll"
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.follow_focus = false
	sc.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(sc)
	_active_scroll = sc
	return sc


func _make_scroll_list(sc: ScrollContainer, sep: int = 10) -> VBoxContainer:
	var mc := MarginContainer.new()
	mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mc.add_theme_constant_override("margin_right", 6)
	mc.add_theme_constant_override("margin_bottom", 12)
	mc.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(mc)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", sep)
	vb.mouse_filter = Control.MOUSE_FILTER_PASS
	mc.add_child(vb)
	return vb


func _restore_scroll(sc: ScrollContainer) -> void:
	if page == 10:
		if _shop_scroll_positions.has(shop_tab):
			var saved_s: int = int(_shop_scroll_positions[shop_tab])
			_scroll_restore_pending = true
			call_deferred("_apply_restored_scroll", sc, saved_s)
		return
	var key: Variant = "medal_detail" if page == 5 and not _medal_detail_id.is_empty() else page
	if page == 1 and build_subtab == 1:
		key = "decor"
	if _scroll_positions.has(key):
		var saved_v: int = int(_scroll_positions[key])
		_scroll_restore_pending = true
		call_deferred("_apply_restored_scroll", sc, saved_v)


func _apply_restored_scroll(sc: ScrollContainer, saved_v: int) -> void:
	if sc != null and is_instance_valid(sc) and sc == _active_scroll:
		sc.scroll_vertical = saved_v
	_scroll_restore_pending = false


func _scenery(parent: Control, path: String, area: Rect2, mirror := false) -> void:
	var art := _postcard_art(ConceptArt.texture(path))
	art.name = "Landscape"
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.flip_h = mirror
	parent.add_child(art)
	art.anchor_left = area.position.x
	art.anchor_top = area.position.y
	art.anchor_right = area.end.x
	art.anchor_bottom = area.end.y


func _blossoms(parent: Control) -> void:
	_scenery(parent, "nature/sakura_branch", Rect2(0, 0, 0.25, 0.42))
	_scenery(parent, "nature/sakura_branch", Rect2(0.75, 0, 0.25, 0.42), true)


func _render_page_0_profile(body: VBoxContainer) -> void:
	if _vip_album_open:
		_render_page_3_collection(body)
		return
	var sc := _make_scroll_in(body)
	var vb := _make_scroll_list(sc, 12)
	vb.get_parent().add_theme_constant_override("margin_right", 0)
	var cover := _postcard_texture(profile_data.get("featured_postcard", ""))
	var hero := Button.new()
	hero.name = "ProfileCover"
	hero.custom_minimum_size.y = 238
	hero.pressed.connect(_show_vip_album.bind(true))
	for state in ["normal", "hover", "pressed", "focus"]:
		hero.add_theme_stylebox_override(state, _make_box_style("cream", 22))
	var landscape := Control.new()
	landscape.custom_minimum_size.y = 282
	vb.add_child(landscape)
	landscape.add_child(hero)
	hero.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hero.offset_bottom = -44
	_scenery(hero, "garden/pine", Rect2(0.70, 0.19, 0.30, 0.76))
	_scenery(hero, "nature/sakura_trunk", Rect2(0, 0.2, 0.21, 0.74))
	_scenery(hero, "nature/sakura_canopy_front", Rect2(0, 0.04, 0.30, 0.60))
	_scenery(hero, "terrain/azalea", Rect2(0.01, 0.63, 0.30, 0.37))
	_scenery(hero, "terrain/azalea", Rect2(0.71, 0.62, 0.28, 0.38), true)
	_blossoms(hero)
	if cover:
		var art := _postcard_art(cover)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hero.add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		_scenery(hero, "village/ryokan", Rect2(0.21, 0.02, 0.58, 0.95))

	var lvl: int = int(profile_data.get("resort_level", data.get("resort_level", 1)))
	var exp_cur: int = int(profile_data.get("resort_exp", data.get("resort_exp", 0)))
	var exp_req: int = int(profile_data.get("exp_required", data.get("resort_exp_required", 100)))
	var fame: int = int(profile_data.get("fame_score", 0))
	var guests_now: int = int(data.get("current_guests", 0))
	var guests_total: int = int(profile_data.get("total_guests_served", 0))
	var rev_total: int = int(profile_data.get("total_revenue_coins", 0))
	var z_open: int = int(profile_data.get("zones_unlocked", 0))
	var z_tot: int = int(profile_data.get("zones_total", 9))

	var badge := _make_panel_container("plank", 20, 28, 9)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var caption := _make_flow_label("Yumori   •   Cấp %d" % lvl, 24, HORIZONTAL_ALIGNMENT_CENTER, "fff6da")
	caption.clip_text = false
	caption.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	badge.get_node("Margin").add_child(caption)
	var center := CenterContainer.new()
	landscape.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	center.offset_top = -58
	center.add_child(badge)
	var title := str(profile_data.get("unlocked_title", ""))
	if not title.is_empty():
		vb.add_child(_make_flow_label(title, 20, HORIZONTAL_ALIGNMENT_CENTER, "96571e", true))
	vb.add_child(_make_flow_label("Kinh nghiệm   %s / %s" % [fmt_num(exp_cur), fmt_num(exp_req)], 18, HORIZONTAL_ALIGNMENT_CENTER))
	var bar := _make_a2_progress_bar(float(exp_cur) / maxi(1, exp_req), true)
	bar.custom_minimum_size.y = 20
	vb.add_child(bar)

	var grid := GridContainer.new()
	grid.name = "ProfileStats"
	grid.columns = 3
	grid.resized.connect(func(): grid.columns = 2 if grid.size.x < 465 or grid.get_global_rect().size.x < 450 else 3)
	grid.add_theme_constant_override("v_separation", 8)
	grid.add_theme_constant_override("h_separation", 8)
	vb.add_child(grid)
	var revenue := str(profile_data.get("total_revenue_str", fmt_num(rev_total)))
	var income := str(profile_data.get("income_per_sec_str", data.get("income_per_sec_str", "0/s")))
	if not income.begins_with("+"):
		income = "+" + income
	var values := [fmt_num(fame), "%d / %d" % [z_open, z_tot], str(guests_now), fmt_num(guests_total), revenue, income]
	var names := ["Danh tiếng", "Khu vực", "Khách hiện tại", "Đã phục vụ", "Tổng doanh thu", "Thu nhập mỗi giây"]
	for i in values.size():
		var tile := _make_panel_container("paper", 16, 6, 14)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(tile)
		var info := VBoxContainer.new()
		tile.get_node("Margin").add_child(info)
		info.add_child(_make_flow_label(values[i], 24 if str(values[i]).length() < 11 else 18, HORIZONTAL_ALIGNMENT_CENTER, "386c2a" if i == 5 else "4a2b18", true))
		info.add_child(_make_flow_label(names[i], 16, HORIZONTAL_ALIGNMENT_CENTER, "845235"))
	var medal: Dictionary = profile_data.get("featured_achievement", {})
	var card := _make_panel_container("gold", 22, 18, 14)
	card.name = "FeaturedMedal"
	vb.add_child(card)
	var row := HBoxContainer.new()
	card.get_node("Margin").add_child(row)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not medal.is_empty():
		row.add_child(_medal_art(medal, 118))
		details.add_child(_make_flow_label("Huy chương đã ghim", 16, HORIZONTAL_ALIGNMENT_CENTER))
		details.add_child(_make_flow_label(medal.title, 22, HORIZONTAL_ALIGNMENT_CENTER, "5c3a22", true))
	row.add_child(details)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 12)
	details.add_child(actions)
	var choose := _make_styled_button("Chọn huy chương" if medal.is_empty() else "Đổi", "cream", show_page.bind(5), true, 18, Vector2(250 if medal.is_empty() else 110, 56))
	choose.name = "ChooseMedal"
	actions.add_child(choose)
	if not medal.is_empty():
		actions.add_child(_make_styled_button("Bỏ ghim", "cream", dispatch_action.bind("achievement_feature", ""), true, 17, Vector2(120, 56)))

	_restore_scroll(sc)
	_sync_shop_cooldown_timer()


func _render_build_tabs(body: VBoxContainer, active: int, guide := "") -> void:
	var tabs := HBoxContainer.new()
	tabs.name = "BuildSubtabs"
	tabs.add_theme_constant_override("separation", 10)
	body.add_child(tabs)

	var b_tab0: Button = _make_styled_button("Công trình", "green" if active == 0 else "gold", _set_build_subtab.bind(0), true, 16, Vector2(0, 44))
	b_tab0.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(b_tab0)
	var b_tab1: Button = _make_styled_button("Trang trí (16)", "green" if active == 1 else "gold", _set_build_subtab.bind(1), true, 16, Vector2(0, 44))
	b_tab1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(b_tab1)
	if guide == "GUIDE_DECOR" and build_subtab == 0:
		_light_tutorial_button(b_tab1)
	elif guide == "UPGRADE_BUILDING" and build_subtab != 0:
		_light_tutorial_button(b_tab0)
	var b_tab2: Button = _make_styled_button("Khu vực", "green" if active == 2 else "gold", show_page.bind(9) if active != 2 else Callable(), true, 16, Vector2(0, 44))
	b_tab2.name = "OpenZonesTabBtn"
	b_tab2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(b_tab2)


func _render_page_1_buildings(body: VBoxContainer) -> void:
	var guide := "" if demo or tutorial_vm.get("completed", true) else str(tutorial_vm.get("step_name", ""))
	_render_build_tabs(body, build_subtab, guide)
	if build_subtab == 1:
		_render_page_1_decor_subtab(body)
		return

	# Bulk Upgrade Quantity Selector: x1 | x10 | x100 | MAX
	var mode_row := HBoxContainer.new()
	mode_row.name = "BulkModeBar"
	mode_row.add_theme_constant_override("separation", 8)
	body.add_child(mode_row)
	for m_str: String in ["x1", "x10", "x100", "MAX"]:
		var mb: Button = _make_styled_button("Tối đa" if m_str == "MAX" else m_str, "green" if upgrade_mode == m_str else "cream", set_upgrade_mode.bind(m_str), true, 16, Vector2(0, 40))
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mode_row.add_child(mb)

	var sc: ScrollContainer = _make_scroll_in(body)
	var list: VBoxContainer = _make_scroll_list(sc, 10)

	if buildings_vm.is_empty():
		list.add_child(_make_flow_label("Chưa có dữ liệu công trình", 20, HORIZONTAL_ALIGNMENT_CENTER, "5c3a22", false))
		return

	# --- D5.5.1 NEXT EXPANSION GOAL COMPACT BANNER (inside Build tab, never on world HUD) ---
	_render_next_expansion_goal_banner(list)

	var page1_btns: Dictionary = {}
	var page1_cards: Dictionary = {}
	_live_refs["page1_btns"] = page1_btns
	_live_refs["page1_cards"] = page1_cards
	_live_refs["page1_scroll"] = sc
	for b: Dictionary in buildings_vm:
		var bid: String = str(b.get("building_id", ""))
		var lvl: int = int(b.get("level", 1))
		var st_str: String = str(b.get("state", "ACTIVE"))
		var ips_s: String = str(b.get("income_per_sec_str", "0/s"))
		var cap: int = int(b.get("capacity", 1))
		var prev: Dictionary = b.get("bulk_preview", {}) as Dictionary

		var card: PanelContainer = _make_panel_container("paper", 16, 12, 10)
		card.name = "BuildingCard_" + bid
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_child(card)
		page1_cards[bid] = card

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		card.get_node("Margin").add_child(row)

		# Representative Facility Thumbnail (uniform 80x80 inside cream frame — zero overlaid text)
		var thumb_frame: PanelContainer = _make_panel_container("cream", 12, 4, 4)
		thumb_frame.custom_minimum_size = Vector2(84, 84)
		thumb_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		thumb_frame.get_node("Margin").add_child(_make_facility_thumb(bid, 74.0))
		row.add_child(thumb_frame)

		# Info column
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info.add_theme_constant_override("separation", 4)
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(info)

		if st_str == "AVAILABLE":
			# --- D5.5.1 BUILDING UNLOCK CARD UI ---
			var can_c: bool = bool(b.get("can_construct", false))
			var prereqs_ok: bool = bool(b.get("prereqs_met", false))
			var miss_c: bool = bool(b.get("missing_coins", false))
			var miss_z: bool = bool(b.get("missing_zone", false))
			var req_z: String = str(b.get("required_zone", ""))
			var req_z_name: String = str(b.get("required_zone_name", ""))
			var cur_l: int = int(b.get("resort_level", 1))
			var req_l: int = maxi(1, int(b.get("unlock_resort_level", 1)))
			var cur_g: int = int(b.get("guests_served", 0))
			var req_g: int = maxi(0, int(b.get("required_guests_served", 0)))
			var cost_str: String = str(b.get("construction_cost_str", fmt_num(int(b.get("construction_cost", 0)))))

			var hdr := HBoxContainer.new()
			hdr.add_theme_constant_override("separation", 8)
			hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			info.add_child(hdr)
			var nm_lbl: Label = _make_flow_label(str(b.get("display_name", bid)), 17, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", true)
			nm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hdr.add_child(nm_lbl)
			var st_txt: String = "Sẵn sàng xây" if can_c else ("Thiếu xu" if prereqs_ok else "Chưa mở khóa")
			var st_bg: String = "dcefd8" if can_c else ("f9e4c8" if prereqs_ok else "efe0c4")
			var st_col: String = "2e6b34" if can_c else ("a8551a" if prereqs_ok else "7c5230")
			hdr.add_child(_make_shop_soft_badge(st_txt, st_bg, "bfa07a", st_col, 12, true))

			var lvl_ref: Dictionary = {}
			if req_l > 1:
				lvl_ref = _make_req_progress_row(info, "Cấp khu nghỉ dưỡng", cur_l, req_l, not bool(b.get("missing_level", false)))
			var g_ref: Dictionary = {}
			if req_g > 0:
				g_ref = _make_req_progress_row(info, "Lượt phục vụ", cur_g, req_g, not bool(b.get("missing_guests", false)))
			if not req_z.is_empty():
				var z_row := HBoxContainer.new()
				z_row.add_theme_constant_override("separation", 6)
				z_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
				info.add_child(z_row)
				z_row.add_child(_make_req_status_dot(not miss_z))
				var z_txt: String = "Khu %s: %s" % [req_z_name, "Đã mở" if not miss_z else "Chưa mở"]
				z_row.add_child(_make_flow_label(z_txt, 13, HORIZONTAL_ALIGNMENT_LEFT, "386c2a" if not miss_z else "b55622", true))

			var c_row := HBoxContainer.new()
			c_row.add_theme_constant_override("separation", 6)
			c_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			info.add_child(c_row)
			c_row.add_child(_make_req_status_dot(not miss_c))
			c_row.add_child(_make_flow_label("Giá xây dựng: %s xu" % cost_str, 13, HORIZONTAL_ALIGNMENT_LEFT, "386c2a" if not miss_c else "b55622", true))

			if miss_z:
				var z_link: Button = _make_styled_button("Tới trang Mở khu", "cream", _focus_expansion_goal.bind("zone", req_z), true, 13, Vector2(0, 32))
				z_link.name = "GotoZoneBtn_" + bid
				z_link.clip_text = false
				z_link.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
				z_link.custom_minimum_size.x = 146
				z_link.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				info.add_child(z_link)

			var act_btn: Button = _make_styled_button("Xây ngay\n%s xu" % cost_str, "green" if can_c else "gold", dispatch_action.bind("building_construct", bid, null), can_c, 15, Vector2(142, 74), false)
			act_btn.name = "BuildingActionBtn_" + bid
			act_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(act_btn)
			page1_btns[bid] = {
				"btn": act_btn,
				"state": st_str,
				"prereqs_met": prereqs_ok,
				"missing_zone": miss_z,
				"lvl_lbl": lvl_ref.get("lbl", null),
				"lvl_bar": lvl_ref.get("bar", null),
				"g_lbl": g_ref.get("lbl", null),
				"g_bar": g_ref.get("bar", null),
			}
			continue

		var title_s: String = "%s (Cấp %d)" % [str(b.get("display_name", bid)), lvl]
		info.add_child(_make_flow_label(title_s, 17, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", false))
		if bid == "watermill":
			info.add_child(_make_flow_label("Cảnh quan · Không sinh xu", 14, HORIZONTAL_ALIGNMENT_LEFT, "6a462b", true))
		else:
			info.add_child(_make_flow_label("+%s • Sức chứa %d" % [ips_s, cap], 15, HORIZONTAL_ALIGNMENT_LEFT, "6a462b", false))

		var sub_s: String = _translate_building_state(st_str)
		var sub_col: String = "7a5538"
		if st_str == "ACTIVE" and bid != "watermill" and not prev.is_empty():
			sub_s = "Sau khi nâng: +%s" % str(prev.get("next_ips_str", ips_s))
			sub_col = "386c2a"
		var sub_lbl: Label = _make_flow_label(sub_s, 14, HORIZONTAL_ALIGNMENT_LEFT, sub_col, true)
		info.add_child(sub_lbl)

		# Action button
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
		else:
			var cnt: int = int(prev.get("count", 1))
			var cost_s: String = str(prev.get("cost_str", b.get("upgrade_cost_str", "0")))
			var tag_cnt: String = "+%d" % cnt if cnt > 0 else ("Tối đa" if upgrade_mode == "MAX" else upgrade_mode)
			btn_label = "Nâng %s\n%s" % [tag_cnt, cost_s]
			btn_action = "building_upgrade_bulk"
			btn_extra = upgrade_mode
			btn_enabled = bool(prev.get("can_afford", false)) and cnt > 0

		var btn_cb: Callable = _on_upgrade_button_pressed.bind(btn_action, bid, btn_extra) if (btn_action in REPEATABLE_UPGRADE_ACTIONS) else dispatch_action.bind(btn_action, bid, btn_extra)
		var act_btn2: Button = _make_styled_button(btn_label, btn_skin, btn_cb, btn_enabled, 15, Vector2(154, 76), false)
		act_btn2.name = "BuildingActionBtn_" + bid
		act_btn2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(act_btn2)
		if guide == "UPGRADE_BUILDING" and st_str == "ACTIVE" and btn_enabled:
			_light_tutorial_button(act_btn2)
			guide = ""
		page1_btns[bid] = {"btn": act_btn2, "state": st_str, "sub_lbl": sub_lbl}
		if btn_action in REPEATABLE_UPGRADE_ACTIONS:
			_register_hold_upgrade_button(act_btn2, btn_action, bid, str(btn_extra), btn_extra, true)

	if _pending_focus_target_type == "building" and not _pending_focus_target_id.is_empty():
		var t_bid: String = _pending_focus_target_id
		_pending_focus_target_type = ""
		_pending_focus_target_id = ""
		call_deferred("_apply_pending_card_focus", sc, page1_cards.get(t_bid, null))
	else:
		_restore_scroll(sc)
	_sync_shop_cooldown_timer()


func _render_facility_card(p: Control) -> void:
	## Direct Facility Selection Card rebuilt cleanly with container layout (zero overlap, instant build/upgrade).
	var b: Dictionary = {}
	if not demo and _bound_root != null:
		b = _selected_building_vm if (not _selected_building_vm.is_empty() and str(_selected_building_vm.get("building_id", "")) == selected_building_id) else UIIntegrationAPI.get_building_details(_bound_root, selected_building_id, upgrade_mode)
	else:
		for row: Dictionary in buildings_vm:
			if str(row.get("building_id", "")) == selected_building_id:
				b = row
				break
	if b.is_empty():
		selected_building_id = ""
		return

	var shade := ColorRect.new()
	shade.name = "CardBackdrop"
	_put(p, shade, -2000, -2000, 4720, 5280)
	shade.color = Color("180e0a55")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_card_backdrop = shade
	_card_dismiss_hit = _hit(p, -2000, -2000, 4720, 5280, close_facility_card, true)

	var card := PanelContainer.new()
	card.name = "FacilityCardRoot"
	card.size = Vector2(680, 0)
	card.add_theme_stylebox_override("panel", _make_box_style("panel", 22))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	p.add_child(card)
	_facility_card_root = card
	card.minimum_size_changed.connect(_layout_facility_card, CONNECT_DEFERRED)

	var mc := MarginContainer.new()
	mc.add_theme_constant_override("margin_left", 20)
	mc.add_theme_constant_override("margin_right", 20)
	mc.add_theme_constant_override("margin_top", 18)
	mc.add_theme_constant_override("margin_bottom", 16)
	card.add_child(mc)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	mc.add_child(vb)

	var bid: String = str(b.get("building_id", selected_building_id))
	var lvl: int = int(b.get("level", 1))
	var st_str: String = str(b.get("state", "ACTIVE"))
	var ips_s: String = str(b.get("income_per_sec_str", "0/s"))
	var cap: int = int(b.get("capacity", 1))

	# Header: Thumb + Info + Dedicated Close Button
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 14)
	vb.add_child(hdr)

	var thumb_pc: PanelContainer = _make_panel_container("cream", 16, 6, 6)
	thumb_pc.custom_minimum_size = Vector2(96, 96)
	thumb_pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	thumb_pc.get_node("Margin").add_child(_make_facility_thumb(bid, 82.0))
	hdr.add_child(thumb_pc)

	var hinfo := VBoxContainer.new()
	hinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hinfo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hinfo.add_theme_constant_override("separation", 4)
	hdr.add_child(hinfo)
	hinfo.add_child(_make_flow_label("%s  •  Cấp %d" % [str(b.get("display_name", bid)), lvl], 20, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", false))
	hinfo.add_child(_make_flow_label("Thu nhập: +%s   •   Sức chứa: %d" % [ips_s, cap], 15, HORIZONTAL_ALIGNMENT_LEFT, "386c2a", false))
	hinfo.add_child(_make_flow_label(str(b.get("description", "")), 14, HORIZONTAL_ALIGNMENT_LEFT, "6e472b", true))

	var cbtn: Button = _make_styled_button("×", "rose", close_facility_card, true, 24, Vector2(54, 54), true)
	cbtn.name = "CardCloseButton"
	cbtn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	hdr.add_child(cbtn)

	# Quantity selector x1 | x10 | x100 | MAX
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 10)
	vb.add_child(mrow)
	for m_str: String in ["x1", "x10", "x100", "MAX"]:
		var mb: Button = _make_styled_button("Tối đa" if m_str == "MAX" else m_str, "green" if upgrade_mode == m_str else "cream", set_upgrade_mode.bind(m_str), true, 16, Vector2(0, 44))
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mrow.add_child(mb)

	# Action button
	var prev: Dictionary = b.get("bulk_preview", {}) as Dictionary
	if st_str == "AVAILABLE":
		var c_str: String = str(b.get("construction_cost_str", fmt_num(int(b.get("construction_cost", 0)))))
		var c_reason: String = str(b.get("construct_reason", ""))
		if not c_reason.is_empty():
			vb.add_child(_make_flow_label(c_reason, 14, HORIZONTAL_ALIGNMENT_LEFT, "a04a2b", true))
		if bool(b.get("missing_zone", false)):
			var z_card_btn: Button = _make_styled_button("Tới trang Mở khu vực", "cream", func() -> void: close_facility_card(); show_page(9), true, 15, Vector2(0, 44))
			z_card_btn.name = "CardGotoZoneBtn"
			vb.add_child(z_card_btn)
		vb.add_child(_make_styled_button("Mở công trình ngay • %s xu" % c_str, "gold", dispatch_action.bind("building_construct", bid), bool(b.get("can_construct", false)), 19, Vector2(0, 68)))
	elif st_str == "LOCKED":
		vb.add_child(_make_styled_button("Mở khóa công trình", "gold", dispatch_action.bind("building_unlock", bid), true, 19, Vector2(0, 68)))
	else:
		var cnt: int = int(prev.get("count", 1))
		var cost_s: String = str(prev.get("cost_str", b.get("upgrade_cost_str", "0")))
		var next_ips: String = str(prev.get("next_ips_str", ips_s))
		var btn_txt: String = "Nâng +%d cấp (%s xu)  →  +%s" % [cnt, cost_s, next_ips] if cnt > 0 else "Chưa đủ xu (%s)" % cost_s
		var card_up_btn: Button = _make_styled_button(btn_txt, "green", _on_upgrade_button_pressed.bind("building_upgrade_bulk", bid, upgrade_mode), bool(prev.get("can_afford", false)) and cnt > 0, 18, Vector2(0, 68))
		card_up_btn.name = "FacilityCardUpgradeButton"
		vb.add_child(card_up_btn)
		_register_hold_upgrade_button(card_up_btn, "building_upgrade_bulk", bid, upgrade_mode, upgrade_mode, false)

	if not _toast_text.is_empty():
		vb.add_child(_make_flow_label(_toast_text, 15, HORIZONTAL_ALIGNMENT_CENTER, "386c2a" if _toast_ok else "a03a28", false))


func _set_build_subtab(idx: int) -> void:
	cancel_hold_upgrade(true)
	if page == 1 and build_subtab != idx:
		_save_current_scroll()
		_active_scroll = null
	build_subtab = clampi(idx, 0, 1)
	if build_subtab == 1 and _bound_root != null:
		var tut: Node = _bound_root.get_node_or_null("TutorialManager")
		if tut != null and tut.has_method("notify_event"):
			tut.call("notify_event", "decor_tab_opened")
	if page == 9:
		show_page(1)
	else:
		render(false)


func _get_decor_manager() -> Node:
	var p: Node = get_parent()
	if p != null:
		return p.get_node_or_null("DecorManager")
	return null


func _render_page_1_decor_subtab(body: VBoxContainer) -> void:
	var sc: ScrollContainer = _make_scroll_in(body)
	var list: VBoxContainer = _make_scroll_list(sc, 10)

	var items: Array[Dictionary] = resort_catalog.get_all_decor_items()
	if items.is_empty():
		list.add_child(_make_flow_label("Chưa có dữ liệu trang trí", 20, HORIZONTAL_ALIGNMENT_CENTER, "5c3a22", false))
		return

	var dm: Node = _get_decor_manager()
	for item: Dictionary in items:
		var did: String = str(item.get("id", ""))
		var card: PanelContainer = _make_panel_container("paper", 16, 12, 10)
		list.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.get_node("Margin").add_child(row)

		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(76, 76)
		tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture = _load_tex(str(item.get("texture_path", "")))
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(tr)

		var placed_cnt: int = int(dm.call("get_placed_count_for_id", did)) if (dm != null and dm.has_method("get_placed_count_for_id")) else 0
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info.add_theme_constant_override("separation", 4)
		row.add_child(info)
		info.add_child(_make_flow_label(str(item.get("display_name", did)), 17, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", false))
		var tag: String = "Gắn móc mái" if bool(item.get("attach_hook", false)) else ("Không chặn đường" if not bool(item.get("blocks_nav", true)) else "Đặt trên đất")
		info.add_child(_make_flow_label("%s • Đã đặt: %d" % [tag, placed_cnt], 14, HORIZONTAL_ALIGNMENT_LEFT, "6e472b", false))

		var bcol := VBoxContainer.new()
		bcol.add_theme_constant_override("separation", 6)
		bcol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bcol)
		bcol.add_child(_make_styled_button("Đặt", "green", dispatch_action.bind("decor_preview", did), true, 16, Vector2(142, 42)))
		if placed_cnt > 0:
			bcol.add_child(_make_styled_button("Thu hồi", "gold", dispatch_action.bind("decor_recall", did), true, 15, Vector2(142, 38)))

	_restore_scroll(sc)
	_sync_shop_cooldown_timer()


func _render_page_2_staff(body: VBoxContainer) -> void:
	# D5.5.2 Mastery collection progress header (0..42 ranks, no extra rewards/achievements)
	var earned_r: int = int(staff_mastery_overview.get("earned", 0))
	var total_r: int = int(staff_mastery_overview.get("total", 42))
	var hdr_pc: PanelContainer = _make_panel_container("cream", 14, 12, 6)
	hdr_pc.name = "MasteryCollectionHeader"
	hdr_pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(hdr_pc)
	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 8)
	hdr_pc.get_node("Margin").add_child(hdr_row)
	hdr_row.add_child(_make_mastery_art_rect("rank_06_sun", 28.0))
	var hdr_lbl: Label = _make_flow_label("Sổ tay nghề: %d / %d bậc" % [earned_r, total_r], 15, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", false)
	hdr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_child(hdr_lbl)

	var sc: ScrollContainer = _make_scroll_in(body)
	var list: VBoxContainer = _make_scroll_list(sc, 10)

	if staff_vm.is_empty():
		list.add_child(_make_flow_label("Chưa có dữ liệu nhân viên", 20, HORIZONTAL_ALIGNMENT_CENTER, "5c3a22", false))
		return

	var sm_mgr: Node = _bound_root.get_node_or_null("StaffManager") if _bound_root != null else null
	var page2_refs: Dictionary = {}
	_live_refs["page2_staff"] = page2_refs
	for s: Dictionary in staff_vm:
		var sid: String = str(s.get("staff_id", ""))
		var lvl: int = int(s.get("level", 1))
		var m_rank: int = int(s.get("mastery_rank", 0))
		var m_req: int = int(s.get("mastery_required_level", 20))
		var m_unlocked: bool = bool(s.get("mastery_unlocked", false))
		var m_cfg_ok: bool = bool(s.get("mastery_config_valid", false))
		var m_role_lbl: String = str(s.get("mastery_role_label", ""))
		var m_role_ico: String = str(s.get("mastery_role_icon", ""))
		var m_rank_lbl: String = str(s.get("mastery_rank_label", "Chưa đào tạo"))
		var m_rank_ico: String = str(s.get("mastery_rank_icon", ""))
		var m_bonus_pct: float = float(s.get("mastery_bonus_pct", 0.0))

		var card: PanelContainer = _make_panel_container("paper", 16, 12, 10)
		card.name = "StaffCard_" + sid
		list.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.get_node("Margin").add_child(row)

		# Portrait (clean, never overlapped by badge!)
		var av: PanelContainer = _make_panel_container("cream", 14, 4, 4)
		av.custom_minimum_size = Vector2(82, 82)
		av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		av.get_node("Margin").add_child(_make_icon_rect(str(STAFF_ICONS.get(sid, "friends")), 72.0))
		row.add_child(av)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info.add_theme_constant_override("separation", 4)
		row.add_child(info)

		# Name + Profession badge (50px, beside name, never overlapping portrait)
		var name_row := HBoxContainer.new()
		name_row.add_theme_constant_override("separation", 8)
		info.add_child(name_row)
		if not m_role_ico.is_empty():
			var role_tr: TextureRect = _make_mastery_art_rect(m_role_ico, 48.0)
			role_tr.name = "StaffRoleBadge_" + sid
			name_row.add_child(role_tr)
		var name_vb := VBoxContainer.new()
		name_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_vb.add_theme_constant_override("separation", 2)
		name_row.add_child(name_vb)
		name_vb.add_child(_make_flow_label("%s (Cấp %d)" % [str(s.get("display_name", sid)), lvl], 17, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", true))
		var assigned_b: String = str(s.get("assigned_building", ""))
		var is_mill_staff: bool = (assigned_b == "watermill" or sid == "staff_otter_mill")
		var role_sub: String = ("Nghề: %s · Cấp nước suối khoáng" % m_role_lbl) if (is_mill_staff and not m_role_lbl.is_empty()) else (("Nghề: %s" % m_role_lbl) if not m_role_lbl.is_empty() else "Nhân viên khu nghỉ dưỡng")
		name_vb.add_child(_make_flow_label(role_sub, 13, HORIZONTAL_ALIGNMENT_LEFT, "6e472b", true))

		if is_mill_staff:
			var stat_lbl: Label = _make_flow_label("Cối nước không sinh doanh thu", 13, HORIZONTAL_ALIGNMENT_LEFT, "7a5538", true)
			stat_lbl.name = "StaffStats_" + sid
			info.add_child(stat_lbl)
		else:
			var rev_pct_f: float = float(s.get("revenue_bonus", 0.0)) * 100.0
			var rev_str: String = ("%.1f" % rev_pct_f).rstrip("0").rstrip(".")
			var stat_lbl: Label = _make_flow_label("Xu +%s%% • Phục vụ %d/100" % [rev_str, roundi(float(s.get("service_score", 0)) * 100)], 13, HORIZONTAL_ALIGNMENT_LEFT, "386c2a", false)
			stat_lbl.name = "StaffStats_" + sid
			info.add_child(stat_lbl)

		# Mastery rank status row
		var m_row := HBoxContainer.new()
		m_row.add_theme_constant_override("separation", 8)
		info.add_child(m_row)
		if m_unlocked:
			if m_rank > 0 and not m_rank_ico.is_empty():
				var med_tr: TextureRect = _make_mastery_art_rect(m_rank_ico, 56.0)
				med_tr.name = "StaffRankMedal_" + sid
				m_row.add_child(med_tr)
				var b_str: String = ("%.0f" % m_bonus_pct) if is_equal_approx(m_bonus_pct, roundf(m_bonus_pct)) else ("%.1f" % m_bonus_pct)
				m_row.add_child(_make_flow_label("Bậc %d · %s (+%s%% xu dịch vụ)" % [m_rank, m_rank_lbl, b_str], 13, HORIZONTAL_ALIGNMENT_LEFT, "2c6e3b", true))
			else:
				m_row.add_child(_make_flow_label("Tay nghề: Chưa đào tạo", 13, HORIZONTAL_ALIGNMENT_LEFT, "8a5a32", true))
		else:
			m_row.add_child(_make_mastery_art_rect("ui_keys", 22.0))
			m_row.add_child(_make_flow_label("Mở tay nghề ở cấp %d" % m_req, 13, HORIZONTAL_ALIGNMENT_LEFT, "8a5a32", true))

		# Right action button: before Lv20 -> normal Heart upgrade; at Lv20 -> "Tay nghề" detail modal
		var upg_cost: int = int(s.get("upgrade_cost", 0))
		if m_unlocked:
			var m_btn: Button = _make_styled_button("Tay nghề", "gold", dispatch_action.bind("staff_open_mastery", sid), m_cfg_ok, 15, Vector2(138, 68))
			m_btn.name = "StaffMasteryBtn_" + sid
			m_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(m_btn)
			page2_refs[sid] = {"btn": m_btn, "mode": "mastery", "lvl": lvl, "rank": m_rank}
		else:
			var can_up: bool = sm_mgr != null and bool(sm_mgr.call("can_upgrade_staff", sid))
			var b_txt: String = "Tối đa" if upg_cost <= 0 else ("Nâng\n%s tim" % fmt_num(upg_cost))
			var sb: Button = _make_styled_button(b_txt, "green", _on_upgrade_button_pressed.bind("staff_upgrade", sid), can_up, 15, Vector2(138, 68))
			sb.name = "StaffUpgradeBtn_" + sid
			sb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(sb)
			_register_hold_upgrade_button(sb, "staff_upgrade", sid, "x1", null, true)
			page2_refs[sid] = {"btn": sb, "mode": "upgrade", "lvl": lvl, "rank": m_rank}

	_restore_scroll(sc)
	_sync_shop_cooldown_timer()


func _layout_vip_arrival(center_x: float) -> void:
	_vip_arrival.position = Vector2(center_x + 28, EDGE_PAD_TOP + TOP_HUD_HEIGHT + 104)
	_vip_arrival.visible = not is_popup_open() and not _last_rendered_tut_vis
	_vip_arrival.get_node("Expiry").paused = not _vip_arrival.visible


func show_vip_arrival(entry: Dictionary, gid: String) -> void:
	if demo or not is_instance_valid(canvas):
		return
	dismiss_vip_arrival()
	_vip_arrival = _make_panel_container("cream", 18, 12, 8)
	_vip_arrival.name = "VIPArrival"
	_vip_arrival.mouse_filter = Control.MOUSE_FILTER_STOP
	_vip_arrival.size = Vector2(554, 88)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_vip_arrival.get_node("Margin").add_child(row)
	row.add_child(_vip_art(entry.portrait, 66))
	var label := _make_flow_label(entry.name + " vừa ghé thăm Yumori!", 20, HORIZONTAL_ALIGNMENT_LEFT, "5c3a22", true)
	label.size.x = 280
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var find := _make_styled_button("Tìm khách", "green", _find_vip.bind(gid, false), true, 19, Vector2(136, 54))
	find.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(find)
	canvas.add_child(_vip_arrival)
	var timer := Timer.new()
	timer.name = "Expiry"
	timer.one_shot = true
	timer.timeout.connect(dismiss_vip_arrival)
	_vip_arrival.add_child(timer)
	timer.start(6.0)
	_layout_vip_arrival((canvas.size.x - BASE_W) * 0.5)


func dismiss_vip_arrival() -> void:
	if is_instance_valid(_vip_arrival):
		_vip_arrival.get_node("Expiry").stop()
		_vip_arrival.hide()
		_vip_arrival.queue_free()
		_vip_arrival = null


func _find_vip(gid: String, from_book: bool) -> void:
	if from_book:
		if page != 3:
			return
		show_page(-1)
	elif is_popup_open():
		return
	dismiss_vip_arrival()
	var world := get_parent()
	if not world.has_method("focus_vip") or not world.call("focus_vip", gid):
		_vip_thanks("Khách đã rời khu nghỉ dưỡng rồi.")


func _vip_thanks(message: String) -> void:
	_medal_toasts.append({"thanks": message})
	if _medal_toasts.size() == 1:
		_show_next_medal()


func open_vip_card(id: String) -> void:
	_vip_detail_scroll = 0
	_vip_detail = id
	show_page(3)


func _select_collection_tab(is_vip: bool) -> void:
	_save_current_scroll()
	_active_scroll = null
	_vip_tab = is_vip
	_toast_text = ""
	_hud_structure_dirty = true
	refresh(_bound_root)


func _vip_art(path: String, side: float, met: bool = true) -> TextureRect:
	var art := TextureRect.new()
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.custom_minimum_size = Vector2(side, side)
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.texture = load(path)
	if not met:
		art.modulate = Color("00000058")
	return art


func _claim_vip(id: String) -> void:
	var vip = _bound_root.get_node("GameManager").vip
	var gift: Dictionary = vip.state.pending.get(id, {}).duplicate(true)
	var error: String = vip.claim(id)
	if error.is_empty():
		_vip_claimed_rows[gift.vip] = int(_vip_claimed_rows.get(gift.vip, 0)) + 1
		var items: Array = gift.tickets
		for ticket in items:
			ticket.icon_id = _bound_root.get_node("ShopManager").get_ticket_def(ticket.ticket_id).get("icon_id", ticket.ticket_id)
		items.append({"kind": "gems", "amount": gift.gems})
		if not gift.coins.is_empty():
			items.append({"kind": "coins", "amount_bn": BigNumber.from_dict(gift.coins)})
		_toast_text = ""
		_fx.play(items)
		_reward_sound()
	else:
		_show_toast(error, false)
	schedule_refresh(true)


func _postcard_texture(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path, "Texture2D"):
		return null
	return load(path) as Texture2D


func _postcard_art(texture: Texture2D) -> TextureRect:
	var art := TextureRect.new()
	art.name = "VIPPostcard"
	art.texture = texture
	art.expand_mode = TextureRect.EXPAND_FIT_HEIGHT_PROPORTIONAL
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return art


func _show_vip_album(open: bool) -> void:
	# Keep the originating page in place, including its own scroll and VIP tab.
	_save_current_scroll()
	_active_scroll = null
	_vip_album_open = open
	_vip_album_scroll = 0
	_vip_album_hint = ""
	_toast_text = ""
	# Let the releasing touch finish propagating before replacing the scroll contents.
	schedule_refresh(true)


func _album_guide(message: String) -> void:
	_vip_album_hint = message
	if _live_refs.has("album_hint"):
		_live_refs.album_hint.text = message


func _album_tile(parent: Container, tile: Dictionary, cover: String) -> void:
	var unlocked := tile.has("postcard")
	var selected: bool = unlocked and tile.id == cover
	var frame := _make_panel_container("green" if selected else "cream", 16, 10, 10)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(frame)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	frame.get_node("Margin").add_child(content)
	var caption: String = tile.name
	var action: Callable
	if unlocked:
		var texture := _postcard_texture(tile.postcard)
		if texture != null:
			content.add_child(_postcard_art(texture))
		else:
			var missing := _make_flow_label("Ảnh tạm thời không có", 17, HORIZONTAL_ALIGNMENT_CENTER)
			missing.custom_minimum_size.y = 160
			content.add_child(missing)
		if selected:
			caption += "  ·  Ảnh bìa"
		action = _open_vip_memory.bind(tile.id)
	else:
		var center := CenterContainer.new()
		center.custom_minimum_size.y = 166
		center.size_flags_vertical = Control.SIZE_EXPAND_FILL
		content.add_child(center)
		if tile.met:
			center.add_child(_make_attendance_art_rect("lock", 56))
			if tile.has("progress"):
				caption += "  ·  " + tile.progress
			action = _album_guide.bind("Hoàn thành yêu cầu của %s để mở bưu thiếp." % tile.name)
		else:
			var unknown := _make_flow_label("?", 48, HORIZONTAL_ALIGNMENT_CENTER, "865114")
			unknown.custom_minimum_size.x = 64
			center.add_child(unknown)
			action = _album_guide.bind("Hãy gặp vị khách này trước nhé!")
	content.add_child(_make_flow_label(caption, 18, HORIZONTAL_ALIGNMENT_CENTER, "503429", true))
	var tap := Button.new()
	tap.flat = true
	tap.mouse_filter = Control.MOUSE_FILTER_PASS
	tap.pressed.connect(action)
	frame.add_child(tap)


func _render_vip_album(body: VBoxContainer, vm: Dictionary) -> void:
	_live_refs.modal_title.text = "Bưu thiếp"
	_live_refs.album_content = [vm.tiles, vm.bonus, vm.cover]
	var count := "%d/%d" % [vm.postcards, vm.tiles.size()]
	var hint := _make_flow_label(_vip_album_hint if not _vip_album_hint.is_empty() else "Chạm bưu thiếp để đọc thư.", 18, HORIZONTAL_ALIGNMENT_CENTER, "4a2b18", true)
	_live_refs.album_hint = hint
	var row := HBoxContainer.new()
	body.add_child(row)
	var total := _make_flow_label(count, 21, HORIZONTAL_ALIGNMENT_CENTER, "386c2a")
	total.custom_minimum_size.x = 80
	row.add_child(total)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(hint)
	var balance := Control.new()
	balance.custom_minimum_size.x = total.custom_minimum_size.x
	row.add_child(balance)
	var sc := _make_scroll_in(body)
	var stack := _make_scroll_list(sc, 14)
	stack.get_parent().add_theme_constant_override("margin_right", 0)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	stack.add_child(grid)
	for tile: Dictionary in vm.tiles:
		_album_tile(grid, tile, vm.cover)
	if not vm.bonus.is_empty():
		_album_tile(stack, {"id": vm.bonus.id, "name": vm.bonus.name, "postcard": vm.bonus.memory.postcard}, vm.cover)
	else:
		var locked := _make_panel_container("cream", 16, 14, 20)
		stack.add_child(locked)
		var message := "Sưu tập đủ 6 bưu thiếp để mở ảnh chung" if vm.postcards < vm.tiles.size() else "Ảnh chung chưa sẵn sàng"
		locked.get_node("Margin").add_child(_make_flow_label(message + "  ·  " + count, 19, HORIZONTAL_ALIGNMENT_CENTER, "865114", true))
	_restore_postcard_scroll(sc.get_instance_id(), _vip_album_scroll)


func _restore_postcard_scroll(scroll_id: int, offset: int) -> void:
	if offset == 0:
		_scroll_restore_pending = false
		return
	# Proportional textures acquire their heights after the containers assign widths.
	# Restoring during the first sort can clamp the offset to a shorter, partial grid.
	_scroll_restore_pending = true
	await get_tree().process_frame
	if is_instance_valid(_active_scroll) and _active_scroll.get_instance_id() == scroll_id:
		_apply_restored_scroll(_active_scroll, offset)
	elif not _vip_album_open and _vip_memory.is_empty():
		_scroll_restore_pending = false


func _choose_postcard(id: String) -> void:
	if _vip_memory.is_empty() or Time.get_ticks_msec() < _cover_ready_ms:
		return
	_cover_ready_ms = Time.get_ticks_msec() + 350
	var error := UIIntegrationAPI.set_featured_postcard(_bound_root, id)
	if not error.is_empty():
		_toast_text = error
		_toast_ok = false
		schedule_refresh(true)
	else:
		_toast_text = ""


func _open_vip_memory(id: String) -> void:
	_save_current_scroll()
	_active_scroll = null
	_vip_memory = id
	_vip_memory_scroll = 0
	_vip_album_hint = ""
	_cover_ready_ms = 0
	_toast_text = ""
	schedule_refresh(true)


func _render_vip_memory(body: VBoxContainer, card: Dictionary) -> void:
	_live_refs.modal_title.text = "Bưu thiếp chung" if card.memory.has("signature") else "Kỷ niệm · " + card.name
	var sc := _make_scroll_in(body)
	var stack := _make_scroll_list(sc, 14)
	var memory: Dictionary = card.memory
	if memory.has("label"):
		stack.add_child(_make_flow_label("%s  ·  Đã phục vụ %d lần" % [memory.label, card.served], 20, HORIZONTAL_ALIGNMENT_CENTER, "386c2a"))
	if memory.has("note"):
		var note := _make_panel_container("cream", 18, 18, 14)
		stack.add_child(note)
		note.get_node("Margin").add_child(_make_flow_label("“%s”" % memory.note, 20, HORIZONTAL_ALIGNMENT_CENTER, "865114", true))
	if memory.has("postcard"):
		var paper := _make_panel_container("paper", 18, 16, 18)
		stack.add_child(paper)
		var letter := VBoxContainer.new()
		letter.add_theme_constant_override("separation", 14)
		paper.get_node("Margin").add_child(letter)
		var texture := _postcard_texture(memory.postcard)
		if texture != null:
			letter.add_child(_postcard_art(texture))
		else:
			letter.add_child(_make_flow_label("Ảnh tạm thời không có. Bạn vẫn có thể đọc thư.", 18, HORIZONTAL_ALIGNMENT_CENTER, "90412d", true))
		letter.add_child(_make_flow_label(memory.title, 25, HORIZONTAL_ALIGNMENT_CENTER, "90412d", true))
		letter.add_child(_make_flow_label(memory.letter, 21, HORIZONTAL_ALIGNMENT_LEFT, "503429", true))
		if memory.has("ps"):
			letter.add_child(_make_flow_label("Tái bút · " + memory.ps, 20, HORIZONTAL_ALIGNMENT_LEFT, "865114", true))
		if memory.has("signature"):
			letter.add_child(_make_flow_label(memory.signature, 20, HORIZONTAL_ALIGNMENT_RIGHT, "865114", true))
		var selected: bool = collection_vm.vip.cover == card.id
		var title := "Gỡ ảnh bìa" if selected else "Đặt làm ảnh bìa"
		letter.add_child(_make_styled_button(title, "cream" if selected else "green",
			_choose_postcard.bind("" if selected else card.id), selected or texture != null, 19, Vector2(0, 56)))
	for goal: Dictionary in memory.get("goals", []):
		var line := "%s · Còn %d lần để mở %s" % [goal.label, goal.remaining, goal.content]
		stack.add_child(_make_flow_label(line, 19, HORIZONTAL_ALIGNMENT_CENTER, "64432c", true))
	_restore_postcard_scroll(sc.get_instance_id(), _vip_memory_scroll)


func _render_vip(body: VBoxContainer, vm: Dictionary) -> void:
	var detail := not _vip_detail.is_empty()
	if not detail:
		var summary := HBoxContainer.new()
		body.add_child(summary)
		var served := _make_flow_label("Đã phục vụ %d / %d khách quý" % [vm.served, vm.cards.size()], 19, HORIZONTAL_ALIGNMENT_CENTER)
		served.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		summary.add_child(served)
		var album := _make_styled_button("Album · %d/%d" % [vm.postcards, vm.tiles.size()], "green",
			_show_vip_album.bind(true), true, 19, Vector2(0, 54))
		album.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		summary.add_child(album)
	var sc := _make_scroll_in(body)
	var stack := _make_scroll_list(sc, 12)
	for card: Dictionary in vm.cards:
		if detail and card.id != _vip_detail:
			continue
		var frame := _make_panel_container("cream", 18, 14, 12)
		frame.name = card.id
		stack.add_child(frame)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		frame.get_node("Margin").add_child(row)
		var portrait := _vip_art(card.portrait, 150 if detail else 106, card.met)
		var side := VBoxContainer.new()
		side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(side)
		side.add_child(portrait)
		if not card.memory.is_empty():
			side.add_child(_make_styled_button("Kỷ niệm", "cream", _open_vip_memory.bind(card.id), true, 17, Vector2(110, 50)))
		if card.get("greeted", false):
			var variant := GuestAnimationManifest.get_vip_variant(card.id, card.species_id)
			if not variant.is_empty():
				portrait.texture = variant.frames.get_frame_texture("happy", 2)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info.add_theme_constant_override("separation", 6)
		row.add_child(info)
		var title := HBoxContainer.new()
		info.add_child(title)
		var name_label := _make_flow_label(card.name if card.met else "???", 23)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.add_child(name_label)
		if card.met and card.served > 0:
			title.add_child(_vip_art(card.charm, 34))
			var stamp := _make_flow_label("Đã phục vụ ×%d" % card.served, 16, HORIZONTAL_ALIGNMENT_RIGHT, "386c2a")
			stamp.custom_minimum_size.x = 150
			title.add_child(stamp)
		if not card.memory.is_empty():
			var progress: String = card.memory.label
			if not card.memory.goals.is_empty():
				var goal: Dictionary = card.memory.goals.front()
				progress += "  ·  Còn %d lần đến %s" % [goal.remaining, goal.label]
			info.add_child(_make_flow_label(progress, 17, HORIZONTAL_ALIGNMENT_LEFT, "90412d", true))
		if not card.get("live_guest", "").is_empty():
			var presence := "Đang ghé thăm"
			if not card.status.is_empty():
				presence += " · " + card.status
			info.add_child(_make_flow_label(presence, 17, HORIZONTAL_ALIGNMENT_LEFT, "386c2a", true))
			if card.greeted:
				info.add_child(_make_flow_label("“%s”" % card.greeting, 19, HORIZONTAL_ALIGNMENT_LEFT, "90412d", true))
			var actions := HBoxContainer.new()
			actions.add_theme_constant_override("separation", 8)
			info.add_child(actions)
			var find := _make_styled_button("Tìm khách", "green", _find_vip.bind(card.live_guest, true), true, 18, Vector2(0, 52))
			find.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			actions.add_child(find)
			var vip: RefCounted = _bound_root.get_node("GameManager").vip
			var greet := _make_styled_button("Đã chào" if card.greeted else "Chào hỏi", "cream", vip.greet.bind(card.live_guest), not card.greeted, 18, Vector2(0, 52))
			greet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			actions.add_child(greet)
		var message: String = card.request if card.met else "Chưa gặp"
		info.add_child(_make_flow_label(message, 18, HORIZONTAL_ALIGNMENT_LEFT, "64432c", true))
		if card.met:
			info.add_child(_make_flow_label(card.reward_text, 16, HORIZONTAL_ALIGNMENT_LEFT, "865114", true))
		for gift: Dictionary in card.gifts:
			var take := _make_reward_button("Nhận  ·  " + gift.label, "green", _claim_vip.bind(gift.id), true, 17, Vector2(0, 50))
			take.name = "ClaimVIP"
			info.add_child(take)
		for i in int(_vip_claimed_rows.get(card.id, 0)):
			info.add_child(_make_styled_button("Đã nhận", "cream", Callable(), false, 17, Vector2(0, 50)))
	_scroll_restore_pending = true
	call_deferred("_apply_restored_scroll", sc, _vip_detail_scroll if detail else _vip_scroll)


func _render_page_3_collection(body: VBoxContainer) -> void:
	if collection_vm.has("vip"):
		if not _vip_memory.is_empty():
			var bonus: Dictionary = collection_vm.vip.bonus
			if _vip_album_open and bonus.get("id") == _vip_memory:
				_render_vip_memory(body, bonus)
				return
			for card: Dictionary in collection_vm.vip.cards:
				if card.id == _vip_memory and not card.memory.is_empty():
					_render_vip_memory(body, card)
					return
			_vip_memory = ""
		if _vip_album_open:
			_render_vip_album(body, collection_vm.vip)
			return
		if _vip_detail.is_empty():
			var tabs := HBoxContainer.new()
			body.add_child(tabs)
			for is_vip: bool in [false, true]:
				var title := "Khách quý" if is_vip else "Các loài"
				if is_vip and data.get("has_vip_reward", false):
					title += "  •"
				var tab := _make_styled_button(title, "green" if is_vip == _vip_tab else "cream", _select_collection_tab.bind(is_vip), true, 19, Vector2(0, 52))
				tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				tabs.add_child(tab)
		if _vip_tab or not _vip_detail.is_empty():
			_render_vip(body, collection_vm.vip)
			return
	var disc: int = int(collection_vm.get("discovered", 0))
	var tot: int = int(collection_vm.get("total", 20))
	body.add_child(_make_flow_label("Đã khám phá: %d / %d loài" % [disc, tot], 18, HORIZONTAL_ALIGNMENT_CENTER, "5c3a22", false))

	var sc: ScrollContainer = _make_scroll_in(body)
	var entries: Array = collection_vm.get("entries", [])
	if entries.is_empty():
		var vb: VBoxContainer = _make_scroll_list(sc, 10)
		vb.add_child(_make_flow_label("Chưa có dữ liệu sổ khách", 20, HORIZONTAL_ALIGNMENT_CENTER, "5c3a22", false))
		return

	var mc := MarginContainer.new()
	mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mc.add_theme_constant_override("margin_right", 6)
	mc.add_theme_constant_override("margin_bottom", 12)
	sc.add_child(mc)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	mc.add_child(grid)

	for entry_v: Variant in entries:
		var a: Dictionary = entry_v as Dictionary
		var sp_id: String = str(a.get("species_id", ""))
		var found: bool = bool(a.get("discovered", false))
		var visits: int = int(a.get("total_visits", 0))
		var claimed: bool = bool(a.get("reward_claimed", false))

		var tile: PanelContainer = _make_panel_container("paper", 14, 6, 8)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(tile)

		var tvb := VBoxContainer.new()
		tvb.add_theme_constant_override("separation", 4)
		tile.get_node("Margin").add_child(tvb)

		var ico: TextureRect = _make_icon_rect(sp_id if found else "leaf", 86.0)
		ico.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tvb.add_child(ico)

		var disp: String = str(a.get("display_name", "Chưa rõ")) if found else "???"
		tvb.add_child(_make_flow_label(disp, 14, HORIZONTAL_ALIGNMENT_CENTER, "4c2c1a", false))
		tvb.add_child(_make_flow_label("%d lượt" % visits if found else "Chưa gặp", 13, HORIZONTAL_ALIGNMENT_CENTER, "7a5538", false))
		if found:
			tvb.add_child(_make_reward_button("Đã nhận" if claimed else "Nhận", "gold", dispatch_action.bind("collection_claim", sp_id), not claimed, 14, Vector2(0, 32)))

	_restore_scroll(sc)
	_sync_shop_cooldown_timer()


func _select_quest_tab(week: bool) -> void:
	_save_current_scroll()
	_active_scroll = null
	_weekly_tab = week
	_open_weekly_chest("")


func _open_weekly_chest(id: String) -> void:
	_weekly_detail = id
	_toast_text = ""
	_hud_structure_dirty = true
	refresh(_bound_root)


func _on_weekly_changed() -> void:
	var qm := _bound_root.get_node("QuestManager")
	var before: Dictionary = quests_vm.get("weekly", {})
	var rollover: bool = before.get("week_key", "") != qm.weekly.state.week_key
	if rollover:
		_weekly_detail = ""
	var changed: bool = rollover or before.get("points", 0) != qm.weekly.score()
	for chest: Dictionary in before.get("chests", []):
		if chest.claimed != qm.weekly.state.claimed.has(chest.id):
			changed = true
	schedule_refresh(page == 4 and changed)


func _weekly_art(key: String, side: float) -> TextureRect:
	var art := TextureRect.new()
	art.texture = load(quests_vm.weekly.assets[key])
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.custom_minimum_size = Vector2.ONE * side
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return art


func _tick_weekly() -> void:
	if not _live_refs.has("week_timer"):
		return
	var qm := _bound_root.get_node("QuestManager")
	qm.refresh_week()
	var deadline := int(quests_vm.weekly.ends_at)
	var left := maxi(0, deadline - int(qm.weekly_now()))
	var local := Time.get_datetime_dict_from_unix_time(deadline + 60 * int(Time.get_time_zone_from_system().bias))
	_live_refs.week_timer.text = "Còn %d ngày %02d:%02d:%02d\nĐặt lại %02d:%02d ngày %02d/%02d (giờ địa phương)" % [
		floori(left / 86400.0), floori(left / 3600.0) % 24, floori(left / 60.0) % 60, left % 60,
		local.hour, local.minute, local.day, local.month]


func _render_weekly(body: VBoxContainer, vm: Dictionary) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	body.add_child(header)
	header.add_child(_weekly_art("weekly_calendar", 62))
	var timer := _make_flow_label("", 17, HORIZONTAL_ALIGNMENT_LEFT, "573920")
	timer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(timer)
	_live_refs.week_timer = timer
	header.add_child(_weekly_art("activity_leaf", 45))
	var points := _make_flow_label("%d điểm" % vm.points, 21, HORIZONTAL_ALIGNMENT_CENTER, "356434")
	points.custom_minimum_size.x = 112
	header.add_child(points)
	_tick_weekly()
	_sync_shop_cooldown_timer()
	for chest: Dictionary in vm.chests:
		if chest.id == _weekly_detail:
			_render_weekly_detail(body, chest, vm.week_key)
			return

	var track := Control.new()
	track.custom_minimum_size.y = 150
	body.add_child(track)
	var bar := _make_a2_progress_bar(float(vm.points) / vm.limit, vm.points >= vm.limit)
	bar.name = "WeeklyBar"
	track.add_child(bar)
	bar.anchor_right = 1
	bar.offset_left = 32
	bar.offset_right = -68
	bar.offset_top = 65
	bar.offset_bottom = 79
	_label(track, "0", 0, 53, 32, 36, 18)
	for chest: Dictionary in vm.chests:
		var ratio := float(chest.threshold) / float(vm.limit)
		var slot := Control.new()
		track.add_child(slot)
		slot.anchor_left = ratio
		slot.offset_left = 32 - 100 * ratio - 62
		slot.size = Vector2(124, 150)
		var art := _weekly_chest_art(chest, 100)
		slot.add_child(art)
		art.position = Vector2(12, 0)
		art.size = Vector2(100, 100)
		if chest.available:
			_skin(slot, "rose", 92, 4, 22, 22)
		var caption := "%d điểm" % chest.threshold
		if chest.available:
			caption = "%d · Nhận" % chest.threshold
		var button := _make_styled_button(caption, "green" if chest.available else "cream", _open_weekly_chest.bind(chest.id), true, 17, Vector2(124, 46))
		slot.add_child(button)
		button.position.y = 102
		var tap := Button.new()
		tap.name = "Chest_" + chest.id
		tap.flat = true
		tap.size = Vector2(124, 102)
		tap.pressed.connect(_open_weekly_chest.bind(chest.id))
		slot.add_child(tap)

	body.add_child(_make_flow_label("Điểm và rương chưa nhận sẽ hết hạn khi sang tuần.", 17, HORIZONTAL_ALIGNMENT_CENTER, "805233"))
	var sc := _make_scroll_in(body)
	var list := _make_scroll_list(sc)
	list.name = "WeeklyRows"
	var conditions := {
		"service_completed": "Phục vụ %d lượt khách",
		"daily_completed": "Hoàn thành %d nhiệm vụ ngày",
		"stamp_claimed": "Nhận dấu vào %d ngày khác nhau",
		"building_upgraded": "Nâng cấp công trình %d lần",
	}
	for task: Dictionary in vm.tasks:
		var card := _make_panel_container("paper", 16, 14, 12)
		card.custom_minimum_size.y = 108
		list.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.get_node("Margin").add_child(row)
		var desc := VBoxContainer.new()
		desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(desc)
		desc.add_child(_make_flow_label(task.title, 20, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", true))
		desc.add_child(_make_flow_label(conditions[task.event] % task.target, 17, HORIZONTAL_ALIGNMENT_LEFT, "72502d", true))
		var progress := _make_a2_progress_bar(0, task.completed)
		desc.add_child(progress)
		var number := _make_flow_label("", 17, HORIZONTAL_ALIGNMENT_CENTER)
		number.custom_minimum_size.x = 100
		row.add_child(number)
		_live_refs[task.id] = [number, progress]
		row.add_child(_weekly_art("claimed" if task.completed else "activity_leaf", 38))
		var reward := _make_flow_label("+%d" % task.points, 19, HORIZONTAL_ALIGNMENT_CENTER, "356434")
		reward.custom_minimum_size.x = 46
		row.add_child(reward)
	_patch_weekly_rows()
	_scroll_restore_pending = true
	call_deferred("_apply_restored_scroll", sc, _weekly_scroll)


func _patch_weekly_rows() -> void:
	for task: Dictionary in quests_vm.weekly.tasks:
		if _live_refs.has(task.id):
			var refs: Array = _live_refs[task.id]
			refs[0].text = "%d / %d" % [task.progress, task.target]
			refs[1].value = 100.0 * task.progress / task.target


func _weekly_chest_art(chest: Dictionary, side: float) -> TextureRect:
	var art := _weekly_art(chest.id + ("_open" if chest.claimed else "_closed"), side)
	if chest.claimed:
		var tick := _weekly_art("claimed", side * 0.36)
		art.add_child(tick)
		tick.position.x = side * 0.68
	elif not chest.available:
		art.self_modulate = Color(0.6, 0.6, 0.6, 0.9)
	return art


func _render_weekly_detail(body: VBoxContainer, chest: Dictionary, key: String) -> void:
	var preview: Dictionary = _bound_root.get_node("QuestManager").preview_weekly_chest(chest.id)
	var panel := _make_panel_container("paper", 22, 24, 16)
	panel.name = "WeeklyDetail"
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(panel)
	var stack := VBoxContainer.new()
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 14)
	panel.get_node("Margin").add_child(stack)
	stack.add_child(_make_flow_label("%s · %d điểm" % [chest.title, chest.threshold], 24, HORIZONTAL_ALIGNMENT_CENTER))
	stack.add_child(_weekly_chest_art(chest, 156))
	var sources := {}
	for item: Dictionary in preview.items:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		stack.add_child(row)
		var icon := _make_attendance_art_rect(item.icon_id, 50)
		sources[_fx.key(item)] = icon
		row.add_child(icon)
		var label := _make_flow_label(item.label, 20, HORIZONTAL_ALIGNMENT_LEFT, "573920")
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
	var caption := "Đã nhận" if chest.claimed else ("Nhận" if chest.available else "Chưa đủ điểm")
	if not preview.valid and chest.available:
		var reason := _make_flow_label(preview.reason, 17, HORIZONTAL_ALIGNMENT_CENTER, "913c29", true)
		reason.size.x = 480
		stack.add_child(reason)
	var claim := _make_reward_button(caption, "green", _claim_weekly.bind(chest.id, key, preview.quote_sig), chest.available and preview.valid, 21, Vector2(0, 60))
	claim.name = "ClaimWeekly"
	claim.set_meta("reward_sources", sources)
	stack.add_child(claim)
	stack.add_child(_make_styled_button("Quay lại", "cream", _open_weekly_chest.bind(""), true, 19, Vector2(0, 54)))


func _claim_weekly(id: String, key: String, quote: String) -> void:
	var result: Dictionary = _bound_root.get_node("QuestManager").claim_weekly_chest(id, key, quote)
	if result.ok:
		_bound_root.get_node("AudioManager").play_ui_sfx("ui_click")
		_toast_text = ""
		_fx.play(result.items)
	else:
		_show_toast(result.reason, false)
	schedule_refresh(true)



func _render_page_4_quests(body: VBoxContainer) -> void:
	if quests_vm.has("weekly"):
		var tabs := HBoxContainer.new()
		body.add_child(tabs)
		for is_week in [false, true]:
			var tab := _make_styled_button("Tuần" if is_week else "Ngày & Tiến trình", "green" if _weekly_tab == is_week else "cream", _select_quest_tab.bind(is_week), true, 19, Vector2(0, 54))
			tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tab.name = "WeeklyTab" if is_week else "RegularTab"
			tabs.add_child(tab)
			if is_week and data.get("has_weekly_reward", false):
				_skin(tab, "rose", 14, 17, 20, 20)
		if _weekly_tab:
			_render_weekly(body, quests_vm.weekly)
			return
	var sc: ScrollContainer = _make_scroll_in(body)
	var list: VBoxContainer = _make_scroll_list(sc, 10)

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
		list.add_child(_make_flow_label("Chưa có nhiệm vụ nào", 20, HORIZONTAL_ALIGNMENT_CENTER, "5c3a22", false))
		return

	for q: Dictionary in combined:
		var qid: String = str(q.get("id", ""))
		var cat: String = str(q.get("_cat", "daily"))
		var card: PanelContainer = _make_panel_container("paper", 16, 12, 10)
		list.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.get_node("Margin").add_child(row)

		row.add_child(_make_icon_rect("quest" if cat == "daily" else "calendar", 68.0))

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info.add_theme_constant_override("separation", 4)
		row.add_child(info)
		info.add_child(_make_flow_label("[%s] %s" % [str(q["_tag"]), str(q.get("title", qid))], 16, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", true))
		var prog: int = int(q.get("progress", 0))
		var targ: int = maxi(1, int(q.get("target", 1)))
		var r_c: int = int(q.get("reward_coins", 0))
		var r_g: int = int(q.get("reward_gems", 0))
		info.add_child(_make_flow_label("%d / %d  •  +%s xu +%d đá quý" % [prog, targ, fmt_num(r_c), r_g], 14, HORIZONTAL_ALIGNMENT_LEFT, "6e472b", false))

		var done: bool = bool(q.get("completed", false))
		var claimed: bool = bool(q.get("claimed", false))
		var act_code: String = "quest_daily_claim" if cat == "daily" else "quest_prog_claim"
		var b_lbl: String = "Đã nhận" if claimed else ("Nhận" if done else "%d%%" % int(round(100.0 * float(prog) / float(targ))))
		if _failed_reward_id == qid and done and not claimed:
			b_lbl = "Thử lại"
		var b_skin: String = "green" if (done and not claimed) else "gold"
		var qb: Button = _make_reward_button(b_lbl, b_skin, dispatch_action.bind(act_code, qid), done and not claimed, 16, Vector2(138, 60))
		qb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(qb)

	_restore_scroll(sc)
	_sync_shop_cooldown_timer()


func _on_quest_progress(category: String, _id: String, _progress: int, _target: int) -> void:
	schedule_refresh(page == 4 and not _weekly_tab and category != "achievement")


func _on_quest_completed(category: String, id: String) -> void:
	schedule_refresh(true)
	if category != "achievement" or not _bound_root.get_node("GameManager").is_initialized:
		return
	for medal: Dictionary in _bound_root.get_node("QuestManager").get_achievements():
		if medal.id == id:
			_medal_toasts.append(medal)
			if _medal_toasts.size() == 1:
				_show_next_medal()
			return


func _position_notice(center_x: float) -> void:
	if _medal_banner.name == "VIPThanks":
		_medal_banner.position = Vector2(center_x + 36, EDGE_PAD_TOP + TOP_HUD_HEIGHT + 90)
	else:
		_medal_banner.position = Vector2(center_x + 60, EDGE_PAD_TOP)


func _show_next_medal() -> void:
	var medal: Dictionary = _medal_toasts.front()
	_medal_banner = _make_panel_container("cream", 18, 14, 8)
	var is_vip := medal.has("thanks")
	_medal_banner.name = "VIPThanks" if is_vip else "MedalUnlockToast"
	_medal_banner.z_index = 95
	_medal_banner.size = Vector2(540 if is_vip else 600, 84)
	_position_notice((canvas.size.x - BASE_W) * 0.5)
	_medal_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_medal_banner.get_node("Margin").mouse_filter = Control.MOUSE_FILTER_IGNORE
	_medal_banner.get_node("Margin").add_child(row)
	var message: String = medal.get("thanks", "")
	if message.is_empty():
		row.add_child(_medal_art(medal, 68))
		message = "Đã mở khóa • " + str(medal.title)
	var label := _make_flow_label(message, 19, HORIZONTAL_ALIGNMENT_CENTER, "5c3a22", true)
	label.size.x = 480
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	canvas.add_child(_medal_banner)
	var timer := Timer.new()
	timer.one_shot = true
	timer.timeout.connect(_finish_notice)
	_medal_banner.add_child(timer)
	timer.start(3.0)


func _finish_notice() -> void:
	_medal_banner.queue_free()
	_medal_banner = null
	_medal_toasts.pop_front()
	if not _medal_toasts.is_empty():
		_show_next_medal()


func _medal_art(medal: Dictionary, side: float) -> TextureRect:
	var art := TextureRect.new()
	art.name = "MedalArt"
	art.texture = load(str(medal.icon)) as Texture2D
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.custom_minimum_size = Vector2.ONE * side
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not medal.completed:
		art.self_modulate = Color(0.46, 0.46, 0.46, 0.8)
	return art


func _open_medal(id: String) -> void:
	_save_current_scroll()
	_active_scroll = null
	_scroll_positions.erase("medal_detail")
	_medal_detail_id = id
	_failed_reward_id = ""
	_toast_text = ""
	render(false)


func _render_page_5_achievements(body: VBoxContainer) -> void:
	var medals: Array = quests_vm.get("achievements", [])
	var count := 0
	var detail: Dictionary = {}
	for medal: Dictionary in medals:
		if medal.completed:
			count += 1
		if medal.id == _medal_detail_id:
			detail = medal
	_live_refs.modal_title.text = "Huy chương • %d/%d" % [count, medals.size()]
	if not detail.is_empty():
		_render_medal_detail(body, detail)
		return

	var sc := _make_scroll_in(body)
	var grid := GridContainer.new()
	grid.name = "MedalGrid"
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 14)
	_live_refs.medal_grid = grid
	_make_scroll_list(sc).add_child(grid)
	for medal: Dictionary in medals:
		var card := _make_panel_container("paper" if medal.completed else "muted", 18, 6, 12)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size.y = 222
		grid.add_child(card)
		var stack := VBoxContainer.new()
		stack.alignment = BoxContainer.ALIGNMENT_CENTER
		stack.add_theme_constant_override("separation", 8)
		card.get_node("Margin").add_child(stack)
		var art := _medal_art(medal, 116)
		stack.add_child(art)
		if medal.completed:
			var badge := Panel.new()
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.position = Vector2(93, 0)
			badge.size = Vector2(26, 26)
			badge.name = "ClaimedTick" if medal.claimed else "ClaimDot"
			badge.add_theme_stylebox_override("panel", _make_box_style("green" if medal.claimed else "rose", 13))
			art.add_child(badge)
			if medal.claimed:
				var tick := Line2D.new()
				tick.points = PackedVector2Array([Vector2(6, 13), Vector2(11, 18), Vector2(20, 7)])
				tick.default_color = Color("29511b")
				tick.width = 3.5
				badge.add_child(tick)
		var name_label := _make_flow_label(medal.title, 15, HORIZONTAL_ALIGNMENT_CENTER, "4c2c1a", true)
		name_label.size.x = 120
		name_label.custom_minimum_size.y = 68
		stack.add_child(name_label)
		var tap := Button.new()
		tap.name = medal.id
		tap.flat = true
		tap.mouse_filter = Control.MOUSE_FILTER_PASS
		tap.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tap.pressed.connect(_open_medal.bind(medal.id))
		card.add_child(tap)
	_restore_scroll(sc)


func _render_medal_detail(body: VBoxContainer, medal: Dictionary) -> void:
	var sc := _make_scroll_in(body)
	var stack := _make_scroll_list(sc, 16)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.get_parent().add_theme_constant_override("margin_right", 0)
	stack.name = "MedalDetail"
	var scene := Panel.new()
	scene.custom_minimum_size.y = 306
	scene.add_theme_stylebox_override("panel", _make_box_style("cream", 22))
	stack.add_child(scene)
	_blossoms(scene)
	var halo := Panel.new()
	var glow := StyleBoxFlat.new()
	glow.bg_color = Color("fff3bd")
	glow.border_color = Color("eab35c")
	glow.set_border_width_all(3)
	glow.set_corner_radius_all(144)
	glow.shadow_size = 12
	glow.shadow_color = Color("ffcc5944")
	halo.add_theme_stylebox_override("panel", glow)
	scene.add_child(halo)
	halo.size = Vector2.ONE * 278
	halo.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	var art := _medal_art(medal, 256)
	halo.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title := _make_flow_label(medal.title, 25, HORIZONTAL_ALIGNMENT_CENTER, "4c2c1a", true)
	stack.add_child(title)
	var goal := _make_flow_label(medal.goal, 20, HORIZONTAL_ALIGNMENT_CENTER, "6e472b", true)
	stack.add_child(goal)
	_live_refs.medal_bar = _make_a2_progress_bar(0, medal.completed)
	_live_refs.medal_bar.custom_minimum_size.y = 18
	stack.add_child(_live_refs.medal_bar)
	_live_refs.medal_value = _make_flow_label("", 19, HORIZONTAL_ALIGNMENT_CENTER)
	stack.add_child(_live_refs.medal_value)
	_patch_medal_progress()
	stack.add_child(_make_flow_label("Phần thưởng", 21, HORIZONTAL_ALIGNMENT_CENTER, "96571e"))
	var rewards := HBoxContainer.new()
	rewards.alignment = BoxContainer.ALIGNMENT_CENTER
	rewards.add_theme_constant_override("separation", 16)
	stack.add_child(rewards)
	var sources := {}
	for kind in ["coins", "gems"]:
		var amount := int(medal["reward_" + kind])
		if amount <= 0:
			continue
		var tile := _make_panel_container("paper", 16, 10, 10)
		tile.custom_minimum_size.x = 210
		rewards.add_child(tile)
		var column := VBoxContainer.new()
		tile.get_node("Margin").add_child(column)
		var icon := TextureRect.new()
		icon.texture = _live_refs["val_" + kind].get_meta("currency_icon").texture
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2.ONE * 58
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(icon)
		sources[kind] = icon
		column.add_child(_make_flow_label(fmt_num(amount) + (" xu" if kind == "coins" else " đá quý"), 20, HORIZONTAL_ALIGNMENT_CENTER))
	var caption := "Đã nhận" if medal.claimed else ("Nhận thưởng" if medal.completed else "Chưa đạt")
	if _failed_reward_id == medal.id and medal.completed and not medal.claimed:
		caption = "Chưa nhận được • Thử lại"
	var claim: Button
	if medal.claimed:
		claim = _make_styled_button("✓  Đã nhận", "cream", Callable(), false, 20)
		claim.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
		claim.add_theme_color_override("font_disabled_color", Color("83512c"))
		claim.custom_minimum_size.y = 72
	else:
		claim = _make_reward_button(caption, "green", dispatch_action.bind("achievement_claim", medal.id), medal.completed, 22, Vector2(0, 72))
		claim.set_meta("reward_sources", sources)
	claim.name = "ClaimMedal"
	stack.add_child(claim)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 14)
	stack.add_child(actions)
	if medal.completed:
		var pinned: bool = quests_vm.get("featured_achievement_id", "") == medal.id
		var feature := _make_styled_button("Bỏ ghim" if pinned else "Ghim vào hồ sơ", "gold", dispatch_action.bind("achievement_feature", "" if pinned else medal.id), true, 19, Vector2(0, 62))
		feature.name = "PinMedal"
		feature.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(feature)
	var back := _make_styled_button("Về bộ sưu tập", "cream", _open_medal.bind(""), true, 19, Vector2(0, 62))
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(back)
	_restore_scroll(sc)


func _patch_medal_progress() -> void:
	if _medal_detail_id.is_empty():
		return
	for medal: Dictionary in quests_vm.get("achievements", []):
		if medal.id == _medal_detail_id:
			_live_refs.medal_bar.value = 100.0 * float(medal.progress) / float(medal.target)
			_live_refs.medal_value.text = "%d / %d" % [medal.progress, medal.target]
			return


func _render_page_6_offline(body: VBoxContainer) -> void:
	var sc: ScrollContainer = _make_scroll_in(body)
	var vb: VBoxContainer = _make_scroll_list(sc, 16)

	var gift_ico: TextureRect = _make_icon_rect("gift", 176.0)
	gift_ico.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(gift_ico)

	var eligible: bool = bool(offline_vm.get("eligible", false))
	var claimed: bool = bool(offline_vm.get("claimed", false))
	if not eligible:
		vb.add_child(_make_flow_label("Chưa có thu nhập vắng mặt", 24, HORIZONTAL_ALIGNMENT_CENTER, "4c2c1a", false))
		vb.add_child(_make_flow_label("Khu nghỉ dưỡng vẫn tiếp tục hoạt động tối đa 8 giờ khi bạn vắng mặt.", 18, HORIZONTAL_ALIGNMENT_CENTER, "6e472b", true))
		return

	var elapsed_s: int = int(offline_vm.get("clamped_elapsed_sec", 0))
	var coins_str: String = str(offline_vm.get("estimated_coins_str", fmt_num(int(offline_vm.get("estimated_coins", 0)))))
	var ips_str: String = str(offline_vm.get("income_per_sec_str", data.get("income_per_sec_str", "0/s")))
	var card: PanelContainer = _make_panel_container("paper", 16, 18, 16)
	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 10)
	card.get_node("Margin").add_child(cvb)
	cvb.add_child(_make_flow_label("Vắng mặt: %s" % fmt_duration_vn(elapsed_s), 22, HORIZONTAL_ALIGNMENT_CENTER, "4c2c1a", false))
	cvb.add_child(_make_flow_label("Thu nhập tích lũy: +%s xu" % coins_str, 24, HORIZONTAL_ALIGNMENT_CENTER, "386c2a", false))
	cvb.add_child(_make_flow_label("Tốc độ làng: +%s (60%% khi vắng mặt)" % ips_str, 16, HORIZONTAL_ALIGNMENT_CENTER, "6e472b", true))
	vb.add_child(card)

	var claim_btn: Button = _make_reward_button("Đã nhận" if claimed else "Nhận • %s xu" % coins_str, "green", dispatch_action.bind("offline_claim", "offline"), not claimed, 21, Vector2(360, 74))
	claim_btn.name = "ClaimOffline"
	claim_btn.set_meta("reward_sources", {"coins": gift_ico})
	claim_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(claim_btn)


func _flush_pending_volume_commits() -> void:
	var had_drag: bool = not _slider_dragging.is_empty()
	_slider_dragging.clear()
	_volume_commit_gen += 1
	if not _pending_volume_commits.is_empty():
		var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
		var set_mgr: Node = root.get_node_or_null("SettingsManager") if root != null else null
		var snapshot: Dictionary = _pending_volume_commits.duplicate(true)
		_pending_volume_commits.clear()
		if set_mgr != null and set_mgr.has_method("commit_bus_volume"):
			for k: String in snapshot.keys():
				var item: Dictionary = snapshot[k] as Dictionary
				set_mgr.call("commit_bus_volume", k, float(item.get("val", 1.0)))
	if had_drag and _deferred_refresh_after_drag and page == 7:
		_deferred_refresh_after_drag = false
		schedule_refresh(_hud_structure_dirty)


func _ensure_slider_grabber_textures() -> void:
	if _slider_grabber_tex != null:
		return
	_slider_grabber_tex = _build_circle_grabber_tex(26, Color("fff8ea"), Color("6e4427"), Color(0, 0, 0, 0))
	_slider_grabber_hl_tex = _build_circle_grabber_tex(28, Color("fffdf6"), Color("4ea688"), Color(0.31, 0.65, 0.53, 0.35))
	_slider_grabber_dis_tex = _build_circle_grabber_tex(26, Color("e3d8c9"), Color("a3917e"), Color(0, 0, 0, 0))


func _build_circle_grabber_tex(size_px: int, fill_col: Color, border_col: Color, glow_col: Color) -> ImageTexture:
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var center: float = (float(size_px) - 1.0) * 0.5
	var outer_r: float = float(size_px) * 0.5 - 1.0
	var border_r: float = outer_r - (1.8 if glow_col.a > 0.01 else 0.0)
	var inner_r: float = border_r - 2.4
	for y: int in range(size_px):
		for x: int in range(size_px):
			var d: float = Vector2(float(x) - center, float(y) - center).length()
			if d <= inner_r:
				img.set_pixel(x, y, fill_col)
			elif d <= border_r:
				var aa: float = clampf((border_r - d) / 1.1, 0.0, 1.0)
				img.set_pixel(x, y, Color(border_col.r, border_col.g, border_col.b, border_col.a * aa if glow_col.a <= 0.01 else 1.0))
			elif glow_col.a > 0.01 and d <= outer_r:
				var gaa: float = clampf((outer_r - d) / 1.5, 0.0, 1.0)
				img.set_pixel(x, y, Color(glow_col.r, glow_col.g, glow_col.b, glow_col.a * gaa))
	return ImageTexture.create_from_image(img)


func _style_yumori_hslider(sl: HSlider) -> void:
	_ensure_slider_grabber_textures()
	var track := StyleBoxFlat.new()
	track.bg_color = Color("d4bfa6")
	track.border_color = Color("9e7e5c")
	track.set_border_width_all(1)
	track.set_corner_radius_all(6)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	track.content_margin_left = 14
	track.content_margin_right = 14

	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("4ea688")
	fill.set_corner_radius_all(6)
	fill.content_margin_top = 6
	fill.content_margin_bottom = 6

	var fill_hl := StyleBoxFlat.new()
	fill_hl.bg_color = Color("5cb898")
	fill_hl.set_corner_radius_all(6)
	fill_hl.content_margin_top = 6
	fill_hl.content_margin_bottom = 6

	sl.add_theme_stylebox_override("slider", track)
	sl.add_theme_stylebox_override("grabber_area", fill)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill_hl)
	sl.add_theme_icon_override("grabber", _slider_grabber_tex)
	sl.add_theme_icon_override("grabber_highlight", _slider_grabber_hl_tex)
	sl.add_theme_icon_override("grabber_disabled", _slider_grabber_dis_tex)


func _make_audio_step_btn(glyph: String, on_click: Callable) -> Button:
	var btn := Button.new()
	btn.text = glyph
	btn.custom_minimum_size = Vector2(48, 48)
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.add_theme_font_size_override("font_size", 22)
	btn.add_theme_color_override("font_color", Color("4c2c1a"))
	btn.add_theme_color_override("font_hover_color", Color("3a1f10"))
	btn.add_theme_color_override("font_pressed_color", Color("2b150a"))
	btn.add_theme_color_override("font_disabled_color", Color("a99887"))
	var st_norm := StyleBoxFlat.new()
	st_norm.bg_color = Color("efe1ca")
	st_norm.border_color = Color("9e7e5c")
	st_norm.set_border_width_all(1)
	st_norm.set_corner_radius_all(10)
	var st_hov := st_norm.duplicate() as StyleBoxFlat
	st_hov.bg_color = Color("f7ecd9")
	var st_prs := st_norm.duplicate() as StyleBoxFlat
	st_prs.bg_color = Color("dfc9aa")
	var st_dis := st_norm.duplicate() as StyleBoxFlat
	st_dis.bg_color = Color("e8dfd2")
	st_dis.border_color = Color("c9b9a6")
	btn.add_theme_stylebox_override("normal", st_norm)
	btn.add_theme_stylebox_override("hover", st_hov)
	btn.add_theme_stylebox_override("pressed", st_prs)
	btn.add_theme_stylebox_override("focus", st_hov)
	btn.add_theme_stylebox_override("disabled", st_dis)
	if on_click.is_valid():
		btn.pressed.connect(on_click)
	return btn


func _make_audio_mode_btn(label_text: String, is_active: bool, active_bg: String, on_click: Callable) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 50)
	btn.add_theme_font_size_override("font_size", 16)
	var st_norm := StyleBoxFlat.new()
	if is_active:
		st_norm.bg_color = Color(active_bg)
		st_norm.border_color = Color(active_bg).darkened(0.22)
		btn.add_theme_color_override("font_color", Color("fffdf8"))
		btn.add_theme_color_override("font_hover_color", Color("fffdf8"))
		btn.add_theme_color_override("font_pressed_color", Color("fffdf8"))
	else:
		st_norm.bg_color = Color("efe1ca")
		st_norm.border_color = Color("9e7e5c")
		btn.add_theme_color_override("font_color", Color("4c2c1a"))
		btn.add_theme_color_override("font_hover_color", Color("3a1f10"))
		btn.add_theme_color_override("font_pressed_color", Color("2b150a"))
	st_norm.set_border_width_all(2)
	st_norm.set_corner_radius_all(12)
	var st_hov := st_norm.duplicate() as StyleBoxFlat
	st_hov.bg_color = st_norm.bg_color.lightened(0.06)
	var st_prs := st_norm.duplicate() as StyleBoxFlat
	st_prs.bg_color = st_norm.bg_color.darkened(0.08)
	btn.add_theme_stylebox_override("normal", st_norm)
	btn.add_theme_stylebox_override("hover", st_hov)
	btn.add_theme_stylebox_override("pressed", st_prs)
	btn.add_theme_stylebox_override("focus", st_hov)
	if on_click.is_valid():
		btn.pressed.connect(on_click)
	return btn


func _make_soft_divider() -> ColorRect:
	var sep := ColorRect.new()
	sep.color = Color(0.62, 0.48, 0.35, 0.25)
	sep.custom_minimum_size = Vector2(0, 1)
	sep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return sep


func _render_page_7_settings(body: VBoxContainer) -> void:
	var sc: ScrollContainer = _make_scroll_in(body)
	var list: VBoxContainer = _make_scroll_list(sc, 10)

	# 1. Unified Warm Paper Audio Frame (Top Mode Buttons + 5 Fine Volume Sliders)
	var audio_card: PanelContainer = _make_panel_container("paper", 16, 16, 14)
	list.add_child(audio_card)
	var audio_vb := VBoxContainer.new()
	audio_vb.add_theme_constant_override("separation", 10)
	audio_card.get_node("Margin").add_child(audio_vb)

	var is_muted: bool = bool(settings_vm.get("muted", false))
	var is_quiet_disp: bool = bool(settings_vm.get("quiet_display_active", false))
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	audio_vb.add_child(mode_row)
	mode_row.add_child(_make_audio_mode_btn(
		"Tắt tất cả: Đang tắt" if is_muted else "Tắt tất cả",
		is_muted,
		"b85a4b",
		func() -> void: dispatch_action("setting_muted", "setting_muted")
	))
	mode_row.add_child(_make_audio_mode_btn(
		"Yên tĩnh: Bật" if is_quiet_disp else "Yên tĩnh",
		is_quiet_disp,
		"4ea688",
		func() -> void: dispatch_action("setting_quiet_mode", "setting_quiet_mode")
	))

	audio_vb.add_child(_make_soft_divider())

	var slider_specs: Array[Array] = [
		["Âm lượng tổng", "master_volume", float(settings_vm.get("master_volume", 1.0))],
		["Nhạc nền",      "music_volume",  float(settings_vm.get("music_volume", 1.0))],
		["Môi trường",    "ambience_volume", float(settings_vm.get("ambience_volume", 1.0))],
		["Hiệu ứng",      "sfx_volume",    float(settings_vm.get("sfx_volume", 1.0))],
		["Giao diện",     "ui_volume",     float(settings_vm.get("ui_volume", settings_vm.get("sfx_volume", 1.0)))],
	]
	for idx: int in range(slider_specs.size()):
		var sp: Array = slider_specs[idx]
		_add_fine_slider_row(audio_vb, str(sp[0]), str(sp[1]), float(sp[2]))
		if idx < slider_specs.size() - 1:
			audio_vb.add_child(_make_soft_divider())

	# 2. Collapsible "Âm thanh nâng cao" Section (shared declarative registry from AudioManager)
	_render_advanced_audio_section(list)

	# 3. Existing Non-Audio Settings Preserved Intact
	var q_map: Dictionary = {"HIGH": "Cao", "MEDIUM": "Trung bình", "LOW": "Thấp"}
	_add_toggle_row(list, "Chất lượng đồ họa", str(q_map.get(str(settings_vm.get("graphics_quality", "HIGH")), "Cao")), "setting_quality")
	_add_toggle_row(list, "Tốc độ khung hình", "%d khung/giây" % int(settings_vm.get("fps_limit", 60)), "setting_fps")
	var l_map: Dictionary = {"vi": "Tiếng Việt", "en": "Tiếng Anh", "ja": "Tiếng Nhật"}
	_add_toggle_row(list, "Ngôn ngữ", str(l_map.get(str(settings_vm.get("language", "vi")), "Tiếng Việt")), "setting_language")
	_add_toggle_row(list, "Rung phản hồi", "Bật" if bool(settings_vm.get("vibration_enabled", true)) else "Tắt", "setting_vibration")
	_add_toggle_row(list, "Giảm chuyển động", "Bật" if bool(settings_vm.get("reduced_motion", false)) else "Tắt", "setting_reduced_motion")

	_restore_scroll(sc)
	_sync_shop_cooldown_timer()


func _add_fine_slider_row(parent_vb: VBoxContainer, title: String, key: String, val: float) -> void:
	var row_vb := VBoxContainer.new()
	row_vb.add_theme_constant_override("separation", 4)
	parent_vb.add_child(row_vb)

	var init_pct: int = clampi(roundi(clampf(val, 0.0, 1.0) * 100.0), 0, 100)
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	row_vb.add_child(hdr)
	var name_lbl: Label = _make_flow_label(title, 16, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", false)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(name_lbl)
	var pct_lbl: Label = _make_flow_label("%d%%" % init_pct, 16, HORIZONTAL_ALIGNMENT_RIGHT, "6e4427", false)
	pct_lbl.custom_minimum_size = Vector2(64, 0)
	hdr.add_child(pct_lbl)

	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 8)
	ctrl_row.alignment = BoxContainer.ALIGNMENT_CENTER
	row_vb.add_child(ctrl_row)

	var sl := HSlider.new()
	sl.name = "Slider_" + key
	sl.min_value = 0.0
	sl.max_value = 100.0
	sl.step = 1.0
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.custom_minimum_size = Vector2(120, 48)
	sl.mouse_filter = Control.MOUSE_FILTER_STOP
	sl.scrollable = true
	sl.set_value_no_signal(float(init_pct))
	_style_yumori_hslider(sl)

	var minus_btn: Button = _make_audio_step_btn("−", Callable())
	minus_btn.name = "Minus_" + key
	var plus_btn: Button = _make_audio_step_btn("+", Callable())
	plus_btn.name = "Plus_" + key
	minus_btn.disabled = (init_pct <= 0)
	plus_btn.disabled = (init_pct >= 100)

	var apply_pct := func(target_pct: int, immediate_commit: bool, from_drag: bool) -> void:
		var clamped_pct: int = clampi(target_pct, 0, 100)
		sl.set_value_no_signal(float(clamped_pct))
		pct_lbl.text = "%d%%" % clamped_pct
		minus_btn.disabled = (clamped_pct <= 0)
		plus_btn.disabled = (clamped_pct >= 100)
		var norm_val: float = float(clamped_pct) / 100.0
		settings_vm[key] = norm_val

		var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
		var set_mgr: Node = root.get_node_or_null("SettingsManager") if root != null else null
		if set_mgr != null and set_mgr.has_method("preview_bus_volume"):
			set_mgr.call("preview_bus_volume", key, norm_val)

		_volume_commit_gen += 1
		var my_gen: int = _volume_commit_gen
		if immediate_commit:
			_pending_volume_commits.erase(key)
			if set_mgr != null and set_mgr.has_method("commit_bus_volume"):
				set_mgr.call("commit_bus_volume", key, norm_val)
		elif not from_drag:
			_pending_volume_commits[key] = {"val": norm_val, "gen": my_gen}
			if get_tree() != null:
				get_tree().create_timer(0.25).timeout.connect(func() -> void:
					var cur_entry: Variant = _pending_volume_commits.get(key, null)
					if cur_entry is Dictionary and int((cur_entry as Dictionary).get("gen", -1)) == my_gen:
						_pending_volume_commits.erase(key)
						var r2: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
						var sm2: Node = r2.get_node_or_null("SettingsManager") if r2 != null else null
						if sm2 != null and sm2.has_method("commit_bus_volume"):
							sm2.call("commit_bus_volume", key, norm_val)
				)
		else:
			_pending_volume_commits[key] = {"val": norm_val, "gen": my_gen}

	minus_btn.pressed.connect(func() -> void:
		apply_pct.call(roundi(sl.value) - 1, false, false)
	)
	plus_btn.pressed.connect(func() -> void:
		apply_pct.call(roundi(sl.value) + 1, false, false)
	)
	sl.drag_started.connect(func() -> void:
		_slider_dragging[key] = true
	)
	sl.value_changed.connect(func(new_v: float) -> void:
		apply_pct.call(roundi(new_v), false, bool(_slider_dragging.get(key, false)))
	)
	sl.drag_ended.connect(func(_changed: bool) -> void:
		_slider_dragging.erase(key)
		apply_pct.call(roundi(sl.value), true, false)
		if _slider_dragging.is_empty() and _deferred_refresh_after_drag:
			_deferred_refresh_after_drag = false
			schedule_refresh(_hud_structure_dirty)
	)

	ctrl_row.add_child(minus_btn)
	ctrl_row.add_child(sl)
	ctrl_row.add_child(plus_btn)


func _render_advanced_audio_section(list: VBoxContainer) -> void:
	var card: PanelContainer = _make_panel_container("paper", 16, 16, 12)
	list.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.get_node("Margin").add_child(vb)

	var hdr_btn := Button.new()
	hdr_btn.custom_minimum_size = Vector2(0, 48)
	hdr_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	var st_h := StyleBoxFlat.new()
	st_h.bg_color = Color("efe1ca")
	st_h.border_color = Color("b69775")
	st_h.set_border_width_all(1)
	st_h.set_corner_radius_all(10)
	st_h.content_margin_left = 14
	st_h.content_margin_right = 14
	var st_hh := st_h.duplicate() as StyleBoxFlat
	st_hh.bg_color = Color("f6ebd7")
	hdr_btn.add_theme_stylebox_override("normal", st_h)
	hdr_btn.add_theme_stylebox_override("hover", st_hh)
	hdr_btn.add_theme_stylebox_override("pressed", st_h)
	hdr_btn.add_theme_stylebox_override("focus", st_hh)
	var h_row := HBoxContainer.new()
	h_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	h_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h_row.add_theme_constant_override("separation", 8)
	var h_margin := MarginContainer.new()
	h_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	h_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h_margin.add_theme_constant_override("margin_left", 14)
	h_margin.add_theme_constant_override("margin_right", 14)
	h_margin.add_child(h_row)
	hdr_btn.add_child(h_margin)
	var h_title: Label = _make_flow_label("Âm thanh nâng cao", 17, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", false)
	h_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h_row.add_child(h_title)
	var h_state: Label = _make_flow_label("Thu gọn" if _advanced_audio_expanded else "Mở rộng", 14, HORIZONTAL_ALIGNMENT_RIGHT, "7a583b", false)
	h_state.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h_row.add_child(h_state)
	hdr_btn.pressed.connect(func() -> void:
		_save_current_scroll()
		_advanced_audio_expanded = not _advanced_audio_expanded
		render(false)
	)
	vb.add_child(hdr_btn)

	if not _advanced_audio_expanded:
		return

	var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
	var am: Node = root.get_node_or_null("AudioManager") if root != null else null
	var defs: Array = am.call("get_sound_toggle_defs") if (am != null and am.has_method("get_sound_toggle_defs")) else []
	var toggles: Dictionary = settings_vm.get("sound_toggles", {}) as Dictionary

	var cur_group: String = ""
	for raw_d in defs:
		var d: Dictionary = raw_d as Dictionary
		var grp: String = str(d.get("group", ""))
		var t_key: String = str(d.get("key", ""))
		var t_label: String = str(d.get("label", t_key))
		if grp != cur_group:
			if not cur_group.is_empty():
				vb.add_child(_make_soft_divider())
			cur_group = grp
			var g_lbl: Label = _make_flow_label(grp, 14, HORIZONTAL_ALIGNMENT_LEFT, "8a6240", false)
			vb.add_child(g_lbl)
		var is_on: bool = bool(toggles.get(t_key, true))
		_add_sound_switch_row(vb, t_label, t_key, is_on)


func _add_sound_switch_row(parent_vb: VBoxContainer, label_text: String, toggle_key: String, is_on: bool) -> void:
	var row_btn := Button.new()
	row_btn.name = "SoundToggle_" + toggle_key
	row_btn.custom_minimum_size = Vector2(0, 48)
	row_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	var st_idle := StyleBoxFlat.new()
	st_idle.bg_color = Color(0, 0, 0, 0)
	st_idle.set_corner_radius_all(8)
	var st_hov := StyleBoxFlat.new()
	st_hov.bg_color = Color(0.62, 0.48, 0.35, 0.12)
	st_hov.set_corner_radius_all(8)
	row_btn.add_theme_stylebox_override("normal", st_idle)
	row_btn.add_theme_stylebox_override("hover", st_hov)
	row_btn.add_theme_stylebox_override("pressed", st_hov)
	row_btn.add_theme_stylebox_override("focus", st_hov)

	var mg := MarginContainer.new()
	mg.set_anchors_preset(Control.PRESET_FULL_RECT)
	mg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mg.add_theme_constant_override("margin_left", 6)
	mg.add_theme_constant_override("margin_right", 6)
	row_btn.add_child(mg)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 10)
	mg.add_child(hb)

	var lbl: Label = _make_flow_label(label_text, 16, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", false)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(lbl)

	# Compact visual switch pill with clear ON/OFF text + knob side
	var pill := PanelContainer.new()
	pill.custom_minimum_size = Vector2(88, 34)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p_st := StyleBoxFlat.new()
	p_st.bg_color = Color("4ea688") if is_on else Color("c9b8a3")
	p_st.border_color = Color("3c826a") if is_on else Color("9e8870")
	p_st.set_border_width_all(1)
	p_st.set_corner_radius_all(17)
	p_st.content_margin_left = 8
	p_st.content_margin_right = 8
	p_st.content_margin_top = 3
	p_st.content_margin_bottom = 3
	pill.add_theme_stylebox_override("panel", p_st)
	hb.add_child(pill)

	var phb := HBoxContainer.new()
	phb.alignment = BoxContainer.ALIGNMENT_CENTER
	phb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phb.add_theme_constant_override("separation", 6)
	pill.add_child(phb)

	var knob := Panel.new()
	knob.custom_minimum_size = Vector2(20, 20)
	knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var k_st := StyleBoxFlat.new()
	k_st.bg_color = Color("fffaf0")
	k_st.border_color = Color("6e4427")
	k_st.set_border_width_all(1)
	k_st.set_corner_radius_all(10)
	knob.add_theme_stylebox_override("panel", k_st)

	var state_lbl: Label = _make_flow_label("Bật" if is_on else "Tắt", 13, HORIZONTAL_ALIGNMENT_CENTER, "fffdf8" if is_on else "4c2c1a", false)
	state_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	state_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if is_on:
		phb.add_child(state_lbl)
		phb.add_child(knob)
	else:
		phb.add_child(knob)
		phb.add_child(state_lbl)

	row_btn.pressed.connect(func() -> void:
		_save_current_scroll()
		dispatch_action("setting_sound_toggle", toggle_key)
	)
	parent_vb.add_child(row_btn)


func _add_toggle_row(list: VBoxContainer, title: String, btn_text: String, action: String) -> void:
	var card: PanelContainer = _make_panel_container("paper", 16, 16, 12)
	list.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.get_node("Margin").add_child(row)
	var lbl: Label = _make_flow_label(title, 18, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", false)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	row.add_child(_make_styled_button(btn_text, "gold", dispatch_action.bind(action, action), true, 16, Vector2(158, 52)))


func _light_tutorial_button(target: Control, radius: int = 15) -> void:
	var glow := Panel.new()
	glow.name = "TutorialNavHighlightRing" if radius > 50 else "TutorialButtonGlow"
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("ffe26820")
	style.border_color = Color("fff69b")
	style.set_border_width_all(4)
	style.set_corner_radius_all(radius)
	style.shadow_color = Color("ffad00ee")
	style.shadow_size = 12
	glow.add_theme_stylebox_override("panel", style)
	target.add_child(glow)
	# StyleBoxFlat shadows fill the center too. Keep them behind text and icons.
	glow.show_behind_parent = true
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.offset_left = -3.0
	glow.offset_top = -3.0
	glow.offset_right = 3.0
	glow.offset_bottom = 3.0
	if not settings_vm.get("reduced_motion", false):
		var pulse := glow.create_tween().set_loops()
		pulse.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		pulse.tween_property(glow, "modulate:a", 0.62, 0.65)
		pulse.tween_property(glow, "modulate:a", 1.0, 0.65)


func _render_guided_tutorial_banner(p: Control, nav_parent: Control = null) -> void:
	## Bear Receptionist guided first-time banner positioned inside TutorialBannerGroup (never overlaps Quick Upgrade or bottom bar!).
	var tut: Node = _bound_root.get_node_or_null("TutorialManager") if _bound_root != null else null
	if tut == null or not tut.has_method("get_step_meta"):
		return
	var meta: Dictionary = tut.call("get_step_meta") as Dictionary
	var step_idx: int = clampi(int(tutorial_vm.get("step", 0)), 0, 8)
	var hl_nav: int = int(meta.get("highlight_nav", -1))

	if hl_nav >= 0 and hl_nav < 5 and nav_parent != null:
		var hx: float = 15.0 + 139.0 * float(hl_nav)
		var focus := _put(nav_parent, Control.new(), hx - 3.0, -3.0, 141.0, 143.0)
		nav_parent.move_child(focus, 0)
		_light_tutorial_button(focus, 68)

		var arrow_pill: Control = _skin(nav_parent, "gold", hx + 36.0, -26.0, 62.0, 24.0)
		arrow_pill.name = "TutorialNavArrow"
		_label(arrow_pill, "▼", 0, -2, 62, 24, 15, false)
		if not bool(settings_vm.get("reduced_motion", false)):
			var tw_a: Tween = arrow_pill.create_tween().set_loops()
			tw_a.tween_property(arrow_pill, "position:y", -32.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tw_a.tween_property(arrow_pill, "position:y", -24.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	var card := PanelContainer.new()
	card.name = "TutorialBanner"
	card.position = Vector2(20, 0)
	card.size = Vector2(680, TUTORIAL_BANNER_HEIGHT)
	card.add_theme_stylebox_override("panel", _make_box_style("paper", 18))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	p.add_child(card)

	var mc := MarginContainer.new()
	mc.add_theme_constant_override("margin_left", 14)
	mc.add_theme_constant_override("margin_right", 14)
	mc.add_theme_constant_override("margin_top", 10)
	mc.add_theme_constant_override("margin_bottom", 10)
	card.add_child(mc)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	mc.add_child(row)

	var av: PanelContainer = _make_panel_container("cream", 18, 6, 6)
	av.custom_minimum_size = Vector2(106, 106)
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	av.get_node("Margin").add_child(_make_icon_rect("bear", 92.0))
	row.add_child(av)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 5)
	row.add_child(col)

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 10)
	col.add_child(hdr_row)
	var step_lbl: Label = _make_flow_label("Gấu Lễ Tân  •  Bước %d / 9" % (step_idx + 1), 15, HORIZONTAL_ALIGNMENT_LEFT, "6e472b", false)
	step_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_child(step_lbl)

	# Compact warm progress bar
	var prog_track := Panel.new()
	prog_track.custom_minimum_size = Vector2(110, 10)
	prog_track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prog_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prog_track.add_theme_stylebox_override("panel", _make_box_style("muted", 5))
	var prog_fill := Panel.new()
	prog_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prog_fill.add_theme_stylebox_override("panel", _make_box_style("green", 5))
	prog_fill.position = Vector2(1, 1)
	prog_fill.size = Vector2(maxf(12.0, 108.0 * float(step_idx + 1) / 9.0), 8.0)
	prog_track.add_child(prog_fill)
	hdr_row.add_child(prog_track)

	var txt_lbl: Label = _make_flow_label(str(meta.get("text", "")), 16, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", true)
	txt_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(txt_lbl)

	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_END
	brow.add_theme_constant_override("separation", 10)
	col.add_child(brow)
	var can_next: bool = bool(meta.get("can_manual_next", false))
	var can_skip_step: bool = bool(meta.get("can_skip_step", false))
	if can_next:
		var next_btn: Button = _make_styled_button("Tiếp tục", "green", dispatch_action.bind("tutorial_next", "next"), true, 15, Vector2(138, 42))
		next_btn.name = "TutorialNextButton"
		brow.add_child(next_btn)
		if hl_nav < 0:
			_light_tutorial_button(next_btn)
	elif can_skip_step:
		var skip_step_btn: Button = _make_styled_button("Qua bước này", "cream", dispatch_action.bind("tutorial_skip_step", "skip_step"), true, 14, Vector2(148, 42))
		skip_step_btn.name = "TutorialSkipStepButton"
		brow.add_child(skip_step_btn)
	var skip_all_btn: Button = _make_styled_button("Bỏ qua", "gold", dispatch_action.bind("tutorial_skip", "skip"), true, 15, Vector2(112, 42))
	skip_all_btn.name = "TutorialSkipAllButton"
	brow.add_child(skip_all_btn)


func _render_page_8_tutorial(body: VBoxContainer) -> void:
	var sc: ScrollContainer = _make_scroll_in(body)
	var vb: VBoxContainer = _make_scroll_list(sc, 16)

	var tut: Node = _bound_root.get_node_or_null("TutorialManager") if _bound_root != null else null
	var meta: Dictionary = tut.call("get_step_meta") as Dictionary if (tut != null and tut.has_method("get_step_meta")) else {}
	var step_idx: int = clampi(int(tutorial_vm.get("step", 0)), 0, 9)
	var done: bool = bool(tutorial_vm.get("completed", false))

	var bear_ico: TextureRect = _make_icon_rect("bear", 200.0)
	bear_ico.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(bear_ico)

	vb.add_child(_make_flow_label("Gấu Lễ Tân  •  Bước %d / 10" % (step_idx + 1), 19, HORIZONTAL_ALIGNMENT_CENTER, "6e472b", false))
	var card: PanelContainer = _make_panel_container("paper", 16, 18, 16)
	card.get_node("Margin").add_child(_make_flow_label(str(meta.get("text", "Chào mừng bạn đến với Yumori!")), 20, HORIZONTAL_ALIGNMENT_CENTER, "4c2c1a", true))
	vb.add_child(card)

	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_CENTER
	brow.add_theme_constant_override("separation", 16)
	vb.add_child(brow)
	if done:
		brow.add_child(_make_styled_button("Đóng", "green", show_page.bind(-1), true, 20, Vector2(260, 68)))
	else:
		brow.add_child(_make_styled_button("Tiếp tục", "green", dispatch_action.bind("tutorial_next", "next"), true, 20, Vector2(220, 68)))
		brow.add_child(_make_styled_button("Bỏ qua", "gold", dispatch_action.bind("tutorial_skip", "skip"), true, 20, Vector2(210, 68)))


func _render_page_9_zones(body: VBoxContainer) -> void:
	if _zones_from_build:
		_render_build_tabs(body, 2)
	var sc: ScrollContainer = _make_scroll_in(body)
	var list: VBoxContainer = _make_scroll_list(sc, 10)

	if zones_vm.is_empty():
		list.add_child(_make_flow_label("Chưa có dữ liệu khu vực", 20, HORIZONTAL_ALIGNMENT_CENTER, "5c3a22", false))
		return

	var z_refs: Dictionary = {}
	var z_cards: Dictionary = {}
	_live_refs["page9_zones"] = z_refs
	for z: Dictionary in zones_vm:
		var zid: String = str(z.get("zone_id", ""))
		var unlocked: bool = bool(z.get("unlocked", false))
		var can_u: bool = bool(z.get("can_unlock", false))

		var card: PanelContainer = _make_panel_container("paper", 16, 12, 10)
		card.name = "ZoneCard_" + zid
		list.add_child(card)
		z_cards[zid] = card

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.get_node("Margin").add_child(row)

		row.add_child(_make_icon_rect("map", 68.0))

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info.add_theme_constant_override("separation", 4)
		row.add_child(info)
		var z_title: String = str(z.get("display_name", "Khu vực"))
		info.add_child(_make_flow_label(z_title, 17, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", true))

		if unlocked:
			info.add_child(_make_flow_label("Đang hoạt động", 14, HORIZONTAL_ALIGNMENT_LEFT, "386c2a", false))
			var ub: Button = _make_styled_button("Đã mở", "gold", Callable(), false, 16, Vector2(142, 60))
			ub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(ub)
			z_refs[zid] = {"unlocked": true, "btn": ub}
		else:
			var cur_l: int = int(z.get("resort_level", 1))
			var req_lvl: int = maxi(1, int(z.get("unlock_resort_level", 1)))
			var cur_g: int = int(z.get("guests_served", 0))
			var req_g: int = maxi(0, int(z.get("required_guests_served", 0)))
			var cost: int = maxi(0, int(z.get("unlock_cost_coins", 0)))
			var miss_b: Array = z.get("missing_buildings", []) as Array
			var req_b_names: Array = z.get("required_building_names", []) as Array
			var miss_c: bool = bool(z.get("missing_coins", false))

			var lvl_ref: Dictionary = {}
			if req_lvl > 1:
				lvl_ref = _make_req_progress_row(info, "Cấp khu nghỉ dưỡng", cur_l, req_lvl, not bool(z.get("missing_level", false)))
			var g_ref: Dictionary = {}
			if req_g > 0:
				g_ref = _make_req_progress_row(info, "Lượt phục vụ", cur_g, req_g, not bool(z.get("missing_guests", false)))
			if not req_b_names.is_empty():
				var b_ok: bool = miss_b.is_empty()
				var b_row := HBoxContainer.new()
				b_row.add_theme_constant_override("separation", 6)
				info.add_child(b_row)
				b_row.add_child(_make_req_status_dot(b_ok))
				var b_txt: String = "Công trình: %s (%s)" % [", ".join(req_b_names), "Đã có" if b_ok else "Chưa xây"]
				b_row.add_child(_make_flow_label(b_txt, 13, HORIZONTAL_ALIGNMENT_LEFT, "386c2a" if b_ok else "b55622", true))
			var c_row := HBoxContainer.new()
			c_row.add_theme_constant_override("separation", 6)
			info.add_child(c_row)
			c_row.add_child(_make_req_status_dot(not miss_c))
			c_row.add_child(_make_flow_label("Chi phí mở khu: %s xu" % fmt_num(cost), 13, HORIZONTAL_ALIGNMENT_LEFT, "386c2a" if not miss_c else "b55622", true))

			var ub2: Button = _make_styled_button("Mở khu\n%s xu" % fmt_num(cost), "green", dispatch_action.bind("zone_unlock", zid), can_u, 15, Vector2(142, 68))
			ub2.name = "ZoneUnlockBtn_" + zid
			ub2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(ub2)
			z_refs[zid] = {
				"unlocked": false,
				"btn": ub2,
				"lvl_lbl": lvl_ref.get("lbl", null),
				"lvl_bar": lvl_ref.get("bar", null),
				"g_lbl": g_ref.get("lbl", null),
				"g_bar": g_ref.get("bar", null),
			}

	if _pending_focus_target_type == "zone" and not _pending_focus_target_id.is_empty():
		var t_zid: String = _pending_focus_target_id
		_pending_focus_target_type = ""
		_pending_focus_target_id = ""
		call_deferred("_apply_pending_card_focus", sc, z_cards.get(t_zid, null))
	else:
		_restore_scroll(sc)
	_sync_shop_cooldown_timer()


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


func set_shop_tab(idx: int) -> void:
	var target: int = clampi(idx, 0, ShopViewModel.TAB_DEFS.size() - 1)
	if shop_tab == target and page == 10:
		return
	cancel_hold_upgrade(true)
	_save_current_scroll()
	_active_scroll = null
	shop_tab = target
	var am: Node = _bound_root.get_node_or_null("AudioManager") if _bound_root != null else null
	if am != null and am.has_method("play_ui_sfx"):
		am.call("play_ui_sfx", "ui_click")
	if not demo and _bound_root != null:
		_hud_structure_dirty = true
		refresh(_bound_root)
	else:
		render(false)


func _make_shop_art_rect(asset_id: String, size_px: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = "ShopArt_" + asset_id
	tr.texture = ShopAssetRegistry.get_texture(asset_id)
	tr.custom_minimum_size = Vector2(size_px, size_px)
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _make_shop_tab_style(active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("4ea688") if active else Color("fae9c8")
	sb.border_color = Color("3c826a") if active else Color("b58f65")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _render_page_10_shop(body: VBoxContainer) -> void:
	## Tiệm Tạp Hóa Tanuki.
	if shop_vm.is_empty():
		shop_vm = ShopViewModel.build(_bound_root, demo)

	var is_preview: bool = bool(shop_vm.get("preview_mode", true))
	if is_preview:
		var prev_bar: PanelContainer = _make_panel_container("cream", 12, 12, 6)
		prev_bar.name = "ShopPreviewNotice"
		prev_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var prev_lbl: Label = _make_flow_label(
			"Chế độ xem trước (Debug) • Giao dịch và quà tặng sẽ mở sớm.",
			13,
			HORIZONTAL_ALIGNMENT_CENTER,
			"6e472b",
			false
		)
		prev_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		prev_bar.get_node("Margin").add_child(prev_lbl)
		body.add_child(prev_bar)

	# Fixed tabs above the scrollable list.
	var tab_row := HBoxContainer.new()
	tab_row.name = "ShopTabBar"
	tab_row.add_theme_constant_override("separation", 8)
	tab_row.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_child(tab_row)

	for i: int in range(ShopViewModel.TAB_DEFS.size()):
		var tdef: Dictionary = ShopViewModel.TAB_DEFS[i]
		var tid: String = str(tdef.get("id", ""))
		var tlabel: String = str(tdef.get("label", tid))
		var ticon: String = str(tdef.get("icon_id", ""))
		var is_active: bool = (shop_tab == i)

		var tb := Button.new()
		tb.name = "ShopTab_" + tid
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 74)
		tb.mouse_filter = Control.MOUSE_FILTER_STOP
		tb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var st_norm: StyleBoxFlat = _make_shop_tab_style(is_active)
		for st_name: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			tb.add_theme_stylebox_override(st_name, st_norm)
		tb.pressed.connect(set_shop_tab.bind(i))

		var inner := VBoxContainer.new()
		inner.set_anchors_preset(Control.PRESET_FULL_RECT)
		inner.alignment = BoxContainer.ALIGNMENT_CENTER
		inner.add_theme_constant_override("separation", 2)
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tb.add_child(inner)

		var ico: TextureRect = _make_icon_rect(ticon, 36.0) if tid == "decor" else _make_shop_art_rect(ticon, 36.0)
		ico.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		inner.add_child(ico)

		var lbl: Label = _make_flow_label(tlabel, 14, HORIZONTAL_ALIGNMENT_CENTER, "fffdf8" if is_active else "4c2c1a", false)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inner.add_child(lbl)

		var show_tab_dot: bool = (tid == "gifts" and bool(shop_vm.get("has_gifts_red_dot", shop_vm.get("has_free_gift", false)))) or (tid == "offers" and bool(shop_vm.get("has_starter_chest", false)))
		if show_tab_dot:
			var tdot := _skin(tb, "rose", 0, 0, 18, 18)
			tdot.name = "ShopTabDot_" + tid
			tdot.anchor_left = 1.0
			tdot.anchor_right = 1.0
			tdot.offset_left = -22.0
			tdot.offset_right = -4.0
			tdot.offset_top = 4.0
			tdot.offset_bottom = 22.0
			_label(tdot, "!", 0, -2, 18, 18, 12, true)

		tab_row.add_child(tb)

	if shop_tab == ShopViewModel.DECOR_TAB:
		_render_page_1_decor_subtab(body)
		return

	# Scrollable tab body
	var sc: ScrollContainer = _make_scroll_in(body)
	sc.name = "ShopPageScroll"
	var list: VBoxContainer = _make_scroll_list(sc, 10)
	var narrow_layout: bool = (_modal_panel_rect.size.x < 500.0)

	match shop_tab:
		0:
			var att_vm: Dictionary = shop_vm.get("attendance", {}) as Dictionary
			if not att_vm.is_empty():
				_add_attendance_entry_card(list, att_vm, narrow_layout)
			var gifts: Array = shop_vm.get("gifts", []) as Array
			for raw_item: Variant in gifts:
				if raw_item is Dictionary:
					_add_shop_item_card(list, raw_item as Dictionary, narrow_layout)
		1:
			var tickets: Array = shop_vm.get("tickets", []) as Array
			for raw_item: Variant in tickets:
				if raw_item is Dictionary:
					_add_shop_item_card(list, raw_item as Dictionary, narrow_layout)
		2:
			var offers: Array = shop_vm.get("offers", []) as Array
			for raw_item: Variant in offers:
				if raw_item is Dictionary:
					_add_shop_item_card(list, raw_item as Dictionary, narrow_layout)
		3:
			var inv: Array = shop_vm.get("inventory", []) as Array
			if inv.is_empty():
				_render_shop_empty_inventory(list)
			else:
				for raw_item: Variant in inv:
					if raw_item is Dictionary:
						_add_shop_item_card(list, raw_item as Dictionary, narrow_layout)

	_restore_scroll(sc)
	_sync_shop_cooldown_timer()


func _shop_resource_color_hex(res_type: String) -> String:
	match res_type:
		"coins":
			return "a3620d"
		"hearts":
			return "c44558"
		"gems":
			return "7a44a8"
		_:
			return "2f6e57"


func _attach_shop_press_feedback(btn: BaseButton) -> void:
	if btn == null or btn.disabled:
		return
	btn.button_down.connect(func() -> void:
		if not is_instance_valid(btn) or btn.disabled:
			return
		var am: Node = _bound_root.get_node_or_null("AudioManager") if _bound_root != null else null
		if am != null and am.has_method("play_ui_sfx"):
			am.call("play_ui_sfx", "ui_click")
		if bool(settings_vm.get("reduced_motion", false)):
			return
		btn.pivot_offset = btn.size * 0.5
		var tw: Tween = btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(0.94, 0.94), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	btn.button_up.connect(func() -> void:
		if not is_instance_valid(btn):
			return
		if bool(settings_vm.get("reduced_motion", false)):
			btn.scale = Vector2.ONE
			return
		btn.pivot_offset = btn.size * 0.5
		var tw: Tween = btn.create_tween()
		tw.tween_property(btn, "scale", Vector2.ONE, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	)


func _make_shop_soft_badge(text_val: String, bg_hex: String = "efe0c4", border_hex: String = "bfa07a", text_hex: String = "6e4c2e", fs: int = 12, fit_text: bool = true) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(bg_hex)
	sb.border_color = Color(border_hex)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	pc.add_theme_stylebox_override("panel", sb)
	var lbl: Label = _make_flow_label(text_val, fs, HORIZONTAL_ALIGNMENT_CENTER, text_hex, false)
	if fit_text:
		lbl.clip_text = false
		lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	pc.add_child(lbl)
	return pc


func _add_shop_item_card(list: VBoxContainer, item: Dictionary, narrow_layout: bool) -> void:
	var iid: String = str(item.get("id", ""))
	var icon_id: String = str(item.get("icon_id", ""))
	var title: String = str(item.get("title", iid))
	var subtitle: String = str(item.get("subtitle", ""))
	var value_text: String = str(item.get("value_text", ""))
	var res_type: String = str(item.get("resource_type", "buff"))
	var tx_kind: String = str(item.get("tx_kind", "coming_soon"))
	var coming_soon: bool = bool(item.get("coming_soon", false))
	var status_tag: String = str(item.get("status_tag", ""))
	var action_type: String = str(item.get("action_type", "shop_action"))
	var cooldown_sec: int = int(item.get("cooldown_seconds", 0))
	var qty: int = int(item.get("quantity", 0))

	if tx_kind == "gem_buy":
		_shop_afford_cache[iid] = bool(item.get("can_afford", false))

	# Clean warm Japanese paper card (no nested redundant borders)
	var card: PanelContainer = _make_panel_container("paper", 18, 14, 12)
	card.name = "ShopCard_" + iid
	list.add_child(card)

	var outer_vb := VBoxContainer.new()
	outer_vb.add_theme_constant_override("separation", 10)
	outer_vb.mouse_filter = Control.MOUSE_FILTER_PASS
	card.get_node("Margin").add_child(outer_vb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	outer_vb.add_child(row)

	# Left: Large item artwork (110x110, linear filtered, aspect preserved) + corner xN badge for Inventory
	var art_wrap := Control.new()
	art_wrap.name = "ShopArtWrap_" + iid
	art_wrap.custom_minimum_size = Vector2(110, 110)
	art_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(art_wrap)

	var art_tr: TextureRect = _make_shop_art_rect(icon_id, 110.0)
	art_tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	art_wrap.add_child(art_tr)

	if qty > 0:
		var qty_badge: PanelContainer = _make_shop_soft_badge("×%d" % qty, "4a2e1d", "fff3d6", "fffdf6", 14)
		qty_badge.name = "ShopQtyBadge_" + iid
		qty_badge.anchor_left = 1.0
		qty_badge.anchor_top = 1.0
		qty_badge.anchor_right = 1.0
		qty_badge.anchor_bottom = 1.0
		qty_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		qty_badge.grow_vertical = Control.GROW_DIRECTION_BEGIN
		qty_badge.offset_right = 2.0
		qty_badge.offset_bottom = 2.0
		art_wrap.add_child(qty_badge)

	# Center: Title (clear), prominent color-coded Value, concise Description, and optional "Sắp có" content tag for ad items
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 4)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)

	info.add_child(_make_flow_label(title, 19, HORIZONTAL_ALIGNMENT_LEFT, "462615", true))
	if not value_text.is_empty():
		var val_lbl: Label = _make_flow_label(value_text, 17, HORIZONTAL_ALIGNMENT_LEFT, _shop_resource_color_hex(res_type), true)
		val_lbl.name = "ShopVal_" + iid
		info.add_child(val_lbl)
		_shop_value_labels[iid] = val_lbl
	if not subtitle.is_empty():
		var sub_lbl: Label = _make_flow_label(subtitle, 13, HORIZONTAL_ALIGNMENT_LEFT, "755035", true)
		info.add_child(sub_lbl)
		if tx_kind == "daily_exhausted":
			_shop_reset_labels[iid] = sub_lbl
	if not status_tag.is_empty():
		var st_tag: PanelContainer = _make_shop_soft_badge(status_tag, "efe0c4", "c2a37c", "7a5634", 12)
		st_tag.name = "ShopStatusTag_" + iid
		info.add_child(st_tag)
	elif coming_soon and tx_kind == "ad" and cooldown_sec <= 0:
		var cs_tag: PanelContainer = _make_shop_soft_badge("Sắp có", "efe0c4", "c2a37c", "7a5634", 12)
		cs_tag.name = "ShopComingSoonTag_" + iid
		info.add_child(cs_tag)

	# Right: Transaction-specific action control (Play circle, Gem pill, Use pill, Cooldown clock, or badge)
	var action := dispatch_action.bind(action_type, iid)
	if action_type in ["shop_claim_free", "shop_watch_ad"]:
		action = _fx.invoke.bind(art_tr, action)
	var act_ctrl: Control = _make_shop_action_button(item, action, narrow_layout)
	act_ctrl.name = "ShopActionBtn_" + iid
	var is_circular_ad: bool = (tx_kind == "ad" and cooldown_sec <= 0)
	if narrow_layout and not is_circular_ad and cooldown_sec <= 0 and tx_kind != "coming_soon" and tx_kind != "daily_exhausted":
		act_ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		outer_vb.add_child(act_ctrl)
	else:
		act_ctrl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		act_ctrl.size_flags_horizontal = Control.SIZE_SHRINK_END
		row.add_child(act_ctrl)


func _make_shop_action_button(item: Dictionary, cb: Callable, _narrow_layout: bool = false) -> Control:
	var tx_kind: String = str(item.get("tx_kind", "coming_soon"))
	var enabled: bool = bool(item.get("enabled", false))
	var cooldown_sec: int = int(item.get("cooldown_seconds", 0))
	var price_gems: int = int(item.get("price_gems", 0))
	var can_afford: bool = bool(item.get("can_afford", false))
	var action_label: String = str(item.get("action_label", "Sắp có"))

	# 1. COOLDOWN STATE: cooldown_clock.png + remaining mm:ss / hh:mm:ss (no rectangular button frame)
	if cooldown_sec > 0:
		var cd_box := VBoxContainer.new()
		cd_box.alignment = BoxContainer.ALIGNMENT_CENTER
		cd_box.custom_minimum_size = Vector2(96, 84)
		cd_box.add_theme_constant_override("separation", 2)
		cd_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var clk: TextureRect = _make_shop_art_rect("cooldown_clock", 50.0)
		clk.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cd_box.add_child(clk)
		var cd_lbl: Label = _make_flow_label(_format_countdown_hms(cooldown_sec), 14, HORIZONTAL_ALIGNMENT_CENTER, "7a4e2e", false)
		cd_lbl.name = "ShopCooldownLabel_" + str(item.get("id", ""))
		cd_box.add_child(cd_lbl)
		_shop_cooldown_labels[str(item.get("id", ""))] = cd_lbl
		return cd_box

	# 1b. DAILY LIMIT EXHAUSTED / CLAIMED / LOCKED BADGES
	if tx_kind == "daily_exhausted":
		var ex_badge: PanelContainer = _make_shop_soft_badge("Đã nhận hết\nhôm nay", "eadbc5", "b89872", "7a4e2e", 12)
		ex_badge.custom_minimum_size = Vector2(120, 52)
		return ex_badge
	if tx_kind == "claimed_badge":
		var cl_badge: PanelContainer = _make_shop_soft_badge("Đã nhận", "dcebd1", "7fa064", "345c26", 14)
		cl_badge.custom_minimum_size = Vector2(118, 46)
		return cl_badge
	if tx_kind == "locked_badge":
		var lk_badge: PanelContainer = _make_shop_soft_badge("Chưa mở", "e8dcc8", "b59a7a", "7a5b3e", 14)
		lk_badge.custom_minimum_size = Vector2(118, 46)
		return lk_badge

	# 2. ADVERTISEMENT CIRCULAR PLAY BUTTON: pure action_video.png (88x88), ZERO rectangular bg/border/text!
	if tx_kind == "ad":
		var play_btn := TextureButton.new()
		play_btn.disabled = not enabled
		play_btn.ignore_texture_size = true
		play_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		play_btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		play_btn.texture_normal = ShopAssetRegistry.get_texture("action_video")
		play_btn.texture_pressed = ShopAssetRegistry.get_texture("action_video")
		play_btn.texture_hover = ShopAssetRegistry.get_texture("action_video")
		play_btn.texture_disabled = ShopAssetRegistry.get_texture("action_video")
		play_btn.custom_minimum_size = Vector2(88, 88)
		play_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		play_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		play_btn.mouse_filter = Control.MOUSE_FILTER_STOP
		play_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
		if not enabled:
			play_btn.modulate = Color(0.84, 0.82, 0.80, 0.72)
		else:
			if cb.is_valid():
				play_btn.pressed.connect(cb)
			_attach_shop_press_feedback(play_btn)
		return play_btn

	# Keep the cost visible independently of the button state.
	if tx_kind == "gem_buy" and price_gems > 0:
		var purchase := HBoxContainer.new()
		purchase.alignment = BoxContainer.ALIGNMENT_CENTER
		purchase.add_theme_constant_override("separation", 8)
		purchase.mouse_filter = Control.MOUSE_FILTER_PASS

		var price := _make_flow_label(price_gems, 24, HORIZONTAL_ALIGNMENT_RIGHT, "542d1a" if can_afford else "b83838")
		price.name = "GemPriceLabel"
		price.clip_text = false
		price.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		price.custom_minimum_size.x = 46
		purchase.add_child(price)

		var gem := _make_icon_rect("gem", 46.0)
		gem.name = "GemPriceIcon"
		gem.texture = preload("res://yumori_ui/art/ui_gem.png")
		gem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		purchase.add_child(gem)

		var buy := _make_styled_button("Mua", "green" if can_afford else "cream", cb, enabled, 18, Vector2(100, 54))
		buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_attach_shop_press_feedback(buy)
		purchase.add_child(buy)
		return purchase

	# 4. INVENTORY USE BUTTON / FREE CLAIM BUTTON (Jade/teal or warm green pill, NO gem icon)
	if tx_kind == "use" or tx_kind == "free":
		var act_btn := Button.new()
		act_btn.disabled = not enabled
		act_btn.custom_minimum_size = Vector2(156, 74)
		act_btn.mouse_filter = Control.MOUSE_FILTER_STOP
		act_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW

		var sb_u := StyleBoxFlat.new()
		if enabled:
			sb_u.bg_color = Color("4ea688") if tx_kind == "use" else Color("8bbf64")
			sb_u.border_color = Color("3a6e5b") if tx_kind == "use" else Color("567d39")
		else:
			sb_u.bg_color = Color("dfd3bd")
			sb_u.border_color = Color("9e8a71")
		sb_u.set_border_width_all(3)
		sb_u.set_corner_radius_all(20)
		sb_u.shadow_color = Color(0.22, 0.14, 0.08, 0.18)
		sb_u.shadow_size = 3
		sb_u.shadow_offset = Vector2(0, 2)
		var sb_up := sb_u.duplicate() as StyleBoxFlat
		sb_up.bg_color = sb_u.bg_color.darkened(0.08)
		sb_up.shadow_offset = Vector2(0, 1)

		act_btn.add_theme_stylebox_override("normal", sb_u)
		act_btn.add_theme_stylebox_override("hover", sb_u)
		act_btn.add_theme_stylebox_override("focus", sb_u)
		act_btn.add_theme_stylebox_override("pressed", sb_up)
		act_btn.add_theme_stylebox_override("disabled", sb_u)
		if enabled and cb.is_valid():
			act_btn.pressed.connect(cb)
		_attach_shop_press_feedback(act_btn)

		var u_lbl: Label = _make_flow_label(action_label, 18, HORIZONTAL_ALIGNMENT_CENTER, "fffdf6" if enabled else "6b5d4e", false)
		u_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		act_btn.add_child(u_lbl)
		return act_btn

	# 5. COMING SOON BADGE (subtle non-interactive badge for unimplemented gifts/offers)
	var badge: PanelContainer = _make_shop_soft_badge(action_label, "efe0c4", "bfa07a", "755233", 14)
	badge.custom_minimum_size = Vector2(114, 44)
	return badge


func _render_shop_empty_inventory(list: VBoxContainer) -> void:
	var card: PanelContainer = _make_panel_container("paper", 18, 20, 24)
	card.name = "ShopEmptyInventoryCard"
	list.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 14)
	card.get_node("Margin").add_child(vb)

	var stall: TextureRect = _make_shop_art_rect("shop_stall", 188.0)
	stall.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(stall)

	var empty_lbl: Label = _make_flow_label(
		"Túi đang trống. Vé bạn nhận sẽ được cất ở đây.",
		17,
		HORIZONTAL_ALIGNMENT_CENTER,
		"5c3a22",
		true
	)
	empty_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(empty_lbl)

	var go_tickets_btn: Button = _make_styled_button("Xem danh mục Vé", "green", set_shop_tab.bind(1), true, 16, Vector2(220, 52), false)
	go_tickets_btn.name = "ShopGotoTicketsBtn"
	go_tickets_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(go_tickets_btn)


func _close_shop_popup() -> void:
	_shop_reward_error = ""
	_shop_popup_mode = ""
	_shop_popup_ticket_id = ""
	_hud_structure_dirty = true
	if not demo and _bound_root != null:
		refresh(_bound_root)
	else:
		render(false)


func _set_shop_popup_qty(new_qty: int, min_q: int, max_q: int) -> void:
	var clamped: int = clampi(new_qty, min_q, maxi(min_q, max_q))
	if clamped == _shop_popup_qty:
		return
	_shop_popup_qty = clamped
	_hud_structure_dirty = true
	if not demo and _bound_root != null:
		refresh(_bound_root)
	else:
		render(false)


func _render_shop_sub_popup(parent_layer: Control) -> void:
	if parent_layer == null or _shop_popup_mode.is_empty():
		return
	var overlay := Control.new()
	overlay.name = "ShopSubPopupOverlay"
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	parent_layer.add_child(overlay)
	_shop_popup_overlay = overlay

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.11, 0.06, 0.04, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)

	var dismiss := Button.new()
	dismiss.set_anchors_preset(Control.PRESET_FULL_RECT)
	dismiss.flat = true
	for k: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		dismiss.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	dismiss.mouse_filter = Control.MOUSE_FILTER_STOP
	dismiss.pressed.connect(_close_shop_popup)
	overlay.add_child(dismiss)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(cc)

	var card_w: float = minf(620.0, maxf(340.0, canvas.size.x - 48.0))
	var card: PanelContainer = _make_panel_container("panel", 22, 20, 18)
	card.name = "ShopSubPopupCard"
	card.custom_minimum_size = Vector2(card_w, 0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	cc.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.mouse_filter = Control.MOUSE_FILTER_PASS
	card.get_node("Margin").add_child(vb)

	if not _shop_reward_error.is_empty() and _shop_popup_mode in ["use", "chest_preview"]:
		var error := _make_flow_label(_shop_reward_error, 17, HORIZONTAL_ALIGNMENT_CENTER, "a03324", true)
		error.name = "ShopRewardError"
		vb.add_child(error)

	match _shop_popup_mode:
		"buy":
			_render_shop_buy_popup(vb)
		"use":
			_render_shop_use_popup(vb)
		"mock_ad":
			_render_shop_mock_ad_popup(vb)
		"offer_buy":
			_render_shop_offer_popup(vb)
		"chest_preview":
			_render_shop_chest_popup(vb)
		"buff_info":
			_render_buff_info_popup(vb)


func _render_shop_buy_popup(vb: VBoxContainer) -> void:
	var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
	var sm: Node = root.get_node_or_null("ShopManager") if root != null else null
	var econ: Node = root.get_node_or_null("EconomyManager") if root != null else null
	if sm == null:
		return
	var td: Dictionary = sm.call("get_ticket_def", _shop_popup_ticket_id) as Dictionary
	if td.is_empty():
		return

	var unit_price: int = int(td.get("price_gems", 0))
	var owned: int = int(sm.call("get_ticket_count", _shop_popup_ticket_id))
	var cur_gems: int = int(econ.call("get_balance", "gems")) if econ != null else 0
	var max_aff: int = int(sm.call("get_max_affordable_quantity", _shop_popup_ticket_id))
	var max_allowed: int = int(sm.get("max_purchase_quantity"))
	var qty: int = clampi(_shop_popup_qty, 1, max_allowed)
	_shop_popup_qty = qty
	var total_cost: int = unit_price * qty
	var remain_gems: int = cur_gems - total_cost
	var can_afford: bool = (cur_gems >= total_cost and unit_price > 0)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	vb.add_child(hdr)
	var art_box: PanelContainer = _make_panel_container("cream", 14, 6, 6)
	art_box.custom_minimum_size = Vector2(108, 108)
	art_box.get_node("Margin").add_child(_make_shop_art_rect(str(td.get("icon_id", _shop_popup_ticket_id)), 96.0))
	hdr.add_child(art_box)

	var hcol := VBoxContainer.new()
	hcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hcol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hcol.add_theme_constant_override("separation", 4)
	hdr.add_child(hcol)
	hcol.add_child(_make_flow_label(str(td.get("display_name", _shop_popup_ticket_id)), 20, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", true))
	hcol.add_child(_make_flow_label(str(td.get("description", "")), 14, HORIZONTAL_ALIGNMENT_LEFT, "6e472b", true))
	hcol.add_child(_make_flow_label("Giá mỗi vé: %d đá quý  •  Đang sở hữu: %d" % [unit_price, owned], 14, HORIZONTAL_ALIGNMENT_LEFT, "2f6e57", false))

	# Quantity selector (- / qty / +)
	var qrow := HBoxContainer.new()
	qrow.alignment = BoxContainer.ALIGNMENT_CENTER
	qrow.add_theme_constant_override("separation", 10)
	vb.add_child(qrow)
	qrow.add_child(_make_styled_button("−", "cream", _set_shop_popup_qty.bind(qty - 1, 1, max_allowed), qty > 1, 20, Vector2(54, 46)))
	var qty_lbl: Label = _make_flow_label("Số lượng: %d" % qty, 18, HORIZONTAL_ALIGNMENT_CENTER, "4c2c1a", false)
	qty_lbl.custom_minimum_size = Vector2(150, 44)
	qrow.add_child(qty_lbl)
	qrow.add_child(_make_styled_button("+", "cream", _set_shop_popup_qty.bind(qty + 1, 1, max_allowed), qty < max_allowed, 20, Vector2(54, 46)))

	# Quick presets: x1 | x5 | x10 | Tối đa
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 8)
	vb.add_child(prow)
	for preset: Array in [["x1", 1], ["x5", 5], ["x10", 10], ["Tối đa", maxi(1, max_aff)]]:
		var pb: Button = _make_styled_button(str(preset[0]), "gold" if qty == int(preset[1]) else "cream", _set_shop_popup_qty.bind(int(preset[1]), 1, max_allowed), true, 15, Vector2(0, 42))
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		prow.add_child(pb)

	# Cost summary box
	var sum_pc: PanelContainer = _make_panel_container("paper", 14, 14, 10)
	vb.add_child(sum_pc)
	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 4)
	sum_pc.get_node("Margin").add_child(svb)
	svb.add_child(_make_flow_label("Đá quý hiện tại: %d" % cur_gems, 15, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", false))
	svb.add_child(_make_flow_label("Tổng chi phí: %d đá quý" % total_cost, 16, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", false))
	if can_afford:
		svb.add_child(_make_flow_label("Đá quý còn lại sau mua: %d" % remain_gems, 15, HORIZONTAL_ALIGNMENT_LEFT, "2f6e57", false))
	else:
		svb.add_child(_make_flow_label("Không đủ đá quý — còn thiếu %d đá quý" % maxi(1, total_cost - cur_gems), 15, HORIZONTAL_ALIGNMENT_LEFT, "b33b2e", true))

	# Action buttons
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 12)
	vb.add_child(arow)
	var cancel_btn: Button = _make_styled_button("Hủy", "cream", _close_shop_popup, true, 16, Vector2(0, 52))
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arow.add_child(cancel_btn)
	var confirm_btn: Button = _make_styled_button("Xác nhận mua", "green", dispatch_action.bind("shop_confirm_buy", _shop_popup_ticket_id, qty), can_afford, 16, Vector2(0, 52))
	confirm_btn.name = "ShopConfirmBuyButton"
	confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arow.add_child(confirm_btn)


func _render_shop_use_popup(vb: VBoxContainer) -> void:
	var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
	var sm: Node = root.get_node_or_null("ShopManager") if root != null else null
	if sm == null:
		return
	var td: Dictionary = sm.call("get_ticket_def", _shop_popup_ticket_id) as Dictionary
	var owned: int = int(sm.call("get_ticket_count", _shop_popup_ticket_id))
	if td.is_empty() or owned <= 0:
		_close_shop_popup()
		return

	var qty: int = clampi(_shop_popup_qty, 1, owned)
	_shop_popup_qty = qty
	var calc: Dictionary = sm.call("calculate_ticket_reward_bn", _shop_popup_ticket_id, qty) as Dictionary
	var valid_rew: bool = bool(calc.get("valid", false))
	var rew_str: String = str(calc.get("reward_str", "0"))

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	vb.add_child(hdr)
	var art_box: PanelContainer = _make_panel_container("cream", 14, 6, 6)
	art_box.custom_minimum_size = Vector2(108, 108)
	art_box.get_node("Margin").add_child(_make_shop_art_rect(str(td.get("icon_id", _shop_popup_ticket_id)), 96.0))
	hdr.add_child(art_box)

	var hcol := VBoxContainer.new()
	hcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hcol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hcol.add_theme_constant_override("separation", 4)
	hdr.add_child(hcol)
	hcol.add_child(_make_flow_label(str(td.get("display_name", _shop_popup_ticket_id)), 20, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", true))
	hcol.add_child(_make_flow_label("Đang sở hữu: %d vé" % owned, 15, HORIZONTAL_ALIGNMENT_LEFT, "6e472b", false))

	# Quantity controls
	var qrow := HBoxContainer.new()
	qrow.alignment = BoxContainer.ALIGNMENT_CENTER
	qrow.add_theme_constant_override("separation", 10)
	vb.add_child(qrow)
	qrow.add_child(_make_styled_button("−", "cream", _set_shop_popup_qty.bind(qty - 1, 1, owned), qty > 1, 20, Vector2(54, 46)))
	var qty_lbl: Label = _make_flow_label("Dùng: %d / %d" % [qty, owned], 18, HORIZONTAL_ALIGNMENT_CENTER, "4c2c1a", false)
	qty_lbl.custom_minimum_size = Vector2(160, 44)
	qrow.add_child(qty_lbl)
	qrow.add_child(_make_styled_button("+", "cream", _set_shop_popup_qty.bind(qty + 1, 1, owned), qty < owned, 20, Vector2(54, 46)))

	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 8)
	vb.add_child(prow)
	for preset: Array in [["x1", 1], ["x5", mini(5, owned)], ["x10", mini(10, owned)], ["Tất cả", owned]]:
		var p_val: int = maxi(1, int(preset[1]))
		var pb: Button = _make_styled_button(str(preset[0]), "gold" if qty == p_val else "cream", _set_shop_popup_qty.bind(p_val, 1, owned), true, 15, Vector2(0, 42))
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		prow.add_child(pb)

	# Reward preview
	var rew_pc: PanelContainer = _make_panel_container("paper", 14, 14, 12)
	vb.add_child(rew_pc)
	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 4)
	rew_pc.get_node("Margin").add_child(rvb)
	if valid_rew:
		rvb.add_child(_make_flow_label("Tổng phần thưởng nhận ngay:", 14, HORIZONTAL_ALIGNMENT_CENTER, "6e472b", false))
		rvb.add_child(_make_flow_label("+%s" % rew_str, 24, HORIZONTAL_ALIGNMENT_CENTER, "2f6e57", false))
	else:
		rvb.add_child(_make_flow_label(str(calc.get("reason", "Chưa thể quy đổi phần thưởng")), 15, HORIZONTAL_ALIGNMENT_CENTER, "b33b2e", true))

	# Action buttons
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 12)
	vb.add_child(arow)
	var cancel_btn: Button = _make_styled_button("Hủy", "cream", _close_shop_popup, true, 16, Vector2(0, 52))
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arow.add_child(cancel_btn)
	var confirm_btn: Button = _make_reward_button("Sử dụng ngay", "green", dispatch_action.bind("shop_confirm_use", _shop_popup_ticket_id, qty), valid_rew, 16, Vector2(0, 52))
	confirm_btn.name = "ShopConfirmUseButton"
	confirm_btn.set_meta("reward_sources", {str(calc.get("resource_type", "")): art_box.get_node("Margin").get_child(0)})
	confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arow.add_child(confirm_btn)


func _render_shop_mock_ad_popup(vb: VBoxContainer) -> void:
	## Debug/Test-only overlay for MockRewardedAdProvider. Never shown in release builds.
	vb.add_child(_make_flow_label("Quảng cáo thử nghiệm", 22, HORIZONTAL_ALIGNMENT_CENTER, "4c2c1a", false))
	var ico: TextureRect = _make_shop_art_rect("action_video", 96.0)
	ico.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(ico)
	vb.add_child(_make_flow_label("Chế độ debug — chọn kết quả mô phỏng cho quảng cáo tự nguyện:", 15, HORIZONTAL_ALIGNMENT_CENTER, "6e472b", true))

	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 12)
	vb.add_child(arow)

	var early_btn: Button = _make_styled_button("Đóng sớm", "rose", func() -> void:
		var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
		var ads: Node = root.get_node_or_null("RewardedAdsManager") if root != null else null
		var prov: Variant = ads.call("get_provider") if (ads != null and ads.has_method("get_provider")) else null
		_shop_popup_mode = ""
		if prov != null and prov.has_method("close_early"):
			prov.call("close_early")
		_hud_structure_dirty = true
		schedule_refresh(true)
	, true, 16, Vector2(0, 52), true)
	early_btn.name = "MockAdCloseEarlyBtn"
	early_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arow.add_child(early_btn)

	var done_btn: Button = _make_styled_button("Hoàn thành xem", "green", func() -> void:
		var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
		var ads: Node = root.get_node_or_null("RewardedAdsManager") if root != null else null
		var prov: Variant = ads.call("get_provider") if (ads != null and ads.has_method("get_provider")) else null
		if prov != null and prov.has_method("complete_current_ad"):
			prov.call("complete_current_ad")
	, true, 16, Vector2(0, 52), false)
	done_btn.name = "MockAdCompleteBtn"
	done_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arow.add_child(done_btn)


func _request_reward_ad(shop: Node, id: String) -> Dictionary:
	var result: Dictionary = shop.request_ad_reward(id)
	if result.ok and result.has("request_id"):
		_fx.ads[result.request_id] = _fx.origins
		if _fx.ads.size() > 16:
			_fx.ads.erase(_fx.ads.keys().front())
	return result


func _on_shop_gift_reward_claimed(_reward_id: String, res_type: String, _amount: String, art: String, tx: String) -> void:
	var points: Dictionary = _fx.ads.get(tx, _fx.origins)
	_fx.ads.erase(tx)
	if _shop_popup_mode == "mock_ad":
		_shop_popup_mode = ""
	_shop_paid(tx, [{"kind": res_type, "icon_id": art}], points)


func _shop_paid(tx: String, items: Array, points: Dictionary) -> void:
	if not _fx.accept_transaction(tx):
		return
	schedule_refresh(true)
	_toast_text = ""
	_fx.play(items, points)
	_reward_sound()


func _reward_sound() -> void:
	var am := _bound_root.get_node_or_null("AudioManager")
	if am != null:
		if am.has_method("play_gameplay_sfx"):
			am.call("play_gameplay_sfx", "coin_collect")
		elif am.has_method("play_ui_sfx"):
			am.call("play_ui_sfx", "ui_click")


func _on_shop_ad_pending(_id: String) -> void:
	if _shop_popup_mode == "mock_ad":
		_shop_popup_mode = ""
	_show_toast("Đang thử lưu quà video. Hãy giữ trò chơi mở, bạn không cần xem lại.", false)
	schedule_refresh(true)


func _on_shop_ad_not_earned(_reward_id: String, reason: String) -> void:
	if _shop_popup_mode == "mock_ad":
		_shop_popup_mode = ""
	if not reason.is_empty():
		_show_toast(reason, false)
	_hud_structure_dirty = true
	schedule_refresh(true)


func _sync_shop_cooldown_timer() -> void:
	var need_att_tick: bool = (page == 10 and _attendance_popup_open and _attendance_countdown_lbl != null and is_instance_valid(_attendance_countdown_lbl))
	var need_timer: bool = (page == 4 and _weekly_tab) or need_att_tick or (page == 10 and shop_tab == 0 and (not _shop_cooldown_labels.is_empty() or not _shop_reset_labels.is_empty()))
	if need_timer:
		if _shop_cd_timer == null:
			_shop_cd_timer = Timer.new()
			_shop_cd_timer.name = "ShopCooldownTimer"
			_shop_cd_timer.wait_time = 1.0
			_shop_cd_timer.one_shot = false
			_shop_cd_timer.timeout.connect(_on_shop_cooldown_tick)
			add_child(_shop_cd_timer)
		if _shop_cd_timer.is_stopped():
			_shop_cd_timer.start()
	elif _shop_cd_timer != null and not _shop_cd_timer.is_stopped():
		_shop_cd_timer.stop()


func _on_shop_cooldown_tick() -> void:
	if page == 4 and _weekly_tab:
		_tick_weekly()
		return
	## Updates gift cooldown, daily reset & attendance countdown labels in-place (max 1/sec, zero rebuilds!).
	if page != 10:
		_sync_shop_cooldown_timer()
		return
	var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
	if _attendance_popup_open and _attendance_countdown_lbl != null and is_instance_valid(_attendance_countdown_lbl):
		var att: Node = root.get_node_or_null("AttendanceManager") if root != null else null
		if att != null and att.has_method("get_seconds_until_utc_reset"):
			var att_rem: int = int(att.call("get_seconds_until_utc_reset"))
			var loc_hr: String = str(att.call("get_local_reset_time_label"))
			_attendance_countdown_lbl.text = "Làm mới sau %s  •  %s giờ địa phương" % [_format_countdown_hms(att_rem), loc_hr]
			if bool(att.call("has_claimable_stamp")):
				_hud_structure_dirty = true
				schedule_refresh(true)
				return
	if shop_tab != 0:
		return
	var sm: Node = root.get_node_or_null("ShopManager") if root != null else null
	if sm == null:
		return
	var needs_rebuild: bool = false
	for rid: String in _shop_cooldown_labels.keys():
		var lbl: Label = _shop_cooldown_labels[rid] as Label
		if lbl == null or not is_instance_valid(lbl):
			continue
		var rem: int = int(sm.call("get_reward_cooldown_remaining", rid))
		if rem <= 0:
			needs_rebuild = true
		else:
			lbl.text = _format_countdown_hms(rem)
	if not _shop_reset_labels.is_empty():
		var reset_s: int = int(sm.call("get_seconds_until_daily_reset"))
		for rid_r: String in _shop_reset_labels.keys():
			var rlbl: Label = _shop_reset_labels[rid_r] as Label
			if rlbl != null and is_instance_valid(rlbl):
				rlbl.text = "Làm mới sau %s" % _format_countdown_hms(reset_s)
	if needs_rebuild:
		_hud_structure_dirty = true
		schedule_refresh(true)


static func _format_countdown_hms(seconds: int) -> String:
	var s: int = maxi(0, seconds)
	var h: int = int(s / 3600)
	var m: int = int((s % 3600) / 60)
	var sec: int = s % 60
	if h > 0:
		return "%02d:%02d:%02d" % [h, m, sec]
	return "%02d:%02d" % [m, sec]


func _render_active_buff_hud_group() -> void:
	## Renders compact active buff indicators (max 2: Gold & Heart) beneath TopHUDGroup on the left.
	var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
	var bm_buff: Node = root.get_node_or_null("BuffManager") if root != null else null
	if bm_buff == null or not bm_buff.has_method("get_active_buffs"):
		_sync_buff_hud_timer()
		return
	var active: Array = bm_buff.call("get_active_buffs") as Array
	if active.is_empty():
		_sync_buff_hud_timer()
		return

	_buff_group = _make_hud_group("ActiveBuffHUDGroup")
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buff_group.add_child(hb)

	var shown: int = 0
	for raw_b: Variant in active:
		if shown >= 2 or not (raw_b is Dictionary):
			break
		var bd: Dictionary = raw_b as Dictionary
		var btype: String = str(bd.get("type", "gold"))
		var rem_sec: int = maxi(1, int(ceil(float(bd.get("remaining_seconds", 0.0)))))
		var icon_id: String = str(bd.get("icon_id", "buff_tea"))

		var pill := PanelContainer.new()
		pill.name = "ActiveBuffIndicator_" + btype
		pill.custom_minimum_size = Vector2(118, 64)
		pill.mouse_filter = Control.MOUSE_FILTER_STOP
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("fff5dd")
		sb.border_color = Color("784b2e")
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(18)
		sb.shadow_color = Color(0.24, 0.14, 0.08, 0.16)
		sb.shadow_size = 2
		sb.shadow_offset = Vector2(0, 2)
		sb.content_margin_left = 6
		sb.content_margin_right = 8
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		pill.add_theme_stylebox_override("panel", sb)

		var btn := Button.new()
		btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		btn.flat = true
		for k: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			btn.add_theme_stylebox_override(k, StyleBoxEmpty.new())
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.pressed.connect(func() -> void:
			_buff_info_type = btype
			_shop_popup_mode = "buff_info"
			_hud_structure_dirty = true
			if not demo and _bound_root != null:
				refresh(_bound_root)
			else:
				render(false)
		)
		pill.add_child(btn)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(row)

		var ico: TextureRect = _make_shop_art_rect(icon_id, 50.0)
		row.add_child(ico)

		var vcol := VBoxContainer.new()
		vcol.alignment = BoxContainer.ALIGNMENT_CENTER
		vcol.add_theme_constant_override("separation", 0)
		vcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(vcol)

		vcol.add_child(_make_flow_label("x2", 15, HORIZONTAL_ALIGNMENT_LEFT, "2c6e3b" if btype == "gold" else "c44558", false))
		var cd_col: String = "e0632c" if rem_sec < 60 else "4c2c1a"
		var cd_l: Label = _make_flow_label(_format_countdown_hms(rem_sec), 14, HORIZONTAL_ALIGNMENT_LEFT, cd_col, false)
		cd_l.name = "BuffHudTimer_" + btype
		vcol.add_child(cd_l)

		hb.add_child(pill)
		_buff_hud_labels[btype] = cd_l
		_buff_hud_slots[btype] = pill
		shown += 1

	_sync_buff_hud_timer()


func _sync_buff_hud_timer() -> void:
	var need: bool = not _buff_hud_labels.is_empty()
	if need:
		if _buff_hud_timer == null:
			_buff_hud_timer = Timer.new()
			_buff_hud_timer.name = "ActiveBuffHudTimer"
			_buff_hud_timer.wait_time = 1.0
			_buff_hud_timer.one_shot = false
			_buff_hud_timer.timeout.connect(_on_buff_hud_tick)
			add_child(_buff_hud_timer)
		if _buff_hud_timer.is_stopped():
			_buff_hud_timer.start()
	elif _buff_hud_timer != null and not _buff_hud_timer.is_stopped():
		_buff_hud_timer.stop()


func _on_buff_hud_tick() -> void:
	## Updates Active Buff HUD MM:SS countdowns in-place (max 1/sec, zero HUD rebuilds, preserves scroll/slider/hold).
	var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
	var bm_buff: Node = root.get_node_or_null("BuffManager") if root != null else null
	if bm_buff == null:
		return
	for btype: String in _buff_hud_labels.keys():
		var lbl: Label = _buff_hud_labels[btype] as Label
		if lbl == null or not is_instance_valid(lbl):
			continue
		var rem: int = int(ceil(float(bm_buff.call("get_remaining_seconds", btype))))
		if rem <= 0:
			continue
		lbl.text = _format_countdown_hms(rem)
		lbl.add_theme_color_override("font_color", Color("e0632c") if rem < 60 else Color("4c2c1a"))


func _on_buff_expired(buff_type: String) -> void:
	var slot: Control = _buff_hud_slots.get(buff_type, null) as Control
	if slot != null and is_instance_valid(slot) and not bool(settings_vm.get("reduced_motion", false)):
		var tw: Tween = slot.create_tween()
		tw.tween_property(slot, "modulate:a", 0.0, 0.25)
		tw.tween_callback(func() -> void: schedule_refresh(true))
	else:
		schedule_refresh(true)


func _on_shop_starter_chest_claimed(rewards_list: Array, tx: String) -> void:
	_shop_reward_error = ""
	_shop_popup_mode = ""
	_shop_paid(tx, rewards_list, _fx.origins)


func _render_shop_offer_popup(vb: VBoxContainer) -> void:
	var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
	var sm: Node = root.get_node_or_null("ShopManager") if root != null else null
	var bm_buff: Node = root.get_node_or_null("BuffManager") if root != null else null
	var econ: Node = root.get_node_or_null("EconomyManager") if root != null else null
	if sm == null or bm_buff == null:
		return
	var od: Dictionary = sm.call("get_offer_def", _shop_popup_ticket_id) as Dictionary
	if od.is_empty():
		return

	var price: int = int(od.get("price_gems", 0))
	var cur_gems: int = int(econ.call("get_balance", "gems")) if econ != null else 0
	var cap_chk: Dictionary = bm_buff.call("can_activate_offer", _shop_popup_ticket_id) as Dictionary
	var cap_ok: bool = bool(cap_chk.get("ok", false))
	var can_afford: bool = (cur_gems >= price and price > 0)
	var can_buy: bool = (can_afford and cap_ok)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	vb.add_child(hdr)
	var art_box: PanelContainer = _make_panel_container("cream", 14, 6, 6)
	art_box.custom_minimum_size = Vector2(108, 108)
	art_box.get_node("Margin").add_child(_make_shop_art_rect(str(od.get("icon_id", _shop_popup_ticket_id)), 96.0))
	hdr.add_child(art_box)

	var hcol := VBoxContainer.new()
	hcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hcol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hcol.add_theme_constant_override("separation", 4)
	hdr.add_child(hcol)
	hcol.add_child(_make_flow_label(str(od.get("display_name", _shop_popup_ticket_id)), 20, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", true))
	hcol.add_child(_make_flow_label(str(od.get("effect_label", "")), 16, HORIZONTAL_ALIGNMENT_LEFT, "2f6e57", true))
	hcol.add_child(_make_flow_label("Hiệu ứng chỉ tính thời gian khi bạn đang chơi.", 13, HORIZONTAL_ALIGNMENT_LEFT, "755035", true))

	# Duration before -> after & Gem cost summary
	var sum_pc: PanelContainer = _make_panel_container("paper", 14, 14, 10)
	vb.add_child(sum_pc)
	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 4)
	sum_pc.get_node("Margin").add_child(svb)

	if int(od.get("gold_duration_seconds", 0)) > 0:
		var g_b: int = int(ceil(float(cap_chk.get("gold_before", 0.0))))
		var g_a: int = int(ceil(float(cap_chk.get("gold_after", 0.0))))
		svb.add_child(_make_flow_label("Xu x2: %s  →  %s" % [_format_countdown_hms(g_b), _format_countdown_hms(g_a)], 15, HORIZONTAL_ALIGNMENT_LEFT, "a3620d", false))
	if int(od.get("heart_duration_seconds", 0)) > 0:
		var h_b: int = int(ceil(float(cap_chk.get("heart_before", 0.0))))
		var h_a: int = int(ceil(float(cap_chk.get("heart_after", 0.0))))
		svb.add_child(_make_flow_label("Tim x2: %s  →  %s" % [_format_countdown_hms(h_b), _format_countdown_hms(h_a)], 15, HORIZONTAL_ALIGNMENT_LEFT, "c44558", false))

	svb.add_child(_make_flow_label("Giá: %d đá quý  •  Hiện có: %d đá quý" % [price, cur_gems], 15, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", false))
	if not cap_ok:
		svb.add_child(_make_flow_label(str(cap_chk.get("reason", "Đã đạt giới hạn tối đa 60 phút")), 14, HORIZONTAL_ALIGNMENT_LEFT, "b33b2e", true))
	elif can_afford:
		svb.add_child(_make_flow_label("Đá quý còn lại sau mua: %d" % (cur_gems - price), 15, HORIZONTAL_ALIGNMENT_LEFT, "2f6e57", false))
	else:
		svb.add_child(_make_flow_label("Không đủ đá quý — còn thiếu %d đá quý" % maxi(1, price - cur_gems), 15, HORIZONTAL_ALIGNMENT_LEFT, "b33b2e", true))

	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 12)
	vb.add_child(arow)
	var cancel_btn: Button = _make_styled_button("Hủy", "cream", _close_shop_popup, true, 16, Vector2(0, 52))
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arow.add_child(cancel_btn)
	var confirm_btn: Button = _make_styled_button("Xác nhận mua", "green", dispatch_action.bind("shop_confirm_offer", _shop_popup_ticket_id), can_buy, 16, Vector2(0, 52))
	confirm_btn.name = "ShopConfirmOfferButton"
	confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arow.add_child(confirm_btn)


func _render_shop_chest_popup(vb: VBoxContainer) -> void:
	var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
	var sm: Node = root.get_node_or_null("ShopManager") if root != null else null
	if sm == null:
		return
	var od: Dictionary = sm.call("get_offer_def", "chest_starter") as Dictionary
	var chk: Dictionary = sm.call("can_claim_starter_chest") as Dictionary
	var can_claim: bool = bool(chk.get("ok", false))
	var rew_cfg: Dictionary = od.get("rewards", {}) as Dictionary

	vb.add_child(_make_flow_label(str(od.get("display_name", "Rương tân thủ")), 22, HORIZONTAL_ALIGNMENT_CENTER, "4c2c1a", false))
	var ico: TextureRect = _make_shop_art_rect("chest_starter", 112.0)
	ico.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(ico)
	vb.add_child(_make_flow_label("Phần thưởng nhận ngay (miễn phí 1 lần):", 15, HORIZONTAL_ALIGNMENT_CENTER, "6e472b", false))

	var list_pc: PanelContainer = _make_panel_container("paper", 14, 14, 10)
	vb.add_child(list_pc)
	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 6)
	list_pc.get_node("Margin").add_child(rvb)

	var g_amt: int = int(rew_cfg.get("gems", 0))
	var sources := {}
	if g_amt > 0:
		var gr := HBoxContainer.new()
		gr.add_theme_constant_override("separation", 10)
		gr.add_child(_make_shop_art_rect("reward_gems", 36.0))
		sources["gems"] = gr.get_child(0)
		gr.add_child(_make_flow_label("+%d đá quý" % g_amt, 16, HORIZONTAL_ALIGNMENT_LEFT, "7a44a8", true))
		rvb.add_child(gr)
	for raw_t: Variant in (rew_cfg.get("tickets", []) as Array):
		if raw_t is Dictionary:
			var td: Dictionary = raw_t as Dictionary
			var tid: String = str(td.get("ticket_id", ""))
			var qty: int = int(td.get("quantity", 0))
			var tdef: Dictionary = sm.call("get_ticket_def", tid) as Dictionary
			var tr := HBoxContainer.new()
			tr.add_theme_constant_override("separation", 10)
			tr.add_child(_make_shop_art_rect(str(tdef.get("icon_id", tid)), 36.0))
			sources["ticket:" + tid] = tr.get_child(0)
			tr.add_child(_make_flow_label("×%d %s" % [qty, str(tdef.get("display_name", tid))], 16, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", true))
			rvb.add_child(tr)

	if not can_claim:
		vb.add_child(_make_flow_label(str(chk.get("reason", "Chưa thể nhận rương")), 14, HORIZONTAL_ALIGNMENT_CENTER, "b33b2e", true))

	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 12)
	vb.add_child(arow)
	var cancel_btn: Button = _make_styled_button("Đóng", "cream", _close_shop_popup, true, 16, Vector2(0, 52))
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arow.add_child(cancel_btn)
	var claim_btn: Button = _make_reward_button("Nhận ngay", "green", dispatch_action.bind("shop_confirm_chest", "chest_starter"), can_claim, 16, Vector2(0, 52))
	claim_btn.name = "ShopConfirmChestButton"
	claim_btn.set_meta("reward_sources", sources)
	claim_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arow.add_child(claim_btn)


func _render_buff_info_popup(vb: VBoxContainer) -> void:
	var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
	var bm_buff: Node = root.get_node_or_null("BuffManager") if root != null else null
	if bm_buff == null:
		return
	var g_rem: int = int(ceil(float(bm_buff.call("get_remaining_seconds", "gold"))))
	var h_rem: int = int(ceil(float(bm_buff.call("get_remaining_seconds", "heart"))))
	var is_festival: bool = (g_rem > 0 and h_rem > 0 and str(bm_buff.get("_gold_source")) == "buff_festival" and str(bm_buff.get("_heart_source")) == "buff_festival")
	var icon_id: String = "buff_festival" if is_festival else ("buff_sakura" if _buff_info_type == "heart" else "buff_tea")
	var title: String = "Lễ hội đèn lồng" if is_festival else ("Hương hoa anh đào" if _buff_info_type == "heart" else "Trà thịnh vượng")
	var desc: String = "Đang nhân đôi thu nhập xu và tim từ dịch vụ khách." if is_festival else ("Đang nhân đôi tim nhận được từ dịch vụ khách." if _buff_info_type == "heart" else "Đang nhân đôi thu nhập xu từ công trình và dịch vụ khách.")

	vb.add_child(_make_flow_label(title, 21, HORIZONTAL_ALIGNMENT_CENTER, "4c2c1a", false))
	var ico: TextureRect = _make_shop_art_rect(icon_id, 96.0)
	ico.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(ico)
	vb.add_child(_make_flow_label(desc, 15, HORIZONTAL_ALIGNMENT_CENTER, "6e472b", true))
	if g_rem > 0:
		vb.add_child(_make_flow_label("Xu x2 còn lại: %s" % _format_countdown_hms(g_rem), 16, HORIZONTAL_ALIGNMENT_CENTER, "a3620d", false))
	if h_rem > 0:
		vb.add_child(_make_flow_label("Tim x2 còn lại: %s" % _format_countdown_hms(h_rem), 16, HORIZONTAL_ALIGNMENT_CENTER, "c44558", false))
	vb.add_child(_make_flow_label("Hiệu ứng chỉ tính thời gian khi bạn đang chơi.", 13, HORIZONTAL_ALIGNMENT_CENTER, "755035", true))

	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 12)
	vb.add_child(arow)
	var close_b: Button = _make_styled_button("Đóng", "cream", _close_shop_popup, true, 16, Vector2(0, 50))
	close_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arow.add_child(close_b)
	var open_off: Button = _make_styled_button("Mở Ưu đãi", "green", func() -> void:
		_shop_popup_mode = ""
		shop_tab = 2
		show_page(10)
	, true, 16, Vector2(0, 50))
	open_off.name = "BuffInfoOpenOffersBtn"
	open_off.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arow.add_child(open_off)


# ==============================================================================
# D5.5.1 — RESORT PROGRESSION & EXPANSION UX HELPERS (ZERO PER-FRAME POLLING)
# ==============================================================================

func _make_req_status_dot(met: bool) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(18, 18)
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("4c9950") if met else Color("cf7c32")
	sb.corner_radius_top_left = 9
	sb.corner_radius_top_right = 9
	sb.corner_radius_bottom_left = 9
	sb.corner_radius_bottom_right = 9
	pc.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = "✓" if met else "·"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 12 if met else 14)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(lbl)
	return pc


func _make_a2_progress_bar(ratio: float, met: bool) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = 100.0
	pb.value = clampf(ratio * 100.0, 0.0, 100.0)
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 10)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color("ead9bc")
	bg_sb.border_color = Color("c4a67d")
	bg_sb.set_border_width_all(1)
	bg_sb.set_corner_radius_all(5)
	pb.add_theme_stylebox_override("background", bg_sb)

	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = Color("5aa45b") if met else Color("d9873c")
	fill_sb.set_corner_radius_all(5)
	pb.add_theme_stylebox_override("fill", fill_sb)
	return pb


func _make_req_progress_row(parent_vb: VBoxContainer, title: String, cur_val: int, req_val: int, met: bool) -> Dictionary:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 2)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent_vb.add_child(wrap)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(top)
	top.add_child(_make_req_status_dot(met))
	var t_lbl: Label = _make_flow_label(title, 13, HORIZONTAL_ALIGNMENT_LEFT, "5c3a22", false)
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t_lbl)
	var v_lbl: Label = _make_flow_label("%d / %d" % [cur_val, req_val], 13, HORIZONTAL_ALIGNMENT_RIGHT, "386c2a" if met else "b55622", false)
	v_lbl.clip_text = false
	v_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	top.add_child(v_lbl)

	var ratio: float = clampf(float(cur_val) / float(maxi(1, req_val)), 0.0, 1.0)
	var bar: ProgressBar = _make_a2_progress_bar(ratio, met)
	wrap.add_child(bar)
	return {"lbl": v_lbl, "bar": bar}


func _render_next_expansion_goal_banner(list: VBoxContainer) -> void:
	var pc: PanelContainer = _make_panel_container("cream", 16, 12, 10)
	pc.name = "NextExpansionGoalCard"
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(pc)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.get_node("Margin").add_child(vbox)

	vbox.add_child(_make_flow_label("Mục tiêu tiếp theo", 14, HORIZONTAL_ALIGNMENT_LEFT, "8a5a32", false))

	if next_goal_vm.is_empty() or bool(next_goal_vm.get("all_completed", false)):
		var done_row := HBoxContainer.new()
		done_row.add_theme_constant_override("separation", 8)
		vbox.add_child(done_row)
		done_row.add_child(_make_req_status_dot(true))
		done_row.add_child(_make_flow_label("Đã mở khóa toàn bộ công trình và khu vực!", 15, HORIZONTAL_ALIGNMENT_LEFT, "386c2a", true))
		_live_refs["next_goal_ref"] = {"all_completed": true, "target_id": ""}
		return

	var t_type: String = str(next_goal_vm.get("target_type", "building"))
	var t_id: String = str(next_goal_vm.get("target_id", ""))
	var t_name: String = str(next_goal_vm.get("display_name", t_id))
	var p_lbl_txt: String = str(next_goal_vm.get("primary_label", ""))
	var p_rat: float = clampf(float(next_goal_vm.get("primary_ratio", 0.0)), 0.0, 1.0)
	var can_act: bool = bool(next_goal_vm.get("can_act", false))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vbox.add_child(row)

	var thumb: Control = _make_facility_thumb(t_id, 54.0) if t_type == "building" else _make_icon_rect("map", 52.0)
	row.add_child(thumb)

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mid.add_theme_constant_override("separation", 4)
	row.add_child(mid)
	mid.add_child(_make_flow_label(t_name, 16, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", true))
	var cond_lbl: Label = _make_flow_label(p_lbl_txt, 13, HORIZONTAL_ALIGNMENT_LEFT, "386c2a" if can_act else "a8551a", true)
	mid.add_child(cond_lbl)
	var bar: ProgressBar = _make_a2_progress_bar(p_rat, can_act or p_rat >= 1.0)
	mid.add_child(bar)

	var view_btn: Button = _make_styled_button("Xem", "green" if can_act else "gold", _focus_expansion_goal.bind(t_type, t_id), true, 15, Vector2(90, 48))
	view_btn.name = "NextGoalViewBtn"
	view_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(view_btn)

	_live_refs["next_goal_ref"] = {
		"all_completed": false,
		"target_id": t_id,
		"lbl": cond_lbl,
		"bar": bar,
	}


func _focus_expansion_goal(target_type: String, target_id: String) -> void:
	if target_id.is_empty():
		return
	if target_type == "building":
		if page == 1 and build_subtab == 0:
			var sc: ScrollContainer = _live_refs.get("page1_scroll", null) as ScrollContainer
			var cards: Dictionary = _live_refs.get("page1_cards", {}) as Dictionary
			_apply_pending_card_focus(sc, cards.get(target_id, null))
		else:
			_pending_focus_target_type = "building"
			_pending_focus_target_id = target_id
			build_subtab = 0
			show_page(1)
	elif target_type == "zone":
		_pending_focus_target_type = "zone"
		_pending_focus_target_id = target_id
		show_page(9)


func _apply_pending_card_focus(sc: ScrollContainer, card_v: Variant) -> void:
	if not is_instance_valid(sc) or not (card_v is Control) or not is_instance_valid(card_v):
		return
	var card: Control = card_v as Control
	var target_y: int = maxi(0, int(card.position.y) - 12)
	sc.scroll_vertical = target_y
	if not bool(settings_vm.get("reduced_motion", false)) and get_tree() != null:
		card.modulate = Color(1.08, 1.04, 0.88, 1.0)
		var tw: Tween = create_tween()
		tw.tween_property(card, "modulate", Color.WHITE, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _has_unseen_build_red_dot() -> bool:
	for bid_v: Variant in (_expansion_readiness.get("affordable_buildings", []) as Array):
		if not _dismissed_red_dot_targets.has("b:" + str(bid_v)):
			return true
	return false


func _has_unseen_map_red_dot() -> bool:
	for zid_v: Variant in (_expansion_readiness.get("affordable_zones", []) as Array):
		if not _dismissed_red_dot_targets.has("z:" + str(zid_v)):
			return true
	return false


func _patch_expansion_red_dots_in_place() -> void:
	var bdot: Control = _live_refs.get("build_dot", null) as Control
	if is_instance_valid(bdot):
		bdot.visible = _has_unseen_build_red_dot()
	var mdot: Control = _live_refs.get("map_dot", null) as Control
	if is_instance_valid(mdot):
		mdot.visible = _has_unseen_map_red_dot()


func _sync_expansion_notifications(root: Node) -> void:
	if demo or root == null:
		return
	var rp: Node = root.get_node_or_null("ResortProgressionManager")
	var cur_ready: Dictionary = _expansion_readiness.get("prereq_ready", {}) as Dictionary

	# First snapshot after bind/save-load: seed silently so existing/legacy saves NEVER spam toasts!
	if not _expansion_seeded:
		_expansion_seeded = true
		_known_prereq_ready = cur_ready.duplicate(true)
		if rp != null and rp.has_method("mark_unlock_notification_seen"):
			for k0: Variant in cur_ready.keys():
				rp.call("mark_unlock_notification_seen", str(k0))
		return

	var newly_ready: Array[Dictionary] = []
	for raw_k: Variant in cur_ready.keys():
		var k: String = str(raw_k)
		if _known_prereq_ready.has(k):
			continue
		_known_prereq_ready[k] = true
		if rp != null and rp.has_method("is_unlock_notification_seen") and bool(rp.call("is_unlock_notification_seen", k)):
			continue
		if rp != null and rp.has_method("mark_unlock_notification_seen"):
			rp.call("mark_unlock_notification_seen", k)
		var parts: PackedStringArray = k.split(":", false, 1)
		if parts.size() == 2:
			newly_ready.append({
				"key": k,
				"type": "building" if parts[0] == "b" else "zone",
				"id": parts[1],
				"name": str(cur_ready[raw_k]),
			})

	# Also clear dismissed red dots for targets that are no longer affordable (e.g. player spent coins)
	var live_aff: Dictionary = {}
	for bid_a: Variant in (_expansion_readiness.get("affordable_buildings", []) as Array):
		live_aff["b:" + str(bid_a)] = true
	for zid_a: Variant in (_expansion_readiness.get("affordable_zones", []) as Array):
		live_aff["z:" + str(zid_a)] = true
	for dk: Variant in _dismissed_red_dot_targets.keys():
		if not live_aff.has(str(dk)):
			_dismissed_red_dot_targets.erase(dk)

	if not newly_ready.is_empty():
		var first: Dictionary = newly_ready[0]
		var verb: String = "xây" if str(first["type"]) == "building" else "mở"
		var msg: String = "Bạn đã có thể %s %s!" % [verb, str(first["name"])]
		if newly_ready.size() > 1:
			msg = "Bạn đã có thể %s %s (+%d mục tiêu khác)!" % [verb, str(first["name"]), newly_ready.size() - 1]
		_show_unlock_toast(msg, str(first["type"]), str(first["id"]), str(first["key"]))


func _show_unlock_toast(msg: String, target_type: String, target_id: String, dedupe_key: String) -> void:
	if canvas == null or not is_instance_valid(canvas):
		return
	if _unlock_toast_active_key == dedupe_key and is_instance_valid(_unlock_toast_panel) and _unlock_toast_panel.visible:
		return
	_unlock_toast_active_key = dedupe_key
	_unlock_toast_count_shown += 1

	if is_instance_valid(_unlock_toast_panel):
		_unlock_toast_panel.queue_free()
		_unlock_toast_panel = null

	var pc: PanelContainer = _make_panel_container("cream", 18, 12, 8)
	pc.name = "UnlockNotificationToast"
	pc.visible = not is_popup_open()
	# Give the wrapped label its available width before the first container sort.
	var toast_w: float = minf(640.0, BASE_W - 40.0)
	pc.custom_minimum_size = Vector2(toast_w, 68.0)
	pc.reset_size()
	pc.minimum_size_changed.connect(pc.reset_size, CONNECT_DEFERRED)
	pc.z_index = 90
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(pc)
	_unlock_toast_panel = pc

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.get_node("Margin").add_child(row)

	# Receptionist Bear portrait (Concept A2 asset)
	var bear_frame: PanelContainer = _make_panel_container("paper", 24, 2, 2)
	bear_frame.custom_minimum_size = Vector2(48, 48)
	bear_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bear_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bear_frame.get_node("Margin").add_child(_make_icon_rect("bear", 42.0))
	row.add_child(bear_frame)

	var text_vb := VBoxContainer.new()
	text_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_vb.add_theme_constant_override("separation", 2)
	text_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text_vb)
	text_vb.add_child(_make_flow_label(msg, 15, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", true))
	text_vb.add_child(_make_flow_label("Chạm để xem ngay", 12, HORIZONTAL_ALIGNMENT_LEFT, "386c2a", false))

	var tap_btn := Button.new()
	tap_btn.flat = true
	tap_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	tap_btn.pressed.connect(func() -> void:
		if is_instance_valid(_unlock_toast_panel):
			_unlock_toast_panel.queue_free()
			_unlock_toast_panel = null
		_unlock_toast_active_key = ""
		_focus_expansion_goal(target_type, target_id)
	)
	pc.add_child(tap_btn)

	# Position cleanly below TopHUDGroup inside safe area
	var top_y: float = (_top_group.position.y + 132.0) if is_instance_valid(_top_group) else 156.0
	pc.position = Vector2((BASE_W - toast_w) * 0.5, top_y)

	var am: Node = _bound_root.get_node_or_null("AudioManager") if _bound_root != null else null
	if am != null and am.has_method("play_ui_sfx"):
		am.call("play_ui_sfx", "ui_click")

	# Replacement, tap or HUD teardown also frees the timer with its panel.
	var timer := Timer.new()
	timer.one_shot = true
	timer.process_mode = Node.PROCESS_MODE_ALWAYS
	pc.add_child(timer)
	timer.timeout.connect(pc.queue_free)
	pc.tree_exiting.connect(_on_unlock_toast_exiting.bind(pc.get_instance_id()), CONNECT_ONE_SHOT)
	timer.start(3.0)


func _on_unlock_toast_exiting(panel_id: int) -> void:
	if is_instance_valid(_unlock_toast_panel) and _unlock_toast_panel.get_instance_id() == panel_id:
		_unlock_toast_panel = null
		_unlock_toast_active_key = ""


# ==============================================================================
# D5.5.2 — STAFF MASTERY UX (SỔ TAY NGHỀ)
# ==============================================================================

func _make_mastery_art_rect(icon_id: String, size_px: float) -> TextureRect:
	var tr := TextureRect.new()
	var sm_m: Node = _bound_root.get_node_or_null("StaffManager") if _bound_root != null else null
	var fpath: String = str(sm_m.call("get_mastery_asset_path", icon_id)) if (sm_m != null and sm_m.has_method("get_mastery_asset_path")) else ""
	tr.texture = StaffMasteryAssetRegistry.get_texture(icon_id, fpath)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tr.custom_minimum_size = Vector2(size_px, size_px)
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _try_patch_page2_in_place() -> bool:
	if not _patch_top_bar_in_place():
		return false
	if not _mastery_popup_staff_id.is_empty():
		# Patch hearts & confirm state in-place inside Mastery Detail popup
		var sm_m: Node = _bound_root.get_node_or_null("StaffManager") if _bound_root != null else null
		if sm_m == null or not sm_m.has_method("get_mastery_quote"):
			return false
		var q: Dictionary = sm_m.call("get_mastery_quote", _mastery_popup_staff_id) as Dictionary
		var h_lbl: Label = _live_refs.get("mastery_hearts_lbl", null) as Label
		var m_btn: Button = _live_refs.get("mastery_confirm_btn", null) as Button
		if is_instance_valid(h_lbl):
			h_lbl.text = str(q.get("hearts_balance_str", "0"))
		if is_instance_valid(m_btn):
			var want_en: bool = bool(q.get("can_promote", false)) and _mastery_preview_rank == int(q.get("next_rank", 0))
			if want_en != (not m_btn.disabled):
				return false
		return true

	var p2_refs: Dictionary = _live_refs.get("page2_staff", {}) as Dictionary
	if p2_refs.size() != staff_vm.size():
		return false
	var sm_mgr: Node = _bound_root.get_node_or_null("StaffManager") if _bound_root != null else null
	for s: Dictionary in staff_vm:
		var sid: String = str(s.get("staff_id", ""))
		var rec: Dictionary = p2_refs.get(sid, {}) as Dictionary
		if rec.is_empty():
			return false
		if int(s.get("level", 1)) != int(rec.get("lvl", 0)) or int(s.get("mastery_rank", 0)) != int(rec.get("rank", -1)):
			return false
		if str(rec.get("mode", "")) == "upgrade":
			var btn: Button = rec.get("btn", null) as Button
			if not is_instance_valid(btn):
				return false
			var can_up: bool = sm_mgr != null and bool(sm_mgr.call("can_upgrade_staff", sid))
			if can_up != (not btn.disabled):
				btn.disabled = not can_up
	return true


func _open_mastery_popup(staff_id: String) -> void:
	if staff_id.is_empty():
		return
	_save_current_scroll()
	_mastery_popup_staff_id = staff_id
	_mastery_just_promoted_rank = 0
	var sm_m: Node = _bound_root.get_node_or_null("StaffManager") if _bound_root != null else null
	if sm_m != null and sm_m.has_method("get_mastery_quote"):
		var q: Dictionary = sm_m.call("get_mastery_quote", staff_id) as Dictionary
		var nr: int = int(q.get("next_rank", 0))
		_mastery_preview_rank = nr if nr > 0 else int(q.get("current_rank", 1))
	else:
		_mastery_preview_rank = 1
	_hud_structure_dirty = true
	if _bound_root != null and not demo:
		refresh(_bound_root)
	else:
		render(false)


func _close_mastery_popup() -> void:
	_mastery_popup_staff_id = ""
	_mastery_preview_rank = 0
	_mastery_just_promoted_rank = 0
	_hud_structure_dirty = true
	if _bound_root != null and not demo:
		refresh(_bound_root)
	else:
		render(false)


func _select_mastery_preview_rank(rk: int) -> void:
	_mastery_preview_rank = rk
	_mastery_just_promoted_rank = 0
	_hud_structure_dirty = true
	render(false)


func _render_mastery_detail_popup(parent_layer: Control) -> void:
	if _mastery_popup_staff_id.is_empty() or _bound_root == null:
		return
	var sm_m: Node = _bound_root.get_node_or_null("StaffManager")
	if sm_m == null or not sm_m.has_method("get_mastery_quote"):
		return
	var q: Dictionary = sm_m.call("get_mastery_quote", _mastery_popup_staff_id) as Dictionary
	var staff_d: Dictionary = sm_m.call("get_staff", _mastery_popup_staff_id) as Dictionary
	var ranks_list: Array = sm_m.call("get_mastery_ranks") as Array
	if not bool(q.get("valid", false)):
		return

	var overlay := Control.new()
	overlay.name = "MasteryPopupOverlay"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	parent_layer.add_child(overlay)
	_mastery_popup_overlay = overlay

	var shade := ColorRect.new()
	_put(overlay, shade, -2000, -2000, 4720, 5280)
	shade.color = Color("1e120baa")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_hit(overlay, -2000, -2000, 4720, 5280, _close_mastery_popup, true)

	var pw: float = minf(660.0, BASE_W - 36.0)
	var pc := PanelContainer.new()
	pc.name = "MasteryDetailPopup"
	pc.add_theme_stylebox_override("panel", _make_box_style("panel", 20))
	pc.custom_minimum_size = Vector2(pw, 0)
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(pc)

	var mc := MarginContainer.new()
	mc.add_theme_constant_override("margin_left", 18)
	mc.add_theme_constant_override("margin_right", 18)
	mc.add_theme_constant_override("margin_top", 16)
	mc.add_theme_constant_override("margin_bottom", 16)
	pc.add_child(mc)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	mc.add_child(vb)

	# 1. Header: Portrait + Role Badge + Name + Close button
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	vb.add_child(hdr)

	var av: PanelContainer = _make_panel_container("cream", 14, 4, 4)
	av.custom_minimum_size = Vector2(72, 72)
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	av.get_node("Margin").add_child(_make_icon_rect(str(STAFF_ICONS.get(_mastery_popup_staff_id, "friends")), 62.0))
	hdr.add_child(av)

	var role_ico: String = str(q.get("role_icon", ""))
	if not role_ico.is_empty():
		hdr.add_child(_make_mastery_art_rect(role_ico, 52.0))

	var hvb := VBoxContainer.new()
	hvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hvb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hvb.add_theme_constant_override("separation", 2)
	hdr.add_child(hvb)
	hvb.add_child(_make_flow_label(str(staff_d.get("display_name", _mastery_popup_staff_id)), 19, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", true))
	hvb.add_child(_make_flow_label("Chuyên môn: %s" % str(q.get("role_label", "")), 14, HORIZONTAL_ALIGNMENT_LEFT, "7a502d", true))

	var close_btn: Button = _make_styled_button("Đóng", "cream", _close_mastery_popup, true, 14, Vector2(82, 42))
	close_btn.name = "MasteryCloseBtn"
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(close_btn)

	# 2. Scope & Bonus summary card
	var cur_rank: int = int(q.get("current_rank", 0))
	var next_rank: int = int(q.get("next_rank", 0))
	var is_max: bool = bool(q.get("is_max_rank", false))
	var cur_pct: float = float(q.get("current_bonus_pct", 0.0))
	var next_pct: float = float(q.get("next_bonus_pct", cur_pct))
	var scopes: Array = q.get("scope_labels", []) as Array

	var sum_pc: PanelContainer = _make_panel_container("paper", 14, 12, 10)
	vb.add_child(sum_pc)
	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 4)
	sum_pc.get_node("Margin").add_child(svb)
	svb.add_child(_make_flow_label("Dịch vụ áp dụng: %s" % (", ".join(scopes) if not scopes.is_empty() else "—"), 14, HORIZONTAL_ALIGNMENT_LEFT, "5c3a22", true))
	var bonus_txt: String = ("Thưởng xu dịch vụ: +%.0f%% (Tối đa)" % cur_pct) if is_max else ("Thưởng xu dịch vụ: +%.0f%% → +%.0f%%" % [cur_pct, next_pct])
	svb.add_child(_make_flow_label(bonus_txt, 15, HORIZONTAL_ALIGNMENT_LEFT, "2c6e3b", true))

	var bal_row := HBoxContainer.new()
	bal_row.add_theme_constant_override("separation", 6)
	svb.add_child(bal_row)
	bal_row.add_child(_make_flow_label("Tim đang có:", 14, HORIZONTAL_ALIGNMENT_LEFT, "6e472b", false))
	bal_row.add_child(_make_mastery_art_rect("ui_heart", 22.0))
	var bal_lbl: Label = _make_flow_label(str(q.get("hearts_balance_str", "0")), 15, HORIZONTAL_ALIGNMENT_LEFT, "b83b56", false)
	bal_row.add_child(bal_lbl)
	_live_refs["mastery_hearts_lbl"] = bal_lbl

	# 3. 6 Rank Medals in 3x2 grid (tap to preview; achieved=full color, next=gold border, future=dimmed)
	var grid := GridContainer.new()
	grid.name = "MasteryRankGrid"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(grid)

	if _mastery_preview_rank <= 0:
		_mastery_preview_rank = next_rank if next_rank > 0 else cur_rank
	var preview_def: Dictionary = {}

	for raw_rk: Variant in ranks_list:
		var rkd: Dictionary = raw_rk as Dictionary
		var rnum: int = int(rkd.get("rank", 1))
		var rlbl: String = str(rkd.get("label", ""))
		var rico: String = str(rkd.get("icon", ""))
		var rpct: float = float(rkd.get("total_service_bonus_pct", 0.0))
		if rnum == _mastery_preview_rank:
			preview_def = rkd

		var is_achieved: bool = rnum <= cur_rank
		var is_next: bool = (not is_max) and rnum == next_rank
		var is_selected: bool = rnum == _mastery_preview_rank

		var cell := PanelContainer.new()
		cell.name = "MasteryRankCell_%d" % rnum
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color("fff9ec") if is_achieved else (Color("fff3d4") if is_next else Color("efe3ce"))
		csb.border_color = Color("d9982b") if (is_next or is_selected) else (Color("6da868") if is_achieved else Color("c7b296"))
		csb.set_border_width_all(3 if (is_next or is_selected) else 1)
		csb.set_corner_radius_all(14)
		cell.add_theme_stylebox_override("panel", csb)
		grid.add_child(cell)

		var cm := MarginContainer.new()
		cm.add_theme_constant_override("margin_left", 6)
		cm.add_theme_constant_override("margin_right", 6)
		cm.add_theme_constant_override("margin_top", 6)
		cm.add_theme_constant_override("margin_bottom", 6)
		cell.add_child(cm)

		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 3)
		cvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cm.add_child(cvb)

		var medal: TextureRect = _make_mastery_art_rect(rico, 60.0)
		medal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if not is_achieved and not is_next:
			medal.modulate = Color(0.55, 0.50, 0.45, 0.70)
		cvb.add_child(medal)
		if rnum == _mastery_just_promoted_rank and not bool(settings_vm.get("reduced_motion", false)) and get_tree() != null:
			medal.pivot_offset = Vector2(30, 30)
			medal.scale = Vector2(0.75, 0.75)
			var tw_m: Tween = create_tween()
			tw_m.tween_property(medal, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

		cvb.add_child(_make_flow_label("Bậc %d · %s" % [rnum, rlbl], 13, HORIZONTAL_ALIGNMENT_CENTER, "4c2c1a" if (is_achieved or is_next) else "8c765c", false))
		cvb.add_child(_make_flow_label("+%.0f%% xu dịch vụ" % rpct, 12, HORIZONTAL_ALIGNMENT_CENTER, "2c6e3b" if is_achieved else "7a5538", false))

		var tap := Button.new()
		tap.flat = true
		tap.set_anchors_preset(Control.PRESET_FULL_RECT)
		tap.pressed.connect(_select_mastery_preview_rank.bind(rnum))
		cell.add_child(tap)

	# 4. Selected preview info + Single-tap Promote confirmation (never hold-to-buy!)
	if is_max:
		var max_pc: PanelContainer = _make_panel_container("cream", 14, 12, 10)
		vb.add_child(max_pc)
		max_pc.get_node("Margin").add_child(_make_flow_label("Đã đạt Thái dương (+%.0f%% xu dịch vụ)" % cur_pct, 16, HORIZONTAL_ALIGNMENT_CENTER, "2c6e3b", true))
	else:
		var pv_num: int = int(preview_def.get("rank", next_rank))
		var pv_lbl: String = str(preview_def.get("label", q.get("next_rank_label", "")))
		var pv_cost: int = int(preview_def.get("cost_hearts", q.get("cost_hearts", 0)))
		var pv_pct: float = float(preview_def.get("total_service_bonus_pct", next_pct))
		var is_pv_next: bool = (pv_num == next_rank)

		var foot_pc: PanelContainer = _make_panel_container("cream", 14, 12, 10)
		vb.add_child(foot_pc)
		var fvb := VBoxContainer.new()
		fvb.add_theme_constant_override("separation", 6)
		foot_pc.get_node("Margin").add_child(fvb)

		var cost_row := HBoxContainer.new()
		cost_row.add_theme_constant_override("separation", 6)
		fvb.add_child(cost_row)
		var pv_title: Label = _make_flow_label("Bậc %d · %s (+%.0f%% xu dịch vụ)" % [pv_num, pv_lbl, pv_pct], 15, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", true)
		pv_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cost_row.add_child(pv_title)
		cost_row.add_child(_make_mastery_art_rect("ui_heart", 22.0))
		cost_row.add_child(_make_flow_label(fmt_num(pv_cost), 15, HORIZONTAL_ALIGNMENT_RIGHT, "b83b56", false))

		var can_buy_now: bool = is_pv_next and bool(q.get("can_promote", false))
		var hint_txt: String = ""
		if pv_num <= cur_rank:
			hint_txt = "Bậc này đã hoàn thành."
		elif not is_pv_next:
			hint_txt = "Cần đạt bậc %d trước khi đào tạo bậc này." % next_rank
		elif not bool(q.get("can_promote", false)):
			hint_txt = str(q.get("reason", "Chưa đủ tim"))
		if not hint_txt.is_empty():
			fvb.add_child(_make_flow_label(hint_txt, 13, HORIZONTAL_ALIGNMENT_LEFT, "b33b2e" if (is_pv_next and not can_buy_now) else "7a5538", true))

		var confirm_btn: Button = _make_styled_button("Đào tạo bậc %d" % next_rank, "green", dispatch_action.bind("staff_promote_mastery", _mastery_popup_staff_id, cur_rank), can_buy_now, 16, Vector2(0, 52))
		confirm_btn.name = "MasteryConfirmBtn"
		confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fvb.add_child(confirm_btn)
		_live_refs["mastery_confirm_btn"] = confirm_btn

	# Center popup cleanly inside canvas
	pc.position = Vector2((BASE_W - pw) * 0.5, 170.0)


# ==============================================================================
# D5.5.3 SỔ DẤU SUỐI NÓNG (30-DAY CUMULATIVE ATTENDANCE STAMP BOOK) UI
# ==============================================================================

func _make_attendance_art_rect(asset_id: String, size_px: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = "AttArt_" + asset_id
	tr.texture = AttendanceAssetRegistry.get_texture(asset_id)
	tr.custom_minimum_size = Vector2(size_px, size_px)
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _close_attendance_popup() -> void:
	_attendance_popup_open = false
	_attendance_just_claimed_day = 0
	_attendance_countdown_lbl = null
	_attendance_overlay = null
	_hud_structure_dirty = true
	var am: Node = _bound_root.get_node_or_null("AudioManager") if _bound_root != null else null
	if am != null and am.has_method("play_ui_sfx"):
		am.call("play_ui_sfx", "ui_modal_close")
	if not demo and _bound_root != null:
		refresh(_bound_root)
	else:
		render(false)


func _select_attendance_preview_day(day: int) -> void:
	if _attendance_preview_day == day:
		return
	_attendance_preview_day = clampi(day, 1, 30)
	_attendance_just_claimed_day = 0
	_hud_structure_dirty = true
	var am: Node = _bound_root.get_node_or_null("AudioManager") if _bound_root != null else null
	if am != null and am.has_method("play_ui_sfx"):
		am.call("play_ui_sfx", "ui_click")
	if not demo and _bound_root != null:
		refresh(_bound_root)
	else:
		render(false)


func _add_attendance_entry_card(list: VBoxContainer, att_vm: Dictionary, narrow_layout: bool) -> void:
	## Entry card placed at the top of Tiệm Tanuki -> Quà tặng tab (always accessible even without ads).
	var can_claim: bool = bool(att_vm.get("can_claim_today", false))
	var claimed_cnt: int = int(att_vm.get("claimed_count", 0))
	var cycle_num: int = int(att_vm.get("cycle_id", 1))
	var next_day: int = int(att_vm.get("next_day", 1))
	var completed_today: bool = bool(att_vm.get("cycle_completed_today", false))
	var local_hr: String = str(att_vm.get("local_reset_label", "07:00"))
	var next_preview: Dictionary = att_vm.get("next_preview", {}) as Dictionary

	var card: PanelContainer = _make_panel_container("gold" if can_claim else "paper", 18, 14, 12)
	card.name = "AttendanceEntryCard"
	list.add_child(card)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	outer.mouse_filter = Control.MOUSE_FILTER_PASS
	card.get_node("Margin").add_child(outer)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	outer.add_child(row)

	var art_wrap := Control.new()
	art_wrap.custom_minimum_size = Vector2(92, 92)
	art_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(art_wrap)

	var cal_tr: TextureRect = _make_attendance_art_rect("calendar", 92.0)
	cal_tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	art_wrap.add_child(cal_tr)

	if can_claim:
		var rdot := _skin(art_wrap, "rose", 70, 0, 22, 22)
		rdot.name = "AttendanceEntryRedDot"
		_label(rdot, "!", 0, -2, 22, 22, 14, true)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 3)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(title_row)

	title_row.add_child(_make_flow_label("Sổ dấu suối nóng", 19, HORIZONTAL_ALIGNMENT_LEFT, "462615", true))
	var prog_txt: String = "Hoàn tất 30/30" if completed_today else "%d/30" % claimed_cnt
	title_row.add_child(_make_shop_soft_badge(prog_txt, "4ea688" if can_claim else "efe0c4", "3c826a" if can_claim else "c2a37c", "fffdf8" if can_claim else "6e4c2e", 12))

	if can_claim:
		var r_parts: PackedStringArray = PackedStringArray()
		for ri: Variant in (next_preview.get("items", []) as Array):
			if ri is Dictionary:
				r_parts.append(str((ri as Dictionary).get("label", "")))
		var r_txt: String = ", ".join(r_parts) if not r_parts.is_empty() else "Quà hôm nay đã sẵn sàng"
		info.add_child(_make_flow_label("Ngày %d: %s" % [next_day, r_txt], 15, HORIZONTAL_ALIGNMENT_LEFT, "2f6e57", true))
		info.add_child(_make_flow_label("Chu kỳ %d  •  Nhận 1 dấu mỗi ngày" % cycle_num, 13, HORIZONTAL_ALIGNMENT_LEFT, "755035", true))
	elif completed_today:
		info.add_child(_make_flow_label("Đã nhận Rương Ngày 30 hôm nay!", 15, HORIZONTAL_ALIGNMENT_LEFT, "2f6e57", true))
		info.add_child(_make_flow_label("Chu kỳ %d mở lúc %s giờ địa phương" % [cycle_num + 1, local_hr], 13, HORIZONTAL_ALIGNMENT_LEFT, "755035", true))
	else:
		info.add_child(_make_flow_label("Đã nhận dấu hôm nay", 15, HORIZONTAL_ALIGNMENT_LEFT, "7a5634", true))
		info.add_child(_make_flow_label("Làm mới lúc %s giờ địa phương" % local_hr, 13, HORIZONTAL_ALIGNMENT_LEFT, "755035", true))

	var open_btn: Button = _make_styled_button(
		"Nhận dấu" if can_claim else "Mở sổ",
		"green" if can_claim else "cream",
		dispatch_action.bind("attendance_open", ""),
		true,
		16,
		Vector2(120, 52)
	)
	open_btn.name = "AttendanceOpenBtn"
	open_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if narrow_layout:
		open_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		outer.add_child(open_btn)
	else:
		row.add_child(open_btn)


func _render_attendance_popup(parent: Control) -> void:
	## 30-day cumulative Stamp Book modal: mascot header, 5x6 scrollable grid, fixed bottom action bar inside safe area.
	var root: Node = _bound_root if _bound_root != null else (get_tree().root if get_tree() != null else null)
	var att_mgr: Node = root.get_node_or_null("AttendanceManager") if root != null else null
	if att_mgr == null or not att_mgr.has_method("get_view_model"):
		_attendance_popup_open = false
		return
	var vm: Dictionary = att_mgr.call("get_view_model") as Dictionary
	var cells: Array = vm.get("days", []) as Array
	var can_claim: bool = bool(vm.get("can_claim_today", false))
	var claimed_cnt: int = int(vm.get("claimed_count", 0))
	var cycle_num: int = int(vm.get("cycle_id", 1))
	var next_day: int = int(vm.get("next_day", 1))
	var completed_today: bool = bool(vm.get("cycle_completed_today", false))
	var rem_sec: int = int(vm.get("reset_seconds", 0))
	var local_hr: String = str(vm.get("local_reset_label", "07:00"))
	var today_preview: Dictionary = vm.get("next_preview", {}) as Dictionary

	if _attendance_preview_day < 1 or _attendance_preview_day > 30:
		_attendance_preview_day = 30 if completed_today else clampi(next_day, 1, 30)

	var cw: float = maxf(BASE_W, canvas.size.x) if canvas != null else BASE_W
	var ch: float = maxf(BASE_H, canvas.size.y) if canvas != null else BASE_H

	var overlay := Control.new()
	overlay.name = "AttendancePopupOverlay"
	overlay.position = Vector2.ZERO
	overlay.size = Vector2(cw, ch)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(overlay)
	_attendance_overlay = overlay

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.08, 0.05, 0.03, 0.58)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)

	var pw: float = minf(668.0, cw - 24.0)
	var ph := minf(1140.0, ch - 140.0)
	var pc: PanelContainer = _make_panel_container("panel", 24, 16, 14)
	pc.name = "AttendancePopupPanel"
	pc.position = Vector2((cw - pw) * 0.5, maxf(120.0, (ch - ph) * 0.5))
	pc.size = Vector2(pw, ph)
	pc.custom_minimum_size = Vector2(pw, ph)
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(pc)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 10)
	pc.get_node("Margin").add_child(vb)

	# 1. Header (Mascot + Title + Cycle/Progress + Close)
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	vb.add_child(hdr)

	var mascot_tr: TextureRect = _make_attendance_art_rect("mascot", 76.0)
	hdr.add_child(mascot_tr)

	var hcol := VBoxContainer.new()
	hcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hcol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hcol.add_theme_constant_override("separation", 2)
	hdr.add_child(hcol)
	hcol.add_child(_make_flow_label("Sổ dấu suối nóng", 22, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a", false))
	var sub_hdr: String = "Chu kỳ %d  •  %d/30 dấu" % [cycle_num, claimed_cnt]
	if completed_today:
		sub_hdr += " (Hoàn tất!)"
	hcol.add_child(_make_flow_label(sub_hdr, 16, HORIZONTAL_ALIGNMENT_LEFT, "755035", false))
	hcol.add_child(_make_flow_label("Bỏ lỡ ngày không mất tiến độ • Tối đa 1 dấu/ngày", 15, HORIZONTAL_ALIGNMENT_LEFT, "8a6648", true))

	var close_btn: Button = _make_styled_button("✕", "rose", _close_attendance_popup, true, 18, Vector2(48, 48))
	close_btn.name = "AttendanceCloseBtn"
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	hdr.add_child(close_btn)

	# 2. Scrollable 5x6 Stamp Grid (auto-scrolls to today on open)
	var sc := ScrollContainer.new()
	sc.name = "AttendanceGridScroll"
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.follow_focus = false
	vb.add_child(sc)

	var gwrap := MarginContainer.new()
	gwrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gwrap.add_theme_constant_override("margin_right", 0)
	gwrap.add_theme_constant_override("margin_bottom", 2)
	sc.add_child(gwrap)

	var grid := GridContainer.new()
	grid.name = "AttendanceGrid"
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	gwrap.add_child(grid)

	var target_scroll_cell: Control = null
	var focus_day := _attendance_preview_day

	for raw_c: Variant in cells:
		if not (raw_c is Dictionary):
			continue
		var cd: Dictionary = raw_c as Dictionary
		var d: int = int(cd.get("day", 1))
		var st_s: String = str(cd.get("state", "locked"))
		var is_claimed: bool = (st_s == "claimed")
		var is_today: bool = (st_s == "today")
		var is_milestone: bool = bool(cd.get("is_milestone", false))
		var is_final: bool = bool(cd.get("is_chest", false))
		var is_sel: bool = (d == _attendance_preview_day)
		var icon_id: String = str(cd.get("icon", "reward_gold"))
		var short_lbl: String = str(cd.get("short_tag", ""))

		var cell := PanelContainer.new()
		cell.name = "AttendanceDayCell_%d" % d
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.custom_minimum_size = Vector2(0, 110)
		var csb := StyleBoxFlat.new()
		if is_sel:
			csb.bg_color = Color("fff6d9")
			csb.border_color = Color("39846d")
			csb.set_border_width_all(3)
		elif is_today:
			csb.bg_color = Color("fff3cf")
			csb.border_color = Color("d99422")
			csb.set_border_width_all(3)
		elif is_claimed:
			csb.bg_color = Color("eef5df")
			csb.border_color = Color("6b9c5b")
			csb.set_border_width_all(2)
		elif is_final or is_milestone:
			csb.bg_color = Color("faebd0")
			csb.border_color = Color("c9934c")
			csb.set_border_width_all(2)
		else:
			csb.bg_color = Color("f6ead4")
			csb.border_color = Color("c7b090")
			csb.set_border_width_all(1)
		csb.set_corner_radius_all(12)
		csb.content_margin_left = 4
		csb.content_margin_right = 4
		csb.content_margin_top = 4
		csb.content_margin_bottom = 4
		cell.add_theme_stylebox_override("panel", csb)
		grid.add_child(cell)
		if d == focus_day:
			target_scroll_cell = cell

		var cvb := VBoxContainer.new()
		cvb.alignment = BoxContainer.ALIGNMENT_CENTER
		cvb.add_theme_constant_override("separation", 0)
		cvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(cvb)

		# Top row: Day number (left) + status badge (right) — never covers icon or day label!
		var top_r := HBoxContainer.new()
		top_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(top_r)
		var day_lbl: Label = _make_flow_label("Ngày %d" % d, 14, HORIZONTAL_ALIGNMENT_LEFT, "4c2c1a" if (is_today or is_claimed) else "7a5a3c", false)
		day_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_r.add_child(day_lbl)

		var status := "claimed" if is_claimed else ("today" if is_today else "lock")
		var badge := _make_attendance_art_rect(status, 24)
		badge.name = "CellStatusIcon_%d" % d
		top_r.add_child(badge)

		# Center: Reward artwork (never stretched)
		var art_ico: TextureRect = _make_attendance_art_rect(icon_id, 72.0)
		art_ico.name = "CellRewardIcon_%d" % d
		art_ico.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if st_s == "locked" and not is_sel:
			art_ico.modulate = Color(0.94, 0.92, 0.90, 1.0)
		cvb.add_child(art_ico)

		# Bottom: concise value label
		var s_col: String = "2c6e3b" if is_claimed else ("9a5612" if is_today else "6e523a")
		var sh_lbl: Label = _make_flow_label(short_lbl, 14 if short_lbl.length() < 13 else 13, HORIZONTAL_ALIGNMENT_CENTER, s_col, false)
		cvb.add_child(sh_lbl)

		# Stamp drop overlay animation (position + alpha only, 0.30s, never stretches sprite!)
		if is_claimed and d == _attendance_just_claimed_day:
			var stamp_fx: TextureRect = _make_attendance_art_rect("stamp", 56.0)
			stamp_fx.name = "AttendanceStampDropFX"
			stamp_fx.set_anchors_preset(Control.PRESET_CENTER)
			stamp_fx.offset_left = -28.0
			stamp_fx.offset_right = 28.0
			stamp_fx.offset_top = -28.0
			stamp_fx.offset_bottom = 28.0
			cell.add_child(stamp_fx)
			if not bool(settings_vm.get("reduced_motion", false)) and get_tree() != null:
				stamp_fx.modulate.a = 0.0
				stamp_fx.offset_top = -54.0
				stamp_fx.offset_bottom = 2.0
				var tw_st: Tween = stamp_fx.create_tween()
				tw_st.tween_property(stamp_fx, "modulate:a", 0.92, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				tw_st.parallel().tween_property(stamp_fx, "offset_top", -28.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				tw_st.parallel().tween_property(stamp_fx, "offset_bottom", 28.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

		var tap := Button.new()
		tap.flat = true
		tap.set_anchors_preset(Control.PRESET_FULL_RECT)
		tap.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tap.pressed.connect(_select_attendance_preview_day.bind(d))
		cell.add_child(tap)

	if target_scroll_cell != null:
		call_deferred("_scroll_attendance_grid_to_cell", sc, target_scroll_cell)

	# 3. Fixed Bottom Action Area (always visible inside safe area, never scrolls off-screen)
	var foot: PanelContainer = _make_panel_container("cream", 16, 14, 10)
	foot.name = "AttendanceFooterBar"
	vb.add_child(foot)
	var fvb := VBoxContainer.new()
	fvb.add_theme_constant_override("separation", 5)
	foot.get_node("Margin").add_child(fvb)

	var sel_preview: Dictionary = att_mgr.call("get_day_reward_preview", _attendance_preview_day) as Dictionary
	var sel_title: String = "Ngày %d" % _attendance_preview_day
	if _attendance_preview_day == 30:
		sel_title += " · Rương tổng kết"
	elif _attendance_preview_day in [7, 14, 21, 28]:
		sel_title += " · Mốc tuần %d" % int(_attendance_preview_day / 7)
	elif can_claim and _attendance_preview_day == next_day:
		sel_title += " · Quà hôm nay"
	elif _attendance_preview_day <= claimed_cnt:
		sel_title += " · Đã đóng dấu"
	else:
		sel_title += " · Xem trước"
	var items: Array = sel_preview.get("items", [])
	var multiple := items.size() > 1
	var summary := HBoxContainer.new()
	summary.name = "AttendancePreview"
	summary.add_theme_constant_override("separation", 12)
	if multiple:
		fvb.add_child(_make_flow_label(sel_title, 18, HORIZONTAL_ALIGNMENT_CENTER))
	fvb.add_child(summary)
	var sources := {}
	for item: Dictionary in items:
		var entry := HBoxContainer.new()
		entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if multiple and item.kind == "coins_seconds":
			entry.size_flags_stretch_ratio = 1.25
		elif multiple and item.kind in ["gems", "hearts"]:
			entry.size_flags_stretch_ratio = 0.75
		entry.add_theme_constant_override("separation", 6)
		summary.add_child(entry)
		var icon := _make_attendance_art_rect(item.icon_id, 54 if multiple else 80)
		entry.add_child(icon)
		if _attendance_preview_day == next_day:
			sources[_fx.key(item)] = icon
		var description := VBoxContainer.new()
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		description.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		entry.add_child(description)
		if not multiple:
			description.add_child(_make_flow_label(sel_title, 18, HORIZONTAL_ALIGNMENT_LEFT, "64432c"))
		var color := _shop_resource_color_hex(_fx.key(item))
		var label := _make_flow_label(item.label, 16 if multiple else 22, HORIZONTAL_ALIGNMENT_LEFT, color, true)
		label.name = "RewardDescription"
		description.add_child(label)

	if can_claim:
		var claim_ok: bool = bool(today_preview.get("valid", false))
		var q_sig: String = str(today_preview.get("quote_sig", ""))
		if not claim_ok:
			fvb.add_child(_make_flow_label(str(today_preview.get("reason", "Chưa thể nhận dấu lúc này")), 13, HORIZONTAL_ALIGNMENT_LEFT, "b33b2e", true))
		var btn_txt: String = "Nhận dấu hôm nay (Ngày %d)" % next_day
		var claim_btn: Button = _make_reward_button(btn_txt, "green", dispatch_action.bind("attendance_claim", str(next_day), q_sig), claim_ok, 17, Vector2(0, 54))
		claim_btn.name = "AttendanceClaimBtn"
		claim_btn.set_meta("reward_sources", sources)
		claim_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fvb.add_child(claim_btn)
		_attendance_countdown_lbl = null
	else:
		var done_btn: Button = _make_styled_button("Đã nhận hôm nay", "muted", Callable(), false, 16, Vector2(0, 54))
		done_btn.name = "AttendanceClaimBtn"
		done_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fvb.add_child(done_btn)
		var cd_lbl: Label = _make_flow_label("Làm mới sau %s  •  %s giờ địa phương" % [_format_countdown_hms(rem_sec), local_hr], 15, HORIZONTAL_ALIGNMENT_CENTER, "755035", false)
		cd_lbl.name = "AttendanceCountdownLabel"
		fvb.add_child(cd_lbl)
		_attendance_countdown_lbl = cd_lbl

	_sync_shop_cooldown_timer()


func _scroll_attendance_grid_to_cell(sc: ScrollContainer, cell: Control) -> void:
	if sc == null or not is_instance_valid(sc) or cell == null or not is_instance_valid(cell):
		return
	sc.ensure_control_visible(cell)
