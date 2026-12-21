extends SceneTree
const Adapter := preload("res://scripts/systems/yumori_admob_test.gd")
const Manager := preload("res://scripts/managers/rewarded_ads_manager.gd")

class Bridge extends RefCounted:
	signal test_ads_event(kind: String, token: String, detail: String)
	var loading := ""
	var shown := ""
	func loadTest(token: String) -> void:
		loading = token
	func showTest(token: String) -> void:
		shown = token
	func send(kind: String, token: String) -> void:
		test_ads_event.emit(kind, token, "fixture")

var awards: Array[String] = []
var errors := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		push_error(label)
		errors += 1

func run() -> void:
	var m := Manager.new()
	root.add_child(m)
	check(m.is_mock_mode(), "PC debug default")
	m.configure_release_simulation_for_test(true)
	check(not m.is_available() and not m.is_mock_mode(), "release disabled")
	var missing := Adapter.new()
	check(not missing.is_available() and missing.startup_error == "singleton absent", "bridge absent")
	var no_signal := Adapter.new(RefCounted.new())
	check(not no_signal.is_available() and no_signal.startup_error.contains("test_ads_event"), "missing signal")
	# Simulate signal discovery without reflected Java methods. Never call
	# Java on this fixture. The actual invocation needs an Android device.
	var opaque := Node.new()
	opaque.add_user_signal("test_ads_event", [{"name":"kind","type":TYPE_STRING}, {"name":"token","type":TYPE_STRING}, {"name":"detail","type":TYPE_STRING}])
	check(not Adapter.new(opaque).is_available(), "reject incomplete injected double")
	if not Engine.has_singleton(Adapter.SINGLETON):
		Engine.register_singleton(Adapter.SINGLETON, opaque)
		var plugin := Adapter.new()
		check(plugin.is_available() and plugin.startup_error.is_empty(), "native methods need not be reflected")
		check(opaque.is_connected("test_ads_event", plugin._event), "signal connected")
		Engine.unregister_singleton(Adapter.SINGLETON)
	opaque.free()
	var b := Bridge.new()
	m.set_provider(Adapter.new(b))
	m.reward_earned.connect(func(id: String): awards.append(id))
	m.preload_rewarded()
	check(not m.is_ready() and not m.is_mock_mode(), "loading")
	b.send("loaded", "stale")
	check(not m.is_ready(), "stale load")
	b.send("loaded", b.loading)
	check(m.is_ready() and b.shown == "", "ready without autoplay")
	check(m.show_rewarded("shop_gift_gold","a") and b.shown == "a", "show")
	check(not m.show_rewarded("shop_gift_gold","b"), "one at a time")
	b.send("closed","a")
	check(awards.is_empty() and not m.is_showing(), "skip")
	b.send("loaded", b.loading)
	check(m.show_rewarded("shop_gift_hearts","b"), "second")
	b.send("closed","a")
	b.send("earned","unknown")
	check(m.is_showing() and awards.is_empty(), "foreign callbacks")
	b.send("earned","b")
	b.send("earned","b")
	b.send("closed","b")
	check(awards == ["b"], "duplicate")
	b.send("loaded",b.loading)
	check(m.show_rewarded("shop_gift_gems","c"), "third")
	b.send("show_error","c")
	b.send("earned","c")
	check(awards == ["b"] and not m.is_showing(), "show failure")
	m.preload_rewarded()
	b.send("load_error",b.loading)
	check(m.get_state() == Manager.State.FAILED, "load failure")
	m.preload_rewarded()
	b.send("loaded",b.loading)
	check(m.show_rewarded("shop_gift_ticket_gold_1h","d"), "recovered")
	b.send("closed","d")
	b.send("earned","d")
	b.send("earned","d")
	check(awards == ["b","d"], "late reward passed once to ShopManager")
	m.queue_free()
	await process_frame
	print("Yumori AdMob bridge ",checks-errors,"/",checks)
	quit(int(errors > 0))
