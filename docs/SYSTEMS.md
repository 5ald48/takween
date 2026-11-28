# Systems

## Simulation tick
Per awake chunk, per cell: look up the material `kind` in the tables, then run the branch for
that kind (powder, liquid, gas, static, plus reactions such as acid, plant, ice, fire,
explosions). Sand/liquid movement is inlined in one loop for speed. Randomness comes from a
precomputed table, not `randi()`.

## Explosions
Gunpowder explodes instantly in a radius of 5 (`_explode`), inside the parallel chunk phase.
TNT starts a *blast* instead (`_spawn_blast`): a ring that grows 2 cells per tick up to radius 20.
Blasts are advanced at the end of `step()` by `_advance_blasts()`, on one thread after all chunks
finished, so their radius is not limited by the 16-cell gap between parallel chunks. Each ring
destroys cells (more near the core), fills empty cells with fire, throws loose cells outward and
sets off other explosives. Materials with `blast_proof` (Bedrock, Diamond, Obsidian) and the
border survive; the flag is read through `SimTables.blast_proof`. Gunpowder's instant blast also
spares stone, TNT / C4 do not.
TNT that goes off within 6 cells of a young blast does not start a second one: it makes the live
blast grow (+2 radius, up to 30), so a big pile gives one big boom instead of many overlapping
blasts. This merge plus integer-only, inlined ring code is what keeps TNT piles cheap. At most
`MAX_BLASTS` (40) separate blasts run at full size; extra ones shrink to radius 8.

## Chunks
16 x 16 cells. A chunk is simulated only if something changed in it or next to it. Fire, gas
and lava keep their chunk awake.

## Density
Heavier materials sink through lighter ones (sand through water, oil floats on water).

## Commands and undo
Edits (strokes, rectangles, fill, clear, undo, redo, save, load) are queued and applied between
ticks. Undo keeps up to 24 grid snapshots.

## Sources
Source mode draws *sources*: endless emitters of any material. A source is not a material: it
is an indestructible marker cell (a `BORDER` id cell in `_grid`, so void, acid and blasts skip
it) plus `_src[cell]`, the material it emits.
A source is active exactly while its marker is in the grid, so erase, clear, undo and redo need
no extra bookkeeping; `_rebuild_sources()` rebuilds the work list `_source_cells` whenever the
whole grid is replaced (undo, redo, load). Drawing commands carry `SOURCE_FLAG` (0x100) in their
material parameter. `_run_sources()` runs at the end of `step()` on one thread (like the blasts):
each source cell, in `SOURCE_RATE` (50) percent of ticks, copies its material into the first
empty neighbour and wakes that chunk. Cap: `MAX_SOURCE_CELLS` (4096).
`BORDER`, `ID_MASK` and the source marker stay in sync with the cell format automatically
because the code uses the `MaterialData` constants.

## Save / load
3 slots in Godot's `user://` folder (`sandfall_slot1.save` ... `sandfall_slot3.save`). On
Windows that is `%APPDATA%\Godot\app_userdata\Takween\` (the folder name follows
`config/name` in `project.godot`; before the rename it was `Sandfall`). A save is a small header
plus the zstd-compressed grid, then the list of sources (cell index + material id; the markers
themselves are not valid material ids and are wiped on load, then restored from this list).
Format "SAN4" (7-bit ids). Older files still load: "SAN3" (5-bit ids, with sources) and "SAN2"
(5-bit ids, no sources) are converted cell by cell on load: the 5-bit id is kept, the old
source marker id 31 becomes empty (the real sources come back from the list), and the top shade
bit becomes the new single shade bit. Loading checks the header and size, ignores unknown
material ids, and shows a message for a bad or foreign file.

## UI style
Pixel-art look, all in `features/ui/theme.tres`: square `StyleBoxFlat`s with `anti_aliasing = false`,
2px borders, buttons with a 4px bottom edge that flips to the top when pressed. Palette taken from a
reference image: cream parchment panels, dark brown borders and text, green = selected, orange =
toggles, red-brown = danger, dark brown stats bar with cream text. To change colors, edit the `bg_color` / `border_color` values
there (side panel `sb_side`, buttons `sb_btn*`, cards `sb_card`, tabs `sb_tab_*`). The default
texture filter is Nearest (`project.godot`). Material swatches are drawn in `Hud._swatch()` as
square chips. In the Draw tab the tool row, Source mode and brush size come first, the
material sections after them.

## View
Zoom levels 1x, 2x, 3x, 4x, 6x, 8x, 12x centered on the cursor; middle mouse pans; mouse wheel
changes brush size.

## Materials
One `MaterialData` resource per material in `resources/materials/`, listed in
`resources/material_library.tres`. Ids 0 - 61 are used (0 - 126 are possible). Behavior table:
`MATERIALS.md`. Because a cell keeps one shade bit, each material shows two tones (before the
7-bit change it showed eight).

## Reactions tab
The HUD's third tab has the same material grid as the Draw tab. Clicking a material lists the
reactions it takes part in (input on either side), filtered from `ReactionCatalog.build()`, which
generates the ignite, explode and dissolve rows from the material resources and holds the
hard-coded ones (lava + water, salt + water, ice, plant, steam). When you change a reaction in
`SandWorld`, update the matching entry in `reaction_catalog.gd`.
