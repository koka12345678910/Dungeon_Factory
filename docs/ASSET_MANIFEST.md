# Asset Manifest

Every asset is optional at runtime: if a file is missing the game draws a coloured placeholder
(`Art.draw_sprite`) or keeps the flat theme (`UiSkin`). Delivered packs are kept in
`art_source/part1/` … `part4/` (ignored by Godot) and cut into the paths below by
`tools/slice_assets.gd` (crop to the main shape, scale, save PNG). To replace art, drop a PNG at the
same path or re-run the slicer on a new sheet, then `godot --headless --path . --import`.

| Path | Used by | Status |
|---|---|---|
| environment/dungeon_floor.png | floor (tiled, 384 px = 4 cells) | ✅ part1 stone_floor |
| resources/*.png (6) | items, build cards | ✅ part1 resource_icons_sheet |
| machines/mine, smelter, sorter, trading_station.png | machines | ✅ part1 |
| storage/bin_stone, bin_iron, bin_crystal (bin_generic reserved) | bins | ✅ part1 |
| machines/sawmill.png, forge.png | floor 2 machines (box 160×170), Build cards | ✅ part4 buildings/ |
| machines/resource_lift.png | lift on both floors (170×160, 120×120) | ✅ part4 buildings/elevator.png |
| storage/bin_wood.png, bin_ingot.png | floor 2 bins (124×124) | ✅ part4 bin_wood, bin_iron_ingot |
| machines/auto_feeder.png | Auto Feeder (196×196) | ✅ part4 buildings/auto_feeder.png (delivered separately) |
| ui/coin, hammer, upgrade, order, gear, chest (bolt, gears reserved) | HUD icons, fallbacks | ✅ part1 |
| conveyors/belt_body_tile.png | seamless scrolling belt (5 slats, cut from part2 belt_vertical) | ✅ part2 |
| conveyors/belt_cap_top.png, belt_cap_bottom.png | belt ends | ✅ part2 |
| conveyors/belt_vertical/horizontal/corner/end.png | reserved for bent belts | ✅ part2 conveyor_tiles_sheet |
| ui/markers/*.png (6) | resource badge on bins | ✅ part2 resource_markers_sheet |
| ui/panels/bar_panel.png | top bar + bottom bar (9-slice; middle ornaments removed) | ✅ part2 top_hud_panel |
| ui/panels/menu_panel.png | reserved (parchment; sheet text colours are for dark panels) | ✅ part2 |
| ui/progress/bar_small_empty/full.png | reserved (unreadable at HUD size; order bar uses the flat theme) | ✅ part2 progress_bars_sheet |
| ui/progress/bar_large_*.png | reserved | ✅ part2 |
| ui/buttons/tab_build/upgrade/orders.png, tab_build_highlight.png | tab icons, Build tab alert | ✅ part2 main_buttons_sheet |
| ui/buttons/tab_build_disabled/pressed.png | reserved | ✅ part2 |
| ui/buttons/btn_settings.png, btn_close.png | settings + sheet close buttons | ✅ part2 utility_buttons_sheet |
| ui/buttons/btn_sound.png | sound card icon | ✅ part2 |
| ui/buttons/btn_confirm/back/info/restart/play.png | reserved | ✅ part2 |
| vfx/sparkle_gold.png | sparkles on correct sort / build | ✅ part2 particle_effects_sheet |
| vfx/sparks, embers, sparkle_magic, dust, burst, glow_puff, sparkles.png | reserved | ✅ part2 (soft edges) |
| branding/logo.png | boot splash | ✅ part2 |
| branding/app_icon_192/256/432.png, app_icon_background_432.png | project + Android icons | ✅ part2 app_icon |
| ui/tutorial_pointer.png | tutorial hand (procedural arrow if missing) | ✅ part3 (tutorial_pointer_v1 not used) |
| ui/progress/progress_empty.png, progress_fill.png | order bars (flat theme if missing) | ✅ part3 |
| ui/panels/menu_panel_dark.png | sheet + toast, 9-slice (side ornaments removed) | ✅ part3 dark_ui_panel |
| audio/<event>.ogg (8) | select, sort_ok, sort_error, sell, build, upgrade, order_complete, click | ✅ audio pack (48 kHz, no clipping) |

Not used: part2 `vfx/warm_magic_glow.png` (red/black fringe on its edge — a procedural glow is used).

## Requests for the next batch

- A clean transparent soft glow (radial, no coloured fringe) if a painted glow is wanted.
- Optional: a bold rounded display font (OFL) with Cyrillic, for numbers and titles.
