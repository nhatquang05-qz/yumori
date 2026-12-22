class_name IsoProjection2D
extends RefCounted

## Exact orthographic 3D -> 2D projection derived from ConceptASlice's Camera3D.
## Projects world (x, y, z) meters into 2D canvas pixels at PPU pixels per camera-plane meter.

var ppu: float = 64.0
var basis_x: Vector3 = Vector3(0.70710678, 0.0, -0.70710678)
var basis_y: Vector3 = Vector3(-0.40824829, 0.81649658, -0.40824829)
var basis_z: Vector3 = Vector3(0.57735027, 0.57735027, 0.57735027)


func configure_from_dict(cam_dict: Dictionary, p_ppu: float = 64.0) -> void:
	ppu = p_ppu
	if cam_dict.has("basis_x"):
		basis_x = _to_v3(cam_dict["basis_x"]).normalized()
	if cam_dict.has("basis_y"):
		basis_y = _to_v3(cam_dict["basis_y"]).normalized()
	if cam_dict.has("basis_z"):
		basis_z = _to_v3(cam_dict["basis_z"]).normalized()


func world_to_2d(p: Vector3) -> Vector2:
	return Vector2(p.dot(basis_x), -p.dot(basis_y)) * ppu


func world_ground_to_2d(x: float, z: float) -> Vector2:
	return world_to_2d(Vector3(x, 0.0, z))


func vec_to_2d(v: Vector3) -> Vector2:
	return Vector2(v.dot(basis_x), -v.dot(basis_y)) * ppu


func height_offset_y(world_y: float) -> float:
	# Moving up in +Y moves UP on screen (-Y in Godot 2D).
	return -world_y * basis_y.y * ppu


func pos_2d_to_world_xz(pos_2d: Vector2, ground_y: float = 0.0) -> Vector3:
	var u: float = pos_2d.x / ppu
	var v: float = pos_2d.y / ppu
	# Solve:
	#   basis_x.x * x + basis_x.z * z = u - basis_x.y * ground_y
	#  -basis_y.x * x - basis_y.z * z = v + basis_y.y * ground_y
	var rhs_u: float = u - basis_x.y * ground_y
	var rhs_v: float = v + basis_y.y * ground_y
	var a11: float = basis_x.x
	var a12: float = basis_x.z
	var a21: float = -basis_y.x
	var a22: float = -basis_y.z
	var det: float = a11 * a22 - a12 * a21
	if absf(det) < 1e-6:
		return Vector3(0.0, ground_y, 0.0)
	var x: float = (rhs_u * a22 - a12 * rhs_v) / det
	var z: float = (a11 * rhs_v - rhs_u * a21) / det
	return Vector3(x, ground_y, z)


func ortho_size_to_zoom(ortho_size: float, viewport_height: float) -> Vector2:
	var z: float = maxf(viewport_height, 1.0) / maxf(ortho_size * ppu, 1.0)
	return Vector2(z, z)


func zoom_to_ortho_size(zoom_val: float, viewport_height: float) -> float:
	return maxf(viewport_height, 1.0) / maxf(zoom_val * ppu, 0.001)


func compute_sprite_transform_2d(
	sp_basis_x: Vector3,
	sp_basis_y: Vector3,
	sp_basis_z: Vector3,
	pixel_size: float,
	scale_3d: Vector3,
	billboard: int,
	axis: int
) -> Transform2D:
	# Billboarded sprites face the camera:
	if billboard == 1: # BILLBOARD_ENABLED
		var sx: float = pixel_size * scale_3d.x * ppu
		var sy: float = pixel_size * scale_3d.y * ppu
		return Transform2D(Vector2(sx, 0.0), Vector2(0.0, sy), Vector2.ZERO)
	if billboard == 2: # BILLBOARD_FIXED_Y (upright card facing camera yaw)
		var sx: float = pixel_size * scale_3d.x * ppu
		var sy: float = pixel_size * scale_3d.y * basis_y.y * ppu
		return Transform2D(Vector2(sx, 0.0), Vector2(0.0, sy), Vector2.ZERO)

	# Non-billboarded 3D card: project its 3D plane axes directly onto the camera 2D plane.
	# In Godot Sprite3D:
	#   AXIS_Z (2, default): right = +local_x, down = -local_y
	#   AXIS_Y (1, flat XZ): right = +local_x, down = +local_z
	#   AXIS_X (0):          right = -local_z, down = -local_y
	var right_3d: Vector3
	var down_3d: Vector3
	if axis == 1: # AXIS_Y (flat on ground)
		right_3d = sp_basis_x * pixel_size
		down_3d = sp_basis_z * pixel_size
	elif axis == 0: # AXIS_X
		right_3d = -sp_basis_z * pixel_size
		down_3d = -sp_basis_y * pixel_size
	else: # AXIS_Z (default upright/angled card)
		right_3d = sp_basis_x * pixel_size
		down_3d = -sp_basis_y * pixel_size

	var x_axis_2d: Vector2 = vec_to_2d(right_3d)
	var y_axis_2d: Vector2 = vec_to_2d(down_3d)
	# Guard against degenerate edge-on cards
	if x_axis_2d.length_squared() < 1e-6:
		x_axis_2d = Vector2(pixel_size * ppu, 0.0)
	if y_axis_2d.length_squared() < 1e-6:
		y_axis_2d = Vector2(0.0, pixel_size * ppu)
	return Transform2D(x_axis_2d, y_axis_2d, Vector2.ZERO)


static func _to_v3(arr: Variant) -> Vector3:
	if arr is Array and (arr as Array).size() >= 3:
		var a: Array = arr
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO
