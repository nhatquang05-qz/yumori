class_name MasterBridge3D
extends Node3D

## Unified Coordinate Arched Bridge (Reconstruction 03).
## CRITICAL FIX: Visual sprites (Rear, Deck, Front), 16-segment arched ConcavePolygonShape3D deck,
## 16-segment sloped guardrails, Entry/Exit markers, and walkable NavMesh corridor ALL share the
## EXACT SAME coordinate basis (Node3D rotated to Yaw = +45° matching the orthographic camera X axis,
## perpendicular to the (+0.707, 0, +0.707) river channel underneath)!
## Zero visual-vs-physics rotation mismatch and zero double-elevation!

enum BridgeStyle {
	WOOD = 0,
	RED = 1,
	STONE = 2,
}

const WAIT_OFFSET := 0.85
const MAX_QUEUE_DEPTH := 1.44
const SHOULDER_Z := 1.18
const ARCH_STEPS: int = 16
const AGENT_RADIUS_M: float = 0.50
const EDGE_SAFETY_MARGIN_M: float = 0.12
const NAV_CORRIDOR_HALF_W: float = 0.95
const CROSSING_LEASE_TIMEOUT_SEC: float = 8.0
const WAIT_TICKET_STALE_SEC: float = 0.65
const PROGRESS_STEP_M: float = 0.20

@export var concept_art := false
@export var bridge_style: BridgeStyle = BridgeStyle.WOOD
@export var bridge_texture_path: String = "" # Preserved for scene compatibility
@export_range(2.5, 8.0, 0.1) var span_length: float = 5.6
@export_range(1.4, 3.6, 0.1) var deck_width: float = 2.6
@export_range(0.15, 1.2, 0.05) var arch_height: float = 0.55
@export var artwork_width: float = 5.6
@export var isometric_yaw_deg: float = 45.0

var deck_body: StaticBody3D = null
var entry_marker: Marker3D = null
var exit_marker: Marker3D = null
var visuals_root: Node3D = null

## Single-lane oncoming-guest traffic control (prevents head-on crowding & rail clipping)
var _active_direction: int = 0 # +1 (West->East), -1 (East->West), 0 (idle)
var _active_crossers: Dictionary = {} # guest_id -> expire_sec (simulation time)
var _crosser_progress: Dictionary = {} # guest_id -> best local_x * active_direction
var _wait_queue: Dictionary = {} # guest_id -> { "dir": int, "seq": int, "last_seen_sec": float }
var _wait_seq: int = 0
var _sim_time_sec: float = 0.0
var _last_bridge_progress_sec: float = -100.0
var _yield_count: int = 0
var _debug_mesh: MeshInstance3D = null


func _ready() -> void:
	add_to_group("master_bridges_3d")
	# Guarantee unified coordinate frame: bridge physics, nav corridor, and visuals share isometric Yaw = +45°!
	if absf(rotation_degrees.y - isometric_yaw_deg) > 1.0:
		rotation_degrees.y = isometric_yaw_deg
	_build_markers()
	_build_bridge_visual()
	_build_bridge_physics()


func _process(delta: float) -> void:
	_sim_time_sec += minf(delta, 0.1)


func _exit_tree() -> void:
	_active_crossers.clear()
	_crosser_progress.clear()
	_wait_queue.clear()
	_active_direction = 0


func arch_point(t: float, z_local: float) -> Vector3:
	return Vector3((t - 0.5) * span_length, arch_height * sin(t * PI), z_local)


func get_end_world_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if entry_marker != null:
		out.append(entry_marker.global_position)
	else:
		out.append(to_global(arch_point(0.0, 0.0)))
	if exit_marker != null:
		out.append(exit_marker.global_position)
	else:
		out.append(to_global(arch_point(1.0, 0.0)))
	return out


func get_arch_collision_faces() -> PackedVector3Array:
	var triangles := PackedVector3Array()
	var half_w: float = deck_width * 0.5
	for i: int in range(ARCH_STEPS):
		var t0: float = float(i) / float(ARCH_STEPS)
		var t1: float = float(i + 1) / float(ARCH_STEPS)
		var a: Vector3 = arch_point(t0, -half_w)
		var b: Vector3 = arch_point(t1, -half_w)
		var c: Vector3 = arch_point(t1,  half_w)
		var d: Vector3 = arch_point(t0,  half_w)
		triangles.append_array([a, b, c, a, c, d])
	return triangles


func get_walkable_nav_faces() -> PackedVector3Array:
	## Flat corridor nav faces at y=0 aligned strictly along the bridge's centerline.
	## Wide enough (0.95m half-width -> 0.90m baked corridor after agent_radius=0.50) so diagonal Yaw=45
	## Recast voxelization NEVER pinches or breaks bridge connectivity; clamp_to_safe_corridor() keeps
	## walking feet strictly inside the narrow visual railings.
	var faces := PackedVector3Array()
	var half_l: float = span_length * 0.5 + 1.50
	var half_w: float = maxf(deck_width * 0.5, NAV_CORRIDOR_HALF_W)
	var a: Vector3 = global_transform * Vector3(-half_l, 0.0, -half_w)
	var b: Vector3 = global_transform * Vector3( half_l, 0.0, -half_w)
	var c: Vector3 = global_transform * Vector3( half_l, 0.0,  half_w)
	var d: Vector3 = global_transform * Vector3(-half_l, 0.0,  half_w)
	faces.append_array([a, b, c, a, c, d])
	return faces


func get_railing_nav_obstructions() -> Array[PackedVector3Array]:
	## Carves solid NavMesh barriers directly along the Rear (-Z) and Front (+Z) railings
	## so Recast NEVER shortcuts sideways through a bridge railing from the riverbanks!
	var polys: Array[PackedVector3Array] = []
	var half_x: float = span_length * 0.5 + 0.35
	var inner_z: float = maxf(deck_width * 0.5, NAV_CORRIDOR_HALF_W) + 0.05
	var outer_z: float = inner_z + 1.35
	for side: float in [-1.0, 1.0]:
		var z0: float = side * inner_z
		var z1: float = side * outer_z
		var poly := PackedVector3Array([
			global_transform * Vector3(-half_x, 0.0, z0),
			global_transform * Vector3( half_x, 0.0, z0),
			global_transform * Vector3( half_x, 0.0, z1),
			global_transform * Vector3(-half_x, 0.0, z1),
		])
		polys.append(poly)
	return polys


func get_safe_corridor_half_width(agent_radius: float = AGENT_RADIUS_M) -> float:
	## Effective walkable half-width after subtracting guest collision radius & rail safety margin.
	if concept_art:
		return maxf(0.0, deck_width * 0.5 - agent_radius - EDGE_SAFETY_MARGIN_M)
	return maxf(0.0, minf(NAV_CORRIDOR_HALF_W - agent_radius, 0.70 - EDGE_SAFETY_MARGIN_M))


func can_pass_head_on(agent_radius: float = AGENT_RADIUS_M) -> bool:
	return (get_safe_corridor_half_width(agent_radius) * 2.0) >= (agent_radius * 2.0 + EDGE_SAFETY_MARGIN_M * 2.0)


func request_crossing(guest_id: String, dir_sign: int, spacing_blocked: bool = false) -> bool:
	## Fair FIFO single-lane crossing control:
	## - Active crossers always renew and finish crossing.
	## - Each waiting guest holds at most one ticket (dir, monotonic seq, last_seen_sec).
	## - When an older opposite-direction waiter exists, newer same-direction arrivals do NOT cut in.
	## - When the bridge clears, the oldest waiting side goes first.
	if guest_id.is_empty() or dir_sign == 0:
		return true
	_prune_expired_crossers()
	_prune_stale_waiters()

	if _active_crossers.has(guest_id):
		_active_crossers[guest_id] = _sim_time_sec + CROSSING_LEASE_TIMEOUT_SEC
		_wait_queue.erase(guest_id)
		return true

	# Register or refresh single wait ticket for this guest (preserve FIFO seq if same direction)
	if _wait_queue.has(guest_id):
		var cur_t: Dictionary = _wait_queue[guest_id] as Dictionary
		if int(cur_t.get("dir", 0)) != dir_sign:
			_wait_seq += 1
			cur_t["dir"] = dir_sign
			cur_t["seq"] = _wait_seq
		cur_t["last_seen_sec"] = _sim_time_sec
		_wait_queue[guest_id] = cur_t
	else:
		_wait_seq += 1
		_wait_queue[guest_id] = {
			"dir": dir_sign,
			"seq": _wait_seq,
			"last_seen_sec": _sim_time_sec,
		}

	if spacing_blocked:
		return false

	var my_seq: int = int((_wait_queue[guest_id] as Dictionary).get("seq", _wait_seq))
	var head_on_ok: bool = can_pass_head_on()
	var has_older_opposite: bool = false
	var oldest_seq: int = 2147483647
	var oldest_dir: int = 0
	for w_gid: String in _wait_queue.keys():
		var wt: Dictionary = _wait_queue[w_gid] as Dictionary
		var w_seq: int = int(wt.get("seq", 0))
		var w_dir: int = int(wt.get("dir", 0))
		if w_seq < oldest_seq:
			oldest_seq = w_seq
			oldest_dir = w_dir
		if w_dir == -dir_sign and w_seq < my_seq:
			has_older_opposite = true

	var can_enter: bool = false
	if _active_crossers.is_empty():
		can_enter = head_on_ok or (oldest_dir == 0) or (oldest_dir == dir_sign) or (not has_older_opposite)
	elif head_on_ok:
		can_enter = true
	elif _active_direction == dir_sign and not has_older_opposite:
		can_enter = true

	if can_enter:
		_active_direction = dir_sign
		_active_crossers[guest_id] = _sim_time_sec + CROSSING_LEASE_TIMEOUT_SEC
		_last_bridge_progress_sec = _sim_time_sec
		_wait_queue.erase(guest_id)
		return true

	_yield_count += 1
	return false


func cancel_wait(guest_id: String) -> void:
	if guest_id.is_empty():
		return
	_wait_queue.erase(guest_id)


func report_crosser_progress(guest_id: String, world_pos: Vector3) -> void:
	if guest_id.is_empty() or not _active_crossers.has(guest_id) or _active_direction == 0:
		return
	var proj: float = to_local(world_pos).x * float(_active_direction)
	if not _crosser_progress.has(guest_id):
		_crosser_progress[guest_id] = proj
		_last_bridge_progress_sec = _sim_time_sec
	elif proj >= float(_crosser_progress[guest_id]) + PROGRESS_STEP_M:
		_crosser_progress[guest_id] = proj
		_last_bridge_progress_sec = _sim_time_sec


func has_recent_crossing_progress(window_sec: float = 2.0) -> bool:
	_prune_expired_crossers()
	if _active_crossers.is_empty():
		return false
	return (_sim_time_sec - _last_bridge_progress_sec) <= window_sec


func release_crossing(guest_id: String) -> void:
	if guest_id.is_empty():
		return
	_active_crossers.erase(guest_id)
	_crosser_progress.erase(guest_id)
	_wait_queue.erase(guest_id)
	if _active_crossers.is_empty():
		_active_direction = 0


func is_guest_crossing(guest_id: String) -> bool:
	_prune_expired_crossers()
	return _active_crossers.has(guest_id)


func get_active_direction() -> int:
	_prune_expired_crossers()
	return _active_direction


func get_active_crosser_count() -> int:
	_prune_expired_crossers()
	return _active_crossers.size()


func get_wait_queue_size() -> int:
	_prune_stale_waiters()
	return _wait_queue.size()


func get_yield_count() -> int:
	return _yield_count


func contains_wait_position(local: Vector3) -> bool:
	# Cover every queue slot and the path between the gate and shoulder.
	return absf(local.x) <= span_length * 0.5 + WAIT_OFFSET + MAX_QUEUE_DEPTH + 0.05 and absf(local.z) <= maxf(1.25, SHOULDER_Z)


func get_wait_world_position(dir_sign: int, guest_id: String = "") -> Vector3:
	var slot_idx: int = 0
	if not guest_id.is_empty() and _wait_queue.has(guest_id):
		var my_seq: int = int((_wait_queue[guest_id] as Dictionary).get("seq", 0))
		for w_gid: String in _wait_queue.keys():
			var wt: Dictionary = _wait_queue[w_gid] as Dictionary
			if int(wt.get("dir", 0)) == dir_sign and int(wt.get("seq", 0)) < my_seq:
				slot_idx += 1
	var step_back: float = minf(float(slot_idx) * 0.72, MAX_QUEUE_DEPTH)
	var x_wait: float = -(span_length * 0.5 + WAIT_OFFSET + step_back) if dir_sign > 0 else (span_length * 0.5 + WAIT_OFFSET + step_back)
	return to_global(Vector3(x_wait, 0.0, -dir_sign * SHOULDER_Z if concept_art else 0.0))


func clamp_to_safe_corridor(world_pos: Vector3) -> Vector3:
	var loc: Vector3 = to_local(world_pos)
	if concept_art:
		# Taper the approach before the first post. Outside the posts, allow turning out.
		var approach := absf(loc.x) - span_length * 0.5
		if approach > 1.2:
			return world_pos
		var limit := get_safe_corridor_half_width() + maxf(approach - AGENT_RADIUS_M, 0.0) * 1.8
		loc.z = clampf(loc.z, -limit, limit)
		return to_global(loc)
	if absf(loc.x) > span_length * 0.52:
		return world_pos
	var max_z: float = maxf(get_safe_corridor_half_width() - 0.03, 0.0)
	if absf(loc.z) > max_z:
		loc.z = clampf(loc.z, -max_z, max_z)
		return to_global(loc)
	return world_pos


func set_debug_overlay(enabled: bool) -> void:
	if not enabled:
		if _debug_mesh != null and is_instance_valid(_debug_mesh):
			_debug_mesh.visible = false
		return
	if _debug_mesh == null or not is_instance_valid(_debug_mesh):
		_debug_mesh = MeshInstance3D.new()
		_debug_mesh.name = "BridgeDebugOverlay"
		var im := ImmediateMesh.new()
		var dmat := StandardMaterial3D.new()
		dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dmat.vertex_color_use_as_albedo = true
		dmat.no_depth_test = true
		_debug_mesh.mesh = im
		_debug_mesh.material_override = dmat
		add_child(_debug_mesh)
		var safe_z: float = get_safe_corridor_half_width()
		im.surface_begin(Mesh.PRIMITIVE_LINES)
		for i: int in range(ARCH_STEPS):
			var t0: float = float(i) / float(ARCH_STEPS)
			var t1: float = float(i + 1) / float(ARCH_STEPS)
			# Cyan centerline foot curve
			im.surface_set_color(Color.CYAN)
			im.surface_add_vertex(arch_point(t0, 0.0))
			im.surface_add_vertex(arch_point(t1, 0.0))
			# Green safe corridor limits
			for sz: float in [-safe_z, safe_z]:
				im.surface_set_color(Color.LIME)
				im.surface_add_vertex(arch_point(t0, sz))
				im.surface_add_vertex(arch_point(t1, sz))
			# Red Rear/Front rail limits
			var edge := deck_width * 0.5 if concept_art else 0.70
			for rz: float in [-edge, edge]:
				im.surface_set_color(Color.RED)
				im.surface_add_vertex(arch_point(t0, rz))
				im.surface_add_vertex(arch_point(t1, rz))
		im.surface_end()
	_debug_mesh.visible = true


func _prune_expired_crossers() -> void:
	var stale: Array[String] = []
	for gid: String in _active_crossers.keys():
		if float(_active_crossers[gid]) <= _sim_time_sec:
			stale.append(gid)
	for gid: String in stale:
		_active_crossers.erase(gid)
		_crosser_progress.erase(gid)
	if _active_crossers.is_empty():
		_active_direction = 0


func _prune_stale_waiters() -> void:
	var stale: Array[String] = []
	for gid: String in _wait_queue.keys():
		var wt: Dictionary = _wait_queue[gid] as Dictionary
		if (_sim_time_sec - float(wt.get("last_seen_sec", -10.0))) > WAIT_TICKET_STALE_SEC:
			stale.append(gid)
	for gid: String in stale:
		_wait_queue.erase(gid)


func get_deck_elevation_at(world_pos: Vector3) -> float:
	## Exact piecewise-linear elevation matching the 16-segment ConcavePolygonShape3D collider (single elevation!).
	var local: Vector3 = to_local(world_pos)
	if absf(local.z) > deck_width * (0.5 if concept_art else 0.55) or absf(local.x) > span_length * 0.5 + 0.005:
		return -1.0
	var f_idx: float = clampf(local.x / span_length + 0.5, 0.0, 1.0) * float(ARCH_STEPS)
	var i: int = mini(floori(f_idx), ARCH_STEPS - 1)
	var frac: float = f_idx - float(i)
	var y0: float = arch_point(float(i) / float(ARCH_STEPS), 0.0).y
	var y1: float = arch_point(float(i + 1) / float(ARCH_STEPS), 0.0).y
	local.y = lerpf(y0, y1, frac)
	return to_global(local).y


func _build_markers() -> void:
	entry_marker = get_node_or_null("Entry") as Marker3D
	if entry_marker == null:
		entry_marker = Marker3D.new()
		entry_marker.name = "Entry"
		add_child(entry_marker)
	entry_marker.position = arch_point(0.0, 0.0)

	exit_marker = get_node_or_null("Exit") as Marker3D
	if exit_marker == null:
		exit_marker = Marker3D.new()
		exit_marker.name = "Exit"
		add_child(exit_marker)
	exit_marker.position = arch_point(1.0, 0.0)


func _resolve_style_paths() -> Dictionary:
	match bridge_style:
		BridgeStyle.RED:
			return {
				"rail": "res://yumori_expansion/art/red_rail.png",
				"deck": "res://yumori_expansion/art/red_deck.png",
			}
		BridgeStyle.STONE:
			return {
				"rail": "res://yumori_expansion/art/stone_rail.png",
				"deck": "res://yumori_expansion/art/stone_deck.png",
			}
		_:
			return {
				"rail": "res://yumori_expansion/art/wood_rail.png",
				"deck": "res://yumori_expansion/art/wood_deck.png",
			}


func _build_bridge_visual() -> void:
	if visuals_root != null:
		return
	visuals_root = Node3D.new()
	visuals_root.name = "BridgeVisuals"
	# ZERO extra rotation! Bridge node is already at isometric Yaw = +45° so visuals == physics == NavMesh!
	visuals_root.rotation_degrees = Vector3.ZERO
	add_child(visuals_root)

	if concept_art:
		_build_concept_deck()
		return

	var paths: Dictionary = _resolve_style_paths()
	var rail_tex: Texture2D = load(str(paths["rail"])) as Texture2D if ResourceLoader.exists(str(paths["rail"])) else null
	var deck_tex: Texture2D = load(str(paths["deck"])) as Texture2D if ResourceLoader.exists(str(paths["deck"])) else null
	if rail_tex == null or deck_tex == null:
		return

	var scale_ratio: float = artwork_width / 5.6
	# Calibrated under -35.264 deg isometric pitch:
	# - Rear railing at z=-0.70 stays cleanly BEHIND crossing animals via hardware Z-buffer
	# - Deck at z=-0.10, y=0.38 sits directly beneath animals' feet as they follow y=0..0.55..0 arch
	# - Front railing at z=+0.70 frames animals naturally in foreground (animals constrained to |z|<=0.44!)
	var rear := _make_bridge_sprite("Rear", rail_tex, 0.0144 * scale_ratio, Vector3(-0.14 * scale_ratio, 0.44 * scale_ratio, -0.70 * scale_ratio))
	visuals_root.add_child(rear)

	var deck := _make_bridge_sprite("Deck", deck_tex, 0.0148 * scale_ratio, Vector3(0.0, 0.38 * scale_ratio, -0.10 * scale_ratio))
	visuals_root.add_child(deck)

	var front := _make_bridge_sprite("Front", rail_tex, 0.0144 * scale_ratio, Vector3(0.14 * scale_ratio, 0.78 * scale_ratio, 0.70 * scale_ratio))
	visuals_root.add_child(front)


func _make_bridge_sprite(node_name: String, tex: Texture2D, px_size: float, local_pos: Vector3) -> Sprite3D:
	var sp := Sprite3D.new()
	sp.name = node_name
	sp.texture = tex
	sp.pixel_size = px_size
	sp.position = local_pos
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sp.alpha_scissor_threshold = 0.42
	sp.render_priority = 0
	sp.shaded = true
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return sp


func _build_bridge_physics() -> void:
	if deck_body != null:
		return
	deck_body = StaticBody3D.new()
	deck_body.name = "BridgePhysicsBody"
	add_child(deck_body)

	# 1. Exact 16-segment arched walkable deck collider (matches arch.gd & get_deck_elevation_at)
	var deck_col := CollisionShape3D.new()
	deck_col.name = "ArchDeckCollision"
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(get_arch_collision_faces())
	deck_col.shape = concave
	deck_body.add_child(deck_col)

	# 2. Sloped 16-segment guardrails along both sides following the arch curve
	var half_w: float = deck_width * 0.5
	for side: float in [-1.0, 1.0]:
		var side_name: String = "Back" if side < 0.0 else "Front"
		for i: int in range(ARCH_STEPS):
			var a: Vector3 = arch_point(float(i) / float(ARCH_STEPS), side * (half_w + 0.07))
			var b: Vector3 = arch_point(float(i + 1) / float(ARCH_STEPS), side * (half_w + 0.07))
			var rail := CollisionShape3D.new()
			rail.name = "Railing_%s_%d" % [side_name, i]
			var shape := BoxShape3D.new()
			shape.size = Vector3(a.distance_to(b) + 0.02, 0.88, 0.14)
			rail.shape = shape
			rail.position = (a + b) * 0.5 + Vector3.UP * 0.44
			rail.rotation.z = atan2(b.y - a.y, b.x - a.x)
			deck_body.add_child(rail)


func _build_concept_deck() -> void:
	# Register the painted trapezoid to the same triangles used by the deck collider.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for vertex in get_arch_collision_faces():
		var t := vertex.x / span_length + 0.5
		var v := vertex.z / deck_width + 0.5
		var u := lerpf(lerpf(0.17, 0.83, t), lerpf(0.10, 0.90, t), v)
		var row := lerpf(0.27, 0.86, v) - 0.115 * sin(PI * t)
		surface.set_uv(Vector2(u, row))
		surface.set_normal(Vector3.UP)
		surface.add_vertex(vertex)
	var deck := MeshInstance3D.new()
	deck.name = "Deck"
	deck.mesh = surface.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = ConceptArt.texture("bridge/bridge_wood_deck")
	deck.material_override = mat
	visuals_root.add_child(deck)
	var rear := ConceptArt.card(visuals_root, "bridge/bridge_rail_far", span_length / 0.695, Vector3(0, 0, -deck_width * 0.5), Vector2(0.5, 0.436))
	var front := ConceptArt.card(visuals_root, "bridge/bridge_rail_near", span_length / 0.79, Vector3(0, 0, deck_width * 0.5), Vector2(0.5, 0.91))
	rear.scale.y = 0.66
	front.scale.y = 0.66
	for side: float in [-1.0, 1.0]:
		var end := Vector3(side * span_length * 0.5, 0.05, 0)
		var stone := ConceptArt.card(visuals_root, "bridge/bridge_abutments", deck_width / 0.235, end, Vector2(0.5, 0.62))
		stone.position.z = deck_width * 0.45
		stone.position.y = 0.32
		stone.scale = Vector3(0.56, 0.31, 1)
