class_name MasterRiver3D
extends Node3D

## Unified Single-Source Mountain River System (Reconstruction 03).
## One spline + variable width profile drives:
##  1. Flowing water surface mesh (serene hand-painted mountain teal, zero neon)
##  2. Recessed mossy stone & pebble riverbank shoulders + decorative shoreline rock clusters
##  3. Waterfall plunge basin foam & splash mist at river head
##  4. Non-walkable StaticBody3D river collision & NavigationMesh exclusion polygons
##  5. Terrain layout mask riverbank channel data
## A2 bridge stations retain the original profile tangents.

const RIVER_SHADER_PATH: String = "res://shaders/master_world/master_river_flow.gdshader"
const BANK_TEX_PATH: String = "res://yumori_expansion/art/bank.png"
const MOSS_ROCKS_PATH: String = "res://assets/master_world/nature/moss_rocks.png"

## Waypoints flowing from North Waterfall Plunge Basin -> North Stone Bridge (5.0, -9.2)
## -> Center Wood Bridge (5.6, 4.6) -> SE Red Bridge (8.2, 10.2) -> Southern Valley Outflow.
## Notice at each bridge crossing the tangent is (+0.707, 0, +0.707), EXACTLY 90 deg to Yaw=+45 bridges!
@export var concept_art := false
@export var river_waypoints: PackedVector3Array = PackedVector3Array([
	Vector3(0.4, 0.04, -17.2),
	Vector3(1.6, 0.04, -13.6),
	Vector3(3.5, 0.04, -10.7),
	Vector3(5.0, 0.04, -9.2),
	Vector3(6.5, 0.04, -7.7),
	Vector3(6.2, 0.04, -1.6),
	Vector3(4.1, 0.04, 3.1),
	Vector3(5.6, 0.04, 4.6),
	Vector3(7.0, 0.04, 6.0),
	Vector3(6.8, 0.04, 8.8),
	Vector3(8.2, 0.04, 10.2),
	Vector3(9.8, 0.04, 11.8),
	Vector3(13.2, 0.04, 17.5),
	Vector3(18.5, 0.04, 27.0),
])
@export_range(1.5, 6.0, 0.1) var river_width: float = 3.1
@export_range(0.2, 3.0, 0.1) var flow_speed: float = 0.92

var river_mesh_instance: MeshInstance3D = null
var river_collision_body: StaticBody3D = null
var _plunge_mist: CPUParticles3D = null
var _bank_props_root: Node3D = null
var bank_height: Callable
var bank_return := Vector3.INF
var bank_contact: Callable


func _ready() -> void:
	build_river_mesh()


func get_width_at_fraction(t: float) -> float:
	## Natural mountain stream width profile:
	## Wider plunge basin near North waterfall (t ~ 0.08..0.16), narrower under bridges, widening downstream.
	var basin_boost: float = exp(-pow((t - 0.11) / 0.06, 2.0)) * 0.95
	var downstream_widen: float = smoothstep(0.68, 1.0, t) * 0.65
	var organic_var: float = sin(t * TAU * 2.5) * 0.18
	return clampf(river_width + basin_boost + downstream_widen + organic_var, 2.2, 4.6)


var profile: Array = []
var _samples: Array[Dictionary] = []


func _exit_tree() -> void:
	_samples.clear()


func _sample_profile() -> void:
	# Resample each original span separately to preserve exact bridge stations.
	var distance := 0.0
	var phase := 0.0
	for i in range(profile.size() - 1):
		var a := maxi(0, i - 1)
		var b := mini(profile.size() - 1, i + 2)
		var curve := Curve3D.new()
		curve.bake_interval = 0.04
		for j in 49:
			curve.add_point(_catmull_rom(river_waypoints[a], river_waypoints[i],
				river_waypoints[i+1], river_waypoints[b], j / 48.0))
		var length := curve.get_baked_length()
		var count := maxi(1, roundi(length / 0.25))
		for j in range(count + int(i == profile.size() - 2)):
			var t := float(j) / count
			var pos := curve.sample_baked(length * t)
			var width := cubic_interpolate(profile[i][2], profile[i+1][2], profile[a][2], profile[b][2], t)
			var flow := cubic_interpolate(profile[i][3], profile[i+1][3], profile[a][3], profile[b][3], t)
			var tangent := curve.sample_baked(length*t + 0.02) - curve.sample_baked(length*t - 0.02)
			if j == 0:
				pos = river_waypoints[i]
				tangent = river_waypoints[i+1] - river_waypoints[a]
			tangent = tangent.normalized()
			if not _samples.is_empty():
				var ds := pos.distance_to(_samples.back().pos)
				distance += ds
				phase += ds / maxf(0.1, (flow + _samples.back().flow) * 0.5)
			_samples.append({"pos":pos, "world_pos":to_global(pos), "tangent":tangent,
				"right":tangent.cross(Vector3.UP), "width":width, "dist":distance,
				"phase":phase, "flow":flow})
	for sample in _samples:
		sample.t = sample.dist / distance


func get_dense_river_samples(subdivisions: int = 6) -> Array[Dictionary]:
	if not profile.is_empty():
		if _samples.is_empty():
			_sample_profile()
		return _samples
	## Single source of truth for river centerline, tangent, right vector, and natural width.
	var out: Array[Dictionary] = []
	if river_waypoints.size() < 2:
		return out
	var dense: PackedVector3Array = _sample_smooth_path(river_waypoints, subdivisions)
	var count: int = dense.size()
	var total_len: float = 0.0
	for i: int in range(count):
		if i > 0:
			total_len += dense[i].distance_to(dense[i - 1])
		var p_prev: Vector3 = dense[maxi(i - 1, 0)]
		var p_next: Vector3 = dense[mini(i + 1, count - 1)]
		var tangent: Vector3 = p_next - p_prev
		tangent.y = 0.0
		tangent = tangent.normalized() if tangent.length_squared() > 0.00001 else Vector3(0.0, 0.0, 1.0)
		var right: Vector3 = Vector3(-tangent.z, 0.0, tangent.x).normalized()
		var frac: float = float(i) / float(maxi(count - 1, 1))
		out.append({
			"pos": dense[i],
			"world_pos": global_transform * dense[i],
			"tangent": tangent,
			"right": right,
			"width": get_width_at_fraction(frac),
			"dist": total_len,
			"t": frac,
		})
	return out


func build_river_mesh() -> void:
	_samples.clear()
	var samples: Array[Dictionary] = get_dense_river_samples(10)
	var count: int = samples.size()
	if count < 2:
		return

	if river_mesh_instance == null:
		river_mesh_instance = MeshInstance3D.new()
		river_mesh_instance.name = "RiverSurface"
		add_child(river_mesh_instance)

	# Build clean continuous flowing mountain stream surface directly over the opaque
	# terrain shader's wet pebble & mossy earth embankment (no second transparent bank mesh to cause alpha sorting overlap!).
	var st_water := SurfaceTool.new()
	st_water.begin(Mesh.PRIMITIVE_TRIANGLES)

	var left_w := PackedVector3Array()
	var right_w := PackedVector3Array()

	for s: Dictionary in samples:
		var p: Vector3 = s["pos"]
		var r: Vector3 = s["right"]
		var hw: float = float(s["width"]) * 0.5
		left_w.append(Vector3(p.x - r.x * hw, 0.025, p.z - r.z * hw))
		right_w.append(Vector3(p.x + r.x * hw, 0.025, p.z + r.z * hw))

	for i: int in range(count - 1):
		var v0: float = float(samples[i]["dist"]) * 0.16
		var v1: float = float(samples[i + 1]["dist"]) * 0.16
		_add_quad(st_water, left_w[i], right_w[i], right_w[i + 1], left_w[i + 1], v0, v1,
			_current(samples[i]), _current(samples[i+1]))

	river_mesh_instance.mesh = st_water.commit()
	river_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if concept_art or ResourceLoader.exists(RIVER_SHADER_PATH):
		var mat := ShaderMaterial.new()
		if concept_art:
			mat.shader = preload("res://shaders/master_world/concept_stream.gdshader")
			mat.set_shader_parameter("bed", ConceptArt.texture("terrain/stream_bed"))
			mat.set_shader_parameter("glints", ConceptArt.texture("terrain/stream_glints"))
		else:
			mat.shader = load(RIVER_SHADER_PATH) as Shader
		mat.render_priority = -2 if concept_art else 0
		mat.set_shader_parameter("flow_speed", flow_speed)
		river_mesh_instance.material_override = mat

	_build_waterfall_plunge_mist()


func build_shoreline_rocks_and_collision(bridge_centers: Array[Vector3], clearance_radius: float = 3.6, extended: bool = false, mill_axle: Node3D = null) -> void:
	## Places hand-painted riverbank stones & builds StaticBody3D water barrier strictly away from bridges.
	if _bank_props_root != null and is_instance_valid(_bank_props_root):
		_bank_props_root.queue_free()
	_bank_props_root = Node3D.new()
	_bank_props_root.name = "RiverShorelineRocks"
	add_child(_bank_props_root)

	if river_collision_body != null and is_instance_valid(river_collision_body):
		river_collision_body.queue_free()
	river_collision_body = StaticBody3D.new()
	river_collision_body.name = "RiverWaterCollision"
	add_child(river_collision_body)

	var samples: Array[Dictionary] = get_dense_river_samples(3)
	var bank_tex: Texture2D = ConceptArt.texture("water/bank_fern") if concept_art else ConceptArt.optional_texture(BANK_TEX_PATH)
	var rock_tex: Texture2D = ConceptArt.texture("terrain/moss_rock") if concept_art else ConceptArt.optional_texture(MOSS_ROCKS_PATH)

	var continuous_banks := extended and concept_art
	if continuous_banks:
		_build_concept_banks(bridge_centers, mill_axle)

	for i: int in range(samples.size() - 1):
		var s: Dictionary = samples[i]
		var wp: Vector3 = (s.world_pos + samples[i+1].world_pos) * 0.5
		if not extended and (absf(wp.x) > 21.0 or absf(wp.z) > 20.0):
			continue

		var near_bridge: bool = false
		for bc: Vector3 in bridge_centers:
			if Vector2(wp.x - bc.x, wp.z - bc.z).length() < clearance_radius:
				near_bridge = true
				break
		if near_bridge:
			continue

		# River water physics collision segment (prevents walking into water)
		var s_next: Dictionary = samples[i + 1]
		var p0: Vector3 = s["pos"]
		var p1: Vector3 = s_next["pos"]
		var seg_len: float = p0.distance_to(p1)
		if seg_len > 0.001:
			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(float(s["width"]) * 0.88, 1.4, seg_len + 0.1)
			col.shape = box
			col.position = (p0 + p1) * 0.5 + Vector3(0.0, 0.4, 0.0)
			var tang: Vector3 = (p1 - p0).normalized()
			col.rotation.y = atan2(tang.x, tang.z)
			river_collision_body.add_child(col)

		# Place natural hand-painted riverbank rocks along alternating banks every 3 samples
		if not continuous_banks and i % 3 == 0 and (bank_tex != null or rock_tex != null):
			var r_vec: Vector3 = s["right"]
			var hw: float = float(s["width"]) * 0.5 + 0.42
			var side: float = -1.0 if ((i / 3) % 2 == 0) else 1.0
			if extended and sin(i * 0.43) < 0.0:
				side *= -1.0
			var rock_pos: Vector3 = (s["pos"] as Vector3) + r_vec * (side * hw)
			var sp := Sprite3D.new()
			sp.texture = bank_tex if (bank_tex != null and (i % 6 == 0)) else rock_tex
			sp.pixel_size = 0.0052 if sp.texture == bank_tex else 0.0038
			if extended:
				sp.pixel_size = (1.35 + 0.42 * sin(i * 1.72)) / sp.texture.get_width()
			sp.position = Vector3(rock_pos.x, 0.36, rock_pos.z)
			sp.rotation_degrees = Vector3(0.0, 45.0, 0.0)
			sp.flip_h = side > 0.0
			sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			sp.alpha_scissor_threshold = 0.42
			sp.render_priority = 0
			sp.shaded = true
			sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_bank_props_root.add_child(sp)

			# Subtle collision foam ripple where stream current hits shoreline boulders (WORLD.md)
			if i % 6 == 0:
				var foam := _create_rock_collision_foam(Vector3(rock_pos.x - r_vec.x * side * 0.35, 0.075, rock_pos.z - r_vec.z * side * 0.35))
				_bank_props_root.add_child(foam)


func _separate_bank_card(pos: Vector3, axis: Vector3, depths: Array[float]) -> Vector3:
	# Only adjacent cards can overlap. Each occupied plane rules out one slot.
	var depth := pos.dot(axis)
	for attempt in depths.size() + 1:
		var free := true
		for other in depths:
			if absf(depth - other) < 0.022:
				free = false
				break
		if free:
			break
		depth += 0.047
	return pos + axis * (depth - pos.dot(axis))


# A2 foam belongs to the stream, independent of the decoration RNG. Surveyed
# stations (metres along the centreline, lateral and downstream offsets)
# retain the original twelve emitters and the two current directions.
const FOAM_STATIONS := [
	Vector3(3.176,-1.18095,0.08952), Vector3(10.767,-0.90465,0.39950),
	Vector3(26.325,-0.60571,0.38099), Vector3(38.886,-0.71286,0.36107),
	Vector3(48.514,-0.81544,0.41485), Vector3(71.393,-0.85530,0.38527),
	Vector3(89.604,-1.12009,0.20511), Vector3(2.186,1.15746,0.36342),
	Vector3(30.627,1.18331,0.39932), Vector3(55.108,0.57434,0.42477),
	Vector3(79.771,0.82302,0.45406), Vector3(100.241,0.99135,0.43099)
]


func _build_bank_foam(samples: Array[Dictionary]) -> void:
	var water := river_mesh_instance.material_override as ShaderMaterial
	var distances := PackedFloat32Array()
	for sample in samples:
		distances.append(sample.dist)
	for station: Vector3 in FOAM_STATIONS:
		var i := mini(distances.bsearch(station.x), samples.size()-1)
		if i > 0 and station.x - distances[i-1] < distances[i] - station.x:
			i -= 1
		var s := samples[i]
		var foam: Vector3 = s.pos + s.right * station.y + s.tangent * station.z
		_bank_props_root.add_child(_create_rock_collision_foam(foam + Vector3.UP * 0.04))
		if water and (station == FOAM_STATIONS[0] or station == FOAM_STATIONS[6]):
			var spot := to_global(foam - s.tangent * 0.42 - s.right * 0.04)
			var axis := (global_basis * (s.tangent as Vector3)).normalized()
			water.set_shader_parameter("eddy_a" if station == FOAM_STATIONS[0] else "eddy_b",
				Vector4(spot.x,spot.z,axis.x,axis.z))


const BANK_WIDTHS := {
	"moss_pair": 1.42, "slate": 1.20, "root_rock": 1.38, "pebbles": 1.04,
	"driftwood": 1.12, "buttercup": 0.81, "iris": 0.86, "fern": 0.90,
}
const BANK_ROCKS := ["root_rock", "moss_pair", "sandstone", "slate", "fern_ledge"]
const BANK_LOW := ["river_grass", "white_blossom", "fern", "horsetail", "moss_cushion"]
const BANK_BAR := ["petal_sand", "pebbles", "sandstone", "cattails", "river_grass"]
const BANK_ACCENTS := ["driftwood", "maple_twigs", "iris", "buttercup", "marigold", "hydrangea"]
const BANK_FLOWERS := ["iris", "buttercup", "marigold", "hydrangea"]


class BankHistory:
	var stations := {}
	var supports := {}
	var recent: Array[Array] = []
	var last_flower := -INF
	var depths: Array[float] = []
	var opposite := {}

	func allows(key: String, distance: float, group: Array, upstream: bool) -> bool:
		if distance - stations.get(key, -INF) < 8.5:
			return false
		if upstream and key == "root_rock" and stations.has(key):
			return false
		if key in BANK_FLOWERS and distance - last_flower < 10.0:
			return false
		for other in group:
			if key == other or (key in BANK_ROCKS and other in BANK_ROCKS):
				return false
			for previous in recent:
				if key in previous and other in previous:
					return false
		return true

	# Try every eligible motif once, starting at a seeded offset. Opposite
	# banks compare centreline stations because their edge lengths differ.
	func pick(pool: Array, start: int, distance: float, center: float,
			group: Array, upstream: bool, reserved: String) -> String:
		for offset in pool.size():
			var key: String = pool[(start + offset) % pool.size()]
			if key == reserved or not allows(key, distance, group, upstream):
				continue
			if opposite.has(key) and opposite[key].any(func(d: float): return absf(d - center) < 2.6):
				continue
			return key
		return ""

	func record(key: String, distance: float, pos: Vector3, depth: float) -> void:
		stations[key] = distance
		supports[key] = pos
		depths.append(depth)
		if depths.size() > 8:
			depths.pop_front()
		if key in BANK_FLOWERS:
			last_flower = distance


func _bank_pool(head: bool, near_mill: bool, turn: float, member: int, roll: float) -> Array:
	if near_mill:
		return ["white_blossom", "river_grass", "horsetail"] if member == 0 else BANK_LOW
	if member > 0:
		return BANK_ACCENTS if roll < 0.28 else BANK_LOW if roll < 0.76 else BANK_BAR
	if head or turn < -0.14:
		return BANK_ROCKS
	if turn > 0.12:
		return BANK_BAR
	if roll < 0.26:
		return BANK_ACCENTS
	return BANK_BAR if roll < 0.65 else BANK_LOW


func _bank_ground(pos: Vector3) -> float:
	if not bank_height.is_valid():
		return pos.y
	var world := to_global(pos)
	world.y = bank_height.call(world)
	return to_local(world).y


func _bank_clear(pos: Vector3, tangent: Vector3, bridges: Array[Vector3]) -> bool:
	for bridge in bridges:
		var delta := (to_global(pos) - bridge).slide(Vector3.UP)
		if delta.length() < 1.55 or (delta.length() < 3.0 and absf(delta.dot(global_basis * tangent)) < 1.04):
			return false
	return true


# Slide the painted base landward in its own plane, preserving depth separation.
# Return the lateral shift and scale. A zero scale rejects the site.
func _fit_bank_base(pos: Vector3, anchor: Vector3, normal: Vector3, axis: Vector3, radius: float) -> Vector2:
	var across := normal.dot(axis)
	var inland := (pos - anchor).dot(normal)
	if inland < -0.001:
		return Vector2.ZERO
	var room := maxf(0.0, inland) / absf(across) if absf(across) > 0.001 else INF
	for scale_factor: float in [1.0, 0.82, 0.66, 0.50]:
		var half_base := radius * scale_factor
		var shift := signf(across) * maxf(0.0, half_base - room)
		var center := pos + axis * shift
		var y := _bank_ground(center)
		var left := _bank_ground(center - axis * half_base)
		var right := _bank_ground(center + axis * half_base)
		if maxf(absf(left - y), absf(right - y)) <= 0.08:
			return Vector2(shift, scale_factor)
	return Vector2.ZERO


func _build_concept_banks(bridges: Array[Vector3], mill_axle: Node3D) -> void:
	var samples := get_dense_river_samples(10)
	_build_bank_foam(samples)
	var accents := preload("res://assets/concept_a/bank105/bank_batch_105.gd").new()
	var rng := RandomNumberGenerator.new()
	var batches := {}
	var paths := {}
	var aspects := {}
	for kind: String in BANK_WIDTHS:
		var path := "water/bank_fern" if kind == "fern" else "a22/bank_" + kind
		paths[kind] = path
		batches[path] = []
		var tex := ConceptArt.texture(path)
		aspects[kind] = float(tex.get_height()) / tex.get_width()
	var facing := Basis(Vector3.UP, PI / 4.0)
	var mill := to_local(mill_axle.global_position) if mill_axle else Vector3.ZERO
	var opposite := {}
	for side: float in [-1.0, 1.0]:
		rng.seed = 214 if side < 0 else 773
		var history := BankHistory.new()
		if side > 0:
			history.opposite = opposite
		# Both banks have their own arc length, especially around the outside of bends.
		var edge := PackedVector3Array()
		var distances := PackedFloat32Array()
		var length := 0.0
		for sample in samples:
			var point: Vector3 = sample.pos + sample.right * side * sample.width * 0.5
			if not edge.is_empty():
				length += edge[-1].distance_to(point)
			edge.append(point)
			distances.append(length)
		var station := 0.41 if side < 0 else 1.08
		while station < length:
			var group := []
			var roll := rng.randf()
			var count := int(roll >= 0.045) + int(roll >= 0.23) + int(roll >= 0.82)
			for member in count:
				if station >= length:
					break
				var i := clampi(distances.bsearch(station), 1, samples.size()-1)
				var blend := inverse_lerp(distances[i-1], distances[i], station)
				var anchor := edge[i-1].lerp(edge[i], blend)
				var sample := samples[i]
				var normal: Vector3 = sample.right * side
				var turn: Vector3 = samples[mini(i+4,samples.size()-1)].tangent - samples[maxi(i-4,0)].tangent
				var near_mill := mill_axle != null and anchor.distance_to(mill) < 2.65 and absf((anchor - mill).dot(facing.x)) < 1.45
				var upstream := mill_axle != null and (anchor - mill).dot(facing.z) < 2.8
				var at_return := anchor.distance_to(bank_return) < 1.05
				var at_wheel := near_mill and absf((anchor - mill).dot(facing.z) - 0.96) < 0.94
				var pool := _bank_pool(sample.dist < 5.0, near_mill, turn.dot(normal), member, rng.randf())
				if at_return:
					pool = ["fern_ledge"]
				elif at_wheel:
					pool = ["moss_cushion"]
				var start := rng.randi_range(0, pool.size()-1)
				# Reserve the low moss at the wheel and the fern at the return.
				var reserved := ""
				if upstream and not at_wheel and not at_return:
					reserved = "moss_cushion" if side < 0 else "fern_ledge"
				var kind := history.pick(pool, start, station, sample.dist, group, upstream, reserved)
				if kind.is_empty() or not _bank_clear(anchor, sample.tangent, bridges):
					break
				var width: float = BANK_WIDTHS[kind] if paths.has(kind) else accents.entries[kind].width_m
				var low := kind in BANK_LOW or kind in BANK_FLOWERS
				var pos := anchor + normal * (rng.randf_range(0.16,0.37) if low else rng.randf_range(0.065,0.20))
				if at_return:
					pos = bank_return
					width = 0.70
				elif at_wheel:
					pos = mill + facing * Vector3(0.45, 0, 0.94)
					width = 0.92
				elif near_mill:
					var offset := facing.inverse() * (pos - mill)
					var weight := smoothstep(-1.15,-0.32,offset.z) * (1.0 - smoothstep(0.95,2.45,offset.z))
					width *= 1.0 - 0.28 * weight
					pos += facing.x * (0.27 - offset.x) * weight
				elif _bank_ground(pos) > 0.05 and _bank_ground(anchor) < 0.05:
					# A narrow strip below the high court can still support small plants.
					pos = anchor
					width = minf(width, 0.70)
				pos = _separate_bank_card(pos, facing.z, history.depths)
				var spacing_width := width
				if not near_mill and not at_return:
					var radius := width * (0.32 if low else 0.42)
					var fit := _fit_bank_base(pos, anchor, normal, facing.x, radius)
					if fit == Vector2.ZERO:
						break
					pos += facing.x * fit.x
					width *= fit.y
				else:
					# Keep the hand-placed wheel and wall accents on their own ledges.
					var half_base := facing.x * width * 0.32
					var foot := _bank_ground(pos)
					if maxf(absf(_bank_ground(pos-half_base)-foot), absf(_bank_ground(pos+half_base)-foot)) > 0.20:
						break
				if not _bank_clear(pos, sample.tangent, bridges):
					break
				pos.y = _bank_ground(pos) + 0.016
				if history.supports.has(kind) and pos.distance_to(history.supports[kind]) < 7.5:
					break
				var flip := rng.randf() < 0.5
				if paths.has(kind):
					var h: float = width * aspects[kind]
					var sign_x := -1.0 if flip else 1.0
					var basis := facing * Basis.from_scale(Vector3(width * sign_x, h, sign_x))
					batches[paths[kind]].append(Transform3D(basis, pos + Vector3.UP * h * 0.5))
				else:
					accents.append_prop(kind, pos, facing, width, flip, kind in BANK_ROCKS)
				if bank_contact.is_valid():
					bank_contact.call(to_global(pos), width)
				history.record(kind, station, pos, pos.dot(facing.z))
				if side < 0:
					if not opposite.has(kind):
						opposite[kind] = []
					opposite[kind].append(sample.dist)
				group.append(kind)
				station += spacing_width * rng.randf_range(0.47,0.66)
			if not group.is_empty():
				history.recent.append(group)
				if history.recent.size() > 2:
					history.recent.pop_front()
			# Advance even across a rejected or deliberately empty group.
			station += rng.randf_range(0.68,1.27) if side < 0 else rng.randf_range(0.61,1.32)
	accents.finish(_bank_props_root)

	for key: String in batches:
		if batches[key].is_empty():
			continue
		var quad := QuadMesh.new()
		var kind := key.get_file().trim_prefix("bank_")
		if kind in BANK_ROCKS or kind == "pebbles":
			var rock := ShaderMaterial.new()
			rock.shader = preload("res://shaders/master_world/bank_depth.gdshader")
			rock.set_shader_parameter("paint", ConceptArt.texture(key))
			quad.material = rock
		else:
			var material := StandardMaterial3D.new()
			material.albedo_texture = ConceptArt.texture(key)
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			material.alpha_scissor_threshold = 0.36
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			quad.material = material
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = quad
		batch.instance_count = batches[key].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i, batches[key][i])
		var stones := MultiMeshInstance3D.new()
		stones.name = key.get_file()
		stones.multimesh = batch
		stones.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bank_props_root.add_child(stones)


func get_water_exclusion_polygons(bridge_clearance_centers: Array[Vector3], clearance_radius: float = 1.55, bank_margin := 0.0) -> Array[PackedVector3Array]:
	## Returns non-walkable water quad polygons along the unified spline, leaving tight openings ONLY under bridge decks!
	var polys: Array[PackedVector3Array] = []
	var samples: Array[Dictionary] = get_dense_river_samples(6)
	var count: int = samples.size()
	if count < 2:
		return polys

	var left_pts := PackedVector3Array()
	var right_pts := PackedVector3Array()
	for s: Dictionary in samples:
		var p: Vector3 = s["pos"]
		var r: Vector3 = s["right"]
		var hw: float = maxf(float(s.width) * 0.58, float(s.width) * 0.5 + bank_margin)
		left_pts.append(global_transform * (p - r * hw))
		right_pts.append(global_transform * (p + r * hw))

	for i: int in range(count - 1):
		var world_mid: Vector3 = (left_pts[i] + right_pts[i] + left_pts[i + 1] + right_pts[i + 1]) * 0.25
		var under_bridge: bool = false
		for bc: Vector3 in bridge_clearance_centers:
			if Vector2(world_mid.x - bc.x, world_mid.z - bc.z).length() < clearance_radius:
				under_bridge = true
				break
		if under_bridge:
			continue
		polys.append(PackedVector3Array([left_pts[i], right_pts[i], right_pts[i + 1], left_pts[i + 1]]))
	return polys


func _current(sample: Dictionary) -> Vector2:
	return Vector2(sample.get("phase", sample.dist), sample.get("flow", 1.0))


func _add_quad(st: SurfaceTool, l0: Vector3, r0: Vector3, r1: Vector3, l1: Vector3, v0: float, v1: float, current0: Vector2, current1: Vector2) -> void:
	st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, v0)); st.set_uv2(current0); st.add_vertex(l0)
	st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, v1)); st.set_uv2(current1); st.add_vertex(r1)
	st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, v0)); st.set_uv2(current0); st.add_vertex(r0)
	st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, v0)); st.set_uv2(current0); st.add_vertex(l0)
	st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, v1)); st.set_uv2(current1); st.add_vertex(l1)
	st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, v1)); st.set_uv2(current1); st.add_vertex(r1)


func _create_rock_collision_foam(local_pos: Vector3) -> CPUParticles3D:
	var foam := CPUParticles3D.new()
	foam.name = "RockCollisionFoam"
	foam.position = local_pos
	foam.amount = 4
	foam.lifetime = 1.1
	foam.preprocess = 0.4
	foam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	foam.emission_sphere_radius = 0.22
	foam.direction = Vector3(0.3, 0.2, 0.5)
	foam.spread = 30.0
	foam.gravity = Vector3.ZERO
	foam.initial_velocity_min = 0.14
	foam.initial_velocity_max = 0.30
	var q := QuadMesh.new()
	q.size = Vector2(0.34, 0.34)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(0.94, 0.99, 1.0, 0.42)
	if concept_art:
		mat.albedo_texture = ConceptArt.texture("water/foam")
	else:
		const F_SZ: int = 16
		var fimg: Image = Image.create(F_SZ, F_SZ, false, Image.FORMAT_RGBA8)
		var fc: float = (float(F_SZ) - 1.0) * 0.5
		for fy: int in range(F_SZ):
			for fx: int in range(F_SZ):
				var fd: float = sqrt(pow(float(fx) - fc, 2.0) + pow(float(fy) - fc, 2.0)) / (fc * 0.92)
				var fa: float = 0.0 if fd >= 1.0 else (1.0 - fd) * (1.0 - fd) * 0.55
				fimg.set_pixel(fx, fy, Color(1.0, 1.0, 1.0, fa))
		mat.albedo_texture = ImageTexture.create_from_image(fimg)
	q.material = mat
	foam.mesh = q
	foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return foam


func _build_waterfall_plunge_mist() -> void:
	if _plunge_mist != null and is_instance_valid(_plunge_mist):
		return
	_plunge_mist = CPUParticles3D.new()
	_plunge_mist.name = "WaterfallPlungeFoam"
	_plunge_mist.position = Vector3(1.6, 0.28, -13.6)
	_plunge_mist.amount = 14
	_plunge_mist.lifetime = 1.6
	_plunge_mist.preprocess = 0.8
	_plunge_mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_plunge_mist.emission_sphere_radius = 1.1
	_plunge_mist.direction = Vector3(0.2, 1.0, 0.3)
	_plunge_mist.spread = 35.0
	_plunge_mist.gravity = Vector3(0.0, -0.35, 0.0)
	_plunge_mist.initial_velocity_min = 0.35
	_plunge_mist.initial_velocity_max = 0.75

	var mat := StandardMaterial3D.new()
	if concept_art:
		mat.albedo_texture = ConceptArt.texture("water/mist")
	else:
		const SIZE: int = 32
		var img: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		var c: float = (float(SIZE) - 1.0) * 0.5
		for y: int in range(SIZE):
			for x: int in range(SIZE):
				var d: float = sqrt(pow(float(x) - c, 2.0) + pow(float(y) - c, 2.0)) / (c * 0.92)
				var a: float = 0.0 if d >= 1.0 else (1.0 - d) * (1.0 - d) * 0.45
				img.set_pixel(x, y, Color(0.94, 0.98, 1.0, a))
		mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.vertex_color_use_as_albedo = true
	var q := QuadMesh.new()
	q.size = Vector2(1.05, 1.05)
	q.material = mat
	_plunge_mist.mesh = q
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 0), Color(0.95, 0.99, 1, 0.45), Color(1, 1, 1, 0)])
	_plunge_mist.color_ramp = grad
	_plunge_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_plunge_mist)


func _sample_smooth_path(pts: PackedVector3Array, subdivisions: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n: int = pts.size()
	for i: int in range(n - 1):
		var p0: Vector3 = pts[maxi(i - 1, 0)]
		var p1: Vector3 = pts[i]
		var p2: Vector3 = pts[i + 1]
		var p3: Vector3 = pts[mini(i + 2, n - 1)]
		for s: int in range(subdivisions):
			var t: float = float(s) / float(subdivisions)
			out.append(_catmull_rom(p0, p1, p2, p3, t))
	out.append(pts[n - 1])
	return out


func _catmull_rom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)
