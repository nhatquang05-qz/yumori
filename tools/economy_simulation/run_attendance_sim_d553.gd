extends SceneTree

## Yumori D5.5.3 — Attendance Stamp Book Economy Simulation (OFF vs ON, 5 seeds)
## Reuses live production rules (D3-v1 + EXP1 + Shop B2 + Staff Mastery ON).
## Writes strictly to res://docs/balance/D5.5.3/.
## Compares B_REGULAR_FREE and D_ACTIVE_ADS over 30 days on seeds [101, 202, 303, 404, 505].

const PROFILES_PATH: String = "res://tools/economy_simulation/profiles.json"
const OUT_DIR: String = "res://docs/balance/D5.5.3"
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
var _att: Node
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
	_att = root.get_node_or_null("AttendanceManager")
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
	var seeds: Array = _cfg.get("seeds", [101, 202, 303, 404, 505]) as Array
	var prof_by_id: Dictionary = {}
	for raw_p: Variant in (_cfg.get("profiles", []) as Array):
		var pd: Dictionary = raw_p as Dictionary
		prof_by_id[str(pd.get("id", ""))] = pd

	_run_comparison(prof_by_id, seeds)


func _run_comparison(prof_by_id: Dictionary, seeds: Array) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var rows: Array[String] = [
		"profile_id,mode,checkpoint,seeds_n,hearts_earned_med,hearts_surplus_med,gems_earned_med,gems_balance_med,tickets_remaining_med,mastery_ranks_med,first_rank1_day_med,all_18_day_med"
	]

	for pid: String in ["B_REGULAR_FREE", "D_ACTIVE_ADS"]:
		var prof: Dictionary = prof_by_id[pid] as Dictionary
		for att_on: bool in [false, true]:
			var mode_lbl: String = "ATTENDANCE_ON" if att_on else "ATTENDANCE_OFF"
			var runs: Array[Dictionary] = []
			for raw_s: Variant in seeds:
				runs.append(_simulate(prof, int(raw_s), 30, att_on))
			_append_rows(pid, mode_lbl, runs, rows)
			printerr("[SIM-D553] %s %s (30d) done (%dms)" % [pid, mode_lbl, Time.get_ticks_msec()])

	_write_lines(OUT_DIR + "/attendance_sim_comparison.csv", rows)
	printerr("[SIM-D553] ALL DONE in %dms" % Time.get_ticks_msec())
	quit(0)


func _reset_prod(first_session_unix: int) -> void:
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
	_sm_staff.call("load_mastery_config")
	_col.call("reset_to_defaults")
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
	_shop.set("_highest_seen_unix", 0)
	_shop.set("clock_override_unix", first_session_unix)
	_shop.call("load_from_save", {"state": {}})
	_shop.call("reset_heart_samples")
	_att.call("load_config")
	_att.call("load_from_save", {"state": {}})
	_qm.call("reset_to_defaults", Time.get_date_string_from_unix_time(first_session_unix))


func _simulate(prof: Dictionary, seed_val: int, max_days: int, attendance_enabled: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var use_shop: bool = bool(prof.get("use_shop", true))
	var claim_chest: bool = bool(prof.get("claim_starter_chest", true))
	var claim_free: bool = bool(prof.get("claim_free_gifts", true))
	var ads_quota: Dictionary = prof.get("ads_per_day", {}) as Dictionary
	var sess_hours: Array = prof.get("session_hours_utc", [8, 14, 20]) as Array
	var sess_min: int = int(prof.get("session_minutes", 10))
	var gem_strategy: String = str(prof.get("gem_strategy", "hybrid"))
	var th_cfg: Dictionary = _cfg.get("runtime_throughput_calibration", {}) as Dictionary
	var ref_fac: float = float(th_cfg.get("reference_active_facilities", 7.0))
	var ref_spm: float = float(th_cfg.get("reference_services_per_min", 21.5))
	var max_spm: float = float(th_cfg.get("max_services_per_min", 38.0))

	var first_session_unix: int = _base_start_unix + int(sess_hours[0]) * 3600
	_reset_prod(first_session_unix)

	var hearts_earned: BigNumber = BigNumber.zero()
	var gems_earned: int = int(_econ.call("get_balance", "gems"))
	var active_sec_total: float = 0.0
	var first_rank1_day: int = -1
	var all_18_day: int = -1
	var has_completed_first_session: bool = false
	var last_session_end_unix: int = first_session_unix
	var checkpoints: Dictionary = {}
	var cp_days: Array[int] = [7, 14, 21, 30]

	for day: int in range(1, max_days + 1):
		var day_start_unix: int = _base_start_unix + (day - 1) * 86400
		var day_key: String = Time.get_date_string_from_unix_time(day_start_unix)
		_shop.set("clock_override_unix", day_start_unix)
		_qm.call("ensure_daily_quests", day_key)
		var day_ads_used: Dictionary = {"gold": 0, "hearts": 0, "gems": 0, "ticket": 0}

		for s_idx: int in range(sess_hours.size()):
			var sess_start_unix: int = day_start_unix + int(sess_hours[s_idx]) * 3600
			_shop.set("clock_override_unix", sess_start_unix)

			if has_completed_first_session and sess_start_unix > last_session_end_unix + 60:
				_off.set("last_active_unix", last_session_end_unix)
				_off.set("pending_summary", {})
				var off_sum: Dictionary = _off.call("evaluate_offline_progress", sess_start_unix) as Dictionary
				if bool(off_sum.get("eligible", false)):
					_off.call("claim_offline_rewards", false)

			var step_min: int = 1 if day == 1 else 5
			var step_sec: float = float(step_min * 60)
			var minute_i: int = 0
			while minute_i < sess_min:
				var cur_unix: int = sess_start_unix + minute_i * 60
				_shop.set("clock_override_unix", cur_unix)

				if not bool(_tut.call("is_completed")) and active_sec_total >= 120.0:
					_tut.call("skip_tutorial")

				# D5.5.3 Attendance claim (once per UTC day when enabled)
				if attendance_enabled and bool(_att.call("has_claimable_stamp")):
					var h_pre_a: BigNumber = _econ.call("get_balance_bn", "hearts") as BigNumber
					var g_pre_a: int = int(_econ.call("get_balance", "gems"))
					var a_res: Dictionary = _att.call("claim_today") as Dictionary
					if bool(a_res.get("ok", false)):
						hearts_earned = hearts_earned.add((_econ.call("get_balance_bn", "hearts") as BigNumber).sub_clamped_zero(h_pre_a))
						gems_earned += maxi(0, int(_econ.call("get_balance", "gems")) - g_pre_a)

				if use_shop and claim_chest and bool(_shop.call("has_claimable_starter_chest")):
					var g_pre_c: int = int(_econ.call("get_balance", "gems"))
					_shop.call("claim_starter_chest")
					gems_earned += maxi(0, int(_econ.call("get_balance", "gems")) - g_pre_c)

				if use_shop and claim_free and bool(_shop.call("has_claimable_free_gift")):
					_shop.call("claim_free_gift", "gift_daily_free")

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
								var h_pre: BigNumber = _econ.call("get_balance_bn", "hearts") as BigNumber
								var g_pre: int = int(_econ.call("get_balance", "gems"))
								if bool((_shop.call("request_ad_reward", arid) as Dictionary).get("ok", false)):
									_mock_prov.complete_current_ad()
									day_ads_used[akey] = int(day_ads_used[akey]) + 1
									if akey == "hearts":
										hearts_earned = hearts_earned.add((_econ.call("get_balance_bn", "hearts") as BigNumber).sub_clamped_zero(h_pre))
									elif akey == "gems":
										gems_earned += maxi(0, int(_econ.call("get_balance", "gems")) - g_pre)

				if use_shop and gem_strategy != "hoard":
					_apply_gem_strategy(gem_strategy, minute_i, sess_min)

				if use_shop:
					var snap: Dictionary = _shop.call("get_inventory_snapshot") as Dictionary
					for raw_tid: Variant in snap.keys():
						var tid: String = str(raw_tid)
						for _q: int in range(int(snap[raw_tid])):
							var res_t: Dictionary = _shop.call("use_ticket", tid, 1) as Dictionary
							if bool(res_t.get("ok", false)):
								var rbn: BigNumber = res_t.get("reward_bn", BigNumber.zero()) as BigNumber
								if str(res_t.get("resource_type", "coins")) == "hearts":
									hearts_earned = hearts_earned.add(rbn)

				var active_facs: Array[String] = _get_active_service_ids()
				var fac_ratio: float = clampf(float(active_facs.size()) / maxf(1.0, ref_fac), 0.35, 2.2)
				var spm: float = minf(max_spm, ref_spm * sqrt(fac_ratio))
				var svc_count: int = maxi(1, roundi(spm * float(step_min) * rng.randf_range(0.92, 1.08)))

				var base_ips: BigNumber = _econ.call("get_income_per_second_bn") as BigNumber
				var gold_rem_before: float = float(_buff.call("get_remaining_seconds", "gold"))
				var heart_rem_before: float = float(_buff.call("get_remaining_seconds", "heart"))
				_buff.call("advance_active_playtime", step_sec)
				var eff_sec_step: float = float(_buff.call("consume_gold_effective_seconds", step_sec))
				var total_idle_step: BigNumber = base_ips.mul_float(eff_sec_step)
				if total_idle_step.is_positive():
					_econ._balances_bn["coins"] = (_econ.call("get_balance_bn", "coins") as BigNumber).add(total_idle_step)
					_econ._total_earned_bn = (_econ.get("_total_earned_bn") as BigNumber).add(total_idle_step)

				var gold_mult: float = 1.0 + clampf(gold_rem_before / step_sec, 0.0, 1.0)
				var heart_mult: float = 1.0 + clampf(heart_rem_before / step_sec, 0.0, 1.0)
				var n_fac: int = maxi(1, active_facs.size())
				var eff_rev_sum: BigNumber = BigNumber.zero()
				var base_hearts_sum: BigNumber = BigNumber.zero()
				for sid_f: String in active_facs:
					var br: BigNumber = _econ.call("get_service_revenue_bn", sid_f) as BigNumber
					if br.is_positive():
						var mpct: float = float(_sm_staff.call("get_service_mastery_bonus_pct", sid_f))
						var f_coins: BigNumber = br.mul_float((1.0 + mpct / 100.0) * gold_mult)
						eff_rev_sum = eff_rev_sum.add(f_coins)
						base_hearts_sum = base_hearts_sum.add(_econ.call("satisfaction_for", sid_f, br) as BigNumber)
				var svc_scale: float = float(svc_count) / float(n_fac)
				var min_eff_coins: BigNumber = eff_rev_sum.mul_float(svc_scale)
				var min_base_hearts: BigNumber = base_hearts_sum.mul_float(svc_scale)
				var min_eff_hearts: BigNumber = min_base_hearts.mul_float(heart_mult)
				if min_eff_coins.is_positive():
					_econ._balances_bn["coins"] = (_econ.call("get_balance_bn", "coins") as BigNumber).add(min_eff_coins)
					_econ._total_earned_bn = (_econ.get("_total_earned_bn") as BigNumber).add(min_eff_coins)
				if min_eff_hearts.is_positive():
					_econ._balances_bn["hearts"] = (_econ.call("get_balance_bn", "hearts") as BigNumber).add(min_eff_hearts)
					hearts_earned = hearts_earned.add(min_eff_hearts)
				_shop.call("record_service_hearts_for_test", min_base_hearts, step_sec)
				_econ.stats.total_guests_served += svc_count
				var exp_per_svc: int = int((_rp.balance.config.get("resort_progression", {}) as Dictionary).get("exp_rewards", {}).get("service_completed", 5))
				_rp.call("add_exp", svc_count * exp_per_svc)
				_record_services(active_facs, svc_count, rng, min_eff_coins)
				var c_int_min: int = min_eff_coins.to_int_clamped()
				if c_int_min > 0:
					_qm.call("notify_event", "coins_earned", {"amount": c_int_min})
				if int(_col.call("get_discovered_count")) < SPECIES_LIST.size():
					var visits_min: int = maxi(1, svc_count / 4)
					var max_sp: int = mini(SPECIES_LIST.size(), 6 + int(_rp.get("resort_level")) * 2)
					for _vi: int in range(visits_min):
						_col.call("record_animal_visit", SPECIES_LIST[rng.randi() % max_sp])

				gems_earned += _claim_quests_and_collection_gems()
				_spend_all()
				_after_spending(day)

				if first_rank1_day < 0 and int((_sm_staff.call("get_mastery_collection_progress") as Dictionary).get("earned", 0)) > 0:
					first_rank1_day = day
				if all_18_day < 0 and _count_active_buildings() >= 18:
					all_18_day = day

				active_sec_total += step_sec
				minute_i += step_min

			last_session_end_unix = sess_start_unix + sess_min * 60
			has_completed_first_session = true
			_off.call("record_activity", last_session_end_unix)

		if day in cp_days:
			var prog_m: Dictionary = _sm_staff.call("get_mastery_collection_progress") as Dictionary
			var inv_snap: Dictionary = _shop.call("get_inventory_snapshot") as Dictionary
			var rem_t: int = 0
			for v: Variant in inv_snap.values():
				rem_t += int(v)
			checkpoints["Day%d" % day] = {
				"hearts_earned": hearts_earned.to_float_clamped(),
				"hearts_surplus": (_econ.call("get_balance_bn", "hearts") as BigNumber).to_float_clamped(),
				"gems_earned": float(gems_earned),
				"gems_balance": float(int(_econ.call("get_balance", "gems"))),
				"tickets_remaining": float(rem_t),
				"mastery_ranks": float(int(prog_m.get("earned", 0))),
			}

	return {
		"checkpoints": checkpoints,
		"first_rank1_day": first_rank1_day,
		"all_18_day": all_18_day,
	}


func _spend_all() -> void:
	for z: Dictionary in _rp.call("get_all_zones"):
		var zid: String = str(z.get("zone_id", ""))
		if not bool(z.get("unlocked", false)) and bool(z.get("can_unlock", false)):
			_rp.call("unlock_zone", zid)
	for bd: BuildingData in _bm.call("get_all_buildings"):
		if bd.state == BuildingData.State.AVAILABLE and bool(_bm.call("can_construct", bd.building_id)):
			_bm.call("start_construction", bd.building_id)
	for _u: int in range(4):
		var q: Dictionary = _bm.call("get_quick_upgrade_quote") as Dictionary
		if not bool(q.get("valid", false)) or not bool(q.get("can_afford", false)):
			break
		if int(_bm.call("upgrade_bulk", str(q.get("building_id", "")), "MAX")) <= 0:
			break

	for st: Dictionary in _sm_staff.call("get_all_staff"):
		var sid: String = str(st.get("staff_id", ""))
		if bool(_sm_staff.call("can_upgrade_staff", sid)):
			_sm_staff.call("upgrade_staff", sid)

	var reserve_normal: int = 0
	for st2: Dictionary in _sm_staff.call("get_all_staff"):
		var uc: int = int(st2.get("upgrade_cost", 0))
		if uc > 0:
			reserve_normal = uc if reserve_normal == 0 else mini(reserve_normal, uc)

	while true:
		var best_sid: String = ""
		var best_rank: int = 0
		var best_cost: int = 999999999
		for st3: Dictionary in _sm_staff.call("get_all_staff"):
			var sid3: String = str(st3.get("staff_id", ""))
			var mq: Dictionary = _sm_staff.call("get_mastery_quote", sid3) as Dictionary
			if bool(mq.get("can_promote", false)):
				var mc: int = int(mq.get("cost_hearts", 0))
				if mc > 0 and mc < best_cost:
					best_cost = mc
					best_sid = sid3
					best_rank = int(mq.get("current_rank", 0))
		if best_sid.is_empty():
			break
		if int(_econ.call("get_balance", "hearts")) - best_cost < reserve_normal:
			break
		if not bool((_sm_staff.call("promote_mastery", best_sid, best_rank) as Dictionary).get("ok", false)):
			break


func _apply_gem_strategy(strategy: String, minute_i: int, sess_min: int) -> void:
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
		var hearts_done: bool = _are_all_hearts_done()
		if not hearts_done and gems >= p_fest and gold_rem < sess_sec and heart_rem < sess_sec:
			_shop.call("purchase_buff_offer", "buff_festival")
		elif gems >= p_tea and gold_rem < sess_sec:
			_shop.call("purchase_buff_offer", "buff_tea")
		elif not hearts_done and gems >= p_sak and heart_rem < sess_sec:
			_shop.call("purchase_buff_offer", "buff_sakura")
		gems = int(_econ.call("get_balance", "gems"))
	if strategy == "hybrid":
		var reserve_gems: int = maxi(p_fest, p_tea) * 2
		if gems - reserve_gems >= p_t6:
			_shop.call("purchase_ticket", "ticket_gold_6h", 1)


func _are_all_hearts_done() -> bool:
	for st: Dictionary in _sm_staff.call("get_all_staff"):
		if int(st.get("level", 1)) < 20 or int(st.get("mastery_rank", 0)) < 6:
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


func _record_services(active: Array[String], count: int, rng: RandomNumberGenerator, _coins: BigNumber) -> void:
	var sid := active[rng.randi() % active.size()] if not active.is_empty() else "service_reception"
	_qm.notify_event("service_completed", {"service_id": sid, "amount": count})


func _after_spending(_day: int) -> void:
	pass


func _claim_quests_and_collection_gems() -> int:
	var g_add: int = 0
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
					var g_pre: int = int(_econ.call("get_balance", "gems"))
					_qm.call("claim_reward", cat, str(qd.get("id", "")))
					g_add += maxi(0, int(_econ.call("get_balance", "gems")) - g_pre)
	for raw_e: Variant in (_col.call("get_all_collection_entries") as Array):
		if raw_e is Dictionary:
			var ed: Dictionary = raw_e as Dictionary
			if bool(ed.get("discovered", false)) and not bool(ed.get("reward_claimed", false)):
				var g_pre2: int = int(_econ.call("get_balance", "gems"))
				_col.call("claim_discovery_reward", str(ed.get("species_id", "")))
				g_add += maxi(0, int(_econ.call("get_balance", "gems")) - g_pre2)
	return g_add


func _median_f(arr: Array[float]) -> float:
	if arr.is_empty():
		return -1.0
	arr.sort()
	return arr[int(arr.size() / 2)]


func _append_rows(pid: String, mode_lbl: String, runs: Array[Dictionary], rows: Array[String]) -> void:
	var rk1_d: Array[float] = []
	var d18_d: Array[float] = []
	for r: Dictionary in runs:
		if int(r["first_rank1_day"]) > 0:
			rk1_d.append(float(r["first_rank1_day"]))
		if int(r["all_18_day"]) > 0:
			d18_d.append(float(r["all_18_day"]))
	for cp: String in ["Day7", "Day14", "Day21", "Day30"]:
		var nums: Dictionary = {
			"hearts_earned": [] as Array[float], "hearts_surplus": [] as Array[float],
			"gems_earned": [] as Array[float], "gems_balance": [] as Array[float],
			"tickets_remaining": [] as Array[float], "mastery_ranks": [] as Array[float],
		}
		for r2: Dictionary in runs:
			var cpm: Dictionary = r2["checkpoints"] as Dictionary
			if not cpm.has(cp):
				continue
			var s: Dictionary = cpm[cp] as Dictionary
			for nk: String in nums.keys():
				(nums[nk] as Array[float]).append(float(s[nk]))
		rows.append("%s,%s,%s,%d,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f" % [
			pid, mode_lbl, cp, runs.size(),
			_median_f(nums["hearts_earned"]), _median_f(nums["hearts_surplus"]),
			_median_f(nums["gems_earned"]), _median_f(nums["gems_balance"]),
			_median_f(nums["tickets_remaining"]), _median_f(nums["mastery_ranks"]),
			_median_f(rk1_d), _median_f(d18_d)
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
