extends SceneTree

## Run with --fixed-fps 24. Set YUMORI_CAPTURE to an external folder for rendered QA.
var world: A1SampleSliceWorld
var folder := OS.get_environment("YUMORI_CAPTURE")
var frame_index := 0
var failures: Array[String] = []
var payments: Array[String] = []
var bridge_error := 0.0
var qa_seed := int(OS.get_environment("QA_SEED"))
var closest_guests := INF
var crossed := [0, 0]


func _initialize() -> void:
	seed(qa_seed)
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok and not failures.has(message):
		failures.append(message)
		push_error(message)


func capture() -> void:
	var image := root.get_texture().get_image()
	image.save_jpg(folder.path_join("%05d.jpg" % frame_index), 0.91)
	frame_index += 1


func shot(label: String) -> void:
	print(label, " frame=", frame_index)
	if not folder.is_empty():
		root.get_texture().get_image().save_png(folder.path_join(label + ".png"))


func run() -> void:
	var save := root.get_node("SaveManager")
	var path := "user://saves/qa_concept_%d" % Time.get_ticks_usec()
	save.save_dir_path = path
	save.save_file_path = path + "/data.json"
	save.backup_file_path = path + "/data.bak"
	save.temp_file_path = path + "/data.tmp"
	var economy := root.get_node("EconomyManager")
	economy.service_revenue_earned.connect(func(_service: String, _amount: int, id: String, _at: Vector3) -> void:
		payments.append(id)
	)
	world = load("res://scenes/a2/concept_a_slice.tscn").instantiate()
	world.get_node("GuestSpawner3D").spawning_enabled = false
	world.set("populate_bath", false)
	root.add_child(world)
	world.camera_rig.zoom_to_size(30, true)
	world.yumori_ui.hide()
	if not folder.is_empty():
		RenderingServer.frame_post_draw.connect(capture)
	world.ramen_kitchen.staff_actor.hide()
	world.tea_pavilion.server_actor.hide()
	var clerk := world.reception_booth.get_node("LayeredVisuals/Clerk") as Sprite3D
	clerk.hide()
	await create_timer(1.0).timeout
	shot("empty")
	clerk.show()
	world.ramen_kitchen.staff_actor.show()
	world.tea_pavilion.server_actor.show()
	for species: String in ["capybara", "rabbit", "otter"]:
		var animal: HybridAnimal3D = world.call("_make_guest", species)
		animal.global_position = world.main_onsen.entry_point.global_position
		check(world.main_onsen.enter_bath(species, animal), "Bath reservation " + species)
	await create_timer(1.0).timeout
	world.yumori_ui.show()
	await create_timer(0.75).timeout
	shot("portrait")
	world.yumori_ui.hide()
	world.camera_rig.focus_xz(world.main_onsen.global_position, true)
	world.camera_rig.zoom_to_size(14, true)
	await create_timer(1.0).timeout
	shot("bath")
	await services()
	_check_butterfly()
	var state: Dictionary = save.get_section("state")
	state["economy"] = economy.export_save_data()
	save.set_section("state", state)
	check(save.save_game(), "Save failed")
	var saved_coins: int = economy.get_balance("coins")
	world.yumori_ui.show()
	world.yumori_ui.call("show_page", 0)
	await create_timer(0.65).timeout
	check(economy.spend_currency("coins", 1, "QA"), "Balance mutation failed")
	world.yumori_ui.call("refresh", root)
	await create_timer(0.85).timeout
	shot("before_reload")
	var loaded: Dictionary = save.load_game()
	economy.load_from_save(loaded)
	check(economy.get_balance("coins") == saved_coins, "Balance not restored")
	check(int(loaded.state.economy.balances.coins) == saved_coins, "Balance changed across reload")
	print("SAVE/LOAD coins=", saved_coins, " payments=", payments)
	world.yumori_ui.call("refresh", root)
	await create_timer(1.0).timeout
	shot("reload")
	world.yumori_ui.hide()
	await bridge_trials()
	if not folder.is_empty():
		RenderingServer.frame_post_draw.disconnect(capture)
	for page in range(10):
		world.yumori_ui.call("show_page", page)
		await process_frame
		check_textures(world.yumori_ui)
		if page == 1:
			world.yumori_ui.set("build_subtab", 1)
			world.yumori_ui.call("refresh", root)
			await process_frame
			check_textures(world.yumori_ui)
	check_textures(world)
	await queue_recovery()
	print("A2 crossings=", crossed, " max height error=", bridge_error, " yields=", world.bridge_wood.get_yield_count(), " failures=", failures)
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)


# The HUD and the two ambient layers have their own art contracts.
const HUD_ART := {
	"ui": ["ui_gem","ui_coin"], "shop": ["shop_bag"],
	"staff_mastery": ["rank_06_sun","role_bell","ui_keys","role_matcha","role_ramen","role_bedding","role_stones","role_sakura_bag","role_waterwheel"],
	"achievements": ["paw_bronze","paw_silver","paw_gold","first_coin","coin_fortune","animal_friend","renovator","mountain_explorer","ryokan_owner","onsen_paradise","perfect_village","elite_staff","master_crane","legendary_sun","loyal_friend","yumori_spirit"]
}
const AMBIENT_ART := {
	"night25": ["red","sakura","wall","bronze"],
	"life": ["hydrangea","dango","kettle","grill","koi_left","koi_right","butterfly_fold","butterfly","dragonfly_fold","dragonfly","petal","maple"]
}
var art_owner: Node
var seen_art := {}

func _check_butterfly() -> void:
	var life = world._wildlife
	var bug = life.insects[0]
	world.camera_rig.focus_world_position(life.garden.to_global(bug.base),true)
	life.motion.night = 0.0
	life.motion.clock = 0.0
	life.settings(false,false)
	var folded := false
	for i in 60:
		life.tick(1.0/60.0)
		if bug.node.visible and bug.node.texture == life.textures.butterfly_fold:
			print("BUTTERFLY ", i+1, " /60 ",bug.node.get_path()," ",bug.node.texture.resource_path)
			folded = bug.node.texture.resource_path == "res://assets/life/butterfly_fold.png"
			break
	check(folded,"Missing folded butterfly")


func check_image(tex: Texture2D) -> void:
	if tex is AtlasTexture:
		check_image(tex.atlas)
	elif tex and not tex.resource_path.is_empty() and not tex.resource_path.begins_with(ConceptArt.ROOT):
		var path := tex.resource_path
		var hud := world.yumori_ui.is_ancestor_of(art_owner)
		var allowed := HUD_ART if hud else AMBIENT_ART
		var folder := path.get_base_dir().get_file()
		if not seen_art.has(path):
			print("ART ",art_owner.get_path()," ",path)
			seen_art[path] = true
		check(path == "res://assets/"+folder+"/"+path.get_file() and path.ends_with(".png") and path.get_file().get_basename() in allowed.get(folder,[]), "Unexpected art "+path+" at "+str(art_owner.get_path()))


func check_material(mat: Material) -> void:
	if mat is ShaderMaterial and mat.shader:
		for uniform in mat.shader.get_shader_uniform_list():
			if uniform.type == TYPE_OBJECT:
				var value: Variant = mat.get_shader_parameter(uniform.name)
				if value is Texture2D:
					check_image(value)
	elif mat is BaseMaterial3D:
		check_image(mat.albedo_texture)


func check_textures(node: Node) -> void:
	art_owner = node
	if node is TextureRect and node.has_meta("garden_catalog_id"):
		var item := ResortCatalog.new().get_decor_info(node.get_meta("garden_catalog_id"))
		check(not item.is_empty() and node.texture != null and node.texture.resource_path == item.texture_path, "Wrong garden card")
	elif node is Sprite3D or node is TextureRect or node is NinePatchRect:
		check_image(node.texture)
	if node is AnimatedSprite3D and node.sprite_frames:
		for anim in node.sprite_frames.get_animation_names():
			for i in range(node.sprite_frames.get_frame_count(anim)):
				check_image(node.sprite_frames.get_frame_texture(anim, i))
	if node is GeometryInstance3D:
		check_material(node.material_override)
	if node is MeshInstance3D and node.mesh:
		for i in range(node.mesh.get_surface_count()):
			check_material(node.get_active_material(i))
	if node is CPUParticles3D and node.mesh:
		for i in range(node.mesh.get_surface_count()):
			check_material(node.mesh.surface_get_material(i))
	for child in node.get_children():
		check_textures(child)


func services() -> void:
	var ramen := world.ramen_kitchen
	var tea := world.tea_pavilion
	await physics_frame
	var entry := tea.pavilion_root.get_node("SideEntry") as Marker3D
	check(tea.server_actor.is_segment_clear(entry.global_position, tea.marker_shelf.global_position), "Blocked tea side entry")
	check(not tea.server_actor.is_segment_clear(tea.serve_markers[0].global_position, tea.seat_points[1].global_position), "Tea table collision missing")
	var chef := ramen.staff_actor
	check(chef.is_segment_clear(ramen.marker_entry.global_position, ramen.marker_prep.global_position), "Blocked entry")
	check(not chef.is_segment_clear(ramen.marker_pass.global_position, ramen.seat_points[1].global_position), "Counter collision missing")
	for station in [ramen, tea]:
		world.camera_rig.focus_xz(station.global_position, true)
		world.camera_rig.zoom_to_size(11.2, true)
		var ticket: String = world.call("order_at", station == tea)
		var acted := false
		var served_shot := false
		var carried := false
		var served := false
		# Measure guest service and cleanup separately. The second route starts
		# only after payment and includes walking, clearing and wiping.
		var started := Engine.get_physics_frames()
		var paid_at := -1
		var previous := ""
		var hz := Engine.physics_ticks_per_second
		while Engine.get_physics_frames() - started < 30 * hz:
			await physics_frame
			var elapsed := Engine.get_physics_frames() - started
			var stage := str(station.seat_records[0].state) + "/" + str(chef.animal.current_state if station == ramen else tea.server_actor.animal.current_state)
			if previous != stage:
				print("SERVICE ",station.name," ",float(elapsed)/hz," ",stage," paid=",payments.count(ticket))
				previous = stage
			if station == tea and tea.server_actor.animal.current_state == "serve" and not carried:
				carried = true
				await create_timer(0.18).timeout
				shot("tray")
			if not acted and (tea.tea_stream_mesh.visible or chef.animal.current_state == "work"):
				acted = true
				await create_timer(0.34).timeout
				shot("pour" if station == tea else "cook")
			if not served_shot and station.seat_records[0].state in ["DRINKING", "EATING"]:
				await create_timer(0.5).timeout
				shot("drink" if station == tea else "eat")
				served_shot = true
			if not served and payments.has(ticket):
				served = true
				paid_at = elapsed
				check(paid_at <= 20 * hz, "Late service payment")
			if served and elapsed - paid_at > 8 * hz:
				break
			if served and station.seat_records[0].state == "FREE":
				break
		print(station.get_event_log())
		check(acted and served and payments.count(ticket) == 1 and station.seat_records[0].state == "FREE", "Incomplete service " + station.name)
		if station == tea:
			check(carried, "Missing tea tray action")
		var cancelled: String = world.call("order_at", station == tea)
		for i in range(450):
			await physics_frame
			if tea.tea_stream_mesh.visible or chef.animal.current_state == "work":
				break
		check(tea.tea_stream_mesh.visible or chef.animal.current_state == "work", "Cancelled outside action")
		check(station.cancel_visit(cancelled), "Cancel failed")
		await create_timer(0.7).timeout
		check(not payments.has(cancelled) and not station.route_fsm.is_busy() and station.seat_records[0].state == "FREE", "Cancellation leaked")
		shot("cancel_tea" if station == tea else "cancel_ramen")


func bridge_trials() -> void:
	var bridge := world.bridge_wood
	world.camera_rig.focus_xz(bridge.global_position, true)
	world.camera_rig.zoom_to_size(20.5, true)
	await physics_frame
	for i in range(1, 32):
		var sample := bridge.to_global(bridge.arch_point(float(i) / 32, 0))
		var ray := PhysicsRayQueryParameters3D.create(sample + Vector3.UP, sample - Vector3.UP)
		var hit := bridge.get_world_3d().direct_space_state.intersect_ray(ray)
		check(hit.get("collider") == bridge.deck_body, "Deck ray missed")
		if not hit.is_empty():
			check(absf(hit.position.y - bridge.get_deck_elevation_at(sample)) < 0.002, "Deck collider misaligned")
	var guests: Array[HybridAnimal3D] = []
	var controllers: Array[AnimalBehaviorController3D] = []
	for i in range(2):
		var pt := InterestPoint3D.new()
		pt.point_id = "bank_%d" % i
		pt.capacity = 1
		world.add_child(pt)
		pt.global_position = bridge.to_global(Vector3(-5.5 if i == 0 else 5.5, 0, 0))
		world.interest_point_registry.register_point(pt)
		var guest := world.guest_spawner.spawn_guest_at("shiba" if i == 0 else "rabbit", pt.global_position, AnimalStateMachine3D.State.IDLE)
		guests.append(guest)
		var ctrl := world.guest_spawner.get_controller_for_animal(guest)
		ctrl._rng.seed = qa_seed + i * 2
		ctrl._move_speed = clampf(guest.species_data.move_speed / 48.0, 0.78, 1.32) * ctrl._rng.randf_range(0.92, 1.08)
		controllers.append(ctrl)
	for trial in range(20):
		var done := [false, false]
		var initial_yields := bridge.get_yield_count()
		for i in range(2):
			var target := (trial + i + 1) % 2
			controllers[i].start_lifecycle(AnimalStateMachine3D.State.IDLE)
			check(controllers[i].command_go_to_point("bank_%d" % target), "Approach unavailable")
		for tick in range(1100):
			await physics_frame
			closest_guests = minf(closest_guests, guests[0].position.distance_to(guests[1].position))
			for i in range(2):
				if done[i]:
					continue
				var at := guests[i].global_position
				var local := bridge.to_local(at)
				var direction := 1 if (trial + i) % 2 == 0 else -1
				if absf(local.x) < bridge.span_length * 0.5:
					check(absf(local.z) <= bridge.get_safe_corridor_half_width() + 0.001, "Outside safe corridor")
					bridge_error = maxf(bridge_error, absf(bridge.get_deck_elevation_at(at) - at.y))
					if trial == 0 and i == 0 and absf(local.x) < 0.12 and not bridge.has_meta("captured"):
						bridge.set_meta("captured", true)
						shot("bridge")
				if local.x * direction > bridge.span_length * 0.5 + 1.6:
					controllers[i].stop_lifecycle()
					guests[i].set_state("idle")
					done[i] = true
					crossed[0 if direction > 0 else 1] += 1
			if done[0] and done[1]:
				break
		print("PAIR ", trial + 1, " ", crossed, " frame=", frame_index, " yields=", bridge.get_yield_count() - initial_yields)
		check(bridge.get_yield_count() > initial_yields, "No opposing yield")
		if not done[0] or not done[1]:
			print("TIMEOUT ", bridge.to_local(guests[0].position), bridge.to_local(guests[1].position))
			break
	print("Closest guest separation ", closest_guests)
	check(closest_guests >= 1.0, "Bridge guests overlapped")
	check(crossed == [20, 20] and bridge_error < 0.01, "Crossing count or elevation mismatch")


func queue_recovery() -> void:
	for station in [world.ramen_kitchen, world.tea_pavilion]:
		var first: String = world.call("order_at", station == world.tea_pavilion)
		var second: String = world.call("order_at", station == world.tea_pavilion)
		check(station.seat_records[1].visit_id == second, "Seat 2 not assigned")
		check(station.cancel_visit(first), "Active cancellation failed")
		for tick in range(1200):
			await physics_frame
			if station.route_fsm.get_active_ticket() == second + "#clear":
				break
		check(payments.count(first) == 0 and payments.count(second) == 1, "Queued payout mismatch")
		check(station.cancel_visit(second), "Clear cancellation failed")
		check(not station.route_fsm.is_busy() and station.seat_records[1].state == "FREE", "Stale clear lock")
		check(not station.cancel_visit(second), "Duplicate cancel accepted")
