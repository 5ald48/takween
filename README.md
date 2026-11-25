# Takween

A falling-sand sandbox for Godot 4, written in pure GDScript (no shaders, no C#, no native code).
Paint sand, water, lava, acid and more, then watch the materials react to each other.

- Engine: Godot 4.7, GL Compatibility renderer
- Map: 480 x 320 cells, drawn at 2x (960 x 640 on screen), zoomable
- 21 materials, 4 drawing tools, undo/redo, 3 save slots, optional multithreading

## Running

1. Open this folder in Godot 4 (`project.godot`).
2. Press **F5**. The main scene is `main.tscn`.

If the editor asks to reload files after an external change, accept.

## Documentation

Everything else lives in [`docs/`](docs/):

| File | Contents |
|---|---|
| [`PROJECT_OVERVIEW.md`](docs/PROJECT_OVERVIEW.md) | What the project is and an index of the docs |
| [`CONTROLS.md`](docs/CONTROLS.md) | Keyboard and mouse controls, tools |
| [`MATERIALS.md`](docs/MATERIALS.md) | Behavior of every material, how to add one |
| [`ARCHITECTURE.md`](docs/ARCHITECTURE.md) | Scene tree, folders, data flow, design rules |
| [`SYSTEMS.md`](docs/SYSTEMS.md) | How the simulation, undo and save/load work |
| [`PERFORMANCE.md`](docs/PERFORMANCE.md) | Measurements and threading |
| [`TODO.md`](docs/TODO.md) | Planned work |
| [`BUGS.md`](docs/BUGS.md) | Known bugs and limitations |
| [`DEVELOPMENT_LOG.md`](docs/DEVELOPMENT_LOG.md) | History of changes |
