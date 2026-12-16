# Technical Design

Godot 4.8, GL Compatibility renderer, viewport 720×1280, stretch `canvas_items` / `expand`,
portrait. No autoloads.

## Scene tree

```text
Main (Node, GameController)            scenes/main/main.tscn
├─ Factory (Node2D, FactoryController) scenes/factory/factory.tscn
│  ├─ Floor (Sprite2D, tiled)
│  ├─ Conveyor (ConveyorController)    draws belt + feed belts (BeltPainter), moves items
│  ├─ Mine
│  ├─ BinStone / BinIron / BinCrystal (StorageBin, with resource badge)
│  ├─ SmelterSlot / SorterSlot (BuildSlot) → machine scene added as child when built
│  ├─ TradingStation
│  ├─ Items (ResourceItem nodes, created in code)
│  ├─ TutorialGuide (wordless hand pointer for the first sort)
│  ├─ Fx (FxLayer: popups + pooled coin and sparkle particles)
│  ├─ Lift (ResourceLift; hidden until floor 2 is open)
│  └─ SortingInput (two-tap input, selection, duplicate-tap filter)
├─ Floors (Node, FloorManager)         other floors are added here when opened
│  └─ Blacksmith (FactoryController)   scenes/factory/blacksmith.tscn: lift, belt, 2 bins, 3 slots, station
├─ HUD (CanvasLayer)                   scenes/ui/hud.tscn + main_theme.tres (+ UiSkin textures)
└─ Sfx (SfxPlayer)
```

## Responsibilities

| Script | Role |
|---|---|
| `core/game_controller.gd` | builds systems, steps the simulation, atomic purchases (machines, upgrades, floors), routing mode, autosave, analytics events, tutorial start |
| `core/game_data.gd` | loads all `.tres` from `data/` (export-safe), applies the balance profile |
| `core/balance_config.gd` / `balance_profile.gd` | tuning numbers / playtest overrides (gold, costs) |
| `core/playtest_analytics.gd` | local JSONL event log, export text |
| `core/game_settings.gd` | sound and language preferences (`user://settings.cfg`) |
| `core/sfx_player.gd` | 4 voices; one per event, repeats rate-limited, mute |
| `core/art.gd` | null-safe texture loading, placeholder drawing, glow/checker textures |
| `economy/economy_manager.gd` | int gold, can_afford/try_spend/add, `gold_changed`, income/s window |
| `economy/order_manager.gd` | order sequence, six goal types, every reward paid once |
| `economy/combo_tracker.gd` | series of manual sorts and their bonuses |
| `economy/resource_transfer.gd` | Sell / Supply Forge mode and the 12-ingot buffer between floors |
| `save/game_state.gd` | running game ↔ saved dictionary, migration from format 1 |
| `save/save_manager.gd` | versioned JSON save with temp file, backup and recovery |
| `factory/floor_manager.gd` | open floors, which one is shown, steps all of them |
| `factory/factory_controller.gd` | simulation of ONE floor: routing, flights, `sell_item`, machines, picking, tutorial rules |
| `factory/conveyor_controller.gd` | polyline belt, distance-based movement, spacing, checkpoints, `hold_at` |
| `factory/tutorial_guide.gd` | visual only: pointer on the item, then on its bin |
| `machines/processing_machine.gd` | generic recipe machine: limit and reservations per input type, own `duration`, bonus batches, product price, 0..n inputs |
| `machines/automatic_sorter.gd` | Auto Sorter and Auto Feeder: belt checkpoint → `FactoryController.auto_sort` |
| `ui/hud.gd` | top bar, floor buttons, hint, combo, toasts, tabs, safe area, play area |
| `ui/menu_sheet.gd` / `ui/ui_skin.gd` | the four menu pages in a scroll list / optional textures |

## Simulation

- `GameController._physics_process` → `step(delta)` at 60 Hz: economy clock → every open floor
  (source → belt → machines → flights → prune). Results are identical at any render FPS and do not
  depend on which floor is shown (tested: one minute with constant switching = the same gold and swords).
- ResourceItem keeps `sim_position`; `_process` interpolates the node position between physics ticks.
- Item states: `ON_CONVEYOR → ROUTED → (PROCESSING → CONSUMED) | SOLD`. Products of machines are new
  items. Selection lives in SortingInput, not in items.
- Routing = "flight" with an arrival callback: bin → (machine | sell), machine output → station,
  belt end → station (price 1). Machines reserve queue places when an item starts flying to them.

## Floors

- A floor is one FactoryController scene (`data/floors/*.tres`: scene, cost, requirements, machine ids).
  It is created once, when opened or loaded, and never recreated. Switching = `set_shown()`.
- Hidden floor: `visible = false` and `PROCESS_MODE_DISABLED`, so input, drawing, tweens and particles are
  off; sounds and popups are skipped; `clear()` drops effects that were still playing. Only `step()` runs.
- Floor 2 belt: ingots from the buffer and planks from the sawmill enter in turns. Items stop at the belt
  end (`belt_holds_items`) instead of being sold for 1, so leaving the floor never wastes materials. A full
  belt pauses the sawmill; a full buffer makes new ingots go to sale.
- The feeder also sweeps items that already stand past it when it is built.

## Ingot transfer

`_ship_product` asks `ResourceTransfer.try_reserve(id)`: in Supply mode with a free place the ingot flies to
the lift, otherwise it goes to the station at the normal price. Places are reserved at the start of the
flight, so a mode switch in the middle loses nothing. Ingots already in the buffer stay available to the
forge after switching to Sell. Building the forge switches to Supply once; the player can change it in Build.

## Recipe queues

Each input type has its own limit (`MachineDefinition.input_capacity`, default `queue_capacity`) and its own
reservations. Forge: 6 ingots, 3 planks. A material that does not fit is sold raw at its price, so one type
can never block the other. Inputs are consumed when a batch starts. The smelter keeps its queue of 4.

## Upgrade effects

`UpgradeDefinition.effect`, applied in `GameController._apply_upgrade`: `mine_interval`, `machine_duration`,
`bonus_output` (every `value`-th finished batch gives double output) and `product_price` (products of this
machine sell for `value`). They change fields of one machine, never a shared definition.

- **Bonus batches:** `ProcessingMachine.bonus_batches` counts finished batches, no randomness. Buying a level sets
  the counter to 0 and replaces the previous level. The extra ingot is an ordinary item: it goes through the same
  `_ship_product` as the first one (buffer place or sale, order counting).
- **Price:** `ResourceItem.sell_price` is fixed when the item is created. A sword already made keeps its price;
  a batch still in the fire when Forge II is bought comes out at the new price. `sell_item` pays once.

## Purchases are atomic

`GameController.try_build`: `FactoryController.can_place_machine` (slot free, scene set and
instantiable) is checked **before** `EconomyManager.try_spend`. If `place_machine` still fails after
paying (scene root is not a FactoryMachine), the cost is refunded with `add(cost, false)` (not
counted as income) and the call returns false. Upgrades only change data after a successful spend.

## Input

- Project settings: `emulate_mouse_from_touch = true`, `emulate_touch_from_mouse = false` (explicit in
  project.godot; GameController warns if they change).
- SortingInput reacts only to the left-button **press**: a finger = one emulated click; the raw
  `InputEventScreenTouch`, releases and extra fingers are ignored. HUD Controls consume their own taps
  before `_unhandled_input`.
- Extra guard: a press at the same spot (< 24 px) within 60 ms of the previous one is dropped
  (`accept_tap`), against devices/plugins delivering a tap twice. Real double taps are slower.

## Belt drawing

BeltPainter splits the belt tile: only the track (slats) scrolls; rails and end posts are static and drawn
`FRAME_SCALE` (1.5) times bigger. Change that constant to resize the frame; the track width is unaffected.

## Safe area

`HUD.safe_margins(safe_rect, window_rect, viewport_size)` (pure, unit-tested) converts
`DisplayServer.get_display_safe_area()` (screen px) into insets of the stretched canvas, respecting
the window position and clipping to the window. Applied on mobile at start, on resize and on
`NOTIFICATION_APPLICATION_RESUMED`. Desktop check: `-- --fake-safe-area=0,60,0,40` (window px).
The factory area is `HUD.play_area(viewport_size, safe_margins)`: a pure function of the screen and the
fixed bar heights (TOP_BAR_HEIGHT 124, BOTTOM_BAR_HEIGHT 204). It is recomputed only when the
viewport size or safe area changes. TopBar, BottomBar and Sheet are independent children of SafeArea;
the sheet is an overlay above the bottom bar and never changes the factory.
`FactoryController.fit_to_area` fits `content_rect()` (grid plus the trading station) into the area.

Never derive the area from current control rects. Until 0.2.2 it was read on `BottomBar.resized`,
which fired while a VBoxContainer (sheet + bar) was still sorting: after a purchase the bar was
briefly off screen, the factory was fitted to that area and stayed shifted down.

## Save format (v3)

```json
{"version":3,"gold":120,
 "floors":{"open":["mining","blacksmith"],"shown":"blacksmith"},
 "machines":[{"floor":"blacksmith","machine":"forge","slot":"forge_slot",
   "state":{"waiting":{"iron_ingot":3,"wood_plank":1},"working":true,"progress":1.25,"bonus_batches":0}}],
 "upgrades":["mine_speed"],
 "orders":{"completed":["smith_ingots"],"current":"hand_sorting","progress":7,"manual_sorts":7},
 "transfer":{"mode":"supply_forge","stored":4},
 "transit":{"blacksmith":{"belt":[["wood_plank",230.5]],"supply":["wood_plank"]}},
 "tutorial_done":true}
```

Saving in the middle of production:
- a running batch is saved as `working` + `progress`. Its inputs are already consumed and not listed; after
  loading the batch finishes once;
- items flying to a machine or to the buffer count as arrived (their place was reserved);
- items flying to a bin on floor 2 return to the belt;
- not saved: items on the floor 1 belt (as before) and goods in the last 0.6 s of flight to a station.

The bonus counter is restored after the upgrades (which reset it) and clamped below the bonus step.

Loading never adds offline income. Load order: floors → machines → upgrades → machine contents → buffer and
belt → orders → shown floor.

Format 1 (0.1–0.2.2) is migrated on load, from the main file, `.tmp` or `.bak`: machines get `floor: mining`,
a paid order becomes `completed`, an unfinished one keeps its progress, `mine_speed` is Mine II. Format 2
(0.3.0) gets `manual_sorts`: the progress of the hand sorting order if it is active, else 0 (the history was not
saved and is not guessed); bonus counters start at 0. Formats are migrated step by step (1 → 2 → 3). The next save
writes format 3; the old file stays as `.bak` until the save after that. Old builds cannot read format 3.

Write sequence
 (`SaveManager.save`), the existing save is never deleted first:
1. write `savegame.json.tmp`, read it back and compare (fails → tmp removed, old save untouched);
2. if the current save is valid, copy it to `savegame.json.bak` (a damaged file never overwrites a good backup);
3. rename tmp over the save (single replace). Fails → tmp removed, save untouched (restored from .bak if it vanished).

Load order: `savegame.json` → (only if it is missing) a verified `.tmp` → `.bak` → fresh start.
`last_loaded_from` tells which one was used. `delete()` removes all three files.
Saved after purchases/order completion, every 10 s if dirty, on pause / focus out / close.
`-- --no-save` disables saving (and analytics).

## Balance profiles

`data/balance/balance.tres` (BalanceConfig) holds base numbers and `profile` → a BalanceProfile in
`data/balance/profiles/` (starting gold, `costs` by machine/upgrade/floor id,
`prices` by resource id, `upgrades` that replace base ones with the same id, order sequence, combo on/off). GameData duplicates the
overridden definitions, so `.tres` files on disk and in the resource cache never change.
Switch: set `profile` in balance.tres, or run with `-- --balance=v0_1_original`.

## Playtest analytics

`user://analytics/events.jsonl` (rotates to `events.old.jsonl` over 2 MB). One JSON object per
line: `event`, `t` (seconds since session start), `session` (random hex made at launch), `version`
(build), `gold`, `floor` (shown), plus event fields. No device ids, names, accounts, location or network. Events:

| Event | Extra fields |
|---|---|
| session_started | reason (launch/resume), language, debug_build, sound, platform, balance, new_game, machines, upgrades, mine_interval, counters |
| first_resource_selected | resource, tutorial |
| first_sort_completed | resource, tutorial |
| sort_success / sort_failed | resource, manual_sorted / bin (manual sorting only) |
| smelter_built / sorter_built / sawmill_built / forge_built / feeder_built | cost |
| mine_upgraded | upgrade, cost, mine_interval |
| machine_upgraded | upgrade, cost |
| floor_unlocked | opened, cost |
| floor_changed | to |
| routing_mode_changed | mode (sell/supply_forge), source (player/auto), stored |
| sword_produced | swords_total (since the app start) |
| combo_milestone | combo, reward |
| order_completed | order, reward |
| all_orders_completed | orders |
| session_ended | reason (pause/close/back/reset) + same fields as session_started (both include `manual_sorts_game`, manual sorts since the new game) |
| tutorial_completed | tutorial_duration (simulation seconds; only when sorted by hand) |
| resource_missed | resource, missed_total (item reached the end of the belt) |
| build_menu_opened | source (tab/slot) |
| app_paused / app_resumed | — |

"first_*" are per session. Disabled by `-- --no-analytics` or `--no-save`. Each line is flushed as
it is written; `session_ended` can be missing after a forced kill. Export: Settings → Playtest results
(clipboard, newest 200 KB) or `tools/pull_analytics.ps1` (USB, debug builds). See docs/PLAYTEST.md.

## Settings, sound, language

- `GameSettings` keeps `sound_enabled` and `language` apart from the save, so reset does not clear them.
- `SfxPlayer`: VOICE_VOLUME_DB −1 dB; the same event restarts its own voice and is dropped if it
  repeats within 80 ms (sell 120 ms, sort_error 150 ms); different events play together. A test checks
  that the four loudest files together stay below 0 dBFS.
- Texts: `data/i18n/strings.csv` (keys,en,ru) → Godot Translation resources; fallback `en`. Data files
  hold keys in display_name / description / short_label; ids stay untranslated. Controls translate
  automatically; composed and custom-drawn texts use `tr()` and refresh on
  `NOTIFICATION_TRANSLATION_CHANGED`. Check: `-- --lang=ru`. Re-import after editing the CSV.
- Android Back (`quit_on_go_back=false`): closes the open sheet, otherwise saves and quits.

## Extending

- Resource: `data/resources/x.tres` (+ `assets/resources/x.png`, marker `assets/ui/markers/x.png`),
  weight in `balance.tres`.
- Machine with a recipe: `data/recipes/*.tres` + `data/machines/*.tres` (scene = processing_machine.tscn)
  + its id in the floor's `machine_ids` + a BuildSlot in the floor scene whose `machine_id` matches. Feeding bins use `output_slot_id`.
- Order: `data/orders/*.tres` (goal, target_id, amount, reward) + its id in `order_sequence`.
- Upgrade: `data/upgrades/*.tres` (see "Upgrade effects"; `required_upgrade` for levels).
- Analytics: `game.analytics.log_event(&"name", {...})` from GameController only.

## Tests

`tests/run_tests.gd` (core, 45 tests) + `tests/expansion_tests.gd` (0.3, 28) + `tests/polish_tests.gd` (0.3.1, 16):
89 tests, 3101 checks.
A script error inside a test fails the suite. Core: data, balance profiles, economy, belt, sorting, input,
tutorial, atomic build, save safety, safe area, texts inside frames, analytics, sound, translations, the
0.2.2 layout regression on six screen sizes. 0.3: numbers from the brief, per-type queues and reservations,
no blocking, upgrades leave recipes untouched, floor conditions, switching without duplicates, hidden floor
(no input, sound, particles), sawmill rate, manual and automatic forge, transfer modes and overflow, 40 ingots
tracked through mode switches, combo, order sequence, orders reached early, save round trip, 25 saves in the
middle of production, migration from 0.2.1, new events, layout and scrolling, the whole content to the end. 0.3.1: both balance profiles,
bonus batches (sequence, full buffer, mode switches, restarts), sword price before/after Forge II, manual sort
counter, migration of two saves written by the real 0.3.0 build (`tests/fixtures/`), goal hints, floor tip on six
screens in both languages, new art.

`tools/economy_bots.gd` measures stage times, whether an early upgrade pays off within the content, income, how busy
each machine is and the value of each upgrade; results are in GAME_DESIGN.md. Old balance on the same code:
`--balance=v0_3_playtest`.

## Known limitations

- Default font only.
- Sound levels were checked numerically, not by ear on a phone speaker.
- Safe area / pause / performance were checked on desktop only; device checks are in docs/ANDROID.md.
- Goods in the last 0.6 s of flight to a station are not saved, so quitting at that moment can lose one sale.
