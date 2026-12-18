class_name MockRewardedAdProvider
extends RewardedAdProvider

## Debug/Test-only Mock Rewarded Ad Provider (D5.4.4).
## Isolated strictly here; NEVER instantiated in release builds.
## Supports testing: complete watch, early close, load failure, duplicate callbacks, and late callbacks.

var simulate_load_failure: bool = false
var simulate_unavailable: bool = false
var _loaded: bool = false
var _showing_request_id: String = ""
var _showing_placement_id: String = ""


func is_mock() -> bool:
	return true


func is_available() -> bool:
	return not simulate_unavailable


func is_showing() -> bool:
	return not _showing_request_id.is_empty()


func get_showing_request_id() -> String:
	return _showing_request_id


func get_showing_placement_id() -> String:
	return _showing_placement_id


func preload_ad() -> void:
	if simulate_unavailable:
		_loaded = false
		ad_failed.emit("", "Quảng cáo thử nghiệm đang tắt")
		return
	if simulate_load_failure:
		_loaded = false
		ad_failed.emit("", "Tải quảng cáo thử nghiệm thất bại")
		return
	_loaded = true
	ad_loaded.emit()


func show_ad(placement_id: String, request_id: String) -> bool:
	if simulate_unavailable or not _loaded or request_id.is_empty():
		ad_failed.emit(request_id, "Chưa sẵn sàng quảng cáo thử nghiệm")
		return false
	if not _showing_request_id.is_empty():
		return false
	_loaded = false
	_showing_request_id = request_id
	_showing_placement_id = placement_id
	return true


func complete_current_ad() -> void:
	if _showing_request_id.is_empty():
		return
	var rid: String = _showing_request_id
	_showing_request_id = ""
	_showing_placement_id = ""
	reward_earned.emit(rid)
	ad_closed.emit(rid)


func close_early() -> void:
	if _showing_request_id.is_empty():
		return
	var rid: String = _showing_request_id
	_showing_request_id = ""
	_showing_placement_id = ""
	ad_closed.emit(rid)


func fail_active_ad(reason: String = "Lỗi phát quảng cáo thử nghiệm") -> void:
	if _showing_request_id.is_empty():
		return
	var rid: String = _showing_request_id
	_showing_request_id = ""
	_showing_placement_id = ""
	ad_failed.emit(rid, reason)


func emit_duplicate_earned(request_id: String) -> void:
	reward_earned.emit(request_id)
	reward_earned.emit(request_id)


func close_then_late_earn() -> String:
	if _showing_request_id.is_empty():
		return ""
	var rid: String = _showing_request_id
	_showing_request_id = ""
	_showing_placement_id = ""
	ad_closed.emit(rid)
	return rid


func trigger_late_earned(request_id: String) -> void:
	if not request_id.is_empty():
		reward_earned.emit(request_id)
