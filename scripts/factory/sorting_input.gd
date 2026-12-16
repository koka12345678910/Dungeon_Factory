class_name SortingInput
extends Node
## Two-tap manual sorting: tap a resource on the belt, then tap the bin it belongs to.
## Also forwards taps on empty build slots. Selection state lives here, not in the item.
##
## Input contract (see docs/TECHNICAL_DESIGN.md): the project keeps Godot's
## `emulate_mouse_from_touch` ON and `emulate_touch_from_mouse` OFF, and this node reacts ONLY to
## the left-button press. A finger therefore produces exactly one handled event: the raw
## InputEventScreenTouch is ignored here, the release is ignored, extra fingers produce no
## emulated mouse events. As a last guard, a second press at the same spot within
## DUPLICATE_WINDOW_MS (no human double-taps that fast) is dropped, in case a device or
## plugin delivers the same tap twice.

const DUPLICATE_WINDOW_MS := 60
const DUPLICATE_DISTANCE := 24.0

var selected: ResourceItem = null

var _last_tap_ms := -100000
var _last_tap_position := Vector2.INF

@onready var _factory: FactoryController = get_parent()


func _unhandled_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	if not accept_tap(click.position, Time.get_ticks_msec()):
		return
	var local := _factory.make_input_local(click) as InputEventMouseButton
	handle_tap(local.position)


## Duplicate filter. `screen_position` in viewport pixels, `now_ms` from Time.get_ticks_msec().
func accept_tap(screen_position: Vector2, now_ms: int) -> bool:
	var duplicate := now_ms - _last_tap_ms < DUPLICATE_WINDOW_MS \
			and screen_position.distance_to(_last_tap_position) < DUPLICATE_DISTANCE
	if duplicate:
		return false
	_last_tap_ms = now_ms
	_last_tap_position = screen_position
	return true


## Handles a tap at a factory-local position. Public so tests can drive input.
func handle_tap(at: Vector2) -> void:
	if not _factory.visible:
		return  # hidden floor; its input processing is off as well
	_factory.field_tapped.emit()
	var item := _factory.pick_item(at)
	if item != null:
		_select(item)
		return
	var bin := _factory.pick_bin(at)
	if bin != null:
		if selected == null:
			bin.play_hint()
		elif _factory.try_manual_sort(selected, bin):
			_select(null)
		return
	var slot := _factory.pick_empty_slot(at)
	if slot != null:
		_factory.build_slot_tapped.emit(slot.slot_id)
		return
	_select(null)


func clear_selection() -> void:
	_select(null)


func _process(_delta: float) -> void:
	# Drop the selection when the item got auto-sorted or left the belt.
	if selected != null and (not is_instance_valid(selected) or selected.state != ResourceItem.State.ON_CONVEYOR):
		_select(null)


func _select(item: ResourceItem) -> void:
	if item == selected:
		return
	if selected != null and is_instance_valid(selected):
		selected.set_selected(false)
	selected = item
	if item != null:
		item.set_selected(true)
		_factory.sfx.emit(&"select")
		_factory.item_selected.emit(item.definition.id)
	_factory.set_bins_waiting(item != null)
