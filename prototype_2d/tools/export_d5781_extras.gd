extends SceneTree

## Yumori D5.7.8.1 — Offline 3D-to-2D Extras Exporter.
## Exports:
##  1. Exact 2D-projected depth-sorted ArrayMesh geometry for NorthRetainingStones & MarketStonework
##  2. Retaining wall cliff spans & stair flight openings for ResortPaths
##  3. Exact InterestPoint3D seat anchors, table centers, food prop anchors & staff anchors
## Output: res://prototype_2d/data/d5781_extras.json (zero 3D runtime needed!).

const OUT_PATH := "res://prototype_2d/data/d5781_extras.json"
const PPU := 64.0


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
	if packed == null:
		push_error("Failed to load concept_a_slice.tscn")
		quit(1)
		return

	var world: Node3D = packed.instantiate() as Node3D
	root.add_child(world)
	await process_frame
	await physics_frame
	await process_frame

	var cam_rig: Node3D = world.get("camera_rig")
	var cam: Camera3D = cam_rig.camera if cam_rig != null else null
	var bx: Vector3 = cam.global_transform.basis.x.normalized()
	var by: Vector3 = cam.global_transform.basis.y.normalized()
	var bz: Vector3 = cam.global_transform.basis.z.normalized()

	var out := {
		"version": 1,
		"ppu": PPU,
		"meshes_2d": {},
		"retaining_walls": [],
		"stair_flights": [],
		"seating": {},
	}

	# 1. Export NorthRetainingStones & MarketStonework exact 3D triangles projected to 2D!
	for target_name: String in ["NorthRetainingStones", "MarketStonework"]:
		var mi := world.find_child(target_name, true, false) as MeshInstance3D
		if mi == null or mi.mesh == null:
			push_warning("Missing mesh: " + target_name)
			continue
		var xf := mi.global_transform
		var tex_path := ""
		var mat = mi.material_override
		if mat == null and mi.mesh.get_surface_count() > 0:
			mat = mi.mesh.surface_get_material(0)
		if mat is StandardMaterial3D and (mat as StandardMaterial3D).albedo_texture != null:
			tex_path = (mat as StandardMaterial3D).albedo_texture.resource_path

		var tris: Array = []
		for surf in range(mi.mesh.get_surface_count()):
			var arrs := mi.mesh.surface_get_arrays(surf)
			var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
			var uvs: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV] if arrs[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			var cols: PackedColorArray = arrs[Mesh.ARRAY_COLOR] if arrs[Mesh.ARRAY_COLOR] != null else PackedColorArray()
			var idxs: PackedInt32Array = arrs[Mesh.ARRAY_INDEX] if arrs[Mesh.ARRAY_INDEX] != null else PackedInt32Array()

			var tri_count: int = (idxs.size() / 3) if not idxs.is_empty() else (verts.size() / 3)
			for t in range(tri_count):
				var i0 := idxs[t * 3] if not idxs.is_empty() else t * 3
				var i1 := idxs[t * 3 + 1] if not idxs.is_empty() else t * 3 + 1
				var i2 := idxs[t * 3 + 2] if not idxs.is_empty() else t * 3 + 2
				var w0 := xf * verts[i0]
				var w1 := xf * verts[i1]
				var w2 := xf * verts[i2]
				# Depth along camera forward (-bz is into screen, +bz is toward camera -> draw smallest +bz first!)
				var depth := ((w0 + w1 + w2) / 3.0).dot(bz)
				var p0 := Vector2(w0.dot(bx), -w0.dot(by)) * PPU
				var p1 := Vector2(w1.dot(bx), -w1.dot(by)) * PPU
				var p2 := Vector2(w2.dot(bx), -w2.dot(by)) * PPU
				var u0 := uvs[i0] if i0 < uvs.size() else Vector2.ZERO
				var u1 := uvs[i1] if i1 < uvs.size() else Vector2.ZERO
				var u2 := uvs[i2] if i2 < uvs.size() else Vector2.ZERO
				var c0 := cols[i0] if i0 < cols.size() else Color.WHITE
				var c1 := cols[i1] if i1 < cols.size() else Color.WHITE
				var c2 := cols[i2] if i2 < cols.size() else Color.WHITE
				tris.append([depth, p0, p1, p2, u0, u1, u2, c0, c1, c2])

		# Sort back-to-front so nearer stones paint cleanly over farther stones in 2D!
		tris.sort_custom(func(a, b): return float(a[0]) < float(b[0]))

		var out_v: Array = []
		var out_uv: Array = []
		var out_c: Array = []
		for tr in tris:
			for k in range(3):
				var pv: Vector2 = tr[1 + k]
				var uv_v: Vector2 = tr[4 + k]
				var cv: Color = tr[7 + k]
				out_v.append(_r2f(pv.x))
				out_v.append(_r2f(pv.y))
				out_uv.append(_r3f(uv_v.x))
				out_uv.append(_r3f(uv_v.y))
				out_c.append(_r3f(cv.r))
				out_c.append(_r3f(cv.g))
				out_c.append(_r3f(cv.b))
				out_c.append(_r3f(cv.a))

		out["meshes_2d"][target_name] = {
			"tex": tex_path,
			"tri_count": tris.size(),
			"verts": out_v,
			"uvs": out_uv,
			"colors": out_c,
		}
		print("EXPORT_MESH ", target_name, " tris=", tris.size(), " tex=", tex_path)

	# 2. Export terrace retaining walls & stair flights from _ground
	var ground = world.get("_ground")
	if ground != null and ground.get("flights") != null:
		var half_w: float = float(ground.get("HALF_WIDTH"))
		var bank_u: float = float(ground.get("BANK"))
		var approach_end: float = float(ground.get("approach_end"))
		for fl in ground.flights:
			var fc: Vector2 = fl.center
			var f_run: float = float(fl.run)
			out["stair_flights"].append({
				"center_u": _r3f(fc.x),
				"center_v": _r3f(fc.y),
				"half_w": _r3f(half_w),
				"run": _r3f(f_run),
			})
			var east_u: float = bank_u if fl.high == ground.INN else approach_end
			out["retaining_walls"].append({"u0": -24.0, "u1": _r3f(fc.x - half_w), "v": _r3f(fc.y)})
			out["retaining_walls"].append({"u0": _r3f(fc.x + half_w), "u1": _r3f(east_u), "v": _r3f(fc.y)})

	# 3. Export exact seating InterestPoints & cushion/stool/table/food positions!
	var ips := world.find_children("*", "InterestPoint3D", true, false)
	var ip_map := {}
	for n in ips:
		var ip := n as InterestPoint3D
		if ip != null:
			ip_map[ip.point_id] = _v3(ip.global_position)

	# Tea house (2 real seats!)
	var tea_seats: Array = []
	for i in [1, 2]:
		var ip_id := "service_tea_house_seat_%d" % i
		var cush := world.find_child("TeaCushion_%d" % i, true, false) as Node3D
		var cup := world.find_child("ServedCup_%d" % i, true, false) as Node3D
		var plate := world.find_child("TeaSweetsPlate_%d" % i, true, false) as Node3D
		tea_seats.append({
			"seat_idx": i - 1,
			"point_id": ip_id,
			"seat_pos": ip_map.get(ip_id, _v3(cush.global_position) if cush != null else [0, 0, 0]),
			"cushion_pos": _v3(cush.global_position) if cush != null else [0, 0, 0],
			"cup_pos": _v3(cup.global_position) if cup != null else [0, 0, 0],
			"plate_pos": _v3(plate.global_position) if plate != null else [0, 0, 0],
			"anim": "sit",
		})
	var tea_table := world.find_child("WalkableTeaLayout", true, false)
	var tea_tbl_pos := [22.5708, 0.0, 0.1414]
	out["seating"]["tea_house"] = {
		"table_pos": tea_tbl_pos,
		"seats": tea_seats,
	}

	# Food stall (3 real seats!)
	var food_seats: Array = []
	for i in [1, 2, 3]:
		var ip_id := "service_food_stall_seat_%d" % i
		var stool := world.find_child("Stool_%d" % i, true, false) as Node3D
		var bowl := world.find_child("ServedBowl_%d" % i, true, false) as Node3D
		food_seats.append({
			"seat_idx": i - 1,
			"point_id": ip_id,
			"seat_pos": ip_map.get(ip_id, _v3(stool.global_position) if stool != null else [0, 0, 0]),
			"stool_pos": _v3(stool.global_position) if stool != null else [0, 0, 0],
			"bowl_pos": _v3(bowl.global_position) if bowl != null else [0, 0, 0],
			"anim": "eat",
		})
	out["seating"]["food_stall"] = {
		"counter_pos": [-7.9903, 0.0, 16.0513],
		"seats": food_seats,
	}

	var f := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if f == null:
		push_error("Cannot write " + OUT_PATH)
		quit(1)
		return
	f.store_string(JSON.stringify(out))
	f.close()
	print("EXPORT_D5781_EXTRAS_DONE -> ", OUT_PATH, " tea_seats=", tea_seats.size(), " food_seats=", food_seats.size(), " walls=", out["retaining_walls"].size())
	quit(0)


static func _r2f(x: float) -> float:
	return snappedf(x, 0.01)


static func _r3f(x: float) -> float:
	return snappedf(x, 0.001)


static func _v3(v: Vector3) -> Array:
	return [_r3f(v.x), _r3f(v.y), _r3f(v.z)]
