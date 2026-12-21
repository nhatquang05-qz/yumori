extends SceneTree
## Render with an isolated APPDATA and OUT. Compare a frozen walking frame
## against the same view with the riverbank art hidden.
var world
var rig
var out := OS.get_environment("OUT")
var failures := 0


func _initialize():
	run.call_deferred()


func run():
	if out.is_empty() or not OS.get_user_data_dir().replace("\\", "/").begins_with(out.replace("\\", "/") + "/") or root.get_node("SaveManager").has_save():
		quit(2)
		return
	var gm = root.get_node("GameManager")
	gm.initialize_app()
	root.get_node("TutorialManager").skip_tutorial()
	root.size = Vector2i(720, 1280)
	world = load("res://scenes/a2/concept_a_slice.tscn").instantiate()
	world.get_node("GuestSpawner3D").initial_guest_count = 0
	root.add_child(world)
	world.guest_spawner.set_process(false)
	world.env_3d.auto_advance_time = false
	world.yumori_ui.hide()
	rig = world.camera_rig
	for i in 45:
		await process_frame
	var bank = world.river_3d._bank_props_root
	var layout = world.garden.layout
	var actor = world._make_guest("capybara")
	actor.ai_active = false
	actor.begin_walk_step()
	actor.sprite_3d.pause()
	var tested := {}
	var bases := {}
	for kind in ["bank_root_rock", "bank_moss_pair", "bank_slate", "bank_pebbles"]:
		var node = bank.get_node(kind)
		var batch = node.multimesh
		bases[kind] = []
		for i in batch.instance_count:
			var t = batch.get_instance_transform(i)
			bases[kind].append(node.to_global(t.origin - t.basis.y * 0.5))
	# Each atlas card has two triangles. Recover its support and texture ID
	# from its vertices and atlas rectangle, independently of the depth shader.
	var atlas = bank.get_node("BankAccents105")
	var arrays = atlas.mesh.surface_get_arrays(0)
	var vertices = arrays[Mesh.ARRAY_VERTEX]
	var coords = arrays[Mesh.ARRAY_TEX_UV]
	var items = JSON.parse_string(FileAccess.get_file_as_string("res://assets/concept_a/bank105/bank_105.json")).items
	for kind in ["sandstone", "fern_ledge"]:
		bases[kind] = []
		var r = items[kind].rect
		var rect = Rect2(r[0], r[1], r[2], r[3])
		for i in range(0, vertices.size(), 6):
			if rect.has_point((coords[i] + coords[i+2]) * 512.0):
				var base = ((vertices[i] + vertices[i+1]) * 0.5).lerp(vertices[i+2].lerp(vertices[i+5], 0.5), items[kind].pivot[1])
				bases[kind].append(atlas.to_global(base))
	for kind in bases:
		var behind := 0.58 if kind in ["bank_root_rock", "bank_moss_pair", "bank_slate"] else 0.24
		for base in bases[kind]:
			var side = layout.bank(base)
			var key = kind + "_" + side
			var uv = layout.uv(base)
			if tested.has(key) or abs(uv.y) > 32:
				continue
			var foot = layout.ground(uv - Vector2(0, behind))
			if world._bank_distance(uv.x, uv.y - behind) < 0.0:
				continue
			rig.zoom_to_size(7.5, true)
			rig.focus_world_position(base, true)
			actor.global_position = foot
			await process_frame
			var center = rig.camera.unproject_position(foot)
			if not Rect2(100, 180, 520, 1000).has_point(center):
				continue
			var area = Rect2i(Vector2i(center) - Vector2i(95, 145), Vector2i(190, 155))
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join(key + ".png"))
			# Measure just the two layers. Animated leaves and cliff walls can
			# cover both in the full scene, so they must not count as stones.
			var target = bank.get_node_or_null(kind) if kind.begins_with("bank_") else atlas
			var camera_mask = rig.camera.cull_mask
			var rock_mask = target.layers
			var actor_mask = actor.sprite_3d.layers
			rig.camera.cull_mask = 1 << 18
			target.layers = rig.camera.cull_mask
			actor.sprite_3d.layers = rig.camera.cull_mask
			actor.hide()
			bank.hide()
			await RenderingServer.frame_post_draw
			var background = root.get_texture().get_image().get_region(area)
			actor.show()
			await RenderingServer.frame_post_draw
			var alone = root.get_texture().get_image().get_region(area)
			bank.show()
			actor.hide()
			await RenderingServer.frame_post_draw
			var rocks = root.get_texture().get_image().get_region(area)
			actor.show()
			await RenderingServer.frame_post_draw
			var both = root.get_texture().get_image().get_region(area)
			rig.camera.cull_mask = camera_mask
			target.layers = rock_mask
			actor.sprite_3d.layers = actor_mask
			var covered := 0
			var sampled := 0
			for y in area.size.y:
				for x in area.size.x:
					var bg = background.get_pixel(x,y)
					var guest = alone.get_pixel(x,y)
					var stone = rocks.get_pixel(x,y)
					if guest == bg or stone == bg or guest == stone:
						continue
					sampled += 1
					if both.get_pixel(x,y) == stone:
						covered += 1
			print("BANK ", key, " ", uv, " hidden ", covered, "/", sampled)
			if sampled < 50 or covered > 0:
				failures += 1
			tested[key] = true
	for kind in bases:
		if not tested.has(kind + "_east") and not tested.has(kind + "_west"):
			push_error("No case found for " + kind)
			failures += 1
	print("BANK cases ", tested.size(), " failures ", failures)
	world.queue_free()
	await process_frame
	await gm.request_shutdown(int(failures > 0 or tested.size() < 6))
