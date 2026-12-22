extends SceneTree

const IsoProjection2D := preload("res://prototype_2d/scripts/iso_projection_2d.gd")
const YumoriWorld2D := preload("res://prototype_2d/scripts/world_2d.gd")

## Captures all required D5.7.7.2 visual evidence screenshots into docs/d5772_navigation/.

const OUT_DIR := "D:/Project/yumori-2d/docs/d5772_navigation"

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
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
	world.set("auto_advance_time", false)
	world.set_time_normalized(0.35)
	for _i in range(15):
		await process_frame

	# Advance simulation 18s so guests naturally walk around, queue, cross bridges, and use facilities!
	world.set_guest_count(15, 575)
	for _t in range(360):
		world.spatial_hash.clear()
		for g in world.get_guests():
			world.spatial_hash.insert(g, g.world_pos)
		for b in world.get_bridges():
			b.tick(0.05)
		for g in world.get_guests():
			g.tick(0.05)

	var fac: Dictionary = world._facilities
	var rec_pos := IsoProjection2D._to_v3(fac.get("reception", {}).get("pos", [21.2, 0.0, 21.2]))
	var onsen_pos := IsoProjection2D._to_v3(fac.get("main_onsen", {}).get("pos", [-3.5, 0.0, -0.7]))
	var ramen_pos := IsoProjection2D._to_v3(fac.get("food_stall", {}).get("pos", [-8.5, 0.0, 15.6]))
	var f2_pos := IsoProjection2D._to_v3(fac.get("food_stall_2", {}).get("pos", [-2.1, 0.0, 9.9]))

	var shots := [
		{"name": "01_bridge_main_close", "pos": Vector3(13.435, 0.0, 13.435), "ortho": 11.5},
		{"name": "02_bridge_east_close", "pos": Vector3(-4.2426, 0.0, -14.1421), "ortho": 11.5},
		{"name": "03_reception_queue",   "pos": rec_pos, "ortho": 14.5},
		{"name": "04_onsen_bath",        "pos": onsen_pos, "ortho": 15.5},
		{"name": "05_dining_ramen",      "pos": ramen_pos, "ortho": 14.0},
		{"name": "06_crowd_15",          "pos": Vector3(8.0, 0.0, 10.0), "ortho": 30.0},
		{"name": "08_dynamic_before",    "pos": f2_pos, "ortho": 16.0},
	]
	for s: Dictionary in shots:
		world.camera_rig.focus_world_position(s["pos"] as Vector3, true)
		world.camera_rig.zoom_to_size(float(s["ortho"]), true)
		for _f in range(6):
			await RenderingServer.frame_post_draw
		var p := "%s/%s.png" % [OUT_DIR, str(s["name"])]
		root.get_texture().get_image().save_png(p)
		print("SHOT_5772 ", p)

	# Dynamic build shot
	world.build_facility_dynamic("food_stall_2")
	for _t in range(40):
		for g in world.get_guests():
			g.tick(0.05)
	world.camera_rig.focus_world_position(f2_pos, true)
	world.camera_rig.zoom_to_size(16.0, true)
	for _f in range(6):
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT_DIR + "/09_dynamic_after.png")
	print("SHOT_5772 ", OUT_DIR + "/09_dynamic_after.png")

	# 30-guest crowd shot
	world.set_guest_count(30, 775)
	for _t in range(240):
		world.spatial_hash.clear()
		for g in world.get_guests():
			world.spatial_hash.insert(g, g.world_pos)
		for b in world.get_bridges():
			b.tick(0.05)
		for g in world.get_guests():
			g.tick(0.05)
	world.camera_rig.focus_world_position(Vector3(8.0, 0.0, 10.0), true)
	world.camera_rig.zoom_to_size(30.0, true)
	for _f in range(6):
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT_DIR + "/07_crowd_30.png")
	print("SHOT_5772 ", OUT_DIR + "/07_crowd_30.png")

	quit(0)
