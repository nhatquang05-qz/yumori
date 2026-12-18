extends SceneTree

## D5.4.6 Section 9 Verification: Exact Buff-Time Integral across 0.5s Idle Ticks
## Tests mid-tick activation, mid-tick expiry (0.3s, 0.1s), 30 FPS vs 60 FPS, pause/resume,
## rewarded ad showing, and background/foreground transitions.

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var fails: Array[int] = [0]
	var check := func(cond: bool, label: String) -> void:
		if not cond:
			fails[0] += 1
		print("[%s] %s" % ["PASS" if cond else "FAIL", label])

	var bm: Node = root.get_node_or_null("BuffManager")
	var econ: Node = root.get_node_or_null("EconomyManager")
	if bm == null or econ == null:
		print("[FAIL] Missing BuffManager/EconomyManager")
		quit(1)
		return
	econ.set("idle_production_enabled", true)

	# 1. Buff activated mid-tick (at t=0.4s of a 0.5s tick -> only 0.1s gets 2x => effective 0.6s)
	bm.call("reset_buffs")
	bm.call("advance_active_playtime", 0.4)
	bm.set("_gold_remaining_sec", 900.0)
	bm.call("advance_active_playtime", 0.1)
	var eff1: float = float(bm.call("consume_gold_effective_seconds", 0.5))
	check.call(absf(eff1 - 0.6) < 0.0005, "Mid-tick activation (0.4s unbuffed + 0.1s buffed) => 0.600s (got %.4f)" % eff1)

	# 2. Buff expires mid-tick with 0.3s remaining -> 0.3*2 + 0.2*1 = 0.8s
	bm.call("reset_buffs")
	bm.set("_gold_remaining_sec", 0.3)
	for _i in range(30): # 30 frames at 60 FPS = 0.5s
		bm.call("advance_active_playtime", 0.5 / 30.0)
	var eff2: float = float(bm.call("consume_gold_effective_seconds", 0.5))
	check.call(absf(eff2 - 0.8) < 0.0005, "Mid-tick expiry (0.3s remaining) => 0.800s (got %.4f)" % eff2)

	# 3. Buff expires mid-tick with 0.1s remaining -> 0.1*2 + 0.4*1 = 0.6s
	bm.call("reset_buffs")
	bm.set("_gold_remaining_sec", 0.1)
	for _i in range(15): # 15 frames at 30 FPS = 0.5s
		bm.call("advance_active_playtime", 0.5 / 15.0)
	var eff3: float = float(bm.call("consume_gold_effective_seconds", 0.5))
	check.call(absf(eff3 - 0.6) < 0.0005, "Mid-tick expiry (0.1s remaining) => 0.600s (got %.4f)" % eff3)

	# 4. Full 10.0s buff integral at 30 FPS vs 60 FPS over 12.0s elapsed -> exact 22.0s effective!
	for fps: int in [30, 60]:
		bm.call("reset_buffs")
		bm.set("_gold_remaining_sec", 10.0)
		var dt: float = 1.0 / float(fps)
		var accum: float = 0.0
		var total_eff: float = 0.0
		var total_time: float = 0.0
		while total_time < 12.0 - 0.0001:
			bm._process(dt)
			accum += dt
			total_time += dt
			if accum >= 0.5 - 0.00001:
				total_eff += float(bm.call("consume_gold_effective_seconds", accum))
				accum = 0.0
		if accum > 0.0001:
			total_eff += float(bm.call("consume_gold_effective_seconds", accum))
		check.call(absf(total_eff - 22.0) < 0.02, "%d FPS full 10s buff over 12s => exact 22.00s effective (got %.4f)" % [fps, total_eff])

	# 5. Pause / Resume, Rewarded Ad, Background / Foreground preserve exact integral
	bm.call("reset_buffs")
	bm.set("_gold_remaining_sec", 1.0)
	bm._process(0.2)
	bm._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	bm._process(0.2) # must NOT advance!
	bm._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	bm.set("_is_ad_showing", true)
	bm._process(0.2) # must NOT advance!
	bm.set("_is_ad_showing", false)
	bm._process(0.2)
	var eff5: float = float(bm.call("consume_gold_effective_seconds", 0.4))
	check.call(absf(eff5 - 0.8) < 0.001 and absf(float(bm.call("get_remaining_seconds", "gold")) - 0.6) < 0.001, "Pause/Ad/Background freeze buff cleanly (0.4s active -> 0.8s eff, 0.6s left)")

	print("SUMMARY: fails=%d" % fails[0])
	quit(0 if fails[0] == 0 else 1)
