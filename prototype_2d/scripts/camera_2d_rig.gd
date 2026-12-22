extends Node2D

const IsoProjection2D := preload("res://prototype_2d/scripts/iso_projection_2d.gd")

## Pure 2D Isometric Camera2D rig matching HybridCamera3D's exact framing,
## zoom range, bounds clamping, 1-finger pan, and 2-finger pinch-zoom around touch midpoint.

signal ground_tapped(world_position: Vector3, screen_position: Vector2)
signal ground_long_pressed(world_position: Vector3, screen_position: Vector2)
signal camera_interacted(kind: String)

var proj: IsoProjection2D = null
var camera: Camera2D = null

var default_ortho_size: float = 21.5
var min_ortho_size: float = 7.5
var max_ortho_size: float = 28.0
var zoom_step: float = 0.12
var zoom_smoothing: float = 12.0
var pan_smoothing: float = 14.0
var drag_threshold_px: float = 12.0
var pan_speed_multiplier: float = 1.0

var playable_uv: Rect2 = Rect2(-21.0, -31.0, 40.0, 64.0)
var landscape_uv: Rect2 = Rect2(-27.5, -43.5, 53.0, 90.5)
var world_bounds_xz: Rect2 = Rect2(-52.0, -52.0, 104.0, 104.0)

var _portrait_scale: float = 1.0
var _target_ortho_size: float = 21.5
var _current_ortho_size: float = 21.5
var _target_rig_pos: Vector3 = Vector3.ZERO
var _rig_pos: Vector3 = Vector3.ZERO
var _focus_from: Vector3 = Vector3.ZERO
var _focus_duration: float = 0.0
var _focus_elapsed: float = 0.0

var _emulate_touch_from_mouse: bool = false
var _active_touches: Dictionary = {}
var _primary_touch_index: int = -1
var _primary_touch_start: Vector2 = Vector2.ZERO
var _is_dragging: bool = false
var _is_pinching: bool = false
var _moved_past_threshold: bool = false
var _last_pinch_dist: float = 0.0
var _last_pinch_mid: Vector2 = Vector2.ZERO

var _mouse_dragging: bool = false
var _mouse_start: Vector2 = Vector2.ZERO
var _mouse_moved: bool = false
var _hold_active: bool = false
var _hold_elapsed: float = 0.0
var _hold_fired: bool = false
var _hold_screen_pos: Vector2 = Vector2.ZERO
const LONG_PRESS_SEC: float = 0.45


func setup(p_proj: IsoProjection2D, cam_meta: Dictionary) -> void:
	proj = p_proj
	default_ortho_size = float(cam_meta.get("default_ortho_size", 21.5))
	min_ortho_size = float(cam_meta.get("min_ortho_size", 7.5))
	max_ortho_size = float(cam_meta.get("max_ortho_size", 28.0))
	if cam_meta.has("playable_uv"):
		playable_uv = _to_r2(cam_meta["playable_uv"])
	if cam_meta.has("landscape_uv"):
		landscape_uv = _to_r2(cam_meta["landscape_uv"])
	if cam_meta.has("world_bounds_xz"):
		world_bounds_xz = _to_r2(cam_meta["world_bounds_xz"])
	if cam_meta.has("rig_pos"):
		_rig_pos = IsoProjection2D._to_v3(cam_meta["rig_pos"])
		_target_rig_pos = _rig_pos

	_ensure_camera()
	_portrait_scale = _viewport_scale()
	var eff_max: float = get_effective_max_ortho_size()
	var eff_min: float = minf(min_ortho_size * _portrait_scale, eff_max)
	_target_ortho_size = clampf(default_ortho_size * _portrait_scale, eff_min, eff_max)
	_current_ortho_size = _target_ortho_size
	_target_rig_pos = _clamp_rig_position(_target_rig_pos, _target_ortho_size)
	_rig_pos = _target_rig_pos
	_sync_camera_transform()


func _ready() -> void:
	_emulate_touch_from_mouse = bool(
		ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false)
	)
	_ensure_camera()
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)


func _ensure_camera() -> void:
	if camera == null:
		camera = get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		camera = Camera2D.new()
		camera.name = "Camera2D"
		camera.enabled = true
		camera.position_smoothing_enabled = false
		add_child(camera)
	camera.make_current()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		_on_viewport_size_changed()


func _get_viewport_size() -> Vector2:
	var vp := get_viewport()
	if vp != null:
		var r := vp.get_visible_rect().size
		if r.x > 1.0 and r.y > 1.0:
			return r
	return Vector2(720.0, 1280.0)


func _viewport_scale(size := Vector2.ZERO) -> float:
	if not playable_uv.has_area():
		return 1.0
	var vp := size if size.x > 0.0 else _get_viewport_size()
	return maxf(1.0, (9.0 / 16.0) * vp.y / maxf(vp.x, 1.0))


func _on_viewport_size_changed() -> void:
	var scale_now: float = _viewport_scale()
	var factor: float = scale_now / maxf(_portrait_scale, 0.001)
	_portrait_scale = scale_now
	_current_ortho_size *= factor
	_target_ortho_size *= factor
	recalculate_bounds(true)


func get_effective_max_ortho_size(vp_size := Vector2.ZERO) -> float:
	var limit: float = max_ortho_size * _viewport_scale(vp_size)
	var vp := vp_size if vp_size.x > 0.0 else _get_viewport_size()
	var aspect: float = maxf(vp.x, 1.0) / maxf(vp.y, 1.0)
	var sin_pitch: float = sin(deg_to_rad(35.264))
	var half_w_unit: float = 0.5 * aspect
	var half_v_unit: float = 0.5 / sin_pitch
	var max_by_u: float = (landscape_uv.size.x * 0.5) / maxf(half_w_unit, 0.001)
	var max_by_v: float = (landscape_uv.size.y * 0.5) / maxf(half_v_unit, 0.001)
	limit = minf(limit, maxf(minf(max_by_u, max_by_v) - 0.05, 1.0))
	return limit


func recalculate_bounds(clamp_immediately: bool = true) -> void:
	var eff_max: float = get_effective_max_ortho_size()
	var eff_min: float = minf(min_ortho_size * _portrait_scale, eff_max)
	_target_ortho_size = clampf(_target_ortho_size, eff_min, eff_max)
	if clamp_immediately:
		_current_ortho_size = clampf(_current_ortho_size, eff_min, eff_max)
	_target_rig_pos = _clamp_rig_position(_target_rig_pos, _target_ortho_size)
	if clamp_immediately:
		_rig_pos = _clamp_rig_position(_rig_pos, _current_ortho_size)
	_sync_camera_transform()


func _process(delta: float) -> void:
	if camera == null or proj == null:
		return
	var dt: float = minf(delta, 0.05)
	var pan_alpha: float = 1.0 - exp(-pan_smoothing * dt)
	var zoom_alpha: float = 1.0 - exp(-zoom_smoothing * dt)

	var eff_max: float = get_effective_max_ortho_size()
	var eff_min: float = minf(min_ortho_size * _portrait_scale, eff_max)
	_target_ortho_size = clampf(_target_ortho_size, eff_min, eff_max)
	_current_ortho_size = clampf(lerpf(_current_ortho_size, _target_ortho_size, zoom_alpha), eff_min, eff_max)

	_target_rig_pos = _clamp_rig_position(_target_rig_pos, _target_ortho_size)
	if _focus_duration > 0.0:
		_focus_elapsed += delta
		_rig_pos = _focus_from.lerp(_target_rig_pos, smoothstep(0.0, _focus_duration, _focus_elapsed))
		if _focus_elapsed >= _focus_duration:
			_focus_duration = 0.0
	else:
		_rig_pos = _rig_pos.lerp(_target_rig_pos, pan_alpha)
	_rig_pos = _clamp_rig_position(_rig_pos, _current_ortho_size)
	_sync_camera_transform()
	if _hold_active and not _hold_fired and not _is_pinching and not _moved_past_threshold and not _mouse_moved:
		_hold_elapsed += dt
		if _hold_elapsed >= LONG_PRESS_SEC:
			_hold_fired = true
			_hold_active = false
			var wp := screen_to_ground_xz(_hold_screen_pos, 0.0)
			ground_long_pressed.emit(wp, _hold_screen_pos)


func _sync_camera_transform() -> void:
	if camera == null or proj == null:
		return
	var vp := _get_viewport_size()
	camera.position = proj.world_to_2d(_rig_pos)
	camera.zoom = proj.ortho_size_to_zoom(_current_ortho_size, vp.y)


func _is_ui_modal_blocking() -> bool:
	var p: Node = get_parent()
	if p == null:
		return false
	var ui: Node = p.get_node_or_null("YumoriUI")
	return ui != null and ui.has_method("is_popup_open") and bool(ui.call("is_popup_open"))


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


func _handle_touch(ev: InputEventScreenTouch) -> void:
	if ev.pressed:
		_active_touches[ev.index] = ev.position
		if _active_touches.size() == 1:
			_primary_touch_index = ev.index
			_primary_touch_start = ev.position
			_is_dragging = true
			_is_pinching = false
			_moved_past_threshold = false
			_hold_active = true
			_hold_elapsed = 0.0
			_hold_fired = false
			_hold_screen_pos = ev.position
		elif _active_touches.size() >= 2:
			_is_dragging = false
			_is_pinching = true
			_moved_past_threshold = true
			_hold_active = false
			var pts: Array = _active_touches.values()
			_last_pinch_dist = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
			_last_pinch_mid = ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5
	else:
		var was_tap: bool = (
			ev.index == _primary_touch_index
			and not _is_pinching
			and not _moved_past_threshold
			and not _hold_fired
			and _active_touches.size() <= 1
		)
		_hold_active = false
		_hold_fired = false
		_active_touches.erase(ev.index)
		if _active_touches.is_empty():
			_is_dragging = false
			_is_pinching = false
			_primary_touch_index = -1
		elif _active_touches.size() == 1:
			_is_pinching = false
			_primary_touch_index = int(_active_touches.keys()[0])
			_primary_touch_start = _active_touches[_primary_touch_index]
			_is_dragging = true
		if was_tap:
			_emit_ground_tap(ev.position)


func _handle_drag(ev: InputEventScreenDrag) -> void:
	_active_touches[ev.index] = ev.position
	if _is_pinching and _active_touches.size() >= 2:
		var pts: Array = _active_touches.values()
		var p0: Vector2 = pts[0]
		var p1: Vector2 = pts[1]
		var new_dist: float = p0.distance_to(p1)
		var new_mid: Vector2 = (p0 + p1) * 0.5
		if _last_pinch_dist > 12.0 and new_dist > 12.0:
			var ratio: float = _last_pinch_dist / new_dist
			_zoom_around_screen_point(_target_ortho_size * ratio, new_mid, true)
		var mid_delta: Vector2 = new_mid - _last_pinch_mid
		if mid_delta.length_squared() > 0.25:
			pan_by_screen_delta(mid_delta, false, true)
		_last_pinch_dist = new_dist
		_last_pinch_mid = new_mid
		return

	if _is_dragging and ev.index == _primary_touch_index:
		if not _moved_past_threshold and ev.position.distance_to(_primary_touch_start) >= drag_threshold_px:
			_moved_past_threshold = true
		if _moved_past_threshold:
			pan_by_screen_delta(ev.relative, false, true)


func _handle_mouse_button(ev: InputEventMouseButton) -> void:
	if _emulate_touch_from_mouse and ev.button_index == MOUSE_BUTTON_LEFT:
		return
	if ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
		_zoom_around_screen_point(_target_ortho_size * (1.0 - zoom_step), ev.position, true)
		return
	if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
		_zoom_around_screen_point(_target_ortho_size * (1.0 + zoom_step), ev.position, true)
		return
	if ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_mouse_dragging = true
			_mouse_start = ev.position
			_mouse_moved = false
			_hold_active = true
			_hold_elapsed = 0.0
			_hold_fired = false
			_hold_screen_pos = ev.position
		else:
			var was_tap: bool = _mouse_dragging and not _mouse_moved and not _hold_fired
			_mouse_dragging = false
			_hold_active = false
			_hold_fired = false
			if was_tap:
				_emit_ground_tap(ev.position)


func _handle_mouse_motion(ev: InputEventMouseMotion) -> void:
	if _emulate_touch_from_mouse:
		return
	if not _mouse_dragging:
		return
	if not _mouse_moved and ev.position.distance_to(_mouse_start) >= drag_threshold_px:
		_mouse_moved = true
	if _mouse_moved:
		pan_by_screen_delta(ev.relative, false, true)


func _zoom_around_screen_point(new_size: float, screen_pos: Vector2, from_user: bool = false) -> void:
	cancel_timed_focus()
	var before_world: Vector3 = screen_to_ground_xz(screen_pos, 0.0)
	var eff_max: float = get_effective_max_ortho_size()
	var eff_min: float = minf(min_ortho_size * _portrait_scale, eff_max)
	var clamped: float = clampf(new_size, eff_min, eff_max)
	var ratio: float = clamped / maxf(_target_ortho_size, 0.001)
	_target_ortho_size = clamped
	# Keep world point under touch midpoint stationary when zooming!
	var offset_from_center: Vector3 = before_world - _target_rig_pos
	_target_rig_pos = _clamp_rig_position(before_world - offset_from_center * ratio, _target_ortho_size)
	if from_user:
		camera_interacted.emit("zoom")


func pan_by_screen_delta(screen_delta: Vector2, immediate: bool = false, from_user_input: bool = false) -> void:
	if proj == null:
		return
	cancel_timed_focus()
	var vp := _get_viewport_size()
	var world_a: Vector3 = screen_to_ground_xz(vp * 0.5, 0.0)
	var world_b: Vector3 = screen_to_ground_xz(vp * 0.5 + screen_delta, 0.0)
	var world_delta: Vector3 = (world_a - world_b) * pan_speed_multiplier
	_target_rig_pos = _clamp_rig_position(_target_rig_pos + world_delta, _target_ortho_size)
	if immediate:
		_rig_pos = _clamp_rig_position(_target_rig_pos, _current_ortho_size)
		_sync_camera_transform()
	if from_user_input and screen_delta.length_squared() > 9.0:
		camera_interacted.emit("pan")


func cancel_timed_focus() -> void:
	if _focus_duration > 0.0:
		_focus_duration = 0.0
		_target_rig_pos = _rig_pos


func focus_world_position(world_pos: Vector3, instant: bool = false, duration: float = 0.0) -> void:
	_focus_duration = 0.0 if instant else duration
	_focus_elapsed = 0.0
	_focus_from = _rig_pos
	_target_rig_pos = _clamp_rig_position(Vector3(world_pos.x, 0.0, world_pos.z), _target_ortho_size)
	if instant:
		_rig_pos = _clamp_rig_position(_target_rig_pos, _current_ortho_size)
		_sync_camera_transform()


func zoom_to_size(new_size: float, immediate: bool = false) -> void:
	cancel_timed_focus()
	var eff_max: float = get_effective_max_ortho_size()
	var eff_min: float = minf(min_ortho_size * _portrait_scale, eff_max)
	_target_ortho_size = clampf(new_size, eff_min, eff_max)
	_target_rig_pos = _clamp_rig_position(_target_rig_pos, _target_ortho_size)
	if immediate:
		_current_ortho_size = _target_ortho_size
		_rig_pos = _clamp_rig_position(_rig_pos, _current_ortho_size)
		_sync_camera_transform()


func focus_xz(target_xz: Vector3, immediate: bool = false) -> void:
	focus_world_position(Vector3(target_xz.x, 0.0, target_xz.z), immediate, 0.0)


func screen_to_ground_xz(screen_pos: Vector2, ground_y: float = 0.0) -> Vector3:
	if proj == null or camera == null:
		return Vector3.ZERO
	var vp := _get_viewport_size()
	var cam_zoom: float = maxf(camera.zoom.x, 0.0001)
	var world_2d: Vector2 = camera.position + (screen_pos - vp * 0.5) / cam_zoom
	return proj.pos_2d_to_world_xz(world_2d, ground_y)


func world_to_screen(world_pos: Vector3) -> Vector2:
	if proj == null or camera == null:
		return Vector2.ZERO
	var vp := _get_viewport_size()
	var p2d: Vector2 = proj.world_to_2d(world_pos)
	return (p2d - camera.position) * camera.zoom + vp * 0.5


func _emit_ground_tap(screen_pos: Vector2) -> void:
	var wp: Vector3 = screen_to_ground_xz(screen_pos, 0.0)
	ground_tapped.emit(wp, screen_pos)


func _world_to_uv(pos: Vector3) -> Vector2:
	var c := cos(deg_to_rad(45.0))
	var s := sin(deg_to_rad(45.0))
	return Vector2(pos.x * c - pos.z * s, pos.x * s + pos.z * c)


func _uv_to_world(uv: Vector2) -> Vector3:
	var c := cos(deg_to_rad(45.0))
	var s := sin(deg_to_rad(45.0))
	return Vector3(uv.x * c + uv.y * s, 0.0, -uv.x * s + uv.y * c)


func _clamp_rig_position(pos: Vector3, ortho_size: float) -> Vector3:
	var vp := _get_viewport_size()
	var aspect: float = maxf(vp.x, 1.0) / maxf(vp.y, 1.0)
	var sin_pitch: float = sin(deg_to_rad(35.264))
	var half_u: float = (ortho_size * 0.5) * aspect
	var half_v: float = (ortho_size * 0.5) / sin_pitch
	var uv: Vector2 = _world_to_uv(pos)

	var min_u: float = landscape_uv.position.x + half_u
	var max_u: float = landscape_uv.end.x - half_u
	var min_v: float = landscape_uv.position.y + half_v
	var max_v: float = landscape_uv.end.y - half_v

	if min_u > max_u:
		uv.x = landscape_uv.get_center().x
	else:
		uv.x = clampf(uv.x, min_u, max_u)

	if min_v > max_v:
		uv.y = landscape_uv.get_center().y
	else:
		uv.y = clampf(uv.y, min_v, max_v)

	var out: Vector3 = _uv_to_world(uv)
	out.x = clampf(out.x, world_bounds_xz.position.x, world_bounds_xz.end.x)
	out.z = clampf(out.z, world_bounds_xz.position.y, world_bounds_xz.end.y)
	out.y = 0.0
	return out


func get_ortho_size() -> float:
	return _current_ortho_size


func get_rig_world_pos() -> Vector3:
	return _rig_pos


static func _to_r2(arr: Variant) -> Rect2:
	if arr is Array and (arr as Array).size() >= 4:
		var a: Array = arr
		return Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))
	return Rect2()
