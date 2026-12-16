extends SceneTree
## Plays a short scripted session in a real window and saves screenshots (visual review).
## Run:  godot --path . --resolution 540x960 --script res://tools/capture_screens.gd -- <output_dir>
## Uses its own save file; the player's save is not touched.

const MAIN_SCENE := "res://scenes/main/main.tscn"
const SAVE := "user://capture_savegame.json"

var _out_dir := "user://screens"
var _game: GameController


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_run.call_deferred()


func _run() -> void:
	SaveManager.new(SAVE).delete()
	_game = load(MAIN_SCENE).instantiate()
	_game.save_path = SAVE
	_game.autosave_enabled = false
	_game.analytics_enabled = false
	_game.settings_path = "user://capture_settings.cfg"
	root.add_child(_game)
	await _wait(2.5)
	await _shot("01_tutorial_tap_item")

	var factory := _game.factory
	if factory.tutorial_item != null:
		factory.input.handle_tap(factory.tutorial_item.sim_position)
	await _wait(0.4)
	await _shot("02_tutorial_tap_bin")
	if factory.input.selected != null:
		factory.input.handle_tap(factory.find_bin_for(factory.input.selected.definition.id).position)
	await _wait(4.5)
	var items := factory.conveyor.items
	if not items.is_empty():
		factory.input.handle_tap(items[0].sim_position)
	await _wait(0.3)
	await _shot("03_selected")

	_game.hud.open_sheet(HUD.Sheet.BUILD)
	await _wait(0.4)
	await _shot("04_build_sheet")
	_game.hud.close_sheet()

	_game.economy.add(400, false)
	_game.try_build(&"smelter")
	await _wait(0.25)
	await _shot("05_smelter_appearing")
	_game.try_build(&"sorter")
	await _wait(6.0)
	await _shot("06_automated")

	_game.hud.open_sheet(HUD.Sheet.UPGRADE)
	await _wait(0.4)
	await _shot("07_upgrade_sheet")
	_game.hud.close_sheet()
	for i in 3:
		_game.orders.record_sale(&"iron_ingot")
	await _wait(0.6)
	await _shot("07b_order_progress")
	for i in 2:
		_game.orders.record_sale(&"iron_ingot")
	await _wait(0.4)
	await _shot("08_order_complete")

	await _wait(2.5)
	await _floor_2()
	_game.economy.set_gold(1234567)
	for sheet: Array in [[HUD.Sheet.ORDERS, "09_orders_sheet"], [HUD.Sheet.SETTINGS, "10_settings_sheet"]]:
		_game.hud.open_sheet(sheet[0])
		await _wait(0.4)
		await _shot(sheet[1])

	SaveManager.new(SAVE).delete()
	quit()


## Second floor: opening, hand feeding, automation, menus and the combo counter.
func _floor_2() -> void:
	_game.economy.set_gold(5000)
	_game.try_buy_upgrade(&"mine_speed")
	_game.hud.open_sheet(HUD.Sheet.BUILD)
	await _wait(0.4)
	await _shot("11_build_with_floor_2")
	_game.hud.close_sheet()
	_game.try_open_floor(&"blacksmith")
	await _wait(0.5)
	await _shot("12_floor_2_empty")
	_game.try_build(&"sawmill")
	_game.try_build(&"forge")
	for i in 60 * 25:
		_game.step(1.0 / 60.0)
	for i in 5:
		_game.combo.record_success()
	await _wait(0.25)
	await _shot("13_floor_2_by_hand")
	_game.try_build(&"feeder")
	for i in 60 * 12:
		_game.step(1.0 / 60.0)
	await _wait(1.2)
	await _shot("14_floor_2_automated")
	_game.hud.open_sheet(HUD.Sheet.BUILD)
	await _wait(0.4)
	await _shot("15_build_floor_2")
	_game.hud.open_sheet(HUD.Sheet.UPGRADE)
	await _wait(0.4)
	await _shot("16_upgrades_floor_2")
	_game.hud.close_sheet()
	_game.floors.show_floor(&"mining")
	await _wait(1.0)
	await _shot("17_floor_1_with_lift")
	_game.try_buy_upgrade(&"smelter_2")
	var smelter := _game.floors.get_machine(&"smelter") as ProcessingMachine
	for i in 60 * 120:
		_game.step(1.0 / 60.0)
		if smelter.last_batch_bonus:
			break
	await _wait(0.15)
	await _shot("18_bonus_ingot")


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png("%s/%s.png" % [_out_dir, file_name])
	print("saved ", file_name, " ", image.get_size())
