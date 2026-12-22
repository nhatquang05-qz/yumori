extends RefCounted

const IsoProjection2D := preload("res://prototype_2d/scripts/iso_projection_2d.gd")

## Pure 2D world-space arched bridge model with two-endpoint corridors,
## exact arch elevation curve, and fair FIFO single-lane traffic control.

var id: String = ""
var center_pos: Vector3 = Vector3.ZERO
var entry_pos: Vector3 = Vector3.ZERO
var exit_pos: Vector3 = Vector3.ZERO
var basis_x: Vector3 = Vector3(0.70710678, 0.0, -0.70710678)
var basis_z: Vector3 = Vector3(0.70710678, 0.0, 0.70710678)
var span_length: float = 5.6
var deck_width: float = 1.8
var arch_height: float = 0.55
var safe_corridor_half_w: float = 0.28

const CROSSING_LEASE_SEC: float = 8.0
const WAIT_STALE_SEC: float = 0.65

var _active_direction: int = 0 # +1 (entry->exit), -1 (exit->entry), 0 (idle)
var _active_crossers: Dictionary = {} # guest_id -> expire_sec
var _wait_queue: Dictionary = {} # guest_id -> {dir, seq, last_seen}
var _wait_seq: int = 0
var _sim_time: float = 0.0


func configure_from_dict(d: Dictionary) -> void:
	id = str(d.get("id", "Bridge"))
	center_pos = IsoProjection2D._to_v3(d.get("pos", [0, 0, 0]))
	entry_pos = IsoProjection2D._to_v3(d.get("entry_pos", [0, 0, 0]))
	exit_pos = IsoProjection2D._to_v3(d.get("exit_pos", [0, 0, 0]))
	basis_x = IsoProjection2D._to_v3(d.get("basis_x", [0.7071, 0, -0.7071])).normalized()
	basis_z = IsoProjection2D._to_v3(d.get("basis_z", [0.7071, 0, 0.7071])).normalized()
	span_length = float(d.get("span_length", 5.6))
	deck_width = float(d.get("deck_width", 1.8))
	arch_height = float(d.get("arch_height", 0.55))
	safe_corridor_half_w = float(d.get("safe_corridor_half_w", 0.28))


func tick(delta: float) -> void:
	_sim_time += minf(delta, 0.1)


func world_to_local_xz(wp: Vector3) -> Vector2:
	var rel: Vector3 = wp - center_pos
	return Vector2(rel.dot(basis_x), rel.dot(basis_z))


func local_xz_to_world(lx: float, lz: float) -> Vector3:
	var t: float = clampf((lx / maxf(span_length, 0.1)) + 0.5, 0.0, 1.0)
	var ay: float = arch_height * sin(t * PI)
	return center_pos + basis_x * lx + basis_z * lz + Vector3(0.0, ay, 0.0)


func is_inside_span(wp: Vector3, margin_x: float = 0.25) -> bool:
	var lxz: Vector2 = world_to_local_xz(wp)
	return absf(lxz.x) <= (span_length * 0.5 + margin_x) and absf(lxz.y) <= (deck_width * 0.5 + 0.45)


func sample_arch_height_at_world(wp: Vector3) -> float:
	var lxz: Vector2 = world_to_local_xz(wp)
	if absf(lxz.x) > span_length * 0.5 + 0.35 or absf(lxz.y) > deck_width * 0.5 + 0.65:
		return 0.0
	var t: float = clampf((lxz.x / maxf(span_length, 0.1)) + 0.5, 0.0, 1.0)
	return center_pos.y + arch_height * sin(t * PI)


func clamp_to_corridor(wp: Vector3) -> Vector3:
	var lxz: Vector2 = world_to_local_xz(wp)
	var half_w: float = maxf(safe_corridor_half_w, 0.18)
	lxz.y = clampf(lxz.y, -half_w, half_w)
	return local_xz_to_world(lxz.x, lxz.y)


func get_approach_point(from_entry: bool) -> Vector3:
	var sign_dir: float = -1.0 if from_entry else 1.0
	return center_pos + basis_x * (sign_dir * (span_length * 0.5 + 0.95))


func get_exit_point(from_entry: bool) -> Vector3:
	var sign_dir: float = 1.0 if from_entry else -1.0
	return center_pos + basis_x * (sign_dir * (span_length * 0.5 + 0.95))


func request_crossing(guest_id: String, dir_sign: int) -> bool:
	if guest_id.is_empty() or dir_sign == 0:
		return true
	_prune()
	if _active_crossers.has(guest_id):
		_active_crossers[guest_id] = _sim_time + CROSSING_LEASE_SEC
		_wait_queue.erase(guest_id)
		return true
	if not _wait_queue.has(guest_id):
		_wait_seq += 1
		_wait_queue[guest_id] = {"dir": dir_sign, "seq": _wait_seq, "last_seen": _sim_time}
	else:
		var wt: Dictionary = _wait_queue[guest_id]
		wt["last_seen"] = _sim_time
		_wait_queue[guest_id] = wt

	if _active_crossers.is_empty():
		# Oldest waiter goes first
		var oldest_dir: int = dir_sign
		var oldest_seq: int = 2147483647
		for gid: String in _wait_queue.keys():
			var wt: Dictionary = _wait_queue[gid]
			if int(wt["seq"]) < oldest_seq:
				oldest_seq = int(wt["seq"])
				oldest_dir = int(wt["dir"])
		if dir_sign == oldest_dir:
			_active_direction = dir_sign
			_active_crossers[guest_id] = _sim_time + CROSSING_LEASE_SEC
			_wait_queue.erase(guest_id)
			return true
		return false

	if _active_direction == dir_sign:
		_active_crossers[guest_id] = _sim_time + CROSSING_LEASE_SEC
		_wait_queue.erase(guest_id)
		return true

	return false


func release_crossing(guest_id: String) -> void:
	_active_crossers.erase(guest_id)
	_wait_queue.erase(guest_id)
	if _active_crossers.is_empty():
		_active_direction = 0


func _prune() -> void:
	for gid: String in _active_crossers.keys():
		if _sim_time > float(_active_crossers[gid]):
			_active_crossers.erase(gid)
	if _active_crossers.is_empty():
		_active_direction = 0
	for gid: String in _wait_queue.keys():
		if _sim_time - float(_wait_queue[gid]["last_seen"]) > WAIT_STALE_SEC:
			_wait_queue.erase(gid)
