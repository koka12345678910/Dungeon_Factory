class_name OrderManager
extends RefCounted
## Tracks the current order. The reward is paid exactly once.

signal progress_changed(progress: int, target: int)
signal completed(reward: int)

var definition: OrderDefinition
var progress := 0
var rewarded := false

var _economy: EconomyManager


func _init(order: OrderDefinition, economy: EconomyManager) -> void:
	definition = order
	_economy = economy


func get_target() -> int:
	return definition.amount if definition else 0


## Called for every sale. Only sales of the order's resource count.
func record_sale(resource_id: StringName) -> void:
	if definition == null or rewarded or resource_id != definition.resource_id:
		return
	progress = mini(progress + 1, definition.amount)
	progress_changed.emit(progress, definition.amount)
	if progress >= definition.amount:
		_complete()


## Restores saved progress without paying the reward a second time.
func restore(saved_progress: int, saved_rewarded: bool) -> void:
	if definition == null:
		return
	progress = clampi(saved_progress, 0, definition.amount)
	rewarded = saved_rewarded
	progress_changed.emit(progress, definition.amount)
	if progress >= definition.amount and not rewarded:
		_complete()


func _complete() -> void:
	if rewarded:
		return
	rewarded = true
	_economy.add(definition.reward, false)
	completed.emit(definition.reward)
