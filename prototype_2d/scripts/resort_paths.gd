extends RefCounted

## Yumori D5.7.7.2 — Authoritative 2D Shared Walk Graph (AStar2D in ConceptASlice UV space).
## - Carves real 3D-parity footprints: built facilities, construction plots, large tree trunks,
##   rocks/fences/lanterns, shrine, koi pond, benches, entrance pillars, river channel, bridge rails,
##   and dynamic Decor colliders.
## - Cleanly clears & rebuilds graph, blocked, entries, exits, queues, and crossings on dynamic updates.
## - Weights dirt lanes lower (0.72) so animals naturally prefer walkways.
## - Provides strict walkability & segment clearance checks for local avoidance & integration tests.

const STEP := 0.5
const REGION := Rect2i(-42, -70, 81, 149)
const K := 0.7071067811865476
const LANE_WEIGHT := 0.72
const GRASS_WEIGHT := 1.0

var graph := AStar2D.new()
var blocked := {}
var entries := {}        # facility_id -> Vector3
var exits := {}          # facility_id -> Vector3
var queues := {}         # facility_id -> Array[Vector3]
var crossings := {}      # Vector2i(gate_a, gate_b) -> [Bridge2D, forward_bool]
var entrance_pos := Vector3.ZERO
var exit_pos := Vector3.ZERO

var _lane_cells := {}
var _river_core_cells := {}
var _obstacle_core_cells := {}
var _bridges_ref: Array = []
var build_version: int = 0


static func uv(p: Vector3) -> Vector2:
	return Vector2(p.x - p.z, p.x + p.z) * K


static func world(p: Vector2) -> Vector3:
	return Vector3(p.x + p.y, 0.0, p.y - p.x) * K


static func pair(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


static func key(c: Vector2i) -> int:
	return (c.y - REGION.position.y) * REGION.size.x + c.x - REGION.position.x


func _clear_all() -> void:
	graph.clear()
	blocked.clear()
	entries.clear()
	exits.clear()
	queues.clear()
	crossings.clear()
	_lane_cells.clear()
	_river_core_cells.clear()
	_obstacle_core_cells.clear()


func cut(p: Vector2, half: Vector2, circular := false, record_tag := "") -> void:
	var lo := Vector2i(((p - half) / STEP).floor())
	var hi := Vector2i(((p + half) / STEP).ceil())
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var d := (Vector2(x, y) * STEP - p).abs()
			if d.x <= half.x and d.y <= half.y and (not circular or d.length() <= half.x):
				var cell := Vector2i(x, y)
				blocked[cell] = true
				if record_tag == "river":
					var core_r := maxf(half.x - 0.55, 0.1)
					if d.length() < core_r:
						_river_core_cells[cell] = true
				elif not record_tag.is_empty():
					var sh := Vector2(maxf(half.x - 0.35, 0.1), maxf(half.y - 0.35, 0.1))
					if d.x < sh.x and d.y < sh.y and (not circular or d.length() < sh.x):
						_obstacle_core_cells[cell] = record_tag


func _uncut_circle(p: Vector2, rad: float) -> void:
	var lo := Vector2i(((p - Vector2.ONE * rad) / STEP).floor())
	var hi := Vector2i(((p + Vector2.ONE * rad) / STEP).ceil())
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var d := (Vector2(x, y) * STEP - p).length()
			if d <= rad:
				var cell := Vector2i(x, y)
				blocked.erase(cell)
				_obstacle_core_cells.erase(cell)


func _uncut_corridor(a: Vector2, b: Vector2, rad: float) -> void:
	var dist := a.distance_to(b)
	var steps := maxi(1, int(ceilf(dist / 0.25)))
	for i in range(steps + 1):
		_uncut_circle(a.lerp(b, float(i) / float(steps)), rad)


func build(manifest: Dictionary, bridges: Array, extra_obstacles: Array = []) -> void:
	_clear_all()
	_bridges_ref = bridges
	build_version += 1

	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_layout_a21.json"))

	# 1. Rasterize dirt lanes for path preference (never overrides blocked obstacles)
	var lanes: Dictionary = layout.get("lanes", {})
	for lane_pts in lanes.values():
		if lane_pts is Array and (lane_pts as Array).size() >= 2:
			var arr: Array = lane_pts
			for i in range(arr.size() - 1):
				_mark_lane_segment(pair(arr[i]), pair(arr[i + 1]), 1.05)

	# 2. Carve facilities (built or construction plot) + collect entries/exits/queues
	var fac_dict: Dictionary = manifest.get("facilities", {})
	for id: String in layout.sites:
		var site: Dictionary = layout.sites[id]
		var center := pair(site.center)
		var facility: Dictionary = fac_dict.get(id, {})
		var is_built: bool = bool(facility.get("built_visible", false))
		var is_plot: bool = bool(facility.get("plot_visible", false))

		if is_plot and not is_built:
			cut(center + Vector2(0.0, -0.35), Vector2(1.05, 0.65), false, "plot_" + id)
			cut(center + Vector2(1.15, 0.25), Vector2.ONE * 0.73, true, "plot_sign_" + id)
			continue

		var half := pair(site.size) * 0.5 + Vector2.ONE * 0.34
		if id == "main_onsen":
			half = Vector2(4.05, 3.04)
			cut(center + pair(site.local.backdrop), Vector2(2.75, 1.6), false, "onsen_backdrop")
		cut(center, half, false, "fac_" + id)

		if is_built:
			var loc: Dictionary = site.get("local", {})
			entries[id] = world(center + pair(loc.get("entry", [0.0, half.y + 1.0])))
			exits[id] = world(center + pair(loc.get("exit", loc.get("entry", [0.0, half.y + 1.0]))))
			var q_list: Array[Vector3] = []
			for qk in ["Q1", "Q2", "Q3"]:
				if loc.has(qk):
					q_list.append(world(center + pair(loc[qk])))
			if q_list.is_empty():
				q_list.append(world(center + pair(loc.get("entry", [0.0, half.y + 1.0])) + Vector2(-1.4, 0.8)))
			queues[id] = q_list

	# 3. Landmarks (shrine, koi pond, benches, entrance gate pillars)
	var lm: Dictionary = layout.landmarks
	entrance_pos = world(pair(lm.entrance))
	exit_pos = world(pair(lm.exit))
	cut(pair(lm.shrine), Vector2(2.2, 1.55), false, "shrine")
	cut(pair(lm.koi), Vector2(2.42, 1.65), false, "koi_pond")
	for bname in ["east_bench", "west_bench"]:
		cut(pair(lm[bname]), Vector2.ONE * 0.9, true, bname)
	for side in [-1.0, 1.0]:
		cut(pair(lm.entrance) + Vector2(side * 1.45, 0.0), Vector2.ONE * 0.5, true, "gate_pillar")

	# 4. Large tree trunks, rocks, fences, lanterns from manifest (real foot radius, not full sprite size!)
	var keep_clear_uv: Array[Vector2] = [pair(lm.entrance), pair(lm.exit)]
	for ep: Vector3 in entries.values():
		keep_clear_uv.append(uv(ep))
	for qarr in queues.values():
		for qp: Vector3 in (qarr as Array):
			keep_clear_uv.append(uv(qp))
	for b in bridges:
		keep_clear_uv.append(uv(b.get_approach_point(true)))
		keep_clear_uv.append(uv(b.get_approach_point(false)))

	for sd: Dictionary in manifest.get("sprites", []):
		if not bool(sd.get("visible", false)):
			continue
		var tex: String = str(sd.get("tex", ""))
		var rad := 0.0
		if tex.contains("sakura_trunk") or tex.contains("maple_trunk") or tex.contains("pine.png"):
			rad = 0.55
		elif tex.contains("bamboo_stems") or tex.contains("bamboo_fence"):
			rad = 0.50
		elif tex.contains("moss_rock") or tex.contains("stone_lantern"):
			rad = 0.45
		if rad <= 0.0:
			continue
		var p_arr: Array = sd.get("pos", [0, 0, 0])
		var p_uv := uv(Vector3(float(p_arr[0]), 0.0, float(p_arr[2])))
		# Never accidentally block facility entries, queues, or bridge approaches
		var safe := true
		for kc: Vector2 in keep_clear_uv:
			if p_uv.distance_to(kc) < rad + 1.15:
				safe = false
				break
		if safe:
			cut(p_uv, Vector2.ONE * rad, true, "prop_trunk")

	# 5. Dynamic Decor colliders (if any placed via DecorManager2D)
	for obs: Dictionary in extra_obstacles:
		var pos_v: Vector3 = obs.get("pos", Vector3.ZERO)
		if obs.has("half_uv"):
			var h_uv: Vector2 = obs["half_uv"] as Vector2
			cut(uv(pos_v), h_uv, false, "decor_" + str(obs.get("id", "")))
		else:
			var r: float = float(obs.get("radius", 0.65))
			cut(uv(pos_v), Vector2.ONE * r, true, "decor_" + str(obs.get("id", "")))

	# 6. River channel exclusion (slightly wider than visual water so feet never touch water)
	for sample: Dictionary in manifest.get("river", {}).get("samples", []):
		var p: Array = sample.pos
		var r_eff: float = float(sample.width) * 0.52 + 0.50
		cut(uv(Vector3(float(p[0]), 0.0, float(p[2]))), Vector2.ONE * r_eff, true, "river")

	# 7. Bridge body & side railing exclusions (forces all crossings through explicit bridge edges)
	for b in bridges:
		for i in range(-6, 7):
			cut(uv(b.local_xz_to_world(float(i) * b.span_length / 12.0, 0.0)), Vector2.ONE * 1.15, true, "")

	# 7b. D5.7.8.1 Retaining wall cliff barriers (animals must use stairs!)
	var extras_path := "res://prototype_2d/data/d5781_extras.json"
	if FileAccess.file_exists(extras_path):
		var ex = JSON.parse_string(FileAccess.get_file_as_string(extras_path))
		if ex is Dictionary:
			for rw: Dictionary in (ex as Dictionary).get("retaining_walls", []):
				var u0: float = float(rw.get("u0", 0.0))
				var u1: float = float(rw.get("u1", 0.0))
				var v_w: float = float(rw.get("v", 0.0))
				var center_w := Vector2((u0 + u1) * 0.5, v_w)
				var half_w := Vector2(absf(u1 - u0) * 0.5, 0.42)
				cut(center_w, half_w, false, "retaining_wall")
			for fl: Dictionary in (ex as Dictionary).get("stair_flights", []):
				var cu: float = float(fl.get("center_u", 0.0))
				var cv: float = float(fl.get("center_v", 0.0))
				var hw: float = float(fl.get("half_w", 1.5))
				var run_len: float = float(fl.get("run", 1.8))
				_uncut_corridor(Vector2(cu, cv - run_len * 0.75), Vector2(cu, cv + run_len * 0.75), hw * 0.85)

	# 7c. D5.7.8.2 Unified walkable interior corridors & table footprints for ALL built facilities (base + expanded)
	var interiors_path := "res://prototype_2d/data/facility_interiors.json"
	if FileAccess.file_exists(interiors_path):
		var fi_parsed = JSON.parse_string(FileAccess.get_file_as_string(interiors_path))
		if fi_parsed is Dictionary:
			var interiors: Dictionary = (fi_parsed as Dictionary).get("interiors", {}) as Dictionary
			for bid: String in interiors.keys():
				if not entries.has(bid):
					continue
				var fi: Dictionary = interiors[bid] as Dictionary
				if not bool(fi.get("has_seats", false)):
					continue
				var ent_uv := uv(entries[bid] as Vector3)
				var seat_uvs: Array[Vector2] = []
				for seat: Dictionary in fi.get("seats", []):
					var sp_arr: Array = seat.get("world_pos", [0, 0, 0])
					var s_uv := uv(Vector3(float(sp_arr[0]), 0.0, float(sp_arr[2])))
					seat_uvs.append(s_uv)
					_uncut_corridor(ent_uv, s_uv, 0.55)
				if fi.has("table_center") and fi["table_center"] is Array:
					var tc_arr: Array = fi["table_center"]
					var th_arr: Array = fi.get("table_half_uv", [0.45, 0.30])
					# The far cushion is across the table in the main 3D tea pavilion.
					# Carve an aisle around its left edge before restoring the solid table.
					if bid == "tea_house":
						var center := uv(Vector3(float(tc_arr[0]), 0.0, float(tc_arr[2])))
						var front := center + Vector2(-1.1, 0.9)
						var rear := center + Vector2(-1.1, -0.65)
						_uncut_corridor(ent_uv, front, 0.45)
						_uncut_corridor(front, rear, 0.45)
						for cushion in seat_uvs:
							if cushion.y < center.y:
								_uncut_corridor(rear, cushion, 0.45)
					cut(uv(Vector3(float(tc_arr[0]), 0.0, float(tc_arr[2]))), Vector2(float(th_arr[0]), float(th_arr[1])), false, "table_" + bid)
					# Keep every seat center cleanly walkable around the table boundary
					for s_uv: Vector2 in seat_uvs:
						_uncut_circle(s_uv, 0.42)

	# 8. Build AStar2D points & 8-neighbor non-corner-cutting edges
	graph.reserve_space(REGION.get_area())
	for y in range(REGION.position.y, REGION.end.y):
		for x in range(REGION.position.x, REGION.end.x):
			var cell := Vector2i(x, y)
			if blocked.has(cell):
				continue
			var a := key(cell)
			var w_scale: float = LANE_WEIGHT if _lane_cells.has(cell) else GRASS_WEIGHT
			graph.add_point(a, Vector2(cell) * STEP, w_scale)
			for d: Vector2i in [Vector2i.LEFT, Vector2i.UP, Vector2i(-1, -1), Vector2i(1, -1)]:
				var other := cell + d
				if not REGION.has_point(other) or blocked.has(other):
					continue
				# Strictly forbid diagonal corner-cutting across blocked obstacles!
				if blocked.has(Vector2i(x, other.y)) or blocked.has(Vector2i(other.x, y)):
					continue
				graph.connect_points(a, key(other))

	# 9. Connect each bridge as one explicit bidirectional crossing edge
	for b in bridges:
		var left: Vector3 = b.get_approach_point(true)
		var right: Vector3 = b.get_approach_point(false)
		var gate := graph.get_closest_point(uv(left))
		var z := graph.get_closest_point(uv(right))
		if gate == -1 or z == -1:
			push_error("No graph points for bridge: " + b.id)
			continue
		if graph.get_point_position(gate).distance_to(uv(left)) > 0.75 or graph.get_point_position(z).distance_to(uv(right)) > 0.75:
			push_error("Blocked bridge approach: " + b.id)
			continue
		graph.connect_points(gate, z)
		crossings[Vector2i(gate, z)] = [b, true]
		crossings[Vector2i(z, gate)] = [b, false]

	# Snap entries, exits, and queues to guaranteed walkable points
	for bid: String in entries.keys():
		entries[bid] = snap(entries[bid] as Vector3)
	for bid: String in exits.keys():
		exits[bid] = snap(exits[bid] as Vector3)
	for bid: String in queues.keys():
		var snapped_q: Array[Vector3] = []
		for qp: Vector3 in (queues[bid] as Array):
			snapped_q.append(snap(qp))
		queues[bid] = snapped_q
	entrance_pos = snap(entrance_pos)
	exit_pos = snap(exit_pos)


func _mark_lane_segment(a: Vector2, b: Vector2, half_w: float) -> void:
	var dist := a.distance_to(b)
	var steps := maxi(1, int(ceilf(dist / STEP)))
	for i in range(steps + 1):
		var p := a.lerp(b, float(i) / float(steps))
		var lo := Vector2i(((p - Vector2.ONE * half_w) / STEP).floor())
		var hi := Vector2i(((p + Vector2.ONE * half_w) / STEP).ceil())
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				_lane_cells[Vector2i(x, y)] = true


func snap(p: Vector3) -> Vector3:
	var cid := graph.get_closest_point(uv(p))
	if cid == -1:
		return p
	return world(graph.get_point_position(cid))


func route(start: Vector3, finish: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var s_id := graph.get_closest_point(uv(start))
	var f_id := graph.get_closest_point(uv(finish))
	if s_id == -1 or f_id == -1:
		return out
	var ids := graph.get_id_path(s_id, f_id)
	if ids.is_empty():
		return out
	for i in range(ids.size()):
		var p := graph.get_point_position(ids[i])
		if i > 0:
			var edge := Vector2i(ids[i - 1], ids[i])
			if crossings.has(edge):
				var link: Array = crossings[edge]
				out.append({"pos": link[0].get_approach_point(link[1]), "bridge": link[0], "forward": link[1]})
			elif i + 1 < ids.size() and ids[i + 1] - ids[i] == ids[i] - ids[i - 1]:
				continue
		out.append({"pos": world(p)})
	return out


func is_walkable_world(p: Vector3) -> bool:
	var p_uv := uv(p)
	var cell := Vector2i(int(roundf(p_uv.x / STEP)), int(roundf(p_uv.y / STEP)))
	if not REGION.has_point(cell):
		return false
	return not blocked.has(cell)


func is_segment_clear(a: Vector3, b: Vector3) -> bool:
	var dist := Vector2(a.x - b.x, a.z - b.z).length()
	var steps := maxi(1, int(ceilf(dist / 0.25)))
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var pt := a.lerp(b, t)
		if not is_walkable_world(pt):
			return false
	return true


func check_violation(p: Vector3, on_bridge: bool = false) -> String:
	## O(1) geometric violation detector for integration tests (returns "", "river", or "obstacle:...").
	if on_bridge:
		return ""
	for b in _bridges_ref:
		if b.is_inside_span(p, 0.45):
			return ""
	var p_uv := uv(p)
	var cell := Vector2i(int(roundf(p_uv.x / STEP)), int(roundf(p_uv.y / STEP)))
	if _river_core_cells.has(cell):
		return "river"
	if _obstacle_core_cells.has(cell):
		return "obstacle:" + str(_obstacle_core_cells[cell])
	return ""


func can_block_without_disconnecting(center_uv: Vector2, half_uv: Vector2) -> bool:
	## Fast non-destructive connectivity check before confirming a solid Decor placement.
	## Temporarily disables cells inside the candidate footprint without rebuilding AStar2D.
	var ent_id := graph.get_closest_point(uv(entrance_pos))
	if ent_id == -1:
		return true
	var entry_ids: Array[int] = []
	for ep: Vector3 in entries.values():
		var tid := graph.get_closest_point(uv(ep))
		if tid != -1:
			entry_ids.append(tid)
	var ex_id := graph.get_closest_point(uv(exit_pos))

	var lo := Vector2i(((center_uv - half_uv) / STEP).floor())
	var hi := Vector2i(((center_uv + half_uv) / STEP).ceil())
	var toggled: Array[int] = []
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var cell := Vector2i(x, y)
			if not REGION.has_point(cell) or blocked.has(cell):
				continue
			var pid := key(cell)
			if graph.has_point(pid) and not graph.is_point_disabled(pid):
				graph.set_point_disabled(pid, true)
				toggled.append(pid)

	var ok := not graph.is_point_disabled(ent_id)
	if ok:
		for tid: int in entry_ids:
			if graph.is_point_disabled(tid) or graph.get_id_path(ent_id, tid).is_empty():
				ok = false
				break
	if ok and ex_id != -1:
		if graph.is_point_disabled(ex_id) or graph.get_id_path(ent_id, ex_id).is_empty():
			ok = false

	for pid: int in toggled:
		graph.set_point_disabled(pid, false)
	return ok


func is_route_compromised(waypoints: Array[Dictionary], from_pos: Vector3) -> bool:
	if waypoints.is_empty():
		return false
	var prev := from_pos
	for wp: Dictionary in waypoints:
		if wp.has("bridge"):
			prev = wp["pos"] as Vector3
			continue
		var nxt: Vector3 = wp["pos"] as Vector3
		if not is_walkable_world(nxt) or not is_segment_clear(prev, nxt):
			return true
		prev = nxt
	return false
