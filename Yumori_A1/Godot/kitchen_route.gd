extends RefCounted
## Adapter for a single active ticket. The existing game owns navigation,
## staff animation, reservations, cancellation and all financial effects.
signal walk_to(ticket: String, step: StringName, target: Vector3)
signal interact(ticket: String, step: StringName)
signal handed_over(ticket: String)
const STEPS := [&"prep", &"cook", &"pass"]
var _id := ""
var _index := 0
var _working := false
var _points: Array[Vector3] = []

func start(ticket: String, points: Array[Vector3], tolerance: float = 0.12) -> bool:
    if ticket.is_empty() or not _id.is_empty() or points.size() != STEPS.size() or tolerance <= 0.0:
        return false
    for i in points.size():
        if not points[i].is_finite():
            return false
        for j in i:
            if points[i].distance_to(points[j]) <= 2.0 * tolerance:
                return false
    _radius = tolerance
    _points.assign(points)
    _index = 0
    _id = ticket
    _working = false
    walk_to.emit(_id, STEPS[0], _points[0])
    return true

var _radius := 0.12
func arrive(ticket: String, step: StringName, feet: Vector3) -> void:
    if _id.is_empty() or ticket != _id or _working or step != STEPS[_index]:
        return
    if not feet.is_finite() or feet.distance_to(_points[_index]) > _radius:
        return
    _working = true
    interact.emit(_id, step)

func finish(ticket: String, step: StringName) -> void:
    if not _working or ticket != _id or step != STEPS[_index]:
        return
    _working = false
    _index += 1
    if _index == STEPS.size():
        _id = ""
        handed_over.emit(ticket)
    else:
        walk_to.emit(_id, STEPS[_index], _points[_index])

func cancel(ticket: String) -> void:
    if ticket == _id:
        _id = ""
        _working = false
