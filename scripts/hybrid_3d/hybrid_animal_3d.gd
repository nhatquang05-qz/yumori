class_name HybridAnimal3D
extends Node3D

## Hybrid 3D Animal Entity: renders Yumori's official 2D animated animals inside a 3D world
## using AnimatedSprite3D (Y-billboard, alpha prepass depth occlusion, real 3D lighting),
## soft ground contact shadow, and NavigationAgent3D pathfinding.

signal state_changed(species_id: String, new_state: String)

const DEFAULT_PIXEL_SIZE: float = 0.011
const WATERLINE_SHADER_PATH: String = "res://shaders/master_world/animal_waterline.gdshader"
const UI_ICON_DIR: String = "res://yumori_ui/art/"
const RECEIVE_TICKET_FRAMES: Dictionary = {"shiba": 1, "bear": 1}
const BAKED_BATH_RIPPLE_SPECIES: PackedStringArray = [
	"shiba", "cat", "bear", "tanuki",
	"hamster", "duck", "squirrel", "hedgehog", "fox", "red_panda",
	"panda", "koala", "deer", "penguin", "arctic_fox", "polar_bear", "lop_rabbit",
]
const BAKED_HAPPY_SHADOW_SPECIES: PackedStringArray = [
	"hamster", "duck", "squirrel", "hedgehog", "fox", "red_panda",
	"panda", "koala", "deer", "penguin", "arctic_fox", "polar_bear", "lop_rabbit",
]

@export var move_speed_3d: float = 2.4
@export var arrival_distance: float = 0.45

var concept_art: bool = false
var species_id: String = ""
var species_data: AnimalSpeciesData = null
var current_state: String = "idle"
var ai_active: bool = false
var is_submerged_in_bath: bool = false

@onready var sprite_3d: AnimatedSprite3D = $CharacterSprite3D
@onready var contact_shadow: MeshInstance3D = $ContactShadow
@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D

var _foot_margins: Dictionary = {}
var _fps_overrides: Dictionary = {}
var _velocity: Vector3 = Vector3.ZERO
var _target_pos: Vector3 = Vector3.ZERO
var _wander_points: Array[Vector3] = []
var _idle_timer: float = 0.0
var _is_moving: bool = false
var _path_wait_frames: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _waterline_mat: ShaderMaterial = null
var _badge_sprite: Sprite3D = null
var _badge_tween: Tween = null
var _one_shot_token: int = 0
var _one_shot_done_cb: Callable = Callable()
var _one_shot_frame_cb: Callable = Callable()
var _one_shot_anim: StringName = &""

static var _shared_shadow_material: StandardMaterial3D = null


func _ready() -> void:
	_rng.randomize()
	_setup_contact_shadow()


func configure(
	p_species_data: AnimalSpeciesData,
	asset_registry: AssetRegistry,
	initial_state: String = "idle"
) -> bool:
	if p_species_data == null or asset_registry == null:
		return false

	species_data = p_species_data
	species_id = p_species_data.id
	name = "HybridAnimal3D_%s" % species_id
	move_speed_3d = clampf(p_species_data.move_speed / 28.0, 1.4, 3.6)
	_fps_overrides = p_species_data.animation_fps.duplicate()

	if concept_art:
		return _configure_concept_frames()

	var frames := SpriteFrames.new()
	if frames.has_animation(&"default") and frames.get_frame_count(&"default") == 0:
		frames.remove_animation(&"default")

	_foot_margins.clear()
	var built_any: bool = false
	for state: String in CharacterAnimationBuilder.STANDARD_STATES:
		var asset_id: String = p_species_data.get_asset_id(state)
		var entry: AssetEntry = asset_registry.get_entry(asset_id)
		if entry == null:
			continue
		var res: SpriteFrames = asset_registry.build_character_sprite_frames(asset_id, frames)
		if res != null and frames.has_animation(StringName(state)):
			_foot_margins[state] = entry.foot_margin_px
			built_any = true

	if not built_any:
		return false

	sprite_3d.sprite_frames = frames
	sprite_3d.pixel_size = DEFAULT_PIXEL_SIZE * p_species_data.size_scale
	sprite_3d.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite_3d.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite_3d.alpha_scissor_threshold = 0.42
	sprite_3d.shaded = true
	sprite_3d.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	sprite_3d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	if contact_shadow != null:
		var s: float = 0.85 * p_species_data.size_scale
		contact_shadow.scale = Vector3(s, 1.0, s)

	set_state(initial_state, true)
	return true


## Staff and supported visitors share the normal HybridAnimal3D state and foot-anchor API.
## Loads all 10 guest animations (walk, idle, sit, sleep, massage, receive, happy, eat, drink, bath)
## plus staff actions and preserves fallback cues (rest, relax, greet, browse).
func _configure_concept_frames() -> bool:
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	_fps_overrides.clear()
	_foot_margins.clear()
	var speeds := {"walk": 7.0, "serve": 7.0, "idle": 1.5, "sit": 2.0, "sleep": 1.5, "massage": 2.0, "receive": 4.0, "happy": 5.0}
	for action: String in ["walk", "idle", "sit", "sleep", "massage", "receive", "happy", "prep", "work", "serve", "pour", "drink", "eat", "bath", "soup", "bow"]:
		var path := "animals/chr_%s_%s" % [species_id, action]
		if not ResourceLoader.exists(ConceptArt.ROOT + path + ".png"):
			continue
		var sheet := ConceptArt.texture(path)
		frames.add_animation(action)
		frames.set_animation_speed(action, float(speeds.get(action, 4.0)))
		frames.set_animation_loop(action, action not in ["happy", "receive"])
		_foot_margins[action] = 15
		for index in range(4):
			var cell := AtlasTexture.new()
			cell.atlas = sheet
			cell.region = Rect2(index * 256, 0, 256, 256)
			cell.filter_clip = true
			frames.add_frame(action, cell)
	if not frames.has_animation(&"walk"):
		return false
	if not frames.has_animation(&"idle"):
		frames.add_animation(&"idle")
		frames.set_animation_speed(&"idle", 1.5)
		frames.add_frame(&"idle", frames.get_frame_texture(&"walk", 1))
	else:
		frames.set_animation_speed(&"idle", 1.5)
		# Preserve fallback cues built from idle poses for any state/species lacking dedicated sheets.
		var cues := {"rest": [0, 1, 1, 1, 2, 2, 1, 1], "relax": [0, 1, 2, 1, 1, 1], "greet": [0, 1, 2, 2, 3, 0], "browse": [0, 2, 2, 3, 0, 1, 0]}
		for cue: String in cues:
			if frames.has_animation(cue):
				continue
			frames.add_animation(cue)
			frames.set_animation_speed(cue, 1.6 if cue == "rest" else 2.6)
			_foot_margins[cue] = 15
			for pose in cues[cue]:
				frames.add_frame(cue, frames.get_frame_texture(&"idle", pose))
		var stance := frames.get_frame_texture(&"idle", 0)
		for hold in 4:
			frames.add_frame(&"idle", stance)
	_foot_margins["idle"] = 15
	var sc: float = clampf(species_data.size_scale, 0.85, 1.18) if species_data != null else 1.0
	sprite_3d.sprite_frames = frames
	sprite_3d.pixel_size = 0.0064 * sc
	sprite_3d.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite_3d.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite_3d.alpha_scissor_threshold = 0.35
	sprite_3d.shaded = false
	if contact_shadow != null:
		var sh_s: float = 0.85 * sc
		contact_shadow.scale = Vector3(sh_s, 1.0, sh_s)
	return set_state("idle", true)


func get_receive_ticket_frame() -> int:
	return int(RECEIVE_TICKET_FRAMES.get(species_id, 2))


func has_baked_bath_ripple() -> bool:
	return concept_art and BAKED_BATH_RIPPLE_SPECIES.has(species_id)


func cancel_one_shot() -> void:
	_one_shot_token += 1
	_one_shot_done_cb = Callable()
	_one_shot_frame_cb = Callable()
	_one_shot_anim = &""
	if sprite_3d != null:
		if sprite_3d.animation_finished.is_connected(_on_one_shot_finished):
			sprite_3d.animation_finished.disconnect(_on_one_shot_finished)
		if sprite_3d.frame_changed.is_connected(_on_one_shot_frame_changed):
			sprite_3d.frame_changed.disconnect(_on_one_shot_frame_changed)


func play_once_then(anim_name: String, on_done: Callable, on_frame_cb: Callable = Callable()) -> bool:
	## Plays a non-looping animation ('receive' or 'happy') exactly ONCE and invokes on_done upon completion.
	## Guaranteed safe escape via fallback timeout and full cancellation on cancel_one_shot().
	cancel_one_shot()
	var normalized: String = anim_name.to_lower()
	if sprite_3d == null or sprite_3d.sprite_frames == null or not sprite_3d.sprite_frames.has_animation(StringName(normalized)):
		if on_done.is_valid():
			on_done.call()
		return false
	var tok: int = _one_shot_token
	_one_shot_anim = StringName(normalized)
	_one_shot_done_cb = on_done
	_one_shot_frame_cb = on_frame_cb
	if not sprite_3d.animation_finished.is_connected(_on_one_shot_finished):
		sprite_3d.animation_finished.connect(_on_one_shot_finished)
	if on_frame_cb.is_valid() and not sprite_3d.frame_changed.is_connected(_on_one_shot_frame_changed):
		sprite_3d.frame_changed.connect(_on_one_shot_frame_changed)
	set_state(normalized, true)
	if on_frame_cb.is_valid():
		on_frame_cb.call(sprite_3d.frame)
	# Safety timer ensures no guest can ever stall even if paused/interrupted at low FPS
	var fps: float = maxf(sprite_3d.sprite_frames.get_animation_speed(_one_shot_anim), 1.0)
	var fc: int = maxi(1, sprite_3d.sprite_frames.get_frame_count(_one_shot_anim))
	var max_wait: float = float(fc) / fps + 0.35
	if is_inside_tree():
		var t: SceneTreeTimer = get_tree().create_timer(max_wait)
		t.timeout.connect(func() -> void:
			if tok == _one_shot_token and _one_shot_anim == StringName(normalized):
				_finish_one_shot()
		)
	return true


func _on_one_shot_frame_changed() -> void:
	if _one_shot_frame_cb.is_valid() and sprite_3d != null and sprite_3d.animation == _one_shot_anim:
		_one_shot_frame_cb.call(sprite_3d.frame)


func _on_one_shot_finished() -> void:
	if sprite_3d != null and sprite_3d.animation == _one_shot_anim:
		_finish_one_shot()


func _finish_one_shot() -> void:
	var cb: Callable = _one_shot_done_cb
	cancel_one_shot()
	if cb.is_valid():
		cb.call()


func set_state(state: String, force_restart: bool = false) -> bool:
	if sprite_3d == null or sprite_3d.sprite_frames == null:
		return false
	var normalized: String = state.to_lower()
	var anim_name := StringName(normalized)
	if not sprite_3d.sprite_frames.has_animation(anim_name):
		return false
	if normalized == current_state and sprite_3d.is_playing() and not force_restart:
		return true

	current_state = normalized
	var tex: Texture2D = sprite_3d.sprite_frames.get_frame_texture(anim_name, 0)
	sprite_3d.centered = false
	if tex != null:
		var margin: float = float(_foot_margins.get(normalized, 0.0))
		sprite_3d.offset = Vector2(-tex.get_width() * 0.5, -margin)

	var base_fps: float = maxf(sprite_3d.sprite_frames.get_animation_speed(anim_name), 0.1)
	var desired_fps: float = float(_fps_overrides.get(normalized, base_fps))
	sprite_3d.speed_scale = clampf(desired_fps / base_fps, 0.1, 4.0)
	if force_restart or normalized in ["receive", "happy"]:
		sprite_3d.frame = 0
		sprite_3d.frame_progress = 0.0
	sprite_3d.play(anim_name)
	if contact_shadow != null and not is_submerged_in_bath and normalized != "bath":
		var hide_shadow: bool = concept_art and (
			normalized in ["sleep", "massage"]
			or (normalized == "happy" and BAKED_HAPPY_SHADOW_SPECIES.has(species_id))
		)
		contact_shadow.visible = not hide_shadow
	if is_submerged_in_bath:
		_sync_waterline_frame_texture()
	state_changed.emit(species_id, current_state)
	return true


func set_waterline_submersion(enabled: bool, _clip_bottom_ratio: float = 0.28) -> void:
	## Keeps native AnimatedSprite3D BILLBOARD_FIXED_Y + ALPHA_CUT_DISCARD + 4-frame bath animation
	## completely intact so the opaque horizontal PoolWaterSurface Z-buffer clips the submerged lower
	## body cleanly along an exact horizontal waterline (zero diagonal skew or UV distortion!).
	is_submerged_in_bath = enabled
	if sprite_3d == null:
		return
	sprite_3d.material_override = null
	if enabled:
		sprite_3d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if contact_shadow != null:
			contact_shadow.visible = false
	else:
		sprite_3d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if contact_shadow != null:
			contact_shadow.visible = true


func show_status_badge(icon_key: String, duration: float = 1.6) -> void:
	## Subtle, cozy diegetic icon floating briefly above the guest (e.g. "water", "heart", "quest", "shop").
	if concept_art:
		return # The A2 pack has no service-status badges.
	var path: String = UI_ICON_DIR + "ui_" + icon_key + ".png"
	if not ResourceLoader.exists(path):
		return
	var tex: Texture2D = load(path) as Texture2D
	if tex == null:
		return
	if _badge_sprite == null or not is_instance_valid(_badge_sprite):
		_badge_sprite = Sprite3D.new()
		_badge_sprite.name = "StatusBadge3D"
		_badge_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_badge_sprite.pixel_size = 0.0022
		_badge_sprite.no_depth_test = true
		_badge_sprite.render_priority = 10
		_badge_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_badge_sprite)
	if _badge_tween != null and _badge_tween.is_valid():
		_badge_tween.kill()
	_badge_sprite.texture = tex
	_badge_sprite.position = Vector3(0.0, 1.55, 0.0)
	_badge_sprite.modulate = Color(1.0, 1.0, 1.0, 0.95)
	_badge_sprite.visible = true
	_badge_tween = create_tween()
	_badge_tween.set_parallel(true)
	_badge_tween.tween_property(_badge_sprite, "position:y", 1.92, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_badge_tween.tween_property(_badge_sprite, "modulate:a", 0.0, duration).set_delay(duration * 0.45)
	_badge_tween.chain().tween_callback(func() -> void:
		if _badge_sprite != null and is_instance_valid(_badge_sprite):
			_badge_sprite.visible = false
	)


func _sync_waterline_frame_texture() -> void:
	if _waterline_mat == null or sprite_3d == null or sprite_3d.sprite_frames == null:
		return
	var anim: StringName = sprite_3d.animation
	if not sprite_3d.sprite_frames.has_animation(anim):
		return
	var frame_tex: Texture2D = sprite_3d.sprite_frames.get_frame_texture(anim, sprite_3d.frame)
	if frame_tex != null:
		_waterline_mat.set_shader_parameter("albedo_tex", frame_tex)
	_waterline_mat.set_shader_parameter("flip_h", sprite_3d.flip_h)


func start_wander_ai(wander_points: Array[Vector3]) -> void:
	_wander_points = wander_points.duplicate()
	ai_active = true
	_pick_next_target()


func move_to(world_target: Vector3) -> void:
	_target_pos = world_target
	if nav_agent != null:
		nav_agent.target_position = world_target
		_path_wait_frames = 1
	_is_moving = true
	set_state("walk")


func _process(delta: float) -> void:
	if is_submerged_in_bath:
		_sync_waterline_frame_texture()
	if not ai_active:
		return
	var dt: float = minf(delta, 0.05)

	if not _is_moving:
		_idle_timer -= dt
		if _idle_timer <= 0.0:
			_pick_next_target()
		return

	if _path_wait_frames > 0:
		_path_wait_frames -= 1
		return

	var dist_xz: float = Vector2(position.x - _target_pos.x, position.z - _target_pos.z).length()
	if dist_xz <= arrival_distance or (nav_agent != null and nav_agent.is_navigation_finished()):
		_is_moving = false
		_velocity = Vector3.ZERO
		_idle_timer = _rng.randf_range(1.8, 4.0)
		set_state("idle")
		return

	var next_pos: Vector3 = nav_agent.get_next_path_position() if nav_agent != null else _target_pos
	var to_next: Vector3 = next_pos - position
	to_next.y = 0.0
	if to_next.length_squared() < 0.001:
		to_next = Vector3(_target_pos.x - position.x, 0.0, _target_pos.z - position.z)

	var desired_vel: Vector3 = to_next.normalized() * move_speed_3d
	_velocity = _velocity.lerp(desired_vel, 1.0 - exp(-8.0 * dt))
	position += _velocity * dt
	position.y = next_pos.y

	# Flip sprite horizontally relative to active Camera3D's right axis.
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null and _velocity.length_squared() > 0.04:
		var screen_right_dot: float = _velocity.dot(cam.global_transform.basis.x)
		if absf(screen_right_dot) > 0.15:
			sprite_3d.flip_h = screen_right_dot < 0.0


func _pick_next_target() -> void:
	if _wander_points.is_empty():
		_is_moving = false
		set_state("idle")
		return
	var target: Vector3 = _wander_points[_rng.randi_range(0, _wander_points.size() - 1)]
	move_to(target)


func _setup_contact_shadow() -> void:
	if contact_shadow == null:
		return
	if _shared_shadow_material == null:
		const SIZE: int = 64
		var img: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		var center: float = (float(SIZE) - 1.0) * 0.5
		var max_r: float = float(SIZE) * 0.45
		for y: int in range(SIZE):
			var dy: float = float(y) - center
			for x: int in range(SIZE):
				var dx: float = float(x) - center
				var d: float = sqrt(dx * dx + dy * dy) / max_r
				var a: float = 0.0 if d >= 1.0 else (1.0 - d) * (1.0 - d) * 0.38
				img.set_pixel(x, y, Color(0.05, 0.06, 0.12, a))
		var tex: ImageTexture = ImageTexture.create_from_image(img)
		_shared_shadow_material = StandardMaterial3D.new()
		_shared_shadow_material.albedo_texture = tex
		_shared_shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shared_shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shared_shadow_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var quad := PlaneMesh.new()
	quad.size = Vector2(1.2, 1.2)
	contact_shadow.mesh = quad
	contact_shadow.material_override = _shared_shadow_material
	contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact_shadow.position = Vector3(0.0, 0.02, 0.0)
