extends Node

## Centralized scene transition manager.
## Prevents overlapping transitions and validates scene paths before switching.

const BOOT_SCENE_PATH: String = "res://scenes/boot/boot.tscn"
const MAIN_SCENE_PATH: String = "res://prototype_2d/scenes/world_2d.tscn"
const LEGACY_MASTER_WORLD_PATH: String = "res://scenes/master_world/master_onsen_world.tscn"
const LEGACY_2D_MAIN_SCENE_PATH: String = "res://scenes/world/main.tscn"
const Loading := preload("res://scripts/core/resort_loading.gd")

# Dynamic cards retained by the world after _ready (A2.10.2, all facilities).
# Paths are relative to assets/concept_a. No runtime dependency on .import listings.
const STARTUP_ART := {
	"a22": [
		"bank_buttercup", "bank_driftwood", "bank_iris", "bank_moss_pair", "bank_pebbles", "bank_root_rock",
		"bank_slate", "edge_azalea", "edge_bamboo", "edge_cedars", "edge_cliff", "edge_gold",
		"edge_maple", "edge_pine", "edge_sakura", "onsen_firewood", "onsen_geta", "onsen_lantern",
		"onsen_screen", "onsen_spout", "onsen_towels", "onsen_wash", "onsen_yuzu",
	],
	"bridge": [
		"bridge_abutments", "bridge_rail_far", "bridge_rail_near", "bridge_wood_deck",
	],
	"building": [
		"basket", "building_sliding_door", "entry_frame", "lantern_hanging", "maple_canopy", "maple_trunk",
		"noren_onsen", "noren_red", "noren_sakura", "private_tub", "reception_desk", "reception_roof",
		"shelves",
	],
	"garden": [
		"bamboo_fence", "bucket", "cushion", "koi", "noren_flap_01", "noren_flap_02", "noren_flap_03",
		"noren_flap_04", "notice_board", "pine", "towel", "wind_chime", "yuzu",
	],
	"nature": [
		"bamboo_leaves", "bamboo_stems", "sakura_branch", "sakura_canopy_back", "sakura_canopy_front",
		"sakura_trunk",
	],
	"onsen": [
		"bath_rim_back", "bath_rim_front", "bath_spout_bamboo", "bath_surface_mask", "bath_surface",
	],
	"props": [
		"prop_mill_grain", "prop_mill_mallet", "prop_mill_oiler", "prop_mill_paddle", "prop_mill_pegs",
		"prop_mill_toolbox", "prop_onsen_linen_bin", "prop_onsen_locker_key", "prop_onsen_seal",
		"prop_onsen_soap", "prop_onsen_ticket", "prop_onsen_towel_basket", "prop_ramen_chopsticks",
		"prop_ramen_clear_tray", "prop_ramen_condiments", "prop_ramen_spoon", "prop_shop_bag",
		"prop_shop_box", "prop_shop_display", "prop_shop_ema", "prop_shop_furoshiki", "prop_shop_omamori",
		"prop_spa_bolster", "prop_spa_futon", "prop_spa_mat", "prop_spa_oil", "prop_spa_pillow",
		"prop_spa_quilt", "prop_tea_canister", "prop_tea_matcha", "prop_tea_scoop", "prop_tea_wagashi",
		"prop_tea_whisk",
	],
	"ramen": [
		"ramen_back_wall_shelves", "ramen_counter_front", "ramen_floor", "ramen_posts_roof",
		"ramen_prep_bench", "ramen_stool", "ramen_stove_hearth", "service_table",
	],
	"staff": [
		"chr_staff_bear_spa_clean", "chr_staff_bear_spa_idle", "chr_staff_bear_spa_massage",
		"chr_staff_bear_spa_towel", "chr_staff_bear_spa_walk", "chr_staff_bear_tea_bow",
		"chr_staff_bear_tea_brew", "chr_staff_bear_tea_clear", "chr_staff_bear_tea_give",
		"chr_staff_bear_tea_idle", "chr_staff_bear_tea_pour", "chr_staff_cat_ramen_clear",
		"chr_staff_cat_ramen_idle", "chr_staff_cat_ramen_pass", "chr_staff_cat_ramen_wipe",
		"chr_staff_otter_handover", "chr_staff_otter_idle", "chr_staff_otter_mill_idle",
		"chr_staff_otter_mill_inspect", "chr_staff_otter_mill_oil", "chr_staff_otter_mill_repair",
		"chr_staff_otter_mill_walk", "chr_staff_otter_shrine_bow", "chr_staff_otter_shrine_give",
		"chr_staff_otter_shrine_idle", "chr_staff_otter_shrine_walk", "chr_staff_otter_shrine_wrap",
		"chr_staff_rabbit_care", "chr_staff_rabbit_clean", "chr_staff_rabbit_idle",
		"chr_staff_rabbit_inn_bed", "chr_staff_rabbit_inn_idle", "chr_staff_rabbit_inn_linen",
		"chr_staff_rabbit_inn_pillow", "chr_staff_rabbit_inn_walk", "chr_staff_rabbit_prepare",
		"chr_staff_rabbit_spa_clean", "chr_staff_rabbit_spa_idle", "chr_staff_rabbit_spa_massage",
		"chr_staff_rabbit_spa_towel", "chr_staff_rabbit_spa_walk", "chr_staff_rabbit_walk",
		"chr_staff_tanuki_shop_bow", "chr_staff_tanuki_shop_give", "chr_staff_tanuki_shop_idle",
		"chr_staff_tanuki_shop_walk", "chr_staff_tanuki_shop_wrap",
	],
	"terrain": [
		"azalea", "grass_patch", "lawn", "moss_rock", "sand", "steam", "steps", "stream_bed",
		"stream_glints",
	],
	"village": [
		"bathhouse", "bench", "koi_pond", "mill_house", "mill_wheel", "reception", "ryokan", "shrine",
		"stone_lantern", "tea_pavilion_floor", "tea_pavilion_posts_roof", "torii",
	],
	"water": [
		"bank_fern", "falls_rocks_static", "falls_sheet", "falls_spray", "foam", "mist", "ripple",
		"tea_stream",
	],
}
const MAX_ART_REQUESTS := 48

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
	var bench := get_node_or_null("/root/MeasureAB")
	if bench != null and bench.has_method("apply_pre_world_fixture"):
		bench.call("apply_pre_world_fixture")
	EventBus.scene_change_requested.emit(MAIN_SCENE_PATH)
	_loading.stage(10, "Tải tài nguyên")
	if ResourceLoader.load_threaded_request(MAIN_SCENE_PATH, "PackedScene", true) != OK:
		_load_failed()
		return
	var progress := []
	var warm := _startup_paths()
	var active: Array[String] = []
	var textures: Array[Resource] = []
	var total := maxi(1, warm.size())
	while true:
		var state := ResourceLoader.load_threaded_get_status(MAIN_SCENE_PATH, progress)
		# Finish outstanding art requests even on failure so retry can start cleanly.
		for i in range(active.size() - 1, -1, -1):
			var path := active[i]
			var status := ResourceLoader.load_threaded_get_status(path)
			if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			var texture := ResourceLoader.load_threaded_get(path)
			if texture:
				textures.append(texture)
			active.remove_at(i)
		while not warm.is_empty() and active.size() < MAX_ART_REQUESTS:
			var path: String = warm.pop_back()
			if not ResourceLoader.has_cached(path) and ResourceLoader.load_threaded_request(path, "Texture2D") == OK:
				active.append(path)
		if warm.is_empty() and active.is_empty():
			if state == ResourceLoader.THREAD_LOAD_LOADED:
				break
			if state != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				_load_failed()
				return
		var scene_fraction := float(progress[0]) if not progress.is_empty() else 0.0
		var remaining := warm.size() + active.size()
		_loading.bar.value = maxf(_loading.bar.value, 10 + scene_fraction * 40 + 20 * (1.0 - float(remaining) / total))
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
	var world := get_tree().current_scene
	textures.clear()
	_loading.stage(94, "Chuẩn bị đón khách")
	if world is Node3D:
		while is_instance_valid(world) and NavigationServer3D.map_get_iteration_id((world as Node3D).get_world_3d().navigation_map) == 0:
			await get_tree().physics_frame
	else:
		await get_tree().process_frame
	if bench != null and bench.has_method("setup") and is_instance_valid(world):
		bench.call("setup", world)
	_loading.bar.value = 100
	await RenderingServer.frame_post_draw
	_loading.hide()
	_loading.queue_free()
	_loading = null
	_is_transitioning = false


func _startup_paths() -> Array[String]:
	# These cards are created dynamically, so the PackedScene cannot prefetch them.
	var pending: Array[String] = []
	for folder: String in STARTUP_ART:
		for file: String in STARTUP_ART[folder]:
			pending.append("res://assets/concept_a/%s/%s.png" % [folder, file])
	# The first arrival wave uses the manifest order. Keep the normal fallback
	# for species that are still locked or substituted by the spawner.
	for species in GuestAnimationManifest.get_all_species_ids().slice(0, 7):
		for action in GuestAnimationManifest.REQUIRED_GUEST_ACTIONS:
			var entry := GuestAnimationManifest.get_animation_entry(species, action)
			var path: String = entry.get("texture_path", "")
			if not path.is_empty() and path not in pending:
				pending.append(path)
	return pending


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
