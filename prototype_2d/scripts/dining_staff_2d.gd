extends Node2D

const IsoProjection2D := preload("res://prototype_2d/scripts/iso_projection_2d.gd")
const GuestActor2D := preload("res://prototype_2d/scripts/guest_actor_2d.gd")
const FacilityInterior2D := preload("res://prototype_2d/scripts/facility_interior_2d.gd")

## Planar version of the tea/ramen service markers. Staff jobs advance on the
## world clock, including when the rendering harness manually steps the world.
signal handed_over(bid: String, seat: int)

var bid: String
var role: String
var proj: IsoProjection2D
var origin: Vector3
var home: Vector3
var feet: Vector3
var sprite := AnimatedSprite2D.new()
var _pour_kettle: Sprite2D = null
var _tea_stream: Sprite2D = null
var _pour_tilt: float = 0.0
var _pour_active: bool = false
var _pour_target: Vector3 = Vector3.ZERO
var _interior_ref: FacilityInterior2D = null
var _active_seat: int = 0
var orders: Array[GuestActor2D] = []
var steps: Array = []
var phase_left := 0.0
var serving := false
var batch_left := 0.0
var cleanup: Array[int] = []


func setup(id: String, fi: FacilityInterior2D, projection: IsoProjection2D) -> void:
	bid = id
	role = "bear_tea" if id.begins_with("tea_") else "cat_ramen"
	proj = projection
	origin = fi.origin
	home = fi.staff_anchor
	feet = home
	_interior_ref = fi
	name = "Staff2D_" + bid
	sprite.name = "StaffSprite"
	sprite.sprite_frames = StaffAnimationRegistry.get_or_build_sprite_frames(role)
	sprite.offset.y = StaffAnimationRegistry.FOOT_MARGIN_PX - 0.5 * StaffAnimationRegistry.FRAME_HEIGHT
	add_child(sprite)
	if role == "bear_tea":
		_init_pour_fx()
	_pose("idle")
	_project()


func _init_pour_fx() -> void:
	var ktex := load("res://assets/concept_a/food/tea_kettle_hinged.png") as Texture2D
	if ktex != null:
		_pour_kettle = Sprite2D.new()
		_pour_kettle.name = "PourKettle2D"
		_pour_kettle.texture = ktex
		_pour_kettle.centered = true
		_pour_kettle.offset = Vector2(71.7, 12.8)
		var ksc: float = (0.0019 if bid == "tea_house" else 0.0018) * proj.ppu
		_pour_kettle.scale = Vector2(ksc, ksc * proj.basis_y.y)
		_pour_kettle.z_index = 2
		_pour_kettle.visible = false
		add_child(_pour_kettle)
	var stex := load("res://assets/concept_a/water/tea_stream.png") as Texture2D
	if stex != null:
		_tea_stream = Sprite2D.new()
		_tea_stream.name = "TeaStream2D"
		_tea_stream.texture = stex
		_tea_stream.centered = true
		_tea_stream.modulate = Color(0.76, 0.90, 0.54, 0.88)
		_tea_stream.scale = Vector2(0.06, 0.14)
		_tea_stream.z_index = 1
		_tea_stream.visible = false
		add_child(_tea_stream)


func enqueue(guest: GuestActor2D) -> void:
	if guest not in orders:
		orders.append(guest)


func finish(gid: String, seat: int) -> void:
	var pending := false
	for n in range(orders.size() - 1, -1, -1):
		if not is_instance_valid(orders[n]) or orders[n].guest_id == gid:
			pending = true
			orders.remove_at(n)
			if n == 0 and serving:
				steps.clear()
				phase_left = 0.0
				serving = false
				_set_pour_fx(false)
	if not pending and seat not in cleanup:
		cleanup.append(seat)


func _local(u: float, v: float) -> Vector3:
	return Vector3(origin.x + (u + v) * 0.70710678, home.y, origin.z + (v - u) * 0.70710678)


func _begin(seat: int) -> void:
	serving = true
	_active_seat = seat
	_set_pour_fx(false)
	batch_left = 3.4 * 2.0 / 3.0
	match bid:
		"tea_house":
			var give := _local(-0.08, -0.08 if seat == 0 else 0.42)
			steps = [[_local(-0.95, -0.35), "brew", 1.2], [_local(-1.52, 0.12), "idle", 0.1],
				[_local(-0.35, 0.35), "serve", 0.1], [give, "pour", 1.1], [give, "give", 0.68]]
		"tea_house_2":
			steps = [[_local(-0.62, -0.25), "brew", 0.36], [_local(-0.04, 0.08), "pour", 0.42],
				[_local(-0.04, 0.08), "give", 0.46]]
		"food_stall":
			steps = [[_local(-1.45, -0.65), "prep", 1.2], [_local(1.15, -0.65), "work", 1.6],
				[_local(0.0, 0.18), "pass", 0.68]]
		"food_stall_2":
			steps = [[_local(-0.54, -0.45), "prep", 0.32], [_local(0.43, -0.45), "work", 0.34],
				[_local(-0.82 if seat == 0 else 0.82, 0.05), "pass", 0.42]]


func _clear_table(seat: int) -> void:
	var goal: Vector3 = home
	match bid:
		"food_stall": goal = _local((seat - 1) * 1.45, 0.18)
		"tea_house": goal = _local(-0.08, -0.08 if seat == 0 else 0.42)
		"food_stall_2": goal = _local(-0.82 if seat == 0 else 0.82, 0.05)
		_: goal = _local(-0.04, 0.08)
	steps = [[goal, "clear", 0.68]]
	if role == "cat_ramen":
		steps.append([goal, "wipe", 0.72])


func advance(dt: float) -> void:
	if steps.is_empty() and orders.is_empty() and not cleanup.is_empty():
		_clear_table(cleanup.pop_front())
	if steps.is_empty() and orders.is_empty() and feet == home and sprite.animation == &"idle":
		return
	if steps.is_empty() and not orders.is_empty():
		var front := orders[0]
		if not is_instance_valid(front) or not front.awaiting_meal or front._target_facility_id != bid:
			orders.pop_front()
			return
		_begin(front._active_service_seat)
	if serving and bid.ends_with("_2"):
		batch_left -= dt
		if batch_left <= 0.0:
			steps.clear()
			phase_left = 0.0
			_handover()
			return
	var goal: Vector3 = home if steps.is_empty() else steps[0][0]
	if feet.distance_to(goal) > 0.0001:
		sprite.flip_h = goal.x - feet.x < goal.z - feet.z
		_pose("walk")
		feet = feet.move_toward(goal, dt * 2.4)
		_project()
		return
	if steps.is_empty():
		_pose("idle")
		return
	if phase_left <= 0.0:
		phase_left = float(steps[0][2])
		var act := str(steps[0][1])
		sprite.flip_h = act in ["brew", "prep"]
		_pose(act)
		_set_pour_fx(act == "pour")
	if _pour_active:
		_tick_pour_fx(dt)
	phase_left -= dt
	if phase_left > 0.0:
		return
	_set_pour_fx(false)
	steps.pop_front()
	if steps.is_empty() and serving:
		_handover()


func _set_pour_fx(active: bool) -> void:
	_pour_active = active and role == "bear_tea" and _pour_kettle != null
	if not _pour_active:
		_pour_tilt = 0.0
		if _pour_kettle != null:
			_pour_kettle.visible = false
			_pour_kettle.rotation = 0.0
		if _tea_stream != null:
			_tea_stream.visible = false
		return
	# Aim pour at the active seat's tabletop food anchor (from facility_interiors.json)
	_pour_target = origin
	if _interior_ref != null:
		var s = _interior_ref.get_seat(_active_seat)
		if s != null and s.has_food_anchor:
			_pour_target = s.food_anchor
		elif _interior_ref.has_table:
			_pour_target = _interior_ref.table_center + Vector3(0.0, _interior_ref.table_surface_y, 0.0)
	_pour_tilt = 0.0
	_pour_kettle.visible = true
	_tick_pour_fx(0.0)


func _tick_pour_fx(dt: float) -> void:
	if _pour_kettle == null:
		return
	# Smoothly tilt kettle around handle pivot to 32 deg; stream pours ONLY when tilt > 14 deg!
	_pour_tilt = move_toward(_pour_tilt, deg_to_rad(32.0), dt * 3.2)
	var target_2d: Vector2 = proj.world_to_2d(_pour_target) - position
	var kettle_local: Vector2 = target_2d + Vector2(-18.0, -24.0)
	_pour_kettle.position = kettle_local
	_pour_kettle.rotation = _pour_tilt
	if _tea_stream != null:
		var pouring_now := _pour_tilt > deg_to_rad(14.0)
		_tea_stream.visible = pouring_now
		if pouring_now:
			var spout_local: Vector2 = kettle_local + Vector2(16.0, 2.0).rotated(_pour_tilt)
			var mid: Vector2 = (spout_local + target_2d) * 0.5
			var dist: float = maxf(spout_local.distance_to(target_2d), 6.0)
			_tea_stream.position = mid
			_tea_stream.rotation = (target_2d - spout_local).angle() - PI * 0.5
			var tex_h: float = maxf(_tea_stream.texture.get_size().y, 1.0)
			_tea_stream.scale = Vector2(0.055, dist / tex_h)


func _handover() -> void:
	_set_pour_fx(false)
	serving = false
	var count := orders.size() if bid.ends_with("_2") else mini(orders.size(), 1)
	for _idx in range(count):
		var guest: GuestActor2D = orders.pop_front()
		if is_instance_valid(guest) and guest.awaiting_meal and guest._target_facility_id == bid:
			guest.receive_meal()
			handed_over.emit(bid, guest._active_service_seat)


func _pose(action: String) -> void:
	var anim := StringName(action)
	if sprite.sprite_frames == null:
		return
	if not sprite.sprite_frames.has_animation(anim):
		anim = &"idle"
	var sc := StaffAnimationRegistry.BASE_PIXEL_SIZE * proj.ppu * StaffAnimationRegistry.get_role_render_scale(role)
	sc *= StaffAnimationRegistry.get_action_visual_scale(role, str(anim))
	sprite.scale = Vector2(sc, sc * proj.basis_y.y)
	if sprite.animation == anim and sprite.is_playing():
		return
	sprite.play(anim)


func _project() -> void:
	position = proj.world_ground_to_2d(feet.x, feet.z)
	sprite.position.y = proj.height_offset_y(feet.y)
