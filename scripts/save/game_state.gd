class_name GameState
extends RefCounted
## Turns the running game into the saved dictionary (format 3) and back.
##
## What a save made in the middle of production means:
##   - a running batch is saved as "working + progress"; its inputs are already consumed and are not
##     listed, so after loading the batch finishes once and nothing is paid or consumed twice;
##   - items flying to a machine or to the buffer count as arrived (their place was reserved);
##   - materials on the floor 2 belt return to the belt;
##   - the smelter's count towards the next bonus ingot is part of the machine state;
##   - not saved: items on the floor 1 belt and goods already flying to a trading station.


static func build(game: GameController) -> Dictionary:
	var machines: Array = []
	for floor in game.floors.all():
		for slot: BuildSlot in floor.slots.values():
			if slot.is_empty():
				continue
			var entry := {"floor": String(floor.floor_id), "machine": String(slot.machine.definition.id), "slot": String(slot.slot_id)}
			if slot.machine is ProcessingMachine:
				entry["state"] = (slot.machine as ProcessingMachine).get_state()
			machines.append(entry)
	var transit := {}
	for floor in game.floors.all():
		if floor.belt_holds_items:
			transit[String(floor.floor_id)] = floor.get_transit_state()
	return {
		"gold": game.economy.gold,
		"floors": {"open": _strings(game.floors.open_ids()), "shown": String(game.floors.shown_id)},
		"machines": machines,
		"upgrades": _strings(game.upgrades_owned),
		"orders": game.orders.get_state(),
		"transfer": game.floors.transfer.get_state(),
		"transit": transit,
		"tutorial_done": game.tutorial_done,
	}


static func apply(game: GameController, state: Dictionary) -> void:
	game.economy.set_gold(int(state.get("gold", game.data.balance.get_starting_gold())))
	var floors: Dictionary = state.get("floors", {})
	for id: Variant in floors.get("open", []):
		game.floors.open(StringName(str(id)))
	var machines: Array = state.get("machines", []).filter(func(entry: Variant) -> bool: return entry is Dictionary)
	for entry: Dictionary in machines:
		var floor := game.floors.get_floor(StringName(str(entry.get("floor", ""))))
		if floor != null:
			floor.place_machine(StringName(str(entry.get("machine", ""))), StringName(str(entry.get("slot", ""))), false)
	for id: Variant in state.get("upgrades", []):
		game.restore_upgrade(StringName(str(id)))
	# After the upgrades: the running batch is clamped to the machine's current duration.
	for entry: Dictionary in machines:
		var floor := game.floors.get_floor(StringName(str(entry.get("floor", ""))))
		if floor != null and entry.get("state") is Dictionary:
			floor.restore_machine(StringName(str(entry.get("machine", ""))), entry.state)
	game.floors.transfer.restore(state.get("transfer", {}))
	var transit: Dictionary = state.get("transit", {})
	for id: Variant in transit:
		var floor := game.floors.get_floor(StringName(str(id)))
		if floor != null and transit[id] is Dictionary:
			floor.restore_transit(transit[id])
	var orders: Dictionary = state.get("orders", {})
	var completed: Array[StringName] = []
	for id: Variant in orders.get("completed", []):
		completed.append(StringName(str(id)))
	game.orders.restore(completed, StringName(str(orders.get("current", ""))), int(orders.get("progress", 0)),
			int(orders.get("manual_sorts", 0)))
	game.tutorial_done = bool(state.get("tutorial_done", false))
	game.floors.show_floor(StringName(str(floors.get("shown", ""))))


## Format 1 (versions 0.1 to 0.2.2: one floor, one order) -> format 2.
static func migrate_v1(old: Dictionary) -> Dictionary:
	var state := old.duplicate(true)
	state["version"] = 2
	var machines: Array = []
	for entry: Variant in old.get("machines", []):
		if entry is Dictionary:
			var copy: Dictionary = entry.duplicate()
			copy["floor"] = "mining"
			machines.append(copy)
	state["machines"] = machines
	state["floors"] = {"open": ["mining"], "shown": "mining"}
	state["transfer"] = {"mode": "sell", "stored": 0}
	state["transit"] = {}
	var order: Dictionary = old.get("order", {}) if old.get("order") is Dictionary else {}
	var id := str(order.get("id", ""))
	var paid := bool(order.get("rewarded", false))
	state["orders"] = {
		"completed": [id] if paid else [],
		"current": "" if paid else id,
		"progress": 0 if paid else int(order.get("progress", 0)),
	}
	state.erase("order")
	return state


## Format 2 (version 0.3.0) -> format 3. Earlier manual sorts were not saved, except as the progress of
## the hand sorting order while it was active; nothing else is assumed.
static func migrate_v2(old: Dictionary) -> Dictionary:
	var state := old.duplicate(true)
	state["version"] = 3
	var orders: Dictionary = state.get("orders", {}) if state.get("orders") is Dictionary else {}
	orders["manual_sorts"] = int(orders.get("progress", 0)) if str(orders.get("current", "")) == "hand_sorting" else 0
	state["orders"] = orders
	return state


static func _strings(ids: Array[StringName]) -> Array:
	return ids.map(func(id: StringName) -> String: return String(id))
