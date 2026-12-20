class_name UIIntegrationAPI
extends RefCounted

## Unified View-Model & Command Contract for Yumori Idle Tycoon UI screens.
## Exposes BigNumber alphabetical currency strings, live income/s, multi-instance facility metadata,
## and x1 / x10 / x100 / MAX instant bulk upgrade previews across all game managers.


static func get_hud_view_model(root: Node) -> Dictionary:
	var qm := root.get_node_or_null("QuestManager")
	var econ: Node = root.get_node_or_null("EconomyManager")
	var rp: Node = root.get_node_or_null("ResortProgressionManager")
	var off: Node = root.get_node_or_null("OfflineProgressManager")
	var coins_i: int = int(econ.call("get_balance", "coins")) if econ else 0
	var gems_i: int = int(econ.call("get_balance", "gems")) if econ else 0
	var hearts_i: int = int(econ.call("get_balance", "hearts")) if econ else 0
	var coins_str: String = str(econ.call("get_balance_formatted", "coins")) if (econ and econ.has_method("get_balance_formatted")) else BigNumber.format_value(coins_i)
	var gems_str: String = str(econ.call("get_balance_formatted", "gems")) if (econ and econ.has_method("get_balance_formatted")) else BigNumber.format_value(gems_i)
	var hearts_str: String = str(econ.call("get_balance_formatted", "hearts")) if (econ and econ.has_method("get_balance_formatted")) else BigNumber.format_value(hearts_i)
	var ips_bn: BigNumber = econ.call("get_income_per_second_bn") as BigNumber if (econ and econ.has_method("get_income_per_second_bn")) else BigNumber.zero()
	var eff_ips_bn: BigNumber = econ.call("get_effective_income_per_second_bn") as BigNumber if (econ and econ.has_method("get_effective_income_per_second_bn")) else ips_bn
	var bm_buff: Node = root.get_node_or_null("BuffManager")
	var gold_mult: float = float(bm_buff.call("get_gold_multiplier")) if (bm_buff != null and bm_buff.has_method("get_gold_multiplier")) else 1.0
	var sess_rev: int = int(econ.stats.session_revenue_coins) if (econ and econ.stats) else 0
	return {
		"coins": coins_i,
		"gems": gems_i,
		"hearts": hearts_i,
		"coins_str": coins_str,
		"gems_str": gems_str,
		"hearts_str": hearts_str,
		"income_per_sec_str": eff_ips_bn.format_rate(),
		"base_income_per_sec_str": ips_bn.format_rate(),
		"gold_buff_active": gold_mult > 1.0,
		"income_per_sec_zero": ips_bn.is_zero(),
		"session_revenue": sess_rev,
		"session_revenue_str": BigNumber.format_value(sess_rev),
		"current_guests": int(econ.stats.current_guest_count) if (econ and econ.stats) else 0,
		"resort_level": int(rp.get("resort_level")) if rp else 1,
		"resort_exp": int(rp.get("resort_exp")) if rp else 0,
		"resort_exp_required": int(rp.call("get_exp_required")) if rp else 100,
		"has_offline_rewards": bool(off.call("has_pending_rewards")) if off else false,
		"has_medal_reward": qm != null and qm.has_claimable_achievement(),
		"has_vip_reward": not root.get_node("GameManager").vip.state.pending.is_empty(),
		"has_weekly_reward": qm != null and qm.weekly.has_reward(),
	}


static func get_building_details(root: Node, building_id: String, upgrade_mode: String = "x1") -> Dictionary:
	var bm: Node = root.get_node_or_null("BuildingManager")
	if bm == null:
		return {}
	var bd: BuildingData = bm.call("get_building", building_id) as BuildingData
	if bd == null:
		return {}
	var ips_bn: BigNumber = bm.call("get_facility_income_per_sec_bn", building_id) as BigNumber if bm.has_method("get_facility_income_per_sec_bn") else BigNumber.zero()
	var upg_cost_bn: BigNumber = bm.call("get_upgrade_cost_bn", building_id) as BigNumber if bm.has_method("get_upgrade_cost_bn") else BigNumber.from_int(int(bm.call("get_upgrade_cost", building_id)))
	var construct_bn: BigNumber = bd.construction_cost_bn if bd.construction_cost_bn.is_positive() else BigNumber.from_int(bd.construction_cost)
	var blockers: Dictionary = bm.call("get_construct_blockers", building_id) as Dictionary if bm.has_method("get_construct_blockers") else {}
	var preview: Dictionary = bm.call("get_bulk_upgrade_preview", building_id, upgrade_mode) if bm.has_method("get_bulk_upgrade_preview") else {
		"mode": upgrade_mode, "count": 1, "cost_str": upg_cost_bn.format(), "can_afford": bool(bm.call("can_upgrade", building_id)),
		"next_level": bd.current_level + 1, "current_ips_str": ips_bn.format_rate(), "next_ips_str": ips_bn.format_rate(),
	}
	return {
		"building_id": bd.building_id,
		"display_name": bd.display_name,
		"description": bd.description,
		"building_type": bd.building_type,
		"facility_type": bd.facility_type if not bd.facility_type.is_empty() else bd.building_type,
		"instance_index": bd.instance_index,
		"zone_id": bd.zone_id,
		"state": BuildingData.state_to_string(bd.state),
		"level": bd.current_level,
		"max_level": bd.max_level,
		"unlock_resort_level": bd.unlock_resort_level,
		"required_guests_served": bd.required_guests_served,
		"resort_level": int(blockers.get("resort_level", 1)),
		"guests_served": int(blockers.get("guests_served", 0)),
		"missing_level": bool(blockers.get("missing_level", false)),
		"missing_guests": bool(blockers.get("missing_guests", false)),
		"missing_coins": bool(blockers.get("missing_coins", false)),
		"prereqs_met": bool(blockers.get("prereqs_met", false)),
		"required_zone": bd.required_zone,
		"required_zone_name": str(blockers.get("required_zone_name", "")),
		"missing_zone": bool(blockers.get("missing_zone", false)),
		"construct_reason": str(blockers.get("reason_text", "")),
		"capacity": bd.get_effective_capacity(),
		"max_physical_capacity": bd.max_physical_capacity,
		"effective_revenue": int(bm.call("get_effective_revenue", building_id)),
		"effective_duration": float(bm.call("get_effective_duration_for_service", bd.service_point_id, bd.base_service_duration_sec)),
		"income_per_sec_str": ips_bn.format_rate(),
		"construction_cost": bd.construction_cost,
		"construction_cost_str": construct_bn.format(),
		"upgrade_cost": upg_cost_bn.to_int_clamped(),
		"upgrade_cost_str": upg_cost_bn.format(),
		"bulk_preview": preview,
		"can_upgrade": bool(bm.call("can_upgrade", building_id)),
		"can_construct": bool(bm.call("can_construct", building_id)),
		"timer_remaining_sec": 0.0,
		"timer_total_sec": 0.0,
		"staff_id": bd.staff_id,
	}


static func get_all_buildings_view_model(root: Node, upgrade_mode: String = "x1") -> Array[Dictionary]:
	var bm: Node = root.get_node_or_null("BuildingManager")
	var out: Array[Dictionary] = []
	if bm == null:
		return out
	for bd: BuildingData in bm.call("get_all_buildings"):
		out.append(get_building_details(root, bd.building_id, upgrade_mode))
	return out


static func get_quick_upgrade_view_model(root: Node) -> Dictionary:
	var bm: Node = root.get_node_or_null("BuildingManager")
	if bm != null and bm.has_method("get_quick_upgrade_quote"):
		return bm.call("get_quick_upgrade_quote") as Dictionary
	return {"valid": false, "can_afford": false}


static func get_staff_view_model(root: Node) -> Array[Dictionary]:
	var sm: Node = root.get_node_or_null("StaffManager")
	return sm.call("get_all_staff") if sm else []


static func get_staff_mastery_overview(root: Node) -> Dictionary:
	var sm: Node = root.get_node_or_null("StaffManager")
	if sm == null or not sm.has_method("get_mastery_collection_progress"):
		return {"earned": 0, "total": 42, "config_valid": false, "ranks": []}
	var prog: Dictionary = sm.call("get_mastery_collection_progress") as Dictionary
	return {
		"earned": int(prog.get("earned", 0)),
		"total": int(prog.get("total", 42)),
		"config_valid": bool(sm.call("is_mastery_config_valid")),
		"ranks": sm.call("get_mastery_ranks"),
	}


static func _vip_friendship(vip: RefCounted, card: Dictionary) -> Dictionary:
	var config: Dictionary = vip.friendship
	if not card.met or config.is_empty() or not config.guests.has(card.id):
		return {}
	var text: Dictionary = config.guests[card.id]
	var tiers: Array = config.tiers
	var level: int = vip.tier_for(card.served)
	var memory := {"label": tiers[level].label, "goals": []}
	for i in range(level + 1, tiers.size()):
		memory.goals.append({"label": tiers[i].label, "remaining": int(tiers[i].min_served) - card.served,
			"content": ["", "lời nhắn", "bưu thiếp", "tái bút"][i]})
	if level >= vip.Bond.REGULAR:
		memory.note = text.note
	var path: String = vip.personal_postcard(card.id)
	if not path.is_empty():
		memory.title = text.title
		memory.letter = text.letter
		memory.postcard = path
	if level >= vip.Bond.CLOSE:
		memory.ps = text.ps
	if card.get("greeted", false) and vip.arrival_tier >= vip.Bond.CLOSE:
		card.greeting = text.greeting
	return memory


static func _vip_collection(root: Node) -> Dictionary:
	var vip: RefCounted = root.get_node("GameManager").vip
	var cards := {}
	var served := 0
	var shop := root.get_node("ShopManager")
	for entry: Dictionary in vip.rules.guests:
		var record: Dictionary = vip.state.records[entry.id]
		var card := entry.duplicate()
		card.merge(record)
		card.live_guest = vip.guest_id if entry.id == vip.active_id else ""
		if not card.live_guest.is_empty():
			card.greeted = vip.greeted
			card.status = "Đã hài lòng" if vip.served_this_visit else vip.service_status
		card.gifts = []
		card.served = vip.journal_served(entry.id)
		card.memory = _vip_friendship(vip, card)
		served += int(card.served > 0)
		var rewards: Array[String] = []
		for key: String in entry.reward:
			if key == "coins_seconds":
				rewards.append("%d giây thu nhập xu" % entry.reward[key])
			else:
				rewards.append("%d %s" % [entry.reward[key], shop.get_ticket_def(key).display_name])
		if not record.first_created:
			rewards.append("%d đá quý lần đầu" % vip.rules.first_success_bonus_gems)
		card.reward_text = "Quà · " + " + ".join(rewards)
		cards[entry.id] = card
	for id: String in vip.state.pending:
		var gift: Dictionary = vip.state.pending[id]
		var parts: Array[String] = []
		if not gift.coins.is_empty():
			parts.append(BigNumber.from_dict(gift.coins).format() + " xu")
		for ticket: Dictionary in gift.tickets:
			parts.append("%d %s" % [ticket.quantity, shop.get_ticket_def(ticket.ticket_id).display_name])
		if gift.gems > 0:
			parts.append("%d đá quý" % gift.gems)
		cards[gift.vip].gifts.append({"id": id, "label": " + ".join(parts)})
	# A rejected catalog still leaves the six individual keepsakes readable.
	var catalog: Dictionary = vip.album
	var ids: Array = cards.keys() if catalog.is_empty() else catalog.required_guest_ids
	var tiles: Array[Dictionary] = []
	var postcards := 0
	for id: String in ids:
		var card: Dictionary = cards[id]
		var tile := {"id": id, "met": card.met, "name": card.name if card.met else "Chưa gặp"}
		if card.met and card.memory.has("postcard"):
			tile.postcard = card.memory.postcard
			postcards += 1
		elif card.met and not card.memory.is_empty():
			var target: int = vip.friendship.tiers[vip.Bond.FRIEND].min_served
			tile.progress = "%d/%d" % [card.served, target]
		tiles.append(tile)
	var bonus := {}
	if not catalog.is_empty() and postcards == ids.size():
		bonus = {"id": catalog.bonus.id, "name": catalog.bonus.title, "memory": catalog.bonus}
	return {"cards": cards.values(), "served": served, "postcards": postcards, "tiles": tiles,
		"bonus": bonus, "cover": vip.state.featured_postcard_id}


static func set_featured_postcard(root: Node, id: String) -> String:
	return root.get_node("GameManager").vip.set_featured_postcard(id)


static func get_collection_view_model(root: Node) -> Dictionary:
	var cm: Node = root.get_node_or_null("AnimalCollectionManager")
	if cm == null:
		return {"discovered": 0, "total": 0, "entries": []}
	return {
		"discovered": int(cm.call("get_discovered_count")),
		"total": int(cm.call("get_total_species_count")),
		"entries": cm.call("get_all_collection_entries"),
		"vip": _vip_collection(root),
	}


static func get_quests_view_model(root: Node) -> Dictionary:
	var qm: Node = root.get_node_or_null("QuestManager")
	if qm == null:
		return {"daily": [], "progression": [], "achievements": []}
	return {
		"day_key": str(qm.get("current_day_key")),
		"daily": qm.call("get_daily_quests"),
		"progression": qm.call("get_progression_quests"),
		"achievements": qm.call("get_achievements"),
		"weekly": qm.get_weekly_view(),
		"featured_achievement_id": qm.featured_achievement_id,
	}


static func get_resort_profile_view_model(root: Node) -> Dictionary:
	var vip: RefCounted = root.get_node("GameManager").vip
	var qm := root.get_node_or_null("QuestManager")
	var featured: Dictionary = {}
	if qm != null and not qm.featured_achievement_id.is_empty():
		for medal: Dictionary in qm.get_achievements():
			if medal.id == qm.featured_achievement_id and medal.completed:
				featured = medal
				break
	var rp: Node = root.get_node_or_null("ResortProgressionManager")
	var econ: Node = root.get_node_or_null("EconomyManager")
	var bm: Node = root.get_node_or_null("BuildingManager")
	var rev_i: int = int(econ.stats.total_revenue_coins) if (econ and econ.stats) else 0
	var rev_bn: BigNumber = econ.call("get_total_earned_bn") as BigNumber if (econ and econ.has_method("get_total_earned_bn")) else BigNumber.from_int(rev_i)
	var ips_bn: BigNumber = econ.call("get_income_per_second_bn") as BigNumber if (econ and econ.has_method("get_income_per_second_bn")) else BigNumber.zero()
	return {
		"resort_level": int(rp.get("resort_level")) if rp else 1,
		"resort_exp": int(rp.get("resort_exp")) if rp else 0,
		"exp_required": int(rp.call("get_exp_required")) if rp else 100,
		"fame_score": int(rp.call("get_fame_score")) if rp else 0,
		"featured_achievement": featured,
		"featured_postcard": vip.postcard_path(vip.state.featured_postcard_id),
		"unlocked_title": qm.get_unlocked_title() if qm else "",
		"zones_unlocked": int(rp.call("get_unlocked_zone_count")) if rp else 0,
		"zones_total": int(rp.call("get_total_zone_count")) if rp else 9,
		"buildings_active": int(bm.call("get_active_building_count")) if bm else 0,
		"total_building_levels": int(bm.call("get_total_building_levels")) if bm else 0,
		"total_revenue_coins": rev_i,
		"total_revenue_str": rev_bn.format(),
		"income_per_sec_str": ips_bn.format_rate(),
		"total_guests_served": int(econ.stats.total_guests_served) if (econ and econ.stats) else 0,
		"overall_utilization": float(econ.stats.get_overall_utilization()) if (econ and econ.stats) else 0.0,
	}


static func get_zones_view_model(root: Node) -> Array[Dictionary]:
	var rp: Node = root.get_node_or_null("ResortProgressionManager")
	return rp.call("get_all_zones") if rp else []


static func get_next_expansion_goal(root: Node) -> Dictionary:
	## Returns the single best next expansion goal (building or zone) by priority:
	## 1. Prereqs met AND affordable (ready to build/unlock right now)
	## 2. Prereqs met AND missing coins
	## 3. Closest locked/unmet goal whose prerequisite is feasible (never active/constructing/completed)
	var bm: Node = root.get_node_or_null("BuildingManager")
	var rp: Node = root.get_node_or_null("ResortProgressionManager")
	var candidates: Array[Dictionary] = []

	if bm != null and bm.has_method("get_all_buildings"):
		for bd: BuildingData in bm.call("get_all_buildings"):
			if bd.state != BuildingData.State.AVAILABLE:
				continue
			var blk: Dictionary = bm.call("get_construct_blockers", bd.building_id) as Dictionary
			var prereqs: bool = bool(blk.get("prereqs_met", false))
			var miss_c: bool = bool(blk.get("missing_coins", false))
			var miss_z: bool = bool(blk.get("missing_zone", false))
			var cur_lvl: int = int(blk.get("resort_level", 1))
			var req_lvl: int = maxi(1, int(blk.get("req_level", 1)))
			var cur_g: int = int(blk.get("guests_served", 0))
			var req_g: int = maxi(0, int(blk.get("req_guests", 0)))
			var p_lvl: float = clampf(float(cur_lvl) / float(req_lvl), 0.0, 1.0)
			var p_g: float = clampf(float(cur_g) / float(req_g), 0.0, 1.0) if req_g > 0 else 1.0
			var progress: float = minf(p_lvl, p_g)
			var prio: int = 1 if (prereqs and not miss_c) else (2 if prereqs else (4 if miss_z else 3))
			var cost_bn: BigNumber = blk.get("cost_bn", BigNumber.from_int(bd.construction_cost)) as BigNumber
			var primary_label: String = ""
			var primary_ratio: float = progress
			if prereqs and not miss_c:
				primary_label = "Đủ điều kiện · Sẵn sàng xây (%s xu)" % cost_bn.format()
				primary_ratio = 1.0
			elif prereqs and miss_c:
				primary_label = "Đủ điều kiện · Cần %s xu" % cost_bn.format()
				primary_ratio = 1.0
			elif miss_z:
				primary_label = "Cần mở khu %s" % str(blk.get("required_zone_name", bd.required_zone))
				primary_ratio = progress
			elif bool(blk.get("missing_guests", false)) and p_g <= p_lvl:
				primary_label = "Lượt phục vụ: %d / %d" % [cur_g, req_g]
				primary_ratio = p_g
			else:
				primary_label = "Cấp resort: %d / %d" % [cur_lvl, req_lvl]
				primary_ratio = p_lvl
			candidates.append({
				"target_type": "building",
				"target_id": bd.building_id,
				"display_name": bd.display_name,
				"priority": prio,
				"progress": progress,
				"primary_ratio": clampf(primary_ratio, 0.0, 1.0),
				"primary_label": primary_label,
				"prereqs_met": prereqs,
				"can_act": prereqs and not miss_c,
				"missing_coins": miss_c,
				"cost_str": cost_bn.format(),
				"req_guests": req_g,
				"req_level": req_lvl,
			})

	if rp != null and rp.has_method("get_all_zones"):
		var zone_vi_names: Dictionary = {
			"zone_northwest": "Khu Tây Bắc",
			"zone_northeast": "Khu Đông Bắc",
			"zone_east": "Khu Phía Đông",
			"zone_north": "Khu Phía Bắc",
		}
		for z: Dictionary in rp.call("get_all_zones"):
			if bool(z.get("unlocked", false)):
				continue
			var zid: String = str(z.get("zone_id", ""))
			var prereqs_z: bool = bool(z.get("prereqs_met", false))
			var miss_cz: bool = bool(z.get("missing_coins", false))
			var cur_lz: int = int(z.get("resort_level", 1))
			var req_lz: int = maxi(1, int(z.get("unlock_resort_level", 1)))
			var cur_gz: int = int(z.get("guests_served", 0))
			var req_gz: int = maxi(0, int(z.get("required_guests_served", 0)))
			var miss_b: Array = z.get("missing_buildings", []) as Array
			var p_lz: float = clampf(float(cur_lz) / float(req_lz), 0.0, 1.0)
			var p_gz: float = clampf(float(cur_gz) / float(req_gz), 0.0, 1.0) if req_gz > 0 else 1.0
			var prog_z: float = minf(p_lz, p_gz)
			var prio_z: int = 1 if (prereqs_z and not miss_cz) else (2 if prereqs_z else (4 if not miss_b.is_empty() else 3))
			var cost_z: int = maxi(0, int(z.get("unlock_cost_coins", 0)))
			var cost_zs: String = BigNumber.format_value(cost_z)
			var lbl_z: String = ""
			var rat_z: float = prog_z
			if prereqs_z and not miss_cz:
				lbl_z = "Đủ điều kiện · Sẵn sàng mở (%s xu)" % cost_zs
				rat_z = 1.0
			elif prereqs_z and miss_cz:
				lbl_z = "Đủ điều kiện · Cần %s xu" % cost_zs
				rat_z = 1.0
			elif not miss_b.is_empty():
				lbl_z = "Cần công trình: %s" % ", ".join(miss_b)
			elif bool(z.get("missing_guests", false)) and p_gz <= p_lz:
				lbl_z = "Lượt phục vụ: %d / %d" % [cur_gz, req_gz]
				rat_z = p_gz
			else:
				lbl_z = "Cấp resort: %d / %d" % [cur_lz, req_lz]
				rat_z = p_lz
			candidates.append({
				"target_type": "zone",
				"target_id": zid,
				"display_name": str(zone_vi_names.get(zid, str(z.get("display_name", zid)))),
				"priority": prio_z,
				"progress": prog_z,
				"primary_ratio": clampf(rat_z, 0.0, 1.0),
				"primary_label": lbl_z,
				"prereqs_met": prereqs_z,
				"can_act": prereqs_z and not miss_cz,
				"missing_coins": miss_cz,
				"cost_str": cost_zs,
				"req_guests": req_gz,
				"req_level": req_lz,
			})

	if candidates.is_empty():
		return {"all_completed": true}

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: int = int(a["priority"])
		var pb: int = int(b["priority"])
		if pa != pb:
			return pa < pb
		var proga: float = float(a["progress"])
		var progb: float = float(b["progress"])
		if not is_equal_approx(proga, progb):
			return proga > progb
		return int(a["req_guests"]) < int(b["req_guests"])
	)
	var best: Dictionary = candidates[0]
	best["all_completed"] = false
	return best


static func get_expansion_readiness_snapshot(root: Node) -> Dictionary:
	## Snapshot of currently prereq-ready and affordable-ready buildings & zones for zero-polling Toasts & Red Dots.
	var bm: Node = root.get_node_or_null("BuildingManager")
	var rp: Node = root.get_node_or_null("ResortProgressionManager")
	var prereq_ready: Dictionary = {}     # "b:<id>" or "z:<id>" -> display_name
	var affordable_buildings: Array[String] = []
	var affordable_zones: Array[String] = []

	if bm != null and bm.has_method("get_all_buildings"):
		for bd: BuildingData in bm.call("get_all_buildings"):
			if bd.state != BuildingData.State.AVAILABLE:
				continue
			var blk: Dictionary = bm.call("get_construct_blockers", bd.building_id) as Dictionary
			if bool(blk.get("prereqs_met", false)):
				prereq_ready["b:" + bd.building_id] = bd.display_name
				if not bool(blk.get("missing_coins", false)):
					affordable_buildings.append(bd.building_id)

	if rp != null and rp.has_method("get_all_zones"):
		var zone_vi_names: Dictionary = {
			"zone_northwest": "Khu Tây Bắc",
			"zone_northeast": "Khu Đông Bắc",
			"zone_east": "Khu Phía Đông",
			"zone_north": "Khu Phía Bắc",
		}
		for z: Dictionary in rp.call("get_all_zones"):
			if bool(z.get("unlocked", false)):
				continue
			var zid: String = str(z.get("zone_id", ""))
			if bool(z.get("prereqs_met", false)):
				prereq_ready["z:" + zid] = str(zone_vi_names.get(zid, str(z.get("display_name", zid))))
				if not bool(z.get("missing_coins", false)):
					affordable_zones.append(zid)

	return {
		"prereq_ready": prereq_ready,
		"affordable_buildings": affordable_buildings,
		"affordable_zones": affordable_zones,
	}


static func get_offline_summary_view_model(root: Node) -> Dictionary:
	var off: Node = root.get_node_or_null("OfflineProgressManager")
	return (off.get("pending_summary") as Dictionary).duplicate(true) if off else {}


static func get_settings_view_model(root: Node) -> Dictionary:
	var sm: Node = root.get_node_or_null("SettingsManager")
	return sm.call("export_settings") if sm else {}


static func get_tutorial_view_model(root: Node) -> Dictionary:
	var tm: Node = root.get_node_or_null("TutorialManager")
	if tm == null:
		return {"step": 7, "step_name": "COMPLETED", "completed": true}
	return {
		"step": int(tm.get("current_step")),
		"step_name": str(tm.call("get_step_name")),
		"completed": bool(tm.call("is_completed")),
		"skipped": bool(tm.get("skipped")),
		"step_fallback_ready": bool(tm.call("is_step_fallback_ready")) if tm.has_method("is_step_fallback_ready") else false,
	}
