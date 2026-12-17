extends SceneTree

## Phase 4.5 Verification: 10-Step Event-Driven TutorialManager (Events, No Repeat Work,
## Soft-Lock Prevention, Skip, Save/Load, Legacy Completed Save Preservation).

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Phase 4.5 Tutorial Flow Verification ===")
	var root: Window = get_root()
	var tut: Node = root.get_node_or_null("TutorialManager")
	var econ: Node = root.get_node_or_null("EconomyManager")
	var bm: Node = root.get_node_or_null("BuildingManager")
	_assert(tut != null and econ != null and bm != null, "Missing required autoloads.")
	if tut == null or econ == null or bm == null:
		_finish()
		return

	econ.reset_to_new_game_defaults()
	bm.load_database()
	tut.call("reset_tutorial")

	var focus_targets: Array[String] = []
	tut.tutorial_focus_requested.connect(func(k: String) -> void: focus_targets.append(k))

	# Step 0 -> 1 (Welcome -> Camera Pan/Zoom)
	_assert(int(tut.get("current_step")) == 0, "Tutorial must start at step 0 (WELCOME).")
	_assert(bool(tut.call("advance_step")) and int(tut.get("current_step")) == 1, "Failed to advance to CAMERA_PAN_ZOOM.")

	# Step 1 -> 2 (Camera Pan -> Reception focus)
	_assert(bool(tut.call("notify_event", "camera_moved")) and int(tut.get("current_step")) == 2, "camera_moved did not advance step 1.")
	_assert(focus_targets.has("reception"), "Step 2 must request camera focus on reception.")

	# Step 2 -> 3 (Reception -> Onsen focus)
	_assert(bool(tut.call("advance_step")) and int(tut.get("current_step")) == 3, "Failed to advance to OBSERVE_ONSEN.")
	_assert(focus_targets.has("main_onsen"), "Step 3 must request camera focus on main_onsen.")

	# Step 3 -> 4 (Onsen -> First Revenue)
	_assert(bool(tut.call("notify_event", "onsen_used")) and int(tut.get("current_step")) == 4, "onsen_used did not advance step 3.")

	# Step 4 -> 5 (First Revenue -> Upgrade Building)
	econ.record_service_completed("service_reception", "tut_rev_1", Vector3.ZERO)
	_assert(int(tut.get("current_step")) == 5, "service_revenue_earned did not advance FIRST_REVENUE.")

	# Soft-lock check on step 5: drain coins so player cannot afford upgrade -> can_manual_next MUST become true!
	econ.spend_currency("coins", econ.get_balance("coins"), "drain", "tut_drain")
	var meta_broke: Dictionary = tut.call("get_step_meta")
	_assert(bool(meta_broke.get("can_manual_next", false)), "Soft-lock: UPGRADE_BUILDING must allow manual continue when broke!")

	# Fund & upgrade building -> advances step 5 -> 6 (Open Collection)
	econ.add_currency("coins", 1000, "fund", "tut_fund")
	bm.start_upgrade("reception", true)
	_assert(int(tut.get("current_step")) == 6, "building_upgraded did not advance UPGRADE_BUILDING.")

	# Step 6 -> 7 -> 8 -> 9 (Collection -> Quests -> Decor -> Completed)
	_assert(bool(tut.call("notify_event", "collection_opened")) and int(tut.get("current_step")) == 7, "collection_opened failed.")
	_assert(bool(tut.call("notify_event", "quests_opened")) and int(tut.get("current_step")) == 8, "quests_opened failed.")
	_assert(bool(tut.call("notify_event", "decor_placed")) and bool(tut.call("is_completed")), "decor_placed did not complete tutorial.")

	# Legacy completed save (old 8-step save with step==7, no completed key) MUST stay completed!
	tut.call("reset_tutorial")
	tut.call("load_from_save", {"state": {"tutorial": {"step": 7, "skipped": false}}})
	_assert(bool(tut.call("is_completed")), "Legacy completed save (step==7) must NOT restart tutorial!")

	# Skip tutorial works cleanly
	tut.call("reset_tutorial")
	tut.call("skip_tutorial")
	_assert(bool(tut.call("is_completed")) and bool(tut.get("skipped")), "skip_tutorial failed.")

	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL PHASE 4.5 TUTORIAL FLOW CHECKS PASSED.")
		quit(0)
	else:
		printerr("TUTORIAL FLOW FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
		quit(1)
