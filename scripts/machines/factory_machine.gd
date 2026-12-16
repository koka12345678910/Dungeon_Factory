class_name FactoryMachine
extends Node2D
## Base class for anything built into a BuildSlot.

@export var display_size := Vector2(160, 170)
## Shifts the art so its visual axis (chimney, hopper) sits on the slot centre; from the definition.
var art_offset := Vector2.ZERO
## Where incoming items fly to, relative to the machine.
@export var input_offset := Vector2(-50, -55)
## Where produced items appear, relative to the machine.
@export var output_offset := Vector2(0, 80)

var definition: MachineDefinition
var factory: FactoryController


func setup(def: MachineDefinition, owner_factory: FactoryController) -> void:
	definition = def
	factory = owner_factory
	art_offset = def.art_offset
	queue_redraw()


func get_texture_path() -> String:
	return definition.texture_path if definition != null else ""


func get_color() -> Color:
	return definition.color if definition != null else Color.GRAY
