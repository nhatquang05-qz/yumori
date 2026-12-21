extends RefCounted
## Free placement in village UV metres. The named gardens are camera shortcuts.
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
var _water: Array[PackedVector2Array] = []
var _water_bounds: Array[Rect2] = []
var navigation := preload("res://scripts/a2/garden_navigation.gd").new()
var _roads: Array[Array] = []
var _origins := {"west": [], "east": []}
var _points: Array[Vector3] = []
var _planner: RID
var _region: RID
var _planned_mesh: NavigationMesh
var _start: Vector3
var _tolerance: Array[float] = []
var _previous_merge := 1.0
var _previous_async := false
var _bank_line: Array[Dictionary]
var _catalog := ResortCatalog.new()


func _init() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	specs = config.items
	for bed: Dictionary in config.beds:
		bed.center = Vector2(bed.center[0], bed.center[1])
		beds.append(bed)


func begin_bake(w: A1SampleSliceWorld) -> void:
	synced = false
	version = NavigationServer3D.map_get_iteration_id(w.get_world_3d().navigation_map)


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
	_views.append(screen.grow_individual(0.04, 0.0, 0.04, 0.05))


func setup(w: A1SampleSliceWorld) -> void:
	world = w
	nav = w.get_world_3d().navigation_map
	_previous_merge = NavigationServer3D.map_get_merge_rasterizer_cell_scale(nav)
	_previous_async = NavigationServer3D.map_get_use_async_iterations(nav)
	_bank_line = w.river_3d.get_dense_river_samples()
	_start = ground(w._land("entrance"))
	for segment in w._walkway_segments:
		var a := uv(segment[0])
		var b := uv(segment[1])
		_roads.append([a, b, segment[2]])
	# Follow the river bends, including the narrow lawns along each bank.
	for quad in w.river_3d.get_water_exclusion_polygons([], 0.0, 0.25):
		var poly := PackedVector2Array()
		var bounds := Rect2(uv(quad[0]), Vector2.ZERO)
		for pt in quad:
			poly.append(uv(pt))
			bounds = bounds.expand(uv(pt))
		_water.append(poly)
		_water_bounds.append(bounds)
	for bid: String in w._layout.sites:
		var site: Dictionary = w._layout.sites[bid]
		var c: Vector2 = w._site(bid)
		_protect(box(c, w._uv(site.size)).grow(0.16))
		# The long sight/fx rectangles extend behind the roof. They do
		# not occupy the grass. Protect the floor and working counter.
		var r: Array = site.service
		var work := Rect2(c.x + r[0], c.y + r[1], r[2] - r[0], r[3] - r[1])
		_protect(work.intersection(box(c, w._uv(site.size) + Vector2(0.45, 1.0))))
		for key in site.local:
			_protect(box(w._site(bid, key), Vector2(1.35, 1.35)))
			_points.append(ground(w._site(bid, key)))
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
			_points.append(pt.global_position)
	for district in Crowd.DISTRICTS:
		for offset in district[2]:
			var stop: Vector2 = w._site(district[0]) + w._uv(offset)
			_blocked.append(box(stop, Vector2(1.14, 1.14)))
			_points.append(ground(stop))
		for gate in district[3]:
			_blocked.append(box(w._uv(gate), Vector2(1.14, 1.14)))
			_points.append(ground(w._uv(gate)))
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


func _configure_map(map: RID) -> void:
	# Cut vertices are shared by index. Do not weld distinct corners in
	# the same 25 cm Recast cell or query last frame's arrangement.
	NavigationServer3D.map_set_merge_rasterizer_cell_scale(map, navigation.MERGE_SCALE)
	NavigationServer3D.map_set_use_async_iterations(map, false)


func sync_nav() -> void:
	# Allow a pending asynchronous scene transition to finish first.
	_configure_map(nav)
	navigation.reset(world.nav_region.navigation_mesh, uv)
	if not _planner.is_valid():
		_planner = NavigationServer3D.map_create()
		_configure_map(_planner)
		_region = NavigationServer3D.region_create()
		NavigationServer3D.map_set_cell_size(_planner, NavigationServer3D.map_get_cell_size(nav))
		NavigationServer3D.map_set_cell_height(_planner, NavigationServer3D.map_get_cell_height(nav))
		NavigationServer3D.region_set_map(_region, _planner)
	for points in _origins.values():
		points.clear()
	for segment in _roads:
		if segment[2] <= 1.0:
			continue
		for p in [segment[0], segment[1]]:
			var point := ground(p)
			if _on_nav(point):
				var points: Array = _origins[bank(point)]
				if not points.has(point):
					points.append(point)
	_tolerance.clear()
	for pt in _points:
		var d := _path_error(nav, pt)
		_tolerance.append(maxf(0.30, d + 0.0001) if d < 1.0 else INF)
	version = NavigationServer3D.map_get_iteration_id(nav)
	synced = true


func release() -> void:
	NavigationServer3D.map_set_merge_rasterizer_cell_scale(nav, _previous_merge)
	NavigationServer3D.map_set_use_async_iterations(nav, _previous_async)
	if _region.is_valid():
		NavigationServer3D.free_rid(_region)
		NavigationServer3D.free_rid(_planner)
		_region = RID()
		_planner = RID()


func _path_error(map: RID, pt: Vector3) -> float:
	var path := NavigationServer3D.map_get_path(map, _start, pt, true)
	return INF if path.is_empty() else pt.distance_to(path[-1])


func _planning_map(mesh: NavigationMesh) -> RID:
	if _planned_mesh != mesh:
		_planned_mesh = mesh
		NavigationServer3D.region_set_navigation_mesh(_region, mesh)
		NavigationServer3D.map_force_update(_planner)
	return _planner


# Test the complete arrangement on an isolated map before writing the save.
func prepare(sites: Dictionary) -> NavigationMesh:
	var mesh := navigation.clipped(sites)
	if mesh == navigation.base:
		return mesh
	_planning_map(mesh)
	for i in _points.size():
		if is_finite(_tolerance[i]) and _path_error(_planner, _points[i]) > _tolerance[i]:
			return null
	for site in sites.values():
		for slot in site.slots:
			if not usable(slot, _planner):
				return null
	return mesh


func install(mesh: NavigationMesh) -> void:
	if mesh == world.nav_region.navigation_mesh:
		return
	world.nav_region.navigation_mesh = mesh
	NavigationServer3D.map_force_update(nav)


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


func _over_water(rect: Rect2) -> bool:
	for i in _water_bounds.size():
		if _water_bounds[i].intersects(rect):
			if not Geometry2D.intersect_polygons(_water[i], _corners(rect)).is_empty():
				return true
	return false


func _over_road(rect: Rect2, a: Vector2, b: Vector2, radius: float) -> bool:
	if not rect.grow(radius).intersects(Rect2(a, b - a).abs(), true):
		return false
	if rect.has_point(a) or rect.has_point(b):
		return true
	var corners := _corners(rect)
	for i in 4:
		var pair := Geometry2D.get_closest_points_between_segments(a, b, corners[i - 1], corners[i])
		if pair[0].distance_squared_to(pair[1]) <= radius * radius:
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


func area_at(p: Vector2, shore: String) -> Dictionary:
	var best := INF
	var closest := {}
	for bed in beds:
		if bed.bank != shore:
			continue
		var distance := p.distance_squared_to(bed.center)
		if distance < best:
			closest = bed
			best = distance
	return closest


func bank(p: Vector3) -> String:
	var nearest := INF
	var side := ""
	for sample in _bank_line:
		var distance := p.distance_squared_to(sample.world_pos)
		if distance < nearest:
			nearest = distance
			side = "west" if (p - sample.world_pos).dot(sample.right) > 0.0 else "east"
	return side


func route(a: Vector3, b: Vector3, map := nav) -> float:
	var path := NavigationServer3D.map_get_path(map, a, b, true)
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


func _on_nav(point: Vector3, map := nav) -> bool:
	return point.distance_to(NavigationServer3D.map_get_closest_point(map, point)) < 0.12


func usable(slot: Dictionary, map := nav) -> bool:
	if not synced or not _on_nav(slot.approach, map) or not _on_nav(slot.origin, map):
		return false
	for i in 7:
		var p: Vector3 = slot.stop.lerp(slot.exit, i / 6.0)
		if not _on_nav(p, map) or absf(ground(uv(p)).y - p.y) > 0.025:
			return false
	return (
		is_finite(route(slot.origin, slot.approach, map))
		and route(slot.approach, slot.stop, map) < 0.45
		and route(slot.stop, slot.exit, map) < 0.85
		and is_finite(route(slot.exit, slot.origin, map))
	)


func _slots(data: Dictionary, bed: Dictionary, p: Vector2, flip: bool, map: RID) -> Array:
	var result := []
	var origin := ground(world._uv(bed.route))
	var nearest := INF
	for path_point: Vector3 in _origins[bed.bank]:
		var d := p.distance_squared_to(uv(path_point))
		if d < nearest:
			nearest = d
			origin = path_point
	var front: float = p.y + data.feet.y * 0.5
	for index in data.slots.size():
		var target: Vector2 = world._uv(data.slots[index])
		if flip:
			target.x = 1.0 - target.x
		var x: float = p.x + (target.x - 0.5) * data.size.x
		# A shorter final step also fits narrow lawns next to a wall or a bank.
		for compact in [false, true]:
			var stop: float = front + (0.68 if compact else data.stop - 0.35)
			var approach: float = front + (0.81 if compact else data.approach - 0.35)
			var departure: float = front + (0.97 if compact else data.exit - 0.35)
			var start := stop - 0.16
			if data.clip != "idle" or data.id == "parasol":
				start = p.y
			var lane := Rect2(x - 0.52, start, 1.04, departure + 0.48 - start)
			if _touches(lane, _blocked) or _over_water(lane) or not _flat(lane, ground(p).y):
				continue
			if not result.is_empty() and result[0].lane.intersects(lane):
				continue
			var slot := {
				"id": index,
				"origin": origin,
				"target": target,
				"face": data.face * (-1 if target.x > 0.5 else 1),
				"approach": ground(Vector2(x, approach)),
				"stop": ground(Vector2(x, stop)),
				"exit": ground(Vector2(x, departure)),
				"lane": lane
			}
			if bank(slot.exit) == bed.bank and usable(slot, map):
				result.append(slot)
				break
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
	if not Rect2(-24, -37, 47, 77).encloses(margin):
		return _reject(pos, "Ngoài rìa khu nghỉ")
	if _touches(margin, _bridges):
		return _reject(pos, "Chắn lối vào cầu")
	if not _flat(margin, pos.y):
		return _reject(pos, "Dốc quá")
	if _over_water(margin):
		return _reject(pos, "Quá gần mặt nước")
	var view := view_rect(data, p, flip)
	if _touches(view, _views):
		return _reject(pos, "Che quầy phục vụ hoặc lối đi")
	if _touches(margin, _blocked):
		return _reject(pos, "Vướng công trình hoặc chỗ chờ")
	for segment in _roads:
		if _over_road(margin, segment[0], segment[1], segment[2]):
			return _reject(pos, "Chắn đường đất")
	if margin.get_center().distance_to(world._site("reception", "entry")) < 3.0:
		return _reject(pos, "Chắn sân đón khách")
	var bed := area_at(p, bank(pos))
	if bed.is_empty():
		return _reject(pos, "Ngoài khu nghỉ")
	if not world.get_node("/root/ResortProgressionManager").is_zone_unlocked(bed.zone):
		return _reject(pos, "Khu vườn chưa mở")
	# Moving and restoring must not collide with the item's own old footprint.
	# The final arrangement is always routed together in prepare().
	var map := nav
	if not ignore.is_empty() and world.nav_region.navigation_mesh != navigation.base:
		map = _planning_map(navigation.base)
	result.cuts = []
	if data.dual_pillar:
		for side in [-1, 1]:
			var pillar := box(p + Vector2(side * PILLAR, 0), Vector2(0.56, 0.47))
			result.cuts.append(pillar.grow(CLEARANCE + 0.05))
			if not _flat(pillar, pos.y):
				return _reject(pos, "Chân cổng chắn đường")
		for i in range(-4, 5):
			if not _on_nav(ground(p + Vector2(0, i * 0.25)), map):
				return _reject(pos, "Lối qua cổng không thông")
		if route(ground(p - Vector2.DOWN * 1.5), ground(p + Vector2.DOWN * 1.5), map) > 3.2:
			return _reject(pos, "Lối qua cổng không thông")
	elif data.blocks_nav or id == "zen":
		result.cuts.append(rect.grow(CLEARANCE + 0.05))
	result.rect = margin
	result.view = view
	result.bed = bed
	if data.has("slots"):
		result.slots = _slots(data, bed, p, flip, map)
		if result.slots.is_empty():
			return _reject(pos, "Khách không tới được")
	for iid in others:
		var other: Dictionary = others[iid]
		if iid == ignore or not other.has("rect"):
			continue
		# Leaves and transparent sprite margins can slightly overlap.
		var overlap := view.intersection(other.view).get_area()
		if other.rect.intersects(margin) or overlap > 0.25 * minf(view.get_area(), other.view.get_area()):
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
