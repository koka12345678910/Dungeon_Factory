# Game Design — Prototype 0.2.1 (playtest build)

**Pitch:** run an underground fantasy factory. Sort resources from the mine by hand, then buy machines
until the factory runs itself. Fun = watching constant motion turn into a self-running system.

## Core loop (implemented)

Mine → belt → sort (tap item, tap bin) → sell / smelt → gold → build Smelter → build Auto Sorter →
upgrade mine → order reward. Measured with bots: full automation after ~1.5–2.5 minutes (see pacing below).

## Rules and numbers (all in `data/`)

Experimental playtest balance (profile `v0_2_playtest`, **not final**); 0.1 values in brackets.

| Thing | Value |
|---|---|
| Start gold | **60** (100) |
| Mine interval | 1.5 s (1.2 s after "Faster Mine") |
| Mine mix | Stone 50% · Iron Ore 33% · Crystal 17% |
| Belt travel time | 7.5 s; min. 72 px between items; mine waits if the exit is blocked |
| Prices | Stone 2 · Iron Ore 4 · Crystal 6 · Iron Ingot 12 (Plank 3, Sword 35 reserved) |
| Unsorted item at belt end | sold for 1 |
| Smelter | **80** (80) gold · 1 Iron Ore → 1 Iron Ingot in 2 s · queue of 4 · overflow ore sold raw |
| Auto Sorter | **250** (180) gold · routes every item crossing it to its bin |
| Faster Mine | **150** (100) gold · needs Auto Sorter |
| Order "Smith's Order" | sell 5 Iron Ingots → +30 gold, once |

**Back to the 0.1 balance:** in `data/balance/balance.tres` set `profile` to
`profiles/v0_1_original.tres` (or empty = base values, which equal 0.1), or launch with
`-- --balance=v0_1_original`. New experiments = copy a profile file, change numbers, point `profile` at it.
Analytics records the active profile id in every session_started.

- Wrong bin: shake + red flash, item keeps moving, nothing lost. Selection stays so the player can retry.
- Iron bin sells ore directly until the Smelter exists; after that ore goes to the Smelter.
- Manual sorting stays possible above the sorter after automation.

## Readability

- Each bin carries a round badge with the icon of the resource it takes (from `assets/ui/markers/`).
- Selected item: lifted above others, warm glow, pulsing ring, two rotating arcs, scale 1.3; all bins glow.
- Correct sort: bin squash + star sparkles + "+gold" popup. Wrong sort: shake + red flash.

## First-sort tutorial (new players only)

1. At launch a **Stone** appears immediately (predictable, always the same) and stops near the top of the
   belt; the mine pauses, nothing is lost by waiting.
2. A bouncing pointing hand + tap ring points at the stone. No text.
3. After the tap the hand moves to the stone bin, which pulses. Wrong bin = normal error feedback.
4. Correct sort → tutorial ends, mine resumes, `tutorial_done` is saved, never shown again.

Afterwards the hint line shows one short line only when something can be bought now
("Build: Smelter", "Upgrade: Faster Mine"); tab buttons glow when affordable.

## Pacing with the playtest balance (bots, 20 seeds each; verify with real players)

| One correct sort every | Smelter | Auto Sorter (range) | Order | Mine upgrade = end of content |
|---|---|---|---|---|
| 2 s (fast) | 12 s | 88 s (68–104) | 43 s | 124 s |
| 3 s | 17 s | 113 s (93–135) | 63 s | 152 s |
| 4 s (slow) | 20 s | 141 s (114–165) | 83 s | 180 s |

Bots never mis-sort, skip the tutorial and buy instantly, so real players will be slower.

## Languages and sound

English (fallback) and Russian; the system language is used when supported, and the player can switch
in settings. Short effects for select, sort, sell, build, upgrade, order and buttons; one on/off switch.

## Designer decisions for 0.2.1

- Keep the 0.2 balance; unsorted items stay at 1 gold; do not raise prices to stretch playtime.
- 2–3 minutes of content is enough to test the first loop. More content is 0.3, after playtests.

## Open design questions

- Belt speed vs. comfortable tapping on small phones — needs device testing.
