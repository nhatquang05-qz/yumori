class_name GuestAnimationManifest
extends RefCounted

## Phase A7.4 — Unified Guest Animation Manifest & Shared Resource Cache.
## Single authoritative source of truth for all 20 official Yumori guest species x 10 animations:
##  - Loads metadata once from res://data/guest_animation_manifest.json
##  - Caches Texture2D and SpriteFrames per species (shared across all concurrent guests!)
##  - Exposes per-species render_scale, foot_margin_px, tub_offset, ticket_frame, ripple/shadow flags,
##    and validates missing resources cleanly with warnings.

const MANIFEST_PATH: String = "res://data/guest_animation_manifest.json"
const REQUIRED_GUEST_ACTIONS: PackedStringArray = [
	"idle", "walk", "sit", "bath", "eat", "drink", "sleep", "massage", "receive", "happy",
]
const OPTIONAL_STAFF_ACTIONS: PackedStringArray = [
	"prep", "work", "serve", "pour", "soup", "bow",
]
const OPTIONAL_DIRECTIONAL_ACTIONS: PackedStringArray = [
	"sit_back", "eat_back",
]

static var _loaded: bool = false
static var _data: Dictionary = {}
static var _species_order: Array[String] = []
static var _texture_cache: Dictionary = {}        # texture_path -> Texture2D
static var _sprite_frames_cache: Dictionary = {}  # species_id -> SpriteFrames
static var _foot_margins_cache: Dictionary = {}   # species_id -> Dictionary(action -> int)
static var _vip_variants: Dictionary = {}  # species:VIP id -> validated presentation, never a species
static var _cache_hits: int = 0
static var _cache_builds: int = 0


static func ensure_loaded(force_reload: bool = false) -> bool:
	if _loaded and not force_reload:
		return not _data.is_empty()
	_loaded = true
	_data.clear()
	_species_order.clear()
	if not FileAccess.file_exists(MANIFEST_PATH):
		push_warning("GuestAnimationManifest: Missing manifest at " + MANIFEST_PATH)
		return false
	var f: FileAccess = FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		push_warning("GuestAnimationManifest: Invalid JSON in " + MANIFEST_PATH)
		return false
	_data = parsed as Dictionary
	var sp_map: Dictionary = _data.get("species", {}) as Dictionary
	var order_raw: Variant = _data.get("species_order", [])
	if order_raw is Array and not (order_raw as Array).is_empty():
		for item: Variant in (order_raw as Array):
			var sid: String = str(item)
			if sp_map.has(sid):
				_species_order.append(sid)
	else:
		for k: Variant in sp_map.keys():
			_species_order.append(str(k))
	return not _species_order.is_empty()


static func clear_cache() -> void:
	_texture_cache.clear()
	_vip_variants.clear()
	_sprite_frames_cache.clear()
	_foot_margins_cache.clear()
	_cache_hits = 0
	_cache_builds = 0


static func get_all_species_ids() -> Array[String]:
	ensure_loaded()
	return _species_order.duplicate()


static func has_species(species_id: String) -> bool:
	ensure_loaded()
	var sp_map: Dictionary = _data.get("species", {}) as Dictionary
	return sp_map.has(species_id)


static func get_species_entry(species_id: String) -> Dictionary:
	ensure_loaded()
	var sp_map: Dictionary = _data.get("species", {}) as Dictionary
	if sp_map.has(species_id):
		return sp_map[species_id] as Dictionary
	return {}


static func get_animation_entry(species_id: String, anim_id: String) -> Dictionary:
	var sp: Dictionary = get_species_entry(species_id)
	var anims: Dictionary = sp.get("animations", {}) as Dictionary
	if anims.has(anim_id):
		return anims[anim_id] as Dictionary
	return {}


static func get_base_pixel_size() -> float:
	ensure_loaded()
	var defaults: Dictionary = _data.get("defaults", {}) as Dictionary
	return float(defaults.get("base_pixel_size", 0.0064))


static func get_render_scale(species_id: String, fallback: float = 1.0) -> float:
	var sp: Dictionary = get_species_entry(species_id)
	if sp.has("render_scale"):
		return clampf(float(sp.get("render_scale", fallback)), 0.85, 1.18)
	return clampf(fallback, 0.85, 1.18)


static func get_receive_ticket_frame(species_id: String) -> int:
	var anim: Dictionary = get_animation_entry(species_id, "receive")
	var ev: Dictionary = anim.get("events", {}) as Dictionary
	if ev.has("ticket_handover_frame"):
		return int(ev.get("ticket_handover_frame", 2))
	var sp: Dictionary = get_species_entry(species_id)
	var anc: Dictionary = sp.get("service_anchors", {}) as Dictionary
	return int(anc.get("reception_ticket_frame", 2))


static func get_tub_offset(species_id: String) -> Vector3:
	var sp: Dictionary = get_species_entry(species_id)
	var anc: Dictionary = sp.get("service_anchors", {}) as Dictionary
	var arr: Variant = anc.get("tub_offset", null)
	if arr is Array and (arr as Array).size() >= 3:
		var a: Array = arr as Array
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3(0.0, 0.86, 0.02)


static func has_baked_bath_ripple(species_id: String) -> bool:
	var sp: Dictionary = get_species_entry(species_id)
	return bool(sp.get("has_baked_bath_ripple", false))


static func has_baked_happy_shadow(species_id: String) -> bool:
	var sp: Dictionary = get_species_entry(species_id)
	return bool(sp.get("has_baked_happy_shadow", false))


static func get_cached_texture(texture_path: String) -> Texture2D:
	if texture_path.is_empty():
		return null
	if _texture_cache.has(texture_path):
		var cached: Texture2D = _texture_cache[texture_path] as Texture2D
		if cached != null:
			return cached
	if not ResourceLoader.exists(texture_path):
		return null
	var tex: Texture2D = load(texture_path) as Texture2D
	if tex != null:
		_texture_cache[texture_path] = tex
	return tex


static func validate_species_resources(species_id: String) -> Array[String]:
	ensure_loaded()
	var missing: Array[String] = []
	var sp: Dictionary = get_species_entry(species_id)
	if sp.is_empty():
		missing.append("species_not_in_manifest:" + species_id)
		return missing
	var anims: Dictionary = sp.get("animations", {}) as Dictionary
	for req: String in REQUIRED_GUEST_ACTIONS:
		var entry: Dictionary = anims.get(req, {}) as Dictionary
		var tpath: String = str(entry.get("texture_path", ""))
		if tpath.is_empty() or not ResourceLoader.exists(tpath):
			missing.append("%s:%s (%s)" % [species_id, req, tpath])
	return missing


static func get_foot_margins(species_id: String) -> Dictionary:
	if _foot_margins_cache.has(species_id):
		return (_foot_margins_cache[species_id] as Dictionary).duplicate()
	return {}


static func get_or_build_sprite_frames(species_id: String) -> SpriteFrames:
	## Builds and caches a shared SpriteFrames resource per species (0 duplicate allocations across guests!).
	ensure_loaded()
	if _sprite_frames_cache.has(species_id):
		var existing: SpriteFrames = _sprite_frames_cache[species_id] as SpriteFrames
		if existing != null:
			_cache_hits += 1
			return existing

	var sp: Dictionary = get_species_entry(species_id)
	var anims: Dictionary = sp.get("animations", {}) as Dictionary
	var default_margin: int = int(sp.get("foot_margin_px", 15))
	var frames := SpriteFrames.new()
	if frames.has_animation(&"default"):
		frames.remove_animation(&"default")
	var margins: Dictionary = {}

	# 1. Load all 10 manifest guest animations (with strict validation + warning if any required sheet is missing)
	var missing_required: Array[String] = []
	# Decode only this arrival's missing sheets together. Consume every request
	# here, then assemble in manifest order, including the usual fallback paths.
	var paths: Dictionary = {}
	var pending: Array[String] = []
	for action: String in REQUIRED_GUEST_ACTIONS:
		var entry: Dictionary = anims.get(action, {}) as Dictionary
		var tpath: String = str(entry.get("texture_path", "res://assets/concept_a/animals/chr_%s_%s.png" % [species_id, action]))
		paths[action] = tpath
		if tpath.is_empty() or _texture_cache.has(tpath) or ResourceLoader.has_cached(tpath) or tpath in pending:
			continue
		if ResourceLoader.exists(tpath) and ResourceLoader.load_threaded_request(tpath, "Texture2D") == OK:
			pending.append(tpath)
	for path in pending:
		var texture := ResourceLoader.load_threaded_get(path) as Texture2D
		if texture:
			_texture_cache[path] = texture
	for action: String in REQUIRED_GUEST_ACTIONS:
		var entry: Dictionary = anims.get(action, {}) as Dictionary
		var tpath: String = paths[action]
		var sheet: Texture2D = get_cached_texture(tpath)
		if sheet == null:
			if not sp.is_empty():
				missing_required.append(tpath)
			continue
		_add_sheet(frames, action, entry, sheet)
		margins[action] = int(entry.get("foot_margin_px", default_margin))

	if not missing_required.is_empty():
		push_warning("GuestAnimationManifest: Missing required animations for %s: %s" % [species_id, ", ".join(missing_required)])

	# 2. Load any optional staff animations for this species (prep, work, serve, pour, soup, bow)
	for staff_act: String in OPTIONAL_STAFF_ACTIONS:
		if frames.has_animation(staff_act):
			continue
		var spath: String = "res://assets/concept_a/animals/chr_%s_%s.png" % [species_id, staff_act]
		var ssheet: Texture2D = get_cached_texture(spath)
		if ssheet == null:
			continue
		frames.add_animation(staff_act)
		frames.set_animation_speed(staff_act, 7.0 if staff_act == "serve" else 4.0)
		frames.set_animation_loop(staff_act, true)
		margins[staff_act] = default_margin
		for i: int in range(4):
			var cell := AtlasTexture.new()
			cell.atlas = ssheet
			cell.region = Rect2(i * 256, 0, 256, 256)
			cell.filter_clip = true
			frames.add_frame(staff_act, cell)

	# 2b. Load optional directional back-facing animations (sit_back, eat_back) with silent fallback
	for dir_act: String in OPTIONAL_DIRECTIONAL_ACTIONS:
		if frames.has_animation(dir_act):
			continue
		var dpath: String = "res://assets/concept_a/animals/chr_%s_%s.png" % [species_id, dir_act]
		var dsheet: Texture2D = get_cached_texture(dpath)
		if dsheet == null and FileAccess.file_exists(dpath):
			var img := Image.new()
			if img.load_png_from_buffer(FileAccess.get_file_as_bytes(dpath)) == OK and not img.is_empty():
				dsheet = ImageTexture.create_from_image(img)
				_texture_cache[dpath] = dsheet
		if dsheet == null:
			continue
		frames.add_animation(dir_act)
		frames.set_animation_speed(dir_act, 4.5 if dir_act == "eat_back" else 2.5)
		frames.set_animation_loop(dir_act, true)
		margins[dir_act] = default_margin
		for i: int in range(4):
			var cell := AtlasTexture.new()
			cell.atlas = dsheet
			cell.region = Rect2(i * 256, 0, 256, 256)
			cell.filter_clip = true
			frames.add_frame(dir_act, cell)

	if not frames.has_animation(&"walk"):
		return null

	# 3. Fallback idle ONLY when dedicated idle sheet is missing; otherwise preserve legacy cues & cozy blink hold
	if not frames.has_animation(&"idle"):
		frames.add_animation(&"idle")
		frames.set_animation_speed(&"idle", 1.5)
		frames.set_animation_loop(&"idle", true)
		frames.add_frame(&"idle", frames.get_frame_texture(&"walk", 1))
	else:
		_add_idle_cues(frames, margins, default_margin)
	margins["idle"] = default_margin

	_sprite_frames_cache[species_id] = frames
	_foot_margins_cache[species_id] = margins
	_cache_builds += 1
	return frames


static func get_cache_stats() -> Dictionary:
	return {
		"cached_textures": _texture_cache.size(),
		"cached_sprite_frames": _sprite_frames_cache.size(),
		"cache_builds": _cache_builds,
		"cache_hits": _cache_hits,
	}


static func _add_sheet(frames: SpriteFrames, action: String, entry: Dictionary, sheet: Texture2D) -> void:
	var fw: int = int(entry.get("frame_width", 256))
	var fh: int = int(entry.get("frame_height", 256))
	var fc: int = int(entry.get("frame_count", 4))
	var fps: float = float(entry.get("fps", 4.0))
	var loop_flag: bool = bool(entry.get("loop", action not in ["happy", "receive"]))
	frames.add_animation(action)
	frames.set_animation_speed(action, fps)
	frames.set_animation_loop(action, loop_flag)
	for i: int in range(fc):
		var cell := AtlasTexture.new()
		cell.atlas = sheet
		cell.region = Rect2(i * fw, 0, fw, fh)
		cell.filter_clip = true
		frames.add_frame(action, cell)


static func _add_idle_cues(frames: SpriteFrames, margins: Dictionary, default_margin: int) -> void:
	var cues: Dictionary = {
		"rest":   [0, 1, 1, 1, 2, 2, 1, 1],
		"relax":  [0, 1, 2, 1, 1, 1],
		"greet":  [0, 1, 2, 2, 3, 0],
		"browse": [0, 2, 2, 3, 0, 1, 0],
	}
	for cue: String in cues.keys():
		if frames.has_animation(cue):
			continue
		frames.add_animation(cue)
		frames.set_animation_speed(cue, 1.6 if cue == "rest" else 2.6)
		frames.set_animation_loop(cue, true)
		margins[cue] = default_margin
		for pose: int in (cues[cue] as Array):
			frames.add_frame(cue, frames.get_frame_texture(&"idle", pose))
	var stance: Texture2D = frames.get_frame_texture(&"idle", 0)
	for _hold: int in range(4):
		frames.add_frame(&"idle", stance)


## Only publish complete variants. Cache failures too so a missing pack warns once.
static func get_vip_variant(vip_id: String, species_id: String) -> Dictionary:
	var key := species_id + ":" + vip_id
	if _vip_variants.has(key):
		return _vip_variants[key]

	var path := "res://data/%s_animation.json" % vip_id
	var json := JSON.new()
	if not vip_id.begins_with("vip_") or not vip_id.is_valid_identifier() \
			or not FileAccess.file_exists(path) or json.parse(FileAccess.get_file_as_string(path)) != OK \
			or not json.data is Dictionary:
		return _vip_failure(key, path)
	var data: Dictionary = json.data
	if not is_same(data.get("vip_id"), vip_id) or not is_same(data.get("base_species"), species_id) \
			or not is_same(data.get("facing_right"), true) or not data.get("animations") is Dictionary:
		return _vip_failure(key, "identity or metadata")

	var animations: Dictionary = data.animations
	var sheets := {}
	var tops := {}
	for action in REQUIRED_GUEST_ACTIONS:
		var expected := get_animation_entry(species_id, action).duplicate()
		var texture_path := "res://assets/vip/%s/chr_%s_%s.png" % [vip_id.trim_prefix("vip_"), vip_id, action]
		expected.texture_path = texture_path
		if action == "receive":
			# All VIPs first show a ticket on F2, including Kaede (ordinary Shiba: F1).
			expected.events = {"ticket_handover_frame": 2.0}
		# Includes id, pivot, foot margin, FPS, loop and zero-based handover event.
		if not animations.get(action) is Dictionary or animations[action] != expected \
				or expected.get("frame_count") != 4 \
				or expected.get("frame_width") != 256 or expected.get("frame_height") != 256:
			return _vip_failure(key, action + ": metadata")
		var sheet := get_cached_texture(texture_path)
		if sheet == null or sheet.get_size() != Vector2(1024, 256):
			return _vip_failure(key, action + ": " + texture_path)
		# One stable charm anchor per action, including the tallest ears or jump.
		var image := sheet.get_image()
		if image == null or image.is_empty() or image.detect_alpha() == Image.ALPHA_NONE:
			return _vip_failure(key, action + ": alpha")
		var top := 256
		for i in 4:
			var bounds := image.get_region(Rect2i(i * 256, 0, 256, 256)).get_used_rect()
			if bounds.size == Vector2i.ZERO:
				return _vip_failure(key, "%s F%d: empty" % [action, i])
			top = mini(top, bounds.position.y)
		tops[action] = top
		sheets[action] = sheet
	if animations.size() != REQUIRED_GUEST_ACTIONS.size():
		return _vip_failure(key, "unexpected action")

	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	for action in REQUIRED_GUEST_ACTIONS:
		_add_sheet(frames, action, animations[action], sheets[action])
	# Mirror A2's idle hold indices and derived poses without borrowing any base cell.
	_add_idle_cues(frames, {}, int(animations.idle.foot_margin_px))
	data.frames = frames
	data.tops = tops
	_vip_variants[key] = data
	return data


static func _vip_failure(key: String, detail: String) -> Dictionary:
	push_warning("GuestAnimationManifest: %s/%s, using original species" % [key, detail])
	_vip_variants[key] = {}
	return {}
