extends Node2D

## Root Main Scene foundation.
## Provides structural containers for future Isometric 2.5D world, camera, and UI layers.

@onready var world_root: Node2D = $WorldRoot
@onready var camera_rig: Node2D = $CameraRig
@onready var main_camera: Camera2D = $CameraRig/Camera2D
@onready var ui_layer: CanvasLayer = $UILayer


func _ready() -> void:
	if not GameManager.is_initialized:
		GameManager.initialize_app()
