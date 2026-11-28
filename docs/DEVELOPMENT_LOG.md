# Development log

## 2026-11-28 (shader rendering)
- The map is now drawn by a `canvas_item` shader (`features/world/world_view.gdshader`). `SandWorld`
  no longer keeps an RGBA pixel buffer (`_pix`) or writes colors in the hot loop: `_simulate_chunk`,
  `_put`, `_swap` and the editing helpers only write `_grid`. `frame_ready` now carries the raw
  grid bytes (`_grid.slice(0)`, a private copy, SW x SH bytes) uploaded as an `R8` texture; the
  shader looks each byte up in a 256 x 1 palette texture (`SandWorld.get_cell_palette()`).
- Source markers: a new `sources_ready` signal carries `_src` (R8). It is sent only when `_src_dirty`
  is set (`_place_source`, `_rebuild_sources`). The shader draws the checkerboard marker from
  `get_source_palette()`.
- `_rebuild_pix()` was renamed `_after_grid_replaced()` (it no longer rebuilds pixels).
  `_col` and `_src_col` members were removed from `SandWorld` (the tables stay in `SimTables`).
- Why: less work per moved cell (2 int32 writes less), 4x smaller copy and upload per frame.
  "GDScript only" in this project means no C# / C++, not "no shaders".
- Checked: Godot 4.7.2 starts the project and runs it for a few seconds with no errors (the shader
  compiles). Warnings printed at start (integer division, redundant assert, `size` shadowing) are
  in code this change did not touch; there was no run before the change to compare with.
  **Not checked:** how the map looks (colors, source checkerboard), FPS / `sim_ms` before and
  after, `tools/check.gd` (it does not touch drawing, but it was not run), threaded mode over time.

## 2026-11-28 (Bedrock)
- New material **Bedrock** (id 61, `resources/materials/bedrock.tres`, `MaterialData.Id.BEDROCK`):
  static, solid, dark purple-grey. Nothing in the simulation destroys it: `_explode` and
  `_blast_ring` skip it like stone, `_void` skips it, and it is not dissolvable, flammable or
  rustable. The eraser, Clear map, undo and source drawing can still replace it (editing tools,
  not simulation).
- Follow-up: stone no longer survives TNT / C4 blasts (and natural gas pops, which use the same
  ring code): `_blast_ring` now skips only bedrock and the border. Gunpowder's instant blast
  (`_explode`) still spares stone. Docs and reaction texts updated.
- Follow-up 2: new `blast_proof` flag on `MaterialData` (checkbox in the inspector), table
  `SimTables.blast_proof`, read by `_explode` and `_blast_ring` instead of hard-coded ids. Set on
  Bedrock, Diamond and Obsidian, so those three survive gunpowder, TNT, C4 and gas pops. Other
  solids (metal, gold, copper, glass, brick, stone...) are destroyed by TNT / C4. `_void` still
  has its own Bedrock check. `check.gd` now also tests diamond, obsidian and stone against TNT.
  The stone-vs-TNT check is random (about 1 in 10^4 to fail by luck).
- Follow-up 3: Void is now blast-proof itself (`blast_proof = true` in `void.tres`), so it survives
  explosions. Void still erases everything except the border and Bedrock (it does erase Diamond
  and Obsidian). `_void` keeps its own Bedrock check and the `BEDROCK` const stays in
  `sand_world.gd`. `check.gd` tests that a Void cell survives a TNT blast.
- Files: `bedrock.tres`, `material_library.tres`, `material_data.gd`, `sand_world.gd`
  (`BEDROCK` const + 3 checks), `reaction_catalog.gd` (new OTHER row, blast texts), `tools/check.gd`
  (`_check_bedrock_is_indestructible`: void and a TNT blast with a metal control block), docs.
- **Written but not run:** no way to run Godot or git in this session. Run `--headless --path . --quit`,
  `--script res://tools/check.gd`, then F5: paint Bedrock (Solids section), surround it with TNT, C4,
  Void, acid and lava.

## 2026-11-28 (Reactions tab: pick a material)
- The Reactions tab now shows the same categorized material grid as the Draw tab. Clicking a
  material lists only the reactions where it takes part (as either side); the list sits above the
  grid and the panel scrolls back to it. A material with no reaction shows a short message.
- `hud.gd`: the grid code was split into `_build_category_grids`, `_make_material_button` and
  `_hide_empty_sections` (shared by both tabs); `_build_reaction_list` was replaced by
  `_build_reaction_data`, `_build_reaction_picker` and `_show_reactions_for`.
  `hud.tscn`: new nodes `ReactionTitle`, `ReactionSep`, `ReactionMaterialSections`.
- Limit: only reactions where the material is an input are listed, not ones that merely
  produce it (stone from lava + water). Written but not run: F5, open the Reactions tab, click
  Sand, Water, Fire, Stone, check the Draw tab still works with keys 1-9.
- Fix: catalog rows that list many materials on one side (acid + every dissolvable material,
  lava + every flammable one) showed all of them on the card. `_narrowed_to()` in `hud.gd` now
  copies the row and keeps only the selected material on the side where it appears, so Concrete
  shows "Acid + Concrete", not acid + every material. The catalog itself is unchanged. Not run:
  check Concrete, Wood, Acid and Lava.

## 2026-11-28 (drawing area recolor)
- Empty cell color is now `#2B1D14` (`resources/materials/empty.tres`, `color`), a warm dark
  brown that matches the parchment UI and keeps light materials (sand, salt, snow, milk) visible.
- Area outside the map (`default_clear_color` in `project.godot`) is `#1C120C`, darker than the
  empty cell. The frame around the map (`world_view.gd`, `_draw`) is now brown (0.46, 0.31, 0.18).
- Written but not run. Check in the editor that dark materials (coal, stone, obsidian) still
  stand out against the new brown background.

## 2026-11-28 (parchment palette from a reference image)
- The UI now uses the colors of the uploaded RPG craft-menu reference: cream parchment panels
  (side panel, cards, popups, tooltip, toast), dark brown frame and borders, green for selected
  buttons / active tab / slider fill, orange for the Pause and Source toggles, red-brown for
  Clear map, dark brown text. The stats bar is dark brown with cream text.
- Because the UI is now light with dark text, text colors in `theme.tres` were inverted
  (Label, Button, CheckBox, OptionButton, PopupMenu, tabs, tooltip). Hard-coded blues in
  `hud.tscn` (help toggle, help text `#2f5a9e`) and the swatch edge in `hud.gd` (dark brown)
  were changed to stay readable.
- Written but not run. Check in the editor that the text is readable everywhere (tabs, Reactions
  cards, option button popup, tooltips).

## 2026-11-28 (pixel-art UI, lighter then a bit darker, tools above materials)
- **Pixel-art look** (`features/ui/theme.tres`, rewritten): every StyleBox is square (no corner
  radius, `anti_aliasing = false`), 2px borders, buttons have a 4px bottom edge that moves to the
  top when pressed. Toast has no shadow. `project.godot`: `default_texture_filter=0` (Nearest).
- **Colors:** first made the backgrounds lighter, then (on request) a bit darker again and the
  text lighter. Side panel is about (0.135, 0.15, 0.21), buttons (0.23, 0.255, 0.35), cards
  (0.2, 0.225, 0.31), text near white. All values live in `theme.tres`.
- **Material swatches** (`hud.gd`, `_swatch`): square chips with a 2px light edge instead of
  rounded; the current-material swatch has no corner radius. `SWATCH_RADIUS` replaced by
  `SWATCH_BORDER`.
- **Tool row above the materials** (`hud.tscn`, Draw tab): order is now tool header, tool row,
  Source mode, brush size, separator, material sections. No script change was needed (the Source
  mode button is still inserted after the tool row from code).
- Font not changed: the default font is still used. A pixel font (with Arabic glyphs if the UI
  gets translated) still has to be added to `assets/fonts/` and set in the theme.
- **Written but not run:** no way to run Godot in this session. Check in the editor (F5) that the
  theme loads, the tool row is on top and the swatches look right.

## 2026-11-27 (7-bit ids, 30 new materials)
- **Cell format widened without a second byte:** 7 bits for the material id (0 - 126, border 127)
  and 1 shade bit (two tones per material), was 5 + 3. Same one byte per cell, so memory and
  speed are unchanged. `MaterialData`: `ID_BITS` 7, `ID_MASK` 127, `SHADE_MAX` 1, `BORDER_ID` 127.
  `SimTables`: tables sized from `ID_COUNT` (128) instead of 32.
- **30 new materials, ids 31 - 60**, data only (no new reaction code): Gravel, Clay, Sugar,
  Thermite, Gold Dust, Sawdust, Red Sand, Black Sand, Leaves, Hay, Honey, Mercury, Slime, Blood,
  Napalm, Alcohol, Milk, Hydrogen, Helium, Chlorine, Cloud, Brick, Obsidian, Wax, Copper, Gold,
  Diamond, Grass, Packed Ice, Moss. Behavior table: `MATERIALS.md`. The Reactions tab picks up
  their ignite / dissolve rows from the data. Ids 61 - 126 are free.
- **Save format SAN4.** SAN3 and SAN2 files are converted on load (5-bit id kept, old marker id
  31 wiped, top shade bit kept). Design in `SYSTEMS.md`.
- `sand_world.gd`: the resting-reaction check is now `mid == SALT or (mid >= CONCRETE and mid <= RUST)`
  so the new ids skip it. A future resting reaction must extend that range (noted in `MATERIALS.md`).
- `tools/check.gd`: 3 new checks (library ids, old SAN3 save converts, new materials behave) and
  the save round trip also covers an id above 31.
- Not done on purpose (needs new reaction code in `SandWorld`): fungus, liquid nitrogen, molten
  metal, sugar dissolving in water, poisonous chlorine, obsidian from lava + water, melting wax,
  honey thickness.
- Known side effect: shades dropped from 8 to 2 tones, so large areas look flatter than before.
- **Written but not run:** no way to run Godot in this session. The HUD now has 61 buttons; they
  sit in the side panel's scroll area, so the Tool row is further down. Not checked in the editor.

## 2026-11-27 (sources)
- New **Source mode** (key `E`, button under the tool row): Brush, Line, Box and Fill then draw
  endless emitters of the selected material instead of plain material. Design in `SYSTEMS.md`
  ("Sources"): marker cell (`BORDER` id) + `_src` material table, work list `_source_cells`,
  `_run_sources()` at the end of `step()`. Does not use a material id.
- Files: `sand_world.gd` (commands carry `SOURCE_FLAG`, `_place_source`, `_rebuild_sources`,
  `_run_sources`, `is_source_at`, save format SAN3 with a source list, SAN2 still loads),
  `sim_tables.gd` (`src_col` marker colors), `world_view.gd` (`source_mode`, `drag_source`),
  `hud.gd` / `hud.tscn` (Source mode button, `E` key, help text), `main.gd` (signal wiring),
  `tools/check.gd` (3 new checks), `CONTROLS.md`, `SYSTEMS.md`.
- Flood fill never starts on a marker (it would leak into the map border).
- **Written but not run:** no way to run Godot or git in this session. Not measured: the cost of
  4096 source cells per tick.

## 2026-11-27
- Added 9 materials, using the last free ids (22 - 30): Gasoline, Concrete, Seed, Smoke, Natural Gas,
  Void, Spring, C4, Rust. Two new `MaterialData.Kind` values (`VOID`, `SPRING`).
- `sand_world.gd`: new reaction functions `_concrete_react`, `_seed_react`, `_rust_react`, `_void`,
  `_spring`; `_gas` now treats steam, smoke and natural gas separately (only steam condenses);
  dying fire leaves smoke 20% of the time; `_explode` handles C4 (radius 28); burning natural gas
  sometimes starts a small blast. The resting-powder check in `_simulate_chunk` is now
  `mid == SALT or mid >= CONCRETE` (one compare for everything else).
- `reaction_catalog.gd`: new GASES and OTHER groups, C4 entry, smoke note under FIRE.
- `tools/check.gd`: 5 new checks (concrete, seed, void, spring, rust). **Written but not run:**
  there was no way to run Godot in this session.
- Not measured: the cost of smoke (more gas cells keep chunks awake) and of big natural gas clouds.
- All 31 ids are used now; the next material needs a wider cell.

## 2026-11-26 (cleanup after adding the Godot skill)
- Added `CLAUDE.md` (project facts filled in; the Godot executable path is still a placeholder).
- Added `tools/check.gd`: headless checks (sand falls, lava + water make stone, save/load round
  trip using slot 99, TNT keeps the border). **Written but not run yet.**
- `SandWorld.get_material_at(x, y)`: small read-only accessor used by the checks.
- Fixed the stale comment on `_grid` (5-bit id, 3-bit shade), the window title and HUD title
  (now Takween), and removed the finished "comment the forced `_grid` write" TODO (the comment
  already existed).
- Not changed on purpose: save folder (see the rename note below: a custom user dir name would
  point to `%APPDATA%\Sandfall`, not to the old `app_userdata\Sandfall`, so copy the files by hand).

## 2026-11-26
- TNT blast optimized: nearby TNT merges into one growing blast (up to radius 30) instead of
  many overlapping blasts, ring code inlined with integer math (no sqrt per cell, no per-cell
  function call), blasts updated in place without mutex/array copies, slightly less fire in
  the fireball. Not measured yet: compare `sim_ms` before/after with a big TNT block.
- TNT now makes a real explosion: a fireball that grows to radius 20 over a few ticks (was an
  instant radius-5 circle that mostly just looked like fire). It destroys everything except
  stone, throws sand/water/lava outward and chains with other TNT. New code in `sand_world.gd`
  (`_spawn_blast`, `_advance_blasts`, `_blast_ring`, `_blast_cell`), `reaction_catalog.gd`,
  `MATERIALS.md`, `SYSTEMS.md`. Gunpowder is unchanged. Not run yet: needs a test in the editor.
- Renamed the project from **Sandfall** to **Takween**: `config/name` in `project.godot`, README
  and docs. The folder name `sandfall` and the save file names (`sandfall_slot*.save`) were not
  changed. Because the user data folder follows the project name, existing saves now live in
  the old `%APPDATA%\Godot\app_userdata\Sandfall\` folder; copy them to `...\Takween\` to keep them.
- Moved the documentation out of `README.md` into `docs/`: new `CONTROLS.md`, `MATERIALS.md`
  (includes "Adding a material") and `PERFORMANCE.md`; layout/design rules went to
  `ARCHITECTURE.md`, save details to `SYSTEMS.md`, limitations to `BUGS.md`. `README.md` is now
  a short introduction. No game code changed. Not verified in the editor.

## 2026-11-25
- Added the **Reactions** tab to the HUD (`features/ui/reaction_catalog.gd` + `hud.gd` / `hud.tscn`).
  It lists every reaction as a card (materials, result, chance). Ignite / explode / dissolve
  reactions are generated from the material resources; the hard-coded ones are written by hand
  in the catalog. Not yet verified in the editor.
- Added `.gitignore`, `.gitattributes` and the `docs/` folder (overview, architecture, systems,
  log, TODO, bugs). No game code changed.
- Checked for the old `sand.gdshader`: it is not in the project, nothing to delete.
