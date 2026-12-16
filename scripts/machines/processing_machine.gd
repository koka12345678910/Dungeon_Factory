class_name ProcessingMachine
extends FactoryMachine
## Generic recipe machine: smelter, forge (two inputs) and sawmill (no inputs).
## Every input type has its own queue limit and reservations, so a surplus of one material can
## never take the place of another one the recipe still needs.
## step() returns what was produced; FactoryController spawns and ships the outputs.

var recipe: RecipeDefinition
## Seconds per batch of THIS machine. Upgrades change it here, never in the shared recipe.
var duration := 1.0
var progress := 0.0
var working := false
## Every Nth finished batch gives double output (0 = never). Set with set_bonus_every().
var bonus_every := 0
## Finished batches since the last bonus (or since the bonus level was bought). Saved.
var bonus_batches := 0
## The batch finished by the last step() was a bonus batch.
var last_batch_bonus := false
## Sell price of this machine's products (-1 = the normal price of the resource).
var product_price := -1
## Set by the factory while there is no room for the product: a finished batch waits.
var output_blocked := false

var _waiting: Array[ResourceItem] = []
## resource id -> items already flying toward the machine; they count against that type's limit.
var _reserved: Dictionary[StringName, int] = {}
var _glow_time := 0.0


func setup(def: MachineDefinition, owner_factory: FactoryController) -> void:
	super.setup(def, owner_factory)
	recipe = def.recipe
	duration = recipe.duration if recipe != null else 1.0


## A new bonus level replaces the old one and starts counting from zero.
func set_bonus_every(batches: int) -> void:
	bonus_every = maxi(batches, 0)
	bonus_batches = 0


## Queue limit of one input type.
func capacity_for(resource_id: StringName) -> int:
	return definition.input_capacity.get(resource_id, definition.queue_capacity)


func waiting_count() -> int:
	return _waiting.size()


func count_waiting(resource_id: StringName) -> int:
	var count := 0
	for item in _waiting:
		if item.definition.id == resource_id:
			count += 1
	return count


func can_accept(resource_id: StringName) -> bool:
	return recipe != null and recipe.uses(resource_id) \
			and count_waiting(resource_id) + _reserved.get(resource_id, 0) < capacity_for(resource_id)


## Books a queue place for an item that is about to fly here.
func reserve(resource_id: StringName) -> bool:
	if not can_accept(resource_id):
		return false
	_reserved[resource_id] = _reserved.get(resource_id, 0) + 1
	return true


func enqueue(item: ResourceItem) -> void:
	var id := item.definition.id
	_reserved[id] = maxi(_reserved.get(id, 0) - 1, 0)
	item.state = ResourceItem.State.PROCESSING
	item.visible = false
	_waiting.append(item)
	queue_redraw()


## Advances processing by `delta`. Returns {resource_id: amount} produced during this step.
func step(delta: float) -> Dictionary[StringName, int]:
	var produced: Dictionary[StringName, int] = {}
	last_batch_bonus = false
	if recipe == null:
		return produced
	if not working and _has_inputs():
		_consume_inputs()
		working = true
		progress = 0.0
	if working:
		progress = minf(progress + delta, duration)
		if progress >= duration and not output_blocked:
			working = false
			progress = 0.0
			last_batch_bonus = _count_bonus_batch()
			for id in recipe.outputs:
				produced[id] = recipe.outputs[id] * (2 if last_batch_bonus else 1)
			_play_done()
	return produced


## Deterministic: with bonus_every = 4 exactly batches 4, 8, 12... are doubled.
func _count_bonus_batch() -> bool:
	if bonus_every <= 0:
		return false
	bonus_batches += 1
	if bonus_batches < bonus_every:
		return false
	bonus_batches = 0
	return true


# --- Save / load ----------------------------------------------------------------------------

## Materials in the queue or flying to it, plus the running batch (its inputs are already consumed,
## so they are NOT listed again: the batch itself continues after loading).
func get_state() -> Dictionary:
	var waiting := {}
	if recipe != null:
		for id in recipe.inputs:
			waiting[String(id)] = count_waiting(id) + _reserved.get(id, 0)
	return {"waiting": waiting, "working": working, "progress": progress, "bonus_batches": bonus_batches}


## Call after the upgrades are applied: buying a bonus level resets the counter.
func restore_batch(saved_working: bool, saved_progress: float, saved_bonus_batches := 0) -> void:
	bonus_batches = clampi(saved_bonus_batches, 0, maxi(bonus_every - 1, 0))
	working = saved_working
	progress = clampf(saved_progress, 0.0, duration) if working else 0.0


# --------------------------------------------------------------------------------------------

func _has_inputs() -> bool:
	for id in recipe.inputs:
		if count_waiting(id) < recipe.inputs[id]:
			return false
	return true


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
	if recipe == null:
		return
	if working:
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * progress / duration, bar.size.y)), Color(1, 0.62, 0.15))
	# One row of dots per input type.
	var row_y := bar.end.y + 14.0
	for id in recipe.inputs:
		var slots := capacity_for(id)
		var filled := count_waiting(id)
		for i in slots:
			var center := Vector2((i - (slots - 1) * 0.5) * 20.0, row_y)
			draw_circle(center, 7.0, Color(0, 0, 0, 0.7))
			if i < filled:
				draw_circle(center, 5.0, _dot_color(id))
		row_y += 18.0


func _dot_color(resource_id: StringName) -> Color:
	if recipe.inputs.size() < 2:
		return Color(0.95, 0.5, 0.25)
	var def: ResourceDefinition = factory.data.resources.get(resource_id) if factory != null else null
	return def.color.lightened(0.15) if def != null else Color.WHITE


func _play_done() -> void:
	if not is_visible_in_tree():
		return
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	scale = Vector2(1.05, 0.95)
	tween.tween_property(self, "scale", Vector2.ONE, 0.2)
