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
@export var use_footprint_bounds: bool = true
@export var rendered_world_bounds_xz: Rect2 = Rect2(-64.0, -64.0, 128.0, 128.0)
@export var rendered_world_bounds_uv: Rect2 = Rect2()
@export_range(1.0, 25.0, 0.5) var pan_smoothing: float = 14.0
@export_range(2.0, 48.0, 1.0) var drag_threshold_px: float = 12.0
@export_range(0.2, 3.0, 0.05) var pan_speed_multiplier: float = 1.0

@export_group("Isometric Angle")
@export var isometric_pitch_deg: float = -35.264
@export var isometric_yaw_deg: float = 45.0
## A2 close-zoom centres, scenery footprint and projected landmarks (metres).
@export var playable_uv := Rect2()
@export var landscape_uv := Rect2()
var scenic_areas_uv: Array[Rect2] = []
const SCENIC_MARGIN := Vector2(1.5, 4.0)
var _portrait_scale := 1.0
@export var camera_distance: float = 35.0

var camera: Camera3D = null
var terrain_mask := 0

var _target_rig_pos: Vector3 = Vector3.ZERO
var _focus_from := Vector3.ZERO
var _focus_duration := 0.0
var _focus_elapsed := 0.0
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
	_portrait_scale = _viewport_scale()
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)
	var eff_max: float = get_effective_max_ortho_size()
	var eff_min: float = minf(min_ortho_size * _portrait_scale, eff_max)
	_target_ortho_size = clampf(default_ortho_size * _portrait_scale, eff_min, eff_max)
	camera.size = _target_ortho_size
	_target_rig_pos = _clamp_rig_position_for_size(position, _target_ortho_size)
	position = _clamp_rig_position_for_size(_target_rig_pos, camera.size)


func _viewport_scale(size := Vector2.ZERO) -> float:
	if not playable_uv.has_area() or camera == null or camera.keep_aspect != Camera3D.KEEP_HEIGHT:
		return 1.0
	var vp := size if size.x > 0 else _get_viewport_size()
	return maxf(1.0, (9.0 / 16.0) * vp.y / maxf(vp.x, 1.0))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		_on_viewport_size_changed()


func _on_viewport_size_changed() -> void:
	var scale_now := _viewport_scale()
	var factor := scale_now / _portrait_scale
	_portrait_scale = scale_now
	camera.size *= factor
	_target_ortho_size *= factor
	recalculate_bounds(true)


func recalculate_bounds(clamp_immediately: bool = true) -> void:
	if camera == null:
		return
	var eff_max: float = get_effective_max_ortho_size()
	var eff_min: float = minf(min_ortho_size * _portrait_scale, eff_max)
	_target_ortho_size = clampf(_target_ortho_size, eff_min, eff_max)
	if clamp_immediately:
		camera.size = clampf(camera.size, eff_min, eff_max)
	_target_rig_pos = _clamp_rig_position_for_size(_target_rig_pos, _target_ortho_size)
	if clamp_immediately:
		position = _clamp_rig_position_for_size(position, camera.size)


func _process(delta: float) -> void:
	if camera == null:
		return
	var dt: float = minf(delta, 0.05)
	var pan_alpha: float = 1.0 - exp(-pan_smoothing * dt)
	var zoom_alpha: float = 1.0 - exp(-zoom_smoothing * dt)

	var eff_max: float = get_effective_max_ortho_size()
	var eff_min: float = minf(min_ortho_size * _portrait_scale, eff_max)
	_target_ortho_size = clampf(_target_ortho_size, eff_min, eff_max)
	camera.size = clampf(lerpf(camera.size, _target_ortho_size, zoom_alpha), eff_min, eff_max)

	_target_rig_pos = _clamp_rig_position_for_size(_target_rig_pos, _target_ortho_size)
	if _focus_duration > 0.0:
		_focus_elapsed += delta
		position = _focus_from.lerp(_target_rig_pos, smoothstep(0.0, _focus_duration, _focus_elapsed))
		if _focus_elapsed >= _focus_duration:
			_focus_duration = 0.0
	else:
		position = position.lerp(_target_rig_pos, pan_alpha)
	position = _clamp_rig_position_for_size(position, camera.size)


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


func pan_by_screen_delta(screen_delta: Vector2, immediate: bool = false, from_user_input: bool = false) -> void:
	if camera == null:
		return
	cancel_timed_focus()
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

	_target_rig_pos = _clamp_rig_position_for_size(_target_rig_pos + world_delta, _target_ortho_size)
	if immediate:
		position = _clamp_rig_position_for_size(_target_rig_pos, camera.size)
	if from_user_input and screen_delta.length_squared() > 9.0:
		camera_interacted.emit("pan")


func cancel_timed_focus() -> void:
	if _focus_duration > 0.0:
		_focus_duration = 0.0
		_target_rig_pos = position


func focus_world_position(world_pos: Vector3, instant: bool = false, duration: float = 0.0) -> void:
	_focus_duration = 0.0 if instant else duration
	_focus_elapsed = 0.0
	_focus_from = position
	if terrain_mask != 0 and camera != null:
		var view := -camera.global_basis.z
		world_pos -= view * (world_pos.y / view.y)
	_target_rig_pos = _clamp_rig_position_for_size(Vector3(world_pos.x, 0.0, world_pos.z), _target_ortho_size)
	if instant:
		var curr_size: float = camera.size if camera != null else _target_ortho_size
		position = _clamp_rig_position_for_size(_target_rig_pos, curr_size)


func zoom_to_size(new_size: float, immediate: bool = false) -> void:
	cancel_timed_focus()
	var eff_max: float = get_effective_max_ortho_size()
	var eff_min: float = minf(min_ortho_size * _portrait_scale, eff_max)
	_target_ortho_size = clampf(new_size, eff_min, eff_max)
	_target_rig_pos = _clamp_rig_position_for_size(_target_rig_pos, _target_ortho_size)
	if immediate and camera != null:
		camera.size = _target_ortho_size
		position = _clamp_rig_position_for_size(position, camera.size)


func focus_xz(target_xz: Vector3, immediate: bool = false) -> void:
	_target_rig_pos = _clamp_rig_position_for_size(Vector3(target_xz.x, 0.0, target_xz.z), _target_ortho_size)
	if immediate:
		var curr_size: float = camera.size if camera != null else _target_ortho_size
		position = _clamp_rig_position_for_size(_target_rig_pos, curr_size)


# A world may provide a dedicated interaction surface. Explicit plane heights
# still serve viewport bounds, panning and screen-space focus offsets.
func screen_to_ground_xz(screen_pos: Vector2, ground_y: float = NAN) -> Vector3:
	if is_nan(ground_y):
		if terrain_mask != 0:
			return raycast_ground(screen_pos).position
		ground_y = 0.0
	if camera == null:
		return Vector3.ZERO
	var ray_origin: Vector3 = camera.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = camera.project_ray_normal(screen_pos)
	if absf(ray_dir.y) < 0.0001:
		return Vector3(position.x, ground_y, position.z)
	var t: float = (ground_y - ray_origin.y) / ray_dir.y
	return ray_origin + ray_dir * t


func raycast_ground(screen_pos: Vector2) -> Dictionary:
	if camera == null or not is_inside_tree():
		return {"hit": false, "position": Vector3.ZERO}
	var origin: Vector3 = camera.project_ray_origin(screen_pos)
	var dir: Vector3 = camera.project_ray_normal(screen_pos)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 240.0)
		if terrain_mask != 0:
			q.collision_mask = terrain_mask
		var res: Dictionary = space.intersect_ray(q)
		if not res.is_empty():
			return {"hit": true, "position": res.get("position", Vector3.ZERO), "collider": res.get("collider", null)}
	return {"hit": true, "position": screen_to_ground_xz(screen_pos, 0.0), "collider": null}


func get_visible_ground_corners(ground_y: float = 0.0) -> PackedVector3Array:
	var vp: Vector2 = _get_viewport_size()
	return PackedVector3Array([
		screen_to_ground_xz(Vector2(0.0, 0.0), ground_y),
		screen_to_ground_xz(Vector2(vp.x, 0.0), ground_y),
		screen_to_ground_xz(Vector2(vp.x, vp.y), ground_y),
		screen_to_ground_xz(Vector2(0.0, vp.y), ground_y),
	])


func get_visible_ground_bounds_xz(ground_y: float = 0.0) -> Rect2:
	var corners: PackedVector3Array = get_visible_ground_corners(ground_y)
	if corners.is_empty():
		return Rect2(position.x, position.z, 0.0, 0.0)
	var min_x: float = corners[0].x
	var max_x: float = corners[0].x
	var min_z: float = corners[0].z
	var max_z: float = corners[0].z
	for c: Vector3 in corners:
		min_x = minf(min_x, c.x)
		max_x = maxf(max_x, c.x)
		min_z = minf(min_z, c.z)
		max_z = maxf(max_z, c.z)
	return Rect2(Vector2(min_x, min_z), Vector2(max_x - min_x, max_z - min_z))


func are_visible_corners_within_rendered_bounds(tolerance: float = 0.05) -> bool:
	if rendered_world_bounds_xz.size.x <= 0.0 or rendered_world_bounds_xz.size.y <= 0.0:
		return true
	var corners: PackedVector3Array = get_visible_ground_corners(0.0)
	for c: Vector3 in corners:
		if c.x < rendered_world_bounds_xz.position.x - tolerance or c.x > rendered_world_bounds_xz.end.x + tolerance:
			return false
		if c.z < rendered_world_bounds_xz.position.y - tolerance or c.z > rendered_world_bounds_xz.end.y + tolerance:
			return false
	return true


func get_ground_half_extents_for_size(ortho_size: float, vp_size: Vector2 = Vector2.ZERO) -> Vector2:
	var vp: Vector2 = vp_size if (vp_size.x > 0.0 and vp_size.y > 0.0) else _get_viewport_size()
	var aspect: float = maxf(vp.x, 1.0) / maxf(vp.y, 1.0)
	var keep_width: bool = camera != null and camera.keep_aspect == Camera3D.KEEP_WIDTH
	var half_h_cam: float = (ortho_size * 0.5) / aspect if keep_width else (ortho_size * 0.5)
	var half_w_cam: float = (ortho_size * 0.5) if keep_width else (ortho_size * 0.5) * aspect

	var pitch_rad: float = deg_to_rad(clampf(absf(isometric_pitch_deg), 5.0, 89.0))
	var sin_pitch: float = maxf(sin(pitch_rad), 0.1)
	var cam_right: Vector3
	var cam_fwd: Vector3
	if camera != null:
		cam_right = camera.transform.basis.x
		cam_right.y = 0.0
		cam_right = cam_right.normalized() if cam_right.length_squared() > 0.0001 else Vector3(1.0, 0.0, 0.0)
		cam_fwd = -camera.transform.basis.z
		cam_fwd.y = 0.0
		cam_fwd = cam_fwd.normalized() if cam_fwd.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
	else:
		var yaw_rad: float = deg_to_rad(isometric_yaw_deg)
		cam_right = Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))
		cam_fwd = Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad))

	var half_ground_fwd: float = half_h_cam / sin_pitch
	var half_x: float = half_w_cam * absf(cam_right.x) + half_ground_fwd * absf(cam_fwd.x)
	var half_z: float = half_w_cam * absf(cam_right.z) + half_ground_fwd * absf(cam_fwd.z)
	return Vector2(half_x, half_z)


func get_effective_max_ortho_size(vp_size: Vector2 = Vector2.ZERO) -> float:
	if not use_footprint_bounds:
		return max_ortho_size
	var limit: float = max_ortho_size * _viewport_scale(vp_size)
	if rendered_world_bounds_xz.size.x > 0.0 and rendered_world_bounds_xz.size.y > 0.0:
		var unit_ext: Vector2 = get_ground_half_extents_for_size(1.0, vp_size)
		var max_by_x: float = (rendered_world_bounds_xz.size.x * 0.5) / maxf(unit_ext.x, 0.0001)
		var max_by_z: float = (rendered_world_bounds_xz.size.y * 0.5) / maxf(unit_ext.y, 0.0001)
		limit = minf(limit, maxf(minf(max_by_x, max_by_z) - 0.05, 1.0))
	if rendered_world_bounds_uv.size.x > 0.0 and rendered_world_bounds_uv.size.y > 0.0:
		var unit_uv: Vector2 = get_uv_half_extents_for_size(1.0, vp_size)
		var bounds := landscape_uv if landscape_uv.has_area() else rendered_world_bounds_uv
		var max_by_u: float = (bounds.size.x * 0.5) / maxf(unit_uv.x, 0.0001)
		var max_by_v: float = (bounds.size.y * 0.5) / maxf(unit_uv.y, 0.0001)
		limit = minf(limit, maxf(minf(max_by_u, max_by_v) - 0.05, 1.0))
	return limit


func get_uv_half_extents_for_size(ortho_size: float, vp_size: Vector2 = Vector2.ZERO) -> Vector2:
	var vp: Vector2 = vp_size if (vp_size.x > 0.0 and vp_size.y > 0.0) else _get_viewport_size()
	var aspect: float = maxf(vp.x, 1.0) / maxf(vp.y, 1.0)
	var keep_width: bool = camera != null and camera.keep_aspect == Camera3D.KEEP_WIDTH
	var half_h_cam: float = (ortho_size * 0.5) / aspect if keep_width else (ortho_size * 0.5)
	var half_w_cam: float = (ortho_size * 0.5) if keep_width else (ortho_size * 0.5) * aspect
	var pitch_rad: float = deg_to_rad(clampf(absf(isometric_pitch_deg), 5.0, 89.0))
	var sin_pitch: float = maxf(sin(pitch_rad), 0.1)
	return Vector2(half_w_cam, half_h_cam / sin_pitch)


func _world_to_camera_uv(pos: Vector3) -> Vector2:
	var yaw_rad: float = deg_to_rad(isometric_yaw_deg)
	var right_xz := Vector2(cos(yaw_rad), -sin(yaw_rad))
	var down_xz := Vector2(sin(yaw_rad), cos(yaw_rad))
	var p2 := Vector2(pos.x, pos.z)
	return Vector2(p2.dot(right_xz), p2.dot(down_xz))


func _camera_uv_to_world(uv: Vector2) -> Vector3:
	var yaw_rad: float = deg_to_rad(isometric_yaw_deg)
	var right_xz := Vector2(cos(yaw_rad), -sin(yaw_rad))
	var down_xz := Vector2(sin(yaw_rad), cos(yaw_rad))
	var p2: Vector2 = right_xz * uv.x + down_xz * uv.y
	return Vector3(p2.x, 0.0, p2.y)


func are_visible_corners_within_uv_bounds(tolerance: float = 0.05) -> bool:
	if rendered_world_bounds_uv.size.x <= 0.0 or rendered_world_bounds_uv.size.y <= 0.0:
		return true
	var corners: PackedVector3Array = get_visible_ground_corners(0.0)
	for c: Vector3 in corners:
		var uv: Vector2 = _world_to_camera_uv(c)
		if uv.x < rendered_world_bounds_uv.position.x - tolerance or uv.x > rendered_world_bounds_uv.end.x + tolerance:
			return false
		if uv.y < rendered_world_bounds_uv.position.y - tolerance or uv.y > rendered_world_bounds_uv.end.y + tolerance:
			return false
	return true


func get_valid_center_rect_for_size(ortho_size: float, vp_size: Vector2 = Vector2.ZERO) -> Rect2:
	var min_x: float = world_bounds_xz.position.x
	var max_x: float = world_bounds_xz.end.x
	var min_z: float = world_bounds_xz.position.y
	var max_z: float = world_bounds_xz.end.y

	if use_footprint_bounds and rendered_world_bounds_xz.size.x > 0.0 and rendered_world_bounds_xz.size.y > 0.0:
		var half_ext: Vector2 = get_ground_half_extents_for_size(ortho_size, vp_size)
		var fp_min_x: float = rendered_world_bounds_xz.position.x + half_ext.x
		var fp_max_x: float = rendered_world_bounds_xz.end.x - half_ext.x
		var fp_min_z: float = rendered_world_bounds_xz.position.y + half_ext.y
		var fp_max_z: float = rendered_world_bounds_xz.end.y - half_ext.y
		if fp_min_x > fp_max_x:
			var cx: float = rendered_world_bounds_xz.get_center().x
			fp_min_x = cx
			fp_max_x = cx
		if fp_min_z > fp_max_z:
			var cz: float = rendered_world_bounds_xz.get_center().y
			fp_min_z = cz
			fp_max_z = cz

		if world_bounds_xz.size.x > 0.0 and world_bounds_xz.size.y > 0.0:
			var inter_min_x: float = maxf(min_x, fp_min_x)
			var inter_max_x: float = minf(max_x, fp_max_x)
			var inter_min_z: float = maxf(min_z, fp_min_z)
			var inter_max_z: float = minf(max_z, fp_max_z)
			min_x = inter_min_x if inter_min_x <= inter_max_x else clampf(world_bounds_xz.get_center().x, fp_min_x, fp_max_x)
			max_x = inter_max_x if inter_min_x <= inter_max_x else min_x
			min_z = inter_min_z if inter_min_z <= inter_max_z else clampf(world_bounds_xz.get_center().y, fp_min_z, fp_max_z)
			max_z = inter_max_z if inter_min_z <= inter_max_z else min_z
		else:
			min_x = fp_min_x
			max_x = fp_max_x
			min_z = fp_min_z
			max_z = fp_max_z

	return Rect2(Vector2(min_x, min_z), Vector2(maxf(max_x - min_x, 0.0), maxf(max_z - min_z, 0.0)))


func _ensure_camera() -> void:
	camera = get_node_or_null("Camera3D") as Camera3D
	if camera == null:
		camera = Camera3D.new()
		camera.name = "Camera3D"
		add_child(camera)

	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = default_ortho_size
	camera.near = 0.1
	camera.far = 220.0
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
			cancel_timed_focus()
			_is_pinching = true
			_is_dragging = false
			_moved_past_threshold = true
	else:
		var was_tap: bool = (
			idx == _primary_touch_index
			and _active_touches.size() == 1
			and not _is_pinching
			and not _moved_past_threshold
			and not event.canceled
			and event.position.distance_to(_primary_touch_start) < drag_threshold_px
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
			if absf(curr_dist - prev_dist) >= 2.0:
				camera_interacted.emit("zoom")
	elif idx == _primary_touch_index:
		if not _is_dragging and event.position.distance_to(_primary_touch_start) >= drag_threshold_px:
			_is_dragging = true
			_moved_past_threshold = true
		if _is_dragging:
			pan_by_screen_delta(event.relative, false, true)


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
		zoom_to_size(_target_ortho_size / (1.0 + zoom_step))
		camera_interacted.emit("zoom")
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
		zoom_to_size(_target_ortho_size * (1.0 + zoom_step))
		camera_interacted.emit("zoom")
		return

	if _emulate_touch_from_mouse:
		return

	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_mouse_dragging = true
			_mouse_start = event.position
			_mouse_moved = false
		else:
			var was_tap: bool = _mouse_dragging and not _mouse_moved \
				and not event.canceled and event.position.distance_to(_mouse_start) < drag_threshold_px
			_mouse_dragging = false
			if was_tap:
				ground_tapped.emit(screen_to_ground_xz(event.position), event.position)


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if _emulate_touch_from_mouse or not _mouse_dragging:
		return
	if not _mouse_moved and event.position.distance_to(_mouse_start) >= drag_threshold_px:
		_mouse_moved = true
	if _mouse_moved:
		pan_by_screen_delta(event.relative, false, true)


func height_to_uv() -> float:
	return 1.0 / tan(deg_to_rad(absf(isometric_pitch_deg)))


# Union of the reachable footprints. Also used before allocating scenery,
# so changing aspect ratio or zoom never needs a rebuild of the valley.
func landscape_bounds_uv() -> Rect2:
	var bounds := landscape_uv
	for area in scenic_areas_uv:
		bounds = bounds.expand(area.position - SCENIC_MARGIN).expand(area.end + Vector2(SCENIC_MARGIN.x, 0.0))
	return bounds.intersection(rendered_world_bounds_uv)


func _clamp_landscape(uv: Vector2, half_uv: Vector2) -> Vector2:
	# Constrain both centre and footprint. Allow extra travel only while
	# the corresponding spring or waterfall can still be in the frame.
	var lo := playable_uv.position.max(landscape_uv.position + half_uv)
	var hi := playable_uv.end.min(landscape_uv.end - half_uv)
	# Round off the empty corners past the last service lanes.
	var edge := absf(uv.y - playable_uv.get_center().y) / (playable_uv.size.y * 0.5)
	var inset := 3.1 * smoothstep(0.68, 1.0, edge)
	lo.x = maxf(lo.x, playable_uv.position.x + inset)
	hi.x = minf(hi.x, playable_uv.end.x - inset)
	# The last paths stop earlier at the west outlet and the east shrine.
	hi.y = minf(hi.y, playable_uv.end.y - 6.0 * smoothstep(6.0, 15.0, -uv.x))
	lo.y = maxf(lo.y, playable_uv.position.y + 3.0 * smoothstep(10.0, 16.0, uv.x))
	for area in scenic_areas_uv:
		var offset := (uv.clamp(area.position, area.end) - uv).abs()
		if area.position.y < playable_uv.position.y:
			var weight := 1.0 - smoothstep(half_uv.x * 0.55, half_uv.x, offset.x)
			lo.y = lerpf(lo.y, minf(lo.y, area.position.y - SCENIC_MARGIN.y + half_uv.y), weight)
		else:
			var weight := 1.0 - smoothstep(half_uv.y * 0.42, half_uv.y * 0.94, offset.y)
			lo.x = lerpf(lo.x, minf(lo.x, area.position.x - SCENIC_MARGIN.x + half_uv.x), weight)
			hi.x = lerpf(hi.x, maxf(hi.x, area.end.x + SCENIC_MARGIN.x - half_uv.x), weight)
	return uv.clamp(lo, hi)


func _clamp_rig_position(pos: Vector3) -> Vector3:
	var curr_size: float = camera.size if camera != null else _target_ortho_size
	return _clamp_rig_position_for_size(pos, curr_size)


func _clamp_rig_position_for_size(pos: Vector3, ortho_size: float) -> Vector3:
	var out: Vector3 = pos
	if use_footprint_bounds and rendered_world_bounds_uv.size.x > 0.0 and rendered_world_bounds_uv.size.y > 0.0:
		var half_uv: Vector2 = get_uv_half_extents_for_size(ortho_size)
		var u_min: float = rendered_world_bounds_uv.position.x + half_uv.x
		var u_max: float = rendered_world_bounds_uv.end.x - half_uv.x
		var v_min: float = rendered_world_bounds_uv.position.y + half_uv.y
		var v_max: float = rendered_world_bounds_uv.end.y - half_uv.y
		var uv: Vector2 = _world_to_camera_uv(out)
		if playable_uv.has_area():
			uv = _clamp_landscape(uv, half_uv) if landscape_uv.has_area() else uv.clamp(playable_uv.position, playable_uv.end)
		uv.x = rendered_world_bounds_uv.get_center().x if u_min > u_max else clampf(uv.x, u_min, u_max)
		uv.y = rendered_world_bounds_uv.get_center().y if v_min > v_max else clampf(uv.y, v_min, v_max)
		out = _camera_uv_to_world(uv)
	var valid: Rect2 = get_valid_center_rect_for_size(ortho_size)
	return Vector3(
		clampf(out.x, valid.position.x, valid.end.x),
		0.0,
		clampf(out.z, valid.position.y, valid.end.y)
	)


func _get_viewport_size() -> Vector2:
	var vp: Viewport = get_viewport()
	if vp != null:
		var s: Vector2 = vp.get_visible_rect().size
		if s.x > 0.0 and s.y > 0.0:
			return s
	return Vector2(720.0, 1280.0)
