class_name ResourceItem
extends Node2D
## One concrete resource instance travelling through the factory.
## Its type (price, art) is `definition`; everything else here is per-instance runtime state.
## Movement is driven by the fixed-step simulation (sim_position); the node position is only
## interpolated from it for smooth rendering at any frame rate.

enum State { ON_CONVEYOR, ROUTED, PROCESSING, SOLD, CONSUMED }

const SIZE := 64.0
## Generous touch target for fingers.
const PICK_RADIUS := 58.0

var runtime_id := 0
var definition: ResourceDefinition
var state := State.ON_CONVEYOR
## What this very item sells for. Fixed when it is created, so later upgrades never reprice it.
var sell_price := 0
## Distance travelled along the conveyor, in pixels.
var distance := 0.0
## Logical id of the place the item was sent to (bin id, slot id, "trading_station").
var destination_id: StringName = &""
var sim_position := Vector2.ZERO

# Flight data while ROUTED, advanced by FactoryController.
var flight_from := Vector2.ZERO
var flight_to := Vector2.ZERO
var flight_time := 0.0
var flight_duration := 0.4
var flight_arrival := Callable()

var _previous_sim_position := Vector2.ZERO
var _selected := false
var _pulse := 0.0
var _scale_tween: Tween
var _fx_tween: Tween


func setup(id: int, def: ResourceDefinition, at: Vector2) -> void:
	runtime_id = id
	definition = def
	sell_price = def.sell_price
	name = "Item%d" % id
	sim_position = at
	_previous_sim_position = at
	position = at


func store_previous_position() -> void:
	_previous_sim_position = sim_position


func is_sold_or_consumed() -> bool:
	return state == State.SOLD or state == State.CONSUMED


func _process(delta: float) -> void:
	position = _previous_sim_position.lerp(sim_position, Engine.get_physics_interpolation_fraction())
	if _selected:
		_pulse += delta
		queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2(0, SIZE * 0.36), 0.0, Vector2(1.0, 0.35))
	draw_circle(Vector2.ZERO, SIZE * 0.38, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO)
	if _selected:
		_draw_selection()
	if definition != null:
		Art.draw_sprite(self, definition.texture_path, Vector2.ZERO, Vector2(SIZE, SIZE),
				definition.color, tr(definition.display_name).left(1), true)


## Warm glow, a pulsing ring and two rotating arcs: readable at a glance on a busy belt.
func _draw_selection() -> void:
	var beat := sin(_pulse * 8.0)
	var glow := SIZE * (1.05 + 0.06 * beat)
	draw_texture_rect(Art.glow_texture(), Rect2(-Vector2.ONE * glow, Vector2.ONE * glow * 2.0), false, Color(1, 0.75, 0.25, 0.75))
	var radius := SIZE * 0.6 + beat * 2.5
	draw_circle(Vector2.ZERO, radius, Color(1, 0.85, 0.3, 0.2))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(1, 0.92, 0.5), 4.0, true)
	var spin := _pulse * 3.0
	for i in 2:
		var start := spin + i * PI
		draw_arc(Vector2.ZERO, radius + 9.0, start, start + PI * 0.55, 16, Color(1, 0.78, 0.2, 0.9), 5.0, true)


func set_selected(value: bool) -> void:
	_selected = value
	z_index = 1 if value else 0
	_pulse = 0.0
	queue_redraw()
	_tween_scale(Vector2.ONE * (1.3 if value else 1.0), 0.18)


func appear() -> void:
	if not is_visible_in_tree():
		return
	scale = Vector2(0.3, 0.3)
	_tween_scale(Vector2.ONE, 0.25)


func play_error() -> void:
	if _fx_tween != null:
		_fx_tween.kill()
	modulate = Color(1, 0.4, 0.4)
	rotation = 0.0
	_fx_tween = create_tween()
	_fx_tween.tween_property(self, "rotation", 0.35, 0.05)
	_fx_tween.tween_property(self, "rotation", -0.35, 0.08)
	_fx_tween.tween_property(self, "rotation", 0.0, 0.06)
	_fx_tween.tween_property(self, "modulate", Color.WHITE, 0.2)


## Visual removal only; the economic state was already settled by the factory.
func despawn() -> void:
	_selected = false
	if _scale_tween != null:
		_scale_tween.kill()
	if not is_visible_in_tree():
		queue_free()
		return
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2.ZERO, 0.12)
	tween.tween_callback(queue_free)


func _tween_scale(target: Vector2, duration: float) -> void:
	if _scale_tween != null:
		_scale_tween.kill()
	_scale_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_scale_tween.tween_property(self, "scale", target, duration)
