extends SceneTree

## Phase 3.10 Verification: Gameplay Balance Formulas, Bounds & 7-Horizon Economy Simulator (5m..7d).

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Phase 3.10 Gameplay Balance & Simulator Verification ===")
	var bal := GameplayBalance.new()
	_assert(bal.load_from_json(), "Failed to load res://data/game_balance.json.")

	# Verify growth formulas & safety bounds
	var c1: int = bal.compute_upgrade_cost(100, 1)
	var c2: int = bal.compute_upgrade_cost(100, 2)
	var c10: int = bal.compute_upgrade_cost(100, 10)
	_assert(c1 == 100 and c2 == 135 and c10 > c2, "Upgrade cost formula 1.35^(L-1) mismatch.")

	var r1: int = bal.compute_service_revenue(100, 1)
	var r2: int = bal.compute_service_revenue(100, 2)
	var r20: int = bal.compute_service_revenue(100, 20)
	_assert(r1 == 100 and r2 == 112 and r20 <= 1000, "Revenue formula 1.12^(L-1) or max cap mismatch.")

	var d_min: float = bal.compute_service_duration(2.5, 20, 0.30)
	_assert(d_min >= 1.8, "Service duration dropped below safe floor 1.8s: %.2f" % d_min)

	# Load buildings & run 7-horizon simulation (5m, 15m, 30m, 1h, 8h, 24h, 7d)
	var f: FileAccess = FileAccess.open("res://data/buildings.json", FileAccess.READ)
	var json := JSON.new()
	_assert(f != null and json.parse(f.get_as_text()) == OK, "Failed to parse buildings.json for simulation.")
	if f != null:
		f.close()
	var b_list: Array[Dictionary] = []
	for item: Variant in (json.data as Dictionary).get("buildings", []):
		if item is Dictionary:
			b_list.append(item as Dictionary)

	var report: Dictionary = bal.simulate_economy_horizons(b_list, 500)
	for label: String in ["5m", "15m", "30m", "1h", "8h", "24h", "7d"]:
		_assert(report.has(label), "Simulation missing horizon %s." % label)
		var row: Dictionary = report[label]
		print("SIM [%s]: total_earned=%d, coins=%d, cpm=%.1f, upgrades=%d, total_lvl=%d" % [
			label, int(row["total_earned"]), int(row["coins_on_hand"]), float(row["coins_per_minute"]),
			int(row["upgrades_bought"]), int(row["total_building_levels"])
		])

	# Verify progression targets: first upgrade within 5m, steady growth without NaN/overflow by 7d
	_assert(int(report["5m"]["upgrades_bought"]) >= 1, "Target missed: player should afford >=1 upgrade in first 5m.")
	_assert(int(report["7d"]["total_earned"]) > int(report["24h"]["total_earned"]), "Economy stalled between 24h and 7d.")
	_assert(int(report["7d"]["total_earned"]) < 50000000, "Inflation alert: 7d total earned exploded above 50M.")

	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL PHASE 3.10 GAME BALANCE CHECKS PASSED.")
		quit(0)
	else:
		printerr("GAME BALANCE FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
		quit(1)
