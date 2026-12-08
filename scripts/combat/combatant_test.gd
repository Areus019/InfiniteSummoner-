extends Node2D

const CombatantScene: PackedScene = preload("res://scenes/combat/combatant.tscn")
const CharacterStateResource = preload("res://scripts/characters/character_state.gd")
const CharacterDefinitionResource = preload("res://data/characters/character_definition.gd")
const CharacterProgressionResource = preload("res://data/characters/character_progression_data.gd")

var _checks_run: int = 0
var _checks_passed: int = 0
var _movement_started_count: int = 0
var _movement_stopped_count: int = 0


func _ready() -> void:
	_run_tests()


func _run_tests() -> void:
	var ally: Combatant = CombatantScene.instantiate() as Combatant
	var enemy: Combatant = CombatantScene.instantiate() as Combatant
	_check("Both combatant scenes instantiate", ally != null and enemy != null)
	if ally == null or enemy == null:
		_finish()
		return

	add_child(ally)
	add_child(enemy)
	ally.global_position = Vector2(64.0, 128.0)
	enemy.global_position = Vector2(320.0, 128.0)
	ally.combatant_id = &"test_ally"
	ally.display_name = "Test Ally"
	ally.faction = Combatant.Faction.ALLY
	enemy.combatant_id = &"test_enemy"
	enemy.display_name = "Test Enemy"
	enemy.faction = Combatant.Faction.ENEMY

	ally.set_character_state(_create_character_state(&"test_ally", "Test Ally"))
	enemy.set_character_state(_create_character_state(&"test_enemy", "Test Enemy"))

	_check(
		"Combatants are assigned ally and enemy factions",
		ally.faction == Combatant.Faction.ALLY and enemy.faction == Combatant.Faction.ENEMY
	)
	_check(
		"Combatants are placed at different positions",
		ally.global_position != enemy.global_position
	)
	_check("Both combatants are initially alive", ally.is_alive() and enemy.is_alive())

	ally.movement_started.connect(_on_movement_started)
	ally.movement_stopped.connect(_on_movement_stopped)
	enemy.movement_started.connect(_on_movement_started)
	enemy.movement_stopped.connect(_on_movement_stopped)

	ally.move_to(Vector2(128.0, 128.0))
	_check("Ally movement starts", _movement_started_count == 1)
	ally.stop_movement()
	_check("Ally movement stops", _movement_stopped_count == 1)

	enemy.move_to(Vector2(384.0, 128.0))
	_check("Enemy movement starts", _movement_started_count == 2)
	enemy.stop_movement()
	_check("Enemy movement stops", _movement_stopped_count == 2)

	_finish()


func _create_character_state(
	character_id: StringName,
	character_name: String
) -> CharacterStateResource:
	var definition: CharacterDefinitionResource = CharacterDefinitionResource.new()
	definition.character_id = character_id
	definition.character_name = character_name
	definition.progression = CharacterProgressionResource.new()
	return CharacterStateResource.new(definition)


func _on_movement_started(_destination: Vector2) -> void:
	_movement_started_count += 1


func _on_movement_stopped() -> void:
	_movement_stopped_count += 1


func _check(test_name: String, condition: bool) -> void:
	_checks_run += 1
	if condition:
		_checks_passed += 1
		print("PASS | " + test_name)
	else:
		push_error("FAIL | " + test_name)


func _finish() -> void:
	print("RESULT | %d/%d checks passed" % [_checks_passed, _checks_run])
