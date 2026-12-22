extends Node2D

const IsoProjection2D := preload("res://prototype_2d/scripts/iso_projection_2d.gd")
const Bridge2D := preload("res://prototype_2d/scripts/bridge_2d.gd")

## Pure 2D Isometric Guest Animal:
## - Simulates movement on the world XZ plane (constant speed regardless of direction)
## - Uses real GuestAnimationManifest SpriteFrames on AnimatedSprite2D (frame-by-frame)
## - Routes across Bridge2D spans with exact arch elevation & single-lane FIFO yield
## - Never cuts across the river channel
## - Node2D.position stays on ground projection for accurate Y-sorting; visual_root lifts by arch_y

signal service_completed(guest_id: String, building_id: String, world_pos: Vector3)
signal bridge_crossed(guest_id: String, bridge_id: String, direction: int)

enum State {
	IDLE,
	WALKING,
	WAITING_BRIDGE,
	CROSSING_BRIDGE,
	USING_FACILITY,
}

var guest_id: String = ""
var species_id: String = ""
var world_pos: Vector3 = Vector3.ZERO
var move_speed: float = 2.4
var state: State = State.IDLE

var proj: IsoProjection2D = null
var visual_root: Node2D = null
var anim_sprite: AnimatedSprite2D = null
var contact_shadow: Sprite2D = null

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _waypoints: Array[Vector3] = []
var _active_bridge: Bridge2D = null
var _bridge_dir: int = 0
var _bridge_target_exit: Vector3 = Vector3.ZERO
var _state_timer: float = 0.0
var _target_facility_id: String = ""
var _target_facility_pos: Vector3 = Vector3.ZERO
var _last_facility_id: String = ""
var _service_paid_for_visit: bool = false
var _facing_left: bool = false

# Shared references from World2D
var _bridges: Array[Bridge2D] = []
var _river_segments: Array[Dictionary] = [] # [{a: Vector2, b: Vector2, half_w: float}]
var _facilities: Dictionary = {}
var _wander_points: Array[Vector3] = []
var _height_sampler: Callable = Callable()

# Bridge test telemetry
var crossings_completed: int = 0
var bridge_miss_count: int = 0
var rail_clip_count: int = 0
var river_cut_count: int = 0

static var _shared_shadow_tex: Texture2D = null


func setup(
	p_guest_id: String,
	p_species_id: String,
	p_start_pos: Vector3,
	p_proj: IsoProjection2D,
	p_bridges: Array[Bridge2D],
	p_river_segments: Array[Dictionary],
	p_facilities: Dictionary,
	p_wander_points: Array[Vector3],
	p_height_sampler: Callable,
	p_seed: int = 575
) -> bool:
	guest_id = p_guest_id
	species_id = p_species_id
	world_pos = p_start_pos
	proj = p_proj
	_bridges = p_bridges
	_river_segments = p_river_segments
	_facilities = p_facilities
	_wander_points = p_wander_points
	_height_sampler = p_height_sampler
	_rng.seed = p_seed
	name = "Guest2D_" + guest_id

	var frames: SpriteFrames = GuestAnimationManifest.get_or_build_sprite_frames(species_id)
	if frames == null or not frames.has_animation(&"walk"):
		return false

	var render_scale: float = GuestAnimationManifest.get_render_scale(species_id, 1.0)
	var base_px_size: float = GuestAnimationManifest.get_base_pixel_size()
	var sc_2d: float = base_px_size * render_scale * proj.ppu

	# Contact shadow on ground
	contact_shadow = Sprite2D.new()
	contact_shadow.name = "Shadow"
	contact_shadow.texture = _get_shadow_texture()
	contact_shadow.modulate = Color(0.18, 0.14, 0.10, 0.34)
	contact_shadow.scale = Vector2(0.55 * render_scale, 0.30 * render_scale)
	contact_shadow.z_index = -1
	add_child(contact_shadow)

	# Elevated visual root (lifts smoothly on bridge arch)
	visual_root = Node2D.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)

	anim_sprite = AnimatedSprite2D.new()
	anim_sprite.name = "AnimSprite"
	anim_sprite.sprite_frames = frames
	anim_sprite.centered = true
	anim_sprite.scale = Vector2(sc_2d, sc_2d * proj.basis_y.y)

	# Anchor feet to local (0, 0) using GuestAnimationManifest foot margin
	var margins: Dictionary = GuestAnimationManifest.get_foot_margins(species_id)
	var walk_tex: Texture2D = frames.get_frame_texture(&"walk", 0)
	var frame_h: float = walk_tex.get_size().y if walk_tex != null else 128.0
	var foot_margin: float = float(margins.get("walk", 10.0))
	anim_sprite.offset = Vector2(0.0, -(frame_h * 0.5 - foot_margin))
	visual_root.add_child(anim_sprite)

	_play_anim("idle")
	_sync_2d_transform()

	# Start initial activity
	_state_timer = _rng.randf_range(0.4, 1.6)
	state = State.IDLE
	return true


func tick(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	match state:
		State.IDLE:
			_state_timer -= dt
			if _state_timer <= 0.0:
				_pick_next_goal()
		State.WALKING:
			_step_walking(dt)
		State.WAITING_BRIDGE:
			_step_waiting_bridge(dt)
		State.CROSSING_BRIDGE:
			_step_crossing_bridge(dt)
		State.USING_FACILITY:
			_state_timer -= dt
			if _state_timer <= 0.0:
				if not _service_paid_for_visit and not _target_facility_id.is_empty():
					_service_paid_for_visit = true
					service_completed.emit(guest_id, _target_facility_id, world_pos)
				_last_facility_id = _target_facility_id
				_target_facility_id = ""
				state = State.IDLE
				_play_anim("idle")
				_state_timer = _rng.randf_range(0.5, 1.4)
	_sync_2d_transform()


func command_cross_bridge(bridge: Bridge2D, from_entry: bool) -> void:
	## Deterministic bridge crossing command used for 3-seed x 20-trip bridge QA tests.
	if _active_bridge != null:
		_active_bridge.release_crossing(guest_id)
	_active_bridge = bridge
	_bridge_dir = 1 if from_entry else -1
	var approach: Vector3 = bridge.get_approach_point(from_entry)
	_bridge_target_exit = bridge.get_exit_point(from_entry)
	world_pos = approach
	_waypoints.clear()
	_waypoints.append(approach)
	state = State.WAITING_BRIDGE
	_play_anim("idle")
	_sync_2d_transform()


func _pick_next_goal() -> void:
	# Alternate between active facilities and scenic/wander points (including across bridges)
	var candidates: Array[Dictionary] = []
	for bid: String in _facilities.keys():
		if bid == _last_facility_id:
			continue
		var f: Dictionary = _facilities[bid]
		if not bool(f.get("built_visible", true)):
			continue
		candidates.append({"id": bid, "pos": IsoProjection2D._to_v3(f.get("pos", [0, 0, 0])), "is_fac": true})

	var choose_wander: bool = candidates.is_empty() or _rng.randf() < 0.35
	var goal_pos: Vector3 = Vector3.ZERO
	_target_facility_id = ""
	_service_paid_for_visit = false

	if not choose_wander:
		var pick: Dictionary = candidates[_rng.randi_range(0, candidates.size() - 1)]
		_target_facility_id = str(pick["id"])
		goal_pos = pick["pos"] as Vector3
		# Approach slightly in front of facility door
		goal_pos += Vector3(_rng.randf_range(-0.9, 0.9), 0.0, _rng.randf_range(0.8, 1.6))
		_target_facility_pos = goal_pos
	elif not _wander_points.is_empty():
		goal_pos = _wander_points[_rng.randi_range(0, _wander_points.size() - 1)]
	else:
		goal_pos = Vector3(_rng.randf_range(-10.0, 12.0), 0.0, _rng.randf_range(-8.0, 14.0))

	_build_path_to(goal_pos)


func _build_path_to(goal_pos: Vector3) -> void:
	_waypoints.clear()
	if _active_bridge != null:
		_active_bridge.release_crossing(guest_id)
		_active_bridge = null

	# Check if direct segment crosses the river; if so, route via nearest Bridge2D!
	if _segment_crosses_river(world_pos, goal_pos) and not _bridges.is_empty():
		var best_bridge: Bridge2D = null
		var best_from_entry: bool = true
		var best_cost: float = 1e9
		for b: Bridge2D in _bridges:
			var d_entry: float = _xz_dist(world_pos, b.entry_pos) + _xz_dist(b.exit_pos, goal_pos)
			var d_exit: float = _xz_dist(world_pos, b.exit_pos) + _xz_dist(b.entry_pos, goal_pos)
			if d_entry < best_cost:
				best_cost = d_entry
				best_bridge = b
				best_from_entry = true
			if d_exit < best_cost:
				best_cost = d_exit
				best_bridge = b
				best_from_entry = false
		if best_bridge != null:
			_active_bridge = best_bridge
			_bridge_dir = 1 if best_from_entry else -1
			var approach: Vector3 = best_bridge.get_approach_point(best_from_entry)
			_bridge_target_exit = best_bridge.get_exit_point(best_from_entry)
			_waypoints.append(approach)
			_waypoints.append(goal_pos)
			state = State.WALKING
			_play_anim("walk")
			return

	_waypoints.append(goal_pos)
	state = State.WALKING
	_play_anim("walk")


func _step_walking(dt: float) -> void:
	if _waypoints.is_empty():
		_arrive_at_goal()
		return
	var target: Vector3 = _waypoints[0]
	var dx: float = target.x - world_pos.x
	var dz: float = target.z - world_pos.z
	var dist: float = sqrt(dx * dx + dz * dz)
	var step: float = move_speed * dt

	if dist <= maxf(step, 0.25):
		world_pos.x = target.x
		world_pos.z = target.z
		_waypoints.remove_at(0)
		# If we just reached a bridge approach point, enter bridge crossing state!
		if _active_bridge != null and _waypoints.size() >= 1:
			state = State.WAITING_BRIDGE
			_play_anim("idle")
			return
		if _waypoints.is_empty():
			_arrive_at_goal()
			return
	else:
		var nx: float = dx / dist
		var nz: float = dz / dist
		world_pos.x += nx * step
		world_pos.z += nz * step
		_update_facing(nx, nz)
	world_pos.y = _sample_ground_y(world_pos)


func _step_waiting_bridge(_dt: float) -> void:
	if _active_bridge == null:
		state = State.WALKING
		return
	if _active_bridge.request_crossing(guest_id, _bridge_dir):
		state = State.CROSSING_BRIDGE
		_play_anim("walk")


func _step_crossing_bridge(dt: float) -> void:
	if _active_bridge == null:
		state = State.WALKING
		return
	_active_bridge.request_crossing(guest_id, _bridge_dir)
	var dx: float = _bridge_target_exit.x - world_pos.x
	var dz: float = _bridge_target_exit.z - world_pos.z
	var dist: float = sqrt(dx * dx + dz * dz)
	var step: float = move_speed * dt

	if dist <= maxf(step, 0.25):
		world_pos.x = _bridge_target_exit.x
		world_pos.z = _bridge_target_exit.z
		world_pos.y = _sample_ground_y(world_pos)
		var finished_bridge: Bridge2D = _active_bridge
		var finished_dir: int = _bridge_dir
		_active_bridge.release_crossing(guest_id)
		_active_bridge = null
		_bridge_dir = 0
		crossings_completed += 1
		bridge_crossed.emit(guest_id, finished_bridge.id, finished_dir)
		if _waypoints.is_empty():
			_arrive_at_goal()
		else:
			state = State.WALKING
			_play_anim("walk")
		return

	var nx: float = dx / dist
	var nz: float = dz / dist
	world_pos.x += nx * step
	world_pos.z += nz * step
	_update_facing(nx, nz)

	# Clamp strictly inside safe bridge corridor & apply exact arch height!
	var clamped: Vector3 = _active_bridge.clamp_to_corridor(world_pos)
	var lxz: Vector2 = _active_bridge.world_to_local_xz(clamped)
	if absf(lxz.y) > _active_bridge.deck_width * 0.5:
		rail_clip_count += 1
	world_pos = clamped


func _arrive_at_goal() -> void:
	if not _target_facility_id.is_empty():
		state = State.USING_FACILITY
		_state_timer = _rng.randf_range(2.2, 4.5)
		if _target_facility_id.begins_with("main_onsen") or _target_facility_id.begins_with("private_bath"):
			_play_anim("soak")
		elif _target_facility_id.begins_with("food_stall") or _target_facility_id.begins_with("tea_house"):
			_play_anim("eat")
		else:
			_play_anim("happy")
	else:
		state = State.IDLE
		_state_timer = _rng.randf_range(1.2, 2.8)
		_play_anim("idle")


func _update_facing(dx: float, dz: float) -> void:
	if proj == null:
		return
	var screen_dx: float = dx * proj.basis_x.x + dz * proj.basis_x.z
	if absf(screen_dx) > 0.05:
		_facing_left = screen_dx < 0.0
		if anim_sprite != null:
			anim_sprite.flip_h = _facing_left


func _play_anim(anim_name: String) -> void:
	if anim_sprite == null or anim_sprite.sprite_frames == null:
		return
	var sn := StringName(anim_name)
	if not anim_sprite.sprite_frames.has_animation(sn):
		sn = &"idle" if anim_sprite.sprite_frames.has_animation(&"idle") else &"walk"
	if anim_sprite.animation != sn or not anim_sprite.is_playing():
		anim_sprite.play(sn)


func _sync_2d_transform() -> void:
	if proj == null:
		return
	# Ground projection for accurate Y-sorting!
	position = proj.world_ground_to_2d(world_pos.x, world_pos.z)
	if visual_root != null:
		visual_root.position = Vector2(0.0, proj.height_offset_y(world_pos.y))
	if contact_shadow != null:
		contact_shadow.position = Vector2(0.0, proj.height_offset_y(world_pos.y))


func _sample_ground_y(wp: Vector3) -> float:
	if _height_sampler.is_valid():
		return float(_height_sampler.call(wp))
	return 0.0


func _segment_crosses_river(a: Vector3, b: Vector3) -> bool:
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	for seg: Dictionary in _river_segments:
		var r0: Vector2 = seg["a"]
		var r1: Vector2 = seg["b"]
		if Geometry2D.segment_intersects_segment(a2, b2, r0, r1) != null:
			return true
	return false


static func _xz_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _get_shadow_texture() -> Texture2D:
	if _shared_shadow_tex != null:
		return _shared_shadow_tex
	var sz := 48
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := float(sz) * 0.5
	for y in range(sz):
		for x in range(sz):
			var dx := (float(x) + 0.5 - c) / c
			var dy := (float(y) + 0.5 - c) / c
			var r := sqrt(dx * dx + dy * dy)
			var a := clampf(1.0 - smoothstep(0.25, 1.0, r), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a))
	_shared_shadow_tex = ImageTexture.create_from_image(img)
	return _shared_shadow_tex
