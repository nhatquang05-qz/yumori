class_name HingedMechanism3D
extends Node3D

## Continuous pause-aware mechanical motion for environment props (WORLD.md / GODOT.md).
## Attach to a Node3D placed at the true hinge/axle/track pivot (unit scale); keep moving visual mesh as child!
## Supports:
##  - WHEEL: continuous axle rotation driven by stream flow speed (zero off-center drift)
##  - LANTERN: gentle pendulum swing around top cord hook, synced to WindManager gusts
##  - DOOR: hinged rotation smoothly opening/closing
##  - SLIDING_DOOR: smooth linear slide along rail track when guests enter trigger proximity

enum Mode {
	WHEEL = 0,
	LANTERN = 1,
	DOOR = 2,
	SLIDING_DOOR = 3,
}

@export var mode: Mode = Mode.LANTERN
@export var axis: Vector3 = Vector3.BACK
@export var slide_axis: Vector3 = Vector3.RIGHT
@export var slide_distance: float = 0.85
@export var radians_per_sec: float = 0.85
@export var reach_degrees: float = 4.2
@export var phase: float = 0.0
@export var drive: float = 1.0

var opened: bool = false
var angle: float = 0.0
var slide_progress: float = 0.0

var _rest_basis: Basis = Basis.IDENTITY
var _rest_pos: Vector3 = Vector3.ZERO
var _time: float = 0.0


func _ready() -> void:
	_rest_basis = basis
	_rest_pos = position
	if axis.is_zero_approx():
		axis = Vector3.BACK
	if slide_axis.is_zero_approx():
		slide_axis = Vector3.RIGHT


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	_time += dt
	var limit: float = deg_to_rad(reach_degrees)
	match mode:
		Mode.WHEEL:
			angle = wrapf(angle + dt * radians_per_sec * drive, -PI, PI)
			basis = _rest_basis * Basis(axis.normalized(), angle)
		Mode.LANTERN:
			angle = limit * drive * sin(_time * radians_per_sec + phase)
			basis = _rest_basis * Basis(axis.normalized(), angle)
		Mode.DOOR:
			angle = move_toward(angle, limit if opened else 0.0, absf(radians_per_sec) * dt)
			basis = _rest_basis * Basis(axis.normalized(), angle)
		Mode.SLIDING_DOOR:
			var target_p: float = 1.0 if opened else 0.0
			slide_progress = move_toward(slide_progress, target_p, maxf(absf(radians_per_sec), 0.5) * dt)
			position = _rest_pos + slide_axis.normalized() * (slide_distance * slide_progress)


func set_opened(is_open: bool) -> void:
	opened = is_open


func set_drive(new_drive: float) -> void:
	drive = clampf(new_drive, 0.0, 3.0)
