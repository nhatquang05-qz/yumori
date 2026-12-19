extends "res://tools/economy_simulation/run_attendance_sim_d553.gd"

## Same sessions, spending, attendance and medals in each pair. Only weekly
## eligibility and manual claims differ. Never save to a player's slot.
const DEST := "res://docs/balance/D5.5.5"
var enabled := false
var weeks: Dictionary
var received := 0
var used := 0
var stock := 0
var gems := 0
var medals := 0
var weekly_coins: BigNumber
var weekly_gems := 0
var weekly_tickets := 0


func _run_comparison(profiles: Dictionary, seeds: Array) -> void:
	var save := root.get_node("SaveManager")
	save.save_dir_path = "user://weekly_sim_%d" % Time.get_ticks_usec()
	save.save_file_path = save.save_dir_path + "/sim.json"
	save.temp_file_path = save.save_dir_path + "/sim.tmp"
	save.backup_file_path = save.save_dir_path + "/sim.bak"
	save.load_game()
	_qm.quest_completed.connect(func(category: String, _id: String) -> void:
		if category == "daily":
			_week().daily += 1
	)
	_qm.quest_reward_claimed.connect(func(category: String, _id: String, _coins: int, _gems: int) -> void:
		if category == "achievement":
			medals += 1
	)
	_shop.inventory_changed.connect(_inventory_changed)
	_econ.currency_changed.connect(func(currency: String, _balance: int, delta: int, _reason: String) -> void:
		if currency == "gems" and delta > 0:
			gems += delta
	)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DEST))
	var rows: Array[String] = ["profile,seed,weekly,daily,chests,weekly_coins,weekly_gems,weekly_tickets,coins_earned,coins_left,hearts_earned,hearts_left,gems_earned,gems_left,tickets_in,tickets_used,tickets_left,resort_level,mastery,stamps,medals"]
	var detail: Array[String] = ["profile,seed,weekly,monday_utc,daily,points,chests,claimed_ids"]
	for pid: String in ["B_REGULAR_FREE", "D_ACTIVE_ADS"]:
		for seed_value: int in seeds:
			for on: bool in [false, true]:
				enabled = on
				var result := _simulate(profiles[pid], seed_value, 30, true)
				var cp: Dictionary = result.checkpoints.Day30
				var daily := 0
				var chests := 0
				var prefix := "%s,%d,%d," % [pid, seed_value, int(on)]
				for key: String in weeks:
					var w: Dictionary = weeks[key]
					daily += w.daily
					chests += w.claims.size()
					detail.append(prefix + "%s,%d,%d,%d,%s" % [key, w.daily, w.points, w.claims.size(), "|".join(w.claims)])
				rows.append(prefix + "%d,%d,%.6f,%d,%d,%.6f,%.6f,%.6f,%.6f,%d,%d,%d,%d,%d,%d,%d,%d,%d" % [
					daily, chests, weekly_coins.to_float_clamped(), weekly_gems, weekly_tickets,
					_econ.get_total_earned_bn().to_float_clamped(), _econ.get_balance_bn("coins").to_float_clamped(),
					cp.hearts_earned, cp.hearts_surplus, gems, cp.gems_balance, received, used, stock,
					_rp.resort_level, cp.mastery_ranks, _att.get_total_stamps(), medals])
				print(rows.back())
	_gm.is_initialized = false
	_write_lines(DEST + "/runs.csv", rows)
	_write_lines(DEST + "/weeks.csv", detail)
	quit()


func _reset_prod(first: int) -> void:
	_gm.is_initialized = false
	super(first)
	_gm.is_initialized = true
	weeks = {}
	received = 0
	used = 0
	stock = 0
	gems = 0
	medals = 0
	weekly_coins = BigNumber.zero()
	weekly_gems = 0
	weekly_tickets = 0
	_qm.weekly = preload("res://scripts/systems/weekly_quests.gd").new()
	_qm.weekly.advance(first)
	if not enabled:
		_qm.weekly.config.tasks.clear()
		_qm.weekly.config.chests.clear()


func _inventory_changed() -> void:
	var total := 0
	for count: int in _shop.get_inventory_snapshot().values():
		total += count
	received += maxi(0, total - stock)
	used += maxi(0, stock - total)
	stock = total


func _week() -> Dictionary:
	var key: String = _qm.weekly.state.week_key
	if not weeks.has(key):
		weeks[key] = {"daily": 0, "points": 0, "claims": []}
	return weeks[key]


func _record_services(active: Array[String], count: int, rng: RandomNumberGenerator, coins: BigNumber) -> void:
	# Match the simulator's equal service mix, assigning the remainder by seed.
	_econ.stats.total_revenue_coins += coins.to_int_clamped()
	var n := active.size()
	if n == 0:
		return
	var offset := rng.randi_range(0, n - 1)
	for i: int in n:
		var amount := floori(float(count) / n) + int(i < count % n)
		if amount > 0:
			_qm.notify_event("service_completed", {"service_id": active[(i + offset) % n], "amount": amount})


func _after_spending(_day: int) -> void:
	var w := _week()
	w.points = _qm.weekly.score()
	if not _qm.weekly.has_reward():
		return
	var vm: Dictionary = _qm.get_weekly_view()
	for chest: Dictionary in vm.chests:
		if not chest.available:
			continue
		var quote: Dictionary = _qm.preview_weekly_chest(chest.id)
		var result: Dictionary = _qm.claim_weekly_chest(chest.id, vm.week_key, quote.quote_sig)
		if result.ok:
			w.claims.append(chest.id)
			for item: Dictionary in result.items:
				match item.kind:
					"coins_seconds": weekly_coins = weekly_coins.add(item.amount_bn)
					"gems": weekly_gems += int(item.amount)
					"ticket": weekly_tickets += int(item.quantity)
