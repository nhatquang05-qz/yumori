extends SceneTree

## Yumori D5.4.7 — Full-Game Headless Economy Simulator (1, 7, 14, 21, 30 Days)
## Runs directly against Yumori's real runtime autoload managers and res://data/*.json configs.
## Zero world rendering, zero writes to user:// saves, deterministic 5-seed RNG (101..505).
##
## D5.4.7 Accuracy Fixes over D5.4.6:
## - First session starts at session 0 timestamp with strictly 0 offline reward (offline only after first session).
## - Dynamic gem prices read from live offer/ticket definitions after overrides; actual gem delta recorded.
## - Multi-seed mean income breakdown across all 5 seeds (no single-seed runs[n/2] sampling).
## - Consistent 5 seeds (101..505) across corrected baseline, shop options (A/B/B2), and progression experiments.
## - Full Heart Economy attribution (services base, buff bonus, ads, chest/bought tickets, surplus, staff max day).

const PROFILES_PATH: String = "res://tools/economy_simulation/profiles.json"
const OUT_DIR: String = "res://docs/balance/D5.4.7"
const SPECIES_LIST: PackedStringArray = [
	"capybara", "rabbit", "cat", "bear", "shiba", "otter", "tanuki",
	"hamster", "duck", "squirrel", "hedgehog", "fox", "red_panda",
	"panda", "koala", "deer", "penguin", "arctic_fox", "polar_bear", "lop_rabbit",
]
const COIN_SRC_KEYS: Array[String] = [
	"online_idle", "guest_services", "buff_bonus", "offline", "quests",
	"collection", "free_gifts", "ads_direct", "tickets_ads", "tickets_bought", "tickets_chest"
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
	var prof_by_id: Dictionary = {}
	for raw_p: Variant in profiles:
		var pd: Dictionary = raw_p as Dictionary
		prof_by_id[str(pd.get("id", ""))] = pd

	var baseline_rows: Array[String] = [
		"profile_id,strategy,checkpoint,seeds_n,total_coins_med,total_coins_min,total_coins_max,coins_spent_med,balance_med,base_ips_med,eff_ips_med,hearts_earned_med,hearts_spent_med,hearts_surplus_med,gems_earned_med,gems_spent_med,gems_rem_med,resort_lvl_med,buildings_med,total_b_lvls_med,total_staff_lvls_med,zones_med,guests_served_med,ads_watched_med,tickets_used_med,buff_uptime_pct_med"
	]
	var shop_opt_rows: Array[String] = [
		"option_id,profile_id,checkpoint,seeds_n,total_coins_med,base_ips_med,hearts_earned_med,hearts_surplus_med,gems_earned_med,gems_spent_med,gems_rem_med,buildings_med,total_b_lvls_med,total_staff_lvls_med,ads_watched_med,tickets_used_med,buff_uptime_pct_med"
	]
	var prog_exp_rows: Array[String] = [
		"experiment_id,profile_id,checkpoint,seeds_n,total_coins_med,base_ips_med,resort_lvl_med,guests_served_med,zones_med,buildings_med,total_b_lvls_med,staff_lvls_med,all_18_day_med"
	]

	var summary_out: Dictionary = {
		"baseline_corrected": {},
		"income_breakdown_mean_5seeds": {},
		"heart_economy": {},
		"shop_options": {},
		"progression_experiments": {},
	}

	# ==========================================================================
	# 1. CORRECTED BASELINE (= OPTION A) across all 6 profiles x 5 seeds
	# ==========================================================================
	var baseline_runs_by_pid: Dictionary = {}
	for raw_p: Variant in profiles:
		var prof: Dictionary = raw_p as Dictionary
		var pid: String = str(prof.get("id", ""))
		var strat: String = str(prof.get("gem_strategy", "hybrid"))
		var runs: Array[Dictionary] = []
		for raw_s: Variant in seeds:
			runs.append(_simulate_30_days(prof, int(raw_s), strat, {}))
		baseline_runs_by_pid[pid] = runs
		_append_baseline_profile(pid, strat, runs, baseline_rows, summary_out)
		if pid != "F_NO_SHOP_BASELINE":
			_append_shop_option_rows("OPTION_A_CURRENT", pid, runs, shop_opt_rows, summary_out["shop_options"])
		printerr("[SIM-D547] Baseline %s done (%dms)" % [pid, Time.get_ticks_msec()])

	# ==========================================================================
	# 2. SHOP BALANCE CANDIDATES: OPTION B & OPTION B2 (5 seeds, Profiles A..E)
	# ==========================================================================
	var opt_b_ov: Dictionary = {
		"gold_ad_duration": 1200,
		"buff_tea_gems": 5,
		"buff_sakura_gems": 6,
		"buff_festival_gems": 8,
		"starter_chest_gems": 10,
	}
	var opt_b2_ov: Dictionary = {
		"gold_ad_duration": 1800,
		"buff_tea_gems": 4,
		"buff_sakura_gems": 6,
		"buff_festival_gems": 8,
		"starter_chest_gems": 10,
	}
	var b2_runs_by_pid: Dictionary = {}
	for opt_pair: Array in [["OPTION_B_LIGHT", opt_b_ov], ["OPTION_B2_PREFERRED", opt_b2_ov]]:
		var opt_id: String = str(opt_pair[0])
		var ov: Dictionary = opt_pair[1] as Dictionary
		for pid2: String in ["A_CASUAL_FREE", "B_REGULAR_FREE", "C_LIGHT_ADS", "D_ACTIVE_ADS", "E_POWER_PLAYER"]:
			var p2: Dictionary = prof_by_id[pid2] as Dictionary
			var runs2: Array[Dictionary] = []
			for raw_s2: Variant in seeds:
				runs2.append(_simulate_30_days(p2, int(raw_s2), str(p2.get("gem_strategy", "hybrid")), ov))
			if opt_id == "OPTION_B2_PREFERRED":
				b2_runs_by_pid[pid2] = runs2
			_append_shop_option_rows(opt_id, pid2, runs2, shop_opt_rows, summary_out["shop_options"])
		printerr("[SIM-D547] %s done (%dms)" % [opt_id, Time.get_ticks_msec()])

	# ==========================================================================
	# 3. LATE-GAME PROGRESSION EXPERIMENTS (Simulated ONLY, B2 shop + 5 seeds)
	#    Exp 1: Guest-Count & Resort-Level Pacing (7 starting buildings untouched)
	#    Exp 2: Hybrid Guest + Scaled Construction Cost Pacing
	# ==========================================================================
	# Reuse B2 runs for PROG_CURRENT_D3 (exact same 5 seeds & B2 shop config, zero redundant work!)
	for pid3: String in ["B_REGULAR_FREE", "D_ACTIVE_ADS"]:
		_append_progression_rows("PROG_CURRENT_D3", pid3, b2_runs_by_pid[pid3] as Array[Dictionary], prog_exp_rows, summary_out["progression_experiments"])

	var prog_exp_1_ov: Dictionary = opt_b2_ov.duplicate(true)
	prog_exp_1_ov["progression_buildings"] = {
		# Keep first 7 + massage_house/private_bath_2/tea_house_2/private_bath_3 fast (Day 1 = 12 buildings)
		# Stretch the 6 late-game branches across Day 3 -> Day 21-24 for Regular Free (~950 guests/day)
		"food_stall_2": {"required_guests_served": 1350, "unlock_resort_level": 17},
		"main_onsen_2": {"required_guests_served": 2500, "unlock_resort_level": 20},
		"souvenir_shop_2": {"required_guests_served": 4800, "unlock_resort_level": 23},
		"massage_house_2": {"required_guests_served": 8800, "unlock_resort_level": 26},
		"guest_house_2": {"required_guests_served": 13500, "unlock_resort_level": 28},
		"reception_2": {"required_guests_served": 20000, "unlock_resort_level": 30},
	}
	prog_exp_1_ov["progression_zones"] = {
		"zone_northeast": {"required_guests_served": 4200, "unlock_resort_level": 22},
	}

	var prog_exp_2_ov: Dictionary = opt_b2_ov.duplicate(true)
	prog_exp_2_ov["progression_buildings"] = {
		# Hybrid: moderate guest gates + meaningful coin sinks so economy & upgrades drive unlock timing too
		"food_stall_2": {"required_guests_served": 1200, "unlock_resort_level": 17, "construction_cost": 50000000},
		"main_onsen_2": {"required_guests_served": 2200, "unlock_resort_level": 20, "construction_cost": 250000000},
		"souvenir_shop_2": {"required_guests_served": 4500, "unlock_resort_level": 23, "construction_cost": 1500000000},
		"massage_house_2": {"required_guests_served": 8000, "unlock_resort_level": 25, "construction_cost": 6000000000},
		"guest_house_2": {"required_guests_served": 12000, "unlock_resort_level": 27, "construction_cost": 18000000000},
		"reception_2": {"required_guests_served": 17000, "unlock_resort_level": 29, "construction_cost": 45000000000},
	}
	prog_exp_2_ov["progression_zones"] = {
		"zone_northeast": {"required_guests_served": 4000, "unlock_resort_level": 22, "unlock_cost_coins": 800000000},
	}

	for exp_pair: Array in [["PROG_EXP1_GUEST_LEVEL", prog_exp_1_ov], ["PROG_EXP2_HYBRID_COST", prog_exp_2_ov]]:
		var exp_id: String = str(exp_pair[0])
		var eov: Dictionary = exp_pair[1] as Dictionary
		for pid4: String in ["B_REGULAR_FREE", "D_ACTIVE_ADS"]:
			var p4: Dictionary = prof_by_id[pid4] as Dictionary
			var e_runs: Array[Dictionary] = []
			for raw_s4: Variant in seeds:
				e_runs.append(_simulate_30_days(p4, int(raw_s4), str(p4.get("gem_strategy", "hybrid")), eov))
			_append_progression_rows(exp_id, pid4, e_runs, prog_exp_rows, summary_out["progression_experiments"])
		printerr("[SIM-D547] %s done (%dms)" % [exp_id, Time.get_ticks_msec()])

	_write_lines(OUT_DIR + "/baseline_corrected.csv", baseline_rows)
	_write_lines(OUT_DIR + "/shop_options_comparison.csv", shop_opt_rows)
	_write_lines(OUT_DIR + "/progression_experiments.csv", prog_exp_rows)
	_write_text("C:/Users/duong/.gemini/antigravity/brain/5a369917-f0f8-4191-b25c-3bc9a2f94182/scratch/d547_sim_summary.json", JSON.stringify(summary_out, "\t"))
	printerr("[SIM-D547] ALL DONE in %dms. Wrote CSVs to %s" % [Time.get_ticks_msec(), OUT_DIR])
	quit(0)


func _reset_all_managers(_seed_val: int, first_session_unix: int, ov: Dictionary) -> void:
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
	_qm.call("reset_to_defaults", Time.get_date_string_from_unix_time(first_session_unix))
	_off.set("last_active_unix", first_session_unix)
	_off.set("last_save_unix", first_session_unix)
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
	_shop.set("clock_override_unix", first_session_unix)
	_shop.call("load_from_save", {"state": {}})
	_shop.call("reset_heart_samples")

	# Apply temporary in-memory overrides ONLY for candidate experiments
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
		if ov.has("progression_buildings"):
			var pb_map: Dictionary = ov["progression_buildings"] as Dictionary
			for bid_v: Variant in pb_map.keys():
				var bd: BuildingData = _bm.call("get_building", str(bid_v)) as BuildingData
				if bd != null:
					var spec: Dictionary = pb_map[bid_v] as Dictionary
					if spec.has("required_guests_served"):
						bd.required_guests_served = int(spec["required_guests_served"])
					if spec.has("unlock_resort_level"):
						bd.unlock_resort_level = int(spec["unlock_resort_level"])
					if spec.has("construction_cost"):
						bd.construction_cost_bn = BigNumber.from_variant(spec["construction_cost"])
						bd.construction_cost = bd.construction_cost_bn.to_int_clamped()
		if ov.has("progression_zones"):
			var pz_map: Dictionary = ov["progression_zones"] as Dictionary
			for zid_v: Variant in pz_map.keys():
				var zid: String = str(zid_v)
				if _rp._zones.has(zid):
					var zspec: Dictionary = pz_map[zid_v] as Dictionary
					var zd: Dictionary = _rp._zones[zid] as Dictionary
					for zk: Variant in zspec.keys():
						zd[str(zk)] = zspec[zk]


func _simulate_30_days(prof: Dictionary, seed_val: int, gem_strategy: String, ov: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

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

	# FIX 1A: New save starts at the EXACT timestamp of Session 0 on Day 1 (ZERO offline reward on first session!)
	var first_session_unix: int = _base_start_unix + int(sess_hours[0]) * 3600
	_reset_all_managers(seed_val, first_session_unix, ov)

	var src_coins: Dictionary = {}
	for k: String in COIN_SRC_KEYS:
		src_coins[k] = BigNumber.zero()
	var src_hearts: Dictionary = {
		"services_base": BigNumber.zero(),
		"buff_bonus": BigNumber.zero(),
		"ads": BigNumber.zero(),
		"tickets_chest": BigNumber.zero(),
		"tickets_bought": BigNumber.zero(),
	}
	var ticket_origins: Dictionary = {}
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
	var staff_maxed_day: int = -1
	var all_18_day: int = -1
	var has_completed_first_session: bool = false

	var milestones: Dictionary = {}
	var checkpoints: Dictionary = {}
	var breakdowns: Dictionary = {}
	var heart_snaps: Dictionary = {}
	var active_cp_targets: Array[int] = [5, 15, 30, 60]
	var next_active_cp_idx: int = 0
	var last_session_end_unix: int = first_session_unix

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
		_qm.set("current_day_key", str(_qm.call("get_today_day_key")))
		var day_ads_used: Dictionary = {"gold": 0, "hearts": 0, "gems": 0, "ticket": 0}

		for s_idx: int in range(sess_hours.size()):
			var sess_start_unix: int = day_start_unix + int(sess_hours[s_idx]) * 3600
			_shop.set("clock_override_unix", sess_start_unix)

			# FIX 1A: Only evaluate Offline Progress AFTER first session has completed!
			if has_completed_first_session and sess_start_unix > last_session_end_unix + 60:
				_off.set("last_active_unix", last_session_end_unix)
				_off.set("pending_summary", {})
				var off_sum: Dictionary = _off.call("evaluate_offline_progress", sess_start_unix) as Dictionary
				if bool(off_sum.get("eligible", false)):
					var off_bn: BigNumber = BigNumber.from_dict(off_sum.get("estimated_coins_bn", {}) as Dictionary)
					if _off.call("claim_offline_rewards", false):
						src_coins["offline"] = (src_coins["offline"] as BigNumber).add(off_bn)

			var step_min: int = 1 if day == 1 else 5
			var step_sec: float = float(step_min * 60)
			var minute_i: int = 0
			while minute_i < sess_min:
				var cur_unix: int = sess_start_unix + minute_i * 60
				_shop.set("clock_override_unix", cur_unix)

				if not bool(_tut.call("is_completed")) and active_sec_total >= 120.0:
					_tut.call("skip_tutorial")

				# A. Starter Chest (reads actual gems delta!)
				if use_shop and claim_chest and bool(_shop.call("has_claimable_starter_chest")):
					var g_ch_pre: int = int(_econ.call("get_balance", "gems"))
					var ch_res: Dictionary = _shop.call("claim_starter_chest") as Dictionary
					if bool(ch_res.get("ok", false)):
						gems_earned += maxi(0, int(_econ.call("get_balance", "gems")) - g_ch_pre)
						var ch_def: Dictionary = _shop._offer_defs_by_id.get("chest_starter", {}) as Dictionary
						var ch_tks: Array = (ch_def.get("rewards", {}) as Dictionary).get("tickets", []) as Array
						for ti: Variant in ch_tks:
							var td: Dictionary = ti as Dictionary
							_push_ticket_origin(ticket_origins, str(td.get("ticket_id", "")), int(td.get("quantity", 1)), "chest")

				# B. Free Gift
				if use_shop and claim_free and bool(_shop.call("has_claimable_free_gift")):
					var fg_pre: BigNumber = _econ.call("get_balance_bn", "coins") as BigNumber
					var fg_res: Dictionary = _shop.call("claim_free_gift", "gift_daily_free") as Dictionary
					if bool(fg_res.get("ok", false)):
						var fg_gain: BigNumber = (_econ.call("get_balance_bn", "coins") as BigNumber).sub_clamped_zero(fg_pre)
						src_coins["free_gifts"] = (src_coins["free_gifts"] as BigNumber).add(fg_gain)

				# C. Rewarded Ads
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
								var g_pre: int = int(_econ.call("get_balance", "gems"))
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
										src_hearts["ads"] = (src_hearts["ads"] as BigNumber).add(h_gain)
									elif akey == "gems":
										gems_earned += maxi(0, int(_econ.call("get_balance", "gems")) - g_pre)
									elif akey == "ticket":
										_push_ticket_origin(ticket_origins, "ticket_gold_1h", 1, "ads")

				# D. Gem Spending Strategy (FIX 1B: dynamic prices from live definitions, actual gem delta)
				if use_shop and gem_strategy != "hoard":
					var g_spent_delta: int = _apply_gem_strategy(gem_strategy, ticket_origins, day, minute_i, sess_min)
					gems_spent += g_spent_delta

				# E. Ticket Usage Strategy
				if use_shop:
					var hold_burst: bool = (gem_strategy == "hoard_tickets_burst" and day < 7)
					if not hold_burst:
						var used_info: Dictionary = _consume_available_tickets(ticket_origins)
						tickets_used += int(used_info["count"])
						var h_ch: BigNumber = used_info["hearts_chest"] as BigNumber
						var h_bo: BigNumber = used_info["hearts_bought"] as BigNumber
						hearts_earned = hearts_earned.add(h_ch).add(h_bo)
						src_hearts["tickets_chest"] = (src_hearts["tickets_chest"] as BigNumber).add(h_ch)
						src_hearts["tickets_bought"] = (src_hearts["tickets_bought"] as BigNumber).add(h_bo)
						src_coins["tickets_ads"] = (src_coins["tickets_ads"] as BigNumber).add(used_info["coins_ads"] as BigNumber)
						src_coins["tickets_bought"] = (src_coins["tickets_bought"] as BigNumber).add(used_info["coins_bought"] as BigNumber)
						src_coins["tickets_chest"] = (src_coins["tickets_chest"] as BigNumber).add(used_info["coins_chest"] as BigNumber)

				# F. Active Online Idle + Guest Service Completions
				var active_facs: Array[String] = _get_active_service_ids()
				var fac_ratio: float = clampf(float(active_facs.size()) / maxf(1.0, ref_fac), 0.35, 2.2)
				var spm: float = minf(max_spm, ref_spm * sqrt(fac_ratio))
				var svc_count: int = maxi(1, roundi(spm * float(step_min) * rng.randf_range(0.92, 1.08)))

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
				var min_buff_hearts: BigNumber = min_eff_hearts.sub_clamped_zero(min_base_hearts)
				if min_eff_coins.is_positive():
					_econ._balances_bn["coins"] = (_econ.call("get_balance_bn", "coins") as BigNumber).add(min_eff_coins)
					_econ._total_earned_bn = (_econ.get("_total_earned_bn") as BigNumber).add(min_eff_coins)
					src_coins["guest_services"] = (src_coins["guest_services"] as BigNumber).add(min_base_coins)
					src_coins["buff_bonus"] = (src_coins["buff_bonus"] as BigNumber).add(min_buff_coins)
				if min_eff_hearts.is_positive():
					_econ._balances_bn["hearts"] = (_econ.call("get_balance_bn", "hearts") as BigNumber).add(min_eff_hearts)
					hearts_earned = hearts_earned.add(min_eff_hearts)
					src_hearts["services_base"] = (src_hearts["services_base"] as BigNumber).add(min_base_hearts)
					src_hearts["buff_bonus"] = (src_hearts["buff_bonus"] as BigNumber).add(min_buff_hearts)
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
				if int(_col.call("get_discovered_count")) < SPECIES_LIST.size():
					var visits_min: int = maxi(1, svc_count / 4)
					var max_sp: int = mini(SPECIES_LIST.size(), 6 + int(_rp.get("resort_level")) * 2)
					for _vi: int in range(visits_min):
						var sp: String = SPECIES_LIST[rng.randi() % max_sp]
						_col.call("record_animal_visit", sp)

				# G. Claim completed Quests & Collection
				var q_gains: Dictionary = _claim_all_quests_and_collection(day_key)
				src_coins["quests"] = (src_coins["quests"] as BigNumber).add(q_gains["quest_coins"] as BigNumber)
				src_coins["collection"] = (src_coins["collection"] as BigNumber).add(q_gains["col_coins"] as BigNumber)
				gems_earned += int(q_gains["gems"])

				# H. Player Spending
				var sp_res: Dictionary = _apply_progression_spending(day, active_sec_total / 60.0, milestones)
				coins_spent = coins_spent.add(sp_res["coins_spent"] as BigNumber)
				hearts_spent = hearts_spent.add(sp_res["hearts_spent"] as BigNumber)

				if staff_maxed_day < 0 and _are_all_staff_maxed():
					staff_maxed_day = day
				if all_18_day < 0 and _count_active_buildings() >= 18:
					all_18_day = day

				active_sec_total += step_sec
				minute_i += step_min

				while next_active_cp_idx < active_cp_targets.size() and active_sec_total >= float(active_cp_targets[next_active_cp_idx] * 60):
					var cp_label: String = "%dm" % active_cp_targets[next_active_cp_idx]
					checkpoints[cp_label] = _snapshot_metrics(src_coins, coins_spent, hearts_earned, hearts_spent, gems_earned, gems_spent, ads_watched, tickets_used, buff_active_sec_total, active_sec_total)
					next_active_cp_idx += 1

			last_session_end_unix = sess_start_unix + sess_min * 60
			has_completed_first_session = true
			_off.call("record_activity", last_session_end_unix)

		if day in [1, 3, 7, 14, 21, 30]:
			var d_lbl: String = "Day%d" % day
			checkpoints[d_lbl] = _snapshot_metrics(src_coins, coins_spent, hearts_earned, hearts_spent, gems_earned, gems_spent, ads_watched, tickets_used, buff_active_sec_total, active_sec_total)
		if day in [1, 7, 14, 30]:
			breakdowns[day] = _snapshot_breakdown(src_coins)
		if day in [7, 14, 21, 30]:
			heart_snaps[day] = _snapshot_hearts(src_hearts, hearts_earned, hearts_spent)

	return {
		"checkpoints": checkpoints,
		"milestones": milestones,
		"breakdowns": breakdowns,
		"heart_snaps": heart_snaps,
		"staff_maxed_day": staff_maxed_day,
		"all_18_day": all_18_day,
	}


func _get_offer_price(offer_id: String) -> int:
	if _shop._offer_defs_by_id.has(offer_id):
		return maxi(0, int((_shop._offer_defs_by_id[offer_id] as Dictionary).get("price_gems", 0)))
	return 999999


func _get_ticket_price(ticket_id: String) -> int:
	if _shop._catalog_by_id.has(ticket_id):
		return maxi(0, int((_shop._catalog_by_id[ticket_id] as Dictionary).get("price_gems", 0)))
	return 999999


func _are_all_staff_maxed() -> bool:
	var max_lvl: int = int(_sm_staff.call("get_max_staff_level"))
	for st: Dictionary in _sm_staff.call("get_all_staff"):
		if int(st.get("level", 1)) < max_lvl:
			return false
	return true


func _count_active_buildings() -> int:
	var cnt: int = 0
	for bd: BuildingData in _bm.call("get_all_buildings"):
		if bd.is_unlocked_and_active():
			cnt += 1
	return cnt


func _apply_gem_strategy(strategy: String, ticket_origins: Dictionary, day: int, minute_i: int, sess_min: int) -> int:
	var spent: int = 0
	var gems: int = int(_econ.call("get_balance", "gems"))

	var p_fest: int = _get_offer_price("buff_festival")
	var p_tea: int = _get_offer_price("buff_tea")
	var p_sak: int = _get_offer_price("buff_sakura")
	var p_t6: int = _get_ticket_price("ticket_gold_6h")
	var p_t3: int = _get_ticket_price("ticket_gold_3h")
	var p_t1: int = _get_ticket_price("ticket_gold_1h")
	var min_price: int = mini(mini(p_fest, p_tea), mini(p_sak, p_t1))
	if gems < min_price:
		return 0

	var want_buff: bool = (strategy == "buffs_only" or strategy == "hybrid")
	var want_ticket: bool = (strategy == "tickets_only" or strategy == "hybrid" or strategy == "hoard_tickets_burst")

	# FIX 1B: Dynamic offer pricing + fallback from Festival -> Tea -> Sakura + exact gem delta
	if want_buff and minute_i == 0:
		var gold_rem: float = float(_buff.call("get_remaining_seconds", "gold"))
		var heart_rem: float = float(_buff.call("get_remaining_seconds", "heart"))
		var sess_sec: float = float(sess_min * 60)
		var staff_done: bool = _are_all_staff_maxed()

		if not staff_done and gems >= p_fest and gold_rem < sess_sec and heart_rem < sess_sec:
			var g0: int = gems
			var rf: Dictionary = _shop.call("purchase_buff_offer", "buff_festival") as Dictionary
			if bool(rf.get("ok", false)):
				gems = int(_econ.call("get_balance", "gems"))
				spent += maxi(0, g0 - gems)
		elif gems >= p_tea and gold_rem < sess_sec:
			var g1: int = gems
			var rt: Dictionary = _shop.call("purchase_buff_offer", "buff_tea") as Dictionary
			if bool(rt.get("ok", false)):
				gems = int(_econ.call("get_balance", "gems"))
				spent += maxi(0, g1 - gems)
		elif not staff_done and gems >= p_sak and heart_rem < sess_sec:
			var g2: int = gems
			var rs: Dictionary = _shop.call("purchase_buff_offer", "buff_sakura") as Dictionary
			if bool(rs.get("ok", false)):
				gems = int(_econ.call("get_balance", "gems"))
				spent += maxi(0, g2 - gems)

	if want_ticket:
		var reserve_gems: int = maxi(p_fest, p_tea) * 2 if strategy == "hybrid" else 0
		var avail: int = gems - reserve_gems
		if avail >= p_t6:
			var g3: int = gems
			var r6: Dictionary = _shop.call("purchase_ticket", "ticket_gold_6h", 1) as Dictionary
			if bool(r6.get("ok", false)):
				gems = int(_econ.call("get_balance", "gems"))
				spent += maxi(0, g3 - gems)
				_push_ticket_origin(ticket_origins, "ticket_gold_6h", 1, "bought")
		elif avail >= p_t3 and strategy == "tickets_only":
			var g4: int = gems
			var r3: Dictionary = _shop.call("purchase_ticket", "ticket_gold_3h", 1) as Dictionary
			if bool(r3.get("ok", false)):
				gems = int(_econ.call("get_balance", "gems"))
				spent += maxi(0, g4 - gems)
				_push_ticket_origin(ticket_origins, "ticket_gold_3h", 1, "bought")
		elif avail >= p_t1 and strategy == "tickets_only" and day <= 2:
			var g5: int = gems
			var r1: Dictionary = _shop.call("purchase_ticket", "ticket_gold_1h", 1) as Dictionary
			if bool(r1.get("ok", false)):
				gems = int(_econ.call("get_balance", "gems"))
				spent += maxi(0, g5 - gems)
				_push_ticket_origin(ticket_origins, "ticket_gold_1h", 1, "bought")
	return spent


func _consume_available_tickets(ticket_origins: Dictionary) -> Dictionary:
	var count: int = 0
	var coins_ads: BigNumber = BigNumber.zero()
	var coins_bought: BigNumber = BigNumber.zero()
	var coins_chest: BigNumber = BigNumber.zero()
	var hearts_chest: BigNumber = BigNumber.zero()
	var hearts_bought: BigNumber = BigNumber.zero()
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
					if origin == "chest":
						hearts_chest = hearts_chest.add(rbn)
					else:
						hearts_bought = hearts_bought.add(rbn)
				else:
					if origin == "ads":
						coins_ads = coins_ads.add(rbn)
					elif origin == "chest":
						coins_chest = coins_chest.add(rbn)
					else:
						coins_bought = coins_bought.add(rbn)
	return {
		"count": count,
		"coins_ads": coins_ads,
		"coins_bought": coins_bought,
		"coins_chest": coins_chest,
		"hearts_chest": hearts_chest,
		"hearts_bought": hearts_bought,
	}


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

	for z: Dictionary in _rp.call("get_all_zones"):
		var zid: String = str(z.get("zone_id", ""))
		if not bool(z.get("unlocked", false)) and bool(z.get("can_unlock", false)):
			var c_pre: BigNumber = _econ.call("get_balance_bn", "coins") as BigNumber
			if bool(_rp.call("unlock_zone", zid)):
				c_spent = c_spent.add(c_pre.sub_clamped_zero(_econ.call("get_balance_bn", "coins") as BigNumber))
				if not milestones.has("z:" + zid):
					milestones["z:" + zid] = {"day": day, "active_min": active_min}

	for bd: BuildingData in _bm.call("get_all_buildings"):
		if bd.state == BuildingData.State.AVAILABLE and bool(_bm.call("can_construct", bd.building_id)):
			var c_pre2: BigNumber = _econ.call("get_balance_bn", "coins") as BigNumber
			if bool(_bm.call("start_construction", bd.building_id)):
				c_spent = c_spent.add(c_pre2.sub_clamped_zero(_econ.call("get_balance_bn", "coins") as BigNumber))
				if not milestones.has("b:" + bd.building_id):
					milestones["b:" + bd.building_id] = {"day": day, "active_min": active_min}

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


func _sum_src(src: Dictionary) -> BigNumber:
	var tot: BigNumber = BigNumber.zero()
	for v: Variant in src.values():
		if v is BigNumber:
			tot = tot.add(v as BigNumber)
	return tot


func _snapshot_metrics(src_coins: Dictionary, coins_spent: BigNumber, hearts_earned: BigNumber, hearts_spent: BigNumber, gems_earned: int, gems_spent: int, ads_watched: int, tickets_used: int, buff_sec: float, active_sec: float) -> Dictionary:
	var tot_coins: BigNumber = _sum_src(src_coins)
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
		"hearts_surplus": hearts_earned.sub_clamped_zero(hearts_spent),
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
	var tot: BigNumber = _sum_src(src)
	var out: Dictionary = {"total_bn": tot.clone()}
	for k: String in COIN_SRC_KEYS:
		var val: BigNumber = src[k] as BigNumber
		var pct: float = 0.0
		if tot.is_positive() and val.is_positive():
			pct = clampf(val.div(tot).to_float_clamped() * 100.0, 0.0, 100.0)
		out[k] = pct
	return out


func _snapshot_hearts(src_h: Dictionary, earned: BigNumber, spent: BigNumber) -> Dictionary:
	return {
		"earned": earned.to_float_clamped(),
		"spent": spent.to_float_clamped(),
		"surplus": earned.sub_clamped_zero(spent).to_float_clamped(),
		"services_base": (src_h["services_base"] as BigNumber).to_float_clamped(),
		"buff_bonus": (src_h["buff_bonus"] as BigNumber).to_float_clamped(),
		"ads": (src_h["ads"] as BigNumber).to_float_clamped(),
		"tickets_chest": (src_h["tickets_chest"] as BigNumber).to_float_clamped(),
		"tickets_bought": (src_h["tickets_bought"] as BigNumber).to_float_clamped(),
	}


func _median_bn(arr: Array) -> Dictionary:
	arr.sort_custom(func(a: BigNumber, b: BigNumber) -> bool: return a.lt(b))
	var mid: int = int(arr.size() / 2)
	return {"med": arr[mid] as BigNumber, "min": arr[0] as BigNumber, "max": arr[arr.size() - 1] as BigNumber}


func _median_f(arr: Array[float]) -> float:
	if arr.is_empty():
		return 0.0
	arr.sort()
	return arr[int(arr.size() / 2)]


func _mean_f(arr: Array[float]) -> float:
	if arr.is_empty():
		return 0.0
	var s: float = 0.0
	for v: float in arr:
		s += v
	return s / float(arr.size())


func _append_baseline_profile(pid: String, strat: String, runs: Array[Dictionary], baseline_rows: Array[String], summary_out: Dictionary) -> void:
	var n: int = runs.size()
	summary_out["baseline_corrected"][pid] = {}
	for cp: String in ["5m", "15m", "30m", "60m", "Day1", "Day3", "Day7", "Day14", "Day21", "Day30"]:
		var agg: Dictionary = _aggregate_checkpoint(runs, cp)
		if agg.is_empty():
			continue
		baseline_rows.append("%s,%s,%s,%d,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.1f" % [
			pid, strat, cp, n,
			agg["tc_med"], agg["tc_min"], agg["tc_max"], agg["cs_med"], agg["bal_med"],
			agg["bips_med"], agg["eips_med"], agg["he_med"], agg["hs_med"], agg["hsur_med"],
			agg["gems_earned"], agg["gems_spent"], agg["gems_rem"],
			agg["resort_lvl"], agg["buildings"], agg["total_b_lvls"], agg["total_staff_lvls"],
			agg["zones"], agg["guests_served"], agg["ads_watched"], agg["tickets_used"], agg["buff_uptime_pct"]
		])
		if cp in ["5m", "60m", "Day1", "Day7", "Day14", "Day21", "Day30"]:
			summary_out["baseline_corrected"][pid][cp] = agg

	# FIX 1C: Mean income breakdown across ALL 5 seeds (normalized to 100.0%)
	summary_out["income_breakdown_mean_5seeds"][pid] = {}
	for d_key: int in [1, 7, 14, 30]:
		var pct_means: Dictionary = {}
		var tot_bns: Array = []
		var pct_sum: float = 0.0
		for k: String in COIN_SRC_KEYS:
			var vals: Array[float] = []
			for r: Dictionary in runs:
				var bd: Dictionary = (r["breakdowns"] as Dictionary).get(d_key, {}) as Dictionary
				if not bd.is_empty():
					vals.append(float(bd.get(k, 0.0)))
			var m: float = _mean_f(vals)
			pct_means[k] = m
			pct_sum += m
		for r2: Dictionary in runs:
			var bd2: Dictionary = (r2["breakdowns"] as Dictionary).get(d_key, {}) as Dictionary
			if bd2.has("total_bn"):
				tot_bns.append(bd2["total_bn"])
		var norm: Dictionary = {"total_coins_med": (_median_bn(tot_bns)["med"] as BigNumber).format() if not tot_bns.is_empty() else "0", "aggregation": "mean_5_seeds"}
		for k2: String in COIN_SRC_KEYS:
			var scaled: float = (float(pct_means[k2]) / pct_sum) * 100.0 if pct_sum > 0.0 else 0.0
			norm[k2 + "_pct"] = snappedf(scaled, 0.1)
		summary_out["income_breakdown_mean_5seeds"][pid]["Day%d" % d_key] = norm

	# Section 5: Heart Economy detailed aggregation across all 5 seeds
	var staff_days: Array[float] = []
	for r3: Dictionary in runs:
		var sd: int = int(r3.get("staff_maxed_day", -1))
		if sd > 0:
			staff_days.append(float(sd))
	var h_out: Dictionary = {
		"staff_maxed_seeds": "%d/%d" % [staff_days.size(), n],
		"staff_maxed_day_med": int(_median_f(staff_days)) if not staff_days.is_empty() else -1,
	}
	for hd: int in [7, 14, 21, 30]:
		var hs_agg: Dictionary = {}
		for hk: String in ["earned", "spent", "surplus", "services_base", "buff_bonus", "ads", "tickets_chest", "tickets_bought"]:
			var harr: Array[float] = []
			for r4: Dictionary in runs:
				var hsnap: Dictionary = (r4["heart_snaps"] as Dictionary).get(hd, {}) as Dictionary
				if not hsnap.is_empty():
					harr.append(float(hsnap.get(hk, 0.0)))
			hs_agg[hk] = roundi(_median_f(harr))
		h_out["Day%d" % hd] = hs_agg
	summary_out["heart_economy"][pid] = h_out


func _append_shop_option_rows(opt_id: String, pid: String, runs: Array[Dictionary], out_rows: Array[String], out_dict: Dictionary) -> void:
	if not out_dict.has(opt_id):
		out_dict[opt_id] = {}
	out_dict[opt_id][pid] = {}
	for cp: String in ["Day1", "Day7", "Day14", "Day30"]:
		var agg: Dictionary = _aggregate_checkpoint(runs, cp)
		if agg.is_empty():
			continue
		out_rows.append("%s,%s,%s,%d,%s,%s,%s,%s,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.1f" % [
			opt_id, pid, cp, runs.size(),
			agg["tc_med"], agg["bips_med"], agg["he_med"], agg["hsur_med"],
			agg["gems_earned"], agg["gems_spent"], agg["gems_rem"],
			agg["buildings"], agg["total_b_lvls"], agg["total_staff_lvls"],
			agg["ads_watched"], agg["tickets_used"], agg["buff_uptime_pct"]
		])
		out_dict[opt_id][pid][cp] = agg


func _append_progression_rows(exp_id: String, pid: String, runs: Array[Dictionary], out_rows: Array[String], out_dict: Dictionary) -> void:
	if not out_dict.has(exp_id):
		out_dict[exp_id] = {}
	var d18_arr: Array[float] = []
	for r: Dictionary in runs:
		var d18: int = int(r.get("all_18_day", -1))
		if d18 > 0:
			d18_arr.append(float(d18))
	var d18_med: int = int(_median_f(d18_arr)) if not d18_arr.is_empty() else -1
	out_dict[exp_id][pid] = {"all_18_seeds": "%d/%d" % [d18_arr.size(), runs.size()], "all_18_day_med": d18_med, "milestones": {}}
	for cp: String in ["Day1", "Day3", "Day7", "Day14", "Day21", "Day30"]:
		var agg: Dictionary = _aggregate_checkpoint(runs, cp)
		if agg.is_empty():
			continue
		out_rows.append("%s,%s,%s,%d,%s,%s,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%d" % [
			exp_id, pid, cp, runs.size(),
			agg["tc_med"], agg["bips_med"], agg["resort_lvl"], agg["guests_served"],
			agg["zones"], agg["buildings"], agg["total_b_lvls"], agg["total_staff_lvls"], d18_med
		])
		out_dict[exp_id][pid][cp] = {
			"buildings": int(agg["buildings"]),
			"zones": int(agg["zones"]),
			"resort_lvl": int(agg["resort_lvl"]),
			"guests_served": int(agg["guests_served"]),
			"total_coins": agg["tc_med"],
			"base_ips": agg["bips_med"],
		}
	# Record exact unlock day per late-game building
	for bid_m: String in ["massage_house", "private_bath_2", "tea_house_2", "private_bath_3", "food_stall_2", "main_onsen_2", "souvenir_shop_2", "massage_house_2", "guest_house_2", "reception_2"]:
		var d_vals: Array[float] = []
		for r2: Dictionary in runs:
			var ms: Dictionary = r2["milestones"] as Dictionary
			if ms.has("b:" + bid_m):
				d_vals.append(float((ms["b:" + bid_m] as Dictionary)["day"]))
		out_dict[exp_id][pid]["milestones"][bid_m] = int(_median_f(d_vals)) if not d_vals.is_empty() else -1


func _aggregate_checkpoint(runs: Array[Dictionary], cp: String) -> Dictionary:
	var tc_arr: Array = []
	var cs_arr: Array = []
	var bal_arr: Array = []
	var bips_arr: Array = []
	var eips_arr: Array = []
	var he_arr: Array = []
	var hs_arr: Array = []
	var hsur_arr: Array = []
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
		hsur_arr.append(s["hearts_surplus"])
		for nk2: String in num_keys:
			(nums[nk2] as Array[float]).append(float(s[nk2]))
	if tc_arr.is_empty():
		return {}
	var tc_m: Dictionary = _median_bn(tc_arr)
	var out: Dictionary = {
		"tc_med": (tc_m["med"] as BigNumber).format(),
		"tc_min": (tc_m["min"] as BigNumber).format(),
		"tc_max": (tc_m["max"] as BigNumber).format(),
		"cs_med": (_median_bn(cs_arr)["med"] as BigNumber).format(),
		"bal_med": (_median_bn(bal_arr)["med"] as BigNumber).format(),
		"bips_med": (_median_bn(bips_arr)["med"] as BigNumber).format_rate(),
		"eips_med": (_median_bn(eips_arr)["med"] as BigNumber).format_rate(),
		"he_med": (_median_bn(he_arr)["med"] as BigNumber).format(),
		"hs_med": (_median_bn(hs_arr)["med"] as BigNumber).format(),
		"hsur_med": (_median_bn(hsur_arr)["med"] as BigNumber).format(),
	}
	for nk3: String in num_keys:
		out[nk3] = _median_f(nums[nk3])
	return out


func _load_json(path: String) -> Dictionary:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt: String = f.get_as_text()
	f.close()
	var j := JSON.new()
	if j.parse(txt) == OK and j.data is Dictionary:
		return j.data as Dictionary
	return {}


func _write_lines(res_path: String, lines: Array[String]) -> void:
	_write_text(ProjectSettings.globalize_path(res_path), "\n".join(lines) + "\n")


func _write_text(abs_path: String, content: String) -> void:
	var f: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
	if f != null:
		f.store_string(content)
		f.close()
