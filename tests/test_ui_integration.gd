extends SceneTree

## Comprehensive Verification Suite for Official Yumori UI Integration (yumori_ui/hud.tscn in MasterOnsenWorld).
## Tests:
##  1. Mounted once in master_onsen_world.tscn with demo=false; debug HudLabel hidden by default
##  2. All 10 pages (0..9) open/close cleanly, NinePatchRect used, Android Back closes popup, camera blocked when open
##  3. Stable action codes via requested(action, id): insufficient funds rejected, double-claim rejected, settings/tutorial/zones/offline work
##  4. Save & reload persistence of UI-triggered changes

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Yumori Official UI Integration Verification ===")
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

	# Isolate save directory
	var orig_dir: String = save_mgr.save_dir_path
	var orig_file: String = save_mgr.save_file_path
	var orig_bak: String = save_mgr.backup_file_path
	var orig_tmp: String = save_mgr.temp_file_path
	save_mgr.save_dir_path = "user://test_ui_saves"
	save_mgr.save_file_path = "user://test_ui_saves/save.json"
	save_mgr.backup_file_path = "user://test_ui_saves/save.bak"
	save_mgr.temp_file_path = "user://test_ui_saves/save.tmp"
	save_mgr.reset_save()

	gm.is_initialized = false
	gm.initialize_app()
	econ.reset_to_new_game_defaults()
	bm.load_database()
	rp.reset_to_defaults()
	cm.reset_to_defaults()
	qm.reset_to_defaults("2026-12-17")
	sm.reset_to_defaults()
	tut.reset_tutorial()

	var packed: PackedScene = load("res://scenes/master_world/master_onsen_world.tscn") as PackedScene
	_assert(packed != null, "Failed to load master_onsen_world.tscn.")
	if packed == null:
		_finish()
		return

	var world: MasterOnsenWorld = packed.instantiate() as MasterOnsenWorld
	root.add_child(world)
	await physics_frame
	await process_frame
	await process_frame

	# 1. Mounted once, demo=false, debug HUD hidden
	var ui: CanvasLayer = world.get_node_or_null("YumoriUI") as CanvasLayer
	_assert(ui != null, "YumoriUI missing from MasterOnsenWorld.")
	_assert(not bool(ui.get("demo")), "YumoriUI demo must be false in gameplay!")
	_assert(not world.hud_label.visible, "Dev HudLabel must be hidden by default.")

	# 2. Open & close all 10 pages + verify NinePatchRect + camera blocking + Android Back
	for p_idx: int in range(10):
		ui.call("show_page", p_idx)
		_assert(int(ui.get("page")) == p_idx and bool(ui.call("is_popup_open")), "Failed to open page %d." % p_idx)
		_assert(world.camera_rig._is_ui_modal_blocking(), "HybridCamera3D must block pan/zoom while page %d is open." % p_idx)
	var modal: Control = ui._modal_layer.get_node_or_null("ModalRoot") as Control
	var has_ninepatch: bool = false
	if modal != null:
		for ch: Node in modal.get_children():
			if ch is NinePatchRect:
				has_ninepatch = true
				break
	_assert(has_ninepatch, "Modal panel must use NinePatchRect to preserve flower corners.")

	# Android Back closes open popup cleanly
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_assert(int(ui.get("page")) == -1 and not world.camera_rig._is_ui_modal_blocking(), "Android Back did not close popup.")

	_assert(not is_quit_on_go_back() and not gm._closing, "Closing the last popup must consume Back.")

	# 3. Stable requested(action, id) + insufficient coins + valid upgrade
	var req_log: Array[String] = []
	ui.requested.connect(func(act: String, id: String) -> void: req_log.append("%s:%s" % [act, id]))

	econ.spend_currency("coins", 495, "drain", "ui_drain_1") # only 5 coins left
	_assert(not bool(ui.call("dispatch_action", "building_upgrade", "reception")), "Upgrade must fail with insufficient coins!")
	_assert(req_log.has("building_upgrade:reception"), "requested signal did not emit stable action code.")

	econ.add_currency("coins", 5000, "fund", "ui_fund_1")
	_assert(bool(ui.call("dispatch_action", "building_upgrade", "reception")), "Instant upgrade should succeed with sufficient coins.")
	_assert(bm.get_building("reception").state == BuildingData.State.ACTIVE and bm.get_building("reception").current_level == 2, "Reception did not instantly level up to 2.")
	# Bulk x10 instant upgrade works cleanly through UI action
	_assert(bool(ui.call("dispatch_action", "building_upgrade_bulk", "reception", "x10")), "Bulk x10 upgrade via UI failed.")
	_assert(bm.get_building("reception").current_level == 12, "Reception did not reach Lv.12 after x10 bulk upgrade.")

	# 4. Staff upgrade via UI (requires hearts, not coins!)
	_assert(not bool(ui.call("dispatch_action", "staff_upgrade", "staff_cat_tea")), "Staff upgrade must fail when lacking hearts!")
	econ.add_currency("hearts", 5000, "fund_hearts", "ui_fund_h1")
	_assert(bool(ui.call("dispatch_action", "staff_upgrade", "staff_cat_tea")), "Staff upgrade via UI failed.")
	_assert(int(sm.get_staff("staff_cat_tea")["level"]) == 2, "Cat staff did not level up to 2.")

	# 5. Collection one-time claim via UI
	cm.record_animal_visit("capybara")
	_assert(bool(ui.call("dispatch_action", "collection_claim", "capybara")), "First collection claim failed.")
	_assert(not bool(ui.call("dispatch_action", "collection_claim", "capybara")), "Duplicate collection claim succeeded!")

	# 6. Quest & Achievement one-time claim via UI
	qm.notify_event("animal_visited", {"species_id": "capybara"})
	_assert(bool(ui.call("dispatch_action", "quest_prog_claim", "prog_first_guest")), "First quest claim failed.")
	_assert(not bool(ui.call("dispatch_action", "quest_prog_claim", "prog_first_guest")), "Duplicate quest claim succeeded!")

	# 7. Offline one-time claim via UI
	off.last_active_unix = 4000000
	off.evaluate_offline_progress(4007200)
	var c_pre_off: int = econ.get_balance("coins")
	_assert(bool(ui.call("dispatch_action", "offline_claim", "offline")), "First offline claim failed.")
	_assert(econ.get_balance("coins") > c_pre_off, "Offline claim did not credit coins.")
	_assert(not bool(ui.call("dispatch_action", "offline_claim", "offline")), "Duplicate offline claim succeeded!")

	# 8. Settings & Tutorial & Zone Unlock via UI
	_assert(bool(ui.call("dispatch_action", "setting_fps", "setting_fps")), "FPS toggle failed.")
	_assert(bool(ui.call("dispatch_action", "setting_reduced_motion", "setting_reduced_motion")), "Reduced motion toggle failed.")
	_assert(bool(ui.call("dispatch_action", "setting_music", "setting_music", 0.45)), "Music slider failed.")
	_assert(bool(ui.call("dispatch_action", "tutorial_next", "next")), "Tutorial advance failed.")
	_assert(int(tut.current_step) == 1, "Tutorial step did not advance to 1.")
	_assert(not bool(ui.call("dispatch_action", "zone_unlock", "zone_northwest")), "Locked zone with unmet requirements unlocked!")

	# Standardized unit formatting check (99999, 100k, 1m, 1b, 1t)
	_assert(ui.fmt_num(99999) == "99999" and ui.fmt_num(100000) == "100k" and ui.fmt_num(1500000) == "1.5m", "fmt_num unit abbreviation mismatch.")

	# 9. Save & reload roundtrip
	_assert(gm.save_current_state(), "Save after UI actions failed.")
	gm.is_initialized = false
	gm.initialize_app()
	_assert(set_mgr.fps_limit == 30 and set_mgr.reduced_motion and absf(set_mgr.music_volume - 0.45) < 0.02, "UI settings not restored after reload.")
	_assert(int(tut.current_step) == 1, "Tutorial step not restored after reload.")

	# Restore FPS & clean up
	set_mgr.set_fps_limit(60)
	world.queue_free()
	await process_frame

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
		print("ALL OFFICIAL YUMORI UI INTEGRATION CHECKS PASSED.")
	else:
		printerr("UI INTEGRATION FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
	# The original save paths may already be restored. Never write test state there.
	var gm := get_root().get_node("GameManager")
	gm.is_initialized = false
	gm.request_shutdown(int(not _failures.is_empty()))
