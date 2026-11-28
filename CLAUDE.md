# CLAUDE.md — Godot Project Guidelines

Read this file before starting any task and follow it throughout development.
Project-specific facts live in section 1.

## 1. Project Information

- Game: **Takween** (folder name: `sandfall`). Falling-sand sandbox. Core loop: paint materials onto a 480 x 320 cell map and watch them react (30 materials, 4 tools, undo/redo, 3 save slots).
- Engine: Godot 4.7 (`config/features` in `project.godot` is the source of truth; re-check it).
- Language: GDScript (no C#, no native code by design). Shaders are allowed: the map is drawn by `features/world/world_view.gdshader`.
- Renderer: `gl_compatibility` (required for web export).
- Targets: Windows first; Web (itch.io / CrazyGames) possible. Web is single-threaded: multithreading turns itself off.
- Viewport and art style: 1280x720, stretch `canvas_items` / `expand`, pixel map drawn at 2x.
- Godot executable: `<FILL IN: full path, e.g. C:\Godot\Godot_v4.7-stable_win64_console.exe>`
  (use this for headless checks; do not assume `godot` is on PATH)
- Treat the real project files as the source of truth. Never assume a system exists without inspecting it.
- Known constraint: do not remove the `_grid[0] = BORDER` write in `SandWorld._physics_process` (see `docs/PERFORMANCE.md`, Threading).
- Quick check script: `<godot> --headless --path . --script res://tools/check.gd` (exits non-zero on failure).

## 2. Language and Communication

- Talk to the user in Gulf Arabic.
- Code, identifiers, code comments, commit messages and `docs/` are written in English.
- Player-facing text uses `tr()` keys (see skill reference `arabic-rtl.md`). The project is not localized yet: see `docs/TODO.md`.

## 3. Before Starting a Task

1. Read this file, then inspect the project structure and the files relevant to the task.
2. Read relevant files in `docs/` if they exist.
3. Run `git status`. If there are uncommitted user changes, do not mix them into your work.
4. Understand existing systems before changing them.
5. Large tasks or changes touching several systems: present a short plan and wait for approval.
6. Small, clear tasks: proceed without ceremony.

## 4. Coding Standards

- Static typing everywhere: typed variables, parameters, return types, `Array[T]`, `Dictionary[K, V]` (4.4+).
- Follow Godot naming and the script order in the skill's `gdscript.md`.
- Small, modular scripts. Reuse existing systems; no duplicate functionality.
- "Call down, signal up." Signals for cross-system communication; avoid tight coupling.
- Do not rename files, nodes, public variables or methods without a clear reason.
- No unnecessary abstractions.

## 5. Change Management

- Modify only the files the task needs. Do not rewrite a system to make a small change.
- Do not alter unrelated behavior. Report unrelated bugs instead of fixing them silently.
- Move or rename files only in a way that keeps `.uid` files with them (prefer the editor's FileSystem dock).
- Never hand-write `.uid`, `.import`, `.godot/` content, or `[input]` events in `project.godot`.
- Do not delete important files or data without explicit approval.

## 6. Testing and Verification

After each task:

1. Run headless checks with the executable from section 1:
   - `<godot> --headless --path . --quit` (load project, surface script errors)
   - `<godot> --headless --path . --quit-after 120` (run ~120 frames)
   - `<godot> --headless --path . --script res://tools/check.gd` (project checks)
2. Run existing automated tests if the project has any (see skill reference `testing.md`).
3. Read the **first** error, not the last. Fix errors you introduced.
4. Never claim something works unless it was run or carefully traced.
5. List what still needs manual checking in the editor (F5, which scene, what to look for).

## 7. Git

- Work on a feature branch, not directly on `main`, unless the user says otherwise.
- After a task is completed and verified: check `git status` and `git diff`, stage only task-related files, commit with a short descriptive message, report hash + message.
- Commit `.uid` files and `export_presets.cfg`. Ignore `.godot/` and any keystore or credential.
- **Never push**, and never run `git reset --hard`, `git clean`, force operations, or rewrite history without explicit approval.
- No `git add .` blindly. If there is no repo or no initial commit, explain what setup is needed first.
- If validation fails, do not commit; explain the problem.

## 8. Documentation (keep it light)

Docs live in `docs/` (overview, architecture, systems, materials, controls, performance, TODO, bugs, development log).

- Update affected docs after each task. Never mark a feature done unless implemented and verified.
- Do not trust old docs over current code.

## 9. Skills

- The Godot skill is in `.claude/skills/godot/`. Use it for any Godot work; open only the reference files the task needs.
- Priority when instructions conflict: **the user's request > this file (workflow, git, language) > the skill (Godot API and patterns)**.
- Do not assume other skills exist. Do not paste skill contents into docs.

## 10. Conversations

- One major system per conversation; start a new one when the topic changes or it gets long.
- At the start of a new conversation: read this file, relevant docs, then the current code. Do not rely on chat history.

## 11. Task Summary (end of every task, concise, in Arabic)

- What was implemented
- Files created or modified
- Tests/checks run and their results
- Known issues and manual steps left
- Commit hash (if any)

**Core principle:** inspect before changing, make the smallest appropriate change, verify it, update docs, commit. Never guess or claim success without verification.
