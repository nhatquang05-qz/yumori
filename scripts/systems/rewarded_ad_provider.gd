class_name RewardedAdProvider
extends RefCounted

## Abstract interface for rewarded ad SDK providers (e.g., future AdMob plugin or Debug Mock).

signal ad_loaded()
signal ad_failed(request_id: String, reason: String)
signal reward_earned(request_id: String)
signal ad_closed(request_id: String)


func is_mock() -> bool:
	return false


func is_available() -> bool:
	return false


func preload_ad() -> void:
	pass


func show_ad(_placement_id: String, request_id: String) -> bool:
	ad_failed.emit(request_id, "Chưa có nhà cung cấp quảng cáo")
	return false
