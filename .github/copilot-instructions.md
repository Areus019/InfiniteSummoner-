Infinite Summoner — Copilot Instructions

You are assisting with Infinite Summoner, a mobile autonomous squad RPG prototype.

Technology

- Godot 4.x
- GDScript
- Android as the initial target platform
- 2D gameplay with a future transition to 2.5D presentation

Development Rules

1. Use Godot 4 syntax exclusively.
2. Use typed GDScript whenever practical.
3. Keep scripts modular and reusable.
4. Separate game data from gameplay logic.
5. Prefer reusable scenes and resources.
6. Avoid unnecessary plugins and dependencies.
7. Optimize for low-end Android devices.
8. Use simple placeholder graphics during development.
9. Avoid overly complicated architectures.
10. Explain where every generated file belongs.

Game Design

Combat is real-time and autonomous. Characters independently select targets, move, and attack.

The player can issue four commands:

- Attack
- Defend
- Retreat
- Regroup

Characters can permanently die. Death must be handled carefully by the save system.

Current Scope

Build only the first playable combat vertical slice.

Do not implement gacha, base management, crafting, research, multiplayer, or monetization unless explicitly requested.

AI Development Rules

- Work incrementally.
- Never overwrite unrelated project files.
- Explain changes before making major architectural modifications.
- Identify dependencies between scripts and scenes.
- Do not claim code has been tested unless it has actually been executed in Godot.
- Prioritize working, maintainable code over unnecessary complexity.