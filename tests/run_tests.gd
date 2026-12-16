extends SceneTree
## Headless test suite for the playable prototype.
## Run:  godot --headless --path . --script res://tests/run_tests.gd
## Exit code 0 = all checks passed. The simulation is stepped manually with a fixed delta,
## so tests are fast and deterministic (no waiting for real time).

const MAIN_SCENE := "res://scenes/main/main.tscn"
const TEST_SAVE := "user://test_savegame.json"
const TEST_ANALYTICS := "user://test_analytics.jsonl"
const TEST_SETTINGS := "user://test_settings.cfg"
const DT := 1.0 / 60.0

var _checks := 0
var _failures: Array[String] = []
var _current := ""
var _errors := ScriptErrors.new()


## Collects script errors: a test that crashes halfway must fail, not pass with fewer checks.
class ScriptErrors extends Logger:
	var messages: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool,
			error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			messages.append("%s:%d %s" % [file, line, rationale if rationale != "" else code])


func _initialize() -> void:
	OS.add_logger(_errors)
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
		test_sounds_play_and_mix,
		test_sound_setting_persists,
		test_translations_complete,
		test_language_choice_and_switch,
		test_build_slot_captions_fit,
		test_order_bar_fills_smoothly,
		test_tutorial_pointer_lets_taps_through,
		test_analytics_device_events,
		test_playtest_export,
		test_back_button_closes_sheet,
		test_factory_never_moves_with_ui,
		test_field_fits_between_the_bars,
		test_runs_without_art,
	]
	var expansion = load("res://tests/expansion_tests.gd").new(self)
	tests.append_array(expansion.all())
	var polish = load("res://tests/polish_tests.gd").new(self, expansion)
	tests.append_array(polish.all())
	for test in tests:
		_current = test.get_method()
		_delete_save()
		await test.call()
		for message in _errors.messages:
			_failures.append("%s: script error %s" % [_current, message])
		_errors.messages.clear()
	_delete_save()
	# Let the audio thread drop sounds that were still playing, so exit reports no leftovers.
	await create_timer(1.5).timeout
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
	game.settings_path = TEST_SETTINGS
	game.language_override = "en"
	for key: String in options:
		game.set(key, options[key])
	root.add_child(game)
	game.simulation_running = false
	game.factory.mine.set_seed(seed_value)
	game.factory.mine.set_sequence(sequence)
	return game


func end_game(game: GameController) -> void:
	game.queue_free()
	await process_frame


func run(game: GameController, seconds: float) -> void:
	for i in roundi(seconds / DT):
		game.step(DT)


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
	for path: String in [TEST_ANALYTICS, TEST_SETTINGS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


# --- Data and balance -----------------------------------------------------------------------

func test_data_loaded() -> void:
	var data := GameData.load_from_disk()
	var prices := {&"stone": 2, &"iron_ore": 4, &"crystal": 6, &"iron_ingot": 12, &"wood_plank": 3, &"iron_sword": 50}
	for id: StringName in prices:
		check(data.resources.has(id), "resource %s exists" % id)
		if data.resources.has(id):
			check(data.resources[id].sell_price == prices[id], "price of %s" % id)
	var recipe := data.machines[&"smelter"].recipe
	check(recipe.inputs.get(&"iron_ore", 0) == 1 and recipe.outputs.get(&"iron_ingot", 0) == 1, "smelter recipe")
	check(is_equal_approx(recipe.duration, 2.0), "smelt time 2 s")
	var first := data.order_sequence()[0]
	check(first.id == &"smith_ingots" and first.amount == 5 and first.reward == 30, "order 5 ingots / 30 gold")
	check(is_equal_approx(data.balance.mine_interval, 1.5), "mine interval 1.5 s")
	check(data.balance.tutorial_resource == &"stone", "tutorial starts with stone")


func test_playtest_balance_active() -> void:
	var data := GameData.load_from_disk()
	check(data.profile_id() == &"v0_3_1_playtest", "active profile v0_3_1_playtest (%s)" % data.profile_id())
	check(data.balance.get_starting_gold() == 60, "starting gold 60")
	check(data.machines[&"smelter"].cost == 80, "smelter 80")
	check(data.machines[&"sorter"].cost == 250, "auto sorter 250")
	check(data.upgrades[&"mine_speed"].cost == 150, "mine upgrade 150")
	check(is_equal_approx(data.balance.mine_interval, 1.5) and is_equal_approx(data.balance.conveyor_travel_time, 7.5),
			"other values unchanged")
	var previous := GameData.load_from_disk("v0_2_playtest")
	check(previous.machines[&"sorter"].cost == 250 and previous.order_sequence().size() == 1 and not previous.balance.is_combo_enabled(),
			"0.2 profile keeps its prices, one order and no combo")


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
		game.step(DT)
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
	check(game.orders.is_completed(&"smith_ingots"), "order completed by automation")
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
	check(game.economy.gold == s and not game.orders.is_completed(&"smith_ingots"), "4/5: no reward yet")
	game.orders.record_sale(&"iron_ingot")
	check(game.economy.gold == s + 30, "reward 30 paid")
	for i in 5:
		game.orders.record_sale(&"iron_ingot")
	game.orders.restore([&"smith_ingots"] as Array[StringName], &"hand_sorting", 0)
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
	check(loaded.orders.progress == 2 and not loaded.orders.is_completed(&"smith_ingots"), "order progress restored")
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
	for language: String in GameSettings.LANGUAGES:
		var game := new_game([], 1, {"language_override": language})
		game.economy.set_gold(1234567)
		for sheet: HUD.Sheet in [HUD.Sheet.BUILD, HUD.Sheet.UPGRADE, HUD.Sheet.ORDERS, HUD.Sheet.SETTINGS]:
			game.hud.open_sheet(sheet)
			game.hud._show_toast(tr("TOAST_ORDER") % 30)
			for i in 4:
				await process_frame
			var screen := root.get_visible_rect().size.x
			for panel_name in ["TopBar", "BottomBar", "Sheet", "Toast"]:
				_check_inside(game, panel_name, screen, "%s sheet %d" % [language, sheet])
		await end_game(game)


func _check_inside(game: GameController, panel_name: String, screen_width: float, context: String) -> void:
	var panel := game.hud.get_node("%" + panel_name) as Control
	var box := panel.get_theme_stylebox(&"panel")
	var outer := panel.get_global_rect()
	# The toast is scaled by its pop-in animation, so compare in its unscaled rect.
	if panel_name == "Toast":
		panel.scale = Vector2.ONE
		outer = panel.get_global_rect()
	var inner := outer.grow_individual(-box.get_margin(SIDE_LEFT), -box.get_margin(SIDE_TOP),
			-box.get_margin(SIDE_RIGHT), -box.get_margin(SIDE_BOTTOM)).grow(0.5)
	check(outer.position.x >= -0.5 and outer.end.x <= screen_width + 0.5, "%s: %s fits the screen width (%s of %.0f)" % [context, panel_name, outer, screen_width])
	var scroll := panel.get_node_or_null("%CardScroll") as ScrollContainer
	if scroll != null and panel.is_ancestor_of(scroll):
		check(inner.encloses(scroll.get_global_rect()), "%s: card list inside %s" % [context, panel_name])
	for node in panel.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree() or not (control is Label or control is BaseButton or control is ProgressBar):
			continue
		var rect := control.get_global_rect()
		if scroll != null and scroll.is_ancestor_of(control):
			rect = Rect2(rect.position.x, inner.position.y, rect.size.x, 1.0)  # scrolled: only the width matters
		check(inner.encloses(rect), "%s: %s inside %s (%s in %s)" % [context, control.name, panel_name, control.get_global_rect(), inner])
		var need := control.get_minimum_size()
		check(control.size.x >= need.x - 0.5 and control.size.y >= need.y - 0.5, "%s: %s text not clipped" % [context, control.name])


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


# --- Sound ----------------------------------------------------------------------------------

const SOUND_EVENTS: Array[StringName] = [&"select", &"sort_ok", &"sort_error", &"sell", &"build", &"upgrade",
		&"order_complete", &"click"]


func test_sounds_play_and_mix() -> void:
	var game := new_game()
	var sfx := game.sfx_player
	var peaks: Array[float] = []
	for event in SOUND_EVENTS:
		var stream := sfx._find_stream(event) as AudioStreamOggVorbis
		check(stream != null, "sound %s present" % event)
		if stream != null:
			check(stream.get_length() < 1.5, "%s is short" % event)
			peaks.append(_peak(stream))
	peaks.sort()
	var worst := 0.0
	for i in mini(SfxPlayer.VOICES, peaks.size()):
		worst += peaks[peaks.size() - 1 - i]
	worst *= db_to_linear(SfxPlayer.VOICE_VOLUME_DB)
	check(worst > 0.0 and worst < 1.0, "loudest voices together cannot clip (peak %.2f)" % worst)
	check(sfx.play(&"sell", 1000), "sell plays")
	check(not sfx.play(&"sell", 1050), "sell repeated within 120 ms is dropped")
	check(sfx.play(&"sort_ok", 1050), "a different sound still plays")
	check(sfx.play(&"sell", 1200), "sell plays again later")
	var playing := sfx.playing_events()
	check(playing.count(&"sell") == 1 and playing.count(&"sort_ok") == 1, "two effects at once, no stacked copies (%s)" % [playing])
	check(not sfx.play(&"no_such_sound"), "missing file is ignored")
	await end_game(game)


func test_sound_setting_persists() -> void:
	var game := new_game()
	check(game.settings.sound_enabled and game.sfx_player.enabled, "sound on by default")
	game.set_sound_enabled(false)
	check(not game.sfx_player.play(&"sell"), "muted: nothing plays")
	check(game.sfx_player.playing_events().is_empty(), "muting stops voices")
	await end_game(game)
	var again := new_game()
	check(not again.settings.sound_enabled and not again.sfx_player.enabled, "mute restored after restart")
	again.save_manager.delete()  # what "Reset progress" removes
	check(not GameSettings_load(TEST_SETTINGS).sound_enabled, "reset progress keeps the sound setting")
	again.set_sound_enabled(true)
	check(again.sfx_player.play(&"sell"), "sound back on")
	await end_game(again)


func GameSettings_load(path: String) -> GameSettings:
	var settings := GameSettings.new(path)
	settings.load_settings()
	return settings


func _peak(stream: AudioStreamOggVorbis) -> float:
	var playback := stream.instantiate_playback()
	playback.start(0.0)
	var peak := 0.0
	for frame in playback.mix_audio(1.0, int(stream.get_length() * AudioServer.get_mix_rate())):
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	return peak


# --- Localization ---------------------------------------------------------------------------

func test_translations_complete() -> void:
	var file := FileAccess.open("res://data/i18n/strings.csv", FileAccess.READ)
	var header := file.get_csv_line()
	check(header.size() == 3 and header[1] == "en" and header[2] == "ru", "columns keys,en,ru")
	var keys: Array[String] = []
	var specifier := RegEx.create_from_string("%[+.0-9]*[dsf]")
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.size() < 3 or row[0] == "":
			continue
		keys.append(row[0])
		check(row[1] != "" and row[2] != "", "%s translated to both languages" % row[0])
		var en := specifier.search_all(row[1]).map(func(m: RegExMatch) -> String: return m.get_string())
		var ru := specifier.search_all(row[2]).map(func(m: RegExMatch) -> String: return m.get_string())
		check(en == ru, "%s keeps the same placeholders" % row[0])
	var data := GameData.load_from_disk()
	var used: Array[String] = []
	for def: ResourceDefinition in data.resources.values():
		used.append(def.display_name)
	for def: MachineDefinition in data.machines.values():
		used.append_array([def.display_name, def.description])
	for def: UpgradeDefinition in data.upgrades.values():
		used.append_array([def.display_name, def.description])
	for def: OrderDefinition in data.orders.values():
		used.append_array([def.display_name, def.description, def.short_label])
	for def: FloorDefinition in data.floors.values():
		used.append(def.display_name)
		if def.description != "":
			used.append(def.description)
	for key in used:
		check(keys.has(key), "data text %s is in strings.csv" % key)
	check(data.machines.has(&"smelter") and data.resources.has(&"iron_ore"), "ids stay untranslated")


func test_language_choice_and_switch() -> void:
	check(GameSettings.pick_language("", "ru") == "ru", "supported system language is used")
	check(GameSettings.pick_language("", "de") == "en", "other system languages fall back to English")
	check(GameSettings.pick_language("en", "ru") == "en", "the player's choice wins")
	check(str(ProjectSettings.get_setting("internationalization/locale/fallback")) == "en", "English is the fallback")
	var game := new_game()
	game.hud.open_sheet(HUD.Sheet.SETTINGS)
	check(tr("TAB_BUILD") == "Build", "English texts")
	var title := game.factory.slots[&"smelter_slot"].caption
	check(tr(title) == "Smelter", "slot caption translates")
	game.set_language("ru")
	await process_frame
	check(tr("TAB_BUILD") == "Стройка" and tr(title) == "Плавильня", "switching to Russian")
	check((game.hud.get_node("%OrderLabel") as Label).text.begins_with("Слитки"), "composed HUD text rebuilt")
	await end_game(game)
	var again := new_game([], 1, {"language_override": ""})
	check(TranslationServer.get_locale().begins_with("ru"), "language restored after restart")
	again.set_language("en")
	await end_game(again)


func test_build_slot_captions_fit() -> void:
	var game := new_game()
	var font := ThemeDB.fallback_font
	for language: String in GameSettings.LANGUAGES:
		TranslationServer.set_locale(language)
		for slot: BuildSlot in game.factory.slots.values():
			var text := tr(slot.caption)
			var size := BuildSlot.fit_font_size(font, text, 22, slot.display_size.x - 10.0)
			check(size >= 16 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= slot.display_size.x - 10.0,
					"%s caption '%s' fits its slot at %d px" % [language, text, size])
	TranslationServer.set_locale("en")
	await end_game(game)


# --- New art --------------------------------------------------------------------------------

func test_order_bar_fills_smoothly() -> void:
	var game := new_game()
	var bar := game.hud.get_node("%OrderBar") as ProgressBar
	check(bar.get_theme_stylebox(&"fill") is StyleBoxTexture, "textured fill in use")
	check(bar.value == 0.0 and bar.max_value == 5.0, "empty at the start")
	for i in 4:
		game.orders.record_sale(&"iron_ingot")
	# Step the tween by hand: real timers depend on how long a frame takes.
	game.hud._bar_tween.custom_step(0.12)
	check(bar.value > 0.0 and bar.value < 5.0, "slides towards the new value (%.2f)" % bar.value)
	game.hud._bar_tween.custom_step(1.0)
	check(is_equal_approx(bar.value, 4.0), "reaches the new value")
	game.orders.record_sale(&"iron_ingot")
	check(bar.value == 0.0 and bar.max_value == 15.0, "the next order starts with an empty bar of its own length")
	await end_game(game)


func test_tutorial_pointer_lets_taps_through() -> void:
	var game := new_game([], 1, {"tutorial_enabled": true})
	for i in 3:
		await process_frame
	var guide := game.factory.get_node("TutorialGuide")
	check(Art.texture(TutorialGuide.POINTER_TEXTURE) != null, "hand art present")
	check(not guide is Control and guide.get_child_count() == 0, "pointer has nothing that can take input")
	var item := game.factory.tutorial_item
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = game.factory.get_global_transform_with_canvas() * item.sim_position
	root.push_input(press, true)
	await process_frame
	check(game.factory.input.selected == item, "a real tap under the pointer selects the item")
	await end_game(game)


# --- Device events and export ---------------------------------------------------------------

func _events() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for line in FileAccess.get_file_as_string(TEST_ANALYTICS).split("\n", false):
		var record: Variant = JSON.parse_string(line)
		if record is Dictionary:
			list.append(record)
	return list


func test_analytics_device_events() -> void:
	var game := new_game([], 5, {"tutorial_enabled": true, "analytics_enabled": true})
	var item := game.factory.tutorial_item
	run(game, 3.0)
	game.factory.input.handle_tap(item.sim_position)
	game.factory.input.handle_tap(bin(game, &"bin_stone").position)
	run(game, 12.0)
	game.hud._on_tab_pressed(HUD.Sheet.BUILD)
	game.hud._on_tab_pressed(HUD.Sheet.BUILD)
	game.factory.build_slot_tapped.emit(&"smelter_slot")
	game._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	game._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await end_game(game)
	var by_name := {}
	var all_versioned := true
	for record in _events():
		by_name[record.event] = by_name.get(record.event, []) + [record]
		all_versioned = all_versioned and record.get("version", "") == str(ProjectSettings.get_setting("application/config/version")) and str(record.get("session", "")).length() == 16
	check(all_versioned, "every event carries the build version and the session id")
	check(by_name.has("tutorial_completed") and absf(by_name.tutorial_completed[0].tutorial_duration - 3.0) < 0.1,
			"tutorial_completed with its duration")
	check(by_name.has("resource_missed") and by_name.resource_missed[0].has("resource"), "resource_missed")
	var sources: Array = by_name.get("build_menu_opened", []).map(func(r: Dictionary) -> String: return r.source)
	check(sources == ["tab", "slot"], "build_menu_opened from tab and slot, not on close (%s)" % [sources])
	check(by_name.has("app_paused") and by_name.has("app_resumed"), "pause and resume logged")


func test_playtest_export() -> void:
	var game := new_game([], 1, {"analytics_enabled": true})
	var count := game.export_playtest_log()
	check(count == 1, "export returns the recorded events (%d)" % count)
	for i in 50:
		game.analytics.log_event(&"sort_success", {"resource": "stone"})
	check(game.export_playtest_log() == 51, "all events exported")
	var cut := game.analytics.read_log(1000)
	check(cut.to_utf8_buffer().size() <= 1000 and cut.begins_with("{") and cut.ends_with("}\n"), "long logs are cut on a line boundary")
	await end_game(game)


func test_back_button_closes_sheet() -> void:
	check(ProjectSettings.get_setting("application/config/quit_on_go_back") == false, "Android back is handled by the game")
	var game := new_game()
	game.hud.open_sheet(HUD.Sheet.SETTINGS)
	game._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not game.hud.is_sheet_open(), "back closes the open sheet")
	await end_game(game)


# --- Layout stability (0.2.2 hotfix) ------------------------------------------------------

## [window size, simulated safe insets (left, top, right, bottom in window pixels)]
const SCREENS: Array = [
	[Vector2i(360, 640), Vector4.ZERO],
	[Vector2i(540, 960), Vector4.ZERO],
	[Vector2i(720, 1280), Vector4.ZERO],
	[Vector2i(1080, 2400), Vector4(0, 100, 0, 70)],
	[Vector2i(1170, 2532), Vector4(0, 140, 0, 100)],
	[Vector2i(768, 1024), Vector4(0, 60, 0, 40)],
]


func _open_screen(game: GameController, screen: Array) -> void:
	root.size = screen[0]
	game.hud.set("fake_safe_insets", screen[1])
	game.hud._on_viewport_resized()
	await _settle()


func _settle() -> void:
	for i in 6:
		await process_frame


func _press_card(game: GameController, index: int) -> void:
	var row := game.hud.get_node("%Cards").get_child(index).get_child(0)
	(row.get_child(row.get_child_count() - 1) as Button).pressed.emit()


func _check_unmoved(game: GameController, base: Transform2D, what: String) -> void:
	await _settle()
	check(game.factory.transform.is_equal_approx(base), "%s: factory stays put (%s, expected %s)" % [what,
			game.factory.position, base.origin])


func test_factory_never_moves_with_ui() -> void:
	var original := root.size
	for screen: Array in SCREENS:
		var game := new_game()
		await _open_screen(game, screen)
		var base := game.factory.transform
		var tag := "%s" % screen[0]
		var moves: Array[String] = []
		# Also catches a shift that is corrected again a frame later.
		game.hud.play_area_changed.connect(func(area: Rect2) -> void:
			game.factory.fit_to_area(area)
			if not game.factory.transform.is_equal_approx(base):
				moves.append(str(area)))
		for sheet: HUD.Sheet in [HUD.Sheet.BUILD, HUD.Sheet.UPGRADE, HUD.Sheet.ORDERS, HUD.Sheet.SETTINGS]:
			game.hud.open_sheet(sheet)
			await _check_unmoved(game, base, "%s open sheet %d" % [tag, sheet])
			game.hud.close_sheet()
			await _check_unmoved(game, base, "%s close sheet %d" % [tag, sheet])
		game.economy.set_gold(100)
		await _check_unmoved(game, base, tag + " smelter affordable")
		game.economy.set_gold(0)
		await _check_unmoved(game, base, tag + " not affordable again")
		game.economy.set_gold(1000)
		game.hud.open_sheet(HUD.Sheet.BUILD)
		await _settle()
		_press_card(game, 0)
		check(game.factory.has_machine(&"smelter"), tag + " smelter bought")
		await _check_unmoved(game, base, tag + " smelter purchase")
		game.hud.open_sheet(HUD.Sheet.BUILD)
		await _settle()
		_press_card(game, 1)
		check(game.factory.has_machine(&"sorter"), tag + " sorter bought")
		await _check_unmoved(game, base, tag + " sorter purchase")
		game.hud.open_sheet(HUD.Sheet.UPGRADE)
		await _settle()
		_press_card(game, 0)
		check(game.has_upgrade(&"mine_speed"), tag + " upgrade bought")
		await _check_unmoved(game, base, tag + " upgrade purchase")
		for i in 5:
			game.orders.record_sale(&"iron_ingot")
		await _check_unmoved(game, base, tag + " order completed")
		game.set_language("ru")
		await _check_unmoved(game, base, tag + " language ru")
		game.set_language("en")
		await _check_unmoved(game, base, tag + " language en")
		check(moves.is_empty(), "%s: no transient moves %s" % [tag, moves])
		await end_game(game)
	root.size = original
	await process_frame


func test_field_fits_between_the_bars() -> void:
	var original := root.size
	for screen: Array in SCREENS:
		for language: String in GameSettings.LANGUAGES:
			var game := new_game([], 1, {"language_override": language})
			await _open_screen(game, screen)
			game.economy.set_gold(100000)
			game.try_build(&"smelter")
			await _settle()
			var tag := "%s %s" % [screen[0], language]
			var top := (game.hud.get_node("%TopBar") as Control).get_global_rect()
			var bottom := (game.hud.get_node("%BottomBar") as Control).get_global_rect()
			check(top.size.y == HUD.TOP_BAR_HEIGHT and bottom.size.y == HUD.BOTTOM_BAR_HEIGHT,
					"%s: bars keep their reserved height (%s, %s)" % [tag, top.size.y, bottom.size.y])
			var screen_rect := Rect2(Vector2.ZERO, root.get_visible_rect().size)
			var free := Rect2(0.0, top.end.y, screen_rect.size.x, bottom.position.y - top.end.y)
			var to_screen := game.factory.get_global_transform_with_canvas()
			var parts: Array[Rect2] = []
			for node: Node2D in [game.factory.mine, game.factory.station] + game.factory.bins + game.factory.slots.values():
				var size: Vector2 = node.get("display_size")
				parts.append(Rect2(node.position - size * 0.5, size))
			# Smelter progress bar and queue dots hang below the machine.
			parts.append(Rect2(game.factory.slots[&"smelter_slot"].position + Vector2(-58, 0), Vector2(116, 124)))
			for part in parts:
				var rect := to_screen * part
				check(free.grow(0.5).encloses(rect), "%s: %s between the bars %s" % [tag, rect, free])
			await end_game(game)
	root.size = original
	await process_frame


func test_runs_without_art() -> void:
	Art.placeholders_only = true
	var game := new_game([], 12345, {"tutorial_enabled": true, "language_override": "ru"})
	await process_frame
	game.hud.open_sheet(HUD.Sheet.SETTINGS)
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
