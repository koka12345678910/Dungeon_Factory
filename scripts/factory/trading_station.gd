class_name TradingStation
extends Node2D
## Where processed goods and unsorted leftovers are sold. Selling itself happens in
## FactoryController.sell_item() so there is exactly one place that pays gold for items.

const TEXTURE := "res://assets/machines/trading_station.png"

@export var display_size := Vector2(176, 160)

var _tween: Tween


func intake_position() -> Vector2:
	return position + Vector2(0, 10)


func play_sale() -> void:
	if not is_visible_in_tree():
		return
	if _tween != null and _tween.is_running():
		return
	scale = Vector2(1.06, 0.94)
	_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.25)


func _draw() -> void:
	Art.draw_sprite(self, TEXTURE, Vector2.ZERO, display_size, Color(0.85, 0.65, 0.2), tr("PLACEHOLDER_SELL"))
