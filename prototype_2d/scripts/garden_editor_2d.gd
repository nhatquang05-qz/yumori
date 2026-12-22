extends Control

## Yumori D5.7.8 — 2D Cozy Placement & Edit Controller (sibling of ConceptHUD canvas).
## - Renders ground isometric footprint ring ONLY during placement/edit mode (pastel green / soft red).
## - 1-finger drag moves preview with upward finger offset (-52px) so finger never hides the item.
## - 1-finger drag outside preview pans camera; 2-finger pinch zooms camera.
## - Cozy cream/wood bottom action bar respecting OPPO 1080x2400 safe area (blocks tap-through).
## - Android Back cancels safely via ConceptHUD.consume_back() with zero item/currency loss.

const DecorManager2D := preload("res://prototype_2d/scripts/decor_manager_2d.gd")
const Camera2DRig := preload("res://prototype_2d/scripts/camera_2d_rig.gd")
const ResortPaths := preload("res://prototype_2d/scripts/resort_paths.gd")

const FINGER_OFFSET_PX := Vector2(0.0, -52.0)

var hud: CanvasLayer = null
var dm: DecorManager2D = null
var rig: Camera2DRig = null
var stock_id: String = ""
var selected: String = ""
var item: String = ""
var options: Array = []
var cursor: int = -1
var _revision: int = -1

var bar: PanelContainer = null
var status: Label = null
var accept: Button = null
var move_btn: Button = null
var _last_cam_state: Array = []
var _grab: int = -1
var _drag_offset: Vector2 = Vector2.ZERO
var _closing: bool = false
var _committing: bool = false


func open(owner_hud: CanvasLayer, manager: DecorManager2D, id: String, iid: String, stock: String = "", moving: bool = false) -> void:
	stock_id = stock
	mouse_filter = MOUSE_FILTER_IGNORE
	hud = owner_hud
	dm = manager
	rig = dm.host.camera_rig
	item = id
	_reset_input()
	rig.ground_tapped.connect(_tap)
	dm.decor_changed.connect(_changed)
	if iid.is_empty():
		_begin()
	else:
		_select(iid)
		if moving:
			_begin()


func _reset_input() -> void:
	_grab = -1
	if rig == null:
		return
	rig._active_touches.clear()
	rig._primary_touch_index = -1
	rig._mouse_dragging = false
	rig._is_dragging = false
	rig._is_pinching = false
	rig._moved_past_threshold = false
	rig._hold_active = false
	rig._hold_fired = false


func close() -> void:
	if _closing:
		return
	_closing = true
	_reset_input()
	if rig != null and rig.ground_tapped.is_connected(_tap):
		rig.ground_tapped.disconnect(_tap)
	if dm != null and dm.decor_changed.is_connected(_changed):
		dm.decor_changed.disconnect(_changed)
	if dm != null:
		dm.cancel_preview()
	hide()
	set_process_input(false)
	set_process(false)
	queue_free()


func _select(iid: String) -> void:
	selected = iid
	if dm.records.has(iid):
		item = str(dm.records[iid]["id"])
		dm.message = ""
		var sp: Vector3 = dm.sites[iid]["snapped_pos"] as Vector3
		rig.focus_world_position(sp, false, 0.35)
	_build()


func _begin() -> void:
	if not dm.start_placement_preview(item, selected, stock_id if selected.is_empty() else ""):
		if selected.is_empty():
			hud.call("_close_garden")
		else:
			_refresh()
		return
	_update_options()
	if selected.is_empty():
		_next()
	else:
		dm.update_preview_world_pos(dm.sites[selected]["snapped_pos"] as Vector3)
	_build()


func _update_options() -> void:
	_revision = dm.placement_revision
	options = dm.suggestions()
	cursor = -1


func _next() -> void:
	if options.is_empty():
		dm.message = "Hết móc treo" if item == "chime" else "Chạm bãi cỏ để chọn vị trí"
		if rig != null:
			var center_wp := rig.screen_to_ground_xz(get_viewport().get_visible_rect().size * 0.45, 0.0)
			dm.update_preview_world_pos(center_wp)
	else:
		cursor = (cursor + 1) % options.size()
		var p: Vector3 = options[cursor]["snapped_pos"] as Vector3
		dm.update_preview_world_pos(p)
		rig.focus_world_position(p, false, 0.3)
	if status != null:
		_refresh()


func _flip() -> void:
	if dm.is_preview_active():
		dm.flip = not dm.flip
		if dm._last_validation.has("snapped_pos"):
			dm.update_preview_world_pos(dm._last_validation["snapped_pos"] as Vector3)
	elif not selected.is_empty() and dm.records.has(selected):
		var cur_flip := bool(dm.records[selected].get("flip", false))
		var pos: Vector3 = dm.sites[selected]["snapped_pos"] as Vector3
		dm.move_decor(selected, pos, str(dm.records[selected].get("hook_id", "")), not cur_flip)
	_refresh()


func _commit() -> void:
	if _closing or _committing:
		return
	_committing = true
	var ok := false
	if dm.is_preview_active():
		if bool(dm._last_validation.get("valid", false)):
			ok = not dm.confirm_preview_at(dm._last_validation["snapped_pos"] as Vector3).is_empty()
	else:
		ok = dm.recall_decor(selected)
	if ok:
		hud.call("_close_garden")
	else:
		_committing = false
		_refresh()


func _button(row: HBoxContainer, title: String, style: String, fn: Callable) -> Button:
	var b: Button = hud.call("_make_styled_button", title, style, fn, true, 19, Vector2(0, 56)) as Button
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(b)
	return b


func _build() -> void:
	if bar != null and is_instance_valid(bar):
		bar.hide()
		bar.queue_free()
	bar = hud.call("_make_panel_container", "paper", 20, 16, 14) as PanelContainer
	bar.mouse_filter = MOUSE_FILTER_STOP
	add_child(bar)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 8)
	bar.get_node("Margin").add_child(stack)

	var spec: Dictionary = dm.layout.specs.get(item, {}) as Dictionary
	var title: String = str(spec.get("display_name", item))
	if dm.is_preview_active():
		title += "   ·   " + ("Chạm móc treo" if bool(spec.get("attach_hook", false)) else "Kéo món hoặc chạm bãi cỏ")
	else:
		title += "   ·   Chỉnh sửa vật phẩm"
	stack.add_child(hud.call("_make_flow_label", title, 19, HORIZONTAL_ALIGNMENT_CENTER) as Node)
	status = hud.call("_make_flow_label", "", 19, HORIZONTAL_ALIGNMENT_CENTER) as Label
	stack.add_child(status)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	stack.add_child(row)
	_button(row, "Hủy", "muted", Callable(hud, "_close_garden"))
	if dm.is_preview_active():
		if options.size() > 1 or bool(spec.get("attach_hook", false)):
			_button(row, "Móc khác" if bool(spec.get("attach_hook", false)) else "Gợi ý", "gold", _next)
		if bool(spec.get("flip", false)):
			_button(row, "Lật", "gold", _flip)
		accept = _button(row, "Đặt" if selected.is_empty() else "Xác nhận", "green", _commit)
	else:
		move_btn = _button(row, "Di chuyển", "green", _begin)
		if bool(spec.get("flip", false)):
			_button(row, "Lật", "gold", _flip)
		accept = _button(row, "Thu hồi", "gold", _commit)
	_position_bar()
	_refresh()


func _position_bar() -> void:
	if bar == null or hud == null or hud.get("canvas") == null:
		return
	var canvas: Control = hud.get("canvas") as Control
	bar.scale = canvas.scale
	bar.size = Vector2(canvas.size.x - 32.0, bar.get_combined_minimum_size().y)
	# Keep safely above Android bottom gesture/navigation bar on OPPO 1080x2400
	bar.position = canvas.position + Vector2(16.0, canvas.size.y - bar.size.y - 26.0) * canvas.scale


func _changed() -> void:
	if _closing or _committing:
		return
	if not selected.is_empty() and not dm.records.has(selected):
		hud.call_deferred("_close_garden")
		return
	if dm.is_preview_active() and dm.placement_revision != _revision:
		_update_options()
	_refresh()


func _refresh() -> void:
	if status == null or accept == null:
		return
	var valid := false
	var msg: String = dm.message
	if dm.is_preview_active():
		var result: Dictionary = dm._last_validation
		valid = bool(result.get("valid", false))
		if msg.is_empty() and valid:
			var bname := str((result.get("bed", {}) as Dictionary).get("name", "Khu vườn"))
			msg = "✓   %s   ·   Hợp lệ" % bname
	else:
		valid = dm.edit_allowed(selected)
		if move_btn != null:
			move_btn.disabled = not valid
		if valid and msg.is_empty() and dm.sites.has(selected):
			msg = str((dm.sites[selected].get("bed", {}) as Dictionary).get("name", "Khu vườn"))
	accept.disabled = not valid
	status.text = msg
	status.add_theme_color_override("font_color", Color("34612b" if valid and dm.message.is_empty() else "a73827"))
	queue_redraw()


func _process(_dt: float) -> void:
	if _closing or bar == null or rig == null or rig.camera == null:
		return
	var canvas: Control = hud.get("canvas") as Control
	var st := [rig.camera.position, rig.camera.zoom, canvas.size, canvas.scale, canvas.position, bar.size]
	if st != _last_cam_state:
		_last_cam_state = st
		_position_bar()
		queue_redraw()


func _project(p: Vector3) -> Vector2:
	return rig.world_to_screen(p)


func _draw() -> void:
	if dm == null or _closing or rig == null:
		return
	var preview := dm.is_preview_active()
	var spec: Dictionary = dm.layout.specs.get(item, {}) as Dictionary
	if preview and bool(spec.get("attach_hook", false)):
		for opt: Dictionary in options:
			draw_arc(_project(opt["snapped_pos"] as Vector3), 19.0, 0.0, TAU, 32, Color("fff1b2"), 4.0, true)
	var result: Dictionary = dm._last_validation if preview else (dm.sites.get(selected, {}) as Dictionary)
	if not result.has("snapped_pos"):
		return
	var valid := bool(result.get("valid", false))
	var fill_col := Color(0.56, 0.92, 0.60, 0.28) if valid else Color(0.96, 0.48, 0.42, 0.28)
	var ring_col := Color("9ef098") if valid else Color("ff7868")
	var snapped: Vector3 = result["snapped_pos"] as Vector3
	var feet: Vector2 = spec.get("feet", Vector2(1.2, 0.8)) as Vector2
	var pts := PackedVector2Array()
	for i in range(33):
		var a := float(i) * TAU / 32.0
		var off_uv := Vector2(cos(a) * feet.x * 0.55, sin(a) * feet.y * 0.55)
		pts.append(_project(snapped + ResortPaths.world(off_uv)))
	draw_colored_polygon(pts, fill_col)
	draw_polyline(pts, Color("654326"), 5.0, true)
	draw_polyline(pts, ring_col, 3.0, true)


func _tap(_pos: Vector3, screen: Vector2) -> void:
	if dm.is_preview_active():
		if _grab == -1:
			dm.screen_preview(screen)
			_refresh()
		return
	var hit_iid := dm.pick_placed_at_screen(screen)
	if not hit_iid.is_empty():
		_select(hit_iid)


func _input(event: InputEvent) -> void:
	if _closing or bar == null or rig == null:
		return
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse):
		return
	var screen: Vector2 = event.position
	var on_bar := bar.get_global_rect().has_point(screen)
	if event is InputEventMouse:
		if on_bar and not rig._active_touches.has(-2):
			return
		if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			rig._handle_mouse_button(event as InputEventMouseButton)
		elif not rig._emulate_touch_from_mouse:
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
				_touch(-2, screen, event.pressed, false, false)
			elif event is InputEventMouseMotion and rig._active_touches.has(-2):
				_drag(-2, screen, event.relative, false)
	elif on_bar and not rig._active_touches.has(event.index):
		return
	elif event is InputEventScreenTouch:
		_touch(event.index, screen, event.pressed, event.canceled or on_bar, true)
	elif event is InputEventScreenDrag:
		_drag(event.index, screen, event.relative, true)
	get_viewport().set_input_as_handled()


func _touch(idx: int, screen: Vector2, pressed: bool, canceled: bool, is_touch: bool) -> void:
	if pressed:
		_grab = -1
		if rig._active_touches.is_empty() and dm.is_preview_active() and dm._last_validation.has("snapped_pos"):
			var center := _project(dm._last_validation["snapped_pos"] as Vector3)
			if center.distance_to(screen) < 96.0:
				_grab = idx
				_drag_offset = (center - screen) + (FINGER_OFFSET_PX if is_touch else Vector2.ZERO)
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = screen
	e.pressed = pressed
	e.canceled = canceled
	rig._handle_touch(e)
	if not pressed:
		_grab = -1


func _drag(idx: int, screen: Vector2, relative: Vector2, _is_touch: bool) -> void:
	if idx == _grab:
		rig._moved_past_threshold = true
		rig._active_touches[idx] = screen
		dm.screen_preview(screen + _drag_offset)
		_refresh()
	else:
		var d := InputEventScreenDrag.new()
		d.index = idx
		d.position = screen
		d.relative = relative
		rig._handle_drag(d)
