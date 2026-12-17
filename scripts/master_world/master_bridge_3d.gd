class_name MasterBridge3D
extends Node3D

## Modular Arched Bridge Scene (Master World + Yumori Expansion Rear/Deck/Front layered art).
## Preserves MasterBridge3D class, "master_bridges_3d" group, and legacy APIs while unifying
## elevation math with arch.gd (16-segment piecewise linear arch matching ConcavePolygonShape3D
## and sloped 16-segment guardrails — zero double-elevation!).
## Visual sprites face the orthographic isometric camera while physics/NavMesh stay in world space.

enum BridgeStyle {
	WOOD = 0,
	RED = 1,
	STONE = 2,
}

const ARCH_STEPS: int = 16

@export var bridge_style: BridgeStyle = BridgeStyle.WOOD
@export var bridge_texture_path: String = "" # Legacy optional override (empty -> uses Expansion Rear/Deck/Front)
@export_range(2.5, 8.0, 0.1) var span_length: float = 5.8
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
	_build_markers()
	_build_bridge_visual()
	_build_bridge_physics()


func arch_point(t: float, z_local: float) -> Vector3:
	return Vector3((t - 0.5) * span_length, arch_height * sin(t * PI), z_local)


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
	## Flat corridor nav faces at y=0 connecting West & East river banks seamlessly
	## (avoids Recast dual-layer voxel culling). Elevation is applied ONCE via get_deck_elevation_at()
	## matching the exact 16-segment arched collider surface!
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
	## Exact piecewise-linear elevation matching the 16-segment ConcavePolygonShape3D collider (arch.gd math).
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
	# Rotate ONLY visual presentation toward orthographic isometric camera; keep world-space physics intact!
	visuals_root.rotation_degrees = Vector3(0.0, isometric_yaw_deg - rotation_degrees.y, 0.0)
	add_child(visuals_root)

	var paths: Dictionary = _resolve_style_paths()
	var rail_tex: Texture2D = load(str(paths["rail"])) as Texture2D if ResourceLoader.exists(str(paths["rail"])) else null
	var deck_tex: Texture2D = load(str(paths["deck"])) as Texture2D if ResourceLoader.exists(str(paths["deck"])) else null

	if rail_tex == null or deck_tex == null:
		return

	var scale_ratio: float = artwork_width / 5.6
	# Isometric pitch (-35.264 deg) compensated Rear/Deck/Front positions:
	# Keeps Rear cleanly behind crossing animals (z=-0.42), Deck under feet (z=0), Front framing animals (z=+0.42)
	# while locking all three layers tightly together with zero vertical floating gap or river clipping.
	var rear := _make_bridge_sprite("Rear", rail_tex, 0.0142 * scale_ratio, Vector3(-0.18 * scale_ratio, 0.78 * scale_ratio, -0.42 * scale_ratio))
	visuals_root.add_child(rear)

	var deck := _make_bridge_sprite("Deck", deck_tex, 0.0145 * scale_ratio, Vector3(0.0, 0.72 * scale_ratio, 0.0))
	visuals_root.add_child(deck)

	var front := _make_bridge_sprite("Front", rail_tex, 0.0142 * scale_ratio, Vector3(0.18 * scale_ratio, 1.08 * scale_ratio, 0.42 * scale_ratio))
	visuals_root.add_child(front)


func _make_bridge_sprite(node_name: String, tex: Texture2D, px_size: float, local_pos: Vector3) -> Sprite3D:
	var sp := Sprite3D.new()
	sp.name = node_name
	sp.texture = tex
	sp.pixel_size = px_size
	sp.position = local_pos
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sp.alpha_scissor_threshold = 0.42
	sp.render_priority = 0 # No forced render_priority: true 3D Z-buffer depth sorting!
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

	# 2. Sloped 16-segment guardrails along both sides following the arch curve (matches arch.gd)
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
