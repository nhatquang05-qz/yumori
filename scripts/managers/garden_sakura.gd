extends RefCounted
## Session wallet. Build a detached copy alongside the exact quest and VIP exports.
signal changed

const CURRENCY := "sakura_petals"
const VIDEO := "gift_video_sakura"
const IDS := ["bench", "hydrangea", "bonsai", "bamboo", "stone_lantern", "maple", "chime",
	"tea_table", "parasol", "picnic", "zen", "tanuki", "pond", "waterfall", "torii", "sakura"]
var items := {}
var rewards := {}
var state := {}
var enabled := false
var recovering := false
# Failed milestones stay invisible until the next successful write.
var _pending_visits: Array[Dictionary] = []
var shop: Node
var gm: Node


func _init() -> void:
	var file := FileAccess.open("res://data/garden_sakura.json", FileAccess.READ)
	if not file:
		return
	var cfg = JSON.parse_string(file.get_as_text())
	if not cfg is Dictionary or cfg.get("version") != 1 or not cfg.get("currency") is Dictionary:
		return
	if cfg.currency.get("start") != 0 or cfg.currency.get("reset") != "UTC":
		return
	if cfg.currency.get("id") != CURRENCY or not cfg.get("items") is Dictionary or cfg.items.size() != IDS.size():
		return
	for id in IDS:
		var entry = cfg.items.get(id)
		if not entry is Dictionary or not _positive(entry.get("price")):
			return
		if entry.get("max_owned") != (2 if id == "chime" else 3) or entry.get("starter_quantity") != int(id in ["bench", "hydrangea"]):
			return
	var r = cfg.get("rewards")
	if not r is Dictionary or not r.get("daily_completion_by_order") is Array or r.daily_completion_by_order.size() != 3:
		return
	if not r.daily_completion_by_order.all(_positive):
		return
	for key in ["weekly_chests", "vip_by_min_served", "garden", "rewarded"]:
		if not r.get(key) is Dictionary:
			return
	if r.weekly_chests.size() != 3 or r.vip_by_min_served.size() != 3:
		return
	for id in ["cypress", "sakura", "sunrise"]:
		if not _positive(r.weekly_chests.get(id)):
			return
	for key in ["1", "3", "5"]:
		if not _positive(r.vip_by_min_served.get(key)):
			return
	var ad: Dictionary = r.rewarded
	if ad.get("id") != VIDEO or ad.get("placement_id") != "garden_sakura" or ad.get("cooldown_seconds") != 0:
		return
	if not _positive(ad.get("amount")) or not _positive(ad.get("daily_limit")):
		return
	var garden: Dictionary = r.garden
	for key in ["petals_each", "daily_cap", "visible_letters", "auto_collect_seconds"]:
		if not _positive(garden.get(key)):
			return
	if not garden.get("completed_visits") is Array or garden.completed_visits.size() * garden.petals_each != garden.daily_cap:
		return
	if garden.visible_letters > 3 or garden.completed_visits.front() != 1:
		return
	var last := 0
	for milestone in garden.completed_visits:
		if not _positive(milestone) or milestone <= last:
			return
		last = int(milestone)
	items = cfg.items
	rewards = r


func _positive(n: Variant) -> bool:
	return (n is int or n is float) and n > 0 and n == int(n)


func setup(owner: Node, saved: Variant) -> void:
	gm = owner
	_pending_visits.clear()
	shop = owner.get_node("/root/ShopManager")
	enabled = not items.is_empty()
	if not enabled or not saved is Dictionary or saved.get("version", 1) != 1:
		enabled = false
		return
	state = {"version": 1, "balance": 0, "starter_granted": false, "next_seq": 1,
		"day": today(), "daily_paid_count": 0, "visits": 0, "letters": [], "letter_seq": 1, "vip_paid": {}}
	state.merge(saved.duplicate(true), true)
	for key in ["balance", "next_seq", "daily_paid_count", "visits", "letter_seq"]:
		var n = state[key]
		if not (n is int or n is float) or n < 0 or n != int(n):
			enabled = false
			return
		state[key] = int(n)
	if not state.day is String or not state.vip_paid is Dictionary or not state.letters is Array:
		enabled = false
		return
	if state.daily_paid_count > 3 or not state.starter_granted is bool or state.next_seq < 1 or state.letter_seq < 1:
		enabled = false
		return
	var seen := {}
	for letter in state.letters:
		if not letter is Dictionary or not letter.has_all(["id", "day", "instance_id", "value", "created"]) or letter.value != rewards.garden.petals_each:
			enabled = false
			return
		if not letter.id is String or seen.has(letter.id) or not _positive(letter.created):
			enabled = false
			return
		seen[letter.id] = true
	recovering = not state.letters.is_empty()
	var video: Dictionary = rewards.rewarded.duplicate()
	video.merge({"requires_ad": true, "reward_type": CURRENCY, "reward_icon_id": "petal_bundle"})
	shop.register_sakura_video(video)


func today() -> String:
	return shop.get_utc_date_key(shop.get_effective_now_unix())


func can_stage(op: Dictionary, previous: Dictionary) -> bool:
	if op.is_empty():
		return true
	if not enabled:
		return false
	if op.has("video") and not shop.is_committing_sakura(op.video):
		return false
	if op.has("chest"):
		var week: Dictionary = gm.get_node("/root/QuestManager").weekly.state
		var old: Dictionary = previous.get("quests", {}).get("weekly", {})
		if not rewards.weekly_chests.has(op.chest) or not week.claimed.get(op.chest, false):
			return false
		if old.get("week_key") == week.week_key and old.get("claimed", {}).has(op.chest):
			return false
	if op.has("purchase"):
		if not items.has(op.purchase) or state.balance < items[op.purchase].price or op.get("sequence") != state.next_seq:
			return false
	return true


func _roll_day(next: Dictionary, day: String) -> void:
	if day > next.day:
		for letter in next.letters:
			next.balance += int(letter.value)
		next.letters = []
		next.day = day
		next.daily_paid_count = 0
		next.visits = 0


func project(data: Dictionary, op: Dictionary) -> Dictionary:
	var next := state.duplicate(true)
	var day := today()
	for event in _pending_visits:
		_roll_day(next, event.day)
		next.visits = event.count
		if rewards.garden.completed_visits.has(float(event.count)):
			next.letters.append({"id": "letter_%d" % next.letter_seq, "day": next.day,
				"instance_id": event.iid, "created": event.created, "value": int(rewards.garden.petals_each)})
			next.letter_seq += 1
	_roll_day(next, day)
	var kept := []
	for letter in next.letters:
		if recovering or op.get("collect_all", false) or letter.id in op.get("collect", []) or letter.instance_id == op.get("recall", ""):
			next.balance += int(letter.value)
		else:
			kept.append(letter)
	next.letters = kept
	var quests: Dictionary = data.quests
	if quests.day_key == next.day and day == next.day and quests.daily.size() == 3:
		var done := 0
		for quest in quests.daily:
			done += int(bool(quest.get("completed", false)))
		while next.daily_paid_count < done:
			next.balance += int(rewards.daily_completion_by_order[next.daily_paid_count])
			next.daily_paid_count += 1
	for guest in gm.vip.rules.guests:
		var served := int(data.vip.records.get(guest.id, {}).get("served", 0))
		for threshold in ["1", "3", "5"]:
			if served >= int(threshold) and int(next.vip_paid.get(guest.id, 0)) < int(threshold):
				next.balance += int(rewards.vip_by_min_served[threshold])
				next.vip_paid[guest.id] = int(threshold)
	if op.has("chest"):
		next.balance += int(rewards.weekly_chests[op.chest])
	if op.has("video"):
		next.balance += int(rewards.rewarded.amount)
	if op.has("starter"):
		next.starter_granted = true
	if op.has("purchase"):
		next.balance -= int(items[op.purchase].price)
		next.next_seq += 1
	return next


func committed(next: Dictionary) -> void:
	recovering = false
	_pending_visits.clear()
	if next != state:
		state = next.duplicate(true)
		changed.emit.call_deferred()


func visit(iid: String) -> void:
	if not enabled or today() < state.day:
		return
	var day := today()
	var count := int(state.visits) + 1 if day == state.day else 1
	if not _pending_visits.is_empty() and _pending_visits.back().day == day:
		count = int(_pending_visits.back().count) + 1
	var milestone: bool = rewards.garden.completed_visits.has(float(count))
	if milestone:
		_pending_visits.append({"iid": iid, "count": count, "day": day, "created": shop.get_effective_now_unix()})
		gm.save_current_state()
	elif _pending_visits.is_empty():
		state.visits = count
	elif _pending_visits.back().get("iid", "") == "":
		_pending_visits.back().count = count
	else:
		_pending_visits.append({"iid": "", "day": day, "count": count})


func leave_world() -> void:
	if not state.letters.is_empty() or not _pending_visits.is_empty():
		gm.save_current_state({"collect_all": true})


func collect(ids: Array = []) -> int:
	if not enabled or state.letters.is_empty():
		return 0
	var total := 0
	for letter in state.letters:
		if ids.is_empty() or letter.id in ids:
			total += int(letter.value)
	if total and gm.save_current_state({"collect": ids, "collect_all": ids.is_empty()}):
		return total
	return 0
