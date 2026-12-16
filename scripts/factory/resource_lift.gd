class_name ResourceLift
extends Node2D
## The visible end of a ResourceTransfer: floor 1 drops ingots into it, floor 2 gets them out of it.
## Shows how full the buffer is, or "Sell" while ingots are sold and the buffer is empty. Hidden while the floor has no transfer.

const TEXTURE := "res://assets/machines/resource_lift.png"

@export var display_size := Vector2(120, 120)

var _transfer: ResourceTransfer


func _ready() -> void:
	visible = false


func bind(transfer: ResourceTransfer) -> void:
	_transfer = transfer
	_transfer.changed.connect(queue_redraw)
	visible = true
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _draw() -> void:
	Art.draw_sprite(self, TEXTURE, Vector2.ZERO, display_size, Color("4c5f78"), tr("PLACEHOLDER_LIFT"))
	if _transfer == null:
		return
	var font := ThemeDB.fallback_font
	var text := "%d/%d" % [_transfer.stored, _transfer.capacity]
	if _transfer.mode == ResourceTransfer.Mode.SELL and _transfer.stored == 0:
		text = tr("ROUTING_SELL")
	var plate := Rect2(-46, display_size.y * 0.5 - 30.0, 92, 30)
	draw_rect(plate, Color(0.08, 0.05, 0.1, 0.85))
	draw_string(font, Vector2(plate.position.x, plate.end.y - 7.0), text, HORIZONTAL_ALIGNMENT_CENTER, plate.size.x,
			BuildSlot.fit_font_size(font, text, 22, plate.size.x - 8.0),
			Color(1, 0.86, 0.4) if _transfer.stored < _transfer.capacity else Color(1, 0.5, 0.35))
