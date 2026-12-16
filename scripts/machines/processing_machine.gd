class_name ProcessingMachine
extends FactoryMachine
## Generic recipe machine (the smelter now, a forge later via another recipe).
## Inputs wait in a small queue; a batch starts as soon as the recipe's inputs are present.
## step() returns what was produced; FactoryController spawns and ships the outputs.

var recipe: RecipeDefinition
var capacity := 4
var progress := 0.0
var working := false

var _waiting: Array[ResourceItem] = []
## Items already flying toward the machine; they count against the queue capacity.
var _reserved := 0
var _glow_time := 0.0


func setup(def: MachineDefinition, owner_factory: FactoryController) -> void:
	super.setup(def, owner_factory)
	recipe = def.recipe
	capacity = def.queue_capacity


func waiting_count() -> int:
	return _waiting.size()


func can_accept(resource_id: StringName) -> bool:
	return recipe != null and recipe.uses(resource_id) and _waiting.size() + _reserved < capacity


## Books a queue place for an item that is about to fly here.
func reserve(resource_id: StringName) -> bool:
	if not can_accept(resource_id):
		return false
	_reserved += 1
	return true


func enqueue(item: ResourceItem) -> void:
	_reserved = maxi(_reserved - 1, 0)
	item.state = ResourceItem.State.PROCESSING
	item.visible = false
	_waiting.append(item)
	queue_redraw()


## Advances processing by `delta`. Returns {resource_id: amount} produced during this step.
func step(delta: float) -> Dictionary[StringName, int]:
	var produced: Dictionary[StringName, int] = {}
	if recipe == null:
		return produced
	if not working and _has_inputs():
		_consume_inputs()
		working = true
		progress = 0.0
	if working:
		progress += delta
		if progress >= recipe.duration:
			working = false
			progress = 0.0
			for id in recipe.outputs:
				produced[id] = recipe.outputs[id]
			_play_done()
	return produced


func _has_inputs() -> bool:
	for id in recipe.inputs:
		if _count_waiting(id) < recipe.inputs[id]:
			return false
	return true


func _count_waiting(resource_id: StringName) -> int:
	var count := 0
	for item in _waiting:
		if item.definition.id == resource_id:
			count += 1
	return count


func _consume_inputs() -> void:
	for id in recipe.inputs:
		var needed: int = recipe.inputs[id]
		var snapshot: Array[ResourceItem] = _waiting.duplicate()
		for item in snapshot:
			if needed == 0:
				break
			if item.definition.id == id:
				_waiting.erase(item)
				item.state = ResourceItem.State.CONSUMED
				item.queue_free()
				needed -= 1
	queue_redraw()


func _process(delta: float) -> void:
	if working:
		_glow_time += delta
		queue_redraw()


func _draw() -> void:
	var pulse := 0.5 + 0.5 * sin(_glow_time * 6.0)
	if working:
		draw_texture_rect(Art.glow_texture(), Rect2(-display_size * 0.75, display_size * 1.5), false,
				Color(1, 0.5, 0.15, 0.25 + 0.15 * pulse))
	Art.draw_sprite(self, get_texture_path(), art_offset, display_size, get_color(),
			tr(definition.display_name) if definition else "")
	if working:
		draw_texture_rect(Art.glow_texture(), Rect2(Vector2(-45, -10), Vector2(90, 70)), false,
				Color(1, 0.75, 0.3, 0.35 + 0.3 * pulse))
	var bar := Rect2(-56, display_size.y * 0.5 + 6.0, 112, 12)
	draw_rect(bar.grow(2.0), Color(0, 0, 0, 0.7))
	if working and recipe != null:
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * progress / recipe.duration, bar.size.y)), Color(1, 0.62, 0.15))
	for i in capacity:
		var center := Vector2((i - (capacity - 1) * 0.5) * 20.0, bar.end.y + 14.0)
		draw_circle(center, 7.0, Color(0, 0, 0, 0.7))
		if i < _waiting.size():
			draw_circle(center, 5.0, Color(0.95, 0.5, 0.25))


func _play_done() -> void:
	if not is_inside_tree():
		return
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	scale = Vector2(1.05, 0.95)
	tween.tween_property(self, "scale", Vector2.ONE, 0.2)
