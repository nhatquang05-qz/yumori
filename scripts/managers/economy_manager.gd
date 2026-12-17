extends Node

## Centralized Resort Economy & Statistics Manager (Phase 3.3).
## - Supports Coins (primary) and Gems (rare) with strict non-negative balance invariants
## - Deduplicates transactions by unique transaction_id
## - Maintains bounded transaction history
## - Loads service prices/durations from res://data/economy_config.json (zero hardcoded revenue tables)
## - Integrates with SaveManager (dirty-flag periodic autosave, never saving every frame)

signal currency_changed(currency: String, new_balance: int, delta: int, reason: String)
signal service_revenue_earned(service_id: String, amount: int, visit_id: String, world_pos: Vector3)
signal statistics_changed()

const CURRENCY_COINS: String = "coins"
const CURRENCY_GEMS: String = "gems"
const VALID_CURRENCIES: Array[String] = [CURRENCY_COINS, CURRENCY_GEMS]
const DEFAULT_CONFIG_PATH: String = "res://data/economy_config.json"

var config_path: String = DEFAULT_CONFIG_PATH
var initial_coins: int = 500
var initial_gems: int = 10
var transaction_history_limit: int = 200
var autosave_interval_sec: float = 15.0

var stats: ResortStatistics = ResortStatistics.new()

var _balances: Dictionary = {
	CURRENCY_COINS: 500,
	CURRENCY_GEMS: 10,
}
var _service_configs: Dictionary = {}
var _transaction_history: Array[Dictionary] = []
var _processed_tx_ids: Dictionary = {} # tx_id -> true (prevents duplicate payouts/charges)
var _tx_id_order: Array[String] = []   # FIFO cap for processed tx ids (max 2000)
var _dirty: bool = false
var _autosave_timer: float = 0.0
var _is_initialized_from_save: bool = false


func _ready() -> void:
	load_config(config_path)


func _process(delta: float) -> void:
	if not _dirty or not _is_initialized_from_save:
		return
	_autosave_timer += delta
	if _autosave_timer >= autosave_interval_sec:
		_autosave_timer = 0.0
		_flush_autosave()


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
	_balances = {
		CURRENCY_COINS: initial_coins,
		CURRENCY_GEMS: initial_gems,
	}
	stats.reset_all()
	_transaction_history.clear()
	_processed_tx_ids.clear()
	_tx_id_order.clear()
	_dirty = false
	_autosave_timer = 0.0
	_is_initialized_from_save = true
	currency_changed.emit(CURRENCY_COINS, _balances[CURRENCY_COINS], 0, "init")
	currency_changed.emit(CURRENCY_GEMS, _balances[CURRENCY_GEMS], 0, "init")
	statistics_changed.emit()


func get_balance(currency: String) -> int:
	if not _is_valid_currency(currency):
		return 0
	return int(_balances.get(currency, 0))


func can_afford(currency: String, amount: int) -> bool:
	if not _is_valid_currency(currency) or amount < 0:
		return false
	return get_balance(currency) >= amount


func add_currency(currency: String, amount: int, reason: String = "", transaction_id: String = "") -> bool:
	if not _is_valid_currency(currency) or amount <= 0:
		return false
	if not transaction_id.is_empty() and _processed_tx_ids.has(transaction_id):
		return false

	var new_bal: int = get_balance(currency) + amount
	_balances[currency] = new_bal
	_record_transaction(currency, amount, new_bal, reason, transaction_id)
	_mark_dirty()
	currency_changed.emit(currency, new_bal, amount, reason)
	return true


func spend_currency(currency: String, amount: int, reason: String = "", transaction_id: String = "") -> bool:
	if not _is_valid_currency(currency) or amount <= 0:
		return false
	if not transaction_id.is_empty() and _processed_tx_ids.has(transaction_id):
		return false
	var current: int = get_balance(currency)
	if current < amount:
		return false

	var new_bal: int = current - amount
	_balances[currency] = new_bal
	_record_transaction(currency, -amount, new_bal, reason, transaction_id)
	_mark_dirty()
	currency_changed.emit(currency, new_bal, -amount, reason)
	return true


func get_service_config(service_id: String) -> Dictionary:
	if _service_configs.has(service_id):
		return (_service_configs[service_id] as Dictionary).duplicate(true)
	return {}


func get_service_revenue(service_id: String) -> int:
	if not _service_configs.has(service_id):
		return 0
	var cfg: Dictionary = _service_configs[service_id] as Dictionary
	if not bool(cfg.get("revenue_enabled", false)):
		return 0
	# If BuildingManager is active, apply building level + staff efficiency multiplier!
	var bm: Node = get_tree().get_root().get_node_or_null("BuildingManager") if get_tree() != null else null
	if bm != null and bm.has_method("get_effective_revenue_for_service"):
		var eff: int = int(bm.call("get_effective_revenue_for_service", service_id))
		if eff >= 0:
			return eff
	return maxi(0, int(cfg.get("revenue_coins", 0)))


func get_service_duration(service_id: String, fallback_sec: float = 5.5) -> float:
	var base_dur: float = fallback_sec
	if _service_configs.has(service_id):
		var cfg: Dictionary = _service_configs[service_id] as Dictionary
		base_dur = maxf(0.5, float(cfg.get("service_duration_sec", fallback_sec)))
	var bm: Node = get_tree().get_root().get_node_or_null("BuildingManager") if get_tree() != null else null
	if bm != null and bm.has_method("get_effective_duration_for_service"):
		return float(bm.call("get_effective_duration_for_service", service_id, base_dur))
	return base_dur


func record_service_completed(service_id: String, visit_id: String, world_pos: Vector3 = Vector3.ZERO) -> int:
	if service_id.is_empty() or visit_id.is_empty():
		return 0
	var tx_id: String = "service:%s:%s" % [service_id, visit_id]
	if _processed_tx_ids.has(tx_id):
		return 0

	var revenue: int = get_service_revenue(service_id)
	if revenue > 0:
		if not add_currency(CURRENCY_COINS, revenue, service_id, tx_id):
			return 0
	else:
		# Track completion tx_id even for 0-coin attractions so stats never double-count
		_register_tx_id(tx_id)

	stats.record_service_completion(service_id, revenue)
	_mark_dirty()
	statistics_changed.emit()

	# Propagate domain events cleanly (event-driven, zero polling)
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
			if revenue > 0:
				qm.call("notify_event", "coins_earned", {"amount": revenue})
		var off: Node = root.get_node_or_null("OfflineProgressManager")
		if off != null and off.has_method("record_activity"):
			off.call("record_activity")

	if revenue > 0:
		service_revenue_earned.emit(service_id, revenue, visit_id, world_pos)
	return revenue


func set_current_guest_count(count: int) -> void:
	var clamped: int = maxi(0, count)
	if stats.current_guest_count == clamped:
		return
	stats.current_guest_count = clamped
	statistics_changed.emit()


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
		},
		"statistics": stats.export_dict(),
	}


func load_from_save(save_data: Dictionary) -> void:
	if _service_configs.is_empty():
		load_config(config_path)

	var state: Variant = save_data.get("state", {})
	var econ_raw: Variant = (state as Dictionary).get("economy", null) if (state is Dictionary) else null

	if econ_raw is Dictionary and bool((econ_raw as Dictionary).get("initialized", false)):
		var econ: Dictionary = econ_raw as Dictionary
		var bals: Variant = econ.get("balances", {})
		if bals is Dictionary:
			_balances[CURRENCY_COINS] = maxi(0, int((bals as Dictionary).get(CURRENCY_COINS, initial_coins)))
			_balances[CURRENCY_GEMS] = maxi(0, int((bals as Dictionary).get(CURRENCY_GEMS, initial_gems)))
		else:
			_balances[CURRENCY_COINS] = initial_coins
			_balances[CURRENCY_GEMS] = initial_gems

		var stats_raw: Variant = econ.get("statistics", {})
		if stats_raw is Dictionary:
			stats.import_dict(stats_raw as Dictionary)
		else:
			stats.reset_all()
		stats.reset_session()
	else:
		# First-time save or uninitialized legacy save -> seed starting balance ONCE
		_balances[CURRENCY_COINS] = initial_coins
		_balances[CURRENCY_GEMS] = initial_gems
		stats.reset_all()

	_transaction_history.clear()
	_processed_tx_ids.clear()
	_tx_id_order.clear()
	_dirty = false
	_autosave_timer = 0.0
	_is_initialized_from_save = true
	currency_changed.emit(CURRENCY_COINS, _balances[CURRENCY_COINS], 0, "load")
	currency_changed.emit(CURRENCY_GEMS, _balances[CURRENCY_GEMS], 0, "load")
	statistics_changed.emit()


func _is_valid_currency(currency: String) -> bool:
	return VALID_CURRENCIES.has(currency)


func _record_transaction(currency: String, delta: int, balance_after: int, reason: String, tx_id: String) -> void:
	if not tx_id.is_empty():
		_register_tx_id(tx_id)
	_transaction_history.append({
		"timestamp": int(Time.get_unix_time_from_system()),
		"currency": currency,
		"delta": delta,
		"balance_after": balance_after,
		"reason": reason,
		"transaction_id": tx_id,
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
	_dirty = false
	var gm: Node = get_tree().get_root().get_node_or_null("GameManager") if get_tree() != null else null
	if gm != null and gm.has_method("save_current_state") and bool(gm.get("is_initialized")):
		gm.call("save_current_state")
