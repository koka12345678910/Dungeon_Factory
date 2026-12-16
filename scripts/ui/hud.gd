class_name HUD
extends CanvasLayer
## Top bar (gold, income, order), onboarding hint, toast, and the Build / Upgrade / Orders / Settings
## sheets. Reads game state through GameController and updates only from signals.
## Texts are translation keys (data/i18n/strings.csv); composed ones use tr() and are rebuilt on
## NOTIFICATION_TRANSLATION_CHANGED.

signal play_area_changed(area: Rect2)
signal sfx(event: StringName)
## The player opened the Build sheet; `source` = "tab" or "slot".
signal build_menu_opened(source: String)

enum Sheet { NONE, BUILD, UPGRADE, ORDERS, SETTINGS }

const ICON_COIN := "res://assets/ui/coin.png"
const ICON_BUILD := "res://assets/ui/hammer.png"
const ICON_UPGRADE := "res://assets/ui/upgrade.png"
const ICON_ORDER := "res://assets/ui/order.png"
const ICON_SETTINGS := "res://assets/ui/gear.png"
const ICON_SOUND := "res://assets/ui/buttons/btn_sound.png"
const ICON_CHEST := "res://assets/ui/chest.png"
## Layout in viewport units. The bars have fixed heights, so the factory area depends only on the
## screen and its safe margins, never on what the menus or buttons currently show.
const EDGE := 12.0
const TOP_BAR_HEIGHT := 124.0
const BOTTOM_BAR_HEIGHT := 204.0
## Vertical room kept free under the top bar for the hint text.
const HINT_SPACE := 70.0
## Gap between the bottom bar and the factory area / the sheet.
const PLAY_GAP := 8.0
const SHEET_GAP := 10.0
const LANGUAGE_NAMES := {"en": "English", "ru": "Русский"}
const ORDER_FILL_TIME := 0.35

## Simulated notch and gesture bar (left, top, right, bottom in window pixels) for desktop testing.
var fake_safe_insets := Vector4.ZERO

var _game: GameController
var _margins := Vector4.ZERO
var _sheet := Sheet.NONE
var _card_updaters: Array[Callable] = []
var _income_timer := 0.0
var _reset_armed := false
var _coin_tween: Tween
var _toast_tween: Tween
var _toast_burst: CPUParticles2D
var _bar_tween: Tween
var _card_bar: ProgressBar

@onready var _safe_area: Control = $SafeArea
@onready var _top_bar: Control = %TopBar
@onready var _coin_icon: TextureRect = %CoinIcon
@onready var _gold_label: Label = %GoldLabel
@onready var _income_label: Label = %IncomeLabel
@onready var _order_label: Label = %OrderLabel
@onready var _order_bar: ProgressBar = %OrderBar
@onready var _menu_button: Button = %MenuButton
@onready var _hint_label: Label = %HintLabel
@onready var _toast: Control = %Toast
@onready var _toast_label: Label = %ToastLabel
@onready var _sheet_panel: Control = %Sheet
@onready var _sheet_title: Label = %SheetTitle
@onready var _close_button: Button = %CloseButton
@onready var _cards: VBoxContainer = %Cards
@onready var _bottom_bar: Control = %BottomBar
@onready var _build_tab: Button = %BuildTab
@onready var _upgrade_tab: Button = %UpgradeTab
@onready var _orders_tab: Button = %OrdersTab


func setup(game: GameController) -> void:
	_game = game
	game.economy.gold_changed.connect(_on_gold_changed)
	game.orders.progress_changed.connect(func(_progress: int, _target: int) -> void: _refresh())
	game.orders.completed.connect(_on_order_completed)
	game.progress_changed.connect(_refresh)
	game.factory.build_slot_tapped.connect(func(_slot_id: StringName) -> void:
		open_sheet(Sheet.BUILD)
		build_menu_opened.emit("slot"))
	game.factory.field_tapped.connect(_on_field_tapped)
	game.factory.item_sorted.connect(func(_id: StringName, _manual: bool) -> void: _update_hint())
	game.factory.tutorial_finished.connect(func(_by_player: bool) -> void: _update_hint())

	_build_tab.pressed.connect(_on_tab_pressed.bind(Sheet.BUILD))
	_upgrade_tab.pressed.connect(_on_tab_pressed.bind(Sheet.UPGRADE))
	_orders_tab.pressed.connect(_on_tab_pressed.bind(Sheet.ORDERS))
	_menu_button.pressed.connect(_on_tab_pressed.bind(Sheet.SETTINGS))
	_close_button.pressed.connect(close_sheet)
	get_viewport().size_changed.connect(_on_viewport_resized)

	_toast_burst = FxLayer.make_coin_emitter(16)
	add_child(_toast_burst)
	move_child(_toast_burst, 0)  # behind the toast, so coins never cover its text
	_apply_icons()
	_layout_panels()
	if fake_safe_insets == Vector4.ZERO:
		fake_safe_insets = _fake_safe_insets()
	_order_bar.step = 0.001
	if game.orders.definition != null:
		_order_bar.max_value = game.orders.get_target()
		_order_bar.value = game.orders.progress
	_gold_label.text = str(game.economy.gold)
	_sheet_panel.visible = false
	_toast.visible = false
	_refresh()
	_on_viewport_resized()


func _notification(what: int) -> void:
	if _game == null:
		return
	if what == NOTIFICATION_APPLICATION_RESUMED:
		_on_viewport_resized()
	elif what == NOTIFICATION_TRANSLATION_CHANGED:
		_income_timer = 0.0
		_refresh()


func open_sheet(sheet: Sheet) -> void:
	_sheet = sheet
	_reset_armed = false
	_sheet_panel.visible = true
	_sheet_panel.modulate.a = 0.0
	create_tween().tween_property(_sheet_panel, "modulate:a", 1.0, 0.12)
	_rebuild_cards()
	_sync_tabs()


func is_sheet_open() -> bool:
	return _sheet != Sheet.NONE


func close_sheet() -> void:
	_sheet = Sheet.NONE
	_sheet_panel.visible = false
	_sync_tabs()


func _process(delta: float) -> void:
	if _game == null:
		return
	if _card_bar != null and is_instance_valid(_card_bar):
		_card_bar.value = _order_bar.value
	_income_timer -= delta
	if _income_timer <= 0.0:
		_income_timer = 0.5
		_income_label.text = tr("INCOME") % _game.economy.get_income_per_second()


# --- Layout -------------------------------------------------------------------------------

## The permanent bars and the sheet are placed independently: opening or filling the sheet can
## never move the bottom bar or change the factory area.
func _layout_panels() -> void:
	_top_bar.custom_minimum_size.y = TOP_BAR_HEIGHT
	_top_bar.offset_top = EDGE
	_top_bar.offset_bottom = EDGE + TOP_BAR_HEIGHT
	_bottom_bar.custom_minimum_size.y = BOTTOM_BAR_HEIGHT
	_bottom_bar.offset_top = -EDGE - BOTTOM_BAR_HEIGHT
	_bottom_bar.offset_bottom = -EDGE
	_sheet_panel.offset_bottom = -EDGE - BOTTOM_BAR_HEIGHT - SHEET_GAP
	_sheet_panel.offset_top = _sheet_panel.offset_bottom
	_hint_label.offset_top = EDGE + TOP_BAR_HEIGHT + 4.0
	_hint_label.offset_bottom = _hint_label.offset_top + HINT_SPACE - 8.0


## Only a new screen size or safe area moves the factory area.
func _on_viewport_resized() -> void:
	_apply_safe_area()
	_emit_play_area()


## Keeps the HUD away from notches and gesture bars on phones. On desktop it does nothing unless
## the game runs with `-- --fake-safe-area=left,top,right,bottom` (window pixels) for testing.
func _apply_safe_area() -> void:
	var window := Rect2(Vector2(DisplayServer.window_get_position()), Vector2(DisplayServer.window_get_size()))
	var safe := Rect2()
	var fake := fake_safe_insets
	if fake != Vector4.ZERO:
		safe = Rect2(window.position + Vector2(fake.x, fake.y), window.size - Vector2(fake.x + fake.z, fake.y + fake.w))
	elif OS.has_feature("mobile"):
		safe = Rect2(DisplayServer.get_display_safe_area())
	_margins = safe_margins(safe, window, get_viewport().get_visible_rect().size)
	_safe_area.offset_left = _margins.x
	_safe_area.offset_top = _margins.y
	_safe_area.offset_right = -_margins.z
	_safe_area.offset_bottom = -_margins.w


## Insets (left, top, right, bottom) in viewport units that keep the UI inside `safe_rect`.
## Both rects are in screen pixels; the viewport is the stretched canvas (720 wide here).
## Pure function so it can be unit-tested with any notch layout.
static func safe_margins(safe_rect: Rect2, window_rect: Rect2, viewport_size: Vector2) -> Vector4:
	if window_rect.size.x <= 0.0 or window_rect.size.y <= 0.0 or safe_rect.size.x <= 0.0 or safe_rect.size.y <= 0.0:
		return Vector4.ZERO
	var safe := safe_rect.intersection(window_rect)
	if safe.size.x <= 0.0 or safe.size.y <= 0.0:
		return Vector4.ZERO
	var k := viewport_size / window_rect.size
	return Vector4((safe.position.x - window_rect.position.x) * k.x, (safe.position.y - window_rect.position.y) * k.y,
			(window_rect.end.x - safe.end.x) * k.x, (window_rect.end.y - safe.end.y) * k.y)


static func _fake_safe_insets() -> Vector4:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fake-safe-area="):
			var parts := arg.get_slice("=", 1).split(",")
			if parts.size() == 4:
				return Vector4(parts[0].to_float(), parts[1].to_float(), parts[2].to_float(), parts[3].to_float())
	return Vector4.ZERO


## The free space between the top bar (+ hint) and the bottom bar, for the factory field.
## Computed from constants, not from current control rects, which are wrong while containers
## are still sorting.
static func play_area(viewport_size: Vector2, margins: Vector4) -> Rect2:
	var top := margins.y + EDGE + TOP_BAR_HEIGHT + HINT_SPACE
	var bottom := viewport_size.y - margins.w - EDGE - BOTTOM_BAR_HEIGHT - PLAY_GAP
	return Rect2(margins.x, top, viewport_size.x - margins.x - margins.z, maxf(bottom - top, 100.0))


func _emit_play_area() -> void:
	play_area_changed.emit(play_area(get_viewport().get_visible_rect().size, _margins))


func _apply_icons() -> void:
	_coin_icon.texture = Art.texture(ICON_COIN)
	_coin_icon.pivot_offset = _coin_icon.custom_minimum_size * 0.5
	_build_tab.icon = Art.texture(ICON_BUILD)
	_upgrade_tab.icon = Art.texture(ICON_UPGRADE)
	_orders_tab.icon = Art.texture(ICON_ORDER)
	_menu_button.icon = Art.texture(ICON_SETTINGS)
	if _menu_button.icon == null:
		_menu_button.text = "..."
	_apply_skin()


## Textured panels and buttons from the UI art pack, when present (see UiSkin).
func _apply_skin() -> void:
	UiSkin.apply_panel(_top_bar, UiSkin.BAR_PANEL, 56.0, UiSkin.BAR_PADDING, 42.0)
	UiSkin.apply_panel(_bottom_bar, UiSkin.BAR_PANEL, 56.0, UiSkin.BAR_PADDING, 42.0)
	for pair: Array in [[_build_tab, &"build"], [_upgrade_tab, &"upgrade"], [_orders_tab, &"orders"]]:
		var art := UiSkin.tab_texture(pair[1])
		if art != null:
			(pair[0] as Button).icon = art
			(pair[0] as Button).add_theme_constant_override(&"icon_max_width", 64)
	if UiSkin.apply_art_button(_menu_button, UiSkin.BUTTON_SETTINGS):
		_menu_button.custom_minimum_size = Vector2(60, 60)
	if UiSkin.apply_art_button(_close_button, UiSkin.BUTTON_CLOSE):
		_close_button.custom_minimum_size = Vector2(72, 72)
	for control: Control in [_sheet_panel, _toast]:
		UiSkin.apply_panel(control, UiSkin.MENU_PANEL, UiSkin.MENU_MARGIN, UiSkin.MENU_PADDING)
	UiSkin.apply_progress(_order_bar)


# --- Updates ------------------------------------------------------------------------------

func _refresh() -> void:
	if _game == null:
		return
	var order := _game.orders
	if order.definition != null:
		_order_bar.max_value = order.get_target()
		_fill_order_bar(order.progress)
		_order_label.text = tr("ORDER_DONE_SHORT") if order.rewarded \
				else "%s %d/%d" % [tr(order.definition.short_label), order.progress, order.get_target()]
	if _sheet != Sheet.NONE:
		_rebuild_cards()
	_update_badges()
	_update_hint()


## The bar slides to its new value instead of jumping.
func _fill_order_bar(target: float) -> void:
	if _bar_tween != null:
		_bar_tween.kill()
	if is_equal_approx(_order_bar.value, target):
		return
	_bar_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_bar_tween.tween_property(_order_bar, "value", target, ORDER_FILL_TIME)


func _on_gold_changed(gold: int, change: int) -> void:
	_gold_label.text = str(gold)
	if change > 0:
		if _coin_tween != null:
			_coin_tween.kill()
		_coin_icon.scale = Vector2(1.25, 1.25)
		_coin_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_coin_tween.tween_property(_coin_icon, "scale", Vector2.ONE, 0.2)
	_update_cards()
	_update_badges()
	_update_hint()


func _update_badges() -> void:
	var build_ready := false
	for def in _game.data.machines_by_cost():
		build_ready = build_ready or _game.can_build(def.id)
	var upgrade_ready := false
	for def: UpgradeDefinition in _game.data.upgrades.values():
		upgrade_ready = upgrade_ready or (_game.is_upgrade_unlocked(def.id) and not _game.has_upgrade(def.id) \
				and _game.economy.can_afford(def.cost))
	_build_tab.theme_type_variation = &"TabButtonAlert" if build_ready else &"TabButton"
	var build_art := UiSkin.tab_texture(&"build_alert" if build_ready else &"build")
	if build_art != null:
		_build_tab.icon = build_art
	_upgrade_tab.theme_type_variation = &"TabButtonAlert" if upgrade_ready else &"TabButton"


## One short line, only when there is something to do right now. The first sort is taught by the
## wordless TutorialGuide, so no text is shown while it runs.
func _update_hint() -> void:
	var text := ""
	var factory := _game.factory
	var gold := _game.economy.gold
	if not factory.is_tutorial_active():
		for def in _game.data.machines_by_cost():
			if text.is_empty() and _game.can_build(def.id):
				text = tr("HINT_BUILD") % tr(def.display_name)
		for def: UpgradeDefinition in _game.data.upgrades.values():
			if text.is_empty() and _game.is_upgrade_unlocked(def.id) and not _game.has_upgrade(def.id) and gold >= def.cost:
				text = tr("HINT_UPGRADE") % tr(def.display_name)
	_hint_label.text = text
	_hint_label.visible = not text.is_empty()


func _on_order_completed(reward: int) -> void:
	_show_toast(tr("TOAST_ORDER") % reward)


func _show_toast(text: String) -> void:
	_toast_label.text = text
	_toast.visible = true
	_toast.pivot_offset = _toast.size * 0.5
	_toast.scale = Vector2(0.5, 0.5)
	_toast.modulate.a = 1.0
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_interval(1.8)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)
	_toast_tween.tween_callback(func() -> void: _toast.visible = false)
	_toast_burst.position = _toast.get_global_rect().get_center()
	_toast_burst.restart()


# --- Sheets and cards ---------------------------------------------------------------------

func _on_tab_pressed(sheet: Sheet) -> void:
	sfx.emit(&"click")
	if _sheet == sheet:
		close_sheet()
	else:
		open_sheet(sheet)
		if sheet == Sheet.BUILD:
			build_menu_opened.emit("tab")


func _on_field_tapped() -> void:
	if _sheet != Sheet.NONE:
		close_sheet()


func _sync_tabs() -> void:
	_build_tab.set_pressed_no_signal(_sheet == Sheet.BUILD)
	_upgrade_tab.set_pressed_no_signal(_sheet == Sheet.UPGRADE)
	_orders_tab.set_pressed_no_signal(_sheet == Sheet.ORDERS)


func _rebuild_cards() -> void:
	for child in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	_card_updaters.clear()
	_card_bar = null
	match _sheet:
		Sheet.BUILD:
			_sheet_title.text = "TITLE_BUILD"
			for def in _game.data.machines_by_cost():
				_add_machine_card(def)
		Sheet.UPGRADE:
			_sheet_title.text = "TITLE_UPGRADES"
			for def: UpgradeDefinition in _game.data.upgrades.values():
				_add_upgrade_card(def)
		Sheet.ORDERS:
			_sheet_title.text = "TITLE_ORDERS"
			_add_order_card()
		Sheet.SETTINGS:
			_sheet_title.text = "TITLE_SETTINGS"
			_add_sound_card()
			_add_language_card()
			_add_export_card()
			_add_reset_card()
	_update_cards()


func _update_cards() -> void:
	for updater in _card_updaters:
		updater.call()


func _add_machine_card(def: MachineDefinition) -> void:
	var row := _make_card(def.texture_path, def.display_name, def.description)
	var button := _add_buy_button(row)
	button.pressed.connect(func() -> void:
		if _game.try_build(def.id):
			close_sheet())
	_card_updaters.append(func() -> void:
		var built := _game.factory.has_machine(def.id)
		_set_price_button(button, def.cost, built, "BTN_BUILT", false))


func _add_upgrade_card(def: UpgradeDefinition) -> void:
	var description := tr(def.description)
	var unlocked := _game.is_upgrade_unlocked(def.id)
	if not unlocked:
		var required: MachineDefinition = _game.data.machines.get(def.required_machine)
		description += "\n" + tr("REQUIRES") % (tr(required.display_name) if required else String(def.required_machine))
	var row := _make_card(def.icon_path, def.display_name, description)
	var button := _add_buy_button(row)
	button.pressed.connect(func() -> void:
		if _game.try_buy_upgrade(def.id):
			close_sheet())
	_card_updaters.append(func() -> void:
		_set_price_button(button, def.cost, _game.has_upgrade(def.id), "BTN_OWNED", not _game.is_upgrade_unlocked(def.id)))


func _add_order_card() -> void:
	var order := _game.orders
	if order.definition == null:
		return
	var row := _make_card(ICON_ORDER, order.definition.display_name, order.definition.description)
	var text_box := row.get_child(1) as VBoxContainer
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 18)
	bar.show_percentage = false
	bar.step = 0.001
	bar.max_value = order.get_target()
	bar.value = _order_bar.value
	UiSkin.apply_progress(bar)
	text_box.add_child(bar)
	_card_bar = bar
	var reward := Label.new()
	reward.custom_minimum_size = Vector2(150, 0)
	reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reward.theme_type_variation = &"GoldSmallLabel"
	row.add_child(reward)
	_card_updaters.append(func() -> void:
		reward.text = tr("ORDER_DONE") if order.rewarded else tr("ORDER_PROGRESS") % [order.progress, order.get_target(), order.definition.reward])


## Card with a plain (not price) button on the right.
func _add_action_card(icon_path: String, title: String, description: String, button_text: String) -> Button:
	var row := _make_card(icon_path, title, description)
	var button := Button.new()
	button.custom_minimum_size = Vector2(190, 76)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.text = button_text
	button.pressed.connect(func() -> void: sfx.emit(&"click"))
	row.add_child(button)
	return button


func _add_sound_card() -> void:
	var on := _game.settings.sound_enabled
	var button := _add_action_card(ICON_SOUND, "SOUND_TITLE", "SOUND_DESC", "BTN_ON" if on else "BTN_OFF")
	button.pressed.connect(func() -> void:
		_game.set_sound_enabled(not _game.settings.sound_enabled)
		_rebuild_cards())


func _add_language_card() -> void:
	var current := TranslationServer.get_locale().substr(0, 2)
	var button := _add_action_card(ICON_ORDER, "LANGUAGE_TITLE", "LANGUAGE_DESC", LANGUAGE_NAMES.get(current, "English"))
	button.pressed.connect(func() -> void:
		var index := GameSettings.LANGUAGES.find(current)
		_game.set_language(GameSettings.LANGUAGES[(index + 1) % GameSettings.LANGUAGES.size()]))


func _add_export_card() -> void:
	var button := _add_action_card(ICON_CHEST, "EXPORT_TITLE", "EXPORT_DESC", "BTN_COPY")
	button.pressed.connect(func() -> void:
		var count := _game.export_playtest_log()
		_show_toast(tr("EXPORT_DONE") % count if count > 0 else tr("EXPORT_EMPTY")))


func _add_reset_card() -> void:
	var button := _add_action_card(ICON_CHEST, "RESET_TITLE", "RESET_DESC", "BTN_RESET")
	button.pressed.connect(func() -> void:
		if _reset_armed:
			_game.reset_progress()
		else:
			_reset_armed = true
			button.text = "BTN_SURE")


## Card = icon | title + description | (caller adds a button). Returns the row container.
func _make_card(icon_path: String, title: String, description: String) -> HBoxContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"CardPanel"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(88, 88)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.texture = Art.texture(icon_path)
	row.add_child(icon)

	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(text_box)
	var title_label := Label.new()
	title_label.text = title
	title_label.theme_type_variation = &"CardTitleLabel"
	text_box.add_child(title_label)
	var description_label := Label.new()
	description_label.text = description
	description_label.theme_type_variation = &"SmallLabel"
	description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_box.add_child(description_label)

	_cards.add_child(panel)
	return row


func _add_buy_button(row: HBoxContainer) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(170, 84)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.theme_type_variation = &"BuyButton"
	button.pressed.connect(func() -> void: sfx.emit(&"click"))
	row.add_child(button)
	return button


func _set_price_button(button: Button, cost: int, done: bool, done_text: String, locked: bool) -> void:
	if done:
		button.text = done_text
		button.icon = null
		button.disabled = true
	elif locked:
		button.text = "BTN_LOCKED"
		button.icon = null
		button.disabled = true
	else:
		button.icon = Art.texture(ICON_COIN)
		button.text = str(cost) if button.icon != null else tr("GOLD_PRICE") % cost
		button.disabled = not _game.economy.can_afford(cost)
