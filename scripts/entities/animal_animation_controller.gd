class_name AnimalAnimationController
extends Node

## Manages the 7 standardized character animation states on an AnimatedSprite2D.
## Supports per-species/per-state FPS overrides via speed_scale (allowing shared SpriteFrames),
## flicker-free transitions (never resets already-playing state), and per-state foot anchoring.

signal animation_state_changed(new_state: String)

var _sprite: AnimatedSprite2D = null
var _frames: SpriteFrames = null
var _foot_margins: Dictionary = {}
var _fps_overrides: Dictionary = {}
var _current_state: String = ""
var _return_state: String = ""
var _temp_timer: float = 0.0


func setup(
	sprite: AnimatedSprite2D,
	frames: SpriteFrames,
	foot_margins_by_state: Dictionary,
	fps_overrides: Dictionary = {}
) -> void:
	_sprite = sprite
	_frames = frames
	_foot_margins = foot_margins_by_state.duplicate()
	_fps_overrides = fps_overrides.duplicate()
	_current_state = ""
	_return_state = ""
	_temp_timer = 0.0

	if _sprite != null:
		_sprite.sprite_frames = _frames
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func _process(delta: float) -> void:
	if _temp_timer > 0.0:
		_temp_timer -= delta
		if _temp_timer <= 0.0:
			_temp_timer = 0.0
			var target: String = _return_state if not _return_state.is_empty() else "idle"
			_return_state = ""
			set_state(target)


func set_state(state: String, force_restart: bool = false) -> bool:
	if _sprite == null or _frames == null:
		return false

	var normalized: String = state.to_lower()
	if not CharacterAnimationBuilder.is_standard_state(normalized):
		push_warning("AnimalAnimationController: Unknown animation state '%s'." % state)
		return false

	var anim_name := StringName(normalized)
	if not _frames.has_animation(anim_name):
		push_warning("AnimalAnimationController: SpriteFrames missing animation '%s'." % normalized)
		return false

	# Cancel pending temporary return if an explicit state change is requested.
	if _temp_timer > 0.0 and normalized != _current_state:
		_temp_timer = 0.0
		_return_state = ""

	# Prevent flickering and unnecessary animation resets every frame.
	if normalized == _current_state and _sprite.is_playing() and not force_restart:
		return true

	_current_state = normalized
	var margin: float = float(_foot_margins.get(normalized, 0.0))
	AssetAnchorHelper.configure_animated_sprite_foot_anchor(_sprite, _frames, anim_name, margin)
	_apply_fps_for_state(normalized, anim_name)
	_sprite.play(anim_name)
	animation_state_changed.emit(_current_state)
	return true


func play_temporary_state(state: String, duration_sec: float = 1.6) -> bool:
	if _current_state != state and _return_state.is_empty():
		_return_state = _current_state if not _current_state.is_empty() else "idle"
	var ok: bool = set_state(state, false)
	if ok:
		_temp_timer = maxf(0.1, duration_sec)
	return ok


func set_state_fps(state: String, fps: float) -> void:
	if fps <= 0.0:
		return
	var normalized: String = state.to_lower()
	_fps_overrides[normalized] = fps
	if normalized == _current_state and _frames != null:
		_apply_fps_for_state(normalized, StringName(normalized))


func set_facing_left(facing_left: bool) -> void:
	if _sprite != null:
		_sprite.flip_h = facing_left


func get_current_state() -> String:
	return _current_state


func get_current_frame_size() -> Vector2:
	if _frames == null or _current_state.is_empty():
		return Vector2(96.0, 128.0)
	var anim_name := StringName(_current_state)
	if not _frames.has_animation(anim_name) or _frames.get_frame_count(anim_name) <= 0:
		return Vector2(96.0, 128.0)
	var tex: Texture2D = _frames.get_frame_texture(anim_name, 0)
	return tex.get_size() if tex != null else Vector2(96.0, 128.0)


func stop_and_reset() -> void:
	_temp_timer = 0.0
	_return_state = ""
	_current_state = ""
	if _sprite != null:
		_sprite.stop()


func _apply_fps_for_state(state: String, anim_name: StringName) -> void:
	var base_fps: float = maxf(_frames.get_animation_speed(anim_name), 0.1)
	var desired_fps: float = float(_fps_overrides.get(state, base_fps))
	_sprite.speed_scale = clampf(desired_fps / base_fps, 0.1, 4.0)
