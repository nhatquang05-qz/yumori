extends SceneTree

## Phase A7.7 — Comprehensive 20-Species, 200-Animation, 800-Frame, 18-Facility,
## Cache, Animation Inspector & Multi-Density Stress QA Suite.
## Run with: --headless --fixed-fps 24 -s res://tests/test_a7_guest_animation_qa.gd

var _failures: Array[String] = []
var _passes: int = 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
	else:
		_failures.append(msg)
		push_error("[A7 FAIL] " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var econ: Node = root.get_node("EconomyManager")
	var bm: Node = root.get_node("BuildingManager")
	var save: Node = root.get_node("SaveManager")
	var col: Node = root.get_node("AnimalCollectionManager")

	var clean: Dictionary = save.create_default_data()
	econ.load_from_save(clean)
	bm.load_from_save(clean)
	col.load_from_save(clean)
	GuestAnimationManifest.clear_cache()

	# ------------------------------------------------------------------
	# 1. UNIFIED MANIFEST, 20 SPECIES, 200 ANIMATIONS, 800 FRAMES & CACHE
	# ------------------------------------------------------------------
	_assert(GuestAnimationManifest.ensure_loaded(true), "GuestAnimationManifest must load cleanly")
	var all_20: Array[String] = GuestAnimationManifest.get_all_species_ids()
	_assert(all_20.size() == 20, "Manifest must list 20 species, got %d" % all_20.size())

	var total_anims: int = 0
	var total_frames: int = 0
	for sp: String in all_20:
		var miss: Array[String] = GuestAnimationManifest.validate_species_resources(sp)
		_assert(miss.is_empty(), "Missing manifest resources for %s: %s" % [sp, ", ".join(miss)])
		var sf: SpriteFrames = GuestAnimationManifest.get_or_build_sprite_frames(sp)
		_assert(sf != null, "SpriteFrames null for " + sp)
		if sf != null:
			for act: String in GuestAnimationManifest.REQUIRED_GUEST_ACTIONS:
				var an := StringName(act)
				_assert(sf.has_animation(an), "%s missing animation %s" % [sp, act])
				if sf.has_animation(an):
					total_anims += 1
					var fc: int = sf.get_frame_count(an)
					total_frames += mini(fc, 4)
					_assert((fc >= 4) if act == "idle" else (fc == 4), "%s %s frame_count=%d" % [sp, act, fc])
					_assert(sf.get_animation_loop(an) == (act not in ["happy", "receive"]), "%s %s loop mismatch" % [sp, act])
	_assert(total_anims == 200, "Expected 200 loaded animations, got %d" % total_anims)
	_assert(total_frames == 800, "Expected 800 loaded frames, got %d" % total_frames)

	# Missing resource detection check
	var bad_miss: Array[String] = GuestAnimationManifest.validate_species_resources("nonexistent_species_a7")
	_assert(not bad_miss.is_empty(), "Missing resource detector must flag unknown species")

	# Capybara Happy A1 v2 checksum verification (never legacy 3-legged version!)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var cf := FileAccess.open("res://assets/concept_a/animals/chr_capybara_happy.png", FileAccess.READ)
	ctx.update(cf.get_buffer(cf.get_length()))
	_assert(ctx.finish().hex_encode().to_lower() == "7a8da57017b1b1d228589ebea3b5da36ee527b9a25e34697e92fece2beef6a36", "Capybara Happy must be approved A1 v2 checksum!")

	# ------------------------------------------------------------------
	# 2. STANDALONE ANIMATION INSPECTOR SMOKE TEST
	# ------------------------------------------------------------------
	var insp_scene: PackedScene = load("res://tools/animation_inspector/animation_inspector.tscn") as PackedScene
	_assert(insp_scene != null, "Animation Inspector scene must load")
	if insp_scene != null:
		var insp: Control = insp_scene.instantiate() as Control
		root.add_child(insp)
		for _i in range(3): await process_frame
		var sp_opt: OptionButton = insp.get("_opt_species") as OptionButton
		var act_opt: OptionButton = insp.get("_opt_action") as OptionButton
		var svc_opt: OptionButton = insp.get("_opt_service") as OptionButton
		_assert(sp_opt != null and sp_opt.item_count == 20, "Inspector species dropdown must have 20 items")
		_assert(act_opt != null and act_opt.item_count == 10, "Inspector action dropdown must have 10 items")
		_assert(svc_opt != null and svc_opt.item_count == 9, "Inspector service preview dropdown must have 9 modes")
		insp.call("_on_export_calibration")
		var exp_box: TextEdit = insp.get("_export_box") as TextEdit
		_assert(exp_box != null and JSON.parse_string(exp_box.text) is Dictionary, "Inspector export must produce valid calibration JSON")
		insp.queue_free()
		await process_frame

	# ------------------------------------------------------------------
	# 3. PRODUCTION WORLD: SHARED CACHE, ALL 20 SPECIES SPAWN, ALL 18 FACILITIES
	# ------------------------------------------------------------------
	econ.add_currency_bn("coins", BigNumber.from_float(1e24), "a7_unlock", "a7_unlock")
	for bd: BuildingData in bm.get_all_buildings():
		if not bd.is_unlocked_and_active():
			bm.start_construction(bd.building_id)
	bm.upgrade_bulk("guest_house", 4)
	bm.upgrade_bulk("reception", 4)
	bm.upgrade_bulk("tea_house", 4)
	bm.upgrade_bulk("main_onsen", 14)
	bm.upgrade_bulk("massage_house", 9)
	bm.upgrade_bulk("souvenir_shop", 9)

	var world: Node = (load("res://scenes/a2/concept_a_slice.tscn") as PackedScene).instantiate()
	world.set("populate_bath", false)
	root.add_child(world)
	for _i in range(4): await process_frame

	var spawner: GuestSpawner3D = world.get_node("GuestSpawner3D") as GuestSpawner3D
	spawner.spawning_enabled = false
	spawner.dynamic_demand_enabled = false
	spawner.max_concurrent_guests = 60
	for gk: String in spawner.active_controllers.keys().duplicate():
		var ck: Node = spawner.active_controllers[gk]
		if ck != null and is_instance_valid(ck) and ck.get_parent() != null:
			ck.get_parent().queue_free()
		spawner.active_controllers.erase(gk)
	spawner.active_animals.clear()

	# Shared SpriteFrames cache identity test
	var sh1: HybridAnimal3D = world.call("_make_guest", "shiba") as HybridAnimal3D
	var sh2: HybridAnimal3D = world.call("_make_guest", "shiba") as HybridAnimal3D
	_assert(sh1.sprite_3d.sprite_frames == sh2.sprite_3d.sprite_frames, "Two guests of same species must share cached SpriteFrames!")
	var cstats: Dictionary = GuestAnimationManifest.get_cache_stats()
	_assert(int(cstats.get("cache_hits", 0)) >= 2, "Shared cache must record hits, got %d" % int(cstats.get("cache_hits", 0)))
	_assert(int(cstats.get("cached_sprite_frames", 0)) <= 20, "Cached SpriteFrames must not exceed 20 species")
	sh1.queue_free()
	sh2.queue_free()

	# Spawn & test ALL 20 species + Collection recording + Save/Load compatibility
	for sp: String in all_20:
		var g: HybridAnimal3D = spawner.spawn_guest_at(sp, Vector3.ZERO, AnimalStateMachine3D.State.IDLE)
		_assert(g != null and g.species_id == sp, "Failed to spawn species " + sp)
		if g != null:
			col.record_animal_visit(sp)
			var ctrl: AnimalBehaviorController3D = spawner.get_controller_for_animal(g)
			spawner.active_controllers.erase(ctrl.guest_id)
			spawner.active_animals.erase(g)
			g.queue_free()
	_assert(col.get_discovered_count() == 20, "All 20 species recorded in AnimalCollectionManager")

	var saved_col: Dictionary = col.export_save_data()
	col.load_from_save(clean)
	_assert(col.get_discovered_count() == 0, "Clean save resets collection")
	col.load_from_save({"state": {"collection": saved_col}})
	_assert(col.get_discovered_count() == 20, "Reloaded save preserves all 20 discovered species")

	# Test ALL 18 buildings (17 service facilities + watermill landmark!)
	var all_blds: Array[BuildingData] = bm.get_all_buildings()
	_assert(all_blds.size() == 18, "Expected 18 buildings in buildings.json, got %d" % all_blds.size())
	var reg: FacilityRegistry3D = world.get("facility_registry") as FacilityRegistry3D
	var fac_nodes: Dictionary = world.get("_facility_nodes") as Dictionary
	var service_17: Array[String] = [
		"reception", "reception_2",
		"main_onsen", "main_onsen_2",
		"private_bath", "private_bath_2", "private_bath_3",
		"food_stall", "food_stall_2",
		"tea_house", "tea_house_2",
		"guest_house", "guest_house_2",
		"massage_house", "massage_house_2",
		"souvenir_shop", "souvenir_shop_2",
	]
	_assert(world.get_node_or_null("Buildings/Watermill_A2") != null or fac_nodes.has("watermill") or bm.get_building("watermill") != null, "18th building watermill present")

	for idx_f: int in range(service_17.size()):
		var bid: String = service_17[idx_f]
		var sp: String = all_20[idx_f % all_20.size()]
		var fdict: Dictionary = reg.get_facility(bid)
		_assert(not fdict.is_empty() and bool(fdict.get("unlocked", false)), "Facility %s must be registered and unlocked" % bid)
		var g: HybridAnimal3D = spawner.spawn_guest_at(sp, fdict.get("entrance_pos", Vector3.ZERO) as Vector3, AnimalStateMachine3D.State.IDLE)
		var ctrl: AnimalBehaviorController3D = spawner.get_controller_for_animal(g)
		ctrl.journey_planner = Callable()
		var ftype: String = str(fdict.get("facility_type", ""))
		var plan: Dictionary = {
			"building_id": bid, "facility_type": ftype, "service_id": "service_" + bid,
			"slot_type": "service", "slot_index": 0, "target_pos": g.global_position,
			"visit_id": "a7_fac_%s_%d" % [bid, idx_f], "started_service": false, "station": null,
		}
		world.get("_guest_active_plan")[ctrl.guest_id] = plan
		world.call("_begin_facility_service", ctrl.guest_id, ctrl, g, plan)
		for _f in range(6): await process_frame
		# Verify species NEVER changed & cancel frees slot cleanly with 0 revenue!
		_assert(g.species_id == sp, "Species mutated at " + bid)
		var pre_c: BigNumber = econ.get_balance_bn("coins").clone()
		world.call("_cleanup_autonomous_visit", ctrl.guest_id, false)
		await process_frame
		_assert(econ.get_balance_bn("coins").eq(pre_c), "Cancel at %s must pay 0 coins" % bid)
		spawner.active_controllers.erase(ctrl.guest_id)
		spawner.active_animals.erase(g)
		g.queue_free()

	# Souvenir completion: browse -> revenue -> receive ONCE -> happy ONCE -> advance!
	var g_souv: HybridAnimal3D = spawner.spawn_guest_at("lop_rabbit", fac_nodes["souvenir_shop"]["entrance_pos"] as Vector3, AnimalStateMachine3D.State.IDLE)
	var c_souv: AnimalBehaviorController3D = spawner.get_controller_for_animal(g_souv)
	c_souv.journey_planner = Callable()
	var sv_pre: int = int(econ.stats.total_guests_served)
	var p_sv: Dictionary = {
		"building_id": "souvenir_shop", "facility_type": "souvenir", "service_id": "service_souvenir_shop",
		"slot_type": "service", "slot_index": 0, "target_pos": g_souv.global_position,
		"visit_id": "a7_souv_complete", "started_service": false, "station": null,
	}
	world.get("_guest_active_plan")[c_souv.guest_id] = p_sv
	world.call("_begin_facility_service", c_souv.guest_id, c_souv, g_souv, p_sv)
	await process_frame
	_assert(g_souv.current_state == "browse", "Souvenir starts with browse, got " + g_souv.current_state)
	world.call("_on_autonomous_interaction_completed", c_souv.guest_id, "custom_service")
	var saw_sv_rec: bool = false; var saw_sv_hap: bool = false; var sv_esc: bool = false
	for _f in range(90):
		await process_frame
		if g_souv.current_state == "receive": saw_sv_rec = true
		if g_souv.current_state == "happy": saw_sv_hap = true
		if saw_sv_hap and g_souv.current_state != "happy" and c_souv.active:
			sv_esc = true
			break
	_assert(saw_sv_rec and saw_sv_hap and sv_esc, "Souvenir completion plays receive -> happy -> advance (rec=%s hap=%s esc=%s)" % [str(saw_sv_rec), str(saw_sv_hap), str(sv_esc)])
	_assert(int(econ.stats.total_guests_served) - sv_pre == 1, "Souvenir completion awards revenue exactly ONCE")
	# Despawn safety: trigger happy then immediately queue_free() -> must NOT error on timeout!
	g_souv.play_once_then("happy", func() -> void: pass)
	spawner.active_controllers.erase(c_souv.guest_id)
	spawner.active_animals.erase(g_souv)
	g_souv.queue_free()
	for _f in range(30): await process_frame

	_assert(reg.validate_invariants().is_empty(), "FacilityRegistry invariants after 18-facility checks: %s" % str(reg.validate_invariants()))

	# ------------------------------------------------------------------
	# 4. MULTI-DENSITY STRESS & PERFORMANCE BENCHMARK (LOW=4, NORMAL=8, HIGH=14)
	# ------------------------------------------------------------------
	var densities: Array[Array] = [["LOW", 4], ["NORMAL", 8], ["HIGH", 14]]
	for dspec: Array in densities:
		var dname: String = str(dspec[0])
		var target_n: int = int(dspec[1])
		# Reset guests
		for gk: String in spawner.active_controllers.keys().duplicate():
			var ck: Node = spawner.active_controllers[gk]
			if ck != null and is_instance_valid(ck) and ck.get_parent() != null:
				ck.get_parent().queue_free()
			spawner.active_controllers.erase(gk)
		spawner.active_animals.clear()
		reg.release_all_guests() if reg.has_method("release_all_guests") else null
		await process_frame

		spawner.max_concurrent_guests = target_n
		spawner.spawning_enabled = true
		for i: int in range(target_n):
			var sp_id: String = all_20[(i * 3) % 20]
			spawner.spawn_arriving_guest(sp_id)

		var t0_usec: int = Time.get_ticks_usec()
		var mem_start: float = float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
		var wip_frames: int = 0
		var animal_frames: int = 0
		var stuck_rec_start: int = 0
		for _f in range(600): # 25s @ 24fps
			await process_frame
			for a_v: Variant in spawner.active_animals:
				if not is_instance_valid(a_v): continue
				var an: HybridAnimal3D = a_v as HybridAnimal3D
				var ct: AnimalBehaviorController3D = spawner.get_controller_for_animal(an)
				if ct == null: continue
				animal_frames += 1
				if an.current_state == "walk" and ct.actual_speed_mps < 0.08:
					wip_frames += 1
		var elapsed_ms: float = float(Time.get_ticks_usec() - t0_usec) / 1000.0
		var avg_ms: float = elapsed_ms / 600.0
		var mem_end: float = float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
		var inv_err: Array = reg.validate_invariants()
		var visited_n: int = 0
		var total_v: int = 0
		for fid: String in reg.get_all_facility_ids():
			var cv: int = int(reg.get_facility(fid).get("completed_visits", 0))
			total_v += cv
			if cv > 0: visited_n += 1
		print("A7_BENCH %s(n=%d) avg_ms=%.3f mem=%.1f->%.1fMB anim_frames=%d wip=%d visits=%d distinct=%d inv_errs=%d cache=%s" % [
			dname, target_n, avg_ms, mem_start, mem_end, animal_frames, wip_frames, total_v, visited_n, inv_err.size(), str(GuestAnimationManifest.get_cache_stats())
		])
		_assert(inv_err.is_empty(), "Stress %s invariant errors: %s" % [dname, str(inv_err)])
		_assert(wip_frames <= maxi(10, int(animal_frames * 0.01)), "Stress %s walk-in-place too high: %d/%d" % [dname, wip_frames, animal_frames])

	world.queue_free()
	await process_frame
	if _failures.is_empty():
		print("[PASS] test_a7_guest_animation_qa: ALL %d CHECKS PASSED" % _passes)
		quit(0)
	else:
		print("[FAIL] test_a7_guest_animation_qa: %d failures (%d passed)" % [_failures.size(), _passes])
		quit(1)
