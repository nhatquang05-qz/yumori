extends SceneTree

const Crowd := preload("res://scripts/a2/life/resort_crowd.gd")

func _initialize() -> void:
	var cases := {0:0, 1:7, 3:7, 4:12, 6:12, 7:18, 10:18, 11:25, 14:25, 15:33, 18:33}
	for count in cases:
		assert(Crowd.budget(count, 0, 0, true, false) == cases[count])
		assert(Crowd.budget(count, 0, 0, false, false) == 0)
	assert(Crowd.budget(3, 10, 11, true, false) == 0)
	assert(Crowd.budget(15, 16, 14, true, false) == 17)
	assert(Crowd.budget(15, 7, 16, true, false) == 17)
	assert(Crowd.budget(15, 7, 16, true, true) == 6)
	assert(Crowd.budget(15, 24, 16, true, true) == 0)
	print("PASS crowd tiers, tutorial, D1 headroom, LOW")
	quit()
