class_name OrderDefinition
extends Resource
## "Sell N of resource X" order with a one-time gold reward.

@export var id: StringName
@export var display_name := ""
@export_multiline var description := ""
## Short text for the top bar, e.g. "Ingots".
@export var short_label := ""
@export var resource_id: StringName
@export var amount := 5
@export var reward := 30
