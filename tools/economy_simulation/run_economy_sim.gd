extends SceneTree

## Yumori D5.4.6 — Full-Game Headless Economy Simulator (1, 7, 30 Days)
## Runs directly against Yumori's real runtime autoload managers and res://data/*.json configs.
## Zero world rendering, zero writes to user:// saves, deterministic seeded RNG.

const PROFILES_PATH: String = "res://tools/economy_simulation/profiles.json"
const OUT_DIR: String = "res://docs/balance/D5.4.6"
const SPECIES_LIST: PackedStringArray = [
	"capybara", "rabbit", "cat", "bear", "shiba", "otter", "tanuki",
	"hamster", "duck", "squirrel", "hedgehog", "fox", "red_panda",
	"panda", "koala", "deer", "penguin", "arctic_fox", "polar_bear", "lop_rabbit",
]

var _econ: Node
var _bm: Node
var _sm_staff: Node
var _rp: Node
var _off: Node
var _col: Node
var _qm: Node
var _shop: Node
var _buff: Node
var _ads: Node
var _tut: Node
var _gm: Node
var _mock_prov: MockRewardedAdProvider

var _cfg: Dictionary = {}
var _base_start_unix: int = 1797552000


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_econ = root.get_node_or_null("EconomyManager")
	_bm = root.get_node_or_null("BuildingManager")
	_sm_staff = root.get_node_or_null("StaffManager")
	_rp = root.get_node_or_null("ResortProgressionManager")
	_off = root.get_node_or_null("OfflineProgressManager")
	_col = root.get_node_or_null("AnimalCollectionManager")
	_qm = root.get_node_or_null("QuestManager")
	_shop = root.get_node_or_null("ShopManager")
	_buff = root.get_node_or_null("BuffManager")
	_ads = root.get_node_or_null("RewardedAdsManager")
	_tut = root.get_node_or_null("TutorialManager")
	_gm = root.get_node_or_null("GameManager")

	if _gm != null:
		_gm.set("is_initialized", false) # NEVER touch user:// real save!
	var am: Node = root.get_node_or_null("AudioManager")
	if am != null:
		am.set("_tearing_down", true)
		am.set("_is_background_paused", true)

	_cfg = _load_json(PROFILES_PATH)
	_base_start_unix = int(_cfg.get("base_start_unix_utc", 1797552000))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	var seeds: Array = _cfg.get("seeds", [101, 202, 303, 404, 505]) as Array
	var profiles: Array = _cfg.get("profiles", []) as Array

	var sim_rows: Array[String] = [
		"profile_id,strategy,checkpoint,seeds_n,total_coins_med,total_coins_min,total_coins_max,coins_spent_med,balance_med,base_ips_med,eff_ips_med,hearts_earned_med,hearts_spent_med,gems_earned_med,gems_spent_med,gems_rem_med,resort_lvl_med,buildings_med,total_b_lvls_med,total_staff_lvls_med,zones_med,guests_served_med,ads_watched_med,tickets_used_med,buff_uptime_pct_med"
	]
	var milestone_rows: Array[String] = [
		"profile_id,milestone_type,milestone_id,unlocked_seeds,median_day,median_active_min"
	]
	var breakdown_rows: Array[String] = [
		"profile_id,day,total_coins,online_idle_pct,guest_services_pct,buff_bonus_pct,offline_pct,quests_pct,collection_pct,free_gifts_pct,ads_direct_pct,tickets_ads_pct,tickets_bought_pct,tickets_chest_pct"
	]

	var summary_out: Dictionary = {
		"profiles": {},
		"gem_strategies": {},
		"balance_options": {},
	}

	# 1. Run 6 main profiles x 5 seeds (30 days each)
	for raw_p: Variant in profiles:
		var prof: Dictionary = raw_p as Dictionary
		var pid: String = str(prof.get("id", ""))
		var runs: Array[Dictionary] = []
		for raw_s: Variant in seeds:
			runs.append(_simulate_30_days(prof, int(raw_s), str(prof.get("gem_strategy", "hybrid")), {}))
		_append_aggregated_profile(pid, str(prof.get("gem_strategy", "hybrid")), runs, sim_rows, milestone_rows, breakdown_rows, summary_out["profiles"])
		printerr("[SIM] Completed %s (%d seeds) in %dms" % [pid, runs.size(), Time.get_ticks_msec()])

	# 2. Gem spending strategy comparison on D_ACTIVE_ADS (5 seeds each)
	var prof_d: Dictionary = {}
	for raw_p2: Variant in profiles:
		if str((raw_p2 as Dictionary).get("id", "")) == "D_ACTIVE_ADS":
			prof_d = raw_p2 as Dictionary
			break
	for strat: String in ["hoard", "tickets_only", "buffs_only", "hybrid", "hoard_tickets_burst"]:
		var s_runs: Array[Dictionary] = []
		for raw_s2: Variant in seeds:
			s_runs.append(_simulate_30_days(prof_d, int(raw_s2), strat, {}))
		_append_aggregated_profile("STRAT_" + strat.to_upper(), strat, s_runs, sim_rows, [], [], summary_out["gem_strategies"])
		print("[SIM] Completed gem strategy %s" % strat)

	# 3. Balance Recommendation Previews (Option B & Option C temporary in-memory overrides on B_REGULAR_FREE and D_ACTIVE_ADS, 3 seeds)
	var opt_b_ov: Dictionary = {
		"gold_ad_duration": 1200,      # 30m -> 20m
		"buff_tea_gems": 5,            # 3 -> 5 gems
		"buff_sakura_gems": 6,         # 4 -> 6 gems
		"buff_festival_gems": 8,       # 5 -> 8 gems
		"starter_chest_gems": 10,      # 15 -> 10 gems
	}
	var opt_c_ov: Dictionary = {
		"gold_ad_duration": 900,       # 30m -> 15m
		"gold_ad_daily_limit": 5,      # 8 -> 5/day
		"buff_tea_gems": 8,            # 3 -> 8 gems
		"buff_sakura_gems": 10,        # 4 -> 10 gems
		"buff_festival_gems": 12,      # 5 -> 12 gems
		"starter_chest_gems": 10,
		"starter_chest_drop_1h_ticket": true,
	}
	for opt_pair: Array in [["OPTION_B_LIGHT", opt_b_ov], ["OPTION_C_LONGTERM", opt_c_ov]]:
		var opt_name: String = str(opt_pair[0])
		var ov: Dictionary = opt_pair[1] as Dictionary
		summary_out["balance_options"][opt_name] = {}
		for target_pid: String in ["B_REGULAR_FREE", "D_ACTIVE_ADS"]:
			var tp: Dictionary = {}
			for rp_item: Variant in profiles:
				if str((rp_item as Dictionary).get("id", "")) == target_pid:
					tp = rp_item as Dictionary
					break
			var o_runs: Array[Dictionary] = []
			for s_idx: int in range(3):
				o_runs.append(_simulate_30_days(tp, int(seeds[s_idx]), str(tp.get("gem_strategy", "hybrid")), ov))
			_append_aggregated_profile(opt_name + "_" + target_pid, "hybrid", o_runs, [], [], [], summary_out["balance_options"][opt_name])
		print("[SIM] Completed %s preview" % opt_name)

	_write_lines(OUT_DIR + "/simulation_results.csv", sim_rows)
	_write_lines(OUT_DIR + "/progression_milestones.csv", milestone_rows)
	_write_lines(OUT_DIR + "/income_breakdown.csv", breakdown_rows)
	_write_text("C:/Users/duong/.gemini/antigravity/brain/5a369917-f0f8-4191-b25c-3bc9a2f94182/scratch/d546_sim_summary.json", JSON.stringify(summary_out, "\t"))
	print("[SIM] ALL DONE. Wrote CSVs to %s" % OUT_DIR)
	quit(0)


func _reset_all_managers(seed_val: int, start_unix: int, ov: Dictionary) -> void:
	_econ.call("apply_balance_version", "D3-v1")
	_bm.call("apply_balance_version", "D3-v1")
	_rp.call("apply_balance_version", "D3-v1")
	_sm_staff.call("apply_balance_version", "D3-v1")
	_off.call("apply_balance_version", "D3-v1")

	_econ.call("reset_to_new_game_defaults")
	_econ.set("idle_production_enabled", false)
	_econ.set("autosave_interval_sec", 999999.0)
	_econ.set_process(false)
	_bm.set_process(false)
	_buff.set_process(false)
	_shop.set_process(false)
	_bm.set("_tx_seq", 0)
	_rp.call("reset_to_defaults")
	_sm_staff.call("reset_to_defaults")
	_col.call("reset_to_defaults")
	_qm.call("reset_to_defaults", Time.get_date_string_from_unix_time(start_unix))
	_off.set("last_active_unix", start_unix)
	_off.set("last_save_unix", start_unix)
	_off.set("pending_summary", {})
	_off.set("_claimed_session_ids", {})
	_off.set("_claimed_order", [])
	_tut.call("reset_tutorial")
	_buff.call("load_offers_config")
	_buff.call("reset_buffs")
	_ads.call("configure_release_simulation_for_test", false)
	_mock_prov = _ads.call("get_provider") as MockRewardedAdProvider
	_shop.call("load_catalog")
	_shop.call("load_rewards_config")
	_shop.call("load_offers_config")
	_shop.set("clock_override_unix", start_unix)
	_shop.call("load_from_save", {"state": {}})
	_shop.call("reset_heart_samples")

	# Apply temporary in-memory balance overrides ONLY when simulating Option B / C
	if not ov.is_empty():
		if ov.has("gold_ad_duration") and _shop._reward_defs_by_id.has("gift_video_gold"):
			_shop._reward_defs_by_id["gift_video_gold"]["duration_seconds"] = int(ov["gold_ad_duration"])
		if ov.has("gold_ad_daily_limit") and _shop._reward_defs_by_id.has("gift_video_gold"):
			_shop._reward_defs_by_id["gift_video_gold"]["daily_limit"] = int(ov["gold_ad_daily_limit"])
		for k_pair: Array in [["buff_tea_gems", "buff_tea"], ["buff_sakura_gems", "buff_sakura"], ["buff_festival_gems", "buff_festival"]]:
			if ov.has(k_pair[0]) and _shop._offer_defs_by_id.has(k_pair[1]):
				_shop._offer_defs_by_id[k_pair[1]]["price_gems"] = int(ov[k_pair[0]])
		if ov.has("starter_chest_gems") and _shop._offer_defs_by_id.has("chest_starter"):
			_shop._offer_defs_by_id["chest_starter"]["rewards"]["gems"] = int(ov["starter_chest_gems"])
		if bool(ov.get("starter_chest_drop_1h_ticket", false)) and _shop._offer_defs_by_id.has("chest_starter"):
			var tks: Array = _shop._offer_defs_by_id["chest_starter"]["rewards"]["tickets"] as Array
			var filtered: Array = []
			for item: Variant in tks:
				if str((item as Dictionary).get("ticket_id", "")) != "ticket_gold_1h":
					filtered.append(item)
			_shop._offer_defs_by_id["chest_starter"]["rewards"]["tickets"] = filtered


func _simulate_30_days(prof: Dictionary, seed_val: int, gem_strategy: String, ov: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	_reset_all_managers(seed_val, _base_start_unix, ov)

	var use_shop: bool = bool(prof.get("use_shop", true))
	var claim_chest: bool = bool(prof.get("claim_starter_chest", true))
	var claim_free: bool = bool(prof.get("claim_free_gifts", true))
	var ads_quota: Dictionary = prof.get("ads_per_day", {}) as Dictionary
	var sess_hours: Array = prof.get("session_hours_utc", [8, 14, 20]) as Array
	var sess_min: int = int(prof.get("session_minutes", 10))
	var th_cfg: Dictionary = _cfg.get("runtime_throughput_calibration", {}) as Dictionary
	var ref_fac: float = float(th_cfg.get("reference_active_facilities", 7.0))
	var ref_spm: float = float(th_cfg.get("reference_services_per_min", 21.5))
	var max_spm: float = float(th_cfg.get("max_services_per_min", 38.0))

	# Attribution & metrics state (strictly non-overlapping!)
	var src_coins: Dictionary = {
		"online_idle": BigNumber.zero(),
		"guest_services": BigNumber.zero(),
		"buff_bonus": BigNumber.zero(),
		"offline": BigNumber.zero(),
		"quests": BigNumber.zero(),
		"collection": BigNumber.zero(),
		"free_gifts": BigNumber.zero(),
		"ads_direct": BigNumber.zero(),
		"tickets_ads": BigNumber.zero(),
		"tickets_bought": BigNumber.zero(),
		"tickets_chest": BigNumber.zero(),
	}
	# FIFO ticket origin ledger per ticket_id so ticket usage attributes accurately to ads/bought/chest with ZERO double-counting!
	var ticket_origins: Dictionary = {} # ticket_id -> Array[String]
	var coins_spent: BigNumber = BigNumber.zero()
	var hearts_earned: BigNumber = BigNumber.zero()
	var hearts_spent: BigNumber = BigNumber.zero()
	var gems_earned: int = int(_econ.call("get_balance", "gems"))
	var gems_spent: int = 0
	var ads_watched: int = 0
	var tickets_used: int = 0
	var buff_active_sec_total: float = 0.0
	var active_sec_total: float = 0.0
	var visit_seq: int = 0

	var milestones: Dictionary = {} # "b:<id>" or "z:<id>" -> { day, active_min }
	var checkpoints: Dictionary = {} # label -> Dictionary snapshot
	var breakdowns: Dictionary = {} # day -> Dictionary
	var active_cp_targets: Array[int] = [5, 15, 30, 60]
	var next_active_cp_idx: int = 0
	var last_session_end_unix: int = _base_start_unix

	# Record default unlocked buildings/zones at day 0
	for bd0: BuildingData in _bm.call("get_all_buildings"):
		if bd0.is_unlocked_and_active():
			milestones["b:" + bd0.building_id] = {"day": 0, "active_min": 0.0}
	for z0: Dictionary in _rp.call("get_all_zones"):
		if bool(z0.get("unlocked", false)):
			milestones["z:" + str(z0.get("zone_id", ""))] = {"day": 0, "active_min": 0.0}

	for day: int in range(1, 31):
		var day_start_unix: int = _base_start_unix + (day - 1) * 86400
		var day_key: String = Time.get_date_string_from_unix_time(day_start_unix)
		_qm.set("current_day_key", "")
		_qm.call("ensure_daily_quests", day_key)
		# Keep wall-clock day key during notify_event() so QuestManager doesn't wipe simulated dailies mid-day
		_qm.set("current_day_key", str(_qm.call("get_today_day_key")))
		var day_ads_used: Dictionary = {"gold": 0, "hearts": 0, "gems": 0, "ticket": 0}

		for s_idx: int in range(sess_hours.size()):
			var sess_start_unix: int = day_start_unix + int(sess_hours[s_idx]) * 3600
			_shop.set("clock_override_unix", sess_start_unix)

			# 1. Evaluate & claim Offline Progress on session entry
			if sess_start_unix > last_session_end_unix + 60:
				_off.set("last_active_unix", last_session_end_unix)
				_off.set("pending_summary", {})
				var off_sum: Dictionary = _off.call("evaluate_offline_progress", sess_start_unix) as Dictionary
				if bool(off_sum.get("eligible", false)):
					var off_bn: BigNumber = BigNumber.from_dict(off_sum.get("estimated_coins_bn", {}) as Dictionary)
					if _off.call("claim_offline_rewards", false):
						src_coins["offline"] = (src_coins["offline"] as BigNumber).add(off_bn)

			# Simulate session in 1-min slices on Day 1 (for exact 5m/15m/30m/60m checkpoints) and 5-min slices on Days 2-30 (all cooldowns/buffs/sessions are multiples of 5m)
			var step_min: int = 1 if day == 1 else 5
			var step_sec: float = float(step_min * 60)
			var minute_i: int = 0
			while minute_i < sess_min:
				var cur_unix: int = sess_start_unix + minute_i * 60
				_shop.set("clock_override_unix", cur_unix)

				# Complete tutorial cleanly at minute 2 of Day 1
				if not bool(_tut.call("is_completed")) and active_sec_total >= 120.0:
					_tut.call("skip_tutorial")

				# A. Starter Chest (once tutorial completed)
				if use_shop and claim_chest and bool(_shop.call("has_claimable_starter_chest")):
					var ch_res: Dictionary = _shop.call("claim_starter_chest") as Dictionary
					if bool(ch_res.get("ok", false)):
						gems_earned += 15
						_push_ticket_origin(ticket_origins, "ticket_gold_15m", 2, "chest")
						_push_ticket_origin(ticket_origins, "ticket_gold_1h", 1, "chest")
						_push_ticket_origin(ticket_origins, "ticket_heart_15m", 1, "chest")

				# B. Free Gift (if off cooldown & daily remaining)
				if use_shop and claim_free and bool(_shop.call("has_claimable_free_gift")):
					var fg_pre: BigNumber = _econ.call("get_balance_bn", "coins") as BigNumber
					var fg_res: Dictionary = _shop.call("claim_free_gift", "gift_daily_free") as Dictionary
					if bool(fg_res.get("ok", false)):
						var fg_gain: BigNumber = (_econ.call("get_balance_bn", "coins") as BigNumber).sub_clamped_zero(fg_pre)
						src_coins["free_gifts"] = (src_coins["free_gifts"] as BigNumber).add(fg_gain)

				# C. Rewarded Ads (respecting profile daily quota, cooldowns, and ShopManager daily limits)
				if use_shop:
					for ad_spec: Array in [
						["gold", "gift_video_gold"],
						["hearts", "gift_video_hearts"],
						["gems", "gift_video_gems"],
						["ticket", "gift_video_ticket_gold_1h"],
					]:
						var akey: String = str(ad_spec[0])
						var arid: String = str(ad_spec[1])
						if int(day_ads_used[akey]) < int(ads_quota.get(akey, 0)):
							if int(_shop.call("get_reward_daily_remaining", arid)) > 0 and int(_shop.call("get_reward_cooldown_remaining", arid)) <= 0:
								var c_pre: BigNumber = _econ.call("get_balance_bn", "coins") as BigNumber
								var h_pre: BigNumber = _econ.call("get_balance_bn", "hearts") as BigNumber
								var req: Dictionary = _shop.call("request_ad_reward", arid) as Dictionary
								if bool(req.get("ok", false)):
									_mock_prov.complete_current_ad()
									day_ads_used[akey] = int(day_ads_used[akey]) + 1
									ads_watched += 1
									if akey == "gold":
										var g_gain: BigNumber = (_econ.call("get_balance_bn", "coins") as BigNumber).sub_clamped_zero(c_pre)
										src_coins["ads_direct"] = (src_coins["ads_direct"] as BigNumber).add(g_gain)
									elif akey == "hearts":
										var h_gain: BigNumber = (_econ.call("get_balance_bn", "hearts") as BigNumber).sub_clamped_zero(h_pre)
										hearts_earned = hearts_earned.add(h_gain)
									elif akey == "gems":
										gems_earned += 5
									elif akey == "ticket":
										_push_ticket_origin(ticket_origins, "ticket_gold_1h", 1, "ads")

				# D. Gem Spending Strategy (Buffs & Tickets)
				if use_shop and gem_strategy != "hoard":
					var g_spent_delta: int = _apply_gem_strategy(gem_strategy, ticket_origins, day, minute_i, sess_min)
					gems_spent += g_spent_delta

				# E. Ticket Usage Strategy
				if use_shop:
					var hold_burst: bool = (gem_strategy == "hoard_tickets_burst" and day < 7)
					if not hold_burst:
						var used_info: Dictionary = _consume_available_tickets(ticket_origins)
						tickets_used += int(used_info["count"])
						hearts_earned = hearts_earned.add(used_info["hearts_bn"] as BigNumber)
						src_coins["tickets_ads"] = (src_coins["tickets_ads"] as BigNumber).add(used_info["coins_ads"] as BigNumber)
						src_coins["tickets_bought"] = (src_coins["tickets_bought"] as BigNumber).add(used_info["coins_bought"] as BigNumber)
						src_coins["tickets_chest"] = (src_coins["tickets_chest"] as BigNumber).add(used_info["coins_chest"] as BigNumber)

				# F. Simulate step_sec of active online idle + guest service completions
				var active_facs: Array[String] = _get_active_service_ids()
				var fac_ratio: float = clampf(float(active_facs.size()) / maxf(1.0, ref_fac), 0.35, 2.2)
				var spm: float = minf(max_spm, ref_spm * sqrt(fac_ratio))
				# Slight seeded variance (+/- 8%)
				var svc_count: int = maxi(1, roundi(spm * float(step_min) * rng.randf_range(0.92, 1.08)))

				# Idle production over step_sec with exact buff integral
				var base_ips: BigNumber = _econ.call("get_income_per_second_bn") as BigNumber
				var gold_rem_before: float = float(_buff.call("get_remaining_seconds", "gold"))
				var heart_rem_before: float = float(_buff.call("get_remaining_seconds", "heart"))
				if gold_rem_before > 0.0 or heart_rem_before > 0.0:
					buff_active_sec_total += minf(step_sec, maxf(gold_rem_before, heart_rem_before))
				_buff.call("advance_active_playtime", step_sec)
				var eff_sec_step: float = float(_buff.call("consume_gold_effective_seconds", step_sec))
				var base_idle_step: BigNumber = base_ips.mul_float(step_sec)
				var total_idle_step: BigNumber = base_ips.mul_float(eff_sec_step)
				var buff_idle_step: BigNumber = total_idle_step.sub_clamped_zero(base_idle_step)
				if total_idle_step.is_positive():
					_econ._balances_bn["coins"] = (_econ.call("get_balance_bn", "coins") as BigNumber).add(total_idle_step)
					_econ._total_earned_bn = (_econ.get("_total_earned_bn") as BigNumber).add(total_idle_step)
					src_coins["online_idle"] = (src_coins["online_idle"] as BigNumber).add(base_idle_step)
					src_coins["buff_bonus"] = (src_coins["buff_bonus"] as BigNumber).add(buff_idle_step)

				# Guest service completions (exact batched per-slice calculation using real EconomyManager & BuffManager formulas)
				var gold_mult: float = 1.0 + clampf(gold_rem_before / step_sec, 0.0, 1.0)
				var heart_mult: float = 1.0 + clampf(heart_rem_before / step_sec, 0.0, 1.0)
				var n_fac: int = maxi(1, active_facs.size())
				var base_rev_sum: BigNumber = BigNumber.zero()
				var base_hearts_sum: BigNumber = BigNumber.zero()
				for sid_f: String in active_facs:
					var br: BigNumber = _econ.call("get_service_revenue_bn", sid_f) as BigNumber
					base_rev_sum = base_rev_sum.add(br)
					if br.is_positive():
						base_hearts_sum = base_hearts_sum.add(_econ.call("satisfaction_for", sid_f, br) as BigNumber)
				var svc_scale: float = float(svc_count) / float(n_fac)
				var min_base_coins: BigNumber = base_rev_sum.mul_float(svc_scale)
				var min_eff_coins: BigNumber = min_base_coins.mul_float(gold_mult) if gold_mult > 1.0 else min_base_coins
				var min_buff_coins: BigNumber = min_eff_coins.sub_clamped_zero(min_base_coins)
				var min_base_hearts: BigNumber = base_hearts_sum.mul_float(svc_scale)
				var min_eff_hearts: BigNumber = min_base_hearts.mul_float(heart_mult) if heart_mult > 1.0 else min_base_hearts
				if min_eff_coins.is_positive():
					_econ._balances_bn["coins"] = (_econ.call("get_balance_bn", "coins") as BigNumber).add(min_eff_coins)
					_econ._total_earned_bn = (_econ.get("_total_earned_bn") as BigNumber).add(min_eff_coins)
					src_coins["guest_services"] = (src_coins["guest_services"] as BigNumber).add(min_base_coins)
					src_coins["buff_bonus"] = (src_coins["buff_bonus"] as BigNumber).add(min_buff_coins)
				if min_eff_hearts.is_positive():
					_econ._balances_bn["hearts"] = (_econ.call("get_balance_bn", "hearts") as BigNumber).add(min_eff_hearts)
					hearts_earned = hearts_earned.add(min_eff_hearts)
				_shop.call("record_service_hearts_for_test", min_base_hearts, step_sec)
				_econ.stats.total_guests_served += svc_count
				var exp_per_svc: int = int((_rp.balance.config.get("resort_progression", {}) as Dictionary).get("exp_rewards", {}).get("service_completed", 5))
				_rp.call("add_exp", svc_count * exp_per_svc)
				var sample_sid: String = active_facs[rng.randi() % n_fac] if not active_facs.is_empty() else "service_reception"
				_qm.call("notify_event", "service_completed", {"service_id": sample_sid, "amount": svc_count})
				var c_int_min: int = min_eff_coins.to_int_clamped()
				if c_int_min > 0:
					_qm.call("notify_event", "coins_earned", {"amount": c_int_min})
				visit_seq += svc_count
				# Animal species discovery (~1 guest per 4 services, skip once all 20 discovered)
				if int(_col.call("get_discovered_count")) < SPECIES_LIST.size():
					var visits_min: int = maxi(1, svc_count / 4)
					var max_sp: int = mini(SPECIES_LIST.size(), 6 + int(_rp.get("resort_level")) * 2)
					for _vi: int in range(visits_min):
						var sp: String = SPECIES_LIST[rng.randi() % max_sp]
						_col.call("record_animal_visit", sp)

				# G. Claim completed Quests & Animal Collection discoveries
				var q_gains: Dictionary = _claim_all_quests_and_collection(day_key)
				src_coins["quests"] = (src_coins["quests"] as BigNumber).add(q_gains["quest_coins"] as BigNumber)
				src_coins["collection"] = (src_coins["collection"] as BigNumber).add(q_gains["col_coins"] as BigNumber)
				gems_earned += int(q_gains["gems"])

				# H. Player Spending Strategy (Zones -> Construct Buildings -> Upgrade Buildings -> Upgrade Staff)
				var sp_res: Dictionary = _apply_progression_spending(day, active_sec_total / 60.0, milestones)
				coins_spent = coins_spent.add(sp_res["coins_spent"] as BigNumber)
				hearts_spent = hearts_spent.add(sp_res["hearts_spent"] as BigNumber)

				active_sec_total += step_sec
				minute_i += step_min

				# Record active-playtime checkpoints (5m, 15m, 30m, 60m)
				while next_active_cp_idx < active_cp_targets.size() and active_sec_total >= float(active_cp_targets[next_active_cp_idx] * 60):
					var cp_label: String = "%dm" % active_cp_targets[next_active_cp_idx]
					checkpoints[cp_label] = _snapshot_metrics(src_coins, coins_spent, hearts_earned, hearts_spent, gems_earned, gems_spent, ads_watched, tickets_used, buff_active_sec_total, active_sec_total)
					next_active_cp_idx += 1

			last_session_end_unix = sess_start_unix + sess_min * 60
			_off.call("record_activity", last_session_end_unix)

		if day in [1, 3, 7, 14, 30]:
			var d_lbl: String = "Day%d" % day
			checkpoints[d_lbl] = _snapshot_metrics(src_coins, coins_spent, hearts_earned, hearts_spent, gems_earned, gems_spent, ads_watched, tickets_used, buff_active_sec_total, active_sec_total)
		if day in [1, 7, 30]:
			breakdowns[day] = _snapshot_breakdown(src_coins)

	return {
		"checkpoints": checkpoints,
		"milestones": milestones,
		"breakdowns": breakdowns,
	}


func _apply_gem_strategy(strategy: String, ticket_origins: Dictionary, day: int, minute_i: int, sess_min: int) -> int:
	var spent: int = 0
	var gems: int = int(_econ.call("get_balance", "gems"))
	if gems < 3:
		return 0

	var want_buff: bool = (strategy == "buffs_only" or strategy == "hybrid")
	var want_ticket: bool = (strategy == "tickets_only" or strategy == "hybrid" or strategy == "hoard_tickets_burst")

	# Buy buffs at session start so active playtime isn't wasted!
	if want_buff and minute_i == 0:
		var gold_rem: float = float(_buff.call("get_remaining_seconds", "gold"))
		var heart_rem: float = float(_buff.call("get_remaining_seconds", "heart"))
		if gems >= 5 and gold_rem < float(sess_min * 60) and heart_rem < float(sess_min * 60):
			var rf: Dictionary = _shop.call("purchase_buff_offer", "buff_festival") as Dictionary
			if bool(rf.get("ok", false)):
				spent += int(rf.get("price_gems", 5))
				gems = int(_econ.call("get_balance", "gems"))
		elif gems >= 3 and gold_rem < float(sess_min * 60):
			var rt: Dictionary = _shop.call("purchase_buff_offer", "buff_tea") as Dictionary
			if bool(rt.get("ok", false)):
				spent += int(rt.get("price_gems", 3))
				gems = int(_econ.call("get_balance", "gems"))

	# Buy highest gem-efficiency gold ticket (ticket_gold_6h = 308.6s/gem > 3h = 270s/gem > 1h = 240s/gem > 15m = 180s/gem)
	if want_ticket:
		var reserve_gems: int = 10 if strategy == "hybrid" else 0
		var avail: int = gems - reserve_gems
		if avail >= 70:
			var r6: Dictionary = _shop.call("purchase_ticket", "ticket_gold_6h", 1) as Dictionary
			if bool(r6.get("ok", false)):
				spent += 70
				_push_ticket_origin(ticket_origins, "ticket_gold_6h", 1, "bought")
		elif avail >= 40 and strategy == "tickets_only":
			var r3: Dictionary = _shop.call("purchase_ticket", "ticket_gold_3h", 1) as Dictionary
			if bool(r3.get("ok", false)):
				spent += 40
				_push_ticket_origin(ticket_origins, "ticket_gold_3h", 1, "bought")
		elif avail >= 15 and strategy == "tickets_only" and day <= 2:
			var r1: Dictionary = _shop.call("purchase_ticket", "ticket_gold_1h", 1) as Dictionary
			if bool(r1.get("ok", false)):
				spent += 15
				_push_ticket_origin(ticket_origins, "ticket_gold_1h", 1, "bought")
	return spent


func _consume_available_tickets(ticket_origins: Dictionary) -> Dictionary:
	var count: int = 0
	var coins_ads: BigNumber = BigNumber.zero()
	var coins_bought: BigNumber = BigNumber.zero()
	var coins_chest: BigNumber = BigNumber.zero()
	var hearts_bn: BigNumber = BigNumber.zero()
	var snap: Dictionary = _shop.call("get_inventory_snapshot") as Dictionary
	for raw_tid: Variant in snap.keys():
		var tid: String = str(raw_tid)
		var qty: int = int(snap[raw_tid])
		for _q: int in range(qty):
			var res: Dictionary = _shop.call("use_ticket", tid, 1) as Dictionary
			if bool(res.get("ok", false)):
				count += 1
				var rtype: String = str(res.get("resource_type", "coins"))
				var rbn: BigNumber = res.get("reward_bn", BigNumber.zero()) as BigNumber
				var origin: String = _pop_ticket_origin(ticket_origins, tid)
				if rtype == "hearts":
					hearts_bn = hearts_bn.add(rbn)
				else:
					if origin == "ads":
						coins_ads = coins_ads.add(rbn)
					elif origin == "chest":
						coins_chest = coins_chest.add(rbn)
					else:
						coins_bought = coins_bought.add(rbn)
	return {"count": count, "coins_ads": coins_ads, "coins_bought": coins_bought, "coins_chest": coins_chest, "hearts_bn": hearts_bn}


func _claim_all_quests_and_collection(sim_day_key: String) -> Dictionary:
	var q_coins: BigNumber = BigNumber.zero()
	var col_coins: BigNumber = BigNumber.zero()
	var gems: int = 0
	var today_key: String = str(_qm.call("get_today_day_key"))
	var cat_lists: Array = [
		["daily", _qm.call("get_daily_quests") as Array],
		["progression", _qm.call("get_progression_quests") as Array],
		["achievement", _qm.call("get_achievements") as Array],
	]
	for pair: Array in cat_lists:
		var cat: String = str(pair[0])
		var list_q: Array = pair[1] as Array
		for raw_q: Variant in list_q:
			if raw_q is Dictionary:
				var qd: Dictionary = raw_q as Dictionary
				if bool(qd.get("completed", false)) and not bool(qd.get("claimed", false)):
					var c_pre: BigNumber = _econ.call("get_balance_bn", "coins") as BigNumber
					var g_pre: int = int(_econ.call("get_balance", "gems"))
					if cat == "daily":
						_qm.set("current_day_key", sim_day_key)
					var ok_claim: bool = bool(_qm.call("claim_reward", cat, str(qd.get("id", ""))))
					if cat == "daily":
						_qm.set("current_day_key", today_key)
					if ok_claim:
						q_coins = q_coins.add((_econ.call("get_balance_bn", "coins") as BigNumber).sub_clamped_zero(c_pre))
						gems += maxi(0, int(_econ.call("get_balance", "gems")) - g_pre)
	for raw_e: Variant in (_col.call("get_all_collection_entries") as Array):
		if raw_e is Dictionary:
			var ed: Dictionary = raw_e as Dictionary
			if bool(ed.get("discovered", false)) and not bool(ed.get("reward_claimed", false)):
				var c_pre2: BigNumber = _econ.call("get_balance_bn", "coins") as BigNumber
				var g_pre2: int = int(_econ.call("get_balance", "gems"))
				if bool(_col.call("claim_discovery_reward", str(ed.get("species_id", "")))):
					col_coins = col_coins.add((_econ.call("get_balance_bn", "coins") as BigNumber).sub_clamped_zero(c_pre2))
					gems += maxi(0, int(_econ.call("get_balance", "gems")) - g_pre2)
	return {"quest_coins": q_coins, "col_coins": col_coins, "gems": gems}


func _apply_progression_spending(day: int, active_min: float, milestones: Dictionary) -> Dictionary:
	var c_spent: BigNumber = BigNumber.zero()
	var h_spent: BigNumber = BigNumber.zero()

	# 1. Unlock eligible zones
	for z: Dictionary in _rp.call("get_all_zones"):
		var zid: String = str(z.get("zone_id", ""))
		if not bool(z.get("unlocked", false)) and bool(z.get("can_unlock", false)):
			var c_pre: BigNumber = _econ.call("get_balance_bn", "coins") as BigNumber
			if bool(_rp.call("unlock_zone", zid)):
				c_spent = c_spent.add(c_pre.sub_clamped_zero(_econ.call("get_balance_bn", "coins") as BigNumber))
				if not milestones.has("z:" + zid):
					milestones["z:" + zid] = {"day": day, "active_min": active_min}

	# 2. Construct eligible buildings
	for bd: BuildingData in _bm.call("get_all_buildings"):
		if bd.state == BuildingData.State.AVAILABLE and bool(_bm.call("can_construct", bd.building_id)):
			var c_pre2: BigNumber = _econ.call("get_balance_bn", "coins") as BigNumber
			if bool(_bm.call("start_construction", bd.building_id)):
				c_spent = c_spent.add(c_pre2.sub_clamped_zero(_econ.call("get_balance_bn", "coins") as BigNumber))
				if not milestones.has("b:" + bd.building_id):
					milestones["b:" + bd.building_id] = {"day": day, "active_min": active_min}

	# 3. Smart Quick Upgrade loop (up to 4 bulk MAX upgrades/min — realistic player hold-to-upgrade / x10/x100 behavior)
	for _u: int in range(4):
		var q: Dictionary = _bm.call("get_quick_upgrade_quote") as Dictionary
		if not bool(q.get("valid", false)) or not bool(q.get("can_afford", false)):
			break
		var best_bid: String = str(q.get("building_id", ""))
		var c_pre3: BigNumber = _econ.call("get_balance_bn", "coins") as BigNumber
		var added: int = int(_bm.call("upgrade_bulk", best_bid, "MAX"))
		if added > 0:
			c_spent = c_spent.add(c_pre3.sub_clamped_zero(_econ.call("get_balance_bn", "coins") as BigNumber))
		else:
			break

	# 4. Upgrade staff when affordable (hearts)
	for st: Dictionary in _sm_staff.call("get_all_staff"):
		var sid: String = str(st.get("staff_id", st.get("id", "")))
		if not sid.is_empty() and bool(_sm_staff.call("can_upgrade_staff", sid)):
			var h_pre: BigNumber = _econ.call("get_balance_bn", "hearts") as BigNumber
			if bool(_sm_staff.call("upgrade_staff", sid)):
				h_spent = h_spent.add(h_pre.sub_clamped_zero(_econ.call("get_balance_bn", "hearts") as BigNumber))

	return {"coins_spent": c_spent, "hearts_spent": h_spent}


func _get_active_service_ids() -> Array[String]:
	var out: Array[String] = []
	for bd: BuildingData in _bm.call("get_all_buildings"):
		if bd.is_unlocked_and_active() and not bd.service_point_id.is_empty():
			out.append(bd.service_point_id)
	return out


func _push_ticket_origin(ledger: Dictionary, tid: String, qty: int, origin: String) -> void:
	if not ledger.has(tid):
		ledger[tid] = []
	var arr: Array = ledger[tid] as Array
	for _i: int in range(qty):
		arr.append(origin)


func _pop_ticket_origin(ledger: Dictionary, tid: String) -> String:
	if ledger.has(tid) and not (ledger[tid] as Array).is_empty():
		return str((ledger[tid] as Array).pop_front())
	return "bought"


func _sum_src_coins(src: Dictionary) -> BigNumber:
	var tot: BigNumber = BigNumber.zero()
	for v: Variant in src.values():
		if v is BigNumber:
			tot = tot.add(v as BigNumber)
	return tot


func _snapshot_metrics(src_coins: Dictionary, coins_spent: BigNumber, hearts_earned: BigNumber, hearts_spent: BigNumber, gems_earned: int, gems_spent: int, ads_watched: int, tickets_used: int, buff_sec: float, active_sec: float) -> Dictionary:
	var tot_coins: BigNumber = _sum_src_coins(src_coins)
	var b_count: int = 0
	var b_lvls: int = 0
	for bd: BuildingData in _bm.call("get_all_buildings"):
		if bd.is_unlocked_and_active():
			b_count += 1
			b_lvls += bd.current_level
	var s_lvls: int = 0
	for st: Dictionary in _sm_staff.call("get_all_staff"):
		if bool(st.get("unlocked", false)):
			s_lvls += int(st.get("level", 1))
	var z_cnt: int = 0
	for z: Dictionary in _rp.call("get_all_zones"):
		if bool(z.get("unlocked", false)):
			z_cnt += 1
	return {
		"total_coins": tot_coins.clone(),
		"coins_spent": coins_spent.clone(),
		"balance": (_econ.call("get_balance_bn", "coins") as BigNumber).clone(),
		"base_ips": (_econ.call("get_income_per_second_bn") as BigNumber).clone(),
		"eff_ips": (_econ.call("get_effective_income_per_second_bn") as BigNumber).clone(),
		"hearts_earned": hearts_earned.clone(),
		"hearts_spent": hearts_spent.clone(),
		"gems_earned": float(gems_earned),
		"gems_spent": float(gems_spent),
		"gems_rem": float(int(_econ.call("get_balance", "gems"))),
		"resort_lvl": float(int(_rp.get("resort_level"))),
		"buildings": float(b_count),
		"total_b_lvls": float(b_lvls),
		"total_staff_lvls": float(s_lvls),
		"zones": float(z_cnt),
		"guests_served": float(int(_econ.stats.total_guests_served)),
		"ads_watched": float(ads_watched),
		"tickets_used": float(tickets_used),
		"buff_uptime_pct": (buff_sec / maxf(1.0, active_sec)) * 100.0,
	}


func _snapshot_breakdown(src: Dictionary) -> Dictionary:
	var tot: BigNumber = _sum_src_coins(src)
	var out: Dictionary = {"total_coins": tot.format()}
	for k: String in src.keys():
		var val: BigNumber = src[k] as BigNumber
		var pct: float = 0.0
		if tot.is_positive() and val.is_positive():
			pct = clampf(val.div(tot).to_float_clamped() * 100.0, 0.0, 100.0)
		out[k] = snappedf(pct, 0.1)
	return out


func _median_bn(arr: Array) -> Dictionary:
	arr.sort_custom(func(a: BigNumber, b: BigNumber) -> bool: return a.lt(b))
	var mid: int = int(arr.size() / 2)
	return {"med": arr[mid] as BigNumber, "min": arr[0] as BigNumber, "max": arr[arr.size() - 1] as BigNumber}


func _median_f(arr: Array[float]) -> float:
	arr.sort()
	return arr[int(arr.size() / 2)]


func _append_aggregated_profile(pid: String, strat: String, runs: Array[Dictionary], sim_rows: Array[String], milestone_rows: Array[String], breakdown_rows: Array[String], out_summary: Dictionary) -> void:
	var n: int = runs.size()
	out_summary[pid] = {}
	for cp: String in ["5m", "15m", "30m", "60m", "Day1", "Day3", "Day7", "Day14", "Day30"]:
		var tc_arr: Array = []
		var cs_arr: Array = []
		var bal_arr: Array = []
		var bips_arr: Array = []
		var eips_arr: Array = []
		var he_arr: Array = []
		var hs_arr: Array = []
		var num_keys: Array[String] = ["gems_earned", "gems_spent", "gems_rem", "resort_lvl", "buildings", "total_b_lvls", "total_staff_lvls", "zones", "guests_served", "ads_watched", "tickets_used", "buff_uptime_pct"]
		var nums: Dictionary = {}
		for nk: String in num_keys:
			nums[nk] = [] as Array[float]
		for r: Dictionary in runs:
			var cps: Dictionary = r["checkpoints"] as Dictionary
			if not cps.has(cp):
				continue
			var s: Dictionary = cps[cp] as Dictionary
			tc_arr.append(s["total_coins"])
			cs_arr.append(s["coins_spent"])
			bal_arr.append(s["balance"])
			bips_arr.append(s["base_ips"])
			eips_arr.append(s["eff_ips"])
			he_arr.append(s["hearts_earned"])
			hs_arr.append(s["hearts_spent"])
			for nk2: String in num_keys:
				(nums[nk2] as Array[float]).append(float(s[nk2]))
		if tc_arr.is_empty():
			continue
		var tc_m: Dictionary = _median_bn(tc_arr)
		var cs_m: Dictionary = _median_bn(cs_arr)
		var bal_m: Dictionary = _median_bn(bal_arr)
		var bips_m: Dictionary = _median_bn(bips_arr)
		var eips_m: Dictionary = _median_bn(eips_arr)
		var he_m: Dictionary = _median_bn(he_arr)
		var hs_m: Dictionary = _median_bn(hs_arr)
		var row: String = "%s,%s,%s,%d,%s,%s,%s,%s,%s,%s,%s,%s,%s,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.1f" % [
			pid, strat, cp, n,
			(tc_m["med"] as BigNumber).format(), (tc_m["min"] as BigNumber).format(), (tc_m["max"] as BigNumber).format(),
			(cs_m["med"] as BigNumber).format(), (bal_m["med"] as BigNumber).format(),
			(bips_m["med"] as BigNumber).format_rate(), (eips_m["med"] as BigNumber).format_rate(),
			(he_m["med"] as BigNumber).format(), (hs_m["med"] as BigNumber).format(),
			_median_f(nums["gems_earned"]), _median_f(nums["gems_spent"]), _median_f(nums["gems_rem"]),
			_median_f(nums["resort_lvl"]), _median_f(nums["buildings"]), _median_f(nums["total_b_lvls"]),
			_median_f(nums["total_staff_lvls"]), _median_f(nums["zones"]), _median_f(nums["guests_served"]),
			_median_f(nums["ads_watched"]), _median_f(nums["tickets_used"]), _median_f(nums["buff_uptime_pct"])
		]
		sim_rows.append(row)
		if cp in ["60m", "Day1", "Day7", "Day30"]:
			out_summary[pid][cp] = {
				"total_coins": (tc_m["med"] as BigNumber).format(),
				"total_coins_log10": snappedf((tc_m["med"] as BigNumber).log10_val(), 3),
				"base_ips": (bips_m["med"] as BigNumber).format_rate(),
				"hearts": (he_m["med"] as BigNumber).format(),
				"gems_earned": int(_median_f(nums["gems_earned"])),
				"gems_spent": int(_median_f(nums["gems_spent"])),
				"gems_rem": int(_median_f(nums["gems_rem"])),
				"resort_lvl": int(_median_f(nums["resort_lvl"])),
				"buildings": int(_median_f(nums["buildings"])),
				"total_b_lvls": int(_median_f(nums["total_b_lvls"])),
				"staff_lvls": int(_median_f(nums["total_staff_lvls"])),
				"zones": int(_median_f(nums["zones"])),
				"guests_served": int(_median_f(nums["guests_served"])),
				"ads": int(_median_f(nums["ads_watched"])),
				"tickets": int(_median_f(nums["tickets_used"])),
				"buff_pct": snappedf(_median_f(nums["buff_uptime_pct"]), 1),
			}

	if not milestone_rows.is_empty():
		var all_mkeys: Dictionary = {}
		for r2: Dictionary in runs:
			for mk: String in (r2["milestones"] as Dictionary).keys():
				all_mkeys[mk] = true
		var sorted_keys: Array = all_mkeys.keys()
		sorted_keys.sort()
		for mk2: String in sorted_keys:
			var days_a: Array[float] = []
			var mins_a: Array[float] = []
			for r3: Dictionary in runs:
				var ms: Dictionary = r3["milestones"] as Dictionary
				if ms.has(mk2):
					days_a.append(float((ms[mk2] as Dictionary)["day"]))
					mins_a.append(float((ms[mk2] as Dictionary)["active_min"]))
			var parts: PackedStringArray = mk2.split(":", false, 1)
			milestone_rows.append("%s,%s,%s,%d/%d,%.0f,%.1f" % [
				pid, "building" if parts[0] == "b" else "zone", parts[1], days_a.size(), n, _median_f(days_a), _median_f(mins_a)
			])

	if not breakdown_rows.is_empty():
		for d_key: int in [1, 7, 30]:
			var bd0: Dictionary = (runs[int(n / 2)]["breakdowns"] as Dictionary).get(d_key, {}) as Dictionary
			if bd0.is_empty():
				continue
			breakdown_rows.append("%s,Day%d,%s,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f" % [
				pid, d_key, str(bd0.get("total_coins", "0")),
				float(bd0.get("online_idle", 0.0)), float(bd0.get("guest_services", 0.0)),
				float(bd0.get("buff_bonus", 0.0)), float(bd0.get("offline", 0.0)),
				float(bd0.get("quests", 0.0)), float(bd0.get("collection", 0.0)),
				float(bd0.get("free_gifts", 0.0)), float(bd0.get("ads_direct", 0.0)),
				float(bd0.get("tickets_ads", 0.0)), float(bd0.get("tickets_bought", 0.0)),
				float(bd0.get("tickets_chest", 0.0))
			])


func _load_json(path: String) -> Dictionary:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed as Dictionary if parsed is Dictionary else {}


func _write_lines(path: String, lines: Array[String]) -> void:
	_write_text(path, "\n".join(lines) + "\n")


func _write_text(path: String, text: String) -> void:
	var abs_p: String = ProjectSettings.globalize_path(path) if path.begins_with("res://") else path
	var f: FileAccess = FileAccess.open(abs_p, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()
