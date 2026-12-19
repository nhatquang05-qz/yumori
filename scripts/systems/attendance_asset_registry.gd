class_name AttendanceAssetRegistry
extends RefCounted

## Typed preload registry for all 12 Concept A2 Attendance PNGs (D5.5.3).
## Falls back cleanly to ShopAssetRegistry for reward_gold, reward_hearts, reward_gems, and ticket icons.

const TEX_CALENDAR: Texture2D = preload("res://assets/attendance/calendar.png")
const TEX_CLAIMED: Texture2D = preload("res://assets/attendance/claimed.png")
const TEX_LOCK: Texture2D = preload("res://assets/attendance/lock.png")
const TEX_TODAY: Texture2D = preload("res://assets/attendance/today.png")
const TEX_GIFT_07: Texture2D = preload("res://assets/attendance/gift_07.png")
const TEX_GIFT_14: Texture2D = preload("res://assets/attendance/gift_14.png")
const TEX_GIFT_21: Texture2D = preload("res://assets/attendance/gift_21.png")
const TEX_GIFT_28: Texture2D = preload("res://assets/attendance/gift_28.png")
const TEX_CHEST_30: Texture2D = preload("res://assets/attendance/chest_30.png")
const TEX_CHEST_OPEN: Texture2D = preload("res://assets/attendance/chest_open.png")
const TEX_STAMP: Texture2D = preload("res://assets/attendance/stamp.png")
const TEX_MASCOT: Texture2D = preload("res://assets/attendance/mascot.png")

const TEXTURE_MAP: Dictionary = {
	"calendar": TEX_CALENDAR,
	"claimed": TEX_CLAIMED,
	"lock": TEX_LOCK,
	"today": TEX_TODAY,
	"gift_07": TEX_GIFT_07,
	"gift_14": TEX_GIFT_14,
	"gift_21": TEX_GIFT_21,
	"gift_28": TEX_GIFT_28,
	"chest_30": TEX_CHEST_30,
	"chest_open": TEX_CHEST_OPEN,
	"stamp": TEX_STAMP,
	"mascot": TEX_MASCOT,
}


static func get_texture(icon_id: String, fallback_path: String = "") -> Texture2D:
	if TEXTURE_MAP.has(icon_id):
		return TEXTURE_MAP[icon_id] as Texture2D
	var shop_tex: Texture2D = ShopAssetRegistry.get_texture(icon_id)
	if shop_tex != null:
		return shop_tex
	if not fallback_path.is_empty() and ResourceLoader.exists(fallback_path):
		return load(fallback_path) as Texture2D
	return null


static func get_all_attendance_ids() -> PackedStringArray:
	var out: PackedStringArray = []
	for k: Variant in TEXTURE_MAP.keys():
		out.append(str(k))
	return out
