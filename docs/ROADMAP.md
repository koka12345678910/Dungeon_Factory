# Roadmap

## 0.1 Playable Prototype — done (2026-12-14)

Mine, belt, two-tap sorting, selling, Smelter, Auto Sorter, mine upgrade, one order, game feel,
save/reset, HUD with safe area, placeholder fallback, headless tests.

## 0.2 Playtest readiness — code done (2026-12-14), device steps open

Done: crash-safe save with backup recovery, atomic purchases, touch de-duplication, testable safe area,
resource badges on bins, stronger selection, wordless first-sort tutorial with a fixed first resource,
switchable balance profiles (playtest 60/80/250/150), art pack 2 (belt tile, UI panels/buttons,
progress bars, markers, sparkles, icon, splash), local JSONL analytics, Android export preset.

Open (needs phones and people):
- Run the device checklist (docs/ANDROID.md) on 2–3 budget phones. Never run on a phone yet.
- Install build-tools 36.1.0, platforms/android-36, cmdline-tools/latest for normal editor exports.
- First playtests → read the logs → balance decision.

## 0.2.1 Final polish — done (2026-12-16), phone testing open

Done: sounds with a saved on/off switch, hand pointer, textured order bar, dark panel, English/Russian,
new analytics events with build version, log export (button + script), Android Back, debug APK,
playtest guide (docs/PLAYTEST.md).

## 0.2.2 Layout hotfix — done (2026-12-16)

The factory no longer moves after purchases; the trading station stays above the bottom bar;
regression tests cover six screen sizes.

## 0.3 Production Expansion — code done (2026-12-16), phone testing open

Done: second floor (Blacksmith Workshop), sawmill + forge + feeder, ingot transfer with a 12-place buffer,
per-type recipe queues, 11 orders in sequence, six upgrades, manual combo, save format 2 with migration,
floor buttons, scrolling menus, economy bots, new analytics events. EN/RU.

Open:
- APK: needs the real SDK packages (ANDROID.md). Then the device checklist on 2–3 phones.
- Playtests, then decide about the next step.

## 0.3.1 Economy & Visual Polish — code done (2026-12-16), phone testing open

Done: profile `v0_3_1_playtest` (sword 50 G, bonus ingots, Forge II price, cheaper Sawmill II), manual sorts counted
from the start of the game, save format 3 with migration, goal line, visible prices and conditions, first-visit tip,
all six floor 2 assets, bots with bottleneck and payback reports.

Open:
- Real Android SDK packages → APK 0.3.1 → device checklist → first playtest.
- Designer: Sawmill II is weak; upgrades pay off late (GAME_DESIGN.md, "Findings").

0.4 starts only with its own brief.

## Later (not before validation)

Third floor, alchemy/enchanting, drag-to-sort, rewarded ads, IAP, offline income, free building/grid,
transport networks, prestige.

