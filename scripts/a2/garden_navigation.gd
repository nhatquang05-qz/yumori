extends RefCounted
## The village bake is immutable. Cut only the occupied footprints out of its
## convex faces on confirmation. Removing the last item restores the exact mesh.
const MERGE_SCALE := 0.01
var base: NavigationMesh
var _uv := PackedVector2Array()
var _faces: Array[PackedInt32Array] = []
var _bounds: Array[Rect2] = []


func reset(mesh: NavigationMesh, to_uv: Callable) -> void:
	base = mesh
	_uv.clear()
	_faces.clear()
	_bounds.clear()
	for vertex in mesh.vertices:
		_uv.append(to_uv.call(vertex))
	for i in mesh.get_polygon_count():
		var face := mesh.get_polygon(i)
		var bounds := Rect2(_uv[face[0]], Vector2.ZERO)
		for v in face:
			bounds = bounds.expand(_uv[v])
		_faces.append(face)
		_bounds.append(bounds)


func clipped(sites: Dictionary) -> NavigationMesh:
	var cuts: Array[Rect2] = []
	for site in sites.values():
		cuts.append_array(site.get("cuts", []))
	if cuts.is_empty():
		return base
	var coords := _uv.duplicate()
	var vertices := base.vertices
	var faces: Array[PackedInt32Array] = _faces.duplicate()
	var bounds := _bounds.duplicate()
	for cut in cuts:
		_subtract(cut, faces, bounds, coords, vertices)
	var mesh := NavigationMesh.new()
	mesh.cell_size = base.cell_size
	mesh.cell_height = base.cell_height
	mesh.agent_radius = base.agent_radius
	# A split edge leaves collinear neighbours. A fan starting on that
	# edge produces degenerate triangles in Godot's closest-point query.
	# Fan from the interior of the convex face instead.
	var triangles: Array[PackedInt32Array] = []
	# Godot 4.4 clamps the raster scale to 0.01. Consecutive cuts can
	# land in one voxel, so weld their indices before making the fan.
	var cell := Vector3(base.cell_size, base.cell_height, base.cell_size) * MERGE_SCALE
	var welded := {}
	for i in faces.size():
		if faces[i].is_empty():
			continue
		if i < _faces.size() and faces[i] == _faces[i]:
			triangles.append(faces[i])
			continue
		var face := PackedInt32Array()
		for v in faces[i]:
			var key := Vector3i((vertices[v] / cell).floor())
			if not welded.has(key):
				welded[key] = v
			if not face.has(welded[key]):
				face.append(welded[key])
		if face.size() == 3:
			triangles.append(face)
		elif face.size() > 3:
			var center := Vector3.ZERO
			for v in face:
				center += vertices[v]
			var index := vertices.size()
			vertices.append(center / face.size())
			for j in face.size():
				triangles.append(PackedInt32Array([index, face[j - 1], face[j]]))
	mesh.vertices = vertices
	for face in triangles:
		mesh.add_polygon(face)
	return mesh


func _subtract(cut: Rect2, faces: Array[PackedInt32Array], bounds: Array[Rect2],
		coords: PackedVector2Array, vertices: PackedVector3Array) -> void:
	var candidates: Array[int] = []
	var nearby: Array[int] = []
	var corners := PackedVector2Array([
		cut.position, Vector2(cut.end.x, cut.position.y), cut.end, Vector2(cut.position.x, cut.end.y)
	])
	for i in faces.size():
		if faces[i].is_empty() or not bounds[i].intersects(cut):
			continue
		var poly := PackedVector2Array()
		for v in faces[i]:
			poly.append(coords[v])
		if Geometry2D.intersect_polygons(poly, corners).is_empty():
			continue
		candidates.append(i)
	if candidates.is_empty():
		return
	# Neighbours must share the exact same subdivided edge, including those
	# beyond the rectangle. Otherwise the navigation server sees a broken seam.
	var area := cut
	for i in candidates:
		area = area.merge(bounds[i])
	for i in faces.size():
		if bounds[i].intersects(area, true) and not faces[i].is_empty():
			nearby.append(i)
	for side in 4:
		var axis := side % 2
		var limit := cut.position[axis] if side < 2 else cut.end[axis]
		var sign_in := 1.0 if side < 2 else -1.0
		var splits := {}
		var remaining: Array[int] = []
		for i in candidates:
			var inside := PackedInt32Array()
			var outside := PackedInt32Array()
			var face := faces[i]
			var has_inside := false
			var has_outside := false
			for j in face.size():
				var a := face[j - 1]
				var b := face[j]
				var da := (coords[a][axis] - limit) * sign_in
				var db := (coords[b][axis] - limit) * sign_in
				var key := Vector2i(mini(a, b), maxi(a, b))
				# Avoid sub-cell slivers at an existing corner.
				if absf(da) < 0.005:
					da = 0.0
				if absf(db) < 0.005:
					db = 0.0
				if da * db < 0.0:
					if not splits.has(key):
						splits[key] = coords.size()
						var t := da / (da - db)
						coords.append(coords[a].lerp(coords[b], t))
						vertices.append(vertices[a].lerp(vertices[b], t))
					inside.append(splits[key])
					outside.append(splits[key])
				has_inside = has_inside or db > 0.0
				has_outside = has_outside or db < 0.0
				if db >= 0.0:
					inside.append(b)
				if db <= 0.0:
					outside.append(b)
			# A run of collinear edge vertices is not a second polygon.
			if not has_inside:
				continue
			if has_outside:
				nearby.append(faces.size())
				bounds.append(bounds[i])
				faces.append(outside)
			faces[i] = inside
			remaining.append(i)
		if not splits.is_empty():
			for i in nearby:
				var face := faces[i].duplicate()
				for j in range(face.size() - 1, -1, -1):
					var a := face[j - 1]
					var b := face[j]
					var key := Vector2i(mini(a, b), maxi(a, b))
					if splits.has(key):
						face.insert(j, splits[key])
				faces[i] = face
		candidates = remaining
	for i in candidates:
		faces[i] = PackedInt32Array()
