class_name PrivateTubWaterGeometry
extends RefCounted

## Single Source of Truth for Private Bamboo Tub visible-water geometry & species waterline centering.
## Shares exact ellipse & lip-curve constants with concept_tub_water.gdshader so the visible water
## region on an empty tub is computed strictly from real 3D layer geometry + camera projection
## (ZERO arbitrary Vector3 offsets, ZERO per-frame GPU readback!).

const OPENING_CENTER: Vector2 = Vector2(0.500, 0.3895)
const OPENING_RADII: Vector2 = Vector2(0.390, 0.181)
const WATER_CENTER: Vector2 = Vector2(0.500, 0.440)
const WATER_RADII: Vector2 = Vector2(0.398, 0.162)
const FRONT_RIM_MARGIN: float = 0.015

const TUB_CARD_WIDTH: float = 3.5
const TUB_CARD_PIVOT: Vector2 = Vector2(0.5, 0.94)
const TUB_BACK_Z: float = -0.16
const TUB_BATHER_Z: float = 0.02
const TUB_FRONT_Z: float = 0.20

const SAMPLE_COLS: int = 48
const SAMPLE_ROWS: int = 32
const TUB_TEXTURE_PATH: String = "res://assets/concept_a/building/private_tub.png"

static var _tub_alpha_img: Image = null
static var _species_waterline_cache: Dictionary = {} # species_id -> Array[Vector2] (4 frames of (wl_x, wl_y) in 256x256 px)
static var _region_cache: Dictionary = {}            # cache_key -> Dictionary


static func apply_shader_params(mat: ShaderMaterial, layer_mode: int) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("opening_center", OPENING_CENTER)
	mat.set_shader_parameter("opening_radii", OPENING_RADII)
	mat.set_shader_parameter("water_center", WATER_CENTER)
	mat.set_shader_parameter("water_radii", WATER_RADII)
	mat.set_shader_parameter("layer_mode", layer_mode)


static func clear_caches() -> void:
	_region_cache.clear()


static func _get_tub_alpha_image() -> Image:
	if _tub_alpha_img != null:
		return _tub_alpha_img
	var tex: Texture2D = ConceptArt.texture("building/private_tub")
	if tex != null:
		var img: Image = tex.get_image()
		if img != null and not img.is_empty():
			if img.is_compressed():
				img.decompress()
			_tub_alpha_img = img
			return _tub_alpha_img
	var direct := Image.new()
	if direct.load(ProjectSettings.globalize_path(TUB_TEXTURE_PATH)) == OK:
		_tub_alpha_img = direct
	return _tub_alpha_img


static func _front_lip_y(u: float) -> float:
	var dx_clamped: float = clampf(absf((u - OPENING_CENTER.x) / OPENING_RADII.x), 0.0, 1.0)
	return OPENING_CENTER.y + OPENING_RADII.y * sqrt(maxf(0.0, 1.0 - dx_clamped * dx_clamped))


static func _is_in_back_water(u: float, v: float) -> bool:
	var d_open := Vector2((u - OPENING_CENTER.x) / OPENING_RADII.x, (v - OPENING_CENTER.y) / OPENING_RADII.y)
	if d_open.length_squared() > 0.98:
		return false
	var d_water := Vector2((u - WATER_CENTER.x) / WATER_RADII.x, (v - WATER_CENTER.y) / WATER_RADII.y)
	return d_water.length_squared() <= 0.97


static func _is_front_rim_occluding(u: float, v: float) -> bool:
	if u < 0.0 or u > 1.0 or v < 0.0 or v > 1.0:
		return false
	var d_open := Vector2((u - OPENING_CENTER.x) / OPENING_RADII.x, (v - OPENING_CENTER.y) / OPENING_RADII.y)
	var open_dist: float = d_open.length_squared()
	var inside_opening: float = 1.0 - smoothstep(0.95, 1.00, open_dist)
	var front_lip_y: float = _front_lip_y(u)
	var is_front_rim_or_stave: bool = (v >= front_lip_y - 0.014) and (inside_opening < 0.5 or v >= front_lip_y - 0.004)
	if not is_front_rim_or_stave:
		return false
	var img: Image = _get_tub_alpha_image()
	if img == null or img.is_empty():
		return true
	var px: int = clampi(int(round(u * float(img.get_width() - 1))), 0, img.get_width() - 1)
	var py: int = clampi(int(round(v * float(img.get_height() - 1))), 0, img.get_height() - 1)
	return img.get_pixel(px, py).a >= 0.35


static func _card_uv_to_local(u: float, v: float, z_local: float, card_width: float = TUB_CARD_WIDTH, card_height: float = TUB_CARD_WIDTH) -> Vector3:
	return Vector3(
		(u - TUB_CARD_PIVOT.x) * card_width,
		(TUB_CARD_PIVOT.y - v) * card_height,
		z_local
	)


static func _local_to_card_uv(local_p: Vector3, card_width: float = TUB_CARD_WIDTH, card_height: float = TUB_CARD_WIDTH) -> Vector2:
	return Vector2(
		local_p.x / maxf(card_width, 0.001) + TUB_CARD_PIVOT.x,
		TUB_CARD_PIVOT.y - local_p.y / maxf(card_height, 0.001)
	)


static func _camera_view_dir_in_vis(vis: Node3D, cam: Camera3D) -> Vector3:
	## Unit vector in `vis` local space pointing FROM tub TOWARD the camera.
	var view_world: Vector3
	if cam != null and is_instance_valid(cam):
		view_world = cam.global_transform.basis.z.normalized()
	else:
		# Exact default isometric camera basis (yaw=45 deg, pitch=-35.264 deg)
		var b := Basis.from_euler(Vector3(deg_to_rad(-35.264), deg_to_rad(45.0), 0.0))
		view_world = b.z.normalized()
	if vis != null and is_instance_valid(vis):
		return (vis.global_transform.basis.inverse() * view_world).normalized()
	return view_world


static func get_visible_water_region(vis: Node3D, cam: Camera3D) -> Dictionary:
	## Computes (and caches) the truly visible water region on an empty tub under real camera projection:
	##   - Intersects opening mask & water mask on TubBack (z = -0.16)
	##   - Subtracts pixels occluded by TubFrontRim (z = +0.20) along the actual camera view ray
	##   - Returns centroid in tub-back local space, bather-plane local space, world space, and screen space!
	if vis == null or not is_instance_valid(vis):
		return {}

	var v_local: Vector3 = _camera_view_dir_in_vis(vis, cam)
	var vz: float = v_local.z if absf(v_local.z) > 0.05 else 0.8165
	var tub_back: Sprite3D = vis.get_node_or_null("private_tub") as Sprite3D
	var tub_front: Sprite3D = vis.get_node_or_null("TubFrontRim") as Sprite3D
	var z_back: float = tub_back.position.z if tub_back != null else TUB_BACK_Z
	var z_front: float = tub_front.position.z if tub_front != null else TUB_FRONT_Z
	var card_w: float = TUB_CARD_WIDTH
	var card_h: float = TUB_CARD_WIDTH
	if tub_back != null and tub_back.texture != null:
		card_w = float(tub_back.texture.get_width()) * tub_back.pixel_size * tub_back.scale.x
		card_h = float(tub_back.texture.get_height()) * tub_back.pixel_size * tub_back.scale.y

	var vp_size: Vector2 = cam.get_viewport().get_visible_rect().size if (cam != null and cam.get_viewport() != null) else Vector2(720.0, 1280.0)
	var cam_sig: String = "%d|%.3f,%.3f,%.3f|%.3f,%.3f|%.1f,%.1f" % [
		vis.get_instance_id(),
		v_local.x, v_local.y, v_local.z,
		z_back, z_front,
		vp_size.x, vp_size.y,
	]
	if cam != null and is_instance_valid(cam):
		var cp: Vector3 = cam.global_position
		cam_sig += "|%.2f,%.2f,%.2f|%.2f" % [cp.x, cp.y, cp.z, cam.size]

	if _region_cache.has(cam_sig):
		return _region_cache[cam_sig] as Dictionary

	var u_min: float = maxf(0.0, WATER_CENTER.x - WATER_RADII.x)
	var u_max: float = minf(1.0, WATER_CENTER.x + WATER_RADII.x)
	var v_min: float = maxf(0.0, minf(OPENING_CENTER.y - OPENING_RADII.y, WATER_CENTER.y - WATER_RADII.y))
	var v_max: float = minf(1.0, minf(OPENING_CENTER.y + OPENING_RADII.y, WATER_CENTER.y + WATER_RADII.y))

	var t_front: float = (z_front - z_back) / vz
	var t_bather: float = (TUB_BATHER_Z - z_back) / vz

	var sum_local := Vector3.ZERO
	var vis_count: int = 0
	var vis_local_pts: PackedVector3Array = PackedVector3Array()
	var uv_min_v := Vector2(1.0, 1.0)
	var uv_max_v := Vector2(0.0, 0.0)
	var scr_min := Vector2(INF, INF)
	var scr_max := Vector2(-INF, -INF)
	var sum_scr := Vector2.ZERO

	# Also keep perimeter samples per row (leftmost & rightmost visible water point) for debug overlay polygon
	var left_edge: PackedVector3Array = PackedVector3Array()
	var right_edge: PackedVector3Array = PackedVector3Array()

	for r: int in range(SAMPLE_ROWS):
		var v: float = lerpf(v_min, v_max, (float(r) + 0.5) / float(SAMPLE_ROWS))
		var row_first: bool = true
		var row_left := Vector3.ZERO
		var row_right := Vector3.ZERO
		for c: int in range(SAMPLE_COLS):
			var u: float = lerpf(u_min, u_max, (float(c) + 0.5) / float(SAMPLE_COLS))
			if not _is_in_back_water(u, v):
				continue
			var p_back: Vector3 = _card_uv_to_local(u, v, z_back, card_w, card_h)
			var p_front_hit: Vector3 = p_back + v_local * t_front
			var uv_f: Vector2 = _local_to_card_uv(p_front_hit, card_w, card_h)
			if _is_front_rim_occluding(uv_f.x, uv_f.y):
				continue
			sum_local += p_back
			vis_count += 1
			uv_min_v.x = minf(uv_min_v.x, u)
			uv_min_v.y = minf(uv_min_v.y, v)
			uv_max_v.x = maxf(uv_max_v.x, u)
			uv_max_v.y = maxf(uv_max_v.y, v)
			if row_first:
				row_left = p_back
				row_first = false
			row_right = p_back
			var p_world: Vector3 = vis.to_global(p_back)
			vis_local_pts.append(p_back)
			if cam != null and is_instance_valid(cam):
				var sp: Vector2 = cam.unproject_position(p_world)
				sum_scr += sp
				scr_min.x = minf(scr_min.x, sp.x)
				scr_min.y = minf(scr_min.y, sp.y)
				scr_max.x = maxf(scr_max.x, sp.x)
				scr_max.y = maxf(scr_max.y, sp.y)
		if not row_first:
			left_edge.append(row_left)
			right_edge.append(row_right)

	var centroid_back_local: Vector3
	if vis_count > 0:
		centroid_back_local = sum_local / float(vis_count)
	else:
		centroid_back_local = _card_uv_to_local(WATER_CENTER.x, WATER_CENTER.y, z_back, card_w, card_h)

	var centroid_bather_local: Vector3 = centroid_back_local + v_local * t_bather
	var centroid_world: Vector3 = vis.to_global(centroid_bather_local)
	var centroid_screen: Vector2 = (sum_scr / float(vis_count)) if (vis_count > 0 and cam != null and is_instance_valid(cam)) else (cam.unproject_position(centroid_world) if cam != null else Vector2.ZERO)
	var screen_rect: Rect2 = Rect2(scr_min, scr_max - scr_min) if (vis_count > 0 and cam != null and is_instance_valid(cam)) else Rect2()

	# Build closed polygon outline of visible water in world space for debug overlay
	var outline_world: PackedVector3Array = PackedVector3Array()
	for lp: Vector3 in left_edge:
		outline_world.append(vis.to_global(lp))
	for ri: int in range(right_edge.size() - 1, -1, -1):
		outline_world.append(vis.to_global(right_edge[ri]))

	var result: Dictionary = {
		"valid": vis_count > 0,
		"sample_count": vis_count,
		"centroid_back_local": centroid_back_local,
		"water_center_uv": _local_to_card_uv(centroid_back_local, card_w, card_h),
		"front_to_back_uv": Vector2(-v_local.x / card_w, v_local.y / card_h) * t_front,
		"centroid_bather_local": centroid_bather_local,
		"centroid_world": centroid_world,
		"centroid_screen": centroid_screen,
		"screen_rect": screen_rect,
		"uv_rect": Rect2(uv_min_v, uv_max_v - uv_min_v),
		"outline_world": outline_world,
	}
	if _region_cache.size() > 64:
		_region_cache.clear()
	_region_cache[cam_sig] = result
	return result


static func get_species_waterline_px(species_id: String, frame_idx: int = 0) -> Vector2:
	## Measures & caches the exact waterline contact pixel (wl_x, wl_y) in 256x256 frame coordinates
	## for all 4 bath frames of `species_id`.
	## - Species with painted blue water ripples: exact centroid of the blue water ring pixels.
	## - Species without baked ripples: horizontal body center & lower waterline contact edge.
	if not _species_waterline_cache.has(species_id):
		_species_waterline_cache[species_id] = _measure_species_bath_waterlines(species_id)
	var arr: Array = _species_waterline_cache[species_id] as Array
	if arr.is_empty():
		return Vector2(128.0, 214.0)
	return arr[clampi(frame_idx, 0, arr.size() - 1)] as Vector2


static func _measure_species_bath_waterlines(species_id: String) -> Array:
	var aent: Dictionary = GuestAnimationManifest.get_animation_entry(species_id, "bath")
	var path: String = str(aent.get("texture_path", "res://assets/concept_a/animals/chr_%s_bath.png" % species_id))
	var img: Image = null
	var tex: Texture2D = GuestAnimationManifest.get_cached_texture(path)
	if tex != null:
		img = tex.get_image()
		if img != null and img.is_compressed():
			img.decompress()
	if img == null or img.is_empty():
		img = Image.new()
		if img.load(ProjectSettings.globalize_path(path)) != OK:
			return [Vector2(128.0, 214.0), Vector2(128.0, 214.0), Vector2(128.0, 214.0), Vector2(128.0, 214.0)]

	var fw: int = maxi(1, int(img.get_width() / 4))
	var fh: int = maxi(1, img.get_height())
	const STRIDE: int = 4
	var out: Array = []
	for fi: int in range(4):
		var ox: int = fi * fw
		var blue_sx: float = 0.0
		var blue_sy: float = 0.0
		var blue_cnt: int = 0
		var body_sx: float = 0.0
		var body_cnt: int = 0
		var max_y: int = -1
		for y: int in range(0, fh, STRIDE):
			for x: int in range(0, fw, STRIDE):
				var c: Color = img.get_pixel(ox + x, y)
				if c.a > 0.25:
					if y > max_y:
						max_y = y
					body_sx += float(x)
					body_cnt += 1
					if y >= int(fh * 0.48) and c.b > c.r + 0.06 and c.g > c.r + 0.02 and c.b > 0.42:
						blue_sx += float(x)
						blue_sy += float(y)
						blue_cnt += 1
		if blue_cnt >= 32:
			out.append(Vector2(blue_sx / float(blue_cnt), blue_sy / float(blue_cnt)))
		else:
			var cx: float = (body_sx / float(body_cnt)) if body_cnt > 0 else float(fw) * 0.5
			var wy: float = float(max_y) - 12.0 if max_y >= 0 else float(fh) - 24.0
			out.append(Vector2(cx, wy))
	return out


static func get_waterline_local_offset_3d(species_id: String, frame_idx: int = 0, flip_h: bool = false) -> Vector3:
	## Returns the 3D offset (in tub Visuals / billboard-facing local space) from a HybridAnimal3D's
	## root origin to its actual waterline contact anchor on bath frame `frame_idx`.
	var wl_px: Vector2 = get_species_waterline_px(species_id, frame_idx)
	var base_px: float = GuestAnimationManifest.get_base_pixel_size()
	var sc: float = GuestAnimationManifest.get_render_scale(species_id, 1.0)
	var px_size: float = base_px * sc
	var aent: Dictionary = GuestAnimationManifest.get_animation_entry(species_id, "bath")
	var foot_margin: float = float(aent.get("foot_margin_px", 15))
	var dx_px: float = (wl_px.x - 128.0) * (-1.0 if flip_h else 1.0)
	var dy_px: float = (256.0 - wl_px.y) - foot_margin
	return Vector3(dx_px * px_size, dy_px * px_size, 0.0)


static func compute_bather_world_position(
	vis: Node3D,
	cam: Camera3D,
	species_id: String,
	frame_idx: int = 0,
	flip_h: bool = false
) -> Vector3:
	## Solves exact world position for a bathing HybridAnimal3D root so its measured waterline
	## contact anchor projects directly onto the true visible-water centroid of `vis`!
	var reg: Dictionary = get_visible_water_region(vis, cam)
	if reg.is_empty():
		return vis.global_position if vis != null else Vector3.ZERO
	var target_bather_local: Vector3 = reg["centroid_bather_local"] as Vector3
	var wl_off: Vector3 = get_waterline_local_offset_3d(species_id, frame_idx, flip_h)
	var root_local := Vector3(
		target_bather_local.x - wl_off.x,
		target_bather_local.y - wl_off.y,
		TUB_BATHER_Z
	)
	return vis.to_global(root_local)


static func compute_waterline_world_position(
	vis: Node3D,
	animal_root_world: Vector3,
	species_id: String,
	frame_idx: int = 0,
	flip_h: bool = false
) -> Vector3:
	## Computes the actual 3D world position of the guest's waterline contact anchor given its current root pos.
	if vis == null or not is_instance_valid(vis):
		return animal_root_world
	var root_local: Vector3 = vis.to_local(animal_root_world)
	var wl_off: Vector3 = get_waterline_local_offset_3d(species_id, frame_idx, flip_h)
	return vis.to_global(root_local + wl_off)


static func measure_screen_centering_error(
	vis: Node3D,
	cam: Camera3D,
	animal_root_world: Vector3,
	species_id: String,
	frame_idx: int = 0,
	flip_h: bool = false
) -> Dictionary:
	## Evaluates exact projected screen error between actual guest waterline anchor and visible water centroid.
	var reg: Dictionary = get_visible_water_region(vis, cam)
	if reg.is_empty() or cam == null or not is_instance_valid(cam):
		return {"valid": false, "err_x_pct": 100.0, "err_y_pct": 100.0}
	var wl_world: Vector3 = compute_waterline_world_position(vis, animal_root_world, species_id, frame_idx, flip_h)
	var wl_scr: Vector2 = cam.unproject_position(wl_world)
	var cen_scr: Vector2 = reg["centroid_screen"] as Vector2
	var rect: Rect2 = reg["screen_rect"] as Rect2
	var err_px: Vector2 = wl_scr - cen_scr
	var ex_pct: float = (absf(err_px.x) / maxf(rect.size.x, 1.0)) * 100.0
	var ey_pct: float = (absf(err_px.y) / maxf(rect.size.y, 1.0)) * 100.0
	return {
		"valid": true,
		"centroid_screen": cen_scr,
		"waterline_screen": wl_scr,
		"screen_rect": rect,
		"err_px": err_px,
		"err_x_pct": ex_pct,
		"err_y_pct": ey_pct,
	}
