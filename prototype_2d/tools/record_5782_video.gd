extends SceneTree

## Records a 60-second (1800 frames @ 30 FPS) close-up PC gameplay video for D5.7.8.2:
## 0-20s: Tea House (real guests walking in, sitting on cushions, drinking tea, leaving)
## 20-40s: Ramen Restaurant (real guests sitting on stools, eating ramen, Cat Chef behind counter)
## 40-60s: Private Bath & Terrace Stairs / Retaining Wall

const DT := 1.0 / 30.0
const TOTAL_FRAMES := 1800

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: PackedScene = load("res://prototype_2d/scenes/world_2d.tscn")
	var world = scene.instantiate()
	root.add_child(world)
	world.auto_advance_time = false
	world.set_time_normalized(0.38)
	if world.yumori_ui != null:
		world.yumori_ui.visible = false
	world.set_guest_count(10, 57829)
	for _i in range(3):
		await process_frame

	var tea_pos := _v3(world._facilities["tea_house"]["pos"]) + Vector3(0.2, 0.0, 0.2)
	var ramen_pos := _v3(world._facilities["food_stall"]["pos"]) + Vector3(0.4, 0.0, 0.4)
	var bath_pos := _v3(world._facilities["private_bath"]["pos"]) + Vector3(0.0, 0.0, 0.2)

	for f in range(TOTAL_FRAMES):
		var target_bid := "tea_house"
		if f < 600:
			_cam(world, tea_pos, 7.6)
			target_bid = "tea_house"
		elif f < 1200:
			_cam(world, ramen_pos, 7.9)
			target_bid = "food_stall"
		else:
			_cam(world, bath_pos, 8.2)
			target_bid = "private_bath"
		for g in world.get_guests():
			if g.state == g.State.IDLE and g._target_facility_id.is_empty():
				g.journey_stage = g.JourneyStage.PRIMARY_ACTIVITY
				g._try_book_and_walk_to_facility([target_bid] as Array[String])
		world._process(DT)
		await process_frame
	print("D5782_VIDEO_DONE frames=%d" % TOTAL_FRAMES)
	quit(0)

func _cam(world, wp: Vector3, ortho_sz: float) -> void:
	world.camera_rig._rig_pos = wp
	world.camera_rig._target_rig_pos = wp
	world.camera_rig._current_ortho_size = ortho_sz
	world.camera_rig._target_ortho_size = ortho_sz
	world.camera_rig._focus_duration = 0.0
	world.camera_rig._sync_camera_transform()

static func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))
