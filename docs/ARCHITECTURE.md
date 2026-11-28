# Architecture

## Scene tree

```
Main (Node, main.gd)
├── SandWorld (Node, features/simulation/sand_world.gd, has the material library)
├── WorldView (instance of features/world/world_view.tscn)
└── Hud (instance of features/ui/hud.tscn)
```

`main.gd` only connects signals between the three children. "Call down, signal up": children
never reach into their parent.

## Folders

```
main.tscn / main.gd            wires the three parts together (signals only)
features/
  simulation/
    sand_world.gd              the simulation: grid, chunks, commands, undo, save/load, threads
    sim_tables.gd              lookup tables built from the material resources
    sim_thread.gd              dedicated thread that runs the simulation tick
  world/
    world_view.tscn / .gd      draws the map (shader), zoom/pan, turns mouse input into commands
    world_view.gdshader        decodes the grid bytes into colors (palette lookup, source markers)
    cursor_overlay.gd          brush outline and line/box preview
  ui/
    hud.tscn / .gd             tool panel, stats bar, toast messages (emits signals only)
    reaction_catalog.gd        reaction list for the Reactions tab
    theme.tres                 project-wide theme
resources/
  material_data.gd             MaterialData resource (one per material)
  material_library.gd / .tres  the list of all materials
  materials/*.tres             sand.tres, water.tres, acid.tres, ...
addons/ziva_agent              third-party editor add-on, not part of the game
tools/check.gd                 headless checks, run with --script (see CLAUDE.md section 6)
CLAUDE.md                      working rules for Claude Code in this project
```

## Design rules

- **Call down, signal up.** `Main` connects `Hud` -> `WorldView` / `SandWorld` with signals;
  the children never reach into their parents.
- **`SandWorld` knows nothing about rendering or UI.** It receives commands (`queue_stroke`,
  `queue_rect`, `queue_fill`, `queue_undo`, ...) and emits `frame_ready` with the raw grid bytes
  (and `sources_ready` with the source map). It has no idea how they are drawn.
- **Data lives in resources.** Toolbar buttons, colors and simulation tables are generated from
  `MaterialData` resources.

## Data flow

1. Hud / WorldView emit signals (material selected, stroke, undo, ...).
2. `Main` forwards them to `SandWorld` as queued commands (`queue_stroke`, `queue_rect`,
   `queue_fill`, `queue_undo`, `queue_save`, ...).
3. `SandWorld` applies commands between ticks, runs the tick, emits `frame_ready` with the grid
   bytes (a private copy, so the live grid is never shared with the upload).
4. `WorldView` uploads them to an `R8` texture; `world_view.gdshader` turns each byte into a color
   with a 256 x 1 palette texture (`SandWorld.get_cell_palette()`). Source markers use a second
   `R8` texture (`sources_ready`) and `get_source_palette()`.

`SandWorld` knows nothing about rendering or UI.

## Grid format

- `PackedByteArray`, one byte per cell: low 7 bits = material id (0 - 126), high 1 bit = shade
  (two tones per material). The constants are `MaterialData.ID_BITS`, `ID_MASK`, `SHADE_MAX`
  and `BORDER_ID`; all tables and the save code derive from them.
- Id 127 = border, a 1-cell frame around the grid so the hot loop needs no bounds checks.
- 16 x 16 chunks; only awake chunks are simulated.
- History: the cell had 5 id bits and 3 shade bits until the 7-bit change. Old save files are
  converted on load (see `SYSTEMS.md`).

## Threading

See `PERFORMANCE.md` for the full explanation. Short version:

- The whole tick runs on `SimThread`; the result shows one frame later.
- Inside a tick, awake chunks run on `WorkerThreadPool` in 4 checkerboard phases. No reaction
  may reach further than 6 cells, which keeps chunks of the same phase independent.
- The main thread edits the grid only while the sim thread is idle.
- **Do not remove** the write to `_grid` in `SandWorld._physics_process`. It forces the
  copy-on-write copy of the grid on the main thread; without it, worker threads can corrupt
  the array after an undo snapshot.

## Rules for changes

- New material: see `MATERIALS.md`, "Adding a material".
- New behavior goes in `SandWorld._simulate_chunk` with a reaction function; keep reactions
  within a few cells.
- Data lives in Resources; save files only in `user://`.
