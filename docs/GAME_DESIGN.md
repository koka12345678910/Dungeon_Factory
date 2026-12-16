# Game Design — 0.3.1

**Pitch:** run an underground fantasy factory. Sort resources from the mine by hand, then buy machines
until the factory runs itself. Fun = watching constant motion turn into a self-running system.

## Core loop (implemented)

Sort by hand → process → automate → open the next production stage.

1. **Mining Workshop** (floor 1): mine → belt → sort → sell / smelt → Smelter → Auto Sorter → Mine II.
2. **Blacksmith Workshop** (floor 2): ingots arrive by lift, planks from the Sawmill, the player sorts both
   into two bins → Forge → swords → Auto Feeder makes it run alone.

One wallet and one order list for both floors. The floor that is not on screen keeps working.

## Rules and numbers (all in `data/`, profile `v0_3_1_playtest`, **preliminary**)

| Thing | Value |
|---|---|
| Start gold | 60 |
| Mine interval / mix | 1.5 s · Stone 50% · Iron Ore 33% · Crystal 17% |
| Belt | 7.5 s end to end on floor 1, same travel time on floor 2; min. 60 px between items |
| Prices | Stone 2 · Iron Ore 4 · Crystal 6 · Iron Ingot 12 · Plank 3 · Sword 50 |
| Unsorted item at the belt end | floor 1: sold for 1 · floor 2: waits, never sold |
| Smelter / Auto Sorter | 80 / 250 G |
| Second floor | 500 G; needs the Auto Sorter and Mine II |
| Sawmill | 300 G · 1 plank every 4 s, pauses when the belt is full |
| Forge | 450 G · 2 ingots + 1 plank → sword in 4 s · holds 6 ingots and 3 planks |
| Auto Feeder | 750 G · routes planks and ingots to their bins |
| Mine II / III | 150 / 350 G · a resource every 1.2 / 1.0 s |
| Smelter II / III | 200 / 450 G · every 4th / 2nd finished smelt gives 2 ingots (III replaces II); still 2 s |
| Sawmill II | 100 G · a plank every 3 s instead of 4 s |
| Forge II | 500 G · swords of this forge sell for 60 instead of 50; still 4 s |
| Combo | 5 / 10 / 20 correct manual sorts in a row: +2 / +5 / +12 G, once per series |

- Wrong bin: shake + red flash, nothing lost, the combo ends. A missed item on the shown floor also ends it.
  Automatic sorting does not touch the combo. Off switch: `combo_enabled` in the balance profile.
- A material whose queue is full is sold raw at its price (ore 4, ingot 12, plank 3).
- Iron ingots: **Sell** or **To Forge** (Build menu, after floor 2 opens). To Forge fills a buffer of 12, the rest
  is sold. Sell is the default; building the Forge switches to To Forge once, the player can switch back.

- The bonus is counted, not random. Buying a smelter level starts the count from zero. The count is saved.
- The sword price is fixed when the sword is finished: one already made keeps 50, one still in the fire when
  Forge II is bought becomes 60.

### Orders (one at a time)

Sell 5 ingots 30 → sort 15 by hand 40 → build the Auto Sorter 50 → Mine II 60 → sell 20 crystals 100 → open
floor 2 75 → Sawmill 100 → Forge 150 → make 10 swords 200 → Auto Feeder 300 → make 25 swords 400.
Manual sorts count from the start of the game, also before the order is active; automatic sorting never counts.
Sales and production count from the moment the order is active. Things already built count at once. Every reward is paid once.

**Other balances:** `v0_3_playtest` keeps the 0.3.0 prices and speed upgrades for comparison. `v0_2_playtest` and `v0_1_original` keep their prices, one order and no combo (the new
machines are still in the menu at base prices). Run with `-- --balance=<name>` or set `profile` in `balance.tres`.

## Readability

- Each bin carries a round badge with the icon of the resource it takes.
- Selected item: lifted, warm glow, pulsing ring; all bins glow. Correct sort: sparkles + "+gold" popup.
- Floor buttons (stone / sword) at the left under the top bar, combo counter at the right, one line between
  that always names the next goal: "Build: X", "Goal: X · 250 gold", or what to do.
- First visit to floor 2: one short tip above the bottom bar (8 s, closed by a tap, a menu or a floor switch).
- A locked card shows its price and what it requires. The lift shows "Sell" or the buffer (3/12).
- The forge shows two rows of dots: ingots and planks waiting. The lift shows the buffer (3/12).
- Menus scroll; they never move or shrink the factory.

## First-sort tutorial (new players only)

A Stone waits on the belt, a hand points at it and then at its bin, no text. Wrong bin = normal error
feedback. After the first correct sort the mine starts and the tutorial never returns.

## Pacing (bots, 20 seeds per cell, the same seeds for both balances; median minutes)

The bot makes one action per N seconds (a sort or a purchase), never errs and always knows what to buy.
Real players are slower. "Direct" follows the orders and buys the other upgrades after the Auto Feeder;
"greedy" buys every affordable upgrade first. Cells: old balance (`v0_3_playtest`) → new, both on the 0.3.1 code.

| Stage | direct 2 s | direct 3 s | direct 4 s | greedy 2 s | greedy 3 s | greedy 4 s |
|---|---|---|---|---|---|---|
| Smelter | 0.2 → 0.2 | 0.4 → 0.4 | 0.4 → 0.4 | 0.2 → 0.2 | 0.4 → 0.4 | 0.4 → 0.4 |
| Auto Sorter | 1.2 → 1.2 | 1.8 → 1.8 | 2.1 → 2.1 | 2.4 → 2.2 | 3.4 → 3.1 | 3.8 → 3.7 |
| Second floor | 3.2 → 3.2 | 3.7 → 3.7 | 4.1 → 4.1 | 6.2 → 5.4 | 7.0 → 6.3 | 7.7 → 6.9 |
| First sword | 4.9 → 4.9 | 5.5 → 5.5 | 6.0 → 6.0 | 8.5 → 6.9 | 9.5 → 7.9 | 10.7 → 8.9 |
| Forge automated | 6.1 → 6.0 | 7.2 → 6.9 | 7.8 → 7.5 | 10.6 → 8.2 | 11.9 → 9.6 | 13.1 → 10.4 |
| All upgrades bought | 8.9 → 7.7 | 9.5 → 8.3 | 10.2 → 8.9 | 10.6 → 8.2 | 11.9 → 9.6 | 13.1 → 10.4 |
| **All orders done** | 8.8 → **8.2** | 9.4 → **8.9** | 10.2 → **9.5** | 12.7 → **9.9** | 14.0 → **11.4** | 15.1 → **12.4** |

The content is now **about 8–12 minutes for bots**: useful upgrades make it shorter. Nothing was stretched.
Counting manual sorts from the start saved 0 / 0.5 / 0.9 min by itself for a direct player at 2 / 3 / 4 s (0.3.0 code, same old balance: 8.8 / 9.9 / 11.1).

## Economy (bots, automatic factory, 30 min, 4 seeds)

| Setup | old gold/s | new gold/s | swords/min old → new |
|---|---|---|---|
| Floor 1 with Mine II | 5.03 | 5.03 | — |
| Both floors, ingots sold (planks only) | 5.78 | 5.78 | 0 |
| Both floors, ingots to the forge | 6.90 | **9.00** | 8.4 → 8.4 |
| + Mine III | 8.12 | 10.63 | 10.1 → 10.1 |
| + all upgrades | 8.37 | **16.87** | 10.1 → **14.3** |

**Payback** in minutes. "First": the only upgrade on the basic two-floor factory. "Last": bought after all others.

| Purchase | Price | gold/s first / last | Payback first / last | Old payback |
|---|---|---|---|---|
| Mine II (floor 1) | 150 | +1.02 | 2.5 | 2.5 |
| Smelter II | 200 | +1.64 | 2.0 | never |
| Smelter III (after II) | 450 | +1.56 / +1.96 | 4.8 / 3.8 | never |
| Mine III | 350 | +1.64 / +2.30 | 3.6 / 2.5 | 4.8 |
| Forge II | 500 | +1.40 / +2.38 | 6.0 / 3.5 | never |
| Sawmill II | 100 | +0.25 / +0.37 | 6.7 / 4.5 | 20 (at 300 G) |
| Second floor (500 + 300 + 450 + 750) | 2000 | +3.96 | 8.4 | 17.9 |

**Bottleneck.** How busy the machines are: basic factory — smelter 56%, forge 56%; all upgrades — smelter 67%,
forge **95%**. So ore is the limit until almost everything is bought, then the forge is. Mine and Smelter upgrades
widen the real bottleneck and Forge II raises the value of every sword. Sawmill II does neither: the basic
sawmill already makes 15 planks/min and the forge uses 8–14, so it mostly sells spare planks for 3 G.

## Findings for the designer (nothing was changed)

1. **No upgrade is useless any more**, and they reinforce each other: all five together pay back in 3.4 min.
2. **But buying them early does not pay within the content.** One upgrade bought as soon as there is gold, the
   rest never, one action per 3 s; all orders are done after 9.7 min without any: Smelter II +0.2, Smelter II + III
   +0.6, Mine III 0.0, Sawmill II +0.2, Forge II +0.2 min. The gold is missing for the Auto Sorter and floor 2.
   Bought after the Auto Feeder, all together they save 0.8 min (8.9 instead of 9.7).
3. The feeder is ready at ~7 min and the orders end at ~9. In the remaining 2–3 minutes Smelter III, Forge II and
   Sawmill II hardly return their price when bought one by one (3.5–6.7 min). They pay off only if people keep playing.
4. **Sawmill II is still the weak one** (+2–3% income). 100 G makes it harmless, not exciting.
5. The second floor returns 2000 G in 8.4 min from production alone, longer than the time left; the 1,225 G of order
   rewards for opening and running it cover the rest.
6. With all upgrades the forge is the limit. More ore or ingots would need a faster forge or a second one.
7. The combo pays 19–26 G per playthrough. It is feedback, not income.

## Languages and sound

English (fallback) and Russian, switchable in settings. Short effects for select, sort, sell, build, upgrade,
order and buttons; one on/off switch. The floor that is not shown is silent.

## Open design questions

- Belt speed vs. comfortable tapping on small phones — needs device testing. With Mine III items are closer.
- Does a player understand where ingots go after building the forge?
