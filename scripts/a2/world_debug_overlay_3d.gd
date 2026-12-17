class_name WorldDebugOverlay3D
extends Node3D

## Development-only 3D + HUD Simulation Debug Visualizer (toggle via F3; disabled in release builds).
## Renders:
##  - Active guest navigation paths, destinations, state, actual velocity & stuck counters
##  - Bridge connections & safe corridor lines
##  - Facility entrance/exit/queue/service markers & live occupancy / utilization metrics

var enabled: bool = false
var _world: Node3D = null
var _lines_mi: MeshInstance3D = null
var _panel_layer: CanvasLayer = null
var _stats_label: Label = null
var _refresh_accum: float = 0.0


func setup(world: Node3D) -> void:
	_world = world
	if not OS.is_debug_build():
		set_process(false)
		return
	_lines_mi = MeshInstance3D.new()
	_lines_mi.name = "DebugNavLines3D"
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	_lines_mi.mesh = im
	_lines_mi.material_override = mat
	_lines_mi.visible = false
	add_child(_lines_mi)

	_panel_layer = CanvasLayer.new()
	_panel_layer.name = "DebugOverlayHUD"
	_panel_layer.layer = 60
	_panel_layer.visible = false
	add_child(_panel_layer)

	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.06, 0.04, 0.80)
	bg.position = Vector2(12, 128)
	bg.size = Vector2(540, 520)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_layer.add_child(bg)

	_stats_label = Label.new()
	_stats_label.position = Vector2(20, 134)
	_stats_label.size = Vector2(524, 508)
	_stats_label.add_theme_font_size_override("font_size", 12)
	_stats_label.add_theme_color_override("font_color", Color("fff3d4"))
	_stats_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_layer.add_child(_stats_label)


func toggle() -> void:
	set_enabled(not enabled)


func set_enabled(on: bool) -> void:
	if not OS.is_debug_build():
		enabled = false
		return
	enabled = on
	if _lines_mi != null:
		_lines_mi.visible = enabled
	if _panel_layer != null:
		_panel_layer.visible = enabled
	if get_tree() != null:
		for br: Node in get_tree().get_nodes_in_group("master_bridges_3d"):
			if br.has_method("set_debug_overlay"):
				br.call("set_debug_overlay", enabled)
	if enabled:
		_redraw()


func _process(delta: float) -> void:
	if not enabled or _world == null:
		return
	_refresh_accum += delta
	if _refresh_accum >= 0.25:
		_refresh_accum = 0.0
		_redraw()


func _redraw() -> void:
	if _lines_mi == null or _world == null:
		return
	var im: ImmediateMesh = _lines_mi.mesh as ImmediateMesh
	if im == null:
		return
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINES)

	var lines_text: PackedStringArray = []
	var econ: Node = get_tree().get_root().get_node_or_null("EconomyManager")
	if econ != null and econ.has_method("get_balance_formatted"):
		var ips: BigNumber = econ.call("get_income_per_second_bn") as BigNumber
		lines_text.append("ECONOMY: %s Coins | %s" % [str(econ.call("get_balance_formatted", "coins")), ips.format_rate()])

	# Draw guest destinations & velocities
	var spawner: GuestSpawner3D = _world.get_node_or_null("GuestSpawner3D") as GuestSpawner3D
	if spawner != null:
		var stuck_sum: int = 0
		var active_g: int = 0
		for gid: String in spawner.active_controllers.keys():
			var ctrl: AnimalBehaviorController3D = spawner.active_controllers[gid] as AnimalBehaviorController3D
			if ctrl == null or not is_instance_valid(ctrl):
				continue
			active_g += 1
			stuck_sum += ctrl.stuck_recoveries
			var anim: HybridAnimal3D = ctrl.get_parent() as HybridAnimal3D
			if anim == null or not is_instance_valid(anim):
				continue
			var p0: Vector3 = anim.global_position + Vector3(0.0, 0.35, 0.0)
			var p1: Vector3 = ctrl._target_pos + Vector3(0.0, 0.35, 0.0)
			im.surface_set_color(Color.YELLOW if ctrl._yielding_for_bridge else Color.AQUA)
			im.surface_add_vertex(p0)
			im.surface_add_vertex(p1)
			if active_g <= 6:
				lines_text.append("  %s [%s] v=%.2f anim=%s stuck=%d" % [
					gid, ctrl.get_state_name(), ctrl.actual_speed_mps, anim.current_state, ctrl.stuck_recoveries
				])
		lines_text.insert(1, "GUESTS: %d active | total_stuck_recoveries=%d" % [active_g, stuck_sum])

	# Draw facility entrance / queue / exit markers
	var reg: FacilityRegistry3D = _world.get_node_or_null("FacilityRegistry3D") as FacilityRegistry3D
	if reg != null:
		var util: Dictionary = reg.get_utilization_report()
		lines_text.append("FACILITIES (%d):" % util.size())
		var shown: int = 0
		for iid: String in reg.get_all_facility_ids():
			var f: Dictionary = reg.get_facility(iid)
			if not bool(f.get("unlocked", false)):
				continue
			var ep: Vector3 = f["entrance_pos"] as Vector3
			im.surface_set_color(Color.LIME)
			im.surface_add_vertex(ep)
			im.surface_add_vertex(ep + Vector3.UP * 1.4)
			for qp: Vector3 in (f["queue_positions"] as Array):
				im.surface_set_color(Color.ORANGE)
				im.surface_add_vertex(qp)
				im.surface_add_vertex(qp + Vector3.UP * 0.9)
			var u: Dictionary = util[iid] as Dictionary
			if shown < 12:
				lines_text.append("  %s: occ=%d/%d res=%d q=%d/%d vis=%d w=%.1fs stale=%.0fs stf=%s nf=%d" % [
					iid, int(u["occupied"]), int(u["capacity"]), int(u["reserved"]),
					int(u["queued"]), int(u["queue_capacity"]), int(u["completed_visits"]),
					float(u["avg_wait_sec"]), float(u["time_since_last_visit_sec"]),
					"Y" if bool(u["staff_available"]) else "N", int(u["nav_failures"])
				])
				shown += 1
		var recent_sel: Array[Dictionary] = reg.get_recent_selection_diagnostics(3)
		if not recent_sel.is_empty():
			lines_text.append("RECENT SELECTIONS:")
			for s_row: Dictionary in recent_sel:
				lines_text.append("  t=%.1f %s -> %s (score=%.1f, cands=%d)" % [
					float(s_row["t"]), str(s_row["guest"]), str(s_row["selected"]),
					float(s_row["score"]), int(s_row["candidates"])
				])

	im.surface_end()
	if _stats_label != null:
		_stats_label.text = "\n".join(lines_text)
