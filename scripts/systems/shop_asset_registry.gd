class_name ShopAssetRegistry
extends RefCounted

## Typed preload registry for all 25 Tanuki Shop PNG assets (D5.4.2).
## Preloaded directly in GDScript so Android APK exports never depend on external JSON paths.
## Note: "ticket_heart_6h" is registered as a reserve asset and excluded from the sellable ticket catalog.

const TEX_TICKET_GOLD_15M: Texture2D = preload("res://assets/shop/ticket_gold_15m.png")
const TEX_TICKET_GOLD_1H: Texture2D = preload("res://assets/shop/ticket_gold_1h.png")
const TEX_TICKET_GOLD_3H: Texture2D = preload("res://assets/shop/ticket_gold_3h.png")
const TEX_TICKET_GOLD_6H: Texture2D = preload("res://assets/shop/ticket_gold_6h.png")
const TEX_TICKET_HEART_15M: Texture2D = preload("res://assets/shop/ticket_heart_15m.png")
const TEX_TICKET_HEART_1H: Texture2D = preload("res://assets/shop/ticket_heart_1h.png")
const TEX_TICKET_HEART_3H: Texture2D = preload("res://assets/shop/ticket_heart_3h.png")
const TEX_TICKET_HEART_6H: Texture2D = preload("res://assets/shop/ticket_heart_6h.png")
const TEX_REWARD_GOLD: Texture2D = preload("res://assets/shop/reward_gold.png")
const TEX_REWARD_HEARTS: Texture2D = preload("res://assets/shop/reward_hearts.png")
const TEX_REWARD_GEMS: Texture2D = preload("res://assets/shop/reward_gems.png")
const TEX_GIFT_FREE: Texture2D = preload("res://assets/shop/gift_free.png")
const TEX_BUFF_TEA: Texture2D = preload("res://assets/shop/buff_tea.png")
const TEX_BUFF_SAKURA: Texture2D = preload("res://assets/shop/buff_sakura.png")
const TEX_BUFF_FESTIVAL: Texture2D = preload("res://assets/shop/buff_festival.png")
const TEX_CHEST_STARTER: Texture2D = preload("res://assets/shop/chest_starter.png")
const TEX_MERCHANT_TANUKI: Texture2D = preload("res://assets/shop/merchant_tanuki.png")
const TEX_SHOP_STALL: Texture2D = preload("res://assets/shop/shop_stall.png")
const TEX_SHOP_BAG: Texture2D = preload("res://assets/shop/shop_bag.png")
const TEX_TAB_GIFTS: Texture2D = preload("res://assets/shop/tab_gifts.png")
const TEX_TAB_TICKETS: Texture2D = preload("res://assets/shop/tab_tickets.png")
const TEX_TAB_OFFERS: Texture2D = preload("res://assets/shop/tab_offers.png")
const TEX_TAB_INVENTORY: Texture2D = preload("res://assets/shop/tab_inventory.png")
const TEX_ACTION_VIDEO: Texture2D = preload("res://assets/shop/action_video.png")
const TEX_COOLDOWN_CLOCK: Texture2D = preload("res://assets/shop/cooldown_clock.png")

const ASSET_MAP: Dictionary = {
	"ticket_gold_15m": TEX_TICKET_GOLD_15M,
	"ticket_gold_1h": TEX_TICKET_GOLD_1H,
	"ticket_gold_3h": TEX_TICKET_GOLD_3H,
	"ticket_gold_6h": TEX_TICKET_GOLD_6H,
	"ticket_heart_15m": TEX_TICKET_HEART_15M,
	"ticket_heart_1h": TEX_TICKET_HEART_1H,
	"ticket_heart_3h": TEX_TICKET_HEART_3H,
	"ticket_heart_6h": TEX_TICKET_HEART_6H,
	"reward_gold": TEX_REWARD_GOLD,
	"reward_hearts": TEX_REWARD_HEARTS,
	"reward_gems": TEX_REWARD_GEMS,
	"gift_free": TEX_GIFT_FREE,
	"buff_tea": TEX_BUFF_TEA,
	"buff_sakura": TEX_BUFF_SAKURA,
	"buff_festival": TEX_BUFF_FESTIVAL,
	"chest_starter": TEX_CHEST_STARTER,
	"merchant_tanuki": TEX_MERCHANT_TANUKI,
	"shop_stall": TEX_SHOP_STALL,
	"shop_bag": TEX_SHOP_BAG,
	"tab_gifts": TEX_TAB_GIFTS,
	"tab_tickets": TEX_TAB_TICKETS,
	"tab_offers": TEX_TAB_OFFERS,
	"tab_inventory": TEX_TAB_INVENTORY,
	"action_video": TEX_ACTION_VIDEO,
	"cooldown_clock": TEX_COOLDOWN_CLOCK,
}


static func get_texture(asset_id: String) -> Texture2D:
	return ASSET_MAP.get(asset_id, null) as Texture2D


static func has_asset(asset_id: String) -> bool:
	return ASSET_MAP.has(asset_id) and ASSET_MAP[asset_id] != null


static func get_all_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for k: Variant in ASSET_MAP.keys():
		out.append(str(k))
	return out
