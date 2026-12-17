class_name AssetAnchorHelper
extends RefCounted

## Utilities for standardizing foot-anchor alignment on high-res transparent PNGs,
## building sprites, and AnimatedSprite2D characters using SpriteFrames.
## Convention: parent Node2D position (0, 0) equals ground-contact bottom-center.


static func configure_sprite_foot_anchor(
	sprite: Sprite2D,
	texture: Texture2D,
	foot_margin_px: float = 0.0
) -> void:
	if sprite == null:
		return
	sprite.texture = texture
	sprite.centered = false
	if texture == null:
		sprite.offset = Vector2.ZERO
		return
	var tex_size: Vector2 = texture.get_size()
	sprite.offset = Vector2(-tex_size.x * 0.5, -tex_size.y + foot_margin_px)


static func configure_animated_sprite_foot_anchor(
	anim_sprite: AnimatedSprite2D,
	frames: SpriteFrames,
	reference_animation: StringName = &"idle",
	foot_margin_px: float = 0.0
) -> void:
	if anim_sprite == null:
		return
	anim_sprite.sprite_frames = frames
	anim_sprite.centered = false
	anim_sprite.offset = Vector2.ZERO

	if frames == null:
		return

	var target_anim: StringName = reference_animation
	if not frames.has_animation(target_anim):
		var names: PackedStringArray = frames.get_animation_names()
		if names.is_empty():
			return
		target_anim = StringName(names[0])

	if frames.get_frame_count(target_anim) <= 0:
		return

	var frame_tex: Texture2D = frames.get_frame_texture(target_anim, 0)
	if frame_tex == null:
		return
	var tex_size: Vector2 = frame_tex.get_size()
	anim_sprite.offset = Vector2(-tex_size.x * 0.5, -tex_size.y + foot_margin_px)


static func create_character_sprite(
	frames: SpriteFrames = null,
	reference_animation: StringName = &"idle",
	foot_margin_px: float = 0.0
) -> AnimatedSprite2D:
	var anim_sprite := AnimatedSprite2D.new()
	anim_sprite.name = "CharacterSprite"
	configure_animated_sprite_foot_anchor(anim_sprite, frames, reference_animation, foot_margin_px)
	return anim_sprite
