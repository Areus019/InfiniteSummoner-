extends Node2D

const CombatantScene: PackedScene = preload("res://scenes/combat/combatant.tscn")
const CharacterDefinitionResource = preload("res://data/characters/character_definition.gd")
const CharacterStateResource = preload("res://scripts/characters/character_state.gd")
const FoundationDefinition: CharacterDefinitionResource = preload(
	"res://data/characters/foundation_example.tres"
)

const ALLY_ONE_ID: StringName = &"milestone_28_ally_one"
const ALLY_TWO_ID: StringName = &"milestone_28_ally_two"
const ENEMY_ONE_ID: StringName = &"milestone_28_enemy_one"
const ENEMY_TWO_ID: StringName = &"milestone_28_enemy_two"

var _encounter: CombatEncounter
var _tactical_command_controller: TacticalCommandController
var _tactical_input_controller: TacticalInputController
var _tactical_hud: TacticalHUD
var _allies: Node2D
var _enemies: Node2D
var _spawned_combatants: Array[Combatant] = []


func _ready() -> void:
	_encounter = get_node_or_null("CombatEncounter") as CombatEncounter
	_tactical_command_controller = (
		get_node_or_null("TacticalCommandController") as TacticalCommandController
	)
	_tactical_input_controller = (
		get_node_or_null("TacticalInputController") as TacticalInputController
	)
	_tactical_hud = get_node_or_null("TacticalHUD") as TacticalHUD
	_allies = get_node_or_null("Combatants/Allies") as Node2D
	_enemies = get_node_or_null("Combatants/Enemies") as Node2D
	if (
		not is_instance_valid(_encounter)
		or not is_instance_valid(_tactical_command_controller)
		or not is_instance_valid(_tactical_input_controller)
		or not is_instance_valid(_tactical_hud)
		or not is_instance_valid(_allies)
		or not is_instance_valid(_enemies)
	):
		push_error(
			"Combat scene is missing its encounter, tactical UI/controllers, or faction containers."
		)
		return

	if not _tactical_command_controller.set_encounter(_encounter):
		push_error("Combat scene failed to assign the TacticalCommandController encounter.")
		return
	if not _tactical_input_controller.set_tactical_command_controller(
		_tactical_command_controller
	):
		push_error("Combat scene failed to configure the TacticalInputController.")
		return
	if not _tactical_hud.configure(
		_tactical_input_controller,
		_tactical_command_controller
	):
		push_error("Combat scene failed to configure the TacticalHUD.")
		return

	if not _encounter.encounter_ended.is_connected(_on_encounter_ended):
		_encounter.encounter_ended.connect(_on_encounter_ended)
	_start_demo_encounter()


func get_tactical_command_controller() -> TacticalCommandController:
	if not is_instance_valid(_tactical_command_controller):
		return null
	return _tactical_command_controller


func get_tactical_input_controller() -> TacticalInputController:
	if not is_instance_valid(_tactical_input_controller):
		return null
	return _tactical_input_controller


func _start_demo_encounter() -> void:
	var ally_one: Combatant = _create_combatant(
		ALLY_ONE_ID,
		"Demo Ally 1",
		Combatant.Faction.ALLY,
		_allies,
		Vector2(320.0, 280.0),
		160.0,
		48.0,
		60
	)
	var ally_two: Combatant = _create_combatant(
		ALLY_TWO_ID,
		"Demo Ally 2",
		Combatant.Faction.ALLY,
		_allies,
		Vector2(320.0, 440.0),
		160.0,
		48.0,
		60
	)
	var enemy_one: Combatant = _create_combatant(
		ENEMY_ONE_ID,
		"Demo Enemy 1",
		Combatant.Faction.ENEMY,
		_enemies,
		Vector2(960.0, 280.0),
		160.0,
		48.0,
		20
	)
	var enemy_two: Combatant = _create_combatant(
		ENEMY_TWO_ID,
		"Demo Enemy 2",
		Combatant.Faction.ENEMY,
		_enemies,
		Vector2(960.0, 440.0),
		160.0,
		48.0,
		20
	)
	if ally_one == null or ally_two == null or enemy_one == null or enemy_two == null:
		_cleanup_failed_initialization()
		return

	for combatant in _spawned_combatants:
		var combatant_ai: CombatAI = _encounter.register_combatant(combatant)
		if (
			not is_instance_valid(combatant_ai)
			or _encounter.get_ai_for(combatant) != combatant_ai
		):
			push_error("Combat scene failed to register %s." % combatant.display_name)
			_cleanup_failed_initialization()
			return
		var faction_container: Node2D = (
			_allies
			if combatant.faction == Combatant.Faction.ALLY
			else _enemies
		)
		print("Registered %s in %s." % [combatant.display_name, faction_container.name])

	if not _encounter.start_encounter():
		push_error("Combat scene could not start the encounter.")
		_cleanup_failed_initialization()
		return

	print("Combat encounter started with two allies and two enemies.")


func _create_combatant(
	combatant_id: StringName,
	unit_name: String,
	unit_faction: Combatant.Faction,
	faction_container: Node2D,
	unit_position: Vector2,
	unit_movement_speed: float,
	unit_attack_range: float,
	unit_attack_damage: int
) -> Combatant:
	var combatant_node: Node = CombatantScene.instantiate()
	var combatant: Combatant = combatant_node as Combatant
	if combatant == null:
		if is_instance_valid(combatant_node):
			combatant_node.queue_free()
		push_error("Combat scene failed to instantiate a Combatant.")
		return null

	var character_state: CharacterStateResource = _create_character_state(
		combatant_id,
		unit_name
	)
	if not is_instance_valid(character_state):
		combatant.queue_free()
		return null

	combatant.combatant_id = combatant_id
	combatant.display_name = unit_name
	combatant.faction = unit_faction
	combatant.position = unit_position
	combatant.movement_speed = unit_movement_speed
	combatant.attack_range = unit_attack_range
	combatant.attack_damage = unit_attack_damage
	combatant.set_character_state(character_state)
	if not combatant.is_alive():
		push_error("Combat scene failed to assign a living CharacterState.")
		combatant.queue_free()
		return null

	faction_container.add_child(combatant)
	_spawned_combatants.append(combatant)
	if not combatant.is_inside_tree():
		push_error("Combat scene could not add a Combatant to its faction container.")
		return null
	if not _tactical_input_controller.register_combatant_input(combatant):
		push_error("Combat scene failed to register a Combatant input hitbox.")
		return null

	return combatant


func _create_character_state(
	character_id: StringName,
	character_name: String
) -> CharacterStateResource:
	if FoundationDefinition.progression == null:
		push_error("Foundation example definition has no progression data.")
		return null

	var definition: CharacterDefinitionResource = (
		FoundationDefinition.duplicate(true) as CharacterDefinitionResource
	)
	if definition == null or definition.progression == null:
		push_error("Combat scene failed to duplicate the Foundation character definition.")
		return null

	definition.character_id = character_id
	definition.character_name = character_name
	var character_state: CharacterStateResource = CharacterStateResource.new(definition)
	if (
		not is_instance_valid(character_state)
		or not character_state.is_alive
		or character_state.current_health <= 0
	):
		push_error("Combat scene failed to create a valid CharacterState.")
		return null

	return character_state


func _cleanup_failed_initialization() -> void:
	if is_instance_valid(_encounter):
		if _encounter.state == CombatEncounter.EncounterState.ACTIVE:
			_encounter.end_encounter()
		for combatant in _spawned_combatants:
			if is_instance_valid(combatant):
				_encounter.unregister_combatant(combatant)
				combatant.queue_free()
	_spawned_combatants.clear()


func _on_encounter_ended(outcome: int) -> void:
	match outcome:
		CombatEncounter.Outcome.ALLY_VICTORY:
			print("Combat encounter ended: Ally victory.")
		CombatEncounter.Outcome.ENEMY_VICTORY:
			print("Combat encounter ended: Enemy victory.")
		CombatEncounter.Outcome.DRAW:
			print("Combat encounter ended: Draw.")
		CombatEncounter.Outcome.ABORTED:
			print("Combat encounter ended: Aborted.")
		_:
			push_error("Combat encounter ended with an unknown outcome: %d." % outcome)
