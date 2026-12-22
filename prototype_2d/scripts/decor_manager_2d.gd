class_name DecorManager2D
extends Node2D

## Yumori D5.7.8 — Complete 2D Isometric Decor Placement, Editing & Persistence Manager.
## - Full API parity with 3D GardenManager so ConceptHUD (Shop, Inventory, Collection,
##   Sakura wallet, Buy, Place, Locate, Move, Recall, Android Back) works seamlessly.
## - Real 2D visuals in WorldYSort (foot-anchored, isometric scale, flip_h, contact shadow, wind).
## - Unique instance_id per copy (supports multiple identical decor items without duplication).
## - Per-item footprint validation (solid colliders vs passable items, bounds, unlocked zones,
##   river, koi pond, bridges + approaches, facilities + entries/queues/slots, standing guests,
##   and non-blocking connectivity check without rebuilding gameplay AStar every drag frame).
## - Atomic SaveManager persistence (never double-charges or duplicates inventory).

const IsoProjection2D := preload("res://prototype_2d/scripts/iso_projection_2d.gd")
const ResortPaths := preload("res://prototype_2d/scripts/resort_paths.gd")
const GuestActor2D := preload("res://prototype_2d/scripts/guest_actor_2d.gd")

const CONFIG_PATH := "res://data/garden_a2.json"
const SPACE := "2d_iso_v1"

signal decor_changed()
signal preview_state_changed(active: bool, decor_id: String)

class Layout2D extends RefCounted:
	var specs: Dictionary = {}
	var beds: Array = []
	var hooks: Dictionary = {} # hook_id -> Dictionary{"id": String, "pos": Vector3}
	var synced: bool = true
	var _world: Node2D = null

	func uv(p: Vector3) -> Vector2:
		return ResortPaths.uv(p)

	func world(p: Vector2) -> Vector3:
		return ResortPaths.world(p)

	func ground(p: Vector2) -> Vector3:
		var wp := ResortPaths.world(p)
		if _world != null and _world.has_method("sample_terrain_height"):
			wp.y = float(_world.call("sample_terrain_height", wp))
		return wp

var host: Node2D = null
var catalog: ResortCatalog = ResortCatalog.new()
var layout: Layout2D = Layout2D.new()
var wallet: Variant = null

var records: Dictionary = {}       # instance_id -> Dictionary
var sites: Dictionary = {}         # instance_id -> validation Dictionary
var _placed_nodes: Dictionary = {} # instance_id -> Node2D
var _recalled_inventory: Array[Dictionary] = []
var _hook_occupants: Dictionary = {} # hook_id -> instance_id

var flip: bool = false
var message: String = ""
var placement_revision: int = 0
var _loaded: bool = false
var _restore_pending: bool = false
var _writing: bool = false

var _preview_decor_id: String = ""
var _moving_instance_id: String = ""
var _stock_id: String = ""
var _last_validation: Dictionary = {}
var _cache_key: Array = []
var _preview_node: Node2D = null
var _preview_sprite: Sprite2D = null

var _world_ysort: Node2D = null
var _flat_layer: Node2D = null
var _proj: IsoProjection2D = null
var _wind_mat: ShaderMaterial = null
var _tex_cache: Dictionary = {}
var _next_seq: int = 1
var _koi_uv: Vector2 = Vector2.ZERO
var _shrine_uv: Vector2 = Vector2.ZERO


func is_2d_decor_manager() -> bool:
	return true


func setup(
	p_host: Node2D,
	p_proj: IsoProjection2D,
	p_ysort: Node2D,
	p_flat_layer: Node2D,
	p_wind_mat: ShaderMaterial = null
) -> void:
	host = p_host
	_proj = p_proj
	_world_ysort = p_ysort
	_flat_layer = p_flat_layer
	_wind_mat = p_wind_mat
	layout._world = p_host

	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.get("sakura") != null:
		wallet = gm.get("sakura")
	else:
		wallet = {"enabled": false, "items": {}, "state": {"balance": 0, "next_seq": 1, "starter_granted": true}}

	catalog.load_catalog()
	_load_layout_specs()
	_setup_hooks_and_landmarks()

	var rp := get_node_or_null("/root/ResortProgressionManager")
	if rp != null and rp.has_signal("zone_unlocked") and not rp.is_connected("zone_unlocked", _on_zone_unlocked):
		rp.connect("zone_unlocked", _on_zone_unlocked)

	var save_mgr := get_node_or_null("/root/SaveManager")
	if save_mgr != null and save_mgr.has_method("get_data"):
		load_from_save(save_mgr.call("get_data") as Dictionary)
	else:
		_loaded = true
		decor_changed.emit()


func _on_zone_unlocked(_zone_id: String) -> void:
	_changed()


func _load_layout_specs() -> void:
	layout.specs.clear()
	layout.beds.clear()
	if not FileAccess.file_exists(CONFIG_PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
	if not (parsed is Dictionary):
		return
	var cfg: Dictionary = parsed as Dictionary
	for bed_raw in cfg.get("beds", []):
		if bed_raw is Dictionary:
			var bed: Dictionary = (bed_raw as Dictionary).duplicate(true)
			var c_arr: Array = bed.get("center", [0.0, 0.0])
			bed["center"] = Vector2(float(c_arr[0]), float(c_arr[1]))
			layout.beds.append(bed)

	var items_dict: Dictionary = cfg.get("items", {}) as Dictionary
	for id: String in items_dict.keys():
		var data: Dictionary = (items_dict[id] as Dictionary).duplicate(true)
		var info: Dictionary = catalog.get_decor_info(id)
		data.merge(info)
		data["garden"] = true
		var base_arr: Array = data.get("base", [1.0, 0.8])
		data["feet"] = Vector2(float(base_arr[0]), float(base_arr[1]))
		var piv_arr: Array = data.get("pivot", [0.5, 0.97])
		data["pivot_v2"] = Vector2(float(piv_arr[0]), float(piv_arr[1]))
		# Distinguish solid colliders (trees, benches, lanterns, statues, ponds, tables)
		# vs passable/walkable items (picnic mat, small flowers, hanging chimes)
		var passable: bool = id in ["picnic", "hydrangea", "chime"] or bool(data.get("attach_hook", false))
		data["blocks_nav"] = not passable
		data["lay_flat"] = bool(data.get("lay_flat", id in ["picnic", "zen"]))
		data["flip"] = bool(data.get("flip", true))
		data["attach_hook"] = bool(data.get("attach_hook", id == "chime"))
		data["dual_pillar"] = bool(data.get("dual_pillar", id == "torii"))
		var tex_path: String = str(data.get("texture_path", ""))
		var tex := _get_tex(tex_path)
		data["available"] = tex != null
		if tex != null:
			var tsz := tex.get_size()
			var w_m: float = float(data.get("width", 1.4))
			data["size"] = tsz * (w_m / maxf(tsz.x, 1.0))
		else:
			data["size"] = Vector2(1.4, 1.4)
		layout.specs[id] = data


func _setup_hooks_and_landmarks() -> void:
	layout.hooks.clear()
	var lay_path := "res://data/world_layout_a21.json"
	if FileAccess.file_exists(lay_path):
		var wl = JSON.parse_string(FileAccess.get_file_as_string(lay_path))
		if wl is Dictionary:
			var lm: Dictionary = (wl as Dictionary).get("landmarks", {}) as Dictionary
			if lm.has("koi"):
				var k: Array = lm["koi"]
				_koi_uv = Vector2(float(k[0]), float(k[1]))
			if lm.has("shrine"):
				var sh: Array = lm["shrine"]
				_shrine_uv = Vector2(float(sh[0]), float(sh[1]))
			if lm.has("entrance"):
				var e: Array = lm["entrance"]
				var ent_uv := Vector2(float(e[0]), float(e[1]))
				var left_wp := ResortPaths.world(ent_uv + Vector2(-1.67, 0.19))
				left_wp.y = 2.66
				var right_wp := ResortPaths.world(ent_uv + Vector2(1.67, 0.19))
				right_wp.y = 2.66
				layout.hooks["FurinLeft"] = {"id": "FurinLeft", "pos": left_wp}
				layout.hooks["FurinRight"] = {"id": "FurinRight", "pos": right_wp}


func _get_tex(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path) as Texture2D
	if t == null and FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var img := Image.new()
			if img.load_png_from_buffer(bytes) == OK and not img.is_empty():
				t = ImageTexture.create_from_image(img)
	if t != null:
		_tex_cache[path] = t
	return t


func is_preview_active() -> bool:
	return not _preview_decor_id.is_empty()


func edit_allowed(iid: String) -> bool:
	if not layout.synced or _writing or not _loaded or _restore_pending:
		message = "Đang chuẩn bị khu vườn"
		return false
	if not iid.is_empty() and not records.has(iid):
		message = "Không tìm thấy món này"
		return false
	return true


func get_placed_decor() -> Array[Dictionary]:
	return get_placed_decor_list()


func get_placed_decor_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rec in records.values():
		out.append((rec as Dictionary).duplicate(true))
	return out


func get_recalled_inventory() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in _recalled_inventory:
		out.append(item.duplicate(true))
	return out


func get_placed_count(decor_id: String = "") -> int:
	if decor_id.is_empty():
		return records.size()
	return get_placed_count_for_id(decor_id)


func get_placed_count_for_id(decor_id: String) -> int:
	var c := 0
	for rec: Dictionary in records.values():
		if str(rec.get("id", "")) == decor_id:
			c += 1
	return c


func get_placed_instances(decor_id: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rec: Dictionary in records.values():
		if decor_id.is_empty() or str(rec.get("id", "")) == decor_id:
			out.append(rec.duplicate(true))
	return out


func has_decor_placed(decor_id: String) -> bool:
	return get_placed_count_for_id(decor_id) > 0


func owned(id: String) -> int:
	var inv_c := 0
	for d: Dictionary in _recalled_inventory:
		if str(d.get("id", "")) == id:
			inv_c += 1
	return get_placed_count_for_id(id) + inv_c


func get_collider_obstacles() -> Array[Dictionary]:
	## Returns ONLY solid collider decor obstacles for ResortPaths.build()!
	var obs: Array[Dictionary] = []
	for iid: String in records.keys():
		var rec: Dictionary = records[iid] as Dictionary
		var did: String = str(rec.get("id", ""))
		var spec: Dictionary = layout.specs.get(did, {}) as Dictionary
		if not bool(spec.get("blocks_nav", true)):
			continue
		var p_arr: Array = rec.get("position", [0.0, 0.0, 0.0])
		var p3 := Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
		var feet: Vector2 = spec.get("feet", Vector2(1.0, 0.8)) as Vector2
		obs.append({
			"id": iid,
			"decor_id": did,
			"pos": p3,
			"half_uv": feet * 0.5 + Vector2(0.18, 0.18),
			"radius": maxf(feet.x, feet.y) * 0.5 + 0.18,
		})
	return obs


func grant_inventory_copy(decor_id: String, key_suffix: String = "") -> String:
	## Adds an owned copy directly into unplaced inventory (used by starter/tests/rewards).
	if not layout.specs.has(decor_id):
		return ""
	var suffix := key_suffix if not key_suffix.is_empty() else "item_%d" % _next_seq
	_next_seq += 1
	var copy := _new_copy(decor_id, suffix, _recalled_inventory, records)
	var next_inv := _recalled_inventory.duplicate(true)
	next_inv.append(copy)
	if not _save(records, next_inv):
		return ""
	_recalled_inventory = next_inv
	_changed()
	return str(copy["instance_id"])


func _new_copy(id: String, key: String, inventory: Array, placed: Dictionary) -> Dictionary:
	var iid := "decor2d_" + key
	while placed.has(iid) or inventory.any(func(d): return str(d.get("instance_id", "")) == iid):
		iid += "_"
	return {"id": id, "instance_id": iid, "flip": false}


func _stock(id: String, stock_id: String) -> Dictionary:
	for item: Dictionary in _recalled_inventory:
		if str(item.get("id", "")) == id and (stock_id.is_empty() or str(item.get("instance_id", "")) == stock_id):
			return item
	return {}


func buy(id: String, sequence: int) -> String:
	if not edit_allowed("") or is_preview_active():
		return ""
	if wallet == null or not bool(wallet.get("enabled")):
		return ""
	var items_map: Dictionary = wallet.get("items") as Dictionary
	if not items_map.has(id) or not bool(layout.specs.get(id, {}).get("available", false)):
		return ""
	var offer: Dictionary = items_map[id] as Dictionary
	var w_state: Dictionary = wallet.get("state") as Dictionary
	if sequence != int(w_state.get("next_seq", -1)) or int(w_state.get("balance", 0)) < int(offer.get("price", 0)) or owned(id) >= int(offer.get("max_owned", 1)):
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
	return str(copy["instance_id"])


func start_placement_preview(id: String, iid: String = "", stock_id: String = "") -> bool:
	if not edit_allowed(iid):
		return false
	if not layout.specs.has(id) or not bool(layout.specs[id].get("available", false)):
		message = "Thiếu artwork cho vật phẩm này"
		return false
	var stock := {}
	if iid.is_empty():
		stock = _stock(id, stock_id)
		if stock.is_empty():
			message = "Không còn món này trong kho"
			return false
	elif str(records[iid].get("id", "")) != id or not stock_id.is_empty():
		return false

	cancel_preview()
	_stock_id = str(stock.get("instance_id", ""))
	message = ""
	_preview_decor_id = id
	_moving_instance_id = iid
	flip = bool(records.get(iid, stock).get("flip", false))

	# Hide original placed node while moving it so there is no visual ghosting overlap
	if not iid.is_empty() and _placed_nodes.has(iid) and is_instance_valid(_placed_nodes[iid]):
		(_placed_nodes[iid] as Node2D).visible = false

	_create_preview_visual(id)
	preview_state_changed.emit(true, id)
	return true


func cancel_placement_preview() -> void:
	cancel_preview()


func cancel_preview() -> void:
	if _preview_node != null and is_instance_valid(_preview_node):
		_preview_node.queue_free()
	_preview_node = null
	_preview_sprite = null
	if not _moving_instance_id.is_empty() and _placed_nodes.has(_moving_instance_id) and is_instance_valid(_placed_nodes[_moving_instance_id]):
		(_placed_nodes[_moving_instance_id] as Node2D).visible = true
	var was_active := not _preview_decor_id.is_empty()
	_preview_decor_id = ""
	_moving_instance_id = ""
	_stock_id = ""
	_cache_key.clear()
	_last_validation = {}
	flip = false
	if was_active:
		preview_state_changed.emit(false, "")


func _create_preview_visual(id: String) -> void:
	var spec: Dictionary = layout.specs[id]
	var tex := _get_tex(str(spec.get("texture_path", "")))
	var container := _flat_layer if bool(spec.get("lay_flat", false)) else _world_ysort
	if container == null or tex == null or _proj == null:
		return
	var anchor := Node2D.new()
	anchor.name = "DecorPreview2D_" + id
	anchor.z_index = 6
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.centered = false
	var tsz := tex.get_size()
	var w_m: float = float(spec.get("width", 1.4))
	var sc: float = (w_m * _proj.ppu) / maxf(tsz.x, 1.0)
	sp.scale = Vector2(sc, sc)
	var piv: Vector2 = spec.get("pivot_v2", Vector2(0.5, 0.97)) as Vector2
	sp.offset = Vector2(-tsz.x * piv.x, -tsz.y * piv.y)
	sp.flip_h = flip
	anchor.add_child(sp)
	anchor.visible = false
	container.add_child(anchor)
	_preview_node = anchor
	_preview_sprite = sp


func update_preview_world_pos(pos: Vector3) -> Dictionary:
	if not is_preview_active():
		return {"valid": false, "reason": "Chưa chọn món"}
	var uv_snap := ResortPaths.uv(pos).snapped(Vector2.ONE * 0.25)
	var key := [uv_snap, flip, placement_revision]
	if key != _cache_key:
		_cache_key = key
		# During drag: skip heavy connectivity BFS until confirm (lightweight O(1) checks only!)
		_last_validation = validate_placement(_preview_decor_id, pos, _moving_instance_id, false)
		_sync_preview_visual()
	message = str(_last_validation.get("reason", ""))
	return _last_validation


func screen_preview(screen: Vector2) -> Dictionary:
	if not is_preview_active() or host == null or host.camera_rig == null:
		return {"valid": false, "reason": "Chưa chọn món"}
	var pos: Vector3 = host.camera_rig.screen_to_ground_xz(screen, 0.0)
	if _preview_decor_id == "chime":
		for h: Dictionary in layout.hooks.values():
			var h_scr: Vector2 = host.camera_rig.world_to_screen(h["pos"] as Vector3)
			if h_scr.distance_to(screen) < 56.0:
				pos = h["pos"] as Vector3
				break
	return update_preview_world_pos(pos)


func _sync_preview_visual() -> void:
	if _preview_node == null or not is_instance_valid(_preview_node) or _proj == null:
		return
	var snapped: Vector3 = _last_validation.get("snapped_pos", Vector3.ZERO) as Vector3
	var valid: bool = bool(_last_validation.get("valid", false))
	_preview_node.position = _proj.world_ground_to_2d(snapped.x, snapped.z)
	if _preview_sprite != null:
		_preview_sprite.position = Vector2(0.0, _proj.height_offset_y(snapped.y))
		_preview_sprite.flip_h = flip
		# Pastel green when valid, soft red when invalid
		_preview_sprite.modulate = Color(0.74, 1.0, 0.78, 0.86) if valid else Color(1.0, 0.54, 0.48, 0.84)
	_preview_node.visible = true


func confirm_preview_at(pos: Vector3) -> String:
	if not is_preview_active():
		return ""
	var id := _preview_decor_id
	var iid := _moving_instance_id
	var stock_id := _stock_id
	var mirror := flip
	var res := validate_placement(id, pos, iid, true)
	_last_validation = res
	if not bool(res.get("valid", false)):
		message = str(res.get("reason", "Không thể đặt tại vị trí này"))
		_sync_preview_visual()
		return ""
	var placed_iid := _put(id, res["snapped_pos"] as Vector3, iid, mirror, str(res.get("hook_id", "")), stock_id)
	if not placed_iid.is_empty():
		cancel_preview()
	return placed_iid


func place_decor(
	id: String,
	pos: Vector3,
	_rotation_y: float = 0.0,
	hook: String = "",
	forced_instance_id: String = "",
	skip_validation: bool = false
) -> String:
	if skip_validation or not forced_instance_id.is_empty():
		return ""
	return _put(id, pos, "", false, hook)


func move_decor(iid: String, pos: Vector3, hook: String = "", new_flip: Variant = null) -> bool:
	if not records.has(iid):
		return false
	var mirror: bool = bool(records[iid].get("flip", false)) if new_flip == null else bool(new_flip)
	return not _put(str(records[iid]["id"]), pos, iid, mirror, hook).is_empty()


func _put(id: String, pos: Vector3, iid: String, mirror: bool, hook: String, stock_id: String = "") -> String:
	if not edit_allowed(iid):
		return ""
	if not iid.is_empty() and (str(records[iid].get("id", "")) != id or not stock_id.is_empty()):
		return ""
	var site := validate_placement(id, pos, iid, true, hook)
	if not bool(site.get("valid", false)):
		message = str(site.get("reason", "Không thể đặt tại vị trí này"))
		return ""

	var item: Dictionary = (records.get(iid, {}) as Dictionary).duplicate(true)
	var inventory := _recalled_inventory.duplicate(true)
	if iid.is_empty():
		for i in range(inventory.size()):
			if str(inventory[i].get("id", "")) == id and (stock_id.is_empty() or str(inventory[i].get("instance_id", "")) == stock_id):
				item = inventory.pop_at(i)
				iid = str(item["instance_id"])
				break
		if iid.is_empty() or records.has(iid):
			message = "Không còn món này trong kho"
			return ""

	var at: Vector3 = site["snapped_pos"] as Vector3
	item.merge({
		"id": id,
		"instance_id": iid,
		"position": [at.x, at.y, at.z],
		"hook_id": str(site.get("hook_id", "")),
		"space": SPACE,
		"flip": mirror,
		"rotation_y": float(item.get("rotation_y", 0.0)),
	}, true)
	item.erase("reason")

	var next := records.duplicate()
	next[iid] = item
	if not _save(next, inventory):
		return ""

	_recalled_inventory = inventory
	_replace_visual(iid, item, site)
	var tut := get_node_or_null("/root/TutorialManager")
	if tut != null and tut.has_method("notify_event"):
		tut.call("notify_event", "decor_placed")
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and audio.has_method("play_gameplay_sfx"):
		audio.call("play_gameplay_sfx", "sfx_decor_place")
	_changed()
	return iid


func recall_decor(iid: String) -> bool:
	if iid.is_empty() or not edit_allowed(iid):
		return false
	var next := records.duplicate()
	var inventory := _recalled_inventory.duplicate(true)
	var copy: Dictionary = (next[iid] as Dictionary).duplicate(true)
	copy.erase("reason")
	inventory.append(copy)
	next.erase(iid)
	var op := {"recall": iid} if (wallet != null and bool(wallet.get("enabled"))) else {}
	if not _save(next, inventory, op):
		return false
	_remove_visual(iid)
	_recalled_inventory = inventory
	if _moving_instance_id == iid:
		cancel_preview()
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and audio.has_method("play_gameplay_sfx"):
		audio.call("play_gameplay_sfx", "sfx_decor_recall")
	_changed()
	return true


func remove_decor(decor_id: String) -> bool:
	for iid: String in records.keys():
		if str(records[iid].get("id", "")) == decor_id:
			return recall_decor(iid)
	return false


func validate_placement(
	id: String,
	world_pos: Vector3,
	ignore_iid: String = "",
	check_connectivity: bool = false,
	forced_hook: String = ""
) -> Dictionary:
	var spec: Dictionary = layout.specs.get(id, {}) as Dictionary
	if spec.is_empty() or host == null:
		return {"valid": false, "reason": "Không rõ vật phẩm", "snapped_pos": world_pos, "hook_id": "", "flip": flip}

	# 1. Hanging chimes must attach to a free hook
	if bool(spec.get("attach_hook", false)):
		var best_hid := ""
		var best_dist := 4.0
		for hid: String in layout.hooks.keys():
			if not forced_hook.is_empty() and hid != forced_hook:
				continue
			var occ: String = str(_hook_occupants.get(hid, ""))
			if not occ.is_empty() and occ != ignore_iid:
				continue
			var hp: Vector3 = layout.hooks[hid]["pos"] as Vector3
			var d := Vector2(world_pos.x - hp.x, world_pos.z - hp.z).length()
			if d < best_dist:
				best_dist = d
				best_hid = hid
		if best_hid.is_empty():
			return {"valid": false, "reason": "Chỉ treo được ở móc trống trên cổng", "snapped_pos": world_pos, "hook_id": "", "flip": false}
		return {"valid": true, "reason": "", "snapped_pos": layout.hooks[best_hid]["pos"], "hook_id": best_hid, "flip": false, "bed": {"name": "Mái cổng"}}

	var p_uv := ResortPaths.uv(world_pos).snapped(Vector2.ONE * 0.25)
	var snapped := layout.ground(p_uv)
	var feet: Vector2 = spec.get("feet", Vector2(1.0, 0.8)) as Vector2
	var half := feet * 0.5
	var rad := maxf(half.x, half.y)
	var blocks_nav := bool(spec.get("blocks_nav", true))
	var bed := _nearest_bed(p_uv)

	# 2. Map bounds check
	var cell := Vector2i(int(roundf(p_uv.x / ResortPaths.STEP)), int(roundf(p_uv.y / ResortPaths.STEP)))
	if not ResortPaths.REGION.grow(-2).has_point(cell):
		return {"valid": false, "reason": "Ngoài giới hạn khu nghỉ dưỡng", "snapped_pos": snapped, "hook_id": "", "flip": flip, "bed": bed}

	# 3. Unlocked zone check
	var rp := get_node_or_null("/root/ResortProgressionManager")
	if rp != null and rp.has_method("is_zone_unlocked") and bed.has("zone"):
		if not bool(rp.call("is_zone_unlocked", str(bed["zone"]))):
			return {"valid": false, "reason": "Khu vực này chưa mở khóa", "snapped_pos": snapped, "hook_id": "", "flip": flip, "bed": bed}

	# 4. River & Koi pond check (even passable decor cannot sit in water)
	for seg: Dictionary in host._river_segments:
		var a: Vector2 = seg["a"] as Vector2
		var b: Vector2 = seg["b"] as Vector2
		var hw: float = float(seg.get("half_w", 1.35)) + rad + 0.45
		if _dist_point_to_seg_2d(Vector2(snapped.x, snapped.z), a, b) < hw:
			return {"valid": false, "reason": "Không thể đặt dưới lòng sông", "snapped_pos": snapped, "hook_id": "", "flip": flip, "bed": bed}
	if _koi_uv != Vector2.ZERO:
		var dk := (p_uv - _koi_uv).abs()
		if dk.x < 2.45 + half.x and dk.y < 1.70 + half.y:
			return {"valid": false, "reason": "Không thể đặt lên ao cá koi", "snapped_pos": snapped, "hook_id": "", "flip": flip, "bed": bed}

	# 5. Bridges & both bridge approaches
	for b in host.get_bridges():
		var lxz: Vector2 = b.world_to_local_xz(snapped)
		if absf(lxz.x) < b.span_length * 0.55 + rad + 1.2 and absf(lxz.y) < b.deck_width * 0.65 + rad + 0.8:
			return {"valid": false, "reason": "Không thể đặt lên cầu hoặc đầu cầu", "snapped_pos": snapped, "hook_id": "", "flip": flip, "bed": bed}
		for fwd in [true, false]:
			var ap: Vector3 = b.get_approach_point(fwd)
			if Vector2(snapped.x - ap.x, snapped.z - ap.z).length() < rad + 1.65:
				return {"valid": false, "reason": "Chừa khoảng trống ở đầu cầu", "snapped_pos": snapped, "hook_id": "", "flip": flip, "bed": bed}

	# 6. Facilities, plots, entries, exits, queues, and service slots
	var paths: ResortPaths = host.paths
	if paths != null:
		if not paths.is_walkable_world(snapped):
			return {"valid": false, "reason": "Vị trí đang vướng công trình hoặc cây cối", "snapped_pos": snapped, "hook_id": "", "flip": flip, "bed": bed}
		if blocks_nav:
			# Ensure all 4 footprint corners are clear of static world obstacles
			for cx in [-half.x, half.x]:
				for cy in [-half.y, half.y]:
					var corner_wp := ResortPaths.world(p_uv + Vector2(cx, cy))
					if not paths.is_walkable_world(corner_wp):
						return {"valid": false, "reason": "Vướng công trình hoặc vật cản xung quanh", "snapped_pos": snapped, "hook_id": "", "flip": flip, "bed": bed}

		# Keep entrance, exit, facility entries, exits, and queues strictly clear
		var clear_pts: Array[Vector3] = [paths.entrance_pos, paths.exit_pos]
		for ep: Vector3 in paths.entries.values():
			clear_pts.append(ep)
		for xp: Vector3 in paths.exits.values():
			clear_pts.append(xp)
		for qarr in paths.queues.values():
			for qp: Vector3 in (qarr as Array):
				clear_pts.append(qp)
		var min_clear := (rad + 1.15) if blocks_nav else (rad + 0.45)
		for cp: Vector3 in clear_pts:
			if Vector2(snapped.x - cp.x, snapped.z - cp.z).length() < min_clear:
				return {"valid": false, "reason": "Cần chừa lối ra vào công trình và hàng chờ", "snapped_pos": snapped, "hook_id": "", "flip": flip, "bed": bed}

	# 7. Overlap with other placed decor instances (using per-item footprints)
	for other_iid: String in records.keys():
		if other_iid == ignore_iid:
			continue
		var orec: Dictionary = records[other_iid] as Dictionary
		var ospec: Dictionary = layout.specs.get(str(orec.get("id", "")), {}) as Dictionary
		if bool(ospec.get("attach_hook", false)):
			continue
		var op_arr: Array = orec.get("position", [0.0, 0.0, 0.0])
		var o_uv := ResortPaths.uv(Vector3(float(op_arr[0]), 0.0, float(op_arr[2])))
		var o_half: Vector2 = (ospec.get("feet", Vector2(1.0, 0.8)) as Vector2) * 0.5
		var d_uv := (p_uv - o_uv).abs()
		if d_uv.x < half.x + o_half.x + 0.15 and d_uv.y < half.y + o_half.y + 0.15:
			return {"valid": false, "reason": "Đang chồng lên vật phẩm trang trí khác", "snapped_pos": snapped, "hook_id": "", "flip": flip, "bed": bed}

	# 8. Standing animal overlap check
	if blocks_nav and host.has_method("get_guests"):
		for g: GuestActor2D in host.get_guests():
			if is_instance_valid(g):
				var gd := Vector2(snapped.x - g.world_pos.x, snapped.z - g.world_pos.z).length()
				if gd < rad + 0.65:
					return {"valid": false, "reason": "Đang có khách đứng tại vị trí này", "snapped_pos": snapped, "hook_id": "", "flip": flip, "bed": bed}

	# 9. Connectivity check before confirming (never rebuilds gameplay graph during drag!)
	if check_connectivity and blocks_nav and paths != null:
		if not paths.can_block_without_disconnecting(p_uv, half + Vector2(0.18, 0.18)):
			return {"valid": false, "reason": "Không được chặn kín lối đi tới công trình", "snapped_pos": snapped, "hook_id": "", "flip": flip, "bed": bed}

	return {"valid": true, "reason": "", "snapped_pos": snapped, "hook_id": "", "flip": flip, "bed": bed}


func _nearest_bed(p_uv: Vector2) -> Dictionary:
	var best: Dictionary = {"id": "willow", "name": "Khu vườn", "zone": "zone_center"}
	var best_d := INF
	for bed: Dictionary in layout.beds:
		var d := p_uv.distance_to(bed["center"] as Vector2)
		if d < best_d:
			best_d = d
			best = bed
	return best


static func _dist_point_to_seg_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func suggestions(id: String = "") -> Array:
	var target_id := id if not id.is_empty() else _preview_decor_id
	var out: Array = []
	if not layout.specs.has(target_id):
		return out
	var spec: Dictionary = layout.specs[target_id]
	if bool(spec.get("attach_hook", false)):
		for h: Dictionary in layout.hooks.values():
			var r := validate_placement(target_id, h["pos"] as Vector3, _moving_instance_id, false)
			if bool(r.get("valid", false)):
				out.append(r)
		return out
	var rp := get_node_or_null("/root/ResortProgressionManager")
	for bed: Dictionary in layout.beds:
		if rp != null and rp.has_method("is_zone_unlocked") and not bool(rp.call("is_zone_unlocked", str(bed.get("zone", "zone_center")))):
			continue
		var center: Vector2 = bed["center"] as Vector2
		for offset: Vector2 in [
			Vector2.ZERO, Vector2(1.5, 0), Vector2(-1.5, 0), Vector2(0, 1.5), Vector2(0, -1.5),
			Vector2(2.5, 1.5), Vector2(-2.5, 1.5), Vector2(2.5, -1.5), Vector2(-2.5, -1.5)
		]:
			var wp := layout.ground(center + offset)
			var r := validate_placement(target_id, wp, _moving_instance_id, false)
			if bool(r.get("valid", false)):
				out.append(r)
				break
	return out


func pick_placed_at_screen(screen_pos: Vector2) -> String:
	## Picks the closest front-most placed decor instance under a screen coordinate (for long-press edit).
	if host == null or host.camera_rig == null or _proj == null:
		return ""
	var best_iid := ""
	var best_y := -INF
	for iid: String in records.keys():
		var rec: Dictionary = records[iid] as Dictionary
		var spec: Dictionary = layout.specs.get(str(rec.get("id", "")), {}) as Dictionary
		var p_arr: Array = rec.get("position", [0.0, 0.0, 0.0])
		var wp := Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
		var foot_scr: Vector2 = host.camera_rig.world_to_screen(wp)
		var sz_m: Vector2 = spec.get("size", Vector2(1.4, 1.4)) as Vector2
		var zm: float = host.camera_rig.camera.zoom.x if host.camera_rig.camera != null else 1.0
		var half_w := maxf(34.0, sz_m.x * _proj.ppu * zm * 0.45)
		var h_px := maxf(46.0, sz_m.y * _proj.ppu * zm * 0.85)
		var piv: Vector2 = spec.get("pivot_v2", Vector2(0.5, 0.97)) as Vector2
		var rect := Rect2(foot_scr.x - half_w, foot_scr.y - h_px * piv.y, half_w * 2.0, h_px)
		if rect.has_point(screen_pos) and foot_scr.y > best_y:
			best_y = foot_scr.y
			best_iid = iid
	return best_iid


func _replace_visual(iid: String, item: Dictionary, site: Dictionary) -> void:
	_remove_visual(iid)
	var id := str(item["id"])
	var spec: Dictionary = layout.specs.get(id, {}) as Dictionary
	var tex := _get_tex(str(spec.get("texture_path", "")))
	var container := _flat_layer if bool(spec.get("lay_flat", false)) else _world_ysort
	if container != null and tex != null and _proj != null:
		var wp: Vector3 = site["snapped_pos"] as Vector3
		var anchor := Node2D.new()
		anchor.name = "Decor2D_" + iid
		anchor.position = _proj.world_ground_to_2d(wp.x, wp.z)

		# Soft contact shadow for non-flat, non-hook items
		if not bool(spec.get("lay_flat", false)) and not bool(spec.get("attach_hook", false)):
			var sh := Sprite2D.new()
			sh.name = "Shadow"
			sh.texture = GuestActor2D._get_shadow_texture()
			var feet: Vector2 = spec.get("feet", Vector2(1.2, 0.8)) as Vector2
			sh.scale = Vector2(feet.x * 1.1, feet.y * 0.65)
			sh.modulate = Color(0.16, 0.12, 0.08, 0.28)
			sh.z_index = -1
			sh.position = Vector2(0.0, _proj.height_offset_y(wp.y))
			anchor.add_child(sh)

		var sp := Sprite2D.new()
		sp.name = "Sprite"
		sp.texture = tex
		sp.centered = false
		var tsz := tex.get_size()
		var w_m: float = float(spec.get("width", 1.4))
		var sc: float = (w_m * _proj.ppu) / maxf(tsz.x, 1.0)
		sp.scale = Vector2(sc, sc)
		var piv: Vector2 = spec.get("pivot_v2", Vector2(0.5, 0.97)) as Vector2
		sp.offset = Vector2(-tsz.x * piv.x, -tsz.y * piv.y)
		sp.position = Vector2(0.0, _proj.height_offset_y(wp.y))
		sp.flip_h = bool(item.get("flip", false))
		if _wind_mat != null and str(spec.get("motion", "")) == "wind":
			sp.material = _wind_mat
		anchor.add_child(sp)
		container.add_child(anchor)
		_placed_nodes[iid] = anchor

	var hid := str(item.get("hook_id", ""))
	if not hid.is_empty():
		_hook_occupants[hid] = iid
	records[iid] = item
	sites[iid] = site


func _remove_visual(iid: String) -> void:
	if _placed_nodes.has(iid):
		var n: Node2D = _placed_nodes[iid] as Node2D
		if is_instance_valid(n):
			n.queue_free()
		_placed_nodes.erase(iid)
	if records.has(iid):
		var hid := str(records[iid].get("hook_id", ""))
		if not hid.is_empty() and _hook_occupants.get(hid, "") == iid:
			_hook_occupants.erase(hid)
		records.erase(iid)
	sites.erase(iid)


func _changed() -> void:
	placement_revision += 1
	_cache_key.clear()
	message = ""
	if is_preview_active() and _last_validation.has("snapped_pos"):
		update_preview_world_pos(_last_validation["snapped_pos"] as Vector3)
	decor_changed.emit()


func _save(next: Dictionary, inventory: Array, op: Dictionary = {}) -> bool:
	_writing = true
	var save_mgr := get_node_or_null("/root/SaveManager")
	var gm := get_node_or_null("/root/GameManager")
	if save_mgr == null or gm == null:
		_writing = false
		return true
	var snapshot: Dictionary = (save_mgr.call("get_data") as Dictionary).duplicate(true)
	var state: Dictionary = (snapshot.get("state", {}) as Dictionary).duplicate(true)
	state["decor"] = next.values()
	state["decor_inventory"] = inventory
	save_mgr.call("set_section", "state", state)
	var ok: bool = bool(gm.call("save_current_state", op))
	if not ok:
		var cur: Dictionary = save_mgr.call("get_data") as Dictionary
		cur.clear()
		cur.merge(snapshot)
		message = "Không lưu được. Hãy thử lại."
	_writing = false
	return ok


func load_from_save(save_data: Dictionary) -> void:
	if _writing:
		return
	for iid: String in _placed_nodes.keys():
		_remove_visual(iid)
	records.clear()
	sites.clear()
	_hook_occupants.clear()

	var state: Dictionary = save_data.get("state", {}) as Dictionary
	var next_placed: Dictionary = {}
	var next_sites: Dictionary = {}
	var inventory: Array[Dictionary] = []
	var seen: Dictionary = {}
	var migrated := false

	for field: String in ["decor", "decor_inventory"]:
		var arr = state.get(field, [])
		if not (arr is Array):
			continue
		for raw in (arr as Array):
			if not (raw is Dictionary) or not (raw as Dictionary).has("id"):
				continue
			var item: Dictionary = (raw as Dictionary).duplicate(true)
			item["id"] = str(item["id"])
			var iid := str(item.get("instance_id", ""))
			if iid.is_empty():
				iid = "legacy_%s_%d" % [field, seen.size()]
				migrated = true
			item["instance_id"] = iid
			if seen.has(iid):
				migrated = true
				continue
			seen[iid] = true
			if field == "decor_inventory":
				inventory.append(item)
				continue

			var pos_arr = item.get("position", [])
			var valid_item := false
			var site := {}
			if pos_arr is Array and (pos_arr as Array).size() == 3:
				var wp := Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
				if layout.specs.has(item["id"]):
					var bed := _nearest_bed(ResortPaths.uv(wp))
					site = {
						"valid": true,
						"reason": "",
						"snapped_pos": wp,
						"hook_id": str(item.get("hook_id", "")),
						"flip": bool(item.get("flip", false)),
						"bed": bed,
					}
					valid_item = true
			if valid_item:
				next_placed[iid] = item
				next_sites[iid] = site
			else:
				item["reason"] = "Vị trí thuộc bản đồ cũ"
				inventory.append(item)
				migrated = true

	var op := {}
	if wallet != null and bool(wallet.get("enabled")):
		var w_state: Dictionary = wallet.get("state") as Dictionary
		if not bool(w_state.get("starter_granted", false)):
			var w_items: Dictionary = wallet.get("items") as Dictionary
			for id: String in w_items.keys():
				if int(w_items[id].get("starter_quantity", 0)) > 0:
					var already := inventory.any(func(d): return str(d.get("id", "")) == id) or next_placed.values().any(func(d): return str(d.get("id", "")) == id)
					if not already:
						inventory.append(_new_copy(id, "starter_" + id, inventory, next_placed))
			op["starter"] = true
			migrated = true

	if migrated:
		_save(next_placed, inventory, op)

	_recalled_inventory = inventory
	for iid: String in next_placed.keys():
		_replace_visual(iid, next_placed[iid] as Dictionary, next_sites[iid] as Dictionary)
	_loaded = true
	_restore_pending = false
	_changed()
