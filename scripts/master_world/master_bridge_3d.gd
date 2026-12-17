class_name MasterBridge3D
extends Node3D

## Modular Arched Bridge Scene with REAL 3D elevation physics deck + railing collisions +
## foreground/background depth-sorted artwork + NavMesh-ready walkable arch geometry.
## Moving this node in Godot Editor automatically moves its artwork, physics deck, railings, and nav faces!

@export var bridge_texture_path: String = "res://assets/master_world/props/wooden_bridge.png"
@export_range(2.5, 8.0, 0.1) var span_length: float = 5.6
@export_range(1.4, 3.6, 0.1) var deck_width: float = 2.6
@export_range(0.15, 1.2, 0.05) var arch_height: float = 0.48
@export var artwork_width: float = 5.4
@export var isometric_yaw_deg: float = 45.0

var deck_body: StaticBody3D = null
var visual_mesh: MeshInstance3D = null


func _ready() -> void:
	add_to_group("master_bridges_3d")
	_build_bridge_visual()
	_build_bridge_physics()


func get_walkable_nav_faces() -> PackedVector3Array:
	## Returns seamless bridge corridor faces at ground level (y=0) connecting West & East banks
	## without overlapping Recast height layers (avoids voxel culling & waypoint stutter).
	## True 3D arched elevation is applied smoothly via get_deck_elevation_at() + BridgePhysicsBody!
	var faces := PackedVector3Array()
	var half_l: float = span_length * 0.5 + 1.1
	var half_w: float = deck_width * 0.5

	var a: Vector3 = global_transform * Vector3(-half_l, 0.0, -half_w)
	var b: Vector3 = global_transform * Vector3( half_l, 0.0, -half_w)
	var c: Vector3 = global_transform * Vector3( half_l, 0.0,  half_w)
	var d: Vector3 = global_transform * Vector3(-half_l, 0.0,  half_w)
	faces.append_array([a, b, c, a, c, d])
	return faces


func get_deck_elevation_at(world_pos: Vector3) -> float:
	var local: Vector3 = global_transform.affine_inverse() * world_pos
	var half_l: float = span_length * 0.5
	if absf(local.x) <= half_l and absf(local.z) <= deck_width * 0.65:
		var t: float = clampf((local.x + half_l) / span_length, 0.0, 1.0)
		return global_position.y + sin(t * PI) * arch_height
	return -1.0


func _build_bridge_visual() -> void:
	if not ResourceLoader.exists(bridge_texture_path):
		return
	var tex: Texture2D = load(bridge_texture_path) as Texture2D
	if tex == null:
		return

	if visual_mesh == null:
		visual_mesh = MeshInstance3D.new()
		visual_mesh.name = "BridgeArtwork"
		add_child(visual_mesh)

	var aspect: float = float(tex.get_height()) / maxf(float(tex.get_width()), 1.0)
	var art_h: float = artwork_width * aspect

	# Align 2.5D bridge visual so its wooden deck sits directly under animals walking across local (0, arch_height, 0)
	visual_mesh.mesh = LivingArtworkProp3D.build_subdivided_quad(artwork_width, art_h, 4, 4)
	visual_mesh.position = Vector3(0.0, -0.85, 0.0)
	visual_mesh.rotation_degrees = Vector3(0.0, isometric_yaw_deg - rotation_degrees.y, 0.0)
	visual_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.42
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.90
	mat.metallic_specular = 0.04
	visual_mesh.material_override = mat


func _build_bridge_physics() -> void:
	if deck_body != null:
		return
	deck_body = StaticBody3D.new()
	deck_body.name = "BridgePhysicsBody"
	add_child(deck_body)

	# 1. Arched walkable deck collision (matches real arch_height)
	var deck_col := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	var local_faces := PackedVector3Array()
	var segs: int = 8
	var half_l: float = span_length * 0.5
	var half_w: float = deck_width * 0.5
	for i: int in range(segs):
		var t0: float = float(i) / float(segs)
		var t1: float = float(i + 1) / float(segs)
		var x0: float = lerpf(-half_l, half_l, t0)
		var x1: float = lerpf(-half_l, half_l, t1)
		var y0: float = sin(t0 * PI) * arch_height
		var y1: float = sin(t1 * PI) * arch_height
		var a := Vector3(x0, y0, -half_w)
		var b := Vector3(x1, y1, -half_w)
		var c := Vector3(x1, y1, half_w)
		var d := Vector3(x0, y0, half_w)
		local_faces.append_array([a, b, c, a, c, d])
	concave.set_faces(local_faces)
	deck_col.shape = concave
	deck_body.add_child(deck_col)

	# 2. Left & right bridge railing guardrails (prevent animals falling into river)
	for side: float in [-1.0, 1.0]:
		var rail := CollisionShape3D.new()
		rail.name = "Railing_%s" % ("Back" if side < 0.0 else "Front")
		var box := BoxShape3D.new()
		box.size = Vector3(span_length * 0.92, 0.9, 0.18)
		rail.shape = box
		rail.position = Vector3(0.0, arch_height * 0.65 + 0.45, side * (half_w + 0.09))
		deck_body.add_child(rail)
