extends Sprite3D

## Local, visual-only attendant. Guest IDs come from seat occupancy, never from the queue.
const SHEETS := {
	"idle": preload("res://assets/concept_a/staff/chr_staff_rabbit_idle.png"),
	"prepare": preload("res://assets/concept_a/staff/chr_staff_rabbit_prepare.png"),
	"care": preload("res://assets/concept_a/staff/chr_staff_rabbit_care.png"),
	"clean": preload("res://assets/concept_a/staff/chr_staff_rabbit_clean.png"),
}

var action := "idle"
var serving := ""
var _visits: Dictionary = {}
var _pending: Array[String] = []
var _elapsed := 0.0
var _period := 4.0
var _phase := 0.0
var _pace := 1.0


func setup(at: Vector3, index: int) -> void:
	name = "BathAttendant"
	position = at
	texture = SHEETS.idle
	hframes = 4
	offset = Vector2(6, 113)
	flip_h = at.x > 0
	pixel_size = 0.0063
	alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	alpha_scissor_threshold = 0.35
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_period = 4.2 + index * 0.33
	_phase = index * 0.94
	_pace = 1.0 + index * 0.035


func welcome(guest_id: String, animal: HybridAnimal3D) -> void:
	if _visits.has(guest_id):
		return
	_visits[guest_id] = weakref(animal)
	_pending.append(guest_id)
	if serving.is_empty():
		_next()


func depart(guest_id: String) -> void:
	if not _visits.erase(guest_id):
		return
	_pending.erase(guest_id)
	if _visits.is_empty():
		serving = ""
		_pose("clean")
	elif serving == guest_id:
		_next()


func _next() -> void:
	serving = "" if _pending.is_empty() else _pending.pop_front()
	_pose("idle" if serving.is_empty() else "prepare")


func _pose(next: String) -> void:
	action = next
	_elapsed = 0.0
	texture = SHEETS[next]
	frame = 0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	for gid: String in _visits.keys():
		if _visits[gid].get_ref() == null:
			depart(gid)
	_phase = fmod(_phase + delta, _period)
	# Fit all four towel handoffs inside a full 5.2 s soak.
	var rush := 1.65 if not _pending.is_empty() else 1.0
	_elapsed += delta * _pace * rush
	match action:
		"idle":
			frame = mini(3, int(_phase * 10)) if _phase < 0.38 else 0
		"prepare":
			frame = mini(3, int(_elapsed * 5.5))
			if _elapsed >= 0.74:
				_pose("care")
		"care":
			frame = mini(3, int(_elapsed * 5))
			if _elapsed >= 1.05:
				_next()
		"clean":
			frame = int(_elapsed * 5.0) % 4
			if _elapsed >= 1.6:
				_pose("idle")
