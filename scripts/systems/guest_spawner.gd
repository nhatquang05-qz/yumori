class_name GuestSpawner
extends Node

## Manages autonomous guest arrivals at the resort entrance.
## Spawns guests at configurable random intervals, ensures valid walkable entrance coordinates
## (never in water or buildings), respects capacity limits, and sends guests to Reception.

@export var spawning_enabled: bool = true
@export_range(1.0, 60.0, 0.5) var min_spawn_interval_sec: float = 4.5
@export_range(1.0, 120.0, 0.5) var max_spawn_interval_sec: float = 9.0
@export_range(0, 20, 1) var initial_guest_count: int = 3
@export_range(1, 50, 1) var max_concurrent_guests: int = 12

var _animal_manager: AnimalManager = null
var _world_navigation: WorldNavigation = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _spawn_timer: float = 0.0
var _is_setup: bool = false


func setup(animal_manager: AnimalManager, world_navigation: WorldNavigation) -> void:
	_animal_manager = animal_manager
	_world_navigation = world_navigation
	_rng.randomize()
	_is_setup = true
	_schedule_next_spawn()

	if spawning_enabled and initial_guest_count > 0:
		call_deferred("_spawn_initial_guests")


func _process(delta: float) -> void:
	if not _is_setup or not spawning_enabled:
		return
	if not _can_spawn_more():
		return

	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		spawn_arriving_guest()
		_schedule_next_spawn()


func spawn_arriving_guest(species_override: String = "") -> AnimalEntity:
	if not _is_setup or not _can_spawn_more():
		return null

	var species_id: String = species_override
	if species_id.is_empty():
		species_id = _pick_random_species()
	if species_id.is_empty():
		return null

	var spawn_pos: Vector2 = _get_safe_entrance_position()
	return _animal_manager.spawn_animal_with_ai(species_id, spawn_pos, AnimalAIController.AIState.ARRIVING)


func _spawn_initial_guests() -> void:
	if not spawning_enabled or not _is_setup:
		return
	for i: int in range(initial_guest_count):
		if not _can_spawn_more():
			break
		var species_id: String = _pick_random_species()
		if species_id.is_empty():
			break
		# First guest arrives from entrance; others start strolling near reception/plaza.
		if i == 0:
			spawn_arriving_guest(species_id)
		else:
			var pos: Vector2 = _world_navigation.get_random_wander_position() if _world_navigation != null else Vector2(54.0, 1235.0)
			_animal_manager.spawn_animal_with_ai(species_id, pos, AnimalAIController.AIState.WANDERING)


func _can_spawn_more() -> bool:
	if _animal_manager == null:
		return false
	return _animal_manager.can_spawn() and _animal_manager.get_active_count() < max_concurrent_guests


func _pick_random_species() -> String:
	if _animal_manager == null:
		return ""
	var ids: PackedStringArray = _animal_manager.database.get_species_ids()
	if ids.is_empty():
		return ""
	return ids[_rng.randi_range(0, ids.size() - 1)]


func _get_safe_entrance_position() -> Vector2:
	if _world_navigation == null:
		return Vector2(40.0, 1540.0)
	var base: Vector2 = _world_navigation.get_entrance_position()
	for _attempt: int in range(6):
		var jitter := Vector2(_rng.randf_range(-42.0, 42.0), _rng.randf_range(-20.0, 20.0))
		var candidate: Vector2 = base + jitter
		if _world_navigation.is_point_walkable(candidate):
			return candidate
	return base


func _schedule_next_spawn() -> void:
	var lo: float = minf(min_spawn_interval_sec, max_spawn_interval_sec)
	var hi: float = maxf(min_spawn_interval_sec, max_spawn_interval_sec)
	_spawn_timer = _rng.randf_range(lo, hi)
