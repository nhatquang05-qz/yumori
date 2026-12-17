class_name AnimalStateMachine3D
extends RefCounted

## Clean 8-state finite state machine for Yumori Phase 3.2 Animal Behavior System.
## States: ARRIVING, IDLE, WANDERING, MOVING_TO_TARGET, WAITING, INTERACTING, RELAXING, LEAVING.

signal state_changed(old_state: State, new_state: State)

enum State {
	ARRIVING,
	IDLE,
	WANDERING,
	MOVING_TO_TARGET,
	WAITING,
	INTERACTING,
	RELAXING,
	LEAVING,
}

var current_state: State = State.IDLE
var previous_state: State = State.IDLE
var state_elapsed_sec: float = 0.0
var previous_state_elapsed_sec: float = 0.0
var state_duration_sec: float = 0.0
var retry_count: int = 0


func transition_to(new_state: State, duration_sec: float = 0.0) -> void:
	previous_state = current_state
	previous_state_elapsed_sec = state_elapsed_sec
	current_state = new_state
	state_elapsed_sec = 0.0
	state_duration_sec = maxf(0.0, duration_sec)
	if new_state != previous_state:
		retry_count = 0
	state_changed.emit(previous_state, current_state)


func tick(delta: float) -> bool:
	state_elapsed_sec += delta
	if state_duration_sec > 0.0 and state_elapsed_sec >= state_duration_sec:
		return true
	return false


func is_moving_state(state: State = current_state) -> bool:
	return (
		state == State.ARRIVING
		or state == State.WANDERING
		or state == State.MOVING_TO_TARGET
		or state == State.LEAVING
	)


func is_stationary_state(state: State = current_state) -> bool:
	return not is_moving_state(state)


static func get_state_name(state: State) -> String:
	match state:
		State.ARRIVING:
			return "ARRIVING"
		State.IDLE:
			return "IDLE"
		State.WANDERING:
			return "WANDERING"
		State.MOVING_TO_TARGET:
			return "MOVING_TO_TARGET"
		State.WAITING:
			return "WAITING"
		State.INTERACTING:
			return "INTERACTING"
		State.RELAXING:
			return "RELAXING"
		State.LEAVING:
			return "LEAVING"
	return "IDLE"
