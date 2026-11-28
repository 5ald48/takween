# Project overview

**Takween** (formerly Sandfall) is a falling-sand sandbox made in Godot 4 (project targets 4.7,
GL Compatibility renderer) in pure GDScript: no shaders, no C#, no native code.

The player paints materials onto a 480 x 320 cell map and watches them interact.

## Main systems

- **Simulation**: grid of cells, chunked, table driven, optional multithreading.
- **Rendering**: the simulation produces RGBA pixels that are uploaded as one texture.
- **Tools**: Brush, Line, Box, Fill, erase, undo/redo (24 steps), 3 save slots.
- **Materials**: 21 materials defined as `MaterialData` resources (sand, water, stone, wood,
  fire, oil, steam, lava, acid, plant, gunpowder, ice, snow, dirt, salt, coal, ash, mud,
  metal, glass, TNT).
- **UI**: tool panel (tools above materials), stats bar, toast messages, Reactions tab. Pixel-art
  style (square boxes, Nearest filter) defined in `features/ui/theme.tres`.

## Docs index

| File | Contents |
|---|---|
| `CONTROLS.md` | Keyboard and mouse controls, tools |
| `MATERIALS.md` | Behavior of every material, how to add one |
| `ARCHITECTURE.md` | Scene tree, folders, data flow, design rules |
| `SYSTEMS.md` | How each system works (tick, chunks, undo, save/load, view) |
| `PERFORMANCE.md` | Measurements, why it is fast, threading |
| `DEVELOPMENT_LOG.md` | History of changes |
| `TODO.md` | Planned work |
| `BUGS.md` | Known bugs and limitations |
