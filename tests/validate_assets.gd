extends SceneTree

## CLI Asset Validation Tool for Yumori.
## Run with:
##   Godot --headless --path . --script res://tests/validate_assets.gd


func _init() -> void:
	call_deferred("_run_validation")


func _run_validation() -> void:
	print("=== Yumori Asset Validation ===")
	var issues: Array[Dictionary] = AssetValidator.validate_registry_file(AssetRegistry.DEFAULT_REGISTRY_PATH, true)
	if issues.is_empty():
		print("ASSET VALIDATION PASSED (0 issues).")
		quit(0)
	else:
		printerr("ASSET VALIDATION FAILED (%d issues):" % issues.size())
		for item: Dictionary in issues:
			printerr("  [%s] (%s) %s" % [item["code"], item["asset_id"], item["message"]])
		quit(1)
