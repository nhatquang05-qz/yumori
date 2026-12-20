extends Control

## Phase A7.5 — Standalone Yumori Guest Animation Inspector (Dev QA Tool).
## Independent scene (tools/animation_inspector/animation_inspector.tscn):
## zero impact on production boot sequence or player save files.

const SERVICE_MODES: Array[String] = [
	"Ground",
	"Reception counter",
	"Small bamboo tub",
	"Main onsen",
	"Ramen table",
	"Tea table",
	"Massage bed",
	"Ryokan bed",
	"Souvenir counter",
]

var _vip_species: Dictionary = {}
var _cur_vip := ""
var _species_ids: Array[String] = []
var _actions: Array[String] = ["idle", "walk", "sit", "bath", "eat", "drink", "sleep", "massage", "receive", "happy"]
var _cur_species: String = "capybara"
var _cur_action: String = "idle"
var _cur_service: String = "Ground"
var _playing: bool = true
var _loop_override: bool = true
var _speed_mult: float = 1.0
var _zoom_level: float = 1.0
var _bg_mode: int = 2 # 0=Light, 1=Dark, 2=Checkerboard
var _show_pivot: bool = true
var _show_bbox: bool = true
var _show_ground: bool = true
var _occlusion_enabled: bool = true
var _flip_h: bool = false

# Calibration values
var _cal_pos := Vector3.ZERO
var _cal_scale: float = 1.0
var _cal_pivot_margin: float = 15.0
var _cal_depth_z: float = 0.20

# Scene nodes
var _viewport_container: SubViewportContainer = null
var _sub_viewport: SubViewport = null
var _cam_3d: Camera3D = null
var _bg_rect: ColorRect = null
var _overlay_draw: Control = null
var _stage_root: Node3D = null
var _service_back_root: Node3D = null
var _service_front_root: Node3D = null
var _guest_sprite: AnimatedSprite3D = null

# UI widgets
var _opt_species: OptionButton = null
var _opt_action: OptionButton = null
var _opt_service: OptionButton = null
var _opt_bg: OptionButton = null
var _btn_play: Button = null
var _lbl_frame: Label = null
var _lbl_info: Label = null
var _lbl_zoom: Label = null
var _chk_loop: CheckBox = null
var _sld_speed: HSlider = null
var _lbl_speed: Label = null
var _spn_x: SpinBox = null
var _spn_y: SpinBox = null
var _spn_z: SpinBox = null
var _spn_scale: SpinBox = null
var _spn_pivot: SpinBox = null
var _spn_depth: SpinBox = null
var _chk_flip: CheckBox = null
var _chk_occ: CheckBox = null
var _export_box: TextEdit = null


func _ready() -> void:
	GuestAnimationManifest.ensure_loaded()
	_species_ids = GuestAnimationManifest.get_all_species_ids()
	if _species_ids.is_empty():
		_species_ids = ["capybara"]
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vip_guests.json"))
	for entry: Dictionary in catalog.guests:
		_vip_species[entry.id] = entry.species_id
		_species_ids.append(entry.id)
	_cur_species = _species_ids[0]
	_build_ui()
	_build_3d_stage()
	_apply_species_and_action(true)
	_rebuild_service_preview()


func _process(_delta: float) -> void:
	if _guest_sprite != null and _guest_sprite.sprite_frames != null:
		var an := StringName(_cur_action)
		var fc: int = _guest_sprite.sprite_frames.get_frame_count(an) if _guest_sprite.sprite_frames.has_animation(an) else 0
		if _lbl_frame != null:
			_lbl_frame.text = "Frame: %d / %d (%s)" % [_guest_sprite.frame, fc, "PLAY" if _guest_sprite.is_playing() else "PAUSE"]
	if _overlay_draw != null:
		_overlay_draw.queue_redraw()


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var root_split := HBoxContainer.new()
	root_split.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root_split)

	# --- LEFT: PREVIEW AREA ---
	var preview_panel := Control.new()
	preview_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_split.add_child(preview_panel)

	_bg_rect = ColorRect.new()
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	preview_panel.add_child(_bg_rect)
	_apply_background_style()

	_viewport_container = SubViewportContainer.new()
	_viewport_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_viewport_container.stretch = true
	preview_panel.add_child(_viewport_container)

	_sub_viewport = SubViewport.new()
	_sub_viewport.transparent_bg = true
	_sub_viewport.own_world_3d = true
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport_container.add_child(_sub_viewport)

	_overlay_draw = Control.new()
	_overlay_draw.name = "GuideOverlay"
	_overlay_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_draw.draw.connect(_on_overlay_draw)
	preview_panel.add_child(_overlay_draw)

	# --- RIGHT: INSPECTOR PANEL ---
	var side_bg := PanelContainer.new()
	side_bg.custom_minimum_size = Vector2(360, 0)
	side_bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_split.add_child(side_bg)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_bg.add_child(scroll)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)
	scroll.add_child(col)

	var title := Label.new()
	title.text = "YUMORI A7.5 — ANIMATION INSPECTOR"
	title.add_theme_font_size_override("font_size", 16)
	col.add_child(title)

	# Species & Action selectors
	col.add_child(_make_labeled_row("Species / VIP:", _make_species_dropdown()))
	col.add_child(_make_labeled_row("Animation (10):", _make_action_dropdown()))
	col.add_child(_make_labeled_row("Service Mode:", _make_service_dropdown()))
	col.add_child(_make_labeled_row("Background:", _make_bg_dropdown()))

	# Playback Controls
	var play_row := HBoxContainer.new()
	_btn_play = Button.new()
	_btn_play.text = "Pause"
	_btn_play.pressed.connect(_on_toggle_play)
	var btn_prev := Button.new()
	btn_prev.text = "< Prev"
	btn_prev.pressed.connect(_on_step_frame.bind(-1))
	var btn_next := Button.new()
	btn_next.text = "Next >"
	btn_next.pressed.connect(_on_step_frame.bind(1))
	play_row.add_child(_btn_play)
	play_row.add_child(btn_prev)
	play_row.add_child(btn_next)
	col.add_child(play_row)

	_lbl_frame = Label.new()
	_lbl_frame.text = "Frame: 0 / 4"
	col.add_child(_lbl_frame)

	_chk_loop = CheckBox.new()
	_chk_loop.text = "Loop Animation"
	_chk_loop.button_pressed = true
	_chk_loop.toggled.connect(func(v: bool) -> void:
		_loop_override = v
		_apply_playback_settings()
	)
	col.add_child(_chk_loop)

	var spd_row := HBoxContainer.new()
	_lbl_speed = Label.new()
	_lbl_speed.text = "Speed: 1.00x"
	_lbl_speed.custom_minimum_size = Vector2(105, 0)
	_sld_speed = HSlider.new()
	_sld_speed.min_value = 0.25
	_sld_speed.max_value = 2.5
	_sld_speed.step = 0.05
	_sld_speed.value = 1.0
	_sld_speed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sld_speed.value_changed.connect(func(v: float) -> void:
		_speed_mult = v
		_lbl_speed.text = "Speed: %.2fx" % v
		_apply_playback_settings()
	)
	spd_row.add_child(_lbl_speed)
	spd_row.add_child(_sld_speed)
	col.add_child(spd_row)

	# Zoom Controls
	var zoom_row := HBoxContainer.new()
	var btn_zout := Button.new()
	btn_zout.text = "Zoom -"
	btn_zout.pressed.connect(_adjust_zoom.bind(-0.2))
	var btn_zin := Button.new()
	btn_zin.text = "Zoom +"
	btn_zin.pressed.connect(_adjust_zoom.bind(0.2))
	_lbl_zoom = Label.new()
	_lbl_zoom.text = "Zoom: 1.0x"
	zoom_row.add_child(btn_zout)
	zoom_row.add_child(btn_zin)
	zoom_row.add_child(_lbl_zoom)
	col.add_child(zoom_row)

	# Visual Guide Overlays
	var guide_row := HBoxContainer.new()
	for spec: Array in [["Pivot", true, 0], ["BBox", true, 1], ["Ground", true, 2]]:
		var cb := CheckBox.new()
		cb.text = str(spec[0])
		cb.button_pressed = bool(spec[1])
		var idx_g: int = int(spec[2])
		cb.toggled.connect(func(v: bool) -> void:
			if idx_g == 0: _show_pivot = v
			elif idx_g == 1: _show_bbox = v
			else: _show_ground = v
		)
		guide_row.add_child(cb)
	col.add_child(guide_row)

	# Metadata & Coverage Info
	_lbl_info = Label.new()
	_lbl_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_info.add_theme_font_size_override("font_size", 12)
	col.add_child(_lbl_info)

	# Calibration Section
	var cal_hdr := Label.new()
	cal_hdr.text = "--- Service Calibration ---"
	col.add_child(cal_hdr)

	_spn_x = _make_spin(-3.0, 3.0, 0.02, 0.0, func(v: float) -> void: _cal_pos.x = v; _apply_calibration())
	_spn_y = _make_spin(-2.0, 3.0, 0.02, 0.0, func(v: float) -> void: _cal_pos.y = v; _apply_calibration())
	_spn_z = _make_spin(-2.0, 2.0, 0.02, 0.0, func(v: float) -> void: _cal_pos.z = v; _apply_calibration())
	_spn_scale = _make_spin(0.5, 2.0, 0.02, 1.0, func(v: float) -> void: _cal_scale = v; _apply_calibration())
	_spn_pivot = _make_spin(-64.0, 128.0, 1.0, 15.0, func(v: float) -> void: _cal_pivot_margin = v; _apply_calibration())
	_spn_depth = _make_spin(-1.0, 1.5, 0.02, 0.20, func(v: float) -> void: _cal_depth_z = v; _apply_calibration())

	col.add_child(_make_labeled_row("Pos X:", _spn_x))
	col.add_child(_make_labeled_row("Pos Y / Waterline:", _spn_y))
	col.add_child(_make_labeled_row("Pos Z:", _spn_z))
	col.add_child(_make_labeled_row("Scale:", _spn_scale))
	col.add_child(_make_labeled_row("Pivot Margin px:", _spn_pivot))
	col.add_child(_make_labeled_row("Front Depth Z:", _spn_depth))

	var flag_row := HBoxContainer.new()
	_chk_flip = CheckBox.new()
	_chk_flip.text = "Flip H"
	_chk_flip.toggled.connect(func(v: bool) -> void: _flip_h = v; _apply_calibration())
	_chk_occ = CheckBox.new()
	_chk_occ.text = "Front Occlusion"
	_chk_occ.button_pressed = true
	_chk_occ.toggled.connect(func(v: bool) -> void: _occlusion_enabled = v; _apply_calibration())
	flag_row.add_child(_chk_flip)
	flag_row.add_child(_chk_occ)
	col.add_child(flag_row)

	var btn_exp := Button.new()
	btn_exp.text = "Export Calibration JSON"
	btn_exp.pressed.connect(_on_export_calibration)
	col.add_child(btn_exp)

	_export_box = TextEdit.new()
	_export_box.custom_minimum_size = Vector2(0, 120)
	_export_box.editable = false
	col.add_child(_export_box)


func _make_labeled_row(lbl_text: String, ctrl: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = lbl_text
	l.custom_minimum_size = Vector2(130, 0)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	row.add_child(ctrl)
	return row


func _make_spin(mn: float, mx: float, st: float, val: float, cb: Callable) -> SpinBox:
	var sb := SpinBox.new()
	sb.min_value = mn
	sb.max_value = mx
	sb.step = st
	sb.value = val
	sb.value_changed.connect(cb)
	return sb


func _make_species_dropdown() -> OptionButton:
	_opt_species = OptionButton.new()
	for sp: String in _species_ids:
		_opt_species.add_item(sp)
	_opt_species.item_selected.connect(func(i: int) -> void:
		var selection := _species_ids[i]
		_cur_vip = selection if _vip_species.has(selection) else ""
		_cur_species = _vip_species.get(selection, selection)
		_apply_species_and_action(true)
	)
	return _opt_species


func _make_action_dropdown() -> OptionButton:
	_opt_action = OptionButton.new()
	for act: String in _actions:
		_opt_action.add_item(act)
	_opt_action.item_selected.connect(func(i: int) -> void:
		_cur_action = _actions[i]
		_apply_species_and_action(false)
	)
	return _opt_action


func _make_service_dropdown() -> OptionButton:
	_opt_service = OptionButton.new()
	for sm: String in SERVICE_MODES:
		_opt_service.add_item(sm)
	_opt_service.item_selected.connect(func(i: int) -> void:
		_cur_service = SERVICE_MODES[i]
		_rebuild_service_preview()
	)
	return _opt_service


func _make_bg_dropdown() -> OptionButton:
	_opt_bg = OptionButton.new()
	for bname: String in ["Light", "Dark", "Checkerboard"]:
		_opt_bg.add_item(bname)
	_opt_bg.selected = _bg_mode
	_opt_bg.item_selected.connect(func(i: int) -> void:
		_bg_mode = i
		_apply_background_style()
	)
	return _opt_bg


func _apply_background_style() -> void:
	if _bg_rect == null:
		return
	if _bg_mode == 0:
		_bg_rect.material = null
		_bg_rect.color = Color(0.95, 0.94, 0.90, 1.0)
	elif _bg_mode == 1:
		_bg_rect.material = null
		_bg_rect.color = Color(0.14, 0.15, 0.17, 1.0)
	else:
		var sh := Shader.new()
		sh.code = "shader_type canvas_item; void fragment() { vec2 g = floor(FRAGCOORD.xy / 16.0); float c = mod(g.x + g.y, 2.0); COLOR = mix(vec4(0.76,0.78,0.75,1.0), vec4(0.86,0.88,0.85,1.0), c); }"
		var mat := ShaderMaterial.new()
		mat.shader = sh
		_bg_rect.material = mat
		_bg_rect.color = Color.WHITE


func _build_3d_stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	_sub_viewport.add_child(we)

	_cam_3d = Camera3D.new()
	_cam_3d.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam_3d.size = 5.2
	_cam_3d.position = Vector3(0.0, 5.2, 8.2)
	_cam_3d.look_at_from_position(_cam_3d.position, Vector3(0.0, 1.0, 0.0), Vector3.UP)
	_sub_viewport.add_child(_cam_3d)

	_stage_root = Node3D.new()
	_stage_root.name = "StageRoot"
	_sub_viewport.add_child(_stage_root)

	_service_back_root = Node3D.new()
	_service_back_root.name = "ServiceBack"
	_stage_root.add_child(_service_back_root)

	_guest_sprite = AnimatedSprite3D.new()
	_guest_sprite.name = "PreviewGuest"
	_guest_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_guest_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_guest_sprite.alpha_scissor_threshold = 0.35
	_guest_sprite.shaded = false
	_guest_sprite.centered = false
	_stage_root.add_child(_guest_sprite)

	_service_front_root = Node3D.new()
	_service_front_root.name = "ServiceFront"
	_stage_root.add_child(_service_front_root)


func _apply_species_and_action(reset_calibration: bool) -> void:
	var sf: SpriteFrames = GuestAnimationManifest.get_or_build_sprite_frames(_cur_species)
	var sp_entry: Dictionary = GuestAnimationManifest.get_species_entry(_cur_species)
	var anim_entry: Dictionary = GuestAnimationManifest.get_animation_entry(_cur_species, _cur_action)
	var missing: Array[String] = GuestAnimationManifest.validate_species_resources(_cur_species)
	var ticket_frame := GuestAnimationManifest.get_receive_ticket_frame(_cur_species)

	if not _cur_vip.is_empty():
		var variant := GuestAnimationManifest.get_vip_variant(_cur_vip, _cur_species)
		if variant.is_empty():
			missing.append(_cur_vip)
		else:
			sf = variant.frames
			ticket_frame = int(variant.animations.receive.events.ticket_handover_frame)
			anim_entry = variant.animations[_cur_action]

	if sf != null:
		# Inspector loop overrides must never mutate a live guest's shared resource.
		sf = sf.duplicate() as SpriteFrames
		_guest_sprite.sprite_frames = sf
		var an := StringName(_cur_action)
		if sf.has_animation(an):
			_loop_override = bool(anim_entry.get("loop", _cur_action not in ["happy", "receive"]))
			if _chk_loop != null:
				_chk_loop.set_block_signals(true)
				_chk_loop.button_pressed = _loop_override
				_chk_loop.set_block_signals(false)
			sf.set_animation_loop(an, _loop_override)
			_guest_sprite.frame = 0
			_guest_sprite.play(an)
			if not _playing:
				_guest_sprite.pause()

	if reset_calibration:
		_cal_scale = GuestAnimationManifest.get_render_scale(_cur_species, 1.0)
		_cal_pivot_margin = float(sp_entry.get("foot_margin_px", 15))
		if _cur_service == "Small bamboo tub":
			_cal_pos = GuestAnimationManifest.get_tub_offset(_cur_species) + Vector3(0.0, 0.24, -0.10)
		else:
			_cal_pos = Vector3.ZERO
		_sync_calibration_spins()

	_apply_calibration()
	_apply_playback_settings()

	var tpath: String = str(anim_entry.get("texture_path", ""))
	var cov_state: String = "VALID" if (ResourceLoader.exists(tpath) and missing.is_empty()) else "MISSING"
	_lbl_info.text = "Status: %s | Phase: %s | Scale: %.2f\nPath: %s\nFPS: %.1f | Loop: %s | TicketFrame: %d\nBakedRipple: %s | BakedJumpShadow: %s" % [
		cov_state, str(sp_entry.get("phase", "?")), _cal_scale, tpath,
		float(anim_entry.get("fps", 4.0)), str(bool(anim_entry.get("loop", true))),
		ticket_frame,
		str(_cur_vip.is_empty() and GuestAnimationManifest.has_baked_bath_ripple(_cur_species)),
		str(_cur_vip.is_empty() and GuestAnimationManifest.has_baked_happy_shadow(_cur_species)),
	]


func _sync_calibration_spins() -> void:
	for pair: Array in [[_spn_x, _cal_pos.x], [_spn_y, _cal_pos.y], [_spn_z, _cal_pos.z], [_spn_scale, _cal_scale], [_spn_pivot, _cal_pivot_margin], [_spn_depth, _cal_depth_z]]:
		var sb: SpinBox = pair[0] as SpinBox
		if sb != null:
			sb.set_block_signals(true)
			sb.value = float(pair[1])
			sb.set_block_signals(false)


func _apply_calibration() -> void:
	if _guest_sprite == null:
		return
	_guest_sprite.position = _cal_pos
	_guest_sprite.pixel_size = GuestAnimationManifest.get_base_pixel_size() * _cal_scale
	_guest_sprite.offset = Vector2(-128.0, -_cal_pivot_margin)
	_guest_sprite.flip_h = _flip_h
	if _service_front_root != null:
		_service_front_root.visible = _occlusion_enabled
		_service_front_root.position.z = _cal_depth_z


func _apply_playback_settings() -> void:
	if _guest_sprite == null or _guest_sprite.sprite_frames == null:
		return
	var an := StringName(_cur_action)
	if _guest_sprite.sprite_frames.has_animation(an):
		_guest_sprite.sprite_frames.set_animation_loop(an, _loop_override)
	_guest_sprite.speed_scale = _speed_mult


func _on_toggle_play() -> void:
	_playing = not _playing
	_btn_play.text = "Pause" if _playing else "Play"
	if _playing:
		_guest_sprite.play(StringName(_cur_action))
	else:
		_guest_sprite.pause()


func _on_step_frame(dir: int) -> void:
	if _guest_sprite == null or _guest_sprite.sprite_frames == null:
		return
	var an := StringName(_cur_action)
	if not _guest_sprite.sprite_frames.has_animation(an):
		return
	_playing = false
	_btn_play.text = "Play"
	_guest_sprite.pause()
	var fc: int = maxi(1, _guest_sprite.sprite_frames.get_frame_count(an))
	_guest_sprite.frame = posmod(_guest_sprite.frame + dir, fc)


func _adjust_zoom(delta_z: float) -> void:
	_zoom_level = clampf(_zoom_level + delta_z, 0.5, 3.0)
	_lbl_zoom.text = "Zoom: %.1fx" % _zoom_level
	if _cam_3d != null:
		_cam_3d.size = 5.2 / _zoom_level


func _rebuild_service_preview() -> void:
	for root_n: Node3D in [_service_back_root, _service_front_root]:
		for c: Node in root_n.get_children():
			c.queue_free()

	_cal_pos = Vector3.ZERO
	_cal_depth_z = 0.20

	match _cur_service:
		"Ground":
			pass
		"Reception counter":
			ConceptArt.card(_service_back_root, "building/reception_roof", 4.4, Vector3(0.0, 0.0, -0.8))
			var desk := ConceptArt.card(_service_back_root, "building/reception_desk", 2.8, Vector3(0.0, 0.0, -0.25))
			desk.scale.y = 0.72
			_cal_pos = Vector3(0.0, 0.0, 0.45)
		"Small bamboo tub":
			var tub_back := ConceptArt.card(_service_back_root, "building/private_tub", 3.5, Vector3(0.0, 0.0, -0.16))
			var back_mat := ShaderMaterial.new()
			back_mat.shader = preload("res://shaders/master_world/concept_tub_water.gdshader")
			back_mat.set_shader_parameter("tub_tex", ConceptArt.texture("building/private_tub"))
			back_mat.set_shader_parameter("water_tex", ConceptArt.texture("onsen/bath_surface"))
			back_mat.set_shader_parameter("layer_mode", 0)
			tub_back.material_override = back_mat

			var tub_front := ConceptArt.card(_service_front_root, "building/private_tub", 3.5, Vector3(0.0, 0.0, 0.0))
			var front_mat := ShaderMaterial.new()
			front_mat.shader = preload("res://shaders/master_world/concept_tub_water.gdshader")
			front_mat.set_shader_parameter("tub_tex", ConceptArt.texture("building/private_tub"))
			front_mat.set_shader_parameter("water_tex", ConceptArt.texture("onsen/bath_surface"))
			front_mat.set_shader_parameter("layer_mode", 1)
			tub_front.material_override = front_mat
			_cal_pos = GuestAnimationManifest.get_tub_offset(_cur_species) + Vector3(0.0, 0.24, -0.10)
			_cal_depth_z = 0.20
		"Main onsen":
			var pool := ConceptArt.card(_service_back_root, "onsen/bath_surface", 5.2, Vector3(0.0, 0.05, 0.0), Vector2(0.5, 0.5))
			pool.rotation.x = -PI * 0.5
			ConceptArt.card(_service_back_root, "terrain/moss_rock", 1.5, Vector3(-1.9, 0.0, -0.7))
			ConceptArt.card(_service_back_root, "terrain/moss_rock", 1.4, Vector3( 1.9, 0.0, -0.6))
			_cal_pos = Vector3(0.0, 0.10, 0.0)
		"Ramen table":
			ConceptArt.card(_service_back_root, "ramen/ramen_back_wall_shelves", 4.6, Vector3(0.0, 0.0, -1.2))
			var cnt := ConceptArt.card(_service_back_root, "ramen/ramen_counter_front", 3.8, Vector3(0.0, 0.0, -0.25), Vector2(0.5, 0.92))
			cnt.scale.y = 0.55
			_cal_pos = Vector3(0.0, 0.0, 0.35)
		"Tea table":
			var deck := ConceptArt.card(_service_back_root, "village/tea_pavilion_floor", 4.5, Vector3(0.0, 0.02, 0.6), Vector2(0.5, 0.88))
			deck.rotation.x = -PI * 0.5
			var cush := ConceptArt.card(_service_back_root, "garden/cushion", 0.9, Vector3(0.0, 0.06, 0.0), Vector2(0.5, 0.5))
			cush.rotation.x = -PI * 0.5
			_cal_pos = Vector3(0.0, 0.09, 0.0)
		"Massage bed":
			ConceptArt.card(_service_back_root, "village/bathhouse", 4.5, Vector3(0.0, 0.0, -1.0))
			var mc := ConceptArt.card(_service_back_root, "garden/cushion", 0.95, Vector3(0.0, 0.05, 0.0), Vector2(0.5, 0.5))
			mc.rotation.x = -PI * 0.5
			_cal_pos = Vector3(0.0, 0.08, 0.0)
		"Ryokan bed":
			ConceptArt.card(_service_back_root, "village/ryokan", 5.2, Vector3(0.0, 0.0, -1.1))
			_cal_pos = Vector3(0.0, 0.06, 0.35)
		"Souvenir counter":
			ConceptArt.card(_service_back_root, "building/shelves", 1.6, Vector3(0.0, 0.0, -1.0))
			var scnt := ConceptArt.card(_service_back_root, "ramen/ramen_counter_front", 3.4, Vector3(0.0, 0.0, -0.25), Vector2(0.5, 0.92))
			scnt.scale.y = 0.52
			_cal_pos = Vector3(0.0, 0.0, 0.35)

	_sync_calibration_spins()
	_apply_calibration()


func _on_overlay_draw() -> void:
	if _cam_3d == null or _guest_sprite == null:
		return
	var g_pos: Vector3 = _guest_sprite.global_position
	var pivot_2d: Vector2 = _cam_3d.unproject_position(g_pos)
	var ground_l: Vector2 = _cam_3d.unproject_position(Vector3(-2.6, 0.0, g_pos.z))
	var ground_r: Vector2 = _cam_3d.unproject_position(Vector3( 2.6, 0.0, g_pos.z))

	if _show_ground:
		_overlay_draw.draw_line(ground_l, ground_r, Color(0.20, 0.72, 0.35, 0.85), 2.0)

	if _show_bbox:
		var world_h: float = 256.0 * _guest_sprite.pixel_size
		var half_w: float = world_h * 0.5
		var tl: Vector2 = _cam_3d.unproject_position(g_pos + Vector3(-half_w, world_h - _cal_pivot_margin * _guest_sprite.pixel_size, 0.0))
		var br: Vector2 = _cam_3d.unproject_position(g_pos + Vector3( half_w, -_cal_pivot_margin * _guest_sprite.pixel_size, 0.0))
		var rect := Rect2(minf(tl.x, br.x), minf(tl.y, br.y), absf(br.x - tl.x), absf(br.y - tl.y))
		_overlay_draw.draw_rect(rect, Color(0.15, 0.55, 0.95, 0.85), false, 2.0)

	if _show_pivot:
		_overlay_draw.draw_line(pivot_2d + Vector2(-10, 0), pivot_2d + Vector2(10, 0), Color(0.95, 0.20, 0.20, 0.95), 2.0)
		_overlay_draw.draw_line(pivot_2d + Vector2(0, -10), pivot_2d + Vector2(0, 10), Color(0.95, 0.20, 0.20, 0.95), 2.0)
		_overlay_draw.draw_circle(pivot_2d, 4.0, Color(0.95, 0.20, 0.20, 0.95))


func _on_export_calibration() -> void:
	var payload: Dictionary = {
		"species_id": _cur_species,
		"animation_id": _cur_action,
		"service_mode": _cur_service,
		"position": [snappedf(_cal_pos.x, 0.001), snappedf(_cal_pos.y, 0.001), snappedf(_cal_pos.z, 0.001)],
		"render_scale": snappedf(_cal_scale, 0.001),
		"foot_margin_px": int(round(_cal_pivot_margin)),
		"flip_h": _flip_h,
		"front_depth_z": snappedf(_cal_depth_z, 0.001),
		"front_occlusion": _occlusion_enabled,
	}
	if _cur_service == "Small bamboo tub":
		var raw_tub: Vector3 = _cal_pos - Vector3(0.0, 0.24, -0.10)
		payload["manifest_tub_offset"] = [snappedf(raw_tub.x, 0.001), snappedf(raw_tub.y, 0.001), snappedf(raw_tub.z, 0.001)]
	var txt: String = JSON.stringify(payload, "  ")
	_export_box.text = txt
	var f := FileAccess.open("user://a7_calibration_export.json", FileAccess.WRITE)
	if f != null:
		f.store_string(txt + "\n")
		f.close()
	print("ANIMATION_INSPECTOR_EXPORT ", txt)
