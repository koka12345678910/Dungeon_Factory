extends SceneTree
## Rough rendering cost of both floors fully automated (desktop proxy for phones).
## Run: godot --path . --resolution 540x960 --script res://tools/perf_report.gd
## Prints draw calls, canvas items, nodes and frame times. Real numbers must come from a device
## (Godot's remote debugger Monitors tab, or adb + `--print-fps`).

const MAIN_SCENE := "res://scenes/main/main.tscn"
const SAVE := "user://perf_savegame.json"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	SaveManager.new(SAVE).delete()
	var game: GameController = load(MAIN_SCENE).instantiate()
	game.save_path = SAVE
	game.autosave_enabled = false
	game.analytics_enabled = false
	game.tutorial_enabled = false
	root.add_child(game)
	game.economy.set_gold(10000)
	for id: StringName in [&"smelter", &"sorter"]:
		game.try_build(id)
	for id: StringName in [&"mine_speed", &"mine_speed_3"]:
		game.try_buy_upgrade(id)
	game.try_open_floor(&"blacksmith")
	for id: StringName in [&"sawmill", &"forge", &"feeder"]:
		game.try_build(id)
	await create_timer(8.0).timeout
	for floor: StringName in game.floors.open_ids():
		game.floors.show_floor(floor)
		await create_timer(2.0).timeout
		await _measure(String(floor))
	print("nodes: %d, items alive: %d" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT), game.floors.all().reduce(func(sum: int, f: FactoryController) -> int: return sum + f.get_items().size(), 0)])
	print("video memory: %.1f MB" % (Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0))
	print("static memory: %.1f MB" % (Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0))
	SaveManager.new(SAVE).delete()
	quit()


## Frame times and draw calls while one floor is on screen.
func _measure(label: String) -> void:
	var frames := 0
	var worst := 0.0
	var draw_calls := 0.0
	var start := Time.get_ticks_usec()
	var last := start
	while Time.get_ticks_usec() - start < 5_000_000:
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		frames += 1
		draw_calls = maxf(draw_calls, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	print("%s: %d frames in 5 s (avg %.2f ms, worst %.2f ms), max %d draw calls" % [label, frames, 5000.0 / frames, worst, draw_calls])
