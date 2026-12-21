extends Node

## Rewarded Ads Architecture Manager (D5.4.4).
## Decouples ad lifecycle from ShopManager and HUD.
## - Single active request enforcement.
## The Android demo preset uses Google sample IDs. Release stays unavailable.

signal reward_earned(request_id: String)
signal ad_closed(request_id: String)
signal ad_failed(request_id: String, reason: String)
signal ad_loaded()
signal state_changed(new_state: int)

enum State {
	UNAVAILABLE = 0,
	LOADING = 1,
	READY = 2,
	SHOWING = 3,
	FAILED = 4,
}

var _state: State = State.UNAVAILABLE
var _provider: RewardedAdProvider = null
var _active_request_id: String = ""
var _active_placement_id: String = ""
var _allow_mock_in_this_build: bool = false


const TestAds := preload("res://scripts/systems/yumori_admob_test.gd")
var _retry_seconds := 3.0
var _retry_token := 0
var _next_age_check := 0

func _ready() -> void:
	_allow_mock_in_this_build = OS.is_debug_build()
	_init_default_provider()


func _init_default_provider() -> void:
	if OS.has_feature("yumori_admob_test"):
		if OS.has_feature("android") and OS.is_debug_build() and _allow_mock_in_this_build:
			var adapter := TestAds.new()
			set_provider(adapter)
			if _provider.is_available():
				preload_rewarded()
			else:
				push_error("YumoriTestAds startup failed: " + adapter.startup_error)
		else:
			set_provider(null)
		return
	if _allow_mock_in_this_build:
		set_provider(MockRewardedAdProvider.new())
		preload_rewarded()
	else:
		# Release build: never attach mock provider. Remains UNAVAILABLE until production AdMob SDK is integrated.
		set_provider(null)


func configure_release_simulation_for_test(is_release: bool) -> void:
	## Deterministic unit-test helper to verify release builds never attach mock provider.
	_allow_mock_in_this_build = not is_release
	_active_request_id = ""
	_active_placement_id = ""
	_init_default_provider()


func set_provider(provider: RewardedAdProvider) -> void:
	_retry_token += 1
	_retry_seconds = 3.0
	if _provider != null:
		if _provider.ad_loaded.is_connected(_on_provider_loaded):
			_provider.ad_loaded.disconnect(_on_provider_loaded)
		if _provider.ad_failed.is_connected(_on_provider_failed):
			_provider.ad_failed.disconnect(_on_provider_failed)
		if _provider.reward_earned.is_connected(_on_provider_reward_earned):
			_provider.reward_earned.disconnect(_on_provider_reward_earned)
		if _provider.ad_closed.is_connected(_on_provider_ad_closed):
			_provider.ad_closed.disconnect(_on_provider_ad_closed)

	_provider = provider
	if _provider == null or not _provider.is_available():
		_set_state(State.UNAVAILABLE)
		return

	_provider.ad_loaded.connect(_on_provider_loaded)
	_provider.ad_failed.connect(_on_provider_failed)
	_provider.reward_earned.connect(_on_provider_reward_earned)
	_provider.ad_closed.connect(_on_provider_ad_closed)
	_set_state(State.UNAVAILABLE)


func get_provider() -> RewardedAdProvider:
	return _provider


func is_mock_mode() -> bool:
	return _provider != null and _provider.is_mock()


func get_state() -> State:
	return _state


func is_available() -> bool:
	return _provider != null and _provider.is_available() and _state != State.UNAVAILABLE


func _process(_delta: float) -> void:
	if _state == State.READY and _provider is TestAds and Time.get_ticks_msec() >= _next_age_check:
		_next_age_check = Time.get_ticks_msec() + 1000
		_refresh_expired()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_refresh_expired()


func _refresh_expired() -> void:
	if _state != State.READY or not _active_request_id.is_empty() or not _provider is TestAds:
		return
	if _provider.discard_expired():
		_set_state(State.LOADING)
		_provider.preload_ad()


func is_ready() -> bool:
	_refresh_expired()
	return _provider != null and _provider.is_available() and _state == State.READY and _active_request_id.is_empty()


func is_showing() -> bool:
	return _state == State.SHOWING and not _active_request_id.is_empty()


func get_active_request_id() -> String:
	return _active_request_id


func get_active_placement_id() -> String:
	return _active_placement_id


func preload_rewarded() -> void:
	if _provider == null or not _provider.is_available():
		_set_state(State.UNAVAILABLE)
		return
	if _state == State.LOADING or _state == State.READY or _state == State.SHOWING:
		return
	_set_state(State.LOADING)
	_provider.preload_ad()


func show_rewarded(placement_id: String, request_id: String) -> bool:
	if request_id.is_empty():
		return false
	if not _active_request_id.is_empty():
		# Strictly one active request at a time
		return false
	if _provider == null or not _provider.is_available():
		ad_failed.emit(request_id, "Chưa có quảng cáo")
		return false
	_refresh_expired()
	if _state != State.READY:
		ad_failed.emit(request_id, "Quảng cáo chưa sẵn sàng")
		return false

	_active_request_id = request_id
	_active_placement_id = placement_id
	_set_state(State.SHOWING)
	var started: bool = _provider.show_ad(placement_id, request_id)
	if not started:
		_active_request_id = ""
		_active_placement_id = ""
		_set_state(State.FAILED)
		return false
	return true


func _set_state(new_state: State) -> void:
	if _state == new_state:
		return
	_state = new_state
	state_changed.emit(int(_state))


func _on_provider_loaded() -> void:
	if _state == State.SHOWING:
		return
	_retry_token += 1
	_retry_seconds = 3.0
	_set_state(State.READY)
	ad_loaded.emit()


func _on_provider_failed(request_id: String, reason: String) -> void:
	var rid: String = request_id if not request_id.is_empty() else _active_request_id
	if not _active_request_id.is_empty() and (request_id.is_empty() or request_id == _active_request_id):
		_active_request_id = ""
		_active_placement_id = ""
	_set_state(State.UNAVAILABLE if (_provider == null or not _provider.is_available()) else State.FAILED)
	ad_failed.emit(rid, reason)
	if _provider is TestAds and _state == State.FAILED and is_inside_tree():
		_retry_token += 1
		get_tree().create_timer(_retry_seconds, false, false, true).timeout.connect(_retry_test_load.bind(_retry_token))
		_retry_seconds = minf(60.0, _retry_seconds * 2.0)


func _retry_test_load(token: int) -> void:
	if token == _retry_token and _provider is TestAds and _state == State.FAILED:
		preload_rewarded()


func _on_provider_reward_earned(request_id: String) -> void:
	if request_id.is_empty():
		return
	reward_earned.emit(request_id)


func _on_provider_ad_closed(request_id: String) -> void:
	var rid: String = request_id if not request_id.is_empty() else _active_request_id
	if rid == _active_request_id:
		_active_request_id = ""
		_active_placement_id = ""
	if _provider != null and _provider.is_available():
		_set_state(State.UNAVAILABLE)
		preload_rewarded()
	else:
		_set_state(State.UNAVAILABLE)
	ad_closed.emit(rid)
