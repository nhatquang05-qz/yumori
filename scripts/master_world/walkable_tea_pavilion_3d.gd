class_name WalkableTeaPavilion3D
extends Node3D

## Yumori A1 Walkable Tea Pavilion with Independent Bear Server Actor (SERVICE.md & Art/01_Concept_A.png).
## Features:
##  - Distinct walking stations: KettleShelf -> BrewTable -> TrayPickup -> WaypointAroundTable -> ServePoint
##  - Bear server carries teapot & teacup tray to table (never walks through table!), sets cup on tabletop,
##    tilts kettle around handle pivot while continuous tea stream pours ONLY when aimed at cup,
##    waits for guest to finish drinking, pays strictly ONCE via EconomyManager, and returns to clear cup!

signal tea_served(visit_id: String, seat_idx: int)
signal service_completed(visit_id: String, seat_idx: int)
signal service_cancelled(visit_id: String, seat_idx: int)

const TABLE_TEX_PATH: String = "res://assets/master_world/dining/table.png"
const CUSHION_TEX_PATH: String = "res://assets/master_world/dining/cushion.png"
const CUP_TEX_PATH: String = "res://assets/master_world/dining/cup.png"
const POT_TEX_PATH: String = "res://assets/master_world/dining/pot.png"
const LANTERN_TEX_PATH: String = "res://assets/master_world/dining/lantern.png"

@export var concept_art := false
@export var isometric_yaw_deg: float = 45.0
@export var server_species_id: String = "bear" # Matches Art/01_Concept_A.png Bear tea server
@export var brew_duration_sec: float = 1.2
@export var pour_duration_sec: float = 1.1
@export var drink_duration_sec: float = 3.8
@export var clear_duration_sec: float = 0.65

var pavilion_root: Node3D = null
var server_actor: StaffActor3D = null
var hanging_lantern: HingedMechanism3D = null
var pour_kettle_hinge: HingedMechanism3D = null
var tea_stream_mesh: MeshInstance3D = null

var marker_shelf: Marker3D = null
var marker_brew: Marker3D = null
var marker_tray: Marker3D = null
var marker_around_table: Marker3D = null
var serve_markers: Array[Marker3D] = []
var table_prop_anchors: Array[Marker3D] = []
var cup_sprites: Array[Sprite3D] = []
var sweets_sprites: Array[Sprite3D] = []
var _brew_whisk_prop: Sprite3D = null
var _brew_matcha_prop: Sprite3D = null
var seat_points: Array[InterestPoint3D] = []

var seat_records: Array[Dictionary] = []
var route_fsm: ServiceRouteStateMachine = ServiceRouteStateMachine.new()
var _job_queue: Array[Dictionary] = []
var _active_job: Dictionary = {}
var _pour_target := Vector3.ZERO
var _cup_tex: Texture2D = null
var _pot_tex: Texture2D = null
var _event_log: Array[String] = []


func _ready() -> void:
	add_to_group("walkable_tea_pavilions")
	_cup_tex = ConceptArt.texture("food/tea_cup_empty") if concept_art else ConceptArt.optional_texture(CUP_TEX_PATH)
	_pot_tex = null if concept_art else ConceptArt.optional_texture(POT_TEX_PATH)
	_build_pavilion_layout()
	route_fsm.walk_to.connect(_on_route_walk_to)
	route_fsm.interact.connect(_on_route_interact)
	route_fsm.handed_over.connect(_on_route_handed_over)


func setup_staff(asset_registry: AssetRegistry, animal_database: AnimalDatabase) -> bool:
	if server_actor == null:
		server_actor = StaffActor3D.new()
		server_actor.name = "BearTeaServer3D"
		add_child(server_actor)
	server_actor.concept_art = concept_art
	var ok: bool = server_actor.setup_staff_role("bear_tea", server_species_id, asset_registry, animal_database) if concept_art else server_actor.setup_species(server_species_id, asset_registry, animal_database)
	if ok and marker_shelf != null:
		server_actor.global_position = Vector3(marker_shelf.global_position.x, 0.0, marker_shelf.global_position.z)
		if not server_actor.arrived_at_target.is_connected(_on_staff_arrived):
			server_actor.arrived_at_target.connect(_on_staff_arrived)
	if ok and concept_art and not server_actor.route_blocked.is_connected(_on_route_blocked):
		server_actor.route_blocked.connect(_on_route_blocked)
	return ok


func _on_route_blocked() -> void:
	if not _active_job.is_empty():
		cancel_visit(str(_active_job["visit_id"]))


func has_free_seat() -> bool:
	return _find_free_seat() != -1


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
	seat_records[idx]["drink_timer"] = 0.0
	_log("TEA_RESERVE ticket=%s seat=%d" % [visit_id, idx + 1])
	return idx


func place_tea_order(visit_id: String, animal: HybridAnimal3D) -> bool:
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
		# Walk physically to the cushion XZ first, then settle gently INTO the cushion center (species-aware sit offset)!
		var sp_id: String = animal.species_data.id if (animal.species_data != null) else ""
		var seat_y: float = (0.068 + ConceptPropsCatalog.get_sit_surface_y_offset(sp_id, "sit")) if concept_art else 0.0
		seat_y = maxf(seat_y, 0.035) if concept_art else 0.0
		var seat_xz := Vector3(seat_points[idx].global_position.x, 0.0, seat_points[idx].global_position.z)
		var sit_cb := func() -> void:
			if idx < seat_records.size() and str(seat_records[idx]["visit_id"]) == visit_id and is_instance_valid(animal):
				if animal.contact_shadow != null:
					animal.contact_shadow.visible = false
				if not animal.set_state("sit", true):
					animal.set_state("idle", true)
		var ctrl: AnimalBehaviorController3D = null
		for ch: Node in animal.get_children():
			if ch is AnimalBehaviorController3D:
				ctrl = ch as AnimalBehaviorController3D
				break
		if ctrl != null and is_inside_tree():
			var on_at_cushion := func() -> void:
				if idx < seat_records.size() and str(seat_records[idx]["visit_id"]) == visit_id and is_instance_valid(ctrl):
					ctrl.command_vertical_transition(seat_y, 1.2, sit_cb)
			ctrl.command_step_to_world_position(seat_xz, on_at_cushion, 0.85)
		else:
			if animal.global_position.length_squared() < 0.001:
				animal.global_position = Vector3(seat_xz.x, seat_y, seat_xz.z)
			sit_cb.call()
	_job_queue.append({"kind": "SERVE", "visit_id": visit_id, "seat_idx": idx})
	_log("TEA_ORDER ticket=%s seat=%d" % [visit_id, idx + 1])
	_try_dispatch_next()
	return true


func cancel_visit(visit_id: String) -> bool:
	var idx: int = _find_seat_by_visit(visit_id)
	if idx == -1:
		return false
	for qi: int in range(_job_queue.size() - 1, -1, -1):
		if str(_job_queue[qi].get("visit_id", "")) == visit_id:
			_job_queue.remove_at(qi)
	if str(_active_job.get("visit_id", "")) == visit_id:
		route_fsm.cancel(route_fsm.get_active_ticket())
		_active_job.clear()
		_set_kettle_pouring(false, Vector3.ZERO)
		_set_brew_props_in_use(false)
		if server_actor != null:
			server_actor.cancel_all()
			_return_to_shelf()
	if idx < cup_sprites.size() and cup_sprites[idx] != null:
		cup_sprites[idx].visible = false
	set_seat_sweets_stage(idx, "none")
	var raw_prev: Variant = seat_records[idx].get("animal")
	var prev_anim: HybridAnimal3D = raw_prev as HybridAnimal3D if (raw_prev != null and is_instance_valid(raw_prev)) else null
	if prev_anim != null:
		if prev_anim.contact_shadow != null:
			prev_anim.contact_shadow.visible = true
		var ctrl_p: AnimalBehaviorController3D = null
		for ch_p: Node in prev_anim.get_children():
			if ch_p is AnimalBehaviorController3D:
				ctrl_p = ch_p as AnimalBehaviorController3D
				break
		if ctrl_p != null and is_inside_tree() and absf(prev_anim.global_position.y) > 0.001:
			ctrl_p.command_vertical_transition(0.0, 1.4)
		else:
			prev_anim.global_position.y = 0.0
	seat_records[idx]["state"] = "FREE"
	seat_records[idx]["visit_id"] = ""
	seat_records[idx]["animal"] = null
	seat_records[idx]["drink_timer"] = 0.0
	_log("TEA_CANCEL ticket=%s seat=%d (0 Coins)" % [visit_id, idx + 1])
	service_cancelled.emit(visit_id, idx)
	_try_dispatch_next()
	return true


func get_event_log() -> Array[String]:
	return _event_log.duplicate()


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	# Tea stream ribbon appears strictly ONLY when kettle is tilted toward the cup!
	if pour_kettle_hinge != null and tea_stream_mesh != null:
		tea_stream_mesh.visible = pour_kettle_hinge.visible and (absf(pour_kettle_hinge.angle) > deg_to_rad(14.0))

		if concept_art and tea_stream_mesh.visible:
			var lip := pavilion_root.to_local(pour_kettle_hinge.to_global(Vector3(0.35, 0.051, 0)))
			var delta_to_lip := lip - _pour_target
			tea_stream_mesh.position = (_pour_target + lip) * 0.5
			tea_stream_mesh.rotation.z = atan2(-delta_to_lip.x, delta_to_lip.y)
			tea_stream_mesh.scale.y = delta_to_lip.length()

	for i: int in range(seat_records.size()):
		var rec: Dictionary = seat_records[i]
		if str(rec["state"]) == "DRINKING":
			var raw_cur: Variant = rec.get("animal")
			if raw_cur != null and not is_instance_valid(raw_cur):
				cancel_visit(str(rec["visit_id"]))
				continue
			rec["drink_timer"] = float(rec["drink_timer"]) + dt
			if float(rec["drink_timer"]) >= drink_duration_sec:
				var vid: String = str(rec["visit_id"])
				var anim: HybridAnimal3D = raw_cur as HybridAnimal3D if (raw_cur != null and is_instance_valid(raw_cur)) else null
				rec["state"] = "NEEDS_CLEAR"
				rec["animal"] = null
				if concept_art:
					cup_sprites[i].texture = _cup_tex
					cup_sprites[i].show()
					set_seat_sweets_stage(i, "empty_plate")
				_pay_completed_visit(vid)
				if anim != null and is_instance_valid(anim):
					if anim.contact_shadow != null:
						anim.contact_shadow.visible = true
					var ctrl_d: AnimalBehaviorController3D = null
					for ch_d: Node in anim.get_children():
						if ch_d is AnimalBehaviorController3D:
							ctrl_d = ch_d as AnimalBehaviorController3D
							break
					if ctrl_d != null and is_inside_tree() and absf(anim.global_position.y) > 0.001:
						ctrl_d.command_vertical_transition(0.0, 1.4)
					else:
						anim.global_position.y = 0.0
					anim.show_status_badge("heart", 1.5)
				_log("TEA_DRINK_DONE ticket=%s seat=%d -> QUEUE_CLEAR" % [vid, i + 1])
				_job_queue.append({"kind": "CLEAR", "visit_id": vid, "seat_idx": i})
				service_completed.emit(vid, i)
				_try_dispatch_next()


func _try_dispatch_next() -> void:
	if not _active_job.is_empty() or _job_queue.is_empty() or server_actor == null:
		return
	var job: Dictionary = _job_queue.pop_front()
	var kind: String = str(job["kind"])
	var vid: String = str(job["visit_id"])
	var seat_idx: int = int(job["seat_idx"])
	_active_job = job

	if kind == "SERVE":
		var steps: Array[StringName] = [&"shelf", &"brew", &"deliver"]
		var pts: Array[Vector3] = [
			Vector3(marker_shelf.global_position.x, 0.0, marker_shelf.global_position.z),
			Vector3(marker_brew.global_position.x, 0.0, marker_brew.global_position.z),
			Vector3(serve_markers[seat_idx].global_position.x, 0.0, serve_markers[seat_idx].global_position.z),
		]
		if concept_art:
			steps.insert(2, &"tray")
			pts.insert(2, marker_tray.global_position)
		if not route_fsm.start(vid, steps, pts, 0.24):
			cancel_visit(vid)
	elif kind == "CLEAR":
		var sp: Vector3 = Vector3(serve_markers[seat_idx].global_position.x, 0.0, serve_markers[seat_idx].global_position.z)
		if not route_fsm.start(vid + "#clear", [&"clear"], [sp], 0.24):
			cancel_visit(vid)


func _on_route_walk_to(ticket: String, step: StringName, target: Vector3) -> void:
	if server_actor == null:
		return
	_log("TEA_SERVER_WALK ticket=%s step=%s" % [ticket, str(step)])
	# Route around the tea table via marker_around_table so Bear NEVER walks through the table!
	if step == &"deliver" or step == &"clear":
		var around_p: Vector3 = Vector3(marker_around_table.global_position.x, 0.0, marker_around_table.global_position.z)
		server_actor.walk_along_path([around_p, target], step)
	else:
		server_actor.walk_to(target, step)


func _on_staff_arrived(tag: StringName, feet_world: Vector3) -> void:
	if tag == &"return_shelf":
		return
	var t_id: String = route_fsm.get_active_ticket()
	if not t_id.is_empty():
		route_fsm.arrive(t_id, tag, feet_world)


func _on_route_interact(ticket: String, step: StringName) -> void:
	if server_actor == null:
		return
	var seat_idx: int = int(_active_job.get("seat_idx", 0))
	match step:
		&"shelf":
			_log("TEA_ACTION ticket=%s step=get_kettle" % ticket)
			server_actor.perform_action("idle" if concept_art else "happy", 0.40 if concept_art else 0.55, marker_shelf.global_position + Vector3(0, 0, -0.6), func() -> void:
				if route_fsm.get_active_ticket() == ticket:
					if concept_art:
						pavilion_root.get_node("tea_tray").show()
					else:
						server_actor.set_carried_prop(_pot_tex, 0.0019)
					route_fsm.finish(ticket, &"shelf")
			)
		&"brew":
			_log("TEA_ACTION ticket=%s step=brew_tea" % ticket)
			_set_brew_props_in_use(true)
			server_actor.perform_action("brew" if concept_art else "happy", brew_duration_sec, marker_brew.global_position + Vector3(0, 0, -0.6), func() -> void:
				_set_brew_props_in_use(false)
				if route_fsm.get_active_ticket() == ticket:
					if not concept_art:
						server_actor.set_carried_prop(_pot_tex, 0.0022)
					route_fsm.finish(ticket, &"brew")
			)
		&"tray":
			pavilion_root.get_node("tea_tray").hide()
			server_actor.carrying_dish = true
			route_fsm.finish(ticket, step)
		&"deliver":
			_log("TEA_ACTION ticket=%s step=place_cup_and_pour seat=%d" % [ticket, seat_idx + 1])
			var prop_local: Vector3 = table_prop_anchors[seat_idx].position
			_pour_target = prop_local + Vector3.UP * 0.14
			server_actor.carrying_dish = false
			if concept_art:
				cup_sprites[seat_idx].texture = _cup_tex
			if seat_idx < cup_sprites.size() and cup_sprites[seat_idx] != null:
				cup_sprites[seat_idx].visible = true
			server_actor.set_carried_prop(null)
			# Attach single hinged kettle strictly aligned to Bear's empty pouring paws and aim stream into cup!
			var kettle_pos: Vector3 = (_pour_target + Vector3(-0.245, 0.35, 0.02)) if concept_art else (prop_local + Vector3(0.32, 0.44, 0.04))
			_set_kettle_pouring(true, kettle_pos)
			if concept_art:
				var bow_done := func() -> void:
					if route_fsm.get_active_ticket() == ticket:
						route_fsm.finish(ticket, &"deliver")
				var give_done := func() -> void:
					if route_fsm.get_active_ticket() != ticket:
						return
					if seat_idx < cup_sprites.size() and cup_sprites[seat_idx] != null:
						cup_sprites[seat_idx].visible = true
					set_seat_sweets_stage(seat_idx, "wagashi")
					server_actor.perform_action("bow", 0.85, table_prop_anchors[seat_idx].global_position, bow_done)
				var give_frame := func(f_idx: int) -> void:
					if f_idx >= 3 and route_fsm.get_active_ticket() == ticket:
						if seat_idx < cup_sprites.size() and cup_sprites[seat_idx] != null:
							cup_sprites[seat_idx].visible = true
						set_seat_sweets_stage(seat_idx, "wagashi")
				var pour_done := func() -> void:
					_set_kettle_pouring(false, Vector3.ZERO)
					if route_fsm.get_active_ticket() != ticket:
						return
					# Hide tabletop cup on F0-F2 of give (cup is in Bear's hands); place filled cup onto table at F3!
					if seat_idx < cup_sprites.size() and cup_sprites[seat_idx] != null:
						cup_sprites[seat_idx].texture = ConceptArt.texture("food/tea_cup_full")
						cup_sprites[seat_idx].visible = false
					server_actor.perform_action("give", 0.68, table_prop_anchors[seat_idx].global_position, give_done, give_frame)
				server_actor.perform_action("pour", pour_duration_sec, table_prop_anchors[seat_idx].global_position, pour_done)
			else:
				server_actor.perform_action("happy", pour_duration_sec, table_prop_anchors[seat_idx].global_position, func() -> void:
					_set_kettle_pouring(false, Vector3.ZERO)
					if route_fsm.get_active_ticket() == ticket:
						route_fsm.finish(ticket, &"deliver")
				)
		&"clear":
			_log("TEA_ACTION ticket=%s step=clear_cup seat=%d" % [ticket, seat_idx + 1])
			if concept_art:
				# Bear's clear sheet already holds the empty cup from F0 -> hide tabletop cup immediately at F0!
				var clear_done_t := func() -> void:
					if route_fsm.get_active_ticket() == ticket:
						if seat_idx < cup_sprites.size() and cup_sprites[seat_idx] != null:
							cup_sprites[seat_idx].visible = false
						set_seat_sweets_stage(seat_idx, "none")
						route_fsm.finish(ticket, &"clear")
				var clear_frame_t := func(f_idx: int) -> void:
					if f_idx >= 0 and route_fsm.get_active_ticket() == ticket:
						if seat_idx < cup_sprites.size() and cup_sprites[seat_idx] != null:
							cup_sprites[seat_idx].visible = false
						set_seat_sweets_stage(seat_idx, "none")
				server_actor.perform_action("clear", clear_duration_sec, table_prop_anchors[seat_idx].global_position, clear_done_t, clear_frame_t)
			else:
				server_actor.perform_action("happy", clear_duration_sec, table_prop_anchors[seat_idx].global_position, func() -> void:
					if route_fsm.get_active_ticket() == ticket:
						if seat_idx < cup_sprites.size() and cup_sprites[seat_idx] != null:
							cup_sprites[seat_idx].visible = false
						route_fsm.finish(ticket, &"clear")
				)


func _on_route_handed_over(ticket: String) -> void:
	var job: Dictionary = _active_job.duplicate()
	_active_job.clear()
	var kind: String = str(job.get("kind", ""))
	var seat_idx: int = int(job.get("seat_idx", -1))

	if kind == "SERVE" and seat_idx >= 0 and seat_idx < seat_records.size():
		var rec: Dictionary = seat_records[seat_idx]
		if str(rec["visit_id"]) == ticket and str(rec["state"]) == "ORDERED":
			var raw_anim: Variant = rec.get("animal")
			if raw_anim != null and not is_instance_valid(raw_anim):
				cancel_visit(ticket)
			else:
				rec["state"] = "DRINKING"
				rec["drink_timer"] = 0.0
				var anim: HybridAnimal3D = raw_anim as HybridAnimal3D if raw_anim != null else null
				if anim != null and is_instance_valid(anim):
					if not anim.set_state("drink" if concept_art else "eat", true) and not concept_art:
						anim.set_state("sit", true)
				if concept_art and anim != null and is_instance_valid(anim) and anim.current_state == "drink":
					cup_sprites[seat_idx].hide()
				_log("TEA_SERVED ticket=%s seat=%d (guest drinking)" % [ticket, seat_idx + 1])
				tea_served.emit(ticket, seat_idx)
	elif kind == "CLEAR" and seat_idx >= 0 and seat_idx < seat_records.size():
		var expected := str(seat_records[seat_idx]["visit_id"]) + "#clear"
		if expected != ticket or seat_records[seat_idx]["state"] != "NEEDS_CLEAR":
			return
		seat_records[seat_idx]["state"] = "FREE"
		seat_records[seat_idx]["visit_id"] = ""
		seat_records[seat_idx]["animal"] = null
		seat_records[seat_idx]["drink_timer"] = 0.0
		_log("TEA_CLEARED seat=%d -> FREE" % (seat_idx + 1))

	if _job_queue.is_empty():
		_return_to_shelf()
	else:
		_try_dispatch_next()


func _return_to_shelf() -> void:
	if concept_art:
		pavilion_root.get_node("tea_tray").show()
	if server_actor != null and marker_shelf != null and marker_around_table != null:
		server_actor.walk_along_path([
			Vector3(marker_around_table.global_position.x, 0.0, marker_around_table.global_position.z),
			Vector3(marker_shelf.global_position.x, 0.0, marker_shelf.global_position.z),
		], &"return_shelf")


func _set_kettle_pouring(pouring: bool, local_pos: Vector3) -> void:
	if pour_kettle_hinge == null:
		return
	var was_pouring: bool = pour_kettle_hinge.visible
	if pouring:
		pour_kettle_hinge.position = local_pos
		pour_kettle_hinge.visible = true
		pour_kettle_hinge.set_opened(true)
		if not was_pouring:
			var am: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null
			if am != null and am.has_method("play_world_sfx"):
				am.call("play_world_sfx", "sfx_tea_pour", pour_kettle_hinge.global_position, 18.0, 260)
	else:
		pour_kettle_hinge.set_opened(false)
		pour_kettle_hinge.visible = false
		if tea_stream_mesh != null:
			tea_stream_mesh.visible = false


func _set_brew_props_in_use(in_use: bool) -> void:
	## Hides loose counter whisk & matcha bowl while Bear's brew animation holds them (zero duplication!).
	if _brew_whisk_prop != null and is_instance_valid(_brew_whisk_prop):
		_brew_whisk_prop.visible = not in_use
	if _brew_matcha_prop != null and is_instance_valid(_brew_matcha_prop):
		_brew_matcha_prop.visible = not in_use


func set_seat_sweets_stage(seat_idx: int, stage: String) -> void:
	## Paired wagashi & empty sweets plate on the EXACT same plate node (matched width & rim!).
	if seat_idx < 0 or seat_idx >= sweets_sprites.size():
		return
	var sp: Sprite3D = sweets_sprites[seat_idx]
	if sp == null or not is_instance_valid(sp):
		return
	if stage == "none":
		sp.visible = false
		return
	var tex_id: String = "prop_tea_wagashi" if stage == "wagashi" else "prop_tea_sweets_plate"
	var tex: Texture2D = ConceptPropsCatalog.get_texture(tex_id)
	if tex != null:
		sp.texture = tex
		sp.hframes = 1
		sp.vframes = 1
		sp.pixel_size = 0.30 / maxf(float(tex.get_width()), 1.0)
	sp.visible = true


func _pay_completed_visit(visit_id: String) -> void:
	if get_tree() == null:
		return
	var econ: Node = get_tree().get_root().get_node_or_null("EconomyManager")
	if econ != null and econ.has_method("record_service_completed"):
		econ.call("record_service_completed", "service_tea_house", visit_id, global_position)
		_log("TEA_PAID ticket=%s via EconomyManager (service_tea_house)" % visit_id)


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


func _build_pavilion_layout() -> void:
	pavilion_root = Node3D.new()
	pavilion_root.name = "WalkableTeaLayout"
	pavilion_root.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)
	add_child(pavilion_root)

	if concept_art:
		_build_concept_pavilion()
	var table_tex: Texture2D = null if concept_art else ConceptArt.optional_texture(TABLE_TEX_PATH)
	var cushion_tex: Texture2D = ConceptArt.texture("garden/cushion") if concept_art else ConceptArt.optional_texture(CUSHION_TEX_PATH)

	# 1. Brew table (back-left) & Guest Tea Table (center-right) with clear walking lane around it!
	if table_tex != null:
		pavilion_root.add_child(_make_prop_sprite("BrewTableProp", table_tex, 0.0024, Vector3(-1.35, 0.36, -0.95)))
		pavilion_root.add_child(_make_prop_sprite("GuestTeaTable", table_tex, 0.0030, Vector3(0.95, 0.36, 0.55)))

	# 2. Hanging swinging lantern
	if not concept_art and ResourceLoader.exists(LANTERN_TEX_PATH):
		hanging_lantern = HingedMechanism3D.new()
		hanging_lantern.name = "TeaLanternHinge"
		hanging_lantern.mode = HingedMechanism3D.Mode.LANTERN
		hanging_lantern.axis = Vector3.BACK
		hanging_lantern.radians_per_sec = 1.05
		hanging_lantern.reach_degrees = 4.0
		hanging_lantern.phase = 1.9
		hanging_lantern.position = Vector3(1.95, 2.35, -0.35)
		pavilion_root.add_child(hanging_lantern)
		hanging_lantern.add_child(_make_prop_sprite("LanternSprite", load(LANTERN_TEX_PATH) as Texture2D, 0.0022, Vector3(0.0, -0.32, 0.0)))

	# 3. Hinged Pouring Kettle (tilts around handle pivot) + Tea Pour Stream (visible ONLY when aimed at cup!)
	pour_kettle_hinge = HingedMechanism3D.new()
	pour_kettle_hinge.name = "PourKettleHinge"
	pour_kettle_hinge.mode = HingedMechanism3D.Mode.DOOR
	pour_kettle_hinge.axis = Vector3.BACK
	pour_kettle_hinge.reach_degrees = 32.0
	pour_kettle_hinge.radians_per_sec = 3.2
	pour_kettle_hinge.visible = false
	pavilion_root.add_child(pour_kettle_hinge)
	if concept_art:
		var kettle := ConceptArt.card(pour_kettle_hinge, "food/tea_kettle_hinged", 0.49, Vector3.ZERO, Vector2(0.22, 0.45))
		kettle.flip_h = true
		pour_kettle_hinge.axis = Vector3.FORWARD
	elif _pot_tex != null:
		pour_kettle_hinge.add_child(_make_prop_sprite("PourKettleSprite", _pot_tex, 0.0018, Vector3(-0.14, 0.0, 0.0)))

	tea_stream_mesh = MeshInstance3D.new()
	tea_stream_mesh.name = "TeaPourStream"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.018
	cyl.bottom_radius = 0.022
	cyl.height = 0.36
	tea_stream_mesh.mesh = cyl
	tea_stream_mesh.position = Vector3(-0.30, -0.20, 0.0)
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(0.58, 0.72, 0.34, 0.85) # Warm matcha green tea stream
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tea_stream_mesh.material_override = tmat
	tea_stream_mesh.visible = false
	if concept_art:
		pavilion_root.add_child(tea_stream_mesh)
		var ribbon := QuadMesh.new()
		ribbon.size = Vector2(0.075, 1)
		tea_stream_mesh.mesh = ribbon
		tmat.albedo_texture = ConceptArt.texture("water/tea_stream")
		tmat.uv1_scale = Vector3(0.3, 0.87, 1)
		tmat.uv1_offset = Vector3(0.35, 0.06, 0)
		tmat.albedo_color = Color.WHITE
		tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	else:
		pour_kettle_hinge.add_child(tea_stream_mesh)

	# 4. Walking route markers (never passing through GuestTeaTable!)
	marker_shelf = _add_marker("KettleShelf", Vector3(-1.55 if concept_art else -1.85, 0.0, -0.45))
	marker_brew = _add_marker("BrewPoint", Vector3(-0.95 if concept_art else -1.15, 0.0, -0.35))
	marker_tray = _add_marker("TrayPickup", Vector3(-1.52, 0.0, 0.12) if concept_art else Vector3(-0.65, 0.0, -0.15))
	marker_around_table = _add_marker("AroundTableWaypoint", Vector3(-0.35, 0.0, 0.35))

	# 5. Two Tea Cushions & Tabletop Cup Anchors squarely ON the flat wooden pavilion floor (100% inside deck, zero overhang!)
	# Both cushions lie FLAT on the upper wooden planks (y=0.048, well inside z in [-1.35, +0.84]).
	var seat_cfgs: Array[Dictionary] = [
		{
			"seat_pos": Vector3(0.86, 0.0, -0.46) if concept_art else Vector3(0.95, 0.0, -0.35),
			"prop_pos": Vector3(0.56, 0.44, 0.10) if concept_art else Vector3(0.75, 0.60, 0.42),
			"sweets_pos": Vector3(0.78, 0.44, 0.11),
			"serve_pos": Vector3(-0.08, 0.0, -0.08),
			"entry_pos": Vector3(0.86, 0.0, -0.92),
			"exit_pos": Vector3(0.10, 0.0, -0.68),
		},
		{
			"seat_pos": Vector3(0.86, 0.0, 0.48) if concept_art else Vector3(0.95, 0.0, 1.38),
			"prop_pos": Vector3(1.06, 0.44, 0.10) if concept_art else Vector3(1.12, 0.60, 0.68),
			"sweets_pos": Vector3(1.28, 0.44, 0.11),
			"serve_pos": Vector3(-0.08, 0.0, 0.42),
			"entry_pos": Vector3(0.86, 0.0, 1.15),
			"exit_pos": Vector3(0.20, 0.0, 1.15),
		},
	]
	seat_points.clear()
	table_prop_anchors.clear()
	cup_sprites.clear()
	sweets_sprites.clear()
	serve_markers.clear()
	seat_records.clear()

	for i: int in range(seat_cfgs.size()):
		var cfg: Dictionary = seat_cfgs[i]
		var sp_pos: Vector3 = cfg["seat_pos"]
		var pr_pos: Vector3 = cfg["prop_pos"]
		var sw_pos: Vector3 = cfg.get("sweets_pos", pr_pos + Vector3(0.22, 0.0, 0.01))
		var sv_pos: Vector3 = cfg["serve_pos"]

		if cushion_tex != null:
			if concept_art:
				# Flat cushion on upper wooden deck planks (y=0.048, width=0.72 -> front edge 0.84, zero step overhang!)
				var cush := ConceptArt.card(pavilion_root, "garden/cushion", 0.72, Vector3(sp_pos.x, 0.048, sp_pos.z), Vector2(0.5, 0.5))
				cush.name = "TeaCushion_%d" % (i + 1)
				cush.rotation.x = -PI * 0.5
				cush.render_priority = 0
			else:
				pavilion_root.add_child(_make_prop_sprite("TeaCushion_%d" % (i + 1), cushion_tex, 0.0022, Vector3(sp_pos.x, 0.14, sp_pos.z)))
		table_prop_anchors.append(_add_marker("TableProp_%d" % (i + 1), pr_pos))
		serve_markers.append(_add_marker("ServePoint_%d" % (i + 1), sv_pos))

		var cup_sp: Sprite3D = null
		if _cup_tex != null:
			if concept_art:
				cup_sp = ConceptArt.card(pavilion_root, "food/tea_cup_empty", 0.26, pr_pos, ConceptPropsCatalog.PIVOT_UV)
				cup_sp.name = "ServedCup_%d" % (i + 1)
				ConceptPropsCatalog.add_contact_shadow(cup_sp, 0.26)
				cup_sp.visible = false
			else:
				cup_sp = _make_prop_sprite("ServedCup_%d" % (i + 1), _cup_tex, 0.0014, pr_pos)
				cup_sp.visible = false
				pavilion_root.add_child(cup_sp)
		cup_sprites.append(cup_sp)
		var sw_sp: Sprite3D = null
		if concept_art:
			sw_sp = ConceptPropsCatalog.make_prop(pavilion_root, "prop_tea_wagashi", 0.30, sw_pos, "TeaSweetsPlate_%d" % (i + 1))
			sw_sp.visible = false
		sweets_sprites.append(sw_sp)

		var ip := InterestPoint3D.new()
		ip.name = "TeaSeat_%d" % (i + 1)
		ip.point_id = "service_tea_house_seat_%d" % (i + 1)
		ip.point_type = InterestPoint3D.PointType.SERVICE_POINT
		ip.capacity = 1
		ip.preferred_animation = "sit"
		ip.position = sp_pos
		pavilion_root.add_child(ip)
		seat_points.append(ip)

		seat_records.append({
			"state": "FREE",
			"visit_id": "",
			"animal": null,
			"drink_timer": 0.0,
		})


func _add_marker(mname: String, local_pos: Vector3) -> Marker3D:
	var mk := Marker3D.new()
	mk.name = mname
	mk.position = local_pos
	pavilion_root.add_child(mk)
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


func _build_concept_pavilion() -> void:
	var floor_card := ConceptArt.card(pavilion_root, "village/tea_pavilion_floor", 5.55, Vector3(0, 0.03, 1.8), Vector2(0.5, 0.88))
	floor_card.rotation.x = -PI * 0.5
	ConceptArt.card(pavilion_root, "village/tea_pavilion_posts_roof", 5.45, Vector3(0, 0, 0.65), Vector2(0.5, 0.88))
	ConceptArt.card(pavilion_root, "building/shelves", 1.35, Vector3(-1.63, 0, -1.33))
	ConceptArt.card(pavilion_root, "food/tea_tray", 0.44, Vector3(-1.32, 0.44, -0.88), Vector2(0.5, 0.90))
	# C3 Tea brew-station props seated squarely ON brew table surface (y=0.44, whisk & matcha hide during Bear's brew!)
	ConceptPropsCatalog.make_prop(pavilion_root, "prop_tea_canister", 0.30, Vector3(-1.18, 0.44, -0.96), "TeaProp_Canister")
	ConceptPropsCatalog.make_prop(pavilion_root, "prop_tea_scoop", 0.25, Vector3(-0.96, 0.44, -0.95), "TeaProp_Scoop")
	_brew_whisk_prop = ConceptPropsCatalog.make_prop(pavilion_root, "prop_tea_whisk", 0.25, Vector3(-0.48, 0.44, -0.95), "TeaProp_Whisk")
	_brew_matcha_prop = ConceptPropsCatalog.make_prop(pavilion_root, "prop_tea_matcha", 0.30, Vector3(-0.74, 0.44, -0.94), "TeaProp_Matcha")
	# The supplied service table has a ramen bowl painted on top. Use only its wooden base.
	for at in [Vector3(-0.8, 0, -1.0), Vector3(0.86, 0, 0.06)]:
		var table := ConceptArt.card(pavilion_root, "ramen/service_table", 1.65, at)
		table.region_enabled = true
		table.region_rect = Rect2(0, 335, 512, 177)
		table.offset.y = 57
		table.scale.y = 1.32
		ConceptArt.blocker(pavilion_root, "Table", at + Vector3.UP * 0.32, Vector3(1.27, 0.64, 0.5))
	_add_marker("SideEntry", Vector3(-2.9, 0, -0.45))
	# Gently swaying A2 glass wind chime suspended from the right roof eave
	var chime := HingedMechanism3D.new()
	chime.name = "TeaWindChime"
	chime.mode = HingedMechanism3D.Mode.LANTERN
	chime.axis = Vector3.BACK
	chime.radians_per_sec = 1.45
	chime.reach_degrees = 6.5
	chime.phase = 1.3
	chime.position = Vector3(2.22, 2.72, 0.64)
	pavilion_root.add_child(chime)
	ConceptArt.card(chime, "garden/wind_chime", 0.58, Vector3.ZERO, Vector2(0.5, 0.08))
	for x: float in [-1.9, 1.9]:
		ConceptArt.blocker(pavilion_root, "RoofPost", Vector3(x, 1.3, 0.65), Vector3(0.20, 2.6, 0.2))
	ConceptArt.blocker(pavilion_root, "Shelf", Vector3(-1.63, 0.65, -1.40), Vector3(1.1, 1.3, 0.5))
