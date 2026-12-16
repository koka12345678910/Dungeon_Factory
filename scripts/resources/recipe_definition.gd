class_name RecipeDefinition
extends Resource
## A processing recipe: `inputs` -> `outputs` over `duration` seconds.
## Several inputs are supported (e.g. 2 Iron Ingot + 1 Wood Plank -> 1 Iron Sword).

@export var id: StringName
## resource id -> amount consumed per batch
@export var inputs: Dictionary[StringName, int] = {}
## resource id -> amount produced per batch
@export var outputs: Dictionary[StringName, int] = {}
@export var duration := 2.0


func uses(resource_id: StringName) -> bool:
	return inputs.has(resource_id)
