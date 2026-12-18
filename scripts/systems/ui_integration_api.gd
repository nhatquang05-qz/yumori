class_name UIIntegrationAPI
extends RefCounted

## Unified View-Model & Command Contract for Yumori Idle Tycoon UI screens.
## Exposes BigNumber alphabetical currency strings, live income/s, multi-instance facility metadata,
## and x1 / x10 / x100 / MAX instant bulk upgrade previews across all game managers.


static func get_hud_view_model(root: Node) -> Dictionary:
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


static func get_collection_view_model(root: Node) -> Dictionary:
	var cm: Node = root.get_node_or_null("AnimalCollectionManager")
	if cm == null:
		return {"discovered": 0, "total": 0, "entries": []}
	return {
		"discovered": int(cm.call("get_discovered_count")),
		"total": int(cm.call("get_total_species_count")),
		"entries": cm.call("get_all_collection_entries"),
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
	}


static func get_resort_profile_view_model(root: Node) -> Dictionary:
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
