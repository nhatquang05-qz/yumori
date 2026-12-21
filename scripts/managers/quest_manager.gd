extends Node

## Event-Driven Daily Quests, Progression Quests & Achievements Manager (Phase 3.8).
## - Daily/progression events and absolute medal snapshots, no per-frame polling.
## - Generates 3 daily quests filtered ONLY to currently unlocked buildings/zones
## - Consistent UTC day-key reset (YYYY-MM-DD)
## - Every reward is strictly one-time claimable with unique transaction ID

signal quest_progress_updated(category: String, quest_id: String, progress: int, target: int)
signal quest_completed(category: String, quest_id: String)
signal quest_reward_claimed(category: String, quest_id: String, coins: int, gems: int)
signal daily_quests_refreshed(day_key: String)
signal weekly_changed()
signal weekly_chest_claimed(week_key: String, chest_id: String, items: Array)

var weekly := preload("res://scripts/systems/weekly_quests.gd").new()

const QUESTS_CONFIG_PATH: String = "res://data/quests.json"

var _daily_pool: Array[Dictionary] = []
var _progression_defs: Array[Dictionary] = []
var _achievement_defs: Array[Dictionary] = []

var current_day_key: String = ""
var featured_achievement_id: String = ""
var _claim_in_flight := false
var _pending_changes: Array[Array] = []
var _active_dailies: Array[Dictionary] = [] # [{def fields..., "progress": int, "completed": bool, "claimed": bool}]
var _progression_state: Dictionary = {}     # id -> {"progress": int, "completed": bool, "claimed": bool}
var _achievement_state: Dictionary = {}     # id -> {"progress": int, "completed": bool, "claimed": bool}


func _ready() -> void:
	load_config()
	weekly.advance(weekly_now())
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.process_mode = Node.PROCESS_MODE_ALWAYS
	timer.timeout.connect(refresh_week)
	add_child(timer)
	timer.start()
	_get_autoload("EventBus").app_paused.connect(func(paused: bool) -> void:
		if not paused:
			refresh_week()
	)
	ensure_daily_quests()
	var staff := _get_autoload("StaffManager")
	staff.staff_leveled_up.connect(func(_id: String, _level: int) -> void: sync_achievements("staff_leveled_up"))
	staff.staff_mastery_changed.connect(func(_id: String, _rank: int, _bonus: float) -> void: sync_achievements("staff_mastery_changed"))
	var attendance := _get_autoload("AttendanceManager")
	attendance.stamp_claimed.connect(func(_cycle: int, _day: int, _items: Array, _tx: String) -> void: sync_achievements("stamp_claimed"))


func load_config(path: String = QUESTS_CONFIG_PATH) -> bool:
	_daily_pool.clear()
	_progression_defs.clear()
	_achievement_defs.clear()
	if not FileAccess.file_exists(path):
		push_warning("QuestManager: Missing %s" % path)
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var json := JSON.new()
	var err: Error = json.parse(f.get_as_text())
	f.close()
	if err != OK or not (json.data is Dictionary):
		return false
	var d: Dictionary = json.data as Dictionary
	for item: Variant in d.get("daily_pool", []):
		if item is Dictionary:
			_daily_pool.append((item as Dictionary).duplicate(true))
	for item: Variant in d.get("progression_quests", []):
		if item is Dictionary:
			_progression_defs.append((item as Dictionary).duplicate(true))
	for item: Variant in d.get("achievements", []):
		if item is Dictionary:
			_achievement_defs.append((item as Dictionary).duplicate(true))
	_init_empty_states()
	return true


func reset_to_defaults(day_key_override: String = "") -> void:
	weekly.load_state({}, weekly_now())
	featured_achievement_id = ""
	_progression_state.clear()
	_achievement_state.clear()
	_active_dailies.clear()
	current_day_key = ""
	_init_empty_states()
	ensure_daily_quests(day_key_override)


func _init_empty_states() -> void:
	for q: Dictionary in _progression_defs:
		var qid: String = str(q.get("id", ""))
		if not _progression_state.has(qid):
			_progression_state[qid] = {"progress": 0, "completed": false, "claimed": false}
	for a: Dictionary in _achievement_defs:
		var aid: String = str(a.get("id", ""))
		if not _achievement_state.has(aid):
			_achievement_state[aid] = {"progress": 0, "completed": false, "claimed": false}


func get_today_day_key(now_unix: int = -1) -> String:
	if now_unix < 0:
		var shop := _get_autoload("ShopManager")
		if shop != null:
			now_unix = shop.get_effective_now_unix()
	var ts: int = now_unix if now_unix > 0 else int(Time.get_unix_time_from_system())
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(ts)
	return "%04d-%02d-%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"])]


func ensure_daily_quests(day_key_override: String = "") -> void:
	var today: String = day_key_override if not day_key_override.is_empty() else get_today_day_key()
	if day_key_override.is_empty() and current_day_key > today:
		return
	if current_day_key == today and _active_dailies.size() == 3:
		return
	current_day_key = today
	_active_dailies.clear()

	# Filter pool strictly to quests whose required_building is ACTIVE & unlocked
	var eligible: Array[Dictionary] = []
	for q: Dictionary in _daily_pool:
		var req_b: String = str(q.get("required_building", ""))
		if req_b.is_empty() or _is_building_accessible(req_b):
			eligible.append(q)

	# Deterministic daily shuffle seeded from day_key so daily list stays consistent
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(today)
	var pool_copy: Array[Dictionary] = eligible.duplicate(true)
	while _active_dailies.size() < 3 and not pool_copy.is_empty():
		var idx: int = rng.randi_range(0, pool_copy.size() - 1)
		var picked: Dictionary = pool_copy.pop_at(idx)
		picked["progress"] = 0
		picked["completed"] = false
		picked["claimed"] = false
		_active_dailies.append(picked)

	daily_quests_refreshed.emit(today)


func notify_event(event_name: String, payload: Dictionary = {}) -> void:
	refresh_week()
	ensure_daily_quests()
	var amount: int = maxi(1, int(payload.get("amount", 1)))
	var service_id: String = str(payload.get("service_id", ""))
	var changed := false
	if event_name == "service_completed":
		changed = weekly.record(event_name, amount)
	elif event_name == "building_upgraded":
		changed = weekly.record(event_name, 1)

	var daily_done := false
	# 1. Update Daily Quests
	for dq: Dictionary in _active_dailies:
		if bool(dq.get("completed", false)):
			continue
		if str(dq.get("event", "")) != event_name:
			continue
		if not _matches_service_filter(dq, service_id):
			continue
		var target: int = maxi(1, int(dq.get("target", 1)))
		var prog: int = mini(target, int(dq.get("progress", 0)) + amount)
		dq["progress"] = prog
		if prog >= target:
			dq["completed"] = true
			daily_done = true
			var key := "%s:%s" % [current_day_key, dq.id]
			if current_day_key >= str(weekly.state.week_key):
				changed = weekly.record("daily_completed", 1, key) or changed
		quest_progress_updated.emit("daily", str(dq["id"]), prog, target)
		if prog >= target:
			quest_completed.emit("daily", str(dq["id"]))

	_update_progression(event_name, amount, payload)
	sync_achievements(event_name)
	if daily_done:
		_flush_daily_sakura.call_deferred()
	if changed:
		weekly_changed.emit()


func _flush_daily_sakura() -> void:
	# Allow the service to finish and coalesce with any intervening save.
	var gm := _get_autoload("GameManager")
	if gm.is_initialized and gm.sakura.enabled and current_day_key == gm.sakura.today():
		var done := _active_dailies.filter(func(d): return d.get("completed", false)).size()
		if done and (gm.sakura.state.day < current_day_key or done > gm.sakura.state.daily_paid_count):
			gm.save_current_state()


func _update_progression(event_name: String, amount: int, payload: Dictionary) -> void:
	for pq: Dictionary in _progression_defs:
		var qid: String = str(pq.get("id", ""))
		var st: Dictionary = _progression_state.get(qid, {"progress": 0, "completed": false, "claimed": false})
		if bool(st.get("completed", false)) or str(pq.get("event", "")) != event_name:
			continue
		var target: int = maxi(1, int(pq.get("target", 1)))
		var new_prog: int = _compute_next_progress(pq, int(st["progress"]), amount, payload, target)
		if new_prog != int(st["progress"]):
			st["progress"] = new_prog
			_progression_state[qid] = st
			st["completed"] = new_prog >= target
			_publish_progress("progression", qid, new_prog, target)


func _publish_progress(category: String, id: String, value: int, target: int) -> void:
	if _claim_in_flight:
		_pending_changes.append([category, id, value, target])
		return
	quest_progress_updated.emit(category, id, value, target)
	if value >= target:
		quest_completed.emit(category, id)


func _medal_value(def: Dictionary) -> int:
	match def.event:
		"service_completed":
			return _get_autoload("EconomyManager").stats.total_guests_served
		"coins_earned":
			return _get_autoload("EconomyManager").stats.total_revenue_coins
		"animal_discovered":
			return _get_autoload("AnimalCollectionManager").get_discovered_count()
		"building_upgraded":
			return _get_autoload("BuildingManager").upgrade_actions
		"building_constructed":
			return _get_autoload("BuildingManager").get_active_building_count()
		"zone_unlocked":
			return _get_autoload("ResortProgressionManager").get_unlocked_zone_count()
		"resort_level_up":
			return _get_autoload("ResortProgressionManager").resort_level
		"staff_leveled_up":
			return _get_autoload("StaffManager").count_staff_at_level(int(def.min_level))
		"staff_mastery_changed":
			return _get_autoload("StaffManager").get_mastery_collection_progress().earned
		"stamp_claimed":
			return _get_autoload("AttendanceManager").get_total_stamps()
	return 0


# Empty event means post-load reconciliation. Never grant rewards or replay unlocks here.
func sync_achievements(event_name: String = "") -> void:
	_reconcile_medals(_achievement_state, event_name)


func _reconcile_medals(states: Dictionary, event_name: String) -> void:
	var meta: Dictionary = {}
	var completed := 0
	for def: Dictionary in _achievement_defs:
		if def.event == "other_achievements":
			meta = def
			continue
		var st: Dictionary = states[def.id]
		if not st.completed and (event_name.is_empty() or event_name == def.event):
			_advance_medal(st, def, _medal_value(def), not event_name.is_empty())
		if st.completed:
			completed += 1
	if not meta.is_empty():
		_advance_medal(states[meta.id], meta, completed, not event_name.is_empty())


func _advance_medal(st: Dictionary, def: Dictionary, value: int, announce: bool) -> void:
	var target := int(def.target)
	var progress := maxi(int(st.progress), mini(value, target))
	if st.completed or (progress == int(st.progress) and progress < target):
		return
	st.progress = progress
	st.completed = progress >= target
	if announce:
		_publish_progress("achievement", def.id, progress, target)


func has_claimable_achievement() -> bool:
	for st: Dictionary in _achievement_state.values():
		if st.completed and not st.claimed:
			return true
	return false


func get_unlocked_title() -> String:
	for def: Dictionary in _achievement_defs:
		if def.event == "other_achievements" and _achievement_state[def.id].completed:
			return def.title
	return ""


func set_featured_achievement(id: String) -> bool:
	if _claim_in_flight or (not id.is_empty() and not _achievement_state.get(id, {}).get("completed", false)):
		return false
	var old := featured_achievement_id
	featured_achievement_id = id
	if not _get_autoload("GameManager").save_current_state():
		featured_achievement_id = old
		return false
	return true


func claim_reward(category: String, quest_id: String) -> bool:
	var gm := _get_autoload("GameManager")
	if _claim_in_flight or gm == null or not gm.is_initialized:
		return false
	var entry: Dictionary = _find_entry(category, quest_id)
	if entry.is_empty():
		return false
	if not bool(entry.get("completed", false)) or bool(entry.get("claimed", false)):
		return false

	var coins: int = maxi(0, int(entry.get("reward_coins", 0)))
	var gems: int = maxi(0, int(entry.get("reward_gems", 0)))
	var econ: Node = _get_autoload("EconomyManager")
	var rp := _get_autoload("ResortProgressionManager")
	if econ == null or rp == null:
		return false

	_claim_in_flight = true
	var wallet: Dictionary = econ.capture_transaction_snapshot()
	var quests := export_save_data()
	var level := int(rp.resort_level)
	var xp := int(rp.resort_exp)
	var reason := "quest_%s" % quest_id
	var tx_prefix: String = "%s:%s:%s" % [category, quest_id, current_day_key if category == "daily" else "once"]
	entry["claimed"] = true
	if category == "progression":
		_progression_state[quest_id]["claimed"] = true
	elif category == "achievement":
		_achievement_state[quest_id]["claimed"] = true

	var ok := true
	if coins > 0:
		ok = econ.add_currency_bn_silent("coins", BigNumber.from_int(coins), reason, "qcoins:" + tx_prefix)
	if ok and gems > 0:
		ok = econ.add_currency_bn_silent("gems", BigNumber.from_int(gems), reason, "qgems:" + tx_prefix)
	var amount := int(rp.get_event_exp("quest_completed"))
	var xp_changed: bool = ok and rp.add_exp_silent(amount)
	if rp.resort_level > level:
		_update_progression("resort_level_up", 1, {"level": rp.resort_level})
		sync_achievements("resort_level_up")
	if not ok or not gm.save_current_state():
		econ.restore_transaction_snapshot(wallet)
		rp.resort_level = level
		rp.resort_exp = xp
		_active_dailies = quests.daily
		_progression_state = quests.progression
		_achievement_state = quests.achievements
		_pending_changes.clear()
		_claim_in_flight = false
		return false

	econ.mark_clean_after_save()
	if coins > 0:
		econ.emit_currency_committed("coins", BigNumber.from_int(coins), reason)
	if gems > 0:
		econ.emit_currency_committed("gems", BigNumber.from_int(gems), reason)
	if xp_changed:
		rp.emit_exp_committed(level, amount, false)
	for change: Array in _pending_changes:
		quest_progress_updated.emit(change[0], change[1], change[2], change[3])
		if change[2] >= change[3]:
			quest_completed.emit(change[0], change[1])
	_pending_changes.clear()
	quest_reward_claimed.emit(category, quest_id, coins, gems)
	_claim_in_flight = false
	return true


func weekly_now() -> int:
	return _get_autoload("ShopManager").get_effective_now_unix()


func refresh_week() -> void:
	if weekly.advance(weekly_now()):
		weekly_changed.emit()


func get_weekly_view() -> Dictionary:
	refresh_week()
	return weekly.view()


# The stamp is staged before AttendanceManager saves, never on signal replay.
func stage_weekly_stamp(day: String) -> Dictionary:
	refresh_week()
	if day < str(weekly.state.week_key):
		return {}
	var previous := weekly.state.duplicate(true)
	if weekly.record("stamp_claimed", 1, "stamp:" + day):
		return previous
	return {}


func preview_weekly_chest(id: String) -> Dictionary:
	refresh_week()
	for chest: Dictionary in weekly.config.chests:
		if chest.id == id:
			var tx := "weekly:%s:%s" % [weekly.state.week_key, id]
			var preview: Dictionary = _get_autoload("AttendanceManager").preview_reward_bundle(chest.reward, tx)
			for item: Dictionary in preview.items:
				if item.kind == "coins_seconds":
					# Compact display strings can be equal for different amounts.
					var coins: BigNumber = item.amount_bn
					preview.quote_sig += ":%s:%d" % [String.num(coins.mantissa, 17), coins.exponent]
			var petals = _get_autoload("GameManager").sakura
			if not petals.enabled or not petals.rewards.weekly_chests.has(id):
				preview.valid = false
				preview.reason = "Không tải được quà Sakura"
			else:
				var amount := int(petals.rewards.weekly_chests[id])
				preview.items.append({"kind": "sakura_petals", "amount": amount, "icon_id": "petal_bundle", "label": "+%d Sakura" % amount})
				preview.quote_sig += ":sakura_petals:%d" % amount
			preview.tx = tx
			preview.available = weekly.available(chest, weekly.score())
			return preview
	return {}


func claim_weekly_chest(id: String, week_key: String, quote: String) -> Dictionary:
	var gm := _get_autoload("GameManager")
	if _claim_in_flight or not gm.is_initialized:
		return {"ok": false, "reason": "Vui lòng thử lại sau."}
	var preview := preview_weekly_chest(id)
	if week_key != weekly.state.week_key:
		return {"ok": false, "reason": "Tuần đã kết thúc.", "expired": true}
	if preview.is_empty() or not preview.available:
		return {"ok": false, "reason": "Rương đã nhận hoặc chưa đủ điểm."}
	if not preview.valid:
		return {"ok": false, "reason": preview.reason}
	if quote != preview.quote_sig:
		return {"ok": false, "stale": true, "reason": "Quà đã thay đổi. Hãy kiểm tra và xác nhận lại."}

	_claim_in_flight = true
	var econ := _get_autoload("EconomyManager")
	var shop := _get_autoload("ShopManager")
	var wallet: Dictionary = econ.capture_transaction_snapshot()
	var inventory: Dictionary = shop.capture_transaction_snapshot()
	var tickets: Array[Dictionary] = []
	var currencies := {}
	var op := {}
	for item: Dictionary in preview.items:
		match item.kind:
			"sakura_petals":
				op.chest = id
			"ticket":
				tickets.append({"ticket_id": item.ticket_id, "quantity": item.quantity})
			"coins_seconds":
				currencies.coins = item.amount_bn
			"gems":
				currencies.gems = BigNumber.from_int(int(item.amount))
	var reason := "weekly_" + id
	var failure := ""
	if not tickets.is_empty():
		var batch: Dictionary = shop.grant_ticket_batch_no_save(tickets, "weekly", preview.tx)
		if not batch.ok:
			failure = batch.reason
	for currency: String in currencies:
		if failure.is_empty() and not econ.add_currency_bn_silent(currency, currencies[currency], reason, preview.tx + ":" + currency):
			failure = "Không thể cộng phần thưởng. Hãy thử lại."
	if failure.is_empty():
		weekly.state.claimed[id] = true
		if not gm.save_current_state(op):
			failure = "Không thể lưu tiến độ. Hãy thử lại."
	if not failure.is_empty():
		weekly.state.claimed.erase(id)
		shop.restore_transaction_snapshot(inventory)
		econ.restore_transaction_snapshot(wallet)
		_claim_in_flight = false
		return {"ok": false, "reason": failure}

	econ.mark_clean_after_save()
	for currency: String in currencies:
		econ.emit_currency_committed(currency, currencies[currency], reason)
	shop.emit_batch_committed(not tickets.is_empty())
	weekly_changed.emit()
	weekly_chest_claimed.emit(week_key, id, preview.items)
	_claim_in_flight = false
	return {"ok": true, "items": preview.items}



func get_daily_quests() -> Array[Dictionary]:
	ensure_daily_quests()
	var out: Array[Dictionary] = []
	for dq: Dictionary in _active_dailies:
		out.append(dq.duplicate(true))
	return out


func get_progression_quests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pq: Dictionary in _progression_defs:
		var d: Dictionary = pq.duplicate(true)
		var st: Dictionary = _progression_state.get(str(pq["id"]), {"progress": 0, "completed": false, "claimed": false})
		d["progress"] = int(st["progress"])
		d["completed"] = bool(st["completed"])
		d["claimed"] = bool(st["claimed"])
		out.append(d)
	return out


func get_achievements() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ach: Dictionary in _achievement_defs:
		var d: Dictionary = ach.duplicate(true)
		var st: Dictionary = _achievement_state.get(str(ach["id"]), {"progress": 0, "completed": false, "claimed": false})
		d["progress"] = int(st["progress"])
		d["completed"] = bool(st["completed"])
		d["claimed"] = bool(st["claimed"])
		out.append(d)
	return out


func export_save_data(for_commit: bool = false) -> Dictionary:
	var medals := _achievement_state.duplicate(true)
	if for_commit:
		# Mastery and attendance save before publishing their events. Project only
		# onto the disk copy so a failed transaction cannot unlock a live medal.
		_reconcile_medals(medals, "")
	return {
		"day_key": current_day_key,
		"weekly": weekly.state.duplicate(true),
		"daily": _active_dailies.duplicate(true),
		"progression": _progression_state.duplicate(true),
		"achievements": medals,
		"featured_achievement_id": featured_achievement_id,
	}


func load_from_save(save_data: Dictionary) -> void:
	if _daily_pool.is_empty():
		load_config()
	featured_achievement_id = ""
	_achievement_state.clear()
	_progression_state.clear()
	_active_dailies.clear()
	current_day_key = ""
	_init_empty_states()
	var state: Variant = save_data.get("state", {})
	var q_raw: Variant = (state as Dictionary).get("quests", {}) if (state is Dictionary) else {}
	weekly.load_state(q_raw.get("weekly", {}) if q_raw is Dictionary else {}, weekly_now())
	if q_raw is Dictionary and not (q_raw as Dictionary).is_empty():
		var qd: Dictionary = q_raw as Dictionary
		current_day_key = str(qd.get("day_key", ""))
		_active_dailies.clear()
		var d_arr: Variant = qd.get("daily", [])
		if d_arr is Array:
			for item: Variant in (d_arr as Array):
				if item is Dictionary:
					_active_dailies.append((item as Dictionary).duplicate(true))
		var p_map: Variant = qd.get("progression", {})
		if p_map is Dictionary:
			for k: Variant in (p_map as Dictionary).keys():
				if _progression_state.has(str(k)) and (p_map as Dictionary)[k] is Dictionary:
					_progression_state[str(k)] = ((p_map as Dictionary)[k] as Dictionary).duplicate(true)
		var a_map: Variant = qd.get("achievements", {})
		if a_map is Dictionary:
			for k: Variant in (a_map as Dictionary).keys():
				if _achievement_state.has(str(k)) and (a_map as Dictionary)[k] is Dictionary:
					var st: Dictionary = _achievement_state[str(k)]
					st.merge(a_map[k], true)
					st.completed = bool(st.completed) or bool(st.claimed)
		var featured := str(qd.get("featured_achievement_id", ""))
		if _achievement_state.get(featured, {}).get("completed", false):
			featured_achievement_id = featured
	ensure_daily_quests()


func _compute_next_progress(def: Dictionary, cur: int, amount: int, payload: Dictionary, target: int) -> int:
	if str(def.get("mode", "increment")) == "absolute":
		var metric: String = str(def.get("metric", ""))
		if not metric.is_empty() and payload.has(metric):
			return mini(target, maxi(cur, int(payload[metric])))
		return cur
	return mini(target, cur + amount)


func _matches_service_filter(def: Dictionary, service_id: String) -> bool:
	var filt: Variant = def.get("filter_service_ids", [])
	if not (filt is Array) or (filt as Array).is_empty():
		return true
	return (filt as Array).has(service_id)


func _find_entry(category: String, quest_id: String) -> Dictionary:
	if category == "daily":
		for dq: Dictionary in _active_dailies:
			if str(dq.get("id", "")) == quest_id:
				return dq
	elif category == "progression":
		for pq: Dictionary in _progression_defs:
			if str(pq.get("id", "")) == quest_id:
				var d: Dictionary = pq.duplicate(true)
				var st: Dictionary = _progression_state.get(quest_id, {})
				d["completed"] = bool(st.get("completed", false))
				d["claimed"] = bool(st.get("claimed", false))
				return d
	elif category == "achievement":
		for ach: Dictionary in _achievement_defs:
			if str(ach.get("id", "")) == quest_id:
				var d: Dictionary = ach.duplicate(true)
				var st: Dictionary = _achievement_state.get(quest_id, {})
				d["completed"] = bool(st.get("completed", false))
				d["claimed"] = bool(st.get("claimed", false))
				return d
	return {}


func _is_building_accessible(building_id: String) -> bool:
	var bm: Node = _get_autoload("BuildingManager")
	if bm == null or not bm.has_method("get_building"):
		return true
	var bd: BuildingData = bm.call("get_building", building_id) as BuildingData
	if bd == null or (bd.state != BuildingData.State.ACTIVE and bd.state != BuildingData.State.UPGRADING):
		return false
	var rp: Node = _get_autoload("ResortProgressionManager")
	if rp != null and rp.has_method("is_zone_unlocked"):
		return bool(rp.call("is_zone_unlocked", bd.zone_id))
	return true


func _get_autoload(name_str: String) -> Node:
	if get_tree() == null:
		return null
	return get_tree().get_root().get_node_or_null(name_str)
