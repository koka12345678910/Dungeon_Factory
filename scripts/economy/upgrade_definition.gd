class_name UpgradeDefinition
extends Resource
## A one-time purchasable upgrade. Levels are separate upgrades linked by required_upgrade.

@export var id: StringName
@export var display_name := ""
@export_multiline var description := ""
@export_file("*.png") var icon_path := ""
@export var cost := 0
## Machine that must exist before the upgrade can be bought (empty = always available).
@export var required_machine: StringName = &""
## Previous level (empty = first level).
@export var required_upgrade: StringName = &""
## What the upgrade changes, handled in GameController._apply_upgrade():
## &"mine_interval"    seconds between two mined resources
## &"machine_duration" seconds per batch of target_machine
## &"bonus_output"     every `value`-th finished batch of target_machine gives double output
## &"product_price"    products of target_machine sell for `value` gold
@export var effect: StringName = &""
@export var target_machine: StringName = &""
@export var value := 0.0
