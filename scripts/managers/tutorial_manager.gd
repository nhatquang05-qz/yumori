extends Node

## State-Machine Tutorial Foundation (Phase 4.0).
## 8 Steps:
##  1. WELCOME -> 2. OBSERVE_FIRST_GUEST -> 3. COMPLETE_SERVICE -> 4. RECEIVE_REVENUE
##  -> 5. UPGRADE_BUILDING -> 6. OPEN_COLLECTION -> 7. INTRODUCE_QUESTS -> 8. COMPLETED.
## Supports skipping and persistent progress without requiring final UI overlays yet.

signal tutorial_step_changed(step: int, step_name: String)
signal tutorial_finished(skipped: bool)

enum Step {
	WELCOME = 0,
	OBSERVE_FIRST_GUEST = 1,
	COMPLETE_SERVICE = 2,
	RECEIVE_REVENUE = 3,
	UPGRADE_BUILDING = 4,
	OPEN_COLLECTION = 5,
	INTRODUCE_QUESTS = 6,
	COMPLETED = 7,
}

const STEP_NAMES: Array[String] = [
	"WELCOME",
	"OBSERVE_FIRST_GUEST",
	"COMPLETE_SERVICE",
	"RECEIVE_REVENUE",
	"UPGRADE_BUILDING",
	"OPEN_COLLECTION",
	"INTRODUCE_QUESTS",
	"COMPLETED",
]

var current_step: Step = Step.WELCOME
var skipped: bool = false


func reset_tutorial() -> void:
	current_step = Step.WELCOME
	skipped = false
	tutorial_step_changed.emit(int(current_step), get_step_name())


func is_completed() -> bool:
	return current_step == Step.COMPLETED


func get_step_name(step: Step = current_step) -> String:
	return STEP_NAMES[clampi(int(step), 0, STEP_NAMES.size() - 1)]


func advance_step() -> bool:
	if current_step == Step.COMPLETED:
		return false
	current_step = (int(current_step) + 1) as Step
	tutorial_step_changed.emit(int(current_step), get_step_name())
	if current_step == Step.COMPLETED:
		tutorial_finished.emit(false)
	return true


func complete_step_if_current(expected_step: Step) -> bool:
	if current_step != expected_step:
		return false
	return advance_step()


func skip_tutorial() -> void:
	if current_step == Step.COMPLETED:
		return
	skipped = true
	current_step = Step.COMPLETED
	tutorial_step_changed.emit(int(current_step), get_step_name())
	tutorial_finished.emit(true)


func export_save_data() -> Dictionary:
	return {
		"step": int(current_step),
		"skipped": skipped,
	}


func load_from_save(save_data: Dictionary) -> void:
	var state: Variant = save_data.get("state", {})
	var tut: Variant = (state as Dictionary).get("tutorial", {}) if (state is Dictionary) else {}
	if tut is Dictionary and not (tut as Dictionary).is_empty():
		var d: Dictionary = tut as Dictionary
		current_step = clampi(int(d.get("step", 0)), 0, int(Step.COMPLETED)) as Step
		skipped = bool(d.get("skipped", false))
	else:
		current_step = Step.WELCOME
		skipped = false
