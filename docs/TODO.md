# TODO

Only mark an item done after it is implemented AND verified.

## Next

- [ ] Verify Source mode (written, not run): `--headless --path . --quit`, then `--script res://tools/check.gd`,
	  then F5: press `E`, draw a Box of water sources above a pool, erase with RMB, undo, save/load,
	  put Void and TNT next to a source. Then measure `sim_ms` with a full 4096-cell source box.
- [ ] Copy `.claude/skills/godot/` (SKILL.md + references/) into the project root
- [ ] Fill in the Godot executable path in `CLAUDE.md` section 1
- [ ] Run the checks on Godot 4.7 and record the result in the log:
	  `--headless --path . --quit`, `--quit-after 120`, `--script res://tools/check.gd`
- [ ] Run the project in the editor (F5): TNT chain blast, Reactions tab, save/load, undo
- [ ] Re-measure `sim_ms` on 4.7 (big TNT block, full map of water, sand rain) and update `PERFORMANCE.md` (the numbers there were measured on 4.5.1)
- [ ] Arabic UI (needs a plan first, touches several systems): font with Arabic glyphs in the
	  theme, translation CSV (`keys,en,ar`) with `tr()` keys for `hud.gd`, `hud.tscn`,
	  `reaction_catalog.gd`, `main.gd` stats text, `sand_world.gd` messages and the material
	  `display_name` fields, then RTL layout and the checklist in `arabic-rtl.md`

## Later

- [ ] Measure before deciding: upload the grid as an `R8` texture and decode colors in a
	  `canvas_item` shader (1 byte per cell instead of RGBA, no `_pix` writes in the hot loop).
	  Only do it if the profiler shows the pixel path matters; it reverses the "no shaders" choice.
- [ ] New materials (ideas: dry ice, molten lead, fungus, ants)
- [ ] Drawing tools: curve, copy/paste region, spray
- [ ] Named save slots with a thumbnail
- [ ] Performance: lower simulation rate (30 Hz) or smaller map if the worst case is too slow
