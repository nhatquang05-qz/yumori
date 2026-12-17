extends SceneTree

## Phase 3.4 Verification: Building Management (Database, States, Upgrades, Milestones, Physical Capacity Cap, Anti-Double-Charge).

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Phase 3.4 Building Management Verification ===")
	var bm: Node = get_root().get_node_or_null("BuildingManager")
	var econ: Node = get_root().get_node_or_null("EconomyManager")
	_assert(bm != null and econ != null, "Missing BuildingManager or EconomyManager.")
	if bm == null or econ == null:
		_finish()
		return

	bm.load_database()
	econ.reset_to_new_game_defaults()
	econ.add_currency("coins", 2000000, "test_seed", "bm_seed_1")

	# 1. Database loaded & physical capacity cap respected
	var onsen: BuildingData = bm.get_building("main_onsen")
	var tea: BuildingData = bm.get_building("tea_house")
	_assert(onsen != null and tea != null, "Expected main_onsen and tea_house in BuildingManager.")
	_assert(onsen.max_physical_capacity == 8 and tea.max_physical_capacity == 1, "Physical capacity mismatch.")

	# 2. LOCKED -> AVAILABLE -> CONSTRUCTING -> ACTIVE lifecycle
	tea.state = BuildingData.State.LOCKED
	tea.construction_cost = 200
	tea.construction_duration_sec = 10.0
	_assert(not bm.start_construction("tea_house"), "LOCKED building must not start construction.")
	_assert(bm.unlock_building("tea_house") and tea.state == BuildingData.State.AVAILABLE, "unlock_building failed.")
	var bal_before: int = econ.get_balance("coins")
	_assert(bm.start_construction("tea_house") and tea.state == BuildingData.State.CONSTRUCTING, "start_construction failed.")
	_assert(econ.get_balance("coins") == bal_before - 200, "Construction cost not deducted once.")
	_assert(not bm.start_construction("tea_house"), "Duplicate construction start must be rejected.")
	bm.advance_timers(10.5)
	_assert(tea.state == BuildingData.State.ACTIVE, "Construction timer did not complete to ACTIVE.")

	# 3. Upgrade lifecycle + anti-double-click + revenue growth + duration floor
	var rev_l1: int = bm.get_effective_revenue("tea_house")
	var dur_l1: float = bm.get_effective_duration_for_service("service_tea_house", 8.5)
	var upg_cost: int = bm.get_upgrade_cost("tea_house")
	var bal_pre_upg: int = econ.get_balance("coins")
	_assert(bm.start_upgrade("tea_house", false) and tea.state == BuildingData.State.UPGRADING, "start_upgrade failed.")
	# Rapid second click while UPGRADING must be rejected without charging!
	_assert(not bm.start_upgrade("tea_house", false), "Double-click upgrade while UPGRADING must fail!")
	_assert(econ.get_balance("coins") == bal_pre_upg - upg_cost, "Double-click deducted extra coins!")

	# Save/restore mid-upgrade timer
	var saved: Dictionary = {"state": {"buildings": bm.export_save_data()}}
	bm.load_from_save(saved)
	var tea_reloaded: BuildingData = bm.get_building("tea_house")
	_assert(tea_reloaded.state == BuildingData.State.UPGRADING and tea_reloaded.timer_remaining_sec > 0.0, "Upgrade timer not persisted.")
	bm.advance_timers(tea_reloaded.timer_remaining_sec + 1.0)
	_assert(tea_reloaded.state == BuildingData.State.ACTIVE and tea_reloaded.current_level == 2, "Upgrade did not finish to level 2.")
	_assert(bm.get_effective_revenue("tea_house") > rev_l1, "Revenue must increase with level.")
	_assert(bm.get_effective_duration_for_service("service_tea_house", 8.5) <= dur_l1, "Duration should not increase.")

	# 4. Upgrade to max level 20 -> verify milestones & physical capacity never exceeded
	for _i: int in range(25):
		bm.start_upgrade("tea_house", true)
		bm.start_upgrade("main_onsen", true)
	_assert(tea.current_level == 20 and not bm.can_upgrade("tea_house"), "Max level 20 cap failed.")
	_assert(tea.get_effective_capacity() == 1, "Tea house capacity exceeded physical seat count 1!")
	_assert(onsen.get_effective_capacity() == 8, "Main onsen capacity should cap at 8 physical seats.")
	_assert(bm.balance.get_artwork_milestone_level(20) == 20 and bm.balance.get_artwork_milestone_level(12) == 10, "Artwork milestones failed.")

	# 5. Insufficient funds rejected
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
		print("ALL PHASE 3.4 BUILDING MANAGEMENT CHECKS PASSED.")
		quit(0)
	else:
		printerr("BUILDING MANAGEMENT FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
		quit(1)
