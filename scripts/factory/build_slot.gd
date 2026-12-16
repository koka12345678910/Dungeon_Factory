class_name BuildSlot
extends Node2D
## A predefined building position. Empty: shows the machine name and price.
## Built: hosts the machine node as a child. Free building on a grid can replace these later
## without touching the economy (purchases go through GameController + EconomyManager).

const HAMMER_ICON := "res://assets/ui/hammer.png"

@export var slot_id: StringName
## Machine that can be built here.
@export var machine_id: StringName
@export var display_size := Vector2(150, 150)

var machine: FactoryMachine = null
var caption := ""
var cost := 0
var affordable := false:
	set(value):
		if value != affordable:
			affordable = value
			queue_redraw()

var _pulse := 0.0


func is_empty() -> bool:
	return machine == null


func hit_test(factory_point: Vector2) -> bool:
	return Rect2(position - display_size * 0.5, display_size).has_point(factory_point)


func place(new_machine: FactoryMachine, animate: bool) -> void:
	machine = new_machine
	add_child(machine)
	queue_redraw()
	if animate:
		machine.scale = Vector2(0.2, 0.2)
		var tween := machine.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(machine, "scale", Vector2.ONE, 0.5)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _process(delta: float) -> void:
	if machine == null and affordable:
		_pulse += delta
		queue_redraw()


func _draw() -> void:
	if machine != null:
		return
	var rect := Rect2(-display_size * 0.5, display_size)
	var alpha := 0.8 + 0.2 * sin(_pulse * 5.0) if affordable else 0.55
	var line_color := Color(1, 0.84, 0.4, alpha) if affordable else Color(0.8, 0.78, 0.85, alpha)
	draw_rect(rect, Color(0.05, 0.03, 0.08, 0.5))
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in 4:
		draw_dashed_line(corners[i], corners[(i + 1) % 4], line_color, 3.0, 12.0)
	Art.draw_sprite(self, HAMMER_ICON, Vector2(0, -24), Vector2(60, 60), Color(0.6, 0.6, 0.66), "+", true,
			Color(1, 1, 1, alpha))
	var font := ThemeDB.fallback_font
	var text_alpha := maxf(alpha, 0.85)
	_draw_text(font, tr(caption), Vector2(0, 30), 22, Color(1, 0.95, 0.85, text_alpha))
	_draw_text(font, tr("GOLD_PRICE") % cost, Vector2(0, 56), 22, Color(1, 0.82, 0.3, text_alpha))


func _draw_text(font: Font, text: String, at: Vector2, size: int, color: Color) -> void:
	# draw_string cuts text wider than the slot, so long translations get a smaller size.
	size = fit_font_size(font, text, size, display_size.x - 10.0)
	var origin := Vector2(-display_size.x * 0.5, at.y)
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, display_size.x, size, 5, Color(0, 0, 0, color.a))
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, display_size.x, size, color)


## Largest size up to `size` at which `text` is no wider than `width`.
static func fit_font_size(font: Font, text: String, size: int, width: float) -> int:
	while size > 8 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
		size -= 1
	return size
