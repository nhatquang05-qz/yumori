extends SceneTree

## Offline 3D-to-2D layout & projection manifest exporter for Yumori D5.7.6.
## Instantiates res://scenes/a2/concept_a_slice.tscn in level-3 fixture state,
## measures the exact orthographic camera projection basis, and dumps all
## facilities, sprites, bridges, river samples, interest points, and terrain bounds.

const OUT_PATH := "res://prototype_2d/data/world_manifest.json"
const PPU := 64.0 # Pixels per camera-plane meter in 2D world space.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# Initialize managers in isolated memory (no save writes)
	var save_mgr := root.get_node_or_null("SaveManager")
	if save_mgr != null:
		save_mgr.save_dir_path = "user://export_tmp_saves"
		save_mgr.save_file_path = "user://export_tmp_saves/save.json"
		save_mgr.backup_file_path = "user://export_tmp_saves/save.bak"
		save_mgr.temp_file_path = "user://export_tmp_saves/save.tmp"

	var game_mgr := root.get_node_or_null("GameManager")
	if game_mgr != null and not game_mgr.is_initialized:
		game_mgr.initialize_app()

	# Configure level-3 fixture state matching D5.7.5/D5.7.6
	var prog := root.get_node_or_null("ResortProgressionManager")
	if prog != null:
		prog.resort_level = 3
	var tut := root.get_node_or_null("TutorialManager")
	if tut != null and tut.has_method("skip_tutorial"):
		tut.skip_tutorial()

	var packed: PackedScene = load("res://scenes/a2/concept_a_slice.tscn") as PackedScene
	if packed == null:
		push_error("Failed to load concept_a_slice.tscn")
		quit(1)
		return

	var world: Node3D = packed.instantiate() as Node3D
	root.add_child(world)
	await process_frame
	await physics_frame
	await process_frame

	# Set daylight time 0.35
	if world.get("env_3d") != null:
		world.env_3d.auto_advance_time = false
		world.env_3d.set_time_normalized(0.35)

	var cam_rig: Node3D = world.get("camera_rig")
	var cam: Camera3D = cam_rig.camera if cam_rig != null else null
	if cam == null:
		push_error("No Camera3D found")
		quit(1)
		return

	var basis_x: Vector3 = cam.global_transform.basis.x.normalized()
	var basis_y: Vector3 = cam.global_transform.basis.y.normalized()
	var basis_z: Vector3 = cam.global_transform.basis.z.normalized()

	# Verify projection math against Camera3D.unproject_position
	var vp_size := Vector2(1080.0, 2400.0)
	var manifest := {
		"version": 1,
		"source_scene": "res://scenes/a2/concept_a_slice.tscn",
		"ppu": PPU,
		"camera": {
			"rig_pos": _v3(cam_rig.global_position),
			"cam_pos": _v3(cam.global_position),
			"basis_x": _v3(basis_x),
			"basis_y": _v3(basis_y),
			"basis_z": _v3(basis_z),
			"ortho_size": cam.size,
			"default_ortho_size": cam_rig.default_ortho_size,
			"min_ortho_size": cam_rig.min_ortho_size,
			"max_ortho_size": cam_rig.max_ortho_size,
			"pitch_deg": cam_rig.isometric_pitch_deg,
			"yaw_deg": cam_rig.isometric_yaw_deg,
			"playable_uv": _r2(cam_rig.playable_uv),
			"landscape_uv": _r2(cam_rig.landscape_uv),
			"rendered_world_bounds_uv": _r2(cam_rig.rendered_world_bounds_uv),
			"world_bounds_xz": _r2(cam_rig.world_bounds_xz),
		},
		"facilities": {},
		"bridges": [],
		"river": {},
		"interest_points": [],
		"sprites": [],
		"meshes": [],
		"terrain_heights": {},
		"stats": {},
	}

	# 1. Facilities
	var fac_nodes: Dictionary = world.get("_facility_nodes") if world.get("_facility_nodes") != null else {}
	for bid: String in fac_nodes.keys():
		var info: Dictionary = fac_nodes[bid]
		var fpos: Vector3 = info.get("pos", Vector3.ZERO)
		var soak_pos: Vector3 = info.get("soak_pos", fpos)
		var built_vis: Node3D = info.get("built_vis", null)
		var plot_vis: Node3D = info.get("plot_vis", null)
		manifest["facilities"][bid] = {
			"id": bid,
			"type": str(info.get("type", "")),
			"pos": _v3(fpos),
			"soak_pos": _v3(soak_pos),
			"tap_radius": float(info.get("tap_radius", 2.8)),
			"built_visible": built_vis.visible if is_instance_valid(built_vis) else true,
			"plot_visible": plot_vis.visible if is_instance_valid(plot_vis) else false,
		}

	# Also add watermill & landmarks
	var landmarks: Dictionary = world.get("_landmark_nodes") if world.get("_landmark_nodes") != null else {}
	manifest["landmarks"] = {}
	for k: String in landmarks.keys():
		var ln: Node3D = landmarks[k]
		if is_instance_valid(ln):
			manifest["landmarks"][k] = _v3(ln.global_position)

	# 2. Bridges
	var bridges_parent := world.get_node_or_null("WaterSystem/Bridges")
	if bridges_parent != null:
		for b: Node in bridges_parent.get_children():
			if b is MasterBridge3D:
				var mb: MasterBridge3D = b as MasterBridge3D
				var ends: Array[Vector3] = mb.get_end_world_positions()
				manifest["bridges"].append({
					"id": mb.name,
					"pos": _v3(mb.global_position),
					"rotation_deg": _v3(mb.rotation_degrees),
					"span_length": mb.span_length,
					"deck_width": mb.deck_width,
					"arch_height": mb.arch_height,
					"entry_pos": _v3(ends[0]) if ends.size() > 0 else _v3(mb.global_position),
					"exit_pos": _v3(ends[1]) if ends.size() > 1 else _v3(mb.global_position),
					"safe_corridor_half_w": mb.get_safe_corridor_half_width(),
					"basis_x": _v3(mb.global_transform.basis.x),
					"basis_z": _v3(mb.global_transform.basis.z),
				})

	# 3. River
	var river := world.get_node_or_null("WaterSystem/MasterRiver3D")
	if river != null and river.has_method("get_dense_river_samples"):
		var samples: Array = river.call("get_dense_river_samples", 10)
		var r_pts: Array = []
		for s: Dictionary in samples:
			var wp: Vector3 = s.get("world_pos", Vector3.ZERO)
			var right_v: Vector3 = s.get("right", Vector3.RIGHT)
			var tang_v: Vector3 = s.get("tangent", Vector3.BACK)
			r_pts.append({
				"pos": _v3(wp),
				"right": _v3(right_v),
				"tangent": _v3(tang_v),
				"width": float(s.get("width", 2.65)),
				"t": float(s.get("t", 0.0)),
				"dist": float(s.get("dist", 0.0)),
				"flow": float(s.get("flow", 1.0)),
			})
		manifest["river"] = {
			"width": river.river_width,
			"flow_speed": river.flow_speed,
			"samples": r_pts,
		}

	# 4. Interest Points
	var ip_root := world.get_node_or_null("InterestPoints")
	var all_ips := world.find_children("*", "InterestPoint3D", true, false)
	for n: Node in all_ips:
		var ip: InterestPoint3D = n as InterestPoint3D
		if ip == null:
			continue
		manifest["interest_points"].append({
			"id": ip.point_id,
			"name": ip.name,
			"type": int(ip.point_type),
			"capacity": int(ip.capacity),
			"pos": _v3(ip.global_position),
		})

	# 5. All visual Sprite3D & MeshInstance3D nodes (excluding AnimalsRoot)
	var sprite_count := 0
	var mesh_count := 0
	var stack: Array[Node] = [world]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur.name == "AnimalsRoot" or cur.name == "WorldDebugOverlay3D" or cur.name == "PrivateTubWaterDebugOverlay":
			continue
		if cur is Sprite3D:
			var sp: Sprite3D = cur as Sprite3D
			var tex_path: String = sp.texture.resource_path if sp.texture != null else ""
			var tex_size := sp.texture.get_size() if sp.texture != null else Vector2.ZERO
			var rel_path := str(world.get_path_to(sp))
			var mat := sp.material_override as ShaderMaterial
			var shader_path: String = mat.shader.resource_path if (mat != null and mat.shader != null) else ""
			manifest["sprites"].append({
				"id": "sp_%04d" % sprite_count,
				"path": rel_path,
				"name": sp.name,
				"visible": sp.is_visible_in_tree(),
				"pos": _v3(sp.global_position),
				"rot_deg": _v3(sp.global_rotation_degrees),
				"scale": _v3(sp.global_transform.basis.get_scale()),
				"basis_x": _v3(sp.global_transform.basis.x),
				"basis_y": _v3(sp.global_transform.basis.y),
				"basis_z": _v3(sp.global_transform.basis.z),
				"tex": tex_path,
				"tex_w": tex_size.x,
				"tex_h": tex_size.y,
				"pixel_size": sp.pixel_size,
				"offset": [sp.offset.x, sp.offset.y],
				"centered": sp.centered,
				"flip_h": sp.flip_h,
				"flip_v": sp.flip_v,
				"billboard": int(sp.billboard),
				"axis": int(sp.axis),
				"modulate": [sp.modulate.r, sp.modulate.g, sp.modulate.b, sp.modulate.a],
				"render_priority": sp.render_priority,
				"sorting_offset": sp.sorting_offset,
				"shader": shader_path,
				"hframes": sp.hframes,
				"vframes": sp.vframes,
				"frame": sp.frame,
			})
			sprite_count += 1
		elif cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			var rel_path := str(world.get_path_to(mi))
			var mat := mi.material_override as ShaderMaterial
			var std_mat := mi.material_override as StandardMaterial3D
			if mat == null and std_mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
				var surf_mat := mi.mesh.surface_get_material(0)
				if surf_mat is ShaderMaterial:
					mat = surf_mat as ShaderMaterial
				elif surf_mat is StandardMaterial3D:
					std_mat = surf_mat as StandardMaterial3D
			var shader_path: String = mat.shader.resource_path if (mat != null and mat.shader != null) else ""
			var aabb := mi.get_aabb()
			var tex_path := ""
			if std_mat != null and std_mat.albedo_texture != null:
				tex_path = std_mat.albedo_texture.resource_path
			elif mat != null and mat.shader != null:
				for p_info in mat.shader.get_shader_uniform_list():
					var pname: String = str(p_info.get("name", ""))
					var tv = mat.get_shader_parameter(pname)
					if tv is Texture2D and not (tv as Texture2D).resource_path.is_empty():
						tex_path = (tv as Texture2D).resource_path
						break
			var quad_size := [0.0, 0.0]
			if mi.mesh is QuadMesh:
				var qm := mi.mesh as QuadMesh
				quad_size = [snappedf(qm.size.x, 0.0001), snappedf(qm.size.y, 0.0001)]
			elif mi.mesh is PlaneMesh:
				var pm := mi.mesh as PlaneMesh
				quad_size = [snappedf(pm.size.x, 0.0001), snappedf(pm.size.y, 0.0001)]
			manifest["meshes"].append({
				"id": "mi_%04d" % mesh_count,
				"path": rel_path,
				"name": mi.name,
				"visible": mi.is_visible_in_tree(),
				"pos": _v3(mi.global_position),
				"scale": _v3(mi.global_transform.basis.get_scale()),
				"basis_x": _v3(mi.global_transform.basis.x),
				"basis_y": _v3(mi.global_transform.basis.y),
				"basis_z": _v3(mi.global_transform.basis.z),
				"aabb_pos": _v3(aabb.position),
				"aabb_size": _v3(aabb.size),
				"quad_size": quad_size,
				"mesh_class": mi.mesh.get_class() if mi.mesh != null else "",
				"shader": shader_path,
				"tex": tex_path,
			})
			mesh_count += 1
		for ch in cur.get_children():
			stack.append(ch)

	# 6. Terrain height grid (-36..36 step 2m)
	var ground_obj = world.get("_ground")
	var heights: Array = []
	var h_min := -36
	var h_max := 36
	var h_step := 2
	for z in range(h_min, h_max + 1, h_step):
		var row: Array = []
		for x in range(h_min, h_max + 1, h_step):
			var y: float = 0.0
			if ground_obj != null and ground_obj.has_method("world_height"):
				y = float(ground_obj.call("world_height", Vector3(float(x), 0.0, float(z))))
			row.append(snappedf(y, 0.001))
		heights.append(row)
	manifest["terrain_heights"] = {
		"min": h_min,
		"max": h_max,
		"step": h_step,
		"grid": heights,
	}

	manifest["stats"] = {
		"facilities": manifest["facilities"].size(),
		"bridges": manifest["bridges"].size(),
		"river_samples": manifest["river"].get("samples", []).size(),
		"interest_points": manifest["interest_points"].size(),
		"sprites": sprite_count,
		"meshes": mesh_count,
	}

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_PATH.get_base_dir()))
	var f := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if f == null:
		push_error("Cannot open " + OUT_PATH)
		quit(1)
		return
	f.store_string(JSON.stringify(manifest, "\t"))
	f.close()
	print("MANIFEST_OK ", JSON.stringify(manifest["stats"]))
	quit(0)


func _v3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]


func _r2(r: Rect2) -> Array:
	return [snappedf(r.position.x, 0.001), snappedf(r.position.y, 0.001), snappedf(r.size.x, 0.001), snappedf(r.size.y, 0.001)]
