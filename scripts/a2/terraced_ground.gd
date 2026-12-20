extends RefCounted
## Heights in layout space. The drawable mesh, ray collider and Recast source
## share cell boundaries. Only the two stair runs differ (treads vs slopes).

const BATH := 0.60
const INN := 1.32
const HALF_WIDTH := 1.63
const TREAD := 0.40
const BANK := 4.65
const TOE := 5.43
const WEST := -24.0
const NORTH := -37.0
const TERRAIN_LAYER := 1 << 14

class Flight:
	var center: Vector2
	var low: float
	var high: float
	var count: int
	var run: float

	func _init(lane: Array, v: float, bottom: float, top: float, steps: int) -> void:
		for i in range(1, lane.size()):
			var a: Array = lane[i-1]
			var b: Array = lane[i]
			if a[1] <= v and v < b[1]:
				center = Vector2(lerpf(a[0], b[0], inverse_lerp(a[1], b[1], v)), v)
				break
		low = bottom
		high = top
		count = steps
		run = count * TREAD

	func contains(uv: Vector2) -> bool:
		return absf(uv.x-center.x) <= HALF_WIDTH and absf(uv.y-center.y) <= run*0.5

	func ramp(v: float) -> float:
		return lerpf(low, high, clampf(0.5 + (center.y-v)/run, 0.0, 1.0))


var flights: Array[Flight]
var approach_end: float
var approach_v: float
var _columns: Array[float]
var _rows: Array[float]


func _init(layout: Dictionary) -> void:
	var lane: Array = layout.lanes.lane_02
	flights = [Flight.new(lane,-11.24,0.0,BATH,4), Flight.new(lane,-22.32,BATH,INN,5)]
	var foot: Array = layout.bridges.Bridge_East_Wood.A
	approach_end = foot[0] - 0.33
	approach_v = foot[1]
	_columns = [-110.0, -28.0, WEST, 0.0, 1.0, 2.0, 3.0, approach_end, BANK, TOE, 23.0, 110.0]
	_rows = [-110.0, -40.0, NORTH, approach_v-2.05, approach_v-1.70, approach_v-1.35,
		approach_v-1.0, 40.0, 110.0]
	for flight in flights:
		_columns.append(flight.center.x-HALF_WIDTH)
		_columns.append(flight.center.x+HALF_WIDTH)
		var back := flight.center.y-flight.run*0.5
		_rows.append(back)
		_rows.append(flight.center.y)
		_rows.append(back+flight.run)
		# Put each riser midway between two ramp heights (max foot error 7.5 cm).
		for i in flight.count:
			var v := back + (i+0.5)*TREAD
			if not is_equal_approx(v, flight.center.y):
				_rows.append(v)
	_columns.sort()
	_rows.sort()


func world_height(p: Vector3) -> float:
	return height(Vector2(p.x-p.z, p.x+p.z) * sqrt(0.5))


func height(uv: Vector2) -> float:
	return _height_in_cell(uv, uv, false)


func _height_in_cell(uv: Vector2, cell: Vector2, visible_steps: bool) -> float:
	if cell.y <= -40 or cell.y >= flights[0].center.y+flights[0].run*0.5 or cell.x <= -28 or cell.x >= TOE:
		return 0.0
	for flight in flights:
		if flight.contains(cell):
			if visible_steps:
				var n := roundi((0.5 + (flight.center.y-cell.y)/flight.run)*flight.count)
				return lerpf(flight.low, flight.high, float(n)/flight.count)
			return flight.ramp(uv.y)
	var level := 0.0
	if cell.y < flights[1].center.y:
		level = INN
	elif cell.y < flights[0].center.y:
		# The bath exits remain level. Only the approach to the west abutment descends.
		var cross := clampf((uv.y-approach_v+2.05)/1.05, 0.0, 1.0)
		level = BATH * (1.0 - cross * clampf(uv.x/approach_end,0.0,1.0))
	var skirt := clampf((TOE-uv.x)/(TOE-BANK),0.0,1.0)
	skirt *= clampf((uv.x+28.0)/4.0,0.0,1.0) * clampf((uv.y+40.0)/3.0,0.0,1.0)
	return level * skirt


func _point(u: float, v: float, cell: Vector2, detail: bool) -> Vector3:
	return Vector3((u+v)*sqrt(0.5), _height_in_cell(Vector2(u,v),cell,detail), (v-u)*sqrt(0.5))


func _patch(x: int, z: int, detail: bool) -> PackedVector3Array:
	var u := _columns[x]
	var v := _rows[z]
	var r := _columns[x+1]
	var b := _rows[z+1]
	var cell := Vector2((u+r)*0.5,(v+b)*0.5)
	return PackedVector3Array([_point(u,v,cell,detail),_point(r,v,cell,detail),
		_point(r,b,cell,detail),_point(u,b,cell,detail)])


func _emit(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, kind: float) -> void:
	# UV.x selects ground, tread or exposed masonry. UV.y grades the sunlit edge.
	var corners := [a,b,c,d]
	for index in [0,1,2,0,2,3]:
		st.set_uv(Vector2(kind, 0.0 if index < 2 else 1.0))
		st.add_vertex(corners[index])


func _join(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	if is_equal_approx(a.y,d.y) and is_equal_approx(b.y,c.y):
		return
	if a.y+b.y > c.y+d.y:
		_emit(st,d,c,b,a,2.0)
	else:
		_emit(st,a,b,c,d,2.0)


func build_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var above: Array[PackedVector3Array] = []
	for z in range(_rows.size()-1):
		var left := PackedVector3Array()
		for x in range(_columns.size()-1):
			var face := _patch(x,z,true)
			var mid := Vector2(_columns[x]+_columns[x+1],_rows[z]+_rows[z+1])*0.5
			var stair := flights[0].contains(mid) or flights[1].contains(mid)
			_emit(st,face[0],face[1],face[2],face[3],1.0 if stair else 0.0)
			if x > 0:
				_join(st,left[1],left[2],face[3],face[0])
			if z > 0:
				_join(st,above[x][3],above[x][2],face[1],face[0])
				above[x] = face
			else:
				above.append(face)
			left = face
	return st.commit()


func _block(source: NavigationMeshSourceGeometryData3D, l: float, r: float, back: float, front: float) -> void:
	var corners := PackedVector3Array()
	for uv in [Vector2(l,back),Vector2(r,back),Vector2(r,front),Vector2(l,front)]:
		corners.append(Vector3(uv.x+uv.y,0,uv.y-uv.x)*sqrt(0.5))
	source.add_projected_obstruction(corners,-0.5,4.0,true)


func add_navigation(source: NavigationMeshSourceGeometryData3D) -> void:
	var faces := PackedVector3Array()
	for z in range(_rows.find(NORTH),_rows.find(40.0)):
		for x in range(_columns.find(WEST),_columns.find(23.0)):
			var f := _patch(x,z,false)
			faces.append_array([f[0],f[1],f[2],f[0],f[2],f[3]])
	source.add_faces(faces,Transform3D.IDENTITY)
	for flight in flights:
		var u := flight.center.x
		var v := flight.center.y
		var end := BANK+0.7 if flight.high == INN else approach_end-0.15
		# The taller wall needs extra toe clearance to avoid a sliver along lane_01.
		var front := v + (0.76 if flight.high == INN else 0.58)
		_block(source,WEST,u-HALF_WIDTH+0.35,v-0.47,front)
		_block(source,u+HALF_WIDTH-0.35,end,v-0.47,front)
		for side in [-1,1]:
			var x: float = u + side*HALF_WIDTH
			_block(source,x-0.33,x+0.33,v-flight.run*0.5,v+flight.run*0.5)
	_block(source,BANK-0.12,TOE,NORTH,approach_v-1.0)
