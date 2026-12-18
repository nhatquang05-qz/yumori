class_name GameplayBalance
extends RefCounted

## Centralized Data-Driven Idle Tycoon & Progression Formulas (Arbitrary-Scale BigNumber).
## Supports unlimited facility levels (1, 10, 100, 1,000, 10,000+), closed-form O(1) bulk
## upgrades (x1 / x10 / x100 / MAX), periodic Cats & Soup-style milestone multipliers,
## per-facility-type multipliers, staff bonuses, and offline production rates.

const DEFAULT_PATH: String = "res://data/game_balance.json"
const D3_OVERRIDE_PATH: String = "res://data/d3_balance_override.json"
const BALANCE_VERSION_LEGACY: String = "legacy"
const BALANCE_VERSION_D3: String = "D3-v1"

var config: Dictionary = {}
var active_balance_version: String = BALANCE_VERSION_LEGACY


static func load_d3_override_dict(path: String = D3_OVERRIDE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var text: String = f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {}
	return (json.data as Dictionary).duplicate(true)


func apply_balance_version(version: String = BALANCE_VERSION_LEGACY, base_path: String = DEFAULT_PATH) -> bool:
	## Loads base game_balance.json fresh (never mutating shared caches) and overlays D3-v1 when requested.
	var ok: bool = load_from_json(base_path)
	var normalized: String = BALANCE_VERSION_D3 if version == BALANCE_VERSION_D3 else BALANCE_VERSION_LEGACY
	active_balance_version = normalized
	if normalized != BALANCE_VERSION_D3:
		return ok
	var ov: Dictionary = load_d3_override_dict()
	if ov.is_empty():
		return ok
	for sec_key: String in ["staff", "offline"]:
		if ov.has(sec_key) and ov[sec_key] is Dictionary:
			var dst: Dictionary = (config.get(sec_key, {}) as Dictionary).duplicate(true)
			var src: Dictionary = ov[sec_key] as Dictionary
			for k: Variant in src.keys():
				dst[str(k)] = src[k]
			config[sec_key] = dst
	if ov.has("heart_variable_cap"):
		config["heart_variable_cap"] = float(ov["heart_variable_cap"])
	if ov.has("initial_coins"):
		config["initial_coins"] = int(ov["initial_coins"])
	return ok


func get_heart_variable_cap() -> float:
	if active_balance_version == BALANCE_VERSION_D3:
		return float(config.get("heart_variable_cap", 0.5))
	return -1.0


func load_from_json(path: String = DEFAULT_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var text: String = f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return false
	config = (json.data as Dictionary).duplicate(true)
	return true


func get_formulas() -> Dictionary:
	return config.get("formulas", {}) as Dictionary


func get_idle_config() -> Dictionary:
	return config.get("idle_tycoon", {}) as Dictionary


func get_max_building_level() -> int:
	## 0 means unlimited facility levels (Cats & Soup-inspired infinite idle progression).
	return maxi(0, int(get_formulas().get("max_building_level", 0)))


func get_milestone_interval() -> int:
	return maxi(5, int(get_idle_config().get("milestone_interval", 25)))


func get_milestone_multiplier_step() -> float:
	return clampf(float(get_idle_config().get("milestone_multiplier", 2.0)), 1.0, 10.0)


func get_facility_type_multiplier(facility_type: String) -> float:
	var m: Variant = get_idle_config().get("facility_type_multipliers", {})
	if m is Dictionary and (m as Dictionary).has(facility_type):
		return maxf(0.1, float((m as Dictionary)[facility_type]))
	return 1.0


func get_global_income_multiplier() -> float:
	return maxf(0.1, float(get_idle_config().get("global_income_multiplier", 1.0)))


func compute_milestone_bonus_bn(level: int) -> BigNumber:
	# Smooth milestone gains over each block to avoid income cliffs.
	var interval: int = get_milestone_interval()
	var step_mult: float = get_milestone_multiplier_step()
	return BigNumber.from_float(pow(step_mult, float(maxi(0,level-1) % interval)/interval)).mul(BigNumber.pow10_mul(1.0,step_mult,int(maxi(0,level-1)/interval)))


func compute_upgrade_cost_bn(base_cost: float, current_level: int, custom_growth: float = -1.0) -> BigNumber:
	var lvl: int = maxi(1, current_level)
	var growth: float = custom_growth if custom_growth > 1.0 else clampf(float(get_formulas().get("upgrade_cost_growth", 1.085)), 1.02, 2.0)
	return BigNumber.pow10_mul(maxf(1.0, base_cost), growth, lvl - 1)


func compute_bulk_upgrade_cost_bn(base_cost: float, current_level: int, count: int, custom_growth: float = -1.0) -> BigNumber:
	if count <= 0:
		return BigNumber.zero()
	var growth: float = custom_growth if custom_growth > 1.0 else clampf(float(get_formulas().get("upgrade_cost_growth", 1.085)), 1.02, 2.0)
	var first_cost: BigNumber = compute_upgrade_cost_bn(base_cost, current_level, growth)
	return BigNumber.geometric_series_cost(first_cost, growth, count)


func compute_max_affordable_upgrades(base_cost: float, current_level: int, budget: BigNumber, custom_growth: float = -1.0) -> int:
	if budget == null or budget.is_zero():
		return 0
	var growth: float = custom_growth if custom_growth > 1.0 else clampf(float(get_formulas().get("upgrade_cost_growth", 1.085)), 1.02, 2.0)
	var first_cost: BigNumber = compute_upgrade_cost_bn(base_cost, current_level, growth)
	return BigNumber.max_affordable_count(first_cost, growth, budget)


func compute_idle_income_per_sec_bn(
	base_income_per_sec: float,
	level: int,
	facility_type: String = "service",
	staff_revenue_bonus: float = 0.0,
	custom_income_growth: float = -1.0
) -> BigNumber:
	if base_income_per_sec <= 0.0:
		return BigNumber.zero()
	var lvl: int = maxi(1, level)
	var growth: float = custom_income_growth if custom_income_growth > 1.0 else clampf(float(get_formulas().get("revenue_growth", 1.062)), 1.01, 1.5)
	# Soft brake, normalized to 1 at L1. Bounded log growth avoids exponential lockout.
	var steps := lvl - 1
	var brake := pow(1.0 + float(steps)/100.0, 1.35)
	var base_scaled := BigNumber.pow10_mul(base_income_per_sec, growth, steps).div_float(brake)
	var milestone_bn: BigNumber = compute_milestone_bonus_bn(lvl)
	var bonus_mult: float = (1.0 + maxf(0.0, staff_revenue_bonus)) * get_facility_type_multiplier(facility_type) * get_global_income_multiplier()
	return base_scaled.mul(milestone_bn).mul_float(bonus_mult)


func compute_service_revenue_bn(
	base_revenue: float,
	level: int,
	facility_type: String = "service",
	staff_revenue_bonus: float = 0.0,
	custom_income_growth: float = -1.0
) -> BigNumber:
	if base_revenue <= 0.0:
		return BigNumber.zero()
	return compute_idle_income_per_sec_bn(base_revenue, level, facility_type, staff_revenue_bonus, custom_income_growth)


## Backward-compatible integer helpers (clamped safely for legacy callers & small numbers)
func compute_upgrade_cost(base_cost: int, current_level: int) -> int:
	return maxi(1, compute_upgrade_cost_bn(float(base_cost), current_level).to_int_clamped())


func compute_revenue_multiplier(level: int) -> float:
	var lvl: int = maxi(1, level)
	var growth: float = clampf(float(get_formulas().get("revenue_growth", 1.062)), 1.01, 1.5)
	var bn := compute_idle_income_per_sec_bn(1.0,lvl,"service",0.0,growth)
	return bn.to_float_clamped()


func compute_service_revenue(base_revenue: int, level: int, staff_revenue_bonus: float = 0.0) -> int:
	if base_revenue <= 0:
		return 0
	return maxi(1, compute_service_revenue_bn(float(base_revenue), level, "service", staff_revenue_bonus).to_int_clamped())


func compute_service_duration(base_duration: float, level: int, _staff_speed_bonus: float = 0.0) -> float:
	var f: Dictionary = get_formulas()
	var red_per_lvl: float = clampf(float(f.get("duration_reduction_per_level", 0.012)), 0.0, 0.05)
	var min_dur: float = maxf(0.8, float(f.get("min_service_duration_sec", 1.8)))
	var lvl_factor: float = maxf(0.50, 1.0 - red_per_lvl * float(mini(maxi(0, level - 1), 40)))
	# Staff upgrades do NOT alter service duration; keep building-level progression only.
	return maxf(min_dur, base_duration * lvl_factor)


func compute_resort_exp_required(level: int) -> int:
	var rp: Dictionary = config.get("resort_progression", {}) as Dictionary
	var base_exp: float = float(maxi(20, int(rp.get("base_exp_required", 100))))
	var growth: float = clampf(float(rp.get("exp_growth_factor", 1.22)), 1.05, 2.0)
	return clampi(int(round(base_exp * pow(growth, float(mini(maxi(0, level - 1), 60))))), 20, 100000000)


func compute_staff_exp_required(level: int) -> int:
	var st: Dictionary = config.get("staff", {}) as Dictionary
	var base_exp: float = float(maxi(10, int(st.get("base_exp_required", 40))))
	var growth: float = clampf(float(st.get("exp_growth_factor", 1.25)), 1.05, 2.0)
	return clampi(int(round(base_exp * pow(growth, float(mini(maxi(0, level - 1), 50))))), 10, 50000000)


func compute_staff_upgrade_cost(level: int) -> int:
	var st: Dictionary = config.get("staff", {}) as Dictionary
	var base_cost: float = float(maxi(10, int(st.get("upgrade_base_cost", 80))))
	var growth: float = clampf(float(st.get("upgrade_cost_growth", 1.25)), 1.05, 2.0)
	return clampi(int(round(base_cost * pow(growth, float(mini(maxi(0, level - 1), 50))))), 10, 100000000)


func get_artwork_milestone_level(level: int) -> int:
	var milestones: Array = get_formulas().get("artwork_milestones", [1, 5, 10, 15, 20])
	var chosen: int = 1
	for m: Variant in milestones:
		var mi: int = int(m)
		if level >= mi:
			chosen = mi
	return chosen


func simulate_economy_horizons(buildings_list: Array[Dictionary], initial_coins: int = 500) -> Dictionary:
	## Deterministic arbitrary-scale idle tycoon simulator across 5m, 15m, 30m, 1h, 8h, 24h, and 7d.
	var horizons_minutes: Array[Dictionary] = [
		{"label": "5m", "minutes": 5},
		{"label": "15m", "minutes": 15},
		{"label": "30m", "minutes": 30},
		{"label": "1h", "minutes": 60},
		{"label": "8h", "minutes": 480},
		{"label": "24h", "minutes": 1440},
		{"label": "7d", "minutes": 10080},
	]
	var off_cfg: Dictionary = config.get("offline", {}) as Dictionary
	var off_eff: float = clampf(float(off_cfg.get("offline_efficiency", 0.60)), 0.1, 1.0)

	var sim_bld: Array[Dictionary] = []
	for b: Dictionary in buildings_list:
		sim_bld.append({
			"id": str(b.get("building_id", "")),
			"type": str(b.get("facility_type", b.get("building_type", "service"))),
			"active": str(b.get("initial_state", "LOCKED")) == "ACTIVE",
			"level": 1,
			"base_ips": float(b.get("base_income_per_sec", float(b.get("base_revenue", 0)) * 0.25)),
			"base_cost": float(b.get("upgrade_base_cost", 100)),
			"build_cost": BigNumber.from_variant(b.get("construction_cost", 200)),
			"inc_g": float(b.get("income_growth", -1.0)),
			"cost_g": float(b.get("cost_growth", -1.0)),
		})

	var coins: BigNumber = BigNumber.from_int(initial_coins)
	var total_earned: BigNumber = BigNumber.zero()
	var upgrades_bought: int = 0
	var buildings_unlocked: int = 0
	for sb: Dictionary in sim_bld:
		if bool(sb["active"]):
			buildings_unlocked += 1

	var snapshots: Dictionary = {}
	var prev_min: int = 0

	for h: Dictionary in horizons_minutes:
		var target_min: int = int(h["minutes"])
		var delta_min: int = target_min - prev_min
		prev_min = target_min

		var eff_minutes: float = float(delta_min)
		if target_min > 60:
			eff_minutes = float(delta_min) * (0.15 + 0.45 * off_eff)

		var steps: int = maxi(1, int(ceil(eff_minutes / 5.0)))
		var step_sec: float = (eff_minutes * 60.0) / float(steps)

		for _s: int in range(steps):
			var ips: BigNumber = BigNumber.zero()
			for sb: Dictionary in sim_bld:
				if not bool(sb["active"]) or float(sb["base_ips"]) <= 0.0:
					continue
				ips = ips.add(compute_idle_income_per_sec_bn(float(sb["base_ips"]), int(sb["level"]), str(sb["type"]), 0.0, float(sb["inc_g"])))
			var gained: BigNumber = ips.mul_float(step_sec)
			coins = coins.add(gained)
			total_earned = total_earned.add(gained)

			# Unlock next affordable facility instance
			for sb: Dictionary in sim_bld:
				var bc: BigNumber = sb["build_cost"] as BigNumber
				if not bool(sb["active"]) and bc.is_positive() and coins.gte(bc):
					coins = coins.sub_clamped_zero(bc)
					sb["active"] = true
					buildings_unlocked += 1
					break

			# Buy affordable bulk upgrades on cheapest active facility
			var best_idx: int = -1
			var best_cost: BigNumber = null
			for i: int in range(sim_bld.size()):
				var sb: Dictionary = sim_bld[i]
				if bool(sb["active"]) and float(sb["base_ips"]) > 0.0:
					var c: BigNumber = compute_upgrade_cost_bn(float(sb["base_cost"]), int(sb["level"]), float(sb["cost_g"]))
					if best_cost == null or c.lt(best_cost):
						best_cost = c
						best_idx = i
			if best_idx >= 0 and best_cost != null and coins.gte(best_cost):
				var sb_best: Dictionary = sim_bld[best_idx]
				var buy_n: int = compute_max_affordable_upgrades(float(sb_best["base_cost"]), int(sb_best["level"]), coins, float(sb_best["cost_g"]))
				buy_n = mini(buy_n, 25)
				if buy_n > 0:
					var bulk_c: BigNumber = compute_bulk_upgrade_cost_bn(float(sb_best["base_cost"]), int(sb_best["level"]), buy_n, float(sb_best["cost_g"]))
					coins = coins.sub_clamped_zero(bulk_c)
					sb_best["level"] = int(sb_best["level"]) + buy_n
					upgrades_bought += buy_n

		var final_ips: BigNumber = BigNumber.zero()
		var total_lvl: int = 0
		for sb: Dictionary in sim_bld:
			if bool(sb["active"]):
				total_lvl += int(sb["level"])
				if float(sb["base_ips"]) > 0.0:
					final_ips = final_ips.add(compute_idle_income_per_sec_bn(float(sb["base_ips"]), int(sb["level"]), str(sb["type"]), 0.0, float(sb["inc_g"])))

		snapshots[str(h["label"])] = {
			"coins_on_hand": coins.to_int_clamped(),
			"coins_on_hand_str": coins.format(),
			"total_earned": total_earned.to_int_clamped(),
			"total_earned_str": total_earned.format(),
			"total_earned_bn": total_earned.clone(),
			"income_per_sec_str": final_ips.format_rate(),
			"coins_per_minute": final_ips.mul_float(60.0).to_float_clamped(),
			"upgrades_bought": upgrades_bought,
			"buildings_active": buildings_unlocked,
			"total_building_levels": total_lvl,
		}

	return snapshots
