class_name GameController
extends Node
## Root of the game. Creates the economy/order/save/analytics systems, wires them to the factory
## and HUD, and owns player progression: purchases, upgrades, save/load. No autoloads needed.
##
## User command-line arguments (after `--`): --no-save (also disables analytics),
## --no-analytics, --balance=<profile file name>, --fake-safe-area=l,t,r,b (HUD testing),
## --lang=en|ru.

signal progress_changed

@export var save_path := "user://savegame.json"
@export var autosave_enabled := true
@export var autosave_interval := 10.0
@export var analytics_enabled := true
@export var analytics_path := PlaytestAnalytics.DEFAULT_PATH
## First-sort tutorial for a player who has never sorted (tests switch it off).
@export var tutorial_enabled := true
## Balance profile name to force (tests); empty = balance.tres / command line.
@export var balance_profile := ""
@export var settings_path := GameSettings.DEFAULT_PATH
## Language to force for this run (tests, screenshots); empty = player setting or system.
@export var language_override := ""

var data: GameData
var economy: EconomyManager
var orders: OrderManager
var save_manager: SaveManager
var analytics: PlaytestAnalytics
var settings: GameSettings
var upgrades_owned: Array[StringName] = []
## True after the first successful manual sort (the tutorial never shows again).
var tutorial_done := false
## True when this run started without a usable save.
var new_game := true

var _autosave_timer := 0.0
var _dirty := false
var _first_selection_logged := false
var _first_sort_logged := false

@onready var factory: FactoryController = $Factory
@onready var hud: HUD = $HUD
@onready var sfx_player: SfxPlayer = $Sfx


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--no-save"):
		autosave_enabled = false
		analytics_enabled = false
	if args.has("--no-analytics"):
		analytics_enabled = false
	_check_input_settings()
	for arg in args:
		if arg.begins_with("--lang="):
			language_override = arg.get_slice("=", 1)
	settings = GameSettings.new(settings_path)
	settings.load_settings()
	TranslationServer.set_locale(language_override if language_override != "" else settings.locale())
	sfx_player.enabled = settings.sound_enabled
	data = GameData.load_from_disk(balance_profile)
	economy = EconomyManager.new(data.balance.get_starting_gold(), data.balance.income_window)
	orders = OrderManager.new(data.first_order(), economy)
	save_manager = SaveManager.new(save_path)
	analytics = PlaytestAnalytics.new(analytics_path, analytics_enabled)
	analytics.set_context(func() -> Dictionary: return {"gold": economy.gold})
	analytics.build_version = str(ProjectSettings.get_setting("application/config/version", ""))

	factory.setup(data, economy)
	factory.item_sold.connect(_on_item_sold)
	factory.item_sorted.connect(_on_item_sorted)
	factory.item_selected.connect(_on_item_selected)
	factory.sort_failed.connect(_on_sort_failed)
	factory.sfx.connect(sfx_player.play)
	factory.item_missed.connect(_on_item_missed)
	factory.tutorial_finished.connect(_on_tutorial_finished)
	orders.completed.connect(_on_order_completed)
	economy.gold_changed.connect(_on_gold_changed)

	load_game()
	if tutorial_enabled and not tutorial_done and data.balance.tutorial_resource != &"":
		factory.start_tutorial(data.balance.tutorial_resource, data.balance.tutorial_hold_distance)
	analytics.start_session(_session_params({"reason": "launch"}))
	hud.play_area_changed.connect(factory.fit_to_area)
	hud.sfx.connect(sfx_player.play)
	hud.build_menu_opened.connect(_on_build_menu_opened)
	hud.setup(self)


func _process(delta: float) -> void:
	if not autosave_enabled:
		return
	_autosave_timer += delta
	if _autosave_timer >= autosave_interval:
		_autosave_timer = 0.0
		if _dirty:
			save_game()


func _notification(what: int) -> void:
	if data == null:
		return
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST:
			_leave_session("close")
		NOTIFICATION_APPLICATION_PAUSED:
			analytics.log_event(&"app_paused")
			_leave_session("pause")
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			if autosave_enabled:
				save_game()
		NOTIFICATION_APPLICATION_RESUMED:
			if not analytics.session_open:
				analytics.start_session(_session_params({"reason": "resume"}))
			analytics.log_event(&"app_resumed")
		NOTIFICATION_WM_GO_BACK_REQUEST:
			# Android back button: close the open sheet first, leave the game on the next press.
			if hud.is_sheet_open():
				hud.close_sheet()
			else:
				_leave_session("back")
				get_tree().quit()


func _leave_session(reason: String) -> void:
	if autosave_enabled:
		save_game()
	analytics.end_session(_session_params({"reason": reason}))


# --- Settings and export ------------------------------------------------------------------

func set_sound_enabled(value: bool) -> void:
	settings.sound_enabled = value
	sfx_player.enabled = value
	settings.save_settings()
	sfx_player.play(&"click")


func set_language(code: String) -> void:
	if not GameSettings.LANGUAGES.has(code):
		return
	settings.language = code
	language_override = ""
	settings.save_settings()
	TranslationServer.set_locale(code)


## Puts the local playtest log on the clipboard. Returns the number of events copied.
func export_playtest_log() -> int:
	var text := analytics.read_log()
	if not text.is_empty() and DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(text)
	return text.count("\n")


# --- Purchases ----------------------------------------------------------------------------

func can_build(machine_id: StringName) -> bool:
	var def: MachineDefinition = data.machines.get(machine_id)
	return def != null and factory.find_free_slot_for(machine_id) != null and economy.can_afford(def.cost)


## Atomic purchase: placement is validated before paying, and if placing still fails after
## paying, the gold is refunded. The player can never lose gold without getting the machine.
func try_build(machine_id: StringName) -> bool:
	var def: MachineDefinition = data.machines.get(machine_id)
	if def == null:
		return false
	var slot := factory.find_free_slot_for(machine_id)
	if slot == null or not factory.can_place_machine(machine_id, slot.slot_id):
		return false
	if not economy.try_spend(def.cost):
		return false
	if not factory.place_machine(machine_id, slot.slot_id, true):
		economy.add(def.cost, false)
		push_warning("GameController: placing '%s' failed, %d gold refunded." % [machine_id, def.cost])
		return false
	analytics.log_event(StringName("%s_built" % machine_id), {"cost": def.cost})
	_progress_made()
	return true


func has_upgrade(upgrade_id: StringName) -> bool:
	return upgrades_owned.has(upgrade_id)


func is_upgrade_unlocked(upgrade_id: StringName) -> bool:
	var def: UpgradeDefinition = data.upgrades.get(upgrade_id)
	return def != null and (def.required_machine == &"" or factory.has_machine(def.required_machine))


func try_buy_upgrade(upgrade_id: StringName) -> bool:
	var def: UpgradeDefinition = data.upgrades.get(upgrade_id)
	if def == null or has_upgrade(upgrade_id) or not is_upgrade_unlocked(upgrade_id):
		return false
	if not economy.try_spend(def.cost):
		return false
	upgrades_owned.append(upgrade_id)
	_apply_upgrade(def)
	sfx_player.play(&"upgrade")
	if def.effect == &"mine_interval":
		analytics.log_event(&"mine_upgraded", {"upgrade": String(def.id), "cost": def.cost, "mine_interval": factory.mine.interval})
	_progress_made()
	return true


func _apply_upgrade(def: UpgradeDefinition) -> void:
	match def.effect:
		&"mine_interval":
			factory.mine.interval = def.value
		_:
			push_warning("Unknown upgrade effect '%s'" % def.effect)


# --- Save / load --------------------------------------------------------------------------

func build_save_state() -> Dictionary:
	var machines: Array = []
	for slot: BuildSlot in factory.slots.values():
		if not slot.is_empty():
			machines.append({"machine": String(slot.machine.definition.id), "slot": String(slot.slot_id)})
	var upgrades: Array = []
	for id in upgrades_owned:
		upgrades.append(String(id))
	var order := {}
	if orders.definition != null:
		order = {"id": String(orders.definition.id), "progress": orders.progress, "rewarded": orders.rewarded}
	return {
		"gold": economy.gold,
		"machines": machines,
		"upgrades": upgrades,
		"order": order,
		"tutorial_done": tutorial_done,
	}


func save_game() -> void:
	if save_manager.save(build_save_state()):
		_dirty = false


func load_game() -> void:
	var state := save_manager.load_state()
	if state.is_empty():
		return
	new_game = false
	economy.set_gold(int(state.get("gold", data.balance.get_starting_gold())))
	for entry: Variant in state.get("machines", []):
		if entry is Dictionary:
			factory.place_machine(StringName(entry.get("machine", "")), StringName(entry.get("slot", "")), false)
	for id: Variant in state.get("upgrades", []):
		var def: UpgradeDefinition = data.upgrades.get(StringName(str(id)))
		if def != null and not has_upgrade(def.id):
			upgrades_owned.append(def.id)
			_apply_upgrade(def)
	var order: Dictionary = state.get("order", {})
	if orders.definition != null and order.get("id", "") == String(orders.definition.id):
		orders.restore(int(order.get("progress", 0)), bool(order.get("rewarded", false)))
	tutorial_done = bool(state.get("tutorial_done", false))
	_dirty = false


## Deletes the save and restarts the scene (testing helper, exposed in the settings sheet).
func reset_progress() -> void:
	autosave_enabled = false
	analytics.end_session(_session_params({"reason": "reset"}))
	save_manager.delete()
	get_tree().reload_current_scene()


# --- Events -------------------------------------------------------------------------------

func _on_item_sold(resource_id: StringName, _price: int) -> void:
	orders.record_sale(resource_id)


func _on_item_selected(resource_id: StringName) -> void:
	if not _first_selection_logged:
		_first_selection_logged = true
		analytics.log_event(&"first_resource_selected", {"resource": String(resource_id), "tutorial": factory.is_tutorial_active()})


func _on_item_sorted(resource_id: StringName, manual: bool) -> void:
	if not manual:
		return
	if not _first_sort_logged:
		_first_sort_logged = true
		analytics.log_event(&"first_sort_completed", {"resource": String(resource_id), "tutorial": not tutorial_done})
	analytics.log_event(&"sort_success", {"resource": String(resource_id), "manual_sorted": factory.stats.manual_sorted})
	if not tutorial_done:
		tutorial_done = true
		_dirty = true


func _on_sort_failed(resource_id: StringName, bin_id: StringName) -> void:
	analytics.log_event(&"sort_failed", {"resource": String(resource_id), "bin": String(bin_id)})


func _on_item_missed(resource_id: StringName) -> void:
	analytics.log_event(&"resource_missed", {"resource": String(resource_id), "missed_total": factory.stats.sold_unsorted})


func _on_tutorial_finished(by_player: bool) -> void:
	if by_player:
		analytics.log_event(&"tutorial_completed", {"tutorial_duration": snappedf(factory.tutorial_time, 0.01)})


func _on_build_menu_opened(source: String) -> void:
	analytics.log_event(&"build_menu_opened", {"source": source})


func _on_order_completed(reward: int) -> void:
	sfx_player.play(&"order_complete")
	analytics.log_event(&"order_completed", {"order": String(orders.definition.id), "reward": reward})
	_progress_made()


func _on_gold_changed(_gold: int, _change: int) -> void:
	_dirty = true


func _progress_made() -> void:
	progress_changed.emit()
	if autosave_enabled:
		save_game()


func _session_params(extra: Dictionary) -> Dictionary:
	var machines: Array = []
	for slot: BuildSlot in factory.slots.values():
		if not slot.is_empty():
			machines.append(String(slot.machine.definition.id))
	var params := {
		"language": TranslationServer.get_locale(),
		"debug_build": OS.is_debug_build(),
		"sound": settings.sound_enabled,
		"platform": OS.get_name(),
		"balance": String(data.profile_id()),
		"new_game": new_game,
		"machines": machines,
		"upgrades": upgrades_owned.map(func(id: StringName) -> String: return String(id)),
		"mine_interval": factory.mine.interval,
		"manual_sorted": factory.stats.manual_sorted,
		"auto_sorted": factory.stats.auto_sorted,
		"sold": factory.stats.sold,
	}
	params.merge(extra, true)
	return params


## The two-tap input relies on these values (one handled event per finger, see SortingInput).
func _check_input_settings() -> void:
	if not ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true) \
			or ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false):
		push_warning("Input settings changed: SortingInput expects emulate_mouse_from_touch=ON, emulate_touch_from_mouse=OFF.")
