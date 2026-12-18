extends Node

## Active Playtime Buff Manager for Yumori (D5.4.5).
## Manages two independent buff channels: "gold" (x2) and "heart" (x2).
## - Never stacks above 2.0x; buying matching buff extends remaining_active_seconds up to 3600s cap.
## - Counts down strictly during active foreground gameplay (pauses on app background, focus out,
##   tree pause, rewarded ad showing, or uninitialized world).
## - Never uses wall-clock Unix expiry timestamps; persists exact remaining_active_seconds.

signal buffs_changed()
signal buff_expired(buff_type: String)

const DEFAULT_OFFERS_PATH: String = "res://data/shop_offers.json"
const BASE_MULTIPLIER: float = 1.0
const ACTIVE_MULTIPLIER: float = 2.0

var max_buff_duration_seconds: float = 3600.0
var _offer_defs_by_id: Dictionary = {}

var _gold_remaining_sec: float = 0.0
var _gold_buffed_accum_sec: float = 0.0
var _gold_source: String = ""
var _heart_remaining_sec: float = 0.0
var _heart_source: String = ""

var _is_backgrounded: bool = false
var _is_unfocused: bool = false
var _is_ad_showing: bool = false
var _signals_bound: bool = false


func _ready() -> void:
	load_offers_config()
	_bind_signals()


func _bind_signals() -> void:
	if _signals_bound or get_tree() == null:
		return
	_signals_bound = true
	var root: Window = get_tree().get_root()
	var eb: Node = root.get_node_or_null("EventBus")
	if eb != null:
		if eb.has_signal("app_paused"):
			eb.app_paused.connect(func(p: bool) -> void: _is_backgrounded = p)
		if eb.has_signal("app_focus_changed"):
			eb.app_focus_changed.connect(func(focused: bool) -> void: _is_unfocused = not focused)
	var ads: Node = root.get_node_or_null("RewardedAdsManager")
	if ads != null and ads.has_signal("state_changed"):
		ads.state_changed.connect(func(st: int) -> void:
			_is_ad_showing = (st == 3) # RewardedAdsManager.State.SHOWING
		)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_is_backgrounded = true
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_is_backgrounded = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_is_unfocused = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_is_unfocused = false


func is_gameplay_active() -> bool:
	if _is_backgrounded or _is_unfocused or _is_ad_showing:
		return false
	if get_tree() != null and get_tree().paused:
		return false
	var root: Node = get_tree().get_root() if get_tree() != null else null
	var econ: Node = root.get_node_or_null("EconomyManager") if root != null else null
	if econ != null and not bool(econ.get("idle_production_enabled")):
		return false
	return true


func _process(delta: float) -> void:
	if _gold_remaining_sec <= 0.0 and _heart_remaining_sec <= 0.0:
		return
	if not is_gameplay_active():
		return
	advance_active_playtime(minf(delta, 0.25))


func advance_active_playtime(dt: float) -> void:
	## Advances buff countdowns by active gameplay seconds (also used by deterministic isolated tests).
	if dt <= 0.0:
		return
	var changed: bool = false
	if _gold_remaining_sec > 0.0:
		var buffed_dt: float = minf(dt, _gold_remaining_sec)
		_gold_buffed_accum_sec += buffed_dt
		_gold_remaining_sec = maxf(0.0, _gold_remaining_sec - dt)
		if _gold_remaining_sec <= 0.0:
			_gold_remaining_sec = 0.0
			_gold_source = ""
			buff_expired.emit("gold")
			changed = true
	if _heart_remaining_sec > 0.0:
		_heart_remaining_sec = maxf(0.0, _heart_remaining_sec - dt)
		if _heart_remaining_sec <= 0.0:
			_heart_remaining_sec = 0.0
			_heart_source = ""
			buff_expired.emit("heart")
			changed = true
	if changed:
		buffs_changed.emit()


func load_offers_config(path: String = DEFAULT_OFFERS_PATH) -> bool:
	_offer_defs_by_id.clear()
	if not FileAccess.file_exists(path):
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return false
	var d: Dictionary = parsed as Dictionary
	max_buff_duration_seconds = maxf(60.0, float(d.get("max_buff_duration_seconds", 3600.0)))
	var raw_offers: Variant = d.get("offers", [])
	if raw_offers is Array:
		for raw_o: Variant in (raw_offers as Array):
			if raw_o is Dictionary:
				var od: Dictionary = (raw_o as Dictionary).duplicate(true)
				var oid: String = str(od.get("id", ""))
				if not oid.is_empty():
					_offer_defs_by_id[oid] = od
	return not _offer_defs_by_id.is_empty()


func get_gold_multiplier() -> float:
	return ACTIVE_MULTIPLIER if _gold_remaining_sec > 0.0 else BASE_MULTIPLIER


func get_heart_multiplier() -> float:
	return ACTIVE_MULTIPLIER if _heart_remaining_sec > 0.0 else BASE_MULTIPLIER


func consume_gold_effective_seconds(elapsed_sec: float) -> float:
	## Exact active-time integral over the completed idle tick [0, elapsed_sec].
	## Consumes the exact gold-buffed seconds accumulated during the tick so neither mid-tick
	## activation nor mid-tick expiry ever loses or over-credits x2 idle income at any FPS.
	if elapsed_sec <= 0.0:
		return 0.0
	var buffed_sec: float = clampf(_gold_buffed_accum_sec, 0.0, elapsed_sec)
	_gold_buffed_accum_sec = maxf(0.0, _gold_buffed_accum_sec - buffed_sec)
	var unbuffed_sec: float = maxf(0.0, elapsed_sec - buffed_sec)
	return buffed_sec * ACTIVE_MULTIPLIER + unbuffed_sec * BASE_MULTIPLIER


func compute_gold_effective_seconds(elapsed_sec: float) -> float:
	## Preview/pure estimate of effective seconds for a future elapsed_sec window.
	if elapsed_sec <= 0.0:
		return 0.0
	if _gold_remaining_sec <= 0.0:
		return elapsed_sec
	var buffed_sec: float = minf(elapsed_sec, _gold_remaining_sec)
	var unbuffed_sec: float = maxf(0.0, elapsed_sec - buffed_sec)
	return buffed_sec * ACTIVE_MULTIPLIER + unbuffed_sec * BASE_MULTIPLIER


func get_remaining_seconds(buff_type: String) -> float:
	if buff_type == "gold":
		return _gold_remaining_sec
	if buff_type == "heart":
		return _heart_remaining_sec
	return 0.0


func get_active_buffs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _gold_remaining_sec > 0.0:
		out.append({
			"type": "gold",
			"multiplier": ACTIVE_MULTIPLIER,
			"remaining_seconds": _gold_remaining_sec,
			"source": _gold_source,
			"icon_id": "buff_tea",
			"active": true,
		})
	if _heart_remaining_sec > 0.0:
		out.append({
			"type": "heart",
			"multiplier": ACTIVE_MULTIPLIER,
			"remaining_seconds": _heart_remaining_sec,
			"source": _heart_source,
			"icon_id": "buff_sakura",
			"active": true,
		})
	return out


func can_activate_offer(offer_id: String) -> Dictionary:
	if not _offer_defs_by_id.has(offer_id):
		return {"ok": false, "reason": "Ưu đãi không hợp lệ"}
	var od: Dictionary = _offer_defs_by_id[offer_id] as Dictionary
	if str(od.get("offer_type", "")) != "buff":
		return {"ok": false, "reason": "Không phải ưu đãi hiệu ứng"}
	var add_gold: float = maxf(0.0, float(od.get("gold_duration_seconds", 0)))
	var add_heart: float = maxf(0.0, float(od.get("heart_duration_seconds", 0)))
	if add_gold <= 0.0 and add_heart <= 0.0:
		return {"ok": false, "reason": "Thời lượng không hợp lệ"}

	var after_gold: float = _gold_remaining_sec + add_gold
	var after_heart: float = _heart_remaining_sec + add_heart
	if add_gold > 0.0 and after_gold > max_buff_duration_seconds + 0.01:
		return {
			"ok": false,
			"at_cap": true,
			"reason": "Hiệu ứng xu đã gần đạt giới hạn tối đa 60 phút",
			"gold_before": _gold_remaining_sec,
			"gold_after": after_gold,
			"heart_before": _heart_remaining_sec,
			"heart_after": after_heart,
		}
	if add_heart > 0.0 and after_heart > max_buff_duration_seconds + 0.01:
		return {
			"ok": false,
			"at_cap": true,
			"reason": "Hiệu ứng tim đã gần đạt giới hạn tối đa 60 phút",
			"gold_before": _gold_remaining_sec,
			"gold_after": after_gold,
			"heart_before": _heart_remaining_sec,
			"heart_after": after_heart,
		}
	return {
		"ok": true,
		"at_cap": false,
		"reason": "",
		"gold_before": _gold_remaining_sec,
		"gold_after": after_gold,
		"heart_before": _heart_remaining_sec,
		"heart_after": after_heart,
	}


func activate_offer(offer_id: String) -> Dictionary:
	var chk: Dictionary = can_activate_offer(offer_id)
	if not bool(chk.get("ok", false)):
		return chk
	var od: Dictionary = _offer_defs_by_id[offer_id] as Dictionary
	var add_gold: float = maxf(0.0, float(od.get("gold_duration_seconds", 0)))
	var add_heart: float = maxf(0.0, float(od.get("heart_duration_seconds", 0)))
	if add_gold > 0.0:
		_gold_remaining_sec = minf(max_buff_duration_seconds, _gold_remaining_sec + add_gold)
		_gold_source = offer_id
	if add_heart > 0.0:
		_heart_remaining_sec = minf(max_buff_duration_seconds, _heart_remaining_sec + add_heart)
		_heart_source = offer_id
	buffs_changed.emit()
	return {
		"ok": true,
		"gold_remaining": _gold_remaining_sec,
		"heart_remaining": _heart_remaining_sec,
	}


func reset_buffs() -> void:
	_gold_remaining_sec = 0.0
	_gold_buffed_accum_sec = 0.0
	_gold_source = ""
	_heart_remaining_sec = 0.0
	_heart_source = ""
	buffs_changed.emit()


func export_save_data() -> Dictionary:
	return {
		"gold_remaining_sec": snappedf(_gold_remaining_sec, 0.1),
		"gold_source": _gold_source,
		"heart_remaining_sec": snappedf(_heart_remaining_sec, 0.1),
		"heart_source": _heart_source,
	}


func load_from_save(save_data: Dictionary) -> void:
	_gold_remaining_sec = 0.0
	_gold_buffed_accum_sec = 0.0
	_gold_source = ""
	_heart_remaining_sec = 0.0
	_heart_source = ""

	var state: Variant = save_data.get("state", {})
	if not (state is Dictionary):
		buffs_changed.emit()
		return
	var bdata: Variant = (state as Dictionary).get("buffs", {})
	if not (bdata is Dictionary) or (bdata as Dictionary).is_empty():
		buffs_changed.emit()
		return
	var bd: Dictionary = bdata as Dictionary
	_gold_remaining_sec = clampf(float(bd.get("gold_remaining_sec", 0.0)), 0.0, max_buff_duration_seconds)
	_gold_source = str(bd.get("gold_source", "")) if _gold_remaining_sec > 0.0 else ""
	_heart_remaining_sec = clampf(float(bd.get("heart_remaining_sec", 0.0)), 0.0, max_buff_duration_seconds)
	_heart_source = str(bd.get("heart_source", "")) if _heart_remaining_sec > 0.0 else ""
	buffs_changed.emit()
