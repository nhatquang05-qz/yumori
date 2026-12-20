extends RefCounted

## GameManager owns the journal. Live identities never enter the save.
signal changed
signal live_cleared
signal thanked(message: String)

enum Bond { NEW, REGULAR, FRIEND, CLOSE }

var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vip_guests.json"))
var friendship: Dictionary = _load_friendship()
var album: Dictionary = _load_album()
var _setting_cover := false
var arrival_tier := Bond.NEW
# The existing save retry blocks further arrivals, so only one increment can be pending.
var _unsaved_guest := ""
var state: Dictionary
var active_id := ""
var guest_id := ""
var _visit := ""
var _service := ""
var served_this_visit := false
var greeted := false
var service_status := ""
var _claiming := false
var _retry := 0.0
var _thanks := ""
var _rng := RandomNumberGenerator.new()
var _root: Window
var _paused := false
var _focused := true


func _load_friendship() -> Dictionary:
	const PATH := "res://data/vip_friendship.json"
	if not FileAccess.file_exists(PATH):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(PATH)) != OK or not json.data is Dictionary:
		return {}
	var config: Dictionary = json.data
	if not config.get("tiers") is Array or config.tiers.size() != Bond.size() or not config.get("guests") is Dictionary:
		return {}
	var previous := -1
	for tier in config.tiers:
		if not tier is Dictionary or not tier.get("label") is String or tier.label.is_empty():
			return {}
		if typeof(tier.get("min_served")) not in [TYPE_FLOAT, TYPE_INT]:
			return {}
		var minimum := int(tier.min_served)
		if minimum != tier.min_served or minimum <= previous or (previous == -1 and minimum != 0):
			return {}
		previous = minimum
	# Keep incomplete entries out of the journal without affecting the other guests.
	for id in config.guests.keys():
		var entry = config.guests[id]
		for field in ["note", "title", "letter", "postcard", "ps", "greeting"]:
			if not entry is Dictionary or not entry.get(field) is String or entry[field].is_empty():
				config.guests.erase(id)
				break
	return config


func _load_album() -> Dictionary:
	const PATH := "res://data/vip_album.json"
	if not FileAccess.file_exists(PATH):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(PATH)) != OK or not json.data is Dictionary:
		return {}
	var catalog: Dictionary = json.data
	if not catalog.get("required_guest_ids") is Array or not catalog.get("bonus") is Dictionary:
		return {}
	var ids: Array = catalog.required_guest_ids
	if ids.size() != 6 or ids.size() != rules.guests.size():
		return {}
	for entry: Dictionary in rules.guests:
		if ids.count(entry.id) != 1:
			return {}
	var bonus: Dictionary = catalog.bonus
	if bonus.get("id") != "festival" or bonus.get("postcard") != "res://assets/vip/postcards/festival.png":
		return {}
	for key in ["title", "letter", "signature"]:
		if not bonus.get(key) is String or bonus[key].is_empty():
			return {}
	return catalog


func personal_postcard(id: String) -> String:
	if friendship.is_empty() or not friendship.guests.has(id) or not state.records.has(id) \
			or not state.records[id].met or entry_for(id).is_empty():
		return ""
	if tier_for(journal_served(id)) < Bond.FRIEND:
		return ""
	return friendship.guests[id].postcard


func postcard_path(id: String) -> String:
	if not album.is_empty() and id == album.bonus.id:
		for required: String in album.required_guest_ids:
			if personal_postcard(required).is_empty():
				return ""
		return album.bonus.postcard
	return personal_postcard(id)


func set_featured_postcard(id: String) -> String:
	var previous: String = state.featured_postcard_id
	if previous == id:
		return ""
	if _setting_cover or _claiming or _retry > 0 or not _unsaved_guest.is_empty():
		return "Đang lưu tiến độ. Thử lại nhé."
	if not id.is_empty():
		var path := postcard_path(id)
		if path.is_empty() or not ResourceLoader.exists(path, "Texture2D") or not load(path) is Texture2D:
			return "Bưu thiếp này chưa sẵn sàng."
	_setting_cover = true
	state.featured_postcard_id = id
	var ok: bool = _root.get_node("GameManager").save_current_state()
	if not ok:
		state.featured_postcard_id = previous
	else:
		changed.emit()
	_setting_cover = false
	return "" if ok else "Chưa lưu được ảnh bìa. Thử lại nhé."


func journal_served(id: String) -> int:
	return maxi(0, int(state.records[id].served) - int(id == _unsaved_guest))


func tier_for(count: int) -> int:
	var level := Bond.NEW
	if not friendship.is_empty():
		for i in friendship.tiers.size():
			if count >= friendship.tiers[i].min_served:
				level = i
	return level


func setup(root: Window) -> void:
	_root = root
	var events := root.get_node("EventBus")
	events.app_paused.connect(func(value: bool) -> void: _paused = value)
	events.app_focus_changed.connect(func(value: bool) -> void: _focused = value)
	load_state({})


func load_state(saved: Dictionary) -> void:
	state = {"version": int(rules.version), "day": "", "today": 0, "pity": 0,
		"cooldown": 0.0, "records": {}, "pending": {}, "serial": 0, "featured_postcard_id": ""}
	state.merge(saved.duplicate(true), true)
	for entry: Dictionary in rules.guests:
		if not state.records.has(entry.id):
			state.records[entry.id] = {"met": false, "served": 0, "first_created": false}
	_clear_live()
	_retry = 0
	_thanks = ""
	_unsaved_guest = ""
	var cover = state.featured_postcard_id
	if not cover is String or postcard_path(cover).is_empty():
		state.featured_postcard_id = ""


func export_state() -> Dictionary:
	var saved := state.duplicate(true)
	# A reload ends any live visit. Never recreate its transient guest or seats.
	if not guest_id.is_empty():
		saved.cooldown = rules.cooldown_active_seconds
	return saved


func advance_day(day: String) -> void:
	if day > str(state.day):
		state.day = day
		state.today = 0


func tick(seconds: float) -> void:
	if _paused or not _focused:
		return
	if state.cooldown > 0:
		state.cooldown = maxf(0.0, state.cooldown - seconds)
	if _retry > 0:
		_retry -= seconds
		if _retry <= 0:
			_persist()


func _persist() -> void:
	if not _root.get_node("GameManager").save_current_state():
		_retry = 5.0


func saved() -> void:
	_retry = 0
	if not _thanks.is_empty():
		var message := _thanks
		var id := _unsaved_guest
		_unsaved_guest = ""
		if not friendship.is_empty() and friendship.guests.has(id):
			var count := journal_served(id)
			var level := tier_for(count)
			if level > tier_for(count - 1):
				message += "\n" + friendship.tiers[level].label + " · Xem Kỷ niệm trong Sổ khách"
		_thanks = ""
		thanked.emit(message)
		changed.emit()


func _matches(family: String, bid: String, registry: FacilityRegistry3D) -> bool:
	if not registry.is_facility_operational(bid):
		return false
	var actual := registry.get_facility(bid)
	var buildings := _root.get_node("BuildingManager")
	var base := buildings.get_building("main_onsen" if family == "hot_spring" else family) as BuildingData
	var branch := buildings.get_building("main_onsen" if bid == "hot_spring" else bid) as BuildingData
	return base != null and branch != null and branch.is_unlocked_and_active() \
		and base.facility_type == actual.facility_type and branch.facility_type == base.facility_type \
		and not actual.service_slots.is_empty() and not branch.service_point_id.is_empty() \
		and branch.base_revenue > 0


func consider(gid: String, species: String, registry: FacilityRegistry3D) -> Dictionary:
	var gm := _root.get_node("GameManager")
	if not gm.is_initialized or _paused or not _focused or _root.get_tree().paused \
			or not guest_id.is_empty() or rules.max_active < 1 or state.cooldown > 0 or _retry > 0 \
			or _root.get_node("ResortProgressionManager").resort_level < rules.min_resort_level \
			or _root.get_node("TutorialManager").is_active():
		return {}
	advance_day(Time.get_date_string_from_system(true))
	if state.today >= rules.daily_max_success_utc:
		return {}
	for entry: Dictionary in rules.guests:
		if entry.species_id != species:
			continue
		for bid: String in registry.get_guest_itinerary(gid):
			if not _matches(entry.building_family, bid, registry):
				continue
			state.pity += 1
			if state.pity < rules.pity_eligible_arrivals and _rng.randf() >= rules.roll_per_eligible_arrival:
				return {}
			state.pity = 0
			guest_id = gid
			active_id = entry.id
			arrival_tier = tier_for(journal_served(active_id))
			state.records[active_id].met = true
			_persist()
			changed.emit()
			return entry
	return {}


func entry_for(id: String) -> Dictionary:
	for entry: Dictionary in rules.guests:
		if entry.id == id:
			return entry
	return {}


func bind_payment(gid: String, bid: String, sid: String, vid: String, registry: FacilityRegistry3D) -> void:
	if gid != guest_id or active_id.is_empty() or served_this_visit:
		return
	unbind_payment()
	if not _matches(entry_for(active_id).building_family, bid, registry):
		return
	_visit = vid
	_service = sid
	_root.get_node("EconomyManager").service_revenue_earned.connect(paid)


func unbind_payment() -> void:
	if not _visit.is_empty():
		_root.get_node("EconomyManager").service_revenue_earned.disconnect(paid)
	_visit = ""
	_service = ""


func paid(sid: String, amount: int, vid: String, _position: Vector3) -> void:
	if served_this_visit or amount <= 0 or vid.is_empty() or vid != _visit or sid != _service:
		return
	unbind_payment()
	served_this_visit = true
	advance_day(Time.get_date_string_from_system(true))
	var entry := entry_for(active_id)
	var base: BigNumber = _root.get_node("EconomyManager").get_income_per_second_bn()
	_unsaved_guest = active_id
	_create_gift(entry, base)
	_thanks = entry.name + " · " + entry.thanks
	_persist()


func _create_gift(entry: Dictionary, income: BigNumber) -> void:
	var record: Dictionary = state.records[entry.id]
	state.serial += 1
	state.today += 1
	record.served += 1
	var gift := {"vip": entry.id, "gems": 0, "coins": {}, "tickets": []}
	if not record.first_created:
		gift.gems = int(rules.first_success_bonus_gems)
		record.first_created = true
	for key: String in entry.reward:
		if key == "coins_seconds":
			gift.coins = income.mul_float(entry.reward[key]).to_dict()
		else:
			gift.tickets.append({"ticket_id": key, "quantity": int(entry.reward[key])})
	state.pending["vip:%d" % int(state.serial)] = gift


func greet(gid: String) -> void:
	if gid.is_empty() or gid != guest_id or greeted:
		return
	greeted = true
	changed.emit()


func _clear_live() -> void:
	arrival_tier = Bond.NEW
	greeted = false
	service_status = ""
	if not guest_id.is_empty():
		live_cleared.emit()
	guest_id = ""
	active_id = ""
	served_this_visit = false
	unbind_payment()


func leave(gid: String) -> void:
	if gid.is_empty() or gid != guest_id:
		return
	_clear_live()
	state.cooldown = rules.cooldown_active_seconds
	_persist()
	changed.emit()


func claim(id: String) -> String:
	var gm := _root.get_node("GameManager")
	if _setting_cover or _claiming or not gm.is_initialized or not state.pending.has(id):
		return "Quà đã nhận hoặc đang xử lý."
	if _retry > 0:
		return "Đang thử lưu lại tiến độ."
	_claiming = true
	var econ := _root.get_node("EconomyManager")
	var shop := _root.get_node("ShopManager")
	var wallet: Dictionary = econ.capture_transaction_snapshot()
	var inventory: Dictionary = shop.capture_transaction_snapshot()
	var before := state.duplicate(true)
	var gift: Dictionary = state.pending[id]
	var tickets: Array[Dictionary] = []
	tickets.assign(gift.tickets)
	var amounts := {}
	if not gift.coins.is_empty():
		amounts.coins = BigNumber.from_dict(gift.coins)
	if gift.gems > 0:
		amounts.gems = BigNumber.from_int(int(gift.gems))
	var error := ""
	if not tickets.is_empty():
		var batch: Dictionary = shop.grant_ticket_batch_no_save(tickets, "vip", id)
		if not batch.ok:
			error = batch.reason
	for currency: String in amounts:
		if error.is_empty() and not econ.add_currency_bn_silent(currency, amounts[currency], "vip", id + ":" + currency):
			error = "Không thể cộng quà. Hãy thử lại."
	if error.is_empty():
		state.pending.erase(id)
		if not gm.save_current_state():
			error = "Không thể lưu. Quà vẫn còn trong Sổ khách."
	if not error.is_empty():
		state = before
		shop.restore_transaction_snapshot(inventory)
		econ.restore_transaction_snapshot(wallet)
	else:
		econ.mark_clean_after_save()
		for currency: String in amounts:
			econ.emit_currency_committed(currency, amounts[currency], "vip")
		shop.emit_batch_committed(not tickets.is_empty())
		changed.emit()
	_claiming = false
	return error

