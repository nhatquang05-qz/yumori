class_name MasterResortDirector3D
extends Node

## Orchestrates the full Yumori Resort Guest Experience Loop on top of Phase 3.2's
## AnimalBehaviorController3D + InterestPointRegistry3D without modifying animal artwork or animations:
##   Arrival -> Reception (Bear issues ticket) -> Main Onsen (8-seat bath + ripples)
##   -> Tea House (Cat) or Food Stall (Shiba) -> Rest / Scenic -> Exit.
## Uses single-source-of-truth reservations and clean cancellation on stuck/timeout/despawn.

var _reception: ReceptionBooth3D = null
var _onsen: MainOnsenPool3D = null
var _tea_house: DiningStall3D = null
var _food_stall: DiningStall3D = null
var _spawner: GuestSpawner3D = null
var _registry: InterestPointRegistry3D = null

## Tracks active service bindings: guest_id -> { "kind": "reception"|"onsen"|"tea"|"ramen", "animal": HybridAnimal3D }
var _active_services: Dictionary = {}
var _guest_visited_reception: Dictionary = {}
var _guest_visited_onsen: Dictionary = {}


func setup(
	spawner: GuestSpawner3D,
	registry: InterestPointRegistry3D,
	reception: ReceptionBooth3D,
	onsen: MainOnsenPool3D,
	tea_house: DiningStall3D,
	food_stall: DiningStall3D
) -> void:
	_spawner = spawner
	_registry = registry
	_reception = reception
	_onsen = onsen
	_tea_house = tea_house
	_food_stall = food_stall

	if _tea_house != null:
		if not _tea_house.dish_ready.is_connected(_on_dining_dish_ready):
			_tea_house.dish_ready.connect(_on_dining_dish_ready.bind(_tea_house))
		if not _tea_house.finished.is_connected(_on_dining_finished):
			_tea_house.finished.connect(_on_dining_finished)
		if not _tea_house.cancelled.is_connected(_on_dining_cancelled):
			_tea_house.cancelled.connect(_on_dining_cancelled)

	if _food_stall != null:
		if not _food_stall.dish_ready.is_connected(_on_dining_dish_ready):
			_food_stall.dish_ready.connect(_on_dining_dish_ready.bind(_food_stall))
		if not _food_stall.finished.is_connected(_on_dining_finished):
			_food_stall.finished.connect(_on_dining_finished)
		if not _food_stall.cancelled.is_connected(_on_dining_cancelled):
			_food_stall.cancelled.connect(_on_dining_cancelled)

	if _spawner != null:
		if not _spawner.guest_spawned.is_connected(_on_guest_spawned):
			_spawner.guest_spawned.connect(_on_guest_spawned)
		if not _spawner.guest_left.is_connected(_on_guest_left):
			_spawner.guest_left.connect(_on_guest_left)
		# Attach to already-spawned initial guests
		for gid: String in _spawner.active_controllers.keys():
			_hook_controller(_spawner.active_controllers[gid] as AnimalBehaviorController3D)


func _on_guest_spawned(guest_id: String, _species_id: String) -> void:
	var ctrl: AnimalBehaviorController3D = _spawner.active_controllers.get(guest_id, null) as AnimalBehaviorController3D
	_hook_controller(ctrl)


func _hook_controller(ctrl: AnimalBehaviorController3D) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	if not ctrl.behavior_state_changed.is_connected(_on_guest_state_changed):
		ctrl.behavior_state_changed.connect(_on_guest_state_changed)


func _on_guest_state_changed(guest_id: String, state_name: String) -> void:
	var ctrl: AnimalBehaviorController3D = _spawner.active_controllers.get(guest_id, null) as AnimalBehaviorController3D
	if ctrl == null or not is_instance_valid(ctrl):
		return
	var animal: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D

	if state_name == "INTERACTING":
		var pt: InterestPoint3D = ctrl.current_point
		if pt == null:
			return
		match pt.point_id:
			"service_reception":
				if _reception != null and _reception.start_serving(guest_id):
					_active_services[guest_id] = {"kind": "reception", "animal": animal}
					_guest_visited_reception[guest_id] = true
			"service_main_onsen":
				if _onsen != null and _onsen.enter_bath(guest_id, animal):
					_active_services[guest_id] = {"kind": "onsen", "animal": animal}
					_guest_visited_onsen[guest_id] = true
			"service_tea_house":
				if _tea_house != null and _tea_house.reserve(guest_id):
					_tea_house.order(guest_id)
					_active_services[guest_id] = {"kind": "tea", "animal": animal}
			"service_food_stall":
				if _food_stall != null and _food_stall.reserve(guest_id):
					_food_stall.order(guest_id)
					_active_services[guest_id] = {"kind": "ramen", "animal": animal}
	else:
		# Guest left INTERACTING state (finished or cancelled/stuck) -> release any active station cleanly!
		if _active_services.has(guest_id):
			_cleanup_guest_service(guest_id, animal)


func _on_dining_dish_ready(visit_id: String, stall: DiningStall3D) -> void:
	if not _active_services.has(visit_id):
		return
	var info: Dictionary = _active_services[visit_id]
	var animal: HybridAnimal3D = info.get("animal") as HybridAnimal3D
	if animal == null or not is_instance_valid(animal):
		stall.cancel(visit_id)
		return
	stall.sit(visit_id, animal)


func _on_dining_finished(visit_id: String) -> void:
	_active_services.erase(visit_id)


func _on_dining_cancelled(visit_id: String) -> void:
	_active_services.erase(visit_id)


func _on_guest_left(guest_id: String) -> void:
	_cleanup_guest_service(guest_id, null)
	_guest_visited_reception.erase(guest_id)
	_guest_visited_onsen.erase(guest_id)


func _cleanup_guest_service(guest_id: String, animal: HybridAnimal3D) -> void:
	if not _active_services.has(guest_id):
		return
	var info: Dictionary = _active_services[guest_id]
	var kind: String = str(info.get("kind", ""))
	var target_animal: HybridAnimal3D = animal if animal != null else (info.get("animal") as HybridAnimal3D)
	_active_services.erase(guest_id)

	match kind:
		"reception":
			if _reception != null:
				_reception.cancel_serving(guest_id)
		"onsen":
			if _onsen != null:
				_onsen.leave_bath(guest_id, target_animal)
		"tea":
			if _tea_house != null:
				_tea_house.cancel(guest_id)
		"ramen":
			if _food_stall != null:
				_food_stall.cancel(guest_id)
