class_name ResourceTransfer
extends RefCounted
## Logical link that moves one product (iron ingots) from floor 1 to floor 2.
## SELL: everything is sold as before. SUPPLY: products go into a limited buffer; whatever does not
## fit is sold at the normal price. Switching modes never touches what is already stored.

signal changed

enum Mode { SELL, SUPPLY }

const MODE_NAMES := {Mode.SELL: "sell", Mode.SUPPLY: "supply_forge"}

var resource_id: StringName
var capacity := 12
var mode := Mode.SELL:
	set(value):
		if value != mode:
			mode = value
			changed.emit()
var stored: int:
	get:
		return _stored

var _stored := 0
## Items on their way to the buffer.
var _reserved := 0


func _init(id: StringName, buffer_capacity: int) -> void:
	resource_id = id
	capacity = maxi(buffer_capacity, 1)


## Books a place for a product. False = sell it instead.
func try_reserve(id: StringName) -> bool:
	if mode != Mode.SUPPLY or id != resource_id or _stored + _reserved >= capacity:
		return false
	_reserved += 1
	return true


func deliver() -> void:
	_reserved = maxi(_reserved - 1, 0)
	_stored = mini(_stored + 1, capacity)
	changed.emit()


## Takes one item out of the buffer for the second floor.
func take() -> bool:
	if _stored <= 0:
		return false
	_stored -= 1
	changed.emit()
	return true


func mode_name() -> String:
	return MODE_NAMES[mode]


## Items still flying to the buffer are saved as already stored.
func get_state() -> Dictionary:
	return {"mode": mode_name(), "stored": _stored + _reserved}


func restore(state: Dictionary) -> void:
	_stored = clampi(int(state.get("stored", 0)), 0, capacity)
	_reserved = 0
	mode = Mode.SUPPLY if state.get("mode", "") == MODE_NAMES[Mode.SUPPLY] else Mode.SELL
	changed.emit()
