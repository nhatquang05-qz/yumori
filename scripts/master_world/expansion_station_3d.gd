class_name ExpansionStation3D
extends Node3D

## Wraps a yumori_expansion/scenes/*.tscn station inside MasterOnsenWorld's 3D Isometric space.
## - Rotates the +Z-facing expansion visuals toward the orthographic isometric camera (Yaw=+45).
## - Keeps physics StaticBody3D collision, NavMesh carve radius, and InterestPoint3D in world space.
## - Welds multi-layer sprites (e.g. souvenir Back/Staff/Counter) tightly in Z to prevent isometric parallax split.
## - Enforces species-faithful illustrative poses:
##     * inn ("asleep.png") -> "bear" only
##     * private_bath ("bath.png") -> "capybara" only
##     * massage -> "shiba" only
##   Other species keep their own official sprite & animation (never morphing species or duplicating guests).

@export var station_scene_path: String = ""
@export var service_point_id: String = ""
@export var is_interactive_service: bool = true
@export var point_type: InterestPoint3D.PointType = InterestPoint3D.PointType.SERVICE_POINT
@export var preferred_animation: String = "idle"
@export var illustrative_species_id: String = "" # Empty = all species use own sprite; e.g. "bear", "capybara", "shiba"
@export var visual_scale: float = 1.0
@export var isometric_yaw_deg: float = 45.0
@export var collision_radius: float = 1.4
@export var nav_obstacle_radius: float = 1.8

var visual_pivot: Node3D = null
var station_node: Node3D = null
var service_point: InterestPoint3D = null


func _ready() -> void:
	add_to_group("master_expansion_stations")
	_instantiate_station()
	_build_collision()
	if is_interactive_service and not service_point_id.is_empty():
		_build_interest_point()


func get_activity() -> String:
	if station_node != null and "activity" in station_node:
		return str(station_node.get("activity"))
	return ""


func is_free() -> bool:
	if station_node != null and station_node.has_method("is_free"):
		return bool(station_node.call("is_free"))
	return false


func reserve(visit_id: String) -> bool:
	if not is_interactive_service or station_node == null or not station_node.has_method("reserve"):
		return false
	return bool(station_node.call("reserve", visit_id))


func start_service(visit_id: String, animal: HybridAnimal3D = null) -> bool:
	if not is_interactive_service or station_node == null or not station_node.has_method("start_service"):
		return false

	var species_id: String = animal.species_id if (animal != null and is_instance_valid(animal)) else ""
	var use_illustrative: bool = (not illustrative_species_id.is_empty()) and (species_id == illustrative_species_id)

	var ok: bool = bool(station_node.call("start_service", visit_id, use_illustrative))
	if ok and animal != null and is_instance_valid(animal):
		if use_illustrative:
			# Hide moving guest sprite ONLY while the matching-species fixed pose is active
			animal.visible = false
		else:
			# Keep the guest's own official sprite & matching animation (zero species morphing!)
			animal.visible = true
			if not preferred_animation.is_empty():
				if not animal.set_state(preferred_animation, true):
					animal.set_state("idle", true)
	return ok


func cancel(visit_id: String, animal: HybridAnimal3D = null) -> bool:
	if animal != null and is_instance_valid(animal):
		animal.visible = true
	if station_node == null or not station_node.has_method("cancel"):
		return false
	return bool(station_node.call("cancel", visit_id))


func restore_guest(animal: HybridAnimal3D) -> void:
	if animal != null and is_instance_valid(animal):
		animal.visible = true
		if service_point != null:
			var edge_pos: Vector3 = service_point.global_position
			edge_pos.y = 0.0
			animal.global_position = edge_pos


func _instantiate_station() -> void:
	if station_scene_path.is_empty() or not ResourceLoader.exists(station_scene_path):
		push_warning("ExpansionStation3D: Missing station scene: %s" % station_scene_path)
		return
	var packed: PackedScene = load(station_scene_path) as PackedScene
	if packed == null:
		return

	visual_pivot = Node3D.new()
	visual_pivot.name = "VisualPivot"
	visual_pivot.rotation_degrees = Vector3(0.0, isometric_yaw_deg, 0.0)
	visual_pivot.scale = Vector3.ONE * visual_scale
	add_child(visual_pivot)

	station_node = packed.instantiate() as Node3D
	visual_pivot.add_child(station_node)

	# Tighten Z-offsets on multi-layer stations so isometric camera never sees parallax gaps
	_tighten_station_layers()


func _tighten_station_layers() -> void:
	if station_node == null:
		return
	var act: String = get_activity()
	if act == "souvenir":
		var back: Sprite3D = station_node.get_node_or_null("Back") as Sprite3D
		var staff: Sprite3D = station_node.get_node_or_null("Staff") as Sprite3D
		var counter: Sprite3D = station_node.get_node_or_null("Counter") as Sprite3D
		if back:
			back.position.z = -0.010
		if staff:
			staff.position.z = 0.0
		if counter:
			counter.position.z = 0.010
	elif act == "watermill":
		var axle: Node3D = station_node.get_node_or_null("Axle") as Node3D
		var staff: Sprite3D = station_node.get_node_or_null("Staff") as Sprite3D
		if axle:
			axle.position.z = 0.018
			# Paddle water-contact spray particles at bottom of spinning wheel (WORLD.md)
			if axle.get_node_or_null("WatermillPaddleSpray") == null:
				var spray := CPUParticles3D.new()
				spray.name = "WatermillPaddleSpray"
				spray.position = Vector3(0.0, -0.55, 0.05)
				spray.amount = 6
				spray.lifetime = 0.9
				spray.direction = Vector3(0.3, 0.8, 0.2)
				spray.spread = 35.0
				spray.gravity = Vector3(0.0, -1.8, 0.0)
				spray.initial_velocity_min = 0.45
				spray.initial_velocity_max = 0.85
				var sq := QuadMesh.new()
				sq.size = Vector2(0.18, 0.18)
				var sm := StandardMaterial3D.new()
				sm.albedo_color = Color(0.92, 0.98, 1.0, 0.65)
				sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
				sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				sq.material = sm
				spray.mesh = sq
				spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				axle.add_child(spray)
		if staff:
			staff.position.z = 0.032
	elif act == "inn" or act == "massage":
		for n_name: String in ["Bed", "Resting", "Staff", "Oils"]:
			var sp: Sprite3D = station_node.get_node_or_null(n_name) as Sprite3D
			if sp:
				sp.position.z = minf(sp.position.z, 0.025)
	elif act == "private_bath":
		var rest: Sprite3D = station_node.get_node_or_null("Resting") as Sprite3D
		if rest:
			rest.position.z = 0.018


func _build_collision() -> void:
	if collision_radius <= 0.05:
		return
	var body := StaticBody3D.new()
	body.name = "StationCollision"
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = collision_radius
	cyl.height = 2.0
	col.shape = cyl
	col.position = Vector3(0.0, 1.0, 0.0)
	body.add_child(col)
	add_child(body)


func _build_interest_point() -> void:
	var approach_local := Vector3(0.0, 0.0, 2.0)
	if station_node != null:
		var ap: Marker3D = station_node.get_node_or_null("Approach") as Marker3D
		if ap != null:
			approach_local = ap.position * visual_scale

	# Transform Approach from camera-facing VisualPivot into world space (clamped on ground y=0)
	var yaw_rad: float = deg_to_rad(isometric_yaw_deg)
	var world_offset := Vector3(
		approach_local.x * cos(yaw_rad) + approach_local.z * sin(yaw_rad),
		0.0,
		-approach_local.x * sin(yaw_rad) + approach_local.z * cos(yaw_rad)
	)
	# Ensure approach lies safely outside nav_obstacle_radius + agent_radius (0.50m)
	var min_r: float = maxf(nav_obstacle_radius + 0.72, 2.0)
	if world_offset.length() < min_r:
		var dir: Vector3 = world_offset.normalized() if world_offset.length_squared() > 0.001 else Vector3(sin(yaw_rad), 0.0, cos(yaw_rad))
		world_offset = dir * min_r

	service_point = InterestPoint3D.new()
	service_point.name = "ServiceApproachPoint"
	service_point.point_id = service_point_id
	service_point.point_type = point_type
	service_point.capacity = 1
	service_point.interaction_duration_min = 5.0
	service_point.interaction_duration_max = 6.5
	service_point.preferred_animation = preferred_animation
	service_point.position = world_offset
	add_child(service_point)
