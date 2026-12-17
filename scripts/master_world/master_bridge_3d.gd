class_name MasterBridge3D
extends Node3D

## Unified Coordinate Arched Bridge (Reconstruction 03).
## CRITICAL FIX: Visual sprites (Rear, Deck, Front), 16-segment arched ConcavePolygonShape3D deck,
## 16-segment sloped guardrails, Entry/Exit markers, and walkable NavMesh corridor ALL share the
## EXACT SAME coordinate basis (Node3D rotated to Yaw = +45° matching the orthographic camera X axis,
## perpendicular to the (+0.707, 0, +0.707) river channel underneath)!
## Zero visual-vs-physics rotation mismatch and zero double-elevation!

enum BridgeStyle {
	WOOD = 0,
	RED = 1,
	STONE = 2,
}

const ARCH_STEPS: int = 16

@export var bridge_style: BridgeStyle = BridgeStyle.WOOD
@export var bridge_texture_path: String = "" # Preserved for scene compatibility
@export_range(2.5, 8.0, 0.1) var span_length: float = 5.6
@export_range(1.4, 3.6, 0.1) var deck_width: float = 2.6
@export_range(0.15, 1.2, 0.05) var arch_height: float = 0.55
@export var artwork_width: float = 5.6
@export var isometric_yaw_deg: float = 45.0

var deck_body: StaticBody3D = null
var entry_marker: Marker3D = null
var exit_marker: Marker3D = null
var visuals_root: Node3D = null


func _ready() -> void:
	add_to_group("master_bridges_3d")
	# Guarantee unified coordinate frame: bridge physics, nav corridor, and visuals share isometric Yaw = +45°!
	if absf(rotation_degrees.y - isometric_yaw_deg) > 1.0:
		rotation_degrees.y = isometric_yaw_deg
	_build_markers()
	_build_bridge_visual()
	_build_bridge_physics()


func arch_point(t: float, z_local: float) -> Vector3:
	return Vector3((t - 0.5) * span_length, arch_height * sin(t * PI), z_local)


func get_end_world_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if entry_marker != null:
		out.append(entry_marker.global_position)
	else:
		out.append(to_global(arch_point(0.0, 0.0)))
	if exit_marker != null:
		out.append(exit_marker.global_position)
	else:
		out.append(to_global(arch_point(1.0, 0.0)))
	return out


func get_arch_collision_faces() -> PackedVector3Array:
	var triangles := PackedVector3Array()
	var half_w: float = deck_width * 0.5
	for i: int in range(ARCH_STEPS):
		var t0: float = float(i) / float(ARCH_STEPS)
		var t1: float = float(i + 1) / float(ARCH_STEPS)
		var a: Vector3 = arch_point(t0, -half_w)
		var b: Vector3 = arch_point(t1, -half_w)
		var c: Vector3 = arch_point(t1,  half_w)
		var d: Vector3 = arch_point(t0,  half_w)
		triangles.append_array([a, b, c, a, c, d])
	return triangles


func get_walkable_nav_faces() -> PackedVector3Array:
	## Flat corridor nav faces at y=0 aligned strictly along the bridge's centerline
	## (half_w=0.95 minus agent_radius=0.50 -> walkable |z|<=0.45 strictly between Rear -0.70 and Front +0.70!).
	var faces := PackedVector3Array()
	var half_l: float = span_length * 0.5 + 1.25
	var half_w: float = 0.95
	var a: Vector3 = global_transform * Vector3(-half_l, 0.0, -half_w)
	var b: Vector3 = global_transform * Vector3( half_l, 0.0, -half_w)
	var c: Vector3 = global_transform * Vector3( half_l, 0.0,  half_w)
	var d: Vector3 = global_transform * Vector3(-half_l, 0.0,  half_w)
	faces.append_array([a, b, c, a, c, d])
	return faces


func get_deck_elevation_at(world_pos: Vector3) -> float:
	## Exact piecewise-linear elevation matching the 16-segment ConcavePolygonShape3D collider (single elevation!).
	var local: Vector3 = to_local(world_pos)
	if absf(local.z) > deck_width * 0.55 or absf(local.x) > span_length * 0.5:
		return -1.0
	var f_idx: float = clampf(local.x / span_length + 0.5, 0.0, 1.0) * float(ARCH_STEPS)
	var i: int = mini(floori(f_idx), ARCH_STEPS - 1)
	var frac: float = f_idx - float(i)
	var y0: float = arch_point(float(i) / float(ARCH_STEPS), 0.0).y
	var y1: float = arch_point(float(i + 1) / float(ARCH_STEPS), 0.0).y
	local.y = lerpf(y0, y1, frac)
	return to_global(local).y


func _build_markers() -> void:
	entry_marker = get_node_or_null("Entry") as Marker3D
	if entry_marker == null:
		entry_marker = Marker3D.new()
		entry_marker.name = "Entry"
		add_child(entry_marker)
	entry_marker.position = arch_point(0.0, 0.0)

	exit_marker = get_node_or_null("Exit") as Marker3D
	if exit_marker == null:
		exit_marker = Marker3D.new()
		exit_marker.name = "Exit"
		add_child(exit_marker)
	exit_marker.position = arch_point(1.0, 0.0)


func _resolve_style_paths() -> Dictionary:
	match bridge_style:
		BridgeStyle.RED:
			return {
				"rail": "res://yumori_expansion/art/red_rail.png",
				"deck": "res://yumori_expansion/art/red_deck.png",
			}
		BridgeStyle.STONE:
			return {
				"rail": "res://yumori_expansion/art/stone_rail.png",
				"deck": "res://yumori_expansion/art/stone_deck.png",
			}
		_:
			return {
				"rail": "res://yumori_expansion/art/wood_rail.png",
				"deck": "res://yumori_expansion/art/wood_deck.png",
			}


func _build_bridge_visual() -> void:
	if visuals_root != null:
		return
	visuals_root = Node3D.new()
	visuals_root.name = "BridgeVisuals"
	# ZERO extra rotation! Bridge node is already at isometric Yaw = +45° so visuals == physics == NavMesh!
	visuals_root.rotation_degrees = Vector3.ZERO
	add_child(visuals_root)

	var paths: Dictionary = _resolve_style_paths()
	var rail_tex: Texture2D = load(str(paths["rail"])) as Texture2D if ResourceLoader.exists(str(paths["rail"])) else null
	var deck_tex: Texture2D = load(str(paths["deck"])) as Texture2D if ResourceLoader.exists(str(paths["deck"])) else null
	if rail_tex == null or deck_tex == null:
		return

	var scale_ratio: float = artwork_width / 5.6
	# Calibrated under -35.264 deg isometric pitch:
	# - Rear railing at z=-0.70 stays cleanly BEHIND crossing animals via hardware Z-buffer
	# - Deck at z=-0.10, y=0.38 sits directly beneath animals' feet as they follow y=0..0.55..0 arch
	# - Front railing at z=+0.70 frames animals naturally in foreground (animals constrained to |z|<=0.44!)
	var rear := _make_bridge_sprite("Rear", rail_tex, 0.0144 * scale_ratio, Vector3(-0.14 * scale_ratio, 0.44 * scale_ratio, -0.70 * scale_ratio))
	visuals_root.add_child(rear)

	var deck := _make_bridge_sprite("Deck", deck_tex, 0.0148 * scale_ratio, Vector3(0.0, 0.38 * scale_ratio, -0.10 * scale_ratio))
	visuals_root.add_child(deck)

	var front := _make_bridge_sprite("Front", rail_tex, 0.0144 * scale_ratio, Vector3(0.14 * scale_ratio, 0.78 * scale_ratio, 0.70 * scale_ratio))
	visuals_root.add_child(front)


func _make_bridge_sprite(node_name: String, tex: Texture2D, px_size: float, local_pos: Vector3) -> Sprite3D:
	var sp := Sprite3D.new()
	sp.name = node_name
	sp.texture = tex
	sp.pixel_size = px_size
	sp.position = local_pos
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sp.alpha_scissor_threshold = 0.42
	sp.render_priority = 0
	sp.shaded = true
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return sp


func _build_bridge_physics() -> void:
	if deck_body != null:
		return
	deck_body = StaticBody3D.new()
	deck_body.name = "BridgePhysicsBody"
	add_child(deck_body)

	# 1. Exact 16-segment arched walkable deck collider (matches arch.gd & get_deck_elevation_at)
	var deck_col := CollisionShape3D.new()
	deck_col.name = "ArchDeckCollision"
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(get_arch_collision_faces())
	deck_col.shape = concave
	deck_body.add_child(deck_col)

	# 2. Sloped 16-segment guardrails along both sides following the arch curve
	var half_w: float = deck_width * 0.5
	for side: float in [-1.0, 1.0]:
		var side_name: String = "Back" if side < 0.0 else "Front"
		for i: int in range(ARCH_STEPS):
			var a: Vector3 = arch_point(float(i) / float(ARCH_STEPS), side * (half_w + 0.07))
			var b: Vector3 = arch_point(float(i + 1) / float(ARCH_STEPS), side * (half_w + 0.07))
			var rail := CollisionShape3D.new()
			rail.name = "Railing_%s_%d" % [side_name, i]
			var shape := BoxShape3D.new()
			shape.size = Vector3(a.distance_to(b) + 0.02, 0.88, 0.14)
			rail.shape = shape
			rail.position = (a + b) * 0.5 + Vector3.UP * 0.44
			rail.rotation.z = atan2(b.y - a.y, b.x - a.x)
			deck_body.add_child(rail)
