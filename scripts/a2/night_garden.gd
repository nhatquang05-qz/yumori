extends RefCounted
## All fixed lamps share one batch per painting and one for the halos.
## Suspended lanterns stay on their moving hooks under the built visual.

var _data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/night25.json"))
var _quads := {}
var _halo := QuadMesh.new()
var _batches := {}
var _marks := {}
var _active := {}
const Fireflies := preload("res://scripts/a2/forest_fireflies.gd")
var _flies: Fireflies
var _glows: Array[GeometryInstance3D] = []


# Floor positions only. Rail-mounted and hanging lamps leave the path open.
func standing_lamps() -> Array:
	return _data.pins


func build(garden: Node3D, buildings: Node3D, bridges: Node3D, sites: Dictionary,
		ground: RefCounted, mask: RefCounted) -> void:
	var glow := ShaderMaterial.new()
	glow.shader = preload("res://shaders/master_world/lantern_halo.gdshader")
	_halo.material = glow
	for key: String in _data.types:
		var spec: Dictionary = _data.types[key]
		var tex := load(spec.png) as Texture2D
		var paint := ShaderMaterial.new()
		paint.shader = preload("res://shaders/master_world/paper_lantern.gdshader")
		paint.set_shader_parameter("paint",tex)
		paint.set_shader_parameter("core",_uv(spec.core))
		var quad := QuadMesh.new()
		quad.size = tex.get_size() * (spec.height_m / tex.get_height())
		quad.material = paint
		_quads[key] = quad

	for pin: Dictionary in _data.pins:
		var p := _uv(pin.uv)
		_stand(pin,Vector3(p.x,ground.height(p),p.y),mask)
	var camera := garden.get_viewport().get_camera_3d()
	var toward_eye := garden.global_basis.inverse()*camera.global_basis.z if camera else Vector3.BACK
	for pin: Dictionary in _data.bridges:
		# Sample the painted cap, including the far rail's Y scale and the
		# bridge rotation. The layout endpoints themselves are walkable.
		var rail := bridges.get_node(pin.bridge+"/BridgeVisuals/bridge_rail_far") as Sprite3D
		# Sprite3D builds its render AABB on the next draw. Its texture
		# dimensions, offset and pixel size are already valid during _ready.
		var delta := (_uv(pin.post_uv)-Vector2(0.5,0.5))*rail.texture.get_size()
		var cap := Vector3(delta.x+rail.offset.x,rail.offset.y-delta.y,0)*rail.pixel_size
		# The horizontal bridge rail and the lamp are parallel cutouts.
		# Separate their depth along the orthographic view, keeping the
		# foot projected on the cap and behind crossing guests.
		var mount := garden.to_local(rail.to_global(cap))
		_stand(pin,mount+toward_eye*0.06,mask)
	for key: String in _marks:
		var node := MultiMeshInstance3D.new()
		node.name = "Lanterns_"+key
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = _halo if key == "halo" else _quads[key]
		batch.instance_count = _marks[key].size()
		node.multimesh = batch
		garden.add_child(node)
		_batches[key] = node
		if key == "halo":
			_glows.append(node)

	for id: String in _data.porch:
		var parent: Node3D = sites[id].get("built_vis",sites[id].root)
		var spec: Dictionary = _data.hooks[id]
		var hook: Node3D
		if spec.has("hinge"):
			hook = parent.get_node(spec.hinge)
			hook.get_node("lantern_hanging").hide()
		else:
			hook = _hook(parent.get_node(spec.get("parent",".")),spec.at)
		_hang(hook,_data.porch[id])
		var at := garden.to_local(hook.global_position)
		mask.lamp(Vector2(at.x,at.z),1.65,0.63,id)
	for anchor: Array in _data.gate:
		var hook := _hook(buildings.get_node("EntranceGate_A2/Visuals"),anchor)
		_hang(hook,"red")
		var at := garden.to_local(hook.global_position)
		mask.lamp(Vector2(at.x,at.z),2.1,0.76)

	_flies = Fireflies.new()
	_flies.name = "ForestFireflies"
	garden.add_child(_flies)
	_flies.setup(_forest_floor(garden))


func _uv(pair: Array) -> Vector2:
	return Vector2(pair[0],pair[1])


func _offset(key: String, to_core: bool) -> Vector3:
	var spec: Dictionary = _data.types[key]
	var target := _uv(spec.core) if to_core else Vector2(0.5,0.5)
	var d: Vector2 = (target-_uv(spec.pivot))*_quads[key].size
	return Vector3(d.x,-d.y,0.025 if to_core else 0.0)


func _record(key: String, site: String, pose: Transform3D) -> void:
	if not _marks.has(key):
		_marks[key] = []
	_marks[key].append([site,pose])


func _stand(pin: Dictionary, at: Vector3, mask: RefCounted) -> void:
	var key: String = pin.type
	var spec: Dictionary = _data.types[key]
	var site: String = pin.get("site","")
	# Mirror the complete artwork about its foot, including the offset core.
	var base := Transform3D(Basis.FLIP_X if pin.get("flip",false) else Basis.IDENTITY,at)
	_record(key,site,base.translated_local(_offset(key,false)))
	var center := base*_offset(key,true)
	var size := clampf(spec.height_m*1.5,1.23,2.04)
	_record("halo",site,Transform3D(Basis.from_scale(Vector3(size,size,1)),center))
	var foot := 0.0 if pin.has("bridge") else clampf(_quads[key].size.x*0.5,0.29,0.55)
	mask.lamp(Vector2(at.x,at.z),spec.radius,spec.strength,site,foot)


func _hook(parent: Node3D, at: Array) -> Node3D:
	var hook := HingedMechanism3D.new()
	hook.name = "PaperLanternHook"
	hook.position = Vector3(at[0],at[1],at[2])
	hook.reach_degrees = 3.2
	hook.phase = at[0]
	parent.add_child(hook)
	return hook


func _hang(hook: Node3D, key: String) -> void:
	for halo in [false,true]:
		var card := MeshInstance3D.new()
		card.name = "PaperGlow" if halo else "PaperLantern"
		card.mesh = _halo if halo else _quads[key]
		card.position = _offset(key,halo)
		if halo:
			card.scale = Vector3(1.36,1.36,1.0)
			_glows.append(card)
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hook.add_child(card)


func update_sites(active: Dictionary) -> void:
	if _active == active:
		return
	_active = active.duplicate()
	for key: String in _marks:
		var batch: MultiMesh = _batches[key].multimesh
		var count := 0
		for mark: Array in _marks[key]:
			if mark[0] == "" or active.get(mark[0],false):
				batch.set_instance_transform(count,mark[1])
				count += 1
		batch.visible_instance_count = count


func sync(night: float, warmth: float, settings: Node) -> void:
	for quad: QuadMesh in _quads.values():
		quad.material.set_shader_parameter("night",night)
		quad.material.set_shader_parameter("twilight",warmth)
	var strength := smoothstep(0.14,0.94,night)
	_halo.material.set_shader_parameter("strength",strength)
	for glow in _glows:
		glow.visible = strength > 0.001
	sync_fireflies(night,settings)


func sync_fireflies(night: float, settings: Node) -> void:
	_flies.sync(night,settings.graphics_quality == "LOW",settings.reduced_motion)


func _forest_floor(garden: Node3D) -> PackedVector3Array:
	# Raycast the final sculpted triangles once, including the spring cuts.
	var faces := {}
	var anchors := PackedVector3Array()
	for pair: Array in _data.forest:
		var ridge := "Ridge_0" if pair[1] < -37.0 else ("Ridge_3" if pair[0] < -24.0 else "Ridge_1")
		if not faces.has(ridge):
			faces[ridge] = garden.get_node(ridge).mesh.get_faces()
		var points: PackedVector3Array = faces[ridge]
		var origin := Vector3(pair[0],30,pair[1])
		for i in range(0,points.size(),3):
			var hit = Geometry3D.ray_intersects_triangle(origin,Vector3.DOWN,points[i],points[i+1],points[i+2])
			if hit != null:
				anchors.append(hit)
				break
	return anchors
