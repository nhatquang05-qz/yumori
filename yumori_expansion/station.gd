extends Node3D
## Presentation component. Let the resort director own movement and guest identity.
signal finished(visit_id: String)
signal cancelled(visit_id: String)

@export var seconds := 5.5
@export var hold_timeout := 20.0
@export var wheel_rpm := 5.0
@export var activity := ""
@export var horizontal_koi_swim := false
@export var koi_radius_x := 1.45
@export var koi_radius_z := 0.95

var visit_id := ""
var active := false
var clock := 0.0
var remaining := 0.0
var show_illustrative_guest := true
var staff: Sprite3D
var wheel: Sprite3D
var chime: Sprite3D
var guest: Sprite3D
var fish: Array[Sprite3D] = []


func _ready() -> void:
	staff = get_node_or_null("Staff")
	wheel = get_node_or_null("Axle/Wheel")
	chime = get_node_or_null("Bell")
	guest = get_node_or_null("Resting")
	for child in get_children():
		if child is Sprite3D and child.name.begins_with("Koi"):
			fish.append(child)
	_apply_depth_safe_sprites(self)
	_sync()


func _apply_depth_safe_sprites(node: Node) -> void:
	if node is Sprite3D:
		var sp: Sprite3D = node as Sprite3D
		sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		sp.alpha_scissor_threshold = 0.42
		sp.render_priority = 0
	for child in node.get_children():
		_apply_depth_safe_sprites(child)


func is_free() -> bool:
	return visit_id.is_empty()


func reserve(id: String) -> bool:
	if not is_free() or id.is_empty():
		return false
	visit_id = id
	remaining = hold_timeout
	return true


func start_service(id: String, use_illustrative_pose: bool = true) -> bool:
	if is_free() or active or id != visit_id:
		return false
	active = true
	show_illustrative_guest = use_illustrative_pose
	remaining = seconds
	_sync()
	return true


func cancel(id: String) -> bool:
	if is_free() or id != visit_id:
		return false
	_clear()
	cancelled.emit(id)
	return true


func _clear() -> void:
	active = false
	visit_id = ""
	remaining = 0.0
	show_illustrative_guest = true
	_sync()


func _sync() -> void:
	if staff:
		staff.visible = active or activity != "massage"
		staff.frame = 0
	if guest:
		guest.visible = active and show_illustrative_guest
	if has_node("Bed"):
		$Bed.visible = not (active and show_illustrative_guest)


func _process(delta: float) -> void:
	clock += delta
	if wheel:
		wheel.rotate_z(-delta * TAU * wheel_rpm / 60.0)
	if chime:
		chime.rotation.z = 0.05 * sin(clock * 1.65)
	for i in fish.size():
		var f := fish[i]
		var a := clock * (0.48 + i * 0.07) + i * PI
		if horizontal_koi_swim:
			var rx: float = koi_radius_x - i * 0.32
			var rz: float = koi_radius_z - i * 0.22
			var vx: float = -sin(a) * rx
			var vz: float = cos(a) * rz
			f.position.x = cos(a) * rx
			f.position.z = sin(a) * rz
			f.rotation.x = -PI * 0.5
			f.rotation.y = atan2(-vz, vx)
			f.rotation.z = 0.0
		else:
			f.position.x = cos(a) * (0.83 - i * 0.18)
			f.position.y = f.get_meta("base_y", f.position.y) + sin(a) * 0.235
			f.flip_h = sin(a) > 0
			f.rotation.z = atan2(0.235 * cos(a), maxf(0.075, absf(sin(a)) * (0.83 - i * 0.18))) * (-1 if f.flip_h else 1)

	if is_free():
		return
	remaining -= delta
	if activity == "private_bath" and active and guest and guest.visible:
		guest.frame = [0, 1, 2, 3, 2, 1][int(clock * 2.0) % 6]
	if remaining <= 0.0:
		var id := visit_id
		if not active:
			cancel(id)
			return
		_clear()
		finished.emit(id)
	elif active and staff:
		if activity == "souvenir":
			staff.frame = clampi(int(4.0 * (1.0 - remaining / maxf(seconds, 0.01))), 0, 3)
		else:
			staff.frame = [0, 1, 2, 3, 2, 1][int((seconds - remaining) * 3.8) % 6]
