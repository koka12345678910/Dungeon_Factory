class_name UpgradeDefinition
extends Resource
## A one-time purchasable upgrade.

@export var id: StringName
@export var display_name := ""
@export_multiline var description := ""
@export_file("*.png") var icon_path := ""
@export var cost := 0
## Machine that must exist before the upgrade can be bought (empty = always available).
@export var required_machine: StringName = &""
## What the upgrade changes. Handled in GameController._apply_upgrade(). Known: &"mine_interval".
@export var effect: StringName = &""
@export var value := 0.0
