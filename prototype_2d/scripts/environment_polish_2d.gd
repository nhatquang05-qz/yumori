extends RefCounted

const IsoProjection2D := preload("res://prototype_2d/scripts/iso_projection_2d.gd")
const Bridge2D := preload("res://prototype_2d/scripts/bridge_2d.gd")

## D5.7.7 — 2D Environment & Visual Polish Builder + Living Simulation.
## Restores:
##  - RiverShorelineRocks, pebbles, moss, wildflowers, ferns & water ripples
##  - Bridge water shadows, daytime-visible PaperLantern posts & night warm glow
##  - ValleyRim framing trees (edge_sakura/maple/cedars/pine/gold/azalea/bamboo)
##  - Soft tree/building contact shadows & sparse camera-culled sakura petals
##  - Natural swimming koi inside koi_pond polygon + underwater shadows + bath ripples

const BANK_ASSETS: Array[Dictionary] = [
	{"path": "res://assets/concept_a/a22/bank_pebbles.png",   "w": 1.35, "wind": false, "ripple": true},
	{"path": "res://assets/concept_a/a22/bank_moss_pair.png", "w": 1.45, "wind": false, "ripple": true},
	{"path": "res://assets/concept_a/a22/bank_root_rock.png", "w": 1.55, "wind": false, "ripple": true},
	{"path": "res://assets/concept_a/a22/bank_slate.png",     "w": 1.30, "wind": false, "ripple": true},
	{"path": "res://assets/concept_a/a22/bank_buttercup.png", "w": 1.15, "wind": true,  "ripple": false},
	{"path": "res://assets/concept_a/a22/bank_iris.png",      "w": 1.20, "wind": true,  "ripple": false},
	{"path": "res://assets/concept_a/a22/bank_driftwood.png", "w": 1.40, "wind": false, "ripple": true},
	{"path": "res://assets/concept_a/water/bank_fern.png",    "w": 1.15, "wind": true,  "ripple": false},
	{"path": "res://assets/concept_a/nature/grass_tuft_01.png", "w": 0.95, "wind": true, "ripple": false},
	{"path": "res://assets/concept_a/nature/grass_tuft_02.png", "w": 0.95, "wind": true, "ripple": false},
]

const RIM_ASSETS: Array[String] = [
	"res://assets/concept_a/a22/edge_sakura.png",
	"res://assets/concept_a/a22/edge_maple.png",
	"res://assets/concept_a/a22/edge_cedars.png",
	"res://assets/concept_a/a22/edge_pine.png",
	"res://assets/concept_a/a22/edge_gold.png",
	"res://assets/concept_a/a22/edge_azalea.png",
]

## Exact 10-vertex interior turquoise water polygon from ConceptASlice (local XZ around koi_pond)
const KOI_WATER_POLY: PackedVector2Array = [
	Vector2(-0.22, 0.16), Vector2( 0.42, 0.18), Vector2( 0.62, 0.42),
	Vector2( 0.68, 0.74), Vector2( 0.56, 1.06), Vector2( 0.24, 1.26),
	Vector2(-0.18, 1.24), Vector2(-0.66, 1.06), Vector2(-1.02, 0.74),
	Vector2(-0.82, 0.36),
]

var _world: Node = null
var _proj: IsoProjection2D = null
var _mat_canopy: ShaderMaterial = null
var _mat_grass: ShaderMaterial = null
var _mat_lantern: ShaderMaterial = null
var _mat_add: CanvasItemMaterial = null

var koi_entries: Array[Dictionary] = []
var koi_pond_world_pos: Vector3 = Vector3(36.7696, 0.0, 14.1421)
var koi_pond_2d: Vector2 = Vector2.ZERO

var ripples: Array[Dictionary] = [] # [{sprite, phase, period, base_scale, world_2d}]
var petals: Array[Dictionary] = []  # [{sprite, pos, vel, phase, rot_speed, alpha_max}]
var _petal_rng: RandomNumberGenerator = RandomNumberGenerator.new()

var stats_bank_props: int = 0
var stats_rim_props: int = 0
var stats_lanterns: int = 0
var stats_koi: int = 0
var stats_petals: int = 0
var modal_open := false
var stats_ripples: int = 0
var stats_shadows: int = 0


func build_all(
	world: Node,
	proj: IsoProjection2D,
	manifest: Dictionary,
	bridges: Array[Bridge2D],
	facilities: Dictionary,
	mat_canopy: ShaderMaterial,
	mat_grass: ShaderMaterial,
	mat_lantern: ShaderMaterial,
	shadow_layer: Node2D,
	water_fx_layer: Node2D,
	ysort_layer: Node2D,
	effects_layer: Node2D,
	night_glows: Array[Sprite2D]
) -> void:
	_world = world
	_proj = proj
	_mat_canopy = mat_canopy
	_mat_grass = mat_grass
	_mat_lantern = mat_lantern
	_mat_add = CanvasItemMaterial.new()
	_mat_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_petal_rng.seed = 57709

	var landmarks: Dictionary = manifest.get("landmarks", {})
	if landmarks.has("koi_pond"):
		koi_pond_world_pos = IsoProjection2D._to_v3(landmarks["koi_pond"])
	koi_pond_2d = _proj.world_to_2d(koi_pond_world_pos)

	_build_bridge_polish(bridges, manifest, water_fx_layer, ysort_layer, effects_layer, night_glows)
	_build_riverbank_details(manifest, bridges, facilities, water_fx_layer, ysort_layer)
	_build_valley_rim_and_shadows(manifest, facilities, shadow_layer, ysort_layer)
	_build_koi_pond(water_fx_layer)
	_build_onsen_bath_ripples(facilities, water_fx_layer)
	_build_sakura_petals(effects_layer)


func _build_bridge_polish(
	bridges: Array[Bridge2D],
	manifest: Dictionary,
	water_fx_layer: Node2D,
	ysort_layer: Node2D,
	effects_layer: Node2D,
	night_glows: Array[Sprite2D]
) -> void:
	var shadow_tex: Texture2D = _get_shadow_tex()
	var post_lantern_tex: Texture2D = _tex("res://assets/concept_a/building/lantern_hanging.png")
	var hang_lantern_tex: Texture2D = _tex("res://assets/concept_a/building/lantern_hanging.png")
	var ripple_tex: Texture2D = _tex("res://assets/concept_a/water/ripple.png")

	for b: Bridge2D in bridges:
		# 1. Soft bridge shadow cast onto the water surface right beneath the arch
		var sh := Sprite2D.new()
		sh.name = "BridgeWaterShadow_" + b.id
		sh.texture = shadow_tex
		sh.modulate = Color(0.08, 0.16, 0.22, 0.30)
		sh.position = _proj.world_to_2d(b.center_pos) + Vector2(10.0, 22.0)
		var span_px: float = b.span_length * _proj.ppu
		var deck_px: float = b.deck_width * _proj.ppu * 0.72
		sh.scale = Vector2(span_px / 48.0, deck_px / 48.0)
		var p_a: Vector2 = _proj.world_to_2d(b.entry_pos)
		var p_b: Vector2 = _proj.world_to_2d(b.exit_pos)
		sh.rotation = (p_b - p_a).angle()
		water_fx_layer.add_child(sh)
		stats_shadows += 1

		# 2. Gentle water ripples at both bridge piers/abutments
		if ripple_tex != null:
			for pier_sign: float in [-1.0, 1.0]:
				var pier_pos: Vector3 = b.center_pos + b.basis_x * (pier_sign * 0.48)
				_add_water_ripple(water_fx_layer, ripple_tex, _proj.world_to_2d(pier_pos), 0.34, 2.8, pier_sign * 1.1)

		# 3. Restore two daytime-visible bridge post lanterns + warm night glow!
		if post_lantern_tex != null:
			var post_offsets := [
				{"lx": -b.span_length * 0.5, "lz": -b.deck_width * 0.5, "bias": -10.0},
				{"lx":  b.span_length * 0.5, "lz":  b.deck_width * 0.5, "bias":  16.0},
			]
			for idx: int in range(post_offsets.size()):
				var po: Dictionary = post_offsets[idx]
				var wp: Vector3 = b.center_pos + b.basis_x * float(po["lx"]) + b.basis_z * float(po["lz"])
				var anchor := Node2D.new()
				anchor.name = "BridgeLantern_%s_%d" % [b.id, idx]
				var bias: float = float(po["bias"])
				anchor.position = _proj.world_ground_to_2d(wp.x, wp.z) + Vector2(0.0, bias)

				var sp := Sprite2D.new()
				sp.texture = post_lantern_tex
				sp.centered = true
				var tex_sz: Vector2 = post_lantern_tex.get_size()
				var target_w_px: float = 0.48 * _proj.ppu
				var sc: float = target_w_px / maxf(tex_sz.x, 1.0)
				sp.scale = Vector2(sc, sc)
				# Perched neatly atop the wooden bridge post (~1.35m height)
				sp.position = Vector2(0.0, _proj.height_offset_y(1.38) - bias)
				anchor.add_child(sp)
				ysort_layer.add_child(anchor)
				stats_lanterns += 1

				# Warm night halo on the lantern
				var glow := Sprite2D.new()
				glow.name = "BridgeLanternGlow_%s_%d" % [b.id, idx]
				glow.texture = shadow_tex
				glow.modulate = Color(1.0, 0.78, 0.34, 0.0)
				glow.scale = Vector2(2.6, 2.6)
				glow.position = _proj.world_to_2d(wp + Vector3(0.0, 1.42, 0.0))
				glow.material = _mat_add
				effects_layer.add_child(glow)
				night_glows.append(glow)

	# 4. Restore daytime-visible hanging PaperLanterns on Entrance Gate & facilities (shared wind material!)
	if hang_lantern_tex != null:
		for md: Dictionary in manifest.get("meshes", []):
			if not bool(md.get("visible", false)):
				continue
			if str(md.get("name", "")) != "PaperLantern":
				continue
			var wp := IsoProjection2D._to_v3(md.get("pos", [0, 0, 0]))
			var anchor := Node2D.new()
			anchor.name = "HangLantern_" + str(md.get("id", ""))
			anchor.position = _proj.world_ground_to_2d(wp.x, wp.z) + Vector2(0.0, 6.0)

			var sp := Sprite2D.new()
			sp.texture = hang_lantern_tex
			sp.centered = true
			var tex_sz: Vector2 = hang_lantern_tex.get_size()
			var sc: float = (0.76 * _proj.ppu) / maxf(tex_sz.x, 1.0)
			sp.scale = Vector2(sc, sc)
			sp.position = Vector2(0.0, _proj.height_offset_y(wp.y) - 6.0)
			if _mat_lantern != null:
				sp.material = _mat_lantern
			anchor.add_child(sp)
			ysort_layer.add_child(anchor)
			stats_lanterns += 1


func _build_riverbank_details(
	manifest: Dictionary,
	bridges: Array[Bridge2D],
	facilities: Dictionary,
	water_fx_layer: Node2D,
	ysort_layer: Node2D
) -> void:
	var samples: Array = manifest.get("river", {}).get("samples", [])
	if samples.size() < 10:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 57701
	var ripple_tex: Texture2D = _tex("res://assets/concept_a/water/ripple.png")

	# Organic clustering along both riverbanks using deterministic seed
	var i: int = 8
	while i < samples.size() - 8:
		var s: Dictionary = samples[i]
		var wp := IsoProjection2D._to_v3(s["pos"])
		var r_vec := IsoProjection2D._to_v3(s["right"]).normalized()
		var half_w: float = float(s.get("width", 2.65)) * 0.5

		# Keep clear of bridges & facilities so props never overlap planks or paths
		var blocked := false
		for b: Bridge2D in bridges:
			if Vector2(wp.x - b.center_pos.x, wp.z - b.center_pos.z).length() < 3.85:
				blocked = true
				break
		if not blocked:
			for f: Dictionary in facilities.values():
				var fp := IsoProjection2D._to_v3(f.get("pos", [0, 0, 0]))
				if Vector2(wp.x - fp.x, wp.z - fp.z).length() < 3.4:
					blocked = true
					break

		if not blocked:
			# Place 1-2 clustered bank props on left or right bank (organic, non-uniform!)
			var side_choices: Array = [-1.0, 1.0]
			if rng.randf() < 0.45:
				side_choices = [-1.0] if rng.randf() < 0.5 else [1.0]

			for side: float in side_choices:
				var spec: Dictionary = BANK_ASSETS[rng.randi_range(0, BANK_ASSETS.size() - 1)]
				var tex: Texture2D = _tex(str(spec["path"]))
				if tex == null:
					continue
				var offset_out: float = half_w + rng.randf_range(0.08, 0.72)
				var pos3: Vector3 = wp + r_vec * (side * offset_out)
				var scale_var: float = rng.randf_range(0.82, 1.24)
				var world_w: float = float(spec["w"]) * scale_var

				var anchor := Node2D.new()
				anchor.name = "BankProp_%d_%d" % [i, int(side > 0.0)]
				anchor.position = _proj.world_ground_to_2d(pos3.x, pos3.z)

				var sp := Sprite2D.new()
				sp.texture = tex
				sp.centered = true
				sp.flip_h = rng.randf() < 0.5
				var tex_sz: Vector2 = tex.get_size()
				var sc: float = (world_w * _proj.ppu) / maxf(tex_sz.x, 1.0)
				sp.scale = Vector2(sc, sc)
				sp.offset = Vector2(0.0, -tex_sz.y * 0.28)
				sp.position = Vector2(0.0, _proj.height_offset_y(pos3.y))

				if bool(spec["wind"]) and _mat_grass != null:
					sp.material = _mat_grass

				anchor.add_child(sp)
				ysort_layer.add_child(anchor)
				stats_bank_props += 1

				# Subtle water ripple next to wet shoreline rocks
				if bool(spec["ripple"]) and ripple_tex != null and offset_out < half_w + 0.35 and rng.randf() < 0.45:
					var wet_pos: Vector3 = wp + r_vec * (side * (half_w - 0.12))
					_add_water_ripple(water_fx_layer, ripple_tex, _proj.world_to_2d(wet_pos), 0.24, rng.randf_range(2.6, 3.8), rng.randf_range(0.0, TAU))

		# Irregular stride (5..11 samples) prevents artificial repeating patterns
		i += rng.randi_range(5, 11)


func _build_valley_rim_and_shadows(
	manifest: Dictionary,
	facilities: Dictionary,
	shadow_layer: Node2D,
	ysort_layer: Node2D
) -> void:
	var shadow_tex: Texture2D = _get_shadow_tex()

	# 1. Soft contact shadows under unlocked facilities
	for bid: String in facilities.keys():
		var f: Dictionary = facilities[bid]
		if not bool(f.get("built_visible", true)):
			continue
		var fp := IsoProjection2D._to_v3(f.get("pos", [0, 0, 0]))
		var sh := Sprite2D.new()
		sh.name = "FacShadow_" + bid
		sh.texture = shadow_tex
		sh.modulate = Color(0.14, 0.12, 0.08, 0.22)
		sh.position = _proj.world_to_2d(fp) + Vector2(6.0, 12.0)
		var rad: float = float(f.get("tap_radius", 2.8))
		sh.scale = Vector2((rad * 1.9 * _proj.ppu) / 48.0, (rad * 1.05 * _proj.ppu) / 48.0)
		shadow_layer.add_child(sh)
		stats_shadows += 1

	# 2. Restore southern foreground ValleyRim framing trees (outside interactive reception/gate area!)
	var rng := RandomNumberGenerator.new()
	rng.seed = 57703
	var rim_anchors: Array[Dictionary] = [
		# Southern foreground framing (visible at bottom of default view, keeping Entrance Gate 100% clear)
		{"pos": Vector3(26.5, 0.0, 34.2), "tex": "res://assets/concept_a/a22/edge_cedars.png", "w": 5.8},
		{"pos": Vector3(31.2, 0.0, 31.6), "tex": "res://assets/concept_a/a22/edge_maple.png",  "w": 5.2},
		{"pos": Vector3(34.2, 0.0, 28.6), "tex": "res://assets/concept_a/a22/edge_gold.png",   "w": 5.0},
		{"pos": Vector3(22.5, 0.0, 36.8), "tex": "res://assets/concept_a/a22/edge_pine.png",   "w": 5.6},
		{"pos": Vector3(18.5, 0.0, 38.0), "tex": "res://assets/concept_a/a22/edge_sakura.png", "w": 5.4},
		{"pos": Vector3(29.2, 0.0, 33.2), "tex": "res://assets/concept_a/a22/edge_azalea.png", "w": 3.4},
		# Outer perimeter accents (west & east rim)
		{"pos": Vector3(11.0, 0.0, 33.5), "tex": "res://assets/concept_a/a22/edge_cedars.png", "w": 5.5},
		{"pos": Vector3(34.5, 0.0, 22.5), "tex": "res://assets/concept_a/a22/edge_bamboo.png", "w": 4.8},
		{"pos": Vector3(-16.0, 0.0, 26.0), "tex": "res://assets/concept_a/a22/edge_maple.png", "w": 5.6},
		{"pos": Vector3(-24.0, 0.0, 14.0), "tex": "res://assets/concept_a/a22/edge_sakura.png","w": 5.8},
		{"pos": Vector3(28.0, 0.0, -16.0), "tex": "res://assets/concept_a/a22/edge_cedars.png","w": 6.0},
		{"pos": Vector3(14.0, 0.0, -28.0), "tex": "res://assets/concept_a/a22/edge_pine.png",  "w": 5.8},
	]
	for idx: int in range(rim_anchors.size()):
		var ra: Dictionary = rim_anchors[idx]
		var tex: Texture2D = _tex(str(ra["tex"]))
		if tex == null:
			continue
		var wp: Vector3 = ra["pos"] as Vector3
		var world_w: float = float(ra["w"])

		# Soft tree shadow
		var sh := Sprite2D.new()
		sh.name = "RimShadow_%d" % idx
		sh.texture = shadow_tex
		sh.modulate = Color(0.12, 0.14, 0.10, 0.24)
		sh.position = _proj.world_to_2d(wp) + Vector2(8.0, 10.0)
		sh.scale = Vector2((world_w * 0.85 * _proj.ppu) / 48.0, (world_w * 0.45 * _proj.ppu) / 48.0)
		shadow_layer.add_child(sh)
		stats_shadows += 1

		var anchor := Node2D.new()
		anchor.name = "ValleyRim2D_%d" % idx
		anchor.position = _proj.world_ground_to_2d(wp.x, wp.z)

		var sp := Sprite2D.new()
		sp.texture = tex
		sp.centered = true
		var tex_sz: Vector2 = tex.get_size()
		var sc: float = (world_w * _proj.ppu) / maxf(tex_sz.x, 1.0)
		sp.scale = Vector2(sc, sc)
		sp.offset = Vector2(0.0, -tex_sz.y * 0.42)
		if _mat_canopy != null:
			sp.material = _mat_canopy
		anchor.add_child(sp)
		ysort_layer.add_child(anchor)
		stats_rim_props += 1


func _build_koi_pond(water_fx_layer: Node2D) -> void:
	var tex_l: Texture2D = _tex("res://assets/life/koi_left.png")
	var tex_r: Texture2D = _tex("res://assets/life/koi_right.png")
	if tex_l == null and tex_r == null:
		return
	var shadow_tex: Texture2D = _get_shadow_tex()
	var rng := RandomNumberGenerator.new()
	rng.seed = 57705

	var colors := [
		Color(1.0, 0.96, 0.90),
		Color(1.0, 0.82, 0.72),
		Color(0.98, 0.92, 0.78),
		Color(1.0, 0.88, 0.82),
		Color(0.96, 0.96, 0.94),
	]

	var spawn_pts := [
		Vector2(-0.55, 0.52),
		Vector2( 0.25, 0.42),
		Vector2( 0.42, 0.85),
		Vector2(-0.18, 1.02),
		Vector2(-0.68, 0.82),
	]
	for i: int in range(5):
		var start_local: Vector2 = Vector2(spawn_pts[i]).lerp(Vector2(0, 0.68), 0.48)
		var target_local := _pick_koi_point(rng)
		var init_vel := (target_local - start_local).normalized() * 0.28
		var init_wp := koi_pond_world_pos + Vector3(start_local.x, 0.03, start_local.y)
		var init_2d: Vector2 = _proj.world_to_2d(init_wp)
		var init_screen_dir: Vector2 = _proj.vec_to_2d(Vector3(init_vel.x, 0.0, init_vel.y))
		var has_pond: bool = koi_pond_world_pos.length_squared() > 0.01

		var sh := Sprite2D.new()
		sh.name = "KoiShadow_%d" % i
		sh.texture = shadow_tex
		sh.modulate = Color(0.06, 0.16, 0.20, 0.26)
		sh.scale = Vector2(0.24, 0.14)
		sh.position = init_2d + Vector2(3.0, 6.0)
		sh.visible = has_pond
		water_fx_layer.add_child(sh)

		var sp := Sprite2D.new()
		sp.name = "Koi_%d" % i
		sp.texture = (tex_l if init_screen_dir.x < 0.0 and tex_l != null else (tex_r if tex_r != null else tex_l)) as Texture2D
		sp.modulate = colors[i % colors.size()]
		var sc: float = (0.28 * _proj.ppu) / maxf(sp.texture.get_size().x, 1.0)
		sp.scale = Vector2(sc, sc)
		sp.position = init_2d
		sp.visible = has_pond
		water_fx_layer.add_child(sp)

		koi_entries.append({
			"sprite": sp,
			"shadow": sh,
			"tex_l": tex_l if tex_l != null else tex_r,
			"tex_r": tex_r if tex_r != null else tex_l,
			"pos": start_local,
			"target": target_local,
			"vel": init_vel,
			"speed": rng.randf_range(0.22, 0.36),
			"phase": rng.randf_range(0.0, TAU),
			"rng": rng,
		})
		stats_koi += 1


func _build_onsen_bath_ripples(facilities: Dictionary, water_fx_layer: Node2D) -> void:
	var ripple_tex: Texture2D = _tex("res://assets/concept_a/water/ripple.png")
	if ripple_tex == null:
		return
	for bid: String in ["main_onsen", "private_bath"]:
		if not facilities.has(bid):
			continue
		var soak_pos := IsoProjection2D._to_v3(facilities[bid].get("soak_pos", facilities[bid].get("pos", [0, 0, 0])))
		var offsets := [Vector2(-24.0, -6.0), Vector2(18.0, 8.0)] if bid == "main_onsen" else [Vector2(0.0, 2.0)]
		for k: int in range(offsets.size()):
			var p2d: Vector2 = _proj.world_to_2d(soak_pos) + (offsets[k] as Vector2)
			_add_water_ripple(water_fx_layer, ripple_tex, p2d, 0.36 if bid == "main_onsen" else 0.22, 3.1 + float(k) * 0.6, float(k) * 1.7)


func _build_sakura_petals(effects_layer: Node2D) -> void:
	var petal_tex: Texture2D = _tex("res://assets/life/petal.png")
	if petal_tex == null:
		return
	var tex_sz: Vector2 = petal_tex.get_size()
	var base_sc: float = 13.0 / maxf(tex_sz.x, 1.0)
	for i: int in range(14):
		var sp := Sprite2D.new()
		sp.name = "SakuraPetal_%d" % i
		sp.texture = petal_tex
		var sc := base_sc * _petal_rng.randf_range(0.75, 1.25)
		sp.scale = Vector2(sc, sc)
		sp.modulate = Color(1.0, 0.92, 0.95, 0.72)
		effects_layer.add_child(sp)
		petals.append({
			"sprite": sp,
			"pos": Vector2(_petal_rng.randf_range(-900.0, 900.0), _petal_rng.randf_range(-900.0, 900.0)),
			"vel": Vector2(_petal_rng.randf_range(18.0, 36.0), _petal_rng.randf_range(20.0, 38.0)),
			"phase": _petal_rng.randf_range(0.0, TAU),
			"rot_speed": _petal_rng.randf_range(-2.2, 2.2),
			"alpha_max": _petal_rng.randf_range(0.55, 0.80),
		})
		stats_petals += 1


func tick(delta: float, sim_time: float, cam_rect_2d: Rect2, night_factor: float) -> void:
	# 1. Camera-culled koi pond simulation
	if not koi_entries.is_empty() and cam_rect_2d.grow(320.0).has_point(koi_pond_2d):
		for k: Dictionary in koi_entries:
			var pos: Vector2 = k["pos"]
			var target: Vector2 = k["target"]
			var vel: Vector2 = k["vel"]
			var spd: float = float(k["speed"])
			var to_t: Vector2 = target - pos
			if to_t.length() < 0.14:
				k["target"] = _pick_koi_point(k["rng"] as RandomNumberGenerator)
				to_t = (k["target"] as Vector2) - pos
			var desired: Vector2 = to_t.normalized() * spd
			vel = vel.lerp(desired, clampf(delta * 2.2, 0.0, 1.0))
			var next_pos: Vector2 = pos + vel * delta
			if not _koi_fits(next_pos):
				k["target"] = Vector2(0.0, 0.68)
				next_pos = pos.lerp(Vector2(0.0, 0.68), delta * 1.5)
			k["pos"] = next_pos
			k["vel"] = vel

			var wp := koi_pond_world_pos + Vector3(next_pos.x, 0.03, next_pos.y)
			var p2d: Vector2 = _proj.world_to_2d(wp)
			var sp: Sprite2D = k["sprite"]
			var sh: Sprite2D = k["shadow"]
			var screen_dir: Vector2 = _proj.vec_to_2d(Vector3(vel.x, 0.0, vel.y))
			sp.texture = (k["tex_l"] if screen_dir.x < 0.0 else k["tex_r"]) as Texture2D
			var swim_wobble: float = sin(sim_time * 5.2 + float(k["phase"])) * 0.08
			sp.position = p2d
			sp.rotation = swim_wobble
			sh.position = p2d + Vector2(3.0, 7.0)
			sh.rotation = swim_wobble

	# 2. Camera-culled expanding water ripples
	var cull_rect := cam_rect_2d.grow(180.0)
	for r: Dictionary in ripples:
		var sp: Sprite2D = r["sprite"]
		var p2d: Vector2 = r["world_2d"]
		if modal_open or not cull_rect.has_point(p2d):
			sp.visible = false
			continue
		sp.visible = true
		var period: float = float(r["period"])
		var frac: float = fposmod((sim_time + float(r["phase"])) / period, 1.0)
		var base_sc: float = float(r["base_scale"])
		var sc: float = base_sc * (0.45 + frac * 0.85)
		sp.scale = Vector2(sc, sc * 0.56)
		var fade: float = sin(frac * PI)
		sp.modulate.a = fade * 0.36 * (1.0 - night_factor * 0.45)

	# 3. Sparse sakura petals drifting strictly inside visible camera rect
	if not petals.is_empty() and cam_rect_2d.has_area():
		var pad := cam_rect_2d.grow(90.0)
		for p: Dictionary in petals:
			var sp: Sprite2D = p["sprite"]
			sp.visible = not modal_open
			if modal_open:
				continue
			var pos: Vector2 = p["pos"]
			var vel: Vector2 = p["vel"]
			var ph: float = float(p["phase"])
			pos.x += (vel.x + sin(sim_time * 1.4 + ph) * 14.0) * delta
			pos.y += (vel.y + cos(sim_time * 1.1 + ph) * 8.0) * delta
			if not pad.has_point(pos):
				pos = Vector2(
					_petal_rng.randf_range(pad.position.x, pad.end.x),
					pad.position.y + _petal_rng.randf_range(0.0, pad.size.y * 0.25)
				)
			p["pos"] = pos
			sp.position = pos
			sp.rotation += float(p["rot_speed"]) * delta
			sp.modulate.a = float(p["alpha_max"]) * (1.0 - night_factor * 0.55)


func _add_water_ripple(parent: Node2D, tex: Texture2D, pos_2d: Vector2, base_scale: float, period: float, phase: float) -> void:
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.position = pos_2d
	sp.modulate = Color(0.95, 0.99, 1.0, 0.0)
	parent.add_child(sp)
	ripples.append({
		"sprite": sp,
		"world_2d": pos_2d,
		"base_scale": base_scale,
		"period": period,
		"phase": phase,
	})
	stats_ripples += 1


func _koi_fits(pt: Vector2) -> bool:
	if not Geometry2D.is_point_in_polygon(pt, KOI_WATER_POLY):
		return false
	for i in range(KOI_WATER_POLY.size()):
		var edge := Geometry2D.get_closest_point_to_segment(pt, KOI_WATER_POLY[i - 1], KOI_WATER_POLY[i])
		if pt.distance_squared_to(edge) < 0.24 * 0.24:
			return false
	return true


func _pick_koi_point(rng: RandomNumberGenerator) -> Vector2:
	for _try in range(12):
		var pt := Vector2(rng.randf_range(-0.85, 0.58), rng.randf_range(0.22, 1.18))
		if _koi_fits(pt):
			return pt
	return Vector2(0.0, 0.68)


func _tex(path: String) -> Texture2D:
	if _world != null and _world.has_method("_get_tex"):
		return _world.call("_get_tex", path) as Texture2D
	return load(path) as Texture2D


func _get_shadow_tex() -> Texture2D:
	const GuestActor2D := preload("res://prototype_2d/scripts/guest_actor_2d.gd")
	return GuestActor2D._get_shadow_texture()
