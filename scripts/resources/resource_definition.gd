class_name ResourceDefinition
extends Resource
## Static description of a resource TYPE (stone, iron ore, ...).
## A concrete moving instance on the belt is a ResourceItem that points to one of these.

@export var id: StringName
@export var display_name := ""
## Path rather than a Texture2D reference: missing art must never break loading.
@export_file("*.png") var texture_path := ""
## Flat marker icon shown on storage bins (falls back to texture_path).
@export_file("*.png") var icon_path := ""
@export var sell_price := 1
## Placeholder colour used while the texture is missing.
@export var color := Color.WHITE
