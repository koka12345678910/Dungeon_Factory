class_name TutorialGuide
extends Node2D
## Wordless first-sort guide: a bouncing pointer and a tap ring on the item, then on its bin.
## Purely visual; the rules (held item, paused mine) live in FactoryController.

## Pointing hand with the fingertip at the bottom centre. Procedural arrow when the file is missing.
const POINTER_TEXTURE := "res://assets/ui/tutorial_pointer.png"
const RING_COLOR := Color(1, 0.9, 0.45)
## On-screen height of the pointer art, and the gap between the fingertip and the target centre.
const POINTER_HEIGHT := 120.0
const TIP_GAP := 18.0

var _item: ResourceItem
var _bin: StorageBin
var _input: SortingInput
var _time := 0.0


func _ready() -> void:
	visible = false
	# Above items (a selected item has z_index 1). A Node2D never takes input.
	z_index = 2


func start(item: ResourceItem, bin: StorageBin, input: SortingInput) -> void:
	_item = item
	_bin = bin
	_input = input
	_time = 0.0
	visible = true
	if _bin != null:
		_bin.set_highlighted(false)


func stop() -> void:
	if _bin != null and is_instance_valid(_bin):
		_bin.set_highlighted(false)
	_item = null
	_bin = null
	visible = false


## Where the pointer is aimed right now (factory-local), for tests and drawing.
func target() -> Vector2:
	if _item == null or not is_instance_valid(_item):
		return Vector2.ZERO
	if _input != null and _input.selected == _item and _bin != null:
		return _bin.position
	return _item.position


func is_pointing_at_bin() -> bool:
	return _item != null and _input != null and _input.selected == _item


func _process(delta: float) -> void:
	if _item == null:
		return
	if not is_instance_valid(_item):
		stop()
		return
	_time += delta
	if _bin != null:
		_bin.set_highlighted(is_pointing_at_bin())
	queue_redraw()


func _draw() -> void:
	if _item == null or not is_instance_valid(_item):
		return
	var at := target()
	# Tap ring: expands and fades, repeating.
	var phase := fmod(_time, 1.1) / 1.1
	var radius := lerpf(26.0, 64.0, phase)
	draw_arc(at, radius, 0.0, TAU, 40, Color(RING_COLOR, 1.0 - phase), 5.0, true)
	# Pointer above the target, bobbing.
	var bob := sin(_time * 6.0) * 9.0
	var texture := Art.texture(POINTER_TEXTURE)
	if texture != null:
		var size := texture.get_size() * (POINTER_HEIGHT / texture.get_height())
		var rect := Rect2(at + Vector2(-size.x * 0.5, -TIP_GAP - 12.0 + bob - size.y), size)
		draw_texture_rect(texture, Rect2(rect.position + Vector2(5, 8), rect.size), false, Color(0, 0, 0, 0.4))
		draw_texture_rect(texture, rect, false)
		return
	var tip := at + Vector2(0, -52 + bob)
	var shadow := Vector2(3, 4)
	for pass_index in 2:
		var offset := shadow if pass_index == 0 else Vector2.ZERO
		var color := Color(0, 0, 0, 0.35) if pass_index == 0 else RING_COLOR
		var head := PackedVector2Array([tip + offset, tip + Vector2(-24, -28) + offset, tip + Vector2(24, -28) + offset])
		draw_colored_polygon(head, color)
		draw_rect(Rect2(tip + Vector2(-9, -62) + offset, Vector2(18, 36)), color)
	draw_polyline(PackedVector2Array([tip, tip + Vector2(-24, -28), tip + Vector2(-9, -28), tip + Vector2(-9, -62),
			tip + Vector2(9, -62), tip + Vector2(9, -28), tip + Vector2(24, -28), tip]), Color("5a3a12"), 3.0, true)
