class_name UIIntegrationAPI
extends RefCounted

## Unified View-Model & Command Contract for future UI screens (Phase 4.0).
## Decouples future UI scenes from internal manager implementations across:
## HUD, Building Details/Upgrades, Staff, Animal Collection, Quests, Achievements,
## Offline Rewards, Resort Profile, Zone Unlocks, Settings, and Tutorial.


static func get_hud_view_model(root: Node) -> Dictionary:
	var econ: Node = root.get_node_or_null("EconomyManager")
	var rp: Node = root.get_node_or_null("ResortProgressionManager")
	var off: Node = root.get_node_or_null("OfflineProgressManager")
	return {
		"coins": int(econ.call("get_balance", "coins")) if econ else 0,
		"gems": int(econ.call("get_balance", "gems")) if econ else 0,
		"session_revenue": int(econ.stats.session_revenue_coins) if (econ and econ.stats) else 0,
		"current_guests": int(econ.stats.current_guest_count) if (econ and econ.stats) else 0,
		"resort_level": int(rp.get("resort_level")) if rp else 1,
		"resort_exp": int(rp.get("resort_exp")) if rp else 0,
		"resort_exp_required": int(rp.call("get_exp_required")) if rp else 100,
		"has_offline_rewards": bool(off.call("has_pending_rewards")) if off else false,
	}


static func get_building_details(root: Node, building_id: String) -> Dictionary:
	var bm: Node = root.get_node_or_null("BuildingManager")
	if bm == null:
		return {}
	var bd: BuildingData = bm.call("get_building", building_id) as BuildingData
	if bd == null:
		return {}
	return {
		"building_id": bd.building_id,
		"display_name": bd.display_name,
		"description": bd.description,
		"building_type": bd.building_type,
		"zone_id": bd.zone_id,
		"state": BuildingData.state_to_string(bd.state),
		"level": bd.current_level,
		"max_level": bd.max_level,
		"capacity": bd.get_effective_capacity(),
		"max_physical_capacity": bd.max_physical_capacity,
		"effective_revenue": int(bm.call("get_effective_revenue", building_id)),
		"effective_duration": float(bm.call("get_effective_duration_for_service", bd.service_point_id, bd.base_service_duration_sec)),
		"construction_cost": bd.construction_cost,
		"upgrade_cost": int(bm.call("get_upgrade_cost", building_id)),
		"can_upgrade": bool(bm.call("can_upgrade", building_id)),
		"can_construct": bool(bm.call("can_construct", building_id)),
		"timer_remaining_sec": bd.timer_remaining_sec,
		"timer_total_sec": bd.timer_total_sec,
		"staff_id": bd.staff_id,
	}


static func get_all_buildings_view_model(root: Node) -> Array[Dictionary]:
	var bm: Node = root.get_node_or_null("BuildingManager")
	var out: Array[Dictionary] = []
	if bm == null:
		return out
	for bd: BuildingData in bm.call("get_all_buildings"):
		out.append(get_building_details(root, bd.building_id))
	return out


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
	return {
		"resort_level": int(rp.get("resort_level")) if rp else 1,
		"resort_exp": int(rp.get("resort_exp")) if rp else 0,
		"exp_required": int(rp.call("get_exp_required")) if rp else 100,
		"fame_score": int(rp.call("get_fame_score")) if rp else 0,
		"zones_unlocked": int(rp.call("get_unlocked_zone_count")) if rp else 0,
		"zones_total": int(rp.call("get_total_zone_count")) if rp else 9,
		"buildings_active": int(bm.call("get_active_building_count")) if bm else 0,
		"total_building_levels": int(bm.call("get_total_building_levels")) if bm else 0,
		"total_revenue_coins": int(econ.stats.total_revenue_coins) if (econ and econ.stats) else 0,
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
	}
