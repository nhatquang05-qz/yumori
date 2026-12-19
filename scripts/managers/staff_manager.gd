extends Node

## Cozy Staff Management System (Phase 3.9).
## Uses ONLY existing resort staff (Bear, Cat, Shiba, Rabbit, Panda, Tanuki, Otter) with zero new artwork.
## Cozy rules: NO salaries, NO fatigue/hunger, NO firing, NO gacha.
## Staff gain EXP from completed services and can be upgraded to boost efficiency & service speed within caps.

signal staff_exp_changed(staff_id: String, current_exp: int, required_exp: int)
signal staff_leveled_up(staff_id: String, new_level: int)
signal staff_unlocked(staff_id: String)
signal staff_mastery_changed(staff_id: String, new_rank: int, total_bonus_pct: float)

const STAFF_CONFIG_PATH: String = "res://data/staff.json"
const MASTERY_CONFIG_PATH: String = "res://data/staff_mastery.json"
const MAX_MASTERY_RANK_HARD_CAP: int = 6

var balance: GameplayBalance = GameplayBalance.new()
var active_balance_version: String = GameplayBalance.BALANCE_VERSION_LEGACY
var _staff: Dictionary = {}            # staff_id -> Dictionary
var _by_service_point: Dictionary = {} # service_point_id -> staff_id

# D5.5.2 Staff Mastery config & state
var _mastery_config_valid: bool = false
var _mastery_required_level: int = 20
var _mastery_roles_by_id: Dictionary = {}      # staff_id -> role dict
var _mastery_ranks_list: Array[Dictionary] = [] # sorted rank 1..N
var _mastery_ranks_by_num: Dictionary = {}     # rank (int) -> rank dict
var _mastery_paths: Dictionary = {}            # icon_id -> res:// path
var _mastery_scope_building_to_staff: Dictionary = {} # building_id -> staff_id (explicit array scopes e.g. otter)
var _mastery_tx_in_flight: bool = false
var force_save_failure_for_test: bool = false


func _ready() -> void:
	balance.apply_balance_version(active_balance_version)
	load_database()
	load_mastery_config()


func apply_balance_version(version: String) -> void:
	var norm: String = GameplayBalance.BALANCE_VERSION_D3 if version == GameplayBalance.BALANCE_VERSION_D3 else GameplayBalance.BALANCE_VERSION_LEGACY
	active_balance_version = norm
	balance.apply_balance_version(norm)


func load_database(path: String = STAFF_CONFIG_PATH) -> bool:
	_staff.clear()
	_by_service_point.clear()
	if not FileAccess.file_exists(path):
		push_warning("StaffManager: Missing %s" % path)
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var json := JSON.new()
	var err: Error = json.parse(f.get_as_text())
	f.close()
	if err != OK or not (json.data is Dictionary):
		return false
	var list: Variant = (json.data as Dictionary).get("staff", [])
	if list is Array:
		for item: Variant in (list as Array):
			if item is Dictionary:
				var d: Dictionary = (item as Dictionary).duplicate(true)
				var sid: String = str(d.get("staff_id", ""))
				if sid.is_empty():
					continue
				d["level"] = 1
				d["exp"] = 0
				d["unlocked"] = bool(d.get("default_unlocked", true))
				d["mastery_rank"] = 0
				_staff[sid] = d
				var sp_id: String = str(d.get("service_point_id", ""))
				if not sp_id.is_empty():
					_by_service_point[sp_id] = sid
	return true


func reset_to_defaults() -> void:
	for sid: String in _staff.keys():
		var d: Dictionary = _staff[sid] as Dictionary
		d["level"] = 1
		d["exp"] = 0
		d["unlocked"] = bool(d.get("default_unlocked", true))
		d["mastery_rank"] = 0
	_mastery_tx_in_flight = false


func load_mastery_config(path: String = MASTERY_CONFIG_PATH) -> bool:
	## Loads staff_mastery.json safely. On missing/corrupt config, locks mastery promotions
	## WITHOUT overwriting any existing staff mastery_rank loaded from save.
	_mastery_config_valid = false
	_mastery_roles_by_id.clear()
	_mastery_ranks_list.clear()
	_mastery_ranks_by_num.clear()
	_mastery_paths.clear()
	_mastery_scope_building_to_staff.clear()

	if not FileAccess.file_exists(path):
		push_warning("StaffManager: Missing mastery config %s" % path)
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var json := JSON.new()
	var err: Error = json.parse(f.get_as_text())
	f.close()
	if err != OK or not (json.data is Dictionary):
		push_warning("StaffManager: Invalid JSON in %s" % path)
		return false

	var root_d: Dictionary = json.data as Dictionary
	var req_lvl: int = int(root_d.get("required_level", 20))
	var roles_v: Variant = root_d.get("roles", [])
	var ranks_v: Variant = root_d.get("ranks", [])
	var paths_v: Variant = root_d.get("paths", {})
	if req_lvl < 1 or not (roles_v is Array) or not (ranks_v is Array) or (ranks_v as Array).is_empty():
		return false

	_mastery_required_level = req_lvl
	if paths_v is Dictionary:
		for pk: Variant in (paths_v as Dictionary).keys():
			_mastery_paths[str(pk)] = str((paths_v as Dictionary)[pk])

	for r_item: Variant in (roles_v as Array):
		if not (r_item is Dictionary):
			continue
		var rd: Dictionary = (r_item as Dictionary).duplicate(true)
		var sid: String = str(rd.get("staff_id", ""))
		if sid.is_empty():
			continue
		_mastery_roles_by_id[sid] = rd
		var sc: Variant = rd.get("scope", "")
		if sc is Array:
			for bid_v: Variant in (sc as Array):
				var bid_s: String = str(bid_v)
				if not bid_s.is_empty():
					_mastery_scope_building_to_staff[bid_s] = sid

	for rk_item: Variant in (ranks_v as Array):
		if not (rk_item is Dictionary):
			continue
		var rkd: Dictionary = (rk_item as Dictionary).duplicate(true)
		var rnum: int = int(rkd.get("rank", 0))
		var cost: int = int(rkd.get("cost_hearts", 0))
		var bpct: float = float(rkd.get("total_service_bonus_pct", 0.0))
		if rnum < 1 or rnum > MAX_MASTERY_RANK_HARD_CAP or cost <= 0 or bpct < 0.0:
			continue
		_mastery_ranks_by_num[rnum] = rkd
		_mastery_ranks_list.append(rkd)

	_mastery_ranks_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["rank"]) < int(b["rank"]))
	if _mastery_ranks_list.is_empty() or _mastery_roles_by_id.is_empty():
		return false
	# Ensure contiguous 1..N ranks
	for i: int in range(_mastery_ranks_list.size()):
		if int(_mastery_ranks_list[i]["rank"]) != i + 1:
			return false
	_mastery_config_valid = true
	return true


func is_mastery_config_valid() -> bool:
	return _mastery_config_valid


func get_mastery_required_level() -> int:
	return _mastery_required_level


func get_max_mastery_rank() -> int:
	if _mastery_config_valid and not _mastery_ranks_list.is_empty():
		return int(_mastery_ranks_list[_mastery_ranks_list.size() - 1]["rank"])
	return MAX_MASTERY_RANK_HARD_CAP


func get_mastery_ranks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in _mastery_ranks_list:
		out.append(r.duplicate(true))
	return out


func get_mastery_asset_path(icon_id: String) -> String:
	return str(_mastery_paths.get(icon_id, ""))


func get_mastery_rank(staff_id: String) -> int:
	if not _staff.has(staff_id):
		return 0
	return clampi(int((_staff[staff_id] as Dictionary).get("mastery_rank", 0)), 0, MAX_MASTERY_RANK_HARD_CAP)


func get_mastery_bonus_pct_for_rank(rank: int) -> float:
	if not _mastery_config_valid or rank <= 0:
		return 0.0
	if _mastery_ranks_by_num.has(rank):
		return maxf(0.0, float((_mastery_ranks_by_num[rank] as Dictionary).get("total_service_bonus_pct", 0.0)))
	return 0.0


func get_staff_mastery_bonus_pct(staff_id: String) -> float:
	if not _mastery_config_valid or not _staff.has(staff_id):
		return 0.0
	var d: Dictionary = _staff[staff_id] as Dictionary
	if not bool(d.get("unlocked", false)):
		return 0.0
	if int(d.get("level", 1)) < _mastery_required_level:
		return 0.0
	return get_mastery_bonus_pct_for_rank(get_mastery_rank(staff_id))


func get_mastery_scope_building_ids(staff_id: String) -> Array[String]:
	var out: Array[String] = []
	var role: Dictionary = _mastery_roles_by_id.get(staff_id, {}) as Dictionary
	if role.is_empty():
		return out
	var sc: Variant = role.get("scope", "")
	if sc is Array:
		for bv: Variant in (sc as Array):
			out.append(str(bv))
	elif str(sc) == "building.staff_id":
		var bm: Node = _get_autoload("BuildingManager")
		if bm != null and bm.has_method("get_all_buildings"):
			for bd: BuildingData in bm.call("get_all_buildings"):
				if bd.staff_id == staff_id:
					out.append(bd.building_id)
	return out


func get_mastery_scope_labels(staff_id: String) -> Array[String]:
	var out: Array[String] = []
	var bm: Node = _get_autoload("BuildingManager")
	for bid: String in get_mastery_scope_building_ids(staff_id):
		var bd: BuildingData = bm.call("get_building", bid) as BuildingData if (bm != null and bm.has_method("get_building")) else null
		if bd != null:
			out.append(bd.display_name)
		else:
			out.append(bid)
	return out


func get_service_mastery_bonus_pct(service_point_id: String) -> float:
	## Returns total service-coin mastery bonus % (0.0..12.0) for a single paid service completion.
	## Strictly at most one staff specialty per service payment; inactive or scenic buildings return 0.0.
	if not _mastery_config_valid or service_point_id.is_empty():
		return 0.0
	var bm: Node = _get_autoload("BuildingManager")
	if bm == null or not bm.has_method("get_building_by_service_id"):
		return 0.0
	var bd: BuildingData = bm.call("get_building_by_service_id", service_point_id) as BuildingData
	if bd == null or not bd.is_unlocked_and_active():
		return 0.0
	if bd.base_revenue <= 0 and bd.building_id == "watermill":
		return 0.0

	var matched_staff_id: String = ""
	if not bd.staff_id.is_empty():
		var role_d: Dictionary = _mastery_roles_by_id.get(bd.staff_id, {}) as Dictionary
		if not role_d.is_empty() and str(role_d.get("scope", "")) == "building.staff_id":
			matched_staff_id = bd.staff_id
	else:
		# Explicit scope mapping for buildings without a direct staff_id (e.g. Otter -> main_onsen / private_bath)
		matched_staff_id = str(_mastery_scope_building_to_staff.get(bd.building_id, ""))

	if matched_staff_id.is_empty():
		return 0.0
	return get_staff_mastery_bonus_pct(matched_staff_id)


func get_mastery_collection_progress() -> Dictionary:
	var earned: int = 0
	var max_r: int = get_max_mastery_rank()
	for sid: String in _staff.keys():
		earned += clampi(get_mastery_rank(sid), 0, max_r)
	return {
		"earned": earned,
		"total": _staff.size() * max_r,
	}


func get_mastery_quote(staff_id: String) -> Dictionary:
	var cur_rank: int = get_mastery_rank(staff_id)
	var max_rank: int = get_max_mastery_rank()
	var role: Dictionary = _mastery_roles_by_id.get(staff_id, {}) as Dictionary
	var cur_rank_def: Dictionary = _mastery_ranks_by_num.get(cur_rank, {}) as Dictionary
	var next_rank: int = cur_rank + 1 if cur_rank < max_rank else max_rank
	var next_rank_def: Dictionary = _mastery_ranks_by_num.get(next_rank, {}) as Dictionary if cur_rank < max_rank else {}
	var econ: Node = _get_autoload("EconomyManager")
	var hearts_bn: BigNumber = econ.call("get_balance_bn", "hearts") as BigNumber if (econ != null and econ.has_method("get_balance_bn")) else BigNumber.zero()

	var out: Dictionary = {
		"valid": false,
		"can_promote": false,
		"reason": "",
		"staff_id": staff_id,
		"config_valid": _mastery_config_valid,
		"role_label": str(role.get("label", "")),
		"role_icon": str(role.get("icon", "")),
		"required_level": _mastery_required_level,
		"current_level": 1,
		"unlocked": false,
		"mastery_unlocked": false,
		"current_rank": cur_rank,
		"max_rank": max_rank,
		"is_max_rank": cur_rank >= max_rank,
		"current_rank_label": str(cur_rank_def.get("label", "Chưa đào tạo")) if cur_rank > 0 else "Chưa đào tạo",
		"current_rank_icon": str(cur_rank_def.get("icon", "")) if cur_rank > 0 else "",
		"current_bonus_pct": get_mastery_bonus_pct_for_rank(cur_rank),
		"next_rank": next_rank if cur_rank < max_rank else 0,
		"next_rank_label": str(next_rank_def.get("label", "")),
		"next_rank_icon": str(next_rank_def.get("icon", "")),
		"next_bonus_pct": float(next_rank_def.get("total_service_bonus_pct", get_mastery_bonus_pct_for_rank(cur_rank))),
		"cost_hearts": int(next_rank_def.get("cost_hearts", 0)),
		"hearts_balance_bn": hearts_bn,
		"hearts_balance_str": hearts_bn.format(),
		"shortfall_hearts": 0,
		"scope_labels": get_mastery_scope_labels(staff_id),
	}
	if not _staff.has(staff_id):
		out["reason"] = "Nhân viên không tồn tại"
		return out
	var d: Dictionary = _staff[staff_id] as Dictionary
	var lvl: int = int(d.get("level", 1))
	var unl: bool = bool(d.get("unlocked", false))
	out["current_level"] = lvl
	out["unlocked"] = unl
	out["mastery_unlocked"] = unl and lvl >= _mastery_required_level
	out["valid"] = true

	if not _mastery_config_valid:
		out["reason"] = "Dữ liệu tay nghề chưa sẵn sàng"
		return out
	if not unl:
		out["reason"] = "Nhân viên chưa mở khóa"
		return out
	if lvl < _mastery_required_level:
		out["reason"] = "Mở tay nghề ở cấp %d" % _mastery_required_level
		return out
	if cur_rank >= max_rank:
		out["reason"] = "Đã đạt %s" % str(cur_rank_def.get("label", "tối đa"))
		return out

	var cost_h: int = int(next_rank_def.get("cost_hearts", 0))
	var cost_bn: BigNumber = BigNumber.from_int(cost_h)
	var can_aff: bool = econ != null and econ.has_method("can_afford_bn") and bool(econ.call("can_afford_bn", "hearts", cost_bn))
	if not can_aff:
		var short_bn: BigNumber = cost_bn.sub_clamped_zero(hearts_bn)
		out["shortfall_hearts"] = short_bn.to_int_clamped()
		out["reason"] = "Còn thiếu %s tim" % short_bn.format()
		return out

	out["can_promote"] = true
	return out


func promote_mastery(staff_id: String, expected_rank: int) -> Dictionary:
	## Atomically promotes a single Lv20 unlocked staff by +1 mastery rank using Hearts.
	## Guards: re-entry lock, config validity, expected_rank match (blocks stale/double-tap),
	## exact Heart deduction via EconomyManager.spend_currency_bn with unique tx_id.
	if _mastery_tx_in_flight:
		return {"ok": false, "reason": "Đang xử lý giao dịch"}
	_mastery_tx_in_flight = true

	var q: Dictionary = get_mastery_quote(staff_id)
	if not bool(q.get("valid", false)) or not bool(q.get("config_valid", false)):
		_mastery_tx_in_flight = false
		return {"ok": false, "reason": str(q.get("reason", "Không thể đào tạo"))}
	var cur_rank: int = int(q.get("current_rank", 0))
	if cur_rank != expected_rank:
		_mastery_tx_in_flight = false
		return {"ok": false, "stale": true, "reason": "Trạng thái bậc đã thay đổi"}
	if not bool(q.get("can_promote", false)):
		_mastery_tx_in_flight = false
		return {"ok": false, "reason": str(q.get("reason", "Chưa đủ điều kiện"))}

	var next_rank: int = int(q.get("next_rank", cur_rank + 1))
	var cost_h: int = int(q.get("cost_hearts", 0))
	var econ: Node = _get_autoload("EconomyManager")
	var gm: Node = _get_autoload("GameManager")
	if econ == null or not econ.has_method("spend_currency_bn_silent") or cost_h <= 0:
		_mastery_tx_in_flight = false
		return {"ok": false, "save_failed": false, "reason": "Lỗi hệ thống giao dịch"}
	if gm == null or not bool(gm.get("is_initialized")) or not gm.has_method("save_current_state"):
		_mastery_tx_in_flight = false
		return {"ok": false, "save_failed": true, "reason": "Hệ thống lưu chưa sẵn sàng"}

	var econ_snap: Dictionary = econ.call("capture_transaction_snapshot") as Dictionary
	var d: Dictionary = _staff[staff_id] as Dictionary
	var old_rank: int = int(d.get("mastery_rank", 0))
	var cost_bn: BigNumber = BigNumber.from_int(cost_h)
	var reason_str: String = "mastery_%s_r%d" % [staff_id, next_rank]
	var tx_id: String = "staff_mastery:%s:R%d->R%d" % [staff_id, cur_rank, next_rank]

	var paid: bool = bool(econ.call("spend_currency_bn_silent", "hearts", cost_bn, reason_str, tx_id))
	if not paid:
		_mastery_tx_in_flight = false
		return {"ok": false, "save_failed": false, "reason": "Không đủ tim hoặc giao dịch đã thực hiện"}

	d["mastery_rank"] = next_rank
	var new_bonus: float = get_mastery_bonus_pct_for_rank(next_rank)

	# Persist atomically via GameManager.save_current_state() -> bool; full rollback on failure!
	var save_ok: bool = false
	if not force_save_failure_for_test:
		save_ok = bool(gm.call("save_current_state"))

	if not save_ok:
		d["mastery_rank"] = old_rank
		econ.call("restore_transaction_snapshot", econ_snap)
		_mastery_tx_in_flight = false
		return {"ok": false, "save_failed": true, "reason": "Không thể lưu tiến độ thăng bậc, vui lòng thử lại."}

	econ.call("mark_clean_after_save")
	econ.call("emit_currency_committed", "hearts", cost_bn.negated(), reason_str)
	_mastery_tx_in_flight = false
	staff_mastery_changed.emit(staff_id, next_rank, new_bonus)
	return {
		"ok": true,
		"save_failed": false,
		"staff_id": staff_id,
		"old_rank": cur_rank,
		"new_rank": next_rank,
		"new_rank_label": str(q.get("next_rank_label", "")),
		"new_rank_icon": str(q.get("next_rank_icon", "")),
		"cost_hearts": cost_h,
		"total_bonus_pct": new_bonus,
	}


func get_max_staff_level() -> int:
	var cfg: Dictionary = balance.config.get("staff", {}) as Dictionary
	return clampi(int(cfg.get("max_staff_level", 20)), 1, 50)


func get_staff(staff_id: String) -> Dictionary:
	if not _staff.has(staff_id):
		return {}
	var d: Dictionary = (_staff[staff_id] as Dictionary).duplicate(true)
	var lvl: int = int(d.get("level", 1))
	d["exp_required"] = balance.compute_staff_exp_required(lvl) if lvl < get_max_staff_level() else 0
	d["upgrade_cost"] = balance.compute_staff_upgrade_cost(lvl) if lvl < get_max_staff_level() else 0
	var progress := float(d.get("exp",0))/maxf(1.0,float(d["exp_required"]))
	d["service_score"] = clampf((lvl-1.0+0.95*progress)/maxf(1.0,get_max_staff_level()-1.0),0,1)
	d["revenue_bonus"] = get_revenue_bonus(staff_id)
	d["speed_bonus"] = get_speed_bonus(staff_id)
	var m_rank: int = get_mastery_rank(staff_id)
	var m_role: Dictionary = _mastery_roles_by_id.get(staff_id, {}) as Dictionary
	var m_rk_def: Dictionary = _mastery_ranks_by_num.get(m_rank, {}) as Dictionary
	d["mastery_rank"] = m_rank
	d["mastery_max_rank"] = get_max_mastery_rank()
	d["mastery_required_level"] = _mastery_required_level
	d["mastery_unlocked"] = bool(d.get("unlocked", false)) and lvl >= _mastery_required_level
	d["mastery_config_valid"] = _mastery_config_valid
	d["mastery_role_label"] = str(m_role.get("label", ""))
	d["mastery_role_icon"] = str(m_role.get("icon", ""))
	d["mastery_rank_label"] = str(m_rk_def.get("label", "Chưa đào tạo")) if m_rank > 0 else "Chưa đào tạo"
	d["mastery_rank_icon"] = str(m_rk_def.get("icon", "")) if m_rank > 0 else ""
	d["mastery_bonus_pct"] = get_staff_mastery_bonus_pct(staff_id)
	return d


func get_all_staff() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sid: String in _staff.keys():
		out.append(get_staff(sid))
	return out


func count_staff_at_level(min_level: int) -> int:
	var count := 0
	for member: Dictionary in _staff.values():
		if member.get("unlocked", false) and int(member.get("level", 1)) >= min_level:
			count += 1
	return count


func get_revenue_bonus(staff_id: String) -> float:
	if not _staff.has(staff_id):
		return 0.0
	var d: Dictionary = _staff[staff_id] as Dictionary
	if not bool(d.get("unlocked", false)):
		return 0.0
	var cfg: Dictionary = balance.config.get("staff", {}) as Dictionary
	var per_lvl: float = float(cfg.get("revenue_bonus_per_level", 0.02))
	var max_b: float = float(cfg.get("max_revenue_bonus", 0.40))
	return minf(max_b, float(maxi(0, int(d.get("level", 1)) - 1)) * per_lvl)


func get_speed_bonus(_staff_id: String) -> float:
	## Staff upgrades no longer alter walking/animation/service speed (cozy pace preserved across all levels).
	return 0.0


func record_service_completed(service_point_id: String) -> void:
	var sid := str(_by_service_point.get(service_point_id,""))
	if sid.is_empty():
		var bm := _get_autoload("BuildingManager")
		if bm == null:
			return
		var building := bm.call("get_building_by_service_id",service_point_id) as BuildingData
		if building == null or building.staff_id.is_empty():
			return
		sid = building.staff_id
	var cfg: Dictionary = balance.config.get("staff", {}) as Dictionary
	var gain: int = maxi(1, int(cfg.get("exp_per_service", 10)))
	add_staff_exp(sid, gain)


func add_staff_exp(staff_id: String, amount: int) -> void:
	if amount <= 0 or not _staff.has(staff_id):
		return
	var d: Dictionary = _staff[staff_id] as Dictionary
	if not bool(d.get("unlocked", false)):
		return
	var max_lvl: int = get_max_staff_level()
	var lvl: int = int(d.get("level", 1))
	if lvl >= max_lvl:
		return
	var exp_val: int = int(d.get("exp", 0)) + amount
	var req: int = balance.compute_staff_exp_required(lvl)
	# Experience now contributes to satisfaction. Promotions spend hearts.
	exp_val = mini(exp_val, req)
	d["exp"] = exp_val
	staff_exp_changed.emit(staff_id, exp_val, req if lvl < max_lvl else 0)


func can_upgrade_staff(staff_id: String) -> bool:
	if not _staff.has(staff_id):
		return false
	var d: Dictionary = _staff[staff_id] as Dictionary
	var lvl: int = int(d.get("level", 1))
	if not bool(d.get("unlocked", false)) or lvl >= get_max_staff_level():
		return false
	var cost: int = balance.compute_staff_upgrade_cost(lvl)
	var econ: Node = _get_autoload("EconomyManager")
	if econ == null:
		return false
	if econ.has_method("can_afford_bn"):
		return bool(econ.call("can_afford_bn", "hearts", BigNumber.from_int(cost)))
	return bool(econ.call("can_afford", "hearts", cost))


func upgrade_staff(staff_id: String) -> bool:
	if not can_upgrade_staff(staff_id):
		return false
	var d: Dictionary = _staff[staff_id] as Dictionary
	var lvl: int = int(d.get("level", 1))
	var cost: int = balance.compute_staff_upgrade_cost(lvl)
	var econ: Node = _get_autoload("EconomyManager")
	var tx_id: String = "staff_upgrade:%s:L%d->L%d" % [staff_id, lvl, lvl + 1]
	var paid: bool = false
	if econ.has_method("spend_currency_bn"):
		paid = bool(econ.call("spend_currency_bn", "hearts", BigNumber.from_int(cost), "upgrade_%s" % staff_id, tx_id))
	else:
		paid = bool(econ.call("spend_currency", "hearts", cost, "upgrade_%s" % staff_id, tx_id))
	if not paid:
		return false
	d["level"] = lvl + 1
	d["exp"] = 0
	staff_leveled_up.emit(staff_id, lvl + 1)
	return true


func export_save_data() -> Dictionary:
	var out: Dictionary = {}
	for sid: String in _staff.keys():
		var d: Dictionary = _staff[sid] as Dictionary
		out[sid] = {
			"level": int(d.get("level", 1)),
			"exp": int(d.get("exp", 0)),
			"unlocked": bool(d.get("unlocked", true)),
			"mastery_rank": clampi(int(d.get("mastery_rank", 0)), 0, MAX_MASTERY_RANK_HARD_CAP),
		}
	return out


func load_from_save(save_data: Dictionary) -> void:
	if _staff.is_empty():
		load_database()
	reset_to_defaults()
	var state: Variant = save_data.get("state", {})
	var st_raw: Variant = (state as Dictionary).get("staff", {}) if (state is Dictionary) else {}
	if st_raw is Dictionary:
		for sid: Variant in (st_raw as Dictionary).keys():
			var key: String = str(sid)
			if _staff.has(key) and (st_raw as Dictionary)[sid] is Dictionary:
				var src: Dictionary = (st_raw as Dictionary)[sid] as Dictionary
				var dst: Dictionary = _staff[key] as Dictionary
				dst["level"] = clampi(int(src.get("level", 1)), 1, get_max_staff_level())
				dst["exp"] = maxi(0, int(src.get("exp", 0)))
				dst["unlocked"] = bool(src.get("unlocked", true))
				dst["mastery_rank"] = clampi(int(src.get("mastery_rank", 0)), 0, MAX_MASTERY_RANK_HARD_CAP)


func _get_autoload(name_str: String) -> Node:
	if get_tree() == null:
		return null
	return get_tree().get_root().get_node_or_null(name_str)
