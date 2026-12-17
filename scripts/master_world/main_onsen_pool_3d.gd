class_name MainOnsenPool3D
extends Node3D

## Modular 8-Seat Main Onsen Pool (Living Artwork 2.5D in 3D Isometric Space).
## Uses official pool.png + extracted pool_fg_rim.png foreground rock rim so bathing guests
## appear naturally submerged in animated water behind foreground rocks!
## Features:
##  - 8 Editor-inspectable bathing slots with reservation & occupancy (zero overlapping guests)
##  - Continuous animated water shader + soft rising steam particles + water ripple rings around bathers
##  - Entry/exit access markers & StaticBody3D perimeter collision

const POOL_TEX_PATH: String = "res://assets/master_world/onsen/pool.png"
const POOL_FG_PATH: String = "res://assets/master_world/onsen/pool_fg_rim.png"
const WATER_SHADER_PATH: String = "res://shaders/living_artwork/living_water_25d.gdshader"

@export var pool_width: float = 9.2
@export var isometric_yaw_deg: float = 45.0

## 8 bathing seat offsets in pool-local isometric plane (matching pool.tscn Seat1..Seat8 proportions)
const SEAT_OFFSETS_NORM: Array[Vector2] = [
	Vector2(-0.22, -0.14),
	Vector2( 0.04, -0.17),
	Vector2( 0.28, -0.11),
	Vector2(-0.34,  0.05),
	Vector2(-0.11,  0.05),
	Vector2( 0.14,  0.06),
	Vector2( 0.34,  0.07),
	Vector2( 0.01,  0.19),
]

var seat_markers: Array[Marker3D] = []
var entry_point: InterestPoint3D = null
var _reserved_seats: Dictionary = {}   # guest_id -> seat_idx
var _occupied_seats: Dictionary = {}   # seat_idx -> { guest_id, animal, ripple }
var _steam_particles: CPUParticles3D = null
var _elapsed: float = 0.0


func _ready() -> void:
	add_to_group("master_onsen_pools")
	_build_pool_layers()
	_build_seats_and_access()
	_build_collision()
	_build_steam()


func _process(delta: float) -> void:
	_elapsed += delta
	for seat_idx: int in _occupied_seats.keys():
		var info: Dictionary = _occupied_seats[seat_idx]
		var ripple: MeshInstance3D = info.get("ripple") as MeshInstance3D
		if ripple != null and is_instance_valid(ripple):
			var phase: float = fposmod(_elapsed * 0.55 + float(seat_idx) * 0.27, 1.0)
			var s: float = lerpf(0.65, 1.38, phase)
			ripple.scale = Vector3(s, 1.0, s * 0.65)
			var smat: StandardMaterial3D = ripple.material_override as StandardMaterial3D
			if smat != null:
				smat.albedo_color.a = sin(phase * PI) * 0.42


func has_free_seat(guest_id: String = "") -> bool:
	if not guest_id.is_empty() and _reserved_seats.has(guest_id):
		return true
	return _reserved_seats.size() < seat_markers.size()


func reserve_seat(guest_id: String) -> int:
	if guest_id.is_empty():
		return -1
	if _reserved_seats.has(guest_id):
		return int(_reserved_seats[guest_id])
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

	# Place animal at submerged seat marker & switch to official species bath animation
	var seat_pos: Vector3 = seat_markers[seat_idx].global_position
	animal.global_position = seat_pos
	animal.set_state("bath", true)
	if animal.contact_shadow != null:
		animal.contact_shadow.visible = false

	# Spawn gentle water ripple ring around the bathing guest
	var ripple: MeshInstance3D = _create_ripple_ring()
	add_child(ripple)
	ripple.global_position = Vector3(seat_pos.x, global_position.y + 0.08, seat_pos.z)

	_occupied_seats[seat_idx] = {
		"guest_id": guest_id,
		"animal": animal,
		"ripple": ripple,
	}
	return true


func leave_bath(guest_id: String, animal: HybridAnimal3D) -> Vector3:
	var seat_idx: int = int(_reserved_seats.get(guest_id, -1))
	_reserved_seats.erase(guest_id)
	if seat_idx != -1 and _occupied_seats.has(seat_idx):
		var info: Dictionary = _occupied_seats[seat_idx]
		var ripple: MeshInstance3D = info.get("ripple") as MeshInstance3D
		if ripple != null and is_instance_valid(ripple):
			ripple.queue_free()
		_occupied_seats.erase(seat_idx)

	var exit_pos: Vector3 = entry_point.global_position if entry_point != null else (global_position + Vector3(0.0, 0.0, 3.6))
	if animal != null and is_instance_valid(animal):
		animal.global_position = exit_pos
		if animal.contact_shadow != null:
			animal.contact_shadow.visible = true
	return exit_pos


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
	base_mesh.position = Vector3(0.0, 0.05, 0.0)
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
		# Lower Y slightly (-0.18) so animal sits partially submerged in the warm onsen water!
		mk.position = Vector3(off.x * pool_width, -0.16, off.y * pool_width * 0.72)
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
	entry_point.position = front_dir * (pool_width * 0.44)
	add_child(entry_point)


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
	_steam_particles.amount = 14
	_steam_particles.lifetime = 3.4
	_steam_particles.preprocess = 1.2
	_steam_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_steam_particles.emission_box_extents = Vector3(pool_width * 0.28, 0.15, pool_width * 0.20)
	_steam_particles.direction = Vector3(0.0, 1.0, 0.0)
	_steam_particles.spread = 18.0
	_steam_particles.gravity = Vector3(0.08, 0.12, 0.03)
	_steam_particles.initial_velocity_min = 0.28
	_steam_particles.initial_velocity_max = 0.52

	const SIZE: int = 64
	var img: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var c: float = (float(SIZE) - 1.0) * 0.5
	for y: int in range(SIZE):
		for x: int in range(SIZE):
			var d: float = sqrt(pow(float(x) - c, 2.0) + pow(float(y) - c, 2.0)) / (c * 0.92)
			var a: float = 0.0 if d >= 1.0 else (1.0 - d) * (1.0 - d) * 0.35
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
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


func _create_ripple_ring() -> MeshInstance3D:
	const SIZE: int = 64
	var img: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var c: float = (float(SIZE) - 1.0) * 0.5
	for y: int in range(SIZE):
		for x: int in range(SIZE):
			var r: float = sqrt(pow(float(x) - c, 2.0) + pow(float(y) - c, 2.0)) / c
			var ring: float = exp(-pow((r - 0.78) / 0.09, 2.0))
			img.set_pixel(x, y, Color(0.95, 0.99, 1.0, ring))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.38)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.45, 1.45)
	mi.mesh = pm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
