class_name CharacterAnimationBuilder
extends RefCounted

## Standardized character animation builder for Yumori.
## Supports real frame-based SpriteFrames from sprite sheets (AtlasTexture) or frame lists.
## Never simulates motion by stretching or squashing static images.

const STANDARD_STATES: PackedStringArray = [
	"idle",
	"walk",
	"sit",
	"bath",
	"eat",
	"sleep",
	"happy",
]

const STANDARD_DIRECTIONS: PackedStringArray = [
	"south",
	"north",
	"east",
	"west",
	"south_east",
	"south_west",
	"north_east",
	"north_west",
]


static func is_standard_state(state: String) -> bool:
	return STANDARD_STATES.has(state)


static func is_standard_direction(direction: String) -> bool:
	return direction.is_empty() or STANDARD_DIRECTIONS.has(direction)


static func format_animation_name(state: String, direction: String = "") -> StringName:
	if direction.is_empty():
		return StringName(state)
	return StringName("%s_%s" % [state, direction])


static func add_spritesheet_animation(
	frames: SpriteFrames,
	anim_name: StringName,
	sheet_texture: Texture2D,
	columns: int,
	rows: int,
	frame_count: int,
	fps: float = 8.0,
	loop: bool = true,
	frame_size: Vector2i = Vector2i.ZERO
) -> bool:
	if frames == null or sheet_texture == null:
		return false
	if columns <= 0 or rows <= 0 or frame_count <= 0 or frame_count > columns * rows or fps <= 0.0:
		push_warning("CharacterAnimationBuilder: Invalid spritesheet parameters for '%s'." % String(anim_name))
		return false

	var tex_size: Vector2i = Vector2i(sheet_texture.get_size())
	var cell_size: Vector2i = frame_size
	if cell_size.x <= 0 or cell_size.y <= 0:
		cell_size = Vector2i(int(tex_size.x / columns), int(tex_size.y / rows))

	if cell_size.x <= 0 or cell_size.y <= 0:
		return false
	if cell_size.x * columns > tex_size.x or cell_size.y * rows > tex_size.y:
		push_warning("CharacterAnimationBuilder: Spritesheet bounds exceeded for '%s'." % String(anim_name))
		return false

	if frames.has_animation(anim_name):
		frames.clear(anim_name)
	else:
		frames.add_animation(anim_name)

	frames.set_animation_speed(anim_name, fps)
	frames.set_animation_loop(anim_name, loop)

	for i: int in range(frame_count):
		var col: int = i % columns
		var row: int = int(i / columns)
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet_texture
		atlas.region = Rect2(col * cell_size.x, row * cell_size.y, cell_size.x, cell_size.y)
		atlas.filter_clip = true
		frames.add_frame(anim_name, atlas)

	return true


static func add_frame_list_animation(
	frames: SpriteFrames,
	anim_name: StringName,
	frame_textures: Array[Texture2D],
	fps: float = 8.0,
	loop: bool = true
) -> bool:
	if frames == null or frame_textures.is_empty() or fps <= 0.0:
		return false

	if frames.has_animation(anim_name):
		frames.clear(anim_name)
	else:
		frames.add_animation(anim_name)

	frames.set_animation_speed(anim_name, fps)
	frames.set_animation_loop(anim_name, loop)

	var added: int = 0
	for tex: Texture2D in frame_textures:
		if tex != null:
			frames.add_frame(anim_name, tex)
			added += 1
	return added > 0


static func build_from_asset_entry(
	entry: AssetEntry,
	sheet_texture: Texture2D,
	target_frames: SpriteFrames = null
) -> SpriteFrames:
	if entry == null or entry.animation.is_empty() or sheet_texture == null:
		return target_frames

	var anim_meta: Dictionary = entry.animation
	var state: String = str(anim_meta.get("state", "idle"))
	var direction: String = str(anim_meta.get("direction", ""))
	var anim_name: StringName = format_animation_name(state, direction)
	var columns: int = int(anim_meta.get("columns", 1))
	var rows: int = int(anim_meta.get("rows", 1))
	var frame_count: int = int(anim_meta.get("frame_count", columns * rows))
	var fps: float = float(anim_meta.get("fps", 8.0))
	var loop: bool = bool(anim_meta.get("loop", true))

	var cell_size := Vector2i.ZERO
	if anim_meta.has("frame_size") and anim_meta["frame_size"] is Dictionary:
		var fs: Dictionary = anim_meta["frame_size"]
		cell_size = Vector2i(int(fs.get("w", fs.get("width", 0))), int(fs.get("h", fs.get("height", 0))))

	var frames: SpriteFrames = target_frames if target_frames != null else SpriteFrames.new()
	if frames.has_animation(&"default") and frames.get_frame_count(&"default") == 0:
		frames.remove_animation(&"default")

	var ok: bool = add_spritesheet_animation(
		frames, anim_name, sheet_texture, columns, rows, frame_count, fps, loop, cell_size
	)
	return frames if ok else target_frames


static func apply_to_animated_sprite(
	anim_sprite: AnimatedSprite2D,
	frames: SpriteFrames,
	entry: AssetEntry,
	reference_animation: StringName = &"idle"
) -> void:
	if anim_sprite == null or frames == null:
		return
	var foot_margin: float = entry.foot_margin_px if entry != null else 0.0
	AssetAnchorHelper.configure_animated_sprite_foot_anchor(anim_sprite, frames, reference_animation, foot_margin)
	anim_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if entry != null:
		anim_sprite.scale = entry.scale
