class_name AnimalAIController
extends Node

## Autonomous state machine + NavigationAgent2D controller for Yumori guests.
## States: ARRIVING, IDLE, WANDERING, MOVING_TO_TARGET, WAITING, LEAVING.
## Designed for Android performance:
##   - Paths are computed ONLY on state transitions (never every frame)
##   - AI decision & neighbor separation ticks are staggered across entities
##   - Handles unreachable targets and stuck detection without vibrating or teleporting

signal ai_state_changed(instance_id: String, new_ai_state: String)
signal reached_exit(instance_id: String)

enum AIState {
	ARRIVING,
	IDLE,
	WANDERING,
	MOVING_TO_TARGET,
	WAITING,
	LEAVING,
}

@export_range(0.1, 1.0, 0.05) var ai_tick_interval: float = 0.25
@export_range(24.0, 120.0, 4.0) var separation_radius: float = 48.0
@export_range(10.0, 80.0, 2.0) var separation_strength: float = 34.0
@export_range(10.0, 48.0, 2.0) var arrival_distance: float = 22.0

var ai_enabled: bool = false
var current_ai_state: AIState = AIState.IDLE

var _entity: AnimalEntity = null
var _nav_agent: NavigationAgent2D = null
var _world_nav: WorldNavigation = null
var _animal_manager: Node = null

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _move_speed: float = 60.0
var _velocity: Vector2 = Vector2.ZERO
var _separation_vec: Vector2 = Vector2.ZERO
var _target_position: Vector2 = Vector2.ZERO

var _state_timer: float = 0.0
var _max_stay_sec: float = 65.0
var _ai_tick_accum: float = 0.0
var _stuck_timer: float = 0.0
var _last_progress_pos: Vector2 = Vector2.ZERO
var _unreachable_retries: int = 0
var _path_ready_frames: int = 0


func setup(
	entity: AnimalEntity,
	nav_agent: NavigationAgent2D,
	world_nav: WorldNavigation,
	animal_manager: Node,
	stagger_seed: int = 0
) -> void:
	_entity = entity
	_nav_agent = nav_agent
	_world_nav = world_nav
	_animal_manager = animal_manager

	_rng.randomize()
	var base_speed: float = entity.species_data.move_speed if entity.species_data != null else 60.0
	_move_speed = base_speed * _rng.randf_range(0.92, 1.08)
	_max_stay_sec = _rng.randf_range(45.0, 95.0)
	_ai_tick_accum = fmod(float(stagger_seed) * 0.037, ai_tick_interval)

	_velocity = Vector2.ZERO
	_separation_vec = Vector2.ZERO
	_stuck_timer = 0.0
	_unreachable_retries = 0
	_path_ready_frames = 0
	_last_progress_pos = entity.position

	if _nav_agent != null:
		_nav_agent.path_desired_distance = 16.0
		_nav_agent.target_desired_distance = arrival_distance
		_nav_agent.avoidance_enabled = false


func start_ai(initial_state: AIState = AIState.ARRIVING) -> void:
	ai_enabled = true
	set_process(true)
	_enter_state(initial_state)


func stop_ai() -> void:
	ai_enabled = false
	_velocity = Vector2.ZERO
	_separation_vec = Vector2.ZERO
	set_process(false)


func get_ai_state_name(state: AIState = current_ai_state) -> String:
	match state:
		AIState.ARRIVING:
			return "arriving"
		AIState.IDLE:
			return "idle"
		AIState.WANDERING:
			return "wandering"
		AIState.MOVING_TO_TARGET:
			return "moving_to_target"
		AIState.WAITING:
			return "waiting"
		AIState.LEAVING:
			return "leaving"
	return "idle"


func move_to_world_target(world_pos: Vector2, as_state: AIState = AIState.MOVING_TO_TARGET) -> void:
	if _world_nav != null and not _world_nav.is_point_walkable(world_pos):
		world_pos = _world_nav.get_closest_navigable_point(world_pos)
	_target_position = world_pos
	_enter_state(as_state, true)


func command_leave() -> void:
	if not ai_enabled:
		return
	_enter_state(AIState.LEAVING)


func _process(delta: float) -> void:
	if not ai_enabled or _entity == null or not _entity.visible:
		return

	var dt: float = minf(delta, 0.05)

	# Staggered AI & separation tick (prevents O(N^2) work every frame on mobile).
	_ai_tick_accum += dt
	if _ai_tick_accum >= ai_tick_interval:
		var tick_dt: float = _ai_tick_accum
		_ai_tick_accum = 0.0
		_run_staggered_ai_tick(tick_dt)

	# Smooth movement step.
	if _is_moving_state(current_ai_state):
		_step_movement(dt)
	else:
		_velocity = _velocity.lerp(Vector2.ZERO, 1.0 - exp(-10.0 * dt))


func _run_staggered_ai_tick(tick_dt: float) -> void:
	_update_separation_vector()

	# Check if stay time elapsed (transition smoothly to LEAVING from resting states).
	if current_ai_state != AIState.LEAVING and current_ai_state != AIState.ARRIVING:
		if _entity.stay_duration_sec >= _max_stay_sec:
			_enter_state(AIState.LEAVING)
			return

	match current_ai_state:
		AIState.IDLE, AIState.WAITING:
			_state_timer -= tick_dt
			if _state_timer <= 0.0:
				_pick_next_activity()
		AIState.ARRIVING, AIState.WANDERING, AIState.MOVING_TO_TARGET, AIState.LEAVING:
			_check_path_health(tick_dt)


func _step_movement(dt: float) -> void:
	if _nav_agent == null:
		return

	# Allow 1 frame after setting target_position for NavigationServer2D sync.
	if _path_ready_frames > 0:
		_path_ready_frames -= 1
		return

	var dist_to_target: float = _entity.position.distance_to(_target_position)
	if dist_to_target <= arrival_distance or _nav_agent.is_navigation_finished():
		_velocity = Vector2.ZERO
		_on_arrived_at_target()
		return

	var next_path_pos: Vector2 = _nav_agent.get_next_path_position()
	var to_next: Vector2 = next_path_pos - _entity.position
	if to_next.length_squared() < 1.0:
		to_next = _target_position - _entity.position

	var desired_dir: Vector2 = to_next.normalized()
	var desired_vel: Vector2 = desired_dir * _move_speed + _separation_vec
	if desired_vel.length() > _move_speed * 1.15:
		desired_vel = desired_vel.normalized() * (_move_speed * 1.15)

	_velocity = _velocity.lerp(desired_vel, 1.0 - exp(-8.5 * dt))

	var step_vec: Vector2 = _velocity * dt
	var candidate: Vector2 = _entity.position + step_vec

	if _world_nav == null or _world_nav.is_point_walkable(candidate):
		_entity.position = candidate
	else:
		# Slide cleanly along walkable axis instead of crossing into water or buildings.
		var slide_x := Vector2(_entity.position.x + step_vec.x, _entity.position.y)
		var slide_y := Vector2(_entity.position.x, _entity.position.y + step_vec.y)
		if _world_nav.is_point_walkable(slide_x):
			_entity.position = slide_x
		elif _world_nav.is_point_walkable(slide_y):
			_entity.position = slide_y

	# Sync animation & facing (avoid flickering if currently playing temporary 'happy' reaction).
	if _entity.current_state != "happy":
		if _velocity.length() > 8.0:
			_entity.set_state("walk")
		else:
			_entity.set_state("idle")

	if absf(_velocity.x) > 8.0:
		_entity.set_facing(Vector2(_velocity.x, 0.0))


func _check_path_health(tick_dt: float) -> void:
	if _nav_agent == null or _path_ready_frames > 0:
		return

	var moved: float = _entity.position.distance_to(_last_progress_pos)
	if moved >= 10.0:
		_last_progress_pos = _entity.position
		_stuck_timer = 0.0
	else:
		_stuck_timer += tick_dt

	var unreachable: bool = not _nav_agent.is_target_reachable()
	if unreachable or _stuck_timer >= 2.4:
		_stuck_timer = 0.0
		_last_progress_pos = _entity.position
		_unreachable_retries += 1

		if current_ai_state == AIState.LEAVING:
			if _unreachable_retries >= 2:
				reached_exit.emit(_entity.instance_id)
			elif _world_nav != null:
				_set_nav_target(_world_nav.get_closest_navigable_point(_world_nav.get_exit_position()))
		else:
			_unreachable_retries = 0
			_enter_state(AIState.IDLE)


func _on_arrived_at_target() -> void:
	_unreachable_retries = 0
	match current_ai_state:
		AIState.ARRIVING:
			_enter_state(AIState.WAITING)
		AIState.WANDERING:
			_enter_state(AIState.IDLE)
		AIState.MOVING_TO_TARGET:
			_enter_state(AIState.WAITING)
		AIState.LEAVING:
			reached_exit.emit(_entity.instance_id)


func _pick_next_activity() -> void:
	if _world_nav == null:
		_enter_state(AIState.IDLE)
		return

	var roll: float = _rng.randf()
	if roll < 0.65:
		_enter_state(AIState.WANDERING)
	elif roll < 0.88:
		var pt: Vector2 = _world_nav.get_random_wander_position(_entity.position, 140.0)
		move_to_world_target(pt, AIState.MOVING_TO_TARGET)
	else:
		_enter_state(AIState.IDLE)


func _enter_state(new_state: AIState, keep_existing_target: bool = false) -> void:
	current_ai_state = new_state
	_stuck_timer = 0.0
	_last_progress_pos = _entity.position if _entity != null else Vector2.ZERO

	var personality: String = _entity.species_data.personality if (_entity != null and _entity.species_data != null) else "calm"
	var rest_mult: float = 1.35 if (personality == "sleepy" or personality == "zen") else 1.0

	match new_state:
		AIState.ARRIVING:
			var rec_pos: Vector2 = _world_nav.get_reception_position() if _world_nav != null else Vector2(54.0, 1235.0)
			var offset := Vector2(_rng.randf_range(-56.0, 56.0), _rng.randf_range(-18.0, 36.0))
			var dest: Vector2 = rec_pos + offset
			if _world_nav != null and not _world_nav.is_point_walkable(dest):
				dest = rec_pos
			_set_nav_target(dest)
			if _entity.current_state != "happy":
				_entity.set_state("walk")

		AIState.IDLE:
			_velocity = Vector2.ZERO
			_state_timer = _rng.randf_range(2.2, 5.2) * rest_mult
			if _entity.current_state != "happy":
				_entity.set_state("idle")

		AIState.WANDERING:
			if not keep_existing_target:
				var wander_dest: Vector2 = _world_nav.get_random_wander_position(_entity.position, 140.0) if _world_nav != null else _entity.position
				_set_nav_target(wander_dest)
			else:
				_set_nav_target(_target_position)
			if _entity.current_state != "happy":
				_entity.set_state("walk")

		AIState.MOVING_TO_TARGET:
			_set_nav_target(_target_position)
			if _entity.current_state != "happy":
				_entity.set_state("walk")

		AIState.WAITING:
			_velocity = Vector2.ZERO
			_state_timer = _rng.randf_range(3.0, 6.5) * rest_mult
			if _entity.current_state != "happy":
				_entity.set_state("idle")

		AIState.LEAVING:
			var exit_pos: Vector2 = _world_nav.get_exit_position() if _world_nav != null else Vector2(40.0, 1560.0)
			_set_nav_target(exit_pos)
			if _entity.current_state != "happy":
				_entity.set_state("walk")

	if _entity != null:
		ai_state_changed.emit(_entity.instance_id, get_ai_state_name(new_state))


func _set_nav_target(dest: Vector2) -> void:
	_target_position = dest
	if _nav_agent != null:
		_nav_agent.target_position = dest
		_path_ready_frames = 1


func _update_separation_vector() -> void:
	_separation_vec = Vector2.ZERO
	if _animal_manager == null or _entity == null or not _animal_manager.has_method("get_all_animals"):
		return

	var radius_sq: float = separation_radius * separation_radius
	var push := Vector2.ZERO
	var count: int = 0

	for other: AnimalEntity in _animal_manager.get_all_animals():
		if other == _entity or not is_instance_valid(other) or not other.visible:
			continue
		var diff: Vector2 = _entity.position - other.position
		var dist_sq: float = diff.length_squared()
		if dist_sq > 0.01 and dist_sq < radius_sq:
			var dist: float = sqrt(dist_sq)
			var weight: float = (separation_radius - dist) / separation_radius
			push += (diff / dist) * weight
			count += 1

	if count > 0:
		_separation_vec = (push / float(count)) * separation_strength


func _is_moving_state(state: AIState) -> bool:
	return state == AIState.ARRIVING or state == AIState.WANDERING or state == AIState.MOVING_TO_TARGET or state == AIState.LEAVING
