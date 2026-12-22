extends Node

## Isolated A/B Benchmark & Fixture Controller for Yumori D5.7.6 (2D & 3D compatible).
## - Isolates SaveManager to a dedicated fake save directory (never touches R2 save)
## - Disables real ads / IAP / sync
## - Applies deterministic level-3, seed-575, time-0.35, 7-guest fixture
## - Emits Y575 HUD / ready / stat logs compatible with SurfaceFlinger session.py

var w: Node = null
var mode: String = "B"
var cam_mode: String = "B"
var start_ms: int = 0
var frames: int = 0
var calls: int = 0
var points: int = 0
var process_ms: float = 0.0
var physics_ms: float = 0.0
var _active: bool = false


func _ready() -> void:
	# Isolate save directory BEFORE GameManager.initialize_app() runs!
	var save_mgr := get_node_or_null("/root/SaveManager")
	if save_mgr != null:
		save_mgr.save_dir_path = "user://ab2d_saves"
		save_mgr.save_file_path = "user://ab2d_saves/save_data.json"
		save_mgr.backup_file_path = "user://ab2d_saves/save_data.bak"
		save_mgr.temp_file_path = "user://ab2d_saves/save_data.tmp"

	# Ensure real ads stay disabled
	var ads := get_node_or_null("/root/RewardedAdsManager")
	if ads != null and ads.has_method("set_provider"):
		ads.call("set_provider", null)


func apply_pre_world_fixture() -> void:
	var prog := get_node_or_null("/root/ResortProgressionManager")
	if prog != null:
		prog.resort_level = 3
	var tut := get_node_or_null("/root/TutorialManager")
	if tut != null and tut.has_method("skip_tutorial"):
		tut.call("skip_tutorial")
	var set_mgr := get_node_or_null("/root/SettingsManager")
	if set_mgr != null:
		set_mgr.graphics_quality = "HIGH"
		Engine.max_fps = 60
		OS.low_processor_usage_mode = false


func setup(world: Node) -> void:
	w = world
	_active = true
	if w.has_method("set_time_normalized"):
		w.set("auto_advance_time", false)
		w.call("set_time_normalized", 0.35)
	elif w.get("env_3d") != null:
		w.env_3d.auto_advance_time = false
		w.env_3d.set_time_normalized(0.35)

	var guest_count: int = 0
	if w.has_method("get_active_guest_count"):
		guest_count = int(w.call("get_active_guest_count"))
	elif w.get("guest_spawner") != null:
		guest_count = int(w.guest_spawner.get_active_guest_count())

	var is_2d := w is Node2D
	var cam_info := ""
	if is_2d and w.get("camera_rig") != null:
		cam_info = "2D pos=%s ortho=%.3f" % [str(w.camera_rig.get_rig_world_pos()), float(w.camera_rig.get_ortho_size())]
	elif w.get("camera_rig") != null and w.camera_rig.camera != null:
		cam_info = str(w.camera_rig.camera.global_transform)

	print("Y575 HUD ms=%d guests=%d renderer=%s vsync=%d limit=%d low=%s quality=%s size=%s mode_2d=%s disable_3d=%s camera=%s" % [
		Time.get_ticks_msec(),
		guest_count,
		RenderingServer.get_current_rendering_method(),
		DisplayServer.window_get_vsync_mode(),
		Engine.max_fps,
		str(OS.low_processor_usage_mode),
		str(get_node("/root/SettingsManager").graphics_quality),
		str(DisplayServer.window_get_size()),
		str(is_2d),
		str(get_viewport().disable_3d),
		cam_info,
	])
	print("Y575 ready ms=%d" % Time.get_ticks_msec())
	start_ms = Time.get_ticks_msec()
	frames = 0
	calls = 0
	points = 0
	process_ms = 0.0
	physics_ms = 0.0


func _input(e: InputEvent) -> void:
	if not _active or not is_instance_valid(w):
		return
	if e is InputEventScreenTouch and e.pressed:
		_check_strip_touch(e.position)
	elif e is InputEventKey and e.pressed and not e.echo:
		var k := OS.get_keycode_string((e as InputEventKey).keycode).to_upper()
		if k in ["B", "Q", "N", "Z", "X"]:
			_apply_cam_flag(k)


func _check_strip_touch(pos: Vector2) -> void:
	var vp := get_viewport().get_visible_rect().size
	if vp.y <= 0.0 or pos.y / vp.y > 0.047:
		return
	var codes := "BFPLHMKCWVOITUSAEJQNZXYD"
	var idx := clampi(int((pos.x / maxf(vp.x, 1.0)) * float(codes.length())), 0, codes.length() - 1)
	var code := codes.substr(idx, 1)
	if code in ["B", "Q", "N", "Z", "X"]:
		_apply_cam_flag(code)
	elif code == "F" and w.has_method("set_guest_count"):
		w.call("set_guest_count", 15, 575)
		print("Y5772 guests=15")
	elif code == "P" and w.has_method("set_guest_count"):
		w.call("set_guest_count", 30, 575)
		print("Y5772 guests=30")
	elif code == "L":
		_start_placement_bench_mode()
	elif code == "H":
		_start_stress_30_50_bench_mode()


func _start_placement_bench_mode() -> void:
	if not is_instance_valid(w) or w.get("decor_manager") == null or w.get("yumori_ui") == null:
		return
	var dm = w.decor_manager
	var sk: String = dm.grant_inventory_copy("sakura", "bench_prev_%d" % Time.get_ticks_msec())
	if w.yumori_ui.has_method("_open_garden"):
		w.yumori_ui.call("_open_garden", "sakura", "", sk, false)
	print("Y578 placement_mode=true")


func _start_stress_30_50_bench_mode() -> void:
	if not is_instance_valid(w) or w.get("decor_manager") == null:
		return
	var rp := get_node_or_null("/root/ResortProgressionManager")
	if rp != null and rp.has_method("unlock_zone"):
		for z in ["zone_center", "zone_south", "zone_southwest", "zone_southeast", "zone_east", "zone_west", "zone_northeast", "zone_northwest"]:
			rp.call("unlock_zone", z)
	var dm = w.decor_manager
	var ids: Array[String] = ["bonsai", "stone_lantern", "tanuki", "hydrangea", "parasol", "bench", "tea_table", "picnic", "sakura", "maple"]
	var need: int = maxi(0, 50 - int(dm.records.size()))
	var placed := 0
	for uy in range(-30, 34, 3):
		for ux in range(-22, 22, 3):
			if placed >= need:
				break
			var did := ids[placed % ids.size()]
			var wp: Vector3 = dm.layout.ground(Vector2(float(ux), float(uy)))
			var r: Dictionary = dm.validate_placement(did, wp, "", false)
			if bool(r.get("valid", false)):
				var sk: String = dm.grant_inventory_copy(did, "b50_%d_%d" % [placed, Time.get_ticks_msec()])
				dm.start_placement_preview(did, "", sk)
				dm.update_preview_world_pos(wp)
				if not str(dm.confirm_preview_at(wp)).is_empty():
					placed += 1
				else:
					dm.cancel_preview()
		if placed >= need:
			break
	if w.has_method("set_guest_count"):
		w.call("set_guest_count", 30, 578)
	print("Y578 stress guests=30 decor=%d" % int(dm.records.size()))


func _apply_cam_flag(code: String) -> void:
	cam_mode = code
	if not is_instance_valid(w) or w.get("camera_rig") == null:
		return
	var rig = w.camera_rig
	match code:
		"B":
			# Default bridge view + daylight 0.35
			if w.has_method("set_time_normalized"):
				w.call("set_time_normalized", 0.35)
			elif w.get("env_3d") != null:
				w.env_3d.set_time_normalized(0.35)
			rig.focus_world_position(Vector3(16.77, 0.0, 16.77), true)
			rig.zoom_to_size(26.875, true)
		"N":
			# Close zoom on bridge
			rig.focus_world_position(Vector3(13.435, 0.0, 13.435), true)
			rig.zoom_to_size(11.5, true)
		"Z":
			# Wide zoom out
			rig.focus_world_position(Vector3(6.0, 0.0, 6.0), true)
			rig.zoom_to_size(34.0, true)
		"Q":
			# Stone plaza center
			rig.focus_world_position(Vector3(-8.1, 0.0, -22.2), true)
			rig.zoom_to_size(20.0, true)
		"X":
			# Night view
			if w.has_method("set_time_normalized"):
				w.call("set_time_normalized", 0.88)
			elif w.get("env_3d") != null:
				w.env_3d.set_time_normalized(0.88)
	print("Y576 camera=%s" % code)


func _process(_delta: float) -> void:
	if not _active or not is_instance_valid(w):
		return
	frames += 1
	calls += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	points += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	process_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	physics_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var now := Time.get_ticks_msec()
	if now - start_ms >= 3000 and frames > 0:
		var guest_count: int = int(w.call("get_active_guest_count")) if w.has_method("get_active_guest_count") else 0
		var tex_mib: float = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0
		print("Y575 stat %s n=%d fps=%.2f calls=%.1f prim=%.0f cpu=%.2f physics=%.2f tex=%.1f" % [
			mode, guest_count, frames * 1000.0 / float(now - start_ms),
			float(calls) / float(frames), float(points) / float(frames),
			process_ms / float(frames), physics_ms / float(frames), tex_mib
		])
		start_ms = now
		frames = 0
		calls = 0
		points = 0
		process_ms = 0.0
		physics_ms = 0.0
