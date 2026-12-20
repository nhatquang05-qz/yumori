extends RefCounted

var pools := {}
var low := false
var reduced := false
var steam: Array[CPUParticles3D] = []
var stream: ShaderMaterial
var fish := [preload("res://assets/life/koi_left.png"),preload("res://assets/life/koi_right.png")]

func register(card: Sprite3D, main: bool) -> void:
	var mat: ShaderMaterial = card.material_override
	var size := card.texture.get_size()*card.pixel_size
	var scale := card.global_basis.get_scale()
	mat.set_shader_parameter("life_span_m",size*Vector2(scale.x,scale.y))
	pools[main] = {"card":card,"mat":mat,"rings":preload("res://scripts/a2/life/bath_rings.gd").new(),"count":0}

func touch(main: bool, pos: Vector3, entering: bool) -> void:
	if reduced or not pools.has(main):
		return
	var pool: Dictionary = pools[main]
	if low and pool.count>=2:
		return
	var card: Sprite3D = pool.card
	# Ground-parallel bath cards. Project onto their plane along the normal.
	var local := card.to_local(pos)
	var uv := Vector2(0.5,0.5)+(Vector2(local.x,-local.y)/card.pixel_size+Vector2(-card.offset.x,card.offset.y))/card.texture.get_size()
	if card.flip_h:
		uv.x = 1.0-uv.x
	if card.flip_v:
		uv.y = 1.0-uv.y
	pool.rings.trigger(uv,1.0 if entering else 0.45)
	pool.count += 1

func advance(dt: float) -> void:
	for pool: Dictionary in pools.values():
		if pool.count:
			pool.count = pool.rings.advance(dt,pool.mat,reduced)

func setup(w: Node) -> void:
	stream = w.river_3d.river_mesh_instance.material_override
	steam.append(w.main_onsen._steam_particles)
	for emitter in w.get_node("Buildings").find_children("*Steam*","CPUParticles3D",true,false):
		if emitter.name.begins_with("PrivateBathSteam") or emitter.name=="Onsen2Steam":
			steam.append(emitter)
	# Two bands in each original emitter's lifetime, with a soft gap.
	for emitter in steam:
		emitter.mesh.material.vertex_color_use_as_albedo = true
		emitter.position.y -= 0.18
		emitter.initial_velocity_min = 0.12
		emitter.initial_velocity_max = 0.24
		emitter.color_ramp = Gradient.new()
		emitter.color_ramp.offsets = PackedFloat32Array([0,0.18,0.38,0.63,1])

func settings(is_low: bool, still: bool, detail: int = 2) -> void:
	low = is_low
	reduced = still
	if stream:
		stream.set_shader_parameter("detail_level",0 if low else detail)
		stream.set_shader_parameter("extra_foam",detail == 2 and not low and not still)
	for emitter in steam:
		var high := 0.0 if low or still else 0.32
		emitter.color_ramp.colors = PackedColorArray([Color.TRANSPARENT,Color(1,1,1,0.52),Color(1,1,1,0.09),Color(1,1,1,high),Color(1,1,1,0)])
	if low:
		for pool: Dictionary in pools.values():
			pool.rings.limit_two()
	advance(0)

func koi_pose(koi: Sprite3D, time: float, angle: float) -> void:
	var tail := sin(time*5.6+0.8*sin(time*2.2))
	var index := 0 if reduced or tail<0.38 else 1
	if koi.texture!=fish[index]:
		koi.texture = fish[index]
		koi.pixel_size = 0.49/koi.texture.get_height()
		koi.offset = Vector2(-0.11 if index==0 else 0.11,-0.16)*koi.texture.get_size()
	koi.rotation.y = angle
