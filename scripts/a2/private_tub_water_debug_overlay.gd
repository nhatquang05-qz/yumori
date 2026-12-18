class_name PrivateTubWaterDebugOverlay
extends CanvasLayer

## Toggleable Debug Overlay for Private Bamboo Tub Visible-Water Centering (Fix 3).
## Toggle with F8 or via world.set_tub_water_debug_enabled(bool).
## Draws:
##   - Cyan outline of the true visible water mask (opening ∩ water − front cedar rim)
##   - Green crosshair at the exact target screen-space centroid
##   - Magenta dot + % error readout at each active bather's actual waterline anchor

var _world: Node = null
var _canvas: _OverlayCanvas = null


class _OverlayCanvas extends Control:
	var world_ref: Node = null

	func _draw() -> void:
		if world_ref == null or not is_instance_valid(world_ref):
			return
		var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
		if cam == null:
			return
		var fnodes: Dictionary = world_ref.get("_facility_nodes") as Dictionary
		var bathers: Dictionary = world_ref.get("_active_tub_bathers") as Dictionary
		var font: Font = ThemeDB.fallback_font

		for bid: String in ["private_bath", "private_bath_2", "private_bath_3"]:
			var finfo: Dictionary = fnodes.get(bid, {}) as Dictionary
			var vis: Node3D = finfo.get("built_vis", null) as Node3D
			if vis == null or not is_instance_valid(vis) or not vis.visible:
				continue
			var reg: Dictionary = PrivateTubWaterGeometry.get_visible_water_region(vis, cam)
			if not bool(reg.get("valid", false)):
				continue

			# 1. Draw visible water outline polygon (cyan)
			var outline_w: PackedVector3Array = reg.get("outline_world", PackedVector3Array()) as PackedVector3Array
			if outline_w.size() >= 3:
				var pts := PackedVector2Array()
				for wp: Vector3 in outline_w:
					pts.append(cam.unproject_position(wp))
				pts.append(pts[0])
				draw_polyline(pts, Color(0.10, 0.92, 0.96, 0.92), 2.0, true)

			# 2. Draw visible water bounding box (faint cyan) & target centroid crosshair (green)
			var rect: Rect2 = reg.get("screen_rect", Rect2()) as Rect2
			if rect.size.x > 1.0 and rect.size.y > 1.0:
				draw_rect(rect, Color(0.10, 0.92, 0.96, 0.30), false, 1.0)
			var cen: Vector2 = reg.get("centroid_screen", Vector2.ZERO) as Vector2
			draw_line(cen + Vector2(-9, 0), cen + Vector2(9, 0), Color(0.15, 0.98, 0.30, 0.95), 2.0)
			draw_line(cen + Vector2(0, -9), cen + Vector2(0, 9), Color(0.15, 0.98, 0.30, 0.95), 2.0)
			draw_circle(cen, 3.5, Color(0.15, 0.98, 0.30, 0.95))

			# 3. Draw active guest's actual waterline anchor & exact % error if bathing in this tub
			for gid: Variant in bathers.keys():
				var rec: Dictionary = bathers[gid] as Dictionary
				if str(rec.get("building_id", "")) != bid:
					continue
				var anim: HybridAnimal3D = rec.get("animal", null) as HybridAnimal3D
				if anim == null or not is_instance_valid(anim):
					continue
				var f_idx: int = anim.sprite_3d.frame if anim.sprite_3d != null else 0
				var fh: bool = anim.sprite_3d.flip_h if anim.sprite_3d != null else false
				var err: Dictionary = PrivateTubWaterGeometry.measure_screen_centering_error(vis, cam, anim.global_position, anim.species_id, f_idx, fh)
				if bool(err.get("valid", false)):
					var wl_s: Vector2 = err["waterline_screen"] as Vector2
					draw_line(cen, wl_s, Color(1.0, 0.95, 0.2, 0.9), 1.5)
					draw_circle(wl_s, 4.5, Color(1.0, 0.22, 0.72, 0.95))
					if font != null:
						var lbl := "%s[%s F%d] dX=%.1f%% dY=%.1f%%" % [
							bid, anim.species_id, f_idx, float(err["err_x_pct"]), float(err["err_y_pct"])
						]
						draw_string(font, Vector2(rect.position.x, rect.position.y - 8.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 1.0, 1.0, 0.95))


func setup(world: Node) -> void:
	_world = world
	layer = 40
	visible = false
	_canvas = _OverlayCanvas.new()
	_canvas.name = "TubWaterOverlayCanvas"
	_canvas.world_ref = world
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)


func set_enabled(enabled: bool) -> void:
	visible = enabled
	set_process(enabled)
	if enabled and _canvas != null:
		_canvas.queue_redraw()


func _process(_delta: float) -> void:
	if visible and _canvas != null:
		_canvas.queue_redraw()
