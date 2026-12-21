extends Control
## A transient sibling of the HUD canvas, using its safe area and button theme.
var hud: CanvasLayer
var dm: DecorManager
var rig: HybridCamera3D
var selected := ""
var item := ""
var options := []
var cursor := -1
var _revision := -1
var bar: PanelContainer
var status: Label
var accept: Button
var move: Button
var _last_camera := []
var _grab := -1
var _delta := Vector2.ZERO
var _closing := false
var _committing := false


func open(owner_hud: CanvasLayer, manager: DecorManager, id: String, iid: String) -> void:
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


func _reset_input() -> void:
	_grab = -1
	rig._active_touches.clear()
	rig._primary_touch_index = -1
	rig._mouse_dragging = false
	rig._is_dragging = false
	rig._is_pinching = false
	rig._moved_past_threshold = false


func close() -> void:
	if _closing:
		return
	_closing = true
	_reset_input()
	rig.ground_tapped.disconnect(_tap)
	dm.decor_changed.disconnect(_changed)
	dm.cancel_preview()
	hide()
	set_process_input(false)
	set_process(false)
	queue_free()


func _notification(what: int) -> void:
	if (
		what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]
		and not _closing
		and is_inside_tree()
		and hud
	):
		hud._close_garden()


func _select(iid: String) -> void:
	selected = iid
	item = dm.records[iid].id
	dm.message = ""
	_focus(dm.sites[iid].snapped_pos)
	_build()


func _focus(point: Vector3) -> void:
	# The normal camera stops before the corners of the valley. Fit the
	# artwork above the controls without extending A2's landscape bounds.
	var center: Vector2 = dm.layout.uv(point) - Vector2.DOWN * point.y * rig.height_to_uv()
	var spec: Dictionary = dm.layout.specs[item]
	var extent: Vector2 = spec.size
	if not spec.lay_flat:
		extent.y *= rig.height_to_uv()
	var visual := Rect2(center - extent * dm.host._uv(spec.pivot), extent).grow(0.15)
	var zoom := rig._target_ortho_size
	var limit := rig.get_effective_max_ortho_size()
	while zoom < limit:
		var target := rig._clamp_rig_position_for_size(dm.host._world(center), zoom)
		var half := rig.get_uv_half_extents_for_size(zoom)
		var visible_uv := Rect2(dm.layout.uv(target) - half, half * Vector2(2, 1.68))
		if visible_uv.encloses(visual):
			break
		zoom = minf(zoom + 1.0, limit)
	rig.zoom_to_size(zoom)
	rig.focus_world_position(point)


func _begin() -> void:
	if not dm.start_placement_preview(item, selected):
		if selected.is_empty():
			hud._close_garden()
		else:
			_refresh()
		return
	_update_options()
	if selected.is_empty():
		_next()
	else:
		dm.update_preview_world_pos(dm.sites[selected].snapped_pos)
	_build()


func _update_options() -> void:
	_revision = dm.placement_revision
	options = dm.suggestions()
	cursor = -1
	var site: Dictionary = dm._last_validation if dm._last_validation.get("valid", false) else dm.sites.get(selected, {})
	for i in options.size():
		if options[i].get("bed") == site.get("bed") and options[i].hook_id == site.get("hook_id"):
			cursor = i
			break


func _next() -> void:
	if options.is_empty():
		dm.message = "Không còn chỗ phù hợp trong khu đã mở"
	else:
		cursor = (cursor + 1) % options.size()
		var p: Vector3 = options[cursor].snapped_pos
		dm.update_preview_world_pos(p)
		_focus(p)
	if status:
		_refresh()


func _flip() -> void:
	dm.flip = not dm.flip
	if dm._last_validation.has("snapped_pos"):
		dm.update_preview_world_pos(dm._last_validation.snapped_pos)
	_update_options()
	_refresh()


func _commit() -> void:
	if _closing or _committing or not rig._active_touches.is_empty():
		return
	_committing = true
	var ok := false
	if dm.is_preview_active():
		if dm._last_validation.get("valid", false):
			ok = not dm.confirm_preview_at(dm._last_validation.snapped_pos).is_empty()
	else:
		ok = dm.recall_decor(selected)
	if ok:
		hud._close_garden()
	else:
		_committing = false
		_refresh()


func _button(row: HBoxContainer, title: String, style: String, fn: Callable) -> Button:
	var b: Button = hud._make_styled_button(title, style, fn, true, 19, Vector2(0, 56))
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(b)
	return b


func _build() -> void:
	if bar:
		bar.hide()
		bar.queue_free()
	bar = hud._make_panel_container("paper", 20, 16, 14)
	bar.mouse_filter = MOUSE_FILTER_STOP
	add_child(bar)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 8)
	bar.get_node("Margin").add_child(stack)
	var spec: Dictionary = dm.layout.specs[item]
	var title: String = spec.display_name
	if dm.is_preview_active():
		title += "   ·   " + ("Chạm móc treo" if spec.attach_hook else "Chạm đất hoặc kéo món để chỉnh")
	else:
		title += "   ·   Chạm món khác để chọn"
	stack.add_child(hud._make_flow_label(title, 19, HORIZONTAL_ALIGNMENT_CENTER))
	status = hud._make_flow_label("", 19, HORIZONTAL_ALIGNMENT_CENTER)
	stack.add_child(status)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	stack.add_child(row)
	_button(row, "Hủy", "muted", hud._close_garden)
	if dm.is_preview_active():
		if options.size() > 1 or spec.flip:
			_button(row, "Móc khác" if spec.attach_hook else "Vườn khác", "gold", _next)
		if spec.flip:
			_button(row, "Lật", "gold", _flip)
		accept = _button(row, "Đặt" if selected.is_empty() else "Xác nhận", "green", _commit)
	else:
		move = _button(row, "Di chuyển", "green", _begin)
		accept = _button(row, "Cất đi", "gold", _commit)
	_position_bar()
	_refresh()


func _position_bar() -> void:
	var canvas: Control = hud.canvas
	bar.scale = canvas.scale
	bar.size = Vector2(canvas.size.x - 32, bar.get_combined_minimum_size().y)
	bar.position = canvas.position + Vector2(16, canvas.size.y - bar.size.y - 16) * canvas.scale


func _changed() -> void:
	if _closing or _committing:
		return
	if not selected.is_empty() and not dm.records.has(selected):
		hud._close_garden.call_deferred()
		return
	if dm.is_preview_active() and dm.layout.synced and dm.placement_revision != _revision:
		_update_options()
	_refresh()


func _refresh() -> void:
	var valid: bool
	var msg: String = dm.message
	if dm.is_preview_active():
		var result: Dictionary = dm._last_validation
		valid = result.get("valid", false) and dm.layout.synced and not dm._restore_pending
		if not dm.layout.synced:
			msg = "Đang chuẩn bị lối đi"
		if msg.is_empty() and valid:
			msg = "✓   " + result.get("bed", {}).get("name", "Mái cổng") + "   ·   Có thể đặt"
	else:
		valid = dm.edit_allowed(selected)
		move.disabled = not valid
		if valid and msg in ["", "Khách đang dùng"]:
			msg = dm.sites[selected].get("bed", {}).get("name", "Mái cổng")
		elif not valid:
			msg = dm.message
	accept.disabled = not valid
	status.text = msg
	status.add_theme_color_override(
		"font_color", Color("34612b" if valid and dm.message.is_empty() else "a73827")
	)
	queue_redraw()


func _process(_dt: float) -> void:
	if _closing or not bar:
		return
	var state := [
		rig.camera.global_transform,
		rig.camera.size,
		hud.canvas.size,
		hud.canvas.scale,
		hud.canvas.position,
		bar.size
	]
	if state != _last_camera:
		_last_camera = state
		_position_bar()
		queue_redraw()


func _project(p: Vector3) -> Vector2:
	return rig.camera.unproject_position(p)


func _draw() -> void:
	if not dm or _closing:
		return
	var preview := dm.is_preview_active()
	if preview:
		for option in options:
			if option.hook_id != "":
				draw_arc(_project(option.snapped_pos), 19, 0, TAU, 32, Color("fff1b2"), 4, true)
				continue
			var poly := PackedVector2Array()
			for p in option.bed.poly:
				poly.append(_project(dm.layout.ground(p)))
			draw_colored_polygon(poly, Color(0.63, 0.94, 0.46, 0.22))
			poly.append(poly[0])
			draw_polyline(poly, Color("fff4b6"), 2, true)
	var result: Dictionary = dm._last_validation if preview else dm.sites.get(selected, {})
	if not result.has("snapped_pos"):
		return
	var color := Color("abff8b" if result.valid else "ff7256")
	var ring := PackedVector2Array()
	var feet: Vector2 = dm.layout.specs[item].feet
	for i in 49:
		ring.append(
			_project(result.snapped_pos + dm.host._world(Vector2.from_angle(i * TAU / 48) * feet * 0.55))
		)
	draw_polyline(ring, Color("654326"), 6, true)
	draw_polyline(ring, color, 3, true)
	for slot in result.get("slots", []):
		var tip := _project(slot.stop)
		draw_line(_project(slot.exit), tip, color, 4, true)
		draw_polyline(PackedVector2Array([tip + Vector2(-9, 10), tip, tip + Vector2(9, 10)]), color, 4, true)


func _hit(prop: DecorProp3D, screen: Vector2, mirror: bool) -> bool:
	var data := prop.info
	var origin := _project(prop.global_position)
	var size: Vector2 = data.size
	var across := _project(prop.global_position + dm.host._world(Vector2(size.x, 0))).x - origin.x
	var down: Vector3 = dm.host._world(Vector2(0, size.y)) if data.lay_flat else Vector3.DOWN * size.y
	var height := _project(prop.global_position + down).y - origin.y
	var uv: Vector2 = (screen - origin) / Vector2(across, height) + dm.host._uv(data.pivot)
	if mirror:
		uv.x = 1.0 - uv.x
	if not data.ink.has_point(uv):
		return false
	var mask: BitMap = dm.layout.masks[prop.decor_id]
	return mask.get_bitv(Vector2i(uv * Vector2(mask.get_size())))


func _tap(_pos: Vector3, screen: Vector2) -> void:
	if dm.is_preview_active():
		if _grab == -1:
			dm.screen_preview(screen)
			_refresh()
		return
	var best := ""
	var depth := INF
	for iid in dm.sites:
		var prop: DecorProp3D = dm._placed[iid]
		var distance := -rig.camera.global_basis.z.dot(prop.global_position)
		if distance < depth and _hit(prop, screen, dm.sites[iid].flip):
			best = iid
			depth = distance
	if not best.is_empty():
		_select(best)


func _input(event: InputEvent) -> void:
	if _closing or not bar:
		return
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse):
		return
	var screen: Vector2 = event.position
	var on_bar := bar.get_global_rect().has_point(screen)
	if event is InputEventMouse:
		if on_bar and not rig._active_touches.has(-2):
			return
		if (
			event is InputEventMouseButton
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
		):
			rig._handle_mouse_button(event)
		elif not rig._emulate_touch_from_mouse:
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
				_touch(-2, screen, event.pressed, event.canceled)
			elif event is InputEventMouseMotion and rig._active_touches.has(-2):
				_drag(-2, screen, event.relative)
	elif on_bar and not rig._active_touches.has(event.index):
		return
	elif event is InputEventScreenTouch:
		_touch(event.index, screen, event.pressed, event.canceled or on_bar)
	else:
		_drag(event.index, screen, event.relative)
	get_viewport().set_input_as_handled()


func _touch(idx: int, screen: Vector2, pressed: bool, canceled: bool) -> void:
	if pressed:
		_grab = -1
		if rig._active_touches.is_empty() and dm.is_preview_active() and dm._preview_prop.visible:
			var center := _project(dm._preview_prop.global_position)
			if center.distance_to(screen) < 32 or _hit(dm._preview_prop, screen, dm.flip):
				_grab = idx
				_delta = center - screen
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = screen
	e.pressed = pressed
	e.canceled = canceled
	rig._handle_touch(e)
	if not pressed:
		_grab = -1


func _drag(idx: int, screen: Vector2, relative: Vector2) -> void:
	if idx == _grab:
		rig._moved_past_threshold = true
		rig._active_touches[idx] = screen
		dm.screen_preview(screen + _delta)
		_refresh()
	else:
		var drag := InputEventScreenDrag.new()
		drag.index = idx
		drag.position = screen
		drag.relative = relative
		rig._handle_drag(drag)
