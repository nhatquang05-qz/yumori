extends Node2D

const IsoProjection2D := preload("res://prototype_2d/scripts/iso_projection_2d.gd")
const Bridge2D := preload("res://prototype_2d/scripts/bridge_2d.gd")
const ResortPaths := preload("res://prototype_2d/scripts/resort_paths.gd")
const SpatialHash2D := preload("res://prototype_2d/scripts/spatial_hash_2d.gd")

## Yumori D5.7.7.2 — Full 3D-Parity 2D Guest Animal:
## - Complete resort lifecycle: ARRIVE -> CHECK_IN (Reception) -> PRIMARY -> SECONDARY -> EXPLORE -> EXIT
## - Backed by FacilityRegistry3D (real capacity, slots, queues Q1..Q3, reservations, release on exit)
## - AStar2D ResortPaths routing (never walks through buildings/trees/river, never illegal teleports)
## - Spatial-hash local crowd avoidance (respects walkable cells, never breaks queues or bridge lines)
## - Stuck detection (strictly in WALKING, never confuses valid QUEUING/WAITING_BRIDGE with stuck)
## - Comprehensive validation telemetry for real gameplay integration tests A-E.

signal service_started(guest_id: String, building_id: String, seat_idx: int)
signal service_ended(guest_id: String, building_id: String, seat_idx: int)
signal service_completed(guest_id: String, building_id: String, world_pos: Vector3)
signal bridge_crossed(guest_id: String, bridge_id: String, direction: int)
signal guest_exited(guest_id: String)

enum State {
	IDLE,
	WALKING,
	QUEUING,
	WAITING_BRIDGE,
	CROSSING_BRIDGE,
	USING_FACILITY,
}

enum JourneyStage {
	CHECK_IN = 0,
	PRIMARY_ACTIVITY = 1,
	SECONDARY_ACTIVITY = 2,
	EXPLORE = 3,
	EXIT_RESORT = 4,
}

var guest_id: String = ""
var species_id: String = ""
var world_pos: Vector3 = Vector3.ZERO
var move_speed: float = 2.2
var state: State = State.IDLE
var journey_stage: JourneyStage = JourneyStage.CHECK_IN

var proj: IsoProjection2D = null
var paths: ResortPaths = null
var spatial_hash: SpatialHash2D = null
var facility_registry: FacilityRegistry3D = null
var visual_root: Node2D = null
var anim_sprite: AnimatedSprite2D = null
var contact_shadow: Sprite2D = null

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _waypoints: Array[Dictionary] = []
var _active_bridge: Bridge2D = null
var _bridge_dir: int = 0
var _bridge_target_exit: Vector3 = Vector3.ZERO
var _state_timer: float = 0.0
var _target_facility_id: String = ""
var _target_slot_idx: int = -1
var _target_slot_pos: Vector3 = Vector3.ZERO
var _target_slot_face_pos: Vector3 = Vector3.ZERO
var _has_slot_face_pos: bool = false
var _target_slot_anim: String = "idle"
var awaiting_meal := false
var _active_service_seat: int = -1
var _visual_seat_y: float = 0.0
var _target_seat_y: float = 0.0
var _active_sort_bias_px: float = 0.0
var _visited_types: Array[String] = []
var _visited_instances: Array[String] = []
var _service_paid_for_visit: bool = false
var _facing_left: bool = false
var _facing_cooldown: float = 0.0
var _velocity_xz: Vector2 = Vector2.ZERO
var _last_progress_pos: Vector3 = Vector3.ZERO
var _stuck_timer: float = 0.0
var _last_path_version: int = -1

# Shared world references
var _bridges: Array[Bridge2D] = []
var _facilities: Dictionary = {}
var _wander_points: Array[Vector3] = []
var _height_sampler: Callable = Callable()

# Validation telemetry (zero tolerance on penetration/river/teleport/duplicate_reward)
var crossings_completed: int = 0
var completed_services: int = 0
var obstacle_penetrations: int = 0
var river_violations: int = 0
var rail_clips: int = 0
var rail_clip_count: int:
	get: return rail_clips
var stuck_events: int = 0
var recovery_events: int = 0
var teleport_events: int = 0
var bath_entries := 0
var _bath_jump := false
var _leaving_water := false
var _walking_out := false
var _returning := false
var _heading_exit := false
var _approaching_slot := false
var _slot_goal := Vector3.ZERO
var _exit_goal := Vector3.ZERO
var _escape := false
var _speed_blend := 1.0
var _last_tick_end := Vector3.ZERO
var _initialized := false

static func _gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _bath_booking() -> bool:
	var id := _target_facility_id
	return _target_slot_anim == "soak" and (id == "main_onsen" or id.begins_with("main_onsen_") or id == "private_bath" or id.begins_with("private_bath_"))
var unreachable_destinations: int = 0
var queue_wait_ticks: int = 0

static var _shared_shadow_tex: Texture2D = null
static var audit_violations: bool = false


func setup(
	p_guest_id: String,
	p_species_id: String,
	p_start_pos: Vector3,
	p_proj: IsoProjection2D,
	p_bridges: Array[Bridge2D],
	_p_river_segments: Array,
	p_facilities: Dictionary,
	p_wander_points: Array[Vector3],
	p_height_sampler: Callable,
	p_seed: int = 575,
	p_paths: ResortPaths = null,
	p_registry: FacilityRegistry3D = null,
	p_spatial_hash: SpatialHash2D = null
) -> bool:
	guest_id = p_guest_id
	species_id = p_species_id
	proj = p_proj
	paths = p_paths
	facility_registry = p_registry
	spatial_hash = p_spatial_hash
	_bridges = p_bridges
	_facilities = p_facilities
	_wander_points = p_wander_points
	_height_sampler = p_height_sampler
	_rng.seed = p_seed
	move_speed = _rng.randf_range(2.05, 2.55)
	name = "Guest2D_" + guest_id

	world_pos = paths.snap(p_start_pos) if paths != null else p_start_pos
	world_pos.y = _sample_ground_y(world_pos)
	_last_progress_pos = world_pos
	_last_tick_end = world_pos
	_initialized = true
	if paths != null:
		_last_path_version = paths.build_version

	var frames: SpriteFrames = GuestAnimationManifest.get_or_build_sprite_frames(species_id)
	if frames == null or not frames.has_animation(&"walk"):
		return false

	var render_scale: float = GuestAnimationManifest.get_render_scale(species_id, 1.0)
	var base_px_size: float = GuestAnimationManifest.get_base_pixel_size()
	var sc_2d: float = base_px_size * render_scale * proj.ppu

	contact_shadow = Sprite2D.new()
	contact_shadow.name = "Shadow"
	contact_shadow.texture = _get_shadow_texture()
	contact_shadow.modulate = Color(0.18, 0.14, 0.10, 0.34)
	contact_shadow.scale = Vector2(0.55 * render_scale, 0.30 * render_scale)
	contact_shadow.z_index = -1
	add_child(contact_shadow)

	visual_root = Node2D.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)

	anim_sprite = AnimatedSprite2D.new()
	anim_sprite.name = "AnimSprite"
	anim_sprite.sprite_frames = frames
	anim_sprite.centered = true
	anim_sprite.scale = Vector2(sc_2d, sc_2d * proj.basis_y.y)

	var margins: Dictionary = GuestAnimationManifest.get_foot_margins(species_id)
	var walk_tex: Texture2D = frames.get_frame_texture(&"walk", 0)
	var frame_h: float = walk_tex.get_size().y if walk_tex != null else 128.0
	var foot_margin: float = float(margins.get("walk", 10.0))
	anim_sprite.offset = Vector2(0.0, -(frame_h * 0.5 - foot_margin))
	visual_root.add_child(anim_sprite)

	_play_anim("idle")
	_sync_2d_transform()

	journey_stage = JourneyStage.CHECK_IN
	_state_timer = _rng.randf_range(0.15, 0.85)
	state = State.IDLE
	return true


func notify_navigation_rebuilt() -> void:
	## Called by World2D after dynamic facility construction or Decor placement.
	## Preserves bridge crossers and active facility users; re-routes affected walkers safely!
	if paths == null:
		return
	_last_path_version = paths.build_version
	if state == State.CROSSING_BRIDGE or state == State.WAITING_BRIDGE or state == State.USING_FACILITY:
		return
	if not paths.is_walkable_world(world_pos):
		# Construction may enclose a foot. Walk to the closest free cell before replanning.
		_escape = true
		_velocity_xz = Vector2.ZERO
		_play_anim("walk")
		return
	if state == State.WALKING and not _waypoints.is_empty():
		var final_goal: Vector3 = _waypoints.back()["pos"]
		if _approaching_slot:
			_approaching_slot = false
			_route_to_service(facility_registry.get_guest_booking(guest_id))
		elif not _build_path_to(final_goal):
			_cancel_visit()
		recovery_events += 1


func tick(delta: float) -> void:
	if delta <= 0.0:
		return
	var dt := minf(delta, 0.05)
	var before := world_pos
	if _initialized and _gap(before, _last_tick_end) > 0.0001:
		teleport_events += 1
		world_pos = _last_tick_end
		before = world_pos
	_bath_jump = false
	var was_wet := _leaving_water
	if _leaving_water:
		# Retrace the reserved bath access to the landing, including on checkout.
		if _walk_direct(_slot_goal, dt):
			_leaving_water = false
			_finish_visit()
	elif _escape:
		if _walk_direct(paths.snap(world_pos), dt):
			_escape = false
			if state != State.WALKING:
				_play_anim("idle")
			notify_navigation_rebuilt()
	elif _walking_out and state == State.IDLE:
		_build_path_to(_exit_goal)
	elif _returning and state == State.IDLE:
		_build_path_to(paths.entrance_pos)
	else:
		_advance_state(dt)
	var moved := _gap(before, world_pos)
	if not _bath_jump and moved > move_speed * dt + 0.0001:
		teleport_events += 1
		world_pos = before.move_toward(world_pos, move_speed * dt)
		push_error("Movement budget exceeded: " + guest_id)
	if not _bath_jump:
		# Smooth the height field too: its sampler uses nearest terrain cell.
		world_pos.y = move_toward(before.y, world_pos.y, move_speed * dt)
	_visual_seat_y = move_toward(_visual_seat_y, _target_seat_y, dt * 1.8)
	_last_tick_end = world_pos
	if anim_sprite != null and anim_sprite.animation == &"walk":
		# Use actual wall time, not the clamped simulation step. No catch-up frames.
		var ratio := clampf(moved / (move_speed * delta), 0.0, 1.0)
		_speed_blend = move_toward(_speed_blend, ratio, dt * 6.0)
		anim_sprite.speed_scale = minf(_speed_blend, ratio)
	if audit_violations and paths != null and not was_wet and not _leaving_water and not (state == State.USING_FACILITY and _bath_booking()):
		var viol := paths.check_violation(world_pos, state == State.CROSSING_BRIDGE)
		if viol == "river":
			river_violations += 1
		elif viol.begins_with("obstacle:"):
			obstacle_penetrations += 1
	_sync_2d_transform()


func _walk_direct(goal: Vector3, dt: float) -> bool:
	var offset := Vector2(goal.x - world_pos.x, goal.z - world_pos.z)
	var d := offset.limit_length(move_speed * dt)
	world_pos.x += d.x
	world_pos.z += d.y
	world_pos.y = _sample_ground_y(world_pos)
	var facing := d.normalized()
	_update_facing(facing.x, facing.y)
	return offset.length() <= move_speed * dt


func _advance_state(dt: float) -> void:
	if _facing_cooldown > 0.0:
		_facing_cooldown -= dt

	match state:
		State.IDLE:
			_state_timer -= dt
			if _state_timer <= 0.0:
				_plan_next_journey_step()
		State.WALKING:
			_step_walking(dt)
		State.QUEUING:
			_step_queuing(dt)
		State.WAITING_BRIDGE:
			_step_waiting_bridge(dt)
		State.CROSSING_BRIDGE:
			_step_crossing_bridge(dt)
		State.USING_FACILITY:
			_step_using_facility(dt)

func command_walk_to(goal_pos: Vector3) -> bool:
	## Real gameplay route command (no teleport!). Used by Test E (42 routes).
	if _leaving_water or _escape or _active_bridge != null or state == State.USING_FACILITY:
		return false
	_release_facility_booking()
	_walking_out = false
	_returning = false
	_heading_exit = false
	_approaching_slot = false
	_target_facility_id = ""
	return _build_path_to(goal_pos)


func release_all_resources() -> void:
	_target_seat_y = 0.0
	_active_sort_bias_px = 0.0
	_release_facility_booking()
	if _active_bridge != null:
		_active_bridge.release_crossing(guest_id)
		_active_bridge = null


func _plan_next_journey_step() -> void:
	_release_facility_booking()
	_target_facility_id = ""
	_service_paid_for_visit = false

	match journey_stage:
		JourneyStage.CHECK_IN:
			if _try_book_and_walk_to_facility(["reception"]):
				return
			# If reception is temporarily full, wander briefly then retry
			journey_stage = JourneyStage.PRIMARY_ACTIVITY
			_pick_wander_goal()
		JourneyStage.PRIMARY_ACTIVITY:
			if _try_book_and_walk_to_facility(["main_onsen", "private_bath", "dining", "food_stall", "tea_house", "shop", "wellness", "lodging"]):
				return
			journey_stage = JourneyStage.EXPLORE
			_pick_wander_goal()
		JourneyStage.SECONDARY_ACTIVITY:
			if _try_book_and_walk_to_facility(["main_onsen", "private_bath", "dining", "food_stall", "tea_house", "shop", "wellness", "lodging"]):
				return
			journey_stage = JourneyStage.EXPLORE
			_pick_wander_goal()
		JourneyStage.EXPLORE:
			journey_stage = JourneyStage.EXIT_RESORT
			_pick_wander_goal()
		JourneyStage.EXIT_RESORT:
			var ex_pos: Vector3 = paths.exit_pos if paths != null else Vector3(29.7, 0.0, 21.2)
			if _build_path_to(ex_pos):
				_heading_exit = true
				return
			# Fallback if exit unreachable
			journey_stage = JourneyStage.CHECK_IN
			_pick_wander_goal()


func _try_book_and_walk_to_facility(allowed_types: Array[String]) -> bool:
	if facility_registry == null or paths == null:
		return false
	var candidates: Array[Dictionary] = facility_registry.get_unlocked_facilities()
	if candidates.is_empty():
		return false

	# Score unlocked operational facilities: prefer unvisited types, lower occupancy, available slots/queues
	var best_id: String = ""
	var best_score: float = -1e9
	for f: Dictionary in candidates:
		var fid: String = str(f.get("instance_id", ""))
		var ftype: String = str(f.get("facility_type", ""))
		if not facility_registry.is_facility_operational(fid):
			continue
		if not allowed_types.is_empty() and not (allowed_types.has(ftype) or allowed_types.has(fid)):
			continue
		if not paths.entries.has(fid):
			continue
		var free_slots: int = facility_registry.get_available_service_slot_count(fid)
		var free_q: int = facility_registry.get_available_queue_slot_count(fid)
		if free_slots <= 0 and free_q <= 0:
			continue

		var score: float = 0.0
		score += 4.0 if free_slots > 0 else 1.2
		if not _visited_types.has(ftype):
			score += 3.5
		if not _visited_instances.has(fid):
			score += 2.0
		var ep: Vector3 = paths.entries[fid] as Vector3
		var dist: float = Vector2(ep.x - world_pos.x, ep.z - world_pos.z).length()
		score -= dist * 0.04
		score += _rng.randf_range(0.0, 1.4)
		if score > best_score:
			best_score = score
			best_id = fid

	if best_id.is_empty():
		return false

	# Reserve atomic service slot or queue slot in FacilityRegistry3D!
	var booking: Dictionary = facility_registry.reserve_facility(best_id, guest_id, true)
	if not bool(booking.get("ok", false)):
		return false

	_approaching_slot = false
	_target_facility_id = best_id
	_target_slot_idx = int(booking.get("slot_idx", 0))
	var mode: String = str(booking.get("mode", "SERVICE"))
	var dest_pos: Vector3 = paths.entries[best_id] as Vector3
	if mode == "QUEUE":
		dest_pos = booking.get("target_pos", dest_pos) as Vector3
		dest_pos = paths.snap(dest_pos)
	else:
		_target_slot_pos = booking.get("target_pos", dest_pos) as Vector3
		var sdata: Dictionary = booking.get("slot_data", {}) as Dictionary
		_target_slot_anim = str(sdata.get("anim", "idle"))

	if not _build_path_to(dest_pos):
		_release_facility_booking()
		_target_facility_id = ""
		unreachable_destinations += 1
		return false
	return true


func _pick_wander_goal() -> void:
	if paths == null:
		state = State.IDLE
		_state_timer = 1.0
		return
	for _attempt in range(5):
		var goal_pos: Vector3
		if not _wander_points.is_empty():
			goal_pos = paths.snap(_wander_points[_rng.randi_range(0, _wander_points.size() - 1)])
		else:
			goal_pos = paths.snap(Vector3(_rng.randf_range(-10.0, 14.0), 0.0, _rng.randf_range(-10.0, 16.0)))
		if Vector2(goal_pos.x - world_pos.x, goal_pos.z - world_pos.z).length() < 1.5:
			continue
		if _build_path_to(goal_pos):
			return
	state = State.IDLE
	_state_timer = 1.0
	_play_anim("idle")


func _build_path_to(goal_pos: Vector3) -> bool:
	_waypoints.clear()
	if _active_bridge != null:
		_active_bridge.release_crossing(guest_id)
		_active_bridge = null
	if paths == null:
		return false
	_waypoints = paths.route(world_pos, goal_pos)
	if _waypoints.is_empty():
		unreachable_destinations += 1
		state = State.IDLE
		_state_timer = 0.8
		_play_anim("idle")
		return false
	_velocity_xz = Vector2.ZERO
	_last_progress_pos = world_pos
	_stuck_timer = 0.0
	state = State.WALKING
	_play_anim("walk")
	return true


func _step_walking(dt: float) -> void:
	if _waypoints.is_empty():
		_arrive_at_goal()
		return

	var point: Dictionary = _waypoints[0]
	var target: Vector3 = point["pos"] as Vector3
	var dx: float = target.x - world_pos.x
	var dz: float = target.z - world_pos.z
	var dist: float = sqrt(dx * dx + dz * dz)
	var step: float = move_speed * dt
	if _waypoints.size() == 1 and not _target_facility_id.is_empty():
		step *= lerpf(0.72, 1.0, smoothstep(0.0, 0.55, dist))

	if dist <= step:
		world_pos.x = target.x
		world_pos.z = target.z
		world_pos.y = _sample_ground_y(world_pos)
		_velocity_xz = Vector2.ZERO
		_waypoints.remove_at(0)
		if point.has("bridge"):
			_active_bridge = point["bridge"] as Bridge2D
			_bridge_dir = 1 if bool(point["forward"]) else -1
			_bridge_target_exit = _active_bridge.get_exit_point(bool(point["forward"]))
			state = State.WAITING_BRIDGE
			_stuck_timer = 0.0
			_play_anim("idle")
			return
		if _waypoints.is_empty():
			_arrive_at_goal()
			return
	else:
		var dir_xz := Vector2(dx / dist, dz / dist)
		var desired_vel := dir_xz * move_speed

		# Local crowd avoidance via SpatialHash2D (never pushes into obstacles or river!)
		var avoid_vec := _compute_local_avoidance(dir_xz)
		var speed_factor := 1.0
		if avoid_vec.z < 1.0:
			speed_factor = avoid_vec.z
		# Near final doorway/slot, avoid stalling behind stationary neighbors at adjacent slots
		if _waypoints.size() == 1 and dist < 1.1:
			speed_factor = maxf(speed_factor, 0.80)
		var steered := (desired_vel * speed_factor + Vector2(avoid_vec.x, avoid_vec.y)).limit_length(move_speed)
		_velocity_xz = _velocity_xz.lerp(steered, clampf(dt * 10.0, 0.0, 1.0))

		var cand := Vector3(world_pos.x + _velocity_xz.x * dt, 0.0, world_pos.z + _velocity_xz.y * dt)
		if dist < 0.85 or point.has("bridge") or not paths.is_walkable_world(world_pos):
			cand = world_pos + Vector3(dir_xz.x, 0, dir_xz.y) * step * speed_factor
		if paths != null and paths.is_walkable_world(cand) and paths.is_segment_clear(world_pos, cand):
			world_pos.x = cand.x
			world_pos.z = cand.z
		else:
			var direct := world_pos + Vector3(dir_xz.x, 0, dir_xz.y) * step * speed_factor
			if point.has("bridge") or not paths.is_walkable_world(world_pos) or paths.is_segment_clear(world_pos, direct) or paths.is_walkable_world(direct):
				world_pos.x = direct.x
				world_pos.z = direct.z
			_velocity_xz = Vector2.ZERO

		_update_facing(dir_xz.x, dir_xz.y)

	world_pos.y = _sample_ground_y(world_pos)

	# Stuck detection (strictly while WALKING, never while QUEUING or WAITING_BRIDGE!)
	if Vector2(world_pos.x - _last_progress_pos.x, world_pos.z - _last_progress_pos.z).length() > 0.35:
		_last_progress_pos = world_pos
		_stuck_timer = 0.0
	else:
		_stuck_timer += dt
		if _stuck_timer >= 2.6:
			stuck_events += 1
			_stuck_timer = 0.0
			_recover_from_stuck()


func _compute_local_avoidance(forward_xz: Vector2) -> Vector3:
	## Returns Vector3(steer_x, steer_z, speed_scale) using O(1) SpatialHash2D lookup.
	if spatial_hash == null:
		return Vector3(0.0, 0.0, 1.0)
	var peers: Array = spatial_hash.query_neighbors(world_pos, 1.25, self)
	if peers.is_empty():
		return Vector3(0.0, 0.0, 1.0)

	var push := Vector2.ZERO
	var speed_scale := 1.0
	for p_node in peers:
		var other := p_node as Node2D
		if other == null or other.state == State.USING_FACILITY or other.state == State.CROSSING_BRIDGE:
			continue
		var diff := Vector2(world_pos.x - other.world_pos.x, world_pos.z - other.world_pos.z)
		var d := diff.length()
		if d < 0.01 or d > 1.25:
			continue
		var away := diff / d
		var weight := (1.25 - d) / 1.25

		# Check if peer is directly ahead of us
		var ahead_dot := forward_xz.dot(-away)
		if ahead_dot > 0.55 and d < 0.95:
			if other.state == State.QUEUING or other.state == State.WAITING_BRIDGE or other.state == State.IDLE:
				speed_scale = minf(speed_scale, 0.35)
			# Gentle right-hand lateral pass for oncoming traffic
			var right_perp := Vector2(-forward_xz.y, forward_xz.x)
			push += right_perp * (0.75 * weight)
		push += away * (0.90 * weight)

	return Vector3(push.x, push.y, speed_scale)


func _recover_from_stuck() -> void:
	## Safe stuck recovery: recomputes AStar route or selects a new valid destination.
	## NEVER teleports through obstacles or water!
	recovery_events += 1
	if not _waypoints.is_empty() and paths != null:
		var goal: Vector3 = _waypoints.back()["pos"] as Vector3
		var reroute := paths.route(world_pos, goal)
		if not reroute.is_empty():
			_waypoints = reroute
			if _approaching_slot and _gap(_waypoints.back()["pos"], _slot_goal) > 0.0001 and paths.is_segment_clear(_waypoints.back()["pos"], _slot_goal):
				_waypoints.append({"pos": _slot_goal})
			_last_progress_pos = world_pos
			return
	_release_facility_booking()
	_target_facility_id = ""
	_waypoints.clear()
	state = State.IDLE
	_state_timer = 0.4
	_play_anim("idle")


func _step_queuing(dt: float) -> void:
	## Valid queue wait (distinct from stuck!). Polls promotion into service slot.
	queue_wait_ticks += 1
	_state_timer -= dt
	if facility_registry == null or _target_facility_id.is_empty():
		state = State.IDLE
		_state_timer = 0.3
		return
	var booking: Dictionary = facility_registry.get_guest_booking(guest_id)
	if booking.is_empty():
		state = State.IDLE
		_state_timer = 0.3
		return
	if str(booking.get("mode", "")) == "SERVICE":
		# Promoted from queue to an active service slot!
		_route_to_service(booking)
		return
	if booking.has("target_pos") and paths != null:
		var queue_goal := paths.snap(booking["target_pos"])
		if _gap(queue_goal, world_pos) > 0.001:
			if not _build_path_to(queue_goal):
				_cancel_visit()
			return
	# Safety patience cap (18s) so queues never deadlock under 30-guest stress
	if _state_timer <= 0.0:
		_release_facility_booking()
		_target_facility_id = ""
		journey_stage = JourneyStage.EXPLORE
		state = State.IDLE
		_state_timer = 0.4


func _step_waiting_bridge(_dt: float) -> void:
	if _active_bridge == null:
		state = State.WALKING
		return
	if _active_bridge.request_crossing(guest_id, _bridge_dir):
		state = State.CROSSING_BRIDGE
		_play_anim("walk")


func _step_crossing_bridge(dt: float) -> void:
	if _active_bridge == null:
		state = State.WALKING
		return
	_active_bridge.request_crossing(guest_id, _bridge_dir)
	var dx: float = _bridge_target_exit.x - world_pos.x
	var dz: float = _bridge_target_exit.z - world_pos.z
	var dist: float = sqrt(dx * dx + dz * dz)
	var step: float = move_speed * dt

	if dist <= step:
		world_pos.x = _bridge_target_exit.x
		world_pos.z = _bridge_target_exit.z
		world_pos.y = _sample_ground_y(world_pos)
		var finished_bridge: Bridge2D = _active_bridge
		var finished_dir: int = _bridge_dir
		_active_bridge.release_crossing(guest_id)
		_active_bridge = null
		_bridge_dir = 0
		crossings_completed += 1
		bridge_crossed.emit(guest_id, finished_bridge.id, finished_dir)
		if _waypoints.is_empty():
			_arrive_at_goal()
		else:
			_last_progress_pos = world_pos
			_stuck_timer = 0.0
			state = State.WALKING
			_play_anim("walk")
		return

	var nx: float = dx / dist
	var nz: float = dz / dist
	world_pos.x += nx * step
	world_pos.z += nz * step
	_update_facing(nx, nz)

	var clamped: Vector3 = _active_bridge.clamp_to_corridor(world_pos)
	var lxz: Vector2 = _active_bridge.world_to_local_xz(world_pos)
	if absf(lxz.y) > _active_bridge.deck_width * 0.5:
		rail_clips += 1
	world_pos.y = clamped.y


func _cancel_visit() -> void:
	_target_seat_y = 0.0
	_active_sort_bias_px = 0.0
	_release_facility_booking()
	_target_facility_id = ""
	_approaching_slot = false
	_waypoints.clear()
	state = State.IDLE
	_state_timer = 0.4
	_play_anim("idle")


func _arrive_at_goal() -> void:
	if _walking_out:
		_walking_out = false
	elif _returning:
		_returning = false
		journey_stage = JourneyStage.CHECK_IN
	elif _heading_exit:
		_heading_exit = false
		release_all_resources()
		guest_exited.emit(guest_id)
		_visited_types.clear()
		_visited_instances.clear()
		_returning = true
		_build_path_to(paths.entrance_pos)
		return
	elif not _target_facility_id.is_empty() and facility_registry != null:
		var booking: Dictionary = facility_registry.get_guest_booking(guest_id)
		if str(booking.get("mode", "")) == "QUEUE":
			state = State.QUEUING
			_state_timer = 18.0
			_play_anim("idle")
			return
		if not _approaching_slot:
			_route_to_service(booking, false)
			return
		if _gap(world_pos, _slot_goal) > 0.0001:
			_cancel_visit()
			return
		# Occupy on a separate tick. Even the final few centimetres cost time.
		state = State.QUEUING
		_state_timer = 18.0
		return
	state = State.IDLE
	_state_timer = _rng.randf_range(0.35, 0.9)
	_play_anim("idle")


func _route_to_service(booking: Dictionary, allow_occupy: bool = true) -> void:
	if booking.get("mode", "") != "SERVICE" or booking.get("instance_id", "") != _target_facility_id or not paths.entries.has(_target_facility_id):
		_cancel_visit()
		return
	var idx := int(booking.get("slot_idx", -1))
	if _approaching_slot and idx != _target_slot_idx:
		_approaching_slot = false
	_target_slot_idx = idx
	_target_slot_pos = booking["target_pos"]
	var data: Dictionary = booking.get("slot_data", {})
	_target_slot_anim = str(data.get("anim", "idle"))
	_has_slot_face_pos = data.has("face_pos")
	_target_slot_face_pos = data.get("face_pos", Vector3.ZERO) as Vector3
	var wet := _bath_booking()
	var entry: Vector3 = paths.entries[_target_facility_id]
	if wet and _gap(entry, _target_slot_pos) > 8.0:
		_cancel_visit()
		return
	var goal := entry if wet else _target_slot_pos
	if not paths.is_walkable_world(goal):
		goal = paths.snap(goal)
		if _gap(goal, _target_slot_pos) > 0.5 and not wet:
			_cancel_visit()
			return
	_slot_goal = goal
	_approaching_slot = true
	if _gap(world_pos, goal) > 0.0001:
		if paths.is_segment_clear(world_pos, goal) and _gap(world_pos, goal) <= 1.5:
			_waypoints.clear()
			_waypoints.append({"pos": goal})
			_velocity_xz = Vector2.ZERO
			_last_progress_pos = world_pos
			_stuck_timer = 0.0
			state = State.WALKING
			_play_anim("walk")
		else:
			if not _build_path_to(goal):
				_cancel_visit()
				return
			var last: Vector3 = _waypoints.back()["pos"]
			if not paths.is_segment_clear(last, goal):
				_cancel_visit()
				return
			if _gap(last, goal) > 0.0001:
				_waypoints.append({"pos": goal})
		return
	if not allow_occupy:
		state = State.QUEUING
		_state_timer = 18.0
		_play_anim("idle")
		return
	var occupied := facility_registry.occupy_reserved_slot(_target_facility_id, guest_id)
	if not bool(occupied.get("ok", false)):
		_cancel_visit()
		return
	_approaching_slot = false
	if wet:
		# Only legal discontinuity: from this bath's landing into its occupied tub.
		_bath_jump = true
		bath_entries += 1
		_target_seat_y = 0.0
		_visual_seat_y = 0.0
		_active_sort_bias_px = 0.0
		world_pos = _target_slot_pos
		# Preserve elevated tub water height (private_bath soak_pos.y = ~1.55..2.42) instead of ground height!
		if absf(_target_slot_pos.y) < 0.001:
			world_pos.y = _sample_ground_y(world_pos)
	else:
		_target_seat_y = float(data.get("surface_height", 0.0))
		if _target_facility_id in ["tea_house", "tea_house_2"]:
			var minimum := 0.035 if _target_facility_id == "tea_house" else 0.032
			_target_seat_y = maxf(minimum, _target_seat_y + ConceptPropsCatalog.get_sit_surface_y_offset(species_id, "sit"))
		_active_sort_bias_px = float(data.get("sort_bias_px", 0.0))
		if _has_slot_face_pos:
			var fdx := _target_slot_face_pos.x - world_pos.x
			var fdz := _target_slot_face_pos.z - world_pos.z
			_facing_cooldown = 0.0
			_update_facing(fdx, fdz)
	_active_service_seat = _target_slot_idx
	state = State.USING_FACILITY
	_state_timer = 3.4 if _target_facility_id in ["food_stall_2", "tea_house_2"] else _rng.randf_range(2.2, 4.0)
	awaiting_meal = _target_facility_id in ["tea_house", "tea_house_2", "food_stall", "food_stall_2"]
	_play_anim("sit" if awaiting_meal else _target_slot_anim)
	service_started.emit(guest_id, _target_facility_id, _active_service_seat)
	if awaiting_meal and service_started.get_connections().is_empty():
		receive_meal()


func receive_meal() -> void:
	if state != State.USING_FACILITY or not awaiting_meal:
		return
	awaiting_meal = false
	match _target_facility_id:
		"food_stall": _state_timer = 4.2
		"tea_house": _state_timer = 3.8
		_: _state_timer = maxf(_state_timer, 3.4 / 3.0)
	_play_anim(_target_slot_anim)


func _step_using_facility(dt: float) -> void:
	if awaiting_meal:
		if _target_facility_id.ends_with("_2"):
			_state_timer -= dt
		return
	_state_timer -= dt
	if _state_timer <= 0.0:
		var completed_bid: String = _target_facility_id
		if not _service_paid_for_visit and not completed_bid.is_empty():
			_service_paid_for_visit = true
			completed_services += 1
			service_completed.emit(guest_id, completed_bid, world_pos)
		# Track visited facility & advance journey stage
		if not completed_bid.is_empty():
			_visited_instances.append(completed_bid)
			if facility_registry != null:
				var f: Dictionary = facility_registry.get_facility(completed_bid)
				var ftype: String = str(f.get("facility_type", completed_bid))
				if not _visited_types.has(ftype):
					_visited_types.append(ftype)
		if _bath_booking():
			_leaving_water = true
			_play_anim("walk")
		else:
			_finish_visit()


func _finish_visit() -> void:
	_target_seat_y = 0.0
	_active_sort_bias_px = 0.0
	var bid := _target_facility_id
	if _active_service_seat >= 0 and not bid.is_empty():
		service_ended.emit(guest_id, bid, _active_service_seat)
		_active_service_seat = -1
		awaiting_meal = false
	_exit_goal = paths.exits.get(bid, _slot_goal)
	facility_registry.mark_service_completed(bid, guest_id)
	_target_slot_idx = -1
	_target_facility_id = ""
	_advance_journey_stage()
	_walking_out = true
	_build_path_to(_exit_goal)


func _advance_journey_stage() -> void:
	match journey_stage:
		JourneyStage.CHECK_IN:
			journey_stage = JourneyStage.PRIMARY_ACTIVITY
		JourneyStage.PRIMARY_ACTIVITY:
			journey_stage = JourneyStage.SECONDARY_ACTIVITY
		JourneyStage.SECONDARY_ACTIVITY:
			journey_stage = JourneyStage.EXPLORE
		JourneyStage.EXPLORE:
			journey_stage = JourneyStage.EXIT_RESORT
		_:
			journey_stage = JourneyStage.EXIT_RESORT


func _release_facility_booking() -> void:
	if _active_service_seat >= 0 and not _target_facility_id.is_empty():
		service_ended.emit(guest_id, _target_facility_id, _active_service_seat)
		_active_service_seat = -1
		awaiting_meal = false
	if facility_registry != null:
		facility_registry.release_guest(guest_id)
	_target_slot_idx = -1


func _update_facing(dx: float, dz: float) -> void:
	if proj == null or _facing_cooldown > 0.0:
		return
	var screen_dx: float = dx * proj.basis_x.x + dz * proj.basis_x.z
	if absf(screen_dx) > 0.12:
		var want_left := screen_dx < 0.0
		if want_left != _facing_left:
			_facing_left = want_left
			_facing_cooldown = 0.25
			if anim_sprite != null:
				anim_sprite.flip_h = _facing_left


func _play_anim(anim_name: String) -> void:
	if anim_sprite == null or anim_sprite.sprite_frames == null:
		return
	var mapped := anim_name
	if mapped == "soak" and not anim_sprite.sprite_frames.has_animation(&"soak") and anim_sprite.sprite_frames.has_animation(&"bath"):
		mapped = "bath"
	var sn := StringName(mapped)
	if not anim_sprite.sprite_frames.has_animation(sn):
		sn = &"idle" if anim_sprite.sprite_frames.has_animation(&"idle") else &"walk"
	if anim_sprite.animation != sn or not anim_sprite.is_playing():
		anim_sprite.speed_scale = 1.0
		if sn == &"walk":
			_speed_blend = 0.0
			anim_sprite.speed_scale = 0.0
		anim_sprite.play(sn)


func _sync_2d_transform() -> void:
	if proj == null:
		return
	position = proj.world_ground_to_2d(world_pos.x, world_pos.z) + Vector2(0.0, _active_sort_bias_px)
	if visual_root != null:
		visual_root.position = Vector2(0.0, proj.height_offset_y(world_pos.y + _visual_seat_y) - _active_sort_bias_px)
	if contact_shadow != null:
		contact_shadow.visible = not (state == State.USING_FACILITY and _target_facility_id in ["tea_house", "tea_house_2"])
		contact_shadow.position = Vector2(0.0, proj.height_offset_y(world_pos.y) - _active_sort_bias_px)


func _sample_ground_y(wp: Vector3) -> float:
	if _height_sampler.is_valid():
		return float(_height_sampler.call(wp))
	return 0.0


static func _get_shadow_texture() -> Texture2D:
	if _shared_shadow_tex != null:
		return _shared_shadow_tex
	var sz := 48
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := float(sz) * 0.5
	for y in range(sz):
		for x in range(sz):
			var dx := (float(x) + 0.5 - c) / c
			var dy := (float(y) + 0.5 - c) / c
			var r := sqrt(dx * dx + dy * dy)
			var a := clampf(1.0 - smoothstep(0.25, 1.0, r), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a))
	_shared_shadow_tex = ImageTexture.create_from_image(img)
	return _shared_shadow_tex
