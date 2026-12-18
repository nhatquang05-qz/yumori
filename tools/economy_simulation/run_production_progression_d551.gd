extends SceneTree

## Yumori D5.5.1 — Production Progression Verification Simulator
## Runs strictly against LIVE production res://data/*.json (D3-v1 EXP1 progression + Option B2 Shop).
## ZERO overrides. Preserves D5.4.6 & D5.4.7 historical files untouched.
## Simulates 6 profiles x 5 seeds (101..505) through Day 30 (and Day 45 for Casual Free).

const PROFILES_PATH: String = "res://tools/economy_simulation/profiles.json"
const OUT_DIR: String = "res://docs/balance/D5.5.1"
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
		_gm.set("is_initialized", false)
	var am: Node = root.get_node_or_null("AudioManager")
	if am != null:
		am.set("_tearing_down", true)
		am.set("_is_background_paused", true)

	_cfg = _load_json(PROFILES_PATH)
	_base_start_unix = int(_cfg.get("base_start_unix_utc", 1797552000))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	var seeds: Array = _cfg.get("seeds", [101, 202, 303, 404, 505]) as Array
	var profiles: Array = _cfg.get("profiles", []) as Array

	var prog_rows: Array[String] = [
		"profile_id,checkpoint,seeds_n,total_coins_med,base_ips_med,resort_lvl_med,guests_served_med,zones_med,buildings_med,total_b_lvls_med,staff_lvls_med,all_18_day_med,buff_uptime_pct_med"
	]
	var ms_rows: Array[String] = [
		"profile_id,milestone_type,milestone_id,unlocked_seeds,median_day,median_active_min"
	]

	for raw_p: Variant in profiles:
		var prof: Dictionary = raw_p as Dictionary
		var pid: String = str(prof.get("id", ""))
		var max_days: int = 45 if pid == "A_CASUAL_FREE" else 30
		var runs: Array[Dictionary] = []
		for raw_s: Variant in seeds:
			runs.append(_simulate_days(prof, int(raw_s), str(prof.get("gem_strategy", "hybrid")), max_days))
		_append_outputs(pid, runs, max_days, prog_rows, ms_rows)
		printerr("[SIM-D551] Production %s (%dd, 5 seeds) done (%dms)" % [pid, max_days, Time.get_ticks_msec()])

	_write_lines(OUT_DIR + "/production_progression.csv", prog_rows)
	_write_lines(OUT_DIR + "/unlock_milestones.csv", ms_rows)
	printerr("[SIM-D551] ALL DONE in %dms. Wrote CSVs to %s" % [Time.get_ticks_msec(), OUT_DIR])
	quit(0)


func _reset_production(first_session_unix: int) -> void:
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


func _simulate_days(prof: Dictionary, seed_val: int, gem_strategy: String, max_days: int) -> Dictionary:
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

	var first_session_unix: int = _base_start_unix + int(sess_hours[0]) * 3600
	_reset_production(first_session_unix)

	var total_coins: BigNumber = BigNumber.zero()
	var buff_active_sec_total: float = 0.0
	var active_sec_total: float = 0.0
	var all_18_day: int = -1
	var has_completed_first_session: bool = false
	var last_session_end_unix: int = first_session_unix
	var milestones: Dictionary = {}
	var checkpoints: Dictionary = {}

	for bd0: BuildingData in _bm.call("get_all_buildings"):
		if bd0.is_unlocked_and_active():
			milestones["b:" + bd0.building_id] = {"day": 0, "active_min": 0.0}
	for z0: Dictionary in _rp.call("get_all_zones"):
		if bool(z0.get("unlocked", false)):
			milestones["z:" + str(z0.get("zone_id", ""))] = {"day": 0, "active_min": 0.0}

	var cp_days: Array[int] = [1, 3, 7, 14, 21, 30]
	if max_days > 30:
		cp_days.append(35)
		cp_days.append(45)

	for day: int in range(1, max_days + 1):
		var day_start_unix: int = _base_start_unix + (day - 1) * 86400
		var day_key: String = Time.get_date_string_from_unix_time(day_start_unix)
		_qm.set("current_day_key", "")
		_qm.call("ensure_daily_quests", day_key)
		_qm.set("current_day_key", str(_qm.call("get_today_day_key")))
		var day_ads_used: Dictionary = {"gold": 0, "hearts": 0, "gems": 0, "ticket": 0}

		for s_idx: int in range(sess_hours.size()):
			var sess_start_unix: int = day_start_unix + int(sess_hours[s_idx]) * 3600
			_shop.set("clock_override_unix", sess_start_unix)

			if has_completed_first_session and sess_start_unix > last_session_end_unix + 60:
				_off.set("last_active_unix", last_session_end_unix)
				_off.set("pending_summary", {})
				var off_sum: Dictionary = _off.call("evaluate_offline_progress", sess_start_unix) as Dictionary
				if bool(off_sum.get("eligible", false)):
					var off_bn: BigNumber = BigNumber.from_dict(off_sum.get("estimated_coins_bn", {}) as Dictionary)
					if _off.call("claim_offline_rewards", false):
						total_coins = total_coins.add(off_bn)

			var step_min: int = 1 if day == 1 else 5
			var step_sec: float = float(step_min * 60)
			var minute_i: int = 0
			while minute_i < sess_min:
				var cur_unix: int = sess_start_unix + minute_i * 60
				_shop.set("clock_override_unix", cur_unix)

				if not bool(_tut.call("is_completed")) and active_sec_total >= 120.0:
					_tut.call("skip_tutorial")

				if use_shop and claim_chest and bool(_shop.call("has_claimable_starter_chest")):
					_shop.call("claim_starter_chest")

				if use_shop and claim_free and bool(_shop.call("has_claimable_free_gift")):
					var fg_pre: BigNumber = _econ.call("get_balance_bn", "coins") as BigNumber
					var fg_res: Dictionary = _shop.call("claim_free_gift", "gift_daily_free") as Dictionary
					if bool(fg_res.get("ok", false)):
						total_coins = total_coins.add((_econ.call("get_balance_bn", "coins") as BigNumber).sub_clamped_zero(fg_pre))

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
								var req: Dictionary = _shop.call("request_ad_reward", arid) as Dictionary
								if bool(req.get("ok", false)):
									_mock_prov.complete_current_ad()
									day_ads_used[akey] = int(day_ads_used[akey]) + 1
									if akey == "gold":
										total_coins = total_coins.add((_econ.call("get_balance_bn", "coins") as BigNumber).sub_clamped_zero(c_pre))

				if use_shop and gem_strategy != "hoard":
					_apply_gem_strategy(gem_strategy, day, minute_i, sess_min)

				if use_shop:
					var snap: Dictionary = _shop.call("get_inventory_snapshot") as Dictionary
					for raw_tid: Variant in snap.keys():
						var tid: String = str(raw_tid)
						for _q: int in range(int(snap[raw_tid])):
							var res_t: Dictionary = _shop.call("use_ticket", tid, 1) as Dictionary
							if bool(res_t.get("ok", false)) and str(res_t.get("resource_type", "coins")) == "coins":
								total_coins = total_coins.add(res_t.get("reward_bn", BigNumber.zero()) as BigNumber)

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
				var total_idle_step: BigNumber = base_ips.mul_float(eff_sec_step)
				if total_idle_step.is_positive():
					_econ._balances_bn["coins"] = (_econ.call("get_balance_bn", "coins") as BigNumber).add(total_idle_step)
					_econ._total_earned_bn = (_econ.get("_total_earned_bn") as BigNumber).add(total_idle_step)
					total_coins = total_coins.add(total_idle_step)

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
				var min_eff_coins: BigNumber = base_rev_sum.mul_float(svc_scale * gold_mult)
				var min_base_hearts: BigNumber = base_hearts_sum.mul_float(svc_scale)
				var min_eff_hearts: BigNumber = min_base_hearts.mul_float(heart_mult)
				if min_eff_coins.is_positive():
					_econ._balances_bn["coins"] = (_econ.call("get_balance_bn", "coins") as BigNumber).add(min_eff_coins)
					_econ._total_earned_bn = (_econ.get("_total_earned_bn") as BigNumber).add(min_eff_coins)
					total_coins = total_coins.add(min_eff_coins)
				if min_eff_hearts.is_positive():
					_econ._balances_bn["hearts"] = (_econ.call("get_balance_bn", "hearts") as BigNumber).add(min_eff_hearts)
				_shop.call("record_service_hearts_for_test", min_base_hearts, step_sec)
				_econ.stats.total_guests_served += svc_count
				var exp_per_svc: int = int((_rp.balance.config.get("resort_progression", {}) as Dictionary).get("exp_rewards", {}).get("service_completed", 5))
				_rp.call("add_exp", svc_count * exp_per_svc)
				var sample_sid: String = active_facs[rng.randi() % n_fac] if not active_facs.is_empty() else "service_reception"
				_qm.call("notify_event", "service_completed", {"service_id": sample_sid, "amount": svc_count})
				var c_int_min: int = min_eff_coins.to_int_clamped()
				if c_int_min > 0:
					_qm.call("notify_event", "coins_earned", {"amount": c_int_min})
				if int(_col.call("get_discovered_count")) < SPECIES_LIST.size():
					var visits_min: int = maxi(1, svc_count / 4)
					var max_sp: int = mini(SPECIES_LIST.size(), 6 + int(_rp.get("resort_level")) * 2)
					for _vi: int in range(visits_min):
						_col.call("record_animal_visit", SPECIES_LIST[rng.randi() % max_sp])

				total_coins = total_coins.add(_claim_quests_and_collection(day_key))
				_spend_progression(day, active_sec_total / 60.0, milestones)

				if all_18_day < 0 and _count_active_buildings() >= 18:
					all_18_day = day

				active_sec_total += step_sec
				minute_i += step_min

			last_session_end_unix = sess_start_unix + sess_min * 60
			has_completed_first_session = true
			_off.call("record_activity", last_session_end_unix)

		if day in cp_days:
			checkpoints["Day%d" % day] = _snapshot(total_coins, buff_active_sec_total, active_sec_total)

	return {"checkpoints": checkpoints, "milestones": milestones, "all_18_day": all_18_day}


func _apply_gem_strategy(strategy: String, day: int, minute_i: int, sess_min: int) -> void:
	var gems: int = int(_econ.call("get_balance", "gems"))
	var p_fest: int = int((_shop._offer_defs_by_id.get("buff_festival", {}) as Dictionary).get("price_gems", 999))
	var p_tea: int = int((_shop._offer_defs_by_id.get("buff_tea", {}) as Dictionary).get("price_gems", 999))
	var p_sak: int = int((_shop._offer_defs_by_id.get("buff_sakura", {}) as Dictionary).get("price_gems", 999))
	var p_t6: int = int((_shop._catalog_by_id.get("ticket_gold_6h", {}) as Dictionary).get("price_gems", 999))
	if gems < mini(mini(p_fest, p_tea), p_sak):
		return
	if (strategy == "buffs_only" or strategy == "hybrid") and minute_i == 0:
		var gold_rem: float = float(_buff.call("get_remaining_seconds", "gold"))
		var heart_rem: float = float(_buff.call("get_remaining_seconds", "heart"))
		var sess_sec: float = float(sess_min * 60)
		var staff_done: bool = _are_all_staff_maxed()
		if not staff_done and gems >= p_fest and gold_rem < sess_sec and heart_rem < sess_sec:
			_shop.call("purchase_buff_offer", "buff_festival")
		elif gems >= p_tea and gold_rem < sess_sec:
			_shop.call("purchase_buff_offer", "buff_tea")
		elif not staff_done and gems >= p_sak and heart_rem < sess_sec:
			_shop.call("purchase_buff_offer", "buff_sakura")
		gems = int(_econ.call("get_balance", "gems"))
	if strategy == "hybrid":
		var reserve_gems: int = maxi(p_fest, p_tea) * 2
		if gems - reserve_gems >= p_t6:
			_shop.call("purchase_ticket", "ticket_gold_6h", 1)


func _claim_quests_and_collection(sim_day_key: String) -> BigNumber:
	var gained: BigNumber = BigNumber.zero()
	var today_key: String = str(_qm.call("get_today_day_key"))
	for pair: Array in [
		["daily", _qm.call("get_daily_quests") as Array],
		["progression", _qm.call("get_progression_quests") as Array],
		["achievement", _qm.call("get_achievements") as Array],
	]:
		var cat: String = str(pair[0])
		for raw_q: Variant in (pair[1] as Array):
			if raw_q is Dictionary:
				var qd: Dictionary = raw_q as Dictionary
				if bool(qd.get("completed", false)) and not bool(qd.get("claimed", false)):
					var c_pre: BigNumber = _econ.call("get_balance_bn", "coins") as BigNumber
					if cat == "daily":
						_qm.set("current_day_key", sim_day_key)
					var ok: bool = bool(_qm.call("claim_reward", cat, str(qd.get("id", ""))))
					if cat == "daily":
						_qm.set("current_day_key", today_key)
					if ok:
						gained = gained.add((_econ.call("get_balance_bn", "coins") as BigNumber).sub_clamped_zero(c_pre))
	for raw_e: Variant in (_col.call("get_all_collection_entries") as Array):
		if raw_e is Dictionary:
			var ed: Dictionary = raw_e as Dictionary
			if bool(ed.get("discovered", false)) and not bool(ed.get("reward_claimed", false)):
				var c_pre2: BigNumber = _econ.call("get_balance_bn", "coins") as BigNumber
				if bool(_col.call("claim_discovery_reward", str(ed.get("species_id", "")))):
					gained = gained.add((_econ.call("get_balance_bn", "coins") as BigNumber).sub_clamped_zero(c_pre2))
	return gained


func _spend_progression(day: int, active_min: float, milestones: Dictionary) -> void:
	for z: Dictionary in _rp.call("get_all_zones"):
		var zid: String = str(z.get("zone_id", ""))
		if not bool(z.get("unlocked", false)) and bool(z.get("can_unlock", false)):
			if bool(_rp.call("unlock_zone", zid)) and not milestones.has("z:" + zid):
				milestones["z:" + zid] = {"day": day, "active_min": active_min}
	for bd: BuildingData in _bm.call("get_all_buildings"):
		if bd.state == BuildingData.State.AVAILABLE and bool(_bm.call("can_construct", bd.building_id)):
			if bool(_bm.call("start_construction", bd.building_id)) and not milestones.has("b:" + bd.building_id):
				milestones["b:" + bd.building_id] = {"day": day, "active_min": active_min}
	for _u: int in range(4):
		var q: Dictionary = _bm.call("get_quick_upgrade_quote") as Dictionary
		if not bool(q.get("valid", false)) or not bool(q.get("can_afford", false)):
			break
		if int(_bm.call("upgrade_bulk", str(q.get("building_id", "")), "MAX")) <= 0:
			break
	for st: Dictionary in _sm_staff.call("get_all_staff"):
		var sid: String = str(st.get("staff_id", st.get("id", "")))
		if not sid.is_empty() and bool(_sm_staff.call("can_upgrade_staff", sid)):
			_sm_staff.call("upgrade_staff", sid)


func _are_all_staff_maxed() -> bool:
	var max_lvl: int = int(_sm_staff.call("get_max_staff_level"))
	for st: Dictionary in _sm_staff.call("get_all_staff"):
		if int(st.get("level", 1)) < max_lvl:
			return false
	return true


func _count_active_buildings() -> int:
	var c: int = 0
	for bd: BuildingData in _bm.call("get_all_buildings"):
		if bd.is_unlocked_and_active():
			c += 1
	return c


func _get_active_service_ids() -> Array[String]:
	var out: Array[String] = []
	for bd: BuildingData in _bm.call("get_all_buildings"):
		if bd.is_unlocked_and_active() and not bd.service_point_id.is_empty():
			out.append(bd.service_point_id)
	return out


func _snapshot(tot_coins: BigNumber, buff_sec: float, active_sec: float) -> Dictionary:
	var b_cnt: int = 0
	var b_lvls: int = 0
	for bd: BuildingData in _bm.call("get_all_buildings"):
		if bd.is_unlocked_and_active():
			b_cnt += 1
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
		"base_ips": (_econ.call("get_income_per_second_bn") as BigNumber).clone(),
		"resort_lvl": float(int(_rp.get("resort_level"))),
		"guests_served": float(int(_econ.stats.total_guests_served)),
		"zones": float(z_cnt),
		"buildings": float(b_cnt),
		"total_b_lvls": float(b_lvls),
		"staff_lvls": float(s_lvls),
		"buff_uptime_pct": (buff_sec / maxf(1.0, active_sec)) * 100.0,
	}


func _median_bn(arr: Array) -> BigNumber:
	arr.sort_custom(func(a: BigNumber, b: BigNumber) -> bool: return a.lt(b))
	return arr[int(arr.size() / 2)] as BigNumber


func _median_f(arr: Array[float]) -> float:
	if arr.is_empty():
		return 0.0
	arr.sort()
	return arr[int(arr.size() / 2)]


func _append_outputs(pid: String, runs: Array[Dictionary], max_days: int, prog_rows: Array[String], ms_rows: Array[String]) -> void:
	var d18_arr: Array[float] = []
	for r: Dictionary in runs:
		var d18: int = int(r.get("all_18_day", -1))
		if d18 > 0:
			d18_arr.append(float(d18))
	var d18_med: int = int(_median_f(d18_arr)) if not d18_arr.is_empty() else -1
	var cps: Array[String] = ["Day1", "Day3", "Day7", "Day14", "Day21", "Day30"]
	if max_days > 30:
		cps.append("Day35")
		cps.append("Day45")
	for cp: String in cps:
		var tc: Array = []
		var ips: Array = []
		var nums: Dictionary = {"resort_lvl": [] as Array[float], "guests_served": [] as Array[float], "zones": [] as Array[float], "buildings": [] as Array[float], "total_b_lvls": [] as Array[float], "staff_lvls": [] as Array[float], "buff_uptime_pct": [] as Array[float]}
		for r2: Dictionary in runs:
			var cpm: Dictionary = r2["checkpoints"] as Dictionary
			if not cpm.has(cp):
				continue
			var s: Dictionary = cpm[cp] as Dictionary
			tc.append(s["total_coins"])
			ips.append(s["base_ips"])
			for nk: String in nums.keys():
				(nums[nk] as Array[float]).append(float(s[nk]))
		if tc.is_empty():
			continue
		prog_rows.append("%s,%s,%d,%s,%s,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%d,%.1f" % [
			pid, cp, runs.size(), _median_bn(tc).format(), _median_bn(ips).format_rate(),
			_median_f(nums["resort_lvl"]), _median_f(nums["guests_served"]),
			_median_f(nums["zones"]), _median_f(nums["buildings"]),
			_median_f(nums["total_b_lvls"]), _median_f(nums["staff_lvls"]),
			d18_med, _median_f(nums["buff_uptime_pct"])
		])

	var mkeys: Dictionary = {}
	for r3: Dictionary in runs:
		for mk: Variant in (r3["milestones"] as Dictionary).keys():
			mkeys[str(mk)] = true
	var sorted_mk: Array = mkeys.keys()
	sorted_mk.sort()
	for mk2: String in sorted_mk:
		var ds: Array[float] = []
		var ms: Array[float] = []
		for r4: Dictionary in runs:
			var mm: Dictionary = r4["milestones"] as Dictionary
			if mm.has(mk2):
				ds.append(float((mm[mk2] as Dictionary)["day"]))
				ms.append(float((mm[mk2] as Dictionary)["active_min"]))
		var parts: PackedStringArray = mk2.split(":", false, 1)
		ms_rows.append("%s,%s,%s,%d/%d,%.0f,%.1f" % [
			pid, "building" if parts[0] == "b" else "zone", parts[1], ds.size(), runs.size(), _median_f(ds), _median_f(ms)
		])


func _load_json(path: String) -> Dictionary:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var j := JSON.new()
	var ok: Error = j.parse(f.get_as_text())
	f.close()
	return j.data as Dictionary if (ok == OK and j.data is Dictionary) else {}


func _write_lines(res_path: String, lines: Array[String]) -> void:
	var f: FileAccess = FileAccess.open(ProjectSettings.globalize_path(res_path), FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines) + "\n")
		f.close()
