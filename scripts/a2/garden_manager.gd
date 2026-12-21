extends DecorManager
## A2 adapter. The legacy MasterOnsenWorld manager keeps its original rules.
const Layout := preload("res://scripts/a2/garden_layout.gd")
const Visits := preload("res://scripts/a2/garden_visits.gd")
const SPACE := "a2_world_v1"
var host: A1SampleSliceWorld
var layout: Layout
var visits: Visits
var records := {}
var sites := {}
var flip := false
var message := ""
var wallet: RefCounted
var _stock_id := ""
var _writing := false
var mail: CanvasLayer
var _cache_key := []
var _light_age := 0.0
var _loaded := false
var _refresh_token := 0
var placement_revision := 0
var _restore_pending := false
var _retry: Timer


func attach(w: A1SampleSliceWorld, adapter: Layout) -> void:
	host = w
	wallet = get_node("/root/GameManager").sakura
	layout = adapter
	catalog.load_catalog()
	layout.setup(w)
	_chime_hooks = layout.hooks
	_decor_root = Node3D.new()
	_decor_root.name = "DecorRoot"
	w.add_child(_decor_root)
	visits = Visits.new(w, self)
	if wallet.enabled:
		mail = preload("res://scripts/a2/garden_letters.gd").new()
		add_child(mail)
		mail.setup(self)
	_retry = Timer.new()
	_retry.one_shot = true
	_retry.timeout.connect(_retry_restore)
	add_child(_retry)
	get_node("/root/SettingsManager").settings_changed.connect(_on_settings_changed)
	get_node("/root/ResortProgressionManager").zone_unlocked.connect(_zone_changed)
	resync()


func _zone_changed(_zone: String) -> void:
	_changed()


func resync() -> void:
	_refresh_token += 1
	var ticket := _refresh_token
	layout.synced = false
	_cache_key.clear()
	decor_changed.emit()
	while not layout.region_ready():
		await get_tree().physics_frame
		if ticket != _refresh_token or not is_inside_tree():
			return
	layout.sync_nav()
	load_from_save(get_node("/root/SaveManager").get_data())


func _exit_tree() -> void:
	_refresh_token += 1
	if visits:
		visits.clear()
	if wallet and wallet.enabled:
		wallet.leave_world()
	if layout:
		layout.release()
	cancel_preview()
	for pair in [
		["SettingsManager", "settings_changed", _on_settings_changed],
		["ResortProgressionManager", "zone_unlocked", _zone_changed]
	]:
		var source := get_node_or_null("/root/" + pair[0])
		if source and source.is_connected(pair[1], pair[2]):
			source.disconnect(pair[1], pair[2])


func _process(delta: float) -> void:
	if not _loaded:
		return
	visits.tick(delta)
	_light_age += delta
	if _light_age < 0.22:
		return
	_light_age = 0.0
	var tint := Color.WHITE.lerp(Color(0.53, 0.64, 0.85), host.env_3d.night_factor)
	for prop: DecorProp3D in _placed.values():
		if prop.visual_sprite:
			prop.visual_sprite.modulate = tint
		elif prop._shader_mat:
			prop._shader_mat.set_shader_parameter("tint_color", tint)
		if prop.info.attach_hook:
			prop.chime_near = false
			for ctrl: AnimalBehaviorController3D in host.guest_spawner.active_controllers.values():
				if (
					is_instance_valid(ctrl)
					and (
						layout.uv(ctrl.get_parent().global_position).distance_to(
							layout.uv(prop.global_position)
						)
						< 2.8
					)
				):
					prop.chime_near = true
					break


func edit_allowed(iid: String) -> bool:
	if not layout.synced or _writing or not _loaded or _restore_pending:
		message = "Đang chuẩn bị khu vườn"
		return false
	if not iid.is_empty() and (not records.has(iid) or visits.busy(iid)):
		message = "Khách đang dùng" if records.has(iid) else "Không tìm thấy món này"
		return false
	return true


func _stock(id: String, stock_id: String) -> Dictionary:
	for item in _recalled_inventory:
		if item.id == id and (stock_id.is_empty() or item.instance_id == stock_id):
			return item
	return {}


func start_placement_preview(id: String, iid: String = "", stock_id: String = "") -> bool:
	if not edit_allowed(iid) or not layout.specs.get(id, {}).get("available", false):
		return false
	var stock := {}
	if iid.is_empty():
		stock = _stock(id, stock_id)
		if stock.is_empty():
			message = "Không còn món này trong kho"
			return false
	elif records[iid].id != id or not stock_id.is_empty():
		return false
	cancel_preview()
	_stock_id = stock.get("instance_id", "")
	message = ""
	_preview_decor_id = id
	_moving_instance_id = iid
	flip = records.get(iid, stock).get("flip", false)
	_preview_prop = _spawn(id, "__preview__", Vector3.ZERO, "", flip, true)
	_preview_prop.hide()
	preview_state_changed.emit(true, id)
	return true


func _spawn(id: String, iid: String, pos: Vector3, hook: String, mirror: bool, ghost: bool) -> DecorProp3D:
	var prop := DecorProp3D.new()
	_decor_root.add_child(prop)
	prop.global_position = pos
	prop.configure(id, iid, layout.specs[id], hook, ghost)
	prop.mirror_garden(mirror)
	return prop


func cancel_preview() -> void:
	if is_instance_valid(_preview_prop):
		_preview_prop.hide()
	_cache_key.clear()
	flip = false
	# A caller may keep a validation result across confirmation.
	_last_validation = {}
	_stock_id = ""
	super.cancel_preview()


func validate_placement(id: String, pos: Vector3, ignore: String = "") -> Dictionary:
	return layout.check(id, pos, flip, sites, ignore)


func update_preview_world_pos(pos: Vector3) -> Dictionary:
	if not is_preview_active():
		return {"valid": false, "reason": "Chưa chọn món"}
	var key := [layout.uv(pos).snapped(Vector2.ONE * 0.25), flip, layout.version, layout.synced]
	if key != _cache_key:
		_cache_key = key
		_last_validation = validate_placement(_preview_decor_id, pos, _moving_instance_id)
		_preview_prop.global_position = _last_validation.snapped_pos
		_preview_prop.mirror_garden(flip)
		_preview_prop.set_preview_valid(_last_validation.valid)
		_preview_prop.show()
	message = _last_validation.reason
	return _last_validation


func screen_preview(screen: Vector2) -> Dictionary:
	if not is_preview_active():
		return {"valid": false, "reason": "Chưa chọn món"}
	var hit := host.camera_rig.raycast_ground(screen)
	if not hit.get("hit", false) or hit.get("collider") != host.terrain_body:
		_cache_key.clear()
		message = "Chọn mặt đất trong vườn"
		_last_validation = {"valid": false, "reason": message}
		_preview_prop.hide()
		return _last_validation
	var pos: Vector3 = hit.position
	if _preview_decor_id == "chime":
		for hook in layout.hooks.values():
			if host.camera_rig.camera.unproject_position(hook.global_position).distance_to(screen) < 46:
				pos = hook.global_position
				break
	return update_preview_world_pos(pos)


func confirm_preview_at(pos: Vector3) -> String:
	if (
		not is_preview_active()
		or not _last_validation.get("valid", false)
		or not pos.is_equal_approx(_last_validation.snapped_pos)
	):
		return ""
	var id := _preview_decor_id
	var iid := _moving_instance_id
	var result := _put(id, pos, iid, flip, _last_validation.hook_id, _stock_id)
	if not result.is_empty():
		cancel_preview()
	return result


func place_decor(
	id: String,
	pos: Vector3,
	rotation_y: float = 0.0,
	hook: String = "",
	forced_instance_id: String = "",
	skip_validation: bool = false
) -> String:
	if not is_zero_approx(rotation_y) or skip_validation or not forced_instance_id.is_empty():
		return ""
	return _put(id, pos, "", false, hook)


func move_decor(iid: String, pos: Vector3, hook: String = "") -> bool:
	if not records.has(iid):
		return false
	return not _put(records[iid].id, pos, iid, records[iid].get("flip", false), hook).is_empty()


func _put(id: String, pos: Vector3, iid: String, mirror: bool, hook: String, stock_id: String = "") -> String:
	if not edit_allowed(iid):
		return ""
	if not iid.is_empty() and (records[iid].id != id or not stock_id.is_empty()):
		return ""
	var site := layout.check(id, pos, mirror, sites, iid, hook)
	if not site.valid:
		message = site.reason
		return ""
	var item: Dictionary = records.get(iid, {}).duplicate(true)
	var inventory := _recalled_inventory.duplicate(true)
	if iid.is_empty():
		for i in inventory.size():
			if inventory[i].id == id and (stock_id.is_empty() or inventory[i].instance_id == stock_id):
				item = inventory.pop_at(i)
				iid = item.instance_id
				break
		if iid.is_empty() or records.has(iid):
			return ""
	var at: Vector3 = site.snapped_pos
	item.merge(
		{
			"id": id,
			"instance_id": iid,
			"position": [at.x, at.y, at.z],
			"hook_id": site.hook_id,
			"space": SPACE,
			"flip": mirror,
			"rotation_y": item.get("rotation_y", 0.0)
		},
		true
	)
	item.erase("reason")
	var next := records.duplicate()
	next[iid] = item
	var planned := sites.duplicate()
	planned[iid] = site
	var mesh := layout.prepare(planned)
	if not mesh:
		message = "Cần chừa lối cho khách"
		return ""
	if not _save(next, inventory):
		return ""
	layout.install(mesh)
	_replace(iid, item, site)
	_recalled_inventory = inventory
	visits.prioritize(iid)
	get_node("/root/TutorialManager").notify_event("decor_placed")
	get_node("/root/AudioManager").play_gameplay_sfx("sfx_decor_place")
	_changed()
	return iid


func recall_decor(iid: String) -> bool:
	if iid.is_empty() or not edit_allowed(iid):
		return false
	var next := records.duplicate()
	var inventory := _recalled_inventory.duplicate(true)
	inventory.append(next[iid].duplicate(true))
	next.erase(iid)
	if not _save(next, inventory, {"recall": iid} if wallet.enabled else {}):
		return false
	visits.invalidate(iid)
	_remove(iid)
	layout.install(layout.navigation.clipped(sites))
	_recalled_inventory = inventory
	if _moving_instance_id == iid:
		cancel_preview()
	get_node("/root/AudioManager").play_gameplay_sfx("sfx_decor_recall")
	_changed()
	return true


func owned(id: String) -> int:
	return get_placed_count_for_id(id) + _recalled_inventory.filter(func(d): return d.id == id).size()


func _new_copy(id: String, key: String, inventory: Array, placed: Dictionary) -> Dictionary:
	var iid := "garden_" + key
	while placed.has(iid) or inventory.any(func(d): return d.instance_id == iid):
		iid += "_"
	return {"id": id, "instance_id": iid, "flip": false}


func buy(id: String, sequence: int) -> String:
	if not edit_allowed("") or is_preview_active() or not wallet.enabled or not wallet.items.has(id) or not layout.specs[id].available:
		return ""
	var offer: Dictionary = wallet.items[id]
	if sequence != wallet.state.next_seq or wallet.state.balance < offer.price or owned(id) >= offer.max_owned:
		return ""
	if id == "chime" and owned(id) >= layout.hooks.size():
		return ""
	var inventory := _recalled_inventory.duplicate(true)
	var copy := _new_copy(id, "copy_%d" % sequence, inventory, records)
	inventory.append(copy)
	if not _save(records, inventory, {"purchase": id, "sequence": sequence}):
		return ""
	_recalled_inventory = inventory
	_changed()
	return copy.instance_id


func _save(next: Dictionary, inventory: Array, op: Dictionary = {}) -> bool:
	# Never release a hook, change inventory or spawn until the save succeeds.
	_writing = true
	var save := get_node("/root/SaveManager")
	var snapshot: Dictionary = save.get_data().duplicate(true)
	var state: Dictionary = snapshot.get("state", {}).duplicate(true)
	state.decor = next.values()
	state.decor_inventory = inventory
	save.set_section("state", state)
	var ok: bool = get_node("/root/GameManager").save_current_state(op)
	if not ok:
		var current: Dictionary = save.get_data()
		current.clear()
		current.merge(snapshot)
		message = "Không lưu được. Hãy thử lại."
	_writing = false
	return ok


func _remove(iid: String) -> void:
	if _placed.has(iid):
		var prop: DecorProp3D = _placed[iid]
		if _hook_occupants.get(prop.hook_id) == iid:
			_hook_occupants.erase(prop.hook_id)
		prop.hide()
		prop.queue_free()
		_placed.erase(iid)
		records.erase(iid)
		sites.erase(iid)


func _replace(iid: String, item: Dictionary, site: Dictionary) -> void:
	if records.get(iid) != item:
		_remove(iid)
		_placed[iid] = _spawn(item.id, iid, site.snapped_pos, item.hook_id, site.flip, false)
	if not item.hook_id.is_empty():
		_hook_occupants[item.hook_id] = iid
	records[iid] = item
	sites[iid] = site


func _changed() -> void:
	placement_revision += 1
	_cache_key.clear()
	message = ""
	if is_preview_active() and _last_validation.has("snapped_pos"):
		update_preview_world_pos(_last_validation.snapped_pos)
	decor_changed.emit()


func get_placed_decor_list() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	items.assign(records.values().duplicate(true))
	return items


func load_from_save(save_data: Dictionary) -> void:
	if not layout.synced or _writing:
		return
	var state: Dictionary = save_data.get("state", {})
	var next := {}
	var valid := {}
	var inventory: Array[Dictionary] = []
	var seen := {}
	var migrated := false
	# Allocate legacy IDs outside the namespace of all existing records,
	# including records still to come in the other list.
	var reserved := {}
	for field in ["decor", "decor_inventory"]:
		if state.get(field) is Array:
			for raw in state[field]:
				if raw is Dictionary:
					reserved[str(raw.get("instance_id", ""))] = true
	for field in ["decor", "decor_inventory"]:
		var items = state.get(field, [])
		if not items is Array:
			continue
		for raw in items:
			if not raw is Dictionary or not raw.has("id"):
				continue
			var item: Dictionary = raw.duplicate(true)
			item.id = str(item.id)
			var iid := str(item.get("instance_id", ""))
			if iid.is_empty():
				var index := seen.size()
				while iid.is_empty() or reserved.has(iid):
					iid = "legacy_%s_%d" % [field, index]
					index += 1
				reserved[iid] = true
				migrated = true
			item.instance_id = iid
			if seen.has(iid):
				migrated = true
				continue
			seen[iid] = true
			if field == "decor_inventory":
				inventory.append(item)
				continue
			var pos = item.get("position", [])
			var check := {"valid": false, "reason": "Vị trí thuộc bản đồ cũ"}
			if item.get("space", "") == SPACE and pos is Array and pos.size() == 3 and pos.all(_coordinate):
				item.hook_id = str(item.get("hook_id", ""))
				var point := Vector3(pos[0], pos[1], pos[2])
				if item.id == "chime" and not layout.hooks.has(item.hook_id):
					check.reason = "Không tìm thấy móc treo"
				else:
					check = layout.check(
						item.id, point, bool(item.get("flip", false)), valid, iid, item.hook_id
					)
					if check.valid and point.distance_to(check.snapped_pos) > 0.035:
						check = {"valid": false, "reason": "Vị trí đã đổi cao độ hoặc lệch ô"}
			if check.valid:
				item.hook_id = check.hook_id
				item.flip = check.flip
				next[iid] = item
				valid[iid] = check
			else:
				item.reason = check.reason
				inventory.append(item)
				migrated = true
	var mesh := layout.prepare(valid)
	if not mesh:
		# A building change may invalidate only one route. Keep the other
		# items in place and return the incompatible ones in the same save.
		var accepted := {}
		mesh = layout.navigation.base
		for iid in valid:
			accepted[iid] = valid[iid]
			var candidate := layout.prepare(accepted)
			if candidate:
				mesh = candidate
				continue
			accepted.erase(iid)
			next[iid].reason = "Cần chừa lối cho khách"
			inventory.append(next[iid])
			next.erase(iid)
			migrated = true
		valid = accepted
	var op := {}
	if wallet.enabled and not wallet.state.starter_granted:
		for id in wallet.items:
			if wallet.items[id].starter_quantity and not (inventory + next.values()).any(func(d): return d.id == id):
				inventory.append(_new_copy(id, "starter_" + id, inventory, next))
		op.starter = true
		migrated = true
	if migrated and not _save(next, inventory, op):
		_restore_pending = true
		_retry.start(3.0)
		decor_changed.emit()
		return
	_retry.stop()
	_restore_pending = false
	layout.install(mesh)
	for iid in records.keys():
		if not next.has(iid):
			visits.invalidate(iid)
			_remove(iid)
	for iid in next:
		if records.has(iid) and (records[iid] != next[iid] or sites[iid].slots != valid[iid].slots):
			visits.invalidate(iid)
		_replace(iid, next[iid], valid[iid])
	_recalled_inventory = inventory
	_loaded = true
	_changed()


func _coordinate(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


func _retry_restore() -> void:
	if is_inside_tree() and _restore_pending:
		load_from_save(get_node("/root/SaveManager").get_data())


# Find a starting view, never constrain dragging to these suggestions.
func suggestions(id := "") -> Array:
	var options := []
	if id.is_empty():
		id = _preview_decor_id
	if not layout.specs.has(id):
		return options
	var data: Dictionary = layout.specs[id]
	if data.attach_hook:
		for hook in layout.hooks.values():
			var r := validate_placement(id, hook.global_position, _moving_instance_id)
			if r.valid:
				options.append(r)
		return options
	var anchors := layout.beds.duplicate()
	if data.dual_pillar:
		anchors.push_front(anchors.pop_back())
	for bed in anchors:
		if not get_node("/root/ResortProgressionManager").is_zone_unlocked(bed.zone):
			continue
		for offset in [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN,
				Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
			var r := validate_placement(id, layout.ground(bed.center + offset), _moving_instance_id)
			if r.valid and r.bed == bed:
				options.append(r)
				break
	return options
