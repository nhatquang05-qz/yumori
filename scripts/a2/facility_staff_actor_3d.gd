class_name FacilityStaffActor3D
extends Node3D

## Concept A2 Facility Staff Actor (Phases B2-B6).
## Uses shared SpriteFrames from StaffAnimationRegistry (1024x256 -> 4x 256x256 AtlasTextures, pivot 128,241).
## Supports:
##  - blink_once (offset per-actor idle blink without resetting F0 each tick)
##  - once (0-1-2-3 single pass)
##  - pingpong_once (0-1-2-3-2-1-0 single pass)
##  - while_active (loops strictly while executing an active work step)
##  - Visit-bound multi-step sequences with per-frame callbacks & cancellation tokens (never creates revenue/orders!)
##  - Optional local visual-only maintenance schedule for Watermill landmark (B6).

signal work_started

signal action_changed(role_id: String, action_name: String)

var role_id: String = ""
var current_action: String = "idle"
var active_visit_id: String = ""
var active_guest_id: String = ""
var sprite_3d: AnimatedSprite3D = null

var _home_pos: Vector3 = Vector3.ZERO
var _home_flip_h: bool = false
var _seq_token: int = 0
var _seq_steps: Array[Dictionary] = []
var _seq_idx: int = -1
var _step_elapsed: float = 0.0
var _step_duration: float = 0.0
var _step_on_frame: Callable = Callable()
var _step_on_done: Callable = Callable()
var _last_reported_frame: int = -1

var _blink_period: float = 4.6
var _blink_timer: float = 0.0
var _blinking: bool = false

var _walk_active: bool = false
var _walk_pose_ready: bool = false
var _walk_target_local: Vector3 = Vector3.ZERO
var _walk_stride_m: float = 0.44
var _walk_stride_accum: float = 0.0
var _walk_speed_mps: float = 2.15
var _walk_anim_name: String = "walk"
var _walk_pending_step: Dictionary = {}
var _walk_returning_home: bool = false
var _walk_frame_advances: int = 0
var _watermill_mode: bool = false
var _watermill_stance: Vector3
var _watermill_rest_timer: float = 0.0
var _base_pixel_size: float = 0.0


func _apply_action_visual_scale(act: String) -> void:
	if sprite_3d != null and _base_pixel_size > 0.0 and not role_id.is_empty():
		sprite_3d.pixel_size = _base_pixel_size * StaffAnimationRegistry.get_action_visual_scale(role_id, act)


func setup(p_role_id: String, home_local_pos: Vector3, actor_index: int = 0, default_flip_h: bool = false) -> bool:
	role_id = p_role_id
	_home_pos = home_local_pos
	_home_flip_h = default_flip_h
	position = home_local_pos
	var sp_tag: String = str(StaffAnimationRegistry.get_role_spec(p_role_id).get("species_id", p_role_id))
	name = "FacilityStaff_" + sp_tag

	var frames: SpriteFrames = StaffAnimationRegistry.get_or_build_sprite_frames(p_role_id)
	if frames == null:
		return false

	if sprite_3d == null:
		sprite_3d = AnimatedSprite3D.new()
		sprite_3d.name = "Sprite3D"
		add_child(sprite_3d)

	var sc: float = StaffAnimationRegistry.get_role_render_scale(p_role_id)
	_base_pixel_size = StaffAnimationRegistry.BASE_PIXEL_SIZE * sc
	sprite_3d.sprite_frames = frames
	sprite_3d.pixel_size = _base_pixel_size
	sprite_3d.centered = false
	sprite_3d.offset = Vector2(-StaffAnimationRegistry.FRAME_WIDTH * 0.5, -StaffAnimationRegistry.FOOT_MARGIN_PX)
	sprite_3d.flip_h = default_flip_h
	sprite_3d.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite_3d.alpha_scissor_threshold = 0.35
	sprite_3d.shaded = false
	sprite_3d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite_3d.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR

	# Stagger idle blink rhythms per staff instance so nobody blinks in lockstep
	_blink_period = 4.2 + float(actor_index % 9) * 0.43
	_blink_timer = fmod(float(actor_index) * 1.37 + absf(home_local_pos.x) * 0.61, _blink_period)

	_enter_idle()
	return true


func enable_watermill_schedule(stance: Vector3, initial_delay: float = 1.6) -> void:
	## Visual-only maintenance loop for B6 Watermill landmark (zero economy, queue, or orders).
	_watermill_stance = stance
	_watermill_mode = true
	_watermill_rest_timer = maxf(0.4, initial_delay)


func is_busy() -> bool:
	return (_seq_idx >= 0 and _seq_idx < _seq_steps.size()) or (_walk_active and not _walk_returning_home)


func can_walk() -> bool:
	return StaffAnimationRegistry.has_action(role_id, "walk")


func get_walk_frame_advances() -> int:
	return _walk_frame_advances


func get_current_frame() -> int:
	return sprite_3d.frame if sprite_3d != null else 0


func set_facing_left(face_left: bool) -> void:
	if sprite_3d != null:
		sprite_3d.flip_h = face_left


func _start_physical_walk(target_local: Vector3, anim_name: String, pending_step: Dictionary, returning_home: bool) -> bool:
	## Genuine stride-coupled local-space walk (only for roles with real walk/serve strips).
	## Stationary roles NEVER glide or translate horizontally!
	if not can_walk():
		return false
	var target_clean := Vector3(target_local.x, _home_pos.y, target_local.z)
	var d_xz: float = Vector2(target_clean.x - position.x, target_clean.z - position.z).length()
	if d_xz <= 0.05:
		return false
	var use_anim: String = anim_name if StaffAnimationRegistry.has_action(role_id, anim_name) else "walk"
	var already_walking_same: bool = _walk_active and _walk_anim_name == use_anim
	_walk_active = true
	_walk_pose_ready = already_walking_same
	_walk_target_local = target_clean
	_walk_stride_m = clampf(d_xz * 0.62, 0.10, 0.80)
	_walk_speed_mps = clampf(1.15 * clampf(d_xz / 0.40, 0.48, 1.0), 0.38, 1.15)
	var walk_budget := float(pending_step.get("walk_seconds", 0.0))
	if walk_budget > 0.0:
		# Keep the approach and its final slowdown inside this work step's budget.
		_walk_speed_mps = maxf(_walk_speed_mps, (d_xz + 0.20) / walk_budget)
	_walk_anim_name = use_anim
	_walk_pending_step = pending_step
	_walk_returning_home = returning_home
	current_action = use_anim
	var dx: float = target_clean.x - position.x
	if absf(dx) > 0.02:
		set_facing_left(dx < 0.0)
	if not already_walking_same and sprite_3d != null and sprite_3d.sprite_frames != null and sprite_3d.sprite_frames.has_animation(StringName(use_anim)):
		_apply_action_visual_scale(use_anim)
		sprite_3d.animation = StringName(use_anim)
		sprite_3d.stop()
		sprite_3d.speed_scale = 0.0
		var fc: int = maxi(1, sprite_3d.sprite_frames.get_frame_count(StringName(use_anim)))
		var start_f: int = 1 if fc >= 2 else 0
		sprite_3d.frame = start_f
		sprite_3d.frame_progress = 0.0
		_walk_stride_accum = float(start_f) * (_walk_stride_m / float(fc))
	action_changed.emit(role_id, use_anim)
	return true


func start_sequence(visit_id: String, guest_id: String, steps: Array[Dictionary]) -> int:
	work_started.emit()
	## Starts a visit-bound multi-step staff animation sequence and invalidates any previous callbacks.
	cancel_sequence(false)
	if steps.is_empty() or sprite_3d == null:
		return _seq_token
	_seq_token += 1
	active_visit_id = visit_id
	active_guest_id = guest_id
	_seq_steps = steps.duplicate(true)
	_seq_idx = -1
	_advance_step()
	return _seq_token


func cancel_sequence(return_home: bool = true) -> void:
	## Immediately invalidates stale callbacks and returns cleanly to idle (walking home if mobile, never teleporting!).
	_seq_token += 1
	active_visit_id = ""
	active_guest_id = ""
	_seq_steps.clear()
	_seq_idx = -1
	_step_elapsed = 0.0
	_step_duration = 0.0
	_step_on_frame = Callable()
	_step_on_done = Callable()
	_last_reported_frame = -1
	_walk_active = false
	_walk_pose_ready = false
	_walk_pending_step = {}
	_walk_returning_home = false
	if return_home:
		if is_inside_tree() and can_walk() and Vector2(_home_pos.x - position.x, _home_pos.z - position.z).length() > 0.0005:
			_start_physical_walk(_home_pos, "walk", {}, true)
			return
		set_facing_left(_home_flip_h)
	_enter_idle()


func cancel_if_visit(visit_id: String, return_home: bool = true) -> bool:
	if not visit_id.is_empty() and active_visit_id == visit_id:
		cancel_sequence(return_home)
		return true
	return false


func cancel_if_guest(guest_id: String, return_home: bool = true) -> bool:
	if not guest_id.is_empty() and active_guest_id == guest_id:
		cancel_sequence(return_home)
		return true
	return false


func _exit_tree() -> void:
	cancel_sequence(false)


func _enter_idle() -> void:
	current_action = "idle"
	_blinking = false
	_apply_action_visual_scale("idle")
	if sprite_3d != null and sprite_3d.sprite_frames != null and sprite_3d.sprite_frames.has_animation(&"idle"):
		sprite_3d.animation = &"idle"
		sprite_3d.stop()
		sprite_3d.frame = 0
		sprite_3d.frame_progress = 0.0
	action_changed.emit(role_id, "idle")


func _advance_step() -> void:
	var token: int = _seq_token
	_seq_idx += 1
	if _seq_idx >= _seq_steps.size():
		active_visit_id = ""
		active_guest_id = ""
		_seq_steps.clear()
		_seq_idx = -1
		_step_on_frame = Callable()
		_step_on_done = Callable()
		_last_reported_frame = -1
		if can_walk() and Vector2(_home_pos.x - position.x, _home_pos.z - position.z).length() > 0.0005:
			_start_physical_walk(_home_pos, "walk", {}, true)
		else:
			set_facing_left(_home_flip_h)
			_enter_idle()
		return

	var st: Dictionary = _seq_steps[_seq_idx]
	var act: String = str(st.get("action", "idle"))
	if not StaffAnimationRegistry.has_action(role_id, act):
		push_error("FacilityStaffActor3D: unknown action '%s' for role '%s'" % [act, role_id])
		_advance_step()
		return

	if st.has("local_pos") and can_walk():
		var tpos: Vector3 = st["local_pos"] as Vector3
		var carry_anim: String = str(st.get("walk_anim", "walk"))
		if _start_physical_walk(tpos, carry_anim, st, false):
			return

	_begin_work_step(st, token)


func _begin_work_step(st: Dictionary, token: int) -> void:
	if token != _seq_token:
		return
	var act: String = str(st.get("action", "idle"))
	if st.has("flip_h"):
		set_facing_left(bool(st["flip_h"]))

	current_action = act
	_step_elapsed = 0.0
	var natural_dur: float = StaffAnimationRegistry.get_action_natural_duration(role_id, act)
	_step_duration = float(st.get("duration", natural_dur))
	_step_on_frame = st.get("on_frame", Callable()) as Callable
	_step_on_done = st.get("on_done", Callable()) as Callable
	_last_reported_frame = -1

	if sprite_3d != null and sprite_3d.sprite_frames != null and sprite_3d.sprite_frames.has_animation(StringName(act)):
		_apply_action_visual_scale(act)
		sprite_3d.animation = StringName(act)
		sprite_3d.frame = 0
		sprite_3d.frame_progress = 0.0
		var pb: String = StaffAnimationRegistry.get_playback_mode(role_id, act)
		if pb in ["once", "pingpong_once"] and _step_duration > 0.05 and natural_dur > 0.05:
			sprite_3d.speed_scale = clampf(natural_dur / _step_duration, 0.45, 2.0)
		else:
			sprite_3d.speed_scale = 1.0
		sprite_3d.play(StringName(act))
		_report_frame_if_changed(token)

	var on_start: Variant = st.get("on_start", Callable())
	if on_start is Callable and (on_start as Callable).is_valid() and token == _seq_token:
		(on_start as Callable).call()

	action_changed.emit(role_id, act)


func _report_frame_if_changed(token: int) -> void:
	if token != _seq_token or sprite_3d == null:
		return
	var f: int = sprite_3d.frame
	if f != _last_reported_frame:
		_last_reported_frame = f
		if _step_on_frame.is_valid():
			_step_on_frame.call(f)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or sprite_3d == null:
		return
	var dt: float = minf(delta, 0.05)

	if _walk_active:
		var tok_w: int = _seq_token
		_walk_pose_ready = true
		var to_w := Vector3(_walk_target_local.x - position.x, 0.0, _walk_target_local.z - position.z)
		var dist_w: float = to_w.length()
		if dist_w > 0.0005:
			var approach_f: float = clampf(dist_w / 0.24, 0.45, 1.0)
			var step_w: float = minf(_walk_speed_mps * approach_f * dt, dist_w)
			var dir_w: Vector3 = to_w / dist_w
			position = Vector3(position.x + dir_w.x * step_w, position.y, position.z + dir_w.z * step_w)
			if absf(dir_w.x) > 0.02:
				set_facing_left(dir_w.x < 0.0)
			if sprite_3d.sprite_frames != null and sprite_3d.sprite_frames.has_animation(StringName(_walk_anim_name)):
				var fc_w: int = maxi(1, sprite_3d.sprite_frames.get_frame_count(StringName(_walk_anim_name)))
				var spf: float = maxf(_walk_stride_m / float(fc_w), 0.01)
				var prev_fw: int = sprite_3d.frame
				_walk_stride_accum += step_w
				var next_fw: int = int(floor(_walk_stride_accum / spf)) % fc_w
				sprite_3d.frame = next_fw
				sprite_3d.frame_progress = 0.0
				if next_fw != prev_fw:
					_walk_frame_advances += 1
		var rem_w: float = Vector2(_walk_target_local.x - position.x, _walk_target_local.z - position.z).length()
		if rem_w <= 0.0005:
			_walk_active = false
			_walk_pose_ready = false
			if _walk_returning_home:
				_walk_returning_home = false
				set_facing_left(_home_flip_h)
				_enter_idle()
			else:
				var pend: Dictionary = _walk_pending_step
				_walk_pending_step = {}
				if not pend.is_empty() and tok_w == _seq_token:
					_begin_work_step(pend, tok_w)
		return

	if _seq_idx >= 0 and _seq_idx < _seq_steps.size():
		var token: int = _seq_token
		_step_elapsed += dt
		_report_frame_if_changed(token)
		if token != _seq_token:
			return
		var pb: String = StaffAnimationRegistry.get_playback_mode(role_id, current_action)
		var finished_by_anim: bool = (pb in ["once", "pingpong_once"]) and not sprite_3d.is_playing() and _step_elapsed >= _step_duration * 0.85
		if _step_elapsed >= _step_duration or finished_by_anim:
			var done_cb: Callable = _step_on_done
			_step_on_done = Callable()
			_step_on_frame = Callable()
			if done_cb.is_valid():
				done_cb.call()
			if token == _seq_token:
				_advance_step()
		return

	# Idle blink_once: hold F0, occasionally blink F0->1->2->3 then rest back on F0 (never reset every tick!)
	_blink_timer += dt
	if not _blinking:
		if _blink_timer >= _blink_period:
			_blink_timer = 0.0
			_blinking = true
			if sprite_3d.sprite_frames != null and sprite_3d.sprite_frames.has_animation(&"idle"):
				sprite_3d.speed_scale = 1.6
				sprite_3d.frame = 0
				sprite_3d.play(&"idle")
	else:
		if not sprite_3d.is_playing():
			_blinking = false
			sprite_3d.frame = 0
			sprite_3d.frame_progress = 0.0

	# Visual-only Watermill maintenance cycle (B6 + B7.1/B7.2): dry-bank walk -> inspect -> repair -> oil -> walk home
	if _watermill_mode:
		_watermill_rest_timer -= dt
		if _watermill_rest_timer <= 0.0:
			_watermill_rest_timer = 4.8 + fmod(_blink_timer * 1.13, 2.2)
			start_sequence("mill_maint", "watermill", [
				{"action": "inspect", "duration": 0.95, "local_pos": _watermill_stance, "flip_h": true},
				{"action": "repair",  "duration": 1.85, "local_pos": _watermill_stance, "flip_h": true},
				{"action": "oil",     "duration": 0.95, "local_pos": _watermill_stance, "flip_h": true},
			])
