# Dungeon Factory — instructions for Claude

Commercial hybrid-casual mobile game (sort puzzle + automation tycoon). Godot 4.8 (target 4.7+),
typed GDScript, Android first, portrait 720×1280, one-finger input, 3–20 min sessions.
Game design, art and balance ideas come from the designer (ChatGPT side); code is ours.
Goal: ship and test on real players. Not a tech demo.

## Commands (run from this folder)

- Godot: `C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe`
- Tests (must pass before claiming anything works):
  `godot --headless --path . --script res://tests/run_tests.gd` → prints `ALL TESTS PASSED`, exit 0
  (a script error inside a test counts as a failure; 0.3 tests are in tests/expansion_tests.gd, 0.3.1 in tests/polish_tests.gd)
- Economy bots (stage times, upgrade value): `godot --headless --path . --script res://tools/economy_bots.gd -- --seeds=20 [--balance=v0_3_playtest]` (~20 min)
- Smoke run: `godot --headless --path . --quit-after 600 -- --no-save` (no output = no errors)
- Run args (after `--`): `--no-save`, `--no-analytics`, `--lang=ru`, `--balance=v0_1_original`, `--fake-safe-area=0,60,0,40`
- Perf proxy: `godot --path . --resolution 540x960 --script res://tools/perf_report.gd`
- Android: preset "Android" in export_presets.cfg; build notes + device checklist in docs/ANDROID.md.
  JDK 17 and the SDK are in `C:\Program Files (x86)\Android\`; Godot 4.8 also wants build-tools 36.1.0,
  platforms/android-36, cmdline-tools/latest (see ANDROID.md), which are NOT installed. Never fake these packages.
  Last APK: 0.2.1 debug. The game was never run on a phone.
- Screenshots for visual review: `godot --path . --resolution 540x960 --script res://tools/capture_screens.gd -- <dir>`
- After new/renamed scripts or art: `godot --headless --path . --import` (refreshes class cache + imports)
- Re-cut art sheets from `art_source/` into `assets/`: `godot --headless --path . --script res://tools/slice_assets.gd`

## Architecture rules

- `main.tscn` (GameController) owns plain objects: EconomyManager, OrderManager, SaveManager, GameData, ComboTracker.
  No autoloads. Pass references down, send events up with signals.
- Simulation is fixed-step: `GameController.step(delta)` from `_physics_process` ticks the economy and then
  every open floor (FloorManager). One FactoryController = one floor, opened once, never recreated on switching.
  Hidden floor: only step() runs (process_mode DISABLED: no input, drawing, tweens, particles, sound). Never put economy
  logic in `_process` or tweens. Visual-only motion (tweens, interpolation) may use frame time.
- One path for each economic event: `FactoryController.sell_item()` is the only place items become
  gold (it refuses double sales); `route_to_bin()` is used by both manual and automatic sorting;
  all gold changes go through EconomyManager (int, never negative).
- Types vs instances: ResourceDefinition (data) vs ResourceItem (runtime node with state).
- Data-driven: prices, recipes, machines, upgrades, orders, balance live in `data/**.tres`.
  New resource/machine = new .tres; never hard-code prices in scripts.
- Logic uses ids (bin_id, slot_id, machine id), never node positions.
- Recipe machines have a limit and reservations per input type. Upgrades change fields of one
  machine (`duration`, `bonus_every`, `product_price`), never a shared definition. An item's price is fixed when it is made.
- Ingots move between floors only through ResourceTransfer (buffer 12, overflow is sold). Materials are never
  destroyed: the floor 2 belt holds items at its end instead of selling them.
- Art is optional at runtime: load through `Art.texture(path)` / `Art.draw_sprite()` (null-safe,
  placeholder fallback). Never `preload()` art. Paths, not Texture2D refs, in data files.
- Sounds: emit `sfx(&"event")`; SfxPlayer plays `assets/audio/<event>.ogg|wav|mp3` if present.
- Player texts are keys in `data/i18n/strings.csv` (en + ru, both required). Never translate ids,
  analytics event names or data file names.
- Purchases are atomic: check `can_place_machine` before `try_spend`, refund if placing fails.
- Saves go through SaveManager only (tmp → verify → .bak → replace); never delete the save first.
  What is stored is decided in `scripts/save/game_state.gd`; a format change needs a migration and a test.
- Balance experiments = new BalanceProfile in `data/balance/profiles/`, never edit base numbers for a test.
- Analytics: only `GameController` logs events (`analytics.log_event`); local JSONL, no personal data,
  no SDKs, no network.
- Input: SortingInput handles only the emulated left-button press; keep emulate_mouse_from_touch ON.
- Menu pages are in MenuSheet (scroll list). Rebuild cards only on `progress_changed`; counters go through
  `update_cards()`, so a sale never replaces a button under the finger.
- UI: Control + containers + `scenes/ui/main_theme.tres` (project default theme). HUD reacts to signals.
- The factory area comes from `HUD.play_area()` (screen + safe area + fixed bar heights), never from
  control rects; menus are overlays and must not move or scale the factory.

## Constraints

- Don't build systems "for later" (no multiplayer, ads, IAP, offline income, free building, prestige…
  until the core loop is validated). See docs/ROADMAP.md.
- Keep scripts small and focused; no god-scripts, no deep inheritance, no physics bodies for items.
- Budget Android: GL Compatibility renderer, bounded effects (pooled particles, capped popups).
- Keep docs/ compact and true to the code. Update them when behaviour changes.
- Don't claim tests pass unless you ran them in this session.
