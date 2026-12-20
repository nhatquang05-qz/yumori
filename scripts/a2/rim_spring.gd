extends RefCounted
## A channel in Vegetation's local UV plane. The JSON heights are survey
## notes only. Collect the actual R2 faces first, then shape their interior.

const SUBDIVISIONS := 12
const SAMPLES := 24
var spec: Dictionary
var points := PackedVector2Array()
var heights := PackedFloat32Array()
var bounds: Rect2
var _faces: Array = []
var _cuts := {}
var _drops := PackedVector2Array()
var _cut_limit := 0.0


func _init(data: Dictionary) -> void:
	spec = data
	for p: Array in data.path:
		points.append(Vector2(p[0], p[1]))
		_cut_limit = maxf(_cut_limit, p[3] * 0.61)
	bounds = Rect2(points[0], Vector2.ZERO)
	for p in points:
		bounds = bounds.expand(p)
	bounds = bounds.grow(1.25)
	match data.id:
		"cedar": _drops = PackedVector2Array([Vector2(0.50,0.79), Vector2(1.58,1.87)])
		"bamboo": _drops = PackedVector2Array([Vector2(1.28,1.47)])
	_cut_limit = maxf(0.20, (_cut_limit + 0.18 * _drops.size()) * 1.103) + 0.61


func covers(at: Vector3, width: float, height: float) -> bool:
	# An upright card can hide a channel from well in front of its base.
	var base := Vector2(at.x, at.z)
	return bounds.grow(-0.44).intersects(Rect2(base - Vector2(width*0.43, height*1.32),
		Vector2(width*0.86, height*1.32 + 0.1)))


func collect(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> bool:
	var rect := Rect2(Vector2(a.x,a.z),Vector2.ZERO).expand(Vector2(b.x,b.z)).expand(Vector2(c.x,c.z))
	if not bounds.intersects(rect):
		return false
	_faces.append([a,b,c,ca,cb,cc])
	return true


func _surface(p: Vector2) -> float:
	for f: Array in _faces:
		var a := Vector2(f[0].x,f[0].z)
		var b := Vector2(f[1].x,f[1].z) - a
		var c := Vector2(f[2].x,f[2].z) - a
		var u := (p-a).cross(c) / b.cross(c)
		var v := b.cross(p-a) / b.cross(c)
		if u >= -0.00001 and v >= -0.00001 and u+v <= 1.00001:
			return f[0].y*(1.0-u-v) + f[1].y*u + f[2].y*v
	push_error("Ridge does not cover %s at %s" % [spec.id,p])
	return 0.0


func _closest(p: Vector2) -> Vector2:
	var result := Vector2(0,INF)
	for i in points.size()-1:
		var segment := points[i+1] - points[i]
		var t := clampf((p-points[i]).dot(segment)/segment.length_squared(),0,1)
		var d := p.distance_squared_to(points[i]+t*segment)
		if d < result.y:
			result = Vector2(i+t,d)
	result.y = sqrt(result.y)
	return result


func _level(t: float) -> float:
	var i := mini(int(t),points.size()-2)
	var u := t-i
	var top := heights[i]
	var foot := heights[i+1]
	if spec.id == "cedar":
		if i < 2:
			var drop := _drops[i]
			u = u*0.15 + 0.85*smoothstep(drop.x,drop.y,t)
		elif i == 2:
			u = smoothstep(0.66,1.0,u)
	elif spec.id == "bamboo":
		if i == 1:
			u = 0.09*minf(u/0.28,1.0) + 0.91*smoothstep(_drops[0].x,_drops[0].y,t)
		elif i == 2:
			u = smoothstep(0.17,1.0,u)
	return lerpf(top,foot,u)


# x is the half width, y the fraction of unsupported water at a lip.
func _profile(t: float) -> Vector2:
	var i := mini(int(t),points.size()-2)
	var r := lerpf(spec.path[i][3],spec.path[i+1][3],t-i)*0.61
	var fall := 0.0
	for drop in _drops:
		fall = maxf(fall, smoothstep(drop.x-0.12,drop.x,t)*(1.0-smoothstep(drop.y-0.03,drop.y+0.04,t)))
		r += 0.18*smoothstep(drop.y-0.05,drop.y+0.1,t)*(1.0-smoothstep(drop.y+0.26,drop.y+0.67,t))
	r *= 1.0+0.055*sin(t*8.0)+0.048*sin(t*14.0)
	r *= 0.60+0.40*smoothstep(0.0,0.20,minf(t,points.size()-1-t))
	return Vector2(lerpf(r,0.074 if spec.id == "bamboo" else r*0.68,fall),fall)


func _cut(p: Vector2) -> Vector2:
	# Return the new height and the blend weight against the original triangle.
	if _cuts.has(p):
		return _cuts[p]
	var hit := _closest(p)
	# Beyond max half-width + waterfall widening + bank blend the original
	# plane is unchanged. Avoid evaluating the full profile for those samples.
	if hit.y > _cut_limit:
		_cuts[p] = Vector2.ZERO
		return Vector2.ZERO
	var profile := _profile(hit.x)
	var radius := maxf(profile.x,0.20)
	var height := _level(hit.x) - 0.092 - profile.y*0.31
	height += 0.17*smoothstep(radius*0.57,radius+0.12,hit.y)
	var bank := 0.070*sin(8.1*p.x+3.2*p.y) + 0.048*sin(11.4*p.y-6.3*p.x)
	var cut := Vector2(height,1.0-smoothstep(radius+0.13,radius+0.49+bank,hit.y))
	_cuts[p] = cut
	return cut


func _vertex(st: SurfaceTool, p: Vector3, tint: Color) -> void:
	var cut := _cut(Vector2(p.x,p.z))
	p.y = lerpf(p.y,cut.x,cut.y)
	# Carve the channel without changing the surrounding hillside's grass.
	st.set_color(tint)
	st.set_uv(Vector2(3.0,maxf(absf(p.x+0.5)-23.5,absf(p.z-1.5)-38.5)))
	st.add_vertex(p)


func sculpt(st: SurfaceTool) -> void:
	for p in points:
		var y := _surface(p)-0.035
		if not heights.is_empty():
			y = minf(y,heights[-1]-0.008)
		heights.append(y)
	# Barycentric subdivision keeps all perimeter vertices on the old planes.
	for f: Array in _faces:
		var a: Vector3 = (f[1]-f[0])/SUBDIVISIONS
		var b: Vector3 = (f[2]-f[0])/SUBDIVISIONS
		var da: Color = (f[4]-f[3])/SUBDIVISIONS
		var db: Color = (f[5]-f[3])/SUBDIVISIONS
		for i in SUBDIVISIONS:
			for j in SUBDIVISIONS-i:
				var pos: Vector3 = f[0]+a*i+b*j
				var col: Color = f[3]+da*i+db*j
				_vertex(st,pos,col)
				_vertex(st,pos+a,col+da)
				_vertex(st,pos+b,col+db)
				if j+i+1 < SUBDIVISIONS:
					_vertex(st,pos+b,col+db)
					_vertex(st,pos+a,col+da)
					_vertex(st,pos+a+b,col+da+db)


func _at(t: float) -> Vector2:
	var i := mini(int(t),points.size()-2)
	return points[i].lerp(points[i+1],t-i)


func _rock(parent: Node3D, key: String, t: float, offset: Vector2, width: float) -> void:
	var p := _at(t)+offset
	var cut := _cut(p)
	var y := lerpf(_surface(p),cut.x,cut.y)
	ConceptArt.card(parent,"a22/"+key,width,Vector3(p.x,y-0.065,p.y))


func _banks(parent: Node3D) -> void:
	match spec.id:
		"cedar":
			_rock(parent,"edge_cedars",0,Vector2(-0.82,-0.54),3.90)
			_rock(parent,"bank_moss_pair",0.19,Vector2(0.55,0.02),1.45)
			_rock(parent,"bank_root_rock",0,Vector2(-0.31,0.16),1.97)
			_rock(parent,"bank_slate",0.56,Vector2(0.52,-0.02),1.00)
			_rock(parent,"bank_moss_pair",1.13,Vector2(-0.62,0.06),1.16)
			_rock(parent,"bank_pebbles",1.12,Vector2(0.56,0.11),1.03)
			_rock(parent,"bank_root_rock",1.92,Vector2(1.13,-0.07),1.79)
			_rock(parent,"bank_slate",1.68,Vector2(-0.45,-0.08),0.88)
			_rock(parent,"bank_slate",2.52,Vector2(0.44,-0.35),1.25)
			_rock(parent,"bank_slate",2.10,Vector2(-0.61,0.03),1.20)
			_rock(parent,"bank_moss_pair",3.02,Vector2(1.01,-0.12),1.59)
			_rock(parent,"bank_slate",3.76,Vector2(0.43,-0.03),0.84)
			_rock(parent,"bank_buttercup",3.17,Vector2(0.65,0.11),1.12)
			_rock(parent,"bank_moss_pair",3.56,Vector2(-0.41,0.05),0.97)
		"pebbles":
			_rock(parent,"edge_sakura",0,Vector2(-0.54,-0.51),4.80)
			_rock(parent,"edge_azalea",1.75,Vector2(-2.9,1.38),2.76)
			_rock(parent,"bank_moss_pair",2.49,Vector2(-2.35,0.57),1.64)
			_rock(parent,"bank_buttercup",2.82,Vector2(-1.58,0.20),1.17)
			_rock(parent,"bank_moss_pair",0.45,Vector2(0.21,-0.30),1.46)
			_rock(parent,"bank_pebbles",0.66,Vector2(-0.10,0.46),1.05)
			_rock(parent,"bank_root_rock",0,Vector2(-0.22,0.09),1.87)
			_rock(parent,"bank_buttercup",0.91,Vector2(0.37,-0.36),1.12)
			_rock(parent,"bank_root_rock",1.75,Vector2(-1.08,0.13),1.52)
			_rock(parent,"bank_moss_pair",1.46,Vector2(0.70,-0.29),1.28)
			_rock(parent,"bank_pebbles",2.49,Vector2(-0.73,0.26),1.37)
			_rock(parent,"bank_slate",1.81,Vector2(-0.48,0.07),0.91)
			_rock(parent,"bank_pebbles",2.16,Vector2(0.63,-0.04),1.23)
			_rock(parent,"bank_moss_pair",2.82,Vector2(-0.43,0.18),0.86)
			_rock(parent,"bank_pebbles",3.06,Vector2(0.58,-0.12),0.87)
			_rock(parent,"bank_buttercup",3.24,Vector2(0.33,-0.29),0.74)
		"bamboo":
			_rock(parent,"edge_bamboo",0,Vector2(0.41,-0.26),4.83)
			_rock(parent,"bank_slate",0.46,Vector2(0.45,0.12),1.24)
			_rock(parent,"bank_root_rock",0,Vector2(0.28,0.06),1.65)
			_rock(parent,"bank_moss_pair",0.68,Vector2(-0.55,-0.09),1.06)
			_rock(parent,"bank_root_rock",1.47,Vector2(1.17,0.24),1.40)
			_rock(parent,"bank_moss_pair",1.55,Vector2(-0.72,-0.24),1.34)
			_rock(parent,"bank_slate",2.78,Vector2(-0.32,0.12),0.80)
			_rock(parent,"bank_moss_pair",2.56,Vector2(0.50,0.19),1.31)
			_rock(parent,"bank_slate",1.25,Vector2(0.51,0.04),0.89)
			_rock(parent,"bank_pebbles",1.64,Vector2(0.72,0.04),0.72)
			_rock(parent,"bank_iris",1.88,Vector2(-0.52,-0.09),1.05)
			_rock(parent,"bank_pebbles",2.16,Vector2(0.57,0.12),0.78)
	_rock(parent,"bank_pebbles",points.size()-1,Vector2(0,0.06),1.03)


func build_water(parent: Node3D, mat: ShaderMaterial) -> void:
	var node := MeshInstance3D.new()
	node.name = spec.id
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := 0.0
	var prev := Vector3.ZERO
	var count := (points.size()-1)*SAMPLES
	for k in count+1:
		var t := float(k)/SAMPLES
		var p := _at(t)
		var pos := Vector3(p.x,_level(t),p.y)
		if k > 0:
			length += prev.distance_to(pos)
		prev = pos
		var direction := (_at(minf(points.size()-1,t+0.15))-_at(maxf(0,t-0.15))).normalized()
		var profile := _profile(t)
		var across := Vector3(-direction.y,0,direction.x)*profile.x
		var impact := 10.0
		for drop in _drops:
			impact = minf(impact,p.distance_to(_at(drop.y))+maxf(0.0,drop.y-t)*1.7)
		for side in 2:
			st.set_uv(Vector2(side,length))
			st.set_uv2(Vector2(profile.x,profile.y))
			st.set_color(Color(minf(1.0,impact),float(spec.id=="pebbles"),float(spec.id=="bamboo"),
				smoothstep(0,0.08,minf(t,points.size()-1-t))))
			st.add_vertex(pos+across*(side*2-1))
		if k > 0:
			for index in [0,1,2,2,1,3]:
				st.add_index(2*k-2+index)
	node.mesh = st.commit()
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	_banks(node)
	_faces.clear()
	_cuts.clear()
