class_name MenuSheet
extends PanelContainer
## The pop-up panel above the bottom bar: Build, Upgrade, Orders and Settings pages made of cards.
## Cards live in a scroll list, so a page grows only up to the free height and then scrolls.
## The sheet is an overlay: its size never affects the factory.

signal sfx(event: StringName)
signal toast_requested(text: String)
signal close_requested

const ICON_COIN := "res://assets/ui/coin.png"
const ICON_ORDER := "res://assets/ui/order.png"
const ICON_CHEST := "res://assets/ui/chest.png"
const ICON_SOUND := "res://assets/ui/buttons/btn_sound.png"
const LANGUAGE_NAMES := {"en": "English", "ru": "Русский"}
## Finger travel that turns a tap on a card into scrolling.
const SCROLL_DEADZONE := 14

var page := HUD.Sheet.NONE
## Tallest allowed list; set by the HUD from the screen size.
var max_list_height := 600.0:
	set(value):
		max_list_height = value
		_fit_list()

var _game: GameController
var _card_updaters: Array[Callable] = []
var _reset_armed := false
var _order_bar_source: ProgressBar
var _card_bar: ProgressBar

@onready var _title: Label = %SheetTitle
@onready var _scroll: ScrollContainer = %CardScroll
@onready var _cards: VBoxContainer = %Cards


func setup(game: GameController, order_bar: ProgressBar) -> void:
	_game = game
	_order_bar_source = order_bar
	_scroll.scroll_deadzone = SCROLL_DEADZONE
	_cards.minimum_size_changed.connect(_fit_list)
	visible = false


func open(new_page: HUD.Sheet) -> void:
	page = new_page
	_reset_armed = false
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.12)
	_scroll.scroll_vertical = 0
	rebuild()


func close() -> void:
	page = HUD.Sheet.NONE
	visible = false


## Recreates the cards (after a purchase, a finished order or a language change), keeping the
## scroll position.
func rebuild() -> void:
	if page == HUD.Sheet.NONE:
		return
	var scrolled := _scroll.scroll_vertical
	for child in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	_card_updaters.clear()
	_card_bar = null
	match page:
		HUD.Sheet.BUILD:
			_title.text = "TITLE_BUILD"
			_build_page()
		HUD.Sheet.UPGRADE:
			_title.text = "TITLE_UPGRADES"
			_upgrade_page()
		HUD.Sheet.ORDERS:
			_title.text = "TITLE_ORDERS"
			_order_page()
		HUD.Sheet.SETTINGS:
			_title.text = "TITLE_SETTINGS"
			_settings_page()
	update_cards()
	if scrolled > 0:
		_scroll.set_deferred(&"scroll_vertical", scrolled)


## Cheap refresh of prices, buttons and counters; runs on every gold change.
func update_cards() -> void:
	for updater in _card_updaters:
		updater.call()


func _process(_delta: float) -> void:
	if visible and _card_bar != null and is_instance_valid(_card_bar):
		_card_bar.max_value = _order_bar_source.max_value
		_card_bar.value = _order_bar_source.value


func _fit_list() -> void:
	if is_node_ready():
		_scroll.custom_minimum_size.y = minf(_cards.get_combined_minimum_size().y, max_list_height)


# --- Pages --------------------------------------------------------------------------------

## Ingot routing, machines of the shown floor, the next floor, then machines of the other floors.
func _build_page() -> void:
	var shown := _game.floors.shown_id
	if _game.floors.all().size() > 1:
		_add_routing_card()
	for def in _game.data.machines_of_floor(shown):
		_add_machine_card(def)
	for floor_def in _game.data.floors_in_order():
		if not _game.floors.is_open(floor_def.id):
			_add_floor_card(floor_def)
	for floor_id in _game.floors.open_ids():
		if floor_id != shown:
			for def in _game.data.machines_of_floor(floor_id):
				_add_machine_card(def)


func _upgrade_page() -> void:
	for def in _game.data.upgrades_by_cost():
		if def.required_machine == &"" or _game.floors.is_open(_game.data.floor_of_machine(def.required_machine)):
			_add_upgrade_card(def)


## The active order, then the next ones, then the finished ones.
func _order_page() -> void:
	var orders := _game.orders
	if not orders.all_done:
		_add_active_order_card(orders.definition)
	for order in orders.get_sequence():
		if not orders.is_completed(order.id) and order != orders.definition:
			_add_order_row(order, tr("ORDER_REWARD") % order.reward, 0.65)
	for order in orders.get_sequence():
		if orders.is_completed(order.id):
			_add_order_row(order, "ORDER_DONE", 1.0)


func _settings_page() -> void:
	var sound := _add_action_card(ICON_SOUND, "SOUND_TITLE", "SOUND_DESC",
			"BTN_ON" if _game.settings.sound_enabled else "BTN_OFF")
	sound.pressed.connect(func() -> void:
		_game.set_sound_enabled(not _game.settings.sound_enabled)
		rebuild())

	var current := TranslationServer.get_locale().substr(0, 2)
	var language := _add_action_card(ICON_ORDER, "LANGUAGE_TITLE", "LANGUAGE_DESC", LANGUAGE_NAMES.get(current, "English"))
	language.pressed.connect(func() -> void:
		var index := GameSettings.LANGUAGES.find(current)
		_game.set_language(GameSettings.LANGUAGES[(index + 1) % GameSettings.LANGUAGES.size()]))

	var export_log := _add_action_card(ICON_CHEST, "EXPORT_TITLE", "EXPORT_DESC", "BTN_COPY")
	export_log.pressed.connect(func() -> void:
		var count := _game.export_playtest_log()
		toast_requested.emit(tr("EXPORT_DONE") % count if count > 0 else tr("EXPORT_EMPTY")))

	var reset := _add_action_card(ICON_CHEST, "RESET_TITLE", "RESET_DESC", "BTN_RESET")
	reset.pressed.connect(func() -> void:
		if _reset_armed:
			_game.reset_progress()
		else:
			_reset_armed = true
			reset.text = "BTN_SURE")


# --- Cards --------------------------------------------------------------------------------

func _add_machine_card(def: MachineDefinition) -> void:
	var row := _make_card(def.texture_path, def.display_name, def.description)
	var icon := row.get_child(0) as TextureRect
	if icon.texture == null:
		icon.texture = Art.color_texture(def.color)
	var button := _add_buy_button(row)
	button.pressed.connect(func() -> void:
		if _game.try_build(def.id):
			_game.floors.show_floor(_game.data.floor_of_machine(def.id))
			close_requested.emit())
	_card_updaters.append(func() -> void:
		_set_price_button(button, def.cost, _game.floors.has_machine(def.id), "BTN_BUILT", false))


func _add_floor_card(def: FloorDefinition) -> void:
	var description := tr(def.description)
	if not _game.is_floor_unlocked(def.id):
		description += _requirement_text(def.required_machine, def.required_upgrade)
	var row := _make_card(def.icon_path, def.display_name, description)
	var button := _add_buy_button(row)
	button.pressed.connect(func() -> void:
		if _game.try_open_floor(def.id):
			close_requested.emit())
	_card_updaters.append(func() -> void:
		_set_price_button(button, def.cost, _game.floors.is_open(def.id), "BTN_OPEN", not _game.is_floor_unlocked(def.id)))


func _add_upgrade_card(def: UpgradeDefinition) -> void:
	var description := tr(def.description)
	if not _game.is_upgrade_unlocked(def.id):
		description += _requirement_text(def.required_machine, def.required_upgrade)
	var row := _make_card(def.icon_path, def.display_name, description)
	var button := _add_buy_button(row)
	button.pressed.connect(func() -> void:
		if _game.try_buy_upgrade(def.id):
			close_requested.emit())
	_card_updaters.append(func() -> void:
		_set_price_button(button, def.cost, _game.has_upgrade(def.id), "BTN_OWNED", not _game.is_upgrade_unlocked(def.id)))


## Sell ingots / send them to the forge, with the buffer level.
func _add_routing_card() -> void:
	var transfer := _game.floors.transfer
	var resource: ResourceDefinition = _game.data.resources.get(transfer.resource_id)
	var row := _make_card(resource.texture_path if resource != null else "", "ROUTING_TITLE", "")
	var description := row.get_child(1).get_child(1) as Label
	var button := _add_plain_button(row, "")
	button.pressed.connect(func() -> void:
		var supply := transfer.mode == ResourceTransfer.Mode.SUPPLY
		_game.set_routing_mode(ResourceTransfer.Mode.SELL if supply else ResourceTransfer.Mode.SUPPLY))
	_card_updaters.append(func() -> void:
		button.text = "ROUTING_SUPPLY" if transfer.mode == ResourceTransfer.Mode.SUPPLY else "ROUTING_SELL"
		description.text = tr("ROUTING_DESC") % [transfer.stored, transfer.capacity])


func _add_active_order_card(order: OrderDefinition) -> void:
	var row := _make_card(ICON_ORDER, order.display_name, order.description)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 18)
	bar.show_percentage = false
	bar.step = 0.001
	bar.max_value = _order_bar_source.max_value
	bar.value = _order_bar_source.value
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	UiSkin.apply_progress(bar)
	row.get_child(1).add_child(bar)
	_card_bar = bar
	var status := _add_status_label(row)
	_card_updaters.append(func() -> void:
		if _game.orders.definition == order:
			status.text = tr("ORDER_PROGRESS") % [_game.orders.progress, order.amount, order.reward])


func _add_order_row(order: OrderDefinition, status_text: String, alpha: float) -> void:
	var row := _make_card(ICON_ORDER, order.display_name, order.description)
	_add_status_label(row).text = status_text
	row.modulate.a = alpha


func _requirement_text(machine_id: StringName, upgrade_id: StringName) -> String:
	var names: Array[String] = []
	var machine: MachineDefinition = _game.data.machines.get(machine_id)
	if machine != null and not _game.floors.has_machine(machine_id):
		names.append(tr(machine.display_name))
	var upgrade: UpgradeDefinition = _game.data.upgrades.get(upgrade_id)
	if upgrade != null and not _game.has_upgrade(upgrade_id):
		names.append(tr(upgrade.display_name))
	return "\n" + tr("REQUIRES") % ", ".join(names)


# --- Building blocks ----------------------------------------------------------------------

## Card = icon | title + description | (caller adds a button or label). Returns the row container.
## Everything passes mouse events up, so a drag that starts on a card scrolls the list.
func _make_card(icon_path: String, title: String, description: String) -> HBoxContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"CardPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(row)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(88, 88)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_PASS
	icon.texture = Art.texture(icon_path)
	row.add_child(icon)

	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.alignment = BoxContainer.ALIGNMENT_CENTER
	text_box.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(text_box)
	for part: Array in [[title, &"CardTitleLabel"], [description, &"SmallLabel"]]:
		var label := Label.new()
		label.text = part[0]
		label.theme_type_variation = part[1]
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_box.add_child(label)

	_cards.add_child(panel)
	return row


func _add_buy_button(row: HBoxContainer) -> Button:
	var button := _add_plain_button(row, "")
	button.custom_minimum_size = Vector2(170, 84)
	button.theme_type_variation = &"BuyButton"
	return button


func _add_plain_button(row: HBoxContainer, text: String) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(190, 76)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.text = text
	button.pressed.connect(func() -> void: sfx.emit(&"click"))
	row.add_child(button)
	return button


func _add_action_card(icon_path: String, title: String, description: String, button_text: String) -> Button:
	return _add_plain_button(_make_card(icon_path, title, description), button_text)


func _add_status_label(row: HBoxContainer) -> Label:
	var label := Label.new()
	label.custom_minimum_size = Vector2(150, 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.theme_type_variation = &"GoldSmallLabel"
	row.add_child(label)
	return label


func _set_price_button(button: Button, cost: int, done: bool, done_text: String, locked: bool) -> void:
	button.icon = null
	button.disabled = true
	if done:
		button.text = done_text
	else:
		# The price stays visible while locked, so the player can plan; the card says what is missing.
		button.icon = Art.texture(ICON_COIN)
		button.text = str(cost) if button.icon != null else tr("GOLD_PRICE") % cost
		button.disabled = locked or not _game.economy.can_afford(cost)
