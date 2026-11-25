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

| Path | Purpose |
|---|---|
| `main.tscn`, `main.gd` | Entry scene, signal wiring, stats bar text |
| `features/simulation/` | `sand_world.gd` (grid, chunks, commands, undo, save/load, threads), `sim_tables.gd` (lookup tables built from material resources), `sim_thread.gd` (dedicated tick thread) |
| `features/world/` | `world_view` (drawing, zoom/pan, mouse input to commands), `cursor_overlay.gd` (brush outline, line/box preview) |
| `features/ui/` | `hud` (panel, stats, toasts; emits signals only), `theme.tres` |
| `resources/` | `material_data.gd`, `material_library.gd/.tres`, `materials/*.tres` |
| `addons/ziva_agent` | Third-party editor add-on, not part of the game |

## Data flow

1. Hud / WorldView emit signals (material selected, stroke, undo, ...).
2. `Main` forwards them to `SandWorld` as queued commands (`queue_stroke`, `queue_rect`,
   `queue_fill`, `queue_undo`, `queue_save`, ...).
3. `SandWorld` applies commands between ticks, runs the tick, emits `frame_ready` with pixels.
4. `WorldView` uploads the pixels to a texture.

`SandWorld` knows nothing about rendering or UI.

## Grid format

- `PackedByteArray`, one byte per cell: low 5 bits = material id (0 - 30), high 3 bits = shade.
- Id 31 = border, a 1-cell frame around the grid so the hot loop needs no bounds checks.
- 16 x 16 chunks; only awake chunks are simulated.

## Threading

- The whole tick runs on `SimThread`; the result shows one frame later.
- Inside a tick, awake chunks run on `WorkerThreadPool` in 4 checkerboard phases. No reaction
  may reach further than 6 cells, which keeps chunks of the same phase independent.
- The main thread edits the grid only while the sim thread is idle.
- **Do not remove** the write to `_grid` in `SandWorld._physics_process`. It forces the
  copy-on-write copy of the grid on the main thread; without it, worker threads can corrupt
  the array after an undo snapshot.

## Rules for changes

- New material: see "Adding a material" in `README.md`.
- New behavior goes in `SandWorld._simulate_chunk` with a reaction function; keep reactions
  within a few cells.
- Data lives in Resources; save files only in `user://`.
