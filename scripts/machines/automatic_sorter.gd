class_name AutomaticSorter
extends FactoryMachine
## Sits on the belt. Every item crossing it is routed to its bin through the same
## FactoryController.route_to_bin() path that manual sorting uses.

var _flash := 0.0
var _time := 0.0


func setup(def: MachineDefinition, owner_factory: FactoryController) -> void:
	super.setup(def, owner_factory)
	var belt := owner_factory.conveyor
	belt.add_checkpoint(belt.distance_of(owner_factory.to_local(global_position)), _on_item_passed)


func _on_item_passed(item: ResourceItem) -> void:
	if factory.auto_sort(item):
		_flash = 1.0


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(_flash - delta * 3.0, 0.0)
	queue_redraw()


func _draw() -> void:
	Art.draw_sprite(self, get_texture_path(), Vector2.ZERO, display_size, get_color(), tr("PLACEHOLDER_SORTER"))
	var alpha := 0.3 + 0.12 * sin(_time * 3.0) + _flash * 0.6
	draw_texture_rect(Art.glow_texture(), Rect2(Vector2(-42, -92), Vector2(84, 84)), false,
			Color(0.8, 0.45, 1.0, alpha))
