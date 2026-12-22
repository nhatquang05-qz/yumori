extends SceneTree

## Offline regional static terrain tile renderer for Yumori 2D Isometric (D5.7.6).
## Renders ONLY TerrainMesh from the exact orthographic Camera3D of ConceptASlice
## into a grid of regional tiles (no buildings, no trees, no river, no guests, no shadows).
## Run WITHOUT --headless (e.g. --rendering-driver opengl3 --windowed --resolution 1024x1024).

const OUT_DIR := "res://prototype_2d/assets/terrain_tiles"
const META_PATH := "res://prototype_2d/data/terrain_tiles.json"
const TILE_PX := 1024
const TILE_M := 14.0 # Camera-plane meters per tile (1024 / 14 = 73.14 px/m)
const COLS := 5      # Covers [-35, +35] camera-plane X
const ROWS := 5      # Covers [-35, +35] camera-plane Y (down)

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var save_mgr := root.get_node_or_null("SaveManager")
	if save_mgr != null:
		save_mgr.save_dir_path = "user://export_tmp_saves"
		save_mgr.save_file_path = "user://export_tmp_saves/save.json"
		save_mgr.backup_file_path = "user://export_tmp_saves/save.bak"
		save_mgr.temp_file_path = "user://export_tmp_saves/save.tmp"

	var game_mgr := root.get_node_or_null("GameManager")
	if game_mgr != null and not game_mgr.is_initialized:
		game_mgr.initialize_app()

	var prog := root.get_node_or_null("ResortProgressionManager")
	if prog != null:
		prog.resort_level = 3
	var tut := root.get_node_or_null("TutorialManager")
	if tut != null and tut.has_method("skip_tutorial"):
		tut.skip_tutorial()

	var packed: PackedScene = load("res://scenes/a2/concept_a_slice.tscn") as PackedScene
	var world: Node3D = packed.instantiate() as Node3D
	root.add_child(world)
	await process_frame
	await physics_frame
	await process_frame

	if world.get("env_3d") != null:
		world.env_3d.auto_advance_time = false
		world.env_3d.set_time_normalized(0.35)

	# Hide everything except TerrainMesh so tiles contain ONLY static ground!
	for hide_name in ["Buildings", "Vegetation", "WaterSystem", "AnimalsRoot", "EffectsRoot", "YumoriUI", "DecorManager", "WorldDebugOverlay3D", "PrivateTubWaterDebugOverlay"]:
		var n := world.get_node_or_null(hide_name)
		if n != null:
			if n is CanvasLayer:
				n.visible = false
			elif n is Node3D:
				n.visible = false
	# Also hide any extra top-level Node3D siblings added dynamically (e.g. wildlife, rim, garden)
	for ch in world.get_children():
		if ch.name not in ["NavigationRegion3D", "SunLight", "WorldEnvironment", "HybridCamera3D", "HybridEnvironment3D", "WindManager"]:
			if ch is Node3D:
				ch.visible = false
			elif ch is CanvasLayer:
				ch.visible = false

	# Disable shadows on SunLight so ground tiles have no dynamic shadow artifacts
	var sun := world.get_node_or_null("SunLight") as DirectionalLight3D
	if sun != null:
		sun.shadow_enabled = false

	var cam_rig: Node3D = world.get("camera_rig")
	var orig_cam: Camera3D = cam_rig.camera
	var cam_basis: Basis = orig_cam.global_transform.basis
	var basis_x: Vector3 = cam_basis.x.normalized()
	var basis_y: Vector3 = cam_basis.y.normalized() # screen UP
	var basis_z: Vector3 = cam_basis.z.normalized() # points toward camera

	# Use a dedicated SubViewport at exact TILE_PX x TILE_PX
	var svp := SubViewport.new()
	svp.size = Vector2i(TILE_PX, TILE_PX)
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svp.world_3d = root.get_world_3d()
	svp.transparent_bg = false
	root.add_child(svp)

	var tile_cam := Camera3D.new()
	tile_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	tile_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	tile_cam.size = TILE_M
	tile_cam.near = 0.5
	tile_cam.far = 300.0
	tile_cam.current = true
	svp.add_child(tile_cam)

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	var origin_x: float = -0.5 * float(COLS) * TILE_M
	var origin_y: float = -0.5 * float(ROWS) * TILE_M # screen-down camera-plane meters

	var tiles_meta: Array = []
	for r in range(ROWS):
		for c in range(COLS):
			var cx: float = origin_x + (float(c) + 0.5) * TILE_M
			var cy_down: float = origin_y + (float(r) + 0.5) * TILE_M
			# Camera plane center in 3D world space:
			# cam_x = cx * basis_x, cam_y_up = -cy_down * basis_y, offset back along +basis_z * 60m
			var cam_pos: Vector3 = basis_x * cx - basis_y * cy_down + basis_z * 60.0
			tile_cam.global_transform = Transform3D(cam_basis, cam_pos)

			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw

			var img: Image = svp.get_texture().get_image()
			var rel_path := "%s/tile_r%d_c%d.png" % [OUT_DIR, r, c]
			img.save_png(ProjectSettings.globalize_path(rel_path))
			tiles_meta.append({
				"row": r,
				"col": c,
				"path": rel_path,
				"cam_x": cx,
				"cam_y_down": cy_down,
				"size_m": TILE_M,
				"px": TILE_PX,
			})
			print("TILE_OK r=%d c=%d -> %s" % [r, c, rel_path])

	var meta := {
		"tile_px": TILE_PX,
		"tile_m": TILE_M,
		"cols": COLS,
		"rows": ROWS,
		"origin_x": origin_x,
		"origin_y_down": origin_y,
		"tiles": tiles_meta,
	}
	var f := FileAccess.open(META_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(meta, "\t"))
	f.close()
	print("TERRAIN_TILES_DONE count=%d" % tiles_meta.size())
	quit(0)
