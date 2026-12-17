extends Node

## Centralized scene transition manager.
## Prevents overlapping transitions and validates scene paths before switching.

const BOOT_SCENE_PATH: String = "res://scenes/boot/boot.tscn"
const MAIN_SCENE_PATH: String = "res://scenes/a2/concept_a_slice.tscn"
const LEGACY_MASTER_WORLD_PATH: String = "res://scenes/master_world/master_onsen_world.tscn"
const LEGACY_2D_MAIN_SCENE_PATH: String = "res://scenes/world/main.tscn"

var _is_transitioning: bool = false
var _current_scene_path: String = ""


func _ready() -> void:
	var current_scene: Node = get_tree().current_scene
	if current_scene != null:
		_current_scene_path = current_scene.scene_file_path


func is_transitioning() -> bool:
	return _is_transitioning


func get_current_scene_path() -> String:
	var current_scene: Node = get_tree().current_scene
	if current_scene != null and not current_scene.scene_file_path.is_empty():
		return current_scene.scene_file_path
	return _current_scene_path


func change_scene_deferred(scene_path: String) -> void:
	call_deferred("change_scene", scene_path)


func change_scene(scene_path: String) -> Error:
	if _is_transitioning:
		push_warning("SceneManager: Ignoring scene change while a transition is already in progress.")
		return ERR_BUSY

	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		push_error("SceneManager: Scene does not exist: %s" % scene_path)
		return ERR_FILE_NOT_FOUND

	_is_transitioning = true
	EventBus.scene_change_requested.emit(scene_path)

	var err: Error = get_tree().change_scene_to_file(scene_path)
	_is_transitioning = false

	if err != OK:
		push_error("SceneManager: Failed to change scene to %s (error %d)." % [scene_path, err])
		return err

	_current_scene_path = scene_path
	EventBus.scene_changed.emit(scene_path)
	return OK


func reload_current_scene() -> Error:
	var target: String = get_current_scene_path()
	if target.is_empty():
		return ERR_DOES_NOT_EXIST
	return change_scene(target)
