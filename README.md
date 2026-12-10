
# Infinite Summoner

A mobile autonomous squad RPG prototype built with Godot 4.

## Development
- Engine: Godot 4 (target `4.7`, GL Compatibility renderer)
- Language: GDScript
- Platform: Android
- Development assistance: GitHub Copilot

## Current Implementation Status
- **Main scene:** [scenes/main/main.tscn](./scenes/main/main.tscn) (placeholder title label only).
- **Autoloads:** `WorldClock` ([scripts/world/world_clock.gd](./scripts/world/world_clock.gd)), `CharacterRoster` ([scripts/characters/character_roster.gd](./scripts/characters/character_roster.gd)), and `CharacterActivityScheduler` ([scripts/characters/character_activity_scheduler.gd](./scripts/characters/character_activity_scheduler.gd)).
- **Character & Skill Data:** `CharacterDefinition`, `CharacterProgressionData`, `CharacterStatRangeData`, `SkillDefinition`, and `CharacterState` (health, experience/leveling, stamina/mana, permanent death, learned skills, and skill proficiency).
- **World & Roster:** `WorldClock` (12x game-time rate, 0.5x–4x speeds, pause/resume, 6-hour checkpoints, 48-hour offline progression cap) and `CharacterRoster` (in-memory character registry).
- **Activities:** `CharacterActivityState` (`AVAILABLE`, `TRAINING`, `RESTING` state and duration tracking) and `CharacterActivityScheduler` (tracks roster records and observes `WorldClock` advancement).
- **Autonomous Combat Demo:** [scenes/combat/combat_encounter_scene.tscn](./scenes/combat/combat_encounter_scene.tscn) runs a 2v2 encounter with autonomous pursuit/attacks, selection rings, health bars, tactical commands (`focus_target`, `hold_position`, `clear_command` / `clear_focus`), HUD feedback, and an encounter outcome overlay.

## Current Limitations
- **Activity duration processing:** `CharacterActivityScheduler` currently observes `WorldClock` advancement and updates its last observed game time, but does not decrement `CharacterActivityState` durations or complete/start activities.
- **Chronological event ordering:** `WorldClock` activity completion and checkpoint events require future chronological ordering.
- **Roster & combat decoupling:** `CombatSceneController` ([scripts/combat/combat_scene_controller.gd](./scripts/combat/combat_scene_controller.gd)) creates `CharacterState` instances independently of `CharacterRoster` and `CharacterActivityScheduler`.
- **Combat stat integration:** `Combatant` uses its own exported `attack_damage`, `attack_range`, and `movement_speed` values rather than integrating `CharacterState` `attack`, `defense`, and `speed` attributes.
- **Skill system scope:** `SkillDefinition` ([data/skills/skill_definition.gd](./data/skills/skill_definition.gd)) is only a data/validation foundation; no skill assets, cooldown runtime, targeting, or combat execution exist yet.
- **Persistence:** No save/load system exists.
- **Test execution:** Existing tests are individual Godot test scenes rather than an automated command-line test suite.

## Running Tests
To run assertions without command-line access, open any of the following scenes in the Godot editor and choose **Run Current Scene** (F6):

- [scenes/characters/character_foundation_test.tscn](./scenes/characters/character_foundation_test.tscn) — character stats, progression, permanent death, and `SkillDefinition` validation
- [scenes/world/world_clock_test.tscn](./scenes/world/world_clock_test.tscn) — `WorldClock` accumulation, speed, checkpoints, offline cap, and pause behavior
- [scenes/characters/character_roster_test.tscn](./scenes/characters/character_roster_test.tscn) — `CharacterRoster` registration, lookup, and removal
- [scenes/characters/character_activity_state_test.tscn](./scenes/characters/character_activity_state_test.tscn) — `CharacterActivityState` transitions and duration math
- [scenes/characters/character_activity_scheduler_test.tscn](./scenes/characters/character_activity_scheduler_test.tscn) — `CharacterActivityScheduler` roster sync and `WorldClock` observation
- [scenes/combat/combatant_test.tscn](./scenes/combat/combatant_test.tscn) — combatant movement, AI, encounter lifecycle, tactical commands, HUD, and outcome presentation
