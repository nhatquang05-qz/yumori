extends RewardedAdProvider
## Google demo units only. ShopManager owns the quote, late-earned grace and persistence.
const SINGLETON := "YumoriTestAds"
var _bridge: Object
var _loading := ""
var _loaded := false
var _active := ""
var _eligible := {}
var _seq := 0

func _init(bridge: Object = null) -> void:
	if bridge == null and Engine.has_singleton(SINGLETON):
		bridge = Engine.get_singleton(SINGLETON)
	if bridge == null or not bridge.has_signal("test_ads_event"):
		return
	if not bridge.has_method("loadTest") or not bridge.has_method("showTest"):
		return
	_bridge = bridge
	_bridge.connect("test_ads_event", _event)

func is_available() -> bool:
	return is_instance_valid(_bridge)

func preload_ad() -> void:
	if not is_available() or _loaded or _loading != "" or _active != "":
		return
	_seq += 1
	_loading = "%d-%d" % [get_instance_id(), _seq]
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
