extends RefCounted

# Shared walk graph in the same rotated UV metres as ConceptASlice.
# A bridge is one explicit edge. Land edges never cut blocked corners.
const STEP := 0.5
const REGION := Rect2i(-42, -70, 81, 149)
const K := 0.7071067811865476
var graph := AStar2D.new()
var blocked := {}
var entries := {}
var crossings := {}

static func uv(p: Vector3) -> Vector2:
	return Vector2(p.x - p.z, p.x + p.z) * K

static func world(p: Vector2) -> Vector3:
	return Vector3(p.x + p.y, 0, p.y - p.x) * K

static func pair(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))

static func key(c: Vector2i) -> int:
	return (c.y - REGION.position.y) * REGION.size.x + c.x - REGION.position.x

func cut(p: Vector2, half: Vector2, circular := false) -> void:
	var lo := Vector2i(((p - half) / STEP).floor())
	var hi := Vector2i(((p + half) / STEP).ceil())
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var d := (Vector2(x, y) * STEP - p).abs()
			if d.x <= half.x and d.y <= half.y and (not circular or d.length() <= half.x):
				blocked[Vector2i(x, y)] = true

func build(manifest: Dictionary, bridges: Array) -> void:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_layout_a21.json"))
	for id: String in layout.sites:
		var site: Dictionary = layout.sites[id]
		var center := pair(site.center)
		var facility: Dictionary = manifest.facilities.get(id, {})
		if bool(facility.get("plot_visible", false)) and not bool(facility.get("built_visible", false)):
			cut(center + Vector2(0, -0.35), Vector2(1.05, 0.65))
			cut(center + Vector2(1.15, 0.25), Vector2.ONE * 0.73, true)
			continue
		var half := pair(site.size) * 0.5 + Vector2.ONE * 0.32
		if id == "main_onsen":
			half = Vector2(4.05, 3.04)
			cut(center + pair(site.local.backdrop), Vector2(2.75, 1.6))
		cut(center, half)
		if bool(facility.get("built_visible", false)):
			entries[id] = world(center + pair(site.local.get("entry", [0, half.y + 1.0])))
	var lm: Dictionary = layout.landmarks
	cut(pair(lm.shrine), Vector2(2.2, 1.55))
	cut(pair(lm.koi), Vector2(2.42, 1.65))
	for name in ["east_bench", "west_bench"]:
		cut(pair(lm[name]), Vector2.ONE * 0.9, true)
	for side in [-1, 1]:
		cut(pair(lm.entrance) + Vector2(side * 1.45, 0), Vector2.ONE * 0.5, true)
	for sample: Dictionary in manifest.river.samples:
		var p: Array = sample.pos
		cut(uv(Vector3(p[0], 0, p[2])), Vector2.ONE * (float(sample.width) * 0.52 + 0.5), true)
	for b in bridges:
		for i in range(-6, 7):
			cut(uv(b.local_xz_to_world(i * b.span_length / 12.0, 0)), Vector2.ONE * 1.15, true)
	graph.reserve_space(REGION.get_area())
	for y in range(REGION.position.y, REGION.end.y):
		for x in range(REGION.position.x, REGION.end.x):
			var cell := Vector2i(x, y)
			if blocked.has(cell):
				continue
			var a := key(cell)
			graph.add_point(a, Vector2(cell) * STEP)
			for d: Vector2i in [Vector2i.LEFT, Vector2i.UP, Vector2i(-1,-1), Vector2i(1,-1)]:
				var other := cell + d
				if not REGION.has_point(other) or blocked.has(other):
					continue
				if blocked.has(Vector2i(x, other.y)) or blocked.has(Vector2i(other.x, y)):
					continue
				graph.connect_points(a, key(other))
	for b in bridges:
		var left: Vector3 = b.get_approach_point(true)
		var right: Vector3 = b.get_approach_point(false)
		var gate := graph.get_closest_point(uv(left))
		var z := graph.get_closest_point(uv(right))
		if graph.get_point_position(gate).distance_to(uv(left)) > 0.65 or graph.get_point_position(z).distance_to(uv(right)) > 0.65:
			push_error("Blocked bridge approach: " + b.id)
			continue
		graph.connect_points(gate, z)
		crossings[Vector2i(gate,z)] = [b, true]
		crossings[Vector2i(z,gate)] = [b, false]

func snap(p: Vector3) -> Vector3:
	return world(graph.get_point_position(graph.get_closest_point(uv(p))))

func route(start: Vector3, finish: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ids := graph.get_id_path(graph.get_closest_point(uv(start)), graph.get_closest_point(uv(finish)))
	for i in range(ids.size()):
		var p := graph.get_point_position(ids[i])
		if i > 0:
			var edge := Vector2i(ids[i-1], ids[i])
			if crossings.has(edge):
				var link: Array = crossings[edge]
				out.append({"pos": link[0].get_approach_point(link[1]), "bridge": link[0], "forward": link[1]})
			elif i + 1 < ids.size() and ids[i+1] - ids[i] == ids[i] - ids[i-1]:
				continue
		out.append({"pos": world(p)})
	return out
