extends SceneTree

## Phase 3.5 Verification: Resort Level, EXP, Fame, 9-Zone Unlock System & Legacy Save Preservation.

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Phase 3.5 Resort Progression & Zone Unlock Verification ===")
	var rp: Node = get_root().get_node_or_null("ResortProgressionManager")
	var econ: Node = get_root().get_node_or_null("EconomyManager")
	var bm: Node = get_root().get_node_or_null("BuildingManager")
	_assert(rp != null and econ != null and bm != null, "Missing required autoloads.")
	if rp == null or econ == null or bm == null:
		_finish()
		return

	rp.reset_to_defaults()
	econ.reset_to_new_game_defaults()
	bm.load_database()

	_assert(rp.get_total_zone_count() == 9, "Master Map must define exactly 9 zones.")
	_assert(rp.resort_level == 1 and rp.resort_exp == 0, "Initial resort level/exp mismatch.")
	_assert(not rp.is_zone_unlocked("zone_northwest"), "zone_northwest should start locked.")
	_assert(not rp.is_service_point_unlocked("service_private_bath"), "Locked zone service point must report locked.")
	_assert(not rp.can_unlock_zone("zone_northwest"), "Should not unlock zone_northwest at level 1.")

	# Level up via EXP & meet guest + coin requirements
	var lvl_ups: Array[int] = []
	rp.resort_level_up.connect(func(nl: int) -> void: lvl_ups.append(nl))
	rp.add_exp(500)
	_assert(rp.resort_level >= 3 and lvl_ups.size() >= 2, "EXP did not level up resort properly.")

	for i: int in range(15):
		econ.record_service_completed("service_main_onsen", "prog_g_%d" % i)
	econ.add_currency("coins", 1000, "zone_fund", "rp_fund_1")

	_assert(rp.can_unlock_zone("zone_northwest"), "zone_northwest should now be unlockable.")
	var coins_pre: int = econ.get_balance("coins")
	_assert(rp.unlock_zone("zone_northwest"), "unlock_zone(zone_northwest) failed.")
	_assert(rp.is_zone_unlocked("zone_northwest") and rp.is_service_point_unlocked("service_private_bath"), "zone_northwest did not unlock.")
	_assert(econ.get_balance("coins") == coins_pre - 450, "Zone unlock cost not deducted.")
	_assert(not rp.unlock_zone("zone_northwest"), "Already unlocked zone should not unlock twice.")
	_assert(rp.get_fame_score() > 100, "Fame score must reflect progression.")

	# Max resort level 50 cap
	rp.add_exp(99999999)
	_assert(rp.resort_level == 50 and rp.resort_exp == 0, "Resort level cap 50 failed.")

	# Legacy save preservation: if player already owns active building in zone_east, loading save must NOT lock zone_east
	rp.load_from_save({"state": {"progression": {"resort_level": 1, "resort_exp": 0, "unlocked_zones": ["zone_center"]}}})
	_assert(rp.is_zone_unlocked("zone_east"), "Legacy save with active guest_house/massage_house must keep zone_east unlocked!")

	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL PHASE 3.5 RESORT PROGRESSION CHECKS PASSED.")
		quit(0)
	else:
		printerr("RESORT PROGRESSION FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
		quit(1)
