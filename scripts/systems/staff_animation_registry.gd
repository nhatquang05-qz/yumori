class_name StaffAnimationRegistry
extends RefCounted

## Dedicated Concept A2 Staff Animation Registry & Shared SpriteFrames Cache (Phases B2-B6).
## Strictly separated from GuestAnimationManifest (never mutates the 200 guest sheets or A7 cache).
## Manages all 8 B2-B6 staff roles: 34 new staff sheets (136 frames) + 6 reused animal strips (24 frames).

const BASE_PIXEL_SIZE: float = 0.0063
const FRAME_WIDTH: int = 256
const FRAME_HEIGHT: int = 256
const FRAME_COUNT: int = 4
const FOOT_MARGIN_PX: int = 15 # pivot_v = 0.94140625 -> 256 - 241 = 15px from bottom

const ROLE_ORDER: Array[String] = [
	"cat_ramen",
	"bear_tea",
	"rabbit_spa",
	"bear_spa",
	"rabbit_inn",
	"tanuki_shop",
	"otter_shrine",
	"otter_mill",
]

## Canonical role -> scale & action definitions (matches Yumori-B2-B6 manifest.csv + REUSE.csv).
const ROLE_SPECS: Dictionary = {
	"cat_ramen": {
		"phase": "B2",
		"label": "Mèo · Quán mì",
		"species_id": "cat",
		"render_scale": 0.94,
		"actions": {
			"idle":  {"path": "res://assets/concept_a/staff/chr_staff_cat_ramen_idle.png",  "fps": 5.0, "playback": "blink_once",   "reuse": false},
			"walk":  {"path": "res://assets/concept_a/animals/chr_cat_walk.png",            "fps": 6.5, "playback": "while_active", "reuse": true},
			"prep":  {"path": "res://assets/concept_a/animals/chr_cat_prep.png",            "fps": 6.0, "playback": "while_active", "reuse": true},
			"work":  {"path": "res://assets/concept_a/animals/chr_cat_work.png",            "fps": 6.0, "playback": "while_active", "reuse": true},
			"serve": {"path": "res://assets/concept_a/animals/chr_cat_serve.png",           "fps": 6.0, "playback": "while_active", "reuse": true},
			"pass":  {"path": "res://assets/concept_a/staff/chr_staff_cat_ramen_pass.png",  "fps": 6.0, "playback": "once",         "reuse": false},
			"clear": {"path": "res://assets/concept_a/staff/chr_staff_cat_ramen_clear.png", "fps": 6.0, "playback": "once",         "reuse": false},
			"wipe":  {"path": "res://assets/concept_a/staff/chr_staff_cat_ramen_wipe.png",  "fps": 6.0, "playback": "while_active", "reuse": false},
		},
	},
	"bear_tea": {
		"phase": "B3",
		"label": "Gấu · Trà",
		"species_id": "bear",
		"render_scale": 1.12,
		"actions": {
			"idle":  {"path": "res://assets/concept_a/staff/chr_staff_bear_tea_idle.png",  "fps": 5.0, "playback": "blink_once",    "reuse": false, "visual_scale": 1.185},
			"walk":  {"path": "res://assets/concept_a/animals/chr_bear_walk.png",          "fps": 6.5, "playback": "while_active",  "reuse": true},
			"serve": {"path": "res://assets/concept_a/animals/chr_bear_serve.png",         "fps": 6.0, "playback": "while_active",  "reuse": true},
			"brew":  {"path": "res://assets/concept_a/staff/chr_staff_bear_tea_brew.png",  "fps": 6.0, "playback": "while_active",  "reuse": false},
			"pour":  {"path": "res://assets/concept_a/staff/chr_staff_bear_tea_pour.png",  "fps": 6.0, "playback": "once",          "reuse": false},
			"give":  {"path": "res://assets/concept_a/staff/chr_staff_bear_tea_give.png",  "fps": 6.0, "playback": "once",          "reuse": false},
			"bow":   {"path": "res://assets/concept_a/staff/chr_staff_bear_tea_bow.png",   "fps": 6.0, "playback": "pingpong_once", "reuse": false},
			"clear": {"path": "res://assets/concept_a/staff/chr_staff_bear_tea_clear.png", "fps": 6.0, "playback": "once",          "reuse": false},
		},
	},
	"rabbit_spa": {
		"phase": "B4",
		"label": "Thỏ · Xoa bóp",
		"species_id": "rabbit",
		"render_scale": 0.96,
		"actions": {
			"idle":    {"path": "res://assets/concept_a/staff/chr_staff_rabbit_spa_idle.png",    "fps": 5.0, "playback": "blink_once",   "reuse": false},
			"walk":    {"path": "res://assets/concept_a/staff/chr_staff_rabbit_spa_walk.png",    "fps": 5.0, "playback": "while_active", "reuse": false},
			"towel":   {"path": "res://assets/concept_a/staff/chr_staff_rabbit_spa_towel.png",   "fps": 6.0, "playback": "once",         "reuse": false},
			"massage": {"path": "res://assets/concept_a/staff/chr_staff_rabbit_spa_massage.png", "fps": 6.0, "playback": "while_active", "reuse": false},
			"clean":   {"path": "res://assets/concept_a/staff/chr_staff_rabbit_spa_clean.png",   "fps": 6.0, "playback": "while_active", "reuse": false},
		},
	},
	"bear_spa": {
		"phase": "B4",
		"label": "Gấu · Xoa bóp",
		"species_id": "bear",
		"render_scale": 1.10,
		"actions": {
			"idle":    {"path": "res://assets/concept_a/staff/chr_staff_bear_spa_idle.png",    "fps": 5.0, "playback": "blink_once",   "reuse": false},
			"walk":    {"path": "res://assets/concept_a/staff/chr_staff_bear_spa_walk.png",    "fps": 5.0, "playback": "while_active", "reuse": false},
			"towel":   {"path": "res://assets/concept_a/staff/chr_staff_bear_spa_towel.png",   "fps": 6.0, "playback": "once",         "reuse": false},
			"massage": {"path": "res://assets/concept_a/staff/chr_staff_bear_spa_massage.png", "fps": 6.0, "playback": "while_active", "reuse": false},
			"clean":   {"path": "res://assets/concept_a/staff/chr_staff_bear_spa_clean.png",   "fps": 6.0, "playback": "while_active", "reuse": false},
		},
	},
	"rabbit_inn": {
		"phase": "B4",
		"label": "Thỏ · Nhà trọ",
		"species_id": "rabbit",
		"render_scale": 0.96,
		"actions": {
			"idle":   {"path": "res://assets/concept_a/staff/chr_staff_rabbit_inn_idle.png",   "fps": 5.0, "playback": "blink_once",   "reuse": false},
			"walk":   {"path": "res://assets/concept_a/staff/chr_staff_rabbit_inn_walk.png",   "fps": 5.0, "playback": "while_active", "reuse": false},
			"linen":  {"path": "res://assets/concept_a/staff/chr_staff_rabbit_inn_linen.png",  "fps": 6.0, "playback": "while_active", "reuse": false},
			"bed":    {"path": "res://assets/concept_a/staff/chr_staff_rabbit_inn_bed.png",    "fps": 6.0, "playback": "once",         "reuse": false},
			"pillow": {"path": "res://assets/concept_a/staff/chr_staff_rabbit_inn_pillow.png", "fps": 6.0, "playback": "once",         "reuse": false},
		},
	},
	"tanuki_shop": {
		"phase": "B5",
		"label": "Chó gấu · Quà",
		"species_id": "tanuki",
		"render_scale": 0.98,
		"actions": {
			"idle": {"path": "res://assets/concept_a/staff/chr_staff_tanuki_shop_idle.png", "fps": 5.0, "playback": "blink_once",    "reuse": false},
			"walk": {"path": "res://assets/concept_a/staff/chr_staff_tanuki_shop_walk.png", "fps": 5.0, "playback": "while_active",  "reuse": false},
			"wrap": {"path": "res://assets/concept_a/staff/chr_staff_tanuki_shop_wrap.png", "fps": 6.0, "playback": "once",          "reuse": false},
			"give": {"path": "res://assets/concept_a/staff/chr_staff_tanuki_shop_give.png", "fps": 6.0, "playback": "once",          "reuse": false},
			"bow":  {"path": "res://assets/concept_a/staff/chr_staff_tanuki_shop_bow.png",  "fps": 6.0, "playback": "pingpong_once", "reuse": false},
		},
	},
	"otter_shrine": {
		"phase": "B5",
		"label": "Rái cá · Đền",
		"species_id": "otter",
		"render_scale": 0.98,
		"actions": {
			"idle": {"path": "res://assets/concept_a/staff/chr_staff_otter_shrine_idle.png", "fps": 5.0, "playback": "blink_once",   "reuse": false},
			"walk": {"path": "res://assets/concept_a/staff/chr_staff_otter_shrine_walk.png", "fps": 5.0, "playback": "while_active", "reuse": false},
			"wrap": {"path": "res://assets/concept_a/staff/chr_staff_otter_shrine_wrap.png", "fps": 6.0, "playback": "once",         "reuse": false},
			"give": {"path": "res://assets/concept_a/staff/chr_staff_otter_shrine_give.png", "fps": 6.0, "playback": "once",         "reuse": false},
			"bow":  {"path": "res://assets/concept_a/staff/chr_staff_otter_shrine_bow.png",  "fps": 6.0, "playback": "once",         "reuse": false},
		},
	},
	"otter_mill": {
		"phase": "B6",
		"label": "Rái cá · Cối nước",
		"species_id": "otter",
		"render_scale": 0.98,
		"actions": {
			"idle":    {"path": "res://assets/concept_a/staff/chr_staff_otter_mill_idle.png",    "fps": 5.0, "playback": "blink_once",   "reuse": false},
			"walk":    {"path": "res://assets/concept_a/staff/chr_staff_otter_mill_walk.png",    "fps": 5.0, "playback": "while_active", "reuse": false},
			"inspect": {"path": "res://assets/concept_a/staff/chr_staff_otter_mill_inspect.png", "fps": 6.0, "playback": "once",         "reuse": false},
			"repair":  {"path": "res://assets/concept_a/staff/chr_staff_otter_mill_repair.png",  "fps": 6.0, "playback": "while_active", "reuse": false},
			"oil":     {"path": "res://assets/concept_a/staff/chr_staff_otter_mill_oil.png",     "fps": 6.0, "playback": "once",         "reuse": false},
		},
	},
}

static var _texture_cache: Dictionary = {}       # path -> Texture2D
static var _sprite_frames_cache: Dictionary = {} # role_id -> SpriteFrames
static var _cache_builds: int = 0
static var _cache_hits: int = 0


static func get_all_roles() -> Array[String]:
	return ROLE_ORDER.duplicate()


static func has_role(role_id: String) -> bool:
	return ROLE_SPECS.has(role_id)


static func get_role_spec(role_id: String) -> Dictionary:
	return ROLE_SPECS.get(role_id, {}) as Dictionary


static func get_role_actions(role_id: String) -> Array[String]:
	var spec: Dictionary = get_role_spec(role_id)
	var actions: Dictionary = spec.get("actions", {}) as Dictionary
	var out: Array[String] = []
	for k: Variant in actions.keys():
		out.append(str(k))
	return out


static func get_action_spec(role_id: String, action: String) -> Dictionary:
	var spec: Dictionary = get_role_spec(role_id)
	var actions: Dictionary = spec.get("actions", {}) as Dictionary
	return actions.get(action, {}) as Dictionary


static func has_action(role_id: String, action: String) -> bool:
	return not get_action_spec(role_id, action).is_empty()


static func get_playback_mode(role_id: String, action: String) -> String:
	return str(get_action_spec(role_id, action).get("playback", "while_active"))


static func get_action_fps(role_id: String, action: String) -> float:
	return float(get_action_spec(role_id, action).get("fps", 6.0))


static func get_role_render_scale(role_id: String) -> float:
	return float(get_role_spec(role_id).get("render_scale", 1.0))


static func get_action_visual_scale(role_id: String, action: String) -> float:
	## Optional per-action body-size compensation (e.g. bear_tea idle 187px -> 222px to match walk/serve)
	## preserving exact foot pivot without scaling the whole actor!
	return float(get_action_spec(role_id, action).get("visual_scale", 1.0))


static func get_foot_margins(role_id: String) -> Dictionary:
	var out: Dictionary = {}
	for act: String in get_role_actions(role_id):
		out[act] = FOOT_MARGIN_PX
	return out


static func get_action_natural_duration(role_id: String, action: String) -> float:
	var fps: float = maxf(get_action_fps(role_id, action), 1.0)
	var pb: String = get_playback_mode(role_id, action)
	if pb == "pingpong_once":
		return 7.0 / fps
	return float(FRAME_COUNT) / fps


static func get_cached_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _texture_cache.has(path):
		var cached: Variant = _texture_cache[path]
		if cached is Texture2D and is_instance_valid(cached):
			return cached as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path) as Texture2D
	if tex != null:
		_texture_cache[path] = tex
	return tex


static func get_or_build_sprite_frames(role_id: String) -> SpriteFrames:
	## Returns a process-wide shared SpriteFrames for `role_id` (slices 1024x256 into 4x 256x256 AtlasTextures).
	if not ROLE_SPECS.has(role_id):
		return null
	if _sprite_frames_cache.has(role_id):
		var existing: Variant = _sprite_frames_cache[role_id]
		if existing is SpriteFrames:
			_cache_hits += 1
			return existing as SpriteFrames

	var spec: Dictionary = ROLE_SPECS[role_id] as Dictionary
	var actions: Dictionary = spec.get("actions", {}) as Dictionary
	var frames := SpriteFrames.new()
	if frames.has_animation(&"default") and frames.get_frame_count(&"default") == 0:
		frames.remove_animation(&"default")

	var built_any: bool = false
	for act_key: Variant in actions.keys():
		var act: String = str(act_key)
		var aspec: Dictionary = actions[act_key] as Dictionary
		var tex_path: String = str(aspec.get("path", ""))
		var tex: Texture2D = get_cached_texture(tex_path)
		if tex == null:
			push_error("StaffAnimationRegistry: missing sheet for %s.%s (%s)" % [role_id, act, tex_path])
			continue

		var an := StringName(act)
		if not frames.has_animation(an):
			frames.add_animation(an)
		var fps: float = float(aspec.get("fps", 6.0))
		var playback: String = str(aspec.get("playback", "while_active"))
		frames.set_animation_speed(an, fps)
		frames.set_animation_loop(an, playback == "while_active")

		var cells: Array[AtlasTexture] = []
		for i: int in range(FRAME_COUNT):
			var atlas := AtlasTexture.new()
			atlas.atlas = tex
			atlas.region = Rect2(i * FRAME_WIDTH, 0, FRAME_WIDTH, FRAME_HEIGHT)
			atlas.filter_clip = true
			cells.append(atlas)

		if playback == "pingpong_once":
			for idx: int in [0, 1, 2, 3, 2, 1, 0]:
				frames.add_frame(an, cells[idx])
		else:
			for idx: int in range(FRAME_COUNT):
				frames.add_frame(an, cells[idx])
		built_any = true

	if not built_any:
		return null
	_sprite_frames_cache[role_id] = frames
	_cache_builds += 1
	return frames


static func get_cache_stats() -> Dictionary:
	return {
		"cached_textures": _texture_cache.size(),
		"cached_sprite_frames": _sprite_frames_cache.size(),
		"cache_builds": _cache_builds,
		"cache_hits": _cache_hits,
	}


static func validate_all_resources() -> Dictionary:
	var new_sheets: int = 0
	var reuse_sheets: int = 0
	var total_frames: int = 0
	var missing: Array[String] = []
	var invalid_size: Array[String] = []

	for role_id: String in ROLE_ORDER:
		var spec: Dictionary = ROLE_SPECS[role_id] as Dictionary
		var actions: Dictionary = spec.get("actions", {}) as Dictionary
		for act_key: Variant in actions.keys():
			var act: String = str(act_key)
			var aspec: Dictionary = actions[act_key] as Dictionary
			var p: String = str(aspec.get("path", ""))
			var is_reuse: bool = bool(aspec.get("reuse", false))
			if not ResourceLoader.exists(p):
				missing.append("%s.%s -> %s" % [role_id, act, p])
				continue
			var tex: Texture2D = get_cached_texture(p)
			if tex == null:
				missing.append("%s.%s -> load_failed %s" % [role_id, act, p])
				continue
			if tex.get_width() != FRAME_WIDTH * FRAME_COUNT or tex.get_height() != FRAME_HEIGHT:
				invalid_size.append("%s.%s (%dx%d)" % [role_id, act, tex.get_width(), tex.get_height()])
				continue
			if is_reuse:
				reuse_sheets += 1
			else:
				new_sheets += 1
			total_frames += FRAME_COUNT

	return {
		"ok": missing.is_empty() and invalid_size.is_empty(),
		"roles": ROLE_ORDER.size(),
		"new_sheets": new_sheets,
		"reuse_sheets": reuse_sheets,
		"total_frames": total_frames,
		"missing": missing,
		"invalid_size": invalid_size,
	}
