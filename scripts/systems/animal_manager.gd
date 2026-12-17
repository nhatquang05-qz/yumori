class_name AnimalManager
extends Node

## Centralized manager for Yumori animal guests.
## Handles database loading, lazy per-species SpriteFrames caching, entity pooling,
## spawn/despawn, capacity limits, lookup by ID, and world-tap interaction.

signal animal_spawned(instance_id: String, species_id: String)
signal animal_despawned(instance_id: String, species_id: String)
signal animal_interacted(instance_id: String, species_id: String, state: String)
signal animal_state_changed(instance_id: String, new_state: String)
signal animal_ai_state_changed(instance_id: String, new_ai_state: String)

const ANIMAL_ENTITY_SCENE_PATH: String = "res://scenes/characters/animal_entity.tscn"

@export_file("*.json") var database_path: String = AnimalDatabase.DEFAULT_DATABASE_PATH
@export_range(1, 100, 1) var max_capacity: int = 20

var database: AnimalDatabase = AnimalDatabase.new()

var _asset_registry: AssetRegistry = null
var _entities_root: Node2D = null
var _world_navigation: WorldNavigation = null
var _entity_scene: PackedScene = null

var _active_by_id: Dictionary = {}
var _entity_pool: Array[AnimalEntity] = []
var _species_bundle_cache: Dictionary = {}
var _next_instance_seq: int = 1


func setup(asset_registry: AssetRegistry, entities_root: Node2D, world_navigation: WorldNavigation = null) -> void:
	_asset_registry = asset_registry
	_entities_root = entities_root
	_world_navigation = world_navigation
	database.load_from_json(database_path)
	if _entity_scene == null and ResourceLoader.exists(ANIMAL_ENTITY_SCENE_PATH):
		_entity_scene = load(ANIMAL_ENTITY_SCENE_PATH) as PackedScene


func can_spawn() -> bool:
	return _active_by_id.size() < max_capacity


func get_active_count() -> int:
	return _active_by_id.size()


func get_pooled_count() -> int:
	return _entity_pool.size()


func get_animal(instance_id: String) -> AnimalEntity:
	return _active_by_id.get(instance_id, null) as AnimalEntity


func get_all_animals() -> Array[AnimalEntity]:
	var result: Array[AnimalEntity] = []
	for entity: AnimalEntity in _active_by_id.values():
		if is_instance_valid(entity):
			result.append(entity)
	return result


func spawn_animal(
	species_id: String,
	world_position: Vector2,
	initial_state: String = "idle"
) -> AnimalEntity:
	if not can_spawn():
		push_warning("AnimalManager: Capacity limit (%d) reached; cannot spawn '%s'." % [max_capacity, species_id])
		return null

	var sp_data: AnimalSpeciesData = database.get_species(species_id)
	if sp_data == null:
		push_warning("AnimalManager: Unknown species ID '%s'." % species_id)
		return null

	if _entities_root == null or _entity_scene == null:
		push_error("AnimalManager: Not initialized via setup() before spawning.")
		return null

	var bundle: Dictionary = _get_or_build_species_bundle(sp_data)
	if bundle.is_empty():
		push_warning("AnimalManager: Failed to build SpriteFrames bundle for '%s'." % species_id)
		return null

	var entity: AnimalEntity = _acquire_entity()
	var instance_id: String = "animal_%04d" % _next_instance_seq
	_next_instance_seq += 1

	entity.position = world_position
	entity.configure(
		instance_id,
		sp_data,
		bundle["frames"] as SpriteFrames,
		bundle["foot_margins"] as Dictionary,
		bundle["base_scale"] as Vector2,
		initial_state
	)

	_active_by_id[instance_id] = entity
	animal_spawned.emit(instance_id, species_id)
	return entity


func spawn_animal_with_ai(
	species_id: String,
	world_position: Vector2,
	initial_ai_state: AnimalAIController.AIState = AnimalAIController.AIState.ARRIVING
) -> AnimalEntity:
	var safe_pos: Vector2 = world_position
	if _world_navigation != null and not _world_navigation.is_point_walkable(safe_pos):
		safe_pos = _world_navigation.get_closest_navigable_point(safe_pos)
		if not _world_navigation.is_point_walkable(safe_pos):
			safe_pos = _world_navigation.get_entrance_position()

	var entity: AnimalEntity = spawn_animal(species_id, safe_pos, "idle")
	if entity == null:
		return null

	entity.enable_ai(_world_navigation, self, initial_ai_state, _next_instance_seq)
	return entity


func despawn_animal(instance_id: String) -> bool:
	if not _active_by_id.has(instance_id):
		return false

	var entity: AnimalEntity = _active_by_id[instance_id] as AnimalEntity
	var sp_id: String = entity.species_id if entity != null else ""
	_active_by_id.erase(instance_id)

	if entity != null and is_instance_valid(entity):
		entity.reset_for_pool()
		_entity_pool.append(entity)

	animal_despawned.emit(instance_id, sp_id)
	return true


func despawn_all() -> void:
	var ids: Array = _active_by_id.keys().duplicate()
	for id_val: Variant in ids:
		despawn_animal(str(id_val))


func find_animal_at_world_position(world_pos: Vector2) -> AnimalEntity:
	# Pick foreground-most animal (highest Y) when hit areas overlap.
	var best: AnimalEntity = null
	var best_y: float = -INF
	for entity: AnimalEntity in _active_by_id.values():
		if is_instance_valid(entity) and entity.contains_world_point(world_pos):
			if entity.global_position.y >= best_y:
				best_y = entity.global_position.y
				best = entity
	return best


func handle_world_tap(world_pos: Vector2, play_happy: bool = true) -> AnimalEntity:
	var hit: AnimalEntity = find_animal_at_world_position(world_pos)
	if hit != null:
		hit.on_tapped(play_happy)
	return hit


func _acquire_entity() -> AnimalEntity:
	while not _entity_pool.is_empty():
		var recycled: AnimalEntity = _entity_pool.pop_back() as AnimalEntity
		if recycled != null and is_instance_valid(recycled):
			return recycled

	var created: AnimalEntity = _entity_scene.instantiate() as AnimalEntity
	created.interacted.connect(_on_entity_interacted)
	created.state_changed.connect(_on_entity_state_changed)
	_entities_root.add_child(created)
	if created.ai_controller != null:
		created.ai_controller.reached_exit.connect(_on_entity_reached_exit)
		created.ai_controller.ai_state_changed.connect(_on_entity_ai_state_changed)
	return created


func _get_or_build_species_bundle(sp_data: AnimalSpeciesData) -> Dictionary:
	if _species_bundle_cache.has(sp_data.id):
		return _species_bundle_cache[sp_data.id] as Dictionary
	if _asset_registry == null:
		return {}

	var frames := SpriteFrames.new()
	if frames.has_animation(&"default") and frames.get_frame_count(&"default") == 0:
		frames.remove_animation(&"default")

	var foot_margins: Dictionary = {}
	var base_scale := Vector2(0.65, 0.65)
	var built_any: bool = false

	for state: String in CharacterAnimationBuilder.STANDARD_STATES:
		var asset_id: String = sp_data.get_asset_id(state)
		var entry: AssetEntry = _asset_registry.get_entry(asset_id)
		if entry == null:
			continue
		var result: SpriteFrames = _asset_registry.build_character_sprite_frames(asset_id, frames)
		if result != null and frames.has_animation(StringName(state)):
			foot_margins[state] = entry.foot_margin_px
			if not built_any:
				base_scale = entry.scale
			built_any = true

	if not built_any:
		return {}

	var bundle: Dictionary = {
		"frames": frames,
		"foot_margins": foot_margins,
		"base_scale": base_scale,
	}
	_species_bundle_cache[sp_data.id] = bundle
	return bundle


func _on_entity_interacted(instance_id: String, species_id: String, state: String) -> void:
	animal_interacted.emit(instance_id, species_id, state)


func _on_entity_state_changed(instance_id: String, new_state: String) -> void:
	animal_state_changed.emit(instance_id, new_state)


func _on_entity_ai_state_changed(instance_id: String, new_ai_state: String) -> void:
	animal_ai_state_changed.emit(instance_id, new_ai_state)


func _on_entity_reached_exit(instance_id: String) -> void:
	despawn_animal(instance_id)
