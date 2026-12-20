extends Node

## Phase 4.5 Event-Driven 10-Step Tutorial & First-Time Experience Manager.
## Extends existing TutorialManager (no duplicate system).
## Steps:
##  0. WELCOME              - Chào mừng đến Yumori
##  1. CAMERA_PAN_ZOOM      - Hướng dẫn kéo và zoom camera
##  2. INTRODUCE_RECEPTION  - Giới thiệu quầy lễ tân
##  3. OBSERVE_ONSEN        - Quan sát khách sử dụng Onsen
##  4. FIRST_REVENUE        - Nhận doanh thu đầu tiên
##  5. UPGRADE_BUILDING     - Nâng cấp công trình
##  6. OPEN_COLLECTION      - Khám phá sổ sưu tập động vật
##  7. INTRODUCE_QUESTS     - Giới thiệu nhiệm vụ
##  8. GUIDE_DECOR          - Hướng dẫn trang trí
##  9. COMPLETED            - Hoàn thành tutorial
##
## Guarantees:
##  - Advances strictly on real player/gameplay events; never repeats already-completed actions.
##  - Soft-lock proof (never traps player if coins insufficient, building upgrading, or modal closed).
##  - Persists & restores accurately; never restarts for existing completed players.

signal tutorial_step_changed(step: int, step_name: String)
signal tutorial_focus_requested(target_key: String)
signal tutorial_step_fallback_ready(step: int)
signal tutorial_finished(skipped: bool)

const STEP_FALLBACK_DELAY_SEC: float = 10.0

enum Step {
	WELCOME = 0,
	CAMERA_PAN_ZOOM = 1,
	INTRODUCE_RECEPTION = 2,
	OBSERVE_ONSEN = 3,
	FIRST_REVENUE = 4,
	UPGRADE_BUILDING = 5,
	OPEN_COLLECTION = 6,
	INTRODUCE_QUESTS = 7,
	GUIDE_DECOR = 8,
	COMPLETED = 9,
}

const STEP_NAMES: Array[String] = [
	"WELCOME",
	"CAMERA_PAN_ZOOM",
	"INTRODUCE_RECEPTION",
	"OBSERVE_ONSEN",
	"FIRST_REVENUE",
	"UPGRADE_BUILDING",
	"OPEN_COLLECTION",
	"INTRODUCE_QUESTS",
	"GUIDE_DECOR",
	"COMPLETED",
]

## Step metadata for Bear Receptionist guided presentation:
##  text: Vietnamese guide prompt
##  focus: world camera target ("reception", "main_onsen", or "")
##  highlight_nav: bottom nav index (0=Xây dựng, 2=Sổ khách, 3=Nhiệm vụ, -1=none)
##  can_manual_next: whether player can tap "Tiếp tục" directly (prevents soft-locks)
const STEP_META: Array[Dictionary] = [
	{"text": "Chào mừng bạn đến Yumori! Mình là Gấu Lễ Tân, hãy cùng khám phá khu suối nước nóng nhé!", "focus": "", "highlight_nav": -1, "can_manual_next": true},
	{"text": "Kéo để di chuyển bản đồ. Chụm hoặc tách hai ngón tay hay cuộn chuột để thay đổi độ phóng đại.", "focus": "", "highlight_nav": -1, "can_manual_next": false},
	{"text": "Đây là Quầy lễ tân — nơi đón tiếp và phát vé cho các vị khách động vật ghé thăm.", "focus": "reception", "highlight_nav": -1, "can_manual_next": true},
	{"text": "Hãy xem các vị khách ngâm mình trong bể khoáng ấm ở trung tâm nhé!", "focus": "main_onsen", "highlight_nav": -1, "can_manual_next": true},
	{"text": "Khi khách hoàn thành dịch vụ, bạn sẽ nhận được khoản doanh thu Xu đầu tiên.", "focus": "main_onsen", "highlight_nav": -1, "can_manual_next": false},
	{"text": "Chạm vào Xây dựng để nâng cấp một công trình và tăng doanh thu khu nghỉ dưỡng!", "focus": "", "highlight_nav": 0, "can_manual_next": false},
	{"text": "Mở Sổ khách để xem bộ sưu tập 20 loài động vật và nhận phần thưởng khám phá.", "focus": "", "highlight_nav": 2, "can_manual_next": false},
	{"text": "Mở mục Nhiệm vụ để xem nhiệm vụ hằng ngày và tiến trình nhận thêm Xu, Đá quý.", "focus": "", "highlight_nav": 3, "can_manual_next": false},
	{"text": "Mở Xây dựng → Trang trí để thử đặt cây, đèn đá hoặc chuông gió làm đẹp khu nghỉ!", "focus": "", "highlight_nav": 0, "can_manual_next": false},
	{"text": "Tuyệt vời! Bạn đã hoàn thành hướng dẫn. Chúc bạn xây dựng Yumori thật ấm cúng!", "focus": "", "highlight_nav": -1, "can_manual_next": true},
]

# Legacy enum alias kept for Phase 4.0 test compatibility
const OBSERVE_FIRST_GUEST: int = Step.CAMERA_PAN_ZOOM

var current_step: Step = Step.WELCOME
var skipped: bool = false
var _signals_bound: bool = false
var _completed_events: Dictionary = {} # remembers events completed before reaching their step
var _step_elapsed_sec: float = 0.0
var _step_fallback_unlocked: bool = false


func _ready() -> void:
	_bind_gameplay_signals()
	_sync_fallback_timer()


func _process(delta: float) -> void:
	if is_completed() or _step_fallback_unlocked:
		set_process(false)
		return
	_step_elapsed_sec += maxf(0.0, delta)
	if _step_elapsed_sec >= STEP_FALLBACK_DELAY_SEC:
		_step_fallback_unlocked = true
		set_process(false)
		tutorial_step_fallback_ready.emit(int(current_step))


func _sync_fallback_timer() -> void:
	_step_elapsed_sec = 0.0
	_step_fallback_unlocked = false
	if is_completed():
		set_process(false)
		return
	var meta: Dictionary = get_step_meta(current_step)
	var needs_action: bool = not bool(meta.get("can_manual_next", false))
	set_process(needs_action)


func is_step_fallback_ready() -> bool:
	return _step_fallback_unlocked


func advance_fallback_timer_for_test(seconds: float) -> void:
	if is_completed() or _step_fallback_unlocked:
		return
	_process(seconds)


func _bind_gameplay_signals() -> void:
	if _signals_bound or get_tree() == null:
		return
	_signals_bound = true
	var root: Window = get_tree().get_root()

	var econ: Node = root.get_node_or_null("EconomyManager")
	if econ != null and econ.has_signal("service_revenue_earned"):
		econ.service_revenue_earned.connect(func(sid: String, _amt: int, _vid: String, _pos: Vector3) -> void:
			if sid == "service_main_onsen" or sid.begins_with("main_onsen"):
				notify_event("onsen_used")
			notify_event("revenue_earned")
		)

	var bm: Node = root.get_node_or_null("BuildingManager")
	if bm != null:
		if bm.has_signal("building_upgraded"):
			bm.building_upgraded.connect(func(_bid: String, _lvl: int, _m: int) -> void: notify_event("building_upgraded"))
		if bm.has_signal("building_state_changed"):
			bm.building_state_changed.connect(func(_bid: String, st: String) -> void:
				if st == "UPGRADING":
					notify_event("building_upgraded")
			)


func reset_tutorial() -> void:
	current_step = Step.WELCOME
	skipped = false
	_completed_events.clear()
	_sync_fallback_timer()
	tutorial_step_changed.emit(int(current_step), get_step_name())


func is_completed() -> bool:
	return current_step == Step.COMPLETED


func is_active() -> bool:
	return current_step != Step.COMPLETED


func get_step_name(step: Step = current_step) -> String:
	return STEP_NAMES[clampi(int(step), 0, STEP_NAMES.size() - 1)]


func get_step_meta(step: Step = current_step) -> Dictionary:
	var idx: int = clampi(int(step), 0, STEP_META.size() - 1)
	var meta: Dictionary = (STEP_META[idx] as Dictionary).duplicate(true)
	if step == Step.CAMERA_PAN_ZOOM:
		if OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios"):
			meta["text"] = "Chạm và kéo một ngón tay để di chuyển bản đồ, hoặc chụm hai ngón để phóng to, thu nhỏ."
		else:
			meta["text"] = "Kéo màn hình để di chuyển bản đồ, hoặc cuộn chuột / chụm hai ngón để phóng to, thu nhỏ."
	# Soft-lock guard on UPGRADE_BUILDING: if player cannot afford any upgrade right now, allow manual continue!
	if step == Step.UPGRADE_BUILDING and not _can_afford_any_upgrade():
		meta["can_manual_next"] = true
	meta["can_skip_step"] = (_step_fallback_unlocked and step == current_step and not bool(meta.get("can_manual_next", false)))
	return meta


func notify_camera_interacted(kind: String = "pan") -> bool:
	return notify_event("camera_zoomed" if kind == "zoom" else "camera_moved")


func notify_event(event_name: String) -> bool:
	## Advances tutorial if event matches current step; records event so player never repeats completed actions.
	if event_name.is_empty():
		return false
	_completed_events[event_name] = true
	if is_completed():
		return false

	var matched: bool = false
	match current_step:
		Step.CAMERA_PAN_ZOOM:
			matched = (event_name == "camera_moved" or event_name == "camera_zoomed")
		Step.OBSERVE_ONSEN:
			matched = (event_name == "onsen_used")
		Step.FIRST_REVENUE:
			matched = (event_name == "revenue_earned")
		Step.UPGRADE_BUILDING:
			matched = (event_name == "building_upgraded")
		Step.OPEN_COLLECTION:
			matched = (event_name == "collection_opened")
		Step.INTRODUCE_QUESTS:
			matched = (event_name == "quests_opened")
		Step.GUIDE_DECOR:
			matched = (event_name == "decor_tab_opened" or event_name == "decor_placed")

	if matched:
		return advance_step()
	return false


func advance_step() -> bool:
	if current_step == Step.COMPLETED:
		return false
	current_step = (int(current_step) + 1) as Step

	# Auto-skip steps whose real gameplay condition was ALREADY satisfied (never force duplicate work!)
	while current_step != Step.COMPLETED and _is_step_already_satisfied(current_step):
		current_step = (int(current_step) + 1) as Step

	_sync_fallback_timer()

	var meta: Dictionary = get_step_meta(current_step)
	var focus_key: String = str(meta.get("focus", ""))
	if not focus_key.is_empty():
		tutorial_focus_requested.emit(focus_key)

	tutorial_step_changed.emit(int(current_step), get_step_name())
	if current_step == Step.COMPLETED:
		tutorial_finished.emit(false)
	return true


func skip_current_step() -> bool:
	## Anti-soft-lock fallback: skips ONLY the current step (never skips the entire tutorial or fakes gameplay).
	if current_step == Step.COMPLETED:
		return false
	return advance_step()


func complete_step_if_current(expected_step: int) -> bool:
	if int(current_step) != expected_step:
		return false
	return advance_step()


func skip_tutorial() -> void:
	if current_step == Step.COMPLETED:
		return
	skipped = true
	current_step = Step.COMPLETED
	_sync_fallback_timer()
	tutorial_step_changed.emit(int(current_step), get_step_name())
	tutorial_finished.emit(true)


func export_save_data() -> Dictionary:
	return {
		"step": int(current_step),
		"completed": is_completed(),
		"skipped": skipped,
	}


func load_from_save(save_data: Dictionary) -> void:
	_completed_events.clear()
	var state: Variant = save_data.get("state", {})
	var tut: Variant = (state as Dictionary).get("tutorial", {}) if (state is Dictionary) else {}
	if tut is Dictionary and not (tut as Dictionary).is_empty():
		var d: Dictionary = tut as Dictionary
		var saved_step: int = int(d.get("step", 0))
		var was_skipped: bool = bool(d.get("skipped", false))
		var was_done: bool = bool(d.get("completed", false))
		# Legacy 8-step save had step==7 as COMPLETED -> preserve completion so old players NEVER re-run tutorial!
		if was_done or was_skipped or saved_step >= int(Step.COMPLETED) or (not d.has("completed") and saved_step == 7):
			current_step = Step.COMPLETED
			skipped = was_skipped
		else:
			current_step = clampi(saved_step, 0, int(Step.COMPLETED)) as Step
			skipped = false
	else:
		current_step = Step.WELCOME
		skipped = false
	_sync_fallback_timer()


func _is_step_already_satisfied(st: Step) -> bool:
	var root: Node = get_tree().get_root() if get_tree() != null else null
	match st:
		Step.CAMERA_PAN_ZOOM:
			return _completed_events.has("camera_moved") or _completed_events.has("camera_zoomed")
		Step.FIRST_REVENUE:
			if _completed_events.has("revenue_earned"):
				return true
			var econ: Node = root.get_node_or_null("EconomyManager") if root != null else null
			return econ != null and "stats" in econ and econ.stats != null and int(econ.stats.total_revenue_coins) > 0
		Step.UPGRADE_BUILDING:
			if _completed_events.has("building_upgraded"):
				return true
			var bm: Node = root.get_node_or_null("BuildingManager") if root != null else null
			if bm != null and bm.has_method("get_all_buildings"):
				for bd: BuildingData in bm.call("get_all_buildings"):
					if bd.current_level > 1 or bd.state == BuildingData.State.UPGRADING:
						return true
		Step.OPEN_COLLECTION:
			return _completed_events.has("collection_opened")
		Step.INTRODUCE_QUESTS:
			return _completed_events.has("quests_opened")
		Step.GUIDE_DECOR:
			return _completed_events.has("decor_tab_opened") or _completed_events.has("decor_placed")
	return false


func _can_afford_any_upgrade() -> bool:
	var root: Node = get_tree().get_root() if get_tree() != null else null
	var bm: Node = root.get_node_or_null("BuildingManager") if root != null else null
	if bm == null or not bm.has_method("get_all_buildings"):
		return false
	for bd: BuildingData in bm.call("get_all_buildings"):
		if bool(bm.call("can_upgrade", bd.building_id)):
			return true
	return false
