extends RefCounted

## Yumori D5.7.8.2 — Unified 2D Facility Interior & Seating Descriptor.
## Single source of truth per facility for origin, floor height, table/counter footprint,
## staff anchor, seat anchors, occlusion layering, and QA debug anchor rendering.

const FacilitySeat2D := preload("res://prototype_2d/scripts/facility_seat_2d.gd")
const IsoProjection2D := preload("res://prototype_2d/scripts/iso_projection_2d.gd")
const ResortPaths := preload("res://prototype_2d/scripts/resort_paths.gd")

var building_id: String = ""
var facility_type: String = ""
var origin: Vector3 = Vector3.ZERO
var floor_y: float = 0.0
var has_seats: bool = false
var table_center: Vector3 = Vector3.ZERO
var table_half_uv: Vector2 = Vector2.ZERO
var table_surface_y: float = 0.44
var has_table: bool = false
var staff_anchor: Vector3 = Vector3.ZERO
var seats: Array = []


static func from_dict(bid: String, d: Dictionary):
	var fi = new()
	fi.building_id = bid
	fi.facility_type = str(d.get("facility_type", bid))
	fi.origin = FacilitySeat2D._v3(d.get("origin", [0.0, 0.0, 0.0]))
	fi.floor_y = float(d.get("floor_y", 0.0))
	fi.has_seats = bool(d.get("has_seats", false))
	if d.has("table_center") and d["table_center"] is Array:
		fi.table_center = FacilitySeat2D._v3(d["table_center"])
		var th: Array = d.get("table_half_uv", [0.55, 0.35])
		fi.table_half_uv = Vector2(float(th[0]), float(th[1]))
		fi.table_surface_y = float(d.get("table_surface_y", 0.44))
		fi.has_table = true
	fi.staff_anchor = FacilitySeat2D._v3(d.get("staff_anchor", d.get("origin", [0.0, 0.0, 0.0])))
	for sd: Dictionary in d.get("seats", []):
		fi.seats.append(FacilitySeat2D.from_dict(sd))
	return fi


func to_registry_slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in seats:
		out.append(s.to_registry_slot())
	return out


func get_seat(seat_idx: int):
	for s in seats:
		if s.seat_idx == seat_idx:
			return s
	return null


func draw_debug_overlay(canvas: CanvasItem, proj: IsoProjection2D, cam_rig: Node2D, entry_pos: Vector3) -> void:
	## QA-only visual overlay (NEVER active in normal gameplay!).
	if cam_rig == null or proj == null:
		return
	var to_scr := func(wp: Vector3) -> Vector2:
		return cam_rig.call("world_to_screen", wp) as Vector2

	# Walkable corridor from entry to each seat (cyan)
	var ent_scr: Vector2 = to_scr.call(entry_pos)
	canvas.draw_circle(ent_scr, 6.0, Color(0.2, 0.9, 1.0, 0.9))
	for s in seats:
		var seat_scr: Vector2 = to_scr.call(s.world_pos)
		canvas.draw_line(ent_scr, seat_scr, Color(0.2, 0.9, 1.0, 0.65), 2.0, true)
		# Seat floor anchor (green ring)
		canvas.draw_arc(seat_scr, 12.0, 0.0, TAU, 24, Color(0.2, 1.0, 0.35, 0.95), 2.5, true)
		# Sitting contact height marker (yellow cross)
		var contact_wp: Vector3 = (s.world_pos as Vector3) + Vector3(0.0, float(s.surface_height), 0.0)
		var contact_scr: Vector2 = to_scr.call(contact_wp)
		canvas.draw_line(contact_scr + Vector2(-8, 0), contact_scr + Vector2(8, 0), Color(1.0, 0.92, 0.15, 0.95), 2.5)
		canvas.draw_line(contact_scr + Vector2(0, -8), contact_scr + Vector2(0, 8), Color(1.0, 0.92, 0.15, 0.95), 2.5)
		# Facing direction arrow toward table/counter (magenta)
		var face_scr: Vector2 = to_scr.call(s.face_pos)
		var dir2 := (face_scr - contact_scr).normalized()
		canvas.draw_line(contact_scr, contact_scr + dir2 * 26.0, Color(1.0, 0.3, 0.85, 0.95), 2.5, true)
		# Food anchor (orange dot)
		if s.has_food_anchor:
			var food_scr: Vector2 = to_scr.call(s.food_anchor)
			canvas.draw_circle(food_scr, 5.5, Color(1.0, 0.55, 0.1, 0.95))

	# Table boundary (red isometric diamond/rect)
	if has_table and table_half_uv.length_squared() > 0.01:
		var tc_uv := ResortPaths.uv(table_center)
		var corners := PackedVector2Array()
		for off: Vector2 in [
			Vector2(-table_half_uv.x, -table_half_uv.y),
			Vector2( table_half_uv.x, -table_half_uv.y),
			Vector2( table_half_uv.x,  table_half_uv.y),
			Vector2(-table_half_uv.x,  table_half_uv.y),
			Vector2(-table_half_uv.x, -table_half_uv.y),
		]:
			var wp := ResortPaths.world(tc_uv + off)
			wp.y = floor_y
			corners.append(to_scr.call(wp))
		canvas.draw_polyline(corners, Color(1.0, 0.25, 0.2, 0.9), 2.5, true)
