class_name EnvironmentManager
extends Node2D

## Centralized environmental animation & atmosphere manager for Yumori.
## Strictly isolates each effect category into its designated render layer:
##   - WaterLayer (-30): border-safe water surface & waterfall shaders
##   - WaterEffectsLayer (-25): water-only ripples clamped within water_regions
##   - LocalEffectsLayer (+10): hot spring steam (source-bound) & localized lantern/window lights
##   - WorldLightingLayer (+30): smooth Day/Night CanvasModulate
##   - EffectsLayer (+40): serene ambient particles (petals, night fireflies) strictly below UILayer

signal time_phase_changed(phase_name: String)
signal graphics_quality_changed(quality: GraphicsQuality)
signal performance_mode_changed(mode: PerformanceMode)

enum TimePhase {
	MORNING,
	DAY,
	DUSK,
	NIGHT,
}

enum GraphicsQuality {
	LOW,
	MEDIUM,
	HIGH,
}

enum PerformanceMode {
	FPS_60,
	POWER_SAVER_30,
}

const DEFAULT_CONFIG_PATH: String = "res://data/environment_config.json"
const WATER_SHADER_PATH: String = "res://shaders/water_surface.gdshader"
const FOLIAGE_SHADER_PATH: String = "res://shaders/foliage_sway.gdshader"

@export_file("*.json") var config_path: String = DEFAULT_CONFIG_PATH
@export_range(10.0, 3600.0, 5.0) var cycle_duration_sec: float = 240.0
@export var auto_advance_time: bool = true
@export_range(0.0, 1.0, 0.05) var effect_intensity: float = 1.0:
	set(value):
		effect_intensity = clampf(value, 0.0, 1.0)
		_apply_shader_intensity()
@export var effects_enabled: bool = true:
	set(value):
		effects_enabled = value
		_apply_quality_and_visibility()
@export var graphics_quality: GraphicsQuality = GraphicsQuality.HIGH:
	set(value):
		graphics_quality = value
		_apply_quality_and_visibility()
		graphics_quality_changed.emit(graphics_quality)
@export var performance_mode: PerformanceMode = PerformanceMode.FPS_60:
	set(value):
		performance_mode = value
		_apply_performance_mode()
		performance_mode_changed.emit(performance_mode)
@export_range(64.0, 600.0, 16.0) var cull_margin_px: float = 220.0

var time_normalized: float = 0.35
var current_phase: TimePhase = TimePhase.DAY
var night_factor: float = 0.0
var min_effect_spacing_px: float = 96.0

var _config: Dictionary = {}
var _keyframes: Array[Dictionary] = []
var _water_regions: Dictionary = {}

var _canvas_modulate: CanvasModulate = null
var _water_materials: Array[ShaderMaterial] = []
var _foliage_materials: Array[ShaderMaterial] = []

var _world_camera: WorldCamera = null
var _slot_manager: BuildingSlotManager = null
var _water_fx_root: Node2D = null
var _local_fx_root: Node2D = null
var _lights_root: Node2D = null
var _ambient_fx_root: Node2D = null
var _radial_light_texture: ImageTexture = null

# Pre-allocated pooled ambient effect records (zero per-frame node creation).
var _steam_items: Array[Dictionary] = []
var _ripple_items: Array[Dictionary] = []
var _petal_items: Array[Dictionary] = []
var _firefly_items: Array[Dictionary] = []
var _light_items: Array[Dictionary] = []

var _petal_bounds: Rect2 = Rect2(-820.0, -1180.0, 1640.0, 2360.0)
var _firefly_bounds: Rect2 = Rect2(-700.0, -900.0, 1400.0, 1800.0)

var _elapsed_time: float = 0.0
var _cull_timer: float = 0.0
var _is_setup: bool = false


func setup(
	registry: AssetRegistry,
	water_layer: WorldLayer,
	water_effects_layer: WorldLayer,
	entities_root: Node2D,
	local_effects_layer: WorldLayer,
	foreground_layer: WorldLayer,
	world_lighting_layer: Node2D,
	effects_layer: WorldLayer,
	slot_manager: BuildingSlotManager,
	world_camera: WorldCamera
) -> void:
	_world_camera = world_camera
	_slot_manager = slot_manager
	_load_config(config_path)

	# WorldLightingLayer owns Day/Night CanvasModulate.
	var lighting_parent: Node2D = world_lighting_layer if world_lighting_layer != null else self
	if _canvas_modulate != null and is_instance_valid(_canvas_modulate):
		_canvas_modulate.queue_free()
	_canvas_modulate = CanvasModulate.new()
	_canvas_modulate.name = "DayNightModulate"
	lighting_parent.add_child(_canvas_modulate)

	# Isolated layer roots.
	var water_fx_parent: Node2D = water_effects_layer if water_effects_layer != null else self
	var local_fx_parent: Node2D = local_effects_layer if local_effects_layer != null else self
	var ambient_fx_parent: Node2D = effects_layer if effects_layer != null else self

	_clear_existing_children(water_fx_parent)
	_clear_existing_children(local_fx_parent)
	_clear_existing_children(ambient_fx_parent)

	_water_fx_root = Node2D.new()
	_water_fx_root.name = "WaterRipples"
	water_fx_parent.add_child(_water_fx_root)

	_local_fx_root = Node2D.new()
	_local_fx_root.name = "HotSpringSteam"
	local_fx_parent.add_child(_local_fx_root)

	_lights_root = Node2D.new()
	_lights_root.name = "NightLights"
	lighting_parent.add_child(_lights_root)

	_ambient_fx_root = Node2D.new()
	_ambient_fx_root.name = "AmbientFXPool"
	ambient_fx_parent.add_child(_ambient_fx_root)

	_create_shared_light_resources()
	_setup_water_shaders(water_layer)
	_setup_foliage_shaders(entities_root, foreground_layer)
	_setup_ambient_fx_pools(registry)
	_setup_night_lights()

	_is_setup = true
	_apply_performance_mode()
	_update_lighting_from_time(true)
	_apply_quality_and_visibility()
	_update_camera_culling()


func _process(delta: float) -> void:
	if not _is_setup:
		return

	_elapsed_time += delta

	if auto_advance_time and cycle_duration_sec > 0.0:
		time_normalized = fposmod(time_normalized + delta / cycle_duration_sec, 1.0)
		_update_lighting_from_time(false)

	if not effects_enabled or effect_intensity <= 0.001:
		return

	_update_steam(delta)
	_update_petals(delta)
	_update_fireflies(delta)
	_update_night_lights()

	_cull_timer += delta
	var cull_interval: float = 0.25 if performance_mode == PerformanceMode.POWER_SAVER_30 else 0.12
	if _cull_timer >= cull_interval:
		_cull_timer = 0.0
		_update_camera_culling()


func set_time_normalized(t: float) -> void:
	time_normalized = fposmod(t, 1.0)
	if _is_setup:
		_update_lighting_from_time(false)
		_update_night_lights()


func set_time_phase(phase: TimePhase) -> void:
	match phase:
		TimePhase.MORNING:
			set_time_normalized(0.10)
		TimePhase.DAY:
			set_time_normalized(0.42)
		TimePhase.DUSK:
			set_time_normalized(0.72)
		TimePhase.NIGHT:
			set_time_normalized(0.90)


func get_phase_name(phase: TimePhase = current_phase) -> String:
	match phase:
		TimePhase.MORNING:
			return "morning"
		TimePhase.DAY:
			return "day"
		TimePhase.DUSK:
			return "dusk"
		TimePhase.NIGHT:
			return "night"
	return "day"


func get_ambient_color() -> Color:
	return _canvas_modulate.color if _canvas_modulate != null else Color.WHITE


func is_point_in_water_region(world_pos: Vector2, region_id: String = "") -> bool:
	if not region_id.is_empty():
		if not _water_regions.has(region_id):
			return false
		return (_water_regions[region_id] as Rect2).has_point(world_pos)
	for rect: Rect2 in _water_regions.values():
		if rect.has_point(world_pos):
			return true
	return false


func get_active_particle_counts() -> Dictionary:
	return {
		"steam": _count_visible(_steam_items),
		"ripples": _count_visible(_ripple_items),
		"petals": _count_visible(_petal_items),
		"fireflies": _count_visible(_firefly_items),
		"lights": _count_visible(_light_items),
	}


func get_total_pooled_counts() -> Dictionary:
	return {
		"steam": _steam_items.size(),
		"ripples": _ripple_items.size(),
		"petals": _petal_items.size(),
		"fireflies": _firefly_items.size(),
		"lights": _light_items.size(),
	}


func refresh_building_lights() -> void:
	if not _is_setup:
		return
	for item: Dictionary in _light_items:
		var slot_id: String = str(item.get("building_id", ""))
		if not slot_id.is_empty() and _slot_manager != null:
			item["unlocked"] = _slot_manager.is_slot_unlocked(slot_id)
	_update_night_lights()


func _load_config(path: String) -> void:
	_config.clear()
	_keyframes.clear()
	_water_regions.clear()

	if FileAccess.file_exists(path):
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		if file != null:
			var json := JSON.new()
			if json.parse(file.get_as_text()) == OK and json.data is Dictionary:
				_config = json.data as Dictionary
			file.close()

	min_effect_spacing_px = maxf(16.0, float(_config.get("min_effect_spacing_px", 96.0)))

	var cycle_cfg: Dictionary = _config.get("cycle", {}) as Dictionary
	cycle_duration_sec = maxf(10.0, float(cycle_cfg.get("duration_sec", cycle_duration_sec)))
	time_normalized = fposmod(float(cycle_cfg.get("initial_time_normalized", 0.35)), 1.0)
	auto_advance_time = bool(cycle_cfg.get("auto_advance", true))

	if cycle_cfg.has("keyframes") and cycle_cfg["keyframes"] is Array:
		for kf: Variant in cycle_cfg["keyframes"]:
			if kf is Dictionary:
				_keyframes.append(kf as Dictionary)

	if _keyframes.is_empty():
		_keyframes = [
			{"t": 0.0, "phase": "morning", "color": "#fff0e0", "night_factor": 0.2},
			{"t": 0.35, "phase": "day", "color": "#ffffff", "night_factor": 0.0},
			{"t": 0.72, "phase": "dusk", "color": "#ffc69e", "night_factor": 0.5},
			{"t": 0.90, "phase": "night", "color": "#8997cf", "night_factor": 1.0},
			{"t": 1.0, "phase": "morning", "color": "#fff0e0", "night_factor": 0.2},
		]

	if _config.has("water_regions") and _config["water_regions"] is Array:
		for raw_region: Variant in _config["water_regions"]:
			if raw_region is Dictionary:
				var r: Dictionary = raw_region as Dictionary
				var rid: String = str(r.get("id", ""))
				if not rid.is_empty():
					_water_regions[rid] = Rect2(
						float(r.get("x", 0.0)),
						float(r.get("y", 0.0)),
						maxf(1.0, float(r.get("width", 100.0))),
						maxf(1.0, float(r.get("height", 100.0)))
					)

	_petal_bounds = _parse_rect(_config.get("petal_spawn_rect", {}), _petal_bounds)
	_firefly_bounds = _parse_rect(_config.get("firefly_spawn_rect", {}), _firefly_bounds)


func _create_shared_light_resources() -> void:
	# Build a pure, smooth radial falloff ImageTexture (128x128) where alpha & RGB
	# smoothly reach exact (0, 0, 0, 0) well inside the circular radius (r >= 0.92).
	# Guarantees zero square borders at any zoom level on GL Compatibility Renderer.
	if _radial_light_texture == null:
		const TEX_SIZE: int = 128
		var img: Image = Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
		var center: float = (float(TEX_SIZE) - 1.0) * 0.5
		var max_r: float = float(TEX_SIZE) * 0.46
		for y: int in range(TEX_SIZE):
			var dy: float = float(y) - center
			for x: int in range(TEX_SIZE):
				var dx: float = float(x) - center
				var dist_norm: float = sqrt(dx * dx + dy * dy) / max_r
				if dist_norm >= 1.0:
					img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
				else:
					var inv: float = 1.0 - dist_norm
					var falloff: float = inv * inv * (3.0 - 2.0 * inv) * inv
					img.set_pixel(x, y, Color(falloff, falloff, falloff, falloff))
		_radial_light_texture = ImageTexture.create_from_image(img)


func _setup_water_shaders(water_layer: WorldLayer) -> void:
	_water_materials.clear()
	if water_layer == null or not ResourceLoader.exists(WATER_SHADER_PATH):
		return
	var water_shader: Shader = load(WATER_SHADER_PATH) as Shader
	if water_shader == null:
		return

	for child: Node in water_layer.get_children():
		if not (child is Sprite2D):
			continue
		var sprite: Sprite2D = child as Sprite2D
		var mat := ShaderMaterial.new()
		mat.shader = water_shader
		var is_falls: bool = sprite.name.find("falls") != -1
		mat.set_shader_parameter("wave_speed", 2.2 if is_falls else 1.3)
		mat.set_shader_parameter("wave_strength", 0.0038 if is_falls else 0.0024)
		mat.set_shader_parameter("flow_speed", 1.8 if is_falls else 0.0)
		mat.set_shader_parameter("shimmer_strength", 0.16 if is_falls else 0.11)
		mat.set_shader_parameter("intensity", effect_intensity)
		sprite.material = mat
		_water_materials.append(mat)


func _setup_foliage_shaders(entities_root: Node2D, foreground_layer: WorldLayer) -> void:
	_foliage_materials.clear()
	if not ResourceLoader.exists(FOLIAGE_SHADER_PATH):
		return
	var foliage_shader: Shader = load(FOLIAGE_SHADER_PATH) as Shader
	if foliage_shader == null:
		return

	var prefixes: Array = _config.get("foliage_prefixes", [
		"dec_sakura", "dec_bamboo", "dec_maple", "dec_hydrangea", "env_fg_sakura", "env_fg_bamboo"
	])

	var phase_idx: int = 0
	if entities_root != null:
		for child: Node in entities_root.get_children():
			if not _matches_prefix(child.name, prefixes):
				continue
			var sprite: Sprite2D = child.get_node_or_null("Sprite") as Sprite2D
			if sprite != null:
				_attach_foliage_material(sprite, foliage_shader, phase_idx, 4.0)
				phase_idx += 1

	if foreground_layer != null:
		for child: Node in foreground_layer.get_children():
			if child is Sprite2D and _matches_prefix(child.name, prefixes):
				_attach_foliage_material(child as Sprite2D, foliage_shader, phase_idx, 5.5)
				phase_idx += 1


func _attach_foliage_material(sprite: Sprite2D, shader: Shader, idx: int, strength: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("wind_speed", 1.2 + float(idx % 4) * 0.18)
	mat.set_shader_parameter("wind_strength", strength)
	mat.set_shader_parameter("phase_offset", float(idx) * 1.13)
	mat.set_shader_parameter("intensity", effect_intensity)
	sprite.material = mat
	_foliage_materials.append(mat)


func _setup_ambient_fx_pools(registry: AssetRegistry) -> void:
	_steam_items.clear()
	_ripple_items.clear()
	_petal_items.clear()
	_firefly_items.clear()
	if registry == null:
		return

	# 1. Hot spring steam -> LocalEffectsLayer (strictly bound to hot spring source, deduplicated).
	var steam_frames: SpriteFrames = registry.build_fx_sprite_frames("fx_steam")
	var steam_entry: AssetEntry = registry.get_entry("fx_steam")
	if steam_frames != null and steam_entry != null:
		var emitters: Array = _deduplicate_entries(_config.get("steam_emitters", []), min_effect_spacing_px)
		for i: int in range(emitters.size()):
			var e: Dictionary = emitters[i] as Dictionary
			var sprite: AnimatedSprite2D = _create_fx_sprite("Steam_%d" % i, steam_frames, steam_entry, float(e.get("display_width", 120.0)))
			var base_pos := Vector2(float(e.get("x", 0.0)), float(e.get("y", -360.0)))
			sprite.position = base_pos
			_local_fx_root.add_child(sprite)
			sprite.play(&"default")
			_steam_items.append({
				"node": sprite,
				"base_pos": base_pos,
				"rise_height": float(e.get("rise_height", 44.0)),
				"speed": float(e.get("speed", 0.20)),
				"source_building_id": str(e.get("source_building_id", "hot_spring")),
				"phase": float(i) * 0.5,
				"in_view": true,
			})

	# 2. Water ripples -> WaterEffectsLayer (strictly clamped within water_regions, deduplicated).
	var ripple_frames: SpriteFrames = registry.build_fx_sprite_frames("fx_ripple")
	var ripple_entry: AssetEntry = registry.get_entry("fx_ripple")
	if ripple_frames != null and ripple_entry != null:
		var points: Array = _deduplicate_entries(_config.get("ripple_points", []), min_effect_spacing_px)
		for i: int in range(points.size()):
			var p: Dictionary = points[i] as Dictionary
			var pos := Vector2(float(p.get("x", 0.0)), float(p.get("y", 0.0)))
			var region_id: String = str(p.get("region_id", ""))
			if not _water_regions.is_empty():
				pos = _clamp_to_water_region(pos, region_id)
			var sprite: AnimatedSprite2D = _create_fx_sprite("Ripple_%d" % i, ripple_frames, ripple_entry, float(p.get("display_width", 112.0)))
			sprite.position = pos
			sprite.modulate.a = 0.75
			_water_fx_root.add_child(sprite)
			sprite.play(&"default")
			_ripple_items.append({
				"node": sprite,
				"region_id": region_id,
				"in_view": true,
			})

	# 3. Sakura petals -> EffectsLayer (serene low-density pool, strictly below UI).
	var petal_frames: SpriteFrames = registry.build_fx_sprite_frames("fx_petal")
	var petal_entry: AssetEntry = registry.get_entry("fx_petal")
	var max_petals: int = int(_get_preset_dict("high").get("max_petals", 5))
	if petal_frames != null and petal_entry != null:
		for i: int in range(max_petals):
			var sprite: AnimatedSprite2D = _create_fx_sprite("Petal_%d" % i, petal_frames, petal_entry, 30.0 + float(i % 3) * 6.0)
			var start_x: float = _petal_bounds.position.x + fmod(float(i * 317 + 120), _petal_bounds.size.x)
			var start_y: float = _petal_bounds.position.y + fmod(float(i * 421 + 90), _petal_bounds.size.y)
			sprite.position = Vector2(start_x, start_y)
			_ambient_fx_root.add_child(sprite)
			sprite.play(&"default")
			_petal_items.append({
				"node": sprite,
				"fall_speed": 24.0 + float(i % 3) * 6.0,
				"drift_speed": 12.0 + float(i % 3) * 4.0,
				"sway_amp": 16.0 + float(i % 3) * 6.0,
				"phase": float(i) * 1.25,
				"in_view": true,
			})

	# 4. Night fireflies -> EffectsLayer (small delicate glow, dusk/night only, strictly below UI).
	var firefly_frames: SpriteFrames = registry.build_fx_sprite_frames("fx_firefly")
	var firefly_entry: AssetEntry = registry.get_entry("fx_firefly")
	var max_fireflies: int = int(_get_preset_dict("high").get("max_fireflies", 4))
	if firefly_frames != null and firefly_entry != null:
		for i: int in range(max_fireflies):
			var sprite: AnimatedSprite2D = _create_fx_sprite("Firefly_%d" % i, firefly_frames, firefly_entry, 24.0 + float(i % 2) * 6.0)
			var anchor := Vector2(
				_firefly_bounds.position.x + fmod(float(i * 353 + 180), _firefly_bounds.size.x),
				_firefly_bounds.position.y + fmod(float(i * 449 + 220), _firefly_bounds.size.y)
			)
			sprite.position = anchor
			_ambient_fx_root.add_child(sprite)
			sprite.play(&"default")
			_firefly_items.append({
				"node": sprite,
				"anchor": anchor,
				"orbit_x": 34.0 + float(i % 3) * 14.0,
				"orbit_y": 22.0 + float(i % 2) * 12.0,
				"speed": 0.42 + float(i % 3) * 0.12,
				"phase": float(i) * 1.55,
				"in_view": true,
			})


func _setup_night_lights() -> void:
	_light_items.clear()
	if _lights_root == null or _radial_light_texture == null:
		return

	# Localized PointLight2D lantern sources -> WorldLightingLayer/NightLights.
	var lanterns: Array = _config.get("lantern_lights", [])
	for i: int in range(lanterns.size()):
		var l: Dictionary = lanterns[i] as Dictionary
		var pos := Vector2(float(l.get("x", 0.0)), float(l.get("y", 0.0)))
		var radius: float = clampf(float(l.get("radius", 110.0)), 40.0, 200.0)
		var color := Color(str(l.get("color", "#ffd284")))
		var energy: float = clampf(float(l.get("energy", 0.60)), 0.0, 0.85)
		_add_point_light("LanternLight_%s" % str(l.get("id", i)), pos, radius, color, energy, "", true, "lantern", i)

	# Localized PointLight2D building window & hot spring warmth sources (respects unlocked state).
	if _slot_manager != null:
		var win_cfg: Dictionary = _config.get("building_window_lights", {}) as Dictionary
		var idx: int = lanterns.size()
		for slot: BuildingSlot in _slot_manager.get_all_slots():
			var slot_id: String = slot.get_slot_id()
			if not win_cfg.has(slot_id):
				continue
			var w: Dictionary = win_cfg[slot_id] as Dictionary
			var pos: Vector2 = slot.global_position + Vector2(float(w.get("offset_x", 0.0)), float(w.get("offset_y", -75.0)))
			var radius: float = clampf(float(w.get("radius", 150.0)), 50.0, 220.0)
			var color := Color(str(w.get("color", "#ffcf7d")))
			var energy: float = clampf(float(w.get("energy", 0.54)), 0.0, 0.75)
			var light_kind: String = "hot_spring" if slot_id == "hot_spring" else "window"
			_add_point_light("BuildingLight_%s" % slot_id, pos, radius, color, energy, slot_id, slot.is_unlocked(), light_kind, idx)
			idx += 1


func _add_point_light(
	node_name: String,
	pos: Vector2,
	radius: float,
	color: Color,
	energy: float,
	building_id: String,
	unlocked: bool,
	light_kind: String,
	idx: int
) -> void:
	var light := PointLight2D.new()
	light.name = node_name
	light.texture = _radial_light_texture
	light.color = color
	light.energy = 0.0
	light.blend_mode = Light2D.BLEND_MODE_ADD
	light.position = pos
	light.texture_scale = (radius * 2.0) / float(_radial_light_texture.get_width())
	# Restrict lighting strictly to world CanvasLayer 0 and light_mask 1 (never touches UI/Modal).
	light.range_layer_min = 0
	light.range_layer_max = 0
	light.range_item_cull_mask = 1
	light.shadow_enabled = false
	light.enabled = false
	light.visible = false
	_lights_root.add_child(light)
	_light_items.append({
		"node": light,
		"color": color,
		"energy": energy,
		"radius": radius,
		"light_kind": light_kind,
		"building_id": building_id,
		"unlocked": unlocked,
		"phase": float(idx) * 1.7,
		"in_view": true,
	})


func _create_fx_sprite(node_name: String, frames: SpriteFrames, entry: AssetEntry, display_w: float) -> AnimatedSprite2D:
	var sprite := AnimatedSprite2D.new()
	sprite.name = node_name
	sprite.sprite_frames = frames
	sprite.centered = true
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var frame_w: float = float(entry.fx_frames.get("frame_size", {}).get("w", 0.0))
	if display_w > 0.0 and frame_w > 0.0:
		var s: float = display_w / frame_w
		sprite.scale = Vector2(s, s)
	else:
		sprite.scale = entry.scale
	return sprite


func _update_lighting_from_time(force_emit: bool) -> void:
	if _keyframes.size() < 2 or _canvas_modulate == null:
		return

	var prev_kf: Dictionary = _keyframes[0]
	var next_kf: Dictionary = _keyframes[_keyframes.size() - 1]
	for i: int in range(_keyframes.size() - 1):
		var a: Dictionary = _keyframes[i]
		var b: Dictionary = _keyframes[i + 1]
		if time_normalized >= float(a.get("t", 0.0)) and time_normalized <= float(b.get("t", 1.0)):
			prev_kf = a
			next_kf = b
			break

	var t_a: float = float(prev_kf.get("t", 0.0))
	var t_b: float = float(next_kf.get("t", 1.0))
	var span: float = maxf(t_b - t_a, 0.0001)
	var raw_w: float = clampf((time_normalized - t_a) / span, 0.0, 1.0)
	var smooth_w: float = raw_w * raw_w * (3.0 - 2.0 * raw_w)

	var col_a := Color(str(prev_kf.get("color", "#ffffff")))
	var col_b := Color(str(next_kf.get("color", "#ffffff")))
	_canvas_modulate.color = col_a.lerp(col_b, smooth_w)

	var nf_a: float = float(prev_kf.get("night_factor", 0.0))
	var nf_b: float = float(next_kf.get("night_factor", 0.0))
	night_factor = lerpf(nf_a, nf_b, smooth_w)

	var new_phase: TimePhase = _phase_from_name(str(prev_kf.get("phase", "day")))
	if new_phase != current_phase or force_emit:
		current_phase = new_phase
		time_phase_changed.emit(get_phase_name(current_phase))


func _update_steam(delta: float) -> void:
	var preset: Dictionary = _get_current_preset()
	var cap: int = int(preset.get("max_steam", _steam_items.size()))
	var cool_boost: float = 1.0 + night_factor * 0.22

	for i: int in range(_steam_items.size()):
		var item: Dictionary = _steam_items[i]
		var node: AnimatedSprite2D = item["node"] as AnimatedSprite2D
		var src_id: String = str(item.get("source_building_id", ""))
		var source_active: bool = src_id.is_empty() or _slot_manager == null or _slot_manager.is_slot_unlocked(src_id)
		var active: bool = i < cap and source_active and bool(item["in_view"])
		_set_fx_node_active(node, active)
		if not active:
			continue

		var p: float = fposmod(float(item["phase"]) + delta * float(item["speed"]), 1.0)
		item["phase"] = p
		var base_pos: Vector2 = item["base_pos"]
		node.position = Vector2(
			base_pos.x + sin(p * TAU) * 8.0,
			base_pos.y - p * float(item["rise_height"])
		)
		var alpha: float = sin(p * PI) * 0.46 * effect_intensity * cool_boost
		node.modulate.a = clampf(alpha, 0.0, 0.56)


func _update_petals(delta: float) -> void:
	var preset: Dictionary = _get_current_preset()
	var cap: int = int(preset.get("max_petals", 0))

	for i: int in range(_petal_items.size()):
		var item: Dictionary = _petal_items[i]
		var node: AnimatedSprite2D = item["node"] as AnimatedSprite2D
		var active: bool = i < cap and bool(item["in_view"])
		_set_fx_node_active(node, active)
		if i >= cap:
			continue

		var pos: Vector2 = node.position
		var phase: float = float(item["phase"]) + delta * 1.3
		item["phase"] = phase
		pos.x += (float(item["drift_speed"]) + sin(phase) * float(item["sway_amp"])) * delta
		pos.y += float(item["fall_speed"]) * delta

		if pos.y > _petal_bounds.end.y:
			pos.y = _petal_bounds.position.y
			pos.x = _petal_bounds.position.x + fmod(pos.x - _petal_bounds.position.x + 173.0, _petal_bounds.size.x)
		elif pos.x > _petal_bounds.end.x:
			pos.x = _petal_bounds.position.x
		elif pos.x < _petal_bounds.position.x:
			pos.x = _petal_bounds.end.x

		node.position = pos
		node.modulate.a = clampf(0.82 * effect_intensity, 0.0, 1.0)


func _update_fireflies(delta: float) -> void:
	var preset: Dictionary = _get_current_preset()
	var cap: int = int(preset.get("max_fireflies", 0))
	var night_visibility: float = smoothstep(0.25, 0.85, night_factor)

	for i: int in range(_firefly_items.size()):
		var item: Dictionary = _firefly_items[i]
		var node: AnimatedSprite2D = item["node"] as AnimatedSprite2D
		var active: bool = i < cap and night_visibility > 0.02 and bool(item["in_view"])
		_set_fx_node_active(node, active)
		if not active:
			continue

		var phase: float = float(item["phase"]) + delta * float(item["speed"])
		item["phase"] = phase
		var anchor: Vector2 = item["anchor"]
		node.position = Vector2(
			anchor.x + sin(phase * 1.3) * float(item["orbit_x"]),
			anchor.y + cos(phase * 0.95) * float(item["orbit_y"])
		)
		var pulse: float = 0.45 + 0.35 * sin(_elapsed_time * 2.4 + float(i) * 1.9)
		node.modulate = Color(1.0, 0.96, 0.78, clampf(night_visibility * pulse * effect_intensity, 0.0, 0.76))


func _update_night_lights() -> void:
	var preset: Dictionary = _get_current_preset()
	var flicker_on: bool = bool(preset.get("light_flicker", true))
	var glow_strength: float = smoothstep(0.20, 0.85, night_factor) * effect_intensity

	for item: Dictionary in _light_items:
		var light: PointLight2D = item["node"] as PointLight2D
		var unlocked: bool = bool(item["unlocked"])
		var active: bool = effects_enabled and unlocked and glow_strength > 0.01 and bool(item["in_view"])
		light.enabled = active
		light.visible = active
		if not active:
			light.energy = 0.0
			continue

		var flicker: float = 1.0
		if flicker_on and str(item.get("light_kind", "")) == "lantern":
			flicker = 0.94 + 0.06 * sin(_elapsed_time * 3.8 + float(item["phase"]))
		light.energy = clampf(float(item["energy"]) * glow_strength * flicker, 0.0, 0.85)


func _update_camera_culling() -> void:
	if _world_camera == null:
		return
	var view_rect: Rect2 = _world_camera.get_visible_world_rect().grow(cull_margin_px)

	for group: Array[Dictionary] in [_steam_items, _ripple_items, _petal_items, _firefly_items, _light_items]:
		for item: Dictionary in group:
			var node: Node2D = item["node"] as Node2D
			if is_instance_valid(node):
				item["in_view"] = view_rect.has_point(node.global_position)

	var ripple_cap: int = int(_get_current_preset().get("max_ripples", _ripple_items.size()))
	for i: int in range(_ripple_items.size()):
		var item: Dictionary = _ripple_items[i]
		var active: bool = effects_enabled and effect_intensity > 0.001 and i < ripple_cap and bool(item["in_view"])
		_set_fx_node_active(item["node"] as AnimatedSprite2D, active)


func _apply_quality_and_visibility() -> void:
	if not _is_setup:
		return
	_apply_shader_intensity()
	if _water_fx_root != null:
		_water_fx_root.visible = effects_enabled
	if _local_fx_root != null:
		_local_fx_root.visible = effects_enabled
	if _lights_root != null:
		_lights_root.visible = effects_enabled
	if _ambient_fx_root != null:
		_ambient_fx_root.visible = effects_enabled
	_update_camera_culling()
	_update_night_lights()


func _apply_shader_intensity() -> void:
	var preset: Dictionary = _get_current_preset()
	var scale: float = float(preset.get("intensity_scale", 1.0)) * effect_intensity
	var water_on: float = scale if (effects_enabled and bool(preset.get("water_shader", true))) else 0.0
	var foliage_on: float = scale if (effects_enabled and bool(preset.get("foliage_shader", true))) else 0.0

	for mat: ShaderMaterial in _water_materials:
		mat.set_shader_parameter("intensity", water_on)
	for mat: ShaderMaterial in _foliage_materials:
		mat.set_shader_parameter("intensity", foliage_on)


func _apply_performance_mode() -> void:
	match performance_mode:
		PerformanceMode.FPS_60:
			Engine.max_fps = 60
		PerformanceMode.POWER_SAVER_30:
			Engine.max_fps = 30


func _deduplicate_entries(entries: Variant, min_dist: float) -> Array:
	var accepted: Array = []
	if not (entries is Array):
		return accepted
	var min_dist_sq: float = min_dist * min_dist
	for raw: Variant in (entries as Array):
		if not (raw is Dictionary):
			continue
		var d: Dictionary = raw as Dictionary
		var pos := Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0)))
		var too_close: bool = false
		for prev: Dictionary in accepted:
			var prev_pos := Vector2(float(prev.get("x", 0.0)), float(prev.get("y", 0.0)))
			if pos.distance_squared_to(prev_pos) < min_dist_sq:
				too_close = true
				break
		if not too_close:
			accepted.append(d)
	return accepted


func _clamp_to_water_region(pos: Vector2, region_id: String) -> Vector2:
	if not region_id.is_empty() and _water_regions.has(region_id):
		var r: Rect2 = _water_regions[region_id] as Rect2
		return Vector2(clampf(pos.x, r.position.x, r.end.x), clampf(pos.y, r.position.y, r.end.y))
	return pos


func _get_current_preset() -> Dictionary:
	match graphics_quality:
		GraphicsQuality.LOW:
			return _get_preset_dict("low")
		GraphicsQuality.MEDIUM:
			return _get_preset_dict("medium")
		_:
			return _get_preset_dict("high")


func _get_preset_dict(key: String) -> Dictionary:
	var presets: Dictionary = _config.get("quality_presets", {}) as Dictionary
	return presets.get(key, {}) as Dictionary


func _set_fx_node_active(node: AnimatedSprite2D, active: bool) -> void:
	if node == null:
		return
	node.visible = active
	if active:
		if not node.is_playing():
			node.play(&"default")
	else:
		if node.is_playing():
			node.pause()


func _clear_existing_children(parent_node: Node) -> void:
	for child: Node in parent_node.get_children():
		child.queue_free()


func _count_visible(items: Array[Dictionary]) -> int:
	var total: int = 0
	for item: Dictionary in items:
		var node: Node2D = item["node"] as Node2D
		if is_instance_valid(node) and node.visible:
			total += 1
	return total


func _matches_prefix(node_name: String, prefixes: Array) -> bool:
	for p: Variant in prefixes:
		if node_name.begins_with(str(p)):
			return true
	return false


func _phase_from_name(phase_name: String) -> TimePhase:
	match phase_name.to_lower():
		"morning":
			return TimePhase.MORNING
		"dusk":
			return TimePhase.DUSK
		"night":
			return TimePhase.NIGHT
		_:
			return TimePhase.DAY


func _parse_rect(dict: Variant, fallback: Rect2) -> Rect2:
	if not (dict is Dictionary) or (dict as Dictionary).is_empty():
		return fallback
	var d: Dictionary = dict as Dictionary
	return Rect2(
		float(d.get("x", fallback.position.x)),
		float(d.get("y", fallback.position.y)),
		maxf(1.0, float(d.get("width", fallback.size.x))),
		maxf(1.0, float(d.get("height", fallback.size.y)))
	)
