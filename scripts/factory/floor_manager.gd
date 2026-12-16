class_name FloorManager
extends Node
## Owns the open production floors. Every floor exists exactly once from the moment it is opened;
## switching only changes which one is shown. All open floors are simulated on every step.

signal floor_added(floor: FactoryController)
signal shown_changed(floor_id: StringName)

var transfer: ResourceTransfer
var shown_id: StringName = &""

## Floor id -> its factory, in the order the floors were opened.
var _floors: Dictionary[StringName, FactoryController] = {}
var _data: GameData
var _economy: EconomyManager
var _area := Rect2()


func setup(data: GameData, economy: EconomyManager, first_floor: FactoryController) -> void:
	_data = data
	_economy = economy
	transfer = ResourceTransfer.new(data.balance.transfer_resource, data.balance.transfer_capacity)
	var first := data.floors_in_order()[0]
	_register(first.id, first_floor)
	shown_id = first.id


func step(delta: float) -> void:
	for floor: FactoryController in _floors.values():
		floor.step(delta)


func is_open(floor_id: StringName) -> bool:
	return _floors.has(floor_id)


func open_ids() -> Array[StringName]:
	return _floors.keys()


func get_floor(floor_id: StringName) -> FactoryController:
	return _floors.get(floor_id)


func all() -> Array[FactoryController]:
	return _floors.values()


func shown() -> FactoryController:
	return _floors[shown_id]


## Creates the floor, connects the ingot transfer and keeps it hidden. False if that is impossible.
func open(floor_id: StringName) -> bool:
	var def: FloorDefinition = _data.floors.get(floor_id)
	if def == null or is_open(floor_id) or def.scene == null or not def.scene.can_instantiate():
		return false
	var node := def.scene.instantiate()
	var floor := node as FactoryController
	if floor == null:
		push_error("FloorManager: scene of floor '%s' must extend FactoryController" % floor_id)
		if node != null:
			node.free()
		return false
	add_child(floor)
	_register(floor_id, floor)
	(_floors[_data.floors_in_order()[0].id] as FactoryController).connect_transfer_out(transfer)
	floor.connect_transfer_in(transfer)
	floor.set_shown(false)
	if _area.has_area():
		floor.fit_to_area(_area)
	return true


func show_floor(floor_id: StringName) -> bool:
	if not is_open(floor_id) or floor_id == shown_id:
		return false
	shown().set_shown(false)
	shown_id = floor_id
	shown().set_shown(true)
	shown_changed.emit(floor_id)
	return true


func fit_to_area(area: Rect2) -> void:
	_area = area
	for floor: FactoryController in _floors.values():
		floor.fit_to_area(area)


func has_machine(machine_id: StringName) -> bool:
	return get_machine(machine_id) != null


func get_machine(machine_id: StringName) -> FactoryMachine:
	for floor: FactoryController in _floors.values():
		var machine := floor.get_machine(machine_id)
		if machine != null:
			return machine
	return null


## The open floor with a free slot for this machine, or null.
func floor_with_slot_for(machine_id: StringName) -> FactoryController:
	for floor: FactoryController in _floors.values():
		if floor.find_free_slot_for(machine_id) != null:
			return floor
	return null


func _register(floor_id: StringName, floor: FactoryController) -> void:
	floor.floor_id = floor_id
	floor.setup(_data, _economy)
	_floors[floor_id] = floor
	floor_added.emit(floor)
