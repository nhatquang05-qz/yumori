extends RefCounted
## Local coordinates of Vegetation. All pools live only as long as this world.
var motion := preload("res://scripts/a2/life/valley_motion.gd").new()
var trees := [[],[]]
var garden: Node3D
var camera: Camera3D
var data: Dictionary
var textures := {}
var leaves := []
var insects := []
var birds := []
var wind_materials: Array[ShaderMaterial] = []
var plumes := []
var ambient: Array[CPUParticles3D] = []
var stream: ShaderMaterial
var river: Array = []
var flow_speed: float
var sample_timer := 0.0
var pond_in_view := true
var pond_position: Vector3
var sampled_position: Vector3
var sampled_size := 0.0
var sampled_view := Vector2.ZERO
var visible_trees := [[],[]]
var ground: RefCounted
var sleeping := false
var wind: WindManager

func setup(w: Node) -> void:
	garden = w.get_node("Vegetation")
	camera = w.camera_rig.camera
	pond_position = w._landmark_nodes["koi_pond"].global_position
	ground = w._ground
	wind = w.wind_manager
	data = w._moments.data
	stream = w._baths.stream
	flow_speed = w.river_3d.flow_speed
	for point in w.river_3d.get_dense_river_samples():
		var pos := garden.to_local(point.world_pos)
		river.append({"pos":Vector2(pos.x,pos.z),"half":point.width*0.5,"flow":point.flow,"dist":point.dist})
	for key in data.wings_width_m:
		textures[key] = load("res://assets/life/"+key+".png")
	for key in ["petal","maple"]:
		var leaf := MultiMeshInstance3D.new()
		leaf.name = "Drift_"+key
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = load("res://assets/life/"+key+".png")
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var quad := QuadMesh.new()
		quad.size = mat.albedo_texture.get_size()/mat.albedo_texture.get_width()
		quad.material = mat
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = quad
		batch.instance_count = data.limits_high_low[key][0]
		batch.visible_instance_count = 0
		leaf.multimesh = batch
		leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		garden.add_child(leaf)
		var slots := []
		for i in batch.instance_count:
			slots.append({"seed":fposmod(0.618034*i+0.17,1.0),"tree":null,"last":1.0,"water":{}})
		leaves.append({"key":key,"node":leaf,"slots":slots})
	for p in [Vector2(-9,13.1),Vector2(8.45,14.75),Vector2(-7,30.55),Vector2(-4.46,-5.38)]:
		add_insect(p,false)
	for p in [Vector2(16.9,36.15),Vector2(5.56,-7.6),Vector2(-10.8,27.38)]:
		add_insect(p,true)
	for pair in data.roof_candidates:
		var perches := []
		for id in pair:
			var root: Node3D = w._facility_nodes[id].root
			var key := "ryokan" if id=="guest_house" else ("reception_roof" if id=="reception_2" else "ramen_posts_roof")
			var roof := root.find_child(key,true,false) as Sprite3D
			if roof:
				var v: float = {"ryokan":0.162,"reception_roof":0.277,"ramen_posts_roof":0.121}[key]
				var px := roof.texture.get_size()*Vector2(-0.14,0.5-v)+roof.offset
				var pos := garden.to_local(roof.to_global(Vector3(px.x,px.y,0)*roof.pixel_size))
				perches.append({"roof":roof,"pos":pos+Vector3(0,0.018,0.035)})
		if perches.size()==2:
			birds.append({"ends":perches,"node":sprite("Sparrow")})
	for emitter in w._baths.steam+[w._moments.smoke]:
		var origin := garden.to_local(emitter.global_position)
		plumes.append({"node":emitter,"at":Vector2(origin.x,origin.z),"base":emitter.gravity})
	wind_materials.append(w._terrain_shader_mat)

func track_ambient(buildings: Node, river_node: Node) -> void:
	sample_timer = 0.0
	for root in [buildings, river_node]:
		if not root:
			continue
		for emitter: CPUParticles3D in root.find_children("*", "CPUParticles3D", true, false):
			if emitter.emitting and not emitter.one_shot and emitter.process_mode == Node.PROCESS_MODE_INHERIT:
				ambient.append(emitter)

func add_insect(p: Vector2, dragon: bool) -> void:
	var key := "dragonfly" if dragon else "butterfly"
	var y: float = 0.54 if dragon else ground.height(p)+0.93
	insects.append({"node":sprite(key),"key":key,"dragon":dragon,"base":Vector3(p.x,y,p.y),
		"index":insects.size()-(4 if dragon else 0),"yaw":0.0,"last":Vector3.ZERO})

func sprite(label: String) -> Sprite3D:
	var node := Sprite3D.new()
	node.name = label
	node.hide()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	garden.add_child(node)
	return node

func paint(node: Sprite3D, key: String, left: bool, alpha: float) -> void:
	if node.texture == textures[key] and node.flip_h==left and is_equal_approx(node.modulate.a,alpha):
		node.show()
		return
	node.texture = textures[key]
	node.pixel_size = data.wings_width_m[key]/node.texture.get_width()
	var pivot: Array = data.pivots_top_left.get(key,[0.5,0.5])
	node.flip_h = left
	node.offset = Vector2((0.5-pivot[0])*(-1 if left else 1),pivot[1]-0.5)*node.texture.get_size()
	node.modulate = Color(1,1,1,alpha)
	node.show()

func settings(low: bool, still: bool) -> void:
	if motion.reduced and not still and wind:
		motion.clock = wind.sim_time
	motion.low = low
	motion.reduced = still
	if not garden:
		return
	stream.set_shader_parameter("fallback_petals",low and not still)
	for mat in wind_materials:
		mat.set_shader_parameter("life_gain",0.0 if still else (0.58 if low else 1.0))
	sample_timer = 0.0
	tick(0.0)

func tick(dt: float) -> void:
	motion.advance(dt)
	sample_timer -= dt
	# Fast pans and zooms can cross the normal 0.2 s margin in a single frame.
	var viewport_size := camera.get_viewport().get_visible_rect().size
	if sample_timer<=0.0 or camera.global_position.distance_squared_to(sampled_position)>2.25 \
			or absf(camera.size-sampled_size)>1.0 or viewport_size!=sampled_view:
		sample_timer = 0.2
		sampled_position = camera.global_position
		sampled_size = camera.size
		sampled_view = viewport_size
		var view := camera.get_viewport().get_visible_rect().grow(160)
		var pixels_per_m := (viewport_size.x if camera.keep_aspect == Camera3D.KEEP_WIDTH else viewport_size.y) / camera.size
		var padded := view.grow(pixels_per_m * 3.0)
		# Freeze particle integration without clearing the plume. A wider exit
		# margin avoids toggling at the boundary during small camera movements.
		var outer := padded.grow(pixels_per_m * 1.5)
		for emitter in ambient:
			var active := emitter.process_mode == Node.PROCESS_MODE_INHERIT
			var bounds := outer if active else padded
			var needed := emitter.is_visible_in_tree() and bounds.has_point(camera.unproject_position(emitter.global_position))
			if needed != active:
				emitter.process_mode = Node.PROCESS_MODE_INHERIT if needed else Node.PROCESS_MODE_DISABLED
		pond_in_view = padded.has_point(camera.unproject_position(pond_position))
		for bug in insects:
			bug.in_view = padded.has_point(camera.unproject_position(garden.to_global(bug.base)))
		for bird in birds:
			var a := camera.unproject_position(garden.to_global(bird.ends[0].pos))
			var b := camera.unproject_position(garden.to_global(bird.ends[1].pos))
			bird.in_view = padded.intersects(Rect2(a, b-a).abs().grow(1.0))
		for kind in 2:
			visible_trees[kind].clear()
			for tree in trees[kind]:
				if view.has_point(camera.unproject_position(garden.to_global(tree.base+Vector3.UP*tree.height))):
					visible_trees[kind].append(tree)
		for plume in plumes:
			var emitter: CPUParticles3D = plume.node
			var drift := motion.wind(plume.at)*0.15
			emitter.gravity = Vector3(drift,plume.base.y,0)
	for kind in 2:
		drift_leaves(kind,dt)
	# Hide once at dusk. No poses, frame changes or path updates overnight.
	if motion.reduced or motion.night>=0.74:
		if not sleeping:
			for bug in insects:
				bug.node.hide()
			for bird in birds:
				bird.node.hide()
		sleeping = true
		return
	sleeping = false
	var quality := int(motion.low)
	for bug in insects:
		var node: Sprite3D = bug.node
		if not bug.in_view or motion.night>=0.68 or bug.index>=data.limits_high_low[bug.key][quality]:
			node.hide()
			continue
		var pose := motion.insect(bug.base,0.21*bug.index,bug.dragon)
		var velocity: Vector3 = pose.pos-bug.last
		if not node.visible:
			bug.yaw = -pose.yaw
		elif velocity.length_squared()>0.00000001:
			bug.yaw = lerp_angle(bug.yaw,atan2(-velocity.x,-velocity.z),minf(1.0,dt*8))
		bug.last = pose.pos
		node.position = pose.pos
		node.rotation = Vector3(-1.17,bug.yaw,0)
		paint(node,bug.key+("_fold" if pose.fold else ""),false,pose.alpha)
	for i in birds.size():
		var bird: Dictionary = birds[i]
		var ends: Array = bird.ends
		if not bird.in_view or i>=data.limits_high_low.sparrow[quality] or not ends[0].roof.is_visible_in_tree() or not ends[1].roof.is_visible_in_tree():
			bird.node.hide()
			continue
		var pose := motion.sparrow(ends[0].pos,ends[1].pos,7.1*i)
		bird.node.position = pose.pos
		paint(bird.node,["perch","rise","glide","dive"][pose.frame],pose.left,pose.alpha)

func drift_leaves(kind: int, dt: float) -> void:
	var pool: Dictionary = leaves[kind]
	var choices: Array = visible_trees[kind]
	var batch: MultiMesh = pool.node.multimesh
	var count := 0
	if motion.reduced or choices.is_empty():
		batch.visible_instance_count = 0
		return
	var maple := kind==1
	var period := 6.2 if maple else 8.0
	var limit: int = data.limits_high_low[pool.key][int(motion.low)]
	for i in limit:
		var slot: Dictionary = pool.slots[i]
		var u := fposmod(motion.clock/period+slot.seed,1.0)
		if not slot.water.is_empty():
			var floating: Dictionary = slot.water
			floating.age += dt
			if floating.age>=2.4:
				slot.water = {}
				slot.tree = null
				continue
			var place := downstream(floating,dt)
			set_leaf(batch,count,Transform3D(Basis(Vector3.RIGHT,-PI/2),place),slot.seed,maple,1.0-smoothstep(1.5,2.4,floating.age))
			count+=1
			continue
		if not slot.tree or u<slot.last:
			slot.erase("bank")
			slot.tree = choices[i%choices.size()]
		slot.last = u
		var tree: Dictionary = slot.tree
		if not choices.has(tree):
			slot.tree = null
			continue
		var base: Vector3 = tree.base
		base.x += 2.0*(slot.seed-0.5)
		base.z += 0.7*sin(slot.seed*TAU)
		# The overhanging blossom branch above the south bend.
		if tree.base.x==-6.0 and tree.base.z==29.0:
			base += Vector3(-1.1,0,-1.88)
		var pose := motion.leaf(base,tree.height,slot.seed,maple)
		var pos := pose.origin
		var floor_y: float = ground.height(Vector2(pos.x,pos.z)) if u>0.7 else base.y
		var fade := smoothstep(0.0,0.1,u)
		if u>0.76 and not slot.has("bank"):
			slot.bank = find_water(Vector2(pos.x,pos.z))
		elif u<0.76:
			slot.erase("bank")
		if slot.get("bank",{}).is_empty():
			fade *= 1.0-smoothstep(0.8,1.0,u)
			pose.origin.y = maxf(floor_y+0.025,pos.y)
		elif pos.y<=0.09 or u>0.985:
			slot.water = find_water(Vector2(pos.x,pos.z))
		set_leaf(batch,count,pose,slot.seed,maple,fade)
		count+=1
	batch.visible_instance_count = count

func set_leaf(batch: MultiMesh, index: int, pose: Transform3D, seed: float, maple: bool, alpha: float) -> void:
	var size := (0.12+seed*0.06) if maple else (0.07+seed*0.05)
	pose.basis = pose.basis.scaled(Vector3.ONE*size)
	batch.set_instance_transform(index,pose)
	var tint := Color.WHITE.lerp(Color(0.55,0.63,0.84),motion.night)
	tint.a = alpha
	batch.set_instance_color(index,tint)

func find_water(p: Vector2) -> Dictionary:
	for i in range(1,river.size()):
		var a: Dictionary = river[i-1]
		var b: Dictionary = river[i]
		if p.distance_squared_to(a.pos)>5.0:
			continue
		var edge: Vector2 = b.pos-a.pos
		var t := (p-Vector2(a.pos)).dot(edge)/edge.length_squared()
		if t<0 or t>1:
			continue
		var side := edge.normalized().cross(p-Vector2(a.pos))
		var width := lerpf(a.half,b.half,t)
		if absf(side)<width-0.09:
			return {"i":i,"s":lerpf(a.dist,b.dist,t),"side":side/width,"age":0.0}
	return {}

func downstream(state: Dictionary, dt: float) -> Vector3:
	state.s += dt*flow_speed*river[state.i].flow
	while state.i<river.size()-1 and state.s>river[state.i].dist:
		state.i+=1
	var a: Dictionary = river[state.i-1]
	var b: Dictionary = river[state.i]
	var t := clampf(inverse_lerp(a.dist,b.dist,state.s),0,1)
	var dir: Vector2 = (b.pos-a.pos).normalized()
	var p: Vector2 = a.pos.lerp(b.pos,t)+Vector2(-dir.y,dir.x)*state.side*lerpf(a.half,b.half,t)
	# The main stream's mesh deck is at 0.025 m along the entire profile.
	return Vector3(p.x,0.041,p.y)
