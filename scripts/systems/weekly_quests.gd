extends RefCounted

## Weekly counters belong to QuestManager. No lifetime statistics or reward claims
## are replayed into a new week.
const DAY := 86400
const WEEK := 7 * DAY
const CONFIG := "res://data/weekly_quests.json"

var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
var state: Dictionary = {}
var ends_at := 0


func load_state(saved: Variant, now: int) -> void:
	state = {}
	ends_at = 0
	if saved is Dictionary:
		var key := str(saved.get("week_key", ""))
		if key.is_valid_filename() and key.length() == 10 and key.split("-").size() == 3:
			var start := Time.get_unix_time_from_datetime_string(key + "T00:00:00")
			if monday(start) == start and Time.get_date_string_from_unix_time(start) == key:
				_reset(start)
				for field: String in ["progress", "completed", "claimed", "seen"]:
					if saved.get(field) is Dictionary:
						state[field] = saved[field].duplicate(true)
				for task: Dictionary in config.tasks:
					if state.progress.has(task.id):
						state.progress[task.id] = clampi(int(state.progress[task.id]), 0, int(task.target))
	advance(now)


static func monday(now: int) -> int:
	# Unix epoch was a Thursday.
	return now - posmod(now + 3 * DAY, WEEK)


func _reset(start: int) -> void:
	ends_at = start + WEEK
	state = {"week_key": Time.get_date_string_from_unix_time(start),
		"progress": {}, "completed": {}, "claimed": {}, "seen": {}}


func advance(now: int) -> bool:
	if now < ends_at:
		return false
	_reset(monday(now))
	return true


func record(event: String, amount: int, unique_key: String = "") -> bool:
	if amount <= 0 or (not unique_key.is_empty() and state.seen.has(unique_key)):
		return false
	var changed := false
	for task: Dictionary in config.tasks:
		if task.event != event or state.completed.has(task.id):
			continue
		var progress := mini(int(task.target), int(state.progress.get(task.id, 0)) + amount)
		state.progress[task.id] = progress
		if progress == int(task.target):
			state.completed[task.id] = true
		changed = true
	if changed and not unique_key.is_empty():
		state.seen[unique_key] = true
	return changed


func score() -> int:
	var total := 0
	for task: Dictionary in config.tasks:
		if state.completed.has(task.id):
			total += int(task.points)
	return total


func available(chest: Dictionary, points: int) -> bool:
	return points >= int(chest.threshold) and not state.claimed.has(chest.id)


func has_reward() -> bool:
	var points := score()
	for chest: Dictionary in config.chests:
		if available(chest, points):
			return true
	return false


func view() -> Dictionary:
	var vm := config.duplicate(true)
	vm.week_key = state.week_key
	vm.ends_at = ends_at
	vm.points = score()
	vm.limit = 0
	for task: Dictionary in vm.tasks:
		task.progress = int(state.progress.get(task.id, 0))
		task.completed = state.completed.has(task.id)
	for chest: Dictionary in vm.chests:
		chest.claimed = state.claimed.has(chest.id)
		chest.available = available(chest, vm.points)
		vm.limit = maxi(vm.limit, int(chest.threshold))
	return vm
