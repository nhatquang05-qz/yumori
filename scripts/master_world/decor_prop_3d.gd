class_name DecorProp3D
extends Node3D

## Modular 2.5D Living Decor Prop placed via DecorManager (Phase 4.3).
## Supports all 16 items from res://yumori_resort/catalog.json:
##  - Grounded bottom pivot [0.5, 1.0] or top hook pivot [0.5, 0.0] (chime)
##  - Torii dual-pillar collision (left & right pillars, center walkable!)
##  - Non-blocking mats (picnic, zen) and hanging chimes
##  - Motion types: wind (root-anchored shared wind), swing (chime pendulum), light (warm night OmniLight3D),
##    ripples (pond water-masked shader), flow (waterfall water-masked shader), none.
##  - Respects SettingsManager.reduced_motion and graphics_quality.

const WIND_SHADER_PATH: String = "res://shaders/living_artwork/living_sakura_unified.gdshader"
const WATER_MASK_SHADER_PATH: String = "res://shaders/master_world/decor_water_masked.gdshader"

var decor_id: String = ""
var instance_id: String = ""
var hook_id: String = ""
var info: Dictionary = {}
var is_preview_ghost: bool = false

var visual_pivot: Node3D = null
var visual_mesh: MeshInstance3D = null
var visual_sprite: Sprite3D = null
var night_light: OmniLight3D = null
var _shader_mat: ShaderMaterial = null
var _swing_t: float = 0.0
var _reduced_motion: bool = false


func configure(p_decor_id: String, p_instance_id: String, p_info: Dictionary, p_hook_id: String = "", preview_only: bool = false) -> void:
	decor_id = p_decor_id
	instance_id = p_instance_id
	info = p_info.duplicate(true)
	hook_id = p_hook_id
	is_preview_ghost = preview_only

	add_to_group("master_placed_decor")
	_sync_settings()
	_build_visual()
	if not is_preview_ghost:
		_build_collision()


func _process(delta: float) -> void:
	if is_preview_ghost:
		return
	var motion: String = str(info.get("motion", "none"))
	if motion == "swing" and visual_sprite != null:
		if _reduced_motion:
			visual_sprite.rotation.z = 0.0
		else:
			_swing_t += minf(delta, 0.05)
			visual_sprite.rotation.z = sin(_swing_t * 2.2) * 0.085


func apply_wind_state(speed_scale: float, strength: float, _direction: Vector3) -> void:
	if _shader_mat != null and str(info.get("motion", "")) == "wind":
		var eff: float = 0.0 if _reduced_motion else maxf(0.0, strength) * 0.55
		_shader_mat.set_shader_parameter("wind_strength", eff)
		_shader_mat.set_shader_parameter("wind_speed", 0.0 if _reduced_motion else maxf(0.0, speed_scale))


func refresh_settings() -> void:
	_sync_settings()
	if _shader_mat != null:
		var motion: String = str(info.get("motion", ""))
		if motion == "ripples" or motion == "flow":
			_shader_mat.set_shader_parameter("motion_scale", 0.0 if _reduced_motion else 1.0)
		elif motion == "wind" and _reduced_motion:
			_shader_mat.set_shader_parameter("wind_strength", 0.0)


func set_preview_valid(is_valid: bool) -> void:
	var tint: Color = Color(0.55, 1.0, 0.62, 0.72) if is_valid else Color(1.0, 0.42, 0.42, 0.72)
	if visual_sprite != null:
		visual_sprite.modulate = tint


func get_nav_carve_circles() -> Array[Dictionary]:
	## Returns world-space circles [{center: Vector3, radius: float}] to carve from NavMesh.
	var out: Array[Dictionary] = []
	if is_preview_ghost or not bool(info.get("blocks_nav", false)):
		return out
	var r: float = float(info.get("radius", 0.45))
	if r <= 0.05:
		return out
	if bool(info.get("dual_pillar", false)):
		var ox: float = float(info.get("pillar_offset_x", 1.25))
		out.append({"center": to_global(Vector3(-ox, 0.0, 0.0)), "radius": r + 0.15})
		out.append({"center": to_global(Vector3(ox, 0.0, 0.0)), "radius": r + 0.15})
	else:
		out.append({"center": global_position, "radius": r + 0.18})
	return out


func _sync_settings() -> void:
	var set_mgr: Node = get_tree().get_root().get_node_or_null("SettingsManager") if get_tree() != null else null
	if set_mgr != null:
		_reduced_motion = bool(set_mgr.get("reduced_motion"))


func _build_visual() -> void:
	var tex_path: String = str(info.get("texture_path", ""))
	var tex: Texture2D = load(tex_path) as Texture2D if ResourceLoader.exists(tex_path) else null
	if tex == null:
		return

	visual_pivot = Node3D.new()
	visual_pivot.name = "DecorVisualPivot"
	visual_pivot.rotation_degrees = Vector3(0.0, 45.0, 0.0)
	add_child(visual_pivot)

	var world_w: float = float(info.get("width", 2.0))
	var aspect: float = float(tex.get_height()) / maxf(1.0, float(tex.get_width()))
	var world_h: float = world_w * aspect
	var motion: String = str(info.get("motion", "none"))
	var lay_flat: bool = bool(info.get("lay_flat", false))
	var pivot_arr: Array = info.get("pivot", [0.5, 1.0])
	var pivot_y: float = float(pivot_arr[1]) if pivot_arr.size() >= 2 else 1.0

	if not is_preview_ghost and (motion == "wind" or motion == "ripples" or motion == "flow"):
		var quad := QuadMesh.new()
		quad.size = Vector2(world_w, world_h)
		if motion == "wind":
			quad.subdivide_width = 4
			quad.subdivide_depth = 8

		visual_mesh = MeshInstance3D.new()
		visual_mesh.name = "DecorMesh"
		visual_mesh.mesh = quad
		visual_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual_mesh.position = Vector3(0.0, world_h * 0.5, 0.0)

		if motion == "wind" and ResourceLoader.exists(WIND_SHADER_PATH):
			_shader_mat = ShaderMaterial.new()
			_shader_mat.shader = load(WIND_SHADER_PATH) as Shader
			_shader_mat.set_shader_parameter("albedo_tex", tex)
			_shader_mat.set_shader_parameter("wind_strength", 0.0 if _reduced_motion else 0.55)
			_shader_mat.set_shader_parameter("sway_amplitude", 0.065)
			_shader_mat.set_shader_parameter("phase_offset", fmod(absf(position.x * 0.7 + position.z * 0.4), TAU))
			visual_mesh.material_override = _shader_mat
		elif (motion == "ripples" or motion == "flow") and ResourceLoader.exists(WATER_MASK_SHADER_PATH):
			_shader_mat = ShaderMaterial.new()
			_shader_mat.shader = load(WATER_MASK_SHADER_PATH) as Shader
			_shader_mat.set_shader_parameter("albedo_tex", tex)
			_shader_mat.set_shader_parameter("mode", 0 if motion == "ripples" else 1)
			_shader_mat.set_shader_parameter("motion_scale", 0.0 if _reduced_motion else 1.0)
			visual_mesh.material_override = _shader_mat
		visual_pivot.add_child(visual_mesh)
	else:
		visual_sprite = Sprite3D.new()
		visual_sprite.name = "DecorSprite"
		visual_sprite.texture = tex
		visual_sprite.pixel_size = world_w / maxf(1.0, float(tex.get_width()))
		visual_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		visual_sprite.alpha_scissor_threshold = 0.42
		visual_sprite.render_priority = 0
		visual_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if lay_flat:
			visual_sprite.axis = Vector3.AXIS_Y
			visual_sprite.position = Vector3(0.0, 0.04, 0.0)
		elif pivot_y <= 0.1:
			# Top-anchored chime: hangs downward from hook at (0, 0, 0) so rotation.z swings around the hook!
			visual_sprite.centered = true
			visual_sprite.offset = Vector2(0.0, -float(tex.get_height()) * 0.5)
			visual_sprite.position = Vector3.ZERO
		else:
			visual_sprite.position = Vector3(0.0, world_h * 0.5, 0.0)
		visual_pivot.add_child(visual_sprite)

	if not is_preview_ghost and motion == "light":
		night_light = OmniLight3D.new()
		night_light.name = "LanternNightLight"
		night_light.light_color = Color(1.0, 0.78, 0.42)
		night_light.light_energy = 0.0 # Driven by HybridEnvironment3D at dusk/night
		night_light.omni_range = 5.0
		night_light.shadow_enabled = false
		night_light.position = Vector3(0.0, world_h * 0.65, 0.0)
		add_child(night_light)


func _build_collision() -> void:
	if not bool(info.get("blocks_nav", false)):
		return
	var r: float = float(info.get("radius", 0.45))
	if r <= 0.05:
		return

	var body := StaticBody3D.new()
	body.name = "DecorCollision"
	if bool(info.get("dual_pillar", false)):
		# Torii gate: two separate pillar colliders so guests can walk cleanly through the center!
		var ox: float = float(info.get("pillar_offset_x", 1.25))
		for pair: Array in [["LeftPillar", -ox], ["RightPillar", ox]]:
			var col := CollisionShape3D.new()
			col.name = str(pair[0])
			var cyl := CylinderShape3D.new()
			cyl.radius = r
			cyl.height = 2.4
			col.shape = cyl
			col.position = Vector3(float(pair[1]), 1.2, 0.0)
			body.add_child(col)
	else:
		var col := CollisionShape3D.new()
		col.name = "BaseCollider"
		var cyl := CylinderShape3D.new()
		cyl.radius = r
		cyl.height = 1.8
		col.shape = cyl
		col.position = Vector3(0.0, 0.9, 0.0)
		body.add_child(col)
	add_child(body)
