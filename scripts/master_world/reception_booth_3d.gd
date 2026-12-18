class_name ReceptionBooth3D
extends Node3D

## Modular Layered Reception Booth (Bear Clerk inside booth!)
## Layers strictly separated in 3D depth:
##  - Back / Interior & Roof (booth.png upper region)
##  - Bear Clerk Staff (clerk.png 4 frames: 0=Idle, 1=Greet, 2=Prepare Ticket, 3=Hand Ticket)
##  - Counter Foreground (booth.png lower region — leaves hands & ticket visible!)
##  - Customer Service Point + Queue Point + Collision + Warm Night Lanterns

signal ticket_issued(visit_id: String)
signal ready_for_next_guest()

const BOOTH_TEX: String = "res://assets/master_world/reception/booth.png"
const CLERK_TEX: String = "res://assets/master_world/reception/clerk.png"
const STAFF_SHADER: String = "res://shaders/master_world/master_staff_noren.gdshader"

@export var concept_art := false
@export var booth_width: float = 4.6
@export var isometric_yaw_deg: float = 45.0

var service_point: InterestPoint3D = null
var queue_point: InterestPoint3D = null
var busy: bool = false
var current_visit_id: String = ""

var _staff_mat: ShaderMaterial = null
var _serve_timer: float = 0.0
var _serve_stage: int = 0
var _night_light: OmniLight3D = null
var _counter_ticket: Sprite3D = null


func _ready() -> void:
	add_to_group("master_reception_booths")
	_build_layered_booth()
	_build_points_and_collision()


var _idle_time := 0.0

func _process(delta: float) -> void:
	if not busy:
		if concept_art:
			_idle_time = fmod(_idle_time+delta,6.4)
			_set_clerk_frame(1 if _idle_time>6.04 else 0)
		return
	_serve_timer += delta
	if _serve_stage == 1 and _serve_timer >= 0.85:
		_serve_stage = 2
		_set_clerk_frame(2) # Prepare ticket
		if _counter_ticket != null:
			_counter_ticket.visible = true
	elif _serve_stage == 2 and _serve_timer >= 1.60:
		_serve_stage = 3
		_set_clerk_frame(3) # Hand ticket over counter
		ticket_issued.emit(current_visit_id)
	elif _serve_stage == 3 and _serve_timer >= 2.50:
		_set_clerk_frame(0) # Return to idle
		if _counter_ticket != null:
			_counter_ticket.visible = false
		busy = false
		_serve_stage = 0
		current_visit_id = ""
		ready_for_next_guest.emit()


func start_serving(visit_id: String) -> bool:
	if busy or visit_id.is_empty():
		return false
	busy = true
	current_visit_id = visit_id
	_serve_timer = 0.0
	_serve_stage = 1
	_set_clerk_frame(1) # Greet guest
	return true


func cancel_serving(visit_id: String) -> void:
	if busy and current_visit_id == visit_id:
		busy = false
		_serve_stage = 0
		current_visit_id = ""
		_set_clerk_frame(0)
		if _counter_ticket != null:
			_counter_ticket.visible = false


func hide_counter_ticket() -> void:
	if _counter_ticket != null:
		_counter_ticket.visible = false


func is_counter_ticket_visible() -> bool:
	return _counter_ticket != null and _counter_ticket.visible


func get_clerk_frame() -> int:
	if concept_art:
		return $LayeredVisuals/Clerk.frame
	if _staff_mat == null:
		return 0
	return int(_staff_mat.get_shader_parameter("current_frame"))


func get_night_light() -> OmniLight3D:
	return _night_light


func _set_clerk_frame(frame_idx: int) -> void:
	if concept_art:
		$LayeredVisuals/Clerk.frame = frame_idx
	if _staff_mat != null:
		_staff_mat.set_shader_parameter("current_frame", clampi(frame_idx, 0, 3))


func _build_layered_booth() -> void:
	var root := Node3D.new()
	root.name = "LayeredVisuals"
	root.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)
	add_child(root)

	if concept_art:
		ConceptArt.card(root, "building/reception_roof", booth_width, Vector3(0, 0, -0.2))
		var clerk := ConceptArt.card(root, "animals/chr_reception_bow", 6.3, Vector3(0, 0.47, 0))
		clerk.hframes = 4
		clerk.offset = Vector2(0, 112)
		clerk.name = "Clerk"
		var desk := ConceptArt.card(root, "building/reception_desk", booth_width * 0.64, Vector3(0, 0, 0.6))
		desk.scale.y = 0.72
		_counter_ticket = _make_counter_ticket_sprite()
		root.add_child(_counter_ticket)
		return
	var booth_tex: Texture2D = load(BOOTH_TEX) as Texture2D
	var clerk_tex: Texture2D = load(CLERK_TEX) as Texture2D
	if booth_tex == null:
		return

	# booth.png is 1254 x 1254: Back+Roof = y 0..790 (top 63%), Counter = y 790..1254 (bottom 37%)
	var total_h: float = booth_width
	var back_h: float = total_h * (790.0 / 1254.0)
	var counter_h: float = total_h * (464.0 / 1254.0)
	var split_v: float = 790.0 / 1254.0

	# 1. Back Wall + Roof (flush z = -0.008, slight vertical overlap -> ZERO seam under isometric camera!)
	var back_mi := _make_uv_region_quad("InteriorAndRoof", booth_tex, booth_width, back_h + 0.02, 0.0, split_v + 0.003, Vector3(0.0, counter_h - 0.02, -0.008), true)
	root.add_child(back_mi)

	# 2. Bear Clerk Staff strictly INSIDE the booth (z = 0.0, hands & ticket cleanly above counter!)
	if clerk_tex != null:
		var clerk_mi := MeshInstance3D.new()
		clerk_mi.name = "BearClerkStaff"
		var clerk_w: float = booth_width * 0.43
		var clerk_h: float = clerk_w * 0.96
		clerk_mi.mesh = LivingArtworkProp3D.build_subdivided_quad(clerk_w, clerk_h, 2, 2)
		clerk_mi.position = Vector3(0.0, counter_h * 0.68, 0.0)
		clerk_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_staff_mat = ShaderMaterial.new()
		_staff_mat.shader = load(STAFF_SHADER) as Shader
		_staff_mat.set_shader_parameter("albedo_texture", clerk_tex)
		_staff_mat.set_shader_parameter("hframes", 4)
		_staff_mat.set_shader_parameter("vframes", 1)
		_staff_mat.set_shader_parameter("current_frame", 0)
		_staff_mat.set_shader_parameter("clean_staff_alpha", true)
		_staff_mat.set_shader_parameter("curtain_sway", false)
		clerk_mi.material_override = _staff_mat
		root.add_child(clerk_mi)

	# 3. Counter Foreground (flush z = +0.008, welded seamlessly to upper booth)
	var cnt_mi := _make_uv_region_quad("CounterForeground", booth_tex, booth_width, counter_h, split_v, 1.0, Vector3(0.0, 0.0, 0.008), true)
	root.add_child(cnt_mi)

	# 4. Warm Night Lantern Light
	_night_light = OmniLight3D.new()
	_night_light.position = Vector3(0.0, total_h * 0.55, 0.65)
	_night_light.light_color = Color("#ffd07a")
	_night_light.omni_range = 7.0
	_night_light.light_energy = 0.0
	root.add_child(_night_light)


func _make_counter_ticket_sprite() -> Sprite3D:
	## Cozy hand-painted warm gold ticket prop on the reception counter (empty resource_path -> pure A2!).
	var img := Image.create(20, 13, false, Image.FORMAT_RGBA8)
	var border_col := Color("6a4326")
	var fill_col := Color("f8d166")
	var inner_col := Color("fae394")
	for y in range(13):
		for x in range(20):
			var on_edge: bool = (x == 0 or x == 19 or y == 0 or y == 12)
			var on_inner: bool = (x >= 3 and x <= 16 and y >= 3 and y <= 9)
			img.set_pixel(x, y, border_col if on_edge else (inner_col if on_inner else fill_col))
	var sp := Sprite3D.new()
	sp.name = "CounterTicket"
	sp.texture = ImageTexture.create_from_image(img)
	sp.pixel_size = 0.014
	sp.position = Vector3(0.18, 0.88, 0.64)
	sp.rotation_degrees = Vector3(0.0, 0.0, -8.0)
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sp.alpha_scissor_threshold = 0.35
	sp.shaded = false
	sp.visible = false
	return sp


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


func _build_points_and_collision() -> void:
	var yaw_rad: float = deg_to_rad(isometric_yaw_deg)
	var front := Vector3(sin(yaw_rad), 0.0, cos(yaw_rad))
	var right := Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))

	service_point = InterestPoint3D.new()
	service_point.name = "ReceptionServicePoint"
	service_point.point_id = "service_reception"
	service_point.point_type = InterestPoint3D.PointType.SERVICE_POINT
	service_point.capacity = 1
	service_point.interaction_duration_min = 2.6
	service_point.interaction_duration_max = 3.2
	service_point.preferred_animation = "happy"
	service_point.position = front * 1.95
	add_child(service_point)

	queue_point = InterestPoint3D.new()
	queue_point.name = "ReceptionQueuePoint"
	queue_point.point_id = "queue_reception"
	queue_point.point_type = InterestPoint3D.PointType.QUEUE_POINT
	queue_point.capacity = 3
	queue_point.interaction_duration_min = 1.8
	queue_point.interaction_duration_max = 3.2
	queue_point.preferred_animation = "idle"
	queue_point.position = front * 3.25 + right * 0.35
	add_child(queue_point)

	var body := StaticBody3D.new()
	body.name = "BoothCollision"
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(booth_width * 0.82, 2.2, 1.55)
	col.shape = box
	col.position = Vector3(0.0, 1.1, 0.0)
	col.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)
	body.add_child(col)
	add_child(body)
