class_name AssetValidator
extends RefCounted

## Validates Yumori's asset registry and asset files against pipeline specifications.
## Checks:
##   - MISSING_FILE: referenced asset file does not exist
##   - DUPLICATE_ID: duplicate asset IDs
##   - INVALID_PATH: wrong folder prefix, disallowed extension (e.g. .svg), or naming violation
##   - INVALID_ANIMATION: invalid state, direction, fps, frame count, grid bounds, or frame paths
##   - INVALID_METADATA: missing required fields, unknown type, invalid size/anchor/scale/margins

const CODE_MISSING_FILE: String = "MISSING_FILE"
const CODE_DUPLICATE_ID: String = "DUPLICATE_ID"
const CODE_INVALID_PATH: String = "INVALID_PATH"
const CODE_INVALID_ANIMATION: String = "INVALID_ANIMATION"
const CODE_INVALID_METADATA: String = "INVALID_METADATA"

const TEXTURE_EXTENSIONS: PackedStringArray = ["png", "webp", "tres", "res"]
const FONT_EXTENSIONS: PackedStringArray = ["ttf", "otf", "fnt"]
const AUDIO_EXTENSIONS: PackedStringArray = ["ogg", "wav", "mp3"]

const VISUAL_TYPES: PackedStringArray = [
	"branding",
	"background",
	"terrain",
	"water",
	"foreground",
	"building",
	"character",
	"decoration",
	"effect",
	"ui",
	"ui_ninepatch",
	"atlas",
]


static func validate_registry_file(
	registry_path: String = AssetRegistry.DEFAULT_REGISTRY_PATH,
	check_files_exist: bool = true
) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []

	if not FileAccess.file_exists(registry_path):
		issues.append(_issue(CODE_MISSING_FILE, "", "Registry file does not exist: %s" % registry_path))
		return issues

	var file: FileAccess = FileAccess.open(registry_path, FileAccess.READ)
	if file == null:
		issues.append(_issue(CODE_INVALID_METADATA, "", "Unable to open registry file: %s" % registry_path))
		return issues

	var text: String = file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		issues.append(_issue(CODE_INVALID_METADATA, "", "Invalid JSON syntax in %s (line %d)." % [registry_path, json.get_error_line()]))
		return issues

	return validate_registry_dict(json.data as Dictionary, check_files_exist)


static func validate_registry_dict(
	data: Dictionary,
	check_files_exist: bool = true
) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []

	if not data.has("assets") or not (data["assets"] is Array):
		issues.append(_issue(CODE_INVALID_METADATA, "", "Registry root must contain an 'assets' array."))
		return issues

	var seen_ids: Dictionary = {}
	var assets_array: Array = data["assets"]

	for index: int in range(assets_array.size()):
		var raw_item: Variant = assets_array[index]
		if not (raw_item is Dictionary):
			issues.append(_issue(CODE_INVALID_METADATA, "index_%d" % index, "Asset entry must be a JSON object."))
			continue

		var item: Dictionary = raw_item as Dictionary
		var asset_id: String = str(item.get("id", "")).strip_edges()

		# 1. Duplicate & ID format check.
		if asset_id.is_empty():
			issues.append(_issue(CODE_INVALID_METADATA, "index_%d" % index, "Missing required 'id' field."))
		else:
			if seen_ids.has(asset_id):
				issues.append(_issue(CODE_DUPLICATE_ID, asset_id, "Duplicate asset ID '%s'." % asset_id))
			else:
				seen_ids[asset_id] = true

			if not _is_snake_case(asset_id):
				issues.append(_issue(CODE_INVALID_METADATA, asset_id, "Asset ID '%s' must be lowercase snake_case." % asset_id))

		var entry: AssetEntry = AssetEntry.from_dict(item)

		# 2. Type & metadata checks.
		_validate_metadata(item, entry, issues)

		# 3. Path & naming checks.
		_validate_path(entry, check_files_exist, issues)

		# 4. Animation & FX frame checks.
		if item.has("animation") and item["animation"] is Dictionary:
			_validate_animation(entry, entry.animation, entry.asset_type == "character", check_files_exist, issues)
		elif item.has("animation") and not (item["animation"] is Dictionary):
			issues.append(_issue(CODE_INVALID_ANIMATION, entry.id, "'animation' metadata must be a JSON object."))

		if item.has("fx_frames") and item["fx_frames"] is Dictionary:
			_validate_animation(entry, entry.fx_frames, false, check_files_exist, issues)
		elif item.has("fx_frames") and not (item["fx_frames"] is Dictionary):
			issues.append(_issue(CODE_INVALID_ANIMATION, entry.id, "'fx_frames' metadata must be a JSON object."))

	return issues


static func _validate_metadata(item: Dictionary, entry: AssetEntry, issues: Array[Dictionary]) -> void:
	if entry.asset_type.is_empty() or not AssetEntry.VALID_TYPES.has(entry.asset_type):
		issues.append(_issue(CODE_INVALID_METADATA, entry.id, "Invalid or unknown asset type: '%s'." % entry.asset_type))

	if VISUAL_TYPES.has(entry.asset_type):
		if entry.size.x <= 0 or entry.size.y <= 0:
			issues.append(_issue(CODE_INVALID_METADATA, entry.id, "Visual asset must declare positive 'size' (w, h)."))

	if entry.anchor.x < 0.0 or entry.anchor.x > 1.0 or entry.anchor.y < 0.0 or entry.anchor.y > 1.0:
		issues.append(_issue(CODE_INVALID_METADATA, entry.id, "Anchor coordinates must be normalized within [0.0, 1.0]."))

	if entry.scale.x <= 0.0 or entry.scale.y <= 0.0:
		issues.append(_issue(CODE_INVALID_METADATA, entry.id, "Scale components must be positive."))

	if entry.asset_type == "building":
		if entry.building_id.is_empty():
			issues.append(_issue(CODE_INVALID_METADATA, entry.id, "Building asset must declare 'building_id'."))
		if entry.level < 1:
			issues.append(_issue(CODE_INVALID_METADATA, entry.id, "Building asset 'level' must be >= 1."))

	if entry.asset_type == "ui_ninepatch":
		if entry.nine_patch_margins.is_empty():
			issues.append(_issue(CODE_INVALID_METADATA, entry.id, "ui_ninepatch asset must declare 'nine_patch_margins'."))
		else:
			var left: int = int(entry.nine_patch_margins.get("left", -1))
			var top: int = int(entry.nine_patch_margins.get("top", -1))
			var right: int = int(entry.nine_patch_margins.get("right", -1))
			var bottom: int = int(entry.nine_patch_margins.get("bottom", -1))
			if left < 0 or top < 0 or right < 0 or bottom < 0:
				issues.append(_issue(CODE_INVALID_METADATA, entry.id, "NinePatch margins must be non-negative integers."))
			elif entry.size.x > 0 and entry.size.y > 0:
				if left + right >= entry.size.x or top + bottom >= entry.size.y:
					issues.append(_issue(CODE_INVALID_METADATA, entry.id, "NinePatch margins exceed texture dimensions."))

	if item.has("atlas_region"):
		if not entry.has_atlas_region() or entry.atlas_region.position.x < 0 or entry.atlas_region.position.y < 0:
			issues.append(_issue(CODE_INVALID_METADATA, entry.id, "atlas_region must have non-negative x/y and positive w/h."))
		elif entry.size.x > 0 and entry.size.y > 0:
			if entry.atlas_region.end.x > entry.size.x or entry.atlas_region.end.y > entry.size.y:
				issues.append(_issue(CODE_INVALID_METADATA, entry.id, "atlas_region exceeds declared atlas texture size."))


static func _validate_path(entry: AssetEntry, check_files_exist: bool, issues: Array[Dictionary]) -> void:
	if entry.path.is_empty():
		issues.append(_issue(CODE_INVALID_PATH, entry.id, "Missing required 'path' field."))
		return

	if not entry.path.begins_with("res://assets/"):
		issues.append(_issue(CODE_INVALID_PATH, entry.id, "Asset path must be under 'res://assets/': %s" % entry.path))
		return

	if AssetEntry.EXPECTED_PATH_PREFIXES.has(entry.asset_type):
		var expected_prefix: String = str(AssetEntry.EXPECTED_PATH_PREFIXES[entry.asset_type])
		if not entry.path.begins_with(expected_prefix):
			issues.append(_issue(
				CODE_INVALID_PATH,
				entry.id,
				"Asset of type '%s' should reside under '%s', got '%s'." % [entry.asset_type, expected_prefix, entry.path]
			))

	var file_name: String = entry.path.get_file()
	var base_name: String = file_name.get_basename()
	var ext: String = entry.path.get_extension().to_lower()

	if not _is_snake_case(base_name):
		issues.append(_issue(CODE_INVALID_PATH, entry.id, "Filename '%s' must use lowercase snake_case without spaces." % file_name))

	var allowed_exts: PackedStringArray = _get_allowed_extensions(entry.asset_type)
	if not allowed_exts.is_empty() and not allowed_exts.has(ext):
		issues.append(_issue(
			CODE_INVALID_PATH,
			entry.id,
			"Unsupported extension '.%s' for type '%s' (allowed: %s)." % [ext, entry.asset_type, ", ".join(allowed_exts)]
		))

	if check_files_exist and not _file_exists(entry.path):
		issues.append(_issue(CODE_MISSING_FILE, entry.id, "Asset file not found: %s" % entry.path))


static func _validate_animation(
	entry: AssetEntry,
	anim: Dictionary,
	require_character_state: bool,
	check_files_exist: bool,
	issues: Array[Dictionary]
) -> void:
	var state: String = str(anim.get("state", ""))
	var direction: String = str(anim.get("direction", ""))
	var fps: float = float(anim.get("fps", 0.0))

	if require_character_state and not CharacterAnimationBuilder.is_standard_state(state):
		issues.append(_issue(
			CODE_INVALID_ANIMATION,
			entry.id,
			"Character animation state '%s' is not in standard states (%s)." % [state, ", ".join(CharacterAnimationBuilder.STANDARD_STATES)]
		))

	if not CharacterAnimationBuilder.is_standard_direction(direction):
		issues.append(_issue(
			CODE_INVALID_ANIMATION,
			entry.id,
			"Animation direction '%s' is not a recognized direction." % direction
		))

	if fps <= 0.0:
		issues.append(_issue(CODE_INVALID_ANIMATION, entry.id, "Animation 'fps' must be > 0."))

	if anim.has("frames") and anim["frames"] is Array:
		var frame_paths: Array = anim["frames"]
		if frame_paths.is_empty():
			issues.append(_issue(CODE_INVALID_ANIMATION, entry.id, "Animation 'frames' array cannot be empty."))
		else:
			for frame_item: Variant in frame_paths:
				var frame_path: String = str(frame_item)
				if not frame_path.begins_with("res://assets/"):
					issues.append(_issue(CODE_INVALID_PATH, entry.id, "Animation frame path must be under res://assets/: %s" % frame_path))
				elif check_files_exist and not _file_exists(frame_path):
					issues.append(_issue(CODE_MISSING_FILE, entry.id, "Missing animation frame file: %s" % frame_path))
		return

	var columns: int = int(anim.get("columns", 0))
	var rows: int = int(anim.get("rows", 0))
	var frame_count: int = int(anim.get("frame_count", 0))

	if columns <= 0 or rows <= 0:
		issues.append(_issue(CODE_INVALID_ANIMATION, entry.id, "Spritesheet animation requires positive 'columns' and 'rows'."))
		return
	if frame_count <= 0 or frame_count > columns * rows:
		issues.append(_issue(
			CODE_INVALID_ANIMATION,
			entry.id,
			"Invalid 'frame_count' (%d) for %dx%d grid." % [frame_count, columns, rows]
		))

	if anim.has("frame_size") and anim["frame_size"] is Dictionary:
		var fs: Dictionary = anim["frame_size"]
		var fw: int = int(fs.get("w", fs.get("width", 0)))
		var fh: int = int(fs.get("h", fs.get("height", 0)))
		if fw <= 0 or fh <= 0:
			issues.append(_issue(CODE_INVALID_ANIMATION, entry.id, "Animation 'frame_size' must have positive w and h."))
		elif entry.size.x > 0 and entry.size.y > 0:
			if fw * columns > entry.size.x or fh * rows > entry.size.y:
				issues.append(_issue(
					CODE_INVALID_ANIMATION,
					entry.id,
					"Animation grid (%dx%d of %dx%d) exceeds spritesheet size (%dx%d)." % [columns, rows, fw, fh, entry.size.x, entry.size.y]
				))


static func _get_allowed_extensions(asset_type: String) -> PackedStringArray:
	if asset_type == "font":
		return FONT_EXTENSIONS
	if asset_type == "audio":
		return AUDIO_EXTENSIONS
	if VISUAL_TYPES.has(asset_type):
		return TEXTURE_EXTENSIONS
	return PackedStringArray()


static func _file_exists(res_path: String) -> bool:
	return FileAccess.file_exists(res_path) or ResourceLoader.exists(res_path)


static func _is_snake_case(value: String) -> bool:
	if value.is_empty():
		return false
	for i: int in range(value.length()):
		var ch: int = value.unicode_at(i)
		var is_lower: bool = ch >= 97 and ch <= 122
		var is_digit: bool = ch >= 48 and ch <= 57
		var is_underscore: bool = ch == 95
		if not (is_lower or is_digit or is_underscore):
			return false
	return true


static func _issue(code: String, asset_id: String, message: String) -> Dictionary:
	return {
		"code": code,
		"asset_id": asset_id,
		"message": message,
	}
