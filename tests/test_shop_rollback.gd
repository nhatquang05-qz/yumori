extends SceneTree
## Run with APPDATA and OUT pointing at the same fresh PC directory.
const GOLD := "ticket_gold_15m"
const FREE := "gift_daily_free"
const GEM_AD := "gift_video_gems"
const TICKET_AD := "gift_video_ticket_gold_1h"
var gm
var shop
var econ
var save
var mock
var events := []
var failed := 0
var checks := 0


func _initialize():
	run.call_deferred()


func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failed += 1
		push_error(label)


func run():
	var dir := OS.get_environment("OUT").replace("\\", "/")
	save = root.get_node("SaveManager")
	if dir.is_empty() or dir != OS.get_environment("APPDATA").replace("\\", "/") or not OS.get_user_data_dir().replace("\\", "/").begins_with(dir + "/") or save.has_save():
		quit(2)
		return
	gm = root.get_node("GameManager")
	shop = root.get_node("ShopManager")
	econ = root.get_node("EconomyManager")
	shop.clock_override_unix = Time.get_unix_time_from_datetime_string("2030-01-01T12:00:00")
	gm.initialize_app()
	econ.set_process(false)
	shop.set_process(false)
	root.get_node("TutorialManager").skip_tutorial()
	mock = root.get_node("RewardedAdsManager").get_provider()
	var buildings = root.get_node("BuildingManager").get_all_buildings()
	var source
	for b in buildings:
		if b.is_unlocked_and_active() and b.base_income_per_sec > 0:
			source = b
		b.base_income_per_sec = 0.0
	source.base_income_per_sec = 1.0
	print("rate ", econ.get_income_per_second_bn().format_rate())
	shop.grant_ticket(GOLD, 1, "fixture", "seed")
	shop.ticket_used.connect(func(_a,_b,_c,_d,tx): events.append("use:" + tx))
	shop.ticket_granted.connect(func(id,_b,_c,tx): events.append(id + ":" + tx))
	shop.gift_reward_claimed.connect(func(_a,_b,_c,_d,tx): events.append("gift:" + tx))
	shop.starter_chest_claimed.connect(func(_a,tx): events.append("chest:" + tx))
	shop.inventory_changed.connect(func(): events.append("inventory"))
	econ.currency_changed.connect(func(id,_b,delta,reason): events.append([id,delta,reason]))
	econ.currency_bn_changed.connect(func(id,_b,_r,_s): events.append("bn:" + id))
	check(econ.get_income_per_second_bn().to_int_clamped() == 1, "fixture income")
	root.get_node("EventBus").save_completed.connect(func(ok): events.append("saved" if ok else "write_failed"))
	var initial = snapshot()
	gm.is_initialized = false
	var blocked = shop.use_ticket(GOLD, 1, "use")
	gm.is_initialized = true
	check(not blocked.ok and snapshot() == initial and events.is_empty(), "uninitialized")
	direct("use", shop.use_ticket.bind(GOLD, 1, "use"), [
		["coins", 900, "shop_ticket:" + GOLD], "bn:coins", "use:use", "inventory"])
	check(shop.get_ticket_count(GOLD) == 0 and econ.get_balance("coins") == 1400, "ticket payout")
	check(not shop._reward_states.has(FREE), "missing initial ledger")
	direct("free", shop.claim_free_gift.bind(FREE, "free"), [
		["coins", 300, "shop_reward:" + FREE], "bn:coins", "gift:free", "inventory"])
	check(shop.get_reward_daily_remaining(FREE) == 5 and shop.get_reward_cooldown_remaining(FREE) == 14400 and econ.get_balance("coins") == 1700, "free payout")
	direct("chest", shop.claim_starter_chest.bind("chest"), [
		["gems", 10, "starter_chest"], "bn:gems", GOLD + ":chest", "ticket_gold_1h:chest",
		"ticket_heart_15m:chest", "chest:chest", "inventory"])
	check(shop._starter_chest_claimed and econ.get_balance("gems") == 20 and shop._inventory == {GOLD: 2, "ticket_gold_1h": 1, "ticket_heart_15m": 1}, "chest payout")
	check(shop.request_ad_reward(GEM_AD, "cancel").ok, "cancel request")
	events.clear()
	mock.close_early()
	shop.clock_override_unix += shop.PENDING_AD_GRACE_SEC + 1
	mock.trigger_late_earned("cancel")
	check(events.is_empty() and shop.get_reward_daily_remaining(GEM_AD) == 3 and not shop._pending_ad_requests.has("cancel"), "canceled, expired")
	video(GEM_AD, [["gems", 5, "shop_reward:" + GEM_AD], "bn:gems"], source)
	check(econ.get_balance("gems") == 25, "video gems")
	video(TICKET_AD, ["ticket_gold_1h:" + TICKET_AD], source)
	check(shop.get_ticket_count("ticket_gold_1h") == 2, "video ticket")
	video("gift_video_gold", [["coins", 1800, "shop_reward:gift_video_gold"], "bn:coins"], source)
	check(econ.get_balance("coins") == 3500, "frozen quote")
	var petals = gm.sakura.state.balance
	video("gift_video_sakura", [], source)
	check(gm.sakura.state.balance == petals + 5, "sakura once")
	var disk = save.load_game()
	var expected = persisted()
	shop.load_from_save(disk)
	econ.load_from_save(disk)
	gm.sakura.setup(gm, disk.state.garden_sakura)
	check(persisted() == expected, "disk reload")
	check(not shop.use_ticket(GOLD, 1, "use").ok, "reloaded ID")
	shop.clock_override_unix += 14400
	check(shop.get_reward_cooldown_remaining(FREE) == 0, "free cooldown expired")
	events.clear()
	var previous = snapshot()
	var path = save.temp_file_path
	save.temp_file_path = "user://missing/second_free.tmp"
	var second = shop.claim_free_gift(FREE, "second")
	save.temp_file_path = path
	check(not second.ok and shop.get_reward_daily_remaining(FREE) == 5, "restore existing ledger")
	verify_failure("second", previous)
	shop.clock_override_unix += 86400
	check(shop.get_reward_daily_remaining(FREE) == 6, "next UTC day")
	shop.clock_override_unix -= 86400
	check(shop.get_reward_daily_remaining(FREE) == 6, "clock rollback")
	check(shop.request_ad_reward(TICKET_AD, "full").ok, "request before bag full")
	shop._inventory.ticket_gold_1h = shop.max_inventory_stack
	events.clear()
	mock.complete_current_ad()
	check(events.is_empty() and not shop.has_pending_reward() and shop.get_reward_daily_remaining(TICKET_AD) == 1, "eligibility failure does not retry")
	print("Rollback checks ", checks, ", failed ", failed)
	gm.request_shutdown(int(failed > 0))


func snapshot():
	return [shop.capture_transaction_snapshot(), econ.export_save_data(), econ._session_earned_bn.to_dict(),
		econ._processed_tx_ids.duplicate(), econ._tx_id_order.duplicate(), econ._dirty, econ._autosave_timer,
		gm.sakura.state.balance, shop._tx_in_flight]


func persisted():
	# The JSON reader decodes integers as floats, including transaction history fields.
	return JSON.parse_string(JSON.stringify([shop.export_save_data(), econ.export_save_data(), gm.sakura.state.balance]))


func verify_failure(tx, before):
	print(tx, " failed write: balances=", econ.export_save_data().balances, " bag=", shop._inventory, " events=", events)
	check(before == snapshot() and not shop._tx_in_flight, tx + " complete rollback")
	check(events == ["write_failed"] and not shop._processed_tx_ids.has(tx), tx + " silent rollback")
	check(gm.save_current_state(), tx + " unrelated save")
	var disk = save.load_game().state
	check([disk.shop, disk.economy, disk.garden_sakura.balance] == persisted(), tx + " no disk leak")
	events.clear()


func direct(tx, action: Callable, expected: Array):
	events.clear()
	var before = snapshot()
	var temp = save.temp_file_path
	save.temp_file_path = "user://missing/" + tx + ".tmp"
	var result = action.call()
	save.temp_file_path = temp
	check(not result.ok and not result.reason.is_empty(), tx + " failure reason")
	verify_failure(tx, before)
	check(action.call().ok, tx + " same ID accepted")
	var committed = snapshot()
	check(not action.call().ok and committed == snapshot(), tx + " duplicate rejected")
	check(events == ["saved"] + expected and shop._processed_tx_ids.has(tx) and not shop._tx_in_flight, tx + " committed signals " + str(events))
	print(tx, " committed ", events)


func video(id, expected: Array, source):
	var left = shop.get_reward_daily_remaining(id)
	var before = snapshot()
	check(shop.request_ad_reward(id, id).ok, id + " start")
	events.clear()
	var temp = save.temp_file_path
	save.temp_file_path = "user://missing/video.tmp"
	if id == TICKET_AD:
		mock.close_then_late_earn()
		mock.trigger_late_earned(id)
	else:
		mock.emit_duplicate_earned(id)
		mock.complete_current_ad()
	save.temp_file_path = temp
	verify_failure(id, before)
	check(shop.has_pending_reward(id) and not shop.request_ad_reward(id, "again").ok, id + " retained")
	check(shop.get_reward_daily_remaining(id) == left and shop.get_reward_cooldown_remaining(id) == 0, id + " limits unchanged")
	shop._on_ad_failed(id, "late failure")
	shop.clock_override_unix += shop.PENDING_AD_ORPHAN_SEC + 1
	shop._prune_expired_pending_ad_requests()
	mock.emit_duplicate_earned(id)
	shop._process(0.1)
	check(events.is_empty() and shop._pending_ad_requests.has(id), id + " delay and duplicate")
	if not shop._pending_ad_requests.has(id):
		return
	if id == "gift_video_gold":
		source.base_income_per_sec = 9.0
		check(econ.get_income_per_second_bn().to_int_clamped() == 9, "rate changed")
	save.temp_file_path = "user://missing/retry.tmp"
	shop._pending_ad_requests[id].retry_at = 0
	shop._process(0.1)
	save.temp_file_path = temp
	verify_failure(id, before)
	if id == GEM_AD:
		# Exercise one real retry interval. Other cases advance only the retry deadline.
		var wait_ms = shop._pending_ad_requests[id].retry_at - Time.get_ticks_msec()
		check(wait_ms > 0 and wait_ms <= shop.REWARD_RETRY_MS, "backoff after repeated failure")
		OS.delay_msec(maxi(0, wait_ms + 10))
	else:
		shop._pending_ad_requests[id].retry_at = 0
	shop._process(0.1)
	mock.emit_duplicate_earned(id)
	shop._on_ad_closed(id)
	shop._process(0.1)
	expected.append_array(["gift:" + id, "inventory"])
	check(events == ["saved"] + expected, id + " once " + str(events))
	check(shop._processed_tx_ids.has(id) and not shop._pending_ad_requests.has(id) and not shop._tx_in_flight, id + " final state")
	check(shop.get_reward_daily_remaining(id) == left - 1 and shop.get_reward_cooldown_remaining(id) == shop._reward_defs_by_id[id].cooldown_seconds, id + " limits once")
	print(id, " committed ", events)
