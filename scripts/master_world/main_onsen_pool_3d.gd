class_name MainOnsenPool3D
extends Node3D

## Modular 8-Seat Main Onsen Pool (Living Artwork 2.5D in 3D Isometric Space).
## Uses official pool.png + extracted pool_fg_rim.png foreground rock rim so bathing guests
## appear naturally submerged in animated water behind foreground rocks!
## Features:
##  - 8 Editor-inspectable bathing slots with reservation & occupancy (zero overlapping guests)
##  - Continuous animated water shader + soft rising steam particles + water ripple rings around bathers
##  - Entry/exit access markers & StaticBody3D perimeter collision

signal bath_entered(guest_id: String, animal: HybridAnimal3D)
signal bath_left(guest_id: String)

const POOL_TEX_PATH: String = "res://assets/master_world/onsen/pool.png"
const POOL_FG_PATH: String = "res://assets/master_world/onsen/pool_fg_rim.png"
const WATER_SHADER_PATH: String = "res://shaders/living_artwork/living_water_25d.gdshader"

@export var concept_art := false
@export var pool_width: float = 9.2
@export var isometric_yaw_deg: float = 45.0

## 8 bathing seat offsets tucked squarely inside the turquoise water oval (clear of front & back stone rims)
const SEAT_OFFSETS_NORM: Array[Vector2] = [
	Vector2(-0.18, -0.10),
	Vector2( 0.03, -0.12),
	Vector2( 0.21, -0.08),
	Vector2(-0.26,  0.03),
	Vector2(-0.08,  0.03),
	Vector2( 0.11,  0.04),
	Vector2( 0.26,  0.04),
	Vector2( 0.01,  0.13),
]

var seat_markers: Array[Marker3D] = []
var entry_point: InterestPoint3D = null
var changing_point: InterestPoint3D = null
var _reserved_seats: Dictionary = {}   # guest_id -> seat_idx
var _occupied_seats: Dictionary = {}   # seat_idx -> { guest_id, animal, ripple, collar, base_pos }
var _steam_particles: CPUParticles3D = null
var _spout_ripples: Array[MeshInstance3D] = [] # Independent bamboo spout contact ripples (clipped inside shore!)
var _elapsed: float = 0.0


func _ready() -> void:
	add_to_group("master_onsen_pools")
	_build_pool_layers()
	_build_seats_and_access()
	_build_collision()
	_build_steam()
	_build_spout_ripples()


func _process(delta: float) -> void:
	_elapsed += delta
	# Animate bamboo spout contact ripples (2 staggered rings clipped inside water basin)
	for si: int in range(_spout_ripples.size()):
		var sr: MeshInstance3D = _spout_ripples[si]
		if sr != null and is_instance_valid(sr):
			var sp_phase: float = fposmod(_elapsed * 0.68 + float(si) * 0.5, 1.0)
			var sp_s: float = lerpf(0.35, 1.15, sp_phase)
			sr.scale = Vector3(sp_s, 1.0, sp_s * 0.68)
			var srmat: StandardMaterial3D = sr.material_override as StandardMaterial3D
			if srmat != null:
				srmat.albedo_color.a = sin(sp_phase * PI) * 0.52

	var stale_seats: Array[int] = []
	for seat_idx: int in _occupied_seats.keys():
		var info: Dictionary = _occupied_seats[seat_idx]
		var raw_anim: Variant = info.get("animal")
		if raw_anim == null or not is_instance_valid(raw_anim):
			stale_seats.append(seat_idx)
			continue
		var raw_ripple: Variant = info.get("ripple")
		if raw_ripple != null and is_instance_valid(raw_ripple):
			var ripple: MeshInstance3D = raw_ripple as MeshInstance3D
			var phase: float = fposmod(_elapsed * 0.55 + float(seat_idx) * 0.27, 1.0)
			var s: float = lerpf(0.60, 1.28, phase) # Bounded cleanly inside pool stone shore!
			ripple.scale = Vector3(s, 1.0, s * 0.65)
			var smat: StandardMaterial3D = ripple.material_override as StandardMaterial3D
			if smat != null:
				smat.albedo_color.a = sin(phase * PI) * 0.45
		# Gentle relaxing buoyancy bob on the water surface (no squash/stretch!)
		var anim_animal: HybridAnimal3D = raw_anim as HybridAnimal3D
		if anim_animal != null and bool(info.get("settled", false)):
			var bp: Vector3 = info.get("base_pos", anim_animal.global_position)
			anim_animal.global_position.y = bp.y + sin(_elapsed * 1.65 + float(seat_idx) * 1.1) * 0.022
	for stale_idx: int in stale_seats:
		var stale_gid: String = str(_occupied_seats[stale_idx].get("guest_id", ""))
		leave_bath(stale_gid, null)


func get_active_seat_limit() -> int:
	var bm: Node = get_tree().get_root().get_node_or_null("BuildingManager") if get_tree() != null else null
	if bm != null and bm.has_method("get_building"):
		var bd: BuildingData = bm.call("get_building", "main_onsen") as BuildingData
		if bd != null:
			return clampi(bd.get_effective_capacity(), 1, seat_markers.size())
	return seat_markers.size()


func has_free_seat(guest_id: String = "") -> bool:
	if not guest_id.is_empty() and _reserved_seats.has(guest_id):
		return true
	return _reserved_seats.size() < get_active_seat_limit()


func reserve_seat(guest_id: String) -> int:
	if guest_id.is_empty():
		return -1
	if _reserved_seats.has(guest_id):
		return int(_reserved_seats[guest_id])
	var limit: int = get_active_seat_limit()
	if _reserved_seats.size() >= limit:
		return -1
	for i: int in range(seat_markers.size()):
		if not _is_seat_taken(i):
			_reserved_seats[guest_id] = i
			return i
	return -1


func enter_bath(guest_id: String, animal: HybridAnimal3D) -> bool:
	if animal == null or guest_id.is_empty():
		return false
	var seat_idx: int = int(_reserved_seats.get(guest_id, -1))
	if seat_idx == -1:
		seat_idx = reserve_seat(guest_id)
	if seat_idx == -1 or seat_idx >= seat_markers.size():
		return false

	# Smoothly walk from pool steps into the warm soaking seat; switch to 'bath' + ripples once inside water!
	var seat_pos: Vector3 = seat_markers[seat_idx].global_position
	var entry_dict: Dictionary = {
		"guest_id": guest_id,
		"animal": animal,
		"ripple": null,
		"collar": null,
		"base_pos": seat_pos,
		"settled": false,
	}
	_occupied_seats[seat_idx] = entry_dict
	bath_entered.emit(guest_id, animal)

	var animal_id: int = animal.get_instance_id()
	var on_settled := func() -> void:
		if not _occupied_seats.has(seat_idx) or _occupied_seats[seat_idx].get("guest_id", "") != guest_id:
			return
		var obj: Object = instance_from_id(animal_id)
		if obj == null or not is_instance_valid(obj):
			leave_bath(guest_id, null)
			return
		var settled_animal: HybridAnimal3D = obj as HybridAnimal3D
		if settled_animal == null:
			return
		settled_animal.global_position = seat_pos
		settled_animal.set_state("bath", true)
		settled_animal.set_waterline_submersion(true, 0.29)
		settled_animal.show_status_badge("water", 1.8)

		if not settled_animal.has_baked_bath_ripple():
			var ripple: MeshInstance3D = _create_ripple_ring()
			add_child(ripple)
			if concept_art:
				ripple.rotation.y = deg_to_rad(isometric_yaw_deg)
			ripple.global_position = Vector3(seat_pos.x, global_position.y + 0.095, seat_pos.z)

			var collar: MeshInstance3D = _create_water_collar_ring()
			add_child(collar)
			collar.global_position = Vector3(seat_pos.x, global_position.y + 0.092, seat_pos.z)

			entry_dict["ripple"] = ripple
			entry_dict["collar"] = collar
		entry_dict["settled"] = true

	if animal.global_position.distance_to(seat_pos) > 0.35 and is_inside_tree():
		animal.set_state("walk")
		var tw: Tween = create_tween()
		entry_dict["tween"] = tw
		tw.tween_property(animal, "global_position", seat_pos, 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_callback(on_settled)
	else:
		on_settled.call()
	return true


func leave_bath(guest_id: String, animal: HybridAnimal3D) -> Vector3:
	var seat_idx: int = int(_reserved_seats.get(guest_id, -1))
	_reserved_seats.erase(guest_id)
	if seat_idx != -1 and _occupied_seats.has(seat_idx):
		var info: Dictionary = _occupied_seats[seat_idx]
		var raw_tw: Variant = info.get("tween")
		if raw_tw != null and is_instance_valid(raw_tw):
			(raw_tw as Tween).kill()
		var raw_ripple: Variant = info.get("ripple")
		if raw_ripple != null and is_instance_valid(raw_ripple):
			(raw_ripple as MeshInstance3D).queue_free()
		var raw_collar: Variant = info.get("collar")
		if raw_collar != null and is_instance_valid(raw_collar):
			(raw_collar as MeshInstance3D).queue_free()
		_occupied_seats.erase(seat_idx)
		bath_left.emit(guest_id)

	var exit_pos: Vector3 = entry_point.global_position if entry_point != null else (global_position + Vector3(0.0, 0.0, 3.6))
	exit_pos.y = 0.0
	if animal != null and is_instance_valid(animal):
		animal.set_waterline_submersion(false)
		animal.global_position = exit_pos
		animal.show_status_badge("heart", 1.5)
	return exit_pos


func get_settled_bather_count() -> int:
	var n: int = 0
	for info: Dictionary in _occupied_seats.values():
		if bool(info.get("settled", false)):
			n += 1
	return n


func get_seat_count() -> int:
	return seat_markers.size()


func get_occupied_count() -> int:
	return _occupied_seats.size()


func _is_seat_taken(seat_idx: int) -> bool:
	if _occupied_seats.has(seat_idx):
		return true
	for gid: String in _reserved_seats.keys():
		if int(_reserved_seats[gid]) == seat_idx:
			return true
	return false


func _build_pool_layers() -> void:
	if concept_art:
		_build_concept_pool()
		return
	if not ResourceLoader.exists(POOL_TEX_PATH):
		return
	var tex: Texture2D = load(POOL_TEX_PATH) as Texture2D
	var aspect: float = float(tex.get_height()) / maxf(float(tex.get_width()), 1.0)
	var pool_depth: float = pool_width * aspect * 1.15

	# 1. Pool Water & Back Rocks (flat on ground with continuous water ripple shader)
	var base_mesh := MeshInstance3D.new()
	base_mesh.name = "PoolWaterSurface"
	var pmesh := PlaneMesh.new()
	pmesh.size = Vector2(pool_width, pool_depth)
	pmesh.subdivide_width = 8
	pmesh.subdivide_depth = 8
	base_mesh.mesh = pmesh
	base_mesh.position = Vector3(0.0, 0.08, 0.0)
	base_mesh.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)
	base_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if ResourceLoader.exists(WATER_SHADER_PATH):
		var wmat := ShaderMaterial.new()
		wmat.shader = load(WATER_SHADER_PATH) as Shader
		wmat.set_shader_parameter("albedo_texture", tex)
		wmat.set_shader_parameter("waterfall_mode", false)
		wmat.set_shader_parameter("flow_speed", 0.95)
		wmat.set_shader_parameter("ripple_strength", 0.0036)
		wmat.set_shader_parameter("shimmer_strength", 0.12)
		wmat.set_shader_parameter("alpha_cutoff", 0.38)
		base_mesh.material_override = wmat
	add_child(base_mesh)

	# 2. Foreground Rock Rim (elevated slightly in front so lower bodies of bathers tuck behind stones!)
	if ResourceLoader.exists(POOL_FG_PATH):
		var fg_tex: Texture2D = load(POOL_FG_PATH) as Texture2D
		var fg_mesh := MeshInstance3D.new()
		fg_mesh.name = "PoolForegroundRim"
		var fg_plane := PlaneMesh.new()
		fg_plane.size = Vector2(pool_width, pool_depth)
		fg_mesh.mesh = fg_plane
		fg_mesh.position = Vector3(0.0, 0.14, 0.0)
		fg_mesh.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)
		fg_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fmat := StandardMaterial3D.new()
		fmat.albedo_texture = fg_tex
		fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		fmat.alpha_scissor_threshold = 0.42
		fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		fmat.roughness = 0.90
		fg_mesh.material_override = fmat
		add_child(fg_mesh)


func _build_seats_and_access() -> void:
	var seats_root := Node3D.new()
	seats_root.name = "BathingSeats"
	seats_root.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)
	add_child(seats_root)

	seat_markers.clear()
	for i: int in range(SEAT_OFFSETS_NORM.size()):
		var off: Vector2 = SEAT_OFFSETS_NORM[i]
		var mk := Marker3D.new()
		mk.name = "Seat_%d" % (i + 1)
		# Lower Y (-0.30) beneath PoolWaterSurface (y=0.08) so hardware Z-buffer clips the lower ~30%
		# of the upright BILLBOARD_FIXED_Y animal cleanly along a true horizontal waterline!
		mk.position = Vector3(off.x * pool_width, -0.30, off.y * pool_width * 0.72)
		seats_root.add_child(mk)
		seat_markers.append(mk)

	# Entry/Exit InterestPoint3D at the front stone steps of the Onsen
	entry_point = InterestPoint3D.new()
	entry_point.name = "OnsenEntryPoint"
	entry_point.point_id = "service_main_onsen"
	entry_point.point_type = InterestPoint3D.PointType.SERVICE_POINT
	entry_point.capacity = 8
	entry_point.interaction_duration_min = 6.0
	entry_point.interaction_duration_max = 10.5
	entry_point.preferred_animation = "bath"
	# Placed outside the front-south rim in world-aligned isometric approach
	var yaw_rad: float = deg_to_rad(isometric_yaw_deg)
	var front_dir := Vector3(sin(yaw_rad), 0.0, cos(yaw_rad))
	var right_dir := Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))
	entry_point.position = front_dir * (pool_width * 0.44)
	add_child(entry_point)

	# Changing & preparation terrace right next to the Onsen entrance (visually connects Bathhouse -> Pool!)
	changing_point = InterestPoint3D.new()
	changing_point.name = "OnsenChangingPoint"
	changing_point.point_id = "changing_main_onsen"
	changing_point.point_type = InterestPoint3D.PointType.QUEUE_POINT
	changing_point.capacity = 3
	changing_point.interaction_duration_min = 1.6
	changing_point.interaction_duration_max = 2.4
	changing_point.preferred_animation = "idle"
	changing_point.position = front_dir * (pool_width * 0.36) - right_dir * (pool_width * 0.38)
	add_child(changing_point)


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "OnsenPerimeterCollision"
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = pool_width * 0.36
	cyl.height = 1.6
	col.shape = cyl
	col.position = Vector3(0.0, 0.8, 0.0)
	body.add_child(col)
	add_child(body)


func _build_steam() -> void:
	_steam_particles = CPUParticles3D.new()
	_steam_particles.name = "OnsenSteam"
	_steam_particles.position = Vector3(0.0, 0.45, 0.0)
	_steam_particles.amount = 6 if concept_art else 14
	_steam_particles.lifetime = 3.4
	_steam_particles.preprocess = 1.2
	_steam_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_steam_particles.emission_box_extents = Vector3(pool_width * 0.28, 0.15, pool_width * 0.20)
	_steam_particles.direction = Vector3(0.0, 1.0, 0.0)
	_steam_particles.spread = 18.0
	_steam_particles.gravity = Vector3(0.08, 0.12, 0.03)
	_steam_particles.initial_velocity_min = 0.28
	_steam_particles.initial_velocity_max = 0.52

	var mat := StandardMaterial3D.new()
	if concept_art:
		mat.albedo_texture = ConceptArt.texture("terrain/steam")
	else:
		const SIZE: int = 64
		var img: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		var c: float = (float(SIZE) - 1.0) * 0.5
		for y: int in range(SIZE):
			for x: int in range(SIZE):
				var d: float = sqrt(pow(float(x) - c, 2.0) + pow(float(y) - c, 2.0)) / (c * 0.92)
				var a: float = 0.0 if d >= 1.0 else (1.0 - d) * (1.0 - d) * 0.35
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
		mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if concept_art else BaseMaterial3D.BLEND_MODE_ADD
	if concept_art:
		mat.albedo_color.a = 0.25
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.vertex_color_use_as_albedo = true
	var quad := QuadMesh.new()
	quad.size = Vector2(1.4, 1.4)
	quad.material = mat
	_steam_particles.mesh = quad

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 0.99, 0.97, 0.32), Color(1, 1, 1, 0)])
	_steam_particles.color_ramp = grad
	_steam_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_steam_particles)


func _build_spout_ripples() -> void:
	## Continuous concentric contact ripples right under the bamboo water spout (upper-left pool interior).
	var spout_root := Node3D.new()
	spout_root.name = "BambooSpoutRipples"
	spout_root.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)
	add_child(spout_root)
	_spout_ripples.clear()
	for i: int in range(2):
		var sr: MeshInstance3D = _create_ripple_ring()
		sr.name = "SpoutRipple_%d" % i
		sr.position = Vector3(-pool_width * 0.29, 0.094, -pool_width * 0.09)
		spout_root.add_child(sr)
		_spout_ripples.append(sr)


func _create_ripple_ring() -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	if concept_art:
		mat.albedo_texture = ConceptArt.texture("water/ripple")
	else:
		const SIZE: int = 64
		var img: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		var c: float = (float(SIZE) - 1.0) * 0.5
		for y: int in range(SIZE):
			for x: int in range(SIZE):
				var r: float = sqrt(pow(float(x) - c, 2.0) + pow(float(y) - c, 2.0)) / c
				var ring: float = exp(-pow((r - 0.78) / 0.09, 2.0))
				img.set_pixel(x, y, Color(0.95, 0.99, 1.0, ring))
		mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.38)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.9, 4.0) if concept_art else Vector2(1.45, 1.45)
	mi.mesh = pm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _create_water_collar_ring() -> MeshInstance3D:
	## Soft bubbly foam collar hugging the animal right where its torso meets the hot spring surface.
	var mat := StandardMaterial3D.new()
	if concept_art:
		mat.albedo_texture = ConceptArt.texture("water/ripple")
	else:
		const SIZE: int = 64
		var img: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		var c: float = (float(SIZE) - 1.0) * 0.5
		for y: int in range(SIZE):
			for x: int in range(SIZE):
				var r: float = sqrt(pow(float(x) - c, 2.0) + pow(float(y) - c, 2.0)) / c
				var band: float = exp(-pow((r - 0.58) / 0.16, 2.0)) * 0.75
				img.set_pixel(x, y, Color(0.86, 0.97, 0.99, band))
		mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(0.95, 0.99, 1.0, 0.55)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.45, 2.1) if concept_art else Vector2(1.18, 0.92)
	mi.mesh = pm
	mi.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _build_concept_pool() -> void:
	var layers := Node3D.new()
	layers.name = "BathLayers"
	layers.rotation.y = deg_to_rad(isometric_yaw_deg)
	add_child(layers)
	# Each canvas has independent margins. Put the stone arcs on their respective shores.
	var back := ConceptArt.card(layers, "onsen/bath_rim_back", pool_width, Vector3(0, 0.09, 0), Vector2(0.5, 0.58))
	var water := ConceptArt.card(layers, "onsen/bath_surface", pool_width * 1.04, Vector3(0, 0.08, 0), Vector2(0.5, 0.53))
	var front := ConceptArt.card(layers, "onsen/bath_rim_front", pool_width, Vector3(0, 0.14, 0), Vector2(0.5, 0.53))
	for layer in [back, water, front]:
		layer.rotation.x = -PI * 0.5
	back.scale.y = 0.88
	front.scale.y = 0.94
	water.scale.y = 1.48
	var bath := ShaderMaterial.new()
	bath.shader = preload("res://shaders/master_world/concept_bath.gdshader")
	bath.set_shader_parameter("paint", water.texture)
	bath.set_shader_parameter("surface_mask", ConceptArt.texture("onsen/bath_surface_mask"))
	water.material_override = bath
	var tip := Vector3(-pool_width * 0.29, 0.09, -pool_width * 0.09)
	ConceptArt.card(layers, "onsen/bath_spout_bamboo", pool_width * 0.70, tip, Vector2(0.615, 0.66))
	# Charming floating yuzu citrus & bathhouse towel/bucket/basket accents on the stone rim
	for yz: Vector3 in [Vector3(-1.35, 0.12, 0.45), Vector3(1.15, 0.12, -0.25), Vector3(0.25, 0.12, 0.72)]:
		var yuzu := ConceptArt.card(layers, "garden/yuzu", 0.34, yz, Vector2(0.5, 0.5))
		yuzu.name = "FloatingYuzu"
	ConceptArt.card(layers, "garden/bucket", 0.66, Vector3(-2.45, 0.08, 1.15))
	ConceptArt.card(layers, "garden/towel", 0.56, Vector3(-2.85, 0.12, 1.28))
	ConceptArt.card(layers, "building/basket", 0.72, Vector3(2.55, 0.08, -0.88))
