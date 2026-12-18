class_name WalkableRamenKitchen3D
extends Node3D

## Yumori A1 Walkable Open-Kitchen Ramen Station (SERVICE.md & Art/03_Ramen.png layout).
## Features:
##  - Walkable interior floor from right side Entry door -> left Prep -> right Cook stove -> front Pass counter
##  - Independent walking StaffActor3D (zero static fixed-center sprite, zero teleport!)
##  - 3 customer seats (Seat 1..3) with distinct foot stand markers & tabletop prop placement markers
##  - External Queue point when all 3 seats are full (4th guest waits cleanly outside)
##  - Dynamic boiling pot steam (intensifies during Cook, drops when bowl is lifted!)
##  - Hinged swinging lantern (HingedMechanism3D.LANTERN), sliding side door (SLIDING_DOOR), top-pinned wind noren
##  - Exact cancellation, reload, and table-clearing recovery; pays strictly ONCE via EconomyManager on guest completion!

signal order_started(visit_id: String, seat_idx: int)
signal dish_delivered(visit_id: String, seat_idx: int)
signal service_completed(visit_id: String, seat_idx: int)
signal service_cancelled(visit_id: String, seat_idx: int)

const BOWL_TEX_PATH: String = "res://assets/master_world/dining/bowl.png"
const POT_TEX_PATH: String = "res://assets/master_world/dining/pot.png"
const STOOL_TEX_PATH: String = "res://assets/master_world/dining/stool.png"
const TABLE_TEX_PATH: String = "res://assets/master_world/dining/table.png"
const NOREN_TEX_PATH: String = "res://assets/master_world/dining/red_noren.png"
const LANTERN_TEX_PATH: String = "res://assets/master_world/dining/lantern.png"
const STAFF_NOREN_SHADER: String = "res://shaders/master_world/master_staff_noren.gdshader"

@export var concept_art := false
@export var isometric_yaw_deg: float = 45.0
@export var staff_species_id: String = "cat" # Matches Art/01_Concept_A.png Calico Cat Chef (or "shiba")
@export var prep_duration_sec: float = 1.2
@export var cook_duration_sec: float = 1.6
@export var pass_duration_sec: float = 0.65
@export var eat_duration_sec: float = 4.2
@export var clear_duration_sec: float = 0.7

var kitchen_root: Node3D = null
var staff_actor: StaffActor3D = null
var entry_door: HingedMechanism3D = null
var hanging_lantern: HingedMechanism3D = null
var pot_steam: CPUParticles3D = null

## Distinct foot markers vs tabletop prop anchors
var marker_entry: Marker3D = null
var marker_prep: Marker3D = null
var marker_cook: Marker3D = null
var marker_pass: Marker3D = null
var seat_points: Array[InterestPoint3D] = []       # Seat 1..3 customer foot anchors
var seat_prop_anchors: Array[Marker3D] = []        # Tabletop bowl anchors (separate from feet!)
var seat_bowl_sprites: Array[Sprite3D] = []        # Placed bowls per seat
var clear_markers: Array[Marker3D] = []            # Inner-counter Clear foot markers per seat
var queue_point: InterestPoint3D = null            # External queue when all 3 seats occupied

## Seat & Order State
## seat_records[i] = { state: "FREE"|"RESERVED"|"ORDERED"|"SERVED"|"EATING"|"NEEDS_CLEAR", visit_id, animal, eat_timer }
var seat_records: Array[Dictionary] = []
var route_fsm: ServiceRouteStateMachine = ServiceRouteStateMachine.new()
var _order_queue: Array[Dictionary] = []           # FIFO { kind: "COOK"|"CLEAR", visit_id, seat_idx }
var _active_job: Dictionary = {}
var _bowl_tex: Texture2D = null
var _pot_tex: Texture2D = null
var _event_log: Array[String] = []


func _ready() -> void:
	add_to_group("walkable_ramen_kitchens")
	_bowl_tex = ConceptArt.texture("food/food_ramen") if concept_art else ConceptArt.optional_texture(BOWL_TEX_PATH)
	_pot_tex = null if concept_art else ConceptArt.optional_texture(POT_TEX_PATH)
	_build_kitchen_layout()
	_wire_route_signals()


func setup_staff(asset_registry: AssetRegistry, animal_database: AnimalDatabase) -> bool:
	if staff_actor == null:
		staff_actor = StaffActor3D.new()
		staff_actor.name = "ChefActor3D"
		add_child(staff_actor)
	staff_actor.concept_art = concept_art
	var ok: bool = staff_actor.setup_staff_role("cat_ramen", staff_species_id, asset_registry, animal_database) if concept_art else staff_actor.setup_species(staff_species_id, asset_registry, animal_database)
	if ok and marker_entry != null:
		staff_actor.global_position = Vector3(marker_entry.global_position.x, 0.0, marker_entry.global_position.z)
		if not staff_actor.arrived_at_target.is_connected(_on_staff_arrived):
			staff_actor.arrived_at_target.connect(_on_staff_arrived)
	if ok and concept_art and not staff_actor.route_blocked.is_connected(_on_route_blocked):
		staff_actor.route_blocked.connect(_on_route_blocked)
	return ok


func _on_route_blocked() -> void:
	if not _active_job.is_empty():
		cancel_visit(str(_active_job["visit_id"]))


func has_free_seat() -> bool:
	return _find_free_seat() != -1


func get_occupied_seat_count() -> int:
	var n: int = 0
	for rec: Dictionary in seat_records:
		if str(rec["state"]) != "FREE":
			n += 1
	return n


func reserve_seat(visit_id: String) -> int:
	if visit_id.is_empty():
		return -1
	for i: int in range(seat_records.size()):
		if str(seat_records[i]["visit_id"]) == visit_id:
			return i
	var idx: int = _find_free_seat()
	if idx == -1:
		return -1
	seat_records[idx]["state"] = "RESERVED"
	seat_records[idx]["visit_id"] = visit_id
	seat_records[idx]["animal"] = null
	seat_records[idx]["eat_timer"] = 0.0
	_log("RESERVE ticket=%s seat=%d" % [visit_id, idx + 1])
	return idx


func place_order(visit_id: String, animal: HybridAnimal3D) -> bool:
	var idx: int = _find_seat_by_visit(visit_id)
	if idx == -1:
		idx = reserve_seat(visit_id)
	if idx == -1:
		return false
	var rec: Dictionary = seat_records[idx]
	if str(rec["state"]) != "RESERVED":
		return false
	rec["state"] = "ORDERED"
	rec["animal"] = animal
	if animal != null and is_instance_valid(animal):
		var seat_xz := Vector3(seat_points[idx].global_position.x, 0.0, seat_points[idx].global_position.z)
		var sit_cb := func() -> void:
			if idx < seat_records.size() and str(seat_records[idx]["visit_id"]) == visit_id and is_instance_valid(animal):
				if not animal.set_state("sit", true):
					animal.set_state("idle", true)
		var ctrl: AnimalBehaviorController3D = null
		for ch: Node in animal.get_children():
			if ch is AnimalBehaviorController3D:
				ctrl = ch as AnimalBehaviorController3D
				break
		if ctrl != null and is_inside_tree():
			ctrl.command_step_to_world_position(seat_xz, sit_cb, 0.85)
		else:
			# Controller-less direct test/manual tap diner: place only if freshly spawned at origin
			if animal.global_position.length_squared() < 0.001:
				animal.global_position = seat_xz
			sit_cb.call()
	_order_queue.append({"kind": "COOK", "visit_id": visit_id, "seat_idx": idx})
	_log("ORDER ticket=%s seat=%d" % [visit_id, idx + 1])
	order_started.emit(visit_id, idx)
	_try_dispatch_next_job()
	return true


func cancel_visit(visit_id: String) -> bool:
	if visit_id.is_empty():
		return false
	var idx: int = _find_seat_by_visit(visit_id)
	if idx == -1:
		return false
	# Remove any queued jobs for this visit
	for qi: int in range(_order_queue.size() - 1, -1, -1):
		if str(_order_queue[qi].get("visit_id", "")) == visit_id:
			_order_queue.remove_at(qi)
	# Abort active route if chef is currently cooking/clearing this visit
	if str(_active_job.get("visit_id", "")) == visit_id:
		route_fsm.cancel(route_fsm.get_active_ticket())
		_active_job.clear()
		if staff_actor != null:
			_set_work_surface(&"")
			staff_actor.cancel_all()
			_return_staff_to_entry()
		_set_pot_steam_cooking(false)
	# Clear tabletop prop & free seat lock cleanly (0 Coins paid!)
	set_seat_bowl_stage(idx, "none", false)
	if concept_art:
		kitchen_root.get_node("Stool_%d" % (idx + 1)).show()
	seat_records[idx]["state"] = "FREE"
	seat_records[idx]["visit_id"] = ""
	seat_records[idx]["animal"] = null
	seat_records[idx]["eat_timer"] = 0.0
	seat_records[idx]["bowl_stage"] = "none"
	_log("CANCEL ticket=%s seat=%d (0 Coins)" % [visit_id, idx + 1])
	service_cancelled.emit(visit_id, idx)
	_try_dispatch_next_job()
	return true


func get_event_log() -> Array[String]:
	return _event_log.duplicate()


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	# Update sliding side door based on staff proximity to Entry
	if entry_door != null and staff_actor != null and marker_entry != null:
		var d_entry: float = staff_actor.get_feet_world_position().distance_to(Vector3(marker_entry.global_position.x, 0.0, marker_entry.global_position.z))
		if concept_art:
			var feet := kitchen_root.to_local(staff_actor.global_position)
			entry_door.set_opened(feet.x > 1.28 or (staff_actor.is_walking and not route_fsm.is_busy()))
		else:
			entry_door.set_opened(d_entry < 1.15)

	# Tick seated guests who are actively eating their delivered ramen
	for i: int in range(seat_records.size()):
		var rec: Dictionary = seat_records[i]
		if str(rec["state"]) == "EATING":
			var raw_cur: Variant = rec.get("animal")
			if raw_cur != null and not is_instance_valid(raw_cur):
				cancel_visit(str(rec["visit_id"]))
				continue
			rec["eat_timer"] = float(rec["eat_timer"]) + dt
			var cur_anim: HybridAnimal3D = raw_cur as HybridAnimal3D if (raw_cur != null and is_instance_valid(raw_cur)) else null
			var show_counter_bowl: bool = not (concept_art and cur_anim != null and cur_anim.current_state == "eat")
			var frac: float = float(rec["eat_timer"]) / maxf(eat_duration_sec, 0.1)
			if frac >= 0.85 and str(rec.get("bowl_stage", "")) != "empty":
				set_seat_bowl_stage(i, "empty", show_counter_bowl)
			elif frac >= 0.45 and str(rec.get("bowl_stage", "")) == "full":
				set_seat_bowl_stage(i, "half", show_counter_bowl)
			if float(rec["eat_timer"]) >= eat_duration_sec:
				var vid: String = str(rec["visit_id"])
				var anim: HybridAnimal3D = cur_anim
				rec["state"] = "NEEDS_CLEAR"
				rec["animal"] = null
				# Award revenue strictly ONCE on genuine completion via EconomyManager!
				if concept_art:
					kitchen_root.get_node("Stool_%d" % (i + 1)).show()
					set_seat_bowl_stage(i, "empty", true)
				_pay_completed_visit(vid)
				if anim != null and is_instance_valid(anim):
					anim.show_status_badge("heart", 1.5)
				_log("EAT_DONE ticket=%s seat=%d -> QUEUE_CLEAR" % [vid, i + 1])
				_order_queue.append({"kind": "CLEAR", "visit_id": vid, "seat_idx": i})
				service_completed.emit(vid, i)
				_try_dispatch_next_job()


func _wire_route_signals() -> void:
	route_fsm.walk_to.connect(_on_route_walk_to)
	route_fsm.interact.connect(_on_route_interact)
	route_fsm.handed_over.connect(_on_route_handed_over)


func _try_dispatch_next_job() -> void:
	if not _active_job.is_empty() or _order_queue.is_empty() or staff_actor == null:
		return
	var job: Dictionary = _order_queue.pop_front()
	var kind: String = str(job["kind"])
	var vid: String = str(job["visit_id"])
	var seat_idx: int = int(job["seat_idx"])
	_active_job = job

	if kind == "COOK":
		var steps: Array[StringName] = [&"prep", &"cook", &"pass"]
		var pts: Array[Vector3] = [
			Vector3(marker_prep.global_position.x, 0.0, marker_prep.global_position.z),
			Vector3(marker_cook.global_position.x, 0.0, marker_cook.global_position.z),
			Vector3(clear_markers[seat_idx].global_position.x, 0.0, clear_markers[seat_idx].global_position.z),
		]
		if not route_fsm.start(vid, steps, pts, 0.24):
			cancel_visit(vid)
	elif kind == "CLEAR":
		var clear_pt: Vector3 = Vector3(clear_markers[seat_idx].global_position.x, 0.0, clear_markers[seat_idx].global_position.z)
		if not route_fsm.start(vid + "#clear", [&"clear"], [clear_pt], 0.24):
			cancel_visit(vid)


func _on_route_walk_to(ticket: String, step: StringName, target: Vector3) -> void:
	if staff_actor == null:
		return
	_log("STAFF_WALK ticket=%s step=%s to=(%.1f,%.1f)" % [ticket, str(step), target.x, target.z])
	_set_work_surface(&"")
	staff_actor.walk_to(target, step)


func _on_staff_arrived(tag: StringName, feet_world: Vector3) -> void:
	if tag == &"return_entry":
		return
	if _active_job.is_empty():
		return
	var t_id: String = route_fsm.get_active_ticket()
	if not t_id.is_empty():
		route_fsm.arrive(t_id, tag, feet_world)


func _on_route_interact(ticket: String, step: StringName) -> void:
	if staff_actor == null:
		return
	var seat_idx: int = int(_active_job.get("seat_idx", 0))
	_set_work_surface(step)
	match step:
		&"prep":
			_log("STAFF_ACTION ticket=%s step=prep" % ticket)
			staff_actor.perform_action("prep" if concept_art else "happy", prep_duration_sec, marker_prep.global_position + Vector3(0, 0, -0.8), func() -> void:
				if route_fsm.get_active_ticket() == ticket:
					if not concept_art:
						staff_actor.set_carried_prop(_bowl_tex, 0.0018)
					route_fsm.finish(ticket, &"prep")
			)
		&"cook":
			_log("STAFF_ACTION ticket=%s step=cook (pot steam boost)" % ticket)
			_set_pot_steam_cooking(true)
			staff_actor.perform_action("work" if concept_art else "happy", cook_duration_sec, marker_cook.global_position + Vector3(0, 0, -0.8), func() -> void:
				_set_pot_steam_cooking(false)
				if route_fsm.get_active_ticket() == ticket:
					if concept_art:
						staff_actor.carrying_dish = true
					else:
						staff_actor.set_carried_prop(_bowl_tex, 0.0022)
					route_fsm.finish(ticket, &"cook")
			)
		&"pass":
			_log("STAFF_ACTION ticket=%s step=pass -> Seat %d" % [ticket, seat_idx + 1])
			var prop_world: Vector3 = seat_prop_anchors[seat_idx].global_position
			if concept_art:
				staff_actor.carrying_dish = false
				# Bowl is in cat's paws on F0-F2 of pass; place full bowl onto counter precisely at F3!
				set_seat_bowl_stage(seat_idx, "none", false)
				var pass_done := func() -> void:
					if route_fsm.get_active_ticket() == ticket:
						staff_actor.set_carried_prop(null)
						route_fsm.finish(ticket, &"pass")
				var pass_frame := func(f_idx: int) -> void:
					if f_idx >= 3 and route_fsm.get_active_ticket() == ticket:
						set_seat_bowl_stage(seat_idx, "full", true)
				staff_actor.perform_action("pass", maxf(pass_duration_sec, 0.68), prop_world, pass_done, pass_frame)
			else:
				staff_actor.perform_action("happy", pass_duration_sec, prop_world, func() -> void:
					if route_fsm.get_active_ticket() == ticket:
						staff_actor.carrying_dish = false
						staff_actor.set_carried_prop(null)
						route_fsm.finish(ticket, &"pass")
				)
		&"clear":
			_log("STAFF_ACTION ticket=%s step=clear Seat %d" % [ticket, seat_idx + 1])
			var prop_world: Vector3 = seat_prop_anchors[seat_idx].global_position
			if concept_art:
				# Empty bowl transitions from counter into cat's paws at F1 of clear, then wipe counter with blue cloth!
				var wipe_done := func() -> void:
					if route_fsm.get_active_ticket() == ticket:
						route_fsm.finish(ticket, &"clear")
				var clear_done := func() -> void:
					if route_fsm.get_active_ticket() != ticket:
						return
					set_seat_bowl_stage(seat_idx, "none", false)
					staff_actor.perform_action("wipe", 0.72, prop_world, wipe_done)
				var clear_frame := func(f_idx: int) -> void:
					if f_idx >= 1 and route_fsm.get_active_ticket() == ticket:
						set_seat_bowl_stage(seat_idx, "none", false)
				staff_actor.perform_action("clear", 0.68, prop_world, clear_done, clear_frame)
			else:
				staff_actor.perform_action("happy", clear_duration_sec, prop_world, func() -> void:
					if route_fsm.get_active_ticket() == ticket:
						if seat_idx < seat_bowl_sprites.size() and seat_bowl_sprites[seat_idx] != null:
							seat_bowl_sprites[seat_idx].visible = false
						route_fsm.finish(ticket, &"clear")
				)


func _on_route_handed_over(ticket: String) -> void:
	var job: Dictionary = _active_job.duplicate()
	_active_job.clear()
	var kind: String = str(job.get("kind", ""))
	var seat_idx: int = int(job.get("seat_idx", -1))

	if kind == "COOK" and seat_idx >= 0 and seat_idx < seat_records.size():
		var rec: Dictionary = seat_records[seat_idx]
		if str(rec["visit_id"]) == ticket and str(rec["state"]) == "ORDERED":
			var raw_anim: Variant = rec.get("animal")
			if raw_anim != null and not is_instance_valid(raw_anim):
				cancel_visit(ticket)
			else:
				# Place full ramen bowl strictly on tabletop anchor & ONLY NOW start guest eating!
				set_seat_bowl_stage(seat_idx, "full", true)
				rec["state"] = "EATING"
				rec["eat_timer"] = 0.0
				var anim: HybridAnimal3D = raw_anim as HybridAnimal3D if raw_anim != null else null
				if anim != null and is_instance_valid(anim):
					if not anim.set_state("eat", true):
						anim.set_state("sit", true)
				if concept_art and anim != null and is_instance_valid(anim) and anim.current_state == "eat":
					seat_bowl_sprites[seat_idx].hide()
					kitchen_root.get_node("Stool_%d" % (seat_idx + 1)).hide()
			_log("DELIVERED ticket=%s seat=%d (guest starts eating; 0 Coins yet)" % [ticket, seat_idx + 1])
			dish_delivered.emit(ticket, seat_idx)
	elif kind == "CLEAR" and seat_idx >= 0 and seat_idx < seat_records.size():
		var expected := str(seat_records[seat_idx]["visit_id"]) + "#clear"
		if expected != ticket or seat_records[seat_idx]["state"] != "NEEDS_CLEAR":
			return
		seat_records[seat_idx]["state"] = "FREE"
		seat_records[seat_idx]["visit_id"] = ""
		seat_records[seat_idx]["animal"] = null
		seat_records[seat_idx]["eat_timer"] = 0.0
		_log("CLEARED seat=%d -> FREE" % (seat_idx + 1))

	if _order_queue.is_empty():
		_return_staff_to_entry()
	else:
		_try_dispatch_next_job()


func _return_staff_to_entry() -> void:
	if staff_actor != null and marker_entry != null:
		staff_actor.walk_to(Vector3(marker_entry.global_position.x, 0.0, marker_entry.global_position.z), &"return_entry")


func _pay_completed_visit(visit_id: String) -> void:
	if get_tree() == null:
		return
	var econ: Node = get_tree().get_root().get_node_or_null("EconomyManager")
	if econ != null and econ.has_method("record_service_completed"):
		econ.call("record_service_completed", "service_food_stall", visit_id, global_position)
		_log("PAID ticket=%s via EconomyManager (service_food_stall)" % visit_id)


func _set_pot_steam_cooking(active_cook: bool) -> void:
	if pot_steam == null:
		return
	pot_steam.amount = 14 if active_cook else 4
	pot_steam.initial_velocity_max = 0.55 if active_cook else 0.24


func _find_free_seat() -> int:
	for i: int in range(seat_records.size()):
		if str(seat_records[i]["state"]) == "FREE":
			return i
	return -1


func _find_seat_by_visit(visit_id: String) -> int:
	if visit_id.is_empty():
		return -1
	for i: int in range(seat_records.size()):
		if str(seat_records[i]["visit_id"]) == visit_id:
			return i
	return -1


func _log(msg: String) -> void:
	_event_log.append(msg)
	if _event_log.size() > 120:
		_event_log.pop_front()


func _build_kitchen_layout() -> void:
	kitchen_root = Node3D.new()
	kitchen_root.name = "WalkableKitchenLayout"
	kitchen_root.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)
	add_child(kitchen_root)

	# 1. Prep bench & Stove props in back row (z = -1.15)
	if concept_art:
		_build_concept_kitchen()
	var table_tex: Texture2D = null if concept_art else ConceptArt.optional_texture(TABLE_TEX_PATH)
	if table_tex != null:
		kitchen_root.add_child(_make_prop_sprite("PrepBenchProp", table_tex, 0.0026, Vector3(-1.55, 0.42, -1.15)))
		kitchen_root.add_child(_make_prop_sprite("StoveBenchProp", table_tex, 0.0026, Vector3(1.25, 0.42, -1.15)))
	if _pot_tex != null:
		kitchen_root.add_child(_make_prop_sprite("BoilingPotProp", _pot_tex, 0.0022, Vector3(1.25, 0.78, -1.10)))

	# 2. Front serving counter tables (3 seats along z = +0.55)
	var seat_xs: Array[float] = [-1.45, 0.0, 1.45]
	var stool_tex: Texture2D = ConceptArt.texture("ramen/ramen_stool") if concept_art else ConceptArt.optional_texture(STOOL_TEX_PATH)

	# 3. Top-pinned swaying Red Noren curtain above back/counter line (continuous wind shader, NO flipbook!)
	if not concept_art and ResourceLoader.exists(NOREN_TEX_PATH) and ResourceLoader.exists(STAFF_NOREN_SHADER):
		var noren_mi := MeshInstance3D.new()
		noren_mi.name = "KitchenNoren"
		noren_mi.mesh = LivingArtworkProp3D.build_subdivided_quad(3.6, 0.95, 8, 4)
		noren_mi.position = Vector3(0.0, 2.05, -0.90)
		var nmat := ShaderMaterial.new()
		nmat.shader = load(STAFF_NOREN_SHADER) as Shader
		nmat.set_shader_parameter("albedo_texture", load(NOREN_TEX_PATH))
		nmat.set_shader_parameter("hframes", 1)
		nmat.set_shader_parameter("vframes", 1)
		nmat.set_shader_parameter("curtain_sway", true)
		noren_mi.material_override = nmat
		kitchen_root.add_child(noren_mi)

	# 4. Hanging Swinging Lantern attached to HingedMechanism3D at top hook pivot (z = +0.60, right post)
	hanging_lantern = HingedMechanism3D.new()
	hanging_lantern.name = "HangingLanternHinge"
	hanging_lantern.mode = HingedMechanism3D.Mode.LANTERN
	hanging_lantern.axis = Vector3.BACK
	hanging_lantern.radians_per_sec = 1.15
	hanging_lantern.reach_degrees = 4.5
	hanging_lantern.phase = 0.7
	hanging_lantern.position = Vector3(2.25, 3.1 if concept_art else 2.55, 0.55)
	kitchen_root.add_child(hanging_lantern)
	if concept_art:
		ConceptArt.card(hanging_lantern, "building/lantern_hanging", 0.85, Vector3.ZERO, Vector2(0.5, 0.04))
	elif ResourceLoader.exists(LANTERN_TEX_PATH):
		hanging_lantern.add_child(_make_prop_sprite("LanternSprite", load(LANTERN_TEX_PATH), 0.0024, Vector3(0, -0.36, 0)))

	# 5. Sliding Side Entry Door Mechanism on right side (x = +2.35, z = -0.35)
	entry_door = HingedMechanism3D.new()
	entry_door.name = "SideEntrySlidingDoor"
	entry_door.mode = HingedMechanism3D.Mode.SLIDING_DOOR
	entry_door.slide_axis = Vector3.FORWARD
	entry_door.slide_distance = 0.75
	entry_door.radians_per_sec = 2.4
	entry_door.position = Vector3(2.35, 0.0, -0.35)
	kitchen_root.add_child(entry_door)
	if concept_art:
		entry_door.slide_distance = 1.05
		entry_door.radians_per_sec = 5.5
		var door := ConceptArt.card(entry_door, "building/building_sliding_door", 0.88, Vector3.ZERO, Vector2(0.5, 0.96))
		door.rotation.y = deg_to_rad(-65.0)
		ConceptArt.blocker(entry_door, "SlidingPanel", Vector3(0, 0.72, 0), Vector3(0.10, 1.44, 0.82))

	# 6. Dynamic Pot Steam Particles (intensifies during Cook!)
	pot_steam = CPUParticles3D.new()
	pot_steam.name = "PotSteamParticles"
	pot_steam.position = Vector3(1.25, 1.05, -1.08)
	pot_steam.amount = 4
	pot_steam.lifetime = 1.8
	pot_steam.direction = Vector3(0.0, 1.0, 0.0)
	pot_steam.spread = 14.0
	pot_steam.gravity = Vector3(0.04, 0.16, 0.0)
	pot_steam.initial_velocity_min = 0.16
	pot_steam.initial_velocity_max = 0.24
	pot_steam.mesh = _create_soft_steam_quad()
	pot_steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kitchen_root.add_child(pot_steam)

	# 7. Distinct Staff Walking Foot Markers (Entry, Prep, Cook, Pass) — generous walkable lane (0.83m depth!)
	marker_entry = _add_marker("Entry", Vector3(3.05 if concept_art else 2.35, 0.0, -0.55))
	marker_prep = _add_marker("Prep", Vector3(-1.45, 0.0, -0.65))
	marker_cook = _add_marker("Cook", Vector3(1.15, 0.0, -0.65))
	marker_pass = _add_marker("Pass", Vector3(0.0, 0.0, 0.18))

	# 8. 3 Customer Seats (Seat 1..3), Tabletop Prop Anchors, Bowls, and Inner-Counter Clear Foot Markers
	seat_points.clear()
	seat_prop_anchors.clear()
	seat_bowl_sprites.clear()
	clear_markers.clear()
	seat_records.clear()

	for i: int in range(seat_xs.size()):
		var sx: float = seat_xs[i]
		if table_tex != null:
			kitchen_root.add_child(_make_prop_sprite("CounterTable_%d" % (i + 1), table_tex, 0.0025, Vector3(sx, 0.36, 0.62)))
		if concept_art:
			ConceptArt.blocker(kitchen_root, "StoolLegs", Vector3(sx, 0.17, 1.32), Vector3(0.36, 0.34, 0.36))
		if stool_tex != null:
			kitchen_root.add_child(_make_prop_sprite("Stool_%d" % (i + 1), stool_tex, 0.0022, Vector3(sx, 0.22, 1.32)))

		# Tabletop bowl placement anchor (STRICTLY separate from customer & chef foot markers!)
		var prop_mk: Marker3D = _add_marker("Prop_Seat_%d" % (i + 1), Vector3(sx, 0.52 if concept_art else 0.66, 0.74 if concept_art else 0.64))
		seat_prop_anchors.append(prop_mk)

		var bowl_sp: Sprite3D = null
		if _bowl_tex != null:
			if concept_art:
				bowl_sp = ConceptArt.card(kitchen_root, "food/food_ramen", 0.44, Vector3(sx, 0.52, 0.74), ConceptPropsCatalog.PIVOT_UV)
				bowl_sp.name = "ServedBowl_%d" % (i + 1)
				bowl_sp.hframes = 1
				bowl_sp.vframes = 1
				ConceptPropsCatalog.add_contact_shadow(bowl_sp, 0.44)
				bowl_sp.visible = false
			else:
				bowl_sp = _make_prop_sprite("ServedBowl_%d" % (i + 1), _bowl_tex, 0.0017, Vector3(sx, 0.68, 0.68))
				bowl_sp.visible = false
				kitchen_root.add_child(bowl_sp)
		seat_bowl_sprites.append(bowl_sp)

		# Inner-counter Clear/Pass foot marker for chef behind seat i (distinct from Prep/Cook by >= 0.83m!)
		clear_markers.append(_add_marker("Clear_%d" % (i + 1), Vector3(sx, 0.0, 0.18)))

		# Customer Seat InterestPoint3D (front side of counter)
		var ip := InterestPoint3D.new()
		ip.name = "Seat_%d" % (i + 1)
		ip.point_id = "service_food_stall_seat_%d" % (i + 1)
		ip.point_type = InterestPoint3D.PointType.SERVICE_POINT
		ip.capacity = 1
		ip.preferred_animation = "sit"
		ip.position = Vector3(sx, 0.0, 1.36)
		kitchen_root.add_child(ip)
		seat_points.append(ip)

		seat_records.append({
			"state": "FREE",
			"visit_id": "",
			"animal": null,
			"eat_timer": 0.0,
			"bowl_stage": "none",
		})
		if concept_art:
			ConceptPropsCatalog.make_prop(kitchen_root, "prop_ramen_chopsticks", 0.25, Vector3(sx - 0.28, 0.52, 0.75), "RamenChopsticks_%d" % (i + 1))
			ConceptPropsCatalog.make_prop(kitchen_root, "prop_ramen_spoon", 0.23, Vector3(sx + 0.28, 0.52, 0.75), "RamenSpoon_%d" % (i + 1))

	# 9. External Queue InterestPoint3D when all 3 seats are full
	queue_point = InterestPoint3D.new()
	queue_point.name = "Queue_Outside"
	queue_point.point_id = "queue_food_stall"
	queue_point.point_type = InterestPoint3D.PointType.QUEUE_POINT
	queue_point.capacity = 3
	queue_point.preferred_animation = "idle"
	queue_point.position = Vector3(0.0, 0.0, 2.75)
	kitchen_root.add_child(queue_point)


func _add_marker(mname: String, local_pos: Vector3) -> Marker3D:
	var mk := Marker3D.new()
	mk.name = mname
	mk.position = local_pos
	kitchen_root.add_child(mk)
	return mk


func _make_prop_sprite(sname: String, tex: Texture2D, px_size: float, local_pos: Vector3) -> Sprite3D:
	var sp := Sprite3D.new()
	sp.name = sname
	sp.texture = tex
	sp.pixel_size = px_size
	sp.position = local_pos
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sp.alpha_scissor_threshold = 0.42
	sp.render_priority = 0
	sp.shaded = true
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sp


func _create_soft_steam_quad() -> QuadMesh:
	var mat := StandardMaterial3D.new()
	if concept_art:
		mat.albedo_texture = ConceptArt.texture("terrain/steam")
	else:
		const SZ: int = 32
		var img: Image = Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
		var c: float = (float(SZ) - 1.0) * 0.5
		for y: int in range(SZ):
			for x: int in range(SZ):
				var d: float = sqrt(pow(float(x) - c, 2.0) + pow(float(y) - c, 2.0)) / (c * 0.92)
				var a: float = 0.0 if d >= 1.0 else (1.0 - d) * (1.0 - d) * 0.44
				img.set_pixel(x, y, Color(1.0, 0.98, 0.95, a))
		mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if concept_art else BaseMaterial3D.BLEND_MODE_ADD
	if concept_art:
		mat.albedo_color.a = 0.32
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var q := QuadMesh.new()
	q.size = Vector2(0.55, 0.55)
	q.material = mat
	return q


func _build_concept_kitchen() -> void:
	var floor_card := ConceptArt.card(kitchen_root, "ramen/ramen_floor", 5.8, Vector3(0, 0.028, 1.4), Vector2(0.5, 0.88))
	floor_card.rotation.x = -PI * 0.5
	floor_card.scale.y = 1.8
	ConceptArt.card(kitchen_root, "ramen/ramen_back_wall_shelves", 5.6, Vector3(0, 0, -1.95), Vector2(0.5, 0.84))
	ConceptArt.card(kitchen_root, "ramen/ramen_prep_bench", 1.7, Vector3(-1.45, 0, -1.25), Vector2(0.5, 0.88))
	ConceptArt.card(kitchen_root, "ramen/ramen_stove_hearth", 1.55, Vector3(1.15, 0, -1.25), Vector2(0.5, 0.88))
	var counter := ConceptArt.card(kitchen_root, "ramen/ramen_counter_front", 4.65, Vector3(0, 0, 0.7), Vector2(0.5, 0.92))
	counter.scale.y = 0.55
	var roof := ConceptArt.card(kitchen_root, "ramen/ramen_posts_roof", 5.8, Vector3(0, 0, 0.5), Vector2(0.5, 0.95))
	roof.scale.y = 1.44
	for i in range(4):
		ConceptArt.cloth_or_foliage(kitchen_root, "garden/noren_flap_%02d" % (i + 1), Vector2(0.54, 0.7), Vector3(-0.84 + i * 0.56, 2.93, 0.53), true)
	# Authentic A2 kitchen prep & counter props (keep clear of dynamic work-surface cutouts)
	ConceptArt.card(kitchen_root, "food/food_vegetables", 0.52, Vector3(-1.92, 1.38, -1.82), Vector2(0.5, 0.55))
	ConceptArt.card(kitchen_root, "food/food_noodles_raw", 0.44, Vector3(-1.35, 1.38, -1.82), Vector2(0.5, 0.55))
	ConceptArt.card(kitchen_root, "food/food_ladle", 0.36, Vector3(1.76, 0.92, -1.16), Vector2(0.5, 0.55))
	# C2 Ramen counter props: seated squarely ON wooden counter surface (y=0.52, inside counter edges, zero collision!)
	ConceptPropsCatalog.make_prop(kitchen_root, "prop_ramen_clear_tray", 0.46, Vector3(-1.82, 0.52, 0.72), "RamenClearTray")
	ConceptPropsCatalog.make_prop(kitchen_root, "prop_ramen_condiments", 0.30, Vector3(-0.72, 0.52, 0.73), "RamenCondiments_1")
	ConceptPropsCatalog.make_prop(kitchen_root, "prop_ramen_condiments", 0.30, Vector3( 0.72, 0.52, 0.73), "RamenCondiments_2")
	ConceptArt.blocker(kitchen_root, "RearWall", Vector3(0, 0.65, -1.95), Vector3(5, 1.3, 0.18))
	for x: float in [-1.45, 1.15]:
		ConceptArt.blocker(kitchen_root, "WorkBench", Vector3(x, 0.4, -1.39), Vector3(1.48, 0.8, 0.62))
	ConceptArt.blocker(kitchen_root, "ServiceCounter", Vector3(0, 0.4, 0.76), Vector3(4.2, 0.8, 0.46))
	for x: float in [-2.48, 2.48]:
		ConceptArt.blocker(kitchen_root, "RoofPost", Vector3(x, 1.3, 0.52), Vector3(0.18, 2.6, 0.18))


func set_seat_bowl_stage(seat_idx: int, stage: String, visible_now: bool) -> void:
	## Synchronizes tabletop bowl artwork across full -> half -> empty -> none with uniform 0.44m width.
	if seat_idx < 0 or seat_idx >= seat_records.size():
		return
	seat_records[seat_idx]["bowl_stage"] = stage
	if seat_idx >= seat_bowl_sprites.size() or seat_bowl_sprites[seat_idx] == null:
		return
	var sp: Sprite3D = seat_bowl_sprites[seat_idx]
	if stage == "none" or not visible_now:
		sp.visible = false
		return
	var tex: Texture2D = _bowl_tex
	if concept_art:
		match stage:
			"full":
				tex = _bowl_tex
			"half":
				tex = ConceptPropsCatalog.get_texture("prop_ramen_half")
			"empty":
				tex = ConceptPropsCatalog.get_texture("prop_ramen_empty")
	if tex != null:
		sp.texture = tex
		sp.hframes = 1
		sp.vframes = 1
		sp.pixel_size = 0.44 / maxf(float(tex.get_width()), 1.0)
		if concept_art:
			sp.centered = true
			sp.offset = Vector2((0.5 - ConceptPropsCatalog.PIVOT_UV.x) * float(tex.get_width()), (ConceptPropsCatalog.PIVOT_UV.y - 0.5) * float(tex.get_height()))
	sp.visible = visible_now


func _set_work_surface(step: StringName) -> void:
	if not concept_art or staff_actor == null or staff_actor.animal == null:
		return
	for station: String in ["prep", "cook"]:
		var bench := kitchen_root.get_node("ramen_prep_bench" if station == "prep" else "ramen_stove_hearth") as Sprite3D
		var cut := 260 if station == "prep" else 283
		var working := step == StringName(station)
		bench.region_enabled = working
		bench.region_rect = Rect2(0, cut, 512, 512 - cut)
		bench.offset.y = (0.88 - 0.5) * 512.0 - (cut * 0.5 if working else 0.0)
	var sprite := staff_actor.animal.sprite_3d
	sprite.position = Vector3.ZERO
	if step == &"prep" or step == &"cook":
		sprite.position = kitchen_root.global_basis * Vector3(0, 0.44, -0.40)
