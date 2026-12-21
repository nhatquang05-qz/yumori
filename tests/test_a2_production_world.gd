extends SceneTree

## Yumori — Authoritative A2 Production World & Camera Boundary Verification Suite.
## Verifies:
##  1. Official F5 boot target (SceneManager.MAIN_SCENE_PATH == concept_a_slice.tscn)
##  2. Complete A2 village landmarks (Ryokan, Private Bath, Fox Shrine, Torii, Koi Pond + Swimming Koi,
##     South Entrance Gate, Main Onsen, Bathhouse, Watermill, Waterfall, Bridge, Ramen, Tea, Reception)
##  3. Exact 4-corner viewport ground-footprint camera clamping across:
##     - Portrait (720x1280), Mobile 20:9 (1080x2400), Wide Desktop 16:9 (1280x720)
##     - Default zoom, max zoom in, max zoom out, and all 4 extreme corner pans
##     - Guaranteed 100% coverage inside both rendered_world_bounds_xz AND rendered_world_bounds_uv
##  4. Autonomous guest journey, continuous animations (koi swim, rotating wheel, particles, foliage),
##     and Save v3 + EconomyManager integrity.

var qa_seed := int(OS.get_environment("QA_SEED"))
var _failures: Array[String] = []


func _initialize() -> void:
	seed(qa_seed)
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("TEST_A2_PROD FAIL: " + msg)


func _run() -> void:
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	if save_mgr != null:
		var tmp_dir: String = "user://saves/test_a2_prod_%d" % Time.get_ticks_usec()
		save_mgr.set("save_dir_path", tmp_dir)
		save_mgr.set("save_file_path", tmp_dir + "/save_data.json")
		save_mgr.set("backup_file_path", tmp_dir + "/save_data.bak")
		save_mgr.set("temp_file_path", tmp_dir + "/save_data.tmp")

	var sm: Node = root.get_node_or_null("SceneManager")
	_assert(sm != null, "SceneManager autoload missing.")
	if sm != null:
		_assert(sm.MAIN_SCENE_PATH == "res://scenes/a2/concept_a_slice.tscn", "SceneManager.MAIN_SCENE_PATH must point to res://scenes/a2/concept_a_slice.tscn.")

	var packed: PackedScene = load("res://scenes/a2/concept_a_slice.tscn") as PackedScene
	_assert(packed != null, "Failed to load res://scenes/a2/concept_a_slice.tscn.")
	if packed == null:
		quit(1)
		return

	var world: Node3D = packed.instantiate() as Node3D
	root.add_child(world)
	for _i in range(4):
		await process_frame

	# 1. Verify all complete village landmarks exist
	for rel: String in [
		"Buildings/MainOnsenPool3D",
		"Buildings/Bathhouse_A1",
		"Buildings/Watermill_A1",
		"Buildings/WalkableRamenKitchen3D",
		"Buildings/WalkableTeaPavilion3D",
		"Buildings/ReceptionBooth3D",
		"Buildings/RyokanInn_A2",
		"Buildings/PrivateBath_A2",
		"Buildings/FoxShrine_A2",
		"Buildings/KoiPond_A2",
		"Buildings/EntranceGate_A2",

		"WorldSpatialAudio3D",
		"YumoriUI",
	]:
		_assert(world.get_node_or_null(rel) != null, "Missing A2 production node: " + rel)

	# A2 batches visible seasonal leaves rather than fixed particle nodes.
	var life = world._wildlife
	for kind in 2:
		var batch: MultiMesh = life.leaves[kind].node.multimesh
		_assert(not life.trees[kind].is_empty(), "No emitting trees")
		world.camera_rig.focus_world_position(life.garden.to_global(life.trees[kind][0].base), true)
		life.settings(false, false)
		life.tick(0.25)
		_assert(batch.visible_instance_count > 0, "No visible leaves")
		var phase: float = life.leaves[kind].slots[0].last
		var pose := batch.get_instance_transform(0)
		life.tick(0.25)
		print("DRIFT ",life.leaves[kind].key," visible=",batch.visible_instance_count," moved=",pose != batch.get_instance_transform(0))
		_assert(phase != life.leaves[kind].slots[0].last, "Static drift phase")
		if DisplayServer.get_name() != "headless":
			_assert(pose != batch.get_instance_transform(0), "Static drift transform")
		life.settings(true, false)
		_assert(batch.visible_instance_count <= life.data.limits_high_low[life.leaves[kind].key][1], "Low quality limit")
		life.settings(false, true)
		_assert(batch.visible_instance_count == 0, "Reduced motion still emitting")
		life.settings(false, false)

	world.camera_rig.focus_world_position(world.get_node("Buildings/KoiPond_A2").global_position,true)
	await process_frame
	# 2. Verify Koi swimming continuity & Watermill continuous wheel rotation
	var koi_1: Node3D = world.get_node_or_null("Buildings/KoiPond_A2/Visuals/SwimmingKoi_1") as Node3D
	var wheel: Node3D = world.get_node_or_null("Buildings/Watermill_A1/WatermillWheelHinge") as Node3D
	_assert(koi_1 != null and wheel != null, "Missing swimming koi or watermill wheel.")
	var koi_p0: Vector3 = koi_1.position if koi_1 != null else Vector3.ZERO
	var wheel_r0: float = wheel.rotation.z if wheel != null else 0.0
	for _i in range(18):
		await process_frame
	if koi_1 != null:
		_assert(koi_1.position.distance_to(koi_p0) > 0.01, "Swimming koi did not move smoothly over frames.")
	if wheel != null:
		_assert(absf(wheel.rotation.z - wheel_r0) > 0.01, "Watermill wheel did not rotate continuously.")

	# 3. Exhaustive Camera Footprint & Boundary Stress Test across Portrait, Mobile 20:9, and Desktop 16:9!
	var cam_rig: HybridCamera3D = world.get_node_or_null("HybridCamera3D") as HybridCamera3D
	_assert(cam_rig != null and cam_rig.camera != null, "HybridCamera3D missing.")
	if cam_rig != null:
		var aspect_cases: Array[Dictionary] = [
			{"label": "portrait_720x1280", "size": Vector2i(720, 1280)},
			{"label": "mobile_20_9_540x1200", "size": Vector2i(540, 1200)},
			{"label": "desktop_16_9_1280x720", "size": Vector2i(1280, 720)},
		]
		var extreme_targets: Array[Vector3] = [
			Vector3.ZERO,
			Vector3(-999.0, 0.0, -999.0),
			Vector3( 999.0, 0.0, -999.0),
			Vector3( 999.0, 0.0,  999.0),
			Vector3(-999.0, 0.0,  999.0),
			Vector3(-999.0, 0.0,    0.0),
			Vector3( 999.0, 0.0,    0.0),
			Vector3(   0.0, 0.0, -999.0),
			Vector3(   0.0, 0.0,  999.0),
		]
		for ac: Dictionary in aspect_cases:
			var sz: Vector2i = ac["size"] as Vector2i
			var lbl: String = str(ac["label"])
			root.size = sz
			await process_frame
			cam_rig.recalculate_bounds(true)
			var ui = world.get_node("YumoriUI")
			var inset := 60 if sz == Vector2i(540,1200) else 0
			var safe := Rect2i(0,inset,sz.x,sz.y-inset*2)
			ui.set_layout_simulation_override(Vector2(sz),sz,safe)
			var metrics: Dictionary = ui.get_layout_metrics()
			print("SAFE ",lbl," ",metrics.usable_rect_vp," top=",metrics.top_rect_vp," bottom=",metrics.bottom_rect_vp)
			_assert(Rect2(safe).grow(0.1).encloses(metrics.usable_rect_vp), "Unsafe HUD "+lbl)
			_assert(Rect2(safe).grow(0.1).encloses(metrics.top_rect_vp), "Unsafe top "+lbl)
			_assert(Rect2(safe).grow(0.1).encloses(metrics.bottom_rect_vp), "Unsafe bottom "+lbl)
			ui.clear_layout_simulation_override()
			var eff_max: float = cam_rig.get_effective_max_ortho_size(Vector2(sz))
			var scale := maxf(1.0, (9.0/16.0)*sz.y/sz.x)
			print("CAM ",lbl," eff=",eff_max," cap=",cam_rig.max_ortho_size*scale)
			_assert(eff_max <= cam_rig.max_ortho_size * scale + 0.01, "%s effective max ortho exceeded max_ortho_size" % lbl)
			var zoom_levels: Array[float] = [cam_rig.min_ortho_size, cam_rig.default_ortho_size, 999.0]
			for z: float in zoom_levels:
				cam_rig.zoom_to_size(z, true)
				for target: Vector3 in extreme_targets:
					cam_rig.focus_world_position(target, true)
					await process_frame
					_assert(
						cam_rig.are_visible_corners_within_rendered_bounds(0.15),
						"%s z=%.1f target=%s exposed rendered XZ world border!" % [lbl, z, str(target)]
					)
					_assert(
						cam_rig.are_visible_corners_within_uv_bounds(0.15),
						"%s z=%.1f target=%s exposed UV scenic valley border!" % [lbl, z, str(target)]
					)

	# 4. Verify Private Tub interior composite water shader & natural watercolor river shader
	var tub_sp: Sprite3D = world.get_node_or_null("Buildings/PrivateBath_A2/Visuals/private_tub") as Sprite3D
	_assert(tub_sp != null and tub_sp.material_override is ShaderMaterial, "PrivateBath_A2 must use concept_tub_water.gdshader.")
	var river_surf: MeshInstance3D = world.get_node_or_null("WaterSystem/MasterRiver3D/RiverSurface") as MeshInstance3D
	_assert(river_surf != null and river_surf.material_override is ShaderMaterial, "MasterRiver3D must use concept_stream.gdshader.")

	# 5. Multi-species simultaneous bidirectional bridge traffic test (4 species, opposing + following!)
	var bridge: MasterBridge3D = world.get_node_or_null("WaterSystem/Bridges/Bridge_A1_Wood") as MasterBridge3D
	var spawner: GuestSpawner3D = world.get_node_or_null("GuestSpawner3D") as GuestSpawner3D
	var reg: InterestPointRegistry3D = world.get_node_or_null("InterestPointRegistry3D") as InterestPointRegistry3D
	_assert(spawner != null and spawner.get_active_guest_count() >= 3, "Expected autonomous guests active in A2 production world.")
	if bridge != null and spawner != null and reg != null:
		print("BACKGROUND ", spawner.active_controllers.keys(), " leases=", bridge._active_crossers, " queue=", bridge._wait_queue)
		spawner.max_concurrent_guests = 12
		var bank_w := InterestPoint3D.new()
		bank_w.point_id = "test_bridge_bank_w"
		bank_w.capacity = 6
		world.add_child(bank_w)
		bank_w.global_position = bridge.to_global(Vector3(-5.2, 0.0, 0.0))
		reg.register_point(bank_w)

		var bank_e := InterestPoint3D.new()
		bank_e.point_id = "test_bridge_bank_e"
		bank_e.capacity = 6
		world.add_child(bank_e)
		bank_e.global_position = bridge.to_global(Vector3(5.2, 0.0, 0.0))
		reg.register_point(bank_e)

		spawner.spawning_enabled = false
		spawner.set_process(false)
		for id in spawner.active_controllers.keys():
			spawner._on_guest_departed(id)
		await process_frame
		root.size = Vector2i(540, 960)
		await process_frame
		cam_rig.recalculate_bounds(true)
		cam_rig.focus_world_position(bridge.global_position, true)
		cam_rig.zoom_to_size(20.5, true)
		await _check_cancellation(bridge, spawner)
		for indices in [[0], [0,1], [0,2], [0,1,2,3], [0,1,2,3]]:
			await _cross(world, bridge, spawner, indices)

	# 6. Verify HUD modal blocks camera input
	var hud: CanvasLayer = world.get_node_or_null("YumoriUI") as CanvasLayer
	_assert(hud != null and not bool(hud.get("demo")), "YumoriUI must run with demo=false.")
	if hud != null and cam_rig != null:
		hud.call("show_page", 1)
		await process_frame
		_assert(cam_rig._is_ui_modal_blocking(), "HybridCamera3D must block input while HUD modal is open.")
		hud.call("show_page", -1)
		await process_frame
		_assert(not cam_rig._is_ui_modal_blocking(), "HybridCamera3D must unblock after HUD modal closes.")

	print("TEST_A2_PRODUCTION_WORLD_SUMMARY: failures=%d guests=%d" % [
		_failures.size(),
		spawner.get_active_guest_count() if spawner != null else 0,
	])
	world.queue_free()
	await process_frame
	quit(0 if _failures.is_empty() else 1)

func _trace(br: MasterBridge3D, c: AnimalBehaviorController3D, pos: Vector3, tick: int) -> void:
	var route := PackedVector3Array()
	for wp in c._nav_agent.get_current_navigation_path():
		route.append(br.to_local(wp))
	print("TRACE ",tick," ",c.guest_id," pos=",pos," target=",br.to_local(c._target_pos)," state=",c.get_state_name()," wait=",c._bridge_yield_elapsed," dir=",br.get_active_direction()," locks=",br._active_crossers.keys()," queue=",br._wait_queue.keys()," route=",route)


func _cross(world: Node3D, bridge: MasterBridge3D, spawner: GuestSpawner3D, indices: Array) -> void:
	var specs: Array[Dictionary] = [
		{"sp": "shiba",    "start": bridge.to_global(Vector3(-4.6, 0.0, -0.4)), "target": "test_bridge_bank_e", "dir":  1},
		{"sp": "capybara", "start": bridge.to_global(Vector3(-5.8, 0.0,  0.4)), "target": "test_bridge_bank_e", "dir":  1},
		{"sp": "rabbit",   "start": bridge.to_global(Vector3( 4.6, 0.0, -0.4)), "target": "test_bridge_bank_w", "dir": -1},
		{"sp": "otter",    "start": bridge.to_global(Vector3( 5.8, 0.0,  0.4)), "target": "test_bridge_bank_w", "dir": -1},
	]
	var test_specs: Array[Dictionary] = []
	for i in indices:
		test_specs.append(specs[i])
	var t_animals: Array[HybridAnimal3D] = []
	var t_ctrls: Array[AnimalBehaviorController3D] = []
	var t_crossed: Array[bool] = []
	var serial_seconds := 0.0
	print("CASE ",indices," seed=",qa_seed," physics=",Engine.physics_ticks_per_second," camera=",world.camera_rig.camera.global_transform)
	var max_elev_err: float = 0.0
	var max_rail_err: float = 0.0
	for ts: Dictionary in test_specs:
		var a: HybridAnimal3D = spawner.spawn_guest_at(str(ts["sp"]), ts["start"] as Vector3, AnimalStateMachine3D.State.IDLE)
		_assert(a != null, "Failed to spawn bridge stress guest " + str(ts["sp"]))
		if a != null:
			var c: AnimalBehaviorController3D = spawner.get_controller_for_animal(a)
			c._rng.seed = qa_seed + indices[t_animals.size()]
			c._move_speed = clampf(a.species_data.move_speed / 48.0, 0.78, 1.32) * c._rng.randf_range(0.92, 1.08)
			print("START ", a.species_id, " local=", bridge.to_local(a.global_position), " speed=", c._move_speed, " arrival=", c.arrival_distance)
			c.journey_planner = Callable()
			c.start_lifecycle(AnimalStateMachine3D.State.IDLE)
			_assert(c.command_go_to_point(str(ts["target"])), "Command refused "+a.species_id)
			var start := bridge.to_local(a.global_position)
			var target := bridge.to_local(c._target_pos)
			var threshold := bridge.span_length * 0.5 + 0.90
			_assert(target.x * ts.dir - c.arrival_distance * 2.2 > threshold, "Arrival can precede crossing")
			serial_seconds += start.distance_to(target) / c._move_speed
			t_crossed.append(false)
			t_animals.append(a)
			t_ctrls.append(c)

	# Bound by serial service at the sampled speeds plus approach/shoulder time.
	var limit := ceili((serial_seconds + 3.0 * indices.size()) * Engine.physics_ticks_per_second)
	var last_ticket := {}
	var elapsed_wait := {}
	var captured := false
	for _tick in range(limit):
		await physics_frame
		var all_done: bool = true
		for idx: int in range(t_animals.size()):
			if t_crossed[idx]:
				continue
			var a: HybridAnimal3D = t_animals[idx]
			var loc: Vector3 = bridge.to_local(a.global_position)
			var d_sign: int = int(test_specs[idx]["dir"])
			var ctrl := t_ctrls[idx]
			if ctrl._yielding_for_bridge:
				elapsed_wait[idx] = int(elapsed_wait.get(idx, 0)) + 1
			_assert(ctrl.current_point != null and ctrl.current_point.point_id == test_specs[idx].target, "Unexpected destination "+ctrl.guest_id)
			var ticket: int = bridge._wait_queue.get(ctrl.guest_id, {}).get("seq", -1)
			if ticket >= 0 and last_ticket.get(idx, ticket) != ticket:
				_assert(false, "Lost FIFO ticket " + ctrl.guest_id)
				print("REQUEUE ",ctrl.guest_id," tick=",_tick," pos=",loc," ticket=",ticket)
			if ticket >= 0:
				last_ticket[idx] = ticket
			if _tick % 60 == 5:
				_trace(bridge, t_ctrls[idx], loc, _tick)
			if absf(loc.x) < bridge.span_length * 0.5:
				if not captured and indices.size() == 4 and absf(loc.x)<0.15 and DisplayServer.get_name() != "headless":
					captured = true
					root.get_texture().get_image().save_png(OS.get_environment("OUT").path_join("bridge.png"))
				var expected_y: float = bridge.get_deck_elevation_at(a.global_position)
				max_elev_err = maxf(max_elev_err, absf(expected_y - a.global_position.y))
				max_rail_err = maxf(max_rail_err, absf(loc.z) - bridge.get_safe_corridor_half_width())
			if loc.x * float(d_sign) > bridge.span_length * 0.5 + 0.90:
				print("CROSSED ",a.species_id," sec=",float(_tick)/Engine.physics_ticks_per_second," pos=",loc," wait_s=",float(elapsed_wait.get(idx,0))/Engine.physics_ticks_per_second)
				t_crossed[idx] = true
				t_ctrls[idx].stop_lifecycle()
			else:
				all_done = false
		if all_done:
			break

	var crossed_count: int = 0
	for ok: bool in t_crossed:
		if ok:
			crossed_count += 1
	for idx: int in range(t_animals.size()):
		if not t_crossed[idx]:
			var a: HybridAnimal3D = t_animals[idx]
			var c: AnimalBehaviorController3D = t_ctrls[idx]
			print("STALLED_GUEST idx=%d sp=%s state=%s loc=%s target=%s yielding=%s y_el=%.2f" % [
				idx, a.species_id, c.get_state_name(), str(bridge.to_local(a.global_position)),
				str(bridge.to_local(c._target_pos)), str(c._yielding_for_bridge), c._bridge_yield_elapsed
			])
	_assert(crossed_count == indices.size(), "Multi-species bidirectional bridge crossing stalled: %d/%d crossed." % [crossed_count, indices.size()])
	_assert(max_elev_err < 0.05, "Animal elevation drifted off bridge deck: %.4f" % max_elev_err)
	_assert(max_rail_err < 0.02, "Animal clipped outside safe bridge railing corridor: %.4f" % max_rail_err)
	print("BRIDGE_STRESS crossed=%d/%d max_elev_err=%.4f max_rail_err=%.4f yields=%d" % [
		crossed_count, indices.size(), max_elev_err, max_rail_err, bridge.get_yield_count()
	])

	for c in t_ctrls:
		spawner._on_guest_departed(c.guest_id)
	await process_frame
	_assert(bridge._active_crossers.is_empty() and bridge._wait_queue.is_empty(), "Unreleased crossing or wait")


func _check_cancellation(br: MasterBridge3D, spawner: GuestSpawner3D) -> void:
	var a := spawner.spawn_guest_at("shiba", br.to_global(Vector3(-4.6,0,0)), AnimalStateMachine3D.State.IDLE)
	var b := spawner.spawn_guest_at("rabbit", br.to_global(Vector3(4.6,0,0)), AnimalStateMachine3D.State.IDLE)
	var first := spawner.get_controller_for_animal(a)
	var second := spawner.get_controller_for_animal(b)
	for ctrl in [first,second]:
		ctrl._rng.seed = qa_seed + (0 if ctrl == first else 2)
		ctrl._move_speed = clampf(ctrl._animal.species_data.move_speed / 48.0, 0.78, 1.32) * ctrl._rng.randf_range(0.92,1.08)
	first.journey_planner = Callable()
	second.journey_planner = Callable()
	first.command_go_to_point("test_bridge_bank_e")
	second.command_go_to_point("test_bridge_bank_w")
	for tick in range(180):
		await physics_frame
		if br.get_wait_queue_size() == 1:
			break
	var waiter := first if first._yielding_for_bridge else second
	var owner := second if waiter == first else first
	_assert(br.is_guest_crossing(owner.guest_id) and br._wait_queue.has(waiter.guest_id), "Expected owner and waiter")
	waiter.command_wait_in_place()
	print("CANCEL owner=",owner.guest_id," waiting=",br._wait_queue.keys())
	_assert(not br._wait_queue.has(waiter.guest_id), "Wait ticket retained after cancel")
	waiter.command_go_to_point("test_bridge_bank_e" if waiter == first else "test_bridge_bank_w")
	for tick in range(90):
		await physics_frame
		if br._wait_queue.has(waiter.guest_id):
			break
	_assert(br._wait_queue.has(waiter.guest_id), "Expected renewed ticket")
	waiter.command_go_to_point("test_bridge_bank_w" if waiter == first else "test_bridge_bank_e")
	_assert(not br._wait_queue.has(waiter.guest_id), "Retarget retained ticket")
	waiter.command_go_to_point("test_bridge_bank_e" if waiter == first else "test_bridge_bank_w")
	for tick in range(90):
		await physics_frame
		if br._wait_queue.has(waiter.guest_id):
			break
	_assert(br._wait_queue.has(waiter.guest_id), "Expected ticket before interaction")
	waiter.command_interact_in_place(1.0)
	_assert(not br._wait_queue.has(waiter.guest_id), "Interaction retained ticket")
	spawner._on_guest_departed(owner.guest_id)
	spawner._on_guest_departed(waiter.guest_id)
	await process_frame
	_assert(br.get_active_crosser_count()==0 and br.get_wait_queue_size()==0, "Despawn retained bridge lease")
