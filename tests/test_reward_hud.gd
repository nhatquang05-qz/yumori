extends SceneTree
## PC only, with APPDATA and OUT set to the same fresh directory. Run at --fixed-fps 30.

const HUD := preload("res://scripts/a2/concept_hud.gd")
var hud
var failed := 0
var out := OS.get_environment("OUT").replace("\\", "/")

func _initialize():
	run.call_deferred()


func check(ok: bool, message: String):
	if not ok:
		failed += 1
		push_error(message)


func frames(n := 8):
	for i in n:
		await process_frame


func capture(label: String):
	await frames()
	var title = hud._live_refs.modal_title
	var offset = hud._fx.center(title).x - hud._fx.center(hud._modal_margin).x
	print(label, " title ", offset, " scroll ", hud._active_scroll.get_v_scroll_bar().max_value - hud._active_scroll.size.y)
	check(abs(offset) <= 1, "off center")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(label + ".png"))


func press(id: String):
	hud.find_child(id, true, false).pressed.emit()


func verify(ids: Array):
	var fx = hud._fx
	var pending := {}
	for flight in fx.flights:
		pending[flight.id] = int(pending.get(flight.id, 0)) + 1
	print("routes ", pending)
	check(pending.size() == ids.size() and fx.flights.size() <= 8, "count")
	for id in ids:
		check(pending.has(id), "missing " + id)
	await frames(4)
	hud.render(false)
	var measure := func(icon):
		for id in ids:
			if icon.get_meta("reward_id") == id:
				check(icon.texture != null and icon.mouse_filter == Control.MOUSE_FILTER_IGNORE, "visible and pass-through")
				var target = hud.find_child("TopProfileAvatar" if id.begins_with("ticket:") else "TopCurrencyIcon_" + id, true, false)
				var distance = fx.center(icon).distance_to(fx.center(target))
				print(id, " distance ", distance)
				check(distance <= 2, "endpoint")
				pending[id] -= 1
				if pending[id] == 0:
					pending.erase(id)
	fx.child_exiting_tree.connect(measure)
	await frames(40)
	fx.child_exiting_tree.disconnect(measure)
	check(pending.is_empty() and fx.get_child_count() == 0 and fx.flights.is_empty(), "unfinished flights")
	check(hud.find_child("ModalToast", true, false) == null, "success toast")


func run():
	if out.is_empty() or not OS.get_user_data_dir().replace("\\", "/").begins_with(out + "/") or root.get_node("SaveManager").has_save():
		quit(2)
		return
	var gm = root.get_node("GameManager")
	var qm = root.get_node("QuestManager")
	var shop = root.get_node("ShopManager")
	gm.initialize_app()
	root.get_node("TutorialManager").skip_tutorial()
	hud = HUD.new()
	hud.demo = false
	root.add_child(hud)
	await frames()
	var id := "ach_species_20"
	for height in [1280, 1600]:
		root.size = Vector2i(720, height)
		hud.set_layout_simulation_override(Vector2(root.size), root.size, Rect2i(Vector2i.ZERO, root.size))
		hud.show_page(0)
		await capture("profile" + str(height))
		hud.profile_data.featured_postcard = "res://assets/vip/postcards/akari.png"
		hud.profile_data.total_revenue_str = "123456789012"
		hud.render(false)
		await capture("cover" + str(height))
		press("ProfileCover")
		await capture("album" + str(height))
		var mid = hud._fx.center(hud._modal_margin).x
		check(abs(hud._fx.center(hud._live_refs.album_hint).x - mid) <= 1, "album hint centered")
		check(hud._fx.center(hud.find_child("ModalBackButton", true, false)).x < mid, "back on left")
		check(hud._fx.center(hud.find_child("ModalCloseButton", true, false)).x > mid, "close on right")
		press("ModalBackButton")
		await frames()
		check(hud.page == 0 and not hud._vip_album_open, "back to profile")
		press("ProfileCover")
		await frames()
		press("ModalCloseButton")
		check(hud.page == -1, "close album")
		hud.show_page(5)
		hud._open_medal(id)
		await capture("medal" + str(height))
		if height == 1280:
			qm._achievement_state[id] = {"progress": 20, "completed": true, "claimed": false}
			hud.schedule_refresh(true)
			await capture("ready")
			press("ClaimMedal")
			press("ClaimMedal")
			check(hud._fx.flights.size() == 6, "double tap")
			await verify(["coins", "gems"])
			await capture("claimed")
			press("PinMedal")
			await frames()
			hud.show_page(0)
			await capture("pin")
	press("PinMedal")
	await frames()
	check(qm.featured_achievement_id == "", "unpin")
	qm.weekly.record("service_completed", 600)
	qm.weekly.record("daily_completed", 7)
	qm.weekly.record("stamp_claimed", 2)
	qm.weekly.record("building_upgraded", 5)
	hud.show_page(4)
	press("WeeklyTab")
	await frames()
	press("Chest_sunrise")
	await frames()
	press("ClaimWeekly")
	await verify(["ticket:ticket_gold_1h", "gems", "sakura_petals"])
	shop.grant_ticket("ticket_heart_15m", 1)
	hud.show_page(10)
	await frames()
	hud.dispatch_action("shop_open_use", "ticket_heart_15m")
	await frames()
	press("ShopConfirmUseButton")
	await verify(["hearts"])
	hud.set_shop_tab(0)
	await frames()
	press("ShopActionBtn_gift_daily_free")
	await verify(["coins"])
	root.get_node("AttendanceManager").claimed_count = 29
	hud.dispatch_action("attendance_open", "")
	await frames()
	press("AttendanceClaimBtn")
	await verify(["coins", "gems", "ticket:ticket_gold_3h"])
	hud.consume_back()
	hud.dispatch_action("shop_open_chest", "chest_starter")
	await frames()
	press("ShopConfirmChestButton")
	await verify(["gems", "ticket:ticket_gold_15m", "ticket:ticket_gold_1h", "ticket:ticket_heart_15m"])
	var save = root.get_node("SaveManager")
	var temp = save.temp_file_path
	hud.dispatch_action("shop_open_use", "ticket_gold_15m")
	await frames()
	save.temp_file_path = "user://missing/use.tmp"
	press("ShopConfirmUseButton")
	save.temp_file_path = temp
	await frames()
	check(hud._fx.flights.is_empty() and not hud._toast_text.is_empty(), "failed shop write")
	var ads = root.get_node("RewardedAdsManager")
	var mock = ads.get_provider()
	shop.clock_override_unix = shop.get_effective_now_unix()
	hud._fx.invoke(hud._live_refs.modal_title, hud._watch_petals)
	mock.close_early()
	await frames()
	check(hud._fx.flights.is_empty() and not hud._toast_text.is_empty(), "canceled ad")
	shop.clock_override_unix += shop.PENDING_AD_GRACE_SEC + 1
	hud._fx.invoke(hud._live_refs.modal_title, hud._watch_petals)
	var request = ads.get_active_request_id()
	mock.complete_current_ad()
	var count = hud._fx.flights.size()
	mock.emit_duplicate_earned(request)
	check(hud._fx.flights.size() == count, "duplicate ad")
	hud.show_page(0)
	await verify(["sakura_petals"])
	gm.vip.state.pending["vip:1"] = {"vip": "vip_hana", "coins": BigNumber.from_int(150).to_dict(),
		"gems": 2, "tickets": [{"ticket_id": "ticket_gold_1h", "quantity": 1}]}
	hud.show_page(3)
	hud._select_collection_tab(true)
	await frames()
	press("ClaimVIP")
	await verify(["coins", "gems", "ticket:ticket_gold_1h"])
	var offline = root.get_node("OfflineProgressManager")
	offline.pending_summary = {"eligible": true, "claimed": false, "session_tx_id": "reward_hud_test", "estimated_coins_bn": BigNumber.from_int(123456789012)}
	hud.show_page(6)
	await frames()
	press("ClaimOffline")
	await verify(["coins"])
	hud._fx.play([{"kind": "coins", "amount": 0}, {"kind": "hearts", "amount": -1}], {"": Vector2.ZERO})
	check(hud._fx.flights.is_empty(), "nonpositive")
	hud.settings_vm.reduced_motion = true
	hud._fx.play([{"kind":"coins"}], {"": Vector2.ZERO})
	await frames(2)
	check(hud._fx.get_child_count() == 0, "reduced motion")
	hud.settings_vm.reduced_motion = false
	hud.settings_vm.graphics_quality = "LOW"
	hud._fx.play([{"kind": "coins"}, {"kind": "coins_seconds"}, {"kind": "gems"}], {"": Vector2.ZERO})
	check(hud._fx.flights.size() == 2, "grouping on low quality")
	await frames(3)
	hud.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await frames(2)
	check(hud._fx.get_child_count() == 0 and hud._fx.flights.is_empty(), "focus cleanup")
	print("Reward HUD failures ", failed)
	hud.queue_free()
	await frames(32)
	gm.request_shutdown(int(failed > 0))
