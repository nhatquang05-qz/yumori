extends Node

## Yumori D5.5.3 — Sổ dấu suối nóng (30-Day Cumulative Attendance Stamp Book).
## - Cumulative 30-stamp cycle with weekly milestones on days 7/14/21/28 and final chest on day 30.
## - UTC day-key reset (shared with ShopManager.get_effective_now_unix() / get_utc_date_key()).
## - Monotonic highest_seen_unix + last_claim_utc_date guard prevents extra claims on clock rollback.
## - Atomic batch reward claim: validates all ticket stacks & base income before mutation,
##   rolls back balances, inventory, and stamp state cleanly if persistence fails.
## - Fixed hearts/gems never emit service_hearts_earned, never increment guests_served/EXP/quests.
## - Coins use strictly unbuffed EconomyManager.get_income_per_second_bn() (no buff, no offline eff).

signal attendance_state_changed()
signal stamp_claimed(cycle_id: int, day_num: int, reward_items: Array, claim_id: String)

const CONFIG_PATH: String = "res://data/attendance_rewards.json"
const STATE_VERSION: int = 1
const MAX_TX_HISTORY: int = 120

var _config_valid: bool = false
var _cycle_days: int = 30
var _asset_paths: Dictionary = {}
var _days_by_num: Dictionary = {}  # int (1..30) -> Dictionary
var _days_list: Array[Dictionary] = []

# Persistent state
var cycle_id: int = 1
var claimed_count: int = 0         # 0..30 within current cycle_id
var last_claim_utc_date: String = ""
var highest_seen_unix: int = 0
var _claimed_tx_ids: Dictionary = {}
var _claimed_tx_order: Array[String] = []

var _tx_in_flight: bool = false
var force_save_failure_for_test: bool = false


func _ready() -> void:
	load_config()
	_bind_signals()


func _bind_signals() -> void:
	if get_tree() == null:
		return
	var eb: Node = get_tree().get_root().get_node_or_null("EventBus")
	if eb != null and eb.has_signal("app_paused"):
		eb.app_paused.connect(func(paused: bool) -> void:
			if not paused:
				refresh_clock_state()
		)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		refresh_clock_state()


func load_config(path: String = CONFIG_PATH) -> bool:
	_config_valid = false
	_asset_paths.clear()
	_days_by_num.clear()
	_days_list.clear()

	if not FileAccess.file_exists(path):
		push_warning("AttendanceManager: Missing %s" % path)
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var json := JSON.new()
	var err: Error = json.parse(f.get_as_text())
	f.close()
	if err != OK or not (json.data is Dictionary):
		push_warning("AttendanceManager: Invalid JSON in %s" % path)
		return false

	var d: Dictionary = json.data as Dictionary
	_cycle_days = maxi(1, int(d.get("cycle_days", 30)))
	var assets_v: Variant = d.get("assets", {})
	if assets_v is Dictionary:
		for k: Variant in (assets_v as Dictionary).keys():
			_asset_paths[str(k)] = str((assets_v as Dictionary)[k])

	var days_v: Variant = d.get("days", [])
	if not (days_v is Array) or (days_v as Array).size() != _cycle_days:
		return false
	for item: Variant in (days_v as Array):
		if not (item is Dictionary):
			continue
		var dd: Dictionary = (item as Dictionary).duplicate(true)
		var dnum: int = int(dd.get("day", 0))
		var rw: Variant = dd.get("rewards", {})
		if dnum < 1 or dnum > _cycle_days or not (rw is Dictionary) or (rw as Dictionary).is_empty():
			return false
		_days_by_num[dnum] = dd
		_days_list.append(dd)

	_days_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["day"]) < int(b["day"]))
	if _days_list.size() != _cycle_days:
		return false
	for i: int in range(_cycle_days):
		if int(_days_list[i]["day"]) != i + 1:
			return false
	_config_valid = true
	return true


func is_config_valid() -> bool:
	return _config_valid


func get_asset_path(icon_id: String) -> String:
	return str(_asset_paths.get(icon_id, ""))


func get_cycle_days() -> int:
	return _cycle_days


func get_total_stamps() -> int:
	return (cycle_id - 1) * _cycle_days + claimed_count


func get_now_unix() -> int:
	var sm: Node = _get_autoload("ShopManager")
	if sm != null and sm.has_method("get_effective_now_unix"):
		return int(sm.call("get_effective_now_unix"))
	return int(Time.get_unix_time_from_system())


func get_effective_now_unix() -> int:
	var raw_now: int = get_now_unix()
	if raw_now > highest_seen_unix:
		highest_seen_unix = raw_now
	return maxi(raw_now, highest_seen_unix)


func get_utc_date_key(unix_ts: int) -> String:
	var sm: Node = _get_autoload("ShopManager")
	if sm != null and sm.has_method("get_utc_date_key"):
		return str(sm.call("get_utc_date_key", unix_ts))
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(unix_ts)
	return "%04d-%02d-%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"])]


func get_seconds_until_utc_reset() -> int:
	var now_u: int = get_effective_now_unix()
	var sec_in_day: int = posmod(now_u, 86400)
	return maxi(1, 86400 - sec_in_day)


func get_local_reset_time_label() -> String:
	var tz: Dictionary = Time.get_time_zone_from_system()
	var bias_min: int = int(tz.get("bias", 0))
	var local_min: int = posmod(bias_min, 1440)
	var hh: int = int(local_min / 60)
	var mm: int = local_min % 60
	return "%02d:%02d" % [hh, mm]


func refresh_clock_state() -> void:
	get_effective_now_unix()
	attendance_state_changed.emit()


func _compute_effective_cycle_state() -> Dictionary:
	## Pure projection of (cycle_id, claimed_count) for the current effective UTC day.
	## Day 30 stays completed (30/30) for the remainder of its UTC day, then rolls cleanly
	## to Day 1 of cycle_id + 1 on the next UTC day.
	var now_u: int = get_effective_now_unix()
	var today_utc: String = get_utc_date_key(now_u)
	var eff_cycle: int = cycle_id
	var eff_claimed: int = clampi(claimed_count, 0, _cycle_days)
	var already_claimed_today: bool = (not last_claim_utc_date.is_empty()) and (today_utc <= last_claim_utc_date)
	if eff_claimed >= _cycle_days and not already_claimed_today:
		eff_cycle = cycle_id + 1
		eff_claimed = 0
	var can_claim: bool = _config_valid and (not already_claimed_today) and eff_claimed < _cycle_days
	var next_day: int = (eff_claimed + 1) if eff_claimed < _cycle_days else _cycle_days
	return {
		"now_unix": now_u,
		"today_utc": today_utc,
		"cycle_id": eff_cycle,
		"claimed_count": eff_claimed,
		"already_claimed_today": already_claimed_today,
		"can_claim_today": can_claim,
		"next_day": next_day,
		"cycle_completed_today": (eff_claimed >= _cycle_days and already_claimed_today),
	}


func can_claim_today() -> bool:
	return bool(_compute_effective_cycle_state().get("can_claim_today", false))


func has_claimable_stamp() -> bool:
	return can_claim_today()


func get_day_reward_preview(day_num: int) -> Dictionary:
	var dd: Dictionary = _days_by_num.get(day_num, {}) as Dictionary
	if dd.is_empty():
		return {"valid": false, "day": day_num, "items": [], "summary_text": "", "quote_sig": ""}

	var preview := preview_reward_bundle(dd.rewards, "d%d" % day_num)
	preview.day = day_num
	preview.icon = str(dd.get("icon", "reward_gold"))
	return preview


func preview_reward_bundle(rw: Dictionary, quote_id: String) -> Dictionary:
	var econ: Node = _get_autoload("EconomyManager")
	var sm: Node = _get_autoload("ShopManager")
	var base_ips: BigNumber = econ.call("get_income_per_second_bn") as BigNumber if (econ != null and econ.has_method("get_income_per_second_bn")) else BigNumber.zero()
	var items: Array[Dictionary] = []
	var summary_parts: PackedStringArray = []
	var sig_parts: PackedStringArray = [quote_id]
	var all_valid: bool = true
	var invalid_reason: String = ""

	# Deterministic order: coins_seconds -> hearts -> gems -> ticket_*
	if rw.has("coins_seconds"):
		var secs: int = maxi(0, int(rw["coins_seconds"]))
		var c_bn: BigNumber = base_ips.mul_float(float(secs)) if base_ips.is_positive() else BigNumber.zero()
		if not c_bn.is_positive():
			all_valid = false
			invalid_reason = "Thu nhập khu nghỉ dưỡng đang khởi tạo, vui lòng thử lại sau."
		var c_str: String = c_bn.format() if c_bn.is_positive() else "Đang tính..."
		items.append({
			"kind": "coins_seconds",
			"icon_id": "reward_gold",
			"seconds": secs,
			"amount_bn": c_bn,
			"amount_str": c_str,
			"label": "+%s xu (%d phút)" % [c_str, int(secs / 60)],
		})
		summary_parts.append("+%s xu" % c_str)
		sig_parts.append("c:%s" % c_str)

	if rw.has("hearts"):
		var h_amt: int = maxi(0, int(rw["hearts"]))
		items.append({
			"kind": "hearts",
			"icon_id": "reward_hearts",
			"amount": h_amt,
			"label": "+%d tim" % h_amt,
		})
		summary_parts.append("+%d tim" % h_amt)
		sig_parts.append("h:%d" % h_amt)

	if rw.has("gems"):
		var g_amt: int = maxi(0, int(rw["gems"]))
		items.append({
			"kind": "gems",
			"icon_id": "reward_gems",
			"amount": g_amt,
			"label": "+%d đá quý" % g_amt,
		})
		summary_parts.append("+%d đá quý" % g_amt)
		sig_parts.append("g:%d" % g_amt)

	var t_keys: Array = []
	for k: Variant in rw.keys():
		var ks: String = str(k)
		if ks.begins_with("ticket_"):
			t_keys.append(ks)
	t_keys.sort()
	for tid: String in t_keys:
		var qty: int = maxi(0, int(rw[tid]))
		var tdef: Dictionary = sm.call("get_ticket_def", tid) as Dictionary if (sm != null and sm.has_method("get_ticket_def")) else {}
		var tname: String = str(tdef.get("display_name", tid))
		var t_ico: String = str(tdef.get("icon_id", tid))
		var room_ok: bool = true
		if sm == null or not sm.has_method("is_valid_ticket_id") or not bool(sm.call("is_valid_ticket_id", tid)):
			room_ok = false
			all_valid = false
			invalid_reason = "Cấu hình vé không hợp lệ (%s)." % tid
		elif int(sm.call("get_ticket_count", tid)) + qty > int(sm.get("max_inventory_stack")):
			room_ok = false
			all_valid = false
			invalid_reason = "Túi đồ đã đầy cho %s, hãy dùng bớt trước khi nhận!" % tname
		items.append({
			"kind": "ticket",
			"ticket_id": tid,
			"icon_id": t_ico,
			"quantity": qty,
			"display_name": tname,
			"room_ok": room_ok,
			"label": "×%d %s" % [qty, tname],
		})
		summary_parts.append("×%d %s" % [qty, tname])
		sig_parts.append("t:%s:%d" % [tid, qty])

	return {
		"valid": all_valid,
		"reason": invalid_reason,
		"items": items,
		"summary_text": " · ".join(summary_parts),
		"quote_sig": "|".join(sig_parts),
	}


func get_view_model() -> Dictionary:
	var st: Dictionary = _compute_effective_cycle_state()
	var eff_cycle: int = int(st["cycle_id"])
	var eff_claimed: int = int(st["claimed_count"])
	var can_c: bool = bool(st["can_claim_today"])
	var next_d: int = int(st["next_day"])
	var comp_today: bool = bool(st["cycle_completed_today"])

	var days_vm: Array[Dictionary] = []
	for dnum: int in range(1, _cycle_days + 1):
		var dd: Dictionary = _days_by_num.get(dnum, {}) as Dictionary
		var icon_id: String = str(dd.get("icon", "reward_gold"))
		var cell_state: String = "locked"
		if dnum <= eff_claimed:
			cell_state = "claimed"
			if dnum == _cycle_days and icon_id == "chest_30":
				icon_id = "chest_open"
		elif can_c and dnum == next_d:
			cell_state = "today"
		var is_milestone: bool = (dnum in [7, 14, 21, 28, 30])
		days_vm.append({
			"day": dnum,
			"icon": icon_id,
			"state": cell_state,
			"is_milestone": is_milestone,
			"is_chest": (dnum == _cycle_days),
			"short_tag": _build_short_tag(dd.get("rewards", {}) as Dictionary),
		})

	var next_prev: Dictionary = get_day_reward_preview(next_d)
	return {
		"config_valid": _config_valid,
		"cycle_id": eff_cycle,
		"claimed_count": eff_claimed,
		"cycle_days": _cycle_days,
		"can_claim_today": can_c,
		"already_claimed_today": bool(st["already_claimed_today"]),
		"cycle_completed_today": comp_today,
		"next_day": next_d,
		"next_preview": next_prev,
		"reset_seconds": get_seconds_until_utc_reset(),
		"local_reset_label": get_local_reset_time_label(),
		"today_utc": str(st["today_utc"]),
		"days": days_vm,
	}


func _build_short_tag(rw: Dictionary) -> String:
	if rw.size() > 1:
		return "Rương cuối kỳ"
	if rw.has("coins_seconds"):
		return "Xu %d phút" % int(int(rw["coins_seconds"]) / 60)
	if rw.has("hearts"):
		return "+%d tim" % int(rw["hearts"])
	if rw.has("gems"):
		return "+%d đá quý" % int(rw["gems"])
	for k: Variant in rw.keys():
		var ks: String = str(k)
		if ks == "ticket_gold_15m":
			return "Vé xu 15 phút"
		if ks == "ticket_heart_15m":
			return "Vé tim 15 phút"
		if ks == "ticket_gold_1h":
			return "Vé xu 1 giờ"
		if ks == "ticket_heart_1h":
			return "Vé tim 1 giờ"
		if ks == "ticket_gold_3h":
			return "Vé xu 3 giờ"
	return ""


func claim_today(expected_quote_sig: String = "") -> Dictionary:
	## Atomic batch claim for today's UTC attendance stamp.
	## Validates all rewards, income readiness, and ticket stacks before mutation;
	## persists atomically and rolls back all state on save failure.
	if _tx_in_flight:
		return {"ok": false, "save_failed": false, "reason": "Đang xử lý nhận dấu"}
	_tx_in_flight = true

	var snap_high_entry: int = highest_seen_unix

	if not _config_valid:
		_tx_in_flight = false
		return {"ok": false, "save_failed": false, "reason": "Dữ liệu Sổ dấu chưa sẵn sàng"}

	var gm: Node = _get_autoload("GameManager")
	var econ: Node = _get_autoload("EconomyManager")
	var sm: Node = _get_autoload("ShopManager")
	if econ == null or sm == null:
		_tx_in_flight = false
		return {"ok": false, "save_failed": false, "reason": "Hệ thống chưa sẵn sàng"}
	if gm == null or not bool(gm.get("is_initialized")) or not gm.has_method("save_current_state"):
		_tx_in_flight = false
		return {"ok": false, "save_failed": true, "reason": "Hệ thống lưu chưa sẵn sàng"}

	var st: Dictionary = _compute_effective_cycle_state()
	if not bool(st["can_claim_today"]):
		highest_seen_unix = snap_high_entry
		_tx_in_flight = false
		return {"ok": false, "save_failed": false, "reason": "Hôm nay bạn đã nhận dấu rồi"}

	var eff_cycle: int = int(st["cycle_id"])
	var target_day: int = int(st["next_day"])
	var today_utc: String = str(st["today_utc"])
	var claim_id: String = "attendance:c%d:d%d" % [eff_cycle, target_day]
	if _claimed_tx_ids.has(claim_id):
		highest_seen_unix = snap_high_entry
		_tx_in_flight = false
		return {"ok": false, "save_failed": false, "reason": "Dấu này đã được nhận"}

	var preview: Dictionary = get_day_reward_preview(target_day)
	if not bool(preview.get("valid", false)):
		highest_seen_unix = snap_high_entry
		_tx_in_flight = false
		return {"ok": false, "save_failed": false, "reason": str(preview.get("reason", "Chưa thể nhận quà lúc này"))}
	if not expected_quote_sig.is_empty() and str(preview.get("quote_sig", "")) != expected_quote_sig:
		highest_seen_unix = snap_high_entry
		_tx_in_flight = false
		return {"ok": false, "stale": true, "save_failed": false, "reason": "Giá trị quà vừa cập nhật, vui lòng kiểm tra lại."}

	# Pre-validate ticket batch cleanly before touching ANY balance
	var items: Array = preview.get("items", []) as Array
	var ticket_batch: Array[Dictionary] = []
	for raw_it: Variant in items:
		var it: Dictionary = raw_it as Dictionary
		if str(it.get("kind", "")) == "ticket":
			ticket_batch.append({"ticket_id": str(it["ticket_id"]), "quantity": int(it["quantity"])})

	# Snapshot pre-mutation state via clean internal transaction APIs (full coverage!)
	var econ_snap: Dictionary = econ.call("capture_transaction_snapshot") as Dictionary
	var shop_snap: Dictionary = sm.call("capture_transaction_snapshot") as Dictionary
	var snap_cycle: int = cycle_id
	var snap_claimed: int = claimed_count
	var snap_date: String = last_claim_utc_date
	var snap_high: int = snap_high_entry
	var snap_att_tx: Dictionary = _claimed_tx_ids.duplicate(true)
	var snap_att_order: Array[String] = _claimed_tx_order.duplicate()

	# Apply all rewards silently in-memory without mid-flight autosaves or premature signals
	var mut_ok: bool = true
	var save_failed: bool = false
	var fail_reason: String = ""
	var committed_currencies: Array[Dictionary] = []
	var reason_tag: String = "attendance_d%d" % target_day

	if not ticket_batch.is_empty():
		var tb_res: Dictionary = sm.call("grant_ticket_batch_no_save", ticket_batch, "attendance", claim_id) as Dictionary
		if not bool(tb_res.get("ok", false)):
			mut_ok = false
			fail_reason = str(tb_res.get("reason", "Túi đồ đã đầy"))

	if mut_ok:
		for raw_it2: Variant in items:
			var it2: Dictionary = raw_it2 as Dictionary
			var kind: String = str(it2.get("kind", ""))
			if kind == "coins_seconds":
				var c_bn: BigNumber = it2.get("amount_bn", BigNumber.zero()) as BigNumber
				if not c_bn.is_positive() or not bool(econ.call("add_currency_bn_silent", "coins", c_bn, reason_tag, claim_id + ":coins")):
					mut_ok = false
					fail_reason = "Không thể cộng xu thưởng"
					break
				committed_currencies.append({"currency": "coins", "delta_bn": c_bn})
			elif kind == "hearts":
				# Fixed heart credit: NEVER emits service_hearts_earned, never affects rolling heart rate or stats!
				var h_amt: int = int(it2.get("amount", 0))
				if h_amt > 0:
					var h_bn: BigNumber = BigNumber.from_int(h_amt)
					if not bool(econ.call("add_currency_bn_silent", "hearts", h_bn, reason_tag, claim_id + ":hearts")):
						mut_ok = false
						fail_reason = "Không thể cộng tim thưởng"
						break
					committed_currencies.append({"currency": "hearts", "delta_bn": h_bn})
			elif kind == "gems":
				var g_amt: int = int(it2.get("amount", 0))
				if g_amt > 0:
					var g_bn: BigNumber = BigNumber.from_int(g_amt)
					if not bool(econ.call("add_currency_bn_silent", "gems", g_bn, reason_tag, claim_id + ":gems")):
						mut_ok = false
						fail_reason = "Không thể cộng đá quý thưởng"
						break
					committed_currencies.append({"currency": "gems", "delta_bn": g_bn})

	if mut_ok:
		cycle_id = eff_cycle
		claimed_count = target_day
		last_claim_utc_date = today_utc
		highest_seen_unix = maxi(highest_seen_unix, int(st["now_unix"]))
		_register_claim_tx(claim_id)
		var quests := _get_autoload("QuestManager")
		var old_week: Dictionary = quests.stage_weekly_stamp(today_utc)

		# Atomic persistence check (roll back EVERYTHING if save fails for ANY reason!)
		var save_ok: bool = false
		if not force_save_failure_for_test:
			save_ok = bool(gm.call("save_current_state"))
		if not save_ok:
			if not old_week.is_empty():
				quests.weekly.state = old_week
			mut_ok = false
			save_failed = true
			fail_reason = "Không thể lưu tiến độ Sổ dấu, vui lòng thử lại."
		elif not old_week.is_empty():
			quests.weekly_changed.emit()

	if not mut_ok:
		# Full atomic rollback across Economy, Shop, and Attendance
		econ.call("restore_transaction_snapshot", econ_snap)
		sm.call("restore_transaction_snapshot", shop_snap)
		cycle_id = snap_cycle
		claimed_count = snap_claimed
		last_claim_utc_date = snap_date
		highest_seen_unix = snap_high
		_claimed_tx_ids = snap_att_tx
		_claimed_tx_order = snap_att_order
		_tx_in_flight = false
		return {"ok": false, "save_failed": save_failed, "reason": fail_reason}

	# Commit complete -> clear dirty flag & emit deferred currency, inventory, and attendance signals
	econ.call("mark_clean_after_save")
	for cc: Dictionary in committed_currencies:
		econ.call("emit_currency_committed", str(cc["currency"]), cc["delta_bn"], reason_tag)
	sm.call("emit_batch_committed", not ticket_batch.is_empty())
	_tx_in_flight = false
	stamp_claimed.emit(cycle_id, target_day, items, claim_id)
	attendance_state_changed.emit()
	return {
		"ok": true,
		"save_failed": false,
		"cycle_id": cycle_id,
		"day": target_day,
		"claim_id": claim_id,
		"items": items,
		"is_chest": (target_day == _cycle_days),
	}


func _register_claim_tx(tx_id: String) -> void:
	if tx_id.is_empty() or _claimed_tx_ids.has(tx_id):
		return
	_claimed_tx_ids[tx_id] = true
	_claimed_tx_order.append(tx_id)
	while _claimed_tx_order.size() > MAX_TX_HISTORY:
		var old_id: String = _claimed_tx_order.pop_front()
		_claimed_tx_ids.erase(old_id)


func reset_to_defaults() -> void:
	cycle_id = 1
	claimed_count = 0
	last_claim_utc_date = ""
	highest_seen_unix = 0
	_claimed_tx_ids.clear()
	_claimed_tx_order.clear()
	_tx_in_flight = false
	force_save_failure_for_test = false


func export_save_data() -> Dictionary:
	return {
		"version": STATE_VERSION,
		"cycle_id": cycle_id,
		"claimed_count": clampi(claimed_count, 0, _cycle_days),
		"last_claim_utc_date": last_claim_utc_date,
		"highest_seen_unix": highest_seen_unix,
		"claimed_tx_ids": _claimed_tx_order.duplicate(),
	}


func load_from_save(save_data: Dictionary) -> void:
	if not _config_valid:
		load_config()
	reset_to_defaults()
	var state: Variant = save_data.get("state", {})
	var att_raw: Variant = (state as Dictionary).get("attendance", {}) if (state is Dictionary) else {}
	if att_raw is Dictionary and not (att_raw as Dictionary).is_empty():
		var a: Dictionary = att_raw as Dictionary
		cycle_id = maxi(1, int(a.get("cycle_id", 1)))
		claimed_count = clampi(int(a.get("claimed_count", 0)), 0, _cycle_days)
		last_claim_utc_date = str(a.get("last_claim_utc_date", ""))
		highest_seen_unix = maxi(0, int(a.get("highest_seen_unix", 0)))
		var tx_arr: Variant = a.get("claimed_tx_ids", [])
		if tx_arr is Array:
			for tv: Variant in (tx_arr as Array):
				_register_claim_tx(str(tv))
	attendance_state_changed.emit()


func _get_autoload(name_str: String) -> Node:
	if get_tree() == null:
		return null
	return get_tree().get_root().get_node_or_null(name_str)
