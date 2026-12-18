extends SceneTree

## Phase 3.9 Verification: Cozy Staff Management (7 Existing Staff, EXP, Upgrades, Capped Speed/Efficiency Bonuses).

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Phase 3.9 Staff Management Verification ===")
	var sm: Node = get_root().get_node_or_null("StaffManager")
	var bm: Node = get_root().get_node_or_null("BuildingManager")
	var econ: Node = get_root().get_node_or_null("EconomyManager")
	_assert(sm != null and bm != null and econ != null, "Missing required autoloads.")
	if sm == null or bm == null or econ == null:
		_finish()
		return

	sm.reset_to_defaults()
	bm.load_database()
	econ.reset_to_new_game_defaults()

	var all_staff: Array[Dictionary] = sm.get_all_staff()
	_assert(all_staff.size() == 7, "Expected 7 existing staff members, got %d." % all_staff.size())

	# Staff gains EXP on service completion; EXP caps at exp_required and boosts service_score (promotions spend hearts!)
	var cat_before: Dictionary = sm.get_staff("staff_cat_tea")
	_assert(int(cat_before.get("level", 0)) == 1, "Cat Tea Master should start at level 1.")
	for _i: int in range(8):
		sm.record_service_completed("service_tea_house")
	var cat_after: Dictionary = sm.get_staff("staff_cat_tea")
	_assert(int(cat_after.get("level", 0)) == 1, "EXP must cap without auto-leveling until hearts are spent.")
	_assert(int(cat_after.get("exp", 0)) == int(cat_after.get("exp_required", 0)), "Staff EXP must cap cleanly at exp_required.")
	_assert(float(cat_after.get("service_score", 0.0)) > 0.0, "Staff EXP must raise normalized service_score.")

	# Staff upgrade fails without hearts (even with abundant coins), succeeds with hearts + caps at Lv.20
	var base_dur: float = bm.get_effective_duration_for_service("service_tea_house", 8.5)
	econ.add_currency("coins", 500000, "staff_train_coins", "st_train_c1")
	_assert(not sm.upgrade_staff("staff_cat_tea"), "upgrade_staff must fail when lacking hearts!")
	econ.add_currency("hearts", 500000, "staff_train_hearts", "st_train_h1")
	_assert(sm.upgrade_staff("staff_cat_tea"), "upgrade_staff failed with sufficient hearts.")
	_assert(int(sm.get_staff("staff_cat_tea").get("level", 0)) == 2, "Cat Tea Master should reach level 2 after spending hearts.")
	_assert(sm.get_revenue_bonus("staff_cat_tea") > 0.0 and sm.get_speed_bonus("staff_cat_tea") > 0.0, "Leveled staff must grant efficiency & speed bonuses.")
	for _i: int in range(25):
		sm.upgrade_staff("staff_cat_tea")
	var cat_max: Dictionary = sm.get_staff("staff_cat_tea")
	_assert(int(cat_max.get("level", 0)) == 20, "Staff max level cap 20 failed.")
	_assert(sm.get_revenue_bonus("staff_cat_tea") <= 0.401, "Staff revenue bonus exceeded cap!")
	_assert(sm.get_speed_bonus("staff_cat_tea") <= 0.301, "Staff speed bonus exceeded cap!")
	var max_dur: float = bm.get_effective_duration_for_service("service_tea_house", 8.5)
	_assert(max_dur < base_dur and max_dur >= 1.8, "Staff speed bonus must reduce duration safely above min floor (got %.2f)." % max_dur)

	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL PHASE 3.9 STAFF MANAGEMENT CHECKS PASSED.")
		quit(0)
	else:
		printerr("STAFF MANAGEMENT FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
		quit(1)
