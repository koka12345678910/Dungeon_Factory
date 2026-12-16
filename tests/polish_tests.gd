extends RefCounted
## Tests of 0.3.1: new upgrade effects (bonus ingots, sword price), manual sorts counted from the start
## of the game, save format 3, goal hints and the art of floor 2. Started by run_tests.gd (`t`).

const DT := 1.0 / 60.0
const INGOT := &"iron_ingot"
const PLANK := &"wood_plank"
const SWORD := &"iron_sword"
## Saves written by the real 0.3.0 build.
const SAVE_0_3_0_FULL := "res://tests/fixtures/save_0_3_0_full.json"
const SAVE_0_3_0_SORTING := "res://tests/fixtures/save_0_3_0_sorting.json"

var t: SceneTree
## Helpers shared with the 0.3 tests.
var e: RefCounted


func _init(runner: SceneTree, expansion: RefCounted) -> void:
	t = runner
	e = expansion


func all() -> Array[Callable]:
	return [
		test_profiles_side_by_side,
		test_bonus_batches_are_deterministic,
		test_bonus_ingot_in_the_factory,
		test_bonus_with_full_buffer_and_mode_switch,
		test_bonus_counter_survives_saves,
		test_forge_2_price_paid_once,
		test_forge_2_batch_rule_and_save,
		test_manual_sorts_from_the_start,
		test_manual_sort_order_completes_at_once,
		test_migration_from_0_3_0_full,
		test_migration_from_0_3_0_sorting,
		test_migration_chain_from_0_1,
		test_goal_hint_always_tells_the_goal,
		test_menu_shows_prices_and_conditions,
		test_floor_tip_once_and_on_screen,
		test_floor_2_art,
	]


func check(condition: bool, message: String) -> void:
	t.check(condition, message)


func smelter_of(game: GameController) -> ProcessingMachine:
	return game.floors.get_machine(&"smelter") as ProcessingMachine


## A game with a smelter only, no mining.
func quiet_game(upgrades: Array[StringName] = []) -> GameController:
	var game: GameController = t.new_game()
	game.economy.set_gold(100000)
	game.try_build(&"smelter")
	e.stop_mine(game)
	for id in upgrades:
		check(game.try_buy_upgrade(id), "%s bought" % id)
	return game


## Smelts `count` ores one after another; returns how many ingots every batch gave.
func smelt(game: GameController, machine: ProcessingMachine, count: int) -> Array[int]:
	var results: Array[int] = []
	for i in count:
		e.offer(game, machine, &"iron_ore", 1)
		results.append(e.step_machine(machine, 2.1))
	return results


func count_sales(game: GameController, id: StringName) -> Array[int]:
	var prices: Array[int] = []
	for floor in game.floors.all():
		floor.item_sold.connect(func(sold: StringName, price: int) -> void:
			if sold == id:
				prices.append(price))
	return prices


func copy_fixture(path: String) -> Dictionary:
	t._write_text(t.TEST_SAVE, FileAccess.get_file_as_string(path))
	return t._read_json(t.TEST_SAVE)


# --- Balance profiles -----------------------------------------------------------------------

func test_profiles_side_by_side() -> void:
	var now := GameData.load_from_disk()
	var before := GameData.load_from_disk("v0_3_playtest")
	check(now.profile_id() == &"v0_3_1_playtest" and before.profile_id() == &"v0_3_playtest", "both profiles exist")
	check(now.resources[SWORD].sell_price == 50 and before.resources[SWORD].sell_price == 35, "sword 50, was 35")
	check((load("res://data/resources/iron_sword.tres") as ResourceDefinition).sell_price == 35, "the shared file is untouched")
	for id in now.resources:
		if id != SWORD:
			check(now.resources[id].sell_price == before.resources[id].sell_price, "%s price unchanged" % id)
	for id in now.machines:
		check(now.machines[id].cost == before.machines[id].cost, "%s cost unchanged" % id)
	check(now.floors[&"blacksmith"].cost == before.floors[&"blacksmith"].cost, "floor cost unchanged")
	var old := {&"smelter_2": [200, 1.6], &"smelter_3": [450, 1.2], &"sawmill_2": [300, 3.0], &"forge_2": [500, 3.0]}
	for id: StringName in old:
		var def := before.upgrades[id]
		check(def.cost == old[id][0] and def.effect == &"machine_duration" and is_equal_approx(def.value, old[id][1]), "0.3 profile keeps %s" % id)
	var orders_now := now.order_sequence().map(func(order: OrderDefinition) -> Array: return [order.id, order.reward])
	var orders_before := before.order_sequence().map(func(order: OrderDefinition) -> Array: return [order.id, order.reward])
	check(orders_now == orders_before and orders_now.size() == 11, "the same 11 orders and rewards")


# --- Bonus ingots ---------------------------------------------------------------------------

func test_bonus_batches_are_deterministic() -> void:
	var game := quiet_game()
	var machine := smelter_of(game)
	check(smelt(game, machine, 5) == ([1, 1, 1, 1, 1] as Array[int]), "no bonus without the upgrade")
	game.try_buy_upgrade(&"smelter_2")
	check(is_equal_approx(machine.duration, 2.0), "still 2 s per smelt")
	check(machine.bonus_batches == 0, "smelts made before the purchase do not count")
	var level_2 := smelt(game, machine, 11)
	check(level_2 == ([1, 1, 1, 2, 1, 1, 1, 2, 1, 1, 1] as Array[int]), "Smelter II: every 4th gives two (%s)" % [level_2])
	check(machine.bonus_batches == 3, "three smelts towards the next bonus")
	game.try_buy_upgrade(&"smelter_3")
	check(machine.bonus_batches == 0 and is_equal_approx(machine.duration, 2.0), "Smelter III starts counting from zero")
	var level_3 := smelt(game, machine, 8)
	check(level_3 == ([1, 2, 1, 2, 1, 2, 1, 2] as Array[int]), "Smelter III: every 2nd, levels do not add up (%s)" % [level_3])
	# Other machines of the same class are not affected.
	var forge: ProcessingMachine = e.make_forge(game)
	check(forge.bonus_every == 0 and forge.product_price == -1, "the forge has no bonus")
	await t.end_game(game)


func test_bonus_ingot_in_the_factory() -> void:
	var game := quiet_game([&"smelter_2"])
	var machine := smelter_of(game)
	var sales := count_sales(game, INGOT)
	var gold := game.economy.gold
	var before := game.orders.progress
	e.offer(game, machine, &"iron_ore", 4)
	t.run(game, 7.0)
	check(sales.size() == 3 and game.orders.progress == before + 3, "three normal smelts (%d)" % sales.size())
	t.run(game, 3.0)
	check(sales == ([12, 12, 12, 12, 12] as Array[int]), "4 ores gave 5 ingots, each sold once (%s)" % [sales])
	# The order for 5 ingots is finished by the bonus ingot and pays its reward once.
	check(game.orders.is_completed(&"smith_ingots") and game.economy.gold == gold + 5 * 12 + 30, "the bonus ingot counts for the order (+%d)" % (game.economy.gold - gold))
	t.run(game, 10.0)
	check(sales.size() == 5, "nothing appears later")
	await t.end_game(game)


func test_bonus_with_full_buffer_and_mode_switch() -> void:
	var game: GameController = e.game_with_floor_2()
	e.stop_mine(game)
	t.run(game, 30.0)
	var machine := smelter_of(game)
	game.try_buy_upgrade(&"smelter_2")
	game.try_buy_upgrade(&"smelter_3")
	var floor: FactoryController = e.smith(game)
	floor._transfer_in = null  # nothing leaves the buffer
	var transfer := game.floors.transfer
	var sales := count_sales(game, INGOT)
	# One free place for two ingots: one is stored, the other sold.
	transfer.restore({"mode": "supply_forge", "stored": 11})
	e.offer(game, machine, &"iron_ore", 2)
	t.run(game, 3.0)
	check(transfer.stored == 12 and sales.is_empty(), "the normal ingot fills the buffer")
	t.run(game, 3.0)
	check(transfer.stored == 12 and sales.size() == 2, "full buffer: both ingots of the double batch are sold (%d)" % sales.size())
	transfer.restore({"mode": "supply_forge", "stored": 10})
	e.offer(game, machine, &"iron_ore", 2)
	t.run(game, 6.0)
	check(transfer.stored == 12 and sales.size() == 3, "two places: the third ingot is sold (%d, %d)" % [transfer.stored, sales.size()])
	# Switching the mode at any moment loses and doubles nothing.
	transfer.restore({"mode": "sell", "stored": 0})
	sales.clear()
	var smelts := 0
	for i in 60:
		game.set_routing_mode(ResourceTransfer.Mode.SUPPLY if i % 3 != 0 else ResourceTransfer.Mode.SELL)
		if smelts < 16:
			smelts += int(e.offer(game, machine, &"iron_ore", 1))
		t.run(game, 0.7)
	t.run(game, 10.0)
	check(smelts == 16 and sales.size() + transfer.stored == 24, "16 ores -> 24 ingots: %d sold + %d stored" % [sales.size(), transfer.stored])
	await t.end_game(game)


func test_bonus_counter_survives_saves() -> void:
	# The same 12 ores with a restart every 1.3 s give the same ingots as without restarts.
	var game := quiet_game([&"smelter_2"])
	smelt(game, smelter_of(game), 3)
	check(smelter_of(game).bonus_batches == 3, "three counted")
	game.save_game()
	await t.end_game(game)
	var loaded: GameController = t.new_game()
	e.stop_mine(loaded)
	var machine := smelter_of(loaded)
	check(machine.bonus_every == 4 and machine.bonus_batches == 3, "the counter is restored, not reset by the upgrade")
	check(smelt(loaded, machine, 5) == ([2, 1, 1, 1, 2] as Array[int]), "the next smelt is the bonus one")
	await t.end_game(loaded)

	t._delete_save()
	var total := 0
	var current := quiet_game([&"smelter_2", &"smelter_3"])
	e.offer(current, smelter_of(current), &"iron_ore", 4)
	for i in 12:
		total += int(e.step_machine(smelter_of(current), 1.3))
		current.save_game()
		await t.end_game(current)
		current = t.new_game()
		e.stop_mine(current)
	check(total == 6, "4 ores -> 6 ingots across 12 restarts (%d)" % total)
	check(not smelter_of(current).working and smelter_of(current).bonus_batches == 0, "finished, nothing pending")
	# Loading the same save twice never pays a bonus by itself.
	var gold := current.economy.gold
	t.run(current, 5.0)
	check(current.economy.gold == gold, "no ingot out of nothing after loading")
	await t.end_game(current)
	# Damaged counters are clamped.
	var damaged: Dictionary = t._read_json(t.TEST_SAVE)
	for entry: Dictionary in damaged.machines:
		entry.state.bonus_batches = 999
	t._write_text(t.TEST_SAVE, JSON.stringify(damaged))
	var clamped: GameController = t.new_game()
	check(smelter_of(clamped).bonus_batches == 1, "counter kept below the bonus step (%d)" % smelter_of(clamped).bonus_batches)
	await t.end_game(clamped)


# --- Forge II -------------------------------------------------------------------------------

func make_swords(game: GameController, count: int) -> void:
	var forge := game.floors.get_machine(&"forge") as ProcessingMachine
	for i in count:
		e.offer(game, forge, INGOT, 2)
		e.offer(game, forge, PLANK, 1)
		t.run(game, 5.5)


## Forge built, belt empty, nothing arrives by itself.
func forge_game() -> GameController:
	var game: GameController = e.game_with_floor_2([&"forge"] as Array[StringName])
	e.stop_mine(game)
	t.run(game, 30.0)
	game.set_routing_mode(ResourceTransfer.Mode.SELL)
	return game


func test_forge_2_price_paid_once() -> void:
	var game := forge_game()
	var sales := count_sales(game, SWORD)
	make_swords(game, 2)
	var gold := game.economy.gold
	check(game.try_buy_upgrade(&"forge_2") and game.economy.gold == gold - 500, "Forge II costs 500")
	check(is_equal_approx((game.floors.get_machine(&"forge") as ProcessingMachine).duration, 4.0), "still 4 s")
	gold = game.economy.gold
	make_swords(game, 3)
	check(sales == ([50, 50, 60, 60, 60] as Array[int]), "swords before and after the upgrade (%s)" % [sales])
	check(game.economy.gold == gold + 180, "exactly 60 gold each (+%d)" % (game.economy.gold - gold))
	check(game.data.resources[SWORD].sell_price == 50, "the sword definition is unchanged")
	var other: ProcessingMachine = e.make_forge(game)
	check(other.product_price == -1, "another forge still sells at the normal price")
	await t.end_game(game)


## Rule: the price is set when the sword is finished. A sword already flying to the station keeps its
## old price; a batch in the fire when Forge II is bought comes out improved.
func test_forge_2_batch_rule_and_save() -> void:
	var game := forge_game()
	var forge := game.floors.get_machine(&"forge") as ProcessingMachine
	var sales := count_sales(game, SWORD)
	e.offer(game, forge, INGOT, 2)
	e.offer(game, forge, PLANK, 1)
	while game.swords_produced == 0:
		t.run(game, DT)
	check(sales.is_empty(), "the sword is still flying")
	game.try_buy_upgrade(&"forge_2")
	t.run(game, 2.0)
	check(sales == ([50] as Array[int]), "made before the upgrade: 50 (%s)" % [sales])
	e.offer(game, forge, INGOT, 2)
	e.offer(game, forge, PLANK, 1)
	t.run(game, 2.0)
	check(forge.working, "second sword in the fire")
	game.save_game()
	await t.end_game(game)
	# Loading the same save again and again gives one sword for 60 each time, never more.
	for attempt in 3:
		var loaded: GameController = t.new_game()
		e.stop_mine(loaded)
		var loaded_sales := count_sales(loaded, SWORD)
		t.run(loaded, 12.0)
		check(loaded_sales == ([60] as Array[int]), "load %d: one improved sword (%s)" % [attempt, loaded_sales])
		await t.end_game(loaded)


# --- Manual sorts ---------------------------------------------------------------------------

func test_manual_sorts_from_the_start() -> void:
	var game: GameController = t.new_game(t.repeat(&"stone", 40))
	game.economy.set_gold(1000)
	var sorted := 0
	while sorted < 6:
		t.run(game, 0.5)
		for item in game.factory.conveyor.items.duplicate():
			if sorted < 6 and game.factory.try_manual_sort(item, game.factory.find_bin_for(item.definition.id)):
				sorted += 1
	check(game.orders.manual_sorts == 6 and game.orders.progress == 0, "counted while another order is active")
	var stone: ResourceItem = null
	while stone == null:
		t.run(game, 0.5)
		if not game.factory.conveyor.items.is_empty():
			stone = game.factory.conveyor.items[0]
	check(not game.factory.try_manual_sort(stone, game.factory.find_bin_for(&"crystal")) and game.orders.manual_sorts == 6, "a wrong bin does not count")
	game.try_build(&"sorter")
	t.run(game, 20.0)
	check(int(game.factory.stats.auto_sorted) > 8 and game.orders.manual_sorts == 6, "the Auto Sorter does not count")
	for i in 5:
		game.orders.record_sale(INGOT)
	check(game.orders.definition.id == &"hand_sorting" and game.orders.progress == 6, "the order starts at 6/15")
	var label := game.hud.get_node("%OrderLabel") as Label
	check(label.text == "Sorted 6/15", "HUD shows it (%s)" % label.text)
	# Automation does not have to be switched off: items can be taken before they reach the sorter.
	while game.orders.manual_sorts == 6:
		t.run(game, 0.25)
		for item in game.factory.conveyor.items.duplicate():
			if game.factory.try_manual_sort(item, game.factory.find_bin_for(item.definition.id)):
				break
	check(game.orders.progress == 7, "manual sorting still works next to the Auto Sorter")
	game.save_game()
	await t.end_game(game)
	var loaded: GameController = t.new_game()
	check(loaded.orders.manual_sorts == 7 and loaded.orders.progress == 7, "kept between sessions")
	await t.end_game(loaded)


func test_manual_sort_order_completes_at_once() -> void:
	var game: GameController = t.new_game()
	for i in 20:
		game.orders.record_manual_sort()
	game.save_game()
	await t.end_game(game)
	var loaded: GameController = t.new_game()
	check(loaded.orders.manual_sorts == 20 and loaded.orders.completed_ids().is_empty(), "counter saved before the order")
	var gold := loaded.economy.gold
	for i in 5:
		loaded.orders.record_sale(INGOT)
	check(loaded.economy.gold == gold + 30 + 40 and loaded.orders.definition.id == &"build_sorter", "20 earlier sorts finish the order at once, paid once")
	loaded.save_game()
	gold = loaded.economy.gold
	await t.end_game(loaded)
	var again: GameController = t.new_game()
	again.orders.record_manual_sort()
	again.orders.refresh()
	check(again.economy.gold == gold and again.orders.completed_ids().size() == 2, "no second reward after loading")
	await t.end_game(again)


# --- Old saves ------------------------------------------------------------------------------

func test_migration_from_0_3_0_full() -> void:
	var old := copy_fixture(SAVE_0_3_0_FULL)
	check(int(old.version) == 2, "a real 0.3.0 save")
	var game: GameController = t.new_game()
	check(game.economy.gold == 777, "gold kept, no reward paid again (%d)" % game.economy.gold)
	check(game.upgrades_owned.size() == 6 and game.floors.open_ids().size() == 2, "upgrades and floors")
	check(game.orders.completed_ids().size() == 10 and game.orders.definition.id == &"sword_batch", "orders")
	check(game.orders.manual_sorts == 0, "unknown history is not invented")
	var smelter := smelter_of(game)
	var forge := game.floors.get_machine(&"forge") as ProcessingMachine
	check(smelter.bonus_every == 2 and smelter.bonus_batches == 0 and is_equal_approx(smelter.duration, 2.0), "owned Smelter III has the new effect")
	check(forge.product_price == 60 and is_equal_approx(forge.duration, 4.0), "owned Forge II has the new effect")
	check(smelter.working and forge.working and forge.progress > 0.9, "running batches continue")
	var sales := count_sales(game, SWORD)
	t.run(game, 60.0)
	check(sales.size() >= 6 and sales.min() == 60 and sales.max() == 60, "the factory keeps working (%s)" % [sales])
	game.save_game()
	var saved: Dictionary = t._read_json(t.TEST_SAVE)
	check(int(saved.version) == 3 and saved.orders.has("manual_sorts"), "saved in format 3")
	check(int(t._read_json(t.TEST_SAVE + ".bak").get("version", 0)) == 2, "the 0.3.0 save stays as a backup")
	await t.end_game(game)


func test_migration_from_0_3_0_sorting() -> void:
	copy_fixture(SAVE_0_3_0_SORTING)
	var game: GameController = t.new_game()
	check(game.economy.gold == 84 and game.orders.definition.id == &"hand_sorting" and game.orders.progress == 7, "7/15 kept")
	check(game.orders.manual_sorts == 7, "the counter continues from the known progress")
	for i in 8:
		game.orders.record_manual_sort()
	check(game.economy.gold == 84 + 40 and game.orders.definition.id == &"build_sorter", "8 more finish it, 40 gold once")
	await t.end_game(game)


func test_migration_chain_from_0_1() -> void:
	var old := {"version": 1, "gold": 50, "machines": [{"machine": "smelter", "slot": "smelter_slot"}], "upgrades": [],
			"order": {"id": "smith_ingots", "progress": 5, "rewarded": true}, "tutorial_done": true}
	t._write_text(t.TEST_SAVE, JSON.stringify(old))
	var game: GameController = t.new_game()
	check(game.economy.gold == 50 and game.orders.definition.id == &"hand_sorting" and game.orders.progress == 0, "format 1 -> 3 in one go")
	check(smelter_of(game) != null and smelter_of(game).bonus_every == 0, "machine without upgrades")
	await t.end_game(game)


# --- Interface ------------------------------------------------------------------------------

func hint_of(game: GameController) -> String:
	return (game.hud.get_node("%HintLabel") as Label).text


func test_goal_hint_always_tells_the_goal() -> void:
	var game: GameController = t.new_game()
	e.stop_mine(game)
	game.economy.set_gold(10)
	check(hint_of(game) == "Goal: Smelter · 80 gold", "saving for the smelter (%s)" % hint_of(game))
	game.economy.set_gold(90)
	check(hint_of(game) == "Build: Smelter", "can buy it (%s)" % hint_of(game))
	game.try_build(&"smelter")
	check(hint_of(game) != "", "what to do (%s)" % hint_of(game))
	for i in 5:
		game.orders.record_sale(INGOT)
	check(hint_of(game) == "Sort 15 resources by hand.", "the order text (%s)" % hint_of(game))
	for i in 15:
		game.orders.record_manual_sort()
	game.economy.set_gold(100)
	check(hint_of(game) == "Goal: Auto Sorter · 250 gold", "saving for the sorter (%s)" % hint_of(game))
	game.economy.set_gold(100000)
	game.try_build(&"sorter")
	game.try_buy_upgrade(&"mine_speed")
	for i in 20:
		game.orders.record_sale(&"crystal")
	game.economy.set_gold(0)
	check(hint_of(game).begins_with("Goal: Blacksmith") and hint_of(game).contains("500"), "the next floor and its price (%s)" % hint_of(game))
	game.economy.set_gold(100000)
	game.try_open_floor(&"blacksmith")
	game.try_build(&"sawmill")
	game.try_build(&"forge")
	game.set_routing_mode(ResourceTransfer.Mode.SELL)
	check(hint_of(game) == "Build menu: send ingots to the Forge", "a starving forge is explained (%s)" % hint_of(game))
	game.set_routing_mode(ResourceTransfer.Mode.SUPPLY)
	check(hint_of(game) != "" and not hint_of(game).begins_with("Build menu"), "fixed (%s)" % hint_of(game))
	await t.end_game(game)


## All visible texts of the open menu.
func sheet_text(node: Node) -> String:
	var text := ""
	if (node is Label or node is Button) and (node as Control).is_visible_in_tree():
		text += TranslationServer.translate(node.text) + "\n"
	for child in node.get_children():
		text += sheet_text(child)
	return text


func test_menu_shows_prices_and_conditions() -> void:
	var game: GameController = t.new_game()
	game.economy.set_gold(0)
	game.hud.open_sheet(HUD.Sheet.BUILD)
	await t._settle()
	var text := sheet_text(game.hud.get_node("%Cards"))
	check(text.contains("500"), "price of the closed floor is visible")
	check(text.contains("Requires"), "and its conditions")
	game.hud.open_sheet(HUD.Sheet.UPGRADE)
	await t._settle()
	text = sheet_text(game.hud.get_node("%Cards"))
	for price in ["150", "350", "200", "450"]:
		check(text.contains(price), "upgrade price %s is visible" % price)
	check(text.contains("Every 4th smelt"), "the real benefit is described")
	var gold := game.economy.gold
	game.economy.set_gold(10000)
	await t._settle()
	for card in game.hud.get_node("%Cards").get_children():
		for button: Button in card.find_children("*", "Button", true, false):
			if not button.disabled:
				button.pressed.emit()
	check(not game.has_upgrade(&"forge_2") and not game.has_upgrade(&"smelter_2"), "locked upgrades cannot be bought")
	check(gold == 0, "start")
	await t.end_game(game)
	# Ingot mode and buffer are in the menu and on the lift.
	var second: GameController = e.game_with_floor_2()
	second.floors.transfer.restore({"mode": "supply_forge", "stored": 5})
	second.hud.open_sheet(HUD.Sheet.BUILD)
	await t._settle()
	check(sheet_text(second.hud.get_node("%Cards")).contains("5/12"), "buffer 5/12 in the menu")
	second.hud.open_sheet(HUD.Sheet.UPGRADE)
	await t._settle()
	text = sheet_text(second.hud.get_node("%Cards"))
	check(text.contains("100") and text.contains("500") and text.contains("60 gold instead of 50"), "floor 2 upgrades appear with their floor")
	await t.end_game(second)


func test_floor_tip_once_and_on_screen() -> void:
	var original: Vector2i = t.root.size
	for language: String in GameSettings.LANGUAGES:
		for screen: Array in t.SCREENS:
			var tag := "%s %s" % [language, screen[0]]
			var game: GameController = t.new_game([] as Array[StringName], 12345, {"language_override": language})
			game.economy.set_gold(100000)
			game.try_build(&"smelter")
			game.try_build(&"sorter")
			game.try_buy_upgrade(&"mine_speed")
			await t._open_screen(game, screen)
			var base := game.factory.transform
			var toast := game.hud.get_node("%Toast") as Control
			game.try_open_floor(&"blacksmith")
			await t._settle()
			var label := game.hud.get_node("%ToastLabel") as Label
			check(toast.visible and label.text == TranslationServer.translate("FLOOR_BLACKSMITH_TIP"), tag + " tip shown")
			var rect := toast.get_global_rect()
			var view: Rect2 = t.root.get_visible_rect()
			check(view.encloses(rect), "%s tip inside the screen (%s in %s)" % [tag, rect, view])
			# The bonus popup over the smelter is not cut by the screen edge.
			var slot := game.floors.get_machine(&"smelter").get_parent() as Node2D
			var field := game.factory.get_global_transform_with_canvas()
			var half := ThemeDB.fallback_font.get_string_size(TranslationServer.translate("POPUP_BONUS"), HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x * 0.5 + 4.0
			check((field * (slot.position + Vector2(half, 0))).x <= view.end.x, tag + " bonus popup fits")
			check(game.factory.transform.is_equal_approx(base), tag + " the field did not move")
			var floor: FactoryController = e.smith(game)
			for id: StringName in [INGOT, PLANK]:
				var bin := floor.find_bin_for(id)
				var bin_bottom: Vector2 = floor.get_global_transform_with_canvas() * (bin.position + Vector2(0, 62))
				check(bin_bottom.y <= rect.position.y + 1.0, "%s the tip does not cover the bins (%s, %s)" % [tag, bin_bottom, rect])
			game.hud._on_field_tapped()
			check(not toast.visible, tag + " a tap closes it")
			# Opening a menu closes it too, and a waiting tip never covers an open menu.
			game.hud._on_floor_opened(&"blacksmith")
			game.hud.open_sheet(HUD.Sheet.BUILD)
			check(not toast.visible, tag + " a menu closes it")
			game.hud._toast_queue.append(["tip", true])
			game.hud._show_next_toast()
			check(not toast.visible, tag + " a tip waits for the menu")
			game.hud._toast_queue.clear()
			game.hud.close_sheet()
			game.floors.show_floor(&"mining")
			game.floors.show_floor(&"blacksmith")
			check(not toast.visible, tag + " not shown again")
			# The longest goal texts fit their line.
			var hint := game.hud.get_node("%HintLabel") as Label
			game.economy.set_gold(0)
			for order in game.orders.get_sequence():
				game.orders.definition = order
				game.hud._update_hint()
				await t.process_frame
				check(view.encloses(hint.get_global_rect().abs()), "%s hint for %s" % [tag, order.id])
			game.save_game()
			await t.end_game(game)
			var loaded: GameController = t.new_game()
			check(not (loaded.hud.get_node("%Toast") as Control).visible, tag + " not shown after loading")
			await t.end_game(loaded)
			t._delete_save()
	t.root.size = original
	await t.process_frame


func test_floor_2_art() -> void:
	var data := GameData.load_from_disk()
	var paths := ["res://assets/machines/sawmill.png", "res://assets/machines/forge.png", "res://assets/machines/resource_lift.png",
			"res://assets/storage/bin_wood.png", "res://assets/storage/bin_ingot.png", "res://assets/machines/auto_feeder.png"]
	for path: String in paths:
		var texture := Art.texture(path)
		check(texture != null, "%s loads" % path)
		if texture != null:
			var image := texture.get_image()
			check(image.get_pixel(0, 0).a == 0.0 and image.get_pixel(image.get_width() - 1, 0).a == 0.0, "%s has a transparent background" % path)
	check(data.machines[&"sawmill"].texture_path == paths[0] and data.machines[&"forge"].texture_path == paths[1]
			and data.machines[&"feeder"].texture_path == paths[5], "machines use the files")
	var game: GameController = e.game_with_floor_2([&"sawmill", &"forge", &"feeder"] as Array[StringName])
	check(game.floors.has_machine(&"feeder"), "the feeder works with its art")
	await t.end_game(game)
