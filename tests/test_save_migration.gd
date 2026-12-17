extends SceneTree

## Save Migration (v0/v1/v2/v3 -> v4), Backup Recovery on Corrupted Save & Non-Destructive BigNumber Preservation.

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Save Migration v0..v3 -> v4 & Recovery Verification ===")
	var save_mgr: Node = get_root().get_node_or_null("SaveManager")
	_assert(save_mgr != null, "SaveManager missing.")
	if save_mgr == null:
		_finish()
		return

	var orig_dir: String = save_mgr.save_dir_path
	var orig_file: String = save_mgr.save_file_path
	var orig_bak: String = save_mgr.backup_file_path
	var orig_tmp: String = save_mgr.temp_file_path

	save_mgr.save_dir_path = "user://test_mig_saves"
	save_mgr.save_file_path = "user://test_mig_saves/save.json"
	save_mgr.backup_file_path = "user://test_mig_saves/save.bak"
	save_mgr.temp_file_path = "user://test_mig_saves/save.tmp"

	# 1. v0 -> v4 migration
	var v0: Dictionary = {"state": {"custom_v0": "preserved"}}
	var m0: Dictionary = save_mgr.migrate_save_data(v0)
	_assert(int(m0["meta"]["save_version"]) == 4 and str(m0["state"]["custom_v0"]) == "preserved", "v0->v4 migration failed.")
	for req_key: String in ["economy", "buildings", "progression", "offline", "collection", "staff", "quests", "tutorial"]:
		_assert(m0["state"].has(req_key), "v0->v4 missing state.%s." % req_key)

	# 2. v2 -> v4 preserves existing coins/gems/stats into both legacy int & BigNumber without resetting
	var v2: Dictionary = {
		"meta": {"save_version": 2},
		"state": {
			"economy": {
				"initialized": true,
				"balances": {"coins": 9999, "gems": 77},
				"statistics": {"total_revenue_coins": 5432, "total_guests_served": 88}
			}
		}
	}
	var m2: Dictionary = save_mgr.migrate_save_data(v2)
	_assert(int(m2["meta"]["save_version"]) == 4, "v2->v4 version mismatch.")
	_assert(int(m2["state"]["economy"]["balances"]["coins"]) == 9999, "v2->v4 reset existing coins!")
	_assert(int(m2["state"]["economy"]["balances"]["gems"]) == 77, "v2->v4 reset existing gems!")
	var bn_coins: BigNumber = BigNumber.from_dict(m2["state"]["economy"].get("balances_bn", {}).get("coins", {}))
	_assert(bn_coins.to_int_clamped() == 9999, "v2->v4 failed to migrate coins to balances_bn!")

	# 3. Corrupted primary save -> automatic fallback recovery from .bak!
	save_mgr.reset_save()
	save_mgr.save_game(m2) # writes m2 to primary
	save_mgr.save_game(m2) # rotates valid m2 into .bak
	var bad: FileAccess = FileAccess.open(save_mgr.save_file_path, FileAccess.WRITE)
	bad.store_string("{CORRUPTED_JSON_BROKEN!!!")
	bad.close()

	var recovered: Dictionary = save_mgr.load_game()
	_assert(int(recovered["state"]["economy"]["balances"]["coins"]) == 9999, "Corrupted save failed to recover from .bak!")

	# Cleanup
	for p: String in [save_mgr.save_file_path, save_mgr.backup_file_path, save_mgr.temp_file_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var abs_d: String = ProjectSettings.globalize_path(save_mgr.save_dir_path)
	if DirAccess.dir_exists_absolute(abs_d):
		DirAccess.remove_absolute(abs_d)

	save_mgr.save_dir_path = orig_dir
	save_mgr.save_file_path = orig_file
	save_mgr.backup_file_path = orig_bak
	save_mgr.temp_file_path = orig_tmp

	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("ALL SAVE MIGRATION & RECOVERY CHECKS PASSED.")
		quit(0)
	else:
		printerr("SAVE MIGRATION FAILED (%d):" % _failures.size())
		for m: String in _failures:
			printerr("  - %s" % m)
		quit(1)
