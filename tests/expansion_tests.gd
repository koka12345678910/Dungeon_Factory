extends RefCounted
## Tests of Production Expansion 0.3: second floor, ingot transfer, multi-input queues, upgrades,
## combo, order sequence, save format 2. Started by run_tests.gd, which provides the helpers (`t`).

const DT := 1.0 / 60.0
const INGOT := &"iron_ingot"
const PLANK := &"wood_plank"
const SWORD := &"iron_sword"

## The test runner (run_tests.gd).
var t: SceneTree


func _init(runner: SceneTree) -> void:
	t = runner


func all() -> Array[Callable]:
	return [
		test_brief_numbers,
		test_forge_queue_limits_per_type,
		test_forge_reservations,
		test_forge_never_blocks_on_surplus,
		test_upgrades_change_only_their_machine,
		test_upgrade_chain,
		test_floor_unlock_conditions,
		test_switching_floors_keeps_everything,
		test_hidden_floor_runs_without_input_or_effects,
		test_sawmill_rate_and_belt_hold,
		test_manual_forge_flow,
		test_feeder_automates_forge,
		test_transfer_modes_and_buffer,
		test_no_ingot_lost_when_switching_modes,
		test_combo_rewards,
		test_combo_rules_in_game,
		test_order_sequence,
		test_orders_reached_early_pay_once,
		test_save_two_floors,
		test_save_in_the_middle_of_production,
		test_migration_from_0_2_1,
		test_migration_after_finished_order,
		test_analytics_0_3,
		test_floor_2_layout_never_moves,
		test_floor_2_fits_the_screen,
		test_long_lists_scroll,
		test_hud_on_floor_2,
		test_whole_content_can_be_completed,
	]


# --- Helpers ------------------------------------------------------------------------------

func check(condition: bool, message: String) -> void:
	t.check(condition, message)


## A game with the sorter, Mine II and an open second floor; plus the listed floor 2 machines.
func game_with_floor_2(machines: Array[StringName] = [], options := {}) -> GameController:
	var game: GameController = t.new_game([] as Array[StringName], 12345, options)
	game.economy.set_gold(100000)
	game.try_build(&"smelter")
	game.try_build(&"sorter")
	game.try_buy_upgrade(&"mine_speed")
	game.try_open_floor(&"blacksmith")
	for id in machines:
		game.try_build(id)
	return game


func smith(game: GameController) -> FactoryController:
	return game.floors.get_floor(&"blacksmith")


func stop_mine(game: GameController) -> void:
	game.factory.mine_paused = true


func make_forge(game: GameController) -> ProcessingMachine:
	var forge := ProcessingMachine.new()
	game.factory.add_child(forge)
	forge.setup(game.data.machines[&"forge"], game.factory)
	return forge


## Offers `count` items through the same reserve -> enqueue path the factory uses.
func offer(game: GameController, machine: ProcessingMachine, id: StringName, count: int) -> int:
	var accepted := 0
	for i in count:
		if machine.reserve(id):
			machine.enqueue(game.factory.spawn_item(id, Vector2.ZERO))
			accepted += 1
	return accepted


func step_machine(machine: ProcessingMachine, seconds: float) -> int:
	var made := 0
	for i in roundi(seconds / DT):
		for amount: int in machine.step(DT).values():
			made += amount
	return made


func bin_of(floor: FactoryController, id: StringName) -> StorageBin:
	return floor.find_bin_for(id)


## Every ingot or plank that exists on floor 2 or in the buffer (not yet consumed or sold).
func count_on_floor(floor: FactoryController, id: StringName) -> int:
	var count := floor._supply.count(id)
	for item in floor.get_items():
		if is_instance_valid(item) and item.definition.id == id and not item.is_sold_or_consumed():
			count += 1
	return count


# --- Data ---------------------------------------------------------------------------------

func test_brief_numbers() -> void:
	var data := GameData.load_from_disk()
	var costs := {&"sawmill": 300, &"forge": 450, &"feeder": 750}
	for id: StringName in costs:
		check(data.machines[id].cost == costs[id], "%s costs %d" % [id, costs[id]])
	var upgrades := {&"mine_speed": [150, 1.2], &"mine_speed_3": [350, 1.0], &"smelter_2": [200, 4.0],
			&"smelter_3": [450, 2.0], &"sawmill_2": [100, 3.0], &"forge_2": [500, 60.0]}
	check(data.upgrades.size() == upgrades.size(), "six upgrades")
	for id: StringName in upgrades:
		check(data.upgrades[id].cost == upgrades[id][0] and is_equal_approx(data.upgrades[id].value, upgrades[id][1]), "%s" % id)
	check(data.floors.size() == 2 and data.floors[&"blacksmith"].cost == 500, "two floors, the second costs 500")
	check(is_equal_approx(data.machines[&"sawmill"].recipe.duration, 4.0), "a plank every 4 s")
	var forge := data.machines[&"forge"]
	check(forge.recipe.id == &"forge_iron_sword" and is_equal_approx(forge.recipe.duration, 4.0), "existing forge recipe, 4 s")
	check(forge.input_capacity == ({INGOT: 6, PLANK: 3} as Dictionary[StringName, int]), "forge limits 6 / 3")
	check(data.resources[SWORD].sell_price == 50 and data.balance.transfer_capacity == 12, "sword 50, buffer 12")
	var rewards := [30, 40, 50, 60, 100, 75, 100, 150, 200, 300, 400]
	var amounts := [5, 15, 1, 1, 20, 1, 1, 1, 10, 1, 25]
	var sequence := data.order_sequence()
	check(sequence.size() == 11, "eleven orders")
	for i in mini(sequence.size(), 11):
		check(sequence[i].reward == rewards[i] and sequence[i].amount == amounts[i], "order %d: %d / %d G" % [i + 1, amounts[i], rewards[i]])


# --- Multi-input queues (B5) --------------------------------------------------------------

func test_forge_queue_limits_per_type() -> void:
	var game: GameController = t.new_game()
	var forge := make_forge(game)
	check(offer(game, forge, INGOT, 20) == 6, "at most 6 ingots")
	check(step_machine(forge, 5.0) == 0 and not forge.working, "ingots alone do not start the recipe")
	check(forge.can_accept(PLANK), "a queue full of ingots still takes planks")
	check(offer(game, forge, PLANK, 10) == 3, "at most 3 planks")
	check(not forge.can_accept(&"stone"), "foreign resources refused")
	check(step_machine(forge, 4.1) == 1, "one sword after 4 s")
	check(forge.count_waiting(INGOT) == 2 and forge.count_waiting(PLANK) == 1 and forge.working,
			"two batches taken: 4 ingots, 2 planks (%d, %d)" % [forge.count_waiting(INGOT), forge.count_waiting(PLANK)])
	check(step_machine(forge, 20.0) == 2, "nine materials make exactly 3 swords")
	check(forge.waiting_count() == 0 and not forge.working, "everything used once")
	var smelter := ProcessingMachine.new()
	game.factory.add_child(smelter)
	smelter.setup(game.data.machines[&"smelter"], game.factory)
	check(offer(game, smelter, &"iron_ore", 9) == 4, "smelter keeps its single queue of 4")
	await t.end_game(game)


func test_forge_reservations() -> void:
	var game: GameController = t.new_game()
	var forge := make_forge(game)
	for i in 6:
		check(forge.reserve(INGOT), "ingot place %d" % (i + 1))
	check(not forge.reserve(INGOT), "in-flight ingots hold all 6 places")
	check(forge.reserve(PLANK), "they hold no plank places")
	check(forge.waiting_count() == 0, "a reservation is not a material")
	check(step_machine(forge, 5.0) == 0, "reserved materials cannot be consumed")
	for i in 6:
		forge.enqueue(game.factory.spawn_item(INGOT, Vector2.ZERO))
	check(not forge.can_accept(INGOT) and forge.count_waiting(INGOT) == 6, "arrival turns a reservation into an item")
	forge.enqueue(game.factory.spawn_item(PLANK, Vector2.ZERO))
	step_machine(forge, DT)
	check(forge.working and forge.can_accept(INGOT), "starting a batch frees its places")
	await t.end_game(game)


func test_forge_never_blocks_on_surplus() -> void:
	var game := game_with_floor_2([&"forge"])
	stop_mine(game)
	game.floors.transfer.restore({"mode": "sell", "stored": 0})
	var floor := smith(game)
	var forge := floor.get_machine(&"forge") as ProcessingMachine
	var ingot_bin := bin_of(floor, INGOT)
	t.run(game, 30.0)
	var gold := game.economy.gold
	for i in 9:
		floor.route_to_bin(floor.spawn_item(INGOT, ingot_bin.position + Vector2(0, -60)), ingot_bin)
	t.run(game, 2.0)
	check(forge.count_waiting(INGOT) == 6, "queue holds 6 ingots")
	check(game.economy.gold == gold + 3 * 12, "3 surplus ingots sold at the normal price (+%d)" % (game.economy.gold - gold))
	gold = game.economy.gold
	floor.route_to_bin(floor.spawn_item(PLANK, Vector2.ZERO), bin_of(floor, PLANK))
	t.run(game, 6.5)
	check(game.economy.gold == gold + 50, "the missing plank starts the forge: sword sold for 50 (+%d)" % (game.economy.gold - gold))
	check(forge.count_waiting(INGOT) == 4, "exactly 2 ingots consumed")
	await t.end_game(game)


# --- Upgrades (B8) ------------------------------------------------------------------------

## The speed effect, with the 0.3 profile whose smelter upgrades use it.
func test_upgrades_change_only_their_machine() -> void:
	var game: GameController = t.new_game([] as Array[StringName], 12345, {"balance_profile": "v0_3_playtest"})
	var other: GameController = t.new_game([] as Array[StringName], 12345, {"balance_profile": "v0_3_playtest"})
	for g: GameController in [game, other]:
		g.economy.set_gold(10000)
		g.try_build(&"smelter")
	check(game.try_buy_upgrade(&"smelter_2"), "Smelter II bought")
	var upgraded := game.floors.get_machine(&"smelter") as ProcessingMachine
	var plain := other.floors.get_machine(&"smelter") as ProcessingMachine
	check(is_equal_approx(upgraded.duration, 1.6), "1.6 s")
	check(is_equal_approx(plain.duration, 2.0), "another game instance keeps 2 s")
	check(is_equal_approx(game.data.machines[&"smelter"].recipe.duration, 2.0), "the shared recipe is untouched")
	check(is_equal_approx((load("res://data/recipes/smelt_iron_ingot.tres") as RecipeDefinition).duration, 2.0), "recipe file untouched")
	check(game.try_buy_upgrade(&"smelter_3") and is_equal_approx(upgraded.duration, 1.2), "Smelter III: 1.2 s")
	offer(game, upgraded, &"iron_ore", 4)
	check(step_machine(upgraded, 1.25) == 1 and step_machine(upgraded, 1.2) == 1, "really works at the new speed")
	await t.end_game(game)
	await t.end_game(other)


func test_upgrade_chain() -> void:
	var game := game_with_floor_2()
	check(not game.try_buy_upgrade(&"smelter_3"), "Smelter III needs Smelter II")
	check(game.try_buy_upgrade(&"smelter_2") and game.try_buy_upgrade(&"smelter_3"), "bought in order")
	check(not game.try_buy_upgrade(&"sawmill_2") and not game.try_buy_upgrade(&"forge_2"), "floor 2 upgrades need their machines")
	game.try_build(&"sawmill")
	game.try_build(&"forge")
	check(game.try_buy_upgrade(&"sawmill_2") and is_equal_approx((game.floors.get_machine(&"sawmill") as ProcessingMachine).duration, 3.0), "Sawmill II: 3 s")
	check(game.try_buy_upgrade(&"forge_2") and (game.floors.get_machine(&"forge") as ProcessingMachine).product_price == 60, "Forge II: 60 gold a sword")
	check(game.try_buy_upgrade(&"mine_speed_3") and is_equal_approx(game.factory.mine.interval, 1.0), "Mine III: 1.0 s")
	var before: int = game.factory.stats.spawned
	t.run(game, 60.0)
	var made: int = game.factory.stats.spawned - before
	check(made >= 59, "the belt lets a resource through every second (%d in 60 s)" % made)
	await t.end_game(game)
	var early: GameController = t.new_game()
	early.economy.set_gold(10000)
	early.try_build(&"sorter")
	var gold := early.economy.gold
	check(not early.try_buy_upgrade(&"mine_speed_3") and early.economy.gold == gold, "Mine III before Mine II refused, nothing paid")
	await t.end_game(early)


# --- Floors (B2) --------------------------------------------------------------------------

func test_floor_unlock_conditions() -> void:
	var game: GameController = t.new_game()
	game.economy.set_gold(10000)
	check(not game.try_open_floor(&"blacksmith"), "locked at the start")
	game.try_build(&"sorter")
	check(not game.try_open_floor(&"blacksmith"), "locked with the sorter only")
	check(not game.try_build(&"sawmill") and not game.can_build(&"forge"), "floor 2 machines cannot be bought before the floor")
	game.try_buy_upgrade(&"mine_speed")
	game.economy.set_gold(499)
	check(not game.try_open_floor(&"blacksmith") and game.economy.gold == 499, "499 gold is not enough")
	game.economy.set_gold(500)
	check(game.try_open_floor(&"blacksmith") and game.economy.gold == 0, "opens for 500")
	check(game.floors.shown_id == &"blacksmith" and smith(game).visible and not game.factory.visible, "the new floor is shown")
	game.economy.set_gold(1000)
	check(not game.try_open_floor(&"blacksmith") and game.economy.gold == 1000, "cannot be bought twice")
	check(game.floors.transfer.mode == ResourceTransfer.Mode.SELL, "ingots are still sold")
	game.try_build(&"forge")
	check(game.floors.transfer.mode == ResourceTransfer.Mode.SUPPLY, "building the forge starts the supply")
	await t.end_game(game)


func test_switching_floors_keeps_everything() -> void:
	var game := game_with_floor_2([&"sawmill", &"forge", &"feeder"])
	var first := game.factory
	var second := smith(game)
	t.run(game, 20.0)
	var items := [first.get_items().size(), second.get_items().size()]
	var stats := [first.stats.duplicate(), second.stats.duplicate()]
	var gold := game.economy.gold
	for i in 21:
		game.floors.show_floor(&"mining" if i % 2 == 0 else &"blacksmith")
	check(game.floors.shown_id == &"mining" and first.visible and not second.visible, "only the shown floor is visible")
	check(game.floors.get_floor(&"mining") == first and game.floors.get_floor(&"blacksmith") == second, "the same floor objects")
	check(game.floors.all().size() == 2 and game.floors.get_child_count() == 1, "no second copy of a floor")
	check([first.get_items().size(), second.get_items().size()] == items, "no items created or lost")
	check([first.stats, second.stats] == stats and game.economy.gold == gold, "switching simulates and pays nothing")
	check(second._machines.size() == 2 and second._sorters.size() == 1, "no duplicated machines")
	await t.end_game(game)

	# One game switches floors all the time, the other never: the result must be the same.
	var results: Array = []
	for switching: bool in [false, true]:
		var g := game_with_floor_2([&"sawmill", &"forge", &"feeder"])
		for i in 60 * 60:
			if switching and i % 37 == 0:
				g.floors.show_floor(&"mining" if g.floors.shown_id == &"blacksmith" else &"blacksmith")
			g.step(DT)
		results.append([g.economy.gold, g.swords_produced, g.factory.stats.spawned])
		await t.end_game(g)
	check(results[0] == results[1], "a minute with and without switching is identical (%s)" % [results])
	check(results[0][1] >= 5, "swords were made (%d)" % results[0][1])


func test_hidden_floor_runs_without_input_or_effects() -> void:
	var game := game_with_floor_2([&"sawmill"])
	var first := game.factory
	check(game.floors.shown_id == &"blacksmith" and first.process_mode == Node.PROCESS_MODE_DISABLED, "floor 1 hidden, its nodes are off")
	var sold: int = first.stats.sold
	var sounds: Array[StringName] = []
	first.sfx.connect(func(event: StringName) -> void: sounds.append(event))
	t.run(game, 20.0)
	check(first.stats.sold > sold, "floor 1 keeps selling (%d)" % (first.stats.sold - sold))
	check(sounds.is_empty(), "and is silent")
	var fx := first.get_node("Fx")
	var emitting := fx.find_children("*", "CPUParticles2D", true, false).filter(func(p: CPUParticles2D) -> bool: return p.emitting)
	check(emitting.is_empty(), "no particles on the hidden floor")
	# A tap where floor 1 has an item must not select it.
	for i in 3:
		await t.process_frame
	first.conveyor.items.clear()
	var item := first._spawn_on_conveyor(&"stone")
	var selections: Array[StringName] = []
	first.item_selected.connect(func(id: StringName) -> void: selections.append(id))
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = first.get_global_transform_with_canvas() * item.sim_position
	t.root.push_input(press, true)
	first.input.handle_tap(item.sim_position)
	check(selections.is_empty() and first.input.selected == null, "hidden floor ignores taps")
	game.hud.close_sheet()
	game.floors.show_floor(&"mining")
	first.input.handle_tap(item.sim_position)
	check(first.input.selected == item, "shown again: taps work")
	game.floors.show_floor(&"blacksmith")
	check(first.input.selected == null, "leaving a floor drops the selection")
	await t.end_game(game)


# --- Blacksmith chain (B3, B4) ------------------------------------------------------------

func test_sawmill_rate_and_belt_hold() -> void:
	var game := game_with_floor_2([&"sawmill"])
	stop_mine(game)
	var floor := smith(game)
	var planks: Array[StringName] = []
	floor.item_produced.connect(func(id: StringName) -> void: planks.append(id))
	t.run(game, 12.1)
	check(planks.size() == 3 and planks[0] == PLANK, "3 planks in 12 s (%d)" % planks.size())
	var missed: int = floor.stats.sold_unsorted
	t.run(game, 120.0)
	check(floor.stats.sold_unsorted == missed and missed == 0, "unattended planks are not sold for 1")
	check(floor.conveyor.items.size() >= 4, "the belt fills up and waits (%d)" % floor.conveyor.items.size())
	var total := planks.size()
	t.run(game, 30.0)
	check(planks.size() == total, "the sawmill pauses while there is no room")
	check(count_on_floor(floor, PLANK) == total, "every plank still exists (%d of %d)" % [count_on_floor(floor, PLANK), total])
	var item := floor.conveyor.items[0]
	check(floor.try_manual_sort(item, bin_of(floor, PLANK)), "sorted by hand")
	t.run(game, 6.0)
	check(planks.size() > total, "and works again after a place is free")
	await t.end_game(game)


func test_manual_forge_flow() -> void:
	var game := game_with_floor_2([&"sawmill", &"forge"])
	var floor := smith(game)
	var guard := 0
	while game.swords_produced < 3 and guard < 60 * 120:
		guard += 1
		game.step(DT)
		if guard % 30 == 0 and not floor.conveyor.items.is_empty():
			var item := floor.conveyor.items[0]
			floor.input.handle_tap(item.sim_position)
			floor.input.handle_tap(bin_of(floor, item.definition.id).position)
	check(game.swords_produced == 3, "3 swords by hand with the two-tap input (%.0f s)" % (guard * DT))
	check(floor.stats.manual_sorted >= 9 and floor.stats.auto_sorted == 0, "all sorted by hand (%d)" % floor.stats.manual_sorted)
	var belt_item := floor.spawn_item(INGOT, floor.conveyor.point_at(0.0))
	floor.conveyor.add_item(belt_item)
	check(not floor.try_manual_sort(belt_item, bin_of(floor, PLANK)), "ingot into the plank bin refused")
	await t.end_game(game)


func test_feeder_automates_forge() -> void:
	var game := game_with_floor_2([&"sawmill", &"forge"])
	var floor := smith(game)
	t.run(game, 60.0)
	check(game.swords_produced == 0 and floor.conveyor.items.size() > 3, "without a feeder materials wait on the belt")
	check(game.try_build(&"feeder"), "feeder bought while the belt is full")
	t.run(game, 120.0)
	check(game.swords_produced >= 12, "swords without taps (%d in 2 min)" % game.swords_produced)
	check(floor.stats.manual_sorted == 0 and floor.stats.sold_unsorted == 0, "no manual work, nothing wasted")
	var before := game.swords_produced
	t.run(game, 600.0)
	check(game.swords_produced - before >= 60, "still running after 10 more minutes (%d)" % (game.swords_produced - before))
	await t.end_game(game)


func test_transfer_modes_and_buffer() -> void:
	var game := game_with_floor_2()
	stop_mine(game)
	t.run(game, 30.0)
	var first := game.factory
	var floor := smith(game)
	var smelter := first.get_machine(&"smelter") as ProcessingMachine
	var transfer := game.floors.transfer
	floor._transfer_in = null  # nothing leaves the buffer during this test
	var gold := game.economy.gold
	first._ship_product(INGOT, smelter)
	t.run(game, 1.0)
	check(game.economy.gold == gold + 12 and transfer.stored == 0, "Sell: sold for 12")
	game.set_routing_mode(ResourceTransfer.Mode.SUPPLY)
	gold = game.economy.gold
	for i in 15:
		first._ship_product(INGOT, smelter)
	t.run(game, 1.0)
	check(transfer.stored == 12, "buffer holds 12 (%d)" % transfer.stored)
	check(game.economy.gold == gold + 3 * 12, "the other 3 are sold at the normal price (+%d)" % (game.economy.gold - gold))
	gold = game.economy.gold
	first._ship_product(&"stone", smelter)
	t.run(game, 1.0)
	check(transfer.stored == 12 and game.economy.gold == gold + 2, "other products never use the buffer")
	await t.end_game(game)


func test_no_ingot_lost_when_switching_modes() -> void:
	var game := game_with_floor_2([&"sawmill"])
	stop_mine(game)
	t.run(game, 30.0)
	var floor := smith(game)
	var first := game.factory
	var smelter := first.get_machine(&"smelter") as ProcessingMachine
	var transfer := game.floors.transfer
	var sold := [0]
	for f in game.floors.all():
		f.item_sold.connect(func(id: StringName, _price: int) -> void: sold[0] += 1 if id == INGOT else 0)
	for i in 40:
		game.set_routing_mode(ResourceTransfer.Mode.SUPPLY if i % 3 != 0 else ResourceTransfer.Mode.SELL)
		first._ship_product(INGOT, smelter)
		t.run(game, 0.25)  # switches while ingots are in flight
	t.run(game, 2.0)
	var alive: int = transfer.stored + count_on_floor(floor, INGOT)
	check(sold[0] + alive == 40, "40 ingots: %d sold + %d kept" % [sold[0], alive])
	game.set_routing_mode(ResourceTransfer.Mode.SELL)
	var kept := transfer.stored
	t.run(game, 1.0)
	check(transfer.stored + count_on_floor(floor, INGOT) == alive and kept > 0, "stored ingots survive the switch to Sell")
	await t.end_game(game)


# --- Combo (B6) ---------------------------------------------------------------------------

func test_combo_rewards() -> void:
	var economy := EconomyManager.new(0, 10.0)
	var data := GameData.load_from_disk()
	var combo := ComboTracker.new(economy, data.balance.combo_rewards, true)
	var expected := {4: 0, 5: 2, 9: 2, 10: 7, 19: 7, 20: 19, 60: 19}
	for i in range(1, 61):
		combo.record_success()
		if expected.has(i):
			check(economy.gold == expected[i], "%d in a row: %d gold in total (%d)" % [i, expected[i], economy.gold])
	check(combo.count == 60, "the series goes on after 20")
	var ended: Array[int] = []
	combo.ended.connect(func(count: int) -> void: ended.append(count))
	combo.break_series()
	combo.break_series()
	check(combo.count == 0 and ended == ([60] as Array[int]), "reset once")
	for i in 5:
		combo.record_success()
	check(economy.gold == 21, "a new series pays again")
	var off := ComboTracker.new(economy, data.balance.combo_rewards, false)
	for i in 30:
		off.record_success()
	check(off.count == 0 and economy.gold == 21, "switched off in the balance: no series, no gold")


func test_combo_rules_in_game() -> void:
	var game := game_with_floor_2()
	stop_mine(game)
	t.run(game, 20.0)
	var first := game.factory
	game.combo.break_series()
	var sort := func(floor: FactoryController, id: StringName, right: bool) -> void:
		var item := floor.spawn_item(id, floor.conveyor.point_at(0.0))
		floor.conveyor.add_item(item)
		var target := floor.find_bin_for(id)
		if not right:
			target = floor.bins[0] if floor.bins[0] != target else floor.bins[1]
		floor.try_manual_sort(item, target)
		floor.conveyor.remove_item(item)
	game.floors.show_floor(&"mining")
	for i in 3:
		sort.call(first, &"stone", true)
	check(game.combo.count == 3, "manual sorts count")
	first.auto_sort(first._spawn_on_conveyor(&"crystal"))
	check(game.combo.count == 3, "automatic sorting neither adds nor resets")
	sort.call(first, &"stone", false)
	check(game.combo.count == 0, "wrong bin resets")
	sort.call(first, &"stone", true)
	sort.call(first, &"stone", true)
	first._send_unsorted_to_station(first._spawn_on_conveyor(&"stone"))
	check(game.combo.count == 0, "a missed item on the shown floor resets")
	game.floors.show_floor(&"blacksmith")
	sort.call(smith(game), PLANK, true)
	sort.call(smith(game), INGOT, true)
	first._send_unsorted_to_station(first._spawn_on_conveyor(&"stone"))
	check(game.combo.count == 2, "a missed item on the hidden floor does not")
	await t.end_game(game)


# --- Orders (B7) --------------------------------------------------------------------------

func test_order_sequence() -> void:
	var game: GameController = t.new_game()
	var orders := game.orders
	var label := game.hud.get_node("%OrderLabel") as Label
	var bar := game.hud.get_node("%OrderBar") as ProgressBar
	for i in 3:
		orders.record_manual_sort()
	check(orders.definition.id == &"smith_ingots" and orders.progress == 0, "sorting does not count for a selling order")
	for i in 7:
		orders.record_sale(INGOT)
	check(orders.definition.id == &"hand_sorting" and orders.progress == 3, "sorts made before the order count")
	check(label.text == "Sorted 3/15" and bar.max_value == 15.0, "HUD shows the new order (%s)" % label.text)
	for i in 12:
		orders.record_manual_sort()
	check(orders.definition.id == &"build_sorter" and label.text == "Auto Sorter", "then build the sorter (%s)" % label.text)
	var gold := 10000
	game.economy.set_gold(gold)
	game.try_build(&"sorter")
	check(game.economy.gold == gold - 250 + 50, "sorter order pays 50")
	game.try_buy_upgrade(&"mine_speed")
	check(orders.definition.id == &"sell_crystals", "mine upgrade done")
	for i in 20:
		orders.record_sale(&"crystal")
	gold = game.economy.gold
	game.try_open_floor(&"blacksmith")
	check(game.economy.gold == gold - 500 + 75 and orders.definition.id == &"build_sawmill", "floor order pays 75")
	game.try_build(&"sawmill")
	for i in 5:
		orders.record_produced(SWORD)
	game.try_build(&"forge")
	check(orders.definition.id == &"first_swords" and orders.progress == 0, "swords made earlier do not count")
	orders.record_sale(SWORD)
	check(orders.progress == 0, "selling is not producing")
	for i in 10:
		orders.record_produced(SWORD)
	game.try_build(&"feeder")
	var finished := [0]
	orders.all_completed.connect(func() -> void: finished[0] += 1)
	for i in 40:
		orders.record_produced(SWORD)
	check(orders.all_done and finished[0] == 1 and orders.completed_ids().size() == 11, "all 11 orders, reported once")
	check(label.text == "All done!", "HUD says so (%s)" % label.text)
	gold = game.economy.gold
	for i in 40:
		orders.record_produced(SWORD)
		orders.record_sale(INGOT)
		orders.record_manual_sort()
	orders.refresh()
	check(game.economy.gold == gold, "nothing is paid after the end")
	await t.end_game(game)


## Machines bought ahead of their order are credited when the order becomes active, once.
func test_orders_reached_early_pay_once() -> void:
	var game := game_with_floor_2([&"sawmill", &"forge", &"feeder"])
	stop_mine(game)
	game.set_routing_mode(ResourceTransfer.Mode.SELL)
	var orders := game.orders
	check(orders.definition.id == &"smith_ingots" and orders.completed_ids().is_empty(), "still the first order")
	var paid: Array[StringName] = []
	orders.completed.connect(func(order: OrderDefinition) -> void: paid.append(order.id))
	var gold := game.economy.gold
	for i in 5:
		orders.record_sale(INGOT)
	for i in 15:
		orders.record_manual_sort()
	check(game.economy.gold == gold + 30 + 40 + 50 + 60 and orders.definition.id == &"sell_crystals", "sorter and Mine II credited at once")
	gold = game.economy.gold
	for i in 20:
		orders.record_sale(&"crystal")
	check(game.economy.gold == gold + 100 + 75 + 100 + 150 and orders.definition.id == &"first_swords", "floor, sawmill and forge credited at once")
	var unique := {}
	for id in paid:
		unique[id] = true
	check(paid.size() == 8 and unique.size() == 8, "each order once (%s)" % [paid])
	# Restarting in this state pays nothing again.
	game.save_game()
	gold = game.economy.gold
	await t.end_game(game)
	var loaded: GameController = t.new_game()
	check(loaded.economy.gold == gold and loaded.orders.definition.id == &"first_swords", "no reward after loading")
	check(loaded.orders.completed_ids().size() == 8, "finished orders remembered")
	await t.end_game(loaded)


# --- Saves (B9) ---------------------------------------------------------------------------

func test_save_two_floors() -> void:
	var game := game_with_floor_2([&"sawmill", &"forge", &"feeder"])
	for id: StringName in [&"mine_speed_3", &"smelter_2", &"sawmill_2", &"forge_2"]:
		check(game.try_buy_upgrade(id), "%s bought" % id)
	t.run(game, 45.0)
	var expected := GameState.build(game)
	game.save_game()
	var swords_before := game.economy.gold
	await t.end_game(game)

	var loaded: GameController = t.new_game()
	check(loaded.economy.gold == swords_before, "gold")
	check(loaded.floors.shown_id == &"blacksmith" and smith(loaded).visible and not loaded.factory.visible, "active floor")
	for id: StringName in [&"smelter", &"sorter", &"sawmill", &"forge", &"feeder"]:
		check(loaded.floors.has_machine(id), "%s restored" % id)
	check((loaded.floors.get_machine(&"forge") as ProcessingMachine).product_price == 60
			and (loaded.floors.get_machine(&"sawmill") as ProcessingMachine).duration == 3.0 and loaded.factory.mine.interval == 1.0, "upgrades applied")
	check(loaded.floors.transfer.mode == ResourceTransfer.Mode.SUPPLY, "routing mode")
	var again := GameState.build(loaded)
	check(JSON.stringify(again) == JSON.stringify(expected), "saving right after loading gives the same state\n%s\n%s" % [JSON.stringify(expected), JSON.stringify(again)])
	t.run(loaded, 60.0)
	check(loaded.swords_produced >= 5, "production continues (%d)" % loaded.swords_produced)
	await t.end_game(loaded)


## Saves at many moments of the cycle: materials are never duplicated or lost.
func test_save_in_the_middle_of_production() -> void:
	var materials := func(game: GameController) -> Array[int]:
		var floor := smith(game)
		var forge := floor.get_machine(&"forge") as ProcessingMachine
		var ingots: int = game.floors.transfer.stored + count_on_floor(floor, INGOT) + (2 if forge.working else 0)
		for item in game.factory.get_items():
			if item.destination_id == FactoryController.LIFT_ID and not item.is_sold_or_consumed():
				ingots += 1
		var planks: int = count_on_floor(floor, PLANK) + (1 if forge.working else 0)
		return [ingots, planks]
	var game := game_with_floor_2([&"sawmill", &"forge", &"feeder"])
	t.run(game, 25.0)
	var seen_working := false
	for i in 25:
		t.run(game, 0.37)
		var before: Array[int] = materials.call(game)
		var forge := smith(game).get_machine(&"forge") as ProcessingMachine
		var batch := [forge.working, snappedf(forge.progress, 0.001)]
		seen_working = seen_working or forge.working
		game.save_game()
		var loaded: GameController = t.new_game()
		var after: Array[int] = materials.call(loaded)
		check(after == before, "save %d: ingots and planks %s -> %s" % [i, before, after])
		var restored := smith(loaded).get_machine(&"forge") as ProcessingMachine
		check([restored.working, snappedf(restored.progress, 0.001)] == batch, "save %d: the batch continues %s" % [i, batch])
		await t.end_game(loaded)
	check(seen_working, "some saves were made during forging")
	await t.end_game(game)

	# A saved batch makes exactly one sword, even when nothing else is left.
	var single := game_with_floor_2([&"forge"])
	stop_mine(single)
	t.run(single, 30.0)
	var machine := smith(single).get_machine(&"forge") as ProcessingMachine
	single.floors.transfer.restore({"mode": "sell", "stored": 0})
	offer(single, machine, INGOT, 2 - machine.count_waiting(INGOT))
	offer(single, machine, PLANK, 1)
	t.run(single, 2.0)
	check(machine.working, "forging")
	single.save_game()
	await t.end_game(single)
	var resumed: GameController = t.new_game()
	stop_mine(resumed)
	t.run(resumed, 1.9)
	check(resumed.swords_produced == 0, "not finished early")
	t.run(resumed, 10.0)
	check(resumed.swords_produced == 1, "one sword from the saved batch (%d)" % resumed.swords_produced)
	await t.end_game(resumed)


func test_migration_from_0_2_1() -> void:
	# Written exactly as version 0.2.1 did.
	var old := {"version": 1, "gold": 321, "machines": [{"machine": "smelter", "slot": "smelter_slot"}, {"machine": "sorter", "slot": "sorter_slot"}],
			"upgrades": ["mine_speed"], "order": {"id": "smith_ingots", "progress": 3, "rewarded": false}, "tutorial_done": true}
	t._write_text(t.TEST_SAVE, JSON.stringify(old))
	var game: GameController = t.new_game()
	check(game.economy.gold == 321, "gold kept, nothing paid yet")
	check(game.factory.has_machine(&"smelter") and game.factory.has_machine(&"sorter"), "machines on floor 1")
	check(is_equal_approx(game.factory.mine.interval, 1.2) and game.has_upgrade(&"mine_speed"), "the old mine upgrade is Mine II")
	check(game.orders.definition.id == &"smith_ingots" and game.orders.progress == 3, "order progress kept")
	check(game.floors.open_ids().size() == 1 and game.floors.transfer.mode == ResourceTransfer.Mode.SELL, "one floor, ingots are sold")
	check(game.tutorial_done and not game.new_game, "not a new game")
	game.save_game()
	check(int(t._read_json(t.TEST_SAVE).get("version", 0)) == 3, "saved in the new format")
	check(int(t._read_json(t.TEST_SAVE + ".bak").get("version", 0)) == 1, "the old save stays as a backup")
	await t.end_game(game)
	# The old file as a backup of a damaged new save also works.
	t._write_text(t.TEST_SAVE, "broken")
	var from_backup: GameController = t.new_game()
	check(from_backup.economy.gold == 321 and from_backup.factory.has_machine(&"sorter"), "migrated from the backup")
	await t.end_game(from_backup)


func test_migration_after_finished_order() -> void:
	var old := {"version": 1, "gold": 100, "machines": [{"machine": "sorter", "slot": "sorter_slot"}], "upgrades": [],
			"order": {"id": "smith_ingots", "progress": 5, "rewarded": true}, "tutorial_done": true}
	t._write_text(t.TEST_SAVE, JSON.stringify(old))
	var game: GameController = t.new_game()
	check(game.orders.is_completed(&"smith_ingots") and game.economy.gold == 100, "the old reward is not paid again")
	check(game.orders.definition.id == &"hand_sorting", "continues with the second order")
	for i in 15:
		game.orders.record_manual_sort()
	check(game.economy.gold == 100 + 40 + 50 and game.orders.definition.id == &"buy_mine_2", "the old sorter is credited in its turn")
	await t.end_game(game)


# --- Analytics (B11) ----------------------------------------------------------------------

func test_analytics_0_3() -> void:
	var game := game_with_floor_2([&"sawmill", &"forge", &"feeder"], {"analytics_enabled": true})
	game.set_routing_mode(ResourceTransfer.Mode.SELL)
	game.set_routing_mode(ResourceTransfer.Mode.SELL)
	game.set_routing_mode(ResourceTransfer.Mode.SUPPLY)
	game.floors.show_floor(&"mining")
	t.run(game, 40.0)
	for i in 5:
		game.combo.record_success()
	for order in game.orders.get_sequence():
		for i in order.amount:
			game.orders.record_manual_sort()
			game.orders.record_sale(order.target_id)
			game.orders.record_produced(order.target_id)
	await t.end_game(game)
	var by_name := {}
	for record: Dictionary in t._events():
		by_name[record.event] = by_name.get(record.event, []) + [record]
	for event in ["floor_unlocked", "floor_changed", "routing_mode_changed", "sword_produced", "forge_built", "feeder_built",
			"combo_milestone", "all_orders_completed"]:
		check(by_name.has(event), "event %s" % event)
	check(by_name.get("all_orders_completed", []).size() == 1, "all_orders_completed once")
	check(by_name.get("forge_built", []).size() == 1 and by_name.get("feeder_built", []).size() == 1, "built events once")
	var modes: Array = by_name.get("routing_mode_changed", []).map(func(r: Dictionary) -> String: return "%s/%s" % [r.mode, r.source])
	check(modes == ["supply_forge/auto", "sell/player", "supply_forge/player"], "only real changes are logged (%s)" % [modes])
	check(by_name.combo_milestone[0].combo == 5 and by_name.combo_milestone[0].reward == 2, "milestone data")
	check(by_name.sword_produced.size() == by_name.sword_produced[-1].swords_total, "one event per sword")


# --- Layout and menus ---------------------------------------------------------------------

func test_floor_2_layout_never_moves() -> void:
	var original: Vector2i = t.root.size
	for screen: Array in t.SCREENS:
		var game: GameController = t.new_game()
		game.economy.set_gold(100000)
		game.try_build(&"smelter")
		game.try_build(&"sorter")
		await t._open_screen(game, screen)
		var base := game.factory.transform
		var tag := "%s" % screen[0]
		game.try_buy_upgrade(&"mine_speed")
		game.hud.open_sheet(HUD.Sheet.BUILD)
		await t._settle()
		t._press_card(game, 2)
		check(game.floors.is_open(&"blacksmith"), tag + " floor opened from the Build menu")
		await t._settle()
		var floor := smith(game)
		check(floor.transform.is_equal_approx(base), "%s: both floors use the same place (%s, %s)" % [tag, floor.position, base.origin])
		for sheet: HUD.Sheet in [HUD.Sheet.BUILD, HUD.Sheet.UPGRADE, HUD.Sheet.ORDERS, HUD.Sheet.SETTINGS]:
			game.hud.open_sheet(sheet)
			await t._settle()
			check(floor.transform.is_equal_approx(base), "%s: open sheet %d" % [tag, sheet])
			game.hud.close_sheet()
		for id: StringName in [&"sawmill", &"forge", &"feeder"]:
			game.try_build(id)
			await t._settle()
			check(floor.transform.is_equal_approx(base), "%s: %s built" % [tag, id])
		for i in 6:
			game.combo.record_success()
		game.floors.show_floor(&"mining")
		await t._settle()
		check(game.factory.transform.is_equal_approx(base) and floor.transform.is_equal_approx(base), tag + " combo and floor switch")
		await t.end_game(game)
	t.root.size = original
	await t.process_frame


func test_floor_2_fits_the_screen() -> void:
	var original: Vector2i = t.root.size
	for screen: Array in t.SCREENS:
		var game := game_with_floor_2([&"sawmill", &"forge", &"feeder"])
		await t._open_screen(game, screen)
		game.hud.close_sheet()
		var floor := smith(game)
		var to_screen := floor.get_global_transform_with_canvas()
		var top := (game.hud.get_node("%HintLabel") as Control).get_global_rect().end.y
		var bottom := (game.hud.get_node("%BottomBar") as Control).get_global_rect().position.y
		var free := Rect2(0, top, t.root.get_visible_rect().size.x, bottom - top)
		var rects := {}
		for node: Node2D in [floor.lift, floor.station] + floor.bins + floor.slots.values():
			var size: Vector2 = node.get("display_size")
			rects[node.name] = Rect2(node.position - size * 0.5, size)
		# Progress bar and two rows of queue dots under the forge.
		rects["forge queue"] = Rect2(floor.slots[&"forge_slot"].position + Vector2(-60, 0), Vector2(120, 140))
		for part: String in rects:
			var rect: Rect2 = to_screen * (rects[part] as Rect2)
			check(free.grow(0.5).encloses(rect), "%s: %s on screen (%s in %s)" % [screen[0], part, rect, free])
		await t.end_game(game)
	t.root.size = original
	await t.process_frame


func test_long_lists_scroll() -> void:
	var original: Vector2i = t.root.size
	for screen: Array in t.SCREENS:
		for language: String in GameSettings.LANGUAGES:
			var game := game_with_floor_2([&"sawmill", &"forge"], {"language_override": language})
			await t._open_screen(game, screen)
			var tag := "%s %s" % [screen[0], language]
			var top := (game.hud.get_node("%TopBar") as Control).get_global_rect().end.y
			var bottom := (game.hud.get_node("%BottomBar") as Control).get_global_rect().position.y
			var scroll := game.hud.get_node("%CardScroll") as ScrollContainer
			for sheet: HUD.Sheet in [HUD.Sheet.BUILD, HUD.Sheet.UPGRADE, HUD.Sheet.ORDERS]:
				game.hud.open_sheet(sheet)
				await t._settle()
				var rect := (game.hud.get_node("%Sheet") as Control).get_global_rect()
				check(rect.position.y >= top and rect.end.y <= bottom, "%s sheet %d between the bars (%s, %s..%s)" % [tag, sheet, rect, top, bottom])
			# The last order card can be reached by scrolling.
			var cards := game.hud.get_node("%Cards") as Control
			check(cards.get_child_count() == 11, "all orders listed")
			scroll.scroll_vertical = 100000
			await t._settle()
			var last := (cards.get_child(-1) as Control).get_global_rect()
			check(scroll.get_global_rect().grow(1.0).encloses(last), "%s: scrolled to the last card (%s in %s)" % [tag, last, scroll.get_global_rect()])
			# Refreshing the numbers must not jump back to the top or replace buttons.
			var position := scroll.scroll_vertical
			var first_card := cards.get_child(0)
			game.economy.add(1)
			game.orders.record_sale(INGOT)
			await t._settle()
			check(scroll.scroll_vertical == position and cards.get_child(0) == first_card, tag + ": a sale keeps the list as it is")
			await t.end_game(game)
	t.root.size = original
	await t.process_frame


func test_hud_on_floor_2() -> void:
	for language: String in GameSettings.LANGUAGES:
		var game := game_with_floor_2([], {"language_override": language})
		for i in 20:
			game.combo.record_success()
		game.economy.set_gold(1234567)
		for floor: StringName in [&"blacksmith", &"mining"]:
			game.floors.show_floor(floor)
			for sheet: HUD.Sheet in [HUD.Sheet.BUILD, HUD.Sheet.UPGRADE, HUD.Sheet.ORDERS]:
				game.hud.open_sheet(sheet)
				for i in 4:
					await t.process_frame
				for panel in ["TopBar", "Sheet"]:
					t._check_inside(game, panel, t.root.get_visible_rect().size.x, "%s %s sheet %d" % [language, floor, sheet])
		# Every order label fits the top bar.
		for order in game.orders.get_sequence():
			game.orders.definition = order
			game.orders.progress_changed.emit(0, order.amount)
			for i in 2:
				await t.process_frame
			t._check_inside(game, "TopBar", t.root.get_visible_rect().size.x, "%s order %s" % [language, order.id])
		game.hud.close_sheet()
		var nav := game.hud.get_node("%FloorNav") as Control
		var hint := game.hud.get_node("%HintLabel") as Label
		var combo := game.hud.get_node("%ComboLabel") as Label
		combo.scale = Vector2.ONE
		check(nav.visible and nav.get_child_count() == 2, "two floor buttons")
		for button: Button in nav.get_children():
			check(button.size.x >= 60.0 and button.size.y >= 60.0, "floor button is big enough to tap (%s)" % button.size)
		check(hint.text != "" and combo.visible, "hint and combo shown together")
		check(nav.get_global_rect().end.x <= hint.get_global_rect().position.x + 0.5
				and hint.get_global_rect().end.x <= combo.get_global_rect().position.x + 0.5, "%s: floor buttons, hint and combo do not overlap (%s %s %s)" % [
				language, nav.get_global_rect(), hint.get_global_rect(), combo.get_global_rect()])
		(nav.get_child(1) as Button).pressed.emit()
		check(game.floors.shown_id == &"blacksmith", "button 2 shows floor 2")
		(nav.get_child(0) as Button).pressed.emit()
		check(game.floors.shown_id == &"mining" and (nav.get_child(0) as Button).button_pressed, "button 1 shows floor 1")
		# Captions on floor 2 slots.
		for slot: BuildSlot in smith(game).slots.values():
			var text := TranslationServer.translate(slot.caption)
			var size := BuildSlot.fit_font_size(ThemeDB.fallback_font, text, 22, slot.display_size.x - 10.0)
			check(size >= 16, "%s caption %s readable (%d px)" % [language, text, size])
		await t.end_game(game)
	var single: GameController = t.new_game()
	check(not (single.hud.get_node("%FloorNav") as Control).visible, "no floor buttons with one floor")
	await t.end_game(single)


# --- The whole game -----------------------------------------------------------------------

## Plays without cheating: sorts by hand, buys whatever the orders need. No dead end allowed.
func test_whole_content_can_be_completed() -> void:
	var game: GameController = t.new_game([] as Array[StringName], 4)
	var steps := 0
	while not game.orders.all_done and steps < 60 * 60 * 40:
		steps += 1
		game.step(DT)
		if steps % 60 == 0:
			for floor in game.floors.all():
				var items := floor.conveyor.items
				if not items.is_empty():
					floor.try_manual_sort(items[0], floor.find_bin_for(items[0].definition.id))
			for id: StringName in [&"smelter", &"sorter", &"sawmill", &"forge", &"feeder"]:
				game.try_build(id)
			game.try_buy_upgrade(&"mine_speed")
			game.try_open_floor(&"blacksmith")
	check(game.orders.all_done, "all orders completed in %.1f min" % (steps * DT / 60.0))
	await t.end_game(game)
