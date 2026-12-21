extends CanvasLayer
## Screen-space controls only. Letter IDs, never a reused marker index, authorize a claim.
var manager: Node
var wallet: RefCounted
var markers: Array[TextureButton] = []
var feedback: Label
var _touch := -1
var _target: TextureButton
var _ids := []


func setup(dm: Node) -> void:
	manager = dm
	wallet = dm.wallet
	layer = 1
	for i in int(wallet.rewards.garden.visible_letters):
		var button := TextureButton.new()
		button.texture_normal = preload("res://assets/ui/sakura/thank_you.png")
		button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		button.ignore_texture_size = true
		button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		button.size = Vector2(64, 64)
		button.focus_mode = Control.FOCUS_NONE
		button.hide()
		button.pressed.connect(_click.bind(button))
		add_child(button)
		markers.append(button)
	feedback = Label.new()
	feedback.add_theme_font_size_override("font_size", 21)
	feedback.add_theme_color_override("font_outline_color", Color("523321"))
	feedback.add_theme_constant_override("outline_size", 6)
	feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(feedback)
	feedback.hide()
	var timer := Timer.new()
	timer.timeout.connect(_expire)
	add_child(timer)
	timer.start(1.0)


func _expire() -> void:
	var now: int = wallet.shop.get_effective_now_unix()
	if wallet.state.day < wallet.shop.get_utc_date_key(now):
		wallet.gm.save_current_state()
		return
	var ids := []
	for letter in wallet.state.letters:
		if now - int(letter.created) >= wallet.rewards.garden.auto_collect_seconds:
			ids.append(letter.id)
	if not ids.is_empty():
		wallet.collect(ids)


func _input(event: InputEvent) -> void:
	# Native touches can reach the camera without generating a GUI mouse click.
	if event is InputEventScreenDrag and event.index == _touch:
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventScreenTouch:
		return
	if event.pressed and visible and _touch == -1 and manager.host.camera_rig._active_touches.is_empty():
		for button in markers:
			if button.visible and button.get_global_rect().has_point(event.position):
				_touch = event.index
				_target = button
				_ids = button.get_meta("ids")
				break
	if event.index != _touch:
		return
	get_viewport().set_input_as_handled()
	if not event.pressed:
		_touch = -1
		if not event.canceled and _target.is_visible_in_tree() and _target.get_global_rect().has_point(event.position):
			_claim(_target, _ids)


func _click(button: TextureButton) -> void:
	if _touch == -1:
		_claim(button, button.get_meta("ids"))


func _claim(button: TextureButton, ids: Array) -> void:
	var hud = manager.host.yumori_ui
	var source: Vector2 = hud._fx.center(button)
	var amount: int = wallet.collect(ids)
	if amount > 0:
		feedback.hide()
		hud._reward_sound()
		hud._fx.play([{"kind": "sakura_petals", "amount": amount}], {"": source})
		return
	feedback.text = "Chưa lưu được thư"
	feedback.position = button.position - Vector2(28, 20)
	feedback.show()
	get_tree().create_timer(1.5).timeout.connect(feedback.hide)


func _process(_delta: float) -> void:
	if wallet.state.letters.is_empty() and not feedback.visible:
		visible = false
		return
	var hud = manager.host.yumori_ui
	visible = is_instance_valid(hud) and hud.visible and not hud.is_popup_open() and not hud._garden_editor and not manager.is_preview_active()
	if not visible:
		return
	var camera: Camera3D = manager.host.camera_rig.camera
	var canvas: Control = hud.canvas
	var safe := Rect2(canvas.position, canvas.size * canvas.scale).grow_individual(-68, -150, -116, -290)
	var groups := {}
	for letter in wallet.state.letters:
		if not groups.has(letter.instance_id):
			groups[letter.instance_id] = []
		groups[letter.instance_id].append(letter.id)
	var occupied: Array[Rect2] = []
	for iid in groups:
		if occupied.size() == markers.size():
			break
		if not manager.sites.has(iid):
			continue
		var point: Vector3 = manager.sites[iid].snapped_pos
		if not camera.is_position_in_frustum(point):
			continue
		var rect := Rect2(camera.unproject_position(point + Vector3.UP * 1.5) + Vector2(22, -70), Vector2(64, 64))
		if not safe.encloses(rect) or occupied.any(func(r): return r.intersects(rect)):
			continue
		var button := markers[occupied.size()]
		button.position = rect.position
		button.set_meta("ids", groups[iid])
		button.show()
		occupied.append(rect)
	for i in range(occupied.size(), markers.size()):
		markers[i].hide()
