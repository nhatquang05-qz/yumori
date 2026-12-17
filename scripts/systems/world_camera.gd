class_name WorldCamera
extends Camera2D

## Android-first Isometric 2.5D camera controller.
## Supports 1-finger pan, 2-finger pinch-to-zoom, PC mouse pan/wheel zoom,
## smooth damping, strict world-bound clamping (never exposes empty space),
## tap vs. drag disambiguation, and UI input blocking.

signal world_tapped(world_position: Vector2, screen_position: Vector2)
signal camera_moved(new_position: Vector2, new_zoom: float)

@export_group("Bounds")
@export var world_bounds: Rect2 = Rect2(-1080.0, -1920.0, 2160.0, 3840.0)

@export_group("Zoom")
@export_range(0.2, 4.0, 0.05) var min_zoom: float = 0.5
@export_range(0.5, 4.0, 0.05) var max_zoom: float = 2.0
@export_range(0.2, 4.0, 0.05) var default_zoom: float = 1.0
@export_range(0.02, 0.5, 0.01) var zoom_step: float = 0.12
@export_range(0.1, 3.0, 0.05) var pinch_zoom_sensitivity: float = 1.0
@export_range(1.0, 30.0, 0.5) var zoom_smoothing: float = 12.0

@export_group("Pan")
@export_range(1.0, 30.0, 0.5) var pan_smoothing: float = 14.0
@export_range(2.0, 64.0, 1.0) var drag_threshold_px: float = 12.0
@export_range(0.1, 3.0, 0.05) var pan_speed_multiplier: float = 1.0

@export_group("Behavior")
@export var enable_input: bool = true

var ui_layer: CanvasLayer = null

var _target_position: Vector2 = Vector2.ZERO
var _target_zoom: float = 1.0

# Touch tracking (supports multi-touch pan & pinch).
var _active_touches: Dictionary = {}
var _blocked_touches: Dictionary = {}
var _primary_touch_index: int = -1
var _primary_touch_start_pos: Vector2 = Vector2.ZERO
var _is_dragging: bool = false
var _is_pinching: bool = false
var _has_moved_past_threshold: bool = false

# Mouse fallback tracking (used when emulate_touch_from_mouse is disabled).
var _emulate_touch_from_mouse: bool = false
var _mouse_dragging: bool = false
var _mouse_blocked_by_ui: bool = false
var _mouse_press_start_pos: Vector2 = Vector2.ZERO
var _mouse_moved_past_threshold: bool = false


func _ready() -> void:
	_emulate_touch_from_mouse = bool(
		ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false)
	)
	make_current()

	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)

	_target_zoom = _clamp_zoom(default_zoom)
	zoom = Vector2(_target_zoom, _target_zoom)
	_target_position = _clamp_camera_position(position, _target_zoom)
	position = _target_position


func _process(delta: float) -> void:
	var clamped_target_zoom: float = _clamp_zoom(_target_zoom)
	_target_zoom = clamped_target_zoom

	var zoom_alpha: float = 1.0 - exp(-zoom_smoothing * delta)
	var pan_alpha: float = 1.0 - exp(-pan_smoothing * delta)

	var next_zoom: float = lerpf(zoom.x, _target_zoom, zoom_alpha)
	if absf(next_zoom - _target_zoom) < 0.0005:
		next_zoom = _target_zoom
	next_zoom = _clamp_zoom(next_zoom)

	_target_position = _clamp_camera_position(_target_position, _target_zoom)
	var next_pos: Vector2 = position.lerp(_target_position, pan_alpha)
	if next_pos.distance_squared_to(_target_position) < 0.01:
		next_pos = _target_position
	next_pos = _clamp_camera_position(next_pos, next_zoom)

	var changed: bool = (not is_equal_approx(next_zoom, zoom.x)) or (not next_pos.is_equal_approx(position))
	zoom = Vector2(next_zoom, next_zoom)
	position = next_pos

	if changed:
		camera_moved.emit(position, zoom.x)


func _unhandled_input(event: InputEvent) -> void:
	if not enable_input:
		return

	if event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)
	elif event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)


func set_world_bounds(bounds: Rect2) -> void:
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		push_warning("WorldCamera: Ignoring invalid world_bounds with non-positive size.")
		return
	world_bounds = bounds
	_target_zoom = _clamp_zoom(_target_zoom)
	var clamped_current_zoom: float = _clamp_zoom(zoom.x)
	zoom = Vector2(clamped_current_zoom, clamped_current_zoom)
	_target_position = _clamp_camera_position(_target_position, _target_zoom)
	position = _clamp_camera_position(position, zoom.x)


func get_effective_min_zoom() -> float:
	var vp_size: Vector2 = _get_viewport_size()
	var min_x: float = vp_size.x / maxf(world_bounds.size.x, 1.0)
	var min_y: float = vp_size.y / maxf(world_bounds.size.y, 1.0)
	var bounds_min: float = maxf(min_x, min_y)
	return minf(maxf(min_zoom, bounds_min), maxf(max_zoom, bounds_min))


func get_visible_world_rect() -> Rect2:
	var vp_size: Vector2 = _get_viewport_size()
	var current_zoom: float = maxf(zoom.x, 0.001)
	var world_size: Vector2 = vp_size / current_zoom
	return Rect2(position - world_size * 0.5, world_size)


func pan_by_screen_delta(screen_delta: Vector2, immediate: bool = false) -> void:
	var world_delta: Vector2 = (screen_delta / maxf(_target_zoom, 0.001)) * pan_speed_multiplier
	_target_position = _clamp_camera_position(_target_position - world_delta, _target_zoom)
	if immediate:
		position = _clamp_camera_position(_target_position, zoom.x)
		camera_moved.emit(position, zoom.x)


func zoom_to(new_zoom: float, focal_screen_pos: Vector2 = Vector2(-1.0, -1.0), immediate: bool = false) -> void:
	var old_zoom: float = _target_zoom
	var clamped_zoom: float = _clamp_zoom(new_zoom)
	if is_equal_approx(clamped_zoom, old_zoom) and not immediate:
		return

	if focal_screen_pos.x >= 0.0 and focal_screen_pos.y >= 0.0:
		var vp_half: Vector2 = _get_viewport_size() * 0.5
		var screen_offset: Vector2 = focal_screen_pos - vp_half
		var world_before: Vector2 = _target_position + screen_offset / maxf(old_zoom, 0.001)
		_target_zoom = clamped_zoom
		_target_position = world_before - screen_offset / maxf(clamped_zoom, 0.001)
	else:
		_target_zoom = clamped_zoom

	_target_position = _clamp_camera_position(_target_position, _target_zoom)
	if immediate:
		zoom = Vector2(_target_zoom, _target_zoom)
		position = _clamp_camera_position(_target_position, _target_zoom)
		camera_moved.emit(position, zoom.x)


func focus_world_position(world_pos: Vector2, immediate: bool = false) -> void:
	_target_position = _clamp_camera_position(world_pos, _target_zoom)
	if immediate:
		position = _clamp_camera_position(_target_position, zoom.x)
		camera_moved.emit(position, zoom.x)


func is_screen_point_over_ui(screen_pos: Vector2) -> bool:
	var vp: Viewport = get_viewport()
	if vp != null:
		var hovered: Control = vp.gui_get_hovered_control()
		if hovered != null and hovered.is_visible_in_tree() and hovered.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			return true

	if ui_layer != null and ui_layer.visible:
		return _has_blocking_control_at(ui_layer, screen_pos)
	return false


func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	var idx: int = event.index
	if event.pressed:
		if is_screen_point_over_ui(event.position):
			_blocked_touches[idx] = true
			return

		_active_touches[idx] = event.position
		if _active_touches.size() == 1:
			_primary_touch_index = idx
			_primary_touch_start_pos = event.position
			_is_dragging = false
			_is_pinching = false
			_has_moved_past_threshold = false
		elif _active_touches.size() >= 2:
			_is_pinching = true
			_is_dragging = false
			_has_moved_past_threshold = true
	else:
		if _blocked_touches.has(idx):
			_blocked_touches.erase(idx)
			return

		var was_single_tap: bool = (
			idx == _primary_touch_index
			and _active_touches.size() == 1
			and not _is_pinching
			and not _has_moved_past_threshold
		)

		_active_touches.erase(idx)

		if was_single_tap and not is_screen_point_over_ui(event.position):
			var world_pos: Vector2 = WorldCoordinates.screen_to_world(event.position, get_viewport())
			world_tapped.emit(world_pos, event.position)

		if _active_touches.is_empty():
			_primary_touch_index = -1
			_is_dragging = false
			_is_pinching = false
			_has_moved_past_threshold = false
		elif _active_touches.size() == 1:
			_is_pinching = false
			_primary_touch_index = int(_active_touches.keys()[0])
			_primary_touch_start_pos = _active_touches[_primary_touch_index]


func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	var idx: int = event.index
	if _blocked_touches.has(idx) or not _active_touches.has(idx):
		return

	var prev_pos: Vector2 = _active_touches[idx]
	_active_touches[idx] = event.position

	if _active_touches.size() >= 2:
		_is_pinching = true
		_has_moved_past_threshold = true
		_apply_pinch_from_drag(idx, prev_pos, event.position)
	elif _active_touches.size() == 1 and idx == _primary_touch_index:
		if not _is_dragging:
			if event.position.distance_to(_primary_touch_start_pos) >= drag_threshold_px:
				_is_dragging = true
				_has_moved_past_threshold = true
		if _is_dragging:
			pan_by_screen_delta(event.relative)


func _apply_pinch_from_drag(moved_index: int, prev_moved_pos: Vector2, new_moved_pos: Vector2) -> void:
	var keys: Array = _active_touches.keys()
	if keys.size() < 2:
		return

	var other_index: int = int(keys[0]) if int(keys[0]) != moved_index else int(keys[1])
	var other_pos: Vector2 = _active_touches[other_index]

	var prev_dist: float = prev_moved_pos.distance_to(other_pos)
	var curr_dist: float = new_moved_pos.distance_to(other_pos)
	var prev_mid: Vector2 = (prev_moved_pos + other_pos) * 0.5
	var curr_mid: Vector2 = (new_moved_pos + other_pos) * 0.5

	var mid_delta: Vector2 = curr_mid - prev_mid
	if mid_delta.length_squared() > 0.0:
		pan_by_screen_delta(mid_delta)

	if prev_dist > 1.0 and curr_dist > 1.0:
		var ratio: float = curr_dist / prev_dist
		var scaled_zoom: float = _target_zoom * pow(ratio, pinch_zoom_sensitivity)
		zoom_to(scaled_zoom, curr_mid)


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
		if not is_screen_point_over_ui(event.position):
			zoom_to(_target_zoom * (1.0 + zoom_step), event.position)
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
		if not is_screen_point_over_ui(event.position):
			zoom_to(_target_zoom / (1.0 + zoom_step), event.position)
		return

	if _emulate_touch_from_mouse:
		return

	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if is_screen_point_over_ui(event.position):
				_mouse_blocked_by_ui = true
				_mouse_dragging = false
				return
			_mouse_blocked_by_ui = false
			_mouse_dragging = true
			_mouse_press_start_pos = event.position
			_mouse_moved_past_threshold = false
		else:
			if _mouse_blocked_by_ui:
				_mouse_blocked_by_ui = false
				return
			var was_tap: bool = _mouse_dragging and not _mouse_moved_past_threshold
			_mouse_dragging = false
			if was_tap and not is_screen_point_over_ui(event.position):
				var world_pos: Vector2 = WorldCoordinates.screen_to_world(event.position, get_viewport())
				world_tapped.emit(world_pos, event.position)


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if _emulate_touch_from_mouse or not _mouse_dragging or _mouse_blocked_by_ui:
		return
	if not _mouse_moved_past_threshold:
		if event.position.distance_to(_mouse_press_start_pos) >= drag_threshold_px:
			_mouse_moved_past_threshold = true
	if _mouse_moved_past_threshold:
		pan_by_screen_delta(event.relative)


func _on_viewport_size_changed() -> void:
	_target_zoom = _clamp_zoom(_target_zoom)
	var current_zoom: float = _clamp_zoom(zoom.x)
	zoom = Vector2(current_zoom, current_zoom)
	_target_position = _clamp_camera_position(_target_position, _target_zoom)
	position = _clamp_camera_position(position, current_zoom)


func _clamp_zoom(z: float) -> float:
	var eff_min: float = get_effective_min_zoom()
	var eff_max: float = maxf(max_zoom, eff_min)
	return clampf(z, eff_min, eff_max)


func _clamp_camera_position(pos: Vector2, zoom_scalar: float) -> Vector2:
	var vp_size: Vector2 = _get_viewport_size()
	var safe_zoom: float = maxf(zoom_scalar, 0.001)
	var half_view: Vector2 = (vp_size * 0.5) / safe_zoom

	var min_x: float = world_bounds.position.x + half_view.x
	var max_x: float = world_bounds.end.x - half_view.x
	var min_y: float = world_bounds.position.y + half_view.y
	var max_y: float = world_bounds.end.y - half_view.y

	var clamped_x: float = world_bounds.get_center().x if min_x > max_x else clampf(pos.x, min_x, max_x)
	var clamped_y: float = world_bounds.get_center().y if min_y > max_y else clampf(pos.y, min_y, max_y)
	return Vector2(clamped_x, clamped_y)


func _get_viewport_size() -> Vector2:
	var vp: Viewport = get_viewport()
	if vp != null:
		var rect_size: Vector2 = vp.get_visible_rect().size
		if rect_size.x > 0.0 and rect_size.y > 0.0:
			return rect_size
	return Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width", 720)),
		float(ProjectSettings.get_setting("display/window/size/viewport_height", 1280))
	)


func _has_blocking_control_at(node: Node, screen_pos: Vector2) -> bool:
	for child: Node in node.get_children():
		if child is Control:
			var ctrl: Control = child as Control
			if not ctrl.visible:
				continue
			if ctrl.mouse_filter != Control.MOUSE_FILTER_IGNORE and ctrl.get_global_rect().has_point(screen_pos):
				return true
			if _has_blocking_control_at(ctrl, screen_pos):
				return true
		elif child.get_child_count() > 0:
			if _has_blocking_control_at(child, screen_pos):
				return true
	return false
