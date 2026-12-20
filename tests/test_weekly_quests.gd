extends SceneTree

const HUD := preload("res://scripts/a2/concept_hud.gd")
const Weekly := preload("res://scripts/systems/weekly_quests.gd")
var qm: Node
var gm: Node
var shop: Node
var att: Node
var save: Node
var econ: Node
var checks := 0
var failed := 0
var commits := 0
var nested := false
var monday := Time.get_unix_time_from_datetime_string("2026-12-28T00:00:00")


func _init() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error("FAILED " + label)


func _run() -> void:
	qm = root.get_node("QuestManager")
	gm = root.get_node("GameManager")
	shop = root.get_node("ShopManager")
	att = root.get_node("AttendanceManager")
	save = root.get_node("SaveManager")
	econ = root.get_node("EconomyManager")
	save.save_dir_path = "user://weekly_%d" % Time.get_ticks_usec()
	save.save_file_path = save.save_dir_path + "/test.json"
	save.temp_file_path = save.save_dir_path + "/test.tmp"
	save.backup_file_path = save.save_dir_path + "/test.bak"
	shop.clock_override_unix = monday
	gm.initialize_app()
	econ.set_process(false)
	_vectors()
	_events()
	_transactions()
	_rollover()
	await _ui()
	gm.is_initialized = false
	print("Weekly checks %d, failed %d" % [checks, failed])
	gm.request_shutdown(int(failed > 0))


func _vectors() -> void:
	var jump := Weekly.new()
	jump.advance(monday)
	jump.record("stamp_claimed", 2)
	check(jump.score() == 20 and not jump.has_reward(), "below first threshold")
	jump.record("service_completed", 600)
	check(jump.score() == 60 and jump.view().chests.filter(func(c): return c.available).size() == 2, "one event crosses two thresholds")
	# Supplied test_cases.json in service, daily, stamp, upgrade order.
	for v: Array in [[100,3,1,0,30,1], [600,3,2,0,75,2], [100,7,3,0,80,2], [600,7,3,0,105,3], [600,7,3,5,120,3]]:
		var week := Weekly.new()
		week.advance(monday)
		week.record("service_completed", v[0])
		week.record("daily_completed", v[1])
		week.record("stamp_claimed", v[2])
		week.record("building_upgraded", v[3])
		var vm := week.view()
		check(vm.points == v[4], "score " + str(v))
		check(vm.chests.filter(func(c): return c.available).size() == v[5], "chests " + str(v))
		week.record("daily_completed", 10)
		week.record("service_completed", 600)
		check(week.score() <= 120, "idempotent points")
	for chest: Dictionary in qm.weekly.config.chests:
		var threshold := int(chest.threshold)
		check(not qm.weekly.available(chest, threshold - 1), "below " + chest.id)
		check(qm.weekly.available(chest, threshold), "exact " + chest.id)
		check(qm.weekly.available(chest, threshold + 1), "above " + chest.id)
	check(qm.weekly.config.assets.size() == 9, "art count")
	for path: String in qm.weekly.config.assets.values():
		var texture := load(path) as Texture2D
		var source := Image.new()
		source.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
		var imported := texture.get_image()
		source.convert(Image.FORMAT_RGBA8)
		imported.convert(Image.FORMAT_RGBA8)
		check(source.get_size() == imported.get_size() and source.get_data() == imported.get_data(), "RGBA " + path)


func _events() -> void:
	econ.stats.total_guests_served = 5000
	qm.load_from_save({"state":{"quests":{"day_key":"2020-01-01"}}})
	qm.sync_achievements()
	check(qm.weekly.state.progress.is_empty(), "legacy save starts empty")
	qm.notify_event("guest_spawned")
	econ.add_currency("coins", 10000000, "offline")
	check(qm.weekly.state.progress.is_empty(), "no spawn or offline")
	var building := root.get_node("BuildingManager")
	var bid: String = building.get_quick_upgrade_quote().building_id
	check(building.upgrade_bulk(bid, "X10") == 10, "bulk succeeds")
	check(qm.weekly.state.progress.renovate == 1, "one bulk action")
	qm.reset_to_defaults()
	qm._active_dailies.clear()
	for i: int in 3:
		qm._active_dailies.append({"id":"fixture%d" % i, "event":"service_completed", "target":1, "completed":false, "claimed":false})
	var initial_disk := FileAccess.get_file_as_bytes(save.save_file_path)
	econ.record_service_completed("service_main_onsen", "weekly_visit")
	econ.record_service_completed("service_main_onsen", "weekly_visit")
	check(qm.weekly.state.progress.welcome == 1 and qm.weekly.state.progress.busy == 1, "one paid visit")
	check(qm.weekly.state.progress.steady == 3 and qm.weekly.score() == 15, "three unclaimed daily completions")
	qm._active_dailies[0].completed = false
	qm.notify_event("service_completed", {"amount": 99})
	check(qm.weekly.state.progress.steady == 3 and qm.weekly.score() == 30, "dedupe date + ID")
	check(econ.is_dirty() and initial_disk == FileAccess.get_file_as_bytes(save.save_file_path), "service dirty without disk write")
	var temp: String = save.temp_file_path
	save.temp_file_path = save.save_dir_path + "/missing/stamp.tmp"
	check(not att.claim_today().ok and not qm.weekly.state.progress.has("stamps"), "stamp rollback")
	save.temp_file_path = temp
	check(att.claim_today().ok and not att.claim_today().ok, "stamp retry once")
	check(save.load_game().state.quests.weekly.progress.stamps == 1, "stamp saved in same commit")
	att.stamp_claimed.emit(1, 1, [], "replay")
	check(qm.weekly.state.progress.stamps == 1, "stamp signal ignored")
	shop.clock_override_unix += 2 * Weekly.DAY
	qm.ensure_daily_quests()
	check(att.claim_today().ok and qm.weekly.state.progress.stamps == 2, "nonconsecutive stamps")
	check(qm.weekly.state.progress.welcome == 100, "daily reset keeps weekly")
	qm.notify_event("service_completed", {"amount": 500})
	qm.weekly.record("daily_completed", 7)
	qm.weekly.record("building_upgraded", 5)
	check(qm.weekly.score() == 120, "all tasks")
	check(gm.save_current_state(), "snapshot")
	var before: Dictionary = qm.weekly.state.duplicate(true)
	qm.load_from_save(save.load_game())
	check(qm.weekly.state == before, "reload no replay")


func _claim(id: String) -> Dictionary:
	return qm.claim_weekly_chest(id, qm.weekly.state.week_key, qm.preview_weekly_chest(id).quote_sig)


func _transactions() -> void:
	var rp := root.get_node("ResortProgressionManager")
	var xp: int = rp.resort_exp
	var revenue: int = econ.stats.total_revenue_coins
	var key: String = qm.weekly.state.week_key
	var quote: Dictionary = qm.preview_weekly_chest("sakura")
	check(quote.items[0].amount_bn.eq(econ.get_income_per_second_bn().mul_float(900)), "unbuffed quote")
	var bm := root.get_node("BuildingManager")
	check(bm.upgrade_bulk(bm.get_quick_upgrade_quote().building_id, 1) == 1, "change base income")
	xp = rp.resort_exp
	check(qm.claim_weekly_chest("sakura", key, quote.quote_sig).stale, "stale rejected")
	quote = qm.preview_weekly_chest("sakura")
	var ticket := "ticket_heart_15m"
	shop._inventory[ticket] = shop.max_inventory_stack
	var wallet: Dictionary = econ.export_save_data()
	check(not _claim("sakura").ok and econ.export_save_data() == wallet, "full inventory")
	shop._inventory.erase(ticket)
	var temp: String = save.temp_file_path
	var cache: Dictionary = save.get_data().duplicate(true)
	var inventory: Dictionary = shop.capture_transaction_snapshot()
	qm.weekly_chest_claimed.connect(func(_key: String, _id: String, _items: Array) -> void:
		commits += 1
		nested = nested or _claim("cypress").ok
	)
	save.temp_file_path = save.save_dir_path + "/missing/chest.tmp"
	check(not _claim("sakura").ok, "disk failure")
	check(commits == 0 and qm.weekly.state.claimed.is_empty(), "no signals or claims")
	check(econ.export_save_data() == wallet and inventory == shop.capture_transaction_snapshot(), "wallet and ticket rollback")
	check(save.get_data() == cache, "cache rollback")
	save.temp_file_path = temp
	var coins: BigNumber = econ.get_balance_bn("coins")
	check(_claim("sakura").ok and not nested and commits == 1, "independent retry, nested blocked")
	check(econ.get_balance_bn("coins").eq(coins.add(quote.items[0].amount_bn)), "exact credit")
	check(not _claim("sakura").ok and shop.get_ticket_count(ticket) == 1, "double tap and no auto-use")
	var disk: Dictionary = save.load_game()
	qm.load_from_save(disk)
	shop.load_from_save(disk)
	check(not _claim("sakura").ok and shop.get_ticket_count(ticket) == 1, "immediate reload")
	var gems: int = econ.get_balance("gems")
	check(_claim("sunrise").ok and econ.get_balance("gems") == gems + 5 and shop.get_ticket_count("ticket_gold_1h") == 1, "gems and gold ticket")
	check(xp == rp.resort_exp and revenue == econ.stats.total_revenue_coins, "no XP or service revenue")
	check(qm.weekly.score() == 120 and qm.weekly.has_reward(), "points retained")


func _rollover() -> void:
	var key: String = qm.weekly.state.week_key
	var quote: String = qm.preview_weekly_chest("cypress").quote_sig
	var coins: BigNumber = econ.get_balance_bn("coins")
	shop.clock_override_unix = monday + Weekly.WEEK - 1
	check(qm.get_weekly_view().week_key == key, "year boundary within week")
	shop.clock_override_unix += 1
	root.get_node("EventBus").app_paused.emit(false)
	check(qm.weekly.state.week_key == "2027-01-04" and qm.weekly.score() == 0, "Monday UTC resume")
	check(qm.claim_weekly_chest("cypress", key, quote).expired and coins.eq(econ.get_balance_bn("coins")), "expired no auto award")
	var future: Dictionary = qm.export_save_data()
	shop.clock_override_unix = monday
	shop._highest_seen_unix = monday
	qm.load_from_save({"state": {"quests": future}})
	qm.notify_event("service_completed")
	check(qm.weekly.state.week_key == "2027-01-04" and qm.weekly.state.progress.busy == 1, "rollback blocked")
	shop.clock_override_unix = monday + Weekly.WEEK * 4
	qm.notify_event("building_upgraded")
	check(qm.weekly.state.week_key == "2027-01-25" and qm.weekly.state.progress.renovate == 1 and not qm.weekly.state.progress.has("busy"), "skip empty weeks")


func _frames() -> void:
	for i in 6:
		await process_frame


func _capture(label: String) -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://weekly_" + label + ".png")


func _ui() -> void:
	qm.weekly.record("service_completed", 600)
	qm.weekly.record("daily_completed", 7)
	qm.weekly.record("stamp_claimed", 2)
	qm.weekly.record("building_upgraded", 5)
	var hud := HUD.new()
	hud.demo = false
	root.add_child(hud)
	await _frames()
	hud.show_page(4)
	hud.find_child("WeeklyTab", true, false).pressed.emit()
	await _frames()
	for safe: Rect2i in [Rect2i(0,0,720,1280), Rect2i(0,64,720,1472)]:
		var viewport := Vector2i(720, safe.end.y + safe.position.y)
		root.size = viewport
		hud.set_layout_simulation_override(Vector2(viewport), viewport, safe)
		hud.refresh(root)
		await _frames()
		var sc: ScrollContainer = hud._active_scroll
		check(hud.find_child("WeeklyRows", true, false).get_child_count() == 6, "six rows")
		check(Rect2(safe).encloses(sc.get_global_rect()), "safe scroll")
		check(hud.find_child("WeeklyBar", true, false).value == 100 and hud.quests_vm.weekly.points == 120, "bar clamp")
		check(hud._live_refs.weekly_dot.visible, "nav dot")
		await _capture("tasks%d" % viewport.y)
		sc.scroll_vertical = 9999
		await _frames()
		var offset := sc.scroll_vertical
		check(offset > 0, "scrollable")
		hud.schedule_refresh(true)
		await _frames()
		check(hud._active_scroll.scroll_vertical == offset, "refresh scroll")
		hud.find_child("Chest_sakura", true, false).pressed.emit()
		await _frames()
		var panel := hud.find_child("WeeklyDetail", true, false) as Control
		check(Rect2(safe).encloses(panel.get_global_rect()), "safe detail")
		await _capture("detail%d" % viewport.y)
		if viewport.y == 1280:
			hud.find_child("ClaimWeekly", true, false).pressed.emit()
			await _frames()
		check(hud.find_child("ClaimWeekly", true, false).disabled, "open after commit")
		root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await _frames()
		check(hud.page == 4 and hud._active_scroll.scroll_vertical == offset, "back to same list")
	hud.find_child("Chest_sunrise", true, false).pressed.emit()
	shop.clock_override_unix += Weekly.WEEK
	hud._tick_weekly()
	await _frames()
	check(hud._weekly_detail.is_empty() and not hud._live_refs.weekly_dot.visible, "rollover closes stale popup")
	hud.find_child("Chest_cypress", true, false).pressed.emit()
	await _frames()
	check(hud.find_child("ClaimWeekly", true, false).disabled, "locked preview")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	var list := hud.find_child("WeeklyRows", true, false)
	qm.notify_event("service_completed")
	await _frames()
	check(is_instance_valid(list) and hud._live_refs.welcome[0].text == "1 / 100", "incremental update")
	hud.find_child("RegularTab", true, false).pressed.emit()
	check(not hud._weekly_tab and hud._active_scroll != null, "regular quests still available")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(hud.page == -1, "back exits")
	hud.queue_free()
	# Allow the last panel-close sound to finish before tearing down the audio server.
	await create_timer(0.65).timeout
