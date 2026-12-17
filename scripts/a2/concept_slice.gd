extends A1SampleSliceWorld

## Isolated review scene. The production HUD/collection and upgrade art is still incomplete.
@export var populate_bath := true
var foliage: Array[MeshInstance3D] = []
var visit_sequence := 0
var visitors: Dictionary = {}

func _ready() -> void:
	_build_landscape()
	super._ready()
	river_3d.get_node("WaterfallPlungeFoam").position = _uv_to_world(5.4, -7.0, 0.18)
	for splash_at in [_uv_to_world(5.35, -7.0, 0.09), _uv_to_world(5.05, -3.68, 0.08)]:
		var spray := river_3d._create_rock_collision_foam(splash_at)
		spray.mesh.material.albedo_texture = ConceptArt.texture("water/falls_spray")
		spray.mesh.size = Vector2(0.95, 0.95)
		spray.mesh.material.albedo_color = Color.WHITE
		river_3d.add_child(spray)
	camera_rig.ground_tapped.connect(_on_ground_tapped)
	for station in [ramen_kitchen, tea_pavilion]:
		station.service_completed.connect(_on_diner_finished)
		station.service_cancelled.connect(_on_diner_finished)
	if not populate_bath:
		return
	for species: String in ["capybara", "rabbit", "otter"]:
		var bather := _make_guest(species)
		bather.global_position = main_onsen.entry_point.global_position
		main_onsen.enter_bath("bath_" + species, bather)


func _make_guest(species: String) -> HybridAnimal3D:
	var animal := preload("res://scenes/hybrid_3d/hybrid_animal_3d.tscn").instantiate() as HybridAnimal3D
	animal.concept_art = true
	animals_root.add_child(animal)
	animal.configure(animal_database.get_species(species), asset_registry)
	return animal


func _on_ground_tapped(world_pos: Vector3, _screen: Vector2) -> void:
	for station in [ramen_kitchen, tea_pavilion]:
		if station.global_position.distance_to(world_pos) < 3.3 and station.has_free_seat():
			order_at(station == tea_pavilion)
			return
	if reception_booth.global_position.distance_to(world_pos) < 2.6:
		reception_booth.start_serving("reception_%d" % Time.get_ticks_msec())


func order_at(tea: bool) -> String:
	visit_sequence += 1
	var ticket := "a2_%d_%d_%d" % [int(Time.get_unix_time_from_system() * 1000), get_instance_id(), visit_sequence]
	var diner := _make_guest("tanuki")
	var placed := tea_pavilion.place_tea_order(ticket, diner) if tea else ramen_kitchen.place_order(ticket, diner)
	if not placed:
		diner.queue_free()
		return ""
	visitors[ticket] = diner
	return ticket


func _on_diner_finished(ticket: String, _seat: int) -> void:
	var animal: HybridAnimal3D = visitors.get(ticket)
	if is_instance_valid(animal):
		animal.queue_free()
	visitors.erase(ticket)


# Two broad bends meet on the deck axis. Keep the inside banks from folding over
# each other when the ribbon offsets its centerline by half the local width.
func _stream_waypoints() -> PackedVector3Array:
	var points := PackedVector3Array()
	for p: Vector2 in [
		Vector2(5.4, -7.2), Vector2(5.1, -5.4), Vector2(4.9, -3.65),
		Vector2(4.38, -2.17), Vector2(3.22, -1.12), Vector2(1.68, -0.66),
		Vector2(0.50, 0.20), Vector2(0.0, 1.6), Vector2(-0.36, 2.70),
		Vector2(-1.2, 3.43), Vector2(-2.36, 3.65), Vector2(-4.55, 3.72),
		Vector2(-8.5, 3.8), Vector2(-14.5, 4.2),
	]:
		points.append(_uv_to_world(p.x, p.y, 0.04))
	return points


func _build_landscape() -> void:
	var garden: Node3D = $Vegetation
	garden.rotation.y = PI / 4.0
	var trunk := Vector3(-5.0, 0, -3.8)
	ConceptArt.card(garden, "nature/sakura_trunk", 5.2, trunk)
	ConceptArt.card(garden, "nature/sakura_branch", 2.55, trunk + Vector3(1.05, 2.58, 0.05))
	foliage.append(ConceptArt.cloth_or_foliage(garden, "nature/sakura_canopy_back", Vector2(5.9, 4.1), trunk + Vector3(0, 2.55, -0.1)))
	foliage.append(ConceptArt.cloth_or_foliage(garden, "nature/sakura_canopy_front", Vector2(4.6, 3.0), trunk + Vector3(0.5, 2.85, 0.12)))
	for x: float in [4.8, 6.4, 7.3]:
		var foot := Vector3(x, 0, -9.6)
		ConceptArt.card(garden, "nature/bamboo_stems", 4.0, foot)
		foliage.append(ConceptArt.cloth_or_foliage(garden, "nature/bamboo_leaves", Vector2(2.8, 2.9), foot + Vector3(0, 1.7, 0.08)))
	for i in range(24):
		var side := -1 if i % 2 == 0 else 1
		var foot := Vector3(side * (7.4 + 0.8 * sin(i * 3.7)), 0, -8 + i * 0.82)
		foliage.append(ConceptArt.cloth_or_foliage(garden, "nature/grass_tuft_%02d" % (i % 3 + 1), Vector2(1, 1), foot))
	for foot in [Vector3(-5.4, 0, 4.7), Vector3(3.7, 0, 3.1), Vector3(-2.4, 0, -6.4), Vector3(6.65, 0, 10.4)]:
		ConceptArt.card(garden, "terrain/azalea", 1.35, foot)
	ConceptArt.card(garden, "water/falls_rocks_static", 4.4, Vector3(5.45, 0, -7.5))
	var falls := ConceptArt.card(garden, "water/falls_sheet", 3.5, Vector3(5.4, 0.09, -7.15))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/living_artwork/living_water_25d.gdshader")
	mat.set_shader_parameter("albedo_texture", falls.texture)
	mat.set_shader_parameter("waterfall_mode", true)
	falls.material_override = mat
	for at in [Vector3(-4.7, 0, -6.6), Vector3(1.6, 0, -7.1), Vector3(3.2, 0, -5.6), Vector3(-5.8, 0, 5.5), Vector3(3.9, 0, 4.8), Vector3(-4.45, 0, 13.6), Vector3(4.5, 0, 13.9)]:
		ConceptArt.card(garden, "terrain/moss_rock", 1.55, at)
		ConceptArt.card(garden, "water/bank_fern", 1.7, at + Vector3(0.27, 0, 0.3))
	for at in [Vector3(0.3, 0.03, 12.8), Vector3(1, 0.03, 7.2), Vector3(-3.7, 0.03, 0.8), Vector3(-1, 0.03, -5.55)]:
		var steps := ConceptArt.card(garden, "terrain/steps", 1.4, at)
		steps.rotation.x = -PI * 0.5
	var mill: Node3D = $Buildings/Watermill_A1
	mill.rotation.y = PI / 4.0
	ConceptArt.card(mill, "village/mill_house", 3.6, Vector3.ZERO)
	var wheel := HingedMechanism3D.new()
	wheel.mode = HingedMechanism3D.Mode.WHEEL
	wheel.radians_per_sec = 0.66
	wheel.position = Vector3(-1.35, 0.84, 0.22)
	mill.add_child(wheel)
	ConceptArt.card(wheel, "village/mill_wheel", 1.95, Vector3.ZERO, Vector2(0.5, 0.5))


func apply_wind_state(speed: float, strength: float, direction: Vector3) -> void:
	super.apply_wind_state(speed, strength, direction)
	for mesh in foliage:
		var mat := mesh.material_override as ShaderMaterial
		mat.set_shader_parameter("wind_speed", speed)
		mat.set_shader_parameter("wind_strength", strength)
