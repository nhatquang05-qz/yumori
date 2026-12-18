extends Node

## Cozy Staff Management System (Phase 3.9).
## Uses ONLY existing resort staff (Bear, Cat, Shiba, Rabbit, Panda, Tanuki, Otter) with zero new artwork.
## Cozy rules: NO salaries, NO fatigue/hunger, NO firing, NO gacha.
## Staff gain EXP from completed services and can be upgraded to boost efficiency & service speed within caps.

signal staff_exp_changed(staff_id: String, current_exp: int, required_exp: int)
signal staff_leveled_up(staff_id: String, new_level: int)
signal staff_unlocked(staff_id: String)

const STAFF_CONFIG_PATH: String = "res://data/staff.json"

var balance: GameplayBalance = GameplayBalance.new()
var active_balance_version: String = GameplayBalance.BALANCE_VERSION_LEGACY
var _staff: Dictionary = {}            # staff_id -> Dictionary
var _by_service_point: Dictionary = {} # service_point_id -> staff_id


func _ready() -> void:
	balance.apply_balance_version(active_balance_version)
	load_database()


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
	return d


func get_all_staff() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sid: String in _staff.keys():
		out.append(get_staff(sid))
	return out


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


func _get_autoload(name_str: String) -> Node:
	if get_tree() == null:
		return null
	return get_tree().get_root().get_node_or_null(name_str)
