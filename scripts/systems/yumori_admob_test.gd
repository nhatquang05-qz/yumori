extends RewardedAdProvider
## Google demo units only. ShopManager owns the quote, late-earned grace and persistence.
const SINGLETON := "YumoriTestAds"
var _bridge: Object
var _loading := ""
var _loaded := false
var _active := ""
var _eligible := {}
var _seq := 0
var _reports_age := false

var startup_error := ""

func _init(bridge: Object = null) -> void:
	var from_engine := bridge == null
	if from_engine:
		if not Engine.has_singleton(SINGLETON):
			startup_error = "singleton absent"
			return
		bridge = Engine.get_singleton(SINGLETON)
	if not is_instance_valid(bridge):
		startup_error = "invalid singleton"
		return
	if not bridge.has_signal("test_ads_event"):
		startup_error = "test_ads_event absent on " + bridge.get_class()
		return
	# Godot 4.4.1 JNISingleton::callp uses a private method_map, invisible
	# to Object.has_method(). Only introspect explicitly injected test doubles.
	if not from_engine and (not bridge.has_method("loadTest") or not bridge.has_method("showTest")):
		startup_error = "invalid injected bridge"
		return
	var err := bridge.connect("test_ads_event", _event)
	if err != OK:
		startup_error = "test_ads_event connection failed: " + error_string(err)
		return
	_reports_age = from_engine or bridge.has_method("ageTest")
	_bridge = bridge
	if from_engine:
		print("YumoriTestAds bridge connected class=", bridge.get_class())

func is_available() -> bool:
	return is_instance_valid(_bridge)

func discard_expired() -> bool:
	if not _loaded or not _reports_age or not is_available() or _active != "":
		return false
	if int(_bridge.call("ageTest")) <= 3_300_000:
		return false
	_loaded = false
	print("YumoriTestAds refresh expired")
	return true

func preload_ad() -> void:
	if not is_available() or _loaded or _loading != "" or _active != "":
		return
	_seq += 1
	_loading = "%d-%d" % [get_instance_id(), _seq]
	print("YumoriTestAds requesting loadTest")
	_bridge.call("loadTest", _loading)

func show_ad(_placement_id: String, request_id: String) -> bool:
	if not is_available() or not _loaded or _active != "" or request_id.is_empty():
		return false
	_loaded = false
	_active = request_id
	_eligible[request_id] = true
	if _eligible.size() > 32:
		_eligible.erase(_eligible.keys().front())
	_bridge.call("showTest", request_id)
	return true

func _event(kind: String, token: String, detail: String) -> void:
	if token.is_empty():
		return
	match kind:
		"loaded", "load_error":
			if token != _loading:
				return
			_loading = ""
			_loaded = kind == "loaded"
			if _loaded:
				ad_loaded.emit()
			else:
				push_warning("YumoriTestAds load " + detail)
				ad_failed.emit("", "Chưa tải được quảng cáo. Game sẽ tự thử lại.")
		"earned":
			if _eligible.erase(token):
				reward_earned.emit(token)
		"closed", "show_error":
			if token != _active:
				return
			_active = ""
			if kind == "closed":
				ad_closed.emit(token)
			else:
				_eligible.erase(token)
				push_warning("YumoriTestAds show " + detail)
				ad_failed.emit(token, "Không mở được quảng cáo. Vui lòng thử lại.")
