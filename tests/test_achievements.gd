extends SceneTree

## D5.5.4 medals, including the original 3.8b achievements.
const HUD := preload("res://scripts/a2/concept_hud.gd")
var gm: Node
var save: Node
var qm: Node
var econ: Node
var rp: Node
var signals_seen := 0
var nested := false
var checks := 0

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== D5.5.4 Achievements ===")
	qm = root.get_node("QuestManager")
	econ = root.get_node("EconomyManager")
	gm = root.get_node("GameManager")
	save = root.get_node("SaveManager")
	rp = root.get_node("ResortProgressionManager")
	save.save_dir_path = "user://test_medals_%d" % Time.get_ticks_usec()
	save.save_file_path = save.save_dir_path + "/medals.json"
	save.backup_file_path = save.save_dir_path + "/medals.bak"
	save.temp_file_path = save.save_dir_path + "/medals.tmp"
	gm.initialize_app()
	econ.set_process(false)
	_assert(qm != null and econ != null, "Missing QuestManager or EconomyManager.")
	if qm == null or econ == null:
		_finish()
		return

	econ.reset_to_new_game_defaults()
	qm.reset_to_defaults("2026-12-17")

	# Cannot claim uncompleted achievement
	_assert(not qm.claim_reward("achievement", "ach_guests_100"), "Uncompleted achievement allowed claim!")

	# Trigger 100 guests, 1000 coins, 20 species, 9 zones
	econ.stats.total_guests_served = 100
	econ.stats.total_revenue_coins = 1000
	qm.notify_event("service_completed")
	qm.notify_event("coins_earned")
	var collection := root.get_node("AnimalCollectionManager")
	for species: String in GuestAnimationManifest.get_all_species_ids():
		collection.record_animal_visit(species)
	var zones: Array = []
	for zone: Dictionary in rp.get_all_zones():
		zones.append(zone.zone_id)
	rp.load_from_save({"state":{"progression":{"unlocked_zones":zones}}})
	qm.notify_event("zone_unlocked", {"unlocked_count": zones.size()})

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

	_test_assets_and_legacy()
	_test_transaction()
	_test_thresholds()
	await _test_ui()
	_finish()


func _reload() -> void:
	gm.is_initialized = false
	gm.initialize_app()


func _medal(id: String) -> Dictionary:
	return qm.export_save_data().achievements["ach_" + id]


func _test_assets_and_legacy() -> void:
	var art := {}
	var total := 0
	var medals: Array = qm.get_achievements()
	_assert(medals.size() == 16, "16 medals")
	for medal: Dictionary in medals:
		var tex := load(medal.icon) as Texture2D
		var source := Image.new()
		source.load_png_from_buffer(FileAccess.get_file_as_bytes(medal.icon))
		_assert(tex != null and tex.get_size() == Vector2(source.get_size()) and source.detect_alpha() != Image.ALPHA_NONE, medal.id)
		art[medal.icon] = true
	for medal: Dictionary in medals.slice(8):
		total += int(medal.reward_gems)
	_assert(art.size() == 16 and total == 130, "unique art and 130 new gems")
	var old: Dictionary = qm.export_save_data()
	for medal: Dictionary in medals.slice(8):
		old.achievements.erase(medal.id)
	old.achievements.ach_upgrades_10.progress = 7
	old.featured_achievement_id = "bad-id"
	var state: Dictionary = save.get_section("state")
	state.quests = old
	state.erase("building_upgrade_actions")
	state.economy.statistics.total_guests_served = 50000
	var wallet: int = econ.get_balance("gems")
	_assert(save.save_game(), "old save")
	qm.quest_completed.connect(_count_completion)
	_reload()
	_assert(signals_seen == 0 and econ.get_balance("gems") == wallet, "silent migration")
	qm.quest_completed.disconnect(_count_completion)
	_assert(_medal("guests_100").claimed and not qm.claim_reward("achievement","ach_guests_100"), "legacy claim")
	_assert(_medal("upgrades_10").progress == 7 and root.get_node("BuildingManager").upgrade_actions == 7, "legacy progress")
	_assert(_medal("onsen_paradise").completed and not _medal("onsen_paradise").claimed, "absolute catch-up")
	_assert(qm.featured_achievement_id == "" and not qm.set_featured_achievement("ach_master_crane"), "invalid or locked pin")
	var stored: Dictionary = JSON.parse_string(JSON.stringify(old))
	_assert(qm.get_daily_quests() == stored.daily, "daily retained")
	_assert(qm.export_save_data().progression == stored.progression, "progression retained")
	var bm := root.get_node("BuildingManager")
	econ.add_currency("coins", 100000, "test")
	_assert(bm.upgrade_bulk("reception", 10) == 10 and _medal("upgrades_10").progress == 8, "bulk remains one purchase")


func _count_completion(_category: String, _id: String) -> void:
	signals_seen += 1


func _count_currency(_a: String, _b: int, _c: int, _d: String) -> void:
	signals_seen += 1
	nested = nested or qm.claim_reward("achievement", "ach_guests_500")


func _test_transaction() -> void:
	econ.reset_to_new_game_defaults()
	econ.stats.total_guests_served = 500
	qm.reset_to_defaults()
	rp.resort_level = 29
	rp.resort_exp = rp.get_exp_required() - 1
	qm.sync_achievements()
	var before: Dictionary = qm.export_save_data()
	var wallet: Dictionary = econ.export_save_data()
	var cache: Dictionary = save.get_data().duplicate(true)
	var xp: int = rp.resort_exp
	var path: String = save.temp_file_path
	save.temp_file_path = save.save_dir_path + "/missing/test.tmp"
	econ.currency_changed.connect(_count_currency)
	qm.quest_completed.connect(_count_completion)
	var id := "ach_guests_100"
	_assert(not qm.claim_reward("achievement", id), "disk error")
	save.temp_file_path = path
	_assert(signals_seen == 0 and qm.export_save_data() == before, "no success signals or staged level medal")
	_assert(econ.export_save_data() == wallet and rp.resort_level == 29 and rp.resort_exp == xp, "wallet and XP rollback")
	_assert(save.get_data() == cache, "cached save rollback")
	var snap: Dictionary = econ.capture_transaction_snapshot()
	econ.add_currency_bn_silent("gems", BigNumber.from_int(1), "test", "qgems:achievement:ach_guests_100:once")
	var pre_coins: int = econ.get_balance("coins")
	_assert(not qm.claim_reward("achievement", id) and econ.get_balance("coins") == pre_coins, "second currency rejected")
	econ.restore_transaction_snapshot(snap)
	_assert(qm.claim_reward("achievement", id) and not qm.claim_reward("achievement", id), "retry and double tap")
	_assert(not nested and signals_seen >= 3 and rp.resort_level == 30, "re-entry and committed signals")
	econ.currency_changed.disconnect(_count_currency)
	qm.quest_completed.disconnect(_count_completion)
	_reload()
	_assert(_medal("ryokan_owner").completed and not qm.claim_reward("achievement", id), "XP milestone and claim persisted")


func _test_thresholds() -> void:
	qm.reset_to_defaults()
	var bm := root.get_node("BuildingManager")
	var staff := root.get_node("StaffManager")
	var att := root.get_node("AttendanceManager")
	var shop := root.get_node("ShopManager")
	var levels: Dictionary = staff.export_save_data()
	var last: String = levels.keys().back()
	for entry: Dictionary in levels.values():
		entry.level = 20
		entry.mastery_rank = 3
	levels[last].level = 19
	levels[last].mastery_rank = 2
	staff.load_from_save({"state":{"staff":levels}})
	for building: BuildingData in bm.get_all_buildings():
		building.state = BuildingData.State.ACTIVE
	var final_building: BuildingData = bm.get_all_buildings().back()
	final_building.state = BuildingData.State.AVAILABLE
	bm.upgrade_actions = 10
	econ.stats.total_revenue_coins = 10000
	econ.stats.total_guests_served = 49999
	shop.clock_override_unix = 1893456000
	att.load_from_save({"state":{"attendance":{"cycle_id":1, "claimed_count":29}}})
	qm.sync_achievements()
	qm.notify_event("animal_visited", {"amount": 50})
	qm.notify_event("service_completed", {"amount": 50})
	_assert(_medal("onsen_paradise").progress == 49999, "no spawn or event inflation")
	_assert(_medal("perfect_village").progress == 17 and _medal("elite_staff").progress == 6, "17 active, six distinct staff")
	_assert(_medal("master_crane").progress == 20 and _medal("loyal_friend").progress == 29, "pre-threshold")
	levels[last].level = 20
	levels[last].mastery_rank = 3
	staff.load_from_save({"state":{"staff":levels}})
	staff.staff_leveled_up.emit(last, 20)
	staff.staff_mastery_changed.emit(last, 3, 0.0)
	_assert(_medal("master_crane").completed and _medal("elite_staff").completed, "21 ranks and seven Lv20")
	final_building.state = BuildingData.State.ACTIVE
	qm.notify_event("building_constructed")
	for n: int in [50000,50001]:
		econ.stats.total_guests_served = n
		qm.notify_event("service_completed")
		_assert(_medal("onsen_paradise").completed and _medal("onsen_paradise").progress == 50000, "service cap")
	_assert(att.claim_today().ok and att.get_total_stamps() == 30 and _medal("loyal_friend").completed, "day 30")
	_assert(save.get_section("state").quests.achievements.ach_loyal_friend.completed, "day 30 stored in same transaction")
	shop.clock_override_unix += 86400
	_assert(att.claim_today().ok and att.get_total_stamps() == 31 and not att.claim_today().ok, "day 31 once")
	_reload()
	_assert(att.get_total_stamps() == 31 and _medal("loyal_friend").completed, "cycle reload")
	for entry: Dictionary in levels.values():
		entry.mastery_rank = 6
	levels[last].mastery_rank = 5
	staff.load_from_save({"state":{"staff":levels}})
	qm.sync_achievements()
	_assert(_medal("legendary_sun").progress == 41 and _medal("yumori_spirit").progress == 14, "14 other medals")
	levels[last].mastery_rank = 6
	staff.load_from_save({"state":{"staff":levels}})
	staff.staff_mastery_changed.emit(last, 6, 0.0)
	_assert(_medal("yumori_spirit").completed and qm.get_unlocked_title() == "Linh hồn Yumori", "15 unclaimed unlock title")
	for medal: Dictionary in qm.get_achievements():
		_assert(medal.completed and not medal.claimed, medal.id + " complete without claim")
	_assert(qm.set_featured_achievement("ach_yumori_spirit"), "pin")
	_reload()
	_assert(qm.featured_achievement_id == "ach_yumori_spirit", "pin persisted")
	_assert(qm.set_featured_achievement(""), "unpin")
	_reload()
	_assert(qm.featured_achievement_id == "" and qm.get_unlocked_title() != "", "unpin persisted")


func _test_ui() -> void:
	var hud := HUD.new()
	hud.demo = false
	root.add_child(hud)
	await process_frame
	hud.show_page(0)
	hud.find_child("ChooseMedal", true, false).pressed.emit()
	for safe: Rect2i in [Rect2i(0,0,720,1280), Rect2i(0,64,720,1472), Rect2i(0,0,540,1200)]:
		var viewport := Vector2i(safe.size.x, safe.end.y + safe.position.y)
		hud.set_layout_simulation_override(Vector2(viewport), viewport, safe)
		hud.refresh(root)
		for i in 4:
			await process_frame
		var grid := hud.find_child("MedalGrid", true, false) as GridContainer
		_assert(grid.get_child_count() == 16 and grid.columns == (3 if viewport.x < 600 else 4), "grid " + str(viewport))
		_assert(hud._live_refs.modal_title.text == "Huy chương • 16/16" and hud._live_refs.medal_dot.visible, "count and dot")
		var sc: ScrollContainer = hud._active_scroll
		sc.scroll_vertical = 9999
		await process_frame
		_assert(sc.scroll_vertical > 0 and Rect2(safe).encloses(sc.get_global_rect()), "scroll and safe area " + str(viewport))
		var offset := sc.scroll_vertical
		hud.find_child("ach_yumori_spirit", true, false).pressed.emit()
		for i in 4:
			await process_frame
		var detail := hud.find_child("MedalDetail", true, false) as Control
		print("Detail ", detail.get_global_rect(), " safe ", safe, " progress ", hud._live_refs.medal_value.text)
		_assert(Rect2(safe).encloses(detail.get_global_rect()) and hud._live_refs.medal_value.text == "15 / 15", "detail inside safe area")
		root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		for i in 4:
			await process_frame
		_assert(hud.page == 5 and hud._medal_detail_id == "" and hud._active_scroll.scroll_vertical == offset, "Back and restore scroll")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_assert(hud.page == -1, "Back closes page")
	# Reproduce a pair of live unlocks with no pre-existing pending rewards.
	qm.reset_to_defaults()
	econ.reset_to_new_game_defaults()
	hud.show_page(5)
	_assert(not hud._live_refs.medal_dot.visible, "no dot for locked medals")
	econ.stats.total_guests_served = 500
	qm.notify_event("service_completed")
	await process_frame
	await process_frame
	_assert(hud._medal_toasts.size() == 2 and hud._medal_toasts.front().id == "ach_guests_100", "FIFO unlocks")
	_assert(hud._medal_banner.visible and hud._live_refs.medal_dot.visible, "toast and dot after refresh")
	hud.find_child("ach_guests_100", true, false).pressed.emit()
	var temp_path := str(save.temp_file_path)
	save.temp_file_path = save.save_dir_path + "/missing/ui.tmp"
	hud.find_child("ClaimMedal", true, false).pressed.emit()
	save.temp_file_path = temp_path
	await process_frame
	await process_frame
	_assert(hud._toast_text.is_empty() and not _medal("guests_100").claimed, "failed tap has no success UI")
	hud.find_child("ClaimMedal", true, false).pressed.emit()
	await process_frame
	await process_frame
	_assert(_medal("guests_100").claimed and hud.find_child("ClaimMedal", true, false).disabled, "retry updates detail")
	hud.find_child("PinMedal", true, false).pressed.emit()
	hud.show_page(0)
	_assert(hud.profile_data.featured_achievement.id == "ach_guests_100", "profile shows pinned art")
	hud.show_page(5)
	_assert(hud.find_child("ClaimedTick", true, false) != null and hud.find_child("ClaimDot", true, false) != null, "tick and pending badge")
	_assert(qm.claim_reward("achievement", "ach_guests_500"), "final pending claim")
	await process_frame
	await process_frame
	_assert(not hud._live_refs.medal_dot.visible, "trophy dot cleared")
	await create_timer(3.1).timeout
	_assert(hud._medal_toasts.size() == 1 and hud._medal_toasts.front().id == "ach_guests_500", "second toast after 3 seconds")
	await create_timer(3.1).timeout
	_assert(hud._medal_toasts.is_empty() and hud._medal_banner == null, "toast queue drained")
	hud.queue_free()
	await process_frame


func _assert(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("D5.5.4 PASS ", checks)
	else:
		printerr("ACHIEVEMENTS FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
	gm.request_shutdown(int(not _failures.is_empty()))
