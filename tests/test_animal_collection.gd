extends SceneTree

## Phase 3.7 Verification: Animal Collection (20 Species, Discovery, One-Time Reward, Rarity-Gated Weighted Spawning).

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Phase 3.7 Animal Collection Verification ===")
	var cm: Node = get_root().get_node_or_null("AnimalCollectionManager")
	var econ: Node = get_root().get_node_or_null("EconomyManager")
	_assert(cm != null and econ != null, "Missing AnimalCollectionManager or EconomyManager.")
	if cm == null or econ == null:
		_finish()
		return

	cm.reset_to_defaults()
	econ.reset_to_new_game_defaults()

	_assert(cm.get_total_species_count() == 20, "Must track all 20 official species, got %d." % cm.get_total_species_count())
	_assert(cm.get_discovered_count() == 0, "Fresh collection must start at 0 discovered.")

	# Unvisited species cannot claim reward
	_assert(not cm.claim_discovery_reward("capybara"), "Undiscovered species allowed reward claim!")

	# First real visit unlocks & emits signal
	var discovered_list: Array[String] = []
	cm.animal_discovered.connect(func(sid: String, _n: String, _r: String) -> void: discovered_list.append(sid))
	_assert(cm.record_animal_visit("capybara"), "First capybara visit should return newly_discovered=true.")
	_assert(not cm.record_animal_visit("capybara"), "Second capybara visit should return newly_discovered=false.")
	_assert(discovered_list.size() == 1 and cm.get_discovered_count() == 1, "Discovery signal/count mismatch.")

	cm.record_animal_service_completed("capybara", "service_main_onsen")
	var rec: Dictionary = cm.get_species_record("capybara")
	_assert(int(rec.get("total_visits", 0)) == 2 and int(rec.get("completed_services", 0)) == 1, "Visit/service counters mismatch.")
	_assert(int(rec.get("first_visit_timestamp", 0)) > 0 and not str(rec.get("portrait_asset_id", "")).is_empty(), "Missing timestamp or portrait.")

	# One-time reward claim
	var coins_pre: int = econ.get_balance("coins")
	var gems_pre: int = econ.get_balance("gems")
	_assert(cm.claim_discovery_reward("capybara"), "claim_discovery_reward failed.")
	_assert(econ.get_balance("coins") > coins_pre and econ.get_balance("gems") > gems_pre, "Discovery reward not credited.")
	_assert(not cm.claim_discovery_reward("capybara"), "Duplicate discovery reward claim succeeded!")

	# Rarity gating at Resort Level 1: legendary/rare species must NOT spawn at level 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for _i: int in range(40):
		var sp_id: String = cm.pick_weighted_species(rng, 1)
		var sp: AnimalSpeciesData = cm.database.get_species(sp_id)
		_assert(sp != null and sp.rarity.to_lower() == "common", "Resort Level 1 spawned non-common species: %s (%s)." % [sp_id, sp.rarity if sp else "?"])

	# Save/load roundtrip
	var saved: Dictionary = {"state": {"collection": cm.export_save_data()}}
	cm.reset_to_defaults()
	cm.load_from_save(saved)
	_assert(cm.is_discovered("capybara") and bool(cm.get_species_record("capybara").get("reward_claimed", false)), "Collection save/load failed.")

	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL PHASE 3.7 ANIMAL COLLECTION CHECKS PASSED.")
		quit(0)
	else:
		printerr("ANIMAL COLLECTION FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
		quit(1)
