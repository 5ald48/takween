# Controls

| Input | Action |
|---|---|
| Left mouse | Draw with the selected material |
| Right mouse | Erase (works with every tool) |
| Middle mouse drag | Pan the map |
| Mouse wheel | Brush size |
| Ctrl + wheel | Zoom (1x, 2x, 3x, 4x, 6x, 8x, 12x, centered on the cursor) |
| `1` - `9` | Select a material (Sand ... Acid) |
| `B` `L` `R` `G` | Tools: Brush, Line, Box, Fill |
| `E` | Source mode on / off (or the Source mode button) |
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

## Tools

- **Brush** paints a circle.
- **Line** and **Box** are drag-to-draw. Hold **Shift** for an outline-only box.
- **Fill** flood-fills the connected region you click.
- **Source mode** (`E`) is a switch on top of the tools: while it is on, Brush, Line, Box and Fill
  create *sources* instead of plain material. A source is an indestructible block (drawn as a
  light/dark checkerboard of the material's color) that keeps pushing new cells of the selected
  material into empty neighbouring cells. Right mouse erases sources like any other cell. Void,
  acid and explosions do not destroy them. A source stops while its surroundings are full, so a
  water source never floods past what the map can hold. At most 4096 source cells exist at once
  (a Fill in source mode stops there and shows a message).

Plant, Gunpowder, Ice, Snow and the newer materials have no number key. Click them in the panel.
