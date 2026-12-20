class_name GuestSpawner3D
extends Node

## Manages the Phase 3.2 Guest Lifecycle in Living Artwork 2.5D worlds:
##   ARRIVING (at ENTRANCE) -> WANDERING / RELAXING / INTERACTING -> LEAVING (at EXIT).
## Enforces configurable concurrent guest cap, randomized spawn intervals, and clean despawn.

signal guest_spawned(guest_id: String, species_id: String)
signal guest_left(guest_id: String)

const HYBRID_ANIMAL_SCENE: String = "res://scenes/hybrid_3d/hybrid_animal_3d.tscn"

@export var concept_art := false
const CONCEPT_GUESTS: Array[String] = [
	"shiba", "capybara", "rabbit", "otter", "tanuki", "cat", "bear",
	"hamster", "duck", "squirrel", "hedgehog", "fox", "red_panda",
	"panda", "koala", "deer", "penguin", "arctic_fox", "polar_bear", "lop_rabbit",
]

@export var spawning_enabled: bool = true
@export_range(1, 30, 1) var max_concurrent_guests: int = 8
@export_range(0, 12, 1) var initial_guest_count: int = 6
@export_range(1.5, 30.0, 0.5) var min_spawn_interval_sec: float = 4.5
@export_range(2.0, 60.0, 0.5) var max_spawn_interval_sec: float = 9.0
@export var dynamic_demand_enabled: bool = false
@export_range(4, 24, 1) var dynamic_guest_hard_cap: int = 16

var ground_height: Callable
var active_animals: Array[HybridAnimal3D] = []
var active_controllers: Dictionary = {}  # guest_id -> AnimalBehaviorController3D
var current_demand_score: float = 0.0
var target_guest_budget: int = 8
# Only the normal demand timer marks its synchronous guest_spawned event.
var natural_arrival := false
var total_spawned_count: int = 0
var total_departed_count: int = 0
var _last_spawn_slot_idx: int = -1

var _animals_root: Node3D = null
var _registry: InterestPointRegistry3D = null
var _asset_registry: AssetRegistry = null
var _animal_database: AnimalDatabase = null
var _animal_packed: PackedScene = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _spawn_timer: float = 0.0
var _next_guest_seq: int = 1
var _is_setup: bool = false
var _cached_bridges: Array[MasterBridge3D] = []


func set_world_bridges(bridges: Array) -> void:
	_cached_bridges.clear()
	for b: Variant in bridges:
		if b is MasterBridge3D and is_instance_valid(b):
			_cached_bridges.append(b as MasterBridge3D)
	for ctrl: Variant in active_controllers.values():
		if ctrl is AnimalBehaviorController3D and is_instance_valid(ctrl):
			(ctrl as AnimalBehaviorController3D).set_bridges_provider(_get_cached_bridges)


func _get_cached_bridges() -> Array:
	if _cached_bridges.is_empty() and get_tree() != null:
		for n: Node in get_tree().get_nodes_in_group("master_bridges_3d"):
			if n is MasterBridge3D and is_instance_valid(n):
				_cached_bridges.append(n as MasterBridge3D)
	return _cached_bridges


func setup(
	animals_root: Node3D,
	point_registry: InterestPointRegistry3D,
	asset_registry: AssetRegistry,
	animal_database: AnimalDatabase
) -> void:
	_animals_root = animals_root
	_registry = point_registry
	_asset_registry = asset_registry
	_animal_database = animal_database
	if ResourceLoader.exists(HYBRID_ANIMAL_SCENE):
		_animal_packed = load(HYBRID_ANIMAL_SCENE) as PackedScene
	_rng.randomize()
	_is_setup = true
	_schedule_next_spawn()

	if spawning_enabled and initial_guest_count > 0:
		spawn_initial_guests()


func _process(delta: float) -> void:
	if not _is_setup or not spawning_enabled:
		return
	if active_animals.size() >= max_concurrent_guests:
		return
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		natural_arrival = true
		spawn_arriving_guest()
		natural_arrival = false
		_schedule_next_spawn()


func spawn_initial_guests() -> void:
	var preferred_species: Array[String] = ["capybara", "shiba", "rabbit", "red_panda", "cat", "duck", "fox", "otter"]
	if concept_art:
		preferred_species = _get_unlocked_concept_guests()
	var count: int = mini(initial_guest_count, max_concurrent_guests)
	for i: int in range(count):
		var sp_id: String = preferred_species[i] if i < preferred_species.size() else _pick_random_species()
		if i == 0:
			# First guest enters live from ENTRANCE in ARRIVING state
			spawn_arriving_guest(sp_id)
		else:
			# Other initial guests start naturally strolling/resting across valid wander points
			var start_pt: InterestPoint3D = _registry.pick_point(
				[InterestPoint3D.PointType.WANDER_POINT, InterestPoint3D.PointType.SCENIC_POINT],
				"init_%d" % i,
				Vector3.ZERO
			)
			var start_pos: Vector3 = start_pt.get_slot_world_position() if start_pt != null else Vector3(float(i - 2) * 1.4, 0.0, 1.5)
			var init_state: AnimalStateMachine3D.State = (
				AnimalStateMachine3D.State.IDLE if (i % 2 == 1) else AnimalStateMachine3D.State.WANDERING
			)
			spawn_guest_at(sp_id, start_pos, init_state)


func spawn_arriving_guest(species_override: String = "") -> HybridAnimal3D:
	if not _is_setup or active_animals.size() >= max_concurrent_guests:
		return null
	var entrance_pos: Vector3 = _get_entrance_position()
	return spawn_guest_at(species_override, entrance_pos, AnimalStateMachine3D.State.ARRIVING)


func spawn_guest_at(
	species_override: String,
	world_pos: Vector3,
	initial_state: AnimalStateMachine3D.State = AnimalStateMachine3D.State.ARRIVING
) -> HybridAnimal3D:
	if not _is_setup or _animal_packed == null or _animals_root == null:
		return null
	if active_animals.size() >= max_concurrent_guests:
		return null

	var sp_id: String = species_override if not species_override.is_empty() else _pick_random_species()
	var sp: AnimalSpeciesData = _animal_database.get_species(sp_id)
	if sp == null:
		return null

	var guest_id: String = "guest_%d_%s" % [_next_guest_seq, sp_id]
	var stagger_idx: int = _next_guest_seq
	_next_guest_seq += 1

	var animal := _create_actor(sp, world_pos)
	if animal == null:
		return null

	var controller := AnimalBehaviorController3D.new()
	controller.name = "BehaviorController3D"
	animal.add_child(controller)
	controller.set_bridges_provider(_get_cached_bridges)
	controller.ground_height = ground_height
	controller.setup(animal, _registry, _get_active_animals_array, guest_id, stagger_idx)
	controller.guest_departed.connect(_on_guest_departed)

	active_animals.append(animal)
	active_controllers[guest_id] = controller
	total_spawned_count += 1
	controller.start_lifecycle(initial_state)

	guest_spawned.emit(guest_id, sp_id)
	return animal


# Artwork only. No lifecycle, D1 counters, reservations or arrival signals.
func create_sightseer(world_pos: Vector3, rng: RandomNumberGenerator) -> HybridAnimal3D:
	if not _is_setup or _animal_packed == null or not concept_art:
		return null
	var pool := _get_unlocked_concept_guests()
	var species := _animal_database.get_species(pool[rng.randi_range(0, pool.size() - 1)])
	return _create_actor(species, world_pos) if species else null


func _create_actor(sp: AnimalSpeciesData, world_pos: Vector3) -> HybridAnimal3D:
	var animal: HybridAnimal3D = _animal_packed.instantiate() as HybridAnimal3D
	animal.position = _clamp_to_navmesh(world_pos)
	_animals_root.add_child(animal)
	animal.concept_art = concept_art
	if not animal.configure(sp, _asset_registry, "idle"):
		animal.queue_free()
		return null
	return animal


func apply_progression_demand(
	unlocked_facilities: int,
	total_service_capacity: int,
	total_facility_levels: int,
	occupancy_ratio: float = 0.0,
	queue_pressure: float = 0.0,
	staff_ratio: float = 1.0,
	empty_facilities: int = 0
) -> Dictionary:
	## D1 Dynamic Population Demand Formula:
	## - Computes guest budget from active facility coverage, target 65-85% utilization,
	##   transit/check-in/leaving overhead, and empty-facility deficit.
	## - Throttles spawn cadence under high queue/reception congestion and strictly respects dynamic_guest_hard_cap!
	var lvl_bonus: float = log(maxf(1.0, float(total_facility_levels))) * 0.95
	# Coverage baseline: at least ~1.15 guests per active facility + 0.42*capacity to cover walking/check-in/exit transit
	var coverage_need: float = maxf(
		float(unlocked_facilities) * 1.15,
		float(total_service_capacity) * 0.72
	)
	var empty_boost: float = clampf(float(empty_facilities) * 0.65, 0.0, 6.0)
	var raw_demand: float = 2.5 + coverage_need + lvl_bonus + empty_boost
	raw_demand *= lerpf(0.84, 1.06, clampf(staff_ratio, 0.0, 1.0))
	# Throttle smoothly when queues or occupancy exceed healthy cozy threshold
	var congestion_penalty: float = clampf(maxf(0.0, queue_pressure - 0.30) * 6.0 + maxf(0.0, occupancy_ratio - 0.85) * 4.5, 0.0, 5.0)
	current_demand_score = maxf(5.0, raw_demand - congestion_penalty)
	target_guest_budget = clampi(int(round(current_demand_score)), 5, dynamic_guest_hard_cap)
	if dynamic_demand_enabled:
		max_concurrent_guests = target_guest_budget
		var deficit_ratio: float = clampf(float(empty_facilities) / float(maxi(1, unlocked_facilities)), 0.0, 1.0)
		var speed_scale: float = clampf(1.0 - (current_demand_score - 6.0) * 0.045 - deficit_ratio * 0.25 + queue_pressure * 0.45, 0.28, 1.25)
		min_spawn_interval_sec = clampf(2.8 * speed_scale, 0.85, 4.5)
		max_spawn_interval_sec = clampf(5.2 * speed_scale, 1.65, 8.0)
	return {
		"demand_score": current_demand_score,
		"target_budget": target_guest_budget,
		"min_interval": min_spawn_interval_sec,
		"max_interval": max_spawn_interval_sec,
	}


func apply_smart_demand(
	unlocked_facilities: int,
	total_service_capacity: int,
	total_facility_levels: int,
	occupancy_ratio: float,
	queue_pressure: float,
	staff_ratio: float,
	empty_facilities: int,
	_active_guest_count: int = 0
) -> Dictionary:
	return apply_progression_demand(
		unlocked_facilities, total_service_capacity, total_facility_levels,
		occupancy_ratio, queue_pressure, staff_ratio, empty_facilities
	)


func get_controller_for_animal(animal: HybridAnimal3D) -> AnimalBehaviorController3D:
	if animal == null:
		return null
	return animal.get_node_or_null("BehaviorController3D") as AnimalBehaviorController3D


func get_active_guest_count() -> int:
	return active_animals.size()


func _on_guest_departed(guest_id: String) -> void:
	var ctrl: AnimalBehaviorController3D = active_controllers.get(guest_id, null) as AnimalBehaviorController3D
	active_controllers.erase(guest_id)
	if _registry != null:
		_registry.release_all_for_guest(guest_id)
	if ctrl != null and is_instance_valid(ctrl):
		var animal: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D
		if animal != null:
			active_animals.erase(animal)
			animal.visible = false
			animal.queue_free()
	total_departed_count += 1
	guest_left.emit(guest_id)
	# Promptly schedule replacement visitor if village demand exceeds current population!
	if spawning_enabled and active_animals.size() < max_concurrent_guests:
		_spawn_timer = minf(_spawn_timer, _rng.randf_range(0.65, 1.65))


func _get_active_animals_array() -> Array:
	return active_animals


func _get_entrance_position() -> Vector3:
	if _registry != null:
		var entrances: Array[InterestPoint3D] = _registry.get_points_by_type(InterestPoint3D.PointType.ENTRANCE, false)
		if not entrances.is_empty():
			var pt: InterestPoint3D = entrances[_rng.randi_range(0, entrances.size() - 1)]
			# Stagger arrival spots across 5 clean lanes so back-to-back guests NEVER stack at the exact same coordinate!
			var offsets: Array[Vector3] = [
				Vector3(-0.75, 0.0, -0.25),
				Vector3( 0.75, 0.0,  0.25),
				Vector3( 0.00, 0.0,  0.55),
				Vector3(-0.55, 0.0,  0.45),
				Vector3( 0.55, 0.0, -0.35),
			]
			_last_spawn_slot_idx = (_last_spawn_slot_idx + 1) % offsets.size()
			var jitter := offsets[_last_spawn_slot_idx] + Vector3(_rng.randf_range(-0.14, 0.14), 0.0, _rng.randf_range(-0.14, 0.14))
			return pt.global_position + jitter
	return Vector3(0.2, 0.0, 8.8)


func _clamp_to_navmesh(pos: Vector3) -> Vector3:
	var out := Vector3(pos.x, ground_height.call(pos) if ground_height.is_valid() else 0.0, pos.z)
	if _animals_root != null and _animals_root.is_inside_tree():
		var nav_map: RID = _animals_root.get_world_3d().navigation_map
		if nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0:
			var closest: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, out)
			out.x = closest.x
			out.z = closest.z
	if ground_height.is_valid():
		out.y = ground_height.call(out)
	return out


func _is_concept_species_unlocked(species_id: String) -> bool:
	if _animal_database == null:
		return true
	var sp: AnimalSpeciesData = _animal_database.get_species(species_id)
	if sp == null:
		return false
	var cond: Dictionary = sp.unlock_condition
	var ctype: String = str(cond.get("type", "default"))
	if ctype == "default" or ctype.is_empty():
		return true
	if get_tree() == null:
		return true
	var bm: Node = get_tree().get_root().get_node_or_null("BuildingManager")
	if bm == null or not bm.has_method("get_building"):
		return true
	var raw_bid: String = str(cond.get("building_id", ""))
	var bid: String = "main_onsen" if raw_bid == "hot_spring" else raw_bid
	var bd: BuildingData = bm.call("get_building", bid) as BuildingData
	if bd == null:
		return true
	if ctype == "building_unlocked":
		return bd.is_unlocked_and_active()
	if ctype == "building_level":
		return bd.is_unlocked_and_active() and bd.current_level >= int(cond.get("level", 1))
	return true


func _get_unlocked_concept_guests() -> Array[String]:
	var pool: Array[String] = []
	var manifest_ids: Array[String] = GuestAnimationManifest.get_all_species_ids()
	var source_ids: Array[String] = manifest_ids if not manifest_ids.is_empty() else CONCEPT_GUESTS
	for sp_id: String in source_ids:
		if _is_concept_species_unlocked(sp_id):
			pool.append(sp_id)
	if pool.is_empty():
		return ["shiba", "rabbit", "cat", "hamster", "duck", "squirrel"]
	return pool


func _pick_random_species() -> String:
	if concept_art:
		var pool: Array[String] = _get_unlocked_concept_guests()
		return pool[_rng.randi_range(0, pool.size() - 1)]
	if get_tree() != null:
		var cm: Node = get_tree().get_root().get_node_or_null("AnimalCollectionManager")
		if cm != null and cm.has_method("pick_weighted_species"):
			var picked: String = str(cm.call("pick_weighted_species", _rng))
			if not picked.is_empty() and (_animal_database == null or _animal_database.get_species(picked) != null):
				return picked
	if _animal_database == null:
		return ""
	var ids: PackedStringArray = _animal_database.get_species_ids()
	if ids.is_empty():
		return ""
	return ids[_rng.randi_range(0, ids.size() - 1)]


func _schedule_next_spawn() -> void:
	var lo: float = minf(min_spawn_interval_sec, max_spawn_interval_sec)
	var hi: float = maxf(min_spawn_interval_sec, max_spawn_interval_sec)
	_spawn_timer = _rng.randf_range(lo, hi)
