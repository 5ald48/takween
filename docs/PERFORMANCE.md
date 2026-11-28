# Performance

Measured in a headless Godot 4.5.1 on one CPU core (so threads were not measured). These numbers
were taken before the map was drawn by a shader, so they still include the cost of writing colors
in the hot loop; re-measure to see the new numbers:

| Scene | Simulation time per tick |
|---|---|
| Normal play (two spouts running, lava pool) | about 3 ms |
| Worst case (half the map full and moving) | about 20 ms |

Your numbers will differ. Turn on the stats bar (`F`) to see FPS, simulation time and the number
of awake chunks live, and press `T` to compare with and without threads.

## How it stays fast

- The grid is a `PackedByteArray`, one byte per cell: low 5 bits = material id, high 3 bits =
  random shade for color variety. A 1-cell border (id 31) surrounds it, so the hot loop needs
  no bounds checks.
- The map is split into 16 x 16 chunks. A chunk is only simulated if something changed in it or
  next to it, so idle sand costs almost nothing.
- Per-cell logic is table driven (`kind_of`, `enter`, `rise`, ...) and the sand/liquid
  movement is inlined in one loop. Randomness comes from a precomputed table, not `randi()`.
- Drawing is done by a shader (`world_view.gdshader`): the simulation only writes `_grid`. The
  grid bytes are uploaded as one `R8` texture (1 byte per cell, only when something changed) and
  the shader looks the colors up in a 256 x 1 palette texture. No color is computed in GDScript.

## Threading

When multithreading is on:

1. The whole tick runs on a dedicated thread (`SimThread`), so it overlaps the main thread's
   rendering and UI. You see each tick one frame later.
2. Inside a tick, awake chunks are spread over `WorkerThreadPool` workers in 4 checkerboard
   phases. Chunks of the same phase are a full chunk (16 cells) apart, and no reaction reaches
   further than 6 cells, so they never touch each other.
3. The main thread only edits the grid while the simulation thread is idle: brush strokes,
   fills, undo, save and load are queued as commands and applied between ticks.

One Godot detail worth knowing: undo snapshots (`_grid.duplicate()`) share their memory with the
live grid until the first write, and that first write copies the whole buffer. If several worker
threads trigger that copy at once the array gets corrupted, so `SandWorld._physics_process`
writes to `_grid` once per frame on the main thread to force the copy early. Do not remove that
line.
