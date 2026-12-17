extends SceneTree

## Phase 4.0 End-to-End Core Gameplay Integration Test (Phase 3.3 -> 4.0):
## Guest arrives -> completes service -> earns revenue -> upgrades building -> unlocks zone
## -> gains EXP -> discovers animal -> completes quest & claims reward -> saves & reloads
## -> evaluates & claims offline earnings -> verifies UIIntegrationAPI, Settings & Tutorial.

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Yumori Phase 3.3 -> 4.0 End-to-End Core Gameplay Verification ===")
	var root: Window = get_root()
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var gm: Node = root.get_node_or_null("GameManager")
	var econ: Node = root.get_node_or_null("EconomyManager")
	var bm: Node = root.get_node_or_null("BuildingManager")
	var rp: Node = root.get_node_or_null("ResortProgressionManager")
	var off: Node = root.get_node_or_null("OfflineProgressManager")
	var cm: Node = root.get_node_or_null("AnimalCollectionManager")
	var qm: Node = root.get_node_or_null("QuestManager")
	var sm: Node = root.get_node_or_null("StaffManager")
	var set_mgr: Node = root.get_node_or_null("SettingsManager")
	var tut: Node = root.get_node_or_null("TutorialManager")

	for n_name: String in ["SaveManager", "GameManager", "EconomyManager", "BuildingManager", "ResortProgressionManager", "OfflineProgressManager", "AnimalCollectionManager", "QuestManager", "StaffManager", "SettingsManager", "TutorialManager"]:
		_assert(root.get_node_or_null(n_name) != null, "Missing autoload: %s" % n_name)
	if not _failures.is_empty():
		_finish()
		return

	# Isolate save directory
	var orig_dir: String = save_mgr.save_dir_path
	var orig_file: String = save_mgr.save_file_path
	var orig_bak: String = save_mgr.backup_file_path
	var orig_tmp: String = save_mgr.temp_file_path
	save_mgr.save_dir_path = "user://test_core_e2e"
	save_mgr.save_file_path = "user://test_core_e2e/save.json"
	save_mgr.backup_file_path = "user://test_core_e2e/save.bak"
	save_mgr.temp_file_path = "user://test_core_e2e/save.tmp"
	save_mgr.reset_save()

	gm.is_initialized = false
	gm.initialize_app()

	# Reset all managers to clean state for deterministic E2E flow
	econ.reset_to_new_game_defaults()
	bm.load_database()
	rp.reset_to_defaults()
	cm.reset_to_defaults()
	qm.reset_to_defaults("2026-12-17")
	sm.reset_to_defaults()
	tut.reset_tutorial()

	# 1. Guest arrives, discovers species, completes Tea House service -> Coins + EXP + Staff EXP + Quest
	_assert(cm.record_animal_visit("shiba"), "Shiba first visit should discover species.")
	tut.complete_step_if_current(tut.Step.WELCOME)
	tut.complete_step_if_current(tut.Step.OBSERVE_FIRST_GUEST)

	var coins_0: int = econ.get_balance("coins")
	var earned: int = econ.record_service_completed("service_tea_house", "e2e_v1", Vector3.ZERO)
	_assert(earned == 15 and econ.get_balance("coins") == coins_0 + 15, "Tea House service should pay 15 Coins.")
	_assert(rp.resort_exp > 0 or rp.resort_level > 1, "Service completion must grant Resort EXP.")
	_assert(int(sm.get_staff("staff_cat_tea")["exp"]) > 0, "Service completion must grant Staff EXP.")

	# 2. Upgrade building (Reception) -> triggers quest + EXP
	_assert(bm.start_upgrade("reception", true), "Reception upgrade failed.")
	_assert(bm.get_building("reception").current_level == 2, "Reception level should be 2.")

	# 3. Claim progression quest rewards (prog_first_guest, prog_first_service, prog_first_upgrade)
	_assert(qm.claim_reward("progression", "prog_first_guest"), "Failed to claim prog_first_guest.")
	_assert(qm.claim_reward("progression", "prog_first_service"), "Failed to claim prog_first_service.")
	_assert(qm.claim_reward("progression", "prog_first_upgrade"), "Failed to claim prog_first_upgrade.")

	# 4. Unlock zone_northwest
	rp.add_exp(400)
	for i: int in range(12):
		econ.record_service_completed("service_main_onsen", "e2e_onsen_%d" % i)
	econ.add_currency("coins", 500, "e2e_fund", "e2e_fund_1")
	_assert(rp.unlock_zone("zone_northwest"), "Failed to unlock zone_northwest.")

	# 5. Update settings & advance tutorial
	set_mgr.set_fps_limit(30)
	set_mgr.set_language("vi")
	set_mgr.set_reduced_motion(true)
	tut.skip_tutorial()
	_assert(tut.is_completed() and tut.skipped, "Tutorial skip failed.")

	# 6. Check UIIntegrationAPI view-models
	var hud_vm: Dictionary = UIIntegrationAPI.get_hud_view_model(root)
	var bld_vm: Dictionary = UIIntegrationAPI.get_building_details(root, "reception")
	var prof_vm: Dictionary = UIIntegrationAPI.get_resort_profile_view_model(root)
	var col_vm: Dictionary = UIIntegrationAPI.get_collection_view_model(root)
	var q_vm: Dictionary = UIIntegrationAPI.get_quests_view_model(root)
	_assert(int(hud_vm["coins"]) == econ.get_balance("coins"), "HUD view-model coins mismatch.")
	_assert(int(bld_vm["level"]) == 2, "Building details view-model level mismatch.")
	_assert(int(prof_vm["zones_unlocked"]) >= 7, "Resort profile view-model zones mismatch.")
	_assert(int(col_vm["discovered"]) == 1, "Collection view-model discovered mismatch.")
	_assert((q_vm["daily"] as Array).size() == 3, "Quest view-model daily count mismatch.")

	# 7. Save, simulate app close & cold reopen 2 hours later -> claim offline earnings -> verify full state!
	var saved_coins: int = econ.get_balance("coins")
	var saved_lvl: int = rp.resort_level
	off.last_active_unix = 3000000
	_assert(gm.save_current_state(), "GameManager.save_current_state() failed.")

	# Wipe in-memory state and reload from disk
	gm.is_initialized = false
	gm.initialize_app()
	_assert(econ.get_balance("coins") == saved_coins, "Coins not restored after restart.")
	_assert(bm.get_building("reception").current_level == 2, "Building level not restored after restart.")
	_assert(rp.resort_level == saved_lvl and rp.is_zone_unlocked("zone_northwest"), "Progression/zones not restored.")
	_assert(cm.is_discovered("shiba"), "Animal collection not restored.")
	_assert(set_mgr.fps_limit == 30 and set_mgr.language == "vi" and set_mgr.reduced_motion, "Settings not restored.")
	_assert(tut.is_completed(), "Tutorial progress not restored.")

	# Offline earnings after 2h away
	off.last_active_unix = 3000000
	var off_sum: Dictionary = off.evaluate_offline_progress(3007200)
	_assert(bool(off_sum["eligible"]) and int(off_sum["estimated_coins"]) > 0, "Offline summary should grant coins after 2h.")
	var paid_off: int = off.claim_offline_rewards(false)
	_assert(paid_off > 0 and econ.get_balance("coins") == saved_coins + paid_off, "Offline reward claim failed.")

	# Restore Engine.max_fps and clean up isolated test saves
	set_mgr.set_fps_limit(60)
	for p: String in [save_mgr.save_file_path, save_mgr.backup_file_path, save_mgr.temp_file_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var abs_d: String = ProjectSettings.globalize_path(save_mgr.save_dir_path)
	if DirAccess.dir_exists_absolute(abs_d):
		DirAccess.remove_absolute(abs_d)
	save_mgr.save_dir_path = orig_dir
	save_mgr.save_file_path = orig_file
	save_mgr.backup_file_path = orig_bak
	save_mgr.temp_file_path = orig_tmp

	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL CORE GAMEPLAY E2E CHECKS PASSED.")
		quit(0)
	else:
		printerr("CORE GAMEPLAY E2E FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
		quit(1)
