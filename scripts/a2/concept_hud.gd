extends "res://yumori_ui/hud.gd"

# All HUD images, including collection sheets, decor thumbnails and level previews,
# pass through this lookup. An undelivered illustration leaves its slot empty.
const ICONS := {
	"avatar": "blank", "capybara": "portrait", "ui_coin": "coin", "ui_gem": "gem",
	"ui_settings": "settings", "ui_gift": "gift", "ui_trophy": "trophy", "ui_leaf": "leaf",
	"ui_hammer": "build", "ui_friends": "team", "ui_collection": "journal",
	"ui_quest": "scroll", "ui_map": "map",
}

# Solid UI surfaces keep labels readable while the illustrated nine-patches are pending.
func _skin(parent: Control, key: String, x: float, y: float, w: float, h: float) -> Control:
	if key == "avatar":
		return super._skin(parent, key, x, y, w, h)
	var panel := ColorRect.new()
	var colors := {"bar": "855337", "green": "c2d496", "gold": "ffd692", "plank": "8b5034", "rose": "e6957e", "paper": "fff5dc"}
	panel.color = Color(colors.get(key, "f9e7c6"))
	return _put(parent, panel, x, y, w, h)


func _load_tex(path: String) -> Texture2D:
	if path.get_base_dir() != ART.trim_suffix("/"):
		return null
	var key := path.get_file().get_basename()
	if key in ["ryokan", "bathhouse", "reception"]:
		return ConceptArt.texture("village/" + key)
	if ICONS.has(key):
		return ConceptArt.texture("ui/" + str(ICONS[key]))
	return null


func _icon(parent: Control, key: String, x: float, y: float, w: float, h: float) -> TextureRect:
	if key == "capybara" and parent == canvas:
		var portrait := TextureRect.new()
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.texture = ConceptArt.texture("ui/portrait")
		_put(parent, portrait, x, y, w, h)
		return portrait
	if key == "bear" and (parent == canvas or page == 8):
		var guide := TextureRect.new()
		guide.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		var pose := AtlasTexture.new()
		pose.atlas = ConceptArt.texture("animals/chr_bear_walk")
		pose.region = Rect2(256, 0, 256, 256)
		guide.texture = pose
		_put(parent, guide, x, y, w, h)
		return guide
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if not PETS.has(key):
		var id := "ui_" + key if ICONS.has("ui_" + key) else key
		icon.texture = _load_tex(ART + id + ".png")
	_put(parent, icon, x, y, w, h)
	return icon
