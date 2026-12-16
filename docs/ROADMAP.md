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

## 0.3 Content step (only after the core loop is validated)

- Wood Plank source + Forge (2 Iron Ingot + 1 Wood Plank → Iron Sword, data already prepared).
- More orders (sequence), 2–3 more upgrades.
- Drag-to-sort as an alternative input, if testers ask for it.

## Later (not before validation)

Rewarded ads, IAP, offline income, free building/grid, more dungeons, prestige.
