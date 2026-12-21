extends SceneTree
## PC only. APPDATA and OUT must name the same fresh directory.
const Adapter := preload("res://scripts/systems/yumori_admob_test.gd")

class Demo extends RefCounted:
	signal test_ads_event(kind: String, token: String, detail: String)
	var now := 0
	var since := 0
	var loads := 0
	var shows := 0
	var token := ""
	var active := ""

	func ageTest() -> int:
		return now - since

	func loadTest(id: String) -> void:
		loads += 1
		token = id

	func showTest(id: String) -> void:
		shows += 1
		active = id

	func loaded() -> void:
		since = now
		test_ads_event.emit("loaded", token, "demo")

var errors := 0
var checks := 0
var hud
var bridge := Demo.new()

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(label)

func settle() -> void:
	for i in 8:
		await process_frame

func play() -> Button:
	return hud._active_scroll.find_child("WatchPetals", true, false)

func run() -> void:
	var dir := OS.get_environment("OUT").replace("\\", "/")
	if OS.has_feature("android") or dir.is_empty() or dir != OS.get_environment("APPDATA").replace("\\", "/") or not OS.get_user_data_dir().replace("\\", "/").begins_with(dir + "/") or root.get_node("SaveManager").has_save():
		quit(2)
		return
	var gm = root.get_node("GameManager")
	gm.initialize_app()
	root.get_node("TutorialManager").skip_tutorial()
	var ads = root.get_node("RewardedAdsManager")
	var shop = root.get_node("ShopManager")
	ads.set_provider(Adapter.new(bridge))
	ads.preload_rewarded()
	root.size = Vector2i(720, 1280)
	var world = load("res://scenes/a2/concept_a_slice.tscn").instantiate()
	world.get_node("GuestSpawner3D").initial_guest_count = 0
	root.add_child(world)
	world.guest_spawner.set_process(false)
	await settle()
	hud = world.yumori_ui
	var nav = hud.find_child("BottomNavGroup", true, false)
	var staff = nav.find_children("*", "BaseButton", true, false)[1]
	var emulate := Input.emulate_mouse_from_touch
	Input.emulate_mouse_from_touch = true
	for down in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.position = staff.get_global_rect().get_center()
		touch.pressed = down
		Input.parse_input_event(touch)
		Input.flush_buffered_events()
		if not down:
			check(is_instance_valid(staff) and staff.is_inside_tree(), "Keep target through touch release")
		await process_frame
	Input.emulate_mouse_from_touch = emulate
	await settle()
	check(hud.page == 2 and not is_instance_valid(staff), "Staff page replaces old controls")
	hud.consume_back()
	await settle()
	# Constrain the sources pane so even a short daily list must scroll.
	node_added.connect(func(node: Node):
		if node is ScrollContainer and node.name == "PageScroll" and hud.is_ancestor_of(node):
			node.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			node.custom_minimum_size.y = 240
	)
	hud._garden_view(1, "sources")
	await settle()
	check(play().disabled, "Loading disabled")
	bridge.test_ads_event.emit("load_error", bridge.token, "offline")
	await settle()
	check(play().disabled and ads.get_state() == ads.State.FAILED, "Failed disabled")
	await create_timer(3.2).timeout
	check(bridge.loads == 2 and play().disabled, "Single automatic retry")
	hud._active_scroll.scroll_vertical = 9999
	await settle()
	var scroll: int = hud._active_scroll.scroll_vertical
	bridge.loaded()
	await settle()
	print("scroll ", scroll, " -> ", hud._active_scroll.scroll_vertical)
	check(scroll > 0 and not play().disabled and hud._active_scroll.scroll_vertical == scroll, "Ready in place")
	bridge.now = 3300000
	ads.notification(NOTIFICATION_APPLICATION_RESUMED)
	check(ads.is_ready() and bridge.loads == 2, "Valid through boundary")
	bridge.now += 1
	ads.notification(NOTIFICATION_APPLICATION_RESUMED)
	ads.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	await settle()
	check(bridge.loads == 3 and play().disabled, "Refresh once on resume")
	bridge.loaded()
	bridge.now += 3300001
	ads._next_age_check = 0
	await settle()
	check(bridge.loads == 4 and play().disabled, "Idle expiry")
	check(bridge.shows == 0 and shop._pending_ad_requests.is_empty(), "No autoplay or transaction")
	bridge.loaded()
	await settle()
	var origin: Vector2 = hud._fx.center(play())
	var balance: int = world.garden.wallet.state.balance
	var left: int = shop.get_reward_daily_remaining("gift_video_sakura")
	play().pressed.emit()
	hud._watch_petals()
	var tx := bridge.active
	check(bridge.shows == 1 and ads.is_showing(), "Ignore double press")
	check(hud._fx.ads[tx][""] == origin, "Capture source")
	bridge.now += 3300001
	ads.notification(NOTIFICATION_APPLICATION_RESUMED)
	check(bridge.loads == 4 and ads.is_showing(), "No refresh while showing")
	bridge.test_ads_event.emit("earned", tx, "")
	bridge.test_ads_event.emit("earned", tx, "")
	bridge.test_ads_event.emit("closed", tx, "")
	bridge.loaded()
	await settle()
	check(world.garden.wallet.state.balance == balance + 5 and shop.get_reward_daily_remaining("gift_video_sakura") == left - 1, "One grant")
	check(not hud._fx.flights.is_empty() and hud._fx.flights.front().id == "sakura_petals", "Sakura effect")
	play().pressed.emit()
	check(bridge.shows == 2, "Second request")
	bridge.test_ads_event.emit("closed", bridge.active, "")
	await settle()
	check(world.garden.wallet.state.balance == balance + 5 and shop.get_reward_daily_remaining("gift_video_sakura") == left - 1, "Early close")
	world.queue_free()
	await process_frame
	print("D573 ", checks, " checks, ", errors, " failures")
	quit(int(errors > 0))
