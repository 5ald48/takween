# Development log

## 2026-11-26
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
