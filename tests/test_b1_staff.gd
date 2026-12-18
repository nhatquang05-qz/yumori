extends SceneTree

## --fixed-fps 24. Set YUMORI_B1_QA to an empty external folder for OpenGL shots.
var world: Node
var registry: FacilityRegistry3D
var spawn: GuestSpawner3D
var failures: Array[String] = []
var paid: Array[String] = []
var folder := OS.get_environment("YUMORI_B1_QA")
var checks := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok and not failures.has(msg):
		failures.append(msg)
		push_error(msg)


func shot(label: String) -> void:
	if not folder.is_empty():
		await process_frame
		root.get_texture().get_image().save_png(folder.path_join(label + ".png"))


func visitor(bid: String, species: String) -> AnimalBehaviorController3D:
	var animal := spawn.spawn_guest_at(species, registry.get_facility(bid).entrance_pos, AnimalStateMachine3D.State.IDLE)
	var ctrl := spawn.get_controller_for_animal(animal)
	var id := ctrl.guest_id
	var book := registry.reserve_facility(bid, id)
	check(book.get("mode") == "SERVICE", "No service slot at " + bid)
	animal.global_position = book.target_pos
	world._guest_active_plan[id] = {
		"building_id": bid, "facility_type": book.facility_type,
		"slot_type": "service", "slot_index": book.slot_idx,
		"visit_id": "b1_" + id, "started_service": false,
	}
	world._on_guest_world_destination_arrived(id, "fac_" + bid)
	return ctrl


func remove_visitor(ctrl: AnimalBehaviorController3D) -> void:
	var gid := ctrl.guest_id
	world._cleanup_autonomous_visit(gid, false)
	check(registry.get_guest_booking(gid).is_empty(), "Stale booking " + gid)
	spawn._on_guest_departed(gid)


func run() -> void:
	var econ: Node = root.get_node("EconomyManager")
	var bm: Node = root.get_node("BuildingManager")
	var clean: Dictionary = root.get_node("SaveManager").create_default_data()
	econ.load_from_save(clean)
	bm.load_from_save(clean)
	econ.add_currency_bn("coins", BigNumber.from_float(1e24), "b1", "b1")
	for b: BuildingData in bm.get_all_buildings():
		if not b.is_unlocked_and_active():
			bm.start_construction(b.building_id)
	bm.upgrade_bulk("main_onsen", 14)
	econ.service_revenue_earned.connect(func(_svc: String, _amount: int, vid: String, _at: Vector3) -> void:
		paid.append(vid)
	)
	world = load("res://scenes/a2/concept_a_slice.tscn").instantiate()
	spawn = world.get_node("GuestSpawner3D")
	spawn.spawning_enabled = false
	spawn.dynamic_demand_enabled = false
	spawn.max_concurrent_guests = 32
	world.populate_bath = false
	root.add_child(world)
	world.yumori_ui.hide()
	registry = world.facility_registry
	await create_timer(0.6).timeout
	check(world.bath_attendants.size() == 5, "Expected five bath attendants")
	check(not is_equal_approx(world.reception_booth._idle_time, world._reception_2._idle_time) or not is_equal_approx(world.reception_booth._idle_period, world._reception_2._idle_period), "Reception blink rhythms should be offset")
	for bid: String in ["reception", "reception_2"]:
		await desk_test(bid, "shiba" if bid == "reception" else "bear")
	await desk_test("reception", "capybara")
	for bid: String in world.bath_attendants:
		await bath_test(bid)
	var redirected := visitor("reception", "rabbit")
	world._hook_autonomous_controller(redirected)
	check(redirected.command_go_to_world_position(Vector3.ZERO, "walk"), "Redirect refused")
	check(not world.reception_booth.busy and registry.get_guest_booking(redirected.guest_id).is_empty(), "Redirect kept desk")
	remove_visitor(redirected)
	# Redirect AFTER ticket_issued during receive one-shot must cancel callback and never hide next visit's ticket.
	var post_ticket := visitor("reception", "capybara")
	var post_guest := post_ticket.get_parent() as HybridAnimal3D
	var post_vid := "b1_" + post_ticket.guest_id
	world._hook_autonomous_controller(post_ticket)
	for _t in 45:
		await process_frame
		if post_guest.current_state == "receive":
			break
	check(post_guest.current_state == "receive" and paid.count(post_vid) == 1, "Expected post-ticket receive state")
	post_ticket.start_lifecycle(AnimalStateMachine3D.State.IDLE)
	check(post_ticket.command_go_to_world_position(Vector3.ZERO, "walk"), "Post-ticket redirect refused")
	check(not world.reception_booth.is_counter_ticket_visible(), "Post-ticket redirect left stale counter ticket")
	for _t2 in 25:
		await process_frame
	check(post_guest.current_state != "happy" and paid.count(post_vid) == 1, "Cancelled post-ticket one-shot leaked happy or duplicate payment")
	remove_visitor(post_ticket)
	await create_timer(1.0).timeout
	check(registry.validate_invariants().is_empty(), "Registry invariant failure")
	print("B1 checks=", checks, " payments=", paid.size(), " failures=", failures)
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)


func desk_test(bid: String, species: String) -> void:
	var desk: ReceptionBooth3D = world.reception_booth if bid == "reception" else world._reception_2
	world.camera_rig.focus_xz(desk.global_position, true)
	world.camera_rig.zoom_to_size(8.5, true)
	await create_timer(0.12).timeout
	var prefix := bid + "_" + species
	await shot(prefix + "_idle")
	var cancel := visitor(bid, species)
	var cancelled := "b1_" + cancel.guest_id
	await create_timer(1.23).timeout
	check(desk.is_counter_ticket_visible(), "Missing ticket " + bid)
	remove_visitor(cancel)
	check(not desk.busy and not desk.is_counter_ticket_visible() and not paid.has(cancelled), "Cancel leak " + bid)
	await process_frame
	var ctrl := visitor(bid, species)
	var guest := ctrl.get_parent() as HybridAnimal3D
	var vid := "b1_" + ctrl.guest_id
	var queue := registry.reserve_facility(bid, "waiting")
	check(queue.get("mode") == "QUEUE", "Single clerk must queue " + bid)
	var received := false
	var handover := false
	var happy := false
	for i in 70:
		await process_frame
		if i == 11:
			await shot(prefix + "_bow")
		if i == 35:
			await shot(prefix + "_offer")
		if guest.current_state == "receive":
			if not handover:
				await shot(prefix + "_transfer")
			var baked := guest.sprite_3d.frame >= guest.get_receive_ticket_frame()
			check(desk.is_counter_ticket_visible() != baked, "Ticket count " + prefix)
			if baked and not received:
				await shot(prefix + "_receive")
			received = received or baked
			handover = handover or not baked
		if guest.current_state == "happy":
			happy = true
			break
	check(handover and received and happy and paid.count(vid) == 1, "Incomplete handover " + prefix)
	check(registry.get_guest_booking("waiting").get("mode") == "SERVICE", "Promotion " + bid)
	registry.release_guest("waiting")
	remove_visitor(ctrl)
	await create_timer(0.45).timeout
	# A promoted guest arriving before the previous clerk resets must wait.
	check(desk.start_serving("tap"), "Desk did not reset")
	var next := visitor(bid, species)
	check(desk.current_visit_id == "tap", "Interrupted preceding guest")
	desk.cancel_serving("tap")
	check(desk.current_visit_id == "b1_" + next.guest_id, "Promoted guest stranded")
	var gone := next.guest_id
	spawn._on_guest_departed(gone)
	await process_frame
	await process_frame
	check(not desk.busy and registry.get_guest_booking(gone).is_empty(), "Despawn stranded desk")


func bath_test(bid: String) -> void:
	var actor: Sprite3D = world.bath_attendants[bid]
	world.camera_rig.focus_xz(registry.get_facility(bid).world_pos, true)
	world.camera_rig.zoom_to_size(13.0 if bid.begins_with("main") else 8.5, true)
	await create_timer(0.12).timeout
	check(actor.is_visible_in_tree() and actor.action == "idle", "Idle " + bid)
	await shot(bid + "_idle")
	var cancel := visitor(bid, "rabbit")
	await create_timer(0.4).timeout
	var cancel_id := "b1_" + cancel.guest_id
	remove_visitor(cancel)
	check(actor.action == "clean" and not paid.has(cancel_id), "Cancelled bath " + bid)
	await process_frame
	var visitors: Array[AnimalBehaviorController3D] = []
	for i in registry.get_facility(bid).service_slots.size():
		visitors.append(visitor(bid, ["capybara", "shiba", "otter", "rabbit"][i]))
	if bid == "main_onsen_2" and visitors.size() >= 2:
		await create_timer(0.45).timeout
		var p0: Vector3 = (visitors[0].get_parent() as HybridAnimal3D).global_position
		var p1: Vector3 = (visitors[1].get_parent() as HybridAnimal3D).global_position
		check(Vector2(p0.x - p1.x, p0.z - p1.z).length() >= 1.0, "main_onsen_2 guests overlap at same position")
	var queue := registry.reserve_facility(bid, "waiting")
	check(queue.get("mode") == "QUEUE", "Bath queue " + bid)
	var served: Array[String] = []
	var prepared := false
	for ctrl in visitors:
		ctrl.service_interaction_completed.connect(world._on_autonomous_interaction_completed)
	for tick in 165:
		await process_frame
		if actor.action == "prepare" and actor.frame == 2 and not prepared:
			prepared = true
			await shot(bid + "_prepare")
		if actor.action == "care" and actor.frame == 3 and not served.has(actor.serving):
			if served.is_empty():
				await shot(bid + "_care")
			served.append(actor.serving)
		if actor.action == "clean":
			break
	check(prepared, "Prepare " + bid)
	for ctrl in visitors:
		var id := ctrl.guest_id
		check(served.has(id), "Missed towel for " + id + " at " + bid)
		check(paid.count("b1_" + id) == 1, "Single payment " + bid)
		world._on_autonomous_interaction_completed(id, "custom_service")
		check(paid.count("b1_" + id) == 1, "Duplicate completion " + bid)
		remove_visitor(ctrl)
	registry.release_guest("waiting")
	await create_timer(0.55).timeout
	check(actor.action == "clean" and actor.serving == "", "Clean " + bid)
	await shot(bid + "_clean")
	# Interrupting clean when a new guest enters must switch straight to prepare.
	var interrupt_guest := visitor(bid, "otter")
	check(actor.action == "prepare" and actor.serving == interrupt_guest.guest_id, "New guest did not interrupt clean at " + bid)
	remove_visitor(interrupt_guest)
	await create_timer(1.8).timeout
	check(actor.action == "idle", "No recovery " + bid)
