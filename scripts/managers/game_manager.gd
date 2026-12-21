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
var _closing := false
var sakura := preload("res://scripts/managers/garden_sakura.gd").new()
var _saving := false
var vip := preload("res://scripts/managers/vip_visitors.gd").new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	# Never let the engine quit after the HUD consumes a Back notification.
	get_tree().set_quit_on_go_back(false)
	vip.setup(get_tree().root)


func initialize_app() -> void:
	if is_initialized:
		return

	var save_data: Dictionary = SaveManager.load_game()
	sakura.setup(self, save_data.get("state", {}).get("garden_sakura", {}))
	var bal_ver: String = SaveManager.get_balance_version_from_data(save_data)
	var settings: Dictionary = save_data.get("settings", {})
	var root: Window = get_tree().get_root()
	var set_mgr: Node = root.get_node_or_null("SettingsManager")
	if settings.has("audio") and settings["audio"] is Dictionary:
		AudioManager.apply_settings(settings["audio"])
	if set_mgr != null:
		if set_mgr.has_method("sync_from_audio_manager"):
			set_mgr.call("sync_from_audio_manager")
		if settings.has("preferences") and settings["preferences"] is Dictionary:
			if set_mgr.has_method("apply_non_audio_preferences"):
				set_mgr.call("apply_non_audio_preferences", settings["preferences"])
			else:
				set_mgr.call("apply_settings", settings["preferences"])

	# Apply active balance rule-set (D3-v1 for new saves, legacy for existing saves) BEFORE loading state/offline/HUD!
	for bal_mgr_name: String in [
		"EconomyManager",
		"BuildingManager",
		"ResortProgressionManager",
		"StaffManager",
		"OfflineProgressManager",
	]:
		var bmgr: Node = root.get_node_or_null(bal_mgr_name)
		if bmgr != null and bmgr.has_method("apply_balance_version"):
			bmgr.call("apply_balance_version", bal_ver)

	# Load core gameplay managers in strict dependency order
	for mgr_name: String in [
		"EconomyManager",
		"BuildingManager",
		"ResortProgressionManager",
		"StaffManager",
		"AnimalCollectionManager",
		"ShopManager",
		"QuestManager",
		"OfflineProgressManager",
		"TutorialManager",
		"BuffManager",
		"AttendanceManager",
	]:
		var mgr: Node = root.get_node_or_null(mgr_name)
		if mgr != null and mgr.has_method("load_from_save"):
			mgr.call("load_from_save", save_data)

	vip.load_state(save_data.get("state", {}).get("vip", {}))
	var off_mgr: Node = root.get_node_or_null("OfflineProgressManager")
	if off_mgr != null and off_mgr.has_method("evaluate_offline_progress"):
		off_mgr.call("evaluate_offline_progress")

	is_initialized = true
	QuestManager.refresh_week()
	QuestManager.sync_achievements()
	if sakura.enabled and sakura.project({"quests": QuestManager.export_save_data(), "vip": vip.export_state()}, {}) != sakura.state:
		save_current_state()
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


func save_current_state(op: Dictionary = {}) -> bool:
	# Ignore late settings commits and lifecycle saves during the audio drain.
	if _closing:
		return false
	return _save_current_state(op)


func _save_current_state(op: Dictionary = {}) -> bool:
	if _saving or not is_initialized or not sakura.can_stage(op, SaveManager.get_section("state")):
		return false
	_saving = true
	var ok := _write_state(op)
	_saving = false
	return ok


func _write_state(op: Dictionary) -> bool:
	var root: Window = get_tree().get_root()
	var previous := SaveManager.get_data().duplicate(true)
	var settings: Dictionary = SaveManager.get_section("settings")
	settings["audio"] = AudioManager.export_settings()
	var set_mgr: Node = root.get_node_or_null("SettingsManager")
	if set_mgr != null:
		if set_mgr.has_method("export_preferences_only"):
			settings["preferences"] = set_mgr.call("export_preferences_only")
		elif set_mgr.has_method("export_settings"):
			settings["preferences"] = set_mgr.call("export_settings")
	SaveManager.set_section("settings", settings)

	var state: Dictionary = SaveManager.get_section("state")
	state["building_upgrade_actions"] = BuildingManager.upgrade_actions
	state["vip"] = vip.export_state()
	state["quests"] = QuestManager.export_save_data(true)
	var mapping: Dictionary = {
		"EconomyManager": "economy",
		"BuildingManager": "buildings",
		"ResortProgressionManager": "progression",
		"OfflineProgressManager": "offline",
		"AnimalCollectionManager": "collection",
		"StaffManager": "staff",
		"TutorialManager": "tutorial",
		"BuffManager": "buffs",
		"ShopManager": "shop",
		"AttendanceManager": "attendance",
	}
	for mgr_name: String in mapping.keys():
		var mgr: Node = root.get_node_or_null(mgr_name)
		if mgr != null and mgr.has_method("export_save_data"):
			state[str(mapping[mgr_name])] = mgr.call("export_save_data")
	if sakura.enabled:
		state.garden_sakura = sakura.project(state, op)
	SaveManager.set_section("state", state)

	if SaveManager.save_game():
		if sakura.enabled:
			sakura.committed(state.garden_sakura)
		vip.saved()
		return true
	# Discard staged sections too, so a later writer cannot persist a rejected claim.
	var staged := SaveManager.get_data()
	staged.clear()
	staged.merge(previous)
	return false


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			save_current_state({"collect_all": true} if sakura.enabled else {})
			EventBus.app_paused.emit(true)
		NOTIFICATION_APPLICATION_RESUMED:
			EventBus.app_paused.emit(false)
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			EventBus.app_focus_changed.emit(false)
		NOTIFICATION_APPLICATION_FOCUS_IN:
			EventBus.app_focus_changed.emit(true)
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if _closing:
				return
			for hud in get_tree().get_nodes_in_group(&"yumori_hud"):
				if not hud.is_queued_for_deletion() and hud.visible and hud.consume_back():
					return
			request_shutdown()
		NOTIFICATION_WM_CLOSE_REQUEST:
			request_shutdown()


func request_shutdown(exit_code: int = 0) -> void:
	if _closing:
		return
	_closing = true
	_save_current_state({"collect_all": true} if sakura.enabled else {})
	get_tree().paused = true
	await AudioManager.finish_shutdown()
	get_tree().quit(exit_code)
