# Systems

## Simulation tick
Per awake chunk, per cell: look up the material `kind` in the tables, then run the branch for
that kind (powder, liquid, gas, static, plus reactions such as acid, plant, ice, fire,
explosions). Sand/liquid movement is inlined in one loop for speed. Randomness comes from a
precomputed table, not `randi()`.

## Chunks
16 x 16 cells. A chunk is simulated only if something changed in it or next to it. Fire, gas
and lava keep their chunk awake.

## Density
Heavier materials sink through lighter ones (sand through water, oil floats on water).

## Commands and undo
Edits (strokes, rectangles, fill, clear, undo, redo, save, load) are queued and applied between
ticks. Undo keeps up to 24 grid snapshots.

## Save / load
3 slots in Godot's `user://` folder (`sandfall_slot1.save` ... `sandfall_slot3.save`). On
Windows that is `%APPDATA%\Godot\app_userdata\Takween\` (the folder name follows
`config/name` in `project.godot`; before the rename it was `Sandfall`). A save is a small header
plus the zstd-compressed grid. Loading checks the header and size, ignores unknown material ids,
and shows a message for a bad or foreign file.

## View
Zoom levels 1x, 2x, 3x, 4x, 6x, 8x, 12x centered on the cursor; middle mouse pans; mouse wheel
changes brush size.

## Materials
One `MaterialData` resource per material in `resources/materials/`, listed in
`resources/material_library.tres`. Ids 0 - 30. Behavior table: `MATERIALS.md`.

## Reactions tab
The HUD's third tab lists every reaction. `ReactionCatalog.build()` generates the ignite,
explode and dissolve rows from the material resources and holds the hard-coded ones (lava +
water, salt + water, ice, plant, steam). When you change a reaction in `SandWorld`, update the
matching entry in `reaction_catalog.gd`.
