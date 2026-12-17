class_name HybridCamera3D
extends Node3D

## Android-first Isometric Orthographic Camera3D rig for Yumori Hybrid 3D.
## Supports 1-finger pan, 2-finger pinch-to-zoom, PC mouse pan/wheel zoom,
## smooth exponential damping, strict XZ world-bounds clamping, and ground raycasting.

signal ground_tapped(world_position: Vector3, screen_position: Vector2)
signal camera_interacted(kind: String)

@export_group("Orthographic Zoom")
@export_range(4.0, 40.0, 0.5) var default_ortho_size: float = 16.0
@export_range(4.0, 30.0, 0.5) var min_ortho_size: float = 7.0
@export_range(10.0, 50.0, 0.5) var max_ortho_size: float = 28.0
@export_range(0.05, 0.4, 0.01) var zoom_step: float = 0.12
@export_range(1.0, 25.0, 0.5) var zoom_smoothing: float = 12.0

@export_group("Pan & Bounds")
@export var world_bounds_xz: Rect2 = Rect2(-18.0, -18.0, 36.0, 36.0)
@export_range(1.0, 25.0, 0.5) var pan_smoothing: float = 14.0
@export_range(2.0, 48.0, 1.0) var drag_threshold_px: float = 12.0
@export_range(0.2, 3.0, 0.05) var pan_speed_multiplier: float = 1.0

@export_group("Isometric Angle")
@export var isometric_pitch_deg: float = -35.264
@export var isometric_yaw_deg: float = 45.0
@export var camera_distance: float = 35.0

var camera: Camera3D = null

var _target_rig_pos: Vector3 = Vector3.ZERO
var _target_ortho_size: float = 16.0

var _emulate_touch_from_mouse: bool = false
var _active_touches: Dictionary = {}
var _primary_touch_index: int = -1
var _primary_touch_start: Vector2 = Vector2.ZERO
var _is_dragging: bool = false
var _is_pinching: bool = false
var _moved_past_threshold: bool = false

var _mouse_dragging: bool = false
var _mouse_start: Vector2 = Vector2.ZERO
var _mouse_moved: bool = false


func _ready() -> void:
	_emulate_touch_from_mouse = bool(
		ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false)
	)
	_ensure_camera()
	_target_ortho_size = clampf(default_ortho_size, min_ortho_size, max_ortho_size)
	camera.size = _target_ortho_size
	_target_rig_pos = _clamp_rig_position(position)
	position = _target_rig_pos


func _process(delta: float) -> void:
	if camera == null:
		return
	var dt: float = minf(delta, 0.05)
	var pan_alpha: float = 1.0 - exp(-pan_smoothing * dt)
	var zoom_alpha: float = 1.0 - exp(-zoom_smoothing * dt)

	_target_ortho_size = clampf(_target_ortho_size, min_ortho_size, max_ortho_size)
	camera.size = lerpf(camera.size, _target_ortho_size, zoom_alpha)

	_target_rig_pos = _clamp_rig_position(_target_rig_pos)
	position = position.lerp(_target_rig_pos, pan_alpha)
	position = _clamp_rig_position(position)


func _unhandled_input(event: InputEvent) -> void:
	if _is_ui_modal_blocking():
		return
	if event is InputEventScreenTouch:
		_handle_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_drag(event as InputEventScreenDrag)
	elif event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)


func _is_ui_modal_blocking() -> bool:
	var p: Node = get_parent()
	if p == null:
		return false
	var ui: Node = p.get_node_or_null("YumoriUI")
	return ui != null and ui.has_method("is_popup_open") and bool(ui.call("is_popup_open"))


func pan_by_screen_delta(screen_delta: Vector2, immediate: bool = false) -> void:
	if camera == null:
		return
	var vp_size: Vector2 = _get_viewport_size()
	var units_per_px: float = camera.size / maxf(vp_size.y, 1.0)

	# Project camera right & forward onto XZ ground plane for intuitive isometric panning.
	var cam_right: Vector3 = camera.global_transform.basis.x
	cam_right.y = 0.0
	cam_right = cam_right.normalized()

	var cam_forward: Vector3 = -camera.global_transform.basis.z
	cam_forward.y = 0.0
	cam_forward = cam_forward.normalized()

	var pitch_rad: float = deg_to_rad(absf(isometric_pitch_deg))
	var forward_scale: float = 1.0 / maxf(sin(pitch_rad), 0.35)

	var world_delta: Vector3 = (
		-cam_right * (screen_delta.x * units_per_px)
		+ cam_forward * (screen_delta.y * units_per_px * forward_scale)
	) * pan_speed_multiplier

	_target_rig_pos = _clamp_rig_position(_target_rig_pos + world_delta)
	if immediate:
		position = _target_rig_pos
	if screen_delta.length_squared() > 9.0:
		camera_interacted.emit("pan")


func focus_world_position(world_pos: Vector3, instant: bool = false) -> void:
	_target_rig_pos = _clamp_rig_position(Vector3(world_pos.x, 0.0, world_pos.z))
	if instant:
		position = _target_rig_pos


func zoom_to_size(new_size: float, immediate: bool = false) -> void:
	_target_ortho_size = clampf(new_size, min_ortho_size, max_ortho_size)
	if immediate and camera != null:
		camera.size = _target_ortho_size


func focus_xz(target_xz: Vector3, immediate: bool = false) -> void:
	_target_rig_pos = _clamp_rig_position(Vector3(target_xz.x, 0.0, target_xz.z))
	if immediate:
		position = _target_rig_pos


func screen_to_ground_xz(screen_pos: Vector2, ground_y: float = 0.0) -> Vector3:
	if camera == null:
		return Vector3.ZERO
	var ray_origin: Vector3 = camera.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = camera.project_ray_normal(screen_pos)
	if absf(ray_dir.y) < 0.0001:
		return Vector3(position.x, ground_y, position.z)
	var t: float = (ground_y - ray_origin.y) / ray_dir.y
	return ray_origin + ray_dir * t


func _ensure_camera() -> void:
	camera = get_node_or_null("Camera3D") as Camera3D
	if camera == null:
		camera = Camera3D.new()
		camera.name = "Camera3D"
		add_child(camera)

	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = default_ortho_size
	camera.near = 0.1
	camera.far = 160.0
	camera.rotation_degrees = Vector3(isometric_pitch_deg, isometric_yaw_deg, 0.0)
	var back_dir: Vector3 = camera.transform.basis.z
	camera.position = back_dir * camera_distance
	camera.current = true


func _handle_touch(event: InputEventScreenTouch) -> void:
	var idx: int = event.index
	if event.pressed:
		_active_touches[idx] = event.position
		if _active_touches.size() == 1:
			_primary_touch_index = idx
			_primary_touch_start = event.position
			_is_dragging = false
			_is_pinching = false
			_moved_past_threshold = false
		elif _active_touches.size() >= 2:
			_is_pinching = true
			_is_dragging = false
			_moved_past_threshold = true
	else:
		var was_tap: bool = (
			idx == _primary_touch_index
			and _active_touches.size() == 1
			and not _is_pinching
			and not _moved_past_threshold
		)
		_active_touches.erase(idx)
		if was_tap:
			ground_tapped.emit(screen_to_ground_xz(event.position), event.position)
		if _active_touches.is_empty():
			_primary_touch_index = -1
			_is_dragging = false
			_is_pinching = false
			_moved_past_threshold = false


func _handle_drag(event: InputEventScreenDrag) -> void:
	var idx: int = event.index
	if not _active_touches.has(idx):
		return
	var prev_pos: Vector2 = _active_touches[idx]
	_active_touches[idx] = event.position

	if _active_touches.size() >= 2:
		var keys: Array = _active_touches.keys()
		var other_idx: int = int(keys[0]) if int(keys[0]) != idx else int(keys[1])
		var other_pos: Vector2 = _active_touches[other_idx]
		var prev_dist: float = prev_pos.distance_to(other_pos)
		var curr_dist: float = event.position.distance_to(other_pos)
		if prev_dist > 1.0 and curr_dist > 1.0:
			var ratio: float = prev_dist / curr_dist
			zoom_to_size(_target_ortho_size * ratio)
	elif idx == _primary_touch_index:
		if not _is_dragging and event.position.distance_to(_primary_touch_start) >= drag_threshold_px:
			_is_dragging = true
			_moved_past_threshold = true
		if _is_dragging:
			pan_by_screen_delta(event.relative)


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
		zoom_to_size(_target_ortho_size / (1.0 + zoom_step))
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
		zoom_to_size(_target_ortho_size * (1.0 + zoom_step))
		return

	if _emulate_touch_from_mouse:
		return

	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_mouse_dragging = true
			_mouse_start = event.position
			_mouse_moved = false
		else:
			var was_tap: bool = _mouse_dragging and not _mouse_moved
			_mouse_dragging = false
			if was_tap:
				ground_tapped.emit(screen_to_ground_xz(event.position), event.position)


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if _emulate_touch_from_mouse or not _mouse_dragging:
		return
	if not _mouse_moved and event.position.distance_to(_mouse_start) >= drag_threshold_px:
		_mouse_moved = true
	if _mouse_moved:
		pan_by_screen_delta(event.relative)


func _clamp_rig_position(pos: Vector3) -> Vector3:
	return Vector3(
		clampf(pos.x, world_bounds_xz.position.x, world_bounds_xz.end.x),
		0.0,
		clampf(pos.z, world_bounds_xz.position.y, world_bounds_xz.end.y)
	)


func _get_viewport_size() -> Vector2:
	var vp: Viewport = get_viewport()
	if vp != null:
		var s: Vector2 = vp.get_visible_rect().size
		if s.x > 0.0 and s.y > 0.0:
			return s
	return Vector2(720.0, 1280.0)
