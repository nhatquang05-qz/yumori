extends Node3D
## Local hinge. Keep mesh as a child offset from the real pivot.
enum Mode { WHEEL, LANTERN, DOOR }
@export var mode := Mode.LANTERN
@export var axis := Vector3.BACK
@export var radians_per_sec := 0.6
@export var reach_degrees := 4.0
@export var phase := 0.0
@export var drive := 1.0
var opened := false
var angle := 0.0
var _rest: Basis
var _time := 0.0

func _ready() -> void:
    _rest = basis
    assert(not axis.is_zero_approx())

func _process(delta: float) -> void:
    _time += delta
    var limit := deg_to_rad(reach_degrees)
    match mode:
        Mode.WHEEL:
            angle = wrapf(angle + delta * radians_per_sec * drive, -PI, PI)
        Mode.LANTERN:
            angle = limit * drive * sin(_time * radians_per_sec + phase)
        Mode.DOOR:
            angle = move_toward(angle, limit if opened else 0.0, absf(radians_per_sec) * delta)
    basis = _rest * Basis(axis.normalized(), angle)
