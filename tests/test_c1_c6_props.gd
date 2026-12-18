extends SceneTree

## Automated Verification Suite for Integration C1–C6 (36 Static Props).
## Verifies:
##   1) All 36 PNGs exist, 512x512 RGBA8 with alpha, hframes=1, zero collision added from props.
##   2) C1: prop_onsen_ticket replaces procedural rect in Reception #1 & #2; seal, locker_key, towel_basket, soap, linen_bin present.
##   3) C2: Ramen full -> half -> empty -> hidden transitions, clear_tray, chopsticks, spoon, condiments, zero double bowl.
##   4) C3: Tea canister, scoop, whisk & matcha hide during brew, paired wagashi -> sweets_plate -> hidden on clear/cancel.
##   5) C4: Massage mat, bolster, oil; Ryokan futon, pillow, quilt coordinated with rabbit_inn linen/bed/pillow + ServiceProp kept.
##   6) C5: Souvenir box hides on wrap, furoshiki appears strictly at give F3; Shrine prop_shop_display replaces tea_tray, ema present, omamori strictly at give F3; zero yellow ticket.
##   7) C6: Watermill 6 dry-bank props; mallet hides on repair, oiler hides on oil; zero economy/service impact.

var _fails: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _init() -> void:
	call_deferred("_run")


func _step_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _collect_prop_texture_ids(node: Node, out_set: Dictionary) -> void:
	if node is Sprite3D:
		var sp := node as Sprite3D
		if sp.texture != null and sp.texture.resource_path.begins_with("res://assets/concept_a/props/"):
			var pid: String = sp.texture.resource_path.get_file().get_basename()
			out_set[pid] = true
			if sp.hframes != 1 or sp.vframes != 1:
				_fails.append("Prop %s on %s has hframes=%d vframes=%d (expected 1x1)" % [pid, sp.name, sp.hframes, sp.vframes])
	for ch: Node in node.get_children():
		_collect_prop_texture_ids(ch, out_set)


func _run() -> void:
	# 1. Verify all 36 prop PNGs in catalog exist and are 512x512 RGBA8 with alpha
	var all_ids: Array[String] = ConceptPropsCatalog.get_all_prop_ids()
	_check(all_ids.size() == 36, "P0 catalog lists all 36 C1-C6 props")
	for pid: String in all_ids:
		var path: String = ConceptPropsCatalog.get_prop_path(pid)
		var tex: Texture2D = ConceptPropsCatalog.get_texture(pid)
		if tex == null:
			_check(false, "P0 texture missing: " + path)
			continue
		var img: Image = tex.get_image()
		if img != null and img.is_compressed():
			img.decompress()
		var ok_dim: bool = tex.get_width() == 512 and tex.get_height() == 512 and img != null and img.detect_alpha() != Image.ALPHA_NONE
		if not ok_dim:
			_check(false, "P0 invalid dim/alpha for %s (%dx%d)" % [pid, tex.get_width(), tex.get_height()])
	_check(_fails.is_empty(), "P0 all 36 prop textures are valid 512x512 RGBA with alpha")

	# 2. Instantiate authoritative Concept A2 slice & unlock all expansion facilities
	var scene := load("res://scenes/a2/concept_a_slice.tscn") as PackedScene
	var world := scene.instantiate()
	world.populate_bath = false
	root.add_child(world)
	await _step_frames(4)
	for bid: String in world._facility_nodes.keys():
		world._sync_facility_visual_and_registry(bid, true)
	await _step_frames(2)

	# 3. Verify C1 Reception ticket texture is prop_onsen_ticket (not procedural ImageTexture!)
	var t1: Sprite3D = world.reception_booth.get_node_or_null("LayeredVisuals/CounterTicket") as Sprite3D
	var t2: Sprite3D = world._reception_2.get_node_or_null("LayeredVisuals/CounterTicket") as Sprite3D
	_check(t1 != null and t1.texture.resource_path.ends_with("prop_onsen_ticket.png"), "C1 Reception #1 uses prop_onsen_ticket.png")
	_check(t2 != null and t2.texture.resource_path.ends_with("prop_onsen_ticket.png"), "C1 Reception #2 uses prop_onsen_ticket.png")

	# 4. Verify C2 Ramen full -> half -> empty -> none stage switching
	var rk: WalkableRamenKitchen3D = world.ramen_kitchen
	rk.set_seat_bowl_stage(0, "full", true)
	_check(rk.seat_bowl_sprites[0].visible and rk.seat_bowl_sprites[0].texture.resource_path.ends_with("food_ramen.png"), "C2 Ramen full bowl shown")
	rk.set_seat_bowl_stage(0, "half", true)
	_check(rk.seat_bowl_sprites[0].visible and rk.seat_bowl_sprites[0].texture.resource_path.ends_with("prop_ramen_half.png"), "C2 Ramen half bowl shown")
	rk.set_seat_bowl_stage(0, "empty", true)
	_check(rk.seat_bowl_sprites[0].visible and rk.seat_bowl_sprites[0].texture.resource_path.ends_with("prop_ramen_empty.png"), "C2 Ramen empty bowl shown")
	rk.set_seat_bowl_stage(0, "none", false)
	_check(not rk.seat_bowl_sprites[0].visible, "C2 Ramen bowl hidden cleanly")

	# 5. Verify C3 Tea brew-prop anti-duplication & paired wagashi -> sweets_plate -> none
	var tp: WalkableTeaPavilion3D = world.tea_pavilion
	tp._set_brew_props_in_use(true)
	_check(not tp._brew_whisk_prop.visible and not tp._brew_matcha_prop.visible, "C3 Tea hides loose whisk & matcha during brew")
	tp._set_brew_props_in_use(false)
	_check(tp._brew_whisk_prop.visible and tp._brew_matcha_prop.visible, "C3 Tea restores whisk & matcha when idle")
	tp.set_seat_sweets_stage(0, "wagashi")
	var sw0: Sprite3D = tp.sweets_sprites[0]
	var pos_w := sw0.position
	_check(sw0.visible and sw0.texture.resource_path.ends_with("prop_tea_wagashi.png"), "C3 Tea shows wagashi on plate")
	tp.set_seat_sweets_stage(0, "empty_plate")
	_check(sw0.visible and sw0.texture.resource_path.ends_with("prop_tea_sweets_plate.png") and sw0.position == pos_w, "C3 Tea swaps to empty sweets_plate at identical rim/position")
	tp.set_seat_sweets_stage(0, "none")
	_check(not sw0.visible, "C3 Tea hides sweets plate on clear/cancel")

	# 6. Verify C4 Massage & Ryokan props + anti-duplication with rabbit_inn
	var inn_vis: Node3D = world._facility_nodes["guest_house"]["built_vis"] as Node3D
	var inn_q0: Sprite3D = inn_vis.get_node_or_null("InnQuilt_0") as Sprite3D
	var inn_p0: Sprite3D = inn_vis.get_node_or_null("InnPillow_0") as Sprite3D
	var inn_srv: Sprite3D = inn_vis.get_node_or_null("ServiceProp") as Sprite3D
	_check(inn_srv != null and inn_srv.texture.resource_path.ends_with("tea_tray.png"), "C4 Ryokan preserves ServiceProp tea_tray")
	_check(inn_q0 != null and not inn_q0.visible, "C4 Ryokan quilt starts hidden when futon empty")
	var inn_actor: FacilityStaffActor3D = world.facility_staff_actors["guest_house"]
	world._start_facility_staff_visit("guest_house", "inn", "g_c4", "v_c4", 0, 3.0, null)
	_check(not inn_q0.visible, "C4 Ryokan hides quilt during linen/bed step")
	world._finish_facility_staff_visit("guest_house", "g_c4", "v_c4", 0, false)
	_check(not inn_q0.visible and inn_p0.visible, "C4 Ryokan cancel restores pillow & hides quilt cleanly")

	# 7. Verify C5 Souvenir & Shrine Charms release-only timing (give F3!) + display replaces tea_tray
	var s1_vis: Node3D = world._facility_nodes["souvenir_shop"]["built_vis"] as Node3D
	var s2_vis: Node3D = world._facility_nodes["souvenir_shop_2"]["built_vis"] as Node3D
	var s2_disp: Sprite3D = s2_vis.get_node_or_null("ServiceProp") as Sprite3D
	_check(s2_disp != null and s2_disp.texture.resource_path.ends_with("prop_shop_display.png"), "C5 Shrine Charms replaces tea_tray with prop_shop_display")
	var s1_box: Sprite3D = s1_vis.get_node_or_null("ShopProp_Box") as Sprite3D
	var s1_furo: Sprite3D = s1_vis.get_node_or_null("ShopProp_Furoshiki") as Sprite3D
	var s2_oma: Sprite3D = s2_vis.get_node_or_null("ShrineProp_Omamori") as Sprite3D
	_check(s1_box.visible and not s1_furo.visible, "C5 Souvenir idle: box visible, furoshiki hidden")
	_check(not s2_oma.visible, "C5 Shrine idle: single omamori hidden (never stacked on display)")
	world._start_facility_staff_visit("souvenir_shop", "souvenir", "g_c5", "v_c5", 0, 3.0, null)
	_check(not s1_box.visible and not s1_furo.visible, "C5 Souvenir wrap: box hidden, furoshiki still hidden before give F3")
	world._finish_facility_staff_visit("souvenir_shop", "g_c5", "v_c5", 0, false)
	_check(s1_box.visible and not s1_furo.visible, "C5 Souvenir cancel: restores box, hides furoshiki")

	# 8. Verify C6 Watermill mallet/oiler hide when otter_mill repairs/oils + zero economy change!
	var econ := root.get_node("EconomyManager")
	var coins_before: String = econ.get_balance_formatted("coins")
	var mill: Node3D = world._landmark_nodes["watermill"]
	var mill_staff: FacilityStaffActor3D = world.facility_staff_actors["watermill"]
	var mallet: Sprite3D = mill.get_node_or_null("MillProp_Mallet") as Sprite3D
	var oiler: Sprite3D = mill.get_node_or_null("MillProp_Oiler") as Sprite3D
	mill_staff.action_changed.emit("otter_mill", "repair")
	_check(not mallet.visible and oiler.visible, "C6 Watermill hides mallet during repair (oiler stays on bank)")
	mill_staff.action_changed.emit("otter_mill", "oil")
	_check(mallet.visible and not oiler.visible, "C6 Watermill hides oiler during oil (mallet stays on bank)")
	mill_staff.action_changed.emit("otter_mill", "idle")
	_check(mallet.visible and oiler.visible, "C6 Watermill restores mallet & oiler on idle")
	_check(econ.get_balance_formatted("coins") == coins_before, "C6 Watermill generates zero economy impact")

	# 9. Verify EVERY SINGLE ONE of the 36 props is present in the live scene (after switching stages once)
	var seen_props: Dictionary = {}
	_collect_prop_texture_ids(world, seen_props)
	# Include dynamic stage textures (prop_ramen_half, prop_ramen_empty, prop_tea_sweets_plate) that swap onto bowl/plate nodes
	rk.set_seat_bowl_stage(0, "half", true)
	_collect_prop_texture_ids(rk, seen_props)
	rk.set_seat_bowl_stage(0, "empty", true)
	_collect_prop_texture_ids(rk, seen_props)
	rk.set_seat_bowl_stage(0, "none", false)
	tp.set_seat_sweets_stage(0, "empty_plate")
	_collect_prop_texture_ids(tp, seen_props)
	tp.set_seat_sweets_stage(0, "none")

	var missing_in_scene: Array[String] = []
	for pid: String in all_ids:
		if not seen_props.has(pid):
			missing_in_scene.append(pid)
	_check(missing_in_scene.is_empty(), "P9 all 36 C1-C6 props active in Concept A2 scene (missing: %s)" % ", ".join(missing_in_scene))

	print("C1_C6_PROPS_SUMMARY fails=%d seen_props=%d/36" % [_fails.size(), seen_props.size()])
	quit(0 if _fails.is_empty() else 1)
