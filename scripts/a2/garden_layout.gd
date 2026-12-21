extends RefCounted
## UV metres in the village axes. The placement test and the one A2 bake
## share these bed boundaries. No saved or preview transform enters the bake.
const CONFIG := "res://data/garden_a2.json"
const CLEARANCE := 0.50
const PILLAR := 1.05
const Crowd := preload("res://scripts/a2/life/resort_crowd.gd")
var beds: Array = []
var specs: Dictionary
var world: A1SampleSliceWorld
var nav: RID
var version := 0
var synced := false
var hooks := {}
var masks := {}
var _blocked: Array[Rect2] = []
var _views: Array[Rect2] = []
var _bridges: Array[Rect2] = []
var _water: Array[Rect2] = []
var _triangles := {}
var _bank_line: Array[Dictionary]
var _catalog := ResortCatalog.new()


func _init() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	specs = config.items
	for bed: Dictionary in config.beds:
		var poly := PackedVector2Array()
		for xy in bed.polygon:
			poly.append(Vector2(xy[0], xy[1]))
		var bounds := Rect2(poly[0], Vector2.ZERO)
		for pt in poly:
			bounds = bounds.expand(pt)
		bed.poly = poly
		bed.bounds = bounds
		beds.append(bed)


func reserve(w: A1SampleSliceWorld, source: NavigationMeshSourceGeometryData3D) -> void:
	synced = false
	version = NavigationServer3D.map_get_iteration_id(w.get_world_3d().navigation_map)
	for bed in beds:
		var rect: Rect2 = bed.bounds
		if bed.id == "gate":
			for side in [-1, 1]:
				# Leave one narrow continuous strip along the axis of the arch.
				var center := rect.get_center() + Vector2(side * 1.20, 0)
				w._ground._block(source, center.x - 0.99, center.x + 0.99, center.y - 1.1, center.y + 1.1)
		else:
			w._exclude_footprint(source, rect.get_center(), rect.size * 0.5 + Vector2.ONE * 0.76)


func uv(p: Vector3) -> Vector2:
	return Vector2(p.x - p.z, p.x + p.z) * sqrt(0.5)


func ground(p: Vector2) -> Vector3:
	return world._on_ground(p)


func box(p: Vector2, size: Vector2) -> Rect2:
	return Rect2(p - size * 0.5, size)


func _project(p: Vector2) -> Vector2:
	return p - Vector2.DOWN * ground(p).y * world.camera_rig.height_to_uv()


func _protect(rect: Rect2) -> void:
	_blocked.append(rect)
	var screen := rect
	screen.position = _project(rect.position)
	_views.append(screen.grow_individual(0.1, 1.35, 0.1, 0.05))


func setup(w: A1SampleSliceWorld) -> void:
	world = w
	nav = w.get_world_3d().navigation_map
	_bank_line = w.river_3d.get_dense_river_samples()
	for s in _bank_line:
		_water.append(box(uv(s.world_pos), Vector2.ONE * (s.width + 0.95)))
	for bid: String in w._layout.sites:
		var site: Dictionary = w._layout.sites[bid]
		var c: Vector2 = w._site(bid)
		_protect(box(c, w._uv(site.size)).grow(0.16))
		for key in ["service", "sight", "fx"]:
			var r: Array = site[key]
			_protect(Rect2(c.x + r[0], c.y + r[1], r[2] - r[0], r[3] - r[1]))
		for key in site.local:
			_protect(box(w._site(bid, key), Vector2(1.55, 1.55)))
	for bridge: Dictionary in w._layout.bridges.values():
		var a: Vector2 = w._uv(bridge.A)
		var b: Vector2 = w._uv(bridge.B)
		var corridor := Rect2(a, b - a).abs().grow(1.85)
		_bridges.append(corridor)
		_protect(corridor)
	for key in w._layout.landmarks:
		var size := Vector2(5.3, 3.8) if key in ["koi", "shrine"] else Vector2(2.4, 2.4)
		_protect(box(w._land(key), size))
	for item in w._scenery_bases:
		_blocked.append(item)
	for item in w._nav_carve_circles:
		_blocked.append(box(uv(item.pos), Vector2.ONE * item.radius * 2))
	for pin in w._night_garden.standing_lamps():
		_blocked.append(box(w._uv(pin.uv), Vector2.ONE))
	for pt in w.get_node("InterestPoints").get_children():
		if pt is Node3D:
			_blocked.append(box(uv(pt.global_position), Vector2(1.4, 1.4)))
	for district in Crowd.DISTRICTS:
		for offset in district[2]:
			_blocked.append(box(w._site(district[0]) + w._uv(offset), Vector2(1.6, 1.6)))
		for gate in district[3]:
			_blocked.append(box(w._uv(gate), Vector2(1.5, 1.5)))
	for side in [-1, 1]:
		var hook := Marker3D.new()
		hook.name = "FurinLeft" if side < 0 else "FurinRight"
		w.get_node("Buildings/EntranceGate_A2/Visuals").add_child(hook)
		hook.position = Vector3(side * 1.67, 2.66, 0.19)
		hooks[String(hook.name)] = hook
	for id: String in specs:
		var info := _catalog.get_decor_info(id)
		var data: Dictionary = specs[id]
		data.merge(info)
		data.garden = true
		if data.dual_pillar:
			data.pillar_offset_x = PILLAR
		data.feet = w._uv(data.base)
		var tex := load(info.texture_path) as Texture2D if ResourceLoader.exists(info.texture_path) else null
		data.available = tex != null
		if not tex:
			continue
		var size := tex.get_size()
		data.size = size * (float(info.width) / size.x)
		var image := tex.get_image()
		var used := image.get_used_rect()
		var mask := BitMap.new()
		mask.create_from_image_alpha(image, 0.35)
		masks[id] = mask
		data.ink = Rect2(Vector2(used.position) / size, Vector2(used.size) / size)


func region_ready() -> bool:
	# Scene changes can reuse a map whose non-zero iteration still refers
	# to the previous region, or to the empty map after it was removed.
	var current := NavigationServer3D.map_get_iteration_id(nav)
	var mesh := world.nav_region.navigation_mesh
	if current == 0 or current == version or not mesh or mesh.get_polygon_count() == 0:
		return false
	var sample := world.nav_region.to_global(mesh.vertices[mesh.get_polygon(0)[0]])
	return NavigationServer3D.map_get_closest_point_owner(nav, sample) == world.nav_region.get_rid()


func sync_nav() -> void:
	var mesh := world.nav_region.navigation_mesh
	var vertices := mesh.vertices
	_triangles.clear()
	for i in mesh.get_polygon_count():
		var poly := PackedVector2Array()
		for idx in mesh.get_polygon(i):
			poly.append(uv(vertices[idx]))
		var area := Rect2(poly[0], Vector2.ZERO)
		for p in poly:
			area = area.expand(p)
		for bed in beds:
			if area.intersects(bed.bounds.grow(CLEARANCE)):
				if not _triangles.has(bed.id):
					_triangles[bed.id] = []
				_triangles[bed.id].append([area, poly])
	version = NavigationServer3D.map_get_iteration_id(nav)
	synced = true


func _hits_nav(rect: Rect2, bed: Dictionary) -> bool:
	var padded := rect.grow(CLEARANCE)
	for pair in _triangles.get(bed.id, []):
		if not padded.intersects(pair[0]):
			continue
		var poly: PackedVector2Array = pair[1]
		if Geometry2D.is_point_in_polygon(padded.get_center(), poly):
			return true
		for i in poly.size():
			if _cross(padded, poly[i - 1], poly[i]):
				return true
	return false


func _corners(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array(
		[r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	)


func _cross(rect: Rect2, a: Vector2, b: Vector2) -> bool:
	if not rect.intersects(Rect2(a, b - a).abs(), true):
		return false
	if rect.has_point(a) or rect.has_point(b):
		return true
	var corners := _corners(rect)
	for i in 4:
		if Geometry2D.segment_intersects_segment(a, b, corners[i - 1], corners[i]) != null:
			return true
	return false


func _touches(rect: Rect2, obstacles: Array) -> bool:
	for other in obstacles:
		if rect.intersects(other, true):
			return true
	return false


func _flat(rect: Rect2, y: float) -> bool:
	var corners := _corners(rect)
	for i in 4:
		for p in [corners[i], corners[i].lerp(corners[i - 1], 0.5)]:
			if absf(ground(p).y - y) > 0.025:
				return false
	for flight in world._ground.flights:
		if rect.intersects(
			box(flight.center, Vector2(world._ground.HALF_WIDTH * 2.0, flight.run)).grow(0.35)
		):
			return false
		if (
			rect.position.x < world._ground.TOE
			and absf(rect.get_center().y - flight.center.y) < rect.size.y * 0.5 + 0.85
		):
			return false
	return true


func bed_at(rect: Rect2, gate: bool) -> Dictionary:
	for bed in beds:
		if (bed.id == "gate") != gate or not bed.bounds.encloses(rect):
			continue
		var fits := true
		for corner in _corners(rect):
			if not Geometry2D.is_point_in_polygon(corner, bed.poly):
				fits = false
		if fits:
			return bed
	return {}


func bank(p: Vector3) -> String:
	var nearest := INF
	var side := ""
	for sample in _bank_line:
		var distance := p.distance_squared_to(sample.world_pos)
		if distance < nearest:
			nearest = distance
			side = "west" if (p - sample.world_pos).dot(sample.right) > 0.0 else "east"
	return side


func route(a: Vector3, b: Vector3) -> float:
	var path := NavigationServer3D.map_get_path(nav, a, b, true)
	if path.is_empty() or path[0].distance_to(a) > 0.24 or path[-1].distance_to(b) > 0.16:
		return INF
	var length := 0.0
	for i in range(1, path.size()):
		for br in [world.bridge_wood, world.bridge_east]:
			var p: Vector3 = br.to_local(path[i - 1])
			var q: Vector3 = br.to_local(path[i])
			if _cross(Rect2(-0.35, -1.6, 0.7, 3.2), Vector2(p.x, p.z), Vector2(q.x, q.z)):
				return INF
		length += path[i].distance_to(path[i - 1])
	return length


func _on_nav(point: Vector3) -> bool:
	return point.distance_to(NavigationServer3D.map_get_closest_point(nav, point)) < 0.12


func usable(slot: Dictionary) -> bool:
	if not synced or not _on_nav(slot.approach) or not _on_nav(slot.origin):
		return false
	for i in 7:
		var p: Vector3 = slot.stop.lerp(slot.exit, i / 6.0)
		if not _on_nav(p) or absf(ground(uv(p)).y - p.y) > 0.025:
			return false
	return (
		is_finite(route(slot.origin, slot.approach))
		and route(slot.approach, slot.stop) < 0.45
		and route(slot.stop, slot.exit) < 0.85
		and is_finite(route(slot.exit, slot.origin))
	)


func _slots(data: Dictionary, bed: Dictionary, p: Vector2, flip: bool) -> Array:
	var result := []
	var origin := ground(world._uv(bed.route))
	var front: float = bed.bounds.end.y
	for index in data.slots.size():
		var target: Vector2 = world._uv(data.slots[index])
		if flip:
			target.x = 1.0 - target.x
		var x: float = p.x + (target.x - 0.5) * data.size.x
		var slot := {
			"id": index,
			"origin": origin,
			"target": target,
			"face": data.face * (-1 if target.x > 0.5 else 1),
			"approach": ground(Vector2(x, front + data.approach)),
			"stop": ground(Vector2(x, front + data.stop)),
			"exit": ground(Vector2(x, front + data.exit))
		}
		# Reserve the entire walk onto the cushion, not just the two points
		# on the navmesh. This also protects the return walk after mirroring.
		var start: float = front + data.stop - 0.16
		if data.clip != "idle" or data.id == "parasol":
			start = p.y
		slot.lane = Rect2(x - 0.52, start, 1.04, front + data.exit + 0.48 - start)
		if _touches(slot.lane, _blocked) or _touches(slot.lane, _water) or not _flat(slot.lane, ground(p).y):
			continue
		if not result.is_empty() and result[0].lane.intersects(slot.lane):
			continue
		if bank(origin) == bed.bank and bank(slot.exit) == bed.bank and usable(slot):
			result.append(slot)
	return result


func view_rect(data: Dictionary, p: Vector2, flip: bool) -> Rect2:
	var size: Vector2 = data.size
	var ink: Rect2 = data.ink
	if flip:
		ink.position.x = 1.0 - ink.end.x
	if not data.lay_flat:
		size.y *= world.camera_rig.height_to_uv()
	return Rect2(_project(p) + (ink.position - world._uv(data.pivot)) * size, ink.size * size)


func _reject(pos: Vector3, reason: String) -> Dictionary:
	return {"valid": false, "reason": reason, "snapped_pos": pos, "hook_id": ""}


func check(
	id: String, point: Vector3, flip: bool, others: Dictionary, ignore := "", hook := ""
) -> Dictionary:
	if not synced:
		return _reject(point, "Đang chuẩn bị lối đi")
	if not point.is_finite():
		return _reject(Vector3.ZERO, "Chọn mặt đất trong vườn")
	var data: Dictionary = specs.get(id, {})
	if not data.get("available", false):
		return _reject(point, "Thiếu hình trang trí")
	if flip and not data.flip:
		return _reject(point, "Không thể lật món này")
	var p := uv(point).snapped(Vector2.ONE * 0.25)
	var pos := ground(p)
	var result := {
		"valid": true, "reason": "", "snapped_pos": pos, "hook_id": "", "uv": p, "slots": [], "flip": flip
	}
	if data.attach_hook:
		if hook.is_empty():
			for key in hooks:
				if p.distance_to(uv(hooks[key].global_position)) < 1.25:
					hook = key
					break
		if not is_instance_valid(hooks.get(hook)):
			return _reject(pos, "Chọn móc trên mái cổng")
		for iid in others:
			if iid != ignore and others[iid].hook_id == hook:
				return _reject(pos, "Móc đã có chuông")
		result.hook_id = hook
		result.snapped_pos = hooks[hook].global_position
		result.uv = uv(result.snapped_pos)
		return result
	var rect := box(p, data.feet)
	var margin := rect.grow(0.07)
	if _touches(margin, _bridges):
		return _reject(pos, "Chắn lối vào cầu")
	if not _flat(margin, pos.y):
		return _reject(pos, "Dốc quá")
	if _touches(margin, _water):
		return _reject(pos, "Quá gần mặt nước")
	var view := view_rect(data, p, flip)
	if _touches(view, _views):
		return _reject(pos, "Che quầy phục vụ hoặc lối đi")
	if _touches(margin, _blocked):
		return _reject(pos, "Vướng công trình hoặc chỗ chờ")
	for segment in world._walkway_segments:
		if _cross(margin.grow(segment[2]), uv(segment[0]), uv(segment[1])):
			return _reject(pos, "Chắn đường đi")
	var bed := bed_at(margin, data.dual_pillar)
	if bed.is_empty():
		return _reject(pos, "Chọn khoảng vườn được tô sáng")
	if not world.get_node("/root/ResortProgressionManager").is_zone_unlocked(bed.zone):
		return _reject(pos, "Khu vườn chưa mở")
	if data.dual_pillar:
		for side in [-1, 1]:
			var pillar := box(p + Vector2(side * PILLAR, 0), Vector2(0.56, 0.47))
			if not _flat(pillar, pos.y) or _hits_nav(pillar, bed):
				return _reject(pos, "Chân cổng chắn đường")
		for i in range(-4, 5):
			if not _on_nav(ground(p + Vector2(0, i * 0.25))):
				return _reject(pos, "Lối qua cổng không thông")
		if route(ground(p - Vector2.DOWN * 1.5), ground(p + Vector2.DOWN * 1.5)) > 3.2:
			return _reject(pos, "Lối qua cổng không thông")
	elif (data.blocks_nav or id == "zen") and _hits_nav(rect, bed):
		return _reject(pos, "Chắn đường khách")
	result.rect = margin
	result.view = view
	result.bed = bed
	if data.has("slots"):
		result.slots = _slots(data, bed, p, flip)
		if result.slots.is_empty():
			return _reject(pos, "Khách không tới được")
	for iid in others:
		var other: Dictionary = others[iid]
		if iid == ignore or not other.has("rect"):
			continue
		if other.rect.intersects(margin) or other.view.intersects(view):
			return _reject(pos, "Trùng vị trí trang trí")
		for slot in other.slots:
			if (
				slot.lane.intersects(margin)
				or view.intersects(box(_project(uv(slot.stop)) - Vector2(0, 0.8), Vector2(1, 1.8)))
			):
				return _reject(pos, "Che chỗ nghỉ của khách")
			for candidate in result.slots:
				if candidate.lane.intersects(slot.lane):
					return _reject(pos, "Chắn lối khách tới")
		for slot in result.slots:
			if (
				slot.lane.intersects(other.rect)
				or other.view.intersects(box(_project(uv(slot.stop)) - Vector2(0, 0.8), Vector2(1, 1.8)))
			):
				return _reject(pos, "Chắn lối khách tới")
	return result
