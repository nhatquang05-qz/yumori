extends Sprite3D

## Local, visual-only B1 Bath Attendant (teal-kimono Rabbit) with genuine B7.1 stride-coupled walking.
## Guest IDs come strictly from seat occupancy, never from the queue.
## Uses dedicated chr_staff_rabbit_walk.png (NEVER guest chr_rabbit_walk.png!).
const SHEETS := {
	"idle": preload("res://assets/concept_a/staff/chr_staff_rabbit_idle.png"),
	"walk": preload("res://assets/concept_a/staff/chr_staff_rabbit_walk.png"),
	"prepare": preload("res://assets/concept_a/staff/chr_staff_rabbit_prepare.png"),
	"care": preload("res://assets/concept_a/staff/chr_staff_rabbit_care.png"),
	"clean": preload("res://assets/concept_a/staff/chr_staff_rabbit_clean.png"),
}

const WALK_SPEED_MPS: float = 1.05
const WALK_STRIDE_M: float = 0.80
const ARMS_REACH_M: float = 0.06

var action := "idle"
var serving := ""
var _visits: Dictionary = {}
var _pending: Array[String] = []
var _elapsed := 0.0
var _period := 4.0
var _phase := 0.0
var _pace := 1.0

var _home_pos: Vector3 = Vector3.ZERO
var _home_flip_h: bool = false
var _walk_active: bool = false
var _walk_target: Vector3 = Vector3.ZERO
var _walk_next_action: String = "idle"
var _walk_next_flip_h: bool = false
var _walk_stride_m: float = WALK_STRIDE_M
var _walk_speed_mps: float = WALK_SPEED_MPS
var _walk_stride_accum: float = 0.0
var _walk_frame_advances: int = 0


func setup(at: Vector3, index: int) -> void:
	name = "BathAttendant"
	position = at
	_home_pos = at
	_home_flip_h = at.x > 0
	texture = SHEETS.idle
	hframes = 4
	offset = Vector2(6, 113)
	flip_h = _home_flip_h
	pixel_size = 0.0063
	alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	alpha_scissor_threshold = 0.35
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_period = 4.2 + index * 0.33
	_phase = index * 0.94
	_pace = 1.0 + index * 0.035


func get_walk_frame_advances() -> int:
	return _walk_frame_advances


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
		var clean_pos: Vector3 = _home_pos + Vector3(-0.22 if _home_flip_h else 0.22, 0.0, 0.08)
		_walk_or_pose(clean_pos, "clean", _home_flip_h)
	elif serving == guest_id:
		_next()


func _compute_safe_service_pos() -> Vector3:
	## Short safe dry-bank step toward the pool/tub edge (never enters water or collides with fence/guests).
	var step_x: float = -0.34 if _home_flip_h else 0.34
	return _home_pos + Vector3(step_x, 0.0, 0.10)


func _next() -> void:
	serving = "" if _pending.is_empty() else _pending.pop_front()
	if serving.is_empty():
		_walk_or_pose(_home_pos, "idle", _home_flip_h)
	else:
		_walk_or_pose(_compute_safe_service_pos(), "prepare", _home_flip_h)


func _walk_or_pose(target_local: Vector3, next_act: String, next_flip: bool) -> void:
	var target_clean := Vector3(target_local.x, _home_pos.y, target_local.z)
	var d_xz: float = Vector2(target_clean.x - position.x, target_clean.z - position.z).length()
	if d_xz <= ARMS_REACH_M:
		_walk_active = false
		flip_h = next_flip
		_pose(next_act)
		return
	var was_walking: bool = _walk_active and action == "walk"
	_walk_active = true
	_walk_target = target_clean
	_walk_next_action = next_act
	_walk_next_flip_h = next_flip
	_walk_stride_m = clampf(d_xz * 0.62, 0.12, WALK_STRIDE_M)
	_walk_speed_mps = clampf(WALK_SPEED_MPS * clampf(d_xz / 0.36, 0.50, 1.0), 0.42, WALK_SPEED_MPS)
	var dx: float = target_clean.x - position.x
	if absf(dx) > 0.01:
		flip_h = dx < 0.0
	if not was_walking:
		action = "walk"
		_elapsed = 0.0
		texture = SHEETS.walk
		frame = 1
		_walk_stride_accum = _walk_stride_m * 0.25


func _pose(next: String) -> void:
	_walk_active = false
	action = next
	_elapsed = 0.0
	texture = SHEETS[next]
	frame = 0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var dt: float = minf(delta, 0.05)
	for gid: String in _visits.keys():
		if _visits[gid].get_ref() == null:
			depart(gid)
	_phase = fmod(_phase + dt, _period)

	if _walk_active:
		var to_w := Vector3(_walk_target.x - position.x, 0.0, _walk_target.z - position.z)
		var dist_w: float = to_w.length()
		if dist_w > 0.0005:
			var approach_f: float = clampf(dist_w / 0.24, 0.45, 1.0)
			var step_w: float = minf(_walk_speed_mps * approach_f * dt, dist_w)
			var dir_w: Vector3 = to_w / dist_w
			position = Vector3(position.x + dir_w.x * step_w, position.y, position.z + dir_w.z * step_w)
			if absf(dir_w.x) > 0.01:
				flip_h = dir_w.x < 0.0
			var spf: float = maxf(_walk_stride_m * 0.25, 0.02)
			var prev_f: int = frame
			_walk_stride_accum += step_w
			var next_f: int = int(floor(_walk_stride_accum / spf)) % 4
			frame = next_f
			if next_f != prev_f:
				_walk_frame_advances += 1
			var rem: float = Vector2(_walk_target.x - position.x, _walk_target.z - position.z).length()
			if rem > 0.0005:
				return
		_walk_active = false
		flip_h = _walk_next_flip_h
		_pose(_walk_next_action)
		return

	# Fit all four towel handoffs inside a full 5.2 s soak without rushing walk speed.
	var rush := 1.65 if not _pending.is_empty() else 1.0
	_elapsed += dt * _pace * rush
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
				_walk_or_pose(_home_pos, "idle", _home_flip_h)
