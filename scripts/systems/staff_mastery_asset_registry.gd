class_name StaffMasteryAssetRegistry
extends RefCounted

## Typed preload registry for all 15 Concept A2 Staff Mastery PNGs (D5.5.2).
## Guarantees Godot Android APK export bundles every badge, rank medal, heart, and lock icon.

const TEX_ROLE_BELL: Texture2D = preload("res://assets/staff_mastery/role_bell.png")
const TEX_ROLE_MATCHA: Texture2D = preload("res://assets/staff_mastery/role_matcha.png")
const TEX_ROLE_RAMEN: Texture2D = preload("res://assets/staff_mastery/role_ramen.png")
const TEX_ROLE_BEDDING: Texture2D = preload("res://assets/staff_mastery/role_bedding.png")
const TEX_ROLE_STONES: Texture2D = preload("res://assets/staff_mastery/role_stones.png")
const TEX_ROLE_SAKURA_BAG: Texture2D = preload("res://assets/staff_mastery/role_sakura_bag.png")
const TEX_ROLE_WATERWHEEL: Texture2D = preload("res://assets/staff_mastery/role_waterwheel.png")

const TEX_RANK_01_SPROUT: Texture2D = preload("res://assets/staff_mastery/rank_01_sprout.png")
const TEX_RANK_02_BAMBOO: Texture2D = preload("res://assets/staff_mastery/rank_02_bamboo.png")
const TEX_RANK_03_SAKURA: Texture2D = preload("res://assets/staff_mastery/rank_03_sakura.png")
const TEX_RANK_04_WAVE: Texture2D = preload("res://assets/staff_mastery/rank_04_wave.png")
const TEX_RANK_05_CRANE: Texture2D = preload("res://assets/staff_mastery/rank_05_crane.png")
const TEX_RANK_06_SUN: Texture2D = preload("res://assets/staff_mastery/rank_06_sun.png")

const TEX_UI_HEART: Texture2D = preload("res://assets/staff_mastery/ui_heart.png")
const TEX_UI_KEYS: Texture2D = preload("res://assets/staff_mastery/ui_keys.png")

const TEXTURE_MAP: Dictionary = {
	"role_bell": TEX_ROLE_BELL,
	"role_matcha": TEX_ROLE_MATCHA,
	"role_ramen": TEX_ROLE_RAMEN,
	"role_bedding": TEX_ROLE_BEDDING,
	"role_stones": TEX_ROLE_STONES,
	"role_sakura_bag": TEX_ROLE_SAKURA_BAG,
	"role_waterwheel": TEX_ROLE_WATERWHEEL,
	"rank_01_sprout": TEX_RANK_01_SPROUT,
	"rank_02_bamboo": TEX_RANK_02_BAMBOO,
	"rank_03_sakura": TEX_RANK_03_SAKURA,
	"rank_04_wave": TEX_RANK_04_WAVE,
	"rank_05_crane": TEX_RANK_05_CRANE,
	"rank_06_sun": TEX_RANK_06_SUN,
	"ui_heart": TEX_UI_HEART,
	"ui_keys": TEX_UI_KEYS,
}


static func get_texture(icon_id: String, fallback_path: String = "") -> Texture2D:
	if TEXTURE_MAP.has(icon_id):
		return TEXTURE_MAP[icon_id] as Texture2D
	if not fallback_path.is_empty() and ResourceLoader.exists(fallback_path):
		return load(fallback_path) as Texture2D
	return null


static func get_all_ids() -> PackedStringArray:
	var out: PackedStringArray = []
	for k: Variant in TEXTURE_MAP.keys():
		out.append(str(k))
	return out
