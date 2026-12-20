extends Node

func _ready() -> void:
	SceneManager.start_resort.call_deferred()
