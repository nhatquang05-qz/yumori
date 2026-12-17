class_name WorldVisualLoader
extends RefCounted

## Data-driven world visual assembler for Yumori.
## Populates BackgroundLayer, TerrainLayer, WaterLayer, GroundDetailsLayer,
## WorldRoot/Entities (Y-sorted decorations), unlocked BuildingSlots, and ForegroundLayer
## from data/world_props.json. Effects are owned exclusively by EnvironmentManager to prevent duplicates.

const DEFAULT_PROPS_PATH: String = "res://data/world_props.json"


static func load_world_visuals(
	registry: AssetRegistry,
	background_layer: WorldLayer,
	terrain_layer: WorldLayer,
	water_layer: WorldLayer,
	ground_details_layer: WorldLayer,
	entities_root: Node2D,
	slot_manager: BuildingSlotManager,
	foreground_layer: WorldLayer,
	props_path: String = DEFAULT_PROPS_PATH
) -> bool:
	if registry == null or not FileAccess.file_exists(props_path):
		return false

	var file: FileAccess = FileAccess.open(props_path, FileAccess.READ)
	if file == null:
		return false
	var text: String = file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		push_warning("WorldVisualLoader: Invalid JSON in %s" % props_path)
		return false

	var config: Dictionary = json.data as Dictionary

	_populate_world_layer(registry, background_layer, config.get("background", []))
	_populate_world_layer(registry, terrain_layer, config.get("terrain", []))
	_populate_world_layer(registry, water_layer, config.get("water", []))
	_populate_world_layer(registry, ground_details_layer, config.get("ground_details", []))
	_populate_decorations(registry, entities_root, config.get("decorations", []))
	_populate_unlocked_buildings(registry, slot_manager, config.get("building_display", {}))
	_populate_world_layer(registry, foreground_layer, config.get("foreground", []))
	return true


static func _populate_world_layer(registry: AssetRegistry, layer: WorldLayer, items: Variant) -> void:
	if layer == null or not (items is Array):
		return
	for idx: int in range((items as Array).size()):
		var item: Variant = (items as Array)[idx]
		if not (item is Dictionary):
			continue
		var d: Dictionary = item as Dictionary
		var asset_id: String = str(d.get("id", ""))
		var entry: AssetEntry = registry.get_entry(asset_id)
		if entry == null:
			continue
		var tex: Texture2D = registry.load_texture(asset_id)
		if tex == null:
			continue

		var layer_name: String = str(d.get("name", "%s_%d" % [asset_id, idx]))
		var pos := Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0)))
		var use_foot: bool = bool(d.get("foot_anchored", entry.is_foot_anchored()))
		var sprite: Sprite2D = layer.set_layer_texture(
			layer_name, tex, pos, entry.layer_order, use_foot, entry.foot_margin_px
		)
		if sprite != null:
			_apply_display_scale(sprite, entry, tex, float(d.get("display_width", 0.0)))
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


static func _populate_decorations(registry: AssetRegistry, entities_root: Node2D, items: Variant) -> void:
	if entities_root == null or not (items is Array):
		return
	for idx: int in range((items as Array).size()):
		var item: Variant = (items as Array)[idx]
		if not (item is Dictionary):
			continue
		var d: Dictionary = item as Dictionary
		var asset_id: String = str(d.get("id", ""))
		var entry: AssetEntry = registry.get_entry(asset_id)
		if entry == null:
			continue
		var tex: Texture2D = registry.load_texture(asset_id)
		if tex == null:
			continue

		var prop_name: String = str(d.get("name", "%s_%d" % [asset_id, idx]))
		var anchor_node: Node2D = entities_root.get_node_or_null(prop_name) as Node2D
		if anchor_node == null:
			anchor_node = Node2D.new()
			anchor_node.name = prop_name
			entities_root.add_child(anchor_node)
		anchor_node.position = Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0)))

		var sprite: Sprite2D = anchor_node.get_node_or_null("Sprite") as Sprite2D
		if sprite == null:
			sprite = Sprite2D.new()
			sprite.name = "Sprite"
			anchor_node.add_child(sprite)

		AssetAnchorHelper.configure_sprite_foot_anchor(sprite, tex, entry.foot_margin_px)
		_apply_display_scale(sprite, entry, tex, float(d.get("display_width", 0.0)))
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


static func _populate_unlocked_buildings(
	registry: AssetRegistry,
	slot_manager: BuildingSlotManager,
	display_cfg: Variant
) -> void:
	if slot_manager == null:
		return

	var cfg: Dictionary = display_cfg as Dictionary if display_cfg is Dictionary else {}
	var default_width: float = float(cfg.get("default_width", 360.0))
	var default_level: int = int(cfg.get("default_level", 1))
	var overrides: Dictionary = cfg.get("overrides", {}) as Dictionary

	for slot: BuildingSlot in slot_manager.get_all_slots():
		if not slot.is_unlocked():
			continue
		var slot_id: String = slot.get_slot_id()
		var ov: Dictionary = overrides.get(slot_id, {}) as Dictionary
		var width: float = float(ov.get("display_width", default_width))
		var vis_offset := Vector2(
			float(ov.get("visual_offset_x", 0.0)),
			float(ov.get("visual_offset_y", 0.0))
		)
		registry.apply_to_building_slot(slot_manager, slot_id, default_level, width, vis_offset)


static func _apply_display_scale(
	sprite: Sprite2D,
	entry: AssetEntry,
	tex: Texture2D,
	display_width: float
) -> void:
	if display_width > 0.0 and tex.get_width() > 0:
		var s: float = display_width / float(tex.get_width())
		sprite.scale = Vector2(s, s)
	else:
		sprite.scale = entry.scale
