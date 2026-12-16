extends SceneTree
## Plays the whole content with simple bots and prints how long each stage takes, then measures what
## every upgrade and sword production really earn.
## Run:  godot --headless --path . --script res://tools/economy_bots.gd [-- --seeds=20] [-- --balance=...]
##       [-- --part=stages|early|income] runs one section only.
##
## The bot is a model, not a person: it sorts one item per `reaction` seconds without mistakes and
## always knows what to buy next. Real players are slower. Treat the minutes as a lower bound.
## It uses the real GameController (same code as the game), with saves, sounds and analytics off.

const MAIN_SCENE := "res://scenes/main/main.tscn"
const DT := 1.0 / 60.0
const TIME_LIMIT := 60.0 * 60.0
const REACTIONS: Array[float] = [2.0, 3.0, 4.0]
## What a goal-following player buys: the next thing an order asks for.
const PATH: Array[StringName] = [&"smelter", &"sorter", &"mine_speed", &"blacksmith", &"sawmill", &"forge", &"feeder"]
const EXTRAS: Array[StringName] = [&"smelter_2", &"smelter_3", &"mine_speed_3", &"sawmill_2", &"forge_2"]
const MARKS: Array[String] = ["smelter", "sorter", "mine_speed", "blacksmith", "sawmill", "forge", "first sword", "feeder", "all upgrades", "orders done", "all content"]


## Extra upgrades the bot may buy.
var _extras := EXTRAS


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var seeds := 20
	var part := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seeds="):
			seeds = maxi(arg.get_slice("=", 1).to_int(), 1)
		elif arg.begins_with("--part="):
			part = arg.get_slice("=", 1)
	var profile := GameData.load_from_disk().profile_id()
	print("\nBalance profile: %s, %d seeds per row. Times in minutes: median (min-max)." % [profile, seeds])
	if part == "" or part == "stages":
		await _print_stages(seeds)
	if part == "" or part == "early":
		await _print_early(seeds)
	if part == "" or part == "income":
		await _print_income()
	quit()


func _print_stages(seeds: int) -> void:
	for greedy: bool in [false, true]:
		print("\n== %s ==" % ("Buys every affordable upgrade first" if greedy else "Follows the orders, extra upgrades at the end"))
		for reaction in REACTIONS:
			var runs: Array[Dictionary] = []
			for i in seeds:
				runs.append(_play(1000 + i, reaction, greedy))
				await process_frame
			_print_runs(reaction, runs)


## Is an upgrade worth its price within the content? One upgrade is bought as soon as there is gold for it,
## the others never; compares the time when all orders are done on the same seeds.
func _print_early(seeds: int) -> void:
	print("\n== One upgrade bought as early as possible, one action per 3 s: minutes until all orders are done ==")
	var none: Array[StringName] = []
	var base := await _orders_done(seeds, none)
	print("  %-28s %.1f" % ["no extra upgrades", base])
	for option: Array in [[&"smelter_2"], [&"smelter_2", &"smelter_3"], [&"mine_speed_3"], [&"sawmill_2"], [&"forge_2"]]:
		var extras: Array[StringName] = []
		extras.assign(option)
		var time := await _orders_done(seeds, extras)
		print("  %-28s %.1f  (%+.1f)" % [" + ".join(option), time, time - base])


## Median minutes until all orders are done.
func _orders_done(seeds: int, extras: Array[StringName]) -> float:
	_extras = extras
	var times: Array[float] = []
	for i in seeds:
		times.append(_play(1000 + i, 3.0, true).get("orders done", TIME_LIMIT) / 60.0)
		await process_frame
	_extras = EXTRAS
	times.sort()
	return times[times.size() / 2]


func _new_game(seed_value: int) -> GameController:
	var game: GameController = load(MAIN_SCENE).instantiate()
	game.autosave_enabled = false
	game.analytics_enabled = false
	game.tutorial_enabled = false
	game.simulation_running = false
	game.save_path = "user://bot_savegame.json"
	game.settings_path = "user://bot_settings.cfg"
	root.add_child(game)
	game.sfx_player.enabled = false
	game.factory.mine.set_seed(seed_value)
	return game


func _play(seed_value: int, reaction: float, greedy: bool) -> Dictionary:
	var game := _new_game(seed_value)
	var marks := {}
	var time := 0.0
	var next_action := reaction
	var combo_gold := [0]
	game.combo.milestone.connect(func(_count: int, reward: int) -> void: combo_gold[0] += reward)
	while time < TIME_LIMIT and not marks.has("all content"):
		game.step(DT)
		time += DT
		if time >= next_action:
			next_action += reaction
			if not _buy(game, greedy):
				_sort_one(game)
		for id in PATH:
			if not marks.has(String(id)) and _owned(game, id):
				marks[String(id)] = time
		if game.swords_produced > 0 and not marks.has("first sword"):
			marks["first sword"] = time
		var all_bought := (PATH + _extras).all(func(id: StringName) -> bool: return _owned(game, id))
		if all_bought and not marks.has("all upgrades"):
			marks["all upgrades"] = time
		if game.orders.all_done and not marks.has("orders done"):
			marks["orders done"] = time
		if game.orders.all_done and all_bought:
			marks["all content"] = time
	marks["manual"] = game.factory.stats.manual_sorted + (game.floors.all()[-1].stats.manual_sorted if game.floors.all().size() > 1 else 0)
	marks["combo"] = combo_gold[0]
	game.free()
	return marks


func _owned(game: GameController, id: StringName) -> bool:
	return game.floors.has_machine(id) or game.has_upgrade(id) or game.floors.is_open(id)


func _try_get(game: GameController, id: StringName) -> bool:
	return game.try_build(id) or game.try_buy_upgrade(id) or game.try_open_floor(id)


## One purchase per action. Saves for the next thing on the path; extras only when greedy or at the end.
func _buy(game: GameController, greedy: bool) -> bool:
	var next := &""
	for id in PATH:
		if not _owned(game, id):
			next = id
			break
	if greedy or next == &"":
		for id in _extras:
			if not _owned(game, id) and _try_get(game, id):
				return true
	return next != &"" and _try_get(game, next)


## Sorts the item closest to the belt end on the floor that needs hands, like a player would.
func _sort_one(game: GameController) -> void:
	var automated := {&"mining": &"sorter", &"blacksmith": &"feeder"}
	var ids := game.floors.open_ids()
	for i in range(ids.size() - 1, -1, -1):
		var floor := game.floors.get_floor(ids[i])
		if game.floors.has_machine(automated.get(ids[i], &"")) or floor.conveyor.items.is_empty():
			continue
		game.floors.show_floor(ids[i])
		var item := floor.conveyor.items[0]
		floor.try_manual_sort(item, floor.find_bin_for(item.definition.id))
		return


func _print_runs(reaction: float, runs: Array[Dictionary]) -> void:
	print("\none action per %.0f s:" % reaction)
	for mark in MARKS:
		var times: Array = runs.filter(func(r: Dictionary) -> bool: return r.has(mark)).map(func(r: Dictionary) -> float: return r[mark] / 60.0)
		times.sort()
		if times.size() < runs.size():
			print("  %-18s reached in %d of %d runs" % [mark, times.size(), runs.size()])
		else:
			print("  %-18s %5.1f  (%.1f-%.1f)" % [mark, times[times.size() / 2], times[0], times[-1]])
	var manual: Array = runs.map(func(r: Dictionary) -> int: return r.manual)
	var combo: Array = runs.map(func(r: Dictionary) -> int: return r.combo)
	manual.sort()
	combo.sort()
	print("  manual sorts %d, combo gold %d (medians)" % [manual[manual.size() / 2], combo[combo.size() / 2]])


# --- Income -------------------------------------------------------------------------------

const FLOOR_1: Array[StringName] = [&"smelter", &"sorter"]
const FLOOR_2: Array[StringName] = [&"blacksmith", &"sawmill", &"forge", &"feeder"]
## Upgrade -> upgrades that must be bought with it.
const CHAINS := {&"smelter_3": [&"smelter_2"]}


## Gold per second of a fully automatic factory over 30 minutes, without order rewards.
## `owned` lists everything bought. Also returns how busy every machine was (the busiest one is the limit).
func _income(owned: Array[StringName], supply := true) -> Dictionary:
	var total := 0.0
	var swords := 0
	var busy := {&"smelter": 0, &"sawmill": 0, &"forge": 0}
	var seeds := 4
	var steps := 60 * 60 * 30
	for i in seeds:
		var game := _new_game(50 + i)
		game.orders._sequence.clear()
		game.orders._index = 0
		game.economy.set_gold(1000000)
		for id in owned:
			if not _try_get(game, id):
				push_error("bot: cannot buy %s" % id)
		game.set_routing_mode(ResourceTransfer.Mode.SUPPLY if supply else ResourceTransfer.Mode.SELL)
		for step in 60 * 120:
			game.step(DT)
		var start := game.economy.gold
		var swords_start := game.swords_produced
		var machines := {}
		for id: StringName in busy:
			if game.floors.has_machine(id):
				machines[id] = game.floors.get_machine(id)
		for step in steps:
			game.step(DT)
			for id: StringName in machines:
				busy[id] += int(machines[id].working)
		total += (game.economy.gold - start) / 1800.0
		swords += game.swords_produced - swords_start
		game.free()
		await process_frame
	for id: StringName in busy:
		busy[id] = 100.0 * busy[id] / steps / seeds
	return {"income": total / seeds, "swords": swords / 30.0 / seeds, "busy": busy}


func _print_income() -> void:
	print("\n== Income of an automatic factory (gold/s, 30 min, 4 seeds) ==")
	var data := GameData.load_from_disk()
	var floor_1: Dictionary = await _income(FLOOR_1)
	var mine_2_list: Array[StringName] = FLOOR_1 + ([&"mine_speed"] as Array[StringName])
	var mine_2: Dictionary = await _income(mine_2_list)
	_print_state("Floor 1 only, no upgrades", floor_1)
	_print_gain("mine_speed (floor 1 only)", data.upgrades[&"mine_speed"].cost, mine_2, floor_1)
	_print_state("Floor 1 only, Mine II", mine_2)

	var base_list := mine_2_list + FLOOR_2
	var planks: Dictionary = await _income(base_list, false)
	var base: Dictionary = await _income(base_list)
	_print_state("Both floors, ingots sold (planks only)", planks)
	_print_state("Both floors, ingots to the forge", base)
	var floor_cost := data.floors[&"blacksmith"].cost
	for id: StringName in [&"sawmill", &"forge", &"feeder"]:
		floor_cost += data.machines[id].cost
	_print_gain("the whole second floor", floor_cost, base, mine_2)

	print("\nOne upgrade added to the basic factory:")
	await _print_added(data, base_list, base)
	var mine_3_list := base_list + ([&"mine_speed_3"] as Array[StringName])
	var mine_3: Dictionary = await _income(mine_3_list)
	_print_state("\nWith Mine III", mine_3)
	print("One upgrade added to the factory with Mine III:")
	await _print_added(data, mine_3_list, mine_3)

	var all := base_list + EXTRAS
	var full: Dictionary = await _income(all)
	_print_state("\nAll upgrades", full)
	var extras_cost := 0
	for id in EXTRAS:
		extras_cost += data.upgrades[id].cost
	_print_gain("all five upgrades together", extras_cost, full, base)
	print("What each upgrade adds as the last one bought:")
	for id in EXTRAS:
		var without: Array[StringName] = all.duplicate()
		without.erase(id)
		if id == &"smelter_2":
			without.erase(&"smelter_3")
		var price := data.upgrades[id].cost + (data.upgrades[&"smelter_3"].cost if id == &"smelter_2" else 0)
		_print_gain("smelter_2 + smelter_3" if id == &"smelter_2" else String(id), price, full, await _income(without))


func _print_added(data: GameData, list: Array[StringName], base: Dictionary) -> void:
	for id in EXTRAS:
		if list.has(id):
			continue
		var with_it := list.duplicate()
		var before := base
		if CHAINS.has(id):
			with_it.append_array(CHAINS[id])
			before = await _income(with_it)
		with_it.append(id)
		_print_gain(String(id) + (" (after smelter_2)" if CHAINS.has(id) else ""), data.upgrades[id].cost, await _income(with_it), before)


func _print_state(label: String, result: Dictionary) -> void:
	print("%-42s %.2f gold/s, %.1f swords/min; busy: smelter %.0f%%, sawmill %.0f%%, forge %.0f%%" % [label, result.income,
			result.swords, result.busy[&"smelter"], result.busy[&"sawmill"], result.busy[&"forge"]])


func _print_gain(label: String, price: int, result: Dictionary, base: Dictionary) -> void:
	var gain: float = result.income - base.income
	var payback := "pays back in %.1f min" % (price / gain / 60.0) if gain > 0.02 else "never pays back"
	print("  %-32s %+.2f gold/s for %d G -> %s (%.1f swords/min)" % [label, gain, price, payback, result.swords])
