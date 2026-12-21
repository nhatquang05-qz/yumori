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
signal gift_reward_claimed(reward_id: String, resource_type: String, reward_str: String, reward_icon_id: String, tx_id: String)
signal ad_reward_pending(reward_id: String)
signal ad_reward_not_earned(reward_id: String, reason: String)
signal offer_purchased(offer_id: String, price_gems: int, tx_id: String)
signal starter_chest_claimed(rewards_list: Array[Dictionary], tx_id: String)
signal rewards_state_changed()

const DEFAULT_CATALOG_PATH: String = "res://data/shop_catalog.json"
const DEFAULT_REWARDS_PATH: String = "res://data/shop_rewards.json"
const DEFAULT_OFFERS_PATH: String = "res://data/shop_offers.json"
const PENDING_AD_GRACE_SEC: int = 15
const PENDING_AD_ORPHAN_SEC: int = 300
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

# D5.4.4 Free gifts, rewarded ads, cooldowns & daily limits (timestamp-based, UTC daily reset)
var clock_override_unix: int = -1 # >= 0 for deterministic isolated tests
var _reward_defs_list: Array[Dictionary] = []
var _reward_defs_by_id: Dictionary = {} # reward_id -> Dictionary
var _reward_states: Dictionary = {} # reward_id -> { last_claim_timestamp, next_available_timestamp, daily_claim_count, daily_reset_date }
var _highest_seen_unix: int = 0
var _pending_ad_requests: Dictionary = {} # request_id -> { reward_id, snapshot, earned, closed, created_unix, closed_unix, retry_at? }
var _active_ad_request_id: String = ""
const REWARD_RETRY_MS := 3000

# D5.4.5 Special offers & Starter chest state
var _offer_defs_list: Array[Dictionary] = []
var _offer_defs_by_id: Dictionary = {}
var _starter_chest_claimed: bool = false


func _pending_quote(reward_id: String) -> Dictionary:
	for req: Dictionary in _pending_ad_requests.values():
		if req.earned and (reward_id.is_empty() or req.reward_id == reward_id):
			return req.snapshot
	return {}


func has_pending_reward(reward_id := "") -> bool:
	return not _pending_quote(reward_id).is_empty()


func has_pending_sakura() -> bool:
	return has_pending_reward("gift_video_sakura")


func is_committing_sakura(tx: String) -> bool:
	var req: Dictionary = _pending_ad_requests.get(tx, {})
	return _tx_in_flight and req.get("reward_id") == "gift_video_sakura" and req.earned and _processed_tx_ids.has(tx)


func register_sakura_video(definition: Dictionary) -> void:
	# Only the garden shows this card. Reuse the shared request and daily ledger.
	_reward_defs_by_id[definition.id] = definition


func _ready() -> void:
	load_catalog()
	load_rewards_config()
	load_offers_config()
	_bind_signals()


func _process(delta: float) -> void:
	if _is_app_backgrounded:
		return
	var dt: float = clampf(delta, 0.0, 0.25)
	_active_playtime_sec += dt
	if _tx_in_flight or _pending_ad_requests.is_empty():
		return
	for tx: String in _pending_ad_requests.keys():
		var req: Dictionary = _pending_ad_requests.get(tx, {})
		if req.has("retry_at") and Time.get_ticks_msec() >= req.retry_at:
			_settle_ad(tx, req)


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
	var ads: Node = root.get_node_or_null("RewardedAdsManager")
	if ads != null:
		if ads.has_signal("reward_earned"):
			ads.reward_earned.connect(_on_ad_reward_earned)
		if ads.has_signal("ad_closed"):
			ads.ad_closed.connect(_on_ad_closed)
		if ads.has_signal("ad_failed"):
			ads.ad_failed.connect(_on_ad_failed)
		if ads.has_signal("state_changed"):
			ads.state_changed.connect(func(_st: int) -> void: rewards_state_changed.emit())
	var bm_buff: Node = root.get_node_or_null("BuffManager")
	if bm_buff != null and bm_buff.has_signal("buffs_changed"):
		bm_buff.buffs_changed.connect(func() -> void: rewards_state_changed.emit())
	var tut: Node = root.get_node_or_null("TutorialManager")
	if tut != null and tut.has_signal("tutorial_finished"):
		tut.tutorial_finished.connect(func(_sk: bool) -> void: rewards_state_changed.emit())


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


func grant_ticket_batch_no_save(tickets: Array[Dictionary], source: String, tx_prefix: String) -> Dictionary:
	## Atomic in-memory ticket batch grant used by AttendanceManager (validates all stacks first,
	## mutates without mid-flight _persist_save() so caller can persist once or roll back cleanly).
	var needed_by_id: Dictionary = {}
	for td: Dictionary in tickets:
		var tid: String = str(td.get("ticket_id", ""))
		var qty: int = int(td.get("quantity", 0))
		if not is_valid_ticket_id(tid) or qty <= 0:
			return {"ok": false, "reason": "Vé thưởng không hợp lệ"}
		needed_by_id[tid] = int(needed_by_id.get(tid, 0)) + qty

	for tid_k: String in needed_by_id.keys():
		var owned: int = get_ticket_count(tid_k)
		var add_qty: int = int(needed_by_id[tid_k])
		if owned + add_qty > max_inventory_stack:
			var tdef: Dictionary = get_ticket_def(tid_k)
			return {
				"ok": false,
				"reason": "Túi đồ đã đầy (%s tối đa %d)" % [str(tdef.get("display_name", tid_k)), max_inventory_stack],
			}
		var tx_id: String = "%s:ticket:%s" % [tx_prefix, tid_k]
		if _processed_tx_ids.has(tx_id):
			return {"ok": false, "reason": "Giao dịch vé đã được xử lý"}

	for tid_k2: String in needed_by_id.keys():
		var add_qty2: int = int(needed_by_id[tid_k2])
		_inventory[tid_k2] = get_ticket_count(tid_k2) + add_qty2
		_register_tx_id("%s:ticket:%s" % [tx_prefix, tid_k2])

	return {"ok": true, "source": source}


func capture_transaction_snapshot() -> Dictionary:
	return {
		"inventory": _inventory.duplicate(true),
		"starter_chest": _starter_chest_claimed,
		"reward_states": _reward_states.duplicate(true),
		"processed_tx_ids": _processed_tx_ids.duplicate(true),
		"tx_id_order": _tx_id_order.duplicate(),
	}


func restore_transaction_snapshot(snap: Dictionary) -> void:
	if snap.is_empty():
		return
	# The monotonic clock is not part of a reward transaction.
	_starter_chest_claimed = snap.get("starter_chest", _starter_chest_claimed)
	_reward_states = snap.get("reward_states", _reward_states).duplicate(true)
	_inventory = (snap.get("inventory", {}) as Dictionary).duplicate(true)
	_processed_tx_ids = (snap.get("processed_tx_ids", {}) as Dictionary).duplicate(true)
	_tx_id_order.clear()
	for raw_tid: Variant in (snap.get("tx_id_order", []) as Array):
		_tx_id_order.append(str(raw_tid))


func emit_batch_committed(tickets_granted: bool) -> void:
	if tickets_granted:
		inventory_changed.emit()
	rewards_state_changed.emit()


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
	if _processed_tx_ids.has(final_tx) or _pending_ad_requests.has(final_tx):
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

	var before := _begin_reward(econ)
	var remain: int = owned - quantity
	if remain > 0:
		_inventory[ticket_id] = remain
	else:
		_inventory.erase(ticket_id)
	var result := _save_reward(before, final_tx, "shop_ticket:" + ticket_id, res_type, reward_bn)
	if not result.ok:
		return result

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


func _save_manager_ready(gm: Node) -> bool:
	return gm != null and gm.has_method("save_current_state") and bool(gm.get("is_initialized"))


func _persist_save(op: Dictionary = {}) -> bool:
	var gm := get_node_or_null("/root/GameManager")
	if not _save_manager_ready(gm):
		return false
	return gm.save_current_state() if op.is_empty() else gm.save_current_state(op)


func _begin_reward(econ: Node) -> Dictionary:
	_tx_in_flight = true
	return {"econ": econ, "wallet": econ.capture_transaction_snapshot(), "shop": capture_transaction_snapshot()}


# Stage the wallet silently alongside inventory/limits. Publish only after the single write.
func _save_reward(before: Dictionary, tx: String, reason: String, currency := "",
		amount: BigNumber = null, op: Dictionary = {}) -> Dictionary:
	var econ: Node = before.econ
	var result := {"ok": true}
	if amount != null and not econ.add_currency_bn_silent(currency, amount, reason, tx):
		result = {"ok": false, "reason": "Không thể cộng phần thưởng."}
	else:
		_register_tx_id(tx)
		if not _persist_save(op):
			result = {"ok": false, "save_failed": _save_manager_ready(get_node_or_null("/root/GameManager")), "reason": "Không thể lưu phần thưởng. Vui lòng thử lại."}
	if not result.ok:
		restore_transaction_snapshot(before.shop)
		econ.restore_transaction_snapshot(before.wallet)
	else:
		if _pending_ad_requests.has(tx):
			_pending_ad_requests.erase(tx)
			if _active_ad_request_id == tx:
				_active_ad_request_id = ""
		if amount != null:
			econ.mark_clean_after_save()
			econ.emit_currency_committed(currency, amount, reason)
	_tx_in_flight = false
	return result


func export_save_data() -> Dictionary:
	return {
		"inventory": get_inventory_snapshot(),
		"processed_tx_ids": _tx_id_order.duplicate(),
		"rewards": {
			"highest_seen_unix": _highest_seen_unix,
			"states": _reward_states.duplicate(true),
		},
		"offers": {
			"starter_chest_claimed": _starter_chest_claimed,
		},
	}


func load_from_save(save_data: Dictionary) -> void:
	_inventory.clear()
	_processed_tx_ids.clear()
	_tx_id_order.clear()
	_reward_states.clear()
	_pending_ad_requests.clear()
	_active_ad_request_id = ""
	_highest_seen_unix = 0
	_starter_chest_claimed = false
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

	var raw_rew: Variant = sd.get("rewards", {})
	if raw_rew is Dictionary:
		var rd: Dictionary = raw_rew as Dictionary
		_highest_seen_unix = maxi(0, int(rd.get("highest_seen_unix", 0)))
		var raw_st: Variant = rd.get("states", {})
		if raw_st is Dictionary:
			for rk: Variant in (raw_st as Dictionary).keys():
				var rid: String = str(rk)
				var entry: Variant = (raw_st as Dictionary)[rk]
				if entry is Dictionary and (_reward_defs_by_id.has(rid) or rid == "gift_video_sakura"):
					var ed: Dictionary = entry as Dictionary
					_reward_states[rid] = {
						"last_claim_timestamp": maxi(0, int(ed.get("last_claim_timestamp", 0))),
						"next_available_timestamp": maxi(0, int(ed.get("next_available_timestamp", 0))),
						"daily_claim_count": maxi(0, int(ed.get("daily_claim_count", 0))),
						"daily_reset_date": str(ed.get("daily_reset_date", "")),
					}

	var raw_off: Variant = sd.get("offers", {})
	if raw_off is Dictionary:
		_starter_chest_claimed = bool((raw_off as Dictionary).get("starter_chest_claimed", false))
	inventory_changed.emit()
	rewards_state_changed.emit()


# ==============================================================================
# 7. FREE GIFTS, REWARDED ADS, COOLDOWNS & DAILY LIMITS (D5.4.4)
# ==============================================================================

func load_rewards_config(path: String = DEFAULT_REWARDS_PATH) -> bool:
	_reward_defs_list.clear()
	_reward_defs_by_id.clear()
	if not FileAccess.file_exists(path):
		push_warning("ShopManager: Rewards config not found at %s" % path)
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return false
	var raw_list: Variant = (parsed as Dictionary).get("rewards", [])
	if raw_list is Array:
		for raw_r: Variant in (raw_list as Array):
			if not (raw_r is Dictionary):
				continue
			var rd: Dictionary = (raw_r as Dictionary).duplicate(true)
			var rid: String = str(rd.get("id", ""))
			if rid.is_empty() or rid == "gift_video_sakura":
				continue
			_reward_defs_list.append(rd)
			_reward_defs_by_id[rid] = rd
	return not _reward_defs_by_id.is_empty()


func get_effective_now_unix() -> int:
	## Monotonic UTC unix clock protected against device clock rollback.
	var raw_now: int = clock_override_unix if clock_override_unix >= 0 else int(Time.get_unix_time_from_system())
	if raw_now > _highest_seen_unix:
		_highest_seen_unix = raw_now
	return maxi(raw_now, _highest_seen_unix)


func get_utc_date_key(unix_ts: int) -> String:
	return Time.get_date_string_from_unix_time(unix_ts)


func get_seconds_until_daily_reset() -> int:
	var now_u: int = get_effective_now_unix()
	var sec_in_day: int = now_u % 86400
	return maxi(1, 86400 - sec_in_day)


func _ensure_reward_state(reward_id: String, now_u: int, create := true) -> Dictionary:
	var today_utc: String = get_utc_date_key(now_u)
	if not _reward_states.has(reward_id):
		if not create:
			return {}
		_reward_states[reward_id] = {
			"last_claim_timestamp": 0,
			"next_available_timestamp": 0,
			"daily_claim_count": 0,
			"daily_reset_date": today_utc,
		}
	var st: Dictionary = _reward_states[reward_id] as Dictionary
	var saved_date: String = str(st.get("daily_reset_date", ""))
	# Only reset daily count when effective monotonic UTC date moves forward (never on rollback!)
	if saved_date.is_empty() or today_utc > saved_date:
		st["daily_claim_count"] = 0
		st["daily_reset_date"] = today_utc
	return st


func get_reward_cooldown_remaining(reward_id: String) -> int:
	if not _reward_defs_by_id.has(reward_id):
		return 0
	var now_u: int = get_effective_now_unix()
	var st: Dictionary = _ensure_reward_state(reward_id, now_u, false)
	var next_ts: int = int(st.get("next_available_timestamp", 0))
	return maxi(0, next_ts - now_u)


func get_reward_daily_remaining(reward_id: String) -> int:
	if not _reward_defs_by_id.has(reward_id):
		return 0
	var rd: Dictionary = _reward_defs_by_id[reward_id] as Dictionary
	var limit: int = maxi(1, int(rd.get("daily_limit", 1)))
	var now_u: int = get_effective_now_unix()
	var st: Dictionary = _ensure_reward_state(reward_id, now_u, false)
	return maxi(0, limit - int(st.get("daily_claim_count", 0)))


func calculate_gift_reward(reward_id: String) -> Dictionary:
	if not _reward_defs_by_id.has(reward_id):
		return {"valid": false, "reason": "Phần thưởng không hợp lệ"}
	var rd: Dictionary = _reward_defs_by_id[reward_id] as Dictionary
	var rtype: String = str(rd.get("reward_type", ""))
	var dur_sec: int = int(rd.get("duration_seconds", 0))
	var fixed_amt: int = int(rd.get("amount", 0))
	var tid: String = str(rd.get("ticket_id", ""))
	var reward_icon: String = str(rd.get("reward_icon_id", rd.get("icon_id", "reward_gold")))
	var root: Node = get_tree().get_root() if get_tree() != null else null

	match rtype:
		"sakura_petals":
			return {"valid": fixed_amt > 0, "resource_type": rtype, "reward_type": rtype, "amount": fixed_amt,
				"reward_str": "+%d Sakura" % fixed_amt, "reward_icon_id": reward_icon}
		"coins_duration":
			var econ: Node = root.get_node_or_null("EconomyManager") if root != null else null
			var ips_bn: BigNumber = econ.call("get_income_per_second_bn") as BigNumber if (econ != null and econ.has_method("get_income_per_second_bn")) else BigNumber.zero()
			if ips_bn == null or not ips_bn.is_positive() or dur_sec <= 0:
				return {"valid": false, "resource_type": "coins", "reward_bn": BigNumber.zero(), "reward_str": "0 xu", "reward_icon_id": reward_icon, "reason": "Thu nhập xu hiện bằng 0"}
			var rew_c: BigNumber = ips_bn.mul_float(float(dur_sec))
			return {"valid": true, "reward_type": rtype, "resource_type": "coins", "reward_bn": rew_c, "reward_str": "%s xu" % rew_c.format(), "reward_icon_id": reward_icon, "reason": ""}
		"hearts_duration":
			var h_rate: BigNumber = get_heart_income_per_second_bn()
			if h_rate == null or not h_rate.is_positive() or dur_sec <= 0:
				return {"valid": false, "resource_type": "hearts", "reward_bn": BigNumber.zero(), "reward_str": "0 tim", "reward_icon_id": reward_icon, "reason": "Chưa xác định được tốc độ tim"}
			var rew_h: BigNumber = h_rate.mul_float(float(dur_sec))
			return {"valid": true, "reward_type": rtype, "resource_type": "hearts", "reward_bn": rew_h, "reward_str": "%s tim" % rew_h.format(), "reward_icon_id": reward_icon, "reason": ""}
		"gems_fixed":
			if fixed_amt <= 0:
				return {"valid": false, "resource_type": "gems", "reward_bn": BigNumber.zero(), "reward_str": "0 đá quý", "reward_icon_id": reward_icon, "reason": "Số lượng đá quý không hợp lệ"}
			var rew_g: BigNumber = BigNumber.from_int(fixed_amt)
			return {"valid": true, "reward_type": rtype, "resource_type": "gems", "reward_bn": rew_g, "reward_str": "%d đá quý" % fixed_amt, "reward_icon_id": reward_icon, "reason": ""}
		"ticket":
			if tid.is_empty() or not is_valid_ticket_id(tid) or fixed_amt <= 0:
				return {"valid": false, "resource_type": "coins", "ticket_id": tid, "amount": fixed_amt, "reward_str": "", "reward_icon_id": reward_icon, "reason": "Vé thưởng không hợp lệ"}
			var td: Dictionary = get_ticket_def(tid)
			return {"valid": true, "reward_type": rtype, "resource_type": "ticket", "ticket_id": tid, "amount": fixed_amt, "reward_str": "×%d %s" % [fixed_amt, str(td.get("display_name", tid))], "reward_icon_id": reward_icon, "reason": ""}
	return {"valid": false, "reason": "Loại phần thưởng không hỗ trợ"}


func has_claimable_free_gift() -> bool:
	## True ONLY when a non-ad free gift is ready to claim (never lights red dot for ad-only rewards).
	for rd: Dictionary in _reward_defs_list:
		if bool(rd.get("requires_ad", true)):
			continue
		var rid: String = str(rd.get("id", ""))
		if get_reward_daily_remaining(rid) > 0 and get_reward_cooldown_remaining(rid) <= 0:
			var calc: Dictionary = calculate_gift_reward(rid)
			if bool(calc.get("valid", false)):
				return true
	return false


func claim_free_gift(reward_id: String, tx_id: String = "") -> Dictionary:
	if _tx_in_flight:
		return {"ok": false, "reason": "Đang xử lý giao dịch khác"}
	if not _reward_defs_by_id.has(reward_id):
		return {"ok": false, "reason": "Quà không tồn tại"}
	var rd: Dictionary = _reward_defs_by_id[reward_id] as Dictionary
	if bool(rd.get("requires_ad", true)):
		return {"ok": false, "reason": "Phần thưởng này yêu cầu xem quảng cáo"}

	var final_tx: String = tx_id if not tx_id.is_empty() else _next_tx_id("free:" + reward_id)
	if _processed_tx_ids.has(final_tx) or _pending_ad_requests.has(final_tx):
		return {"ok": false, "reason": "Quà này đã được nhận"}

	if get_reward_daily_remaining(reward_id) <= 0:
		return {"ok": false, "reason": "Đã nhận hết lượt hôm nay"}
	if get_reward_cooldown_remaining(reward_id) > 0:
		return {"ok": false, "reason": "Đang hồi chiêu"}

	var snap: Dictionary = calculate_gift_reward(reward_id)
	if not bool(snap.get("valid", false)):
		return {"ok": false, "reason": str(snap.get("reason", "Không thể tính phần thưởng"))}

	return _commit_gift_reward(reward_id, snap, final_tx)


func _prune_expired_pending_ad_requests() -> void:
	## Bounded pending ad request lifetime: cleans up closed requests after PENDING_AD_GRACE_SEC.
	var now_u: int = get_effective_now_unix()
	var to_erase: Array[String] = []
	for rid: String in _pending_ad_requests.keys():
		var req: Dictionary = _pending_ad_requests[rid] as Dictionary
		var is_closed: bool = bool(req.get("closed", false))
		var created_u: int = int(req.get("created_unix", now_u))
		var closed_u: int = int(req.get("closed_unix", now_u))
		if req.earned:
			continue
		if is_closed and (now_u - closed_u) >= PENDING_AD_GRACE_SEC:
			to_erase.append(rid)
		elif not is_closed and (now_u - created_u) >= PENDING_AD_ORPHAN_SEC:
			to_erase.append(rid)
	for k: String in to_erase:
		_pending_ad_requests.erase(k)
		if k == _active_ad_request_id:
			_active_ad_request_id = ""


func _has_pending_grace_for_reward(reward_id: String) -> bool:
	_prune_expired_pending_ad_requests()
	for req_v: Variant in _pending_ad_requests.values():
		if req_v is Dictionary:
			var req: Dictionary = req_v as Dictionary
			if str(req.get("reward_id", "")) == reward_id:
				return true
	return false


func request_ad_reward(reward_id: String, request_id: String = "") -> Dictionary:
	_prune_expired_pending_ad_requests()
	if has_pending_reward():
		return {"ok": false, "reason": "Đang thử lưu quà video. Không cần xem lại."}
	if _tx_in_flight or not _active_ad_request_id.is_empty():
		return {"ok": false, "reason": "Đang có quảng cáo đang xử lý"}
	if _has_pending_grace_for_reward(reward_id):
		return {"ok": false, "reason": "Đang xác nhận phần thưởng quảng cáo trước đó"}
	if not _reward_defs_by_id.has(reward_id):
		return {"ok": false, "reason": "Phần thưởng không tồn tại"}
	var rd: Dictionary = _reward_defs_by_id[reward_id] as Dictionary
	if not bool(rd.get("requires_ad", false)):
		return claim_free_gift(reward_id, request_id)

	if get_reward_daily_remaining(reward_id) <= 0:
		return {"ok": false, "reason": "Đã nhận hết lượt hôm nay"}
	if get_reward_cooldown_remaining(reward_id) > 0:
		return {"ok": false, "reason": "Đang hồi chiêu"}

	var root: Node = get_tree().get_root() if get_tree() != null else null
	var ads: Node = root.get_node_or_null("RewardedAdsManager") if root != null else null
	if ads == null or not bool(ads.call("is_available")):
		return {"ok": false, "reason": "Chưa có quảng cáo"}
	if not bool(ads.call("is_ready")):
		ads.call("preload_rewarded")
		return {"ok": false, "reason": "Quảng cáo đang tải, vui lòng thử lại"}

	# Lock exact reward value BEFORE opening ad so preview and granted reward match 100%
	var snap: Dictionary = calculate_gift_reward(reward_id)
	if not bool(snap.get("valid", false)):
		return {"ok": false, "reason": str(snap.get("reason", "Không có phần thưởng hợp lệ"))}

	var rid_req: String = request_id if not request_id.is_empty() else _next_tx_id("ad:" + reward_id)
	if _processed_tx_ids.has(rid_req) or _pending_ad_requests.has(rid_req):
		return {"ok": false, "reason": "Yêu cầu quảng cáo bị trùng"}

	var now_u: int = get_effective_now_unix()
	var quote := snap.duplicate(true)
	if snap.has("reward_bn"):
		quote.reward_bn = snap.reward_bn.clone()
	_pending_ad_requests[rid_req] = {
		"reward_id": reward_id,
		"snapshot": quote,
		"earned": false,
		"closed": false,
		"created_unix": now_u,
		"closed_unix": 0,
	}
	_active_ad_request_id = rid_req

	var placement: String = str(rd.get("placement_id", reward_id))
	var shown: bool = bool(ads.call("show_rewarded", placement, rid_req))
	if not shown:
		_pending_ad_requests.erase(rid_req)
		_active_ad_request_id = ""
		return {"ok": false, "reason": "Không thể mở quảng cáo"}

	rewards_state_changed.emit()
	return {"ok": true, "request_id": rid_req, "reward_id": reward_id, "snapshot": snap}


func _on_ad_reward_earned(request_id: String) -> void:
	_prune_expired_pending_ad_requests()
	if request_id.is_empty() or not _pending_ad_requests.has(request_id):
		return
	var req: Dictionary = _pending_ad_requests[request_id] as Dictionary
	if _processed_tx_ids.has(request_id):
		return
	if req.get("earned", false):
		return
	req["earned"] = true
	_settle_ad(request_id, req)


func _settle_ad(tx: String, req: Dictionary) -> void:
	# An earned request owns the original quote even if the provider already closed.
	if _tx_in_flight:
		req.retry_at = Time.get_ticks_msec() + REWARD_RETRY_MS
		return
	var result := _commit_gift_reward(req.reward_id, req.snapshot, tx)
	if result.ok:
		return
	if result.get("save_failed", false):
		req.retry_at = Time.get_ticks_msec() + REWARD_RETRY_MS
		if not req.get("notified", false):
			req.notified = true
			ad_reward_pending.emit(req.reward_id)
			rewards_state_changed.emit()
		return
	_pending_ad_requests.erase(tx)
	if _active_ad_request_id == tx:
		_active_ad_request_id = ""
	ad_reward_not_earned.emit(req.reward_id, result.reason)
	rewards_state_changed.emit()


func _on_ad_closed(request_id: String) -> void:
	_prune_expired_pending_ad_requests()
	if request_id == _active_ad_request_id:
		_active_ad_request_id = ""
	var req: Dictionary = _pending_ad_requests.get(request_id, {})
	if req.is_empty() or req.closed:
		return
	req.closed = true
	req.closed_unix = get_effective_now_unix()
	if not req.earned:
		ad_reward_not_earned.emit(req.reward_id, "Bạn đã đóng quảng cáo trước khi đủ điều kiện nhận thưởng.")
		rewards_state_changed.emit()


func _on_ad_failed(request_id: String, reason: String) -> void:
	if request_id == _active_ad_request_id:
		_active_ad_request_id = ""
	var req: Dictionary = _pending_ad_requests.get(request_id, {})
	if req.is_empty() or req.earned:
		return
	_pending_ad_requests.erase(request_id)
	ad_reward_not_earned.emit(req.reward_id, reason if not reason.is_empty() else "Quảng cáo gặp lỗi")
	rewards_state_changed.emit()


func _commit_gift_reward(reward_id: String, snap: Dictionary, tx_id: String) -> Dictionary:
	if _tx_in_flight:
		return {"ok": false, "reason": "Đang xử lý giao dịch khác"}
	if _processed_tx_ids.has(tx_id):
		return {"ok": false, "reason": "Giao dịch đã được cấp thưởng"}
	if get_reward_daily_remaining(reward_id) <= 0:
		return {"ok": false, "reason": "Đã đạt giới hạn lượt hôm nay"}
	if get_reward_cooldown_remaining(reward_id) > 0:
		return {"ok": false, "reason": "Đang hồi chiêu"}

	var rd: Dictionary = _reward_defs_by_id[reward_id] as Dictionary
	var rtype: String = str(snap.get("reward_type", rd.get("reward_type", "")))
	if rd.get("requires_ad", true):
		var request: Dictionary = _pending_ad_requests.get(tx_id, {})
		if request.get("reward_id") != reward_id or not request.earned:
			return {"ok": false, "reason": "Chưa xác nhận phần thưởng"}
	if (reward_id == "gift_video_sakura") != (rtype == "sakura_petals"):
		return {"ok": false, "reason": "Chưa xác nhận phần thưởng"}
	var res_type: String = str(snap.get("resource_type", "coins"))
	var rew_str: String = str(snap.get("reward_str", ""))
	var rew_icon: String = str(snap.get("reward_icon_id", "reward_gold"))
	var root: Node = get_tree().get_root() if get_tree() != null else null
	var econ: Node = root.get_node_or_null("EconomyManager") if root != null else null

	if econ == null:
		return {"ok": false, "reason": "Chưa sẵn sàng nhận thưởng."}
	var tid := str(snap.get("ticket_id", ""))
	var qty := int(snap.get("amount", 0))
	var amount := snap.get("reward_bn") as BigNumber
	if rtype == "ticket":
		if not is_valid_ticket_id(tid) or qty <= 0 or get_ticket_count(tid) + qty > max_inventory_stack:
			return {"ok": false, "reason": "Không thể thêm vé vào túi đồ."}
	elif rtype != "sakura_petals" and (amount == null or not amount.is_positive()):
		return {"ok": false, "reason": "Phần thưởng không hợp lệ."}

	var before := _begin_reward(econ)
	if rtype == "ticket":
		_inventory[tid] = get_ticket_count(tid) + qty
	var now_u: int = get_effective_now_unix()
	var st: Dictionary = _ensure_reward_state(reward_id, now_u)
	var cd_sec: int = maxi(0, int(rd.get("cooldown_seconds", 0)))
	st["last_claim_timestamp"] = now_u
	st["next_available_timestamp"] = now_u + cd_sec if cd_sec > 0 else 0
	st["daily_claim_count"] = int(st.get("daily_claim_count", 0)) + 1
	var op := {"video": tx_id} if rtype == "sakura_petals" else {}
	var result := _save_reward(before, tx_id, "shop_reward:" + reward_id, res_type, amount, op)
	if not result.ok:
		return result
	if rtype == "ticket":
		ticket_granted.emit(tid, qty, "shop_reward:" + reward_id, tx_id)
	gift_reward_claimed.emit(reward_id, res_type, rew_str, rew_icon, tx_id)
	inventory_changed.emit()
	rewards_state_changed.emit()
	return {
		"ok": true,
		"reward_id": reward_id,
		"resource_type": res_type,
		"reward_str": rew_str,
		"reward_icon_id": rew_icon,
		"tx_id": tx_id,
	}


func get_gift_rewards_view_model() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var root: Node = get_tree().get_root() if get_tree() != null else null
	var ads: Node = root.get_node_or_null("RewardedAdsManager") if root != null else null
	var ads_avail: bool = (ads != null and bool(ads.call("is_available")))
	var ads_ready: bool = (ads != null and bool(ads.call("is_ready")))
	var ads_state: int = int(ads.call("get_state")) if ads != null else 0
	var reset_in: int = get_seconds_until_daily_reset()

	for rd: Dictionary in _reward_defs_list:
		var rid: String = str(rd.get("id", ""))
		var req_ad: bool = bool(rd.get("requires_ad", true))
		var limit: int = maxi(1, int(rd.get("daily_limit", 1)))
		var daily_rem: int = get_reward_daily_remaining(rid)
		var cd_rem: int = get_reward_cooldown_remaining(rid)
		var calc := _pending_quote(rid)
		var waiting := not calc.is_empty()
		if not waiting:
			calc = calculate_gift_reward(rid)
		var valid_rew: bool = bool(calc.get("valid", false))
		var res_type: String = str(calc.get("resource_type", "coins"))
		if res_type == "ticket":
			res_type = "coins"
		var val_txt: String = "+%s" % str(calc.get("reward_str", "")) if valid_rew else str(calc.get("reason", "Chưa có phần thưởng"))

		var sub_txt: String = "Còn %d/%d lượt hôm nay" % [daily_rem, limit]
		var tx_kind: String = "ad" if req_ad else "free"
		var action_type: String = "shop_watch_ad" if req_ad else "shop_claim_free"
		var action_label: String = "Nhận ngay"
		var enabled: bool = false
		var status_tag: String = ""

		if daily_rem <= 0:
			tx_kind = "daily_exhausted"
			action_label = "Đã nhận hết hôm nay"
			sub_txt = "Làm mới sau %s" % _format_hms(reset_in)
			enabled = false
		elif cd_rem > 0:
			tx_kind = "cooldown"
			enabled = false
		elif not req_ad:
			tx_kind = "free"
			action_label = "Nhận ngay"
			enabled = valid_rew
		else:
			tx_kind = "ad"
			if has_pending_reward():
				status_tag = "Đang thử lưu, không cần xem lại" if waiting else "Đang lưu quà video"
			elif not ads_avail:
				status_tag = "Chưa có quảng cáo"
				enabled = false
			elif ads_state == 1: # LOADING
				status_tag = "Đang tải..."
				enabled = false
			elif ads_ready and valid_rew:
				enabled = true
			else:
				status_tag = "Chưa có quảng cáo"
				enabled = false

		out.append({
			"id": rid,
			"icon_id": str(rd.get("icon_id", "gift_free")),
			"title": str(rd.get("display_name", rid)),
			"subtitle": sub_txt,
			"value_text": val_txt,
			"resource_type": res_type,
			"tx_kind": tx_kind,
			"coming_soon": false,
			"status_tag": status_tag,
			"requires_ad": req_ad,
			"daily_remaining": daily_rem,
			"daily_limit": limit,
			"cooldown_seconds": cd_rem,
			"reset_in_seconds": reset_in,
			"action_label": action_label,
			"action_type": action_type,
			"enabled": enabled,
		})
	return out


static func _format_hms(seconds: int) -> String:
	var s: int = maxi(0, seconds)
	var h: int = int(s / 3600)
	var m: int = int((s % 3600) / 60)
	var sec: int = s % 60
	if h > 0:
		return "%02d:%02d:%02d" % [h, m, sec]
	return "%02d:%02d" % [m, sec]


# ==============================================================================
# 8. SPECIAL OFFERS (BUFFS) & ONE-TIME STARTER CHEST (D5.4.5)
# ==============================================================================

func load_offers_config(path: String = DEFAULT_OFFERS_PATH) -> bool:
	_offer_defs_list.clear()
	_offer_defs_by_id.clear()
	if not FileAccess.file_exists(path):
		push_warning("ShopManager: Offers config not found at %s" % path)
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return false
	var raw_list: Variant = (parsed as Dictionary).get("offers", [])
	if raw_list is Array:
		for raw_o: Variant in (raw_list as Array):
			if not (raw_o is Dictionary):
				continue
			var od: Dictionary = (raw_o as Dictionary).duplicate(true)
			var oid: String = str(od.get("id", ""))
			if oid.is_empty():
				continue
			_offer_defs_list.append(od)
			_offer_defs_by_id[oid] = od
	return not _offer_defs_by_id.is_empty()


func get_offer_def(offer_id: String) -> Dictionary:
	if _offer_defs_by_id.has(offer_id):
		return (_offer_defs_by_id[offer_id] as Dictionary).duplicate(true)
	return {}


func is_starter_chest_claimed() -> bool:
	return _starter_chest_claimed


func can_claim_starter_chest() -> Dictionary:
	if _starter_chest_claimed:
		return {"ok": false, "claimed": true, "locked": false, "reason": "Đã nhận Rương tân thủ"}
	if not _offer_defs_by_id.has("chest_starter"):
		return {"ok": false, "claimed": false, "locked": true, "reason": "Chưa có cấu hình Rương tân thủ"}
	var od: Dictionary = _offer_defs_by_id["chest_starter"] as Dictionary
	var root: Node = get_tree().get_root() if get_tree() != null else null
	if bool(od.get("requires_tutorial_completed", true)):
		var tut: Node = root.get_node_or_null("TutorialManager") if root != null else null
		var tut_done: bool = (tut != null and bool(tut.call("is_completed")))
		if not tut_done:
			return {"ok": false, "claimed": false, "locked": true, "reason": "Hoàn thành hướng dẫn để mở khóa"}

	# Pre-validate inventory capacity for EVERY ticket in the chest (all-or-nothing, zero partial grants!)
	var rew_cfg: Dictionary = od.get("rewards", {}) as Dictionary
	var tickets_cfg: Array = rew_cfg.get("tickets", []) as Array
	for raw_t: Variant in tickets_cfg:
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		var tid: String = str(td.get("ticket_id", ""))
		var qty: int = int(td.get("quantity", 0))
		if not is_valid_ticket_id(tid) or qty <= 0:
			return {"ok": false, "claimed": false, "locked": false, "reason": "Cấu hình vé trong rương không hợp lệ"}
		if get_ticket_count(tid) + qty > max_inventory_stack:
			var tdef: Dictionary = get_ticket_def(tid)
			return {"ok": false, "claimed": false, "locked": false, "reason": "Túi đồ đã đầy cho %s, hãy dùng bớt trước khi nhận rương!" % str(tdef.get("display_name", tid))}

	return {"ok": true, "claimed": false, "locked": false, "reason": ""}


func has_claimable_starter_chest() -> bool:
	return bool(can_claim_starter_chest().get("ok", false))


func has_any_shop_red_dot() -> bool:
	var att_ready: bool = false
	var root: Node = get_tree().get_root() if get_tree() != null else null
	var att: Node = root.get_node_or_null("AttendanceManager") if root != null else null
	if att != null and att.has_method("has_claimable_stamp"):
		att_ready = bool(att.call("has_claimable_stamp"))
	return has_claimable_free_gift() or has_claimable_starter_chest() or att_ready


func purchase_buff_offer(offer_id: String, tx_id: String = "") -> Dictionary:
	if _tx_in_flight:
		return {"ok": false, "reason": "Đang xử lý giao dịch khác"}
	if not _offer_defs_by_id.has(offer_id):
		return {"ok": false, "reason": "Ưu đãi không hợp lệ"}
	var od: Dictionary = _offer_defs_by_id[offer_id] as Dictionary
	if str(od.get("offer_type", "")) != "buff":
		return {"ok": false, "reason": "Không phải ưu đãi hiệu ứng"}

	var price: int = int(od.get("price_gems", 0))
	if price <= 0:
		return {"ok": false, "reason": "Giá ưu đãi không hợp lệ"}

	var final_tx: String = tx_id if not tx_id.is_empty() else _next_tx_id("offer:" + offer_id)
	if _processed_tx_ids.has(final_tx):
		return {"ok": false, "reason": "Giao dịch đã được xử lý"}

	var root: Node = get_tree().get_root() if get_tree() != null else null
	var bm_buff: Node = root.get_node_or_null("BuffManager") if root != null else null
	var econ: Node = root.get_node_or_null("EconomyManager") if root != null else null
	if bm_buff == null or econ == null:
		return {"ok": false, "reason": "Hệ thống hiệu ứng chưa sẵn sàng"}

	var cap_chk: Dictionary = bm_buff.call("can_activate_offer", offer_id) as Dictionary
	if not bool(cap_chk.get("ok", false)):
		return {"ok": false, "reason": str(cap_chk.get("reason", "Đã đạt giới hạn thời gian hiệu ứng"))}

	if not bool(econ.call("can_afford", "gems", price)):
		var cur_g: int = int(econ.call("get_balance", "gems"))
		return {"ok": false, "reason": "Thiếu %d đá quý" % maxi(1, price - cur_g)}

	_tx_in_flight = true
	var spent: bool = bool(econ.call("spend_currency", "gems", price, "shop_offer:" + offer_id, final_tx))
	if not spent:
		_tx_in_flight = false
		return {"ok": false, "reason": "Không thể trừ đá quý"}

	var act_res: Dictionary = bm_buff.call("activate_offer", offer_id) as Dictionary
	if not bool(act_res.get("ok", false)):
		# Refund gems atomically if activation ever failed
		econ.call("add_currency", "gems", price, "refund_offer:" + offer_id, final_tx + ":refund")
		_tx_in_flight = false
		return {"ok": false, "reason": str(act_res.get("reason", "Không thể kích hoạt hiệu ứng"))}

	_register_tx_id(final_tx)
	_persist_save()
	_tx_in_flight = false

	offer_purchased.emit(offer_id, price, final_tx)
	rewards_state_changed.emit()
	return {
		"ok": true,
		"offer_id": offer_id,
		"price_gems": price,
		"gold_remaining": float(act_res.get("gold_remaining", 0.0)),
		"heart_remaining": float(act_res.get("heart_remaining", 0.0)),
		"tx_id": final_tx,
	}


func claim_starter_chest(tx_id: String = "") -> Dictionary:
	## Atomic all-or-nothing one-time Starter Chest claim (no intermediate saves, zero partial grants).
	if _tx_in_flight:
		return {"ok": false, "reason": "Đang xử lý giao dịch khác"}
	var chk: Dictionary = can_claim_starter_chest()
	if not bool(chk.get("ok", false)):
		return chk

	var final_tx: String = tx_id if not tx_id.is_empty() else _next_tx_id("chest_starter")
	if _processed_tx_ids.has(final_tx) or _pending_ad_requests.has(final_tx):
		return {"ok": false, "reason": "Rương tân thủ đã được nhận"}

	var od: Dictionary = _offer_defs_by_id["chest_starter"] as Dictionary
	var rew_cfg: Dictionary = od.get("rewards", {}) as Dictionary
	var gems_amt: int = maxi(0, int(rew_cfg.get("gems", 0)))
	var tickets_cfg: Array = rew_cfg.get("tickets", []) as Array

	var root: Node = get_tree().get_root() if get_tree() != null else null
	var econ: Node = root.get_node_or_null("EconomyManager") if root != null else null
	if econ == null:
		return {"ok": false, "reason": "Chưa sẵn sàng nhận thưởng."}

	var before := _begin_reward(econ)
	var granted_items: Array[Dictionary] = []
	if gems_amt > 0:
		granted_items.append({
			"amount": gems_amt,
			"icon_id": "reward_gems",
			"resource_type": "gems",
			"label": "+%d đá quý" % gems_amt,
		})

	for raw_t: Variant in tickets_cfg:
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		var tid: String = str(td.get("ticket_id", ""))
		var qty: int = int(td.get("quantity", 0))
		if qty > 0 and is_valid_ticket_id(tid):
			_inventory[tid] = get_ticket_count(tid) + qty
			var tdef: Dictionary = get_ticket_def(tid)
			granted_items.append({
				"ticket_id": tid, "quantity": qty,
				"icon_id": str(tdef.get("icon_id", tid)),
				"resource_type": str(tdef.get("resource_type", "coins")),
				"label": "×%d %s" % [qty, str(tdef.get("display_name", tid))],
			})

	_starter_chest_claimed = true
	var gems := BigNumber.from_int(gems_amt) if gems_amt > 0 else null
	var result := _save_reward(before, final_tx, "starter_chest", "gems", gems)
	if not result.ok:
		return result
	for item in granted_items:
		if item.has("ticket_id"):
			ticket_granted.emit(item.ticket_id, item.quantity, "starter_chest", final_tx)
	starter_chest_claimed.emit(granted_items, final_tx)
	inventory_changed.emit()
	rewards_state_changed.emit()
	return {
		"ok": true,
		"rewards": granted_items,
		"tx_id": final_tx,
	}


func get_offers_view_model() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var root: Node = get_tree().get_root() if get_tree() != null else null
	var econ: Node = root.get_node_or_null("EconomyManager") if root != null else null
	var bm_buff: Node = root.get_node_or_null("BuffManager") if root != null else null
	var cur_gems: int = int(econ.call("get_balance", "gems")) if econ != null else 0

	for od: Dictionary in _offer_defs_list:
		var oid: String = str(od.get("id", ""))
		var otype: String = str(od.get("offer_type", ""))
		if otype == "buff":
			var price: int = int(od.get("price_gems", 0))
			var cap_chk: Dictionary = bm_buff.call("can_activate_offer", oid) as Dictionary if bm_buff != null else {"ok": false}
			var at_cap: bool = bool(cap_chk.get("at_cap", false))
			var gold_rem: int = int(ceil(float(bm_buff.call("get_remaining_seconds", "gold")))) if bm_buff != null else 0
			var heart_rem: int = int(ceil(float(bm_buff.call("get_remaining_seconds", "heart")))) if bm_buff != null else 0
			var active_parts: PackedStringArray = PackedStringArray()
			if int(od.get("gold_duration_seconds", 0)) > 0 and gold_rem > 0:
				active_parts.append("Xu x2: %s" % _format_hms(gold_rem))
			if int(od.get("heart_duration_seconds", 0)) > 0 and heart_rem > 0:
				active_parts.append("Tim x2: %s" % _format_hms(heart_rem))
			var sub_txt: String = str(od.get("description", ""))
			if not active_parts.is_empty():
				sub_txt = "Đang hoạt động: %s" % "  •  ".join(active_parts)
			var res_type: String = "buff"
			if int(od.get("gold_duration_seconds", 0)) > 0 and int(od.get("heart_duration_seconds", 0)) <= 0:
				res_type = "coins"
			elif int(od.get("heart_duration_seconds", 0)) > 0 and int(od.get("gold_duration_seconds", 0)) <= 0:
				res_type = "hearts"
			out.append({
				"id": oid,
				"icon_id": str(od.get("icon_id", oid)),
				"title": str(od.get("display_name", oid)),
				"subtitle": sub_txt,
				"value_text": str(od.get("effect_label", "")),
				"resource_type": res_type,
				"tx_kind": "gem_buy",
				"coming_soon": false,
				"status_tag": "Đã đạt tối đa 60 phút" if at_cap else "",
				"price_gems": price,
				"current_gems": cur_gems,
				"can_afford": (cur_gems >= price and not at_cap),
				"at_cap": at_cap,
				"action_label": "Mua",
				"action_type": "shop_open_offer",
				"enabled": true,
			})
		elif otype == "starter_chest":
			var chk: Dictionary = can_claim_starter_chest()
			var is_claimed: bool = bool(chk.get("claimed", false))
			var is_locked: bool = bool(chk.get("locked", false))
			var can_open: bool = bool(chk.get("ok", false))
			var tx_k: String = "coming_soon"
			var act_lbl: String = "Đã nhận"
			var st_tag: String = ""
			if is_claimed:
				tx_k = "claimed_badge"
				act_lbl = "Đã nhận"
			elif is_locked:
				tx_k = "locked_badge"
				act_lbl = "Chưa mở"
				st_tag = "Hoàn thành hướng dẫn để mở khóa"
			else:
				tx_k = "free"
				act_lbl = "Nhận ngay"
			var rw_cfg: Dictionary = od.get("rewards", {}) as Dictionary
			var rw_gems: int = maxi(0, int(rw_cfg.get("gems", 0)))
			var rw_t_cnt: int = 0
			for t_item: Variant in (rw_cfg.get("tickets", []) as Array):
				if t_item is Dictionary:
					rw_t_cnt += maxi(0, int((t_item as Dictionary).get("quantity", 0)))
			var fallback_chest_label: String = "%d đá quý + %d vé thu hoạch" % [rw_gems, rw_t_cnt]
			out.append({
				"id": oid,
				"icon_id": str(od.get("icon_id", "chest_starter")),
				"title": str(od.get("display_name", "Rương tân thủ")),
				"subtitle": str(od.get("description", "")),
				"value_text": str(od.get("effect_label", fallback_chest_label)),
				"resource_type": "gems",
				"tx_kind": tx_k,
				"coming_soon": false,
				"status_tag": st_tag,
				"action_label": act_lbl,
				"action_type": "shop_open_chest",
				"enabled": can_open or (not is_claimed and not is_locked),
			})
	return out
