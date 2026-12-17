class_name DiningStall3D
extends Node3D

## Modular Layered Dining Service Station in 3D Isometric Space (Tea House / Food Stall).
## Preserves exact Yumori-Tea-Ramen service.gd state machine (FREE -> RESERVED -> COOKING -> SERVED -> DINING),
## layered depth separation (Interior -> Staff -> Counter -> Curtain -> Lamp),
## separate world-positioned Seat & Table for true 3D depth sorting, hot steam mist,
## and species-compatible dining animation without turning guests into mismatched species.

signal dish_ready(visit_id: String)
signal finished(visit_id: String)
signal cancelled(visit_id: String)

enum StallKind {
	TEA_HOUSE = 0,
	FOOD_STALL = 1,
}

enum ServiceState {
	FREE,
	RESERVED,
	COOKING,
	SERVED,
	DINING,
}

const STAFF_NOREN_SHADER: String = "res://shaders/master_world/master_staff_noren.gdshader"

@export var stall_kind: StallKind = StallKind.TEA_HOUSE
@export var stall_width: float = 4.6
@export var isometric_yaw_deg: float = 45.0
@export var dining_seconds: float = 5.0
@export var timeout_seconds: float = 20.0
@export var frame_seconds: float = 0.33

var state: ServiceState = ServiceState.FREE
var visitor_id: String = ""
var order_point: InterestPoint3D = null
var seat_marker: Marker3D = null

var _staff_mat: ShaderMaterial = null
var _dish_mesh: MeshInstance3D = null
var _mist_particles: CPUParticles3D = null
var _night_light: OmniLight3D = null
var _dining_animal: HybridAnimal3D = null
var _timer: float = 0.0


func _ready() -> void:
	add_to_group("master_dining_stalls")
	_build_layered_stall()
	_build_points_and_collision()
	_enter_state(ServiceState.FREE)


func _process(delta: float) -> void:
	if state == ServiceState.FREE:
		return
	_timer += delta
	match state:
		ServiceState.RESERVED, ServiceState.SERVED:
			if _timer >= timeout_seconds:
				cancel(visitor_id)
		ServiceState.COOKING:
			var step: int = int(_timer / maxf(frame_seconds, 0.05))
			if step >= 10:
				_enter_state(ServiceState.SERVED)
				dish_ready.emit(visitor_id)
			else:
				var frames: Array[int] = [1, 2, 3, 4, 3, 4, 5, 6, 7, 7]
				_set_staff_frame(frames[step])
		ServiceState.DINING:
			if _timer >= dining_seconds:
				var id: String = visitor_id
				_finish_dining_animal()
				_enter_state(ServiceState.FREE)
				finished.emit(id)


func is_free() -> bool:
	return state == ServiceState.FREE


func reserve(id: String) -> bool:
	if state != ServiceState.FREE or id.is_empty():
		return false
	visitor_id = id
	_enter_state(ServiceState.RESERVED)
	return true


func order(id: String) -> bool:
	if id != visitor_id or state != ServiceState.RESERVED:
		return false
	_enter_state(ServiceState.COOKING)
	return true


func sit(id: String, animal: HybridAnimal3D) -> bool:
	if id != visitor_id or state != ServiceState.SERVED:
		return false
	_dining_animal = animal
	if _dining_animal != null and is_instance_valid(_dining_animal) and seat_marker != null:
		var seat_world: Vector3 = seat_marker.global_position
		seat_world.y = 0.0
		_dining_animal.show_status_badge("heart", 1.6)
		if is_inside_tree() and _dining_animal.global_position.distance_to(seat_world) > 0.25:
			_dining_animal.set_state("walk")
			var tw: Tween = create_tween()
			tw.tween_property(_dining_animal, "global_position", seat_world, 0.42).set_trans(Tween.TRANS_SINE)
			tw.tween_callback(func() -> void:
				if _dining_animal != null and is_instance_valid(_dining_animal):
					if not _dining_animal.set_state("eat", true):
						_dining_animal.set_state("sit", true)
			)
		else:
			_dining_animal.global_position = seat_world
			if not _dining_animal.set_state("eat", true):
				_dining_animal.set_state("sit", true)
	_enter_state(ServiceState.DINING)
	return true


func cancel(id: String) -> bool:
	if state == ServiceState.FREE or id != visitor_id:
		return false
	_finish_dining_animal()
	_enter_state(ServiceState.FREE)
	cancelled.emit(id)
	return true


func get_staff_frame() -> int:
	if _staff_mat == null:
		return 0
	return int(_staff_mat.get_shader_parameter("current_frame"))


func get_night_light() -> OmniLight3D:
	return _night_light


func _finish_dining_animal() -> void:
	if _dining_animal != null and is_instance_valid(_dining_animal) and order_point != null:
		_dining_animal.global_position = order_point.global_position
	_dining_animal = null


func _enter_state(next: ServiceState) -> void:
	state = next
	_timer = 0.0
	if state == ServiceState.FREE:
		visitor_id = ""
	_set_staff_frame(0)
	if _dish_mesh != null:
		_dish_mesh.visible = (state == ServiceState.SERVED or state == ServiceState.DINING)
	if _mist_particles != null:
		_mist_particles.emitting = (state == ServiceState.SERVED or state == ServiceState.DINING or state == ServiceState.COOKING)


func _set_staff_frame(f: int) -> void:
	if _staff_mat != null:
		_staff_mat.set_shader_parameter("current_frame", clampi(f, 0, 7))


func _build_layered_stall() -> void:
	var root := Node3D.new()
	root.name = "LayeredVisuals"
	root.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)
	add_child(root)

	var is_tea: bool = (stall_kind == StallKind.TEA_HOUSE)
	var base_tex: Texture2D = load("res://assets/master_world/dining/tea.png" if is_tea else "res://assets/master_world/dining/ramen.png") as Texture2D
	var staff_tex: Texture2D = load("res://assets/master_world/dining/cat.png" if is_tea else "res://assets/master_world/dining/cook.png") as Texture2D
	var noren_tex: Texture2D = load("res://assets/master_world/dining/green_noren.png" if is_tea else "res://assets/master_world/dining/red_noren.png") as Texture2D
	var seat_tex: Texture2D = load("res://assets/master_world/dining/cushion.png" if is_tea else "res://assets/master_world/dining/stool.png") as Texture2D
	var table_tex: Texture2D = load("res://assets/master_world/dining/table.png") as Texture2D
	var dish_tex: Texture2D = load("res://assets/master_world/dining/cup.png" if is_tea else "res://assets/master_world/dining/bowl.png") as Texture2D

	if base_tex == null:
		return

	var split_y: float = 850.0 if is_tea else 846.0
	var split_v: float = split_y / 1254.0
	var total_h: float = stall_width
	var back_h: float = total_h * split_v
	var cnt_h: float = total_h * (1.0 - split_v)

	# 1. Interior & Roof (flush z = -0.008, slight overlap -> ZERO gap/split under isometric camera!)
	root.add_child(_make_uv_region_quad("InteriorAndRoof", base_tex, stall_width, back_h + 0.02, 0.0, split_v + 0.003, Vector3(0.0, cnt_h - 0.02, -0.008), true))

	# 2. Cat Tea Master / Shiba Chef strictly INSIDE counter (z = 0.0)
	if staff_tex != null:
		var staff_mi := MeshInstance3D.new()
		staff_mi.name = "Staff"
		var sw: float = stall_width * 0.42
		var sh: float = sw * 0.98
		staff_mi.mesh = LivingArtworkProp3D.build_subdivided_quad(sw, sh, 2, 2)
		staff_mi.position = Vector3(0.10 if is_tea else 0.0, cnt_h * 0.72, 0.0)
		staff_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_staff_mat = ShaderMaterial.new()
		_staff_mat.shader = load(STAFF_NOREN_SHADER) as Shader
		_staff_mat.set_shader_parameter("albedo_texture", staff_tex)
		_staff_mat.set_shader_parameter("hframes", 4)
		_staff_mat.set_shader_parameter("vframes", 2)
		_staff_mat.set_shader_parameter("current_frame", 0)
		_staff_mat.set_shader_parameter("clean_staff_alpha", true)
		_staff_mat.set_shader_parameter("curtain_sway", false)
		staff_mi.material_override = _staff_mat
		root.add_child(staff_mi)

	# 3. Counter Foreground (flush z = +0.008, welded seamlessly to upper stall)
	root.add_child(_make_uv_region_quad("CounterForeground", base_tex, stall_width, cnt_h, split_v, 1.0, Vector3(0.0, 0.0, 0.008), true))

	# 4. Swaying Noren Curtain (flush z = +0.016)
	if noren_tex != null:
		var noren_mi := MeshInstance3D.new()
		noren_mi.name = "NorenCurtain"
		noren_mi.mesh = LivingArtworkProp3D.build_subdivided_quad(stall_width * 0.52, stall_width * 0.22, 6, 4)
		noren_mi.position = Vector3(0.0, cnt_h * 0.28, 0.016)
		var nmat := ShaderMaterial.new()
		nmat.shader = load(STAFF_NOREN_SHADER) as Shader
		nmat.set_shader_parameter("albedo_texture", noren_tex)
		nmat.set_shader_parameter("hframes", 1)
		nmat.set_shader_parameter("vframes", 1)
		nmat.set_shader_parameter("clean_staff_alpha", false)
		nmat.set_shader_parameter("curtain_sway", true)
		noren_mi.material_override = nmat
		root.add_child(noren_mi)

	# 5. Separate World-Depth Seat, Table, Served Dish & Rising Steam (clear side terrace!)
	var side_x: float = (stall_width * 0.72) if is_tea else (-stall_width * 0.72)
	if seat_tex != null:
		root.add_child(_make_quad("GuestSeat", seat_tex, 1.15, 0.85, Vector3(side_x, 0.0, 0.25), false))

	seat_marker = Marker3D.new()
	seat_marker.name = "SeatPoint"
	seat_marker.position = Vector3(side_x, 0.0, 0.36)
	root.add_child(seat_marker)

	if table_tex != null:
		root.add_child(_make_quad("DiningTable", table_tex, 1.65, 1.15, Vector3(side_x, 0.0, 0.96), true))

	if dish_tex != null:
		_dish_mesh = _make_quad("ServedDish", dish_tex, 0.58, 0.52, Vector3(side_x, 0.58, 1.00), false)
		_dish_mesh.visible = false
		root.add_child(_dish_mesh)

	# Hot steam rising from tea / ramen (soft radial cloud puff texture)
	_mist_particles = CPUParticles3D.new()
	_mist_particles.name = "HotFoodSteam"
	_mist_particles.position = Vector3(side_x, 0.95, 0.96)
	_mist_particles.amount = 6
	_mist_particles.lifetime = 2.0
	_mist_particles.direction = Vector3(0.0, 1.0, 0.0)
	_mist_particles.spread = 15.0
	_mist_particles.gravity = Vector3(0.05, 0.14, 0.0)
	_mist_particles.initial_velocity_min = 0.2
	_mist_particles.initial_velocity_max = 0.38
	const S_SIZE: int = 32
	var s_img: Image = Image.create(S_SIZE, S_SIZE, false, Image.FORMAT_RGBA8)
	var sc: float = (float(S_SIZE) - 1.0) * 0.5
	for sy: int in range(S_SIZE):
		for sx: int in range(S_SIZE):
			var sd: float = sqrt(pow(float(sx) - sc, 2.0) + pow(float(sy) - sc, 2.0)) / (sc * 0.92)
			var sa: float = 0.0 if sd >= 1.0 else (1.0 - sd) * (1.0 - sd) * 0.42
			s_img.set_pixel(sx, sy, Color(1.0, 0.99, 0.96, sa))
	var qm := QuadMesh.new()
	qm.size = Vector2(0.55, 0.55)
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = ImageTexture.create_from_image(s_img)
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	sm.vertex_color_use_as_albedo = true
	qm.material = sm
	_mist_particles.mesh = qm
	var sgrad := Gradient.new()
	sgrad.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	sgrad.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 0.98, 0.95, 0.42), Color(1, 1, 1, 0)])
	_mist_particles.color_ramp = sgrad
	_mist_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mist_particles.emitting = false
	root.add_child(_mist_particles)

	# Warm Night Lantern Light
	_night_light = OmniLight3D.new()
	_night_light.position = Vector3(0.0, total_h * 0.52, 0.70)
	_night_light.light_color = Color("#ffd07a")
	_night_light.omni_range = 7.0
	_night_light.light_energy = 0.0
	root.add_child(_night_light)


func _make_uv_region_quad(node_name: String, tex: Texture2D, w: float, h: float, v_top: float, v_bot: float, pos: Vector3, shadow: bool) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = w * 0.5
	var n := Vector3(0.0, 0.35, 0.937).normalized()
	st.set_normal(n); st.set_uv(Vector2(0.0, v_top)); st.add_vertex(Vector3(-hw, h, 0.0))
	st.set_normal(n); st.set_uv(Vector2(1.0, v_top)); st.add_vertex(Vector3( hw, h, 0.0))
	st.set_normal(n); st.set_uv(Vector2(1.0, v_bot)); st.add_vertex(Vector3( hw, 0.0, 0.0))
	st.set_normal(n); st.set_uv(Vector2(0.0, v_top)); st.add_vertex(Vector3(-hw, h, 0.0))
	st.set_normal(n); st.set_uv(Vector2(1.0, v_bot)); st.add_vertex(Vector3( hw, 0.0, 0.0))
	st.set_normal(n); st.set_uv(Vector2(0.0, v_bot)); st.add_vertex(Vector3(-hw, 0.0, 0.0))

	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.42
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.90
	mat.metallic_specular = 0.04
	mi.material_override = mat
	return mi


func _make_quad(node_name: String, tex: Texture2D, w: float, h: float, pos: Vector3, shadow: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = LivingArtworkProp3D.build_subdivided_quad(w, h, 2, 2)
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.42
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.90
	mat.metallic_specular = 0.04
	mi.material_override = mat
	return mi


func _build_points_and_collision() -> void:
	var yaw_rad: float = deg_to_rad(isometric_yaw_deg)
	var front := Vector3(sin(yaw_rad), 0.0, cos(yaw_rad))

	order_point = InterestPoint3D.new()
	order_point.name = "OrderPoint"
	order_point.point_id = "service_tea_house" if stall_kind == StallKind.TEA_HOUSE else "service_food_stall"
	order_point.point_type = InterestPoint3D.PointType.SERVICE_POINT
	order_point.capacity = 1
	order_point.interaction_duration_min = 8.5
	order_point.interaction_duration_max = 10.5
	order_point.preferred_animation = "idle" # Wait calmly while staff cooks; switches to eat/sit once dish_ready!
	order_point.position = front * 2.05
	add_child(order_point)

	var body := StaticBody3D.new()
	body.name = "StallCollision"
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(stall_width * 0.85, 2.2, 1.55)
	col.shape = box
	col.position = Vector3(0.0, 1.1, 0.0)
	col.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)
	body.add_child(col)
	add_child(body)
