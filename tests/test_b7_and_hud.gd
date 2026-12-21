extends SceneTree

## Lean Targeted Verification for Yumori B7.1 + B7.2 + HUD (NO full regression, NO 20-species, NO screenshots).
## Checks strictly:
##   1) 7 new staff walk mappings + 4 valid non-empty 256x256 frames each (never guest chr_rabbit_walk!)
##   2) 1 walk -> serve -> return cycle (FacilityStaffActor3D + BathAttendant) + 1 mid-walk cancel
##   3) HUD 4 currencies (Coins, Gems, Hearts, Sakura) at 0 & long numbers across 720x1280 and 720x1600 (rect & icon checks)
##   4) 1 floating service reward showing strictly coin.png + "+num" and heart.png + "+num" (zero "xu"/"tim", auto-freed)

const BathAttendantScript := preload("res://scripts/a2/bath_attendant.gd")
const FacilityStaffScript := preload("res://scripts/a2/facility_staff_actor_3d.gd")

var _fails: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS: " + msg)
	else:
		_fails.append(msg)
		push_error("FAIL: " + msg)


func _init() -> void:
	call_deferred("_run")


func _pump(n: int) -> void:
	for _i in range(n):
		await process_frame


func _check_strip_4_frames(path: String, label: String) -> void:
	var tex: Texture2D = load(path) as Texture2D
	_check(tex != null, "%s texture loaded (%s)" % [label, path])
	if tex == null:
		return
	_check(tex.get_width() == 1024 and tex.get_height() == 256, "%s is 1024x256 (got %dx%d)" % [label, tex.get_width(), tex.get_height()])
	var img: Image = tex.get_image()
	if img == null:
		_check(false, "%s image readable" % label)
		return
	var non_empty := 0
	for f: int in range(4):
		var found := false
		for y: int in range(0, 256, 8):
			for x: int in range(f * 256, (f + 1) * 256, 8):
				if img.get_pixel(x, y).a > 0.2:
					found = true
					break
			if found:
				break
		if found:
			non_empty += 1
	_check(non_empty == 4, "%s has 4 valid non-empty 256x256 frames (got %d)" % [label, non_empty])


func _run() -> void:
	# =========================================================================
	# 1. B7.1: 7 Walk Mappings + 4 Valid Frames Each
	# =========================================================================
	var expected_roles := {
		"rabbit_spa":   "res://assets/concept_a/staff/chr_staff_rabbit_spa_walk.png",
		"bear_spa":     "res://assets/concept_a/staff/chr_staff_bear_spa_walk.png",
		"rabbit_inn":   "res://assets/concept_a/staff/chr_staff_rabbit_inn_walk.png",
		"tanuki_shop":  "res://assets/concept_a/staff/chr_staff_tanuki_shop_walk.png",
		"otter_shrine": "res://assets/concept_a/staff/chr_staff_otter_shrine_walk.png",
		"otter_mill":   "res://assets/concept_a/staff/chr_staff_otter_mill_walk.png",
	}
	for role_id: String in expected_roles.keys():
		var spec: Dictionary = StaffAnimationRegistry.get_action_spec(role_id, "walk")
		var p: String = str(spec.get("path", ""))
		_check(p == expected_roles[role_id], "B7.1 registry %s.walk -> %s" % [role_id, p])
		_check_strip_4_frames(p, "B7.1 " + role_id)
		var sf: SpriteFrames = StaffAnimationRegistry.get_or_build_sprite_frames(role_id)
		_check(sf != null and sf.has_animation(&"walk") and sf.get_frame_count(&"walk") == 4, "B7.1 SpriteFrames %s.walk has 4 frames" % role_id)

	var bath_walk_tex: Texture2D = BathAttendantScript.SHEETS.get("walk", null) as Texture2D
	var bath_walk_path: String = bath_walk_tex.resource_path if bath_walk_tex != null else ""
	_check(bath_walk_path == "res://assets/concept_a/staff/chr_staff_rabbit_walk.png", "B7.1 bath_attendant.walk -> chr_staff_rabbit_walk.png (NOT guest rabbit!)")
	_check_strip_4_frames(bath_walk_path, "B7.1 bath_attendant")

	# =========================================================================
	# 2. B7.1 + B7.2: 1 Walk -> Serve -> Return Cycle + 1 Mid-Walk Cancel
	# =========================================================================
	var stage := Node3D.new()
	root.add_child(stage)

	# 2A. FacilityStaffActor3D (rabbit_spa): home -> walk to mat side -> towel -> walk home
	var spa_actor := FacilityStaffScript.new()
	_check(spa_actor.setup("rabbit_spa", Vector3(0.0, 0.05, 0.96), 0, false), "B7.2 rabbit_spa actor setup")
	stage.add_child(spa_actor)
	var work_started := [false]
	var work_pos_ok := [false]
	var target_mat := Vector3(-0.34, 0.05, 1.10)
	spa_actor.start_sequence("v_b7_1", "g_b7_1", [
		{
			"action": "towel",
			"duration": 0.35,
			"local_pos": target_mat,
			"flip_h": true,
			"on_start": func() -> void:
				work_started[0] = true
				work_pos_ok[0] = Vector2(spa_actor.position.x - target_mat.x, spa_actor.position.z - target_mat.z).length() <= 0.06,
		},
	])
	_check(spa_actor.current_action == "walk", "B7.2 rabbit_spa starts walking BEFORE working (got %s)" % spa_actor.current_action)
	_check(not work_started[0], "B7.2 towel does NOT fire before arriving at mat side")
	for _t in range(90):
		await process_frame
		if spa_actor.current_action == "idle" and work_started[0]:
			break
	_check(work_started[0] and work_pos_ok[0], "B7.2 rabbit_spa arrived at mat side before towel work")
	_check(spa_actor.get_walk_frame_advances() >= 2, "B7.2 rabbit_spa advanced walk frames genuinely (%d)" % spa_actor.get_walk_frame_advances())
	_check(Vector2(spa_actor.position.x, spa_actor.position.z - 0.96).length() <= 0.06, "B7.2 rabbit_spa walked back home after service")

	# 2B. Mid-walk cancel (rabbit_inn): cancel while walking -> stale callback invalidated, walks back home
	var inn_actor := FacilityStaffScript.new()
	_check(inn_actor.setup("rabbit_inn", Vector3(1.52, 0.08, 1.18), 1, true), "B7.2 rabbit_inn actor setup")
	stage.add_child(inn_actor)
	var stale_fired := [false]
	inn_actor.start_sequence("v_b7_cancel", "g_b7_cancel", [
		{
			"action": "linen",
			"duration": 0.5,
			"local_pos": Vector3(-0.62, 0.08, 1.32),
			"flip_h": true,
			"on_start": func() -> void: stale_fired[0] = true,
			"on_done": func() -> void: stale_fired[0] = true,
		},
	])
	await _pump(8)
	var mid_x: float = inn_actor.position.x
	_check(inn_actor.current_action == "walk" and mid_x < 1.50, "B7.2 rabbit_inn actively walking mid-route (x=%.2f)" % mid_x)
	inn_actor.cancel_sequence(true)
	_check(inn_actor.active_visit_id.is_empty(), "B7.2 mid-walk cancel cleared active_visit_id immediately")
	_check(inn_actor.current_action == "walk", "B7.2 mid-walk cancel walks back home (no teleport!)")
	for _t in range(90):
		await process_frame
		if inn_actor.current_action == "idle":
			break
	_check(not stale_fired[0], "B7.2 mid-walk cancel invalidated stale callbacks")
	_check(Vector2(inn_actor.position.x - 1.52, inn_actor.position.z - 1.18).length() <= 0.06, "B7.2 rabbit_inn returned home cleanly after cancel")

	# 2C. BathAttendant (B1 teal rabbit): walk -> prepare -> care -> depart -> clean -> walk home
	var bath_att := BathAttendantScript.new()
	bath_att.setup(Vector3(1.80, 0.0, 0.40), 0)
	stage.add_child(bath_att)
	var dummy_guest := HybridAnimal3D.new()
	bath_att.welcome("g_bath_1", dummy_guest)
	_check(bath_att.action == "walk", "B7.2 bath_attendant walks to dry edge on welcome (got %s)" % bath_att.action)
	for _t in range(60):
		await process_frame
		if bath_att.action == "prepare":
			break
	_check(bath_att.action == "prepare" and bath_att.get_walk_frame_advances() >= 1, "B7.2 bath_attendant arrived & entered prepare (walk_adv=%d)" % bath_att.get_walk_frame_advances())
	bath_att.depart("g_bath_1")
	for _t in range(120):
		await process_frame
		if bath_att.action == "idle":
			break
	_check(bath_att.action == "idle" and Vector2(bath_att.position.x - 1.80, bath_att.position.z - 0.40).length() <= 0.06, "B7.2 bath_attendant cleaned & walked home")
	dummy_guest.free()
	stage.queue_free()

	# =========================================================================
	# 3. HUD: 4 Top-Level Resources (Coins, Gems, Hearts, Sakura) @ 0 & Long Numbers
	#    Verified at BOTH 720x1280 and 720x1600 in the same session!
	# =========================================================================
	var save := root.get_node("SaveManager")
	save.save_dir_path = "user://b7_hud_%d" % Time.get_ticks_usec()
	save.save_file_path = save.save_dir_path + "/hud.json"
	save.backup_file_path = save.save_dir_path + "/hud.bak"
	save.temp_file_path = save.save_dir_path + "/hud.tmp"
	root.get_node("GameManager").initialize_app()
	var scene := load("res://scenes/a2/concept_a_slice.tscn") as PackedScene
	var world := scene.instantiate()
	root.add_child(world)
	await _pump(10)

	var econ := root.get_node("EconomyManager")
	var hud: Node = null
	for ch: Node in world.get_children():
		if ch is CanvasLayer and ch.has_method("render"):
			hud = ch
			break
	_check(hud != null, "HUD ConceptHUD found in concept_a_slice.tscn")

	if hud != null:
		# 3A: With 0 hearts (initial save)
		hud.call("refresh", root)
		await _pump(3)
		for res_sz: Vector2i in [Vector2i(720, 1280), Vector2i(720, 1600)]:
			root.size = res_sz
			hud.call("fit")
			await _pump(2)
			var p_coins := hud.find_child("TopCurrencyPill_coins", true, false) as Control
			var p_gems := hud.find_child("TopCurrencyPill_gems", true, false) as Control
			var p_hearts := hud.find_child("TopCurrencyPill_hearts", true, false) as Control
			var p_petals := hud.find_child("TopCurrencyPill_sakura_petals", true, false) as Control
			var i_coin := hud.find_child("TopCurrencyIcon_coins", true, false) as TextureRect
			var i_heart := hud.find_child("TopCurrencyIcon_hearts", true, false) as TextureRect
			var v_heart := hud.find_child("TopCurrencyValue_hearts", true, false) as Label
			var set_ico := hud.find_child("TopSettingsIcon", true, false) as Control
			var dup_glyph := hud.find_child("HeartGlyphBadge", true, false)
			_check(p_coins != null and p_gems != null and p_hearts != null and p_petals != null, "HUD %dx%d has all 4 currencies" % [res_sz.x, res_sz.y])
			_check(dup_glyph == null, "HUD %dx%d has ZERO duplicate glyph heart pill" % [res_sz.x, res_sz.y])
			_check(i_coin != null and i_coin.texture != null and i_coin.texture.resource_path.ends_with("assets/ui/ui_coin.png"), "HUD %dx%d unframed coin icon" % [res_sz.x, res_sz.y])
			_check(i_heart != null and i_heart.texture != null and i_heart.texture.resource_path.ends_with("assets/concept_a/ui/heart.png"), "HUD %dx%d heart icon -> ui/heart.png" % [res_sz.x, res_sz.y])
			_check(v_heart != null and v_heart.text == "0", "HUD %dx%d shows 0 hearts initially (got '%s')" % [res_sz.x, res_sz.y, v_heart.text if v_heart else ""])
			if p_coins != null and p_gems != null and p_hearts != null and p_petals != null and set_ico != null:
				var rc := p_coins.get_rect()
				var rg := p_gems.get_rect()
				var rh := p_hearts.get_rect()
				var rs := set_ico.get_rect()
				_check(rg.end.x + 8 <= rc.position.x and rc.end.x + 8 <= rh.position.x and rh.end.x + 8 <= p_petals.position.x and p_petals.get_rect().end.x < rs.position.x, "HUD %dx%d order Gems < Coins < Hearts < Sakura < Settings with zero overlap" % [res_sz.x, res_sz.y])
				_check(rs.end.x <= 720.0, "HUD %dx%d fits inside 720 logical width (right=%.1f)" % [res_sz.x, res_sz.y, rs.end.x])

		for sample in [[9999, "9999"], [1, "10k"], [8498, "18.5k"]]:
			econ.add_currency("hearts", sample[0], "hud_threshold")
			await _pump(4)
			var hearts := hud.find_child("TopCurrencyValue_hearts", true, false) as Label
			_check(hearts.text == sample[1], "HUD heart threshold " + hearts.text)

		# 3B: Long formatted numbers update live via EconomyManager
		econ.add_currency_bn("coins", BigNumber.new(4.318, 11), "b7_hud_test")
		econ.add_currency_bn("hearts", BigNumber.new(1.295, 8), "b7_hud_test")
		await _pump(4)
		var v_coins_l := hud.find_child("TopCurrencyValue_coins", true, false) as Label
		var v_hearts_l := hud.find_child("TopCurrencyValue_hearts", true, false) as Label
		_check(v_coins_l != null and v_coins_l.text.contains("b"), "HUD long coins updated live ('%s')" % (v_coins_l.text if v_coins_l else ""))
		_check(v_hearts_l != null and v_hearts_l.text.contains("m"), "HUD long hearts updated live ('%s')" % (v_hearts_l.text if v_hearts_l else ""))

	# =========================================================================
	# 4. Floating Service Reward: Strictly coin.png + "+431.8b" & heart.png + "+129.5m"
	# =========================================================================
	# Offscreen service rewards are culled. Place the fixture in the camera's view.
	var cam: Camera3D = world.camera_rig.camera
	var anchor := cam.project_position(root.get_visible_rect().get_center(), 10.0)
	world.call("_show_guest_rewards", "431.8b", "129.5m", anchor - Vector3.UP * 1.9)
	await _pump(3)
	var grp := world.find_child("ServiceRewardGroup", true, false) as VBoxContainer
	_check(grp != null, "Reward ServiceRewardGroup created")
	if grp != null:
		var r_c := grp.get_node_or_null("RewardRow_coins") as HBoxContainer
		var r_h := grp.get_node_or_null("RewardRow_hearts") as HBoxContainer
		var ic_c := grp.find_child("RewardIcon_coins", true, false) as TextureRect
		var ic_h := grp.find_child("RewardIcon_hearts", true, false) as TextureRect
		var lb_c := grp.find_child("RewardLabel_coins", true, false) as Label
		var lb_h := grp.find_child("RewardLabel_hearts", true, false) as Label
		_check(ic_c != null and ic_c.texture != null and ic_c.texture.resource_path.ends_with("ui/coin.png"), "Reward coin icon -> ui/coin.png")
		_check(ic_h != null and ic_h.texture != null and ic_h.texture.resource_path.ends_with("ui/heart.png"), "Reward heart icon -> ui/heart.png")
		_check(lb_c != null and lb_c.text == "+431.8b" and not lb_c.text.contains("xu"), "Reward coin text strictly '+431.8b' (got '%s')" % (lb_c.text if lb_c else ""))
		_check(lb_h != null and lb_h.text == "+129.5m" and not lb_h.text.contains("tim") and not lb_h.text.contains("♥"), "Reward heart text strictly '+129.5m' (got '%s')" % (lb_h.text if lb_h else ""))
		_check(grp.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Reward group does NOT block input")
		if r_c != null and r_h != null:
			_check(r_c.get_rect().end.y <= r_h.get_rect().position.y + 1.0, "Reward two rows do NOT overlap")
		var vp_w: float = root.get_visible_rect().size.x
		_check(grp.position.x >= 0.0 and grp.position.x + grp.size.x <= vp_w + 1.0, "Reward group does NOT overflow viewport width")

	print("B7_AND_HUD_SUMMARY fails=%d" % _fails.size())
	world.queue_free()
	await _pump(3)
	await root.get_node("GameManager").request_shutdown(0 if _fails.is_empty() else 1)
