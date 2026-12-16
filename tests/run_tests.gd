extends SceneTree
## Headless test suite for the playable prototype.
## Run:  godot --headless --path . --script res://tests/run_tests.gd
## Exit code 0 = all checks passed. The simulation is stepped manually with a fixed delta,
## so tests are fast and deterministic (no waiting for real time).

const MAIN_SCENE := "res://scenes/main/main.tscn"
const TEST_SAVE := "user://test_savegame.json"
const TEST_ANALYTICS := "user://test_analytics.jsonl"
const DT := 1.0 / 60.0

var _checks := 0
var _failures: Array[String] = []
var _current := ""


func _initialize() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	var tests: Array[Callable] = [
		test_data_loaded,
		test_playtest_balance_active,
		test_balance_rollback_profile,
		test_start_state,
		test_economy_rules,
		test_mine_spawns_and_belt_travel_time,
		test_mine_waits_when_exit_blocked,
		test_belt_keeps_spacing,
		test_manual_sort_correct,
		test_manual_sort_wrong_bin,
		test_two_tap_input,
		test_touch_events_handled_once,
		test_unsorted_item_sells_for_one,
		test_item_cannot_be_sold_twice,
		test_tutorial_first_sort,
		test_smelter_purchase_and_processing,
		test_build_is_atomic,
		test_iron_sold_raw_without_smelter,
		test_smelter_queue_overflow_sells_raw,
		test_generic_machine_multi_input_recipe,
		test_sorter_requires_gold,
		test_full_automation_earns_alone,
		test_mine_upgrade,
		test_order_reward_once,
		test_save_and_load,
		test_save_never_loses_previous_save,
		test_game_restores_from_backup,
		test_reset_deletes_save,
		test_safe_area_margins,
		test_hud_text_stays_inside_frames,
		test_smelter_is_aligned_with_its_bin,
		test_analytics_log,
		test_runs_without_art,
	]
	for test in tests:
		_current = test.get_method()
		_delete_save()
		await test.call()
	_delete_save()
	print("")
	if _failures.is_empty():
		print("ALL TESTS PASSED (%d checks in %d tests)" % [_checks, tests.size()])
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL: " + failure)
		print("%d FAILED of %d checks" % [_failures.size(), _checks])
		quit(1)


# --- Helpers ------------------------------------------------------------------------------

func check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append("%s: %s" % [_current, message])


## options: GameController properties to override before _ready (e.g. {"tutorial_enabled": true}).
func new_game(sequence: Array[StringName] = [], seed_value := 12345, options := {}) -> GameController:
	var game: GameController = load(MAIN_SCENE).instantiate()
	game.save_path = TEST_SAVE
	game.autosave_enabled = false
	game.tutorial_enabled = false
	game.analytics_enabled = false
	game.analytics_path = TEST_ANALYTICS
	for key: String in options:
		game.set(key, options[key])
	root.add_child(game)
	game.factory.simulation_running = false
	game.factory.mine.set_seed(seed_value)
	game.factory.mine.set_sequence(sequence)
	return game


func end_game(game: GameController) -> void:
	game.queue_free()
	await process_frame


func run(game: GameController, seconds: float) -> void:
	for i in roundi(seconds / DT):
		game.factory.step(DT)


## Starting gold of the active balance profile.
func start_gold(game: GameController) -> int:
	return game.data.balance.get_starting_gold()


func cost(game: GameController, machine_id: StringName) -> int:
	return game.data.machines[machine_id].cost


func repeat(id: StringName, count: int) -> Array[StringName]:
	var list: Array[StringName] = []
	for i in count:
		list.append(id)
	return list


func bin(game: GameController, bin_id: StringName) -> StorageBin:
	for b in game.factory.bins:
		if b.bin_id == bin_id:
			return b
	return null


func first_on_belt(game: GameController) -> ResourceItem:
	return game.factory.conveyor.items[0] if not game.factory.conveyor.items.is_empty() else null


func _delete_save() -> void:
	SaveManager.new(TEST_SAVE).delete()
	if FileAccess.file_exists(TEST_ANALYTICS):
		DirAccess.remove_absolute(TEST_ANALYTICS)


# --- Data and balance -----------------------------------------------------------------------

func test_data_loaded() -> void:
	var data := GameData.load_from_disk()
	var prices := {&"stone": 2, &"iron_ore": 4, &"crystal": 6, &"iron_ingot": 12, &"wood_plank": 3, &"iron_sword": 35}
	for id: StringName in prices:
		check(data.resources.has(id), "resource %s exists" % id)
		if data.resources.has(id):
			check(data.resources[id].sell_price == prices[id], "price of %s" % id)
	var recipe := data.machines[&"smelter"].recipe
	check(recipe.inputs.get(&"iron_ore", 0) == 1 and recipe.outputs.get(&"iron_ingot", 0) == 1, "smelter recipe")
	check(is_equal_approx(recipe.duration, 2.0), "smelt time 2 s")
	check(data.first_order() != null and data.first_order().amount == 5 and data.first_order().reward == 30, "order 5 ingots / 30 gold")
	check(is_equal_approx(data.balance.mine_interval, 1.5), "mine interval 1.5 s")
	check(data.balance.tutorial_resource == &"stone", "tutorial starts with stone")


func test_playtest_balance_active() -> void:
	var data := GameData.load_from_disk()
	check(data.profile_id() == &"v0_2_playtest", "active profile v0_2_playtest (%s)" % data.profile_id())
	check(data.balance.get_starting_gold() == 60, "starting gold 60")
	check(data.machines[&"smelter"].cost == 80, "smelter 80")
	check(data.machines[&"sorter"].cost == 250, "auto sorter 250")
	check(data.upgrades[&"mine_speed"].cost == 150, "mine upgrade 150")
	check(is_equal_approx(data.balance.mine_interval, 1.5) and is_equal_approx(data.balance.conveyor_travel_time, 7.5),
			"other values unchanged")


func test_balance_rollback_profile() -> void:
	var old := GameData.load_from_disk("v0_1_original")
	check(old.profile_id() == &"v0_1_original", "rollback profile loads")
	check(old.balance.get_starting_gold() == 100, "0.1 starting gold 100")
	check(old.machines[&"smelter"].cost == 80 and old.machines[&"sorter"].cost == 180, "0.1 machine costs")
	check(old.upgrades[&"mine_speed"].cost == 100, "0.1 upgrade cost")
	# Profiles never edit the shared .tres resources.
	var current := GameData.load_from_disk()
	check(current.machines[&"sorter"].cost == 250, "loading another profile does not leak")
	check((load("res://data/machines/sorter.tres") as MachineDefinition).cost == 180, "base data file untouched")
	var game := new_game([], 1, {"balance_profile": "v0_1_original"})
	check(game.economy.gold == 100, "game starts with the rollback profile's gold")
	await end_game(game)


func test_start_state() -> void:
	var game := new_game()
	check(game.economy.gold == 60, "player starts with 60 gold")
	check(not game.can_build(&"smelter"), "smelter not affordable at the start")
	check(not game.factory.has_machine(&"smelter") and not game.factory.has_machine(&"sorter"), "no machines")
	check(game.factory.bins.size() == 3, "three bins")
	check(game.factory.find_free_slot_for(&"smelter") != null, "free smelter slot")
	check(game.factory.find_free_slot_for(&"sorter") != null, "free sorter slot")
	await end_game(game)


func test_economy_rules() -> void:
	var economy := EconomyManager.new(50, 10.0)
	check(not economy.try_spend(60), "cannot overspend")
	check(economy.gold == 50, "failed spend changes nothing")
	check(not economy.try_spend(-5), "negative spend refused")
	economy.add(-10)
	check(economy.gold == 50, "negative add ignored")
	check(economy.try_spend(50) and economy.gold == 0, "spend to exactly zero")
	for i in 10:
		economy.tick(1.0)
		economy.add(5)
	check(is_equal_approx(economy.get_income_per_second(), 5.0), "income/s = 5 (got %.2f)" % economy.get_income_per_second())


# --- Belt, mine, sorting --------------------------------------------------------------------

func test_mine_spawns_and_belt_travel_time() -> void:
	var game := new_game(repeat(&"stone", 50))
	var s := start_gold(game)
	run(game, 1.0)
	check(game.factory.stats.spawned == 0, "nothing before 1.5 s")
	run(game, 0.6)
	check(game.factory.stats.spawned == 1, "first item at 1.5 s")
	run(game, 1.5)
	check(game.factory.stats.spawned == 2, "second item 1.5 s later")
	# First item spawned at t=1.5, belt takes 7.5 s, then a 0.3 s drop into the station.
	run(game, 9.0 - 3.1)
	check(game.economy.gold == s, "nothing sold before the belt end (t=9.0)")
	run(game, 0.6)
	check(game.economy.gold == s + 1, "first unsorted item sold for 1 at ~t=9.3 (gold %d)" % game.economy.gold)
	await end_game(game)


func test_mine_waits_when_exit_blocked() -> void:
	var game := new_game(repeat(&"stone", 50))
	game.factory.conveyor.spacing = 10000.0
	run(game, 6.0)
	check(game.factory.stats.spawned == 1, "blocked exit: no extra items (%d)" % game.factory.stats.spawned)
	check(game.factory.get_items().size() == 1, "no overlapping items")
	await end_game(game)


func test_belt_keeps_spacing() -> void:
	var game := new_game(repeat(&"stone", 50))
	game.factory.mine.interval = 0.2
	var ok := true
	for i in 600:
		game.factory.step(DT)
		var belt := game.factory.conveyor.items
		for j in range(1, belt.size()):
			if belt[j - 1].distance - belt[j].distance < game.factory.conveyor.spacing - 0.01:
				ok = false
	check(ok, "items never closer than the minimum spacing")
	await end_game(game)


func test_manual_sort_correct() -> void:
	var game := new_game([&"stone"] as Array[StringName])
	var s := start_gold(game)
	run(game, 1.6)
	var item := first_on_belt(game)
	check(item != null and item.definition.id == &"stone", "stone on belt")
	check(game.factory.try_manual_sort(item, bin(game, &"bin_stone")), "correct bin accepted")
	check(item.state == ResourceItem.State.ROUTED, "item routed")
	check(game.economy.gold == s, "gold paid only after the item arrives")
	run(game, 0.5)
	check(game.economy.gold == s + 2, "stone sold for 2 (gold %d)" % game.economy.gold)
	check(item.state == ResourceItem.State.SOLD, "item marked sold")
	await end_game(game)


func test_manual_sort_wrong_bin() -> void:
	var game := new_game([&"stone"] as Array[StringName])
	var s := start_gold(game)
	run(game, 1.6)
	var item := first_on_belt(game)
	var before := item.distance
	check(not game.factory.try_manual_sort(item, bin(game, &"bin_iron")), "wrong bin rejected")
	check(item.state == ResourceItem.State.ON_CONVEYOR, "item still on belt")
	run(game, 0.5)
	check(item.distance > before, "item keeps moving")
	check(game.economy.gold == s, "no gold lost or gained")
	check(game.factory.try_manual_sort(item, bin(game, &"bin_stone")), "can still sort it correctly")
	await end_game(game)


func test_two_tap_input() -> void:
	var game := new_game([&"crystal"] as Array[StringName])
	var s := start_gold(game)
	run(game, 1.6)
	var item := first_on_belt(game)
	var input := game.factory.input
	input.handle_tap(item.sim_position + Vector2(20, 10))
	check(input.selected == item, "tap near item selects it")
	input.handle_tap(bin(game, &"bin_stone").position)
	check(input.selected == item and item.state == ResourceItem.State.ON_CONVEYOR, "wrong bin keeps selection")
	input.handle_tap(bin(game, &"bin_crystal").position)
	check(input.selected == null and item.state == ResourceItem.State.ROUTED, "right bin sorts and clears selection")
	run(game, 0.5)
	check(game.economy.gold == s + 6, "crystal sold for 6")
	check(game.tutorial_done, "first manual sort completes the tutorial")
	await end_game(game)


func test_touch_events_handled_once() -> void:
	check(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch") == true,
			"touch is delivered as an emulated mouse click")
	check(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse") == false,
			"mouse is not turned into extra touch events")
	var game := new_game()
	var input := game.factory.input
	var taps := [0]
	game.factory.field_tapped.connect(func() -> void: taps[0] += 1)
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = Vector2(300, 600)
	input._unhandled_input(touch)
	check(taps[0] == 0, "raw screen touch is ignored (its emulated click is used instead)")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(300, 600)
	input._unhandled_input(press)
	check(taps[0] == 1, "emulated click handled")
	input._unhandled_input(press)
	check(taps[0] == 1, "the same tap delivered twice is handled once")
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	input._unhandled_input(release)
	check(taps[0] == 1, "release is ignored")
	check(input.accept_tap(Vector2(10, 10), 100000), "new tap accepted")
	check(not input.accept_tap(Vector2(14, 12), 100030), "duplicate within 30 ms rejected")
	check(input.accept_tap(Vector2(14, 12), 100200), "same spot 200 ms later is a real second tap")
	check(input.accept_tap(Vector2(300, 12), 100201), "a tap elsewhere is never filtered")
	await end_game(game)


func test_unsorted_item_sells_for_one() -> void:
	var game := new_game([&"crystal"] as Array[StringName])
	var s := start_gold(game)
	run(game, 10.0)
	check(game.economy.gold == s + 1, "unsorted crystal sold for 1, not 6 (gold %d)" % game.economy.gold)
	check(game.factory.stats.sold_unsorted == 1, "counted as unsorted")
	await end_game(game)


func test_item_cannot_be_sold_twice() -> void:
	var game := new_game([&"stone"] as Array[StringName])
	var s := start_gold(game)
	run(game, 1.6)
	var item := first_on_belt(game)
	check(game.factory.sell_item(item, 2, Vector2.ZERO), "first sale ok")
	check(not game.factory.sell_item(item, 2, Vector2.ZERO), "second sale refused")
	run(game, 1.0)
	check(game.economy.gold == s + 2, "paid exactly once (gold %d)" % game.economy.gold)
	await end_game(game)


# --- Tutorial -------------------------------------------------------------------------------

func test_tutorial_first_sort() -> void:
	var game := new_game([], 777, {"tutorial_enabled": true})
	var factory := game.factory
	var s := start_gold(game)
	var item := factory.tutorial_item
	check(factory.is_tutorial_active() and item != null, "a new player gets the tutorial")
	check(item != null and item.definition.id == &"stone", "first resource is predictable (stone)")
	check(factory.stats.spawned == 1, "it appears immediately")
	run(game, 12.0)
	check(factory.stats.spawned == 1, "mine waits during the tutorial")
	check(item.state == ResourceItem.State.ON_CONVEYOR and game.economy.gold == s, "item waits on the belt, not sold")
	check(is_equal_approx(item.distance, game.data.balance.tutorial_hold_distance), "parked at the hold point")
	var guide: TutorialGuide = factory.get_node("TutorialGuide")
	check(guide.visible and not guide.is_pointing_at_bin(), "guide points at the item first")
	factory.input.handle_tap(item.sim_position)
	check(guide.is_pointing_at_bin(), "after selecting, guide points at the bin")
	factory.input.handle_tap(bin(game, &"bin_crystal").position)
	check(factory.is_tutorial_active() and item.state == ResourceItem.State.ON_CONVEYOR, "wrong bin: tutorial continues")
	factory.input.handle_tap(item.sim_position)
	factory.input.handle_tap(bin(game, &"bin_stone").position)
	check(not factory.is_tutorial_active() and game.tutorial_done, "correct sort ends the tutorial")
	check(not guide.visible, "guide hidden")
	run(game, 2.0)
	check(game.economy.gold == s + 2, "tutorial stone sold normally")
	check(factory.stats.spawned >= 2, "mine resumes")
	game.save_game()
	await end_game(game)
	var returning := new_game([], 777, {"tutorial_enabled": true})
	check(not returning.factory.is_tutorial_active(), "no tutorial once the first sort is done")
	await end_game(returning)


# --- Machines and purchases -----------------------------------------------------------------

func test_smelter_purchase_and_processing() -> void:
	var game := new_game([&"iron_ore"] as Array[StringName])
	game.economy.set_gold(cost(game, &"smelter"))
	check(game.try_build(&"smelter"), "smelter bought")
	check(game.economy.gold == 0, "smelter price spent")
	check(game.factory.has_machine(&"smelter"), "smelter placed")
	check(not game.try_build(&"smelter"), "only one smelter slot")
	run(game, 1.6)
	game.factory.try_manual_sort(first_on_belt(game), bin(game, &"bin_iron"))
	run(game, 1.0)
	check(game.economy.gold == 0, "ore is not sold raw when the smelter is free")
	run(game, 3.0)
	check(game.economy.gold == 12, "ingot sold for 12 (gold %d)" % game.economy.gold)
	check(game.orders.progress == 1, "ingot counts for the order")
	await end_game(game)


func test_build_is_atomic() -> void:
	var game := new_game()
	game.economy.set_gold(1000)
	# 1) A machine whose scene is missing: refused before paying.
	var broken := game.data.machines[&"smelter"].duplicate() as MachineDefinition
	broken.scene = null
	game.data.machines[&"smelter"] = broken
	check(not game.try_build(&"smelter"), "machine without scene refused")
	check(game.economy.gold == 1000, "no gold taken")
	# 2) A scene that instantiates but is not a FactoryMachine: fails after paying -> refund.
	var wrong_scene := PackedScene.new()
	var plain := Node2D.new()
	wrong_scene.pack(plain)
	plain.free()
	broken.scene = wrong_scene
	check(not game.try_build(&"smelter"), "placement failure reported")
	check(game.economy.gold == 1000, "gold refunded after a failed placement (%d)" % game.economy.gold)
	check(is_zero_approx(game.economy.get_income_per_second()), "refund is not counted as income")
	check(not game.factory.has_machine(&"smelter"), "nothing placed")
	# 3) Occupied slot.
	check(game.try_build(&"sorter"), "sorter bought")
	var gold := game.economy.gold
	check(not game.try_build(&"sorter"), "slot occupied: refused")
	check(game.economy.gold == gold, "no gold taken for an occupied slot")
	await end_game(game)


func test_iron_sold_raw_without_smelter() -> void:
	var game := new_game([&"iron_ore"] as Array[StringName])
	var s := start_gold(game)
	run(game, 1.6)
	game.factory.try_manual_sort(first_on_belt(game), bin(game, &"bin_iron"))
	run(game, 0.5)
	check(game.economy.gold == s + 4, "ore sold for 4 without smelter")
	await end_game(game)


func test_smelter_queue_overflow_sells_raw() -> void:
	var game := new_game()
	game.economy.add(1000)
	game.try_build(&"smelter")
	game.factory.mine.interval = 9999.0
	var gold := game.economy.gold
	var iron_bin := bin(game, &"bin_iron")
	for i in 6:
		var item := game.factory.spawn_item(&"iron_ore", iron_bin.position + Vector2(0, -100))
		game.factory.route_to_bin(item, iron_bin)
	run(game, 0.45)
	check(game.economy.gold == gold + 8, "2 of 6 ores overflow the 4-slot queue and sell raw (+%d)" % (game.economy.gold - gold))
	run(game, 12.0)
	check(game.economy.gold == gold + 8 + 4 * 12, "the 4 queued ores become ingots")
	await end_game(game)


func test_generic_machine_multi_input_recipe() -> void:
	var game := new_game()
	var data := game.data
	var forge_def := MachineDefinition.new()
	forge_def.id = &"test_forge"
	forge_def.recipe = load("res://data/recipes/forge_iron_sword.tres")
	forge_def.queue_capacity = 4
	var forge := ProcessingMachine.new()
	game.factory.add_child(forge)
	forge.setup(forge_def, game.factory)
	for id: StringName in [&"iron_ingot", &"wood_plank"]:
		forge.enqueue(game.factory.spawn_item(id, Vector2.ZERO))
	check(forge.step(0.1).is_empty() and not forge.working, "waits for the second ingot")
	forge.enqueue(game.factory.spawn_item(&"iron_ingot", Vector2.ZERO))
	var produced: Dictionary[StringName, int] = {}
	for i in 60:
		produced.merge(forge.step(0.1))
	check(produced.get(&"iron_sword", 0) == 1, "2 ingots + 1 plank -> 1 sword")
	check(forge.waiting_count() == 0, "inputs consumed")
	check(not data.machines.has(&"test_forge"), "test machine not in game data")
	await end_game(game)


func test_sorter_requires_gold() -> void:
	var game := new_game()
	game.economy.set_gold(cost(game, &"sorter") - 1)
	check(not game.try_build(&"sorter"), "cannot afford sorter with 1 gold too little")
	check(game.economy.gold == cost(game, &"sorter") - 1, "gold unchanged")
	check(not game.factory.has_machine(&"sorter"), "no sorter placed")
	await end_game(game)


func test_full_automation_earns_alone() -> void:
	var game := new_game()
	game.economy.set_gold(cost(game, &"smelter") + cost(game, &"sorter"))
	check(game.try_build(&"smelter") and game.try_build(&"sorter"), "both machines bought")
	check(game.economy.gold == 0, "all gold spent")
	run(game, 90.0)
	var stats := game.factory.stats
	check(stats.sold_unsorted == 0, "nothing reaches the belt end (%d)" % stats.sold_unsorted)
	check(stats.auto_sorted > 40, "sorter routed %d items" % stats.auto_sorted)
	check(stats.manual_sorted == 0, "no manual input")
	check(game.economy.gold > 200, "factory earns on its own (gold %d)" % game.economy.gold)
	check(game.orders.rewarded, "order completed by automation")
	check(game.economy.get_income_per_second() > 2.0, "income/s %.2f" % game.economy.get_income_per_second())
	await end_game(game)


func test_mine_upgrade() -> void:
	var game := new_game()
	game.economy.add(1000)
	check(not game.is_upgrade_unlocked(&"mine_speed"), "locked before sorter")
	check(not game.try_buy_upgrade(&"mine_speed"), "cannot buy before sorter")
	game.try_build(&"sorter")
	var gold := game.economy.gold
	check(game.try_buy_upgrade(&"mine_speed"), "bought after sorter")
	check(game.economy.gold == gold - 150, "costs 150")
	check(is_equal_approx(game.factory.mine.interval, 1.2), "interval now 1.2 s")
	check(not game.try_buy_upgrade(&"mine_speed"), "cannot buy twice")
	var before: int = game.factory.stats.spawned
	run(game, 12.1)
	check(game.factory.stats.spawned - before == 10, "10 items in 12 s (%d)" % (game.factory.stats.spawned - before))
	await end_game(game)


func test_order_reward_once() -> void:
	var game := new_game()
	var s := start_gold(game)
	for i in 4:
		game.orders.record_sale(&"iron_ingot")
	game.orders.record_sale(&"stone")
	check(game.economy.gold == s and not game.orders.rewarded, "4/5: no reward yet")
	game.orders.record_sale(&"iron_ingot")
	check(game.economy.gold == s + 30, "reward 30 paid")
	for i in 5:
		game.orders.record_sale(&"iron_ingot")
	game.orders.restore(5, true)
	check(game.economy.gold == s + 30, "reward never paid twice")
	await end_game(game)


# --- Save -----------------------------------------------------------------------------------

func test_save_and_load() -> void:
	var game := new_game()
	game.economy.add(500)
	game.try_build(&"smelter")
	game.try_build(&"sorter")
	game.try_buy_upgrade(&"mine_speed")
	game.orders.record_sale(&"iron_ingot")
	game.orders.record_sale(&"iron_ingot")
	game.tutorial_done = true
	var gold := game.economy.gold
	game.save_game()
	await end_game(game)

	var loaded := new_game()
	check(loaded.economy.gold == gold, "gold restored (%d vs %d)" % [loaded.economy.gold, gold])
	check(loaded.factory.has_machine(&"smelter") and loaded.factory.has_machine(&"sorter"), "machines restored")
	check(loaded.has_upgrade(&"mine_speed") and is_equal_approx(loaded.factory.mine.interval, 1.2), "upgrade restored")
	check(loaded.orders.progress == 2 and not loaded.orders.rewarded, "order progress restored")
	check(loaded.tutorial_done, "tutorial flag restored")
	run(loaded, 30.0)
	check(loaded.factory.stats.auto_sorted > 0, "restored sorter works")
	await end_game(loaded)

	var state := SaveManager.new(TEST_SAVE).load_state()
	check(int(state.get("version", 0)) == SaveManager.FORMAT_VERSION, "save has a format version")


func test_save_never_loses_previous_save() -> void:
	var saves := SaveManager.new(TEST_SAVE)
	check(saves.save({"gold": 1}), "first save")
	check(saves.save({"gold": 2}), "second save")
	check(int(saves.load_state().get("gold", 0)) == 2 and saves.last_loaded_from == "save", "latest save loads")
	check(int(_read_json(saves.backup_path()).get("gold", 0)) == 1, "previous save kept as backup")

	saves.simulate_failure = &"write"
	check(not saves.save({"gold": 3}), "failed write reported")
	check(int(saves.load_state().get("gold", 0)) == 2, "failed write leaves the save untouched")
	saves.simulate_failure = &"rename"
	check(not saves.save({"gold": 4}), "failed rename reported")
	check(int(saves.load_state().get("gold", 0)) == 2, "failed rename leaves the save untouched")
	check(not FileAccess.file_exists(saves.temp_path()), "temp file cleaned up")
	saves.simulate_failure = &""

	_write_text(TEST_SAVE, "{ this is not json")
	# The failed rename above already refreshed the backup with the last good save (2).
	check(int(saves.load_state().get("gold", 0)) == 2 and saves.last_loaded_from == "backup", "damaged save -> backup")
	check(saves.save({"gold": 5}), "saving over a damaged file works")
	check(int(_read_json(saves.backup_path()).get("gold", 0)) == 2, "a damaged file never replaces a good backup")

	DirAccess.remove_absolute(TEST_SAVE)
	_write_text(saves.temp_path(), JSON.stringify({"gold": 6, "version": SaveManager.FORMAT_VERSION}))
	check(int(saves.load_state().get("gold", 0)) == 6 and saves.last_loaded_from == "temp", "crash between steps -> temp file")

	_write_text(TEST_SAVE, "")
	_write_text(saves.backup_path(), "garbage")
	DirAccess.remove_absolute(saves.temp_path())
	check(saves.load_state().is_empty(), "nothing usable -> fresh start, no crash")
	saves.delete()
	for path in [TEST_SAVE, saves.temp_path(), saves.backup_path()]:
		check(not FileAccess.file_exists(path), "delete removes %s" % path.get_file())


func test_game_restores_from_backup() -> void:
	var game := new_game()
	game.economy.set_gold(500)
	game.try_build(&"smelter")
	game.save_game()
	game.economy.add(7)
	game.save_game()
	await end_game(game)
	_write_text(TEST_SAVE, "")
	var restored := new_game()
	check(restored.factory.has_machine(&"smelter"), "progress restored from the backup")
	check(restored.economy.gold == 500 - cost(restored, &"smelter"), "backup gold (%d)" % restored.economy.gold)
	check(restored.save_manager.last_loaded_from == "backup", "loaded from backup")
	await end_game(restored)


func test_reset_deletes_save() -> void:
	var game := new_game()
	game.save_game()
	game.save_game()
	check(FileAccess.file_exists(TEST_SAVE), "save written")
	game.save_manager.delete()
	check(not FileAccess.file_exists(TEST_SAVE) and not FileAccess.file_exists(TEST_SAVE + ".bak"), "save and backup deleted")
	await end_game(game)
	var fresh := new_game()
	check(fresh.economy.gold == start_gold(fresh) and not fresh.factory.has_machine(&"smelter"), "fresh start after reset")
	await end_game(fresh)


# --- Platform -------------------------------------------------------------------------------

func test_safe_area_margins() -> void:
	# Phone 1080x2400 with a 80 px notch and a 160 px gesture bar; canvas 720 wide -> k = 2/3.
	var m := HUD.safe_margins(Rect2(0, 80, 1080, 2160), Rect2(0, 0, 1080, 2400), Vector2(720, 1600))
	check(is_zero_approx(m.x) and is_zero_approx(m.z), "no side insets (%s)" % m)
	check(is_equal_approx(m.y, 80.0 * 2.0 / 3.0), "top inset scaled to canvas units (%s)" % m)
	check(is_equal_approx(m.w, 160.0 * 2.0 / 3.0), "bottom inset scaled to canvas units (%s)" % m)
	check(HUD.safe_margins(Rect2(), Rect2(0, 0, 1080, 2400), Vector2(720, 1600)) == Vector4.ZERO, "no safe area -> no insets")
	check(HUD.safe_margins(Rect2(-10, -10, 2000, 3000), Rect2(0, 0, 1080, 2400), Vector2(720, 1600)) == Vector4.ZERO,
			"safe area bigger than the window -> no insets")
	var offset := HUD.safe_margins(Rect2(100, 140, 1080, 2300), Rect2(100, 100, 1080, 2400), Vector2(1080, 2400))
	check(offset.is_equal_approx(Vector4(0, 40, 0, 60)), "window position is respected (%s)" % offset)


## Every visible label and button must lie inside the content area of its framed panel.
func test_hud_text_stays_inside_frames() -> void:
	var game := new_game()
	game.economy.set_gold(1234567)
	game.hud.open_sheet(HUD.Sheet.BUILD)
	for i in 4:
		await process_frame
	for panel_name in ["TopBar", "BottomBar", "Sheet"]:
		var panel := game.hud.get_node("%" + panel_name) as Control
		var box := panel.get_theme_stylebox(&"panel")
		var inner := panel.get_global_rect().grow_individual(-box.get_margin(SIDE_LEFT), -box.get_margin(SIDE_TOP),
				-box.get_margin(SIDE_RIGHT), -box.get_margin(SIDE_BOTTOM)).grow(0.5)
		for node in panel.find_children("*", "Control", true, false):
			var control := node as Control
			if control.is_visible_in_tree() and (control is Label or control is BaseButton):
				check(inner.encloses(control.get_global_rect()), "%s inside %s (%s in %s)" % [control.name, panel_name, control.get_global_rect(), inner])
	await end_game(game)


func test_smelter_is_aligned_with_its_bin() -> void:
	var game := new_game()
	game.economy.set_gold(1000)
	game.try_build(&"smelter")
	var machine := game.factory.get_processing_machine(&"smelter_slot")
	var input_point := game.factory.machine_point(machine, machine.input_offset)
	check(is_equal_approx(input_point.x, bin(game, &"bin_iron").position.x), "feed belt runs straight down from the iron bin")
	await end_game(game)


func test_analytics_log() -> void:
	var game := new_game([&"iron_ore"] as Array[StringName], 5, {"tutorial_enabled": true, "analytics_enabled": true})
	var factory := game.factory
	var item := factory.tutorial_item
	factory.input.handle_tap(item.sim_position)
	factory.input.handle_tap(bin(game, &"bin_iron").position)
	factory.input.handle_tap(bin(game, &"bin_stone").position)
	run(game, 1.0)
	game.economy.set_gold(1000)
	game.try_build(&"smelter")
	game.try_build(&"sorter")
	game.try_buy_upgrade(&"mine_speed")
	for i in 5:
		game.orders.record_sale(&"iron_ingot")
	game._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	game._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	game._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await end_game(game)

	var events: Array[String] = []
	var ok_lines := true
	var personal_keys := ["device", "device_id", "unique_id", "user", "name", "email", "ip", "locale", "model"]
	var text := FileAccess.get_file_as_string(TEST_ANALYTICS)
	for line in text.split("\n", false):
		var record: Variant = JSON.parse_string(line)
		if not record is Dictionary or not record.has("event") or not record.has("t") or not record.has("session"):
			ok_lines = false
			continue
		events.append(record.event)
		for key: String in personal_keys:
			ok_lines = ok_lines and not record.has(key)
	check(ok_lines and not events.is_empty(), "every line is a JSON event with t and session, no personal fields")
	for expected in ["session_started", "first_resource_selected", "first_sort_completed", "sort_success", "sort_failed",
			"smelter_built", "sorter_built", "mine_upgraded", "order_completed", "session_ended"]:
		check(events.has(expected), "event %s logged" % expected)
	check(events.count("session_ended") == 2 and events.count("session_started") == 2, "pause/resume/close: %s" % [events])
	check(events.count("first_resource_selected") == 1, "first selection logged once")
	check(not text.contains(OS.get_unique_id()) or OS.get_unique_id() == "", "no device id in the log")
	var disabled := new_game([], 1, {"analytics_enabled": false})
	disabled.try_build(&"smelter")
	await end_game(disabled)
	check(FileAccess.get_file_as_string(TEST_ANALYTICS) == text, "disabled analytics writes nothing")


func test_runs_without_art() -> void:
	Art.placeholders_only = true
	var game := new_game([], 12345, {"tutorial_enabled": true})
	game.factory.end_tutorial()
	game.economy.set_gold(600)
	game.try_build(&"smelter")
	game.try_build(&"sorter")
	var gold := game.economy.gold
	for i in 30:
		run(game, 0.5)
		await process_frame
	check(game.economy.gold > gold + 20, "simulation works with placeholder art (+%d)" % (game.economy.gold - gold))
	await end_game(game)
	Art.placeholders_only = false


func _read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
