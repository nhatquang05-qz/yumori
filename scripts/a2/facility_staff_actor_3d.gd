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

var _pos_tween: Tween = null
var _watermill_mode: bool = false
var _watermill_rest_timer: float = 0.0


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
	sprite_3d.sprite_frames = frames
	sprite_3d.pixel_size = StaffAnimationRegistry.BASE_PIXEL_SIZE * sc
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


func enable_watermill_schedule(initial_delay: float = 1.6) -> void:
	## Visual-only maintenance loop for B6 Watermill landmark (zero economy, queue, or orders).
	_watermill_mode = true
	_watermill_rest_timer = maxf(0.4, initial_delay)


func is_busy() -> bool:
	return _seq_idx >= 0 and _seq_idx < _seq_steps.size()


func get_current_frame() -> int:
	return sprite_3d.frame if sprite_3d != null else 0


func set_facing_left(face_left: bool) -> void:
	if sprite_3d != null:
		sprite_3d.flip_h = face_left


func move_to_local(target_local: Vector3, dur: float = 0.28) -> void:
	if _pos_tween != null and is_instance_valid(_pos_tween):
		_pos_tween.kill()
	if not is_inside_tree() or dur <= 0.01 or position.distance_to(target_local) < 0.02:
		position = target_local
		return
	_pos_tween = create_tween()
	_pos_tween.tween_property(self, "position", target_local, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func start_sequence(visit_id: String, guest_id: String, steps: Array[Dictionary]) -> int:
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
	## Immediately invalidates stale callbacks and returns cleanly to idle.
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
	if _pos_tween != null and is_instance_valid(_pos_tween):
		_pos_tween.kill()
	if return_home:
		position = _home_pos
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
		move_to_local(_home_pos, 0.25)
		set_facing_left(_home_flip_h)
		_enter_idle()
		return

	var st: Dictionary = _seq_steps[_seq_idx]
	var act: String = str(st.get("action", "idle"))
	if not StaffAnimationRegistry.has_action(role_id, act):
		push_error("FacilityStaffActor3D: unknown action '%s' for role '%s'" % [act, role_id])
		_advance_step()
		return

	if st.has("local_pos"):
		var tpos: Vector3 = st["local_pos"] as Vector3
		var mdur: float = float(st.get("move_dur", 0.22))
		move_to_local(tpos, mdur)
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
		sprite_3d.animation = StringName(act)
		sprite_3d.frame = 0
		sprite_3d.frame_progress = 0.0
		var pb: String = StaffAnimationRegistry.get_playback_mode(role_id, act)
		var base_fps: float = StaffAnimationRegistry.get_action_fps(role_id, act)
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

	if is_busy():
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

	# Visual-only Watermill maintenance cycle (B6): idle -> inspect -> repair -> oil -> rest
	if _watermill_mode:
		_watermill_rest_timer -= dt
		if _watermill_rest_timer <= 0.0:
			_watermill_rest_timer = 4.8 + fmod(_blink_timer * 1.13, 2.2)
			start_sequence("mill_maint", "watermill", [
				{"action": "inspect", "duration": 0.95},
				{"action": "repair",  "duration": 1.85},
				{"action": "oil",     "duration": 0.95},
			])
