class_name GameplayBalance
extends RefCounted

## Centralized Gameplay Balancing Formulas & Multi-Horizon Economy Simulator (Phase 3.10).
## Loads parameters from res://data/game_balance.json with strict upper/lower safety bounds:
## - Upgrade cost = Base cost * growth^(Level - 1)
## - Revenue = Base revenue * growth^(Level - 1) (capped by max_revenue_multiplier)
## - Service duration decreases gently with level and staff speed, strictly floored by min_service_duration_sec (> 0)

const DEFAULT_PATH: String = "res://data/game_balance.json"

var config: Dictionary = {}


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


func get_max_building_level() -> int:
	return clampi(int(get_formulas().get("max_building_level", 20)), 1, 100)


func compute_upgrade_cost(base_cost: int, current_level: int) -> int:
	var lvl: int = maxi(1, current_level)
	var growth: float = clampf(float(get_formulas().get("upgrade_cost_growth", 1.35)), 1.05, 2.5)
	var raw: float = float(maxi(1, base_cost)) * pow(growth, float(lvl - 1))
	return clampi(int(round(raw)), 1, 100000000)


func compute_revenue_multiplier(level: int) -> float:
	var lvl: int = clampi(level, 1, get_max_building_level())
	var growth: float = clampf(float(get_formulas().get("revenue_growth", 1.12)), 1.01, 1.5)
	var max_mult: float = clampf(float(get_formulas().get("max_revenue_multiplier", 10.0)), 1.5, 50.0)
	return minf(pow(growth, float(lvl - 1)), max_mult)


func compute_service_revenue(base_revenue: int, level: int, staff_revenue_bonus: float = 0.0) -> int:
	if base_revenue <= 0:
		return 0
	var mult: float = compute_revenue_multiplier(level) * (1.0 + clampf(staff_revenue_bonus, 0.0, 0.5))
	return maxi(1, int(round(float(base_revenue) * mult)))


func compute_service_duration(base_duration: float, level: int, staff_speed_bonus: float = 0.0) -> float:
	var f: Dictionary = get_formulas()
	var red_per_lvl: float = clampf(float(f.get("duration_reduction_per_level", 0.018)), 0.0, 0.05)
	var min_dur: float = maxf(0.8, float(f.get("min_service_duration_sec", 1.8)))
	var lvl_factor: float = maxf(0.55, 1.0 - red_per_lvl * float(maxi(0, level - 1)))
	var staff_factor: float = maxf(0.65, 1.0 - clampf(staff_speed_bonus, 0.0, 0.35))
	return maxf(min_dur, base_duration * lvl_factor * staff_factor)


func compute_resort_exp_required(level: int) -> int:
	var rp: Dictionary = config.get("resort_progression", {}) as Dictionary
	var base_exp: float = float(maxi(20, int(rp.get("base_exp_required", 100))))
	var growth: float = clampf(float(rp.get("exp_growth_factor", 1.22)), 1.05, 2.0)
	return clampi(int(round(base_exp * pow(growth, float(maxi(0, level - 1))))), 20, 10000000)


func compute_staff_exp_required(level: int) -> int:
	var st: Dictionary = config.get("staff", {}) as Dictionary
	var base_exp: float = float(maxi(10, int(st.get("base_exp_required", 40))))
	var growth: float = clampf(float(st.get("exp_growth_factor", 1.25)), 1.05, 2.0)
	return clampi(int(round(base_exp * pow(growth, float(maxi(0, level - 1))))), 10, 5000000)


func compute_staff_upgrade_cost(level: int) -> int:
	var st: Dictionary = config.get("staff", {}) as Dictionary
	var base_cost: float = float(maxi(10, int(st.get("upgrade_base_cost", 80))))
	var growth: float = clampf(float(st.get("upgrade_cost_growth", 1.30)), 1.05, 2.0)
	return clampi(int(round(base_cost * pow(growth, float(maxi(0, level - 1))))), 10, 10000000)


func get_artwork_milestone_level(level: int) -> int:
	var milestones: Array = get_formulas().get("artwork_milestones", [1, 5, 10, 15, 20])
	var chosen: int = 1
	for m: Variant in milestones:
		var mi: int = int(m)
		if level >= mi:
			chosen = mi
	return chosen


func simulate_economy_horizons(buildings_list: Array[Dictionary], initial_coins: int = 500) -> Dictionary:
	## Deterministic economy progression simulator across 5m, 15m, 30m, 1h, 8h, 24h, and 7d.
	## Models active play (first 1h + 1h/day thereafter) + capped 8h offline sessions to identify
	## growth rate, bottlenecks, and inflation risk.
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
	var visits_per_min_cap: float = clampf(float(off_cfg.get("estimated_visits_per_minute_per_capacity", 0.35)), 0.05, 2.0)

	# Clone working state of buildings (starts with initially active buildings at level 1)
	var sim_bld: Array[Dictionary] = []
	for b: Dictionary in buildings_list:
		sim_bld.append({
			"id": str(b.get("building_id", "")),
			"active": str(b.get("initial_state", "LOCKED")) == "ACTIVE",
			"level": 1,
			"base_rev": int(b.get("base_revenue", 0)),
			"base_cost": int(b.get("upgrade_base_cost", 100)),
			"build_cost": int(b.get("construction_cost", 200)),
			"capacity": maxi(1, int(b.get("capacity", 1))),
		})

	var coins: int = initial_coins
	var total_earned: int = 0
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

		# Active play for <= 60m; beyond 60m simulate realistic mix (15% active, 50% offline capped at 8h/day)
		var eff_minutes: float = float(delta_min)
		if target_min > 60:
			eff_minutes = float(delta_min) * (0.15 + 0.45 * off_eff)

		var steps: int = maxi(1, int(ceil(eff_minutes / 5.0)))
		var step_min: float = eff_minutes / float(steps)

		for _s: int in range(steps):
			var earn_step: float = 0.0
			for sb: Dictionary in sim_bld:
				if not bool(sb["active"]) or int(sb["base_rev"]) <= 0:
					continue
				var rev: int = compute_service_revenue(int(sb["base_rev"]), int(sb["level"]))
				earn_step += float(rev) * float(sb["capacity"]) * visits_per_min_cap * step_min
			var gained: int = int(round(earn_step))
			coins += gained
			total_earned += gained

			# Greedy player policy: unlock affordable new building, else upgrade cheapest active building
			for sb: Dictionary in sim_bld:
				if not bool(sb["active"]) and int(sb["build_cost"]) > 0 and coins >= int(sb["build_cost"]):
					coins -= int(sb["build_cost"])
					sb["active"] = true
					buildings_unlocked += 1
					break

			var best_idx: int = -1
			var best_cost: int = 2147483647
			for i: int in range(sim_bld.size()):
				var sb: Dictionary = sim_bld[i]
				if bool(sb["active"]) and int(sb["base_rev"]) > 0 and int(sb["level"]) < get_max_building_level():
					var c: int = compute_upgrade_cost(int(sb["base_cost"]), int(sb["level"]))
					if c < best_cost:
						best_cost = c
						best_idx = i
			if best_idx >= 0 and coins >= best_cost:
				coins -= best_cost
				sim_bld[best_idx]["level"] = int(sim_bld[best_idx]["level"]) + 1
				upgrades_bought += 1

		var cpm: float = 0.0
		var total_lvl: int = 0
		for sb: Dictionary in sim_bld:
			if bool(sb["active"]):
				total_lvl += int(sb["level"])
				if int(sb["base_rev"]) > 0:
					cpm += float(compute_service_revenue(int(sb["base_rev"]), int(sb["level"]))) * float(sb["capacity"]) * visits_per_min_cap

		snapshots[str(h["label"])] = {
			"coins_on_hand": coins,
			"total_earned": total_earned,
			"coins_per_minute": snappedf(cpm, 0.1),
			"upgrades_bought": upgrades_bought,
			"buildings_active": buildings_unlocked,
			"total_building_levels": total_lvl,
		}

	return snapshots
