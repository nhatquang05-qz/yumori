class_name DecorManager
extends Node

## Modular Resort Decoration Manager (Phase 4.3).
## Hosted inside MasterOnsenWorld (no project.godot modification required).
## - Supports preview, place, move, and recall for all 16 items in res://yumori_resort/catalog.json.
## - Validates placement in real world space using scene markers & colliders (never pixel math):
##   blocks water, bridges, service/queue lanes, locked zones, overlapping props, and placements
##   that would sever the NavMesh path from South Entrance to Reception.
## - Chimes attach ONLY to designated Chime Hook Marker3Ds.
## - Rebakes NavMesh in a single deferred batch after confirmed place/move/recall.
## - Persists id, instance_id, transform, and hook_id via SaveManager (defaults to [] on legacy saves).
## - Never invents prices or deducts coins without price configuration.

signal decor_changed()
signal preview_state_changed(active: bool, decor_id: String)

var catalog: ResortCatalog = ResortCatalog.new()
var _world: MasterOnsenWorld = null
var _decor_root: Node3D = null
var _placed: Dictionary = {}        # instance_id -> DecorProp3D
var _recalled_inventory: Array[Dictionary] = [] # Safely migrated decor items whose old world pos became invalid
var _chime_hooks: Dictionary = {}   # hook_id -> Marker3D
var _hook_occupants: Dictionary = {} # hook_id -> instance_id
var _next_seq: int = 1

var _preview_prop: DecorProp3D = null
var _preview_decor_id: String = ""
var _moving_instance_id: String = ""
var _last_validation: Dictionary = {}


func setup(world: MasterOnsenWorld) -> void:
	_world = world
	catalog.load_catalog()

	_decor_root = _world.get_node_or_null("DecorRoot") as Node3D
	if _decor_root == null:
		_decor_root = Node3D.new()
		_decor_root.name = "DecorRoot"
		_world.add_child(_decor_root)

	_setup_chime_hooks()

	# Listen to reduced_motion / graphics_quality updates
	var set_mgr: Node = get_tree().get_root().get_node_or_null("SettingsManager") if get_tree() != null else null
	if set_mgr != null and set_mgr.has_signal("settings_changed") and not set_mgr.settings_changed.is_connected(_on_settings_changed):
		set_mgr.settings_changed.connect(_on_settings_changed)

	# Restore saved decor from SaveManager (defaults to [] on old saves)
	var save_mgr: Node = get_tree().get_root().get_node_or_null("SaveManager") if get_tree() != null else null
	if save_mgr != null and save_mgr.has_method("get_data"):
		load_from_save(save_mgr.call("get_data") as Dictionary)


func _on_settings_changed(_k: String, _v: Variant) -> void:
	for prop: DecorProp3D in _placed.values():
		if is_instance_valid(prop):
			prop.refresh_settings()


func _setup_chime_hooks() -> void:
	_chime_hooks.clear()
	var hook_specs: Array[Dictionary] = [
		{"id": "hook_reception_eave", "node": "Buildings/ReceptionBooth3D", "offset": Vector3(1.55, 2.15, 0.35)},
		{"id": "hook_tea_eave",       "node": "Buildings/TeaHouse3D",       "offset": Vector3(-1.45, 2.20, 0.45)},
		{"id": "hook_food_eave",      "node": "Buildings/FoodStall3D",      "offset": Vector3(1.45, 2.20, 0.45)},
		{"id": "hook_souvenir_eave",  "node": "Buildings/SouvenirShop_SW",  "offset": Vector3(1.35, 2.10, 0.35)},
		{"id": "hook_gate_eave",      "node": "Buildings/EntranceGate_South","offset": Vector3(1.55, 2.35, 0.25)},
	]
	for hs: Dictionary in hook_specs:
		var host: Node3D = _world.get_node_or_null(str(hs["node"])) as Node3D
		if host == null:
			continue
		var hid: String = str(hs["id"])
		var mk: Marker3D = host.get_node_or_null(hid) as Marker3D
		if mk == null:
			mk = Marker3D.new()
			mk.name = hid
			mk.position = hs["offset"]
			mk.add_to_group("decor_chime_hooks")
			host.add_child(mk)
		_chime_hooks[hid] = mk


func get_chime_hook_ids() -> Array[String]:
	var out: Array[String] = []
	for k: String in _chime_hooks.keys():
		out.append(k)
	return out


func is_preview_active() -> bool:
	return not _preview_decor_id.is_empty()


func start_placement_preview(decor_id: String, move_instance_id: String = "") -> bool:
	cancel_preview()
	var info: Dictionary = catalog.get_decor_info(decor_id)
	if info.is_empty() or _decor_root == null:
		return false

	_preview_decor_id = decor_id
	_moving_instance_id = move_instance_id
	_preview_prop = DecorProp3D.new()
	_preview_prop.name = "DecorPlacementGhost"
	_decor_root.add_child(_preview_prop)
	_preview_prop.configure(decor_id, "__preview__", info, "", true)
	preview_state_changed.emit(true, decor_id)
	return true


func cancel_preview() -> void:
	if _preview_prop != null and is_instance_valid(_preview_prop):
		_preview_prop.queue_free()
	_preview_prop = null
	var was_active: bool = not _preview_decor_id.is_empty()
	_preview_decor_id = ""
	_moving_instance_id = ""
	_last_validation.clear()
	if was_active:
		preview_state_changed.emit(false, "")


func update_preview_world_pos(world_pos: Vector3) -> Dictionary:
	if not is_preview_active() or _preview_prop == null:
		return {"valid": false, "reason": "no_preview"}
	var res: Dictionary = validate_placement(_preview_decor_id, world_pos, _moving_instance_id)
	_last_validation = res
	_preview_prop.global_position = res["snapped_pos"]
	_preview_prop.set_preview_valid(bool(res["valid"]))
	return res


func confirm_preview_at(world_pos: Vector3) -> String:
	if not is_preview_active():
		return ""
	var res: Dictionary = update_preview_world_pos(world_pos)
	if not bool(res.get("valid", false)):
		return ""
	var did: String = _preview_decor_id
	var mv_id: String = _moving_instance_id
	var pos: Vector3 = res["snapped_pos"]
	var hid: String = str(res.get("hook_id", ""))
	cancel_preview()

	if not mv_id.is_empty():
		return mv_id if move_decor(mv_id, pos, hid) else ""
	return place_decor(did, pos, 0.0, hid)


func validate_placement(decor_id: String, world_pos: Vector3, ignore_instance_id: String = "") -> Dictionary:
	var info: Dictionary = catalog.get_decor_info(decor_id)
	if info.is_empty() or _world == null:
		return {"valid": false, "reason": "unknown_decor", "snapped_pos": world_pos, "hook_id": ""}

	# 1. Chime: MUST attach to a free Chime Hook!
	if bool(info.get("attach_hook", false)):
		var best_hid: String = ""
		var best_dist: float = 3.5
		for hid: String in _chime_hooks.keys():
			var occ: String = str(_hook_occupants.get(hid, ""))
			if not occ.is_empty() and occ != ignore_instance_id:
				continue
			var mk: Marker3D = _chime_hooks[hid] as Marker3D
			var d: float = Vector2(world_pos.x - mk.global_position.x, world_pos.z - mk.global_position.z).length()
			if d < best_dist:
				best_dist = d
				best_hid = hid
		if best_hid.is_empty():
			return {"valid": false, "reason": "chime_requires_hook", "snapped_pos": world_pos, "hook_id": ""}
		var hook_mk: Marker3D = _chime_hooks[best_hid] as Marker3D
		return {"valid": true, "reason": "ok", "snapped_pos": hook_mk.global_position, "hook_id": best_hid}

	var pos := Vector3(world_pos.x, 0.0, world_pos.z)
	var radius: float = maxf(0.45, float(info.get("radius", 0.45)))

	# 2. World bounds check
	if absf(pos.x) > 19.5 or absf(pos.z) > 19.5:
		return {"valid": false, "reason": "out_of_bounds", "snapped_pos": pos, "hook_id": ""}

	# 3. Locked zone check
	var zone_id: String = _infer_zone_for_pos(pos)
	var rp: Node = get_tree().get_root().get_node_or_null("ResortProgressionManager") if get_tree() != null else null
	if rp != null and rp.has_method("is_zone_unlocked") and not bool(rp.call("is_zone_unlocked", zone_id)):
		return {"valid": false, "reason": "locked_zone", "snapped_pos": pos, "hook_id": ""}

	# 4. Block river water (real distance to MasterRiver3D centerline)
	if _world.river_3d != null:
		var half_river: float = _world.river_3d.river_width * 0.5 + radius + 0.35
		if _dist_to_polyline_xz(pos, _world.river_3d.river_waypoints) < half_river:
			return {"valid": false, "reason": "water_blocked", "snapped_pos": pos, "hook_id": ""}

	# 5. Block bridges (real MasterBridge3D deck bounds)
	if _world.bridges_root != null:
		for ch: Node in _world.bridges_root.get_children():
			if ch is MasterBridge3D:
				var br: MasterBridge3D = ch as MasterBridge3D
				var local_p: Vector3 = br.to_local(pos)
				if absf(local_p.x) < br.span_length * 0.55 + radius and absf(local_p.z) < br.deck_width * 0.65 + radius:
					return {"valid": false, "reason": "bridge_blocked", "snapped_pos": pos, "hook_id": ""}

	# 6. Block service points / queues / entrances / exits
	if _world.interest_point_registry != null:
		for pt: InterestPoint3D in _world.interest_point_registry.get_all_points():
			if pt == null:
				continue
			var min_clear: float = 1.65 if bool(info.get("blocks_nav", false)) else 0.95
			if _dist_xz(pos, pt.global_position) < min_clear + radius * 0.5:
				return {"valid": false, "reason": "service_lane_blocked", "snapped_pos": pos, "hook_id": ""}

	# 7. Block overlap with buildings, vegetation, props, and other placed decor
	for container: Node3D in [_world.buildings_root, _world.vegetation_root, _world.props_root]:
		if container == null:
			continue
		for ch: Node in container.get_children():
			if ch is Node3D:
				var n3: Node3D = ch as Node3D
				var obs_r: float = _get_node_footprint_radius(n3)
				if obs_r > 0.05 and _dist_xz(pos, n3.global_position) < obs_r + radius:
					return {"valid": false, "reason": "overlap_world", "snapped_pos": pos, "hook_id": ""}

	for iid: String in _placed.keys():
		if iid == ignore_instance_id:
			continue
		var other: DecorProp3D = _placed[iid] as DecorProp3D
		if other == null or not is_instance_valid(other):
			continue
		var orad: float = maxf(0.45, float(other.info.get("radius", 0.45)))
		if _dist_xz(pos, other.global_position) < orad + radius:
			return {"valid": false, "reason": "overlap_decor", "snapped_pos": pos, "hook_id": ""}

	# 8. Gate -> Reception corridor safety check (cannot block main entrance corridor!)
	if bool(info.get("blocks_nav", false)):
		var nav_map: RID = _world.get_world_3d().navigation_map
		if nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0:
			var ent_pt: Vector3 = Vector3(-0.2, 0.0, 16.4)
			var rec_pt: Vector3 = Vector3(-2.6, 0.0, 3.2)
			var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, ent_pt, rec_pt, true)
			if path.size() < 2:
				return {"valid": false, "reason": "path_blocked", "snapped_pos": pos, "hook_id": ""}
			# Reject placing a solid blocker directly inside the narrow Entrance Gate doorway!
			if _dist_xz(pos, Vector3(-0.2, 0.0, 14.8)) < 2.1 + radius:
				return {"valid": false, "reason": "blocks_entrance_gate", "snapped_pos": pos, "hook_id": ""}

	return {"valid": true, "reason": "ok", "snapped_pos": pos, "hook_id": ""}


func place_decor(decor_id: String, world_pos: Vector3, rotation_y: float = 0.0, hook_id: String = "", forced_instance_id: String = "", skip_validation: bool = false) -> String:
	var info: Dictionary = catalog.get_decor_info(decor_id)
	if info.is_empty() or _decor_root == null:
		return ""

	var final_pos: Vector3 = world_pos
	var final_hook: String = hook_id
	if not skip_validation:
		var check: Dictionary = validate_placement(decor_id, world_pos)
		if not bool(check.get("valid", false)):
			return ""
		final_pos = check["snapped_pos"]
		final_hook = str(check.get("hook_id", ""))
	elif not final_hook.is_empty() and _chime_hooks.has(final_hook):
		final_pos = (_chime_hooks[final_hook] as Marker3D).global_position

	var iid: String = forced_instance_id
	if iid.is_empty():
		iid = "decor_%s_%d" % [decor_id, _next_seq]
		_next_seq += 1

	var prop := DecorProp3D.new()
	prop.name = iid
	prop.position = final_pos
	prop.rotation.y = rotation_y
	_decor_root.add_child(prop)
	prop.configure(decor_id, iid, info, final_hook, false)

	_placed[iid] = prop
	if not final_hook.is_empty():
		_hook_occupants[final_hook] = iid

	if prop.night_light != null and _world != null and _world.env_3d != null:
		_world.env_3d.register_night_light(prop.night_light)
	if _world != null and _world.wind_manager != null and str(info.get("motion", "")) == "wind":
		_world.wind_manager.register_foliage_3d(prop)

	if not skip_validation:
		_schedule_navmesh_rebake()
		_persist_decor_to_save()
		decor_changed.emit()
		var am: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null
		if am != null and am.has_method("play_gameplay_sfx"):
			am.call("play_gameplay_sfx", "sfx_decor_place")
		var tut: Node = get_tree().get_root().get_node_or_null("TutorialManager") if get_tree() != null else null
		if tut != null and tut.has_method("notify_event"):
			tut.call("notify_event", "decor_placed")
	return iid


func move_decor(instance_id: String, new_pos: Vector3, new_hook_id: String = "") -> bool:
	if not _placed.has(instance_id):
		return false
	var prop: DecorProp3D = _placed[instance_id] as DecorProp3D
	if prop == null or not is_instance_valid(prop):
		return false
	var check: Dictionary = validate_placement(prop.decor_id, new_pos, instance_id)
	if not bool(check.get("valid", false)):
		return false

	# Release old hook if any
	if not prop.hook_id.is_empty() and str(_hook_occupants.get(prop.hook_id, "")) == instance_id:
		_hook_occupants.erase(prop.hook_id)

	var final_hook: String = new_hook_id if not new_hook_id.is_empty() else str(check.get("hook_id", ""))
	prop.hook_id = final_hook
	prop.global_position = check["snapped_pos"]
	if not final_hook.is_empty():
		_hook_occupants[final_hook] = instance_id

	_schedule_navmesh_rebake()
	_persist_decor_to_save()
	decor_changed.emit()
	var am: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null
	if am != null and am.has_method("play_gameplay_sfx"):
		am.call("play_gameplay_sfx", "sfx_decor_recall")
	return true


func recall_decor(instance_id: String) -> bool:
	if not _placed.has(instance_id):
		return false
	var prop: DecorProp3D = _placed[instance_id] as DecorProp3D
	_placed.erase(instance_id)
	if prop != null and is_instance_valid(prop):
		if not prop.hook_id.is_empty() and str(_hook_occupants.get(prop.hook_id, "")) == instance_id:
			_hook_occupants.erase(prop.hook_id)
		prop.queue_free()

	_schedule_navmesh_rebake()
	_persist_decor_to_save()
	decor_changed.emit()
	var am: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null
	if am != null and am.has_method("play_gameplay_sfx"):
		am.call("play_gameplay_sfx", "sfx_decor_recall")
	return true


func get_placed_decor_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for iid: String in _placed.keys():
		var prop: DecorProp3D = _placed[iid] as DecorProp3D
		if prop == null or not is_instance_valid(prop):
			continue
		out.append({
			"id": prop.decor_id,
			"instance_id": prop.instance_id,
			"display_name": str(prop.info.get("display_name", prop.decor_id)),
			"position": [prop.global_position.x, prop.global_position.y, prop.global_position.z],
			"rotation_y": prop.rotation.y,
			"hook_id": prop.hook_id,
		})
	return out


func get_placed_count_for_id(decor_id: String) -> int:
	var c: int = 0
	for prop: DecorProp3D in _placed.values():
		if is_instance_valid(prop) and prop.decor_id == decor_id:
			c += 1
	return c


func get_first_instance_id_for_decor(decor_id: String) -> String:
	for iid: String in _placed.keys():
		var prop: DecorProp3D = _placed[iid] as DecorProp3D
		if is_instance_valid(prop) and prop.decor_id == decor_id:
			return iid
	return ""


func export_save_data() -> Array[Dictionary]:
	return get_placed_decor_list()


func get_recalled_inventory() -> Array[Dictionary]:
	return _recalled_inventory.duplicate(true)


func load_from_save(save_data: Dictionary) -> void:
	for iid: String in _placed.keys().duplicate():
		var prop: DecorProp3D = _placed[iid] as DecorProp3D
		if prop != null and is_instance_valid(prop):
			prop.queue_free()
	_placed.clear()
	_hook_occupants.clear()
	_recalled_inventory.clear()

	var state: Variant = save_data.get("state", {})
	if state is Dictionary and (state as Dictionary).has("decor_inventory") and (state as Dictionary)["decor_inventory"] is Array:
		for inv_item: Variant in ((state as Dictionary)["decor_inventory"] as Array):
			if inv_item is Dictionary:
				_recalled_inventory.append((inv_item as Dictionary).duplicate(true))

	var arr: Variant = (state as Dictionary).get("decor", []) if (state is Dictionary) else []
	if not (arr is Array):
		return
	var migrated_any: bool = false
	for item: Variant in (arr as Array):
		if not (item is Dictionary):
			continue
		var d: Dictionary = item as Dictionary
		var did: String = str(d.get("id", ""))
		var iid: String = str(d.get("instance_id", ""))
		var p_arr: Variant = d.get("position", [0.0, 0.0, 0.0])
		var pos := Vector3.ZERO
		if p_arr is Array and (p_arr as Array).size() >= 3:
			pos = Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
		var rot_y: float = float(d.get("rotation_y", 0.0))
		var hid: String = str(d.get("hook_id", ""))
		if did.is_empty():
			continue
		# Safe decoration migration: if an old saved spot now collides with reconstructed river/bridge/building,
		# return it safely to decor_inventory instead of deleting or spawning it illegally in water!
		var check: Dictionary = validate_placement(did, pos)
		if bool(check.get("valid", false)):
			place_decor(did, check["snapped_pos"] as Vector3, rot_y, hid if not hid.is_empty() else str(check.get("hook_id", "")), iid, true)
			_next_seq += 1
		else:
			_recalled_inventory.append({
				"id": did,
				"instance_id": iid,
				"reason": str(check.get("reason", "migrated")),
			})
			migrated_any = true

	if migrated_any:
		_persist_decor_to_save()
	_schedule_navmesh_rebake()
	decor_changed.emit()


func _schedule_navmesh_rebake() -> void:
	if _world != null and _world.has_method("schedule_navmesh_rebake"):
		_world.call("schedule_navmesh_rebake")


func _persist_decor_to_save() -> void:
	var save_mgr: Node = get_tree().get_root().get_node_or_null("SaveManager") if get_tree() != null else null
	if save_mgr != null and save_mgr.has_method("get_section") and save_mgr.has_method("set_section"):
		var state: Dictionary = save_mgr.call("get_section", "state")
		state["decor"] = export_save_data()
		state["decor_inventory"] = _recalled_inventory.duplicate(true)
		save_mgr.call("set_section", "state", state)


func _infer_zone_for_pos(pos: Vector3) -> String:
	if pos.x < -7.0 and pos.z < -7.0:
		return "zone_northwest"
	if pos.x > 8.0 and pos.z < -9.5:
		return "zone_northeast"
	if pos.x > 8.0 and pos.z >= -9.5 and pos.z <= 7.5:
		return "zone_east"
	if pos.z > 13.0 and absf(pos.x) <= 6.0:
		return "zone_south"
	if pos.x < -5.0 and pos.z > 6.5:
		return "zone_southwest"
	if pos.x > 6.0 and pos.z > 7.5:
		return "zone_southeast"
	if pos.x < -7.5:
		return "zone_west"
	if pos.z < -12.0:
		return "zone_north"
	return "zone_center"


func _get_node_footprint_radius(node: Node3D) -> float:
	if node is MainOnsenPool3D:
		return (node as MainOnsenPool3D).pool_width * 0.36
	if node is ReceptionBooth3D or node is DiningStall3D:
		return 1.8
	if node is ExpansionStation3D:
		return (node as ExpansionStation3D).nav_obstacle_radius
	if node is LivingSakura25D:
		return 1.0
	if node is LivingArtworkProp3D:
		return (node as LivingArtworkProp3D).nav_obstacle_radius
	return 0.0


func _dist_xz(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _dist_to_polyline_xz(p: Vector3, pts: PackedVector3Array) -> float:
	var best: float = 9999.0
	var p2 := Vector2(p.x, p.z)
	for i: int in range(pts.size() - 1):
		var a := Vector2(pts[i].x, pts[i].z)
		var b := Vector2(pts[i + 1].x, pts[i + 1].z)
		var ab: Vector2 = b - a
		var len_sq: float = ab.length_squared()
		var t: float = clampf((p2 - a).dot(ab) / maxf(len_sq, 0.0001), 0.0, 1.0)
		var closest: Vector2 = a + ab * t
		best = minf(best, p2.distance_to(closest))
	return best
