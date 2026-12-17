class_name ServiceRouteStateMachine
extends RefCounted

## Single-ticket physical route state machine adapted from Yumori_A1/Godot/kitchen_route.gd for Godot 4.4.
## Guarantees:
##  - Staff MUST physically arrive within `tolerance` of each station foot marker before interact fires
##  - Rejects wrong ticket IDs, wrong step order, non-finite coordinates, or coincident stations
##  - Cancellation clears active state immediately so stale callbacks cannot leak or double-trigger
##  - NEVER awards currency (EconomyManager payment happens strictly once on genuine guest service completion)

signal walk_to(ticket: String, step: StringName, target: Vector3)
signal interact(ticket: String, step: StringName)
signal handed_over(ticket: String)

var _steps: Array[StringName] = []
var _id: String = ""
var _index: int = 0
var _working: bool = false
var _points: Array[Vector3] = []
var _radius: float = 0.22


func start(ticket: String, steps: Array[StringName], points: Array[Vector3], tolerance: float = 0.22) -> bool:
	if ticket.is_empty() or not _id.is_empty() or steps.is_empty() or points.size() != steps.size() or not is_finite(tolerance) or tolerance <= 0.0:
		return false
	for i: int in range(points.size()):
		if not points[i].is_finite():
			return false
		for j: int in range(i):
			if points[i].distance_to(points[j]) <= 2.0 * tolerance:
				return false
	_steps.assign(steps)
	_points.assign(points)
	_radius = tolerance
	_index = 0
	_id = ticket
	_working = false
	walk_to.emit(_id, _steps[0], _points[0])
	return true


func arrive(ticket: String, step: StringName, feet: Vector3) -> bool:
	if _id.is_empty() or ticket != _id or _working or _index >= _steps.size() or step != _steps[_index]:
		return false
	if not feet.is_finite():
		return false
	var dist_xz: float = Vector2(feet.x - _points[_index].x, feet.z - _points[_index].z).length()
	if dist_xz > _radius:
		return false
	_working = true
	interact.emit(_id, step)
	return true


func finish(ticket: String, step: StringName) -> bool:
	if not _working or ticket != _id or _index >= _steps.size() or step != _steps[_index]:
		return false
	_working = false
	_index += 1
	if _index == _steps.size():
		_id = ""
		handed_over.emit(ticket)
	else:
		walk_to.emit(_id, _steps[_index], _points[_index])
	return true


func cancel(ticket: String) -> void:
	if ticket == _id:
		_id = ""
		_working = false
		_index = 0


func is_busy() -> bool:
	return not _id.is_empty()


func get_active_ticket() -> String:
	return _id


func get_current_step() -> StringName:
	if _id.is_empty() or _index >= _steps.size():
		return &""
	return _steps[_index]
