extends Node3D

## Standalone 3D Sakura preview scene for Yumori Hybrid 3D.
## Showcases SakuraTree3D (WindSway, WindManager speed/strength, GPUParticles3D petals,
## dynamic shadows, Alpha Scissor/Hash toggle, LOD0/LOD1 toggle, collision & NavObstacle).

@export var auto_orbit: bool = false
@export var orbit_speed: float = 0.28

@onready var camera_pivot: Node3D = $CameraPivot
@onready var sakura_tree: SakuraTree3D = $SakuraTree
@onready var wind_manager: WindManager = $WindManager
@onready var hint_label: Label = $PreviewUI/HintLabel

var _dragging: bool = false
var _yaw: float = deg_to_rad(45.0)
var _pitch: float = deg_to_rad(-35.264)


func _ready() -> void:
	if sakura_tree != null and wind_manager != null:
		sakura_tree.bind_wind_manager(wind_manager)
	_apply_camera_angles()
	_refresh_hud()


func _process(delta: float) -> void:
	if auto_orbit and not _dragging:
		_yaw += orbit_speed * delta
		_apply_camera_angles()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
	elif event is InputEventMouseMotion and _dragging:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.008
		_pitch = clampf(_pitch - mm.relative.y * 0.006, deg_to_rad(-65.0), deg_to_rad(-10.0))
		_apply_camera_angles()
	elif event is InputEventKey and event.pressed and not event.echo:
		var ke: InputEventKey = event as InputEventKey
		match ke.keycode:
			KEY_SPACE:
				auto_orbit = not auto_orbit
			KEY_1:
				if wind_manager:
					wind_manager.set_wind_speed(0.5)
					wind_manager.set_wind_strength(0.35)
				_refresh_hud()
			KEY_2:
				if wind_manager:
					wind_manager.set_wind_speed(1.0)
					wind_manager.set_wind_strength(1.0)
				_refresh_hud()
			KEY_3:
				if wind_manager:
					wind_manager.set_wind_speed(1.8)
					wind_manager.set_wind_strength(1.75)
				_refresh_hud()
			KEY_H:
				if sakura_tree:
					sakura_tree.blossom_alpha_mode = (
						SakuraTree3D.AlphaMode.ALPHA_HASH
						if sakura_tree.blossom_alpha_mode == SakuraTree3D.AlphaMode.ALPHA_SCISSOR
						else SakuraTree3D.AlphaMode.ALPHA_SCISSOR
					)
				_refresh_hud()
			KEY_L:
				if sakura_tree:
					sakura_tree.lod_mode = ((sakura_tree.lod_mode + 1) % 3) as SakuraTree3D.LodMode
				_refresh_hud()


func _apply_camera_angles() -> void:
	if camera_pivot != null:
		camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)


func _refresh_hud() -> void:
	if hint_label == null or sakura_tree == null or wind_manager == null:
		return
	var alpha_str: String = "ALPHA_HASH" if sakura_tree.blossom_alpha_mode == SakuraTree3D.AlphaMode.ALPHA_HASH else "ALPHA_SCISSOR"
	var lod_str: String = "LOD%d (%s)" % [sakura_tree.active_lod, ["AUTO", "FORCE0", "FORCE1"][sakura_tree.lod_mode]]
	hint_label.text = (
		"Yumori Sakura 3D — Drag: Orbit | Space: Auto | 1/2/3: Wind | H: Alpha | L: LOD\n"
		+ "Wind: speed=%.2f strength=%.2f | %s | %s" % [wind_manager.wind_speed_scale, wind_manager.base_strength, alpha_str, lod_str]
	)
