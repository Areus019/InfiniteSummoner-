# AGENTS.md

Shared instructions for all coding agents working in the **Infinite Summoner** repository.

## Project Overview

- **Engine:** Godot 4 (target `4.7`, GL Compatibility renderer)
- **Language:** GDScript (typed GDScript whenever practical)
- **Target Platform:** Android (2D gameplay with a future transition to 2.5D presentation)
- **Development Environment:** Windows (see [.vscode/settings.json](.vscode/settings.json) for a machine-specific local Godot 4 editor path)

## Engineering Rules

1. **Use Godot 4 syntax exclusively.** Follow typed GDScript conventions (`class_name`, typed arrays/dictionaries, explicit return types).
2. **Separate data from gameplay logic.** Keep configuration in `Resource` scripts/assets under `data/` and runtime behavior in `scripts/` and `scenes/`.
3. **Keep scripts modular and reusable.** Identify dependencies between scripts, scenes, and Autoloads before modifying interfaces.
4. **Optimize for low-end Android devices.** Avoid unnecessary plugins, heavy dependencies, and over-engineered abstractions; simple placeholder visuals are expected during prototype development.
5. **Preserve unrelated files.** Never overwrite unrelated project files, `.uid` files, or `project.godot` settings outside the task scope.

## Architecture & Scope Discipline

- **Autoload order matters:** `project.godot` registers `WorldClock`, `CharacterRoster`, and `CharacterActivityScheduler` in that order. `CharacterActivityScheduler` depends on `WorldClock` and `CharacterRoster` already being initialized.
- **Work incrementally:** Implement and verify one system at a time. Explain major architectural changes before making them.
- **Stay within scope:** Do not implement gacha, base management, crafting, research, multiplayer, or monetization unless explicitly requested.
- **Respect current system boundaries:** See [docs/architecture.md](docs/architecture.md) for which systems are implemented, which are incomplete foundations, and which are planned. Do not assume unimplemented integrations (such as save/load, skill execution, or `CharacterActivityScheduler` duration processing) already exist.

## Verification & Documentation

- **Never claim code was tested unless it was actually executed in Godot.** If Godot was not run, state that explicitly.
- **Run relevant test scenes** when making gameplay or system changes (see [docs/development-workflow.md](docs/development-workflow.md)).
- **Keep documentation accurate:** When changing architecture, Autoloads, test scenes, or system status, update [README.md](README.md), [PROJECT.md](PROJECT.md), and `docs/` to match the actual codebase.
