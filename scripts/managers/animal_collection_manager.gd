extends Node

## Manages the 20-Species Animal Collection & Rarity-Weighted Spawning (Phase 3.7).
## Uses existing res://data/animals.json (AnimalDatabase) — zero new animals or gacha mechanics.
## Unlocks species strictly when they actually arrive at the resort.

signal animal_discovered(species_id: String, display_name: String, rarity: String)
signal collection_reward_claimed(species_id: String, coins: int, gems: int)
signal collection_updated()

var database: AnimalDatabase = AnimalDatabase.new()
var balance: GameplayBalance = GameplayBalance.new()

## species_id -> {
##   "discovered": bool,
##   "first_visit_timestamp": int,
##   "total_visits": int,
##   "completed_services": int,
##   "favorite_services": Array[String],
##   "reward_claimed": bool
## }
var _records: Dictionary = {}


func _ready() -> void:
	balance.load_from_json()
	load_database()


func load_database() -> bool:
	var ok: bool = database.load_from_json()
	_ensure_records_for_all_species()
	return ok


func reset_to_defaults() -> void:
	_records.clear()
	_ensure_records_for_all_species()
	collection_updated.emit()


func _ensure_records_for_all_species() -> void:
	for sp: AnimalSpeciesData in database.get_all_species():
		if not _records.has(sp.id):
			_records[sp.id] = {
				"species_id": sp.id,
				"discovered": false,
				"first_visit_timestamp": 0,
				"total_visits": 0,
				"completed_services": 0,
				"favorite_services": Array(sp.resort_preferences),
				"reward_claimed": false,
			}


func get_total_species_count() -> int:
	return _records.size()


func get_discovered_count() -> int:
	var c: int = 0
	for rec: Dictionary in _records.values():
		if bool(rec.get("discovered", false)):
			c += 1
	return c


func is_discovered(species_id: String) -> bool:
	return bool((_records.get(species_id, {}) as Dictionary).get("discovered", false))


func get_species_record(species_id: String) -> Dictionary:
	if not _records.has(species_id):
		return {}
	var rec: Dictionary = (_records[species_id] as Dictionary).duplicate(true)
	var sp: AnimalSpeciesData = database.get_species(species_id)
	if sp != null:
		rec["display_name"] = sp.display_name
		rec["rarity"] = sp.rarity
		rec["description"] = sp.description
		rec["personality"] = sp.personality
		rec["portrait_asset_id"] = sp.get_asset_id("idle")
	return rec


func get_all_collection_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sp: AnimalSpeciesData in database.get_all_species():
		out.append(get_species_record(sp.id))
	return out


func record_animal_visit(species_id: String) -> bool:
	if species_id.is_empty() or not _records.has(species_id):
		return false
	var rec: Dictionary = _records[species_id] as Dictionary
	var newly_discovered: bool = not bool(rec.get("discovered", false))
	rec["total_visits"] = int(rec.get("total_visits", 0)) + 1

	if newly_discovered:
		rec["discovered"] = true
		rec["first_visit_timestamp"] = int(Time.get_unix_time_from_system())
		var sp: AnimalSpeciesData = database.get_species(species_id)
		var disp: String = sp.display_name if sp != null else species_id
		var rar: String = sp.rarity if sp != null else "common"
		animal_discovered.emit(species_id, disp, rar)

		var rp: Node = _get_autoload("ResortProgressionManager")
		if rp != null and rp.has_method("grant_event_exp"):
			rp.call("grant_event_exp", "animal_discovered", species_id)
		var qm: Node = _get_autoload("QuestManager")
		if qm != null and qm.has_method("notify_event"):
			qm.call("notify_event", "animal_discovered", {"species_id": species_id, "discovered_count": get_discovered_count()})

	var qm2: Node = _get_autoload("QuestManager")
	if qm2 != null and qm2.has_method("notify_event"):
		qm2.call("notify_event", "animal_visited", {"species_id": species_id})

	collection_updated.emit()
	return newly_discovered


func record_animal_service_completed(species_id: String, _service_id: String) -> void:
	if species_id.is_empty() or not _records.has(species_id):
		return
	var rec: Dictionary = _records[species_id] as Dictionary
	rec["completed_services"] = int(rec.get("completed_services", 0)) + 1
	collection_updated.emit()


func get_discovery_reward(species_id: String) -> Dictionary:
	var sp: AnimalSpeciesData = database.get_species(species_id)
	var rar: String = sp.rarity.to_lower() if sp != null else "common"
	match rar:
		"legendary":
			return {"coins": 220, "gems": 5}
		"epic":
			return {"coins": 160, "gems": 4}
		"rare":
			return {"coins": 120, "gems": 3}
		"uncommon":
			return {"coins": 75, "gems": 1}
		_:
			return {"coins": 40, "gems": 1}


func claim_discovery_reward(species_id: String) -> bool:
	if not _records.has(species_id):
		return false
	var rec: Dictionary = _records[species_id] as Dictionary
	if not bool(rec.get("discovered", false)) or bool(rec.get("reward_claimed", false)):
		return false

	var reward: Dictionary = get_discovery_reward(species_id)
	var coins: int = int(reward.get("coins", 0))
	var gems: int = int(reward.get("gems", 0))
	var econ: Node = _get_autoload("EconomyManager")
	if econ == null:
		return false

	rec["reward_claimed"] = true
	if coins > 0:
		econ.call("add_currency", "coins", coins, "discover_%s" % species_id, "collect_coins:%s" % species_id)
	if gems > 0:
		econ.call("add_currency", "gems", gems, "discover_%s" % species_id, "collect_gems:%s" % species_id)

	collection_reward_claimed.emit(species_id, coins, gems)
	collection_updated.emit()
	return true


func pick_weighted_species(rng: RandomNumberGenerator, resort_level: int = -1) -> String:
	## Selects an eligible species using rarity weights, resort_level gate, and active preference bonuses.
	var r_lvl: int = resort_level
	if r_lvl <= 0:
		var rp: Node = _get_autoload("ResortProgressionManager")
		r_lvl = int(rp.get("resort_level")) if (rp != null and "resort_level" in rp) else 1

	var gs: Dictionary = balance.config.get("guest_spawning", {}) as Dictionary
	var weights_cfg: Dictionary = gs.get("rarity_weights", {"common": 60.0, "uncommon": 25.0, "rare": 11.0, "legendary": 4.0}) as Dictionary
	var min_lvls: Dictionary = gs.get("rarity_min_resort_level", {"common": 1, "uncommon": 2, "rare": 5, "legendary": 10}) as Dictionary

	var eligible: Array[String] = []
	var weights: Array[float] = []
	var total_w: float = 0.0

	for sp: AnimalSpeciesData in database.get_all_species():
		var rar: String = sp.rarity.to_lower()
		var req_lvl: int = int(min_lvls.get(rar, 1))
		if r_lvl < req_lvl:
			continue
		var w: float = maxf(0.5, float(weights_cfg.get(rar, 10.0)))
		# Gentle bonus for undiscovered eligible species so collection feels rewarding
		if not is_discovered(sp.id):
			w *= 1.35
		eligible.append(sp.id)
		weights.append(w)
		total_w += w

	if eligible.is_empty():
		return "capybara"

	var roll: float = rng.randf() * total_w
	var accum: float = 0.0
	for i: int in range(eligible.size()):
		accum += weights[i]
		if roll <= accum:
			return eligible[i]
	return eligible[eligible.size() - 1]


func export_save_data() -> Dictionary:
	var out: Dictionary = {}
	for sid: String in _records.keys():
		var r: Dictionary = _records[sid] as Dictionary
		if bool(r.get("discovered", false)) or int(r.get("total_visits", 0)) > 0:
			out[sid] = {
				"discovered": bool(r.get("discovered", false)),
				"first_visit_timestamp": int(r.get("first_visit_timestamp", 0)),
				"total_visits": int(r.get("total_visits", 0)),
				"completed_services": int(r.get("completed_services", 0)),
				"reward_claimed": bool(r.get("reward_claimed", false)),
			}
	return out


func load_from_save(save_data: Dictionary) -> void:
	if _records.is_empty():
		load_database()
	reset_to_defaults()
	var state: Variant = save_data.get("state", {})
	var col: Variant = (state as Dictionary).get("collection", {}) if (state is Dictionary) else {}
	if col is Dictionary:
		for sid: Variant in (col as Dictionary).keys():
			var key: String = str(sid)
			if _records.has(key) and (col as Dictionary)[sid] is Dictionary:
				var src: Dictionary = (col as Dictionary)[sid] as Dictionary
				var dst: Dictionary = _records[key] as Dictionary
				dst["discovered"] = bool(src.get("discovered", false))
				dst["first_visit_timestamp"] = maxi(0, int(src.get("first_visit_timestamp", 0)))
				dst["total_visits"] = maxi(0, int(src.get("total_visits", 0)))
				dst["completed_services"] = maxi(0, int(src.get("completed_services", 0)))
				dst["reward_claimed"] = bool(src.get("reward_claimed", false))
	collection_updated.emit()


func _get_autoload(name_str: String) -> Node:
	if get_tree() == null:
		return null
	return get_tree().get_root().get_node_or_null(name_str)
