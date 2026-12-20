extends RefCounted
## Non-paying walkers. All anchors use the same UV axes as world_layout_a21.
## Each district stays on one bank. No bridge, interest point or D1 bookings.
const HIGH_LIMIT := 33
const LOW_LIMIT := 22
const STRIDE := AnimalBehaviorController3D.GUEST_STRIDE_M
# Stop offsets are outside service footprints. The last list contains approaches,
# never destinations. A visible approach is unavailable for spawning/removal.
const DISTRICTS := [
	["main_onsen", 5, [[-3,5],[-1.6,5],[0,5.4],[2,5],[4,5.8],[-5.8,4.8],[-7.7,0],[-2,-7],[0,-7]],
		[[-11,-12],[-12,1],[-3,12],[-11,-22]]],
	["main_onsen_2", 2, [[-5,6],[-3,6],[-1,6.3],[3,6],[5,4],[-4,-5]],
		[[-10,1],[-11,-15],[-12,12],[-20,12]]],
	["guest_house", 4, [[-3,6],[0,6],[2,6.3],[5,6],[7,7],[9,6],[10.5,6],[13,6],[16,6],[18,-3.8]],
		[[-11,-12],[-1,-13],[-20,-12],[-11,-5]]],
	["food_stall", 4, [[-2,6],[1,6],[3,6.3],[6,6],[8,6],[10,6],[11.4,6],[13,6],[12,9],[10,16],[8.5,17],[6,17]],
		[[-11,-2],[-3,2],[-20,0],[-19,22]]],
	["massage_house", 2, [[-4,-11],[0,-13],[3,-12],[-4,6],[-2,6],[1,6],[3,6],[4,7]],
		[[11,10],[11,-22],[12,15]]],
	["tea_house", 3, [[-4,-5],[-2,-5],[1,-5],[3,-5],[-4,6],[-1,6],[2,6],[-3,17],[-1,17],[2,17],[-9,16]],
		[[11,1],[10,3],[4,34],[6,27]]],
]

var world: Node
var spawner: GuestSpawner3D
var rng := RandomNumberGenerator.new()
var open_count := 0
var people := {}
var zones := []
var serial := 0
var goal := 0
var clock := 0.0
var refresh := 0.0
var next_add := 1.0
var leader: WeakRef
var follow_at := 0.0
const GATE_DISTRICT := 5
var iteration := 0
var map: RID
var routes := {}
var holds := {}
var queried := false
var check_traffic := 0.0

static func budget(count: int, active: int, target: int, tutorial_done: bool, low: bool) -> int:
	if not tutorial_done or count < 1:
		return 0
	var total := 7 if count <= 3 else 12 if count <= 6 else 18 if count <= 10 else 25 if count <= 14 else 33
	return maxi(0, mini(total, LOW_LIMIT if low else HIGH_LIMIT) - maxi(active, target))

func setup(w: Node) -> void:
	world = w
	spawner = w.guest_spawner
	map = w.get_world_3d().navigation_map
	rng.randomize()

func clear() -> void:
	for id in people.keys():
		remove(id)
	leader = null
	routes.clear()
	zones.clear()
	holds.clear()

func invite(animal: HybridAnimal3D) -> void:
	if not world or leader or people.size() >= goal or clock < next_add - 0.65:
		return
	leader = weakref(animal)
	follow_at = clock + rng.randf_range(0.65, 1.15)

func rebuild() -> void:
	routes.clear()
	zones.clear()
	var blocked := PackedVector3Array()
	for bid in world._layout.sites:
		for marker in world._layout.sites[bid].local:
			if marker in ["entry","exit"] or marker.begins_with("Q"):
				blocked.append(world._on_ground(world._site(bid, marker)))
	for spec in DISTRICTS:
		var stops := PackedVector3Array()
		var gates := PackedVector3Array()
		var center: Vector2 = world._site(spec[0])
		for offset in spec[2]:
			var p: Vector3 = world._on_ground(center + world._uv(offset))
			var point := NavigationServer3D.map_get_closest_point(map, p)
			if p.distance_to(point) < 0.55 and free_of(point, blocked, 1.3):
				stops.append(point)
		for uv in spec[3]:
			var p: Vector3 = world._on_ground(world._uv(uv))
			var point := NavigationServer3D.map_get_closest_point(map, p)
			if p.distance_to(point) < 1.0 and free_of(point, blocked, 1.0):
				gates.append(point)
		zones.append({"site":spec[0], "limit":spec[1], "stops":stops, "gates":gates, "count":0})
	holds.clear()
	for r in people.values():
		r.point = r.actor.global_position
		r.cache = false
		zones[r.zone].count += 1
		r.path = PackedVector3Array()
		r.rest = 0.0
		r.actor.plant_feet_idle()
		world._moments.stop(r.id)

func free_of(p: Vector3, points: PackedVector3Array, radius: float) -> bool:
	for other in points:
		if p.distance_squared_to(other) < radius * radius:
			return false
	return true

func vacant(p: Vector3) -> bool:
	for a in spawner.active_animals:
		if a.global_position.distance_squared_to(p) < 1.65:
			return false
	for r in people.values():
		if r.actor.global_position.distance_squared_to(p) < 1.55:
			return false
	return true

func outside(p: Vector3) -> bool:
	var cam: Camera3D = world.camera_rig.camera
	var rect := cam.get_viewport().get_visible_rect()
	return not rect.grow(rect.size.y * 0.09).has_point(cam.unproject_position(p))

func available_budget() -> int:
	var tutorial: Node = world._moments.tutorial
	return budget(open_count, spawner.active_animals.size(), spawner.target_guest_budget,
		tutorial != null and tutorial.is_completed(), world._moments.actions.low)

func tick(dt: float) -> void:
	if not world or not map.is_valid():
		return
	clock += dt
	queried = false
	if clock >= refresh:
		refresh = clock + 2.3
		goal = available_budget()
		var keep := 0
		for r in people.values():
			if not r.leaving:
				keep += 1
				if keep > goal or not world.facility_registry.is_facility_operational(zones[r.zone].site):
					r.leaving = true
	# A construction rebake can close a path between population checks.
	if goal > 0 or not people.is_empty():
		var version := NavigationServer3D.map_get_iteration_id(map)
		if version != iteration and version > 0:
			iteration = version
			rebuild()
	if zones.is_empty():
		return
	if leader and clock >= follow_at:
		var friend = leader.get_ref()
		leader = null
		if is_instance_valid(friend) and people.size() < mini(goal, available_budget()) and friend != world._vip_animal:
			var pos: Vector3 = friend.global_position + world._world(Vector2(1.35,0.35))
			var start := NavigationServer3D.map_get_closest_point(map, pos)
			if start.distance_to(pos) < 0.55 and outside(start) and vacant(start):
				add(GATE_DISTRICT, start, true)
	if clock >= next_add and not leader and people.size() < goal and people.size() < available_budget():
		next_add = clock + rng.randf_range(1.3,2.1)
		spawn()
	if people.is_empty():
		return
	if clock >= check_traffic:
		check_traffic = clock + 0.3
		traffic()
	for id in people.keys():
		advance(people[id], dt)

# Only companions yield. Sample nearby feet in a small spatial grid at 3 Hz.
func cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x),floori(p.z))

func traffic() -> void:
	var grid := {}
	for a in spawner.active_animals:
		grid[cell(a.global_position)] = a.global_position
	for r in people.values():
		if r.path.is_empty():
			grid[cell(r.actor.global_position)] = r.actor.global_position
	for r in people.values():
		if r.path.is_empty():
			continue
		var pos: Vector3 = r.actor.global_position
		var ahead := pos.move_toward(r.path[r.step], 0.56)
		var key := cell(ahead)
		var busy := false
		for x in range(key.x-1,key.x+2):
			for y in range(key.y-1,key.y+2):
				var k := Vector2i(x,y)
				if grid.has(k) and ahead.distance_squared_to(grid[k]) < 0.65:
					busy = true
		# A bounded pause for a passing guest. Never block a crossing.
		if busy and clock > r.resume + 1.8:
			r.resume = clock + 0.5
			r.actor.plant_feet_idle()
		grid[cell(pos)] = pos

func spawn() -> void:
	var best := INF
	var index := -1
	var start := Vector3.ZERO
	for i in zones.size():
		var z: Dictionary = zones[i]
		if z.count >= mini(z.limit, z.stops.size()-1) or not world.facility_registry.is_facility_operational(z.site):
			continue
		var local := 0
		var center: Vector3 = world._on_ground(world._site(z.site) + Vector2(0,5))
		for a in spawner.active_animals:
			if a.global_position.distance_squared_to(center) < 49:
				local += 1
		var score: float = (z.count + local * 0.35) / z.limit + i * 0.06 + rng.randf() * 0.08
		if score >= best:
			continue
		var offset := rng.randi()
		for j in z.gates.size():
			var p: Vector3 = z.gates[(j+offset)%z.gates.size()]
			if outside(p) and vacant(p):
				start = p
				index = i
				best = score
				break
	if index >= 0:
		add(index, start, false)

func add(index: int, start: Vector3, friend: bool) -> void:
	var z: Dictionary = zones[index]
	if z.count >= mini(z.limit, z.stops.size()-1) or not world.facility_registry.is_facility_operational(z.site):
		return
	var actor := spawner.create_sightseer(start, rng)
	if not actor:
		return
	serial += 1
	var id := "guest/walk_%d" % serial
	var speed := clampf(actor.species_data.move_speed / 48.0, 0.78, 1.32) * rng.randf_range(0.92, 1.08)
	z.count += 1
	people[id] = {"actor":actor,"id":id,"zone":index,"speed":speed,"point":start,"resume":-2.0,"cache":not friend,
		"path":PackedVector3Array(),"step":0,"rest":0.0,"leaving":false,"friend":friend,
		"visits":rng.randi_range(4,7),"flip":0.0,"retry":0.0}
	next_add = clock + rng.randf_range(1.3,2.1)

func remove(id: String) -> void:
	var r: Dictionary = people[id]
	world._moments.forget(id)
	if holds.get(r.point) == r.id:
		holds.erase(r.point)
	zones[r.zone].count -= 1
	if is_instance_valid(r.actor):
		r.actor.queue_free()
	people.erase(id)

# Only query between anchors, once per pair per nav bake. Reject any path
# entering a bridge's approach, including long straight segments over a deck.
func route(start: Vector3, end: Vector3, cache: bool) -> PackedVector3Array:
	if routes.has(start) and routes[start].has(end):
		return routes[start][end]
	queried = true
	var path := NavigationServer3D.map_get_path(map, start, end, true)
	if path.size() < 2 or path[-1].distance_to(end) > 0.4:
		return PackedVector3Array()
	for bridge in world._layout.bridges.values():
		var mid: Vector3 = world._world(world._uv(bridge.mid))
		for i in range(1,path.size()):
			var near := Geometry3D.get_closest_point_to_segment(mid,path[i-1],path[i])
			if near.distance_squared_to(mid) < 13.0:
				return PackedVector3Array()
	if cache:
		if not routes.has(start):
			routes[start] = {}
		routes[start][end] = path
	return path

func choose(r: Dictionary) -> void:
	var z: Dictionary = zones[r.zone]
	var actor: HybridAnimal3D = r.actor
	if r.leaving and outside(actor.global_position):
		remove(r.id)
		return
	var dest := Vector3.ZERO
	var best := INF
	for p: Vector3 in (z.gates if r.leaving else z.stops):
		var distance := actor.global_position.distance_to(p)
		if distance < 2.0 or holds.has(p) or not vacant(p):
			continue
		var score := distance if r.friend else absf(distance - 6.0) + rng.randf_range(0,6)
		if r.leaving and not outside(p):
			score += 40
		if score < best:
			best = score
			dest = p
	if is_inf(best):
		r.retry = clock + 0.7
		return
	var path := route(r.point,dest,r.cache)
	if path.is_empty():
		r.retry = clock + 0.6
		if outside(actor.global_position):
			remove(r.id)
		return
	world._moments.stop(r.id)
	if holds.get(r.point) == r.id:
		holds.erase(r.point)
	holds[dest] = r.id
	r.point = dest
	r.path = path
	r.step = 1
	r.friend = false
	r.cache = true
	actor.begin_walk_step("walk",STRIDE)

func advance(r: Dictionary, dt: float) -> void:
	if r.path.is_empty():
		r.rest -= dt
		if r.rest <= 0 and not queried and clock >= r.retry:
			choose(r)
		return
	var actor: HybridAnimal3D = r.actor
	if clock < r.resume:
		return
	if not actor.is_walk_stride_active():
		actor.begin_walk_step("walk",STRIDE)
	var p := actor.global_position
	var target: Vector3 = r.path[r.step]
	target.y = p.y
	var next := p.move_toward(target,dt*r.speed)
	var moved := next - p
	var dx := moved.dot(world.camera_rig.camera.global_basis.x)
	if absf(dx) > dt*0.35 and clock >= r.flip:
		actor.sprite_3d.flip_h = dx < 0
		r.flip = clock + 0.24
	next.y = spawner.ground_height.call(next)
	actor.global_position = next
	actor.advance_walk_stride(moved.length(),STRIDE,"walk")
	if next.x != target.x or next.z != target.z:
		return
	r.step += 1
	if r.step < r.path.size():
		return
	r.path = PackedVector3Array()
	actor.plant_feet_idle()
	if r.leaving:
		if outside(next):
			remove(r.id)
		return
	r.rest = rng.randf_range(3.5,7.5)
	r.visits -= 1
	r.leaving = r.visits <= 0
	var moments = world._moments
	for other in people.values():
		if other.id == r.id or other.rest < 2.3 or moments.owner.has(other.id):
			continue
		if next.distance_to(other.actor.global_position) < 2.1 and moments.actions.begin(r.id,"chat",r.rest,true):
			moments.start(r.id,"chat",[actor,other.actor],[r.id,other.id])
			return
	actor.sprite_3d.flip_h = next.dot(world.camera_rig.camera.global_basis.x) > 0
	if moments.actions.begin(r.id,"photo",r.rest,true):
		moments.start(r.id,"photo",[actor],[r.id])
