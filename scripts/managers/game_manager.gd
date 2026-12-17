extends Node

## Top-level application lifecycle manager for Yumori.
## Coordinates boot initialization, pause state, and Android lifecycle notifications.

enum AppState {
	BOOTING,
	READY,
	PAUSED,
}

var app_state: AppState = AppState.BOOTING
var is_initialized: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func initialize_app() -> void:
	if is_initialized:
		return

	var save_data: Dictionary = SaveManager.load_game()
	var settings: Dictionary = save_data.get("settings", {})
	if settings.has("audio") and settings["audio"] is Dictionary:
		AudioManager.apply_settings(settings["audio"])

	var econ: Node = get_tree().get_root().get_node_or_null("EconomyManager")
	if econ != null and econ.has_method("load_from_save"):
		econ.call("load_from_save", save_data)

	is_initialized = true
	app_state = AppState.READY
	EventBus.app_initialized.emit()


func set_paused(paused: bool) -> void:
	if not is_initialized:
		return
	if get_tree().paused == paused:
		return

	get_tree().paused = paused
	app_state = AppState.PAUSED if paused else AppState.READY
	EventBus.app_paused.emit(paused)


func save_current_state() -> bool:
	if not is_initialized:
		return false

	var settings: Dictionary = SaveManager.get_section("settings")
	settings["audio"] = AudioManager.export_settings()
	SaveManager.set_section("settings", settings)

	var econ: Node = get_tree().get_root().get_node_or_null("EconomyManager")
	if econ != null and econ.has_method("export_save_data"):
		var state: Dictionary = SaveManager.get_section("state")
		state["economy"] = econ.call("export_save_data")
		SaveManager.set_section("state", state)

	return SaveManager.save_game()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			save_current_state()
			EventBus.app_paused.emit(true)
		NOTIFICATION_APPLICATION_RESUMED:
			EventBus.app_paused.emit(false)
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			EventBus.app_focus_changed.emit(false)
		NOTIFICATION_APPLICATION_FOCUS_IN:
			EventBus.app_focus_changed.emit(true)
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_WM_GO_BACK_REQUEST:
			save_current_state()
