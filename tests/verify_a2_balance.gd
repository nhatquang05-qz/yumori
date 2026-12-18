extends SceneTree
func _initialize():
	var b := GameplayBalance.new()
	assert(b.load_from_json())
	for pair in [[99999,"99999"],[100000,"100k"],[999999,"1m"],[1000000,"1m"],[1000000000,"1b"],[1000000000000,"1t"]]:
		assert(BigNumber.from_int(pair[0]).format()==pair[1])
	var items: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/buildings.json")).buildings
	for item in items:
		if item.base_income_per_sec<=0: continue
		for level in [1,24,25,49,50,100,999,1000,10000]:
			var rev := b.compute_idle_income_per_sec_bn(1,level,"service",0,item.income_growth)
			var next := b.compute_idle_income_per_sec_bn(1,level+1,"service",0,item.income_growth)
			assert(next.gt(rev) and next.lt(rev.mul_float(item.cost_growth)))
	print("Balance and units OK")
	quit()
