# Infinite Summoner

Mobile autonomous squad RPG prototype.

## Technology
- Godot 4
- GDScript
- Android
- GitHub Copilot

## Target First Vertical Slice
- Five allied characters
- Two enemy types
- Autonomous combat
- Four tactical commands
- Pause and resume
- Permanent character death
- Local save system

## Current Limitations
- `CharacterActivityScheduler` currently observes `WorldClock` advancement but does not decrement activity durations.
- `WorldClock` activity completion and checkpoint events require future chronological ordering.
- `CombatSceneController` creates `CharacterState` instances independently of `CharacterRoster` (currently a 2v2 demo encounter rather than a 5-ally squad).
- Combat statistics (`Combatant` damage, range, movement speed) are not fully integrated with `CharacterState` attributes (`attack`, `defense`, `speed`).
- `SkillDefinition` is only a data foundation without runtime skill execution.
- No save/load system exists.
- Existing tests are individual Godot test scenes.

## Development Principle
Implement one system at a time.
Test each system in Godot before continuing.
