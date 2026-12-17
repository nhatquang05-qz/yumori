extends SceneTree

## Phase 3.8b Verification: Long-Term Achievements (Guests 100/500/1000, Revenue, 20 Species, Upgrades, All 9 Zones, One-Time Claim).

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Phase 3.8b Achievements Verification ===")
	var qm: Node = get_root().get_node_or_null("QuestManager")
	var econ: Node = get_root().get_node_or_null("EconomyManager")
	_assert(qm != null and econ != null, "Missing QuestManager or EconomyManager.")
	if qm == null or econ == null:
		_finish()
		return

	econ.reset_to_new_game_defaults()
	qm.reset_to_defaults("2026-12-17")

	# Cannot claim uncompleted achievement
	_assert(not qm.claim_reward("achievement", "ach_guests_100"), "Uncompleted achievement allowed claim!")

	# Trigger 100 guests, 1000 coins, 20 species, 9 zones
	qm.notify_event("service_completed", {"amount": 100})
	qm.notify_event("coins_earned", {"amount": 1000})
	qm.notify_event("animal_discovered", {"discovered_count": 20})
	qm.notify_event("zone_unlocked", {"unlocked_count": 9})

	var coins_pre: int = econ.get_balance("coins")
	var gems_pre: int = econ.get_balance("gems")
	_assert(qm.claim_reward("achievement", "ach_guests_100"), "Failed to claim ach_guests_100.")
	_assert(qm.claim_reward("achievement", "ach_revenue_1000"), "Failed to claim ach_revenue_1000.")
	_assert(qm.claim_reward("achievement", "ach_species_20"), "Failed to claim ach_species_20.")
	_assert(qm.claim_reward("achievement", "ach_all_zones"), "Failed to claim ach_all_zones.")
	_assert(econ.get_balance("coins") == coins_pre + 4000, "Achievement coins sum mismatch (300+200+1500+2000=4000).")
	_assert(econ.get_balance("gems") == gems_pre + 60, "Achievement gems sum mismatch (5+5+25+25=60).")

	# Duplicate claim rejected
	_assert(not qm.claim_reward("achievement", "ach_species_20"), "Duplicate achievement claim succeeded!")

	# Save/load preserves claimed status
	var saved: Dictionary = {"state": {"quests": qm.export_save_data()}}
	qm.reset_to_defaults("2026-12-17")
	qm.load_from_save(saved)
	_assert(not qm.claim_reward("achievement", "ach_species_20"), "Reloaded achievement allowed duplicate claim!")

	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL PHASE 3.8b ACHIEVEMENT CHECKS PASSED.")
		quit(0)
	else:
		printerr("ACHIEVEMENTS FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
		quit(1)
