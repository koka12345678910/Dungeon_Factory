class_name MachineDefinition
extends Resource
## A buildable machine: price, art, the scene that implements it and (optionally) its recipe.
## A new machine type is usually just a new .tres in data/machines/.

@export var id: StringName
@export var display_name := ""
@export_multiline var description := ""
@export var cost := 0
@export_file("*.png") var texture_path := ""
## Placeholder colour used while the texture is missing.
@export var color := Color.GRAY
## Scene whose root extends FactoryMachine.
@export var scene: PackedScene
## Only for ProcessingMachine scenes.
@export var recipe: RecipeDefinition
## How many inputs may wait in front of a ProcessingMachine.
@export var queue_capacity := 4
