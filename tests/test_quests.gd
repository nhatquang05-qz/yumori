extends SceneTree

## Phase 3.8a Verification: Daily Quests (3/day, Unlocked-Only Filtering, Day Reset) & Progression Quests.

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Phase 3.8a Quests Verification ===")
	var qm: Node = get_root().get_node_or_null("QuestManager")
	var econ: Node = get_root().get_node_or_null("EconomyManager")
	var rp: Node = get_root().get_node_or_null("ResortProgressionManager")
	_assert(qm != null and econ != null and rp != null, "Missing required autoloads.")
	if qm == null or econ == null or rp == null:
		_finish()
		return

	var save := root.get_node("SaveManager")
	save.save_dir_path = "user://test_quests_%d" % Time.get_ticks_usec()
	save.save_file_path = save.save_dir_path + "/quests.json"
	save.backup_file_path = save.save_dir_path + "/quests.bak"
	save.temp_file_path = save.save_dir_path + "/quests.tmp"
	root.get_node("GameManager").initialize_app()
	root.get_node("AudioManager").set("_tearing_down", true) # No audio playback in this headless suite.
	econ.reset_to_new_game_defaults()
	rp.reset_to_defaults() # zone_east is locked -> massage_house is locked!
	qm.reset_to_defaults("2026-12-17")

	var dailies: Array[Dictionary] = qm.get_daily_quests()
	_assert(dailies.size() == 3, "Expected exactly 3 daily quests, got %d." % dailies.size())
	for dq: Dictionary in dailies:
		_assert(str(dq.get("id", "")) != "daily_serve_massage", "Daily quest generated for LOCKED building massage_house!")

	# Event-driven progression quest completion + one-time claim
	qm.notify_event("animal_visited", {"species_id": "capybara"})
	qm.notify_event("service_completed", {"service_id": "service_reception", "amount": 1})
	var coins_pre: int = econ.get_balance("coins")
	_assert(qm.claim_reward("progression", "prog_first_guest"), "Failed to claim prog_first_guest.")
	_assert(econ.get_balance("coins") == coins_pre + 50, "prog_first_guest coins mismatch.")
	_assert(not qm.claim_reward("progression", "prog_first_guest"), "Duplicate progression quest claim succeeded!")

	var daily: Dictionary = dailies.front()
	var ids: Array = daily.get("filter_service_ids", [])
	qm.notify_event(daily.event, {"amount": daily.target, "service_id": "" if ids.is_empty() else ids.front()})
	_assert(qm.claim_reward("daily", daily.id), "Daily claim failed")
	var gm := root.get_node("GameManager")
	gm.is_initialized = false
	gm.initialize_app()
	_assert(not qm.claim_reward("daily", daily.id), "Daily claimed twice after reload")
	_assert(not qm.claim_reward("progression", "prog_first_guest"), "Progression claimed twice after reload")

	# Daily reset on next day key
	qm.ensure_daily_quests("2026-12-18")
	_assert(qm.current_day_key == "2026-12-18" and qm.get_daily_quests().size() == 3, "Daily quest day-key reset failed.")

	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL PHASE 3.8a QUEST CHECKS PASSED.")
		quit(0)
	else:
		printerr("QUESTS FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
		quit(1)
