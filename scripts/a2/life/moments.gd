extends RefCounted
## Purely visual. Never advances a journey or owns a service slot.
var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/life_anchors.json"))
var actions := preload("res://scripts/a2/life/quiet_actions.gd").new()
var rng := RandomNumberGenerator.new()
var world: Node
var garden: Node3D
var tutorial: Node
var waiting := {}
var playing := {}
var owner := {}
var staff := {}
var props := {}
var smoke: CPUParticles3D
var previous := ""
var night := 0.0

func setup(w: Node) -> void:
	world = w
	garden = w.get_node("Vegetation")
	tutorial = w.get_node_or_null("/root/TutorialManager")
	rng.seed = 29007
	for key in ["camera","matcha","broom","cloth","watering_can","grill","hydrangea","dango","kettle"]:
		props[key] = load("res://assets/life/"+key+".png")
	for id in data.staff_candidates:
		var actor = w.facility_staff_actors.get(id)
		if id == "tea_house":
			actor = w.tea_pavilion.server_actor
		if not is_instance_valid(actor):
			continue
		actor.work_started.connect(stop.bind("staff/"+id))
		staff[id] = {"actor":actor,"home":actor.position,"delay":rng.randf_range(8,14)}
	var tea = w.tea_pavilion.pavilion_root
	card(tea,"hydrangea",Vector3(-2.01,0.02,-0.31))
	card(tea,"dango",Vector3(1.28,0.51,0.12))
	card(tea,"kettle",Vector3(-1.09,0.51,-0.87))
	var kitchen = w._facility_nodes.food_stall_2.built_vis
	card(kitchen,"grill",Vector3(1.47,0.49,0.67))
	smoke = w._make_a2_particle_emitter("GrillSmoke","terrain/steam",Vector3(1.47,0.86,0.67),Vector3(0.09,0,0.03),4,1.7,Vector3(0.12,0.55,0),Vector3.ZERO,Vector2(0.21,0.42),0.26)
	kitchen.add_child(smoke)
	smoke.mesh.material.albedo_color = Color(1,0.81,0.61,0.26)

func card(parent: Node, key: String, pos: Vector3) -> Sprite3D:
	var sp := Sprite3D.new()
	sp.texture = props[key]
	sp.name = "Life_"+key
	sp.pixel_size = data.props_width_m[key]/sp.texture.get_width()
	sp.position = pos
	sp.shaded = true
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	var pivot: Array = data.pivots_top_left.get(key,[0.5,0.97])
	sp.offset = Vector2(0.5-pivot[0],pivot[1]-0.5)*sp.texture.get_size()
	parent.add_child(sp)
	return sp

func settings(low: bool, reduced: bool) -> void:
	actions.low = low
	actions.reduced = reduced
	actions.tick(0)
	for id in playing.keys():
		if actions.pose(id).is_empty():
			stop(id)
	if smoke:
		smoke.visible = not reduced
		smoke.emitting = smoke.is_visible_in_tree()

func hook(ctrl: AnimalBehaviorController3D) -> void:
	var cb := changed.bind(ctrl)
	if not ctrl.fsm.state_changed.is_connected(cb):
		ctrl.fsm.state_changed.connect(cb)
		ctrl.tree_exiting.connect(forget.bind("guest/"+ctrl.guest_id),CONNECT_ONE_SHOT)

func forget(id: String) -> void:
	waiting.erase(id)
	stop(id)
	actions.forget(id)

func remaining(ctrl: AnimalBehaviorController3D) -> float:
	return ctrl.fsm.state_duration_sec-ctrl.fsm.state_elapsed_sec

func changed(_old: int, _state: int, ctrl: AnimalBehaviorController3D) -> void:
	var id := "guest/"+ctrl.guest_id
	waiting.erase(id)
	stop(id)
	if ctrl.get_state() not in [AnimalStateMachine3D.State.RELAXING,AnimalStateMachine3D.State.INTERACTING]:
		return
	if world._guest_active_plan.has(ctrl.guest_id) or not ctrl.current_point or not data.scenic.has(ctrl.current_point.point_id):
		return
	if actions.reduced or (tutorial and tutorial.is_active()) or ctrl.get_parent()==world._vip_animal:
		return
	var point := ctrl.current_point.point_id
	var actor: HybridAnimal3D = ctrl.get_parent()
	if actor.current_state not in ["idle","sit","happy","relax"]:
		return
	waiting[id] = ctrl
	if rng.randi_range(0,2)!=0:
		return
	for peer in waiting:
		if peer == id or owner.has(peer) or waiting[peer].current_point != ctrl.current_point:
			continue
		var other: HybridAnimal3D = waiting[peer].get_parent()
		if other == world._vip_animal or other.current_state not in ["idle","sit","happy","relax"]:
			continue
		var gap := other.global_position.distance_to(actor.global_position)
		if gap>=0.8 and gap<=1.8 and actions.begin(id,"chat",minf(remaining(ctrl),remaining(waiting[peer])),true):
			start(id,"chat",[actor,other],[id,peer])
			return
	var choices: Array = data.scenic[point].duplicate()
	if choices.size()>1:
		choices.erase(previous)
	var key: String = choices[rng.randi_range(0,choices.size()-1)]
	if actions.begin(id,key,remaining(ctrl),true):
		previous = key
		start(id,key,[actor],[id])

func seat_taken(id: String) -> bool:
	for peer in waiting:
		if peer!=id and waiting[peer].current_point==waiting[id].current_point:
			return true
	return false

func start(id: String, key: String, actors: Array, ids: Array) -> void:
	var state := {"actors":actors,"ids":ids,"old":[],"prop":null,"dots":[]}
	playing[id] = state
	for i in actors.size():
		owner[ids[i]] = id
		var sp: AnimatedSprite3D = actors[i].sprite_3d
		state.old.append({"anim":sp.animation,"flip":sp.flip_h,"own":sp.animation,"offset":sp.offset})
		if key=="chat":
			sp.flip_h = garden.to_local(actors[i].global_position).x > garden.to_local(actors[1-i].global_position).x
		elif key=="watch" and waiting[id].current_point.point_id=="rest_koi_bench":
			sp.flip_h = false
			if sp.sprite_frames.has_animation("sit") and not seat_taken(id):
				sp.play("sit")
				state.old[i].own = sp.animation
	var item: String = {"photo":"camera","tea":"matcha","water":"watering_can","wipe":"cloth","sweep":"broom"}.get(key,"")
	if item.is_empty():
		return
	var prop := card(garden,item,Vector3.ZERO)
	state.prop = prop
	state.pivot = data.pivots_top_left[item]
	prop.shaded = false
	if key in ["water","photo"]:
		for i in (3 if key=="water" else 1):
			var dot := Sprite3D.new()
			dot.texture = ConceptArt.texture("water/falls_spray")
			dot.pixel_size = (0.11 if key=="water" else 0.25)/dot.texture.get_width()
			dot.visible = false
			dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			prop.get_parent().add_child(dot)
			state.dots.append(dot)

func stop(member: String) -> void:
	var id: String = owner.get(member,member)
	actions.cancel(id)
	if not playing.has(id):
		return
	var state: Dictionary = playing[id]
	playing.erase(id)
	for obj in state.dots+[state.prop]:
		if is_instance_valid(obj):
			obj.hide()
			obj.queue_free()
	for i in state.ids.size():
		owner.erase(state.ids[i])
		if not id.begins_with("guest/") or not is_instance_valid(state.actors[i]):
			continue
		var sp: AnimatedSprite3D = state.actors[i].sprite_3d
		var old: Dictionary = state.old[i]
		if is_instance_valid(sp) and sp.animation==old.own:
			sp.flip_h = old.flip
			sp.offset = old.offset
			if old.anim!=old.own:
				sp.play(old.anim)

func available(id: String) -> bool:
	var f: Dictionary = world.facility_registry.get_facility(id)
	if f.is_empty() or not f.unlocked or not f.operational or not f.staff_available:
		return false
	if not f.occupied.is_empty() or not f.queue_reservations.is_empty() or not f.reservations.is_empty() or not world._facility_active_visits.get(id,[]).is_empty():
		return false
	var actor = staff[id].actor
	if not actor.is_visible_in_tree() or actor.position.distance_to(staff[id].home)>0.12:
		return false
	if actor is StaffActor3D:
		return not actor.is_walking and not actor.carrying_dish and actor._work_timer<=0 and actor.animal.current_state=="idle"
	return not actor.is_busy() and actor.active_visit_id.is_empty() and actor.current_action=="idle" and not actor._walk_active and not actor._walk_returning_home and not actor._watermill_mode

func tick(dt: float) -> void:
	actions.tick(dt)
	if smoke and smoke.visible:
		smoke.emitting = smoke.is_visible_in_tree()
	if actions.reduced:
		return
	for site in staff:
		staff[site].delay -= dt
		if staff[site].delay>0:
			continue
		staff[site].delay = rng.randf_range(8,14)
		var key: String = data.staff_candidates[site]
		var id: String = "staff/"+site
		if actions.begin(id,key,4,available(site) and not (tutorial and tutorial.is_active())):
			var actor = staff[site].actor
			start(id,key,[actor.animal if actor is StaffActor3D else actor],[id])
	for id in playing.keys():
		var pose := actions.pose(id)
		if pose.is_empty() or (tutorial and tutorial.is_active()) or (id.begins_with("staff/") and not available(id.trim_prefix("staff/"))):
			stop(id)
			continue
		draw_pose(playing[id],pose)

func draw_pose(state: Dictionary, p: Dictionary) -> void:
	var actor = state.actors[0]
	if p.action=="chat":
		for i in 2:
			var sp: AnimatedSprite3D = state.actors[i].sprite_3d
			var anim := "happy" if int(p.u*4)%2==i else "idle"
			if sp.animation!=state.old[i].own:
				stop(state.ids[i])
				return
			if sp.animation!=anim and sp.sprite_frames.has_animation(anim):
				sp.play(anim)
				state.old[i].own = sp.animation
		return
	var prop: Sprite3D = state.prop
	if not prop:
		return
	var side := -1.0 if actor.sprite_3d.flip_h else 1.0
	var hand := Vector3(0.16,0.37,0.16)
	if actor is HybridAnimal3D:
		hand.y = {"rabbit":0.34,"capybara":0.41,"otter":0.39,"bear":0.46}.get(actor.species_id,0.38)
	if p.action=="sweep":
		hand = Vector3(0.27,0.50,0.26)
	elif p.action=="wipe":
		hand = Vector3(0.16,0.46,0.95) if actor.role_id=="cat_ramen" else Vector3(0.13,0.47,-0.55)
	elif p.action=="water":
		side = -1.0
		hand = Vector3(0.20,0.67,0.19)
	prop.flip_h = side<0 if p.action!="water" else false
	var pivot: Array = state.pivot
	prop.offset.x = (0.5-pivot[0])*prop.texture.get_width()*(-1 if prop.flip_h else 1)
	prop.rotation.z = p.roll_rad*(1 if p.action=="water" else side)
	prop.position = prop.get_parent().to_local(actor.global_position)+Vector3((hand.x+p.offset_m.x)*side,hand.y+p.offset_m.y,hand.z)
	prop.modulate = Color.WHITE.lerp(Color(0.86,0.83,0.79),night)
	for i in state.dots.size():
		var dot: Sprite3D = state.dots[i]
		dot.visible = p.shutter or p.pour
		dot.position = prop.position+Vector3(0,0.04,0.04)
		if p.pour:
			var u := fposmod(p.u*6+i/3.0,1.0)
			var lip := prop.transform * Vector3(-0.246,-0.089,0.026)
			dot.position = lip+Vector3(-0.025*u,-0.39*u*u,0)
