extends SceneTree

## Comprehensive Unit & Integration Test Suite for:
##  1. Arbitrary-scale BigNumber arithmetic & safety (NaN/Inf/negative protection)
##  2. Algorithmic alphabetical currency formatting (a..z, aa..az, ba..zz, aaa, rollover)
##  3. Unlimited instant upgrades & O(1) geometric bulk upgrades (x1, x10, x100, MAX)
##  4. Economy scaling across levels 1, 10, 100, 1000, 10000+
##  5. Multi-instance facility independence, passive idle income, BigNumber offline rewards & Save v4 migration

var failures: Array[String] = []


func _initialize() -> void:
	run.call_deferred()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)
		push_error("[FAIL] " + msg)


func run() -> void:
	_test_big_number_arithmetic()
	_test_alphabetical_suffixes_and_rollover()
	_test_bulk_geometric_math_and_high_levels()
	_test_multi_instance_and_idle_economy()
	_test_offline_big_number_and_v4_migration()

	await root.get_node("AudioManager").finish_shutdown()
	if failures.is_empty():
		print("[PASS] test_big_number_and_idle_economy: ALL CHECKS PASSED")
		quit(0)
	else:
		print("[FAIL] test_big_number_and_idle_economy: %d failures: %s" % [failures.size(), str(failures)])
		quit(1)


func _test_big_number_arithmetic() -> void:
	var a := BigNumber.from_float(1500.0)
	var b := BigNumber.from_float(2500.0)
	_assert(absf(a.add(b).to_float_clamped() - 4000.0) < 0.01, "1500 + 2500 == 4000")
	_assert(absf(b.sub(a).to_float_clamped() - 1000.0) < 0.01, "2500 - 1500 == 1000")
	_assert(a.sub_clamped_zero(b).is_zero(), "sub_clamped_zero prevents negative")

	# Extreme scale far beyond float64 (10^308) and int64 (9e18)
	var huge1 := BigNumber.new(2.5, 5000)
	var huge2 := BigNumber.new(7.5, 5000)
	var sum_h := huge1.add(huge2)
	_assert(sum_h.exponent == 5001 and absf(sum_h.mantissa - 1.0) < 1e-6, "2.5e5000 + 7.5e5000 == 1.0e5001")

	var prod := huge1.mul(BigNumber.new(4.0, 2000))
	_assert(prod.exponent == 7001 and absf(prod.mantissa - 1.0) < 1e-6, "2.5e5000 * 4e2000 == 1e7001")

	var quot := prod.div(huge1)
	_assert(quot.exponent == 2000 and absf(quot.mantissa - 4.0) < 1e-5, "1e7001 / 2.5e5000 == 4e2000")

	# NaN / Inf / division by zero safety
	var bad_nan := BigNumber.from_float(NAN)
	var bad_inf := BigNumber.from_float(INF)
	var div_zero := huge1.div(BigNumber.zero())
	_assert(bad_nan.is_zero() and not is_nan(bad_nan.mantissa), "NaN sanitized to zero")
	_assert(bad_inf.is_zero() and not is_inf(bad_inf.mantissa), "Inf sanitized to zero")
	_assert(div_zero.is_zero(), "div by zero returns safe zero")

	# Serialization round-trip
	var d := prod.to_dict()
	var back := BigNumber.from_dict(d)
	_assert(back.eq(prod), "BigNumber dict roundtrip exact")


func _test_alphabetical_suffixes_and_rollover() -> void:
	# Pure bijective base-26 suffix index mapping
	_assert(BigNumber.index_to_suffix(0) == "", "idx 0 -> ''")
	_assert(BigNumber.index_to_suffix(1) == "a", "idx 1 -> a")
	_assert(BigNumber.index_to_suffix(2) == "b", "idx 2 -> b")
	_assert(BigNumber.index_to_suffix(26) == "z", "idx 26 -> z")
	_assert(BigNumber.index_to_suffix(27) == "aa", "idx 27 -> aa")
	_assert(BigNumber.index_to_suffix(28) == "ab", "idx 28 -> ab")
	_assert(BigNumber.index_to_suffix(52) == "az", "idx 52 -> az")
	_assert(BigNumber.index_to_suffix(53) == "ba", "idx 53 -> ba")
	_assert(BigNumber.index_to_suffix(702) == "zz", "idx 702 -> zz (26 + 26*26)")
	_assert(BigNumber.index_to_suffix(703) == "aaa", "idx 703 -> aaa")

	# Formatted currency boundaries
	_assert(BigNumber.from_int(0).format() == "0", "0 formats as 0")
	_assert(BigNumber.from_int(999).format() == "999", "999 formats as 999")
	for sample in [[1000,"1000"],[99999,"99999"],[100000,"100k"],[999999,"1m"],[1000000,"1m"],[1000000000,"1b"],[1000000000000,"1c"]]:
		_assert(BigNumber.from_int(sample[0]).format()==sample[1], "Expected " + str(sample[1]))
	var powers := {
		5: "100k", 6: "1m", 9: "1b", 12: "1c", 15: "1d", 18: "1e",
		36: "1k", 42: "1m", 81: "1z", 84: "1aa", 87: "1ab", 90: "1ac",
		159: "1az", 162: "1ba", 165: "1bb", 2109: "1zz", 2112: "1aaa",
	}
	for power: int in powers:
		_assert(BigNumber.new(1.0, power).format() == powers[power], "10^%d -> %s" % [power, powers[power]])
	var rollovers := {11: "1c", 83: "1aa", 161: "1ba", 2108: "1zz", 2111: "1aaa"}
	for power: int in rollovers:
		_assert(BigNumber.new(9.99999, power).format() == rollovers[power], "Rollover at 9.99999e%d" % power)
	_assert(BigNumber.new(-1.0, 84).format() == "-1aa", "Negative amount")
	_assert(BigNumber.new(1.0, 12).format_rate() == "1c/s", "Alphabetical rate")
	_assert(BigNumber.from_float(1250.0).format_rate()=="1250/s","Rate threshold")

	# Rounding a balance for display must not grant purchasing power.
	var econ := root.get_node("EconomyManager")
	var balance := BigNumber.new(9.99999, 2108)
	var price := BigNumber.new(1.0, 2109)
	econ.load_from_save({"state": {"economy": {"initialized": true, "balances_bn": {"coins": balance.to_dict()}}}})
	_assert(balance.format() == price.format() and balance.lt(price), "Both show 1zz but balance is short")
	_assert(not econ.spend_currency_bn("coins", price, "test_rounding"), "Reject visually equal underpayment")
	var saved := JSON.stringify({"state": {"economy": econ.export_save_data()}})
	econ.load_from_save(JSON.parse_string(saved))
	_assert(econ.get_balance_bn("coins").eq(balance), "Save retains original unrounded balance")


func _test_bulk_geometric_math_and_high_levels() -> void:
	var gb := GameplayBalance.new()
	gb.load_from_json()

	# Compare O(1) geometric series sum against exact loop for x10 and x100
	var base_cost: float = 50.0
	var growth: float = 1.15
	var sum_10 := BigNumber.zero()
	for i: int in range(10):
		sum_10 = sum_10.add(gb.compute_upgrade_cost_bn(base_cost, 1 + i, growth))
	var bulk_10 := gb.compute_bulk_upgrade_cost_bn(base_cost, 1, 10, growth)
	var rel_err_10: float = absf(bulk_10.to_float_clamped() - sum_10.to_float_clamped()) / maxf(1.0, sum_10.to_float_clamped())
	_assert(rel_err_10 < 1e-4, "O(1) x10 bulk cost matches exact sum (err=%.6f)" % rel_err_10)

	# MAX affordability solver
	var budget := bulk_10.add(BigNumber.from_float(1.0))
	var max_n: int = gb.compute_max_affordable_upgrades(base_cost, 1, budget, growth)
	_assert(max_n == 10, "MAX affordability returns exact 10 levels (got %d)" % max_n)

	# Verify unlimited progression scaling across levels 1, 10, 100, 1000, 10000
	var prev_cost := BigNumber.zero()
	var prev_ips := BigNumber.zero()
	for lvl: int in [1, 10, 100, 1000, 10000]:
		var c := gb.compute_upgrade_cost_bn(40.0, lvl, 1.14)
		var ips := gb.compute_idle_income_per_sec_bn(5.0, lvl, "private_bath", 0.0, 1.12)
		_assert(c.is_positive() and c.gt(prev_cost), "Cost strictly grows at Lv.%d (%s)" % [lvl, c.format()])
		_assert(ips.is_positive() and ips.gt(prev_ips), "Income/s strictly grows at Lv.%d (%s)" % [lvl, ips.format_rate()])
		prev_cost = c
		prev_ips = ips


func _test_multi_instance_and_idle_economy() -> void:
	var econ := root.get_node("EconomyManager")
	var bm := root.get_node("BuildingManager")
	var save := root.get_node("SaveManager")
	var tmp_dir := "user://saves/test_idle_%d" % Time.get_ticks_usec()
	save.save_dir_path = tmp_dir
	save.save_file_path = tmp_dir + "/data.json"
	save.backup_file_path = tmp_dir + "/data.bak"
	save.temp_file_path = tmp_dir + "/data.tmp"

	var default_save: Dictionary = save.create_default_data()
	econ.load_from_save(default_save)
	bm.load_from_save(default_save)

	# Verify multiple instances exist for core service types
	_assert(bm.get_buildings_by_type("private_bath").size() >= 3, "At least 3 private_bath instances")
	_assert(bm.get_buildings_by_type("public_onsen").size() >= 2, "At least 2 public_onsen instances")
	_assert(bm.get_buildings_by_type("ramen").size() >= 2, "At least 2 ramen instances")
	_assert(bm.get_buildings_by_type("tea").size() >= 2, "At least 2 tea instances")
	_assert(bm.get_buildings_by_type("inn").size() >= 2, "At least 2 inn instances")
	_assert(bm.get_buildings_by_type("massage").size() >= 2, "At least 2 massage instances")
	_assert(bm.get_buildings_by_type("souvenir").size() >= 2, "At least 2 souvenir instances")

	# Fund huge balance & test instant construction + unlimited x10 / x100 / MAX upgrades (no timers, no Lv.20 cap!)
	var pb2: BuildingData = bm.get_building("private_bath_2")
	var progression := root.get_node("ResortProgressionManager")
	progression.resort_level = pb2.unlock_resort_level
	econ.stats.total_guests_served = pb2.required_guests_served
	if not pb2.required_zone.is_empty():
		progression._unlocked_zones[pb2.required_zone] = true
	econ.add_currency_bn("coins", BigNumber.new(1.0, 20), "test_grant", "tx_grant_1")
	_assert(bm.start_construction("private_bath_2"), "Unlock & build private_bath_2")
	_assert(pb2.state == BuildingData.State.ACTIVE and pb2.timer_remaining_sec == 0.0, "Instant build with 0s timer")

	var added_x10: int = bm.upgrade_bulk("private_bath_2", "x10")
	_assert(added_x10 == 10 and pb2.current_level == 11, "x10 instant upgrade reached Lv.11")

	var added_x100: int = bm.upgrade_bulk("private_bath_2", "x100")
	_assert(added_x100 == 100 and pb2.current_level == 111, "x100 instant upgrade passed Lv.20 cap -> Lv.111")

	# Independence: private_bath #1 is still Lv.1 while private_bath_2 is Lv.111!
	var pb1: BuildingData = bm.get_building("private_bath")
	_assert(pb1.current_level == 1, "private_bath #1 remains independent at Lv.1")

	# Total passive idle income/s > 0 and grows after upgrade
	var ips_before: BigNumber = bm.get_total_income_per_second_bn()
	_assert(ips_before.is_positive(), "Total village income/s > 0 (%s)" % ips_before.format_rate())
	var added_max: int = bm.upgrade_bulk("private_bath", "MAX")
	_assert(added_max >= 1, "MAX bulk upgrade succeeded")
	_assert(bm.get_total_income_per_second_bn().gt(ips_before), "Total income/s increased after MAX upgrade")

	# Decoupled passive idle income ticker increments coins without any guest moving
	var bal_before: BigNumber = econ.get_balance_bn("coins")
	econ.apply_idle_income_delta(2.0)
	_assert(econ.get_balance_bn("coins").gt(bal_before), "Passive idle income adds coins cleanly")


func _test_offline_big_number_and_v4_migration() -> void:
	var save := root.get_node("SaveManager")
	var econ := root.get_node("EconomyManager")
	var bm := root.get_node("BuildingManager")
	var off := root.get_node("OfflineProgressManager")

	# Construct a legacy v3 save with old int balance & an in-progress upgrade timer
	var v3_save := {
		"meta": {"save_version": 3, "last_active_unix": 1700000000},
		"state": {
			"economy": {
				"initialized": true,
				"balances": {"coins": 12345, "gems": 25},
				"stats": {"total_revenue_coins": 54321},
			},
			"buildings": {
				"reception": {"state": "UPGRADING", "level": 4, "timer_remaining_sec": 12.0},
				"private_bath": {"state": "ACTIVE", "level": 8},
			},
			"offline": {"last_active_unix": 1700000000},
		},
	}
	var migrated: Dictionary = save.migrate_save_data(v3_save)
	_assert(int(migrated["meta"]["save_version"]) == 4, "Migrated to Save v4")
	var e_bn: Dictionary = migrated["state"]["economy"].get("balances_bn", {})
	var restored_c := BigNumber.from_dict(e_bn.get("coins", {}))
	_assert(restored_c.to_int_clamped() == 12345, "v3 coins preserved accurately into balances_bn")
	_assert(str(migrated["state"]["buildings"]["reception"]["state"]) == "ACTIVE", "v3 upgrading timer auto-completed")
	_assert(int(migrated["state"]["buildings"]["reception"]["level"]) == 5, "v3 upgrading level incremented to 5")

	# Offline BigNumber calculation & single-claim guarantee
	econ.load_from_save(migrated)
	bm.load_from_save(migrated)
	off.load_from_save(migrated)
	off.last_active_unix = 1700000000
	var now_u: int = 1700003600 # 1 hour elapsed
	var summary: Dictionary = off.evaluate_offline_progress(now_u)
	_assert(bool(summary.get("eligible", false)), "Offline summary eligible after 1h")
	var est_bn := BigNumber.from_dict(summary.get("estimated_coins_bn", {}))
	_assert(est_bn.is_positive(), "Offline BigNumber earnings > 0 (%s)" % est_bn.format())
	var before_claim: BigNumber = econ.get_balance_bn("coins")
	var paid1: BigNumber = off.claim_offline_rewards_bn(false)
	var paid2: BigNumber = off.claim_offline_rewards_bn(false)
	_assert(paid1.eq(est_bn), "First offline claim pays exact BigNumber amount")
	_assert(paid2.is_zero(), "Second offline claim blocked (zero double-claim)")
	_assert(econ.get_balance_bn("coins").eq(before_claim.add(est_bn)), "Balance incremented by exact offline earnings")
