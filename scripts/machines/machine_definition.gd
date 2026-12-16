class_name MachineDefinition
extends Resource
## A buildable machine: price, art, the scene that implements it and (optionally) its recipe.
## A new machine type is usually just a new .tres in data/machines/.

@export var id: StringName
@export var display_name := ""
@export_multiline var description := ""
@export var cost := 0
@export_file("*.png") var texture_path := ""
## Shift of the art inside its slot, when the visual axis is not the middle of the picture.
@export var art_offset := Vector2.ZERO
## Pulsing glow over the crystal of belt machines (AutomaticSorter): where it is in the art and its colour.
@export var glow_offset := Vector2(0, -50)
@export var glow_color := Color(0.8, 0.45, 1.0)
## Placeholder colour used while the texture is missing.
@export var color := Color.GRAY
## Scene whose root extends FactoryMachine.
@export var scene: PackedScene
## Only for ProcessingMachine scenes. No inputs = produces continuously (sawmill).
@export var recipe: RecipeDefinition
## How many inputs of one type may wait in front of a ProcessingMachine.
@export var queue_capacity := 4
## Per-type limits (resource id -> places); types not listed use queue_capacity.
@export var input_capacity: Dictionary[StringName, int] = {}
## true = products go onto this floor's belt instead of being sold.
@export var output_to_belt := false
