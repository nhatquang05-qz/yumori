extends CanvasLayer

signal retry

var status := Label.new()
var caption := Label.new()
var bar := ProgressBar.new()
var button := Button.new()
var card := PanelContainer.new()
var logo := TextureRect.new()


func _style(fill: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	return style


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	var backdrop := ColorRect.new()
	backdrop.color = Color(1, 0.956863, 0.866667)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	logo.texture = preload("res://assets/branding/yumori_boot_splash.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	backdrop.add_child(logo)
	backdrop.add_child(card)
	var panel := _style(Color("fff9e9"), 24)
	panel.set_border_width_all(2)
	panel.border_color = Color("ba9062")
	panel.content_margin_left = 28
	panel.content_margin_right = 28
	panel.content_margin_top = 19
	panel.content_margin_bottom = 19
	card.add_theme_stylebox_override("panel", panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	card.add_child(box)
	for label in [caption, status]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", preload("res://yumori_ui/OpenSans-Bold.ttf"))
		label.add_theme_color_override("font_color", Color("714831"))
		label.add_theme_font_size_override("font_size", 28 if label == caption else 21)
	caption.text = "Đang tải…"
	box.add_child(caption)
	bar.custom_minimum_size.y = 18
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", _style(Color("efdfbf"), 9))
	bar.add_theme_stylebox_override("fill", _style(Color("43bba3"), 9))
	box.add_child(bar)
	box.add_child(status)
	button.text = "Thử lại"
	button.pressed.connect(func(): retry.emit())
	button.hide()
	box.add_child(button)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var rect := get_viewport().get_visible_rect()
	if OS.has_feature("mobile"):
		var safe := Rect2(DisplayServer.get_display_safe_area())
		if safe.has_area():
			rect = rect.intersection(get_viewport().get_screen_transform().affine_inverse() * safe)
	var width := minf(476, rect.size.x - 48)
	card.size = Vector2(width, 0)
	var y := minf(rect.end.y - card.size.y - 32, rect.get_center().y + rect.size.x / 3.0 + 24)
	card.position = Vector2(rect.get_center().x - width * 0.5, y)
	logo.size = Vector2(rect.size.x, minf(rect.size.x / 1.5, y - rect.position.y - 24))
	logo.position = Vector2(rect.position.x, minf(rect.get_center().y - logo.size.y * 0.5, y - logo.size.y - 24))


func stage(value: float, text: String) -> void:
	bar.show()
	button.hide()
	caption.text = "Đang tải…"
	status.text = text
	bar.value = value
	_layout()


func failed() -> void:
	bar.hide()
	caption.text = "Không tải được khu nghỉ dưỡng"
	status.text = "Vui lòng thử lại"
	button.show()
	_layout()


func _input(event: InputEvent) -> void:
	if not button.visible and not event is InputEventMouseMotion:
		get_viewport().set_input_as_handled()

