class_name StorageBin
extends Node2D
## A sorting bin. It only knows which resource ids it accepts; what happens to a delivered
## item (sell now, or feed the machine in `output_slot_id`) is decided by FactoryController.

@export var bin_id: StringName
@export var accepts: Array[StringName] = []
@export var label := ""
@export_file("*.png") var texture_path := ""
@export var color := Color.GRAY
## Slot whose machine consumes this bin's resources (e.g. the smelter). Empty = always sell.
@export var output_slot_id: StringName = &""
## Draw a short belt from the bin to that machine (only looks right when it is straight below).
@export var feed_belt := true
@export var display_size := Vector2(124, 124)
## Diameter of the round resource badge on the bin front.
@export var marker_size := 66.0

var _waiting := false
var _highlighted := false
var _marker_path := ""
var _marker_color := Color.WHITE
var _pulse := 0.0
var _tween: Tween


func accepts_resource(resource_id: StringName) -> bool:
	return accepts.has(resource_id)


## Touch area slightly larger than the art.
func hit_test(factory_point: Vector2) -> bool:
	var half := display_size * 0.62
	return Rect2(position - half, half * 2.0).has_point(factory_point)


## Badge showing which resource this bin takes (set by FactoryController from data).
func set_marker(icon_path: String, fallback_color: Color) -> void:
	_marker_path = icon_path
	_marker_color = fallback_color
	queue_redraw()


## Strong pulse used by the tutorial for "drop it here".
func set_highlighted(value: bool) -> void:
	if value == _highlighted:
		return
	_highlighted = value
	queue_redraw()


## Glows while the player has a resource selected.
func set_waiting(value: bool) -> void:
	_waiting = value
	_pulse = 0.0
	queue_redraw()


func play_accept() -> void:
	_bump(Vector2(1.15, 0.88))


func play_hint() -> void:
	_bump(Vector2(1.07, 1.07))


func play_reject() -> void:
	_reset_tween()
	modulate = Color(1, 0.45, 0.45)
	_tween = create_tween()
	_tween.tween_property(self, "rotation", 0.12, 0.05)
	_tween.tween_property(self, "rotation", -0.12, 0.08)
	_tween.tween_property(self, "rotation", 0.06, 0.06)
	_tween.tween_property(self, "rotation", 0.0, 0.05)
	_tween.tween_property(self, "modulate", Color.WHITE, 0.2)


func _process(delta: float) -> void:
	if _waiting or _highlighted:
		_pulse += delta
		queue_redraw()


func _draw() -> void:
	if _waiting or _highlighted:
		var strength := 1.0 if _highlighted else 0.6
		var alpha := (0.45 + 0.25 * sin(_pulse * 6.0)) * strength
		var grow := 1.0 + (0.12 * sin(_pulse * 6.0) if _highlighted else 0.0)
		draw_texture_rect(Art.glow_texture(), Rect2(-display_size * 0.95 * grow, display_size * 1.9 * grow), false,
				Color(1, 0.8, 0.3, alpha))
	Art.draw_sprite(self, texture_path, Vector2.ZERO, display_size, color, tr(label))
	_draw_marker()


func _draw_marker() -> void:
	if _marker_path == "":
		return
	var center := Vector2(0, display_size.y * 0.2)
	var radius := marker_size * 0.5
	draw_circle(center + Vector2(0, 3), radius + 3.0, Color(0, 0, 0, 0.4))
	draw_circle(center, radius + 3.0, Color("e8b34a"))
	draw_circle(center, radius, Color("2a1f26"))
	Art.draw_sprite(self, _marker_path, center, Vector2.ONE * marker_size * 0.86, _marker_color, "", true)


func _bump(squash: Vector2) -> void:
	if not is_visible_in_tree():
		return
	_reset_tween()
	scale = squash
	_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.25)


func _reset_tween() -> void:
	if _tween != null:
		_tween.kill()
	scale = Vector2.ONE
	rotation = 0.0
	modulate = Color.WHITE
