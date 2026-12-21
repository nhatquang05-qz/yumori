extends SceneTree
## PC only. Set APPDATA and OUT to the same empty directory.
var checks := 0
var errors := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		push_error("FAILED " + label)
		errors += 1


func run() -> void:
	var dir := OS.get_environment("APPDATA").replace("\\", "/")
	var save = root.get_node("SaveManager")
	if dir.is_empty() or dir != OS.get_environment("OUT").replace("\\", "/") or not OS.get_user_data_dir().replace("\\", "/").begins_with(dir + "/") or save.has_save():
		quit(2)
		return
	var gm = root.get_node("GameManager")
	var shop = root.get_node("ShopManager")
	var q = root.get_node("QuestManager")
	var ads = root.get_node("RewardedAdsManager")
	shop.clock_override_unix = Time.get_unix_time_from_datetime_string("2026-12-28T14:00:00")
	gm.initialize_app()
	var w = gm.sakura
	check(w.enabled and w.items.size() == 16 and w.state.balance == 0, "fresh wallet")
	for id in ["petal", "petal_bundle", "pouch", "thank_you"]:
		var path = "res://assets/ui/sakura/%s.png" % id
		var texture = load(path)
		var img = texture.get_image()
		check(img.get_size() == Vector2i(256, 256) and img.get_format() == Image.FORMAT_RGBA8 and img.detect_alpha() != Image.ALPHA_NONE, id)
	for i in 3:
		q._active_dailies[i].event = "pair" if i < 2 else "last"
		q._active_dailies[i].target = 1
		q._active_dailies[i].filter_service_ids = []
	q.notify_event("pair")
	await process_frame
	check(w.state.balance == 6 and w.state.daily_paid_count == 2, "two simultaneous completions")
	q.notify_event("last")
	await process_frame
	check(w.state.balance == 10, "daily 3 + 3 + 4")
	var temp = save.temp_file_path
	save.temp_file_path = "user://missing/sakura"
	for guest in gm.vip.rules.guests:
		gm.vip.state.records[guest.id].served = 5
	gm.vip._persist()
	check(gm.vip._retry > 0 and w.state.balance == 10 and w.state.vip_paid.is_empty(), "VIP rollback")
	save.temp_file_path = temp
	gm.vip._focused = true
	gm.vip.tick(6.0)
	check(w.state.balance == 64 and gm.vip._retry == 0, "VIP retry 54")
	for n in 2:
		w.setup(gm, save.load_game().state.garden_sakura)
		check(gm.save_current_state() and w.state.balance == 64, "no replay")
	for i in 9:
		w.visit("test")
		check(w.state.letters.size() == [1,2,2,3,3,4,4,5,5][i], "visit %d" % (i+1))
	var first = w.state.letters[0].id
	save.temp_file_path = "user://missing/sakura"
	check(w.collect([first]) == 0 and w.state.letters.size() == 5, "mail rollback")
	save.temp_file_path = temp
	check(w.collect([first]) == 1 and w.collect([first]) == 0, "tap twice")
	gm.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	gm.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(w.state.balance == 69 and w.state.letters.is_empty(), "pause after tap")
	shop.clock_override_unix += 86400
	q.ensure_daily_quests()
	w.visit("missing")
	check(w.state.visits == 1 and w.state.daily_paid_count == 0, "UTC")
	w.setup(gm, save.load_game().state.garden_sakura)
	check(gm.save_current_state() and w.state.balance == 70 and w.state.letters.is_empty(), "recover orphaned mail")
	w.visit("test")
	shop.clock_override_unix += 86400
	check(gm.save_current_state() and w.state.balance == 71 and w.state.visits == 0, "roll up prior mail")
	shop.clock_override_unix -= 172800
	q.ensure_daily_quests()
	check(w.state.day == "2026-12-30" and q.current_day_key == w.state.day, "clock rollback")
	shop.clock_override_unix += 172800
	var ad = w.VIDEO
	var mock = ads.get_provider()
	check(not gm.save_current_state({"video": "fake"}) and not gm.save_current_state({"chest": "cypress"}), "no fabricated claims")
	check(shop.request_ad_reward(ad, "early").ok, "start mock")
	mock.close_early()
	check(shop.get_reward_daily_remaining(ad) == 2 and w.state.balance == 71, "close early")
	shop.clock_override_unix += shop.PENDING_AD_GRACE_SEC + 1
	check(shop.request_ad_reward(ad, "watch").ok, "second request")
	save.temp_file_path = "user://missing/sakura"
	mock.complete_current_ad()
	mock.emit_duplicate_earned("watch")
	check(w.state.balance == 71 and shop.get_reward_daily_remaining(ad) == 2 and not shop.request_ad_reward(ad).ok, "earned pending")
	save.temp_file_path = temp
	shop._pending_ad_requests["watch"].retry_at = 0
	shop._process(0.1)
	mock.emit_duplicate_earned("watch")
	check(w.state.balance == 76 and shop.get_reward_daily_remaining(ad) == 1, "retry exactly once")
	check(shop.request_ad_reward(ad, "late").ok, "last request")
	mock.close_then_late_earn()
	mock.trigger_late_earned("late")
	check(w.state.balance == 81 and not shop.request_ad_reward(ad).ok, "late reward and cap")
	shop.clock_override_unix += 86400
	ads.configure_release_simulation_for_test(true)
	check(not shop.request_ad_reward(ad).ok and shop.get_reward_daily_remaining(ad) == 2, "release unavailable")
	q.weekly.record("daily_completed", 21)
	q.weekly.record("service_completed", 600)
	q.weekly.record("building_upgraded", 10)
	q.weekly.record("stamp_claimed", 7)
	for id in ["cypress", "sakura", "sunrise"]:
		var preview = q.preview_weekly_chest(id)
		var before = w.state.balance
		var amount = {"cypress": 5, "sakura": 10, "sunrise": 15}[id]
		check(preview.items.back().amount == amount and preview.items.size() > 1, "bundle " + id)
		check(q.claim_weekly_chest(id, q.weekly.state.week_key, preview.quote_sig).ok and w.state.balance == before + amount, "claim " + id)
	print("Sakura checks ", checks, ", failed ", errors)
	await gm.request_shutdown(int(errors > 0))
