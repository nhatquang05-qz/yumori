extends RefCounted

## Lightweight 2D World-XZ Spatial Hash for O(1) neighbor queries in local crowd avoidance.
## Rebuilt in O(N) once per frame (<0.02 ms for 30 guests).

const CELL_SIZE := 2.0
var _cells: Dictionary = {} # Vector2i -> Array[Node]


func clear() -> void:
	_cells.clear()


func insert(guest: Node, world_pos: Vector3) -> void:
	var c := Vector2i(int(floorf(world_pos.x / CELL_SIZE)), int(floorf(world_pos.z / CELL_SIZE)))
	if not _cells.has(c):
		_cells[c] = [guest]
	else:
		(_cells[c] as Array).append(guest)


func query_neighbors(world_pos: Vector3, radius: float, exclude_guest: Node = null) -> Array:
	var out: Array = []
	var cx: int = int(floorf(world_pos.x / CELL_SIZE))
	var cz: int = int(floorf(world_pos.z / CELL_SIZE))
	var r_cells: int = maxi(1, int(ceilf(radius / CELL_SIZE)))
	var r2: float = radius * radius
	for dz in range(-r_cells, r_cells + 1):
		for dx in range(-r_cells, r_cells + 1):
			var key := Vector2i(cx + dx, cz + dz)
			if not _cells.has(key):
				continue
			for g in (_cells[key] as Array):
				if g == exclude_guest or not is_instance_valid(g):
					continue
				var gp: Vector3 = g.world_pos
				var ddx: float = gp.x - world_pos.x
				var ddz: float = gp.z - world_pos.z
				if ddx * ddx + ddz * ddz <= r2:
					out.append(g)
	return out
