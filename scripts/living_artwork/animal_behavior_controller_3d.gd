class_name AnimalBehaviorController3D
extends Node

## Modular 3D Behavior & Navigation Controller for HybridAnimal3D guests (Phase 3.2).
## Drives the 8-state AnimalStateMachine3D over InterestPointRegistry3D and NavigationAgent3D.
## Key guarantees:
##  - Paths computed ONLY on state transitions / target changes (never every frame)
##  - Staggered AI & neighbor separation ticks (Android-friendly)
##  - Smooth arrival damping + facing hysteresis (zero vibrating or flip-flopping)
##  - Stuck detection & unreachable target recovery
##  - Uses ONLY existing official animal animations (no scale/squash/stretch)

signal behavior_state_changed(guest_id: String, state_name: String)
signal service_interaction_completed(guest_id: String, point_id: String)
signal guest_departed(guest_id: String)
signal world_destination_arrived(guest_id: String, tag: String)
signal destination_commanded(guest_id: String, destination_tag: String)
signal stuck_recovered(guest_id: String, reason: String, pos: Vector3, target: Vector3)

@export_range(0.1, 0.8, 0.05) var ai_tick_interval: float = 0.25
@export_range(0.25, 1.0, 0.05) var arrival_distance: float = 0.48
@export_range(0.6, 2.5, 0.1) var separation_radius: float = 1.25
@export_range(0.2, 2.5, 0.1) var separation_strength: float = 0.85
@export_range(1.5, 5.0, 0.25) var stuck_timeout_sec: float = 2.4
@export_range(0.15, 1.0, 0.05) var facing_flip_cooldown_sec: float = 0.45

const WALK_ENTER_SPEED_MPS: float = 0.26
const WALK_EXIT_SPEED_MPS: float = 0.12

var ground_height: Callable
var guest_id: String = ""
var fsm: AnimalStateMachine3D = AnimalStateMachine3D.new()
var current_point: InterestPoint3D = null
var last_point_id: String = ""
var stay_elapsed_sec: float = 0.0
var max_stay_sec: float = 75.0
var completed_activities: int = 0
var stuck_recoveries: int = 0
var active: bool = false
var journey_planner: Callable = Callable() # Optional resort director planner: func(guest_id, ctrl) -> bool
var actual_speed_mps: float = 0.0
var custom_destination_tag: String = ""
## A seated interaction can drive the last visible strides while the agent
## waits on the navigation edge. The interaction releases this on cancellation.
var owns_wait_pose := false
var bridge_crossings_completed: int = 0

var _is_walking_anim: bool = false
var _last_frame_xz: Vector2 = Vector2.ZERO
var _bridge_entry_x_sign: int = 0

var _animal: HybridAnimal3D = null
var _nav_agent: NavigationAgent3D = null
var _registry: InterestPointRegistry3D = null
var _peers_provider: Callable = Callable()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _move_speed: float = 2.2
var _velocity: Vector3 = Vector3.ZERO
var _separation_vec: Vector3 = Vector3.ZERO
var _target_pos: Vector3 = Vector3.ZERO

var _ai_tick_accum: float = 0.0
var allow_long_routes := false
var _measure_route := false
var _route_start := Vector3.ZERO
var _route_length := 0.0
var _route_wait := 0.0
var _reported_recoveries := 0
var _path_wait_frames: int = 0
var _stuck_timer: float = 0.0
var _last_progress_pos: Vector3 = Vector3.ZERO
var _facing_cooldown: float = 0.0
var _look_around_timer: float = 0.0
var _active_bridge: MasterBridge3D = null
var _waiting_bridge: MasterBridge3D = null
var _waiting_bridge_dir: int = 0
var _yielding_for_bridge: bool = false
var _bridge_yield_elapsed: float = 0.0
var _valid_bridge_wait_sec: float = 0.0
var _last_walk_step_frame: int = -1
var _current_path_desired_dist: float = 1.15
var _bridges_provider: Callable = Callable()
var _corner_nudge_active: bool = false
var _corner_nudge_target: Vector3 = Vector3.ZERO
var _corner_nudge_timer: float = 0.0
var _corner_nudge_cooldown: float = 0.0
var _slow_progress_sec: float = 0.0
var _bridge_timeout_grace_sec: float = 0.0

var _precision_token: int = 0
var _precision_step_active: bool = false
var _precision_pose_ready: bool = false
var _precision_target: Vector3 = Vector3.ZERO
# Keep the same distance per animation cycle through turns and service approaches.
# Shrinking it near the destination reinterprets all previously walked distance.
const GUEST_STRIDE_M := 0.88
var _precision_speed_mps: float = 1.8
var _precision_on_arrived: Callable = Callable()
var _vertical_step_active: bool = false
var _vertical_target_y: float = 0.0
var _vertical_speed_mps: float = 1.6
var _vertical_on_done: Callable = Callable()


func setup(
	animal: HybridAnimal3D,
	registry: InterestPointRegistry3D,
	peers_provider: Callable,
	p_guest_id: String,
	stagger_index: int = 0
) -> void:
	_animal = animal
	_nav_agent = animal.nav_agent if animal != null else null
	_registry = registry
	_peers_provider = peers_provider
	guest_id = p_guest_id

	# Disable HybridAnimal3D's legacy simple wander loop so this 8-state controller owns movement.
	if _animal != null:
		_animal.ai_active = false

	_rng.randomize()
	var base_spd: float = 1.05
	if _animal != null and _animal.species_data != null:
		base_spd = clampf(_animal.species_data.move_speed / 48.0, 0.78, 1.32)
	_move_speed = base_spd * _rng.randf_range(0.92, 1.08)
	max_stay_sec = _rng.randf_range(55.0, 105.0)
	_ai_tick_accum = fmod(float(stagger_index) * 0.043, ai_tick_interval)

	if _nav_agent != null:
		_current_path_desired_dist = 0.56
		_nav_agent.path_desired_distance = _current_path_desired_dist
		_nav_agent.target_desired_distance = maxf(arrival_distance, 0.85)
		_nav_agent.path_height_offset = 0.0
		_nav_agent.avoidance_enabled = false


func set_bridges_provider(provider: Callable) -> void:
	_bridges_provider = provider


func _get_world_bridges() -> Array:
	if _bridges_provider.is_valid():
		var res: Variant = _bridges_provider.call()
		if res is Array:
			return res as Array
	var tree: SceneTree = get_tree()
	return tree.get_nodes_in_group("master_bridges_3d") if tree != null else []

	if not fsm.state_changed.is_connected(_on_fsm_state_changed):
		fsm.state_changed.connect(_on_fsm_state_changed)

	_last_progress_pos = _animal.position if _animal != null else Vector3.ZERO
	_last_frame_xz = Vector2(_last_progress_pos.x, _last_progress_pos.z)


func start_lifecycle(initial_state: AnimalStateMachine3D.State = AnimalStateMachine3D.State.ARRIVING) -> void:
	active = true
	stay_elapsed_sec = 0.0
	completed_activities = 0
	stuck_recoveries = 0
	actual_speed_mps = 0.0
	_is_walking_anim = false
	custom_destination_tag = ""
	if _animal != null:
		_last_frame_xz = Vector2(_animal.position.x, _animal.position.z)
	set_process(true)
	_enter_state(initial_state)


func stop_lifecycle() -> void:
	active = false
	_velocity = Vector3.ZERO
	actual_speed_mps = 0.0
	_is_walking_anim = false
	_separation_vec = Vector3.ZERO
	custom_destination_tag = ""
	_cancel_corner_nudge()
	cancel_precision_motion()
	_cancel_bridge_wait()
	_release_bridge_lease()
	_release_current_point()
	set_process(false)


func _cancel_corner_nudge() -> void:
	_corner_nudge_active = false
	_corner_nudge_timer = 0.0
	_slow_progress_sec = 0.0


func _cancel_bridge_wait() -> void:
	if _waiting_bridge != null and is_instance_valid(_waiting_bridge):
		_waiting_bridge.cancel_wait(guest_id)
	_waiting_bridge = null
	_waiting_bridge_dir = 0
	_yielding_for_bridge = false
	_bridge_yield_elapsed = 0.0
	_valid_bridge_wait_sec = 0.0


func cancel_precision_motion() -> void:
	_precision_token += 1
	_precision_step_active = false
	_precision_pose_ready = false
	_precision_on_arrived = Callable()
	_vertical_step_active = false
	_vertical_on_done = Callable()
	if not active:
		set_process(false)


func is_precision_moving() -> bool:
	return _precision_step_active or _vertical_step_active


func command_step_to_world_position(
	world_pos: Vector3,
	on_arrived: Callable = Callable(),
	speed_scale: float = 0.85,
	max_step_seconds: float = 0.0
) -> int:
	## Single-owner physical step-based locomotion for short/precision movements (e.g. approach seat/counter/rim).
	## Enters walk pose BEFORE moving horizontally, scales speed for ultra-short steps,
	## advances leg phase strictly from real distance traveled, and NEVER snaps on arrival.
	cancel_precision_motion()
	_precision_token += 1
	var tok: int = _precision_token
	if _animal == null or not is_instance_valid(_animal):
		if on_arrived.is_valid():
			on_arrived.call()
		return tok
	_velocity = Vector3.ZERO
	_target_pos = Vector3(world_pos.x, _animal.global_position.y, world_pos.z)
	var curr_xz := Vector2(_animal.global_position.x, _animal.global_position.z)
	var tgt_xz := Vector2(world_pos.x, world_pos.z)
	var d_xz: float = curr_xz.distance_to(tgt_xz)
	if d_xz <= 0.0005:
		# Negligible numerical error: keep exact coordinates without snapping!
		_animal.plant_feet_idle("idle")
		if on_arrived.is_valid():
			on_arrived.call()
		return tok
	_precision_target = Vector3(world_pos.x, _animal.global_position.y, world_pos.z)
	var base_spd: float = clampf(_move_speed * speed_scale, 0.48, 1.12)
	_precision_speed_mps = clampf(base_spd * clampf(d_xz / 0.42, 0.42, 1.0), 0.34, base_spd)
	if max_step_seconds > 0.0:
		# Include room for the final 30 cm of deceleration on a timed seat approach.
		_precision_speed_mps = maxf(_precision_speed_mps, (d_xz + 0.30) / max_step_seconds)
	_precision_on_arrived = on_arrived
	_precision_step_active = true
	_precision_pose_ready = false
	_face_toward_world(_precision_target)
	_animal.begin_walk_step("walk", GUEST_STRIDE_M)
	_is_walking_anim = true
	set_process(true)
	return tok


func command_vertical_transition(
	target_y: float,
	speed_mps: float = 1.6,
	on_done: Callable = Callable()
) -> int:
	## Smooth vertical-only elevation transition in place (e.g. lowering into or rising out of a bath tub/pool).
	## Zero horizontal displacement!
	cancel_precision_motion()
	_precision_token += 1
	var tok: int = _precision_token
	if _animal == null or not is_instance_valid(_animal):
		if on_done.is_valid():
			on_done.call()
		return tok
	if absf(_animal.global_position.y - target_y) <= 0.0005:
		if on_done.is_valid():
			on_done.call()
		return tok
	_vertical_target_y = target_y
	_vertical_speed_mps = maxf(speed_mps, 0.4)
	_vertical_on_done = on_done
	_vertical_step_active = true
	set_process(true)
	return tok


func _face_toward_world(world_pos: Vector3) -> void:
	if _animal == null or _animal.sprite_3d == null:
		return
	var diff: Vector3 = world_pos - _animal.global_position
	diff.y = 0.0
	if diff.length_squared() < 0.0001:
		return
	var vp: Viewport = _animal.get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam != null:
		var dot_r: float = diff.dot(cam.global_transform.basis.x)
		if absf(dot_r) > 0.02:
			_animal.sprite_3d.flip_h = dot_r < 0.0
	else:
		if absf(diff.x) > 0.02:
			_animal.sprite_3d.flip_h = diff.x < 0.0


func command_leave() -> void:
	if not active:
		return
	custom_destination_tag = ""
	_enter_state(AnimalStateMachine3D.State.LEAVING)


func command_go_to_world_position(
	world_pos: Vector3,
	tag: String = "",
	move_state: AnimalStateMachine3D.State = AnimalStateMachine3D.State.MOVING_TO_TARGET,
	timeout_sec: float = 34.0
) -> bool:
	## Sends this guest reliably to any navigable world destination with a completion tag.
	if not active or _animal == null:
		return false
	cancel_precision_motion()
	destination_commanded.emit(guest_id, tag)
	_release_current_point()
	custom_destination_tag = tag
	_stuck_timer = 0.0
	_last_progress_pos = _animal.position
	fsm.transition_to(move_state, timeout_sec)
	_set_nav_target(world_pos)
	return true


func command_wait_in_place(duration_sec: float = 2.5, anim_name: String = "idle") -> void:
	if not active or _animal == null:
		return
	_cancel_bridge_wait()
	_release_bridge_lease()
	_velocity = Vector3.ZERO
	actual_speed_mps = 0.0
	_is_walking_anim = false
	fsm.transition_to(AnimalStateMachine3D.State.WAITING, maxf(0.4, duration_sec))
	_play_animal_anim(anim_name)


func command_interact_in_place(duration_sec: float, anim_name: String = "idle", is_relaxing: bool = false, tag: String = "custom_service") -> void:
	if not active or _animal == null:
		return
	_cancel_bridge_wait()
	_release_bridge_lease()
	_velocity = Vector3.ZERO
	actual_speed_mps = 0.0
	_is_walking_anim = false
	custom_destination_tag = tag
	_play_animal_anim(anim_name)
	var st: AnimalStateMachine3D.State = AnimalStateMachine3D.State.RELAXING if is_relaxing else AnimalStateMachine3D.State.INTERACTING
	fsm.transition_to(st, maxf(0.5, duration_sec))


func command_go_to_point(point_id: String, move_state: AnimalStateMachine3D.State = AnimalStateMachine3D.State.MOVING_TO_TARGET) -> bool:
	## Directs this guest cleanly to a specific enabled, reachable InterestPoint3D (single reservation!).
	if not active or _registry == null or _animal == null or point_id.is_empty():
		return false
	var pt: InterestPoint3D = _registry.get_point_by_id(point_id)
	if pt == null or not pt.enabled or not pt.has_available_slot(guest_id):
		return false
	_release_current_point()
	custom_destination_tag = ""
	if not pt.reserve(guest_id):
		return false
	destination_commanded.emit(guest_id, "")
	current_point = pt
	last_point_id = pt.point_id
	_stuck_timer = 0.0
	_last_progress_pos = _animal.position
	fsm.transition_to(move_state, 30.0)
	_set_nav_target(pt.get_slot_world_position(guest_id))
	return true


func get_state() -> AnimalStateMachine3D.State:
	return fsm.current_state


func get_state_name() -> String:
	return AnimalStateMachine3D.get_state_name(fsm.current_state)


func sync_service_duration(min_duration_sec: float) -> void:
	## Ensures the AI timer never aborts an active station service prematurely.
	if fsm.current_state == AnimalStateMachine3D.State.INTERACTING or fsm.current_state == AnimalStateMachine3D.State.RELAXING:
		fsm.state_duration_sec = maxf(fsm.state_duration_sec, min_duration_sec)


func complete_current_service() -> void:
	## Called by MasterResortDirector3D once a station emits finished so the guest exits cleanly without getting stuck.
	if not active:
		return
	if fsm.current_state == AnimalStateMachine3D.State.INTERACTING or fsm.current_state == AnimalStateMachine3D.State.RELAXING:
		completed_activities += 1
		_release_current_point()
		_enter_state(AnimalStateMachine3D.State.IDLE)


func _exit_tree() -> void:
	_cancel_bridge_wait()
	_release_bridge_lease()
	_release_current_point()


func _process(delta: float) -> void:
	if _animal == null or not is_instance_valid(_animal):
		return
	if not active and not _precision_step_active and not _vertical_step_active:
		return

	var dt: float = minf(delta, 0.05)

	# Precision short-range step or vertical bath transition takes sole ownership while running
	if _precision_step_active:
		_tick_precision_step(dt)
		if active and (fsm.current_state == AnimalStateMachine3D.State.INTERACTING or fsm.current_state == AnimalStateMachine3D.State.RELAXING):
			fsm.tick(dt)
		return
	if _vertical_step_active:
		_tick_vertical_step(dt)
		if active and (fsm.current_state == AnimalStateMachine3D.State.INTERACTING or fsm.current_state == AnimalStateMachine3D.State.RELAXING):
			fsm.tick(dt)
		return

	if not active:
		return

	stay_elapsed_sec += dt
	if _facing_cooldown > 0.0:
		_facing_cooldown = maxf(0.0, _facing_cooldown - dt)

	_ai_tick_accum += dt
	if _ai_tick_accum >= ai_tick_interval:
		var tick_dt: float = _ai_tick_accum
		_ai_tick_accum = 0.0
		_run_staggered_tick(tick_dt)

	if fsm.is_moving_state():
		_step_movement(dt)
	else:
		_velocity = _velocity.lerp(Vector3.ZERO, 1.0 - exp(-12.0 * dt))
		actual_speed_mps = 0.0
		_is_walking_anim = false
		if _animal.current_state == "walk" and not owns_wait_pose:
			_animal.plant_feet_idle("idle")
		_last_frame_xz = Vector2(_animal.position.x, _animal.position.z)


func _tick_precision_step(dt: float) -> void:
	var tok: int = _precision_token
	var curr: Vector3 = _animal.global_position
	var to_t := Vector3(_precision_target.x - curr.x, 0.0, _precision_target.z - curr.z)
	var dist: float = to_t.length()
	if dist <= 0.0005:
		_precision_step_active = false
		_is_walking_anim = false
		actual_speed_mps = 0.0
		_animal.plant_feet_idle("idle")
		var cb: Callable = _precision_on_arrived
		_precision_on_arrived = Callable()
		if not active:
			set_process(false)
		if cb.is_valid() and tok == _precision_token:
			cb.call()
		return
	# Enter walk pose BEFORE applying horizontal displacement, then step immediately so 0 walk-in-place frames occur!
	if not _precision_pose_ready:
		_precision_pose_ready = true
		_face_toward_world(_precision_target)
		_animal.begin_walk_step("walk", GUEST_STRIDE_M)
	var approach_f: float = clampf(dist / 0.30, 0.45, 1.0)
	var step_d: float = minf(_precision_speed_mps * approach_f * dt, dist)
	var dir: Vector3 = to_t / dist
	var next_g := Vector3(curr.x + dir.x * step_d, curr.y, curr.z + dir.z * step_d)
	# Precision steps retain their service offset (rim, seat or bed).
	if ground_height.is_valid():
		next_g.y += float(ground_height.call(next_g)) - float(ground_height.call(curr))
	_animal.global_position = next_g
	_face_toward_world(_precision_target)
	_animal.advance_walk_stride(step_d, GUEST_STRIDE_M, "walk")
	actual_speed_mps = step_d / maxf(dt, 0.001)
	_last_frame_xz = Vector2(_animal.position.x, _animal.position.z)
	var rem: float = Vector2(_precision_target.x - next_g.x, _precision_target.z - next_g.z).length()
	if rem <= 0.0005:
		_precision_step_active = false
		_is_walking_anim = false
		actual_speed_mps = 0.0
		_animal.plant_feet_idle("idle")
		var cb2: Callable = _precision_on_arrived
		_precision_on_arrived = Callable()
		if not active:
			set_process(false)
		if cb2.is_valid() and tok == _precision_token:
			cb2.call()


func _tick_vertical_step(dt: float) -> void:
	var tok: int = _precision_token
	var cur_y: float = _animal.global_position.y
	var next_y: float = move_toward(cur_y, _vertical_target_y, _vertical_speed_mps * dt)
	_animal.global_position.y = next_y
	if absf(next_y - _vertical_target_y) <= 0.0005:
		_vertical_step_active = false
		var cb: Callable = _vertical_on_done
		_vertical_on_done = Callable()
		if not active:
			set_process(false)
		if cb.is_valid() and tok == _precision_token:
			cb.call()


func _run_staggered_tick(tick_dt: float) -> void:
	_update_separation_vector()

	# Check guest stay lifecycle limit ONLY when IDLE so active services are never aborted mid-way
	if fsm.current_state == AnimalStateMachine3D.State.IDLE:
		if stay_elapsed_sec >= max_stay_sec or completed_activities >= 5:
			_enter_state(AnimalStateMachine3D.State.LEAVING)
			return

	var expired: bool = fsm.tick(tick_dt)

	match fsm.current_state:
		AnimalStateMachine3D.State.IDLE:
			_step_natural_look_around(tick_dt)
			if expired:
				_choose_next_activity()
		AnimalStateMachine3D.State.WAITING:
			if not owns_wait_pose:
				_step_natural_look_around(tick_dt)
			if expired:
				if current_point != null and current_point.point_type == InterestPoint3D.PointType.SERVICE_POINT:
					_enter_state(AnimalStateMachine3D.State.INTERACTING)
				elif current_point != null and current_point.point_type == InterestPoint3D.PointType.REST_POINT:
					_enter_state(AnimalStateMachine3D.State.RELAXING)
				else:
					_enter_state(AnimalStateMachine3D.State.IDLE, 0.4)
		AnimalStateMachine3D.State.INTERACTING, AnimalStateMachine3D.State.RELAXING:
			if expired:
				var finished_pid: String = current_point.point_id if current_point != null else custom_destination_tag
				custom_destination_tag = ""
				completed_activities += 1
				_release_current_point()
				if not finished_pid.is_empty():
					service_interaction_completed.emit(guest_id, finished_pid)
				# Only enter IDLE if listener didn't immediately start the next leg of the journey
				if fsm.current_state == AnimalStateMachine3D.State.INTERACTING or fsm.current_state == AnimalStateMachine3D.State.RELAXING:
					_enter_state(AnimalStateMachine3D.State.IDLE, _rng.randf_range(0.8, 1.5))
		AnimalStateMachine3D.State.ARRIVING, AnimalStateMachine3D.State.WANDERING, AnimalStateMachine3D.State.MOVING_TO_TARGET, AnimalStateMachine3D.State.LEAVING:
			_check_navigation_health(tick_dt)


func _enter_state(new_state: AnimalStateMachine3D.State, custom_duration: float = -1.0) -> void:
	_stuck_timer = 0.0
	_last_progress_pos = _animal.position if _animal != null else Vector3.ZERO

	match new_state:
		AnimalStateMachine3D.State.ARRIVING:
			_release_current_point()
			var pt: InterestPoint3D = _pick_and_reserve([
				InterestPoint3D.PointType.WANDER_POINT,
				InterestPoint3D.PointType.QUEUE_POINT,
			])
			if pt == null:
				_enter_state(AnimalStateMachine3D.State.IDLE)
				return
			fsm.transition_to(AnimalStateMachine3D.State.ARRIVING, 24.0)
			_set_nav_target(pt.get_slot_world_position(guest_id))
			_play_animal_anim("walk")
			_is_walking_anim = true

		AnimalStateMachine3D.State.IDLE:
			_release_bridge_lease()
			_velocity = Vector3.ZERO
			var dur: float = custom_duration if custom_duration > 0.0 else _rng.randf_range(1.8, 4.2)
			_look_around_timer = _rng.randf_range(1.2, 2.4)
			fsm.transition_to(AnimalStateMachine3D.State.IDLE, dur)
			_play_animal_anim("idle")

		AnimalStateMachine3D.State.WANDERING:
			_release_current_point()
			var pt: InterestPoint3D = _pick_and_reserve([
				InterestPoint3D.PointType.WANDER_POINT,
				InterestPoint3D.PointType.SCENIC_POINT,
			])
			if pt == null:
				_enter_state(AnimalStateMachine3D.State.IDLE)
				return
			fsm.transition_to(AnimalStateMachine3D.State.WANDERING, 26.0)
			_set_nav_target(pt.get_slot_world_position(guest_id))

		AnimalStateMachine3D.State.MOVING_TO_TARGET:
			_release_current_point()
			var pt: InterestPoint3D = _pick_and_reserve([
				InterestPoint3D.PointType.SERVICE_POINT,
				InterestPoint3D.PointType.REST_POINT,
				InterestPoint3D.PointType.QUEUE_POINT,
			])
			if pt == null:
				_enter_state(AnimalStateMachine3D.State.WANDERING)
				return
			fsm.transition_to(AnimalStateMachine3D.State.MOVING_TO_TARGET, 28.0)
			_set_nav_target(pt.get_slot_world_position(guest_id))

		AnimalStateMachine3D.State.WAITING:
			_velocity = Vector3.ZERO
			var dur: float = custom_duration if custom_duration > 0.0 else _rng.randf_range(1.5, 3.2)
			_look_around_timer = _rng.randf_range(1.0, 2.0)
			fsm.transition_to(AnimalStateMachine3D.State.WAITING, dur)
			_play_animal_anim("idle")

		AnimalStateMachine3D.State.INTERACTING:
			_release_bridge_lease()
			_velocity = Vector3.ZERO
			var dur: float = custom_duration
			if dur <= 0.0:
				dur = current_point.pick_interaction_duration(_rng) if current_point != null else _rng.randf_range(3.5, 6.5)
			if current_point != null:
				current_point.occupy(guest_id)
				_apply_point_facing(current_point)
			# Play default point animation BEFORE transition_to so station listeners (e.g. Onsen step-in / Dining wait)
			# can safely override with station-specific animations without getting overwritten!
			var anim_name: String = _resolve_interaction_animation(current_point, false)
			_play_animal_anim(anim_name)
			fsm.transition_to(AnimalStateMachine3D.State.INTERACTING, dur)

		AnimalStateMachine3D.State.RELAXING:
			_release_bridge_lease()
			_velocity = Vector3.ZERO
			var dur: float = custom_duration
			if dur <= 0.0:
				dur = current_point.pick_interaction_duration(_rng) if current_point != null else _rng.randf_range(4.5, 8.5)
			if current_point != null:
				current_point.occupy(guest_id)
				_apply_point_facing(current_point)
			var anim_name: String = _resolve_interaction_animation(current_point, true)
			_play_animal_anim(anim_name)
			fsm.transition_to(AnimalStateMachine3D.State.RELAXING, dur)

		AnimalStateMachine3D.State.LEAVING:
			_release_current_point()
			var exit_pt: InterestPoint3D = _pick_and_reserve([InterestPoint3D.PointType.EXIT])
			fsm.transition_to(AnimalStateMachine3D.State.LEAVING, 42.0)
			if exit_pt != null:
				# Aim directly at the open Exit Plaza centerline with tiny lateral spread so simultaneous
				# exiting guests never detour around each other or wander into foreground scenery!
				var lateral := Vector3(_rng.randf_range(-0.35, 0.35), 0.0, _rng.randf_range(-0.35, 0.35))
				_set_nav_target(exit_pt.global_position + lateral)
			else:
				_set_nav_target(Vector3(15.56, 0.0, 9.90))


func _choose_next_activity() -> void:
	# If MasterResortDirector3D attached a purposeful Guest Journey planner, follow it first!
	if journey_planner.is_valid():
		if bool(journey_planner.call(guest_id, self)):
			return
	# Fallback natural weighted decision (preserves Phase 3.2 standalone scenes like living_onsen_world.tscn)
	var roll: float = _rng.randf()
	if roll < 0.42:
		_enter_state(AnimalStateMachine3D.State.WANDERING)
	elif roll < 0.85:
		_enter_state(AnimalStateMachine3D.State.MOVING_TO_TARGET)
	else:
		_enter_state(AnimalStateMachine3D.State.IDLE, _rng.randf_range(1.6, 3.0))


func _on_arrived_at_target() -> void:
	_velocity = Vector3.ZERO
	actual_speed_mps = 0.0
	_is_walking_anim = false
	if _animal != null:
		_animal.plant_feet_idle("idle")
	else:
		_play_animal_anim("idle")
	if not custom_destination_tag.is_empty():
		var arrived_tag: String = custom_destination_tag
		custom_destination_tag = ""
		world_destination_arrived.emit(guest_id, arrived_tag)
		return
	match fsm.current_state:
		AnimalStateMachine3D.State.ARRIVING:
			if current_point != null and current_point.point_type == InterestPoint3D.PointType.SERVICE_POINT:
				_enter_state(AnimalStateMachine3D.State.INTERACTING)
			elif current_point != null and current_point.point_type == InterestPoint3D.PointType.QUEUE_POINT:
				current_point.occupy(guest_id)
				_enter_state(AnimalStateMachine3D.State.WAITING, _rng.randf_range(1.2, 2.2))
			else:
				_release_current_point()
				_enter_state(AnimalStateMachine3D.State.IDLE, _rng.randf_range(0.6, 1.2))
		AnimalStateMachine3D.State.WANDERING:
			if current_point != null and current_point.point_type == InterestPoint3D.PointType.SCENIC_POINT:
				_enter_state(AnimalStateMachine3D.State.INTERACTING)
			else:
				_release_current_point()
				_enter_state(AnimalStateMachine3D.State.IDLE)
		AnimalStateMachine3D.State.MOVING_TO_TARGET:
			if current_point == null:
				_enter_state(AnimalStateMachine3D.State.IDLE)
				return
			match current_point.point_type:
				InterestPoint3D.PointType.REST_POINT:
					_enter_state(AnimalStateMachine3D.State.RELAXING)
				InterestPoint3D.PointType.SERVICE_POINT:
					_enter_state(AnimalStateMachine3D.State.INTERACTING)
				InterestPoint3D.PointType.QUEUE_POINT:
					current_point.occupy(guest_id)
					_enter_state(AnimalStateMachine3D.State.WAITING)
				_:
					_release_current_point()
					_enter_state(AnimalStateMachine3D.State.IDLE)
		AnimalStateMachine3D.State.LEAVING:
			_release_bridge_lease()
			_release_current_point()
			active = false
			set_process(false)
			guest_departed.emit(guest_id)


func _step_movement(dt: float) -> void:
	if _path_wait_frames > 0:
		_path_wait_frames -= 1
		_sync_locomotion_animation(0.0, false)
		return

	var dist_xz: float = Vector2(_animal.position.x - _target_pos.x, _animal.position.z - _target_pos.z).length()
	var effective_arrival: float = 1.05 if fsm.current_state == AnimalStateMachine3D.State.LEAVING else arrival_distance
	var nav_map: RID = _get_nav_map()
	var map_ready := _is_nav_map_ready(nav_map)
	var nav_finished: bool = (
		_nav_agent != null
		and map_ready
		and dist_xz <= effective_arrival * 2.2
		and _nav_agent.is_navigation_finished()
	)
	if dist_xz <= effective_arrival or nav_finished:
		_on_arrived_at_target()
		return

	var next_pos: Vector3 = _target_pos
	if _corner_nudge_cooldown > 0.0:
		_corner_nudge_cooldown = maxf(0.0, _corner_nudge_cooldown - dt)
	if _nav_agent != null and map_ready:
		var want_path_dist: float = 0.56 if (_active_bridge == null and not _yielding_for_bridge) else 1.15
		if not is_equal_approx(_current_path_desired_dist, want_path_dist):
			_current_path_desired_dist = want_path_dist
			_nav_agent.path_desired_distance = want_path_dist
		next_pos = _nav_agent.get_next_path_position()
		# The two river crossings can make even a nearby destination a long walk.
		# Size only the movement watchdog once per command, never the service clock.
		if _measure_route and fsm.state_duration_sec > 0.0:
			_measure_route = false
			var route := _nav_agent.get_current_navigation_path()
			var length := 0.0
			for i in range(1, route.size()):
				length += route[i - 1].distance_to(route[i])
			_route_length = length
			var travel_limit := length / _move_speed * 1.25 + 4.0
			if not allow_long_routes:
				# Unplanned A2 strolls can still span both banks. Keep the
				# 26 s minimum, and never extend the fallback past two minutes.
				travel_limit = minf(travel_limit, 120.0)
			fsm.state_duration_sec = maxf(fsm.state_duration_sec, travel_limit)

	# Gentle riverbank corner recovery: if slow-progressing off-bridge, briefly steer through previous waypoint i-1.
	if _active_bridge != null or _yielding_for_bridge:
		_cancel_corner_nudge()
	elif _corner_nudge_active:
		_corner_nudge_timer += dt
		var d_nudge: float = Vector2(_corner_nudge_target.x - _animal.position.x, _corner_nudge_target.z - _animal.position.z).length()
		if d_nudge <= 0.055 or _corner_nudge_timer >= 1.2:
			_cancel_corner_nudge()
			_corner_nudge_cooldown = 1.8
		else:
			next_pos = _corner_nudge_target
	elif _slow_progress_sec >= 0.5 and _corner_nudge_cooldown <= 0.0 and _nav_agent != null and _is_nav_map_ready(nav_map):
		var pts: PackedVector3Array = _nav_agent.get_current_navigation_path()
		var p_idx: int = _nav_agent.get_current_navigation_path_index()
		if p_idx > 1 and p_idx < pts.size():
			var prev_wp: Vector3 = pts[p_idx - 1]
			var d_prev: float = Vector2(prev_wp.x - _animal.position.x, prev_wp.z - _animal.position.z).length()
			if d_prev > 0.055 and d_prev < 0.85:
				var cl_wp: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, prev_wp)
				if Vector2(cl_wp.x - prev_wp.x, cl_wp.z - prev_wp.z).length() <= 0.25:
					_corner_nudge_active = true
					_corner_nudge_target = cl_wp
					_corner_nudge_timer = 0.0
					next_pos = cl_wp
	var on_bridge_span: bool = false
	if _active_bridge != null and is_instance_valid(_active_bridge):
		var cur_bl: Vector3 = _active_bridge.to_local(_animal.position)
		var tgt_bl: Vector3 = _active_bridge.to_local(_target_pos)
		var half_s: float = _active_bridge.span_length * 0.5
		if absf(cur_bl.x) <= half_s + 0.35 and absf(cur_bl.z) <= _active_bridge.deck_width * 0.65:
			on_bridge_span = true
			var cross_dir: float = 1.0 if tgt_bl.x >= cur_bl.x else -1.0
			if _active_bridge.get_active_direction() != 0 and _active_bridge.is_guest_crossing(guest_id):
				cross_dir = float(_active_bridge.get_active_direction())
			# Follow clean centerline through bridge span to far bank — immune to 45-deg Recast voxel corners!
			next_pos = _active_bridge.to_global(Vector3(cross_dir * (half_s + 1.1), 0.0, 0.0))

	var to_next: Vector3 = next_pos - _animal.position
	to_next.y = 0.0
	if to_next.length_squared() < 0.0008:
		to_next = Vector3(_target_pos.x - _animal.position.x, 0.0, _target_pos.z - _animal.position.z)

	# Smooth slowdown near arrival prevents overshooting or vibrating
	var slow_factor: float = clampf(dist_xz / maxf(arrival_distance * 2.2, 0.6), 0.35, 1.0)
	var sep_applied: Vector3 = Vector3.ZERO if _active_bridge != null else (_separation_vec * 0.25 if _corner_nudge_active else _separation_vec)
	var desired_vel: Vector3 = to_next.normalized() * (_move_speed * slow_factor) + sep_applied
	if desired_vel.length() > _move_speed * 1.15:
		desired_vel = desired_vel.normalized() * (_move_speed * 1.15)

	# Single-lane oncoming-guest bridge traffic control: yield cleanly in IDLE animation when opposite traffic crosses!
	var bridges := _get_world_bridges()
	if not _check_bridge_traffic_permission(_animal.position, desired_vel, dt, bridges):
		_velocity = _velocity.lerp(Vector3.ZERO, 1.0 - exp(-14.0 * dt))
		var curr_xz_y := Vector2(_animal.position.x, _animal.position.z)
		var moved_y: float = curr_xz_y.distance_to(_last_frame_xz)
		_last_frame_xz = curr_xz_y
		if moved_y <= 0.0005:
			_sync_locomotion_animation(0.0, false)
		return

	# Enter walk pose BEFORE applying horizontal displacement, then immediately take the first physical step (zero walk-in-place frames!).
	if not _animal.is_walk_stride_active():
		_animal.begin_walk_step("walk", GUEST_STRIDE_M)
		_is_walking_anim = true
		if _velocity.length_squared() < 0.04:
			_velocity = desired_vel * 0.65
		_face_toward_world(next_pos)

	_velocity = _velocity.lerp(desired_vel, 1.0 - exp(-7.5 * dt))
	var next_world: Vector3 = _animal.position + _velocity * dt
	next_world.y = _animal.position.y

	# Clamp XZ softly onto valid NavigationMesh (skip while actively traversing bridge deck safe corridor!)
	# A nearest-point query from below the baked ramp pulls feet downhill.
	if ground_height.is_valid():
		next_world.y = ground_height.call(next_world)
	if not on_bridge_span and map_ready:
		var clamped: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, next_world)
		if ground_height.is_valid() and clamped.distance_squared_to(next_world) > 0.000001:
			# Recast spans can extend a little past the first riser. Project
			# vertically while over a polygon; only clamp XZ at its boundary.
			var hit := NavigationServer3D.map_get_closest_point_to_segment(nav_map,
				next_world + Vector3.UP, next_world - Vector3.UP, true)
			if not hit.is_zero_approx() and hit.distance_squared_to(next_world) < 1.0:
				clamped = hit
		if Vector2(clamped.x - next_world.x, clamped.z - next_world.z).length() <= 1.25:
			next_world.x = clamped.x
			next_world.z = clamped.z

	# Keep crossing feet strictly inside the bridge's safe corridor between Rear & Front railings!
	if _active_bridge != null and is_instance_valid(_active_bridge):
		next_world = _active_bridge.clamp_to_safe_corridor(next_world)
		_active_bridge.report_crosser_progress(guest_id, next_world)
		var bl: Vector3 = _active_bridge.to_local(next_world)
		if _bridge_entry_x_sign == 0 and absf(bl.x) > 0.4:
			_bridge_entry_x_sign = -1 if bl.x < 0.0 else 1
		elif _bridge_entry_x_sign != 0 and bl.x * float(_bridge_entry_x_sign) < -(_active_bridge.span_length * 0.5 + 0.15):
			bridge_crossings_completed += 1
			_bridge_entry_x_sign = 0

	# Sample exact ground / arched bridge deck elevation ONCE (zero double-elevation!)
	var target_y: float = _sample_walkable_elevation(next_world, bridges)
	if ground_height.is_valid() or (_active_bridge != null and _active_bridge.concept_art):
		next_world.y = target_y
	else:
		next_world.y = lerpf(_animal.position.y, target_y, 1.0 - exp(-14.0 * dt))

	var prev_xz := Vector2(_animal.position.x, _animal.position.z)
	var moved_xz: float = Vector2(next_world.x, next_world.z).distance_to(prev_xz)
	if moved_xz > 0.0001:
		_animal.position = next_world
		var inst_speed: float = moved_xz / maxf(dt, 0.001)
		_last_frame_xz = Vector2(next_world.x, next_world.z)
		_animal.advance_walk_stride(moved_xz, GUEST_STRIDE_M, "walk")
		actual_speed_mps = lerpf(actual_speed_mps, inst_speed, 0.35)
		_is_walking_anim = true
		_update_facing_from_velocity()
		if moved_xz > 0.0005 and (fsm == null or fsm.current_state != AnimalStateMachine3D.State.LEAVING):
			_maybe_emit_walk_footstep(next_world)
	else:
		# Zero horizontal displacement -> plant feet cleanly (never walk in place!)
		_last_frame_xz = prev_xz
		_last_walk_step_frame = -1
		_sync_locomotion_animation(0.0, false)


func _maybe_emit_walk_footstep(world_pos: Vector3) -> void:
	if _animal == null or _animal.sprite_3d == null or not _is_walking_anim:
		return
	if _animal.current_state != "walk":
		_last_walk_step_frame = -1
		return
	var cur_frame: int = _animal.sprite_3d.frame
	if cur_frame == _last_walk_step_frame:
		return
	_last_walk_step_frame = cur_frame
	# Ground-contact frames on 4-frame Concept A2 walk strips are F0 and F2.
	if cur_frame != 0 and cur_frame != 2:
		return
	var surface: String = _detect_footstep_surface(world_pos)
	if surface.is_empty():
		return
	var am: Node = get_tree().get_root().get_node_or_null("AudioManager") if get_tree() != null else null
	if am != null and am.has_method("play_footstep_sfx"):
		am.call("play_footstep_sfx", guest_id if not guest_id.is_empty() else str(get_instance_id()), surface, _animal.global_position)


func _detect_footstep_surface(world_pos: Vector3) -> String:
	if _active_bridge != null and is_instance_valid(_active_bridge):
		return "wood"
	var p: Node = _animal.get_parent() if _animal != null else null
	while p != null:
		if p.has_method("get_footstep_surface_at"):
			return str(p.call("get_footstep_surface_at", world_pos))
		p = p.get_parent()
	return ""


func _sync_locomotion_animation(inst_speed: float, allow_walk: bool) -> void:
	## True stride-driven locomotion animation:
	## Waiting, blocked, or stationary animals NEVER walk in place and NEVER slide while idle!
	actual_speed_mps = lerpf(actual_speed_mps, inst_speed, 0.35)
	if not allow_walk or inst_speed < 0.01:
		_is_walking_anim = false
		_last_walk_step_frame = -1
		if _animal != null and (_animal.current_state == "walk" or _animal.is_walk_stride_active()):
			_animal.plant_feet_idle("idle")
		return
	if not _is_walking_anim and actual_speed_mps >= WALK_ENTER_SPEED_MPS and inst_speed >= WALK_EXIT_SPEED_MPS:
		_is_walking_anim = true
		_animal.begin_walk_step("walk", GUEST_STRIDE_M)
	elif _is_walking_anim and (actual_speed_mps < WALK_EXIT_SPEED_MPS or inst_speed < 0.04):
		_is_walking_anim = false
		_animal.plant_feet_idle("idle")


func _check_bridge_traffic_permission(curr_pos: Vector3, desired_vel: Vector3, dt: float, bridges: Array) -> bool:
	if bridges.is_empty():
		return true
	var found_bridge: MasterBridge3D = null
	var approaching_bridge: MasterBridge3D = null
	var approach_dir: int = 0
	for node: Variant in bridges:
		if not is_instance_valid(node):
			continue
		var br: MasterBridge3D = node as MasterBridge3D
		if br == null:
			continue
		var loc: Vector3 = br.to_local(curr_pos)
		var half_span: float = br.span_length * 0.5
		var leaving := _active_bridge == br and loc.x * desired_vel.dot(br.global_basis.x) > 0.0
		var extension := 1.6 if br.concept_art and leaving else 0.15
		if absf(loc.x) <= half_span + extension and absf(loc.z) <= br.deck_width * 0.65:
			found_bridge = br
			break
		# A FIFO shoulder can be farther back than the initial approach gate.
		# Keep the existing ticket (and renew it while stepping back into lane).
		# A new navigation command cancels the wait in _set_nav_target.
		if br.concept_art and (_waiting_bridge == br or _active_bridge == br):
			var direction := _waiting_bridge_dir if _waiting_bridge == br else br.get_active_direction()
			if direction * loc.x < 0.0 and direction * br.to_local(_target_pos).x > 0.0:
				if br.contains_wait_position(loc):
					approaching_bridge = br
					approach_dir = direction
					break
		# Approaching bridge-head zone (between half_span+0.15 and half_span+1.15) genuinely heading ONTO the deck
		if absf(loc.x) <= half_span + 1.15 and absf(loc.z) <= 1.25:
			var axis_x_br: Vector3 = br.global_transform.basis.x.normalized()
			var axis_z_br: Vector3 = br.global_transform.basis.z.normalized()
			var local_vel_x: float = desired_vel.dot(axis_x_br)
			var local_vel_z: float = desired_vel.dot(axis_z_br)
			var toward_deck_x: bool = (loc.x < 0.0 and local_vel_x > 0.15) or (loc.x > 0.0 and local_vel_x < -0.15)
			var target_loc: Vector3 = br.to_local(_target_pos)
			var target_crosses_or_on_bridge: bool = (loc.x * target_loc.x < 0.0) or (absf(target_loc.x) <= half_span + 0.25 and absf(target_loc.z) <= br.deck_width * 0.75)
			var moving_onto_deck: bool = toward_deck_x and target_crosses_or_on_bridge and absf(local_vel_x) >= absf(local_vel_z) * 0.45
			if moving_onto_deck:
				approaching_bridge = br
				approach_dir = 1 if loc.x < 0.0 else -1
				break

	if found_bridge != null:
		var loc_on: Vector3 = found_bridge.to_local(curr_pos)
		var half_span_on: float = found_bridge.span_length * 0.5
		var axis_x: Vector3 = found_bridge.global_transform.basis.x.normalized()
		var vel_proj: float = desired_vel.dot(axis_x)
		if absf(vel_proj) < 0.08:
			vel_proj = (_target_pos - curr_pos).dot(axis_x)
		var dir_on: int = 1 if vel_proj >= 0.0 else -1
		var already_on_deck: bool = absf(loc_on.x) < half_span_on - 0.10
		if _active_bridge != found_bridge:
			_release_bridge_lease()
			_active_bridge = found_bridge
		if not found_bridge.request_crossing(guest_id, dir_on, false):
			# Never freeze an animal that is already partway across the bridge deck — let it clear the span!
			if already_on_deck or found_bridge.is_guest_crossing(guest_id):
				_cancel_bridge_wait()
				return true
			if _waiting_bridge != null and _waiting_bridge != found_bridge:
				_waiting_bridge.cancel_wait(guest_id)
			_waiting_bridge = found_bridge
			_waiting_bridge_dir = dir_on
			_yielding_for_bridge = true
			_bridge_yield_elapsed += dt
			return false
		_cancel_bridge_wait()
		return true

	if approaching_bridge != null:
		var same_dir_crowded: bool = _is_bridge_entry_crowded(approaching_bridge, curr_pos, approach_dir)
		if approaching_bridge.request_crossing(guest_id, approach_dir, same_dir_crowded):
			if _active_bridge != approaching_bridge:
				_release_bridge_lease()
				_active_bridge = approaching_bridge
			if _yielding_for_bridge:
				_play_animal_anim("walk")
			_cancel_bridge_wait()
			return true
		else:
			if _waiting_bridge != null and _waiting_bridge != approaching_bridge:
				_waiting_bridge.cancel_wait(guest_id)
			_waiting_bridge = approaching_bridge
			_waiting_bridge_dir = approach_dir
			_yielding_for_bridge = true
			_bridge_yield_elapsed += dt
			if approaching_bridge.concept_art:
				var shoulder := approaching_bridge.get_wait_world_position(approach_dir, guest_id)
				var d_sh: float = Vector2(shoulder.x - curr_pos.x, shoulder.z - curr_pos.z).length()
				if d_sh > 0.005:
					if not _animal.is_walk_stride_active():
						_animal.begin_walk_step("walk", GUEST_STRIDE_M)
						_face_toward_world(shoulder)
					else:
						var next_sh: Vector3 = curr_pos.move_toward(shoulder, minf(_move_speed * 0.72 * dt, d_sh))
						var moved_sh: float = Vector2(next_sh.x - curr_pos.x, next_sh.z - curr_pos.z).length()
						next_sh.y = _sample_walkable_elevation(next_sh, bridges)
						_animal.position = next_sh
						_animal.advance_walk_stride(moved_sh, GUEST_STRIDE_M, "walk")
						_face_toward_world(shoulder)
						_is_walking_anim = true
						actual_speed_mps = moved_sh / maxf(dt, 0.001)
					return false
				else:
					_animal.plant_feet_idle("idle")
					_is_walking_anim = false
					actual_speed_mps = 0.0
			return false

	_cancel_bridge_wait()
	_release_bridge_lease()
	return true


func _is_bridge_entry_crowded(br: MasterBridge3D, curr_pos: Vector3, approach_dir: int) -> bool:
	## Keeps same-direction animals spaced single-file across the narrow bridge without letting
	## two waiting guests on the bank mutually block each other!
	if not _peers_provider.is_valid() or _animal == null:
		return false
	var my_loc: Vector3 = br.to_local(curr_pos)
	var half_span: float = br.span_length * 0.5
	for peer_var: Variant in _peers_provider.call():
		if not is_instance_valid(peer_var):
			continue
		var peer: HybridAnimal3D = peer_var as HybridAnimal3D
		if peer == null or peer == _animal:
			continue
		var p_loc: Vector3 = br.to_local(peer.global_position)
		# Only yield to a peer that is ACTUALLY ON THE BRIDGE DECK strictly ahead of us
		if absf(p_loc.x) < half_span - 0.15 and absf(p_loc.z) <= br.deck_width * 0.55:
			var ahead_dist: float = (p_loc.x - my_loc.x) * float(approach_dir)
			if ahead_dist > 0.20 and ahead_dist < 1.35:
				return true
	return false


func _release_bridge_lease() -> void:
	if _active_bridge != null and is_instance_valid(_active_bridge):
		_active_bridge.release_crossing(guest_id)
	_active_bridge = null
	_bridge_entry_x_sign = 0
	_bridge_timeout_grace_sec = 0.0


func _sample_walkable_elevation(world_pos: Vector3, bridges: Array = _get_world_bridges()) -> float:
	for node: Variant in bridges:
		if not is_instance_valid(node):
			continue
		if node is MasterBridge3D:
			var elev := (node as MasterBridge3D).get_deck_elevation_at(world_pos)
			if elev >= 0.0:
				return elev
	return ground_height.call(world_pos) if ground_height.is_valid() else 0.0


func _check_navigation_health(tick_dt: float) -> void:
	var moved: float = Vector2(_animal.position.x - _last_progress_pos.x, _animal.position.z - _last_progress_pos.z).length()

	# Valid bridge wait: if waiting at a bridge whose active crossers are genuinely advancing (+0.2m),
	# credit bounded valid wait time (<= 18s) without triggering false no_progress or state_timeout.
	var valid_wait_progressing: bool = (
		_yielding_for_bridge
		and _waiting_bridge != null
		and is_instance_valid(_waiting_bridge)
		and _waiting_bridge.has_recent_crossing_progress(2.0)
		and _valid_bridge_wait_sec < 18.0
	)
	if valid_wait_progressing:
		_valid_bridge_wait_sec += tick_dt
		_route_wait += tick_dt
		_stuck_timer = 0.0
		_slow_progress_sec = 0.0
		if fsm.state_duration_sec > 0.0:
			fsm.state_duration_sec += tick_dt

	# 1. Timeout safety if state takes too long (never cut a guest mid-bridge while actively moving!)
	if fsm.state_duration_sec > 0.0 and fsm.state_elapsed_sec >= fsm.state_duration_sec:
		var crossing_and_moving: bool = (
			_active_bridge != null
			and is_instance_valid(_active_bridge)
			and _active_bridge.is_guest_crossing(guest_id)
			and moved >= 0.12
			and _bridge_timeout_grace_sec < 8.0
		)
		if crossing_and_moving:
			_bridge_timeout_grace_sec += tick_dt
			fsm.state_duration_sec += tick_dt
		else:
			_recover_from_stuck("state_timeout")
			return

	# 2. Unreachable target check (only after get_next_path_position() has queried the synced nav map)
	if _path_wait_frames == 0 and fsm.state_elapsed_sec >= 0.5 and _nav_agent != null and _is_nav_map_ready(_get_nav_map()) and not _nav_agent.is_target_reachable():
		_recover_from_stuck("target_unreachable")
		return

	# 3. Net displacement stuck detector (distinguishes valid bridge wait from true stall)
	if moved >= 0.22:
		_last_progress_pos = _animal.position
		_stuck_timer = 0.0
		_slow_progress_sec = 0.0
	elif not valid_wait_progressing:
		_slow_progress_sec += tick_dt
		_stuck_timer += tick_dt
		if _stuck_timer >= stuck_timeout_sec:
			_recover_from_stuck("bridge_congestion" if _yielding_for_bridge else "no_progress")


func _recover_from_stuck(reason: String = "no_progress") -> void:
	if OS.is_debug_build() and _reported_recoveries < 3 and _nav_agent and _animal:
		_reported_recoveries += 1
		var route := _nav_agent.get_current_navigation_path()
		var remaining := 0.0
		var last := _animal.position
		for i in range(maxi(0, _nav_agent.get_current_navigation_path_index()), route.size()):
			remaining += last.distance_to(route[i])
			last = route[i]
		print("Recovery %s %s %s start=%s target=%s remaining=%.2f progress=%.2f moved=%.2f wait=%.2f elapsed=%.2f limit=%.2f" % [
			guest_id, get_state_name(), reason, _route_start, _target_pos, remaining,
			_route_length - remaining if _route_length > 0 else _route_start.distance_to(_animal.position),
			_animal.position.distance_to(_last_progress_pos),
			_route_wait, fsm.state_elapsed_sec, fsm.state_duration_sec])
	stuck_recoveries += 1
	_stuck_timer = 0.0
	_velocity = Vector3.ZERO
	actual_speed_mps = 0.0
	_is_walking_anim = false
	_play_animal_anim("idle")
	_cancel_corner_nudge()
	_cancel_bridge_wait()
	_release_bridge_lease()
	fsm.retry_count += 1

	var fail_pos: Vector3 = _animal.position if _animal != null else Vector3.ZERO
	var fail_target: Vector3 = _target_pos

	# Snap gently back to closest navigable point if slightly clipped (preserving bridge deck elevation)
	var nav_map: RID = _get_nav_map()
	if _is_nav_map_ready(nav_map) and _animal != null:
		var safe_pos: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, _animal.position)
		safe_pos.y = _sample_walkable_elevation(safe_pos)
		_animal.position = safe_pos
		_last_progress_pos = safe_pos
		_last_frame_xz = Vector2(safe_pos.x, safe_pos.z)

	if stuck_recoveries >= 3:
		push_warning("AnimalBehaviorController3D: Stuck recovery #%d guest=%s state=%s reason=%s pos=%s target=%s" % [
			stuck_recoveries, guest_id, get_state_name(), reason, str(fail_pos), str(fail_target)
		])

	custom_destination_tag = ""
	_release_current_point()
	stuck_recovered.emit(guest_id, reason, fail_pos, fail_target)

	# NEVER despawn an animal as a normal response to navigation failure!
	if fsm.current_state == AnimalStateMachine3D.State.LEAVING:
		var exit_pt: InterestPoint3D = _pick_and_reserve([InterestPoint3D.PointType.EXIT])
		if exit_pt != null:
			fsm.transition_to(AnimalStateMachine3D.State.LEAVING, 34.0)
			_set_nav_target(exit_pt.get_slot_world_position(guest_id))
			return
		_enter_state(AnimalStateMachine3D.State.IDLE, 1.5)
		return

	# Let journey planner pick a different available facility, or wander to a reachable point
	if journey_planner.is_valid():
		if bool(journey_planner.call(guest_id, self)):
			return
	if fsm.retry_count >= 2:
		_enter_state(AnimalStateMachine3D.State.IDLE, _rng.randf_range(1.2, 2.2))
	else:
		_enter_state(AnimalStateMachine3D.State.WANDERING)


func _update_separation_vector() -> void:
	_separation_vec = Vector3.ZERO
	if not _peers_provider.is_valid() or _animal == null or not fsm.is_moving_state():
		return
	var peers: Array = _peers_provider.call()
	var push := Vector3.ZERO
	var count: int = 0
	for peer_var: Variant in peers:
		if not is_instance_valid(peer_var):
			continue
		var peer: HybridAnimal3D = peer_var as HybridAnimal3D
		if peer == null or peer == _animal:
			continue
		var diff: Vector3 = _animal.position - peer.position
		diff.y = 0.0
		var dist: float = diff.length()
		if dist > 0.001 and dist < separation_radius:
			var weight: float = (separation_radius - dist) / separation_radius
			push += (diff / dist) * (weight * separation_strength)
			count += 1
	if count > 0:
		_separation_vec = push / float(count)


func _step_natural_look_around(tick_dt: float) -> void:
	if _animal == null or _animal.sprite_3d == null:
		return
	_look_around_timer -= tick_dt
	if _look_around_timer <= 0.0:
		_look_around_timer = _rng.randf_range(2.0, 4.2)
		if _rng.randf() < 0.45 and _facing_cooldown <= 0.0:
			_animal.sprite_3d.flip_h = not _animal.sprite_3d.flip_h
			_facing_cooldown = facing_flip_cooldown_sec


func _update_facing_from_velocity() -> void:
	if _animal == null or _animal.sprite_3d == null or _facing_cooldown > 0.0:
		return
	var cam: Camera3D = _animal.get_viewport().get_camera_3d() if _animal.get_viewport() != null else null
	if cam == null:
		return
	var screen_right_dot: float = _velocity.dot(cam.global_transform.basis.x)
	if absf(screen_right_dot) > 0.35:
		var want_flip: bool = screen_right_dot < 0.0
		if _animal.sprite_3d.flip_h != want_flip:
			_animal.sprite_3d.flip_h = want_flip
			_facing_cooldown = facing_flip_cooldown_sec


func _apply_point_facing(pt: InterestPoint3D) -> void:
	if _animal == null or _animal.sprite_3d == null or pt == null:
		return
	if pt.preferred_facing == -1:
		_animal.sprite_3d.flip_h = true
	elif pt.preferred_facing == 1:
		_animal.sprite_3d.flip_h = false


func _resolve_interaction_animation(pt: InterestPoint3D, is_relaxing: bool) -> String:
	if pt != null and not pt.preferred_animation.is_empty():
		if _has_anim(pt.preferred_animation):
			return pt.preferred_animation
	if is_relaxing:
		var opts: Array[String] = ["sit", "sleep", "idle"]
		var chosen: String = opts[_rng.randi_range(0, 1)]
		return chosen if _has_anim(chosen) else "idle"
	return "happy" if _has_anim("happy") else "idle"


func _has_anim(anim_name: String) -> bool:
	if _animal == null or _animal.sprite_3d == null or _animal.sprite_3d.sprite_frames == null:
		return false
	return _animal.sprite_3d.sprite_frames.has_animation(StringName(anim_name))


func _play_animal_anim(anim_name: String) -> void:
	if _animal == null:
		return
	if not _animal.set_state(anim_name):
		_animal.set_state("idle")


func _pick_and_reserve(allowed_types: Array) -> InterestPoint3D:
	if _registry == null or _animal == null:
		return null
	var nav_map: RID = _get_nav_map()
	var pt: InterestPoint3D = _registry.pick_point(allowed_types, guest_id, _animal.position, last_point_id, nav_map)
	if pt == null and not last_point_id.is_empty():
		pt = _registry.pick_point(allowed_types, guest_id, _animal.position, "", nav_map)
	if pt != null and pt.reserve(guest_id):
		current_point = pt
		last_point_id = pt.point_id
		return pt
	return null


func _release_current_point() -> void:
	if current_point != null and is_instance_valid(current_point):
		current_point.release(guest_id)
	current_point = null


func _set_nav_target(world_target: Vector3) -> void:
	_cancel_corner_nudge()
	_cancel_bridge_wait()
	var nav_map: RID = _get_nav_map()
	var safe_target: Vector3 = Vector3(world_target.x, 0.0, world_target.z)
	if _is_nav_map_ready(nav_map):
		# Preserve Recast surface Y so NavigationAgent3D.is_target_reachable() computes 0.0m vertical error!
		safe_target = NavigationServer3D.map_get_closest_point(nav_map, safe_target)
	_target_pos = safe_target
	if _nav_agent != null:
		_nav_agent.target_position = _target_pos
		_path_wait_frames = 1
		_measure_route = allow_long_routes or (
			_animal.concept_art and fsm.current_state == AnimalStateMachine3D.State.WANDERING
		)
		_route_start = _animal.position
		_route_wait = 0.0
		_route_length = 0.0


func _is_nav_map_ready(nav_map: RID) -> bool:
	return nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0


func _get_nav_map() -> RID:
	if _animal == null or not _animal.is_inside_tree():
		return RID()
	return _animal.get_world_3d().navigation_map


func _on_fsm_state_changed(_old: AnimalStateMachine3D.State, new_state: AnimalStateMachine3D.State) -> void:
	behavior_state_changed.emit(guest_id, AnimalStateMachine3D.get_state_name(new_state))
