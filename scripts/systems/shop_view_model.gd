class_name ShopViewModel
extends RefCounted

## Decoupled presentation ViewModel builder for Tiệm Tạp Hóa Tanuki (D5.4.2 + D5.4.3).
## - Reads live ticket catalog, gem prices, stacked inventory, and live BigNumber rewards from ShopManager.
## - Never hardcodes ticket prices in HUD.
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
	var econ: Node = root.get_node_or_null("EconomyManager") if root != null else null
	if econ != null and econ.has_method("get_income_per_second_bn"):
		var raw_ips: Variant = econ.call("get_income_per_second_bn")
		if raw_ips is BigNumber:
			ips_bn = raw_ips as BigNumber

	var gold_15m_str: String = _estimate_gold_label(ips_bn, 900)
	var gold_1h_str: String = _estimate_gold_label(ips_bn, 3600)

	# 1. Gifts tab (D5.4.4/D5.4.5 — stays disabled "Sắp có", zero fake rewards/ads)
	var gifts: Array[Dictionary] = [
		{
			"id": "gift_daily_free",
			"icon_id": "gift_free",
			"title": "Quà miễn phí mỗi ngày",
			"subtitle": "Gói quà tri ân từ chủ tiệm Tanuki",
			"value_text": "Nhận miễn phí mỗi ngày",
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
			"subtitle": "Xem video tự nguyện để nhận thêm xu",
			"value_text": "Ước tính: %s" % gold_15m_str if not gold_15m_str.is_empty() else "Quà xu theo thu nhập hiện tại",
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
			"subtitle": "Xem video tự nguyện để nhận thêm tim",
			"value_text": "Thưởng tim trực tiếp",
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
			"subtitle": "Xem video tự nguyện để nhận đá quý",
			"value_text": "Thưởng đá quý trực tiếp",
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
			"subtitle": "Xem video tự nguyện để nhận 1 vé vào Túi đồ",
			"value_text": "Ước tính: %s" % gold_1h_str if not gold_1h_str.is_empty() else "Thu hoạch 1 giờ thu nhập xu",
			"action_label": "Sắp có",
			"action_type": "watch_video_reward",
			"uses_video": true,
			"cooldown_seconds": 0,
			"enabled": false,
		},
	]

	# 2. Tickets tab (active in D5.4.3 via ShopManager catalog, strictly excludes ticket_heart_6h)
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
				var calc: Dictionary = sm.call("calculate_ticket_reward_bn", tid, 1) as Dictionary
				var val_txt: String = "Hiện quy đổi: %s" % str(calc.get("reward_str", "")) if bool(calc.get("valid", false)) else _duration_fallback_label(int(td.get("duration_seconds", 0)))
				if owned > 0:
					val_txt += "  •  Đang có: %d" % owned
				tickets.append({
					"id": tid,
					"icon_id": str(td.get("icon_id", tid)),
					"title": str(td.get("display_name", tid)),
					"subtitle": str(td.get("description", "")),
					"value_text": val_txt,
					"price_gems": price_gems,
					"owned": owned,
					"action_label": "%d đá quý" % price_gems,
					"action_type": "shop_open_buy",
					"enabled": true,
				})
	else:
		# Fallback preview when ShopManager is not loaded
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
				"value_text": "Ước tính: %s" % est_f if not est_f.is_empty() else _duration_fallback_label(int(spec[2])),
				"action_label": "Sắp có",
				"action_type": "buy_ticket",
				"enabled": false,
			})

	# 3. Offers tab (future buff / starter pack — stays disabled "Sắp có")
	var offers: Array[Dictionary] = [
		{
			"id": "buff_tea",
			"icon_id": "buff_tea",
			"title": "Trà thịnh vượng",
			"subtitle": "Tăng tốc thu nhập xu tạm thời cho khu nghỉ dưỡng",
			"value_text": "Hiệu ứng đặc biệt",
			"action_label": "Sắp có",
			"action_type": "buy_offer",
			"enabled": false,
		},
		{
			"id": "buff_sakura",
			"icon_id": "buff_sakura",
			"title": "Hương hoa anh đào",
			"subtitle": "Lan tỏa hương hoa thu hút thêm nhiều vị khách",
			"value_text": "Hiệu ứng đặc biệt",
			"action_label": "Sắp có",
			"action_type": "buy_offer",
			"enabled": false,
		},
		{
			"id": "buff_festival",
			"icon_id": "buff_festival",
			"title": "Lễ hội đèn lồng",
			"subtitle": "Không khí lễ hội rộn ràng cho toàn làng suối nóng",
			"value_text": "Hiệu ứng đặc biệt",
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
			"action_label": "Sắp có",
			"action_type": "buy_offer",
			"enabled": false,
		},
	]

	# 4. Inventory tab (active in D5.4.3 — stacked tickets with live reward value & Use action)
	var inventory: Array[Dictionary] = []
	if backend_ready:
		var snap: Dictionary = sm.call("get_inventory_snapshot") as Dictionary
		# Preserve catalog display order for clean stacking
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
		"has_free_gift": false,
		"gifts": gifts,
		"tickets": tickets,
		"offers": offers,
		"inventory": inventory,
	}


static func _build_inventory_entry(sm: Node, td: Dictionary, qty: int) -> Dictionary:
	var tid: String = str(td.get("id", ""))
	var calc1: Dictionary = sm.call("calculate_ticket_reward_bn", tid, 1) as Dictionary
	var can_use: bool = bool(calc1.get("valid", false))
	var val_txt: String = "Mỗi vé: +%s" % str(calc1.get("reward_str", "")) if can_use else str(calc1.get("reason", "Chưa thể quy đổi"))
	return {
		"id": tid,
		"icon_id": str(td.get("icon_id", tid)),
		"title": str(td.get("display_name", tid)),
		"subtitle": str(td.get("description", "")),
		"value_text": val_txt,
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
