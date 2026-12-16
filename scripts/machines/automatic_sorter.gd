class_name AutomaticSorter
extends FactoryMachine
## Sits on the belt (Auto Sorter on floor 1, Automatic Feeder on floor 2). Every item crossing it is
## routed to its bin through the same FactoryController.route_to_bin() path as manual sorting.

var _belt_distance := 0.0
var _flash := 0.0
var _time := 0.0


func setup(def: MachineDefinition, owner_factory: FactoryController) -> void:
	super.setup(def, owner_factory)
	var belt := owner_factory.conveyor
	_belt_distance = belt.distance_of(owner_factory.to_local(global_position))
	belt.add_checkpoint(_belt_distance, _on_item_passed)


## Also takes items that already stand past the machine. Needed on a belt whose end holds items:
## nothing else would ever move them and the belt would stay blocked.
func sweep() -> void:
	var snapshot: Array[ResourceItem] = factory.conveyor.items.duplicate()
	for item in snapshot:
		if item.distance >= _belt_distance:
			_on_item_passed(item)


func _on_item_passed(item: ResourceItem) -> void:
	if factory.auto_sort(item):
		_flash = 1.0


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(_flash - delta * 3.0, 0.0)
	queue_redraw()


func _draw() -> void:
	Art.draw_sprite(self, get_texture_path(), Vector2.ZERO, display_size, get_color(),
			tr(definition.display_name) if definition else "")
	var alpha := 0.3 + 0.12 * sin(_time * 3.0) + _flash * 0.6
	draw_texture_rect(Art.glow_texture(), Rect2(definition.glow_offset - Vector2(42, 42), Vector2(84, 84)), false,
			Color(definition.glow_color, alpha))
