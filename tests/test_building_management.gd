extends SceneTree

## Building Management Verification (Multi-Instance Database, Instant Unlock/Build, Unlimited Bulk Upgrades, Physical Capacity Cap).

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Building Management Verification (Idle Tycoon Rework) ===")
	var bm: Node = get_root().get_node_or_null("BuildingManager")
	var econ: Node = get_root().get_node_or_null("EconomyManager")
	_assert(bm != null and econ != null, "Missing BuildingManager or EconomyManager.")
	if bm == null or econ == null:
		_finish()
		return

	bm.load_database()
	econ.reset_to_new_game_defaults()
	econ.add_currency_bn("coins", BigNumber.new(5.0, 12), "test_seed", "bm_seed_1")

	# 1. Database loaded with multi-instance facilities & physical capacity cap respected
	var onsen: BuildingData = bm.get_building("main_onsen")
	var tea: BuildingData = bm.get_building("tea_house")
	var pb2: BuildingData = bm.get_building("private_bath_2")
	_assert(onsen != null and tea != null and pb2 != null, "Expected main_onsen, tea_house, and private_bath_2 in BuildingManager.")
	_assert(onsen.max_physical_capacity == 8 and tea.max_physical_capacity == 2, "Physical capacity mismatch.")
	_assert(bm.get_buildings_by_type("private_bath").size() >= 3, "Expected >= 3 private_bath instances.")

	# 2. LOCKED -> AVAILABLE -> ACTIVE instantaneous construction (zero wait timer!)
	tea.state = BuildingData.State.LOCKED
	tea.construction_cost = 200
	tea.construction_cost_bn = BigNumber.from_int(200)
	_assert(not bm.start_construction("tea_house"), "LOCKED building must not start construction.")
	_assert(bm.unlock_building("tea_house") and tea.state == BuildingData.State.AVAILABLE, "unlock_building failed.")
	var bal_before: BigNumber = econ.get_balance_bn("coins")
	_assert(bm.start_construction("tea_house") and tea.state == BuildingData.State.ACTIVE, "Instant start_construction failed.")
	_assert(tea.timer_remaining_sec == 0.0, "Construction must have 0s timer.")
	_assert(bal_before.sub_clamped_zero(econ.get_balance_bn("coins")).to_int_clamped() == 200, "Construction cost not deducted once.")
	_assert(not bm.start_construction("tea_house"), "Duplicate construction start must be rejected.")

	# 3. Instant unlimited upgrades (x1, x10, x100) + income growth + duration floor
	var ips_l1: BigNumber = bm.get_facility_income_per_sec_bn("tea_house")
	var dur_l1: float = bm.get_effective_duration_for_service("service_tea_house", 8.5)
	_assert(bm.start_upgrade("tea_house", false) and tea.current_level == 2, "Instant x1 upgrade failed.")
	_assert(bm.upgrade_bulk("tea_house", "x10") == 10 and tea.current_level == 12, "Bulk x10 upgrade failed.")
	_assert(bm.upgrade_bulk("tea_house", "x100") == 100 and tea.current_level == 112, "Unlimited upgrade past Lv.20 failed.")
	_assert(bm.get_facility_income_per_sec_bn("tea_house").gt(ips_l1), "Income/s must increase with level.")
	_assert(bm.get_effective_duration_for_service("service_tea_house", 8.5) <= dur_l1, "Duration should not increase.")

	# Save/restore preserves high unlimited level cleanly
	var saved: Dictionary = {"state": {"buildings": bm.export_save_data()}}
	bm.load_from_save(saved)
	var tea_reloaded: BuildingData = bm.get_building("tea_house")
	_assert(tea_reloaded.state == BuildingData.State.ACTIVE and tea_reloaded.current_level == 112, "High level not persisted across reload.")
	_assert(tea_reloaded.get_effective_capacity() <= tea_reloaded.max_physical_capacity, "Physical capacity cap violated.")
	_assert(bm.balance.get_artwork_milestone_level(20) == 20 and bm.balance.get_artwork_milestone_level(12) == 10, "Artwork milestones failed.")

	# 4. Insufficient funds rejected
	econ.reset_to_new_game_defaults()
	econ.spend_currency("coins", 495, "drain", "bm_drain")
	var rec: BuildingData = bm.get_building("reception")
	rec.current_level = 1
	rec.state = BuildingData.State.ACTIVE
	_assert(not bm.can_upgrade("reception") and not bm.start_upgrade("reception", true), "Upgrade succeeded with insufficient coins!")

	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL BUILDING MANAGEMENT CHECKS PASSED.")
		quit(0)
	else:
		printerr("BUILDING MANAGEMENT FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
		quit(1)
