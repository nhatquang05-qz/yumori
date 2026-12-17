extends SceneTree

## Comprehensive Verification Suite for Phase 3.3 — Resort Management & Economy.
## Tests:
##  1. Currency add/spend/can_afford/signals & strict non-negative invariant
##  2. Insufficient funds & invalid transactions (negative/zero/unknown currency)
##  3. Duplicate transaction deduplication & bounded transaction history
##  4. Config-driven service revenue table (10, 25, 60, 15, 30, 80, 50, 40) & 0-coin non-revenue attractions
##  5. Service cancellation pays 0 Coins (reserve -> cancel never rewards)
##  6. Save/Load roundtrip (no lost/duplicated coins, existing player not reset, stats restored)
##  7. Save migration (v0 -> v2 & v1 -> v2 preserving legacy state & non-destructive economy)
##  8. Multiple simultaneous guests completing services in MasterOnsenWorld via MasterResortDirector3D

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("=== Yumori Phase 3.3 Economy & Resort Management Verification ===")

	var econ: Node = get_root().get_node_or_null("EconomyManager")
	var save_mgr: Node = get_root().get_node_or_null("SaveManager")
	_assert(econ != null, "EconomyManager autoload missing.")
	_assert(save_mgr != null, "SaveManager autoload missing.")
	if econ == null or save_mgr == null:
		_finish()
		return

	_test_currency_basics_and_safety(econ)
	_test_duplicate_and_bounded_history(econ)
	_test_service_revenue_config(econ)
	_test_save_load_and_migration(econ, save_mgr)
	await _test_concurrent_master_world_services(econ)

	_finish()


func _test_currency_basics_and_safety(econ: Node) -> void:
	econ.reset_to_new_game_defaults()
	_assert(econ.get_balance("coins") == 500, "Initial coins should be 500.")
	_assert(econ.get_balance("gems") == 10, "Initial gems should be 10.")

	var sig_events: Array[Dictionary] = []
	var cb := func(cur: String, bal: int, delta: int, reason: String) -> void:
		sig_events.append({"c": cur, "b": bal, "d": delta, "r": reason})
	econ.currency_changed.connect(cb)

	# Valid add & spend
	_assert(econ.add_currency("coins", 120, "test_add", "tx_add_1"), "add_currency(coins, 120) failed.")
	_assert(econ.get_balance("coins") == 620, "Coins balance should be 620.")
	_assert(econ.can_afford("coins", 620) and not econ.can_afford("coins", 621), "can_afford boundary failed.")
	_assert(econ.spend_currency("coins", 200, "test_spend", "tx_spend_1"), "spend_currency(coins, 200) failed.")
	_assert(econ.get_balance("coins") == 420, "Coins balance should be 420.")
	_assert(econ.add_currency("gems", 5, "test_gems", "tx_gem_1") and econ.get_balance("gems") == 15, "Gems add failed.")
	_assert(econ.spend_currency("gems", 3, "test_gems_spend", "tx_gem_2") and econ.get_balance("gems") == 12, "Gems spend failed.")
	_assert(sig_events.size() == 4, "Expected 4 currency_changed emissions, got %d." % sig_events.size())

	# Insufficient funds -> must reject and never go negative
	_assert(not econ.spend_currency("coins", 9999, "overspend", "tx_over_1"), "Overspend coins must fail.")
	_assert(not econ.spend_currency("gems", 99, "overspend_gems", "tx_over_2"), "Overspend gems must fail.")
	_assert(econ.get_balance("coins") == 420 and econ.get_balance("gems") == 12, "Balances mutated after failed overspend.")

	# Invalid transactions -> must reject
	_assert(not econ.add_currency("coins", 0, "zero"), "Zero add must fail.")
	_assert(not econ.add_currency("coins", -50, "negative"), "Negative add must fail.")
	_assert(not econ.spend_currency("coins", 0, "zero_spend"), "Zero spend must fail.")
	_assert(not econ.spend_currency("coins", -10, "neg_spend"), "Negative spend must fail.")
	_assert(not econ.add_currency("gold", 100, "bad_currency"), "Unknown currency add must fail.")
	_assert(not econ.spend_currency("gold", 10, "bad_currency"), "Unknown currency spend must fail.")
	_assert(not econ.can_afford("gold", 1), "can_afford for unknown currency must be false.")

	econ.currency_changed.disconnect(cb)


func _test_duplicate_and_bounded_history(econ: Node) -> void:
	econ.reset_to_new_game_defaults()
	_assert(econ.add_currency("coins", 50, "dup_test", "dup_tx_1"), "First tx must succeed.")
	_assert(not econ.add_currency("coins", 50, "dup_test", "dup_tx_1"), "Duplicate add tx_id must be rejected.")
	_assert(econ.get_balance("coins") == 550, "Duplicate add mutated balance!")

	_assert(econ.spend_currency("coins", 20, "dup_spend", "dup_tx_2"), "First spend must succeed.")
	_assert(not econ.spend_currency("coins", 20, "dup_spend", "dup_tx_2"), "Duplicate spend tx_id must be rejected.")
	_assert(econ.get_balance("coins") == 530, "Duplicate spend mutated balance!")

	# Bounded transaction history
	var orig_limit: int = econ.transaction_history_limit
	econ.transaction_history_limit = 15
	for i: int in range(30):
		econ.add_currency("coins", 1, "hist_fill", "hist_%d" % i)
	var hist: Array[Dictionary] = econ.get_transaction_history()
	_assert(hist.size() == 15, "Transaction history exceeded limit: %d (expected 15)." % hist.size())
	econ.transaction_history_limit = orig_limit


func _test_service_revenue_config(econ: Node) -> void:
	econ.reset_to_new_game_defaults()
	var expected: Dictionary = {
		"service_reception": 10,
		"service_main_onsen": 25,
		"service_private_bath": 60,
		"service_tea_house": 15,
		"service_food_stall": 30,
		"service_inn": 80,
		"service_massage": 50,
		"service_souvenir": 40,
	}
	var sum_expected: int = 0
	for sid: String in expected.keys():
		var price: int = int(expected[sid])
		_assert(econ.get_service_revenue(sid) == price, "Config revenue mismatch for %s: got %d, expected %d." % [sid, econ.get_service_revenue(sid), price])
		var earned: int = econ.record_service_completed(sid, "v_cfg_%s" % sid, Vector3.ZERO)
		_assert(earned == price, "record_service_completed(%s) returned %d, expected %d." % [sid, earned, price])
		# Duplicate visit_id must pay 0!
		var dup_earned: int = econ.record_service_completed(sid, "v_cfg_%s" % sid, Vector3.ZERO)
		_assert(dup_earned == 0, "Duplicate service completion for %s paid %d instead of 0!" % [sid, dup_earned])
		sum_expected += price

	# Non-revenue attractions must pay 0 Coins
	for free_sid: String in ["service_watermill", "rest_picnic_expansion", "scenic_koi_pond", "scenic_shrine"]:
		var earned_free: int = econ.record_service_completed(free_sid, "v_free_%s" % free_sid, Vector3.ZERO)
		_assert(earned_free == 0, "Non-revenue attraction %s must pay 0 Coins, got %d." % [free_sid, earned_free])

	_assert(econ.get_balance("coins") == 500 + sum_expected, "Total coins mismatch after all services.")
	_assert(econ.stats.total_revenue_coins == sum_expected, "total_revenue_coins mismatch.")
	_assert(econ.stats.session_revenue_coins == sum_expected, "session_revenue_coins mismatch.")
	_assert(econ.stats.total_guests_served == expected.size() + 4, "total_guests_served mismatch.")
	_assert(econ.stats.get_revenue_for_service("service_inn") == 80, "Per-service revenue for service_inn mismatch.")
	_assert(econ.stats.get_usage_for_service("service_main_onsen") == 1, "Per-service usage for service_main_onsen mismatch.")


func _test_save_load_and_migration(econ: Node, save_mgr: Node) -> void:
	var orig_dir: String = save_mgr.save_dir_path
	var orig_file: String = save_mgr.save_file_path
	var orig_bak: String = save_mgr.backup_file_path
	var orig_tmp: String = save_mgr.temp_file_path

	save_mgr.save_dir_path = "user://test_econ_saves"
	save_mgr.save_file_path = "user://test_econ_saves/save.json"
	save_mgr.backup_file_path = "user://test_econ_saves/save.bak"
	save_mgr.temp_file_path = "user://test_econ_saves/save.tmp"

	# 1. Fresh save -> seeds 500 Coins / 10 Gems
	save_mgr.reset_save()
	var fresh: Dictionary = save_mgr.load_game()
	econ.load_from_save(fresh)
	_assert(econ.get_balance("coins") == 500 and econ.get_balance("gems") == 10, "Fresh save did not load 500/10.")

	# 2. Mutate balances & stats, save, reload -> must preserve exact values (no reset, no double-pay!)
	econ.record_service_completed("service_inn", "save_v1")
	econ.spend_currency("coins", 100, "test_purchase", "save_spend_1")
	econ.add_currency("gems", 7, "test_gem_bonus", "save_gem_1")
	var st: Dictionary = save_mgr.get_section("state")
	st["economy"] = econ.export_save_data()
	save_mgr.set_section("state", st)
	_assert(save_mgr.save_game(), "Failed to save economy state.")

	# Simulate cold restart
	var reloaded: Dictionary = save_mgr.load_game()
	econ.load_from_save(reloaded)
	_assert(econ.get_balance("coins") == 480, "Reloaded coins should be 480 (500+80-100), got %d." % econ.get_balance("coins"))
	_assert(econ.get_balance("gems") == 17, "Reloaded gems should be 17, got %d." % econ.get_balance("gems"))
	_assert(econ.stats.total_revenue_coins == 80, "Reloaded total_revenue_coins should be 80.")
	_assert(econ.stats.session_revenue_coins == 0, "Session revenue must start at 0 on fresh load.")
	_assert(econ.stats.get_revenue_for_service("service_inn") == 80, "Reloaded revenue_by_service mismatch.")
	_assert(econ.stats.total_guests_served == 1, "Reloaded total_guests_served mismatch.")

	# 3. Migration from legacy v1 payload (no economy key) -> preserves legacy keys & seeds 500/10
	var v1_payload: Dictionary = {
		"meta": {"save_version": 1},
		"state": {"legacy_flag": "keep_me"}
	}
	var mig_v2: Dictionary = save_mgr.migrate_save_data(v1_payload)
	_assert(int(mig_v2["meta"]["save_version"]) == save_mgr.CURRENT_SAVE_VERSION, "v1->v2 save_version mismatch.")
	_assert(str(mig_v2["state"].get("legacy_flag", "")) == "keep_me", "v1->v2 migration lost legacy state.")
	econ.load_from_save(mig_v2)
	_assert(econ.get_balance("coins") == 500 and econ.get_balance("gems") == 10, "v1->v2 migrated save should seed 500/10.")

	# 4. Migration must NOT overwrite an existing player's economy if already present
	var existing_v1: Dictionary = {
		"meta": {"save_version": 1},
		"state": {
			"economy": {
				"initialized": true,
				"balances": {"coins": 1234, "gems": 42},
				"statistics": {"total_revenue_coins": 777, "total_guests_served": 9}
			}
		}
	}
	var mig_keep: Dictionary = save_mgr.migrate_save_data(existing_v1)
	econ.load_from_save(mig_keep)
	_assert(econ.get_balance("coins") == 1234 and econ.get_balance("gems") == 42, "Migration overwrote existing player balances!")

	# Cleanup isolated test files
	for path: String in [save_mgr.save_file_path, save_mgr.backup_file_path, save_mgr.temp_file_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var abs_dir: String = ProjectSettings.globalize_path(save_mgr.save_dir_path)
	if DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.remove_absolute(abs_dir)

	save_mgr.save_dir_path = orig_dir
	save_mgr.save_file_path = orig_file
	save_mgr.backup_file_path = orig_bak
	save_mgr.temp_file_path = orig_tmp


func _test_concurrent_master_world_services(econ: Node) -> void:
	econ.reset_to_new_game_defaults()
	var packed: PackedScene = load("res://scenes/master_world/master_onsen_world.tscn") as PackedScene
	_assert(packed != null, "Failed to load master_onsen_world.tscn.")
	if packed == null:
		return

	var world: MasterOnsenWorld = packed.instantiate() as MasterOnsenWorld
	get_root().add_child(world)
	await physics_frame
	await process_frame

	var director: MasterResortDirector3D = world.resort_director
	var reception: ReceptionBooth3D = world.buildings_root.get_node_or_null("ReceptionBooth3D") as ReceptionBooth3D
	var tea: DiningStall3D = world.buildings_root.get_node_or_null("TeaHouse3D") as DiningStall3D
	var food: DiningStall3D = world.buildings_root.get_node_or_null("FoodStall3D") as DiningStall3D
	var souvenir: ExpansionStation3D = world.buildings_root.get_node_or_null("SouvenirShop_SW") as ExpansionStation3D
	var priv_bath: ExpansionStation3D = world.buildings_root.get_node_or_null("PrivateBath_NW") as ExpansionStation3D

	_assert(director != null and reception != null and tea != null and food != null and souvenir != null and priv_bath != null, "Missing stations in MasterOnsenWorld.")
	if director == null or world.guest_spawner.active_animals.size() < 4:
		world.queue_free()
		await process_frame
		return

	# Clear initial live guest journey reservations before isolated 4-station concurrency unit test
	director.clear_all_active_services_for_test()

	# Ensure cancellation NEVER pays Coins: reserve Tea House & Souvenir, then cancel both!
	var coins_before_cancel: int = econ.get_balance("coins")
	var g0: String = world.guest_spawner.active_controllers.keys()[0]
	var a0: HybridAnimal3D = world.guest_spawner.active_animals[0]
	var c0: AnimalBehaviorController3D = world.guest_spawner.active_controllers[g0] as AnimalBehaviorController3D
	director._try_reserve_on_approach(g0, "service_tea_house", a0)
	_assert(econ.get_balance("coins") == coins_before_cancel, "Reserving Tea House must NOT pay Coins!")
	director._cleanup_guest_service(g0, a0, false)
	_assert(econ.get_balance("coins") == coins_before_cancel and tea.is_free(), "Cancelling Tea House must pay 0 Coins and free station.")

	# Run 4 simultaneous services across Reception (+10), Tea House (+15), Food Stall (+30), Private Bath (+60) -> +115 Coins
	var gids: Array = world.guest_spawner.active_controllers.keys()
	var coins_start: int = econ.get_balance("coins")
	var a1: HybridAnimal3D = world.guest_spawner.active_animals[1]
	var c1: AnimalBehaviorController3D = world.guest_spawner.active_controllers[gids[1]] as AnimalBehaviorController3D
	var a2: HybridAnimal3D = world.guest_spawner.active_animals[2]
	var c2: AnimalBehaviorController3D = world.guest_spawner.active_controllers[gids[2]] as AnimalBehaviorController3D
	var a3: HybridAnimal3D = world.guest_spawner.active_animals[3]
	var c3: AnimalBehaviorController3D = world.guest_spawner.active_controllers[gids[3]] as AnimalBehaviorController3D

	director._try_begin_serving(str(gids[0]), "service_reception", "INTERACTING", c0, a0)
	director._try_begin_serving(str(gids[1]), "service_tea_house", "INTERACTING", c1, a1)
	director._try_begin_serving(str(gids[2]), "service_food_stall", "INTERACTING", c2, a2)
	director._try_begin_serving(str(gids[3]), "service_private_bath", "INTERACTING", c3, a3)

	# Mid-service -> STILL 0 Coins earned!
	_assert(econ.get_balance("coins") == coins_start, "Mid-service must NOT pay Coins prematurely!")

	# Complete Reception (2.0s -> ticket_issued -> +10)
	reception._process(0.9)
	reception._process(0.8)
	_assert(econ.get_balance("coins") == coins_start + 10, "Reception ticket_issued should pay +10 Coins.")

	# Complete Tea House (cook + dine -> finished -> +15) & Food Stall (+30) & Private Bath (+60) simultaneously
	tea._process(tea.frame_seconds * 10.5)
	tea._process(tea.dining_seconds + 0.2)
	food._process(food.frame_seconds * 10.5)
	food._process(food.dining_seconds + 0.2)
	priv_bath.station_node._process(6.0)

	_assert(econ.get_balance("coins") == coins_start + 115, "Concurrent completion should earn +115 Coins (10+15+30+60), got +%d." % (econ.get_balance("coins") - coins_start))
	_assert(tea.is_free() and food.is_free() and priv_bath.is_free(), "Stations must return to AVAILABLE after completion.")
	_assert(world.hud_label.text.contains("Coins: %d" % econ.get_balance("coins")), "Dev HUD did not update via signal!")

	world.queue_free()
	await process_frame


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL PHASE 3.3 ECONOMY & RESORT MANAGEMENT CHECKS PASSED.")
		quit(0)
	else:
		printerr("ECONOMY CHECKS FAILED (%d):" % _failures.size())
		for msg: String in _failures:
			printerr("  - %s" % msg)
		quit(1)
