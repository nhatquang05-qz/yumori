class_name MasterRiver3D
extends Node3D

## Modular wide mountain river ribbon in 3D space with continuous flow shader,
## 100% seamless shared-vertex geometry (zero inter-segment gaps/slits),
## and non-walkable water exclusion polygons for NavigationMesh carving.

const RIVER_SHADER_PATH: String = "res://shaders/master_world/master_river_flow.gdshader"

@export var river_waypoints: PackedVector3Array = PackedVector3Array([
	Vector3(2.8, 0.04, -20.5),
	Vector3(4.2, 0.04, -14.0),
	Vector3(5.8, 0.04, -6.0),
	Vector3(5.2, 0.04, 1.5),
	Vector3(4.2, 0.04, 6.5),
	Vector3(4.8, 0.04, 12.5),
	Vector3(8.5, 0.04, 21.0),
	Vector3(13.0, 0.04, 34.0),
])
@export_range(1.5, 6.0, 0.1) var river_width: float = 3.2
@export_range(0.2, 3.0, 0.1) var flow_speed: float = 1.15

var river_mesh_instance: MeshInstance3D = null


func _ready() -> void:
	build_river_mesh()


func build_river_mesh() -> void:
	if river_waypoints.size() < 2:
		return
	if river_mesh_instance == null:
		river_mesh_instance = MeshInstance3D.new()
		river_mesh_instance.name = "RiverSurface"
		add_child(river_mesh_instance)

	var dense: PackedVector3Array = _sample_smooth_path(river_waypoints, 8)
	var count: int = dense.size()
	if count < 2:
		return

	# Precompute continuous left/right bank vertices at EVERY sample point i
	# so adjacent quads share EXACT boundary vertices -> ZERO gaps or slits anywhere!
	var half_w: float = river_width * 0.5
	var left_pts := PackedVector3Array()
	var right_pts := PackedVector3Array()
	var lens := PackedFloat32Array()
	var total_len: float = 0.0

	for i: int in range(count):
		if i > 0:
			total_len += dense[i].distance_to(dense[i - 1])
		lens.append(total_len)

		var p_prev: Vector3 = dense[maxi(i - 1, 0)]
		var p_next: Vector3 = dense[mini(i + 1, count - 1)]
		var tangent: Vector3 = p_next - p_prev
		tangent.y = 0.0
		if tangent.length_squared() < 0.00001:
			tangent = Vector3(0.0, 0.0, 1.0)
		else:
			tangent = tangent.normalized()
		var right: Vector3 = Vector3(-tangent.z, 0.0, tangent.x).normalized()
		left_pts.append(dense[i] - right * half_w)
		right_pts.append(dense[i] + right * half_w)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i: int in range(count - 1):
		var l0: Vector3 = left_pts[i]
		var r0: Vector3 = right_pts[i]
		var l1: Vector3 = left_pts[i + 1]
		var r1: Vector3 = right_pts[i + 1]
		var v0: float = lens[i] * 0.18
		var v1: float = lens[i + 1] * 0.18

		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, v0))
		st.add_vertex(l0)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, v1))
		st.add_vertex(r1)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, v0))
		st.add_vertex(r0)

		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, v0))
		st.add_vertex(l0)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, v1))
		st.add_vertex(l1)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, v1))
		st.add_vertex(r1)

	river_mesh_instance.mesh = st.commit()
	river_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if ResourceLoader.exists(RIVER_SHADER_PATH):
		var mat := ShaderMaterial.new()
		mat.shader = load(RIVER_SHADER_PATH) as Shader
		mat.set_shader_parameter("flow_speed", flow_speed)
		river_mesh_instance.material_override = mat


func get_water_exclusion_polygons(bridge_clearance_centers: Array[Vector3], clearance_radius: float = 3.1) -> Array[PackedVector3Array]:
	## Returns non-walkable water quad polygons along the river, leaving clean openings where bridges cross!
	var polys: Array[PackedVector3Array] = []
	var dense: PackedVector3Array = _sample_smooth_path(river_waypoints, 4)
	var count: int = dense.size()
	if count < 2:
		return polys

	var half_w: float = river_width * 0.54
	var left_pts := PackedVector3Array()
	var right_pts := PackedVector3Array()
	for i: int in range(count):
		var p_prev: Vector3 = dense[maxi(i - 1, 0)]
		var p_next: Vector3 = dense[mini(i + 1, count - 1)]
		var tangent: Vector3 = p_next - p_prev
		tangent.y = 0.0
		tangent = tangent.normalized() if tangent.length_squared() > 0.00001 else Vector3(0, 0, 1)
		var right: Vector3 = Vector3(-tangent.z, 0.0, tangent.x).normalized()
		left_pts.append(global_transform * (dense[i] - right * half_w))
		right_pts.append(global_transform * (dense[i] + right * half_w))

	for i: int in range(count - 1):
		var world_mid: Vector3 = global_transform * ((dense[i] + dense[i + 1]) * 0.5)
		var under_bridge: bool = false
		for bc: Vector3 in bridge_clearance_centers:
			if Vector2(world_mid.x - bc.x, world_mid.z - bc.z).length() < clearance_radius:
				under_bridge = true
				break
		if under_bridge:
			continue
		var quad := PackedVector3Array([
			left_pts[i],
			right_pts[i],
			right_pts[i + 1],
			left_pts[i + 1],
		])
		polys.append(quad)
	return polys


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
