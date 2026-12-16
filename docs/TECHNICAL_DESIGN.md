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
│  └─ SortingInput (two-tap input, selection, duplicate-tap filter)
├─ HUD (CanvasLayer)                   scenes/ui/hud.tscn + main_theme.tres (+ UiSkin textures)
└─ Sfx (SfxPlayer)
```

## Responsibilities

| Script | Role |
|---|---|
| `core/game_controller.gd` | builds systems, atomic purchases, upgrades, save/load, autosave, analytics events, tutorial start |
| `core/game_data.gd` | loads all `.tres` from `data/` (export-safe), applies the balance profile |
| `core/balance_config.gd` / `balance_profile.gd` | tuning numbers / playtest overrides (gold, costs) |
| `core/playtest_analytics.gd` | local JSONL event log, export text |
| `core/game_settings.gd` | sound and language preferences (`user://settings.cfg`) |
| `core/sfx_player.gd` | 4 voices; one per event, repeats rate-limited, mute |
| `core/art.gd` | null-safe texture loading, placeholder drawing, glow/checker textures |
| `economy/economy_manager.gd` | int gold, can_afford/try_spend/add, `gold_changed`, income/s window |
| `economy/order_manager.gd` | order progress, reward paid once |
| `save/save_manager.gd` | versioned JSON save with temp file, backup and recovery |
| `factory/factory_controller.gd` | fixed-step simulation, routing, flights, `sell_item`, machines, picking, tutorial rules |
| `factory/conveyor_controller.gd` | polyline belt, distance-based movement, spacing, checkpoints, `hold_at` |
| `factory/tutorial_guide.gd` | visual only: pointer on the item, then on its bin |
| `machines/processing_machine.gd` | generic recipe machine (queue, reserve, multi-input) |
| `machines/automatic_sorter.gd` | belt checkpoint → `FactoryController.auto_sort` |
| `ui/hud.gd` / `ui/ui_skin.gd` | top bar, hint, toast, sheets, safe area, play area / optional textures |

## Simulation

- `FactoryController._physics_process` → `step(delta)` at 60 Hz: economy clock → mine → belt →
  machines → flights → prune. Results are identical at any render FPS.
- ResourceItem keeps `sim_position`; `_process` interpolates the node position between physics ticks.
- Item states: `ON_CONVEYOR → ROUTED → (PROCESSING → CONSUMED) | SOLD`. Products of machines are new
  items. Selection lives in SortingInput, not in items.
- Routing = "flight" with an arrival callback: bin → (machine | sell), machine output → station,
  belt end → station (price 1). Machines reserve queue places when an item starts flying to them.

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

## Save format (v1)

```json
{"version":1,"gold":120,"machines":[{"machine":"smelter","slot":"smelter_slot"}],
 "upgrades":["mine_speed"],"order":{"id":"smith_ingots","progress":2,"rewarded":false},
 "tutorial_done":true}
```

Write sequence (`SaveManager.save`), the existing save is never deleted first:
1. write `savegame.json.tmp`, read it back and compare (fails → tmp removed, old save untouched);
2. if the current save is valid, copy it to `savegame.json.bak` (a damaged file never overwrites a good backup);
3. rename tmp over the save (single replace). Fails → tmp removed, save untouched (restored from .bak if it vanished).

Load order: `savegame.json` → (only if it is missing) a verified `.tmp` → `.bak` → fresh start.
`last_loaded_from` tells which one was used. `delete()` removes all three files.
Saved after purchases/order completion, every 10 s if dirty, on pause / focus out / close.
Items on the belt are not saved. `-- --no-save` disables saving (and analytics).

## Balance profiles

`data/balance/balance.tres` (BalanceConfig) holds base numbers and `profile` → a BalanceProfile in
`data/balance/profiles/` (starting gold + `costs` by machine/upgrade id). GameData duplicates the
overridden definitions, so `.tres` files on disk and in the resource cache never change.
Switch: set `profile` in balance.tres, or run with `-- --balance=v0_1_original`.

## Playtest analytics

`user://analytics/events.jsonl` (rotates to `events.old.jsonl` over 2 MB). One JSON object per
line: `event`, `t` (seconds since session start), `session` (random hex made at launch), `version`
(build), `gold`, plus event fields. No device ids, names, accounts, location or network. Events:

| Event | Extra fields |
|---|---|
| session_started | reason (launch/resume), language, debug_build, sound, platform, balance, new_game, machines, upgrades, mine_interval, counters |
| first_resource_selected | resource, tutorial |
| first_sort_completed | resource, tutorial |
| sort_success / sort_failed | resource, manual_sorted / bin (manual sorting only) |
| smelter_built / sorter_built | cost |
| mine_upgraded | upgrade, cost, mine_interval |
| order_completed | order, reward |
| session_ended | reason (pause/close/back/reset) + same fields as session_started |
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
  + a BuildSlot in factory.tscn whose `machine_id` matches. Feeding bins use `output_slot_id`.
- Analytics: `game.analytics.log_event(&"name", {...})` from GameController only.

## Tests

`tests/run_tests.gd` (43 tests, 686 checks): data, active and rollback balance profiles, economy,
spawn timing, blocked exit, spacing, manual sort, two-tap input, touch de-duplication, unsorted price,
double-sale guard, tutorial, smelter + queue overflow, atomic build (missing scene, wrong scene
refund, occupied slot), HUD text inside its frames, smelter aligned with its bin, multi-input recipe, sorter price, automation over 90 s, upgrade, order once,
save/load, save never lost (write/rename failure, damaged file, crash leftover), game restore from
backup, reset, safe-area math, analytics log (no personal fields), sound mixing and setting, translations
(completeness, choice, switching, fit in both languages on every sheet), order bar, tutorial pointer
(taps pass through), device events, log export, Back button, placeholder art.

## Known limitations

- Multi-input machines share one queue; a queue full of one input could block (fix with the forge).
- Default font only. Settings has four cards and no scroll: a fifth would need one.
- Sound levels were checked numerically, not by ear on a phone speaker.
- Safe area / pause / performance were checked on desktop only; device checks are in docs/ANDROID.md.
