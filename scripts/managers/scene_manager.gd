extends Node

## Centralized scene transition manager.
## Prevents overlapping transitions and validates scene paths before switching.

const BOOT_SCENE_PATH: String = "res://scenes/boot/boot.tscn"
const MAIN_SCENE_PATH: String = "res://scenes/a2/concept_a_slice.tscn"
const LEGACY_MASTER_WORLD_PATH: String = "res://scenes/master_world/master_onsen_world.tscn"
const LEGACY_2D_MAIN_SCENE_PATH: String = "res://scenes/world/main.tscn"
const Loading := preload("res://scripts/core/resort_loading.gd")

var _is_transitioning: bool = false
var _current_scene_path: String = ""
var _loading: Loading


func start_resort() -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	if not is_instance_valid(_loading):
		_loading = Loading.new()
		add_child(_loading)
		_loading.retry.connect(start_resort)
	_loading.stage(3, "Đọc tiến trình")
	await RenderingServer.frame_post_draw
	if not GameManager.is_initialized:
		GameManager.initialize_app()
	EventBus.scene_change_requested.emit(MAIN_SCENE_PATH)
	_loading.stage(10, "Tải tài nguyên")
	if ResourceLoader.load_threaded_request(MAIN_SCENE_PATH, "PackedScene", true) != OK:
		_load_failed()
		return
	var progress := []
	var warm := _request_art()
	var textures: Array[Resource] = []
	var total := maxi(1, warm.size())
	while true:
		var state := ResourceLoader.load_threaded_get_status(MAIN_SCENE_PATH, progress)
		# Finish outstanding art requests even on failure so retry can start cleanly.
		for i in range(warm.size() - 1, -1, -1):
			var path := warm[i]
			var status := ResourceLoader.load_threaded_get_status(path)
			if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				textures.append(ResourceLoader.load_threaded_get(path))
			warm.remove_at(i)
		if warm.is_empty():
			if state == ResourceLoader.THREAD_LOAD_LOADED:
				break
			if state != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				_load_failed()
				return
		var scene_fraction := float(progress[0]) if not progress.is_empty() else 0.0
		_loading.bar.value = maxf(_loading.bar.value, 10 + scene_fraction * 40 + 20 * (1.0 - float(warm.size()) / total))
		await get_tree().process_frame
	var packed := ResourceLoader.load_threaded_get(MAIN_SCENE_PATH) as PackedScene
	if packed == null or not packed.can_instantiate():
		_load_failed()
		return
	_loading.stage(72, "Dựng khu nghỉ dưỡng")
	await RenderingServer.frame_post_draw
	if get_tree().change_scene_to_packed(packed) != OK:
		_load_failed()
		return
	_current_scene_path = MAIN_SCENE_PATH
	EventBus.scene_changed.emit(MAIN_SCENE_PATH)
	while get_tree().current_scene == null:
		await get_tree().process_frame
	var world := get_tree().current_scene as Node3D
	textures.clear()
	_loading.stage(94, "Chuẩn bị đón khách")
	while is_instance_valid(world) and NavigationServer3D.map_get_iteration_id(world.get_world_3d().navigation_map) == 0:
		await get_tree().physics_frame
	_loading.bar.value = 100
	await RenderingServer.frame_post_draw
	_loading.hide()
	_loading.queue_free()
	_loading = null
	_is_transitioning = false


func _request_art() -> Array[String]:
	# These cards are created dynamically, so the PackedScene cannot prefetch them.
	var pending: Array[String] = []
	for folder: String in ["terrain", "onsen", "ramen", "nature", "a22", "village", "bridge", "garden", "building", "staff", "props", "water"]:
		var base := "res://assets/concept_a/" + folder + "/"
		for file in DirAccess.get_files_at(base):
			if not file.ends_with(".png.import"):
				continue
			var path: String = base + file.trim_suffix(".import")
			_request_texture(path, pending)
	# The first arrival wave uses the manifest order. Keep the normal fallback
	# for species that are still locked or substituted by the spawner.
	for species in GuestAnimationManifest.get_all_species_ids().slice(0, 7):
		for action in GuestAnimationManifest.REQUIRED_GUEST_ACTIONS:
			var entry := GuestAnimationManifest.get_animation_entry(species, action)
			_request_texture(entry.get("texture_path", ""), pending)
	return pending


func _request_texture(path: String, pending: Array[String]) -> void:
	if path.is_empty() or ResourceLoader.has_cached(path):
		return
	if ResourceLoader.load_threaded_request(path, "Texture2D") == OK:
		pending.append(path)


func _load_failed() -> void:
	_is_transitioning = false
	_loading.failed()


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
