extends SceneTree

## Gameplay Balance Formulas, Unlimited Scaling Bounds & 7-Horizon BigNumber Simulator (5m..7d).

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Gameplay Balance & Idle Tycoon Simulator Verification ===")
	var bal := GameplayBalance.new()
	_assert(bal.load_from_json(), "Failed to load res://data/game_balance.json.")

	# Verify unlimited growth formulas & safety bounds
	var c1: BigNumber = bal.compute_upgrade_cost_bn(100.0, 1)
	var c2: BigNumber = bal.compute_upgrade_cost_bn(100.0, 2)
	var c100: BigNumber = bal.compute_upgrade_cost_bn(100.0, 100)
	var c1000: BigNumber = bal.compute_upgrade_cost_bn(100.0, 1000)
	_assert(c1.to_int_clamped() == 100 and c2.gt(c1) and c100.gt(c2) and c1000.gt(c100), "Upgrade cost BigNumber growth mismatch.")

	var ips1: BigNumber = bal.compute_idle_income_per_sec_bn(10.0, 1, "private_bath")
	var ips25: BigNumber = bal.compute_idle_income_per_sec_bn(10.0, 25, "private_bath")
	var ips100: BigNumber = bal.compute_idle_income_per_sec_bn(10.0, 100, "private_bath")
	_assert(ips1.is_positive() and ips25.gt(ips1) and ips100.gt(ips25), "Income/s BigNumber + milestone growth mismatch.")

	var d_min: float = bal.compute_service_duration(2.5, 200, 0.30)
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
		print("SIM [%s]: total_earned=%s, coins=%s, ips=%s, upgrades=%d, total_lvl=%d" % [
			label,
			str(row.get("total_earned_str", row.get("total_earned", 0))),
			str(row.get("coins_on_hand_str", row.get("coins_on_hand", 0))),
			str(row.get("income_per_sec_str", "0/s")),
			int(row["upgrades_bought"]),
			int(row["total_building_levels"]),
		])

	# Verify progression targets: early upgrades within 5m, continuous smooth scaling through 7d
	_assert(int(report["5m"]["upgrades_bought"]) >= 1, "Target missed: player should afford >=1 upgrade in first 5m.")
	var e_24h: BigNumber = BigNumber.from_variant(report["24h"].get("total_earned_bn", report["24h"].get("total_earned", 0)))
	var e_7d: BigNumber = BigNumber.from_variant(report["7d"].get("total_earned_bn", report["7d"].get("total_earned", 0)))
	_assert(e_7d.gt(e_24h), "Economy stalled between 24h and 7d.")

	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL GAME BALANCE CHECKS PASSED.")
		quit(0)
	else:
		printerr("GAME BALANCE FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
		quit(1)
