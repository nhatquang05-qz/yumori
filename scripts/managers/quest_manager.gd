extends Node

## Event-Driven Daily Quests, Progression Quests & Achievements Manager (Phase 3.8).
## - Zero per-frame polling: updates strictly via notify_event()
## - Generates 3 daily quests filtered ONLY to currently unlocked buildings/zones
## - Consistent UTC day-key reset (YYYY-MM-DD)
## - Every reward is strictly one-time claimable with unique transaction ID

signal quest_progress_updated(category: String, quest_id: String, progress: int, target: int)
signal quest_completed(category: String, quest_id: String)
signal quest_reward_claimed(category: String, quest_id: String, coins: int, gems: int)
signal daily_quests_refreshed(day_key: String)

const QUESTS_CONFIG_PATH: String = "res://data/quests.json"

var _daily_pool: Array[Dictionary] = []
var _progression_defs: Array[Dictionary] = []
var _achievement_defs: Array[Dictionary] = []

var current_day_key: String = ""
var _active_dailies: Array[Dictionary] = [] # [{def fields..., "progress": int, "completed": bool, "claimed": bool}]
var _progression_state: Dictionary = {}     # id -> {"progress": int, "completed": bool, "claimed": bool}
var _achievement_state: Dictionary = {}     # id -> {"progress": int, "completed": bool, "claimed": bool}


func _ready() -> void:
	load_config()
	ensure_daily_quests()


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
	var ts: int = now_unix if now_unix > 0 else int(Time.get_unix_time_from_system())
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(ts)
	return "%04d-%02d-%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"])]


func ensure_daily_quests(day_key_override: String = "") -> void:
	var today: String = day_key_override if not day_key_override.is_empty() else get_today_day_key()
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
	ensure_daily_quests()
	var amount: int = maxi(1, int(payload.get("amount", 1)))
	var service_id: String = str(payload.get("service_id", ""))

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
		quest_progress_updated.emit("daily", str(dq["id"]), prog, target)
		if prog >= target:
			dq["completed"] = true
			quest_completed.emit("daily", str(dq["id"]))

	# 2. Update Progression Quests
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
			quest_progress_updated.emit("progression", qid, new_prog, target)
			if new_prog >= target:
				st["completed"] = true
				quest_completed.emit("progression", qid)

	# 3. Update Achievements
	for ach: Dictionary in _achievement_defs:
		var aid: String = str(ach.get("id", ""))
		var st: Dictionary = _achievement_state.get(aid, {"progress": 0, "completed": false, "claimed": false})
		if bool(st.get("completed", false)) or str(ach.get("event", "")) != event_name:
			continue
		var target: int = maxi(1, int(ach.get("target", 1)))
		var new_prog: int = _compute_next_progress(ach, int(st["progress"]), amount, payload, target)
		if new_prog != int(st["progress"]):
			st["progress"] = new_prog
			_achievement_state[aid] = st
			quest_progress_updated.emit("achievement", aid, new_prog, target)
			if new_prog >= target:
				st["completed"] = true
				quest_completed.emit("achievement", aid)


func claim_reward(category: String, quest_id: String) -> bool:
	var entry: Dictionary = _find_entry(category, quest_id)
	if entry.is_empty():
		return false
	if not bool(entry.get("completed", false)) or bool(entry.get("claimed", false)):
		return false

	var coins: int = maxi(0, int(entry.get("reward_coins", 0)))
	var gems: int = maxi(0, int(entry.get("reward_gems", 0)))
	var econ: Node = _get_autoload("EconomyManager")
	if econ == null:
		return false

	var tx_prefix: String = "%s:%s:%s" % [category, quest_id, current_day_key if category == "daily" else "once"]
	entry["claimed"] = true
	if category == "progression":
		_progression_state[quest_id]["claimed"] = true
	elif category == "achievement":
		_achievement_state[quest_id]["claimed"] = true

	if coins > 0:
		econ.call("add_currency", "coins", coins, "quest_%s" % quest_id, "qcoins:%s" % tx_prefix)
	if gems > 0:
		econ.call("add_currency", "gems", gems, "quest_%s" % quest_id, "qgems:%s" % tx_prefix)

	var rp: Node = _get_autoload("ResortProgressionManager")
	if rp != null and rp.has_method("grant_event_exp"):
		rp.call("grant_event_exp", "quest_completed", quest_id)

	quest_reward_claimed.emit(category, quest_id, coins, gems)
	return true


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


func export_save_data() -> Dictionary:
	return {
		"day_key": current_day_key,
		"daily": _active_dailies.duplicate(true),
		"progression": _progression_state.duplicate(true),
		"achievements": _achievement_state.duplicate(true),
	}


func load_from_save(save_data: Dictionary) -> void:
	if _daily_pool.is_empty():
		load_config()
	_init_empty_states()
	var state: Variant = save_data.get("state", {})
	var q_raw: Variant = (state as Dictionary).get("quests", {}) if (state is Dictionary) else {}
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
					_achievement_state[str(k)] = ((a_map as Dictionary)[k] as Dictionary).duplicate(true)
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
