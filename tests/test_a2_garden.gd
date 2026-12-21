extends SceneTree
## PC only. Use --fixed-fps 30 --audio-driver Dummy and a new directory
## shared by APPDATA and OUT. Failed temp writes are deliberate.
## Set GARDEN_CAPTURE=1 for rendered checks (omit --headless).
var w
var cam
var capture := OS.get_environment("GARDEN_CAPTURE") == "1"


func shot(label: String) -> void:
	if capture:
		var image := root.get_texture().get_image()
		ck(image.save_png(OS.get_environment("OUT").path_join(label + ".png")) == OK, label)


func _initialize():
	run.call_deferred()


func run():
	# Only run in an explicitly isolated, empty PC profile.
	var dir = OS.get_environment("APPDATA").replace("\\", "/")
	if (
		dir.is_empty()
		or dir != OS.get_environment("OUT").replace("\\", "/")
		or not OS.get_user_data_dir().replace("\\", "/").begins_with(dir + "/")
		or root.get_node("SaveManager").has_save()
	):
		push_error("Set APPDATA and OUT to the same fresh isolated directory")
		quit(2)
		return
	seed(2104)
	root.borderless = true
	root.size = Vector2i(720, 1280)
	var gm = root.get_node("GameManager")
	gm.initialize_app()
	root.get_node("TutorialManager").skip_tutorial()
	root.get_node("ResortProgressionManager").resort_level = 3
	for b in root.get_node("BuildingManager").get_all_buildings():
		b.state = BuildingData.State.ACTIVE
		b.current_level = 5
	root.get_node("SettingsManager").set_graphics_quality("HIGH")
	w = load("res://scenes/a2/concept_a_slice.tscn").instantiate()
	w.get_node("GuestSpawner3D").initial_guest_count = 0
	root.add_child(w)
	w.guest_spawner.set_process(false)
	cam = w.camera_rig
	w.env_3d.auto_advance_time = false
	w._journey_rng.seed = 2104
	w._crowd.rng.seed = 2104
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for i in 55:
		await process_frame
	var n = w.garden_bakes
	ck(w.yumori_ui._get_decor_manager() == w.garden and w.garden._loaded, "A2 HUD manager ready")
	if OS.get_environment("GARDEN_SURVEY") == "1":
		survey()
		w.queue_free()
		await process_frame
		await gm.request_shutdown(1 if errors else 0)
		return
	var dm = w.garden
	ck(dm.owned("bench") == 1 and dm.owned("hydrangea") == 1, "starter pack")
	ck(not dm.start_placement_preview("tea_table") and dm.place_decor("tea_table", at(1.5, 5)) == "", "no free copies")
	var progression = root.get_node("ResortProgressionManager")
	var zones = progression._unlocked_zones
	progression._unlocked_zones = {"zone_center": true}
	var first_bench = dm.place_decor("bench", at(1.5, 5))
	ck(first_bench != "" and dm.owned("bench") == 1, "starter zone")
	ck(not dm.start_placement_preview("bench") and dm._put("hydrangea", at(1, 7), first_bench, false, "") == "", "placed pair validation")
	ck(dm.place_decor("bench", at(1, 7), 0, "", "forged", true) == "", "no bypass")
	progression._unlocked_zones = zones
	# Legacy profile has a placed bench, no hydrangea and no starter flag.
	var old = root.get_node("SaveManager").get_data()
	old.state.decor_inventory = []
	old.state.erase("garden_sakura")
	dm.wallet.setup(gm, {})
	dm.load_from_save(old)
	dm.load_from_save(root.get_node("SaveManager").load_game())
	ck(dm.owned("bench") == 1 and dm.owned("hydrangea") == 1 and dm.records.has(first_bench), "legacy starter migration")
	ck(dm.recall_decor(first_bench), "starter recall")
	dm.wallet.state.balance = 44
	ck(dm.buy("tea_table", dm.wallet.state.next_seq) == "", "one short")
	dm.wallet.state.balance = 65
	var storage = root.get_node("SaveManager")
	var temp = storage.temp_file_path
	storage.temp_file_path = "user://invalid_sakura/temp"
	var original = dm.wallet.state.duplicate(true)
	ck(dm.buy("tea_table", dm.wallet.state.next_seq) == "" and original == dm.wallet.state and dm.owned("tea_table") == 0, "purchase rollback")
	storage.temp_file_path = temp
	ck(gm.save_current_state() and storage.load_game().state.garden_sakura.balance == 65, "autosave after failure")
	var seq = dm.wallet.state.next_seq
	var tea = dm.buy("tea_table", seq)
	ck(tea != "" and dm.wallet.state.balance == 20 and dm.buy("tea_table", seq) == "", "single purchase")
	ck(dm.start_placement_preview("tea_table", "", tea), "preview purchase")
	dm.cancel_preview()
	ck(dm.owned("tea_table") == 1, "cancel keeps purchase")
	ck(dm.place_decor("tea_table", at(1.5, 5)) == tea and dm.recall_decor(tea), "place and recall purchase")
	dm.load_from_save(storage.load_game())
	ck(dm.place_decor("tea_table", at(1.5, 5)) == tea and dm.recall_decor(tea), "same ID after reload")
	dm.wallet.state.balance = 100
	for bell_index in (1 if OS.get_environment("GARDEN_UI_ONLY") == "1" else 2):
		ck(dm.buy("chime", dm.wallet.state.next_seq) != "", "real hook capacity")
	if OS.get_environment("GARDEN_UI_ONLY") == "1":
		dm.wallet.state.balance = 123456789012
		var hud = w.yumori_ui
		hud.page = 1
		hud._set_build_subtab(1)
		for frame in 5:
			await process_frame
		shot("decor_navigation")
		hud.canvas.find_child("DecorNavigation", true, false).get_child(1).pressed.emit()
		for frame in 5:
			await process_frame
		hud._active_scroll.scroll_vertical = 340
		await process_frame
		hud.canvas.find_child("OpenZonesTabBtn", true, false).pressed.emit()
		for frame in 5:
			await process_frame
		shot("zones_navigation")
		var back = hud.canvas.find_child("ZonesBack", true, false)
		ck(hud.page == 9 and back != null, "zone back button")
		if back:
			back.pressed.emit()
		for frame in 5:
			await process_frame
		ck(hud.page == 1 and hud.build_subtab == 1 and hud._garden_tab == 2 and hud._active_scroll.scroll_vertical == 340, "zone back keeps collection and scroll")
		hud.show_page(9)
		var build_tabs = hud.canvas.find_child("BuildSubtabs", true, false)
		ck(build_tabs != null, "main tabs remain visible")
		if build_tabs:
			build_tabs.get_child(0).pressed.emit()
		ck(hud.page == 1 and hud.build_subtab == 0, "direct return to buildings")
		hud.show_page(9)
		ck(hud.consume_back() and hud.page == 1 and hud.build_subtab == 0, "system back from zones")
		hud.show_page(-1)
		hud.show_page(9)
		ck(hud.consume_back() and hud.page == -1, "standalone map closes normally")
		hud.show_page(10)
		hud.set_shop_tab(0)
		var decor_tab = hud.canvas.find_child("ShopTab_decor", true, false)
		ck(decor_tab != null, "decor tab available from shop")
		if decor_tab:
			decor_tab.pressed.emit()
			ck(hud._in_decor_shop() and hud._garden_tab == 0, "shop opens decor catalog")
		hud._garden_view(0, "pond")
		hud.set_shop_tab(1)
		hud.set_shop_tab(ShopViewModel.DECOR_TAB)
		ck(hud._garden_detail.is_empty(), "leaving shop tab clears purchase details")
		for height in [1280, 1600]:
			root.size = Vector2i(720, height)
			for view in [[0, ""], [0, "pond"], [1, ""], [2, ""], [0, "sources"]]:
				hud._garden_view(view[0], view[1])
				for frame in 6:
					await process_frame
				shot("%d_%d_%s" % [height, view[0], view[1]])
				ck(hud.page == (10 if view[0] == 0 else 1), "garden page routing")
				if view == [0, ""]:
					ck(hud.canvas.find_child("ShopTab_decor", true, false) != null and not hud.canvas.find_child("ShopTab_buildings", true, false), "shop only sells decor")
					var buttons = hud._active_scroll.find_children("*", "Button", true, false)
					ck(buttons.size() == 16, "16 shop actions")
					for i in range(0, buttons.size(), 2):
						ck(buttons[i].global_position.y == buttons[i + 1].global_position.y, "aligned prices %d" % i)
					hud._active_scroll.scroll_vertical = 99999
					for frame in 4:
						await process_frame
					shot("%d_prices" % height)
		hud._active_scroll.find_child("WatchPetals", true, false).pressed.emit()
		await process_frame
		var mock = root.get_node("RewardedAdsManager").get_provider()
		ck(mock.is_showing(), "mock from sources")
		var done = hud._active_scroll.find_child("MockAdCompleteBtn", true, false)
		ck(done != null, "mock controls")
		if done:
			done.pressed.emit()
		for frame in 4:
			await process_frame
		ck(dm.wallet.state.balance == 123456789017, "source earned")
		ck(not hud._fx.flights.is_empty() and hud._fx.flights.front().id == "sakura_petals" and hud._toast_text.is_empty(), "video petals")
		hud._garden_view(0, "pond")
		hud._buy_copy("pond", dm.wallet.state.next_seq)
		var bought = hud._garden_stock
		ck(bought != "" and dm.owned("pond") == 1, "purchase confirmation")
		hud._place_purchase("pond", bought)
		ck(dm._stock_id == bought and hud.consume_back() and dm.owned("pond") == 1, "place now and back")
		hud.show_page(-1)
		var iid = dm.place_decor("bench", at(1.5, 5))
		cam.focus_world_position(dm.sites[iid].snapped_pos, true)
		dm.wallet.visit(iid)
		for frame in 8:
			await process_frame
		hud.show_page(1)
		hud._set_build_subtab(1)
		hud._garden_view(1)
		for frame in 4:
			await process_frame
		hud._active_scroll.scroll_vertical = 99999
		for frame in 4:
			await process_frame
		shot("placed_inventory")
		root.size = Vector2i(720, 1280)
		for frame in 5:
			await process_frame
		hud._active_scroll.scroll_vertical = 99999
		for frame in 4:
			await process_frame
		shot("inventory_1280")
		for action in ["locate", "move"]:
			var btn = hud._active_scroll.find_child("Garden_" + action, true, false)
			ck(btn != null and btn.get_node("Content").get_child(0).texture != null, "inventory icon " + action)
			if btn:
				btn.pressed.emit()
				await process_frame
				ck(hud._garden_editor.selected == iid and dm.is_preview_active() == (action == "move"), "inventory " + action)
				ck(hud.consume_back() and dm.records.has(iid), "cancel " + action)
				for frame in 4:
					await process_frame
		hud._sources()
		for frame in 4:
			await process_frame
		shot("pending_sources")
		hud.show_page(-1)
		for frame in 4:
			await process_frame
		shot("mail")
		var marker = dm.mail.markers[0]
		ck(marker.is_visible_in_tree(), "letter visible")
		var center = marker.position + marker.size / 2
		touch(0, center, true)
		touch(0, center, false)
		await process_frame
		ck(dm.wallet.state.letters.is_empty(), "tap map letter")
		ck(not hud._fx.flights.is_empty() and hud._fx.flights.front().source.distance_to(center) < 2, "map letter origin")
		var manual_count = hud._fx.flights.size()
		dm.wallet.visit(iid)
		root.get_node("ShopManager").clock_override_unix = dm.wallet.shop.get_effective_now_unix() + 46
		dm.mail._expire()
		ck(dm.wallet.state.letters.is_empty(), "auto collect")
		ck(hud._fx.flights.size() == manual_count, "auto collect has no flights")
		for frame in 35:
			await process_frame
		dm.wallet.visit(iid)
		dm.wallet.visit(iid)
		hud._garden_view(0, "sources")
		for frame in 4:
			await process_frame
		hud._active_scroll.find_child("CollectLetters", true, false).pressed.emit()
		ck(dm.wallet.state.letters.is_empty() and not hud._fx.flights.is_empty() and hud._toast_text.is_empty(), "manual collect all")
		hud.show_page(1)
		hud._set_build_subtab(1)
		var store_btn = hud._active_scroll.find_child("Garden_store", true, false)
		ck(store_btn != null and store_btn.get_node("Content").get_child(0).texture != null, "store icon")
		if store_btn:
			store_btn.pressed.emit()
			await process_frame
			ck(not dm.records.has(iid) and not dm._stock("bench", iid).is_empty(), "store exact copy")
		var bm = root.get_node("BuildingManager")
		var target = bm.get_building("tea_house_2")
		target.state = BuildingData.State.AVAILABLE
		target.unlock_resort_level = 1
		target.required_guests_served = 0
		root.get_node("EconomyManager").add_currency("coins", 55480000, "garden_test")
		dm.wallet.state.balance = 16
		root.get_node("EconomyManager").add_currency("hearts", 18498, "garden_test")
		root.size = Vector2i(720, 1280)
		hud.show_page(1)
		hud._set_build_subtab(0)
		for frame in 6:
			await process_frame
		ck(hud._live_refs.page1_cards.has("tea_house_2"), "construction in build")
		shot("upgrades")
		hud._focus_expansion_goal("building", "tea_house_2")
		for frame in 8:
			await process_frame
		shot("construction")
		ck(hud._live_refs.val_hearts.text == "18.5k", "compact hearts after render")
		ck(hud.page == 1 and hud.build_subtab == 0, "build tab opens")
		var build = hud.canvas.find_child("BuildingActionBtn_tea_house_2", true, false)
		ck(build != null and not build.disabled, "build offers construction")
		if build and not build.disabled:
			build.pressed.emit()
			for frame in 5:
				await process_frame
			ck(target.state == BuildingData.State.ACTIVE and hud._live_refs.page1_cards.has("tea_house_2"), "built facility remains for upgrades")
		w.queue_free()
		await process_frame
		print("UI DONE ", errors)
		await gm.request_shutdown(int(errors > 0))
		return
	ck(dm.buy("chime", dm.wallet.state.next_seq) == "", "no third bell")
	# Legacy stress fixture deliberately exceeds today's purchase caps.
	var save = root.get_node("SaveManager")
	var inventory = save.get_section("state").decor_inventory
	for id in dm.layout.specs:
		if id == "chime":
			continue
		for i in (11 if id in ["bench", "tea_table", "bonsai"] else 1):
			inventory.append({"id": id, "instance_id": "fixture_%s_%d" % [id, i]})
	dm.load_from_save(save.get_data())
	ck(dm.owned("bench") == 12 and dm.buy("bench", dm.wallet.state.next_seq) == "", "over cap")
	persistence()
	await ui_test()
	placements()
	await chime_test()
	ck(w.garden_bakes == n, "bakes on decor")
	await connections()
	await visit_tests()
	var visits = w.garden.visits
	ck(not w.garden.place_decor("tea_table", at(16, -15)).is_empty(), "place in new area during visit")
	var ids = w.garden.records.keys()
	w.garden.start_placement_preview("bonsai")
	w.garden.update_preview_world_pos(at(15, -30))
	w.queue_free()
	for i in 5:
		await process_frame
	ck(visits.guests.is_empty() and visits._locks.is_empty(), "teardown")
	for attempt in 2:
		root.get_node("SaveManager").load_game()
		w = load(root.get_node("SceneManager").MAIN_SCENE_PATH).instantiate()
		w.get_node("GuestSpawner3D").initial_guest_count = 0
		root.add_child(w)
		w.guest_spawner.set_process(false)
		for tick in 60:
			if w.garden._loaded:
				break
			await physics_frame
		ck(w.garden.records.keys() == ids and not w.garden.is_preview_active(), "scene reload %d" % attempt)
		ck(w.garden.visits.guests.is_empty(), "no saved locks")
		w.queue_free()
		await process_frame
	print("DONE ", checks, " checks, ", errors, " failures")
	await gm.request_shutdown(1 if errors else 0)


var errors = 0
var checks = 0


func ck(ok, label):
	checks += 1
	if not ok:
		errors += 1
		print("FAIL ", label)


func at(x, y):
	return w.garden.layout.ground(Vector2(x, y))


func survey():
	var dm = w.garden
	for bed in dm.layout.beds:
		root.get_node("ResortProgressionManager")._unlocked_zones[bed.zone] = true
	var test_routes = OS.get_environment("GARDEN_ROUTES") == "1"
	for id in ["bonsai", "bench", "tea_table", "sakura", "torii"]:
		var count = 0
		var reasons = {}
		var regions = {}
		var start = Time.get_ticks_msec()
		for y in range(-37, 40):
			for x in range(-24, 23):
				var r = dm.validate_placement(id, at(x, y))
				if r.valid and test_routes and not dm.layout.prepare({"sample": r}):
					r = {"valid": false, "reason": "Cần chừa lối"}
				if r.valid:
					count += 1
					var region = Vector2i(floori((x + 24) / 12.0), floori((y + 37) / 13.0))
					regions[region] = true
				else:
					reasons[r.reason] = reasons.get(r.reason, 0) + 1
		print("GRID ", id, " ", count, " sectors ", regions.size(), " ms ", Time.get_ticks_msec() - start, " ", reasons)
		ck(count > 100, "free placement coverage " + id)
		if id == "bonsai":
			ck(regions.size() == 24, "placement in every sector")


func persistence():
	var dm = w.garden
	var save = root.get_node("SaveManager")
	var wallet = root.get_node("EconomyManager")
	var balance = wallet.get_balance("coins")
	var a = dm.place_decor("bench", at(1.5, 5))
	var b = dm.place_decor("bench", at(-21.5, -19.5))
	ck(
		a != "" and b != "" and a != b and dm.sites[a].snapped_pos.y != dm.sites[b].snapped_pos.y,
		"two heights"
	)
	var orig = dm._placed[b]
	dm.start_placement_preview("bench", b)
	dm.update_preview_world_pos(at(20.5, 33.25))
	dm.cancel_preview()
	ck(dm._placed[b] == orig and dm.sites[b].bed.id == "bath", "cancel")
	var prev = save.get_data().duplicate(true)
	var tmp = save.temp_file_path
	save.temp_file_path = "user://nonexistent_dir_d561/temp.json"
	ck(not dm.move_decor(b, at(20.5, 33.25)), "failed write")
	save.temp_file_path = tmp
	ck(prev == save.get_data() and dm._placed[b] == orig and dm.sites[b].bed.id == "bath", "rollback")
	dm.start_placement_preview("bench", b)
	dm.flip = true
	var r = dm.update_preview_world_pos(at(20.5, 33.25))
	print("TEST move ", r.valid, " ", dm.message)
	ck(
		dm.confirm_preview_at(r.snapped_pos) == b and dm.records[b].flip and dm.sites[a].bed.id == "willow",
		"move only b"
	)
	ck(dm.confirm_preview_at(r.snapped_pos) == "", "double confirm")
	ck(dm.recall_decor(b) and dm.start_placement_preview("bench", "", b) and dm.confirm_preview_at(dm.update_preview_world_pos(at(20.5, 33.25)).snapped_pos) == b, "reuse")
	var hook = dm.layout.hooks.values()[0].global_position
	var bell = dm.place_decor("chime", hook)
	ck(bell != "" and dm.place_decor("chime", hook) == "", "occupied hook")
	var original = dm._placed[bell]
	var occupied = dm._hook_occupants.duplicate()
	var inventory_before = dm.get_recalled_inventory()
	save.temp_file_path = "user://nonexistent_dir_d561/temp.json"
	ck(
		(
			not dm.recall_decor(bell)
			and dm._placed[bell] == original
			and dm._hook_occupants == occupied
			and dm.get_recalled_inventory() == inventory_before
		),
		"rollback hook"
	)
	save.temp_file_path = tmp
	var state = save.get_section("state")
	state.decor.append(
		{"instance_id": "legacy", "id": "pond", "position": [2, 0, 4], "rotation_y": 0.7, "source": "old"}
	)
	state.decor.append({"instance_id": "missing", "id": "removed", "position": [2, 0, 4], "space": dm.SPACE})
	state.decor.append(state.decor[0].duplicate(true))
	var prior = save.get_data().duplicate(true)
	save.temp_file_path = "user://nonexistent_dir_d561/temp.json"
	dm.load_from_save(save.get_data())
	ck(dm._restore_pending and not dm.edit_allowed(a), "migration retry blocks edits")
	ck(save.get_data() == prior and dm._placed[bell] == original, "migration rollback")
	save.temp_file_path = tmp
	dm._retry_restore()
	ck(not dm._restore_pending and dm.edit_allowed(a), "migration retry")
	dm.load_from_save(save.get_data())
	for i in 2:
		dm.load_from_save(save.load_game())
		var inv = dm.get_recalled_inventory()
		print("TEST reload ", i, " ", dm.records.keys(), " ", inv.size())
		ck(
			(
				dm.records.size() == 3
				and dm._hook_occupants.size() == 1
				and inv.size() == inventory_before.size() + 2
				and inv[0].source == "old"
				and inv[1].has("reason")
			),
			"migration and reload"
		)
	for iid in [a, b, bell]:
		ck(dm.recall_decor(iid), "recall " + iid)
	ck(dm._hook_occupants.is_empty(), "hook released")
	ck(wallet.get_balance("coins") == balance, "garden edits free")


func touch(idx, pos, pressed):
	var e = InputEventScreenTouch.new()
	e.index = idx
	e.position = pos
	e.pressed = pressed
	root.push_input(e, true)


func drag(idx, a, b):
	var e = InputEventScreenDrag.new()
	e.index = idx
	e.position = b
	e.relative = b - a
	root.push_input(e, true)


func ui_test():
	var h = w.yumori_ui
	var dm = w.garden
	h.page = 1
	h._set_build_subtab(1)
	h._garden_view(2)
	for i in 8:
		await process_frame
	var thumbs = 0
	for control in h._active_scroll.find_children("*", "TextureRect", true, false):
		if control.has_meta("garden_catalog_id"):
			thumbs += 1
			ck(
				(
					control.texture.resource_path
					== dm.layout.specs[control.get_meta("garden_catalog_id")].texture_path
				),
				"catalog art"
			)
	ck(thumbs == 16, "catalog size")
	shot("catalog")
	h._garden_view(2)
	await process_frame
	h._garden_view(2, "pond")
	ck(h.consume_back() and h._garden_detail == "", "collection back")
	h._sources()
	for i in 4:
		await process_frame
	shot("sources")
	h.consume_back()
	h._garden_view(1)
	await process_frame
	h._garden_view(2)
	for i in 5:
		await process_frame
	h._active_scroll.scroll_vertical = 700
	await process_frame
	var scroll = h._active_scroll.scroll_vertical
	h._open_garden("bench", "")
	for i in 35:
		await process_frame
	var ed = h._garden_editor
	shot("preview")
	var p = ed._project(dm._preview_prop.global_position)
	var end = ed._project(at(1, 7))
	touch(0, p, true)
	drag(0, p, end)
	touch(0, end, false)
	if capture:
		await RenderingServer.frame_post_draw
		shot("free_placement")
	ck(dm._last_validation.get("uv") == Vector2(1, 7), "drag")
	var a = Vector2(140, 200)
	var b = Vector2(480, 300)
	var old = cam._target_rig_pos
	touch(0, a, true)
	drag(0, a, b)
	touch(0, b, false)
	ck(old != cam._target_rig_pos, "pan")
	var zoom = cam._target_ortho_size
	touch(0, a, true)
	touch(1, b, true)
	drag(1, b, b + Vector2(90, 10))
	touch(1, b, false)
	touch(0, a, false)
	ck(
		(
			not is_equal_approx(cam._target_ortho_size, zoom)
			and dm.records.is_empty()
			and dm._last_validation.get("uv") == Vector2(1, 7)
		),
		"pinch"
	)
	touch(0, a, true)
	touch(0, a, false)
	ck(not dm._last_validation.valid and ed.accept.disabled, "invalid tap")
	var key = InputEventAction.new()
	key.action = "ui_cancel"
	key.pressed = true
	root.push_input(key, true)
	for i in 8:
		await process_frame
	print(
		"UI ",
		h._garden_editor,
		" ",
		h.page,
		" ",
		h.build_subtab,
		" ",
		h._active_scroll.scroll_vertical,
		" ",
		scroll
	)
	ck(
		(
			h._garden_editor == null
			and h.page == 1
			and h.build_subtab == 1
			and h._active_scroll.scroll_vertical == scroll
			and not dm.is_preview_active()
		),
		"back scroll"
	)
	h._open_garden("bench", "")
	for i in 20:
		await process_frame
	ed = h._garden_editor
	var btn = ed.accept.get_global_rect().get_center()
	print("UI confirm ", btn, " ", ed.accept.disabled, " ", ed.status.text)
	for down in [true, false]:
		var press = InputEventMouseButton.new()
		press.position = btn
		press.global_position = btn
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = down
		root.push_input(press, true)
		await process_frame
	for i in 6:
		await process_frame
	ck(dm.records.size() == 1, "confirm button")
	if dm.records.is_empty():
		h.consume_back()
		return
	var iid = dm.records.keys()[0]
	var iid2 = dm.place_decor("bench", dm.layout.ground(Vector2(1.25, 9.25)))
	print("TEST second ", iid2, " ", dm.message, " ", dm.records.keys())
	h._open_garden("bench", iid)
	await process_frame
	ed = h._garden_editor
	var second = ed._project(dm.sites[iid2].snapped_pos + Vector3.UP * 0.6)
	touch(0, second, true)
	touch(0, second, false)
	ck(ed.selected == iid2, "world instance")
	ed._begin()
	ed._flip()
	ed.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ck(not dm.is_preview_active() and dm.records.size() == 2 and not dm.records[iid2].flip, "focus")
	dm.recall_decor(iid)
	dm.recall_decor(iid2)
	h.consume_back()
	h.hide()


func placements():
	var dm = w.garden
	var l = dm.layout
	var flight = w._ground.flights[0]
	var tests = [
		w.bridge_wood.global_position,
		w.bridge_east.global_position,
		l._bank_line[55].world_pos,
		l.ground(flight.center),
		l.ground(w._site("reception", "Q1")),
		l.ground(w._site("tea_house")),
		at(15, -30),
		at(-3, 7) # actual dirt road
	]
	for p in tests:
		var result = dm.validate_placement("bench", p)
		ck(not result.valid, "unsafe " + str(p))
		print("CHECK ", l.uv(p), " ", result.reason)
	var crown = dm.validate_placement("sakura", at(0.75, 4.5))
	ck(
		crown.reason.begins_with("Che quầy") and dm.validate_placement("bench", at(0.75, 4.5)).valid,
		"canopy at valid base"
	)
	var before = cam.terrain_mask
	dm.start_placement_preview("bench")
	cam.terrain_mask = 1 << 29
	ck(not dm.screen_preview(Vector2(360, 640)).valid, "no plane fallback")
	cam.terrain_mask = before
	dm.cancel_preview()
	for bed in l.beds:
		root.get_node("ResortProgressionManager")._unlocked_zones[bed.zone] = true
	for p in [Vector2(3.25, 5), Vector2(1, 7), Vector2(0, 11), Vector2(18, -31),
			Vector2(16, -15), Vector2(-18, 31), Vector2(20, -22), Vector2(-22, -4), Vector2(7, 18), Vector2(1, 26)]:
		var site = dm.validate_placement("bench", l.ground(p))
		print("OPEN ", p, " ", site.valid, " ", site.reason)
		ck(site.valid, "open grass " + str(p))
		var iid = dm.place_decor("bench", l.ground(p))
		ck(not iid.is_empty(), "place on grass " + str(p) + " " + dm.message)
		if not iid.is_empty():
			ck(not l._on_nav(l.ground(p)), "solid footprint " + str(p))
			ck(l.usable(dm.sites[iid].slots[0]), "accessible seat " + str(p))
			ck(dm.recall_decor(iid) and w.nav_region.navigation_mesh == l.navigation.base, "restore terrain")
	var bench = dm.place_decor("bench", at(1, 7))
	ck(dm.move_decor(bench, at(1, 6)) and l._on_nav(at(1, 7)), "move over own old footprint")
	ck(dm.recall_decor(bench), "clear moving bench")
	for id in l.specs:
		ck(dm.start_placement_preview(id), "preview " + id)
		var opts = dm.suggestions()
		ck(not opts.is_empty(), "garden available " + id)
		if id in ["bench", "tea_table"]:
			ck(opts.size() >= 10, "suggestions " + id)
			print("BEDS ", id, " ", opts.map(func(s): return s.bed.id))
		if not opts.is_empty():
			var site = opts[0]
			var iid = dm.place_decor(id, site.snapped_pos)
			ck(iid != "" and dm.recall_decor(iid), "place recall " + id)
		dm.cancel_preview()
	var slot = dm.validate_placement("bench", at(1.5, 5)).slots[0].duplicate()
	slot.exit = at(1.5, 5)
	ck(not l.usable(slot), "no exit")


func chime_test():
	var dm = w.garden
	var hook = dm.layout.hooks.values()[0].global_position
	var iid = dm.place_decor("chime", hook)
	var bell = dm._placed[iid]
	if capture:
		cam.zoom_to_size(7.5, true)
		cam.focus_world_position(hook, true)
	var settings = root.get_node("SettingsManager")
	settings.set_reduced_motion(false)
	var animal = w.guest_spawner.spawn_guest_at("rabbit", at(-1, 36))
	for i in 10:
		await process_frame
	ck(bell.chime_near and not is_zero_approx(bell.visual_sprite.rotation.z), "near chime")
	shot("chime")
	settings.set_reduced_motion(true)
	for i in 2:
		await process_frame
	ck(is_zero_approx(bell.visual_sprite.rotation.z), "reduced chime")
	settings.set_reduced_motion(false)
	w.guest_spawner._on_guest_departed(w.guest_spawner.get_controller_for_animal(animal).guest_id)
	dm.recall_decor(iid)


func connections():
	var dm = w.garden
	var before = paths()
	var walkers = crowd_routes()
	ck(before.size() == 70 and walkers.size() == 494, "baseline endpoints and crowd routes")
	var n = w.garden_bakes
	for bed in [dm.layout.beds[-1]] + dm.layout.beds.slice(0, -1):
		var id = (
			"torii"
			if bed.id == "gate"
			else ("tea_table" if bed.id in ["shrine", "maple", "bath", "koi"] else "bench")
		)
		dm.start_placement_preview(id)
		var opts = dm.suggestions().filter(func(s): return s.bed.id == bed.id)
		if opts.is_empty():
			dm.start_placement_preview("bonsai")
			id = "bonsai"
			opts = dm.suggestions().filter(func(s): return s.bed.id == bed.id)
		if not opts.is_empty():
			ck(dm.place_decor(id, opts[0].snapped_pos) != "", "populate " + bed.id)
		else:
			ck(false, "empty " + bed.id)
		dm.cancel_preview()
	print("TEST full ", dm.records.keys())
	await physics_frame
	ck(n == w.garden_bakes, "zero bakes")
	var count = dm.records.size()
	ck(count == dm.layout.beds.size(), "all gardens occupied")
	if capture:
		cam.zoom_to_size(14, true)
		cam.focus_world_position(dm.sites[dm.records.keys()[0]].snapped_pos, true)
		await RenderingServer.frame_post_draw
		shot("torii")
	for flag in [false, true]:
		w._sync_facility_visual_and_registry("tea_house_2", flag)
		for i in 8:
			await physics_frame
		ck(dm.layout.synced and dm.records.size() == count, "revalidate after building")
		ck(
			not dm.validate_placement("bench", dm.layout.ground(w._site("tea_house_2"))).valid,
			"protected plot"
		)
	print("TEST bakes ", n, " ", w.garden_bakes)
	var after = paths()
	var full_routes = crowd_routes()
	for key in walkers:
		ck(full_routes.has(key), "populated crowd route " + key)
	print("POPULATED ROUTES ", full_routes.size())
	var passed = 0
	for k in before:
		ck(after.has(k) and after[k] <= maxf(0.3, before[k] + 0.00001), "path " + k)
		if after[k] <= 0.30:
			passed += 1
	ck(passed == 69 and after.souvenir_shop_2_3 <= 0.38444, "old Q2")
	print("TEST endpoints ", passed, "/", before.size(), " ", after.souvenir_shop_2_3)
	var reg = w.facility_registry
	var s = w.guest_spawner
	for id in ["private_bath", "guest_house", "tea_house", "reception"]:
		var cap = reg.get_facility(id).service_slots.size()
		for i in cap + 2:
			ck(reg.reserve_facility(id, str(i)).ok, "reserve")
		reg.release_guest("0")
		ck(reg.get_guest_booking(str(cap)).mode == "SERVICE", "promote")
		ck(reg.get_guest_booking(str(cap + 1)).slot_idx == 0, "advance")
		for i in cap + 2:
			reg.release_guest(str(i))
	for br in [w.bridge_wood, w.bridge_east]:
		for side in [1, -1]:
			var a = s.spawn_guest_at("rabbit", br.to_global(Vector3(side * 4.5, 0, 0)))
			var ctrl = s.get_controller_for_animal(a)
			ctrl.command_go_to_world_position(br.to_global(Vector3(-side * 4.5, 0, 0)), "test")
			ctrl.world_destination_arrived.connect(done.bind(ctrl))
			ctrl.stuck_recovered.connect(stuck)
	for i in 1500:
		await physics_frame
		if complete == 4:
			break
	ck(complete == 4, "four bridge crossings")
	print("TEST crossings ", complete)
	await service_test()
	for iid in dm.records.keys():
		dm.recall_decor(iid)
	ck(w.garden_bakes == n + 2, "only two building bakes")


func service_test():
	var payments = []
	var wallet = root.get_node("EconomyManager")
	var collect = func(_service, _amount, ticket, _pos): payments.append(ticket)
	wallet.service_revenue_earned.connect(collect)
	for station in [w.ramen_kitchen, w.tea_pavilion]:
		var ticket = w.order_at(station == w.tea_pavilion)
		for i in 1800:
			await physics_frame
			if payments.has(ticket) and station.seat_records[0].state == "FREE":
				break
		ck(not ticket.is_empty() and payments.count(ticket) == 1, "one payment " + station.name)
		ck(station.seat_records[0].state == "FREE", "cleared " + station.name)
		print("SERVICE ", station.name, " ", payments.count(ticket), " ", station.seat_records[0].state)
	wallet.service_revenue_earned.disconnect(collect)


func crowd_routes():
	# Use the same anchor thresholds, service exclusions and bridge checks as
	# the background walkers. Compare by source marker, even if Recast snaps it.
	var walker = preload("res://scripts/a2/life/resort_crowd.gd").new()
	walker.setup(w)
	walker.rebuild()
	var routes = {}
	for i in walker.zones.size():
		var z = walker.zones[i]
		var spec = walker.DISTRICTS[i]
		var anchors = {}
		for group in [2, 3]:
			var points = z.stops if group == 2 else z.gates
			for uv in spec[group]:
				var target = w._uv(uv)
				if group == 2:
					target += w._site(z.site)
				var point = NavigationServer3D.map_get_closest_point(walker.map, w._on_ground(target))
				if points.has(point):
					anchors[str(target)] = point
		for a in anchors:
			for b in anchors:
				if a < b and not walker.route(anchors[a], anchors[b], false).is_empty():
					routes[z.site + a + b] = true
	return routes


var complete = 0


func done(_gid, label, ctrl):
	if label != "test":
		return
	ck(ctrl.bridge_crossings_completed > 0, "crossed bridge")
	complete += 1
	ctrl.stop_lifecycle()


func stuck(gid, reason, _p, _t):
	ck(false, str(gid) + " " + str(reason))


func paths():
	var nav = w.get_world_3d().navigation_map
	var start = w.get_node("InterestPoints/Entrance_A1").global_position
	var data = {}
	for id in w._facility_nodes:
		var f = w.facility_registry.get_facility(id)
		if f.is_empty():
			continue
		var pts = [f.entrance_pos, f.exit_pos] + Array(f.queue_positions)
		for i in pts.size():
			var pt = pts[i]
			var p = NavigationServer3D.map_get_path(nav, start, pt, true)
			data[id + "_" + str(i)] = 999.0 if p.is_empty() else (p[-1] - pt).slide(Vector3.UP).length()
	return data


func visitor(species, pos):
	var a = w.guest_spawner.spawn_guest_at(species, pos)
	var ctrl = a.get_node("BehaviorController3D")
	var gid = w.guest_spawner.active_controllers.find_key(ctrl)
	w._cleanup_autonomous_visit(gid, false)
	ctrl.cancel_precision_motion()
	w._guest_stage[gid] = 3
	w._plan_autonomous_step(gid, ctrl)
	return gid


func visit_tests():
	var dm = w.garden
	var v = dm.visits
	var s = w.guest_spawner
	var iid = dm.place_decor("bench", at(1.5, 5))
	var pos = dm.sites[iid].slots[0].exit
	if capture:
		await depth_test(dm._placed[iid])
	var opposite = visitor("rabbit", at(18, 22))
	ck(not v.busy(iid), "no crossing for garden")
	s._on_guest_departed(opposite)
	dm.start_placement_preview("bench", iid)
	var denied = visitor("rabbit", pos)
	ck(not v.guests.has(denied), "move lock")
	s._on_guest_departed(denied)
	dm.cancel_preview()
	var a = visitor("capybara", pos)
	var b = visitor("rabbit", pos)
	ck(
		v.guests.has(a) and not v.guests.has(b) and s.active_controllers[b].current_point != null,
		"race scenic"
	)
	ck(not dm.recall_decor(iid) and dm.message == "Khách đang dùng", "busy")
	var old = v.guests[a].tag
	s.active_controllers[a].command_go_to_world_position(at(-3, 11), "replacement")
	ck(not v.busy(iid), "replacement command")
	for g in [a, b]:
		s._on_guest_departed(g)
	v.prioritize(iid)
	a = visitor("capybara", pos)
	var stale = v.guests[a].tag
	v.cancel(a)
	v.prioritize(iid)
	w._plan_autonomous_step(a, s.active_controllers[a])
	v._finish(a, old)
	v.arrived(a, stale)
	ck(v.busy(iid) and v.guests[a].phase == "walk", "old ticket")
	v.guests[a].due = v._clock - 1
	v.tick(0.01)
	ck(not v.busy(iid) and s.active_controllers[a].current_point != null, "expiry")
	s._on_guest_departed(a)
	v.prioritize(iid)
	a = visitor("rabbit", dm.sites[iid].slots[0].origin)
	var controller = s.active_controllers[a]
	var actor = controller.get_parent()
	for tick in 750:
		await process_frame
		if actor.current_state == "sit":
			break
	ck(v.busy(iid) and actor.current_state == "sit", "walk from village to seat")
	for tick in 20:
		await process_frame
	ck(not actor.sprite_3d.position.is_zero_approx(), "lifted onto cushion")
	controller.command_go_to_world_position(at(-3, 11), "new_trip")
	ck(not v.busy(iid) and not controller.owns_wait_pose and actor.sprite_3d.position.is_zero_approx(), "cancel during use")
	s._on_guest_departed(a)
	dm.recall_decor(iid)
	var before = dm.wallet.state.visits
	var initial_seq = dm.wallet.state.letter_seq
	var storage = root.get_node("SaveManager")
	var original_temp = storage.temp_file_path
	for label in ["bench", "tea_table", "picnic", "parasol", "pond", "waterfall", "zen", "tanuki", "bench_flip", "tea_table_flip", "picnic_flip"]:
		var id = label.trim_suffix("_flip")
		dm.start_placement_preview(id)
		dm.flip = label.ends_with("_flip")
		var opts = dm.suggestions()
		var r = opts[0]
		if label == "bench":
			r = opts.filter(func(q): return q.bed.id == "bath")[0]
		dm.update_preview_world_pos(r.snapped_pos)
		iid = dm.confirm_preview_at(r.snapped_pos)
		ck(dm.records[iid].flip == label.ends_with("_flip"), "mirror " + label)
		if capture:
			cam.zoom_to_size(7.5, true)
			cam.focus_world_position(r.snapped_pos, true)
		var guests = []
		for slot in r.slots:
			var small = slot.id == 1 or label == "picnic" or label == "bench_flip"
			var gid = visitor("rabbit" if small else "capybara", slot.exit)
			ck(v.guests.has(gid) and not w._guest_active_plan.has(gid), "reservation " + id)
			guests.append(gid)
		ck(not dm.start_placement_preview(id, iid) and dm.message == "Khách đang dùng", "busy item " + id)
		var used = {}
		if label == "bench":
			storage.temp_file_path = "user://missing/letter.tmp"
		for i in 510:
			await process_frame
			if capture and i in [35, 140, 180, 265]:
				shot(label + str(i))
				if i == 140:
					cam.zoom_to_size(21.5, true)
					cam.focus_world_position(r.snapped_pos, true)
				elif i == 180:
					cam.zoom_to_size(7.5, true)
					cam.focus_world_position(r.snapped_pos, true)
			for g in guests:
				if (
					v.guests.has(g)
					and v.guests[g].phase == "use"
					and v.guests[g].animal.current_state == dm.layout.specs[id].clip
				):
					used[g] = true
			if not v.busy(iid):
				break
		if label == "bench":
			storage.temp_file_path = original_temp
			ck(dm.wallet.state.letter_seq == initial_seq and dm.wallet.state.letters.is_empty(), "failed letter hidden")
		print("ACT ", label, " ", used.keys(), " ", r.snapped_pos.y)
		for g in guests:
			ck(
				(
					used.has(g)
					and w._guest_stage.get(g) == 4
					and s.active_controllers[g].get_parent().sprite_3d.position.is_zero_approx()
				),
				"completed " + id
			)
			s._on_guest_departed(g)
		ck(dm.recall_decor(iid), "released " + id)
		ck(dm.wallet.state.letters.is_empty(), "collect on recall")
	ck(dm.wallet.state.visits == before + 13, "natural visits")
	ck(dm.wallet.state.letter_seq == initial_seq + 5, "five letters across all props")
	iid = dm.place_decor("bench", at(1.5, 5))
	a = visitor("rabbit", pos)
	s._on_guest_departed(a)
	ck(not v.busy(iid), "despawn")
	v.prioritize(iid)
	visitor("rabbit", pos)
	ck(v.busy(iid), "active before teardown")


func depth_test(bench):
	# Freeze the same walk frame on each side of the bench. Compare the
	# overlapping silhouettes to both isolated layers in the real framebuffer.
	for species in ["capybara", "rabbit"]:
		var actor = w._make_guest(species)
		actor.ai_active = false
		actor.begin_walk_step()
		var sprite = actor.sprite_3d
		var frame = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
		var silhouette = BitMap.new()
		silhouette.create_from_image_alpha(frame.get_image(), 0.65)
		for zoom in [7.5, 21.5]:
			cam.zoom_to_size(zoom, true)
			cam.focus_world_position(bench.global_position, true)
			for side in [-1, 1]:
				actor.global_position = bench.global_position + w._world(Vector2(0, 0.46 * side))
				actor.hide()
				await RenderingServer.frame_post_draw
				var only_bench = root.get_texture().get_image()
				bench.hide()
				actor.show()
				await RenderingServer.frame_post_draw
				var only_actor = root.get_texture().get_image()
				bench.show()
				await RenderingServer.frame_post_draw
				var both = root.get_texture().get_image()
				var label = "%s_%s_%s" % [species, zoom, side]
				shot(label)
				var foreground = only_bench if side < 0 else only_actor
				var expected = 0
				var overlap = 0
				var center = cam.camera.unproject_position(bench.global_position)
				var foot = cam.camera.unproject_position(sprite.global_position)
				var pixel_x = cam.camera.unproject_position(sprite.global_position + cam.camera.global_basis.x).x - foot.x
				var pixel_y = foot.y - cam.camera.unproject_position(sprite.global_position + Vector3.UP).y
				var radius = ceili(pixel_x)
				for y in range(int(center.y) - radius, int(center.y), 2):
					for x in range(int(center.x) - radius, int(center.x) + radius, 2):
						var pt = (Vector2(x, y) - foot) / Vector2(pixel_x, -pixel_y) / sprite.pixel_size - sprite.offset
						var pixel = Vector2i(floori(pt.x), frame.get_height() - 1 - floori(pt.y))
						if sprite.flip_h:
							pixel.x = frame.get_width() - 1 - pixel.x
						if not Rect2i(Vector2i.ZERO, silhouette.get_size()).has_point(pixel) or not silhouette.get_bitv(pixel):
							continue
						var uv = w._uv(bench.info.pivot) + (Vector2(x, y) - center) / Vector2(pixel_x, pixel_y) / bench.info.size
						var mask = w.garden.layout.masks.bench
						if not Rect2(0, 0, 1, 1).has_point(uv) or not mask.get_bitv(Vector2i(uv * Vector2(mask.get_size()))):
							continue
						overlap += 1
						if foreground.get_pixel(x, y) == both.get_pixel(x, y):
							expected += 1
				print("DEPTH ", label, " ", expected, "/", overlap)
				ck(overlap > 10 and expected > 0.9 * overlap, label)
		actor.queue_free()
