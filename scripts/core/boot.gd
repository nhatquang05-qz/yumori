extends Node

## Entry boot scene controller.
## Initializes core managers and transitions to the main scene.


func _ready() -> void:
	GameManager.initialize_app()
	SceneManager.change_scene_deferred(SceneManager.MAIN_SCENE_PATH)
