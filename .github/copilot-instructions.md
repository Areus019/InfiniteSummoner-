# Infinite Summoner — Copilot Instructions

Follow [AGENTS.md](../AGENTS.md) as the shared instruction source for all coding agents in this repository.

## Technology & Conventions

- Godot 4.x (`4.7`, GL Compatibility), typed GDScript, Android target, Windows development environment.
- Separate data (`data/` `Resource` classes) from runtime logic (`scripts/`, `scenes/`).
- Avoid unnecessary plugins/dependencies; optimize for low-end Android; use simple placeholder graphics.

## Current Codebase Context

- **Autoloads:** `WorldClock` -> `CharacterRoster` -> `CharacterActivityScheduler`.
- **Implemented:** Character state/progression (`CharacterState`), `WorldClock`, `CharacterRoster`, `CharacterActivityState`, `CharacterActivityScheduler` (roster sync + clock observation only), and a 2v2 autonomous combat demo (`scenes/combat/combat_encounter_scene.tscn`) with `focus_target`, `hold_position`, and `clear_command` / `clear_focus`.
- **Incomplete / Planned:** `CharacterActivityScheduler` duration decrements & chronological event ordering, `SkillDefinition` runtime execution, `CharacterState` stat integration into `Combatant`, `CharacterRoster` integration in `CombatSceneController`, and local save/load.

## Workflow & Verification Rules

- Work incrementally; explain major architectural changes before making them.
- Identify script, scene, and Autoload dependencies before editing.
- Never overwrite unrelated files or `project.godot` settings outside task scope.
- Do not implement gacha, base management, crafting, research, multiplayer, or monetization unless explicitly requested.
- Do not claim code has been tested unless it has actually been executed in Godot (see [docs/development-workflow.md](../docs/development-workflow.md) for test scenes).
