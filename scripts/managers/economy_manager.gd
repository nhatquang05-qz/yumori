extends Node

## Centralized Arbitrary-Scale Idle Economy & Statistics Manager (Save v4 + BigNumber).
## - Authoritative BigNumber balances for Coins & Gems (supports beyond 10^308 & int64!)
## - Algorithmic alphabetical formatting (1a, 1b ... 1z, 1aa, 1ab ... 1zz, 1aaa ...)
## - Decoupled passive idle income ticker (facilities generate income continuously even if
##   guests are walking/waiting, never stalling the core tycoon loop!)
## - Deduplicates transactions by unique transaction_id; zero negative balances, NaN, or Inf
## - Full backward-compatible int API for existing callers & tests

signal currency_changed(currency: String, new_balance: int, delta: int, reason: String)
signal currency_bn_changed(currency: String, new_balance_str: String, income_rate_str: String, reason: String)
signal service_revenue_earned(service_id: String, amount: int, visit_id: String, world_pos: Vector3)
signal service_hearts_earned(service_id: String, hearts_bn: BigNumber, visit_id: String)
signal idle_income_ticked(earned_str: String, total_rate_str: String)
signal statistics_changed()

const CURRENCY_COINS: String = "coins"
const CURRENCY_GEMS: String = "gems"
const VALID_CURRENCIES: Array[String] = [CURRENCY_COINS, CURRENCY_GEMS, "hearts"]
const DEFAULT_CONFIG_PATH: String = "res://data/economy_config.json"

var config_path: String = DEFAULT_CONFIG_PATH
var initial_coins: int = 500
var initial_gems: int = 10
var transaction_history_limit: int = 200
var autosave_interval_sec: float = 15.0
var idle_production_enabled: bool = false
var idle_tick_interval_sec: float = 0.5
var active_balance_version: String = GameplayBalance.BALANCE_VERSION_LEGACY
var heart_variable_cap: float = -1.0

var stats: ResortStatistics = ResortStatistics.new()

var _balances_bn: Dictionary = {
	CURRENCY_COINS: BigNumber.from_int(500),
	CURRENCY_GEMS: BigNumber.from_int(10),
}
var _total_earned_bn: BigNumber = BigNumber.zero()
var _session_earned_bn: BigNumber = BigNumber.zero()
var _service_configs: Dictionary = {}
var _transaction_history: Array[Dictionary] = []
var _processed_tx_ids: Dictionary = {}
var _tx_id_order: Array[String] = []
var _dirty: bool = false
var _autosave_timer: float = 0.0
var _idle_tick_accum: float = 0.0
var _is_initialized_from_save: bool = false


func _ready() -> void:
	load_config(config_path)


func apply_balance_version(version: String) -> void:
	var norm: String = GameplayBalance.BALANCE_VERSION_D3 if version == GameplayBalance.BALANCE_VERSION_D3 else GameplayBalance.BALANCE_VERSION_LEGACY
	active_balance_version = norm
	if norm == GameplayBalance.BALANCE_VERSION_D3:
		var ov: Dictionary = GameplayBalance.load_d3_override_dict()
		heart_variable_cap = float(ov.get("heart_variable_cap", 0.5))
		if ov.has("initial_coins"):
			initial_coins = maxi(0, int(ov["initial_coins"]))
	else:
		heart_variable_cap = -1.0
		load_config(config_path)


func _process(delta: float) -> void:
	if get_tree() != null and get_tree().paused:
		return
	var dt: float = minf(delta, 0.25)

	# Decoupled continuous idle facility production (Cats & Soup loop)
	if idle_production_enabled and _is_initialized_from_save:
		_idle_tick_accum += dt
		if _idle_tick_accum >= idle_tick_interval_sec:
			var tick_sec: float = _idle_tick_accum
			_idle_tick_accum = 0.0
			_tick_idle_facility_income(tick_sec)

	if not _dirty or not _is_initialized_from_save:
		return
	_autosave_timer += dt
	if _autosave_timer >= autosave_interval_sec:
		_autosave_timer = 0.0
		_flush_autosave()


func apply_idle_income_delta(elapsed_sec: float) -> void:
	_tick_idle_facility_income(elapsed_sec)


func _tick_idle_facility_income(elapsed_sec: float) -> void:
	var base_ips_bn: BigNumber = get_income_per_second_bn()
	if base_ips_bn.is_zero() or elapsed_sec <= 0.0:
		return
	var eff_sec: float = elapsed_sec
	var bm_buff: Node = get_tree().get_root().get_node_or_null("BuffManager") if get_tree() != null else null
	if bm_buff != null and bm_buff.has_method("consume_gold_effective_seconds"):
		eff_sec = float(bm_buff.call("consume_gold_effective_seconds", elapsed_sec))
	var earned_bn: BigNumber = base_ips_bn.mul_float(eff_sec)
	if not earned_bn.is_positive():
		return
	_balances_bn[CURRENCY_COINS] = get_balance_bn(CURRENCY_COINS).add(earned_bn)
	_total_earned_bn = _total_earned_bn.add(earned_bn)
	_session_earned_bn = _session_earned_bn.add(earned_bn)
	_mark_dirty()
	var bal_int: int = get_balance(CURRENCY_COINS)
	var delta_int: int = maxi(1, earned_bn.to_int_clamped())
	var disp_rate: String = get_effective_income_per_second_bn().format_rate()
	currency_changed.emit(CURRENCY_COINS, bal_int, delta_int, "idle_production")
	currency_bn_changed.emit(CURRENCY_COINS, get_balance_formatted(CURRENCY_COINS), disp_rate, "idle_production")
	idle_income_ticked.emit(earned_bn.format(), disp_rate)


func load_config(path: String = DEFAULT_CONFIG_PATH) -> bool:
	config_path = path
	if not FileAccess.file_exists(path):
		push_warning("EconomyManager: Config file not found at %s" % path)
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var text: String = f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		push_warning("EconomyManager: Invalid JSON in %s" % path)
		return false
	var parsed: Dictionary = json.data as Dictionary
	var init_bal: Variant = parsed.get("initial_balances", {})
	if init_bal is Dictionary:
		initial_coins = maxi(0, int((init_bal as Dictionary).get(CURRENCY_COINS, 500)))
		initial_gems = maxi(0, int((init_bal as Dictionary).get(CURRENCY_GEMS, 10)))
	transaction_history_limit = maxi(10, int(parsed.get("transaction_history_limit", 200)))
	autosave_interval_sec = maxf(2.0, float(parsed.get("autosave_interval_sec", 15.0)))

	_service_configs.clear()
	var services_raw: Variant = parsed.get("services", {})
	if services_raw is Dictionary:
		for sid: Variant in (services_raw as Dictionary).keys():
			var entry: Variant = (services_raw as Dictionary)[sid]
			if entry is Dictionary:
				_service_configs[str(sid)] = (entry as Dictionary).duplicate(true)
	return true


func reset_to_new_game_defaults() -> void:
	_balances_bn = {
		CURRENCY_COINS: BigNumber.from_int(initial_coins),
		CURRENCY_GEMS: BigNumber.from_int(initial_gems),
		"hearts": BigNumber.zero(),
	}
	_total_earned_bn = BigNumber.zero()
	_session_earned_bn = BigNumber.zero()
	stats.reset_all()
	_transaction_history.clear()
	_processed_tx_ids.clear()
	_tx_id_order.clear()
	_dirty = false
	_autosave_timer = 0.0
	_idle_tick_accum = 0.0
	_is_initialized_from_save = true
	currency_changed.emit(CURRENCY_COINS, get_balance(CURRENCY_COINS), 0, "init")
	currency_changed.emit(CURRENCY_GEMS, get_balance(CURRENCY_GEMS), 0, "init")
	currency_bn_changed.emit(CURRENCY_COINS, get_balance_formatted(CURRENCY_COINS), get_income_per_second_bn().format_rate(), "init")
	statistics_changed.emit()


# ==============================================================================
# AUTHORITATIVE BIGNUMBER CURRENCY API
# ==============================================================================

func get_balance_bn(currency: String = CURRENCY_COINS) -> BigNumber:
	if not _is_valid_currency(currency):
		return BigNumber.zero()
	var b: BigNumber = _balances_bn.get(currency, null) as BigNumber
	return b.clone() if b != null else BigNumber.zero()


func get_balance_formatted(currency: String = CURRENCY_COINS) -> String:
	return get_balance_bn(currency).format()


func get_total_earned_bn() -> BigNumber:
	return _total_earned_bn.clone()


func get_income_per_second_bn() -> BigNumber:
	## Pure unbuffed base idle income rate (used by tickets, ads, free gifts, offline income, upgrades).
	if get_tree() == null:
		return BigNumber.zero()
	var bm: Node = get_tree().get_root().get_node_or_null("BuildingManager")
	if bm != null and bm.has_method("get_total_income_per_second_bn"):
		return bm.call("get_total_income_per_second_bn") as BigNumber
	return BigNumber.zero()


func get_effective_income_per_second_bn() -> BigNumber:
	## Active online idle income rate including BuffManager gold multiplier (1.0x or 2.0x).
	var base_bn: BigNumber = get_income_per_second_bn()
	if base_bn.is_zero() or get_tree() == null:
		return base_bn
	var bm_buff: Node = get_tree().get_root().get_node_or_null("BuffManager")
	if bm_buff != null and bm_buff.has_method("get_gold_multiplier"):
		var mult: float = float(bm_buff.call("get_gold_multiplier"))
		if mult > 1.0:
			return base_bn.mul_float(mult)
	return base_bn


func can_afford_bn(currency: String, amount_bn: BigNumber) -> bool:
	if not _is_valid_currency(currency) or amount_bn == null or amount_bn.is_negative():
		return false
	return get_balance_bn(currency).gte(amount_bn)


func add_currency_bn(currency: String, amount_bn: BigNumber, reason: String = "", transaction_id: String = "") -> bool:
	if not add_currency_bn_silent(currency, amount_bn, reason, transaction_id):
		return false
	emit_currency_committed(currency, amount_bn, reason)
	return true


func add_currency_bn_silent(currency: String, amount_bn: BigNumber, reason: String = "", transaction_id: String = "") -> bool:
	## Mutates balance, totals, transaction history, and dirty flag WITHOUT emitting UI signals.
	## Used by multi-manager atomic transactions that defer signals until save_current_state() commits.
	if not _is_valid_currency(currency) or amount_bn == null or not amount_bn.is_positive():
		return false
	if not transaction_id.is_empty() and _processed_tx_ids.has(transaction_id):
		return false

	var new_bal: BigNumber = get_balance_bn(currency).add(amount_bn)
	_balances_bn[currency] = new_bal
	if currency == CURRENCY_COINS:
		_total_earned_bn = _total_earned_bn.add(amount_bn)
		_session_earned_bn = _session_earned_bn.add(amount_bn)
	_record_transaction_bn(currency, amount_bn, new_bal, reason, transaction_id)
	_mark_dirty()
	return true


func spend_currency_bn(currency: String, amount_bn: BigNumber, reason: String = "", transaction_id: String = "") -> bool:
	if not spend_currency_bn_silent(currency, amount_bn, reason, transaction_id):
		return false
	emit_currency_committed(currency, amount_bn.negated(), reason)
	return true


func spend_currency_bn_silent(currency: String, amount_bn: BigNumber, reason: String = "", transaction_id: String = "") -> bool:
	## Deducts balance and records transaction WITHOUT emitting UI signals until caller commits.
	if not _is_valid_currency(currency) or amount_bn == null or not amount_bn.is_positive():
		return false
	if not transaction_id.is_empty() and _processed_tx_ids.has(transaction_id):
		return false
	var current: BigNumber = get_balance_bn(currency)
	if current.lt(amount_bn):
		return false

	var new_bal: BigNumber = current.sub_clamped_zero(amount_bn)
	_balances_bn[currency] = new_bal
	_record_transaction_bn(currency, amount_bn.negated(), new_bal, reason, transaction_id)
	_mark_dirty()
	return true


func emit_currency_committed(currency: String, delta_bn: BigNumber, reason: String = "") -> void:
	if not _is_valid_currency(currency):
		return
	var new_bal: BigNumber = get_balance_bn(currency)
	var d_int: int = delta_bn.to_int_clamped() if delta_bn != null else 0
	currency_changed.emit(currency, new_bal.to_int_clamped(), d_int, reason)
	currency_bn_changed.emit(currency, new_bal.format(), get_effective_income_per_second_bn().format_rate(), reason)


func capture_transaction_snapshot() -> Dictionary:
	var bal_copy: Dictionary = {}
	for k: Variant in _balances_bn.keys():
		var v: BigNumber = _balances_bn[k] as BigNumber
		bal_copy[str(k)] = v.clone() if v != null else BigNumber.zero()
	return {
		"balances_bn": bal_copy,
		"total_earned_bn": _total_earned_bn.clone(),
		"session_earned_bn": _session_earned_bn.clone(),
		"transaction_history": _transaction_history.duplicate(true),
		"processed_tx_ids": _processed_tx_ids.duplicate(true),
		"tx_id_order": _tx_id_order.duplicate(),
		"dirty": _dirty,
		"autosave_timer": _autosave_timer,
	}


func restore_transaction_snapshot(snap: Dictionary) -> void:
	if snap.is_empty():
		return
	_balances_bn.clear()
	var bal_copy: Dictionary = snap.get("balances_bn", {}) as Dictionary
	for k: Variant in bal_copy.keys():
		var v: BigNumber = bal_copy[k] as BigNumber
		_balances_bn[str(k)] = v.clone() if v != null else BigNumber.zero()
	var te: BigNumber = snap.get("total_earned_bn", null) as BigNumber
	_total_earned_bn = te.clone() if te != null else BigNumber.zero()
	var se: BigNumber = snap.get("session_earned_bn", null) as BigNumber
	_session_earned_bn = se.clone() if se != null else BigNumber.zero()
	_transaction_history.clear()
	for raw_h: Variant in (snap.get("transaction_history", []) as Array):
		if raw_h is Dictionary:
			_transaction_history.append((raw_h as Dictionary).duplicate(true))
	_processed_tx_ids = (snap.get("processed_tx_ids", {}) as Dictionary).duplicate(true)
	_tx_id_order.clear()
	for raw_tid: Variant in (snap.get("tx_id_order", []) as Array):
		_tx_id_order.append(str(raw_tid))
	_dirty = bool(snap.get("dirty", false))
	_autosave_timer = float(snap.get("autosave_timer", 0.0))


func mark_clean_after_save() -> void:
	_dirty = false
	_autosave_timer = 0.0


# ==============================================================================
# BACKWARD-COMPATIBLE INTEGER CURRENCY API
# ==============================================================================

func get_balance(currency: String) -> int:
	return get_balance_bn(currency).to_int_clamped()


func can_afford(currency: String, amount: int) -> bool:
	if amount < 0:
		return false
	return can_afford_bn(currency, BigNumber.from_int(amount))


func add_currency(currency: String, amount: int, reason: String = "", transaction_id: String = "") -> bool:
	if amount <= 0:
		return false
	return add_currency_bn(currency, BigNumber.from_int(amount), reason, transaction_id)


func spend_currency(currency: String, amount: int, reason: String = "", transaction_id: String = "") -> bool:
	if amount <= 0:
		return false
	return spend_currency_bn(currency, BigNumber.from_int(amount), reason, transaction_id)


# ==============================================================================
# SERVICE REVENUE & STATISTICS
# ==============================================================================

func get_service_config(service_id: String) -> Dictionary:
	if _service_configs.has(service_id):
		return (_service_configs[service_id] as Dictionary).duplicate(true)
	return {}


func get_service_revenue_bn(service_id: String) -> BigNumber:
	var bm: Node = get_tree().get_root().get_node_or_null("BuildingManager") if get_tree() != null else null
	if bm != null and bm.has_method("get_building_by_service_id"):
		var bd: BuildingData = bm.call("get_building_by_service_id", service_id) as BuildingData
		if bd != null:
			if bd.base_revenue <= 0:
				return BigNumber.zero()
			return bm.call("get_effective_revenue_bn", bd.building_id) as BigNumber
	if not _service_configs.has(service_id):
		return BigNumber.zero()
	var cfg: Dictionary = _service_configs[service_id] as Dictionary
	if not bool(cfg.get("revenue_enabled", false)):
		return BigNumber.zero()
	return BigNumber.from_int(maxi(0, int(cfg.get("revenue_coins", 0))))


func get_service_revenue(service_id: String) -> int:
	return get_service_revenue_bn(service_id).to_int_clamped()


func get_service_duration(service_id: String, fallback_sec: float = 5.5) -> float:
	var base_dur: float = fallback_sec
	if _service_configs.has(service_id):
		var cfg: Dictionary = _service_configs[service_id] as Dictionary
		base_dur = maxf(0.5, float(cfg.get("service_duration_sec", fallback_sec)))
	var bm: Node = get_tree().get_root().get_node_or_null("BuildingManager") if get_tree() != null else null
	if bm != null and bm.has_method("get_effective_duration_for_service"):
		return float(bm.call("get_effective_duration_for_service", service_id, base_dur))
	return base_dur


signal service_paid_at(coins: String, hearts: String, at: Vector3)

func satisfaction_for(service_id: String, coins: BigNumber) -> BigNumber:
	var score := 0.0
	var bm := get_node_or_null("/root/BuildingManager")
	var sm := get_node_or_null("/root/StaffManager")
	if bm != null and sm != null:
		var bd := bm.call("get_building_by_service_id", service_id) as BuildingData
		if bd != null and not bd.staff_id.is_empty():
			var staff: Dictionary = sm.call("get_staff",bd.staff_id)
			if staff.get("unlocked",false):
				score = float(staff.get("service_score",0.0))
	# Soft start for small services; in D3-v1 variable coin component is capped at 0.5 via BigNumber comparison.
	var var_bn: BigNumber = coins.mul_float(0.0002 + 0.0001 * score)
	if heart_variable_cap > 0.0:
		var cap_bn: BigNumber = BigNumber.from_float(heart_variable_cap)
		if var_bn.gt(cap_bn):
			var_bn = cap_bn
	return var_bn.add(BigNumber.from_float(1.0 + score))


func record_service_completed(service_id: String, visit_id: String, world_pos: Vector3 = Vector3.ZERO) -> int:
	if service_id.is_empty() or visit_id.is_empty():
		return 0
	var tx_id: String = "service:%s:%s" % [service_id, visit_id]
	if _processed_tx_ids.has(tx_id):
		return 0

	var base_revenue_bn: BigNumber = get_service_revenue_bn(service_id)
	var root_n: Window = get_tree().get_root() if get_tree() != null else null
	var bm_buff: Node = root_n.get_node_or_null("BuffManager") if root_n != null else null
	var sm_staff: Node = root_n.get_node_or_null("StaffManager") if root_n != null else null
	var mastery_pct: float = float(sm_staff.call("get_service_mastery_bonus_pct", service_id)) if (sm_staff != null and sm_staff.has_method("get_service_mastery_bonus_pct")) else 0.0
	var gold_mult: float = float(bm_buff.call("get_gold_multiplier")) if (bm_buff != null and bm_buff.has_method("get_gold_multiplier")) else 1.0
	var heart_mult: float = float(bm_buff.call("get_heart_multiplier")) if (bm_buff != null and bm_buff.has_method("get_heart_multiplier")) else 1.0
	var total_coin_mult: float = (1.0 + maxf(0.0, mastery_pct) / 100.0) * gold_mult
	var revenue_bn: BigNumber = base_revenue_bn.mul_float(total_coin_mult) if total_coin_mult > 1.0 else base_revenue_bn
	var revenue_int: int = revenue_bn.to_int_clamped()
	if revenue_bn.is_positive():
		if not add_currency_bn(CURRENCY_COINS, revenue_bn, service_id, tx_id):
			return 0
	else:
		_register_tx_id(tx_id)

	if base_revenue_bn.is_positive():
		# Compute base hearts strictly from UNBUFFED base_revenue_bn so gold buff never inflates hearts!
		var base_hearts_bn: BigNumber = satisfaction_for(service_id, base_revenue_bn)
		var effective_hearts_bn: BigNumber = base_hearts_bn.mul_float(heart_mult) if heart_mult > 1.0 else base_hearts_bn
		# Same visit guard as coins, no extra transaction history slot.
		_balances_bn["hearts"] = get_balance_bn("hearts").add(effective_hearts_bn)
		# Emit BASE hearts to ShopManager rolling average so heart tickets never compound from heart buff!
		service_hearts_earned.emit(service_id, base_hearts_bn.clone(), visit_id)
		currency_changed.emit("hearts",get_balance("hearts"),effective_hearts_bn.to_int_clamped(),"service")
		currency_bn_changed.emit("hearts",get_balance_formatted("hearts"),get_effective_income_per_second_bn().format_rate(),"service")
		service_paid_at.emit(revenue_bn.format(),effective_hearts_bn.format(),world_pos)
	stats.record_service_completion(service_id, revenue_int)
	_mark_dirty()
	statistics_changed.emit()

	if get_tree() != null:
		var root: Window = get_tree().get_root()
		var rp: Node = root.get_node_or_null("ResortProgressionManager")
		if rp != null and rp.has_method("grant_event_exp"):
			rp.call("grant_event_exp", "service_completed", service_id)
		var sm: Node = root.get_node_or_null("StaffManager")
		if sm != null and sm.has_method("record_service_completed"):
			sm.call("record_service_completed", service_id)
		var qm: Node = root.get_node_or_null("QuestManager")
		if qm != null and qm.has_method("notify_event"):
			qm.call("notify_event", "service_completed", {"service_id": service_id, "amount": 1})
			if revenue_int > 0:
				qm.call("notify_event", "coins_earned", {"amount": revenue_int})
		var off: Node = root.get_node_or_null("OfflineProgressManager")
		if off != null and off.has_method("record_activity"):
			off.call("record_activity")

	if revenue_int > 0:
		service_revenue_earned.emit(service_id, revenue_int, visit_id, world_pos)
	return revenue_int


func set_current_guest_count(count: int) -> void:
	var clamped: int = maxi(0, count)
	if stats.current_guest_count == clamped:
		return
	stats.current_guest_count = clamped
	statistics_changed.emit()


func set_active_guest_count(count: int) -> void:
	set_current_guest_count(count)


func set_service_occupancy(service_id: String, occupied: int, capacity: int) -> void:
	stats.set_service_occupancy(service_id, occupied, capacity)
	statistics_changed.emit()


func get_transaction_history() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in _transaction_history:
		out.append(entry.duplicate(true))
	return out


func is_dirty() -> bool:
	return _dirty


func export_save_data() -> Dictionary:
	return {
		"initialized": true,
		"balances": {
			CURRENCY_COINS: get_balance(CURRENCY_COINS),
			CURRENCY_GEMS: get_balance(CURRENCY_GEMS),
			"hearts": get_balance("hearts"),
		},
		"balances_bn": {
			CURRENCY_COINS: get_balance_bn(CURRENCY_COINS).to_dict(),
			CURRENCY_GEMS: get_balance_bn(CURRENCY_GEMS).to_dict(),
			"hearts": get_balance_bn("hearts").to_dict(),
		},
		"total_earned_bn": _total_earned_bn.to_dict(),
		"statistics": stats.export_dict(),
		"transaction_history": _transaction_history.duplicate(true),
	}


func load_from_save(save_data: Dictionary) -> void:
	var state: Variant = save_data.get("state", {})
	var econ_raw: Variant = (state as Dictionary).get("economy", {}) if (state is Dictionary) else {}
	if not (econ_raw is Dictionary) or (econ_raw as Dictionary).is_empty() or not bool((econ_raw as Dictionary).get("initialized", false)):
		reset_to_new_game_defaults()
		return

	var econ: Dictionary = econ_raw as Dictionary
	var b_bn: Variant = econ.get("balances_bn", {})
	var b_legacy: Variant = econ.get("balances", {})

	if b_bn is Dictionary and (b_bn as Dictionary).has(CURRENCY_COINS):
		var c_bn: BigNumber = BigNumber.from_variant((b_bn as Dictionary).get(CURRENCY_COINS, 0))
		var g_bn: BigNumber = BigNumber.from_variant((b_bn as Dictionary).get(CURRENCY_GEMS, 0))
		_balances_bn[CURRENCY_COINS] = BigNumber.zero() if c_bn.is_negative() else c_bn
		_balances_bn[CURRENCY_GEMS] = BigNumber.zero() if g_bn.is_negative() else g_bn
	elif b_legacy is Dictionary:
		_balances_bn[CURRENCY_COINS] = BigNumber.from_int(maxi(0, int((b_legacy as Dictionary).get(CURRENCY_COINS, initial_coins))))
		_balances_bn[CURRENCY_GEMS] = BigNumber.from_int(maxi(0, int((b_legacy as Dictionary).get(CURRENCY_GEMS, initial_gems))))
	else:
		_balances_bn[CURRENCY_COINS] = BigNumber.from_int(initial_coins)
		_balances_bn[CURRENCY_GEMS] = BigNumber.from_int(initial_gems)

	var hearts_raw: Variant = (b_bn as Dictionary).get("hearts", null) if (b_bn is Dictionary) else null
	if hearts_raw == null and b_legacy is Dictionary:
		hearts_raw = (b_legacy as Dictionary).get("hearts", 0)
	var hearts := BigNumber.from_variant(hearts_raw if hearts_raw != null else 0)
	_balances_bn["hearts"] = BigNumber.zero() if hearts.is_negative() else hearts
	var st_raw: Variant = econ.get("statistics", {})
	stats.reset_all()
	if st_raw is Dictionary:
		stats.import_dict(st_raw as Dictionary)

	if econ.has("total_earned_bn"):
		_total_earned_bn = BigNumber.from_variant(econ.get("total_earned_bn"))
	else:
		_total_earned_bn = BigNumber.from_int(stats.total_revenue_coins)
	_session_earned_bn = BigNumber.zero()

	_transaction_history.clear()
	_processed_tx_ids.clear()
	_tx_id_order.clear()
	var hist_raw: Variant = econ.get("transaction_history", [])
	if hist_raw is Array:
		for item: Variant in (hist_raw as Array):
			if item is Dictionary:
				var entry: Dictionary = (item as Dictionary).duplicate(true)
				_transaction_history.append(entry)
				var tid: String = str(entry.get("tx_id", ""))
				if not tid.is_empty():
					_register_tx_id(tid)
		while _transaction_history.size() > transaction_history_limit:
			_transaction_history.pop_front()

	_dirty = false
	_autosave_timer = 0.0
	_idle_tick_accum = 0.0
	_is_initialized_from_save = true
	currency_changed.emit(CURRENCY_COINS, get_balance(CURRENCY_COINS), 0, "load")
	currency_changed.emit(CURRENCY_GEMS, get_balance(CURRENCY_GEMS), 0, "load")
	currency_bn_changed.emit(CURRENCY_COINS, get_balance_formatted(CURRENCY_COINS), get_income_per_second_bn().format_rate(), "load")
	statistics_changed.emit()


func _is_valid_currency(currency: String) -> bool:
	return VALID_CURRENCIES.has(currency)


func _record_transaction_bn(currency: String, delta_bn: BigNumber, balance_after_bn: BigNumber, reason: String, tx_id: String) -> void:
	if not tx_id.is_empty():
		_register_tx_id(tx_id)
	_transaction_history.append({
		"timestamp": int(Time.get_unix_time_from_system()),
		"currency": currency,
		"delta": delta_bn.to_int_clamped(),
		"delta_str": delta_bn.format(),
		"balance_after": balance_after_bn.to_int_clamped(),
		"balance_after_str": balance_after_bn.format(),
		"reason": reason,
		"tx_id": tx_id,
	})
	while _transaction_history.size() > transaction_history_limit:
		_transaction_history.pop_front()


func _register_tx_id(tx_id: String) -> void:
	if tx_id.is_empty() or _processed_tx_ids.has(tx_id):
		return
	_processed_tx_ids[tx_id] = true
	_tx_id_order.append(tx_id)
	if _tx_id_order.size() > 2000:
		var oldest: String = _tx_id_order.pop_front()
		_processed_tx_ids.erase(oldest)


func _mark_dirty() -> void:
	_dirty = true


func _flush_autosave() -> void:
	if get_tree() == null:
		return
	var gm: Node = get_tree().get_root().get_node_or_null("GameManager")
	if gm != null and gm.has_method("save_current_state") and bool(gm.get("is_initialized")):
		if bool(gm.call("save_current_state")):
			_dirty = false
