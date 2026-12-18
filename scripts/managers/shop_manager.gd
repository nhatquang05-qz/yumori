extends Node

## Tanuki Shop Backend & Ticket Inventory Manager (D5.4.3).
## Responsibilities separated cleanly:
##  1. Catalog loading from res://data/shop_catalog.json (no hardcoded HUD prices).
##  2. Atomic gem-based ticket purchasing with double-tap / transaction-ID protection.
##  3. Stacked ticket inventory + future grant_ticket() API (quests, tutorial, daily gifts, ads, events).
##  4. Live ticket reward calculation:
##     - Gold tickets: EconomyManager.get_income_per_second_bn() * duration * quantity (100%, BigNumber).
##     - Heart tickets: 5-minute active-gameplay rolling average from real service_hearts_earned BigNumber
##       events ONLY (excludes tickets/shop/quests/ads & background time), blended safely with a
##       facility/staff progress fallback so newly-loaded sessions never spike.
##  5. Save/load compatibility (old saves initialize empty inventory without touching progress or tutorial).

signal inventory_changed()
signal ticket_purchased(ticket_id: String, quantity: int, total_gems: int, tx_id: String)
signal ticket_used(ticket_id: String, quantity: int, resource_type: String, reward_bn: BigNumber, tx_id: String)
signal ticket_granted(ticket_id: String, quantity: int, source: String, tx_id: String)

const DEFAULT_CATALOG_PATH: String = "res://data/shop_catalog.json"
const MAX_TRACKED_TX_IDS: int = 256

var max_purchase_quantity: int = 999
var max_inventory_stack: int = 99999

# Heart rolling-average configuration (loaded from shop_catalog.json)
var heart_rolling_window_sec: float = 300.0
var heart_min_effective_window_sec: float = 120.0
var heart_min_samples_for_full_live: int = 5
var heart_fallback_services_per_min: float = 1.5
var heart_fallback_max_facilities: float = 8.0
var heart_fallback_staff_weight: float = 0.35
var heart_min_per_sec: float = 0.02
var heart_max_mult_over_fallback: float = 4.0

var _catalog_list: Array[Dictionary] = []
var _catalog_by_id: Dictionary = {} # ticket_id -> Dictionary
var _inventory: Dictionary = {} # ticket_id -> int
var _processed_tx_ids: Dictionary = {} # tx_id -> true
var _tx_id_order: Array[String] = []
var _tx_counter: int = 0
var _tx_in_flight: bool = false

# Active foreground gameplay heart samples: [{ "t": float, "hearts_bn": BigNumber }]
var _heart_samples: Array[Dictionary] = []
var _active_playtime_sec: float = 0.0
var _is_app_backgrounded: bool = false
var _signals_bound: bool = false


func _ready() -> void:
	load_catalog()
	_bind_signals()


func _process(delta: float) -> void:
	if _is_app_backgrounded:
		return
	var dt: float = clampf(delta, 0.0, 0.25)
	_active_playtime_sec += dt


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_is_app_backgrounded = true
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_is_app_backgrounded = false


func _bind_signals() -> void:
	if _signals_bound or get_tree() == null:
		return
	_signals_bound = true
	var root: Window = get_tree().get_root()
	var econ: Node = root.get_node_or_null("EconomyManager")
	if econ != null and econ.has_signal("service_hearts_earned"):
		econ.service_hearts_earned.connect(_on_service_hearts_earned)
	var eb: Node = root.get_node_or_null("EventBus")
	if eb != null and eb.has_signal("app_paused"):
		eb.app_paused.connect(func(paused: bool) -> void: _is_app_backgrounded = paused)


# ==============================================================================
# 1. CATALOG
# ==============================================================================

func load_catalog(path: String = DEFAULT_CATALOG_PATH) -> bool:
	_catalog_list.clear()
	_catalog_by_id.clear()
	if not FileAccess.file_exists(path):
		push_warning("ShopManager: Catalog not found at %s" % path)
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return false

	var cfg: Dictionary = parsed as Dictionary
	max_purchase_quantity = maxi(1, int(cfg.get("max_purchase_quantity", 999)))
	max_inventory_stack = maxi(1, int(cfg.get("max_inventory_stack", 99999)))

	var hc: Variant = cfg.get("heart_rate_config", {})
	if hc is Dictionary:
		var hd: Dictionary = hc as Dictionary
		heart_rolling_window_sec = maxf(30.0, float(hd.get("rolling_window_sec", 300.0)))
		heart_min_effective_window_sec = clampf(float(hd.get("min_effective_window_sec", 120.0)), 10.0, heart_rolling_window_sec)
		heart_min_samples_for_full_live = maxi(1, int(hd.get("min_samples_for_full_live", 5)))
		heart_fallback_services_per_min = maxf(0.1, float(hd.get("fallback_base_services_per_min_per_facility", 1.5)))
		heart_fallback_max_facilities = maxf(1.0, float(hd.get("fallback_max_facilities_weight", 8.0)))
		heart_fallback_staff_weight = maxf(0.0, float(hd.get("fallback_staff_score_weight", 0.35)))
		heart_min_per_sec = maxf(0.0, float(hd.get("min_hearts_per_sec", 0.02)))
		heart_max_mult_over_fallback = maxf(1.0, float(hd.get("max_hearts_per_sec_multiplier_over_fallback", 4.0)))

	var raw_tickets: Variant = cfg.get("tickets", [])
	if raw_tickets is Array:
		for raw_t: Variant in (raw_tickets as Array):
			if not (raw_t is Dictionary):
				continue
			var td: Dictionary = (raw_t as Dictionary).duplicate(true)
			var tid: String = str(td.get("id", ""))
			if tid.is_empty():
				continue
			_catalog_list.append(td)
			_catalog_by_id[tid] = td
	return not _catalog_by_id.is_empty()


func get_ticket_def(ticket_id: String) -> Dictionary:
	if _catalog_by_id.has(ticket_id):
		return (_catalog_by_id[ticket_id] as Dictionary).duplicate(true)
	return {}


func get_sellable_tickets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for td: Dictionary in _catalog_list:
		if bool(td.get("sellable", false)) and not bool(td.get("reserve", false)):
			out.append(td.duplicate(true))
	return out


func is_valid_ticket_id(ticket_id: String) -> bool:
	return _catalog_by_id.has(ticket_id)


func is_sellable_ticket(ticket_id: String) -> bool:
	if not _catalog_by_id.has(ticket_id):
		return false
	var td: Dictionary = _catalog_by_id[ticket_id] as Dictionary
	return bool(td.get("sellable", false)) and not bool(td.get("reserve", false))


# ==============================================================================
# 2. HEART INCOME RATE (5-MINUTE ACTIVE ROLLING AVERAGE + SAFE FALLBACK)
# ==============================================================================

func _on_service_hearts_earned(_service_id: String, hearts_bn: BigNumber, _visit_id: String) -> void:
	if hearts_bn == null or not hearts_bn.is_positive():
		return
	_heart_samples.append({
		"t": _active_playtime_sec,
		"hearts_bn": hearts_bn.clone(),
	})
	_prune_heart_samples()


func record_service_hearts_for_test(hearts_bn: BigNumber, advance_active_sec: float = 0.0) -> void:
	## Deterministic test helper simulating foreground gameplay time & valid service heart earnings.
	if advance_active_sec > 0.0:
		_active_playtime_sec += advance_active_sec
	if hearts_bn != null and hearts_bn.is_positive():
		_heart_samples.append({
			"t": _active_playtime_sec,
			"hearts_bn": hearts_bn.clone(),
		})
	_prune_heart_samples()


func reset_heart_samples() -> void:
	_heart_samples.clear()
	_active_playtime_sec = 0.0


func _prune_heart_samples() -> void:
	var cutoff: float = _active_playtime_sec - heart_rolling_window_sec
	while not _heart_samples.is_empty() and float((_heart_samples[0] as Dictionary).get("t", 0.0)) < cutoff:
		_heart_samples.remove_at(0)


func get_fallback_heart_income_per_second_bn() -> BigNumber:
	## Progress-based fallback derived strictly from unlocked active facilities & staff service scores.
	## NEVER converts gold/coin income into hearts.
	var root: Node = get_tree().get_root() if get_tree() != null else null
	var bm: Node = root.get_node_or_null("BuildingManager") if root != null else null
	var sm: Node = root.get_node_or_null("StaffManager") if root != null else null

	var active_facilities: int = 0
	var total_staff_score: float = 0.0
	if bm != null and bm.has_method("get_all_buildings"):
		for bd: Variant in bm.call("get_all_buildings"):
			if bd != null and bd.has_method("is_unlocked_and_active") and bool(bd.call("is_unlocked_and_active")):
				if float(bd.get("base_income_per_sec")) > 0.0:
					active_facilities += 1
					var sid: String = str(bd.get("staff_id"))
					if not sid.is_empty() and sm != null and sm.has_method("get_staff"):
						var st: Dictionary = sm.call("get_staff", sid) as Dictionary
						if bool(st.get("unlocked", false)):
							total_staff_score += maxf(0.0, float(st.get("service_score", 0.0)))

	if active_facilities <= 0:
		return BigNumber.zero()

	var eff_fac: float = minf(float(active_facilities), heart_fallback_max_facilities)
	var avg_staff_score: float = total_staff_score / float(active_facilities)
	var avg_hearts_per_service: float = 1.0 + avg_staff_score * (1.0 + heart_fallback_staff_weight)
	var services_per_sec: float = (eff_fac * heart_fallback_services_per_min) / 60.0
	var rate: float = maxf(heart_min_per_sec, services_per_sec * avg_hearts_per_service)
	return BigNumber.from_float(rate)


func get_heart_income_per_second_bn() -> BigNumber:
	_prune_heart_samples()
	var fallback_bn: BigNumber = get_fallback_heart_income_per_second_bn()
	if _heart_samples.is_empty():
		return fallback_bn

	var total_bn: BigNumber = BigNumber.zero()
	for s: Dictionary in _heart_samples:
		var hb: BigNumber = s.get("hearts_bn", null) as BigNumber
		if hb != null and hb.is_positive():
			total_bn = total_bn.add(hb)

	# Use at least heart_min_effective_window_sec (120s) so early bursts right after launch cannot spike rewards
	var eff_window: float = clampf(_active_playtime_sec, heart_min_effective_window_sec, heart_rolling_window_sec)
	var live_rate_bn: BigNumber = total_bn.div_float(eff_window)

	# Blend smoothly with fallback until min_samples_for_full_live & min_effective_window_sec are reached
	var sample_weight: float = clampf(float(_heart_samples.size()) / float(heart_min_samples_for_full_live), 0.0, 1.0)
	var time_weight: float = clampf(_active_playtime_sec / heart_min_effective_window_sec, 0.0, 1.0)
	var live_weight: float = minf(sample_weight, time_weight)

	var blended_bn: BigNumber
	if fallback_bn.is_positive():
		blended_bn = live_rate_bn.mul_float(live_weight).add(fallback_bn.mul_float(1.0 - live_weight))
		var max_cap_bn: BigNumber = fallback_bn.mul_float(heart_max_mult_over_fallback)
		if blended_bn.gt(max_cap_bn):
			blended_bn = max_cap_bn
	else:
		blended_bn = live_rate_bn

	var floor_bn: BigNumber = BigNumber.from_float(heart_min_per_sec)
	if blended_bn.is_positive() and blended_bn.lt(floor_bn):
		return floor_bn
	return blended_bn


# ==============================================================================
# 3. REWARD CALCULATION (EVALUATED LIVE AT USE TIME, 100% DURATION)
# ==============================================================================

func calculate_ticket_reward_bn(ticket_id: String, quantity: int = 1) -> Dictionary:
	var td: Dictionary = get_ticket_def(ticket_id)
	if td.is_empty() or quantity <= 0:
		return {"valid": false, "resource_type": "", "reward_bn": BigNumber.zero(), "reward_str": "0", "reason": "Vé không hợp lệ"}

	var res_type: String = str(td.get("resource_type", ""))
	var dur_sec: int = int(td.get("duration_seconds", 0))
	if dur_sec <= 0:
		return {"valid": false, "resource_type": res_type, "reward_bn": BigNumber.zero(), "reward_str": "0", "reason": "Thời lượng không hợp lệ"}

	var root: Node = get_tree().get_root() if get_tree() != null else null
	var rate_bn: BigNumber = BigNumber.zero()
	if res_type == "coins":
		var econ: Node = root.get_node_or_null("EconomyManager") if root != null else null
		if econ != null and econ.has_method("get_income_per_second_bn"):
			var raw_ips: Variant = econ.call("get_income_per_second_bn")
			if raw_ips is BigNumber:
				rate_bn = raw_ips as BigNumber
	elif res_type == "hearts":
		rate_bn = get_heart_income_per_second_bn()
	else:
		return {"valid": false, "resource_type": res_type, "reward_bn": BigNumber.zero(), "reward_str": "0", "reason": "Loại tài nguyên không hỗ trợ"}

	if not rate_bn.is_positive():
		var zero_msg: String = "Thu nhập xu hiện bằng 0" if res_type == "coins" else "Chưa xác định được tốc độ tim"
		return {"valid": false, "resource_type": res_type, "reward_bn": BigNumber.zero(), "reward_str": "0", "reason": zero_msg}

	# Exact BigNumber multiplication: base_rate * duration_seconds * quantity (100%, no offline penalty)
	var reward_bn: BigNumber = rate_bn.mul_float(float(dur_sec)).mul_float(float(quantity))
	if not reward_bn.is_positive():
		return {"valid": false, "resource_type": res_type, "reward_bn": BigNumber.zero(), "reward_str": "0", "reason": "Phần thưởng không hợp lệ"}

	var unit_label: String = "xu" if res_type == "coins" else "tim"
	return {
		"valid": true,
		"resource_type": res_type,
		"reward_bn": reward_bn,
		"reward_str": "%s %s" % [reward_bn.format(), unit_label],
		"reason": "",
	}


# ==============================================================================
# 4. INVENTORY & FUTURE GRANT API
# ==============================================================================

func get_ticket_count(ticket_id: String) -> int:
	return maxi(0, int(_inventory.get(ticket_id, 0)))


func get_inventory_snapshot() -> Dictionary:
	var out: Dictionary = {}
	for k: Variant in _inventory.keys():
		var qty: int = int(_inventory[k])
		if qty > 0:
			out[str(k)] = qty
	return out


func get_max_affordable_quantity(ticket_id: String) -> int:
	if not is_sellable_ticket(ticket_id):
		return 0
	var td: Dictionary = _catalog_by_id[ticket_id] as Dictionary
	var unit_price: int = int(td.get("price_gems", 0))
	if unit_price <= 0:
		return 0
	var root: Node = get_tree().get_root() if get_tree() != null else null
	var econ: Node = root.get_node_or_null("EconomyManager") if root != null else null
	if econ == null:
		return 0
	var gems: int = int(econ.call("get_balance", "gems"))
	var owned: int = get_ticket_count(ticket_id)
	var room: int = maxi(0, max_inventory_stack - owned)
	return mini(mini(int(gems / unit_price), max_purchase_quantity), room)


func grant_ticket(ticket_id: String, quantity: int, source: String = "system", tx_id: String = "") -> bool:
	## Unified API for Quest, Tutorial reward, Daily gift, Rewarded ads, and Event systems.
	if not is_valid_ticket_id(ticket_id) or quantity <= 0:
		return false
	var owned: int = get_ticket_count(ticket_id)
	if owned + quantity > max_inventory_stack:
		return false
	var final_tx: String = tx_id if not tx_id.is_empty() else _next_tx_id("grant:%s:%s" % [source, ticket_id])
	if _processed_tx_ids.has(final_tx):
		return false
	_inventory[ticket_id] = owned + quantity
	_register_tx_id(final_tx)
	_persist_save()
	ticket_granted.emit(ticket_id, quantity, source, final_tx)
	inventory_changed.emit()
	return true


# ==============================================================================
# 5. ATOMIC PURCHASE & USE TRANSACTIONS
# ==============================================================================

func purchase_ticket(ticket_id: String, quantity: int, tx_id: String = "") -> Dictionary:
	if _tx_in_flight:
		return {"ok": false, "reason": "Đang xử lý giao dịch khác"}
	if not is_sellable_ticket(ticket_id):
		return {"ok": false, "reason": "Vật phẩm chưa mở bán"}
	if quantity <= 0 or quantity > max_purchase_quantity:
		return {"ok": false, "reason": "Số lượng mua không hợp lệ"}

	var td: Dictionary = _catalog_by_id[ticket_id] as Dictionary
	var unit_price: int = int(td.get("price_gems", 0))
	if unit_price <= 0:
		return {"ok": false, "reason": "Giá vật phẩm không hợp lệ"}
	if quantity > int(2147483647 / unit_price):
		return {"ok": false, "reason": "Tổng chi phí vượt giới hạn"}

	var total_gems: int = unit_price * quantity
	var owned: int = get_ticket_count(ticket_id)
	if owned + quantity > max_inventory_stack:
		return {"ok": false, "reason": "Túi đồ đã đạt giới hạn cho loại vé này"}

	var final_tx: String = tx_id if not tx_id.is_empty() else _next_tx_id("buy:%s:%d" % [ticket_id, quantity])
	if _processed_tx_ids.has(final_tx):
		return {"ok": false, "reason": "Giao dịch đã được xử lý"}

	var root: Node = get_tree().get_root() if get_tree() != null else null
	var econ: Node = root.get_node_or_null("EconomyManager") if root != null else null
	if econ == null:
		return {"ok": false, "reason": "Không tìm thấy EconomyManager"}
	if not bool(econ.call("can_afford", "gems", total_gems)):
		var cur_gems: int = int(econ.call("get_balance", "gems"))
		return {"ok": false, "reason": "Thiếu %d đá quý" % maxi(1, total_gems - cur_gems)}

	_tx_in_flight = true
	var spent: bool = bool(econ.call("spend_currency", "gems", total_gems, "shop_buy:" + ticket_id, final_tx))
	if not spent:
		_tx_in_flight = false
		return {"ok": false, "reason": "Không thể trừ đá quý"}

	_inventory[ticket_id] = owned + quantity
	_register_tx_id(final_tx)
	_persist_save()
	_tx_in_flight = false

	ticket_purchased.emit(ticket_id, quantity, total_gems, final_tx)
	inventory_changed.emit()
	return {
		"ok": true,
		"ticket_id": ticket_id,
		"quantity": quantity,
		"total_gems": total_gems,
		"new_owned": _inventory[ticket_id],
		"tx_id": final_tx,
	}


func use_ticket(ticket_id: String, quantity: int, tx_id: String = "") -> Dictionary:
	if _tx_in_flight:
		return {"ok": false, "reason": "Đang xử lý giao dịch khác"}
	if not is_valid_ticket_id(ticket_id):
		return {"ok": false, "reason": "Vé không hợp lệ"}
	if quantity <= 0:
		return {"ok": false, "reason": "Số lượng sử dụng phải lớn hơn 0"}

	var owned: int = get_ticket_count(ticket_id)
	if quantity > owned:
		return {"ok": false, "reason": "Không đủ vé trong túi đồ"}

	var final_tx: String = tx_id if not tx_id.is_empty() else _next_tx_id("use:%s:%d" % [ticket_id, quantity])
	if _processed_tx_ids.has(final_tx):
		return {"ok": false, "reason": "Giao dịch đã được xử lý"}

	var calc: Dictionary = calculate_ticket_reward_bn(ticket_id, quantity)
	if not bool(calc.get("valid", false)):
		return {"ok": false, "reason": str(calc.get("reason", "Không thể tính phần thưởng"))}

	var res_type: String = str(calc.get("resource_type", ""))
	var reward_bn: BigNumber = calc.get("reward_bn", null) as BigNumber
	if reward_bn == null or not reward_bn.is_positive():
		return {"ok": false, "reason": "Phần thưởng bằng 0, không tiêu hao vé"}

	var root: Node = get_tree().get_root() if get_tree() != null else null
	var econ: Node = root.get_node_or_null("EconomyManager") if root != null else null
	if econ == null:
		return {"ok": false, "reason": "Không tìm thấy EconomyManager"}

	_tx_in_flight = true
	var added: bool = bool(econ.call("add_currency_bn", res_type, reward_bn, "shop_ticket:" + ticket_id, final_tx))
	if not added:
		_tx_in_flight = false
		return {"ok": false, "reason": "Không thể cộng phần thưởng"}

	var remain: int = owned - quantity
	if remain > 0:
		_inventory[ticket_id] = remain
	else:
		_inventory.erase(ticket_id)
	_register_tx_id(final_tx)
	_persist_save()
	_tx_in_flight = false

	ticket_used.emit(ticket_id, quantity, res_type, reward_bn.clone(), final_tx)
	inventory_changed.emit()
	return {
		"ok": true,
		"ticket_id": ticket_id,
		"quantity": quantity,
		"resource_type": res_type,
		"reward_bn": reward_bn.clone(),
		"reward_str": str(calc.get("reward_str", "")),
		"remaining_owned": remain,
		"tx_id": final_tx,
	}


# ==============================================================================
# 6. SAVE / LOAD & TRANSACTION GUARD
# ==============================================================================

func _next_tx_id(prefix: String) -> String:
	_tx_counter += 1
	return "shop:%s:%d:%d" % [prefix, Time.get_ticks_usec(), _tx_counter]


func _register_tx_id(tx_id: String) -> void:
	if tx_id.is_empty() or _processed_tx_ids.has(tx_id):
		return
	_processed_tx_ids[tx_id] = true
	_tx_id_order.append(tx_id)
	while _tx_id_order.size() > MAX_TRACKED_TX_IDS:
		var oldest: String = _tx_id_order.pop_front()
		_processed_tx_ids.erase(oldest)


func _persist_save() -> void:
	var root: Node = get_tree().get_root() if get_tree() != null else null
	var gm: Node = root.get_node_or_null("GameManager") if root != null else null
	if gm != null and bool(gm.get("is_initialized")) and gm.has_method("save_current_state"):
		gm.call("save_current_state")


func export_save_data() -> Dictionary:
	return {
		"inventory": get_inventory_snapshot(),
		"processed_tx_ids": _tx_id_order.duplicate(),
	}


func load_from_save(save_data: Dictionary) -> void:
	_inventory.clear()
	_processed_tx_ids.clear()
	_tx_id_order.clear()
	reset_heart_samples()

	var state: Variant = save_data.get("state", {})
	if not (state is Dictionary):
		return
	var shop_data: Variant = (state as Dictionary).get("shop", {})
	if not (shop_data is Dictionary) or (shop_data as Dictionary).is_empty():
		return
	var sd: Dictionary = shop_data as Dictionary

	var raw_inv: Variant = sd.get("inventory", {})
	if raw_inv is Dictionary:
		for k: Variant in (raw_inv as Dictionary).keys():
			var tid: String = str(k)
			var qty: int = clampi(int((raw_inv as Dictionary)[k]), 0, max_inventory_stack)
			if qty > 0 and is_valid_ticket_id(tid):
				_inventory[tid] = qty

	var raw_tx: Variant = sd.get("processed_tx_ids", [])
	if raw_tx is Array:
		for item: Variant in (raw_tx as Array):
			_register_tx_id(str(item))
	inventory_changed.emit()
