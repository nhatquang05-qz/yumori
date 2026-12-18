class_name ShopViewModel
extends RefCounted

## Decoupled presentation ViewModel builder for Tiệm Tạp Hóa Tanuki (D5.4.2 + D5.4.3 + D5.4.3.1).
## - Exposes typed transaction kinds ("ad", "gem_buy", "free", "use", "coming_soon"),
##   explicit price_gems, can_afford, resource_type, cooldown_seconds, and quantity.
## - Never hardcodes ticket prices in HUD or parses prices from display strings.
## - Never includes "ticket_heart_6h" in the sellable ticket catalog (reserve asset only).
## - Gifts & Offers remain disabled ("Sắp có") until D5.4.4 / D5.4.5 backend integration.

const TAB_DEFS: Array[Dictionary] = [
	{"id": "gifts", "label": "Quà tặng", "icon_id": "tab_gifts"},
	{"id": "tickets", "label": "Vé", "icon_id": "tab_tickets"},
	{"id": "offers", "label": "Ưu đãi", "icon_id": "tab_offers"},
	{"id": "inventory", "label": "Túi đồ", "icon_id": "tab_inventory"},
]


static func get_shop_backend(root: Node) -> Node:
	if root == null:
		return null
	return root.get_node_or_null("ShopManager")


static func is_shop_accessible(root: Node, is_demo: bool = false, force_preview: bool = false) -> bool:
	if get_shop_backend(root) != null:
		return true
	return is_demo or force_preview or OS.is_debug_build()


static func build(root: Node, is_demo: bool = false) -> Dictionary:
	var sm: Node = get_shop_backend(root)
	var backend_ready: bool = (sm != null and sm.has_method("get_sellable_tickets"))

	var ips_bn: BigNumber = BigNumber.zero()
	var cur_gems: int = 0
	var econ: Node = root.get_node_or_null("EconomyManager") if root != null else null
	if econ != null:
		if econ.has_method("get_income_per_second_bn"):
			var raw_ips: Variant = econ.call("get_income_per_second_bn")
			if raw_ips is BigNumber:
				ips_bn = raw_ips as BigNumber
		if econ.has_method("get_balance"):
			cur_gems = int(econ.call("get_balance", "gems"))

	var gold_15m_str: String = _estimate_gold_label(ips_bn, 900)
	var gold_1h_str: String = _estimate_gold_label(ips_bn, 3600)

	# 1. Gifts tab (D5.4.4/D5.4.5 — voluntary ad rows use circular Play artwork dimmed + "Sắp có" in content)
	var gifts: Array[Dictionary] = [
		{
			"id": "gift_daily_free",
			"icon_id": "gift_free",
			"title": "Quà miễn phí mỗi ngày",
			"subtitle": "Gói quà tri ân hằng ngày từ chủ tiệm Tanuki",
			"value_text": "Nhận miễn phí mỗi ngày",
			"resource_type": "buff",
			"tx_kind": "coming_soon",
			"coming_soon": true,
			"action_label": "Sắp có",
			"action_type": "claim_gift",
			"uses_video": false,
			"cooldown_seconds": 0,
			"enabled": false,
		},
		{
			"id": "gift_video_gold",
			"icon_id": "reward_gold",
			"title": "Giỏ xu thưởng",
			"subtitle": "Xem quảng cáo để nhận",
			"value_text": "+%s" % gold_15m_str if not gold_15m_str.is_empty() else "Quà xu theo thu nhập hiện tại",
			"resource_type": "coins",
			"tx_kind": "ad",
			"coming_soon": true,
			"action_label": "Sắp có",
			"action_type": "watch_video_reward",
			"uses_video": true,
			"cooldown_seconds": 0,
			"enabled": false,
		},
		{
			"id": "gift_video_hearts",
			"icon_id": "reward_hearts",
			"title": "Bát tim ấm áp",
			"subtitle": "Xem quảng cáo để nhận",
			"value_text": "Thưởng tim trực tiếp",
			"resource_type": "hearts",
			"tx_kind": "ad",
			"coming_soon": true,
			"action_label": "Sắp có",
			"action_type": "watch_video_reward",
			"uses_video": true,
			"cooldown_seconds": 0,
			"enabled": false,
		},
		{
			"id": "gift_video_gems",
			"icon_id": "reward_gems",
			"title": "Túi đá quý",
			"subtitle": "Xem quảng cáo để nhận",
			"value_text": "Thưởng đá quý trực tiếp",
			"resource_type": "gems",
			"tx_kind": "ad",
			"coming_soon": true,
			"action_label": "Sắp có",
			"action_type": "watch_video_reward",
			"uses_video": true,
			"cooldown_seconds": 0,
			"enabled": false,
		},
		{
			"id": "gift_video_ticket_gold_1h",
			"icon_id": "ticket_gold_1h",
			"title": "Vé xu · 1 giờ",
			"subtitle": "Xem quảng cáo để nhận 1 vé vào Túi đồ",
			"value_text": "+%s" % gold_1h_str if not gold_1h_str.is_empty() else "Thu hoạch 1 giờ thu nhập xu",
			"resource_type": "coins",
			"tx_kind": "ad",
			"coming_soon": true,
			"action_label": "Sắp có",
			"action_type": "watch_video_reward",
			"uses_video": true,
			"cooldown_seconds": 0,
			"enabled": false,
		},
	]

	# 2. Tickets tab (active via ShopManager catalog, strictly excludes ticket_heart_6h)
	var tickets: Array[Dictionary] = []
	if backend_ready:
		var raw_sellable: Variant = sm.call("get_sellable_tickets")
		if raw_sellable is Array:
			for raw_td: Variant in (raw_sellable as Array):
				if not (raw_td is Dictionary):
					continue
				var td: Dictionary = raw_td as Dictionary
				var tid: String = str(td.get("id", ""))
				var price_gems: int = int(td.get("price_gems", 0))
				var owned: int = int(sm.call("get_ticket_count", tid))
				var res_type: String = str(td.get("resource_type", "coins"))
				var calc: Dictionary = sm.call("calculate_ticket_reward_bn", tid, 1) as Dictionary
				var val_txt: String = "+%s" % str(calc.get("reward_str", "")) if bool(calc.get("valid", false)) else _duration_fallback_label(int(td.get("duration_seconds", 0)))
				var sub_txt: String = str(td.get("description", ""))
				if owned > 0:
					sub_txt = "%s  •  Đang có: %d" % [sub_txt, owned]
				var can_aff: bool = (cur_gems >= price_gems and price_gems > 0)
				tickets.append({
					"id": tid,
					"icon_id": str(td.get("icon_id", tid)),
					"title": str(td.get("display_name", tid)),
					"subtitle": sub_txt,
					"value_text": val_txt,
					"resource_type": res_type,
					"tx_kind": "gem_buy",
					"coming_soon": false,
					"price_gems": price_gems,
					"current_gems": cur_gems,
					"can_afford": can_aff,
					"owned": owned,
					"action_label": "Mua",
					"action_type": "shop_open_buy",
					"enabled": true,
				})
	else:
		for spec: Array in [
			["ticket_gold_15m", "Vé xu · 15 phút", 900, "coins"],
			["ticket_gold_1h", "Vé xu · 1 giờ", 3600, "coins"],
			["ticket_gold_3h", "Vé xu · 3 giờ", 10800, "coins"],
			["ticket_gold_6h", "Vé xu · 6 giờ", 21600, "coins"],
			["ticket_heart_15m", "Vé tim · 15 phút", 900, "hearts"],
			["ticket_heart_1h", "Vé tim · 1 giờ", 3600, "hearts"],
			["ticket_heart_3h", "Vé tim · 3 giờ", 10800, "hearts"],
		]:
			var tid_f: String = str(spec[0])
			var est_f: String = _estimate_gold_label(ips_bn, int(spec[2])) if str(spec[3]) == "coins" else ""
			tickets.append({
				"id": tid_f,
				"icon_id": tid_f,
				"title": str(spec[1]),
				"subtitle": "Thu hoạch ngay theo thời lượng vé",
				"value_text": "+%s" % est_f if not est_f.is_empty() else _duration_fallback_label(int(spec[2])),
				"resource_type": str(spec[3]),
				"tx_kind": "coming_soon",
				"coming_soon": true,
				"price_gems": 0,
				"can_afford": false,
				"action_label": "Sắp có",
				"action_type": "buy_ticket",
				"enabled": false,
			})

	# 3. Offers tab (ready to auto-render gem_buy once backend & price_gems are configured; currently "Sắp có" badge)
	var offers: Array[Dictionary] = [
		{
			"id": "buff_tea",
			"icon_id": "buff_tea",
			"title": "Trà thịnh vượng",
			"subtitle": "Tăng tốc thu nhập xu tạm thời cho khu nghỉ dưỡng",
			"value_text": "Hiệu ứng tăng xu",
			"resource_type": "coins",
			"tx_kind": "coming_soon",
			"coming_soon": true,
			"price_gems": 0,
			"can_afford": false,
			"action_label": "Sắp có",
			"action_type": "buy_offer",
			"enabled": false,
		},
		{
			"id": "buff_sakura",
			"icon_id": "buff_sakura",
			"title": "Hương hoa anh đào",
			"subtitle": "Lan tỏa hương hoa thu hút thêm nhiều vị khách",
			"value_text": "Hiệu ứng thu hút khách",
			"resource_type": "hearts",
			"tx_kind": "coming_soon",
			"coming_soon": true,
			"price_gems": 0,
			"can_afford": false,
			"action_label": "Sắp có",
			"action_type": "buy_offer",
			"enabled": false,
		},
		{
			"id": "buff_festival",
			"icon_id": "buff_festival",
			"title": "Lễ hội đèn lồng",
			"subtitle": "Không khí lễ hội rộn ràng cho toàn làng suối nóng",
			"value_text": "Hiệu ứng lễ hội",
			"resource_type": "buff",
			"tx_kind": "coming_soon",
			"coming_soon": true,
			"price_gems": 0,
			"can_afford": false,
			"action_label": "Sắp có",
			"action_type": "buy_offer",
			"enabled": false,
		},
		{
			"id": "chest_starter",
			"icon_id": "chest_starter",
			"title": "Rương tân thủ",
			"subtitle": "Bộ quà khởi đầu đặc biệt của Tiệm Tạp Hóa Tanuki",
			"value_text": "Gói ưu đãi giới hạn",
			"resource_type": "gems",
			"tx_kind": "coming_soon",
			"coming_soon": true,
			"price_gems": 0,
			"can_afford": false,
			"action_label": "Sắp có",
			"action_type": "buy_offer",
			"enabled": false,
		},
	]

	# 4. Inventory tab (stacked tickets with corner xN badge, prominent value, jade "Sử dụng" button without gem icon)
	var inventory: Array[Dictionary] = []
	if backend_ready:
		var snap: Dictionary = sm.call("get_inventory_snapshot") as Dictionary
		var ordered_defs: Array[Dictionary] = sm.call("get_sellable_tickets") as Array[Dictionary]
		var seen: Dictionary = {}
		for td_o: Dictionary in ordered_defs:
			var tid_o: String = str(td_o.get("id", ""))
			var qty_o: int = int(snap.get(tid_o, 0))
			if qty_o > 0:
				seen[tid_o] = true
				inventory.append(_build_inventory_entry(sm, td_o, qty_o))
		for raw_k: Variant in snap.keys():
			var tid_x: String = str(raw_k)
			var qty_x: int = int(snap[raw_k])
			if qty_x > 0 and not seen.has(tid_x):
				var td_x: Dictionary = sm.call("get_ticket_def", tid_x) as Dictionary
				if not td_x.is_empty():
					inventory.append(_build_inventory_entry(sm, td_x, qty_x))

	return {
		"backend_ready": backend_ready,
		"preview_mode": not backend_ready,
		"is_demo": is_demo,
		"current_gems": cur_gems,
		"has_free_gift": false,
		"gifts": gifts,
		"tickets": tickets,
		"offers": offers,
		"inventory": inventory,
	}


static func _build_inventory_entry(sm: Node, td: Dictionary, qty: int) -> Dictionary:
	var tid: String = str(td.get("id", ""))
	var res_type: String = str(td.get("resource_type", "coins"))
	var calc1: Dictionary = sm.call("calculate_ticket_reward_bn", tid, 1) as Dictionary
	var can_use: bool = bool(calc1.get("valid", false))
	var val_txt: String = "+%s / vé" % str(calc1.get("reward_str", "")) if can_use else str(calc1.get("reason", "Chưa thể quy đổi"))
	return {
		"id": tid,
		"icon_id": str(td.get("icon_id", tid)),
		"title": str(td.get("display_name", tid)),
		"subtitle": str(td.get("description", "")),
		"value_text": val_txt,
		"resource_type": res_type,
		"tx_kind": "use",
		"coming_soon": false,
		"quantity": qty,
		"action_label": "Sử dụng",
		"action_type": "shop_open_use",
		"enabled": can_use,
	}


static func _duration_fallback_label(seconds: int) -> String:
	if seconds >= 3600:
		return "Thời lượng: %d giờ" % int(seconds / 3600)
	return "Thời lượng: %d phút" % maxi(1, int(seconds / 60))


static func _estimate_gold_label(ips_bn: BigNumber, seconds: int) -> String:
	if ips_bn == null or ips_bn.is_zero() or seconds <= 0:
		return ""
	var est_bn: BigNumber = ips_bn.mul_float(float(seconds))
	return "%s xu" % est_bn.format()
