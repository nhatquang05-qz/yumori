class_name StaffActor3D
extends Node3D

## Independent Walking Staff Actor (SERVICE.md).
## Wraps Yumori's official HybridAnimal3D (preserving 100% approved species SpriteFrames!) so staff
## genuinely walk across kitchen/pavilion floors from Entry -> Prep -> Cook -> Pass -> Clear,
## carry hand-anchored props, face workstations, and NEVER teleport or sit frozen between two halves of a sprite.

signal route_blocked

signal arrived_at_target(tag: StringName, feet_world: Vector3)

const HYBRID_ANIMAL_SCENE: String = "res://scenes/hybrid_3d/hybrid_animal_3d.tscn"

@export var species_id: String = "cat"
@export var walk_speed: float = 2.45
@export var arrival_tolerance: float = 0.14

var concept_art := false
var carrying_dish := false
var _blocked_time := 0.0
var animal: HybridAnimal3D = null
var hand_prop_sprite: Sprite3D = null
var is_walking: bool = false

var _waypoints: Array[Vector3] = []
var _wp_idx: int = 0
var _active_tag: StringName = &""
var _work_timer: float = 0.0
var _work_callback: Callable = Callable()


func setup_species(p_species_id: String, asset_registry: AssetRegistry, animal_database: AnimalDatabase) -> bool:
	species_id = p_species_id
	if asset_registry == null or animal_database == null:
		return false
	var sp: AnimalSpeciesData = animal_database.get_species(species_id)
	if sp == null or not ResourceLoader.exists(HYBRID_ANIMAL_SCENE):
		return false
	if animal != null and is_instance_valid(animal):
		animal.queue_free()
	var packed: PackedScene = load(HYBRID_ANIMAL_SCENE) as PackedScene
	animal = packed.instantiate() as HybridAnimal3D
	add_child(animal)
	animal.concept_art = concept_art
	if not animal.configure(sp, asset_registry, "idle"):
		animal.queue_free()
		animal = null
		return false
	animal.ai_active = false

	# Hand prop anchor attached to actor so carried bowl/tray/kettle moves smoothly with staff!
	hand_prop_sprite = Sprite3D.new()
	hand_prop_sprite.name = "HandPropAnchor"
	hand_prop_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	hand_prop_sprite.pixel_size = 0.0020
	hand_prop_sprite.position = Vector3(0.28, 0.72, 0.14)
	hand_prop_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	hand_prop_sprite.alpha_scissor_threshold = 0.42
	hand_prop_sprite.render_priority = 0
	hand_prop_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hand_prop_sprite.visible = false
	add_child(hand_prop_sprite)
	return true


func walk_along_path(world_waypoints: Array[Vector3], tag: StringName) -> void:
	_work_timer = 0.0
	_work_callback = Callable()
	_waypoints.clear()
	for p: Vector3 in world_waypoints:
		_waypoints.append(Vector3(p.x, 0.0, p.z))
	_wp_idx = 0
	_active_tag = tag
	if _waypoints.is_empty():
		is_walking = false
		return
	is_walking = true
	_play_anim("serve" if concept_art and carrying_dish else "walk")


func walk_to(world_target: Vector3, tag: StringName) -> void:
	walk_along_path([world_target], tag)


func perform_action(anim_name: String, duration_sec: float, face_world_pos: Vector3, on_done: Callable) -> void:
	is_walking = false
	_waypoints.clear()
	face_toward(face_world_pos)
	_play_anim(anim_name)
	_work_timer = maxf(duration_sec, 0.05)
	_work_callback = on_done


func cancel_all() -> void:
	_blocked_time = 0.0
	carrying_dish = false
	is_walking = false
	_waypoints.clear()
	_wp_idx = 0
	_active_tag = &""
	_work_timer = 0.0
	_work_callback = Callable()
	set_carried_prop(null)
	_play_anim("idle")


func set_carried_prop(tex: Texture2D, px_size: float = 0.0020) -> void:
	if hand_prop_sprite == null:
		return
	if tex == null:
		hand_prop_sprite.visible = false
		hand_prop_sprite.texture = null
	else:
		hand_prop_sprite.texture = tex
		hand_prop_sprite.pixel_size = px_size
		hand_prop_sprite.visible = true


func face_toward(world_pos: Vector3) -> void:
	if animal == null or animal.sprite_3d == null:
		return
	var diff: Vector3 = world_pos - global_position
	diff.y = 0.0
	if diff.length_squared() < 0.001:
		return
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam != null:
		var dot_r: float = diff.dot(cam.global_transform.basis.x)
		if absf(dot_r) > 0.05:
			animal.sprite_3d.flip_h = dot_r < 0.0
			if hand_prop_sprite != null:
				hand_prop_sprite.position.x = -0.28 if animal.sprite_3d.flip_h else 0.28


func get_feet_world_position() -> Vector3:
	return Vector3(global_position.x, 0.0, global_position.z)


func _physics_process(delta: float) -> void:
	if concept_art:
		_advance(delta)


func _process(delta: float) -> void:
	if not concept_art:
		_advance(delta)


func _advance(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	if is_walking and _wp_idx < _waypoints.size():
		var target: Vector3 = _waypoints[_wp_idx]
		var curr: Vector3 = get_feet_world_position()
		var to_t: Vector3 = target - curr
		to_t.y = 0.0
		var dist: float = to_t.length()
		if concept_art and not is_segment_clear(curr, target):
			# A sliding panel may still be clearing the opening during the first few ticks.
			_blocked_time += dt
			if _blocked_time > 0.55:
				cancel_all()
				route_blocked.emit()
			return
		_blocked_time = 0.0
		if dist <= arrival_tolerance:
			global_position = Vector3(target.x, 0.0, target.z)
			_wp_idx += 1
			if _wp_idx >= _waypoints.size():
				is_walking = false
				_play_anim("idle")
				var done_tag: StringName = _active_tag
				_active_tag = &""
				arrived_at_target.emit(done_tag, get_feet_world_position())
		else:
			var step_dist: float = minf(walk_speed * dt, dist)
			var move_dir: Vector3 = to_t / dist
			global_position = Vector3(curr.x + move_dir.x * step_dist, 0.0, curr.z + move_dir.z * step_dist)
			face_toward(target)
	elif _work_timer > 0.0:
		_work_timer -= dt
		if _work_timer <= 0.0:
			_work_timer = 0.0
			var cb: Callable = _work_callback
			_work_callback = Callable()
			_play_anim("idle")
			if cb.is_valid():
				cb.call()


func _play_anim(anim_name: String) -> void:
	if animal == null:
		return
	if concept_art and anim_name == "happy":
		anim_name = "idle"
	if not animal.set_state(anim_name):
		animal.set_state("idle")


## Evaluate the staff footprint against the furniture bodies, including initial overlaps.
func is_segment_clear(from: Vector3, to: Vector3) -> bool:
	var shape := SphereShape3D.new()
	shape.radius = 0.22
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = ConceptArt.SERVICE_LAYER
	query.transform.origin = from + Vector3.UP * 0.32
	var space := get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return false
	query.motion = to - from
	return space.cast_motion(query)[0] >= 0.9999
