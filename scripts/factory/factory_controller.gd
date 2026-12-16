class_name FactoryController
extends Node2D
## Owns the factory simulation: mining, the belt, routing, machines and selling.
## Runs on a fixed step (_physics_process -> step()), so economy results do not depend on FPS.
## Every sale goes through sell_item(), which refuses to sell an item twice.
## Manual sorting and the AutomaticSorter both use route_to_bin().

signal item_sold(resource_id: StringName, price: int)
signal item_sorted(resource_id: StringName, manual: bool)
signal item_selected(resource_id: StringName)
signal sort_failed(resource_id: StringName, bin_id: StringName)
## by_player = the tutorial item was sorted by hand (not ended some other way).
signal tutorial_finished(by_player: bool)
## An item reached the end of the belt unsorted.
signal item_missed(resource_id: StringName)
signal build_slot_tapped(slot_id: StringName)
signal field_tapped
signal sfx(event: StringName)

const CELL_SIZE := 96
const GRID_SIZE := Vector2i(6, 8)
const MAX_FIELD_SCALE := 1.15
const FLOOR_TEXTURE := "res://assets/environment/dungeon_floor.png"
const STATION_ID := &"trading_station"
const FLY_TO_BIN := 0.35
const FLY_TO_MACHINE := 0.5
const FLY_TO_STATION := 0.6
const FLY_UNSORTED := 0.3

## Turn off to drive the simulation manually with step() (tests).
var simulation_running := true
var data: GameData
var economy: EconomyManager
var bins: Array[StorageBin] = []
var slots: Dictionary[StringName, BuildSlot] = {}
## Counters for debugging and tests.
var stats := {"spawned": 0, "sold": 0, "sold_unsorted": 0, "manual_sorted": 0, "auto_sorted": 0}

var _items: Array[ResourceItem] = []
var _flights: Array[ResourceItem] = []
var _machines: Array[ProcessingMachine] = []
var _next_item_id := 1
## While true the mine does not produce (first-sort tutorial).
var mine_paused := false
var tutorial_item: ResourceItem = null
## Simulation seconds the current (or last) tutorial has been running.
var tutorial_time := 0.0

@onready var conveyor: ConveyorController = $Conveyor
@onready var mine: Mine = $Mine
@onready var station: TradingStation = $TradingStation
@onready var input: SortingInput = $SortingInput
@onready var _floor: Sprite2D = $Floor
@onready var _items_root: Node2D = $Items
@onready var _fx: FxLayer = $Fx
@onready var _guide: TutorialGuide = $TutorialGuide


func _ready() -> void:
	for child in get_children():
		if child is StorageBin:
			bins.append(child as StorageBin)
		elif child is BuildSlot:
			slots[(child as BuildSlot).slot_id] = child as BuildSlot
	var floor_texture := Art.texture(FLOOR_TEXTURE)
	_floor.texture = floor_texture if floor_texture != null else Art.checker_texture(CELL_SIZE)


func setup(game_data: GameData, economy_manager: EconomyManager) -> void:
	data = game_data
	economy = economy_manager
	conveyor.configure(data.balance.conveyor_travel_time, data.balance.item_spacing)
	mine.configure(data.balance)
	for slot: BuildSlot in slots.values():
		var def: MachineDefinition = data.machines.get(slot.machine_id)
		if def != null:
			slot.caption = def.display_name
			slot.cost = def.cost
	for bin in bins:
		var accepted: ResourceDefinition = data.resources.get(bin.accepts[0]) if not bin.accepts.is_empty() else null
		if accepted != null:
			bin.set_marker(accepted.icon_path if accepted.icon_path != "" else accepted.texture_path, accepted.color)
	economy.gold_changed.connect(_on_gold_changed)
	_on_gold_changed(economy.gold, 0)


func _physics_process(delta: float) -> void:
	if simulation_running and data != null:
		step(delta)


## One fixed simulation step.
func step(delta: float) -> void:
	for item in _items:
		item.store_previous_position()
	economy.tick(delta)
	if tutorial_item != null:
		tutorial_time += delta
	var mined := mine.step(delta, conveyor.can_accept_new_item() and not mine_paused)
	if mined != &"":
		_spawn_on_conveyor(mined)
	for item in conveyor.step(delta):
		_send_unsorted_to_station(item)
	for machine in _machines:
		var produced := machine.step(delta)
		for resource_id in produced:
			for i in produced[resource_id]:
				_ship_product(resource_id, machine)
	_step_flights(delta)
	_prune_items()
	if tutorial_item != null and tutorial_item.state != ResourceItem.State.ON_CONVEYOR:
		end_tutorial()


# --- Layout -------------------------------------------------------------------------------

func field_size() -> Vector2:
	return Vector2(GRID_SIZE * CELL_SIZE)


## The grid plus whatever stands outside it (the trading station reaches below the last row).
func content_rect() -> Rect2:
	var rect := Rect2(Vector2.ZERO, field_size())
	return rect.merge(Rect2(station.position - station.display_size * 0.5, station.display_size))


## Centers the factory content in `area` (viewport coordinates). It shrinks to fit small screens
## and grows a little on tall phones (bigger touch targets); MAX_FIELD_SCALE keeps the side
## machines on screen.
func fit_to_area(area: Rect2) -> void:
	var content := content_rect()
	var k := minf(MAX_FIELD_SCALE, minf((area.size.x - 32.0) / content.size.x, area.size.y / content.size.y))
	scale = Vector2(k, k)
	position = (area.position + (area.size - content.size * k) * 0.5 - content.position * k).round()


# --- Picking (factory-local coordinates) ---------------------------------------------------

func pick_item(at: Vector2) -> ResourceItem:
	var best: ResourceItem = null
	var best_distance := ResourceItem.PICK_RADIUS
	for item in conveyor.items:
		var gap := item.sim_position.distance_to(at)
		if gap < best_distance:
			best = item
			best_distance = gap
	return best


func pick_bin(at: Vector2) -> StorageBin:
	for bin in bins:
		if bin.hit_test(at):
			return bin
	return null


func pick_empty_slot(at: Vector2) -> BuildSlot:
	for slot: BuildSlot in slots.values():
		if slot.is_empty() and slot.hit_test(at):
			return slot
	return null


func set_bins_waiting(value: bool) -> void:
	for bin in bins:
		bin.set_waiting(value)


# --- Items, routing and selling ------------------------------------------------------------

## Creates a new item instance at a factory-local position (not yet on any route).
func spawn_item(resource_id: StringName, at: Vector2) -> ResourceItem:
	var def: ResourceDefinition = data.resources.get(resource_id)
	if def == null:
		push_warning("Factory: unknown resource '%s'" % resource_id)
		return null
	var item := ResourceItem.new()
	item.setup(_next_item_id, def, at)
	_next_item_id += 1
	_items_root.add_child(item)
	_items.append(item)
	stats.spawned += 1
	return item


func get_items() -> Array[ResourceItem]:
	return _items


func find_bin_for(resource_id: StringName) -> StorageBin:
	for bin in bins:
		if bin.accepts_resource(resource_id):
			return bin
	return null


## Player sorting. Wrong bin: error feedback, the item keeps moving, nothing is lost.
func try_manual_sort(item: ResourceItem, bin: StorageBin) -> bool:
	if item == null or bin == null or item.state != ResourceItem.State.ON_CONVEYOR:
		return false
	if not bin.accepts_resource(item.definition.id):
		bin.play_reject()
		item.play_error()
		sfx.emit(&"sort_error")
		sort_failed.emit(item.definition.id, bin.bin_id)
		return false
	route_to_bin(item, bin)
	_fx.sparkle_burst(bin.position + Vector2(0, -20))
	stats.manual_sorted += 1
	if item == tutorial_item:
		end_tutorial(true)
	item_sorted.emit(item.definition.id, true)
	sfx.emit(&"sort_ok")
	return true


## Used by the AutomaticSorter.
func auto_sort(item: ResourceItem) -> bool:
	if item.state != ResourceItem.State.ON_CONVEYOR:
		return false
	var bin := find_bin_for(item.definition.id)
	if bin == null:
		return false
	route_to_bin(item, bin)
	stats.auto_sorted += 1
	item_sorted.emit(item.definition.id, false)
	return true


## The single routing path into bins, shared by manual and automatic sorting.
func route_to_bin(item: ResourceItem, bin: StorageBin) -> void:
	_fly(item, bin.position + Vector2(0, -12), FLY_TO_BIN, bin.bin_id, _on_reached_bin.bind(bin))


## The only place where items turn into gold. Returns false if the item was already sold.
func sell_item(item: ResourceItem, price: int, at: Vector2) -> bool:
	if item == null or item.is_sold_or_consumed():
		push_warning("Factory: refused to sell item %d twice" % (item.runtime_id if item else -1))
		return false
	item.state = ResourceItem.State.SOLD
	_flights.erase(item)
	conveyor.remove_item(item)
	economy.add(price)
	stats.sold += 1
	_fx.popup_text(at, "+%d" % price, Color(1, 0.86, 0.3) if price > 1 else Color(0.8, 0.78, 0.75), 30 if price < 10 else 38)
	if price >= 4:
		_fx.coin_burst(at)
	item.despawn()
	item_sold.emit(item.definition.id, price)
	sfx.emit(&"sell")
	return true


func _spawn_on_conveyor(resource_id: StringName) -> ResourceItem:
	var item := spawn_item(resource_id, conveyor.point_at(0.0))
	if item == null:
		return null
	conveyor.add_item(item)
	item.store_previous_position()
	item.appear()
	return item


func _fly(item: ResourceItem, to: Vector2, duration: float, destination: StringName, on_arrival: Callable) -> void:
	conveyor.remove_item(item)
	item.state = ResourceItem.State.ROUTED
	item.destination_id = destination
	item.flight_from = item.sim_position
	item.flight_to = to
	item.flight_time = 0.0
	item.flight_duration = duration
	item.flight_arrival = on_arrival
	if not _flights.has(item):
		_flights.append(item)


func _step_flights(delta: float) -> void:
	var arrived: Array[ResourceItem] = []
	for item in _flights:
		item.flight_time += delta
		var t := clampf(item.flight_time / item.flight_duration, 0.0, 1.0)
		var eased := t * t * (3.0 - 2.0 * t)
		var arc := minf(90.0, item.flight_from.distance_to(item.flight_to) * 0.35)
		item.sim_position = item.flight_from.lerp(item.flight_to, eased) + Vector2(0, -sin(t * PI) * arc)
		if t >= 1.0:
			arrived.append(item)
	for item in arrived:
		_flights.erase(item)
		var callback := item.flight_arrival
		item.flight_arrival = Callable()
		if callback.is_valid():
			callback.call(item)


func _on_reached_bin(item: ResourceItem, bin: StorageBin) -> void:
	bin.play_accept()
	var machine := get_processing_machine(bin.output_slot_id)
	if machine != null and machine.reserve(item.definition.id):
		var target := machine_point(machine, machine.input_offset)
		_fly(item, target, FLY_TO_MACHINE, bin.output_slot_id, _on_reached_machine.bind(machine))
	else:
		# No machine yet, or its queue is full: sell the raw resource.
		sell_item(item, item.definition.sell_price, bin.position + Vector2(0, -50))


func _on_reached_machine(item: ResourceItem, machine: ProcessingMachine) -> void:
	machine.enqueue(item)


func _ship_product(resource_id: StringName, machine: ProcessingMachine) -> void:
	var item := spawn_item(resource_id, machine_point(machine, machine.output_offset))
	if item == null:
		return
	item.appear()
	_fly(item, station.intake_position(), FLY_TO_STATION, STATION_ID,
			_on_reached_station.bind(item.definition.sell_price))


func _send_unsorted_to_station(item: ResourceItem) -> void:
	stats.sold_unsorted += 1
	item_missed.emit(item.definition.id)
	_fly(item, station.intake_position(), FLY_UNSORTED, STATION_ID,
			_on_reached_station.bind(data.balance.unsorted_sell_price))


func _on_reached_station(item: ResourceItem, price: int) -> void:
	station.play_sale()
	sell_item(item, price, station.position + Vector2(0, -70))


func _prune_items() -> void:
	for i in range(_items.size() - 1, -1, -1):
		var item := _items[i]
		if not is_instance_valid(item) or item.is_sold_or_consumed():
			_items.remove_at(i)


# --- Machines -----------------------------------------------------------------------------

func has_machine(machine_id: StringName) -> bool:
	for slot: BuildSlot in slots.values():
		if not slot.is_empty() and slot.machine.definition.id == machine_id:
			return true
	return false


## Factory-local point at `offset` from a machine, ignoring the machine's own (animated) scale.
func machine_point(machine: FactoryMachine, offset: Vector2) -> Vector2:
	var holder := machine.get_parent() as Node2D
	return to_local(holder.to_global(machine.position + offset))


func find_free_slot_for(machine_id: StringName) -> BuildSlot:
	for slot: BuildSlot in slots.values():
		if slot.is_empty() and slot.machine_id == machine_id:
			return slot
	return null


func get_processing_machine(slot_id: StringName) -> ProcessingMachine:
	var slot: BuildSlot = slots.get(slot_id)
	if slot == null or slot.is_empty():
		return null
	return slot.machine as ProcessingMachine


## True if place_machine() would succeed (checked before any gold is spent).
func can_place_machine(machine_id: StringName, slot_id: StringName) -> bool:
	var slot: BuildSlot = slots.get(slot_id)
	var def: MachineDefinition = data.machines.get(machine_id)
	return slot != null and def != null and def.scene != null and def.scene.can_instantiate() and slot.is_empty()


## Puts a machine into a slot. Payment is NOT handled here (see GameController.try_build).
func place_machine(machine_id: StringName, slot_id: StringName, animate := true) -> bool:
	if not can_place_machine(machine_id, slot_id):
		return false
	var slot: BuildSlot = slots[slot_id]
	var def: MachineDefinition = data.machines[machine_id]
	var node := def.scene.instantiate()
	var machine := node as FactoryMachine
	if machine == null:
		push_error("Factory: scene of machine '%s' must extend FactoryMachine" % machine_id)
		if node != null:
			node.free()
		return false
	slot.place(machine, animate)
	machine.setup(def, self)
	if machine is ProcessingMachine:
		_machines.append(machine as ProcessingMachine)
	for bin in bins:
		if bin.output_slot_id == slot_id:
			conveyor.add_feed_belt(bin.position + Vector2(0, 40), machine_point(machine, machine.input_offset))
	if animate:
		_fx.popup_text(slot.position + Vector2(0, -100), tr("POPUP_BUILT"), Color(0.6, 1, 0.5), 36)
		_fx.coin_burst(slot.position)
		_fx.sparkle_burst(slot.position)
		sfx.emit(&"build")
	_on_gold_changed(economy.gold, 0)
	return true


# --- First-sort tutorial --------------------------------------------------------------------

## Puts a known resource on the belt right away, parks it at `hold_distance` and pauses the mine
## until the player sorts it by hand. The guide points at the item, then at its bin.
func start_tutorial(resource_id: StringName, hold_distance: float) -> ResourceItem:
	var bin := find_bin_for(resource_id)
	if bin == null or tutorial_item != null:
		return null
	var item := _spawn_on_conveyor(resource_id)
	if item == null:
		return null
	tutorial_item = item
	tutorial_time = 0.0
	mine_paused = true
	mine.restart_timer()
	conveyor.hold_at = hold_distance
	_guide.start(item, bin, input)
	return item


func is_tutorial_active() -> bool:
	return tutorial_item != null


func end_tutorial(by_player := false) -> void:
	if tutorial_item == null:
		return
	tutorial_item = null
	mine_paused = false
	conveyor.hold_at = INF
	_guide.stop()
	tutorial_finished.emit(by_player)


func _on_gold_changed(gold: int, _change: int) -> void:
	for slot: BuildSlot in slots.values():
		slot.affordable = slot.is_empty() and gold >= slot.cost
