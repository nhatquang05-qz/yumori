class_name AssetRegistry
extends RefCounted

## Metadata-driven asset registry for Yumori.
## Manages assets by ID, path, size, anchor, scale, and type.
## Leverages Godot's ResourceLoader and built-in resource cache for lazy on-demand loading
## (never preloads all assets at once to keep Android VRAM usage minimal).

const DEFAULT_REGISTRY_PATH: String = "res://data/asset_registry.json"

var _entries_by_id: Dictionary = {}
var _entries_by_type: Dictionary = {}
var _atlas_texture_cache: Dictionary = {}


func load_from_json(registry_path: String = DEFAULT_REGISTRY_PATH) -> bool:
	clear()

	if not FileAccess.file_exists(registry_path):
		push_error("AssetRegistry: Registry file not found: %s" % registry_path)
		return false

	var file: FileAccess = FileAccess.open(registry_path, FileAccess.READ)
	if file == null:
		push_error("AssetRegistry: Failed to open registry file: %s" % registry_path)
		return false

	var text: String = file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		push_error("AssetRegistry: Invalid JSON in %s" % registry_path)
		return false

	return load_from_dict(json.data as Dictionary)


func load_from_dict(data: Dictionary) -> bool:
	clear()
	if not data.has("assets") or not (data["assets"] is Array):
		push_error("AssetRegistry: Missing 'assets' array in registry payload.")
		return false

	for item: Variant in data["assets"]:
		if item is Dictionary:
			var entry: AssetEntry = AssetEntry.from_dict(item as Dictionary)
			register_entry(entry)
	return true


func register_entry(entry: AssetEntry) -> bool:
	if entry == null or entry.id.is_empty():
		push_warning("AssetRegistry: Cannot register asset with empty ID.")
		return false
	if _entries_by_id.has(entry.id):
		push_warning("AssetRegistry: Duplicate asset ID '%s' ignored." % entry.id)
		return false

	_entries_by_id[entry.id] = entry
	if not _entries_by_type.has(entry.asset_type):
		_entries_by_type[entry.asset_type] = []
	(_entries_by_type[entry.asset_type] as Array).append(entry)
	return true


func clear() -> void:
	_entries_by_id.clear()
	_entries_by_type.clear()
	_atlas_texture_cache.clear()


func get_asset_count() -> int:
	return _entries_by_id.size()


func has_asset(asset_id: String) -> bool:
	return _entries_by_id.has(asset_id)


func get_entry(asset_id: String) -> AssetEntry:
	return _entries_by_id.get(asset_id, null) as AssetEntry


func get_all_entries() -> Array[AssetEntry]:
	var result: Array[AssetEntry] = []
	for entry: AssetEntry in _entries_by_id.values():
		result.append(entry)
	return result


func get_entries_by_type(asset_type: String) -> Array[AssetEntry]:
	var result: Array[AssetEntry] = []
	if not _entries_by_type.has(asset_type):
		return result
	for entry: AssetEntry in _entries_by_type[asset_type]:
		result.append(entry)
	return result


func get_building_entry(building_id: String, level: int = 1) -> AssetEntry:
	var best_at_or_below: AssetEntry = null
	var lowest_available: AssetEntry = null
	for entry: AssetEntry in get_entries_by_type("building"):
		if entry.building_id != building_id:
			continue
		if entry.level == level:
			return entry
		if entry.level <= level:
			if best_at_or_below == null or entry.level > best_at_or_below.level:
				best_at_or_below = entry
		if lowest_available == null or entry.level < lowest_available.level:
			lowest_available = entry
	return best_at_or_below if best_at_or_below != null else lowest_available


func get_environment_layer_entries(layer_type: String) -> Array[AssetEntry]:
	var entries: Array[AssetEntry] = get_entries_by_type(layer_type)
	entries.sort_custom(func(a: AssetEntry, b: AssetEntry) -> bool: return a.layer_order < b.layer_order)
	return entries


func load_resource(asset_id: String) -> Resource:
	var entry: AssetEntry = get_entry(asset_id)
	if entry == null:
		push_warning("AssetRegistry: Asset ID '%s' not found." % asset_id)
		return null
	if entry.path.is_empty() or not ResourceLoader.exists(entry.path):
		push_warning("AssetRegistry: Resource missing on disk for '%s': %s" % [asset_id, entry.path])
		return null
	return ResourceLoader.load(entry.path, "", ResourceLoader.CACHE_MODE_REUSE)


func load_texture(asset_id: String) -> Texture2D:
	var entry: AssetEntry = get_entry(asset_id)
	if entry == null:
		push_warning("AssetRegistry: Texture ID '%s' not found." % asset_id)
		return null

	if entry.has_atlas_region():
		if _atlas_texture_cache.has(asset_id):
			return _atlas_texture_cache[asset_id] as Texture2D
		var base_tex: Texture2D = load_resource(asset_id) as Texture2D
		if base_tex == null:
			return null
		var atlas_tex := AtlasTexture.new()
		atlas_tex.atlas = base_tex
		atlas_tex.region = Rect2(entry.atlas_region.position, entry.atlas_region.size)
		atlas_tex.filter_clip = true
		_atlas_texture_cache[asset_id] = atlas_tex
		return atlas_tex

	return load_resource(asset_id) as Texture2D


func request_threaded_load(asset_id: String) -> Error:
	var entry: AssetEntry = get_entry(asset_id)
	if entry == null or entry.path.is_empty():
		return ERR_DOES_NOT_EXIST
	if not ResourceLoader.exists(entry.path):
		return ERR_FILE_NOT_FOUND
	return ResourceLoader.load_threaded_request(entry.path, "", false, ResourceLoader.CACHE_MODE_REUSE)


func get_threaded_load_status(asset_id: String) -> ResourceLoader.ThreadLoadStatus:
	var entry: AssetEntry = get_entry(asset_id)
	if entry == null or entry.path.is_empty():
		return ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
	return ResourceLoader.load_threaded_get_status(entry.path)


func get_threaded_resource(asset_id: String) -> Resource:
	var entry: AssetEntry = get_entry(asset_id)
	if entry == null or entry.path.is_empty():
		return null
	return ResourceLoader.load_threaded_get(entry.path)


func apply_to_world_layer(
	world_layer: WorldLayer,
	asset_id: String,
	local_offset: Vector2 = Vector2.ZERO
) -> Sprite2D:
	if world_layer == null:
		return null
	var entry: AssetEntry = get_entry(asset_id)
	if entry == null:
		return null
	var tex: Texture2D = load_texture(asset_id)
	if tex == null:
		return null

	var sprite: Sprite2D = world_layer.set_layer_texture(
		entry.id,
		tex,
		local_offset,
		entry.layer_order,
		entry.is_foot_anchored(),
		entry.foot_margin_px
	)
	if sprite != null:
		sprite.scale = entry.scale
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	return sprite


func apply_to_building_slot(
	slot_manager: BuildingSlotManager,
	building_id: String,
	level: int = 1,
	target_display_width: float = 0.0,
	visual_offset: Vector2 = Vector2.ZERO
) -> Sprite2D:
	if slot_manager == null:
		return null
	var slot: BuildingSlot = slot_manager.get_slot(building_id)
	if slot == null:
		push_warning("AssetRegistry: BuildingSlot '%s' not found." % building_id)
		return null
	var entry: AssetEntry = get_building_entry(building_id, level)
	if entry == null:
		push_warning("AssetRegistry: No building asset registered for '%s' level %d." % [building_id, level])
		return null
	var tex: Texture2D = load_texture(entry.id)
	if tex == null:
		return null

	var sprite: Sprite2D = slot.set_building_texture(tex, entry.foot_margin_px)
	if slot.visual_anchor != null:
		slot.visual_anchor.position = visual_offset
	if sprite != null:
		if target_display_width > 0.0 and tex.get_width() > 0:
			var uniform_scale: float = target_display_width / float(tex.get_width())
			sprite.scale = Vector2(uniform_scale, uniform_scale)
		else:
			sprite.scale = entry.scale
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	return sprite


func build_character_sprite_frames(asset_id: String, target_frames: SpriteFrames = null) -> SpriteFrames:
	var entry: AssetEntry = get_entry(asset_id)
	if entry == null or entry.animation.is_empty():
		return target_frames
	var sheet: Texture2D = load_texture(asset_id)
	if sheet == null:
		return target_frames
	return CharacterAnimationBuilder.build_from_asset_entry(entry, sheet, target_frames)


func build_fx_sprite_frames(asset_id: String) -> SpriteFrames:
	var entry: AssetEntry = get_entry(asset_id)
	if entry == null or entry.fx_frames.is_empty():
		return null
	var sheet: Texture2D = load_texture(asset_id)
	if sheet == null:
		return null

	var fx: Dictionary = entry.fx_frames
	var columns: int = int(fx.get("columns", 1))
	var rows: int = int(fx.get("rows", 1))
	var frame_count: int = int(fx.get("frame_count", columns * rows))
	var fps: float = float(fx.get("fps", 6.0))
	var loop: bool = bool(fx.get("loop", true))
	var cell_size := Vector2i.ZERO
	if fx.has("frame_size") and fx["frame_size"] is Dictionary:
		var fs: Dictionary = fx["frame_size"]
		cell_size = Vector2i(int(fs.get("w", fs.get("width", 0))), int(fs.get("h", fs.get("height", 0))))

	var frames := SpriteFrames.new()
	var ok: bool = CharacterAnimationBuilder.add_spritesheet_animation(
		frames, &"default", sheet, columns, rows, frame_count, fps, loop, cell_size
	)
	return frames if ok else null
