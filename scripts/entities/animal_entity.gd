class_name AnimalEntity
extends Node2D

## Reusable Animal Entity for all 20 Yumori species.
## Positioned at foot anchor inside WorldRoot/Entities for accurate Y-sorting.

signal state_changed(instance_id: String, new_state: String)
signal interacted(instance_id: String, species_id: String, state: String)

var instance_id: String = ""
var species_id: String = ""
var species_data: AnimalSpeciesData = null

var facing: Vector2 = Vector2.RIGHT
var current_state: String = "idle"
var satisfaction: float = 50.0
var energy: float = 100.0
var stay_duration_sec: float = 0.0
var current_building_id: String = ""

@onready var character_sprite: AnimatedSprite2D = $CharacterSprite
@onready var animation_controller: AnimalAnimationController = $AnimationController
@onready var navigation_agent: NavigationAgent2D = $NavigationAgent2D
@onready var ai_controller: AnimalAIController = $AIController
@onready var interaction_banner: Label = $InteractionBanner

var _banner_timer: float = 0.0
var _pulse_tween: Tween = null
var _is_active: bool = false


func _ready() -> void:
	if interaction_banner != null:
		interaction_banner.visible = false
	if animation_controller != null and not animation_controller.animation_state_changed.is_connected(_on_anim_state_changed):
		animation_controller.animation_state_changed.connect(_on_anim_state_changed)


func _process(delta: float) -> void:
	if not _is_active:
		return

	stay_duration_sec += delta

	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0 and interaction_banner != null:
			interaction_banner.visible = false


func configure(
	p_instance_id: String,
	p_species_data: AnimalSpeciesData,
	shared_frames: SpriteFrames,
	foot_margins_by_state: Dictionary,
	base_scale: Vector2,
	initial_state: String = "idle"
) -> void:
	instance_id = p_instance_id
	species_data = p_species_data
	species_id = p_species_data.id
	name = "Animal_%s_%s" % [species_id, instance_id]

	facing = Vector2.RIGHT
	satisfaction = 50.0
	energy = 100.0
	stay_duration_sec = 0.0
	current_building_id = ""
	_banner_timer = 0.0
	_is_active = true
	visible = true
	set_process(true)

	var final_scale: Vector2 = base_scale * p_species_data.size_scale
	character_sprite.scale = final_scale
	character_sprite.modulate = Color.WHITE
	character_sprite.flip_h = false

	animation_controller.setup(
		character_sprite,
		shared_frames,
		foot_margins_by_state,
		p_species_data.animation_fps
	)
	set_state(initial_state, true)

	if interaction_banner != null:
		interaction_banner.visible = false


func reset_for_pool() -> void:
	_is_active = false
	visible = false
	set_process(false)
	_banner_timer = 0.0
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	_pulse_tween = null
	if interaction_banner != null:
		interaction_banner.visible = false
	if animation_controller != null:
		animation_controller.stop_and_reset()
	if ai_controller != null:
		ai_controller.stop_ai()
	instance_id = ""
	current_building_id = ""


func set_state(new_state: String, force_restart: bool = false) -> bool:
	if animation_controller == null:
		return false
	return animation_controller.set_state(new_state, force_restart)


func set_facing(direction: Vector2) -> void:
	if direction.length_squared() > 0.0001:
		facing = direction.normalized()
		if absf(facing.x) > 0.05 and animation_controller != null:
			animation_controller.set_facing_left(facing.x < 0.0)


func set_satisfaction(value: float) -> void:
	satisfaction = clampf(value, 0.0, 100.0)


func set_energy(value: float) -> void:
	energy = clampf(value, 0.0, 100.0)


func enable_ai(
	world_nav: WorldNavigation,
	animal_manager: Node,
	initial_ai_state: AnimalAIController.AIState = AnimalAIController.AIState.ARRIVING,
	stagger_seed: int = 0
) -> void:
	if ai_controller == null:
		return
	ai_controller.setup(self, navigation_agent, world_nav, animal_manager, stagger_seed)
	ai_controller.start_ai(initial_ai_state)


func disable_ai() -> void:
	if ai_controller != null:
		ai_controller.stop_ai()


func get_ai_state_name() -> String:
	return ai_controller.get_ai_state_name() if ai_controller != null else "idle"


func get_display_name() -> String:
	return species_data.display_name if species_data != null else species_id.capitalize()


func get_world_hit_rect() -> Rect2:
	var frame_size: Vector2 = animation_controller.get_current_frame_size() if animation_controller != null else Vector2(96.0, 128.0)
	var scaled_size: Vector2 = frame_size * character_sprite.scale
	var top_left: Vector2 = global_position + character_sprite.offset * character_sprite.scale
	return Rect2(top_left, scaled_size)


func contains_world_point(world_pos: Vector2) -> bool:
	if not _is_active or not visible:
		return false
	return get_world_hit_rect().grow(12.0).has_point(world_pos)


func on_tapped(play_happy: bool = true) -> void:
	if not _is_active:
		return

	if play_happy and animation_controller != null:
		animation_controller.play_temporary_state("happy", 1.6)

	_show_interaction_feedback()
	interacted.emit(instance_id, species_id, current_state)


func _show_interaction_feedback() -> void:
	# Gentle brightness highlight (never stretches or distorts approved artwork).
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	character_sprite.modulate = Color(1.18, 1.15, 1.08, 1.0)
	_pulse_tween = create_tween()
	_pulse_tween.tween_property(character_sprite, "modulate", Color.WHITE, 0.28)

	if interaction_banner != null:
		interaction_banner.text = "%s (%s)" % [get_display_name(), current_state]
		var hit_rect: Rect2 = get_world_hit_rect()
		var sprite_height: float = hit_rect.size.y
		interaction_banner.position = Vector2(-90.0, -sprite_height - 30.0)
		interaction_banner.visible = true
		_banner_timer = 2.0


func _on_anim_state_changed(new_state: String) -> void:
	current_state = new_state
	if interaction_banner != null and interaction_banner.visible:
		interaction_banner.text = "%s (%s)" % [get_display_name(), current_state]
	state_changed.emit(instance_id, new_state)
