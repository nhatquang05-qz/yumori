extends SceneTree

## Yumori D5.4.7 — Targeted Verification for Option B2 Production Shop Tuning
## Verifies all 11 Section 7 acceptance criteria in Godot 4.4.1 headless (isolated, zero real save writes).

var _passes: int = 0
var _fails: int = 0


func _init() -> void:
	call_deferred("_run")


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_fails += 1
		printerr("[FAIL] %s" % label)


func _run() -> void:
	var dir := OS.get_environment("OUT").replace("\\", "/")
	if dir.is_empty() or dir != OS.get_environment("APPDATA").replace("\\", "/") or not OS.get_user_data_dir().replace("\\", "/").begins_with(dir + "/") or root.get_node("SaveManager").has_save():
		quit(2)
		return
	var gm := root.get_node("GameManager")
	gm.initialize_app()
	var am: Node = root.get_node_or_null("AudioManager")
	if am != null:
		am.set("_tearing_down", true)
		am.set("_is_background_paused", true)

	var econ: Node = root.get_node("EconomyManager")
	var bm: Node = root.get_node("BuildingManager")
	var off: Node = root.get_node("OfflineProgressManager")
	var shop: Node = root.get_node("ShopManager")
	var buff: Node = root.get_node("BuffManager")
	var tut: Node = root.get_node("TutorialManager")

	econ.call("apply_balance_version", "D3-v1")
	bm.call("apply_balance_version", "D3-v1")
	off.call("apply_balance_version", "D3-v1")
	econ.call("reset_to_new_game_defaults")
	buff.call("load_offers_config")
	buff.call("reset_buffs")
	shop.call("load_catalog")
	shop.call("load_rewards_config")
	shop.call("load_offers_config")
	shop.call("load_from_save", {"state": {}})
	tut.call("skip_tutorial")

	# 1. Buy buff_tea = 4 gems (+900s gold)
	econ.call("add_currency", "gems", 30, "test_seed", "d547_seed_1") # 10 + 30 = 40
	var g0: int = int(econ.call("get_balance", "gems"))
	var r_tea: Dictionary = shop.call("purchase_buff_offer", "buff_tea") as Dictionary
	var g1: int = int(econ.call("get_balance", "gems"))
	_assert_true(
		bool(r_tea.get("ok", false)) and (g0 - g1) == 4 and is_equal_approx(float(buff.call("get_remaining_seconds", "gold")), 900.0),
		"1. Buy Tea = 4 gems exact deduction & +900s gold buff (spent=%d, rem=%.1f)" % [g0 - g1, float(buff.call("get_remaining_seconds", "gold"))]
	)

	# 2. Buy buff_sakura = 6 gems (+900s heart)
	var r_sak: Dictionary = shop.call("purchase_buff_offer", "buff_sakura") as Dictionary
	var g2: int = int(econ.call("get_balance", "gems"))
	_assert_true(
		bool(r_sak.get("ok", false)) and (g1 - g2) == 6 and is_equal_approx(float(buff.call("get_remaining_seconds", "heart")), 900.0),
		"2. Buy Sakura = 6 gems exact deduction & +900s heart buff (spent=%d, rem=%.1f)" % [g1 - g2, float(buff.call("get_remaining_seconds", "heart"))]
	)

	# 3. Buy buff_festival = 8 gems (+600s gold & +600s heart)
	var r_fest: Dictionary = shop.call("purchase_buff_offer", "buff_festival") as Dictionary
	var g3: int = int(econ.call("get_balance", "gems"))
	_assert_true(
		bool(r_fest.get("ok", false)) and (g2 - g3) == 8
		and is_equal_approx(float(buff.call("get_remaining_seconds", "gold")), 1500.0)
		and is_equal_approx(float(buff.call("get_remaining_seconds", "heart")), 1500.0),
		"3. Buy Festival = 8 gems exact deduction & +600s both buffs (spent=%d, gold=%.1f, heart=%.1f)" % [
			g2 - g3, float(buff.call("get_remaining_seconds", "gold")), float(buff.call("get_remaining_seconds", "heart"))
		]
	)

	# 4. Insufficient gems (3 < 4 for Tea, 5 < 6 for Sakura, 7 < 8 for Festival)
	buff.call("reset_buffs")
	econ.call("reset_to_new_game_defaults") # 10 gems
	econ.call("spend_currency", "gems", 7, "test_trim", "d547_trim_3") # 3 gems left
	var fail_tea: Dictionary = shop.call("purchase_buff_offer", "buff_tea") as Dictionary
	econ.call("add_currency", "gems", 2, "test_add", "d547_add_5") # 5 gems
	var fail_sak: Dictionary = shop.call("purchase_buff_offer", "buff_sakura") as Dictionary
	econ.call("add_currency", "gems", 2, "test_add", "d547_add_7") # 7 gems
	var fail_fest: Dictionary = shop.call("purchase_buff_offer", "buff_festival") as Dictionary
	_assert_true(
		not bool(fail_tea.get("ok", false)) and not bool(fail_sak.get("ok", false)) and not bool(fail_fest.get("ok", false))
		and int(econ.call("get_balance", "gems")) == 7
		and is_equal_approx(float(buff.call("get_remaining_seconds", "gold")), 0.0)
		and is_equal_approx(float(buff.call("get_remaining_seconds", "heart")), 0.0),
		"4. Insufficient gems rejected cleanly for Tea(3<4), Sakura(5<6), Festival(7<8) with 0 deduction"
	)

	# 5. Starter Chest = 10 gems + 4 tickets (2x 15m gold, 1x 1h gold, 1x 15m heart)
	shop.call("load_from_save", {"state": {}})
	var g_ch0: int = int(econ.call("get_balance", "gems"))
	var ch_res: Dictionary = shop.call("claim_starter_chest") as Dictionary
	var g_ch1: int = int(econ.call("get_balance", "gems"))
	var inv: Dictionary = shop.call("get_inventory_snapshot") as Dictionary
	_assert_true(
		bool(ch_res.get("ok", false)) and (g_ch1 - g_ch0) == 10
		and int(inv.get("ticket_gold_15m", 0)) == 2
		and int(inv.get("ticket_gold_1h", 0)) == 1
		and int(inv.get("ticket_heart_15m", 0)) == 1,
		"5. Starter Chest grants exact 10 gems + 4 tickets (gems_delta=%d, inv=%s)" % [g_ch1 - g_ch0, str(inv)]
	)

	# 6. Legacy save (no shop/buffs keys) loads cleanly & allows claiming 10-gem chest
	econ.call("reset_to_new_game_defaults")
	buff.call("load_from_save", {"state": {}})
	shop.call("load_from_save", {"state": {}})
	var legacy_can_claim: bool = bool(shop.call("has_claimable_starter_chest"))
	var legacy_ch: Dictionary = shop.call("claim_starter_chest") as Dictionary
	_assert_true(
		legacy_can_claim and bool(legacy_ch.get("ok", false)) and int(econ.call("get_balance", "gems")) == 20,
		"6. Legacy save loads cleanly and claims 10-gem Starter Chest (gems=10+10=%d)" % int(econ.call("get_balance", "gems"))
	)

	# 7. Previously claimed chest (player who received 15 gems in D5.4.5 keeps all 15 gems & cannot re-claim)
	econ.call("reset_to_new_game_defaults")
	econ.call("add_currency", "gems", 15, "legacy_d545_chest", "d545_old_chest") # 25 gems
	shop.call("load_from_save", {
		"state": {
			"shop": {
				"inventory": {"ticket_gold_15m": 2, "ticket_gold_1h": 1, "ticket_heart_15m": 1},
				"offers": {"starter_chest_claimed": true},
			}
		}
	})
	var re_claim: Dictionary = shop.call("claim_starter_chest") as Dictionary
	var inv_kept: Dictionary = shop.call("get_inventory_snapshot") as Dictionary
	_assert_true(
		not bool(shop.call("has_claimable_starter_chest"))
		and not bool(re_claim.get("ok", false))
		and int(econ.call("get_balance", "gems")) == 25
		and int(inv_kept.get("ticket_gold_1h", 0)) == 1,
		"7. Previously claimed D5.4.5 chest keeps all 15 gems (zero clawback), blocks re-claim, preserves inventory"
	)

	# 8. Existing active buffs preserved across reload
	buff.call("load_from_save", {
		"state": {
			"buffs": {
				"gold_remaining_sec": 512.5,
				"heart_remaining_sec": 420.0,
				"gold_source": "buff_tea",
				"heart_source": "buff_sakura",
			}
		}
	})
	_assert_true(
		is_equal_approx(float(buff.call("get_remaining_seconds", "gold")), 512.5)
		and is_equal_approx(float(buff.call("get_remaining_seconds", "heart")), 420.0),
		"8. Existing active buffs preserved verbatim (gold=%.1f, heart=%.1f)" % [
			float(buff.call("get_remaining_seconds", "gold")), float(buff.call("get_remaining_seconds", "heart"))
		]
	)

	# 9. Rewarded gold ad still 1800s (30 minutes)
	var ad_gold: Dictionary = shop._reward_defs_by_id.get("gift_video_gold", {}) as Dictionary
	_assert_true(
		int(ad_gold.get("duration_seconds", 0)) == 1800 and int(ad_gold.get("daily_limit", 0)) == 8,
		"9. Rewarded gold ad unchanged at 1800s (30m) and 8/day"
	)

	# 10. Ticket prices/durations & offline efficiency (0.25) / max (28800s) unchanged
	var t6: Dictionary = shop.call("get_ticket_def", "ticket_gold_6h") as Dictionary
	var t1: Dictionary = shop.call("get_ticket_def", "ticket_gold_1h") as Dictionary
	var off_cfg: Dictionary = off.balance.config.get("offline", {}) as Dictionary
	_assert_true(
		int(t6.get("price_gems", 0)) == 70 and int(t6.get("duration_seconds", 0)) == 21600
		and int(t1.get("price_gems", 0)) == 15 and int(t1.get("duration_seconds", 0)) == 3600
		and is_equal_approx(float(off_cfg.get("offline_efficiency", 0.0)), 0.25)
		and int(off_cfg.get("max_offline_seconds", 0)) == 28800,
		"10. Ticket prices/durations and Offline efficiency=0.25 / max=8h unchanged"
	)

	# 11. UI price consistency via ShopViewModel & ShopManager.get_offers_view_model()
	shop.call("load_from_save", {"state": {}})
	var vm: Dictionary = ShopViewModel.build(root, false)
	var offers_vm: Array = vm.get("offers", []) as Array
	var by_id: Dictionary = {}
	for item: Variant in offers_vm:
		var d: Dictionary = item as Dictionary
		by_id[str(d.get("id", ""))] = d
	var tea_vm: Dictionary = by_id.get("buff_tea", {}) as Dictionary
	var sak_vm: Dictionary = by_id.get("buff_sakura", {}) as Dictionary
	var fest_vm: Dictionary = by_id.get("buff_festival", {}) as Dictionary
	var ch_vm: Dictionary = by_id.get("chest_starter", {}) as Dictionary
	_assert_true(
		int(tea_vm.get("price_gems", 0)) == 4
		and int(sak_vm.get("price_gems", 0)) == 6
		and int(fest_vm.get("price_gems", 0)) == 8
		and str(ch_vm.get("value_text", "")).find("10 đá quý") != -1,
		"11. UI ViewModel prices & labels match Option B2 (Tea=%d, Sakura=%d, Festival=%d, Chest='%s')" % [
			int(tea_vm.get("price_gems", 0)), int(sak_vm.get("price_gems", 0)),
			int(fest_vm.get("price_gems", 0)), str(ch_vm.get("value_text", ""))
		]
	)

	print("[SUMMARY] D5.4.7 Option B2 verification: passes=%d fails=%d" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
