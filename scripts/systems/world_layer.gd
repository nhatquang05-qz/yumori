class_name WorldLayer
extends Node2D

## Generic container for multi-layer world artwork (transparent high-res PNGs,
## background slices, terrain, water, foreground, or ambient effect nodes).

var _named_sprites: Dictionary = {}


func set_layer_texture(
	layer_name: String,
	texture: Texture2D,
	local_offset: Vector2 = Vector2.ZERO,
	layer_z_index: int = 0,
	use_foot_anchor: bool = false,
	foot_margin_px: float = 0.0
) -> Sprite2D:
	if layer_name.is_empty():
		return null

	var sprite: Sprite2D = _named_sprites.get(layer_name, null) as Sprite2D
	if sprite == null or not is_instance_valid(sprite):
		sprite = Sprite2D.new()
		sprite.name = layer_name
		add_child(sprite)
		_named_sprites[layer_name] = sprite

	sprite.position = local_offset
	sprite.z_index = layer_z_index

	if use_foot_anchor:
		AssetAnchorHelper.configure_sprite_foot_anchor(sprite, texture, foot_margin_px)
	else:
		sprite.centered = true
		sprite.offset = Vector2.ZERO
		sprite.texture = texture

	return sprite


func get_layer_sprite(layer_name: String) -> Sprite2D:
	var sprite: Variant = _named_sprites.get(layer_name, null)
	if sprite is Sprite2D and is_instance_valid(sprite):
		return sprite as Sprite2D
	return null


func remove_layer_sprite(layer_name: String) -> void:
	var sprite: Sprite2D = get_layer_sprite(layer_name)
	if sprite != null:
		sprite.queue_free()
	_named_sprites.erase(layer_name)
