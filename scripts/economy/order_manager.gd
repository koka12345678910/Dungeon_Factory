class_name OrderManager
extends RefCounted
## Runs a sequence of orders, one at a time. Sales and production count from the moment the order becomes
## active. Manual sorts count from the start of the game, and goals that are a state of the game (machine
## built, upgrade owned, floor open) count even if reached earlier: buying automation early never hurts.
## Each reward is paid exactly once: an order is marked completed before the gold is added.

signal progress_changed(progress: int, target: int)
signal completed(order: OrderDefinition)
signal all_completed

## Active order; the last one when everything is done (see all_done).
var definition: OrderDefinition
var progress := 0
## Correct manual sorts since the new game began.
var manual_sorts := 0
var all_done: bool:
	get:
		return _index >= _sequence.size()

var _sequence: Array[OrderDefinition] = []
var _index := 0
var _completed: Array[StringName] = []
var _economy: EconomyManager
## Callable(goal: StringName, target_id: StringName) -> bool, answers state goals.
var _is_reached: Callable


func _init(sequence: Array[OrderDefinition], economy: EconomyManager, is_reached := Callable()) -> void:
	_sequence = sequence
	_economy = economy
	_is_reached = is_reached
	_select_current()


func get_target() -> int:
	return definition.amount if definition != null else 0


func get_sequence() -> Array[OrderDefinition]:
	return _sequence


func is_completed(order_id: StringName) -> bool:
	return _completed.has(order_id)


func completed_ids() -> Array[StringName]:
	return _completed


func record_sale(resource_id: StringName) -> void:
	_count(OrderDefinition.SELL, resource_id)


func record_produced(resource_id: StringName) -> void:
	_count(OrderDefinition.PRODUCE, resource_id)


func record_manual_sort() -> void:
	manual_sorts += 1
	if not all_done and definition.goal == String(OrderDefinition.MANUAL_SORT):
		progress = mini(manual_sorts, definition.amount)
		progress_changed.emit(progress, definition.amount)
		refresh()


## Completes the active order (and the following ones) whose goal is already reached.
## Call after purchases and after loading.
func refresh() -> void:
	while not all_done and _is_current_reached():
		progress = definition.amount
		_complete()


## Restores saved progress without paying finished orders again.
func restore(completed_list: Array[StringName], current_id: StringName, saved_progress: int, saved_manual_sorts := 0) -> void:
	manual_sorts = maxi(saved_manual_sorts, 0)
	_completed.clear()
	for order in _sequence:
		if completed_list.has(order.id):
			_completed.append(order.id)
	_select_current()
	if not all_done and definition.goal != String(OrderDefinition.MANUAL_SORT):
		# Progress belongs to one order; if the sequence changed since the save, it starts over.
		progress = clampi(saved_progress, 0, definition.amount - 1) if definition.id == current_id else 0
	progress_changed.emit(progress, get_target())


func get_state() -> Dictionary:
	return {
		"completed": _completed.map(func(id: StringName) -> String: return String(id)),
		"current": "" if all_done else String(definition.id),
		"progress": 0 if all_done else progress,
		"manual_sorts": manual_sorts,
	}


func _count(goal: StringName, target_id: StringName) -> void:
	if all_done or definition.goal != String(goal) or target_id != definition.target_id:
		return
	progress = mini(progress + 1, definition.amount)
	progress_changed.emit(progress, definition.amount)
	if progress >= definition.amount:
		_complete()
		refresh()


func _is_current_reached() -> bool:
	if definition.goal == String(OrderDefinition.MANUAL_SORT):
		return manual_sorts >= definition.amount
	return definition.is_state_goal() and _is_reached.is_valid() \
			and _is_reached.call(StringName(definition.goal), definition.target_id)


func _complete() -> void:
	var order := definition
	if _completed.has(order.id):
		return
	_completed.append(order.id)
	_select_current()
	var finished := all_done
	_economy.add(order.reward, false)
	completed.emit(order)
	if finished:
		all_completed.emit()
	progress_changed.emit(progress, get_target())


func _select_current() -> void:
	_index = 0
	while _index < _sequence.size() and _completed.has(_sequence[_index].id):
		_index += 1
	if _sequence.is_empty():
		definition = null
		return
	definition = _sequence[mini(_index, _sequence.size() - 1)]
	progress = definition.amount if all_done else 0
	if not all_done and definition.goal == String(OrderDefinition.MANUAL_SORT):
		progress = mini(manual_sorts, definition.amount)
