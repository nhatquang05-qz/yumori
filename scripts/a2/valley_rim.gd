extends RefCounted
## Four sectors of one continuous hillside outside the walkable UV rectangle.
## Each strip shares its endpoints with the neighbouring sector. Foliage roots
## and their contact shading use the actual vertices, including on steep faces.

const NORTH := 0
const EAST := 1
const SOUTH := 2
const WEST := 3
const DEPTHS := [-0.32, 0.65, 1.65, 2.9, 4.6, 6.7, 9.0, 12.0, 15.4, 19.0, 23.0, 27.0, 32.0, 37.0, 42.0]
# DEPTHS describes the continuous slope, including the spring cuts. Only
# the front and transition rows need foliage. South can project back over
# the valley because the camera looks across its high crowns.
const BACK_ROW := [12.0, 12.0, 27.0, 12.0]
var _view: Rect2
var _rise_scale: float

var _rng := RandomNumberGenerator.new()
var _cards := {}
var springs := {}
var water := ShaderMaterial.new()


func _init() -> void:
	_rng.seed = 22032
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rim_springs.json"))
	for data: Dictionary in layout.springs:
		var side: int = {"north": NORTH, "west": WEST, "east": EAST}[data.region]
		springs[side] = preload("res://scripts/a2/rim_spring.gd").new(data)
	water.shader = preload("res://shaders/master_world/rim_spring.gdshader")
	water.set_shader_parameter("bed",ConceptArt.texture("terrain/stream_bed"))
	water.set_shader_parameter("glints",ConceptArt.texture("terrain/stream_glints"))


func _position(side: int, t: float, d: float) -> Vector2:
	var west := -24.0-d
	var east := 23.0+d
	var north := -37.0-d
	var south := 40.0+d
	match side:
		NORTH: return Vector2(lerpf(west,east,t),north)
		EAST: return Vector2(east,lerpf(north,south,t))
		SOUTH: return Vector2(lerpf(east,west,t),south)
		_: return Vector2(west,lerpf(south,north,t))


func _clearance(p: Vector2) -> float:
	# Keep the river mouth, waterfall notch and the sightline through the gate.
	if p.x < -22.0:
		return smoothstep(2.75,7.0,absf(p.y-30.0))
	if p.y < -36.0:
		return lerpf(0.36,1.0,smoothstep(1.6,6.0,absf(p.x-7.0)))
	if p.y > 39.0:
		return smoothstep(3.0,13.0,absf(p.x)+maxf(0.0,p.y-46.0)*0.55)
	return 1.0


func _rise(p: Vector2, d: float) -> float:
	var relief := 2.7 + sin(p.x*0.33+p.y*0.17) + 0.72*cos(p.y*0.53-p.x*0.21)
	var ledge := smoothstep(0.8,4.9,d+0.65*sin(p.x+p.y))
	# Ease the western bank into the river without moving the other spring beds.
	var west := smoothstep(23.0,25.0,-p.x) * smoothstep(2.0,9.0,p.y) * (1.0-smoothstep(24.0,30.0,p.y))
	relief = lerpf(relief, 2.5 + 0.65*(relief-2.7), west)
	ledge = lerpf(ledge, smoothstep(0.4,6.2,d+0.32*sin(p.x*0.7+p.y*0.6)), west)
	var slope := 0.34*smoothstep(-0.3,1.2,d) + relief*ledge + 2.3*smoothstep(7.0,17.0,d)
	return -0.16 + slope*_clearance(p)


func _card(key: String) -> QuadMesh:
	if not _cards.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = ConceptArt.texture("a22/"+key)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.36
		mat.vertex_color_use_as_albedo = true
		var quad := QuadMesh.new()
		quad.material = mat
		quad.size = Vector2(1.0,float(mat.albedo_texture.get_height())/mat.albedo_texture.get_width())
		_cards[key] = quad
	return _cards[key]


func configure_view(rig: HybridCamera3D, falls: Vector2) -> void:
	_rise_scale = rig.height_to_uv()
	# Project the source surveys and the waterfall crest to the rig's Y=0 plane.
	rig.scenic_areas_uv = [Rect2(falls - Vector2(0, 3.6 * _rise_scale), Vector2.ZERO)]
	for spring in springs.values():
		var extent := Rect2(spring.points[0], Vector2.ZERO)
		for point: Array in spring.spec.path:
			extent = extent.expand(Vector2(point[0], point[1] - point[2] * _rise_scale))
		rig.scenic_areas_uv.append(extent)
	_view = rig.landscape_bounds_uv().grow(0.85)


func card_visible(center: Vector3, width: float, height: float) -> bool:
	var projected := Vector2(center.x, center.z - center.y * _rise_scale)
	var size := Vector2(width, height * _rise_scale)
	return _view.intersects(Rect2(projected - size * 0.5, size))


func _species(side: int, p: Vector2, depth: float, previous: String) -> String:
	if depth < 2.0:
		if sin(p.x*0.7+p.y*0.42) > 0.22:
			return "bank_buttercup"
		return "bank_root_rock" if previous == "bank_moss_pair" else "bank_moss_pair"
	if side == SOUTH and depth < 5.0:
		return "edge_azalea" if previous != "edge_azalea" else "bank_buttercup"
	if depth < 5.0 and previous != "edge_cliff" and _rng.randf() < 0.40:
		return "edge_cliff"
	# Echo the groves on the near bank, with an evergreen between groups.
	var key := "cedars"
	match side:
		WEST: key = "sakura" if p.y < -18.0 or absf(p.y + 5.0) < 6.0 or p.y > 14.0 else "pine"
		EAST: key = "maple" if absf(p.y + 16.0) < 6.0 or p.y > 18.0 else "bamboo"
		SOUTH: key = "sakura" if absf(p.x) > 11.0 else "gold"
		NORTH: key = "pine" if p.x < -13.0 or p.x > 13.0 else "cedars"
	if previous == "edge_" + key:
		key = "pine" if key in ["cedars", "sakura"] else "gold" if key != "gold" else "cedars"
	return "edge_" + key


func build(parent: Node3D, ground: RefCounted, earth: ShaderMaterial) -> void:
	var channels := Node3D.new()
	channels.name = "RimSprings"
	parent.add_child(channels)
	# Cards on different ridges can share a Z plane (especially at the
	# midpoint of the east bank). Separate ties along the fixed view ray.
	var planes := {}
	for side in 4:
		var spring = springs.get(side)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var clusters := {}
		var previous := ""
		var last_row := PackedVector3Array()
		var last_colors := PackedColorArray()
		var count := 44 if side == NORTH or side == SOUTH else 56
		for depth: float in DEPTHS:
			var row := PackedVector3Array()
			var colors := PackedColorArray()
			var cover: bool = depth >= 1.65 and depth <= BACK_ROW[side]
			var spacing := _rng.randf_range(0.0,3.0)
			for i in range(count+1):
				var t := float(i)/count
				var p := _position(side,t,depth)
				var height: float = ground.height(p) + _rise(p,depth)
				var at := Vector3(p.x,height,p.y)
				# Low cover at the west spring and outlet uses the same vertices as the slope.
				if side == WEST and depth == 6.7 and absf(p.y - 15.0) < 0.8:
					ConceptArt.card(parent, "a22/bank_moss_pair", 2.3, at)
				if side == WEST and depth == 1.65 and absf(p.y - 25.9) < 0.7:
					ConceptArt.card(parent, "a22/bank_buttercup", 2.2, at)
				var moss := 0.5 + 0.28*sin(p.x*0.9+p.y*0.4) + 0.21*cos(p.y*1.36)
				var color := Color("fff1cc").lerp(Color("bddcc2"),moss)
				if i > 0:
					spacing -= at.distance_to(row[-1])
				if cover and spacing <= 0 and i > 0 and i < count and _clearance(p) > 0.52:
					var key := _species(side,p,depth,previous)
					previous = key
					var width := _rng.randf_range(0.92,1.08) * (2.1 if depth < 2 else 5.3 if depth < 6 else 7.6)
					if side == SOUTH and depth < 6:
						width *= 0.62
					var h := _card(key).size.y * width
					spacing = width * _rng.randf_range(1.02,1.85)
					if depth < 2.0:
						spacing *= 1.28
					# Preserve the pond and bench sightline before testing the projected extent.
					var size := 1.0
					if side in [SOUTH,EAST] and at.z > 37.5 and absf(at.x-15.3) < 3.6+width*0.5:
						size = clampf(((at.z-38.0)*sqrt(0.5)-at.y)/h,0.0,1.0)
					var center := at + Vector3.UP * h * 0.46 * size
					if size > 0.18 and card_visible(center,width*size,h*size) and (spring == null or not spring.covers(at,width,h)):
						if not clusters.has(key):
							clusters[key] = []
						var plane := roundi(at.z*1000.0)
						while planes.has(plane):
							plane -= 8
						planes[plane] = true
						var dz := (plane-roundi(at.z*1000.0))*0.001
						center += Vector3(0,dz/_rise_scale,dz)
						clusters[key].append(Transform3D(Basis.from_scale(Vector3(width*size,width*size,1)),center))
						color = color.darkened(0.15)
				row.append(at)
				colors.append(color)
				if i > 0 and not last_row.is_empty():
					var points := [last_row[i-1],last_row[i],at,row[i-1]]
					var palette := [last_colors[i-1],last_colors[i],color,colors[i-1]]
					for j in [1,2]:
						if spring != null and spring.collect(points[0],points[j],points[j+1],
								palette[0],palette[j],palette[j+1]):
							continue
						for k in [0,j,j+1]:
							var point: Vector3 = points[k]
							st.set_color(palette[k])
							st.set_uv(Vector2(3.0, maxf(absf(point.x+0.5)-23.5,absf(point.z-1.5)-38.5)))
							st.add_vertex(point)
			last_row = row
			last_colors = colors
		if spring != null:
			spring.sculpt(st)
			spring.build_water(channels,water)
		st.index()
		st.generate_normals()
		st.set_material(earth)
		var slope := MeshInstance3D.new()
		slope.name = "Ridge_%d" % side
		slope.mesh = st.commit()
		slope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(slope)
		for key: String in clusters:
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.use_colors = true
			batch.mesh = _card(key)
			batch.instance_count = clusters[key].size()
			for i in batch.instance_count:
				var form: Transform3D = clusters[key][i]
				batch.set_instance_transform(i,form)
				var distance := maxf(absf(form.origin.x)-24.0,absf(form.origin.z)-39.0)
				batch.set_instance_color(i,Color.WHITE.lerp(Color("d4d6ca"),smoothstep(3.0,20.0,distance)))
			var trees := MultiMeshInstance3D.new()
			trees.multimesh = batch
			trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			slope.add_child(trees)


func sync_forest_light(night: float) -> void:
	# Tint the handful of shared ridge materials, never the individual trees.
	var tint := Color.WHITE.lerp(Color(0.82,0.965,1.14),night)
	for card: QuadMesh in _cards.values():
		card.material.albedo_color = tint
