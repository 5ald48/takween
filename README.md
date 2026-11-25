# Sandfall

A falling-sand sandbox for Godot 4, written in pure GDScript (no shaders, no C#, no native code).
Paint sand, water, lava, acid and more, then watch the materials react to each other.

- Engine: Godot 4.7 (tested on 4.5.1 headless), GL Compatibility renderer
- Map: 480 x 320 cells, drawn at 2x (960 x 640 on screen), zoomable
- Window: 1280 x 720 (map on the left, tool panel on the right)

## Running

1. Open this folder in Godot 4 (`project.godot`).
2. Press **F5**. The main scene is `main.tscn`.

If the editor asks to reload files after an external change, accept.

## Controls

| Input | Action |
|---|---|
| Left mouse | Draw with the selected material |
| Right mouse | Erase (works with every tool) |
| Middle mouse drag | Pan the map |
| Mouse wheel | Brush size |
| Ctrl + wheel | Zoom (1x, 2x, 3x, 4x, 6x, 8x, 12x, centered on the cursor) |
| `1` - `9` | Select a material (Sand ... Acid) |
| `B` `L` `R` `G` | Tools: Brush, Line, Box, Fill |
| `[` `]` | Brush size |
| `Space` | Pause / resume |
| `N` | Advance one tick while paused (same as the Step button) |
| `C` | Clear the map |
| `Ctrl+Z` / `Ctrl+Y` | Undo / redo (24 steps) |
| `Ctrl+S` / `Ctrl+L` | Save / load the selected slot |
| `F` | Show / hide the stats bar |
| `T` | Turn multithreading on / off |
| `Home` | Reset zoom and pan |
| `F11` | Fullscreen on / off (or the Fullscreen button) |

Tools: **Brush** paints a circle, **Line** and **Box** are drag-to-draw (hold **Shift** for an
outline-only box), **Fill** flood-fills the connected region you click. Plant, Gunpowder, Ice, Snow and the newer materials
have no number key, click them in the panel.

## Materials

| Material | Behavior |
|---|---|
| Sand | Powder. Falls and piles up. Eaten by acid. |
| Water | Liquid. Spreads sideways. Feeds plants, freezes next to ice, puts out fire. |
| Stone | Static and solid. Survives explosions. Eaten by acid. |
| Wood | Static. Burns slowly. Eaten by acid. |
| Fire | Spreads to flammable neighbors, rises, dies out. Turns water into steam. |
| Oil | Light liquid that floats on water. Burns very easily. |
| Steam | Gas. Rises, then condenses back into water or fades away. |
| Lava | Thick, hot liquid. Ignites flammables. Turns into stone and steam when it meets water. |
| Acid | Liquid. Dissolves sand, stone, wood, plants, ice and gunpowder, and is used up doing it. |
| Plant | Grows through adjacent water and sprouts upward from it. Burns. |
| Gunpowder | Powder. Explodes (radius 5, stone survives) when fire or lava touches it. Explosions chain. |
| Ice | Freezes adjacent water slowly. Melts next to fire or lava. |
| Snow | Light powder. Falls and piles up, lighter than sand. |
| Dirt | Heavy powder. Sinks through sand and water. Eaten by acid. |
| Salt | Powder. Piles up like sand. Dissolves (turns into water) when it touches water. Eaten by acid. |
| Coal | Dark powder. Burns slowly when fire touches it. |
| Ash | Very light powder. Floats on water. |
| Mud | Thick liquid. Sinks through water, spreads sideways. |
| Metal | Static and solid. Acid cannot dissolve it (explosions still destroy it, only stone survives). |
| Glass | Static and solid. Made when lava melts sand. Acid cannot dissolve it. Explosions still destroy it. |
| TNT | Static block. Explodes (radius 5) when fire or lava touches it. Explosions chain. |

Heavier materials sink through lighter ones (sand sinks in water, oil floats on water, and so on).

## Save files

Three slots, stored in Godot's `user://` folder as `sandfall_slot1.save` ... `sandfall_slot3.save`.
On Windows that is `%APPDATA%\Godot\app_userdata\Sandfall\`. A save is the compressed grid
(zstd) with a small header. Loading checks the header and size and ignores unknown material
ids, and a bad or foreign file just shows a message.

## Project layout

```
main.tscn / main.gd            wires the three parts together (signals only)
features/
  simulation/
    sand_world.gd              the simulation: grid, chunks, commands, undo, save/load, threads
    sim_tables.gd              lookup tables built from the material resources
    sim_thread.gd              dedicated thread that runs the simulation tick
  world/
    world_view.tscn / .gd      draws the map, zoom/pan, turns mouse input into commands
    cursor_overlay.gd          brush outline and line/box preview
  ui/
    hud.tscn / .gd             tool panel, stats bar, toast messages (emits signals only)
    theme.tres                 project-wide theme
resources/
  material_data.gd             MaterialData resource (one per material)
  material_library.gd / .tres  the list of all materials
  materials/*.tres             sand.tres, water.tres, acid.tres, ...
```

Design rules used here:

- **Call down, signal up.** `Main` connects `Hud` -> `WorldView` / `SandWorld` with signals;
  the children never reach into their parents.
- **`SandWorld` knows nothing about rendering or UI.** It receives commands (`queue_stroke`,
  `queue_rect`, `queue_fill`, `queue_undo`, ...) and emits `frame_ready` with RGBA pixels.
- **Data lives in resources.** Toolbar buttons, colors and simulation tables are generated from
  `MaterialData` resources.

## How it works (short version)

- The grid is a `PackedByteArray`, one byte per cell: low 5 bits = material id, high 3 bits =
  random shade for color variety. A 1-cell border (id 31) surrounds it, so the hot loop needs
  no bounds checks.
- The map is split into 16 x 16 chunks. A chunk is only simulated if something changed in it or
  next to it, so idle sand costs almost nothing.
- Per-cell logic is table driven (`kind_of`, `enter`, `rise`, `col`, ...) and the sand/liquid
  movement is inlined in one loop. Randomness comes from a precomputed table, not `randi()`.
- Colors are written straight into an int32 pixel buffer and uploaded as one texture.

### Threading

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

## Performance

Measured in a headless Godot 4.5.1 on one CPU core (so threads were not measured):

| Scene | Simulation time per tick |
|---|---|
| Normal play (two spouts running, lava pool) | about 3 ms |
| Worst case (half the map full and moving) | about 20 ms |

Your numbers will differ. Turn on the stats bar (`F`) to see FPS, simulation time and the number
of awake chunks live, and press `T` to compare with and without threads.

## Adding a material

1. Create `resources/materials/<name>.tres` (copy an existing one). Set a unique `id`, `kind`,
   `density`, `movable`, colors and reaction fields.
2. Add it to `resources/material_library.tres` (both the `ext_resource` line and the
   `materials` array).
3. Add the id to `MaterialData.Id` in `resources/material_data.gd`.

Ids are stored in 5 bits: use 0 - 30. Id 31 is reserved for the border.

If the new material only needs existing behavior (a powder, a liquid, something flammable or
explosive, something acid can eat), that is all. New behavior goes in `SandWorld`: add a branch
for its `Kind` in `_simulate_chunk` and a reaction function next to `_acid_react`, `_plant` and
`_ice`. Keep reactions within a few cells of the cell they run on, because that is what makes the
parallel chunk scheduling safe.

## Known limitations

- Pure GDScript: the worst case (the whole map in motion) is limited by the interpreter. Going
  further would need C++/Rust (GDExtension), compute shaders (not available in the Compatibility
  renderer) or a smaller map.
- The UI text is English only (the default font has no Arabic glyphs). Arabic needs a font with
  those glyphs set in the theme.
- Web export is single-threaded: multithreading switches itself off there.
- `addons/ziva_agent` is a third-party editor add-on and is not part of the game.
- `sand.gdshader` (if still present) is left over from an earlier version and is not used.
