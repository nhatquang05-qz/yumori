class_name WorldDebugOverlay
extends Node2D

## Development-only coordinate, bounds, navigation, and building slot debug overlay.
## Automatically disabled in release builds (OS.is_debug_build() == false).
## Uses lightweight _draw() with zero per-frame node or texture allocations.

@export var show_debug_markers: bool = false:
	set(value):
		show_debug_markers = value
		_sync_visibility()

var world_coordinates: WorldCoordinates = null
var world_navigation: WorldNavigation = null
var building_slot_manager: BuildingSlotManager = null


func _ready() -> void:
	z_index = 100
	_sync_visibility()


func set_debug_enabled(enabled: bool) -> void:
	show_debug_markers = enabled


func is_debug_active() -> bool:
	return OS.is_debug_build() and show_debug_markers


func refresh() -> void:
	if is_debug_active():
		queue_redraw()


func _sync_visibility() -> void:
	var active: bool = is_debug_active()
	visible = active
	if active:
		queue_redraw()


func _draw() -> void:
	if not is_debug_active():
		return

	# World bounds outline.
	if world_coordinates != null:
		draw_rect(world_coordinates.world_bounds, Color(0.2, 0.85, 1.0, 0.7), false, 3.0)

	# Walkable and blocked navigation polygons.
	if world_navigation != null:
		for poly: PackedVector2Array in world_navigation.walkable_zones:
			_draw_closed_polyline(poly, Color(0.25, 0.9, 0.45, 0.65), 2.0)
		for poly: PackedVector2Array in world_navigation.get_all_blocked_polygons():
			_draw_closed_polyline(poly, Color(0.95, 0.3, 0.3, 0.75), 2.0)

	# Building slot foot anchors and interaction rects.
	if building_slot_manager != null:
		var font: Font = ThemeDB.fallback_font
		for slot: BuildingSlot in building_slot_manager.get_all_slots():
			var pos: Vector2 = slot.global_position
			var rect: Rect2 = slot.get_world_interaction_rect()
			var color: Color = Color(0.95, 0.85, 0.2, 0.85) if slot.is_unlocked() else Color(0.85, 0.5, 0.2, 0.7)

			draw_rect(rect, color, false, 2.0)
			draw_line(pos + Vector2(-10.0, 0.0), pos + Vector2(10.0, 0.0), color, 2.0)
			draw_line(pos + Vector2(0.0, -10.0), pos + Vector2(0.0, 10.0), color, 2.0)

			if font != null:
				draw_string(font, pos + Vector2(12.0, -8.0), slot.get_slot_id(), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, color)


func _draw_closed_polyline(poly: PackedVector2Array, color: Color, width: float) -> void:
	if poly.size() < 2:
		return
	var closed := PackedVector2Array(poly)
	closed.append(poly[0])
	draw_polyline(closed, color, width, false)
