extends Node3D
## Local +X is the crossing direction. This standalone demonstrator does not rebake the game map.
@export var span := 5.6
@export var width := 2.6
@export var rise := 0.48
const STEPS := 16

func point(t: float,z:float) -> Vector3:
	return Vector3((t-0.5)*span,rise*sin(t*PI),z)

func get_deck_elevation_at(world_pos: Vector3) -> float:
	var local := to_local(world_pos)
	if absf(local.z)>width/2.0 or absf(local.x)>span/2.0: return -1
	var t := clampf(local.x/span+0.5,0,1)*STEPS
	var i := mini(floori(t),STEPS-1)
	local.y = lerpf(point(float(i)/STEPS,0).y,point(float(i+1)/STEPS,0).y,t-i)
	return to_global(local).y

func faces() -> PackedVector3Array:
	var triangles := PackedVector3Array()
	for i in STEPS:
		var t := float(i)/STEPS
		var u := float(i+1)/STEPS
		var a := point(t,-width/2)
		var b := point(u,-width/2)
		var c := point(u,width/2)
		var d := point(t,width/2)
		triangles.append_array([a,b,c,a,c,d])
	return triangles

func get_walkable_nav_faces() -> PackedVector3Array:
	return global_transform * faces()

func _ready() -> void:
	$Entry.position = point(0,0)
	$Exit.position = point(1,0)
	var poly := ConcavePolygonShape3D.new()
	poly.backface_collision = true
	poly.set_faces(faces())
	var collision := CollisionShape3D.new()
	collision.shape = poly
	$Body.add_child(collision)
	for side in [-1,1]:
		for i in STEPS:
			var a := point(float(i)/STEPS,side*(width/2+0.07))
			var b := point(float(i+1)/STEPS,side*(width/2+0.07))
			var rail := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(a.distance_to(b)+0.02,0.88,0.14)
			rail.shape = shape
			rail.position = (a+b)/2+Vector3.UP*0.44
			rail.rotation.z = atan2(b.y-a.y,b.x-a.x)
			$Body.add_child(rail)
