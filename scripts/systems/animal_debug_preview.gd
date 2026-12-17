class_name AnimalDebugPreview
extends Node

## Development-only preview tool for spawning all 20 species, testing all 7 animation states,
## verifying foot anchors & Y-sorting with buildings, and stress-testing multi-animal performance.
## Strictly disabled in release builds (OS.is_debug_build() == false).

@export var show_preview_panel: bool = false:
	set(value):
		show_preview_panel = value
		_sync_panel_visibility()

var _animal_manager: AnimalManager = null
var _world_camera: WorldCamera = null
var _debug_overlay: WorldDebugOverlay = null
var _ui_layer: CanvasLayer = null

var _panel: PanelContainer = null
var _status_label: Label = null
var _species_index: int = 0
var _state_index: int = 0
var _selected_instance_id: String = ""


func setup(
	animal_manager: AnimalManager,
	world_camera: WorldCamera,
	debug_overlay: WorldDebugOverlay,
	ui_layer: CanvasLayer
) -> void:
	if not OS.is_debug_build():
		show_preview_panel = false
		set_process_unhandled_key_input(false)
		return

	_animal_manager = animal_manager
	_world_camera = world_camera
	_debug_overlay = debug_overlay
	_ui_layer = ui_layer

	if _ui_layer != null and _panel == null:
		_build_debug_panel()
	_sync_panel_visibility()


func is_debug_available() -> bool:
	return OS.is_debug_build()


func _unhandled_key_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if key_event.pressed and not key_event.echo and key_event.keycode == KEY_F9:
		show_preview_panel = not show_preview_panel


func spawn_current_species() -> AnimalEntity:
	if not OS.is_debug_build() or _animal_manager == null:
		return null
	var ids: PackedStringArray = _animal_manager.database.get_species_ids()
	if ids.is_empty():
		return null

	var sp_id: String = ids[_species_index % ids.size()]
	var state: String = CharacterAnimationBuilder.STANDARD_STATES[_state_index % CharacterAnimationBuilder.STANDARD_STATES.size()]
	var spawn_pos: Vector2 = _world_camera.position if _world_camera != null else Vector2(0.0, 260.0)
	var entity: AnimalEntity = _animal_manager.spawn_animal(sp_id, spawn_pos, state)
	if entity != null:
		_selected_instance_id = entity.instance_id
	_refresh_status()
	return entity


func cycle_species(step: int = 1) -> String:
	if _animal_manager == null:
		return ""
	var ids: PackedStringArray = _animal_manager.database.get_species_ids()
	if ids.is_empty():
		return ""
	_species_index = posmod(_species_index + step, ids.size())
	_refresh_status()
	return ids[_species_index]


func cycle_animation_state(step: int = 1) -> String:
	var states: PackedStringArray = CharacterAnimationBuilder.STANDARD_STATES
	_state_index = posmod(_state_index + step, states.size())
	var state: String = states[_state_index]
	if _animal_manager != null and not _selected_instance_id.is_empty():
		var entity: AnimalEntity = _animal_manager.get_animal(_selected_instance_id)
		if entity != null:
			entity.set_state(state)
	_refresh_status()
	return state


func spawn_all_species_grid() -> int:
	if not OS.is_debug_build() or _animal_manager == null:
		return 0
	_animal_manager.despawn_all()
	var ids: PackedStringArray = _animal_manager.database.get_species_ids()
	var spawned: int = 0
	var cols: int = 4
	for i: int in range(ids.size()):
		if not _animal_manager.can_spawn():
			break
		var col: int = i % cols
		var row: int = int(i / cols)
		var pos := Vector2(-360.0 + float(col) * 240.0, -520.0 + float(row) * 260.0)
		var state: String = CharacterAnimationBuilder.STANDARD_STATES[i % CharacterAnimationBuilder.STANDARD_STATES.size()]
		var entity: AnimalEntity = _animal_manager.spawn_animal(ids[i], pos, state)
		if entity != null:
			_selected_instance_id = entity.instance_id
			spawned += 1
	_refresh_status()
	return spawned


func clear_preview() -> void:
	if _animal_manager != null:
		_animal_manager.despawn_all()
	_selected_instance_id = ""
	_refresh_status()


func _build_debug_panel() -> void:
	_panel = PanelContainer.new()
	_panel.name = "AnimalDebugPreviewPanel"
	_panel.position = Vector2(12.0, 12.0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	var vbox := VBoxContainer.new()
	_panel.add_child(vbox)

	_status_label = Label.new()
	_status_label.text = "Dev Animal Preview (F9)"
	vbox.add_child(_status_label)

	var row1 := HBoxContainer.new()
	vbox.add_child(row1)
	_add_button(row1, "Prev Sp", func() -> void: cycle_species(-1))
	_add_button(row1, "Next Sp", func() -> void: cycle_species(1))
	_add_button(row1, "Spawn", func() -> void: spawn_current_species())

	var row2 := HBoxContainer.new()
	vbox.add_child(row2)
	_add_button(row2, "Next Anim", func() -> void: cycle_animation_state(1))
	_add_button(row2, "Spawn 20", func() -> void: spawn_all_species_grid())
	_add_button(row2, "Clear", func() -> void: clear_preview())

	var row3 := HBoxContainer.new()
	vbox.add_child(row3)
	_add_button(row3, "Anchors", func() -> void:
		if _debug_overlay != null:
			_debug_overlay.set_debug_enabled(not _debug_overlay.show_debug_markers)
	)

	_ui_layer.add_child(_panel)
	_refresh_status()


func _add_button(parent: Control, label_text: String, callback: Callable) -> void:
	var btn := Button.new()
	btn.text = label_text
	btn.pressed.connect(callback)
	parent.add_child(btn)


func _sync_panel_visibility() -> void:
	if _panel != null:
		_panel.visible = OS.is_debug_build() and show_preview_panel


func _refresh_status() -> void:
	if _status_label == null or _animal_manager == null:
		return
	var ids: PackedStringArray = _animal_manager.database.get_species_ids()
	var sp_name: String = ids[_species_index % ids.size()] if not ids.is_empty() else "-"
	var state: String = CharacterAnimationBuilder.STANDARD_STATES[_state_index % CharacterAnimationBuilder.STANDARD_STATES.size()]
	_status_label.text = "Dev Preview | %s | %s | Active: %d/%d | FPS: %d" % [
		sp_name,
		state,
		_animal_manager.get_active_count(),
		_animal_manager.max_capacity,
		Engine.get_frames_per_second(),
	]
