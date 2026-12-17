class_name UINinePatchHelper
extends RefCounted

## Helper for configuring UI NinePatchRect controls from AssetEntry metadata.
## Preserves crisp corners/edges across varied Android portrait aspect ratios.


static func configure_nine_patch(
	node: NinePatchRect,
	entry: AssetEntry,
	texture: Texture2D
) -> NinePatchRect:
	if node == null:
		return null

	node.texture = texture
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	node.draw_center = true
	node.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_STRETCH
	node.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_STRETCH

	if entry != null and not entry.nine_patch_margins.is_empty():
		var m: Dictionary = entry.nine_patch_margins
		node.patch_margin_left = maxi(0, int(m.get("left", 0)))
		node.patch_margin_top = maxi(0, int(m.get("top", 0)))
		node.patch_margin_right = maxi(0, int(m.get("right", 0)))
		node.patch_margin_bottom = maxi(0, int(m.get("bottom", 0)))

	return node


static func create_nine_patch(entry: AssetEntry, texture: Texture2D) -> NinePatchRect:
	var rect := NinePatchRect.new()
	if entry != null and not entry.id.is_empty():
		rect.name = entry.id
	return configure_nine_patch(rect, entry, texture)
