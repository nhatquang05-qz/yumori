extends SceneTree

const IsoProjection2D := preload("res://prototype_2d/scripts/iso_projection_2d.gd")
const YumoriWorld2D := preload("res://prototype_2d/scripts/world_2d.gd")

## Captures the 8 standardized D5.7.7 views (before or after polish).
## Usage: --script res://prototype_2d/tools/capture_8_views.gd -- --tag=before

const OUT_DIR := "D:/Project/yumori-2d/docs/d577_environment"

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var tag := "before"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tag="):
			tag = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(OUT_DIR)

	var sm := root.get_node_or_null("SceneManager")
	if sm == null:
		quit(1)
		return
	sm.start_resort()
	var waited := 0
	while (current_scene == null or not (current_scene is YumoriWorld2D)) and waited < 300:
		await process_frame
		waited += 1
	if not (current_scene is YumoriWorld2D):
		quit(1)
		return

	var world: YumoriWorld2D = current_scene as YumoriWorld2D
	for _i in range(20):
		await process_frame

	var fac: Dictionary = world._facilities
	var onsen_pos := IsoProjection2D._to_v3(fac.get("main_onsen", {}).get("pos", [-3.0, 0.0, -3.0]))
	var rec_pos := IsoProjection2D._to_v3(fac.get("reception", {}).get("pos", [15.5, 0.0, 19.5]))
	var koi_pos := Vector3(-11.0, 0.0, 6.0)
	if world._manifest.has("landmarks") and world._manifest["landmarks"].has("koi_pond"):
		koi_pos = IsoProjection2D._to_v3(world._manifest["landmarks"]["koi_pond"])
	else:
		for sd: Dictionary in world._manifest.get("sprites", []):
			if str(sd.get("tex", "")).contains("koi_pond"):
				koi_pos = IsoProjection2D._to_v3(sd.get("pos", [-11.0, 0.0, 6.0]))
				break

	var views := [
		{"id": "01_overview",          "pos": Vector3(4.0, 0.0, 4.0),       "ortho": 34.0,   "time": 0.35},
		{"id": "02_bridge_close",      "pos": Vector3(13.435, 0.0, 13.435), "ortho": 11.5,   "time": 0.35},
		{"id": "03_river_banks",       "pos": Vector3(11.0, 0.0, 15.8),     "ortho": 15.5,   "time": 0.35},
		{"id": "04_reception",         "pos": rec_pos,                      "ortho": 15.0,   "time": 0.35},
		{"id": "05_onsen",             "pos": onsen_pos,                    "ortho": 16.5,   "time": 0.35},
		{"id": "06_koi_pond",          "pos": koi_pos,                      "ortho": 12.0,   "time": 0.35},
		{"id": "07_forest_foreground", "pos": Vector3(17.5, 0.0, 22.5),     "ortho": 24.0,   "time": 0.35},
		{"id": "08_night",             "pos": Vector3(16.77, 0.0, 16.77),   "ortho": 26.875, "time": 0.88},
	]

	for v: Dictionary in views:
		world.set("auto_advance_time", false)
		world.set_time_normalized(float(v["time"]))
		world.camera_rig.focus_world_position(v["pos"] as Vector3, true)
		world.camera_rig.zoom_to_size(float(v["ortho"]), true)
		for _f in range(8):
			await RenderingServer.frame_post_draw
		var path := "%s/%s_%s.png" % [OUT_DIR, str(v["id"]), tag]
		root.get_texture().get_image().save_png(path)
		print("VIEW_OK ", path)

	quit(0)
