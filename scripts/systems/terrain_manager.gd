class_name TerrainManager
extends Node2D

## Modular Dynamic 2D Terrain Manager.
## Supports TileMapLayer (ground, path, stream_bank, cliff) combined with free-placed
## arbitrary-size HD modular WorldObjects (never restricted to visible square tiles).
## Maintains LEGACY_FALLBACK mode for OnsenMap during incremental migration to Phase 2.5.2.

signal terrain_mode_changed(new_mode: TerrainMode)
signal world_object_placed(world_object: WorldObject)
signal world_object_removed(instance_id: String)

enum TerrainMode {
	LEGACY_FALLBACK,
	MODULAR_DYNAMIC,
	HYBRID,
}

@export var terrain_mode: TerrainMode = TerrainMode.LEGACY_FALLBACK:
	set(value):
		terrain_mode = value
		_sync_mode_visibility()
		terrain_mode_changed.emit(terrain_mode)

var object_registry: WorldObjectRegistry = WorldObjectRegistry.new()

# Dedicated TileMapLayer containers for modular terrain artwork (Phase 2.5.2).
var ground_tilemap: TileMapLayer = null
var path_tilemap: TileMapLayer = null
var bank_tilemap: TileMapLayer = null
var cliff_tilemap: TileMapLayer = null

var _asset_registry: AssetRegistry = null
var _legacy_map_node: Node2D = null
var _terrain_layer: WorldLayer = null
var _water_layer: WorldLayer = null
var _ground_details_layer: WorldLayer = null
var _entities_root: Node2D = null

var _collision_manager: CollisionManager = null
var _nav_manager: WorldNavigationManager = null
var _wind_manager: Node = null
var _lighting_manager: Node = null

var _placed_objects: Dictionary = {}
var _next_obj_seq: int = 1


func setup(
	asset_registry: AssetRegistry,
	legacy_map_node: Node2D,
	terrain_layer: WorldLayer,
	water_layer: WorldLayer,
	ground_details_layer: WorldLayer,
	entities_root: Node2D,
	collision_manager: CollisionManager,
	nav_manager: WorldNavigationManager,
	wind_manager: Node = null,
	lighting_manager: Node = null
) -> void:
	_asset_registry = asset_registry
	_legacy_map_node = legacy_map_node
	_terrain_layer = terrain_layer
	_water_layer = water_layer
	_ground_details_layer = ground_details_layer
	_entities_root = entities_root
	_collision_manager = collision_manager
	_nav_manager = nav_manager
	_wind_manager = wind_manager
	_lighting_manager = lighting_manager

	object_registry.load_from_json()
	_ensure_tilemap_layers()
	_sync_mode_visibility()


func place_world_object(object_id: String, world_position: Vector2) -> WorldObject:
	var instance_id: String = "wobj_%04d" % _next_obj_seq
	_next_obj_seq += 1

	var obj: WorldObject = object_registry.instantiate_object(
		object_id, instance_id, world_position, _asset_registry
	)
	if obj == null:
		return null

	var parent_layer: Node2D = _resolve_parent_layer(obj.object_data)
	if parent_layer == null:
		obj.free()
		return null

	parent_layer.add_child(obj)
	_placed_objects[instance_id] = obj

	if _collision_manager != null:
		_collision_manager.register_world_object(obj)
	if _nav_manager != null:
		_nav_manager.register_world_object_obstacle(obj)
	if _wind_manager != null and obj.object_data.is_wind_affected() and _wind_manager.has_method("register_world_object"):
		_wind_manager.call("register_world_object", obj)
	if _lighting_manager != null and obj.object_data.has_light_occluder() and _lighting_manager.has_method("register_occluder_object"):
		_lighting_manager.call("register_occluder_object", obj)

	world_object_placed.emit(obj)
	return obj


func remove_world_object(instance_id: String) -> bool:
	if not _placed_objects.has(instance_id):
		return false

	var obj: WorldObject = _placed_objects[instance_id] as WorldObject
	_placed_objects.erase(instance_id)

	if _collision_manager != null:
		_collision_manager.unregister_obstacle(instance_id)
	if _nav_manager != null:
		_nav_manager.unregister_world_object_obstacle(instance_id)
	if _wind_manager != null and _wind_manager.has_method("unregister_world_object"):
		_wind_manager.call("unregister_world_object", instance_id)
	if _lighting_manager != null and _lighting_manager.has_method("unregister_occluder_object"):
		_lighting_manager.call("unregister_occluder_object", instance_id)

	if obj != null and is_instance_valid(obj):
		obj.queue_free()

	world_object_removed.emit(instance_id)
	return true


func get_placed_object(instance_id: String) -> WorldObject:
	return _placed_objects.get(instance_id, null) as WorldObject


func get_placed_object_count() -> int:
	return _placed_objects.size()


func _ensure_tilemap_layers() -> void:
	if _terrain_layer != null and ground_tilemap == null:
		ground_tilemap = _create_tilemap_layer("GroundTileMapLayer", _terrain_layer)
		path_tilemap = _create_tilemap_layer("PathTileMapLayer", _terrain_layer)
		cliff_tilemap = _create_tilemap_layer("CliffTileMapLayer", _terrain_layer)
	if _water_layer != null and bank_tilemap == null:
		bank_tilemap = _create_tilemap_layer("StreamBankTileMapLayer", _water_layer)


func _create_tilemap_layer(layer_name: String, parent_node: Node2D) -> TileMapLayer:
	var existing: TileMapLayer = parent_node.get_node_or_null(layer_name) as TileMapLayer
	if existing != null:
		return existing
	var layer := TileMapLayer.new()
	layer.name = layer_name
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	parent_node.add_child(layer)
	return layer


func _resolve_parent_layer(data: WorldObjectData) -> Node2D:
	if data == null:
		return _entities_root
	match data.category:
		"terrain_module", "cliff":
			return _terrain_layer
		"path":
			return _ground_details_layer
		"water_body", "stream_bank":
			return _water_layer
		_:
			return _entities_root


func _sync_mode_visibility() -> void:
	var show_legacy: bool = (terrain_mode == TerrainMode.LEGACY_FALLBACK or terrain_mode == TerrainMode.HYBRID)
	var show_modular: bool = (terrain_mode == TerrainMode.MODULAR_DYNAMIC or terrain_mode == TerrainMode.HYBRID)

	if _legacy_map_node != null and is_instance_valid(_legacy_map_node):
		_legacy_map_node.visible = show_legacy

	for tm: TileMapLayer in [ground_tilemap, path_tilemap, bank_tilemap, cliff_tilemap]:
		if tm != null and is_instance_valid(tm):
			tm.visible = show_modular
