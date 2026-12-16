class_name FloorDefinition
extends Resource
## A production floor: its scene, its machines, and what it takes to open it.

@export var id: StringName
@export var display_name := ""
@export_multiline var description := ""
## Order in the floor navigation, from 1.
@export var index := 1
## Small icon for the navigation button.
## Short advice shown once, when the player opens the floor.
@export var tip := ""
@export_file("*.png") var icon_path := ""
## Scene whose root is a FactoryController. Empty for the first floor, which is part of main.tscn.
@export var scene: PackedScene
@export var cost := 0
@export var required_machine: StringName = &""
@export var required_upgrade: StringName = &""
## Machines that can be built here.
@export var machine_ids: Array[StringName] = []
