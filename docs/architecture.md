# Infinite Summoner Architecture

This document describes the **actual implemented architecture**, Autoload dependencies, system responsibilities, incomplete foundations, and planned features based on the current source files.

## Directory Layout

- `data/`: Godot `Resource` definitions and `.tres` data assets.
  - `data/characters/`: `CharacterDefinition`, `CharacterProgressionData`, `CharacterStatRangeData`, `foundation_example.tres`, `foundation_progression.tres`.
  - `data/skills/`: `SkillDefinition` (`skill_definition.gd`).
  - `data/enemies/`, `data/stages/`: Placeholder directories (`.gitkeep` only).
- `scripts/`: Runtime GDScript systems and test runners.
  - `scripts/characters/`: `CharacterState`, `CharacterRoster`, `CharacterActivityState`, `CharacterActivityScheduler`, and their test scripts.
  - `scripts/world/`: `WorldClock` and `world_clock_test.gd`.
  - `scripts/combat/`: `Combatant`, `CombatAI`, `CombatEncounter`, `CombatantHealthBar`, `CombatantSelectionIndicator`, `TacticalCommandController`, `TacticalInputController`, `TacticalHUD`, `EncounterOutcomePresentation`, `combat_scene_controller.gd`, and `combatant_test.gd`.
  - `scripts/ai/`, `scripts/progression/`, `scripts/systems/`: Placeholder directories (`.gitkeep` only).
- `scenes/`: Production and test `.tscn` scenes (`main/`, `combat/`, `characters/`, `world/`, `enemies/`).
- `assets/`, `ui/`: Placeholder asset/UI directories (`.gitkeep` only).

## Autoloads & Dependencies

Configured in [project.godot](../project.godot):

1. `WorldClock` (`res://scripts/world/world_clock.gd`)
2. `CharacterRoster` (`res://scripts/characters/character_roster.gd`)
3. `CharacterActivityScheduler` (`res://scripts/characters/character_activity_scheduler.gd`)

Dependency flow:
- `WorldClock` and `CharacterRoster` have no Autoload dependencies.
- `CharacterActivityScheduler._ready()` connects to `CharacterRoster.character_registered`, `CharacterRoster.character_removed`, and `WorldClock.time_advanced_with_source`, reads `WorldClock.game_time_seconds`, and syncs existing characters from `CharacterRoster.get_all_characters()`.

## Implemented Systems

### 1. Character State & Progression
- **Files:** `data/characters/character_definition.gd`, `data/characters/character_progression_data.gd`, `data/characters/character_stat_range_data.gd`, `scripts/characters/character_state.gd`.
- **Responsibilities:**
  - `CharacterState` (`RefCounted`) initializes from a `CharacterDefinition` (requiring `progression`, optionally rolling stats from `stat_ranges`), locks `character_id`, and tracks `level`, `experience`, `current_health`/`max_health`, `attack`, `defense`, `speed`, `current_stamina`/`max_stamina`, `current_mana`/`max_mana`, `is_alive`, `permanently_dead`, `learned_skill_ids`, and `skill_proficiency`.
  - Supports `apply_damage`, `heal`, `mark_permanently_dead`, multi-level `gain_experience`, `consume_stamina`, `consume_mana`, `learn_skill`, `forget_skill`, `has_learned_skill`, and `record_skill_use`.

### 2. World Simulation (`WorldClock`)
- **File:** `scripts/world/world_clock.gd`.
- **Responsibilities:**
  - Runs with `Node.PROCESS_MODE_ALWAYS`.
  - Advances game time at `12.0` game seconds per real second (`GAME_SECONDS_PER_REAL_SECOND`), supporting `[0.5, 1.0, 2.0, 4.0]` simulation speeds.
  - Emits `checkpoint_reached` every `6` game hours (`21600.0` game seconds), guarded by `MAX_CHECKPOINTS_PER_ADVANCEMENT = 256`.
  - Supports `apply_offline_progression(elapsed_real_seconds)` capped at `48` real hours (`172800.0` seconds), rejecting non-finite/negative inputs and paused states.
  - Synchronizes `pause_simulation()` and `resume_simulation()` with `get_tree().paused`, emitting `simulation_pause_changed`.
  - Emits `time_advanced` and `time_advanced_with_source` (`ACTIVE_SIMULATION` or `OFFLINE_PROGRESSION`).

### 3. Character Roster (`CharacterRoster`)
- **File:** `scripts/characters/character_roster.gd`.
- **Responsibilities:**
  - Persistent in-memory `Dictionary[StringName, CharacterState]` for the running session.
  - Validates `is_instance_valid`, `is_initialized`, and non-empty/non-whitespace `character_id`; prevents duplicate IDs for distinct instances; emits `character_registered` and `character_removed`.

### 4. Activity Tracking (`CharacterActivityState` & `CharacterActivityScheduler`)
- **Files:** `scripts/characters/character_activity_state.gd`, `scripts/characters/character_activity_scheduler.gd`.
- **Responsibilities:**
  - `CharacterActivityState` (`RefCounted`) models `AVAILABLE`, `TRAINING`, and `RESTING` states, validates start/duration inputs, and provides `update_remaining_duration(elapsed_game_seconds)`, `is_completed()`, `complete_activity()`, and `cancel_activity()`.
  - `CharacterActivityScheduler` maintains one `CharacterActivityState` per registered `CharacterRoster` character, exposes `is_available(character_id)` (requiring `AVAILABLE`, `is_alive`, and `not permanently_dead`), and validates `WorldClock.time_advanced_with_source` events.

### 5. Autonomous Combat & Tactical Commands
- **Files:** `scripts/combat/*`, `scenes/combat/*`.
- **Responsibilities:**
  - `CombatEncounter` registers `Combatant` nodes, spawns per-unit `CombatAI` children, manages `NOT_STARTED -> ACTIVE -> ENDED`, and emits `encounter_ended` (`ALLY_VICTORY`, `ENEMY_VICTORY`, `DRAW`, `ABORTED`).
  - `CombatAI` evaluates targets every `0.1s` (`PURSUIT_EVALUATION_INTERVAL`), pursues the nearest living opponent (or a focused target), attacks when within `attack_range` and off `attack_cooldown_seconds`, and respects `hold_position` and `clear_tactical_command`.
  - `TacticalInputController` handles `Area2D` (`TacticalInputHitbox`) tap/click selection for allies and enemies, updates `CombatantSelectionIndicator`, and delegates the currently implemented tactical commands (`focus_target`, `hold_position`, `clear_command` / `clear_focus`) to `TacticalCommandController`.
  - `TacticalHUD` displays selected ally/enemy, command feedback, and `Hold Position` / `Clear Command` buttons. `EncounterOutcomePresentation` shows the end-of-encounter modal overlay.
  - `combat_scene_controller.gd` (`scenes/combat/combat_encounter_scene.tscn`) runs a 2v2 demo encounter.

## Incomplete Foundations & Current Limitations

1. **`CharacterActivityScheduler` does not process activity durations:** `_on_time_advanced_with_source` only validates incoming events and updates `_last_observed_game_time_seconds`. It does not iterate `_activity_records` to call `update_remaining_duration()`, does not complete activities, and exposes no API to start or cancel activities.
2. **`WorldClock` chronological event-ordering concern:** Currently `WorldClock._advance_game_time()` emits all crossed `checkpoint_reached` signals before emitting `time_advanced_with_source`. When `CharacterActivityScheduler` is extended to process durations and emit activity-completion events (especially across offline or multi-checkpoint time jumps), checkpoint and activity-completion events will require explicit chronological ordering.
3. **Combat/Roster decoupling:** `CombatSceneController` creates `CharacterState` instances directly from `foundation_example.tres` without registering them in `CharacterRoster` or checking `CharacterActivityScheduler.is_available()`.
4. **Combat/CharacterState stat decoupling:** `Combatant` uses its own `@export` `attack_damage`, `attack_range`, and `movement_speed` rather than reading `CharacterState.attack`, `defense`, or `speed`. `Combatant.receive_damage` passes raw damage directly to `CharacterState.apply_damage()`.
5. **Skill system is data-only:** `SkillDefinition` defines metadata, category (`ACTIVE`, `PASSIVE`, `TOGGLE`), resource type (`NONE`, `STAMINA`, `MANA`), targeting (`SELF`, `ALLY`, `ENEMY`, `AREA`), and `validate_definition()`. There are no `.tres` skill assets, cooldown runtime, or combat execution, and `CharacterState` has no stamina/mana restoration methods.
6. **No save/load system:** All runtime state (`CharacterRoster`, `CharacterState`, `WorldClock`, `CharacterActivityScheduler`) is in-memory only.
7. **Placeholder main scene:** `scenes/main/main.tscn` only displays an `"INFINITE SUMMONER"` label.

## Planned Features (Not Yet Implemented)

- Local save/load persistence (handling permanent death).
- Five-ally squad composition and multiple enemy types/stages (`data/enemies/`, `data/stages/`, `scenes/enemies/`).
- Four-command tactical slice (`Attack`, `Defend`, `Retreat`, `Regroup` in `PROJECT.md`).
- Runtime skill execution, cooldowns, and stamina/mana regeneration.
