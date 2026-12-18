class_name ShopViewModel
extends RefCounted

## Decoupled presentation ViewModel builder for Tiệm Tạp Hóa Tanuki (D5.4.2).
## Separates UI display data from purchase, claim, ticket consumption, and ad logic (D5.4.3-D5.4.5).
## - If ShopManager backend is absent, exposes preview_mode=true (visible only in debug/demo builds),
##   all unhooked actions disabled with "Sắp có", and never grants fake rewards or shows fake red dots.
## - Never includes "ticket_heart_6h" in the sellable ticket catalog (reserve asset only).
## - Uses EconomyManager.get_income_per_second_bn() * seconds via BigNumber for gold ticket estimates.
## - Never uses coin balance or coin income to estimate heart tickets.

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
	var backend: Node = get_shop_backend(root)
	if backend != null and backend.has_method("get_shop_view_model"):
		var live_vm: Variant = backend.call("get_shop_view_model")
		if live_vm is Dictionary:
			var vm_copy: Dictionary = (live_vm as Dictionary).duplicate(true)
			vm_copy["backend_ready"] = true
			vm_copy["preview_mode"] = false
			return vm_copy

	var ips_bn: BigNumber = BigNumber.zero()
	var econ: Node = root.get_node_or_null("EconomyManager") if root != null else null
	if econ != null and econ.has_method("get_income_per_second_bn"):
		var raw_ips: Variant = econ.call("get_income_per_second_bn")
		if raw_ips is BigNumber:
			ips_bn = raw_ips as BigNumber

	var gold_15m_str: String = _estimate_gold_label(ips_bn, 900)
	var gold_1h_str: String = _estimate_gold_label(ips_bn, 3600)
	var gold_3h_str: String = _estimate_gold_label(ips_bn, 10800)
	var gold_6h_str: String = _estimate_gold_label(ips_bn, 21600)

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

	# Sellable tickets catalog (strictly excludes backup asset ticket_heart_6h)
	var tickets: Array[Dictionary] = [
		{
			"id": "ticket_gold_15m",
			"icon_id": "ticket_gold_15m",
			"title": "Vé xu · 15 phút",
			"subtitle": "Thu hoạch ngay 15 phút thu nhập xu",
			"value_text": "Ước tính: %s" % gold_15m_str if not gold_15m_str.is_empty() else "Thời lượng: 15 phút",
			"action_label": "Sắp có",
			"action_type": "buy_ticket",
			"enabled": false,
		},
		{
			"id": "ticket_gold_1h",
			"icon_id": "ticket_gold_1h",
			"title": "Vé xu · 1 giờ",
			"subtitle": "Thu hoạch ngay 1 giờ thu nhập xu",
			"value_text": "Ước tính: %s" % gold_1h_str if not gold_1h_str.is_empty() else "Thời lượng: 1 giờ",
			"action_label": "Sắp có",
			"action_type": "buy_ticket",
			"enabled": false,
		},
		{
			"id": "ticket_gold_3h",
			"icon_id": "ticket_gold_3h",
			"title": "Vé xu · 3 giờ",
			"subtitle": "Thu hoạch ngay 3 giờ thu nhập xu",
			"value_text": "Ước tính: %s" % gold_3h_str if not gold_3h_str.is_empty() else "Thời lượng: 3 giờ",
			"action_label": "Sắp có",
			"action_type": "buy_ticket",
			"enabled": false,
		},
		{
			"id": "ticket_gold_6h",
			"icon_id": "ticket_gold_6h",
			"title": "Vé xu · 6 giờ",
			"subtitle": "Thu hoạch ngay 6 giờ thu nhập xu",
			"value_text": "Ước tính: %s" % gold_6h_str if not gold_6h_str.is_empty() else "Thời lượng: 6 giờ",
			"action_label": "Sắp có",
			"action_type": "buy_ticket",
			"enabled": false,
		},
		{
			"id": "ticket_heart_15m",
			"icon_id": "ticket_heart_15m",
			"title": "Vé tim · 15 phút",
			"subtitle": "Thu hoạch tim theo thời lượng vé",
			"value_text": "Thời lượng: 15 phút",
			"action_label": "Sắp có",
			"action_type": "buy_ticket",
			"enabled": false,
		},
		{
			"id": "ticket_heart_1h",
			"icon_id": "ticket_heart_1h",
			"title": "Vé tim · 1 giờ",
			"subtitle": "Thu hoạch tim theo thời lượng vé",
			"value_text": "Thời lượng: 1 giờ",
			"action_label": "Sắp có",
			"action_type": "buy_ticket",
			"enabled": false,
		},
		{
			"id": "ticket_heart_3h",
			"icon_id": "ticket_heart_3h",
			"title": "Vé tim · 3 giờ",
			"subtitle": "Thu hoạch tim theo thời lượng vé",
			"value_text": "Thời lượng: 3 giờ",
			"action_label": "Sắp có",
			"action_type": "buy_ticket",
			"enabled": false,
		},
	]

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

	var inventory: Array[Dictionary] = []

	return {
		"backend_ready": false,
		"preview_mode": true,
		"is_demo": is_demo,
		"has_free_gift": false,
		"gifts": gifts,
		"tickets": tickets,
		"offers": offers,
		"inventory": inventory,
	}


static func _estimate_gold_label(ips_bn: BigNumber, seconds: int) -> String:
	if ips_bn == null or ips_bn.is_zero() or seconds <= 0:
		return ""
	var est_bn: BigNumber = ips_bn.mul_float(float(seconds))
	return "%s xu" % est_bn.format()
