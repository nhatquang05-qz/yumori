extends RefCounted
## Only active reservations tick. A ticket is never reused, even after recall.
const IN := 0.58
const OUT := 0.54
var world: A1SampleSliceWorld
var manager: DecorManager
var guests := {}
var _locks := {}
var _order: Array[String] = []
var _cooldown := {}
var _serial := 0
var _clock := 0.0
var _next_visit := 0.0
var _fresh := ""


func _init(w: A1SampleSliceWorld, dm: DecorManager) -> void:
	world = w
	manager = dm


func busy(iid: String) -> bool:
	return _locks.has(iid)


func prioritize(iid: String) -> void:
	if manager.sites[iid].slots.is_empty():
		return
	_order.erase(iid)
	_order.push_front(iid)
	_cooldown.erase(iid)
	_fresh = iid


func try_visit(gid: String, ctrl: AnimalBehaviorController3D) -> bool:
	if guests.has(gid):
		return true
	if (
		not manager._loaded
		or manager._restore_pending
		or not manager.layout.synced
		or not ctrl.active
		or ctrl._active_bridge
		or ctrl._waiting_bridge
		or ctrl._yielding_for_bridge
	):
		return false
	var animal := ctrl.get_parent() as HybridAnimal3D
	if not animal or animal == world._vip_animal or animal.has_vip_variant() or ctrl.is_precision_moving():
		return false
	if world._guest_active_plan.has(gid) or not world.facility_registry.get_guest_booking(gid).is_empty():
		return false
	for iid: String in manager.sites:
		if not manager.sites[iid].slots.is_empty() and not _order.has(iid):
			_order.append(iid)
	if _order.is_empty():
		return false
	var shore: String = manager.layout.bank(animal.global_position)
	for iid: String in _order.duplicate():
		if not manager.sites.has(iid):
			_order.erase(iid)
			continue
		if iid == manager._moving_instance_id or _clock < _cooldown.get(iid, 0.0):
			continue
		if _clock < _next_visit and iid != _fresh and not busy(iid):
			continue
		var site: Dictionary = manager.sites[iid]
		if site.slots.is_empty() or site.bed.bank != shore:
			continue
		var data: Dictionary = manager.layout.specs[manager.records[iid].id]
		var frames := animal.sprite_3d.sprite_frames
		if not frames.has_animation(data.clip) or not frames.has_animation("walk"):
			continue
		if data.clip == "drink" and not frames.has_animation("sit"):
			continue
		for slot in site.slots:
			if _locks.get(iid, {}).has(slot.id) or not manager.layout.usable(slot):
				continue
			var length: float = manager.layout.route(animal.global_position, slot.approach)
			if not is_finite(length):
				continue
			_serial += 1
			var tag := "garden_%d" % _serial
			var timeout := 9.0 + length * 2.0 / maxf(ctrl._move_speed, 0.3)
			var visit := {
				"iid": iid,
				"slot": slot,
				"tag": tag,
				"gid": gid,
				"ctrl": ctrl,
				"animal": animal,
				"phase": "walk",
				"due": _clock + timeout,
				"data": data,
				"site": site
			}
			if not _locks.has(iid):
				_locks[iid] = {}
			_locks[iid][slot.id] = tag
			guests[gid] = visit
			world._moments.forget("guest/" + gid)
			if not ctrl.command_go_to_world_position(
				slot.approach, tag, AnimalStateMachine3D.State.MOVING_TO_TARGET, timeout
			):
				cancel(gid)
				return false
			_order.erase(iid)
			_order.append(iid)
			if _fresh == iid:
				_fresh = ""
			_next_visit = _clock + 12.0
			manager.decor_changed.emit()
			return true
	return false


func commanded(gid: String, tag: String) -> void:
	if guests.has(gid) and guests[gid].tag != tag:
		cancel(gid)


func arrived(gid: String, tag: String) -> void:
	var v: Dictionary = guests.get(gid, {})
	if v.is_empty() or v.tag != tag or v.phase != "walk":
		return
	var actor: HybridAnimal3D = v.animal
	var ctrl: AnimalBehaviorController3D = v.ctrl
	var start := actor.global_position
	if start.distance_to(v.slot.stop) > 1.4 or not manager.layout.usable(v.slot):
		_fail(v)
		return
	for i in range(1, 6):
		var p := start.lerp(v.slot.stop, i / 6.0)
		if not manager.layout._on_nav(p) or absf(manager.layout.ground(manager.layout.uv(p)).y - p.y) > 0.025:
			_fail(v)
			return
	v.phase = "step"
	v.due = _clock + v.data.duration + 9.0
	ctrl.command_wait_in_place(v.data.duration + 12.0)
	ctrl.command_step_to_world_position(v.slot.stop, _sit.bind(gid, tag))


func _sit(gid: String, tag: String) -> void:
	var v: Dictionary = guests.get(gid, {})
	if v.is_empty() or v.tag != tag or v.phase != "step":
		return
	var actor: HybridAnimal3D = v.animal
	var sprite := actor.sprite_3d
	var shadow := actor.contact_shadow
	v.original = [
		sprite.position, sprite.flip_h, shadow.position, shadow.visible, shadow.scale, actor.current_state
	]
	v.ctrl.owns_wait_pose = true
	v.phase = "use"
	v.started = _clock
	sprite.flip_h = v.slot.face < 0
	v.offset = Vector3.ZERO
	v.stride_time = 0.0
	v.walk_offset = Vector3.ZERO
	if v.data.clip == "idle" and v.data.id != "parasol":
		return
	# The controller stays on navigable ground. The sprite's own clip margin
	# already places the visible foot at its origin for each species.
	var wanted: Vector2 = v.slot.target
	var dz: float = v.site.uv.y - manager.layout.uv(actor.global_position).y
	var height: float = (v.data.pivot[1] - wanted.y) * v.data.size.y
	if v.data.lay_flat:
		dz += (wanted.y - 0.5) * v.data.size.y
		height = 0.045
	elif v.data.id == "parasol":
		# Stand just in front of the canopy plane, with feet on the ground.
		dz += 0.18
		height = 0.0
	else:
		dz += 0.07
		height += 0.07 / world.camera_rig.height_to_uv()
	v.offset = world._world(Vector2(0, dz), height)
	# Walk across the reserved, flat strip. Only the last half metre is
	# the short lift onto the cushion, independent of the depth of the bed.
	var reach := 0.0 if v.data.id == "parasol" else 0.48
	var distance := maxf(0.0, -dz - reach)
	v.walk_offset = world._world(Vector2(0, -distance))
	v.stride_time = distance / maxf(v.ctrl._move_speed, 0.5)
	v.due += 2.0 * v.stride_time
	v.ctrl.fsm.state_duration_sec += 2.0 * v.stride_time


func _pose(v: Dictionary) -> void:
	var t: float = _clock - v.started - v.stride_time
	var actor: HybridAnimal3D = v.animal
	var end: float = IN + v.data.duration
	var k := smoothstep(0.0, IN, t) * (1.0 - smoothstep(end, end + OUT, t))
	var offset: Vector3 = v.walk_offset.lerp(v.offset, k)
	if t < 0.0 or t > end + OUT:
		var remaining := maxf(-t, t - end - OUT)
		offset = v.walk_offset * (1.0 - clampf(remaining / maxf(v.stride_time, 0.001), 0.0, 1.0))
		var moved := actor.sprite_3d.position.distance_to(v.original[0] + offset)
		if moved > 0.0:
			actor.advance_walk_stride(moved, AnimalBehaviorController3D.GUEST_STRIDE_M, "walk")
	else:
		var desired: String = v.data.clip
		if desired == "drink" and (t < IN or t >= end - 0.65):
			desired = "sit"
		if actor.current_state != desired:
			actor.set_state(desired, true)
		if desired == "sit" and not v.data.lay_flat:
			offset.y += 0.10 * sin(PI * k)
	actor.sprite_3d.position = v.original[0] + offset
	actor.sprite_3d.flip_h = v.slot.face < 0
	if v.data.clip != "idle" or v.data.id == "parasol":
		actor.contact_shadow.position = v.original[2] + Vector3(offset.x, 0, offset.z)
		actor.contact_shadow.visible = k < 0.45 or v.data.lay_flat or v.data.id == "parasol"
	if t >= end + OUT + v.stride_time:
		_restore(v)
		v.used = true
		v.phase = "exit"
		v.ctrl.command_step_to_world_position(v.slot.exit, _finish.bind(v.gid, v.tag))


func _restore(v: Dictionary) -> void:
	if v.has("original") and is_instance_valid(v.ctrl):
		v.ctrl.owns_wait_pose = false
	if not v.has("original") or not is_instance_valid(v.animal):
		return
	var actor: HybridAnimal3D = v.animal
	actor.sprite_3d.position = v.original[0]
	actor.sprite_3d.flip_h = v.original[1]
	actor.set_state(v.original[5], true)
	actor.contact_shadow.position = v.original[2]
	actor.contact_shadow.visible = v.original[3]
	actor.contact_shadow.scale = v.original[4]
	v.erase("original")


func _finish(gid: String, tag: String) -> void:
	var v: Dictionary = guests.get(gid, {})
	if v.is_empty() or v.tag != tag or v.phase != "exit":
		return
	var iid: String = v.iid
	var completed: bool = v.get("used", false) and world._guest_stage.get(gid) == 3 and _clock <= v.due
	cancel(gid)
	if not is_instance_valid(v.ctrl) or not v.ctrl.active or world._guest_stage.get(gid) != 3:
		return
	world._guest_stage[gid] = 4
	world._plan_autonomous_step(gid, v.ctrl)
	if completed:
		manager.wallet.visit(iid)


func _fail(v: Dictionary) -> void:
	cancel(v.gid)
	if is_instance_valid(v.ctrl) and v.ctrl.active:
		world._garden_fallback[v.gid] = true
		world._plan_autonomous_step(v.gid, v.ctrl)


func cancel(gid: String) -> void:
	if not guests.has(gid):
		return
	var v: Dictionary = guests[gid]
	guests.erase(gid)
	if is_instance_valid(v.ctrl) and v.phase in ["step", "exit"]:
		v.ctrl.cancel_precision_motion()
	_restore(v)
	if _locks.get(v.iid, {}).get(v.slot.id) == v.tag:
		_locks[v.iid].erase(v.slot.id)
		if _locks[v.iid].is_empty():
			_locks.erase(v.iid)
			_cooldown[v.iid] = _clock + 18.0
	manager.decor_changed.emit()


func invalidate(iid: String) -> void:
	for v in guests.values():
		if v.iid == iid:
			_fail(v)
	_order.erase(iid)
	_cooldown.erase(iid)
	if _fresh == iid:
		_fresh = ""


func clear() -> void:
	for gid in guests.keys():
		cancel(gid)


func tick(delta: float) -> void:
	_clock += minf(delta, 0.05)
	if guests.is_empty():
		return
	for v in guests.values():
		if not is_instance_valid(v.ctrl) or not is_instance_valid(v.animal) or not v.ctrl.active:
			cancel(v.gid)
		elif not manager.sites.has(v.iid) or not is_instance_valid(manager._placed.get(v.iid)) or _clock > v.due:
			_fail(v)
		elif v.phase == "walk" and (
			v.ctrl.custom_destination_tag != v.tag or v.ctrl.get_state() != AnimalStateMachine3D.State.MOVING_TO_TARGET
		):
			cancel(v.gid)
		elif v.phase != "walk" and v.ctrl.get_state_name() != "WAITING":
			cancel(v.gid)
		elif v.phase == "use":
			_pose(v)
