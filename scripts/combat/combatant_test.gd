extends Node2D

const CombatantScene: PackedScene = preload("res://scenes/combat/combatant.tscn")
const CombatAIResource = preload("res://scripts/combat/combat_ai.gd")
const CombatEncounterResource = preload("res://scripts/combat/combat_encounter.gd")
const TacticalCommandControllerResource = preload(
	"res://scripts/combat/tactical_command_controller.gd"
)
const TacticalInputControllerResource = preload(
	"res://scripts/combat/tactical_input_controller.gd"
)
const CombatEncounterScene: PackedScene = preload(
	"res://scenes/combat/combat_encounter_scene.tscn"
)
const TacticalHUDScene: PackedScene = preload("res://scenes/combat/tactical_hud.tscn")
const EncounterOutcomePresentationScene: PackedScene = preload(
	"res://scenes/combat/encounter_outcome_presentation.tscn"
)
const CharacterStateResource = preload("res://scripts/characters/character_state.gd")
const CharacterDefinitionResource = preload("res://data/characters/character_definition.gd")
const CharacterProgressionResource = preload("res://data/characters/character_progression_data.gd")

const MAX_MOVEMENT_PHYSICS_FRAMES: int = 120
const DESTINATION_TOLERANCE: float = 1.0
const AI_UPDATE_INTERVAL: float = 0.1

var _checks_run: int = 0
var _checks_passed: int = 0
var _movement_started_count: int = 0
var _movement_stopped_count: int = 0
var _destination_reached_count: int = 0
var _attack_signal_count: int = 0
var _last_attack_target: Combatant
var _last_attack_damage: int


func _ready() -> void:
	await _run_tests()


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
	ally.destination_reached.connect(_on_destination_reached)
	enemy.movement_started.connect(_on_movement_started)
	enemy.movement_stopped.connect(_on_movement_stopped)
	enemy.destination_reached.connect(_on_destination_reached)

	ally.move_to(Vector2(128.0, 128.0))
	_check("Ally movement starts", _movement_started_count == 1)
	ally.stop_movement()
	_check("Ally movement stops", _movement_stopped_count == 1)

	enemy.move_to(Vector2(384.0, 128.0))
	_check("Enemy movement starts", _movement_started_count == 2)
	enemy.stop_movement()
	_check("Enemy movement stops", _movement_stopped_count == 2)

	var starting_position: Vector2 = ally.global_position
	var destination: Vector2 = Vector2(164.0, 128.0)
	var initial_distance: float = starting_position.distance_to(destination)
	var stopped_count_before_travel: int = _movement_stopped_count
	var reached_count_before_travel: int = _destination_reached_count
	ally.move_to(destination)
	_check("Living combatant starts travel", _movement_started_count == 3)

	var moved_toward_destination: bool = false
	var reached_destination: bool = false
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		var distance_to_destination: float = ally.global_position.distance_to(destination)
		if (
			ally.global_position.distance_to(starting_position) > 0.1
			and distance_to_destination < initial_distance
		):
			moved_toward_destination = true
		if distance_to_destination <= DESTINATION_TOLERANCE:
			reached_destination = true
		if _movement_stopped_count > stopped_count_before_travel:
			break

	_check("Living combatant moves toward the destination", moved_toward_destination)
	_check("Combatant reaches the destination within tolerance", reached_destination)
	_check(
		"Movement stops after reaching the destination",
		_movement_stopped_count == stopped_count_before_travel + 1
			and ally.velocity == Vector2.ZERO
	)
	_check(
		"Destination reached signal is emitted",
		_destination_reached_count == reached_count_before_travel + 1
	)

	var dead_state: CharacterStateResource = _create_character_state(
		&"dead_test_character",
		"Dead Test Character"
	)
	dead_state.apply_damage(dead_state.max_health)
	_check(
		"Test CharacterState is permanently dead after lethal damage",
		not dead_state.is_alive and dead_state.permanently_dead
	)
	enemy.set_character_state(dead_state)
	var enemy_position: Vector2 = enemy.global_position
	var movement_started_before_dead_command: int = _movement_started_count
	enemy.move_to(enemy_position + Vector2(96.0, 0.0))
	_check(
		"Dead combatant does not start movement",
		_movement_started_count == movement_started_before_dead_command
	)
	for _frame in range(2):
		await get_tree().physics_frame
	_check(
		"Dead combatant remains stationary",
		enemy.global_position == enemy_position and enemy.velocity == Vector2.ZERO
	)

	_run_target_selection_tests(ally, enemy)
	await _run_pursuit_tests()
	_run_attack_tests()
	await _run_autonomous_attack_tests()
	await _run_focused_target_tests()
	await _run_target_lifecycle_tests()
	await _run_multi_combatant_engagement_tests()
	await _run_combat_encounter_tests()
	await _run_encounter_outcome_presentation_tests()
	await _run_tactical_command_controller_tests()
	await _run_hold_position_command_tests()
	await _run_tactical_input_controller_tests()
	await _run_combat_scene_integration_tests()
	await _run_health_feedback_tests()
	_finish()


func _run_health_feedback_tests() -> void:
	var character_state: CharacterStateResource = _create_character_state(
		&"health_signal_test",
		"Health Signal Test"
	)
	var state_changes: Array[Vector2i] = []
	character_state.health_changed.connect(_on_health_change_recorded.bind(state_changes))

	character_state.apply_damage(15)
	_check(
		"CharacterState emits health changes after damage",
		state_changes.size() == 1 and state_changes[0] == Vector2i(85, 100)
	)
	character_state.heal(5)
	_check(
		"CharacterState emits health changes after healing",
		state_changes.size() == 2 and state_changes[1] == Vector2i(90, 100)
	)
	character_state.max_health = 120
	_check(
		"CharacterState emits health changes after maximum health changes",
		state_changes.size() == 3 and state_changes[2] == Vector2i(90, 120)
	)
	character_state.max_health = 120
	_check(
		"Unchanged maximum health does not emit a duplicate notification",
		state_changes.size() == 3
	)
	var levels_gained: int = character_state.gain_experience(100)
	_check(
		"CharacterState notifies health changes from level progression",
		levels_gained == 1
			and state_changes.size() == 4
			and state_changes[3] == Vector2i(100, 130)
	)
	character_state.max_health = 50
	_check(
		"Reducing maximum health clamps current health with one notification",
		state_changes.size() == 5
			and state_changes[4] == Vector2i(50, 50)
			and character_state.current_health <= character_state.max_health
			and character_state.is_alive
			and not character_state.permanently_dead
	)
	character_state.max_health = 50
	_check(
		"Reassigning the reduced maximum does not emit a duplicate notification",
		state_changes.size() == 5
	)
	character_state.mark_permanently_dead()
	character_state.mark_permanently_dead()
	_check(
		"Permanent death emits one health notification",
		state_changes.size() == 6
			and state_changes[5] == Vector2i(0, 50)
			and character_state.permanently_dead
	)
	character_state.max_health = 60
	_check(
		"Maximum-health changes do not revive a permanently dead character",
		state_changes.size() == 7
			and state_changes[6] == Vector2i(0, 60)
			and character_state.current_health == 0
			and not character_state.is_alive
			and character_state.permanently_dead
	)
	character_state.max_health = 60
	character_state.mark_permanently_dead()
	_check(
		"Repeated maximum and death assignments do not duplicate notifications",
		state_changes.size() == 7
	)

	var combatant: Combatant = CombatantScene.instantiate() as Combatant
	_check("Health feedback Combatant instantiates", combatant != null)
	if combatant == null:
		return

	combatant.combatant_id = &"health_feedback_test"
	combatant.position = Vector2(40000.0, 12000.0)
	add_child(combatant)
	var health_bar: ProgressBar = combatant.get_node_or_null("HealthBar") as ProgressBar
	_check(
		"Health bar is hidden while CharacterState is missing",
		is_instance_valid(health_bar) and not health_bar.visible
	)
	if not is_instance_valid(health_bar):
		combatant.queue_free()
		await get_tree().process_frame
		return

	var forwarded_changes: Array[Vector2i] = []
	combatant.health_changed.connect(
		_on_health_change_recorded.bind(forwarded_changes)
	)
	var first_state: CharacterStateResource = _create_character_state(
		&"health_forwarding_first",
		"Health Forwarding First"
	)
	combatant.set_character_state(first_state)
	_check(
		"Combatant forwards initial health assigned after entering the tree",
		forwarded_changes.size() == 1
			and forwarded_changes[0] == Vector2i(100, 100)
			and combatant.current_health == 100
			and combatant.max_health == 100
			and health_bar.visible
			and health_bar.value == 100.0
	)

	first_state.apply_damage(25)
	_check(
		"Combatant forwards damage and updates its health bar",
		forwarded_changes.size() == 2
			and forwarded_changes[1] == Vector2i(75, 100)
			and health_bar.value == 75.0
	)
	first_state.heal(5)
	_check(
		"Combatant forwards healing and updates its health bar",
		forwarded_changes.size() == 3
			and forwarded_changes[2] == Vector2i(80, 100)
			and health_bar.value == 80.0
	)
	first_state.max_health = 120
	_check(
		"Combatant forwards maximum-health changes",
		forwarded_changes.size() == 4
			and forwarded_changes[3] == Vector2i(80, 120)
			and combatant.current_health == 80
			and combatant.max_health == 120
			and health_bar.max_value == 120.0
			and health_bar.value == 80.0
	)
	first_state.max_health = 50
	_check(
		"Combatant forwards maximum-health reductions and clamped health",
		forwarded_changes.size() == 5
			and forwarded_changes[4] == Vector2i(50, 50)
			and combatant.current_health == 50
			and combatant.max_health == 50
			and health_bar.max_value == 50.0
			and health_bar.value == 50.0
	)

	var replacement_state: CharacterStateResource = _create_character_state(
		&"health_forwarding_replacement",
		"Health Forwarding Replacement"
	)
	combatant.set_character_state(replacement_state)
	var replacement_snapshot_forwarded: bool = (
		forwarded_changes.size() == 6
		and forwarded_changes[5] == Vector2i(100, 100)
		and health_bar.value == 100.0
	)
	combatant.set_character_state(replacement_state)
	first_state.apply_damage(10)
	replacement_state.apply_damage(40)
	_check(
		"CharacterState replacement disconnects old state without duplicate connections",
		replacement_snapshot_forwarded
			and forwarded_changes.size() == 7
			and forwarded_changes[6] == Vector2i(60, 100)
			and health_bar.value == 60.0
	)

	var visual: Polygon2D = combatant.get_node_or_null("Visual") as Polygon2D
	var normal_modulate: Color = visual.modulate if is_instance_valid(visual) else Color.WHITE
	replacement_state.apply_damage(replacement_state.current_health)
	_check(
		"Lethal damage immediately updates the health bar",
		health_bar.value == 0.0
			and forwarded_changes.size() == 8
			and forwarded_changes[7] == Vector2i(0, 100)
	)
	for _frame in range(3):
		await get_tree().physics_frame
		if is_instance_valid(visual) and visual.modulate != normal_modulate:
			break
	_check(
		"Defeated Combatant receives a visual state change",
		is_instance_valid(visual)
			and combatant.is_defeated()
			and visual.modulate != normal_modulate
	)

	var restored_state: CharacterStateResource = _create_character_state(
		&"health_forwarding_restored",
		"Health Forwarding Restored"
	)
	combatant.set_character_state(restored_state)
	_check(
		"Living state replacement restores normal presentation",
		combatant.is_alive()
			and is_instance_valid(visual)
			and visual.modulate == normal_modulate
			and health_bar.value == 100.0
	)

	var preassigned_combatant: Combatant = CombatantScene.instantiate() as Combatant
	if preassigned_combatant != null:
		preassigned_combatant.set_character_state(
			_create_character_state(
				&"health_feedback_preassigned",
				"Health Feedback Preassigned"
			)
		)
		preassigned_combatant.position = Vector2(40100.0, 12000.0)
		add_child(preassigned_combatant)
	var preassigned_bar: ProgressBar
	if is_instance_valid(preassigned_combatant):
		preassigned_bar = (
			preassigned_combatant.get_node_or_null("HealthBar") as ProgressBar
		)
	_check(
		"Health bar synchronizes state assigned before entering the tree",
		is_instance_valid(preassigned_bar)
			and preassigned_bar.visible
			and preassigned_bar.value == 100.0
	)

	if is_instance_valid(combatant):
		combatant.queue_free()
	if is_instance_valid(preassigned_combatant):
		preassigned_combatant.queue_free()
	await get_tree().process_frame


func _run_target_selection_tests(ally: Combatant, _enemy: Combatant) -> void:
	var same_faction_ally: Combatant = _create_target_test_combatant(
		&"target_test_ally",
		Combatant.Faction.ALLY,
		Vector2(165.0, 128.0)
	)
	var near_enemy: Combatant = _create_target_test_combatant(
		&"near_target_enemy",
		Combatant.Faction.ENEMY,
		Vector2(170.0, 128.0)
	)
	var far_enemy: Combatant = _create_target_test_combatant(
		&"far_target_enemy",
		Combatant.Faction.ENEMY,
		Vector2(500.0, 128.0)
	)
	var same_faction_enemy: Combatant = _create_target_test_combatant(
		&"target_test_enemy",
		Combatant.Faction.ENEMY,
		Vector2(319.0, 128.0)
	)
	var near_ally: Combatant = _create_target_test_combatant(
		&"near_target_ally",
		Combatant.Faction.ALLY,
		Vector2(300.0, 128.0)
	)
	var dead_enemy: Combatant = _create_target_test_combatant(
		&"dead_target_enemy",
		Combatant.Faction.ENEMY,
		Vector2(165.0, 128.0)
	)
	_check(
		"Target-selection test Combatants instantiate",
		same_faction_ally != null
			and near_enemy != null
			and far_enemy != null
			and same_faction_enemy != null
			and near_ally != null
			and dead_enemy != null
	)
	if (
		same_faction_ally == null
		or near_enemy == null
		or far_enemy == null
		or same_faction_enemy == null
		or near_ally == null
		or dead_enemy == null
	):
		return

	var dead_state: CharacterStateResource = _create_character_state(
		&"dead_target_state",
		"Dead Target"
	)
	dead_state.apply_damage(dead_state.max_health)
	dead_enemy.set_character_state(dead_state)

	var ally_ai: CombatAI = CombatAIResource.new()
	ally_ai.set_controller(ally)
	ally_ai.set_combatants([null, ally, same_faction_ally, far_enemy, near_enemy, dead_enemy])
	_check(
		"Ally selects the nearest living enemy",
		ally_ai.select_target() == near_enemy
	)

	var enemy_ai: CombatAI = CombatAIResource.new()
	enemy_ai.set_controller(same_faction_enemy)
	enemy_ai.set_combatants(
		[same_faction_enemy, near_enemy, ally, same_faction_ally, near_ally]
	)
	_check(
		"Enemy selects the nearest living ally",
		enemy_ai.select_target() == near_ally
	)

	ally_ai.set_combatants([ally])
	_check("AI ignores its own Combatant", ally_ai.select_target() == null)

	ally_ai.set_combatants([same_faction_ally, far_enemy])
	_check("AI ignores same-faction Combatants", ally_ai.select_target() == far_enemy)

	ally_ai.set_combatants([dead_enemy, far_enemy])
	_check("AI ignores dead opponents", ally_ai.select_target() == far_enemy)

	ally_ai.set_combatants([null, ally, same_faction_ally, dead_enemy])
	_check("AI returns null when no valid opponent exists", ally_ai.select_target() == null)

	ally_ai.set_combatants([far_enemy])
	var initial_target: Combatant = ally_ai.select_target()
	ally_ai.set_combatants([far_enemy, near_enemy])
	_check(
		"AI selects a newly introduced nearer target",
		initial_target == far_enemy and ally_ai.select_target() == near_enemy
	)

	var freed_candidate: Combatant = _create_target_test_combatant(
		&"freed_target_candidate",
		Combatant.Faction.ENEMY,
		Vector2(180.0, 128.0)
	)
	_check("Freed-reference test Combatant instantiates", freed_candidate != null)
	if freed_candidate == null:
		return

	ally_ai.set_combatants([freed_candidate, far_enemy])
	freed_candidate.free()
	_check(
		"AI ignores freed references and selects a valid opponent",
		ally_ai.select_target() == far_enemy
	)

	var non_combatant_object: Resource = Resource.new()
	ally_ai.set_combatants(["not a Combatant", non_combatant_object, far_enemy])
	_check(
		"AI ignores non-Combatant candidate values",
		ally_ai.select_target() == far_enemy
	)


func _run_pursuit_tests() -> void:
	var pursuit_controller: Combatant = _create_target_test_combatant(
		&"pursuit_controller",
		Combatant.Faction.ALLY,
		Vector2(1000.0, 1000.0)
	)
	var primary_target: Combatant = _create_target_test_combatant(
		&"pursuit_primary_target",
		Combatant.Faction.ENEMY,
		Vector2(1160.0, 1000.0)
	)
	var backup_target: Combatant = _create_target_test_combatant(
		&"pursuit_backup_target",
		Combatant.Faction.ENEMY,
		Vector2(1400.0, 1000.0)
	)
	var dead_controller: Combatant = _create_target_test_combatant(
		&"dead_pursuit_controller",
		Combatant.Faction.ALLY,
		Vector2(1000.0, 1300.0)
	)
	var dead_controller_target: Combatant = _create_target_test_combatant(
		&"dead_controller_target",
		Combatant.Faction.ENEMY,
		Vector2(1200.0, 1300.0)
	)
	var stop_controller: Combatant = _create_target_test_combatant(
		&"stopped_pursuit_controller",
		Combatant.Faction.ALLY,
		Vector2(1000.0, 1600.0)
	)
	var stop_target: Combatant = _create_target_test_combatant(
		&"stopped_pursuit_target",
		Combatant.Faction.ENEMY,
		Vector2(1300.0, 1600.0)
	)
	_check(
		"Pursuit test Combatants instantiate",
		pursuit_controller != null
			and primary_target != null
			and backup_target != null
			and dead_controller != null
			and dead_controller_target != null
			and stop_controller != null
			and stop_target != null
	)
	if (
		pursuit_controller == null
		or primary_target == null
		or backup_target == null
		or dead_controller == null
		or dead_controller_target == null
		or stop_controller == null
		or stop_target == null
	):
		return

	var primary_state: CharacterStateResource = _create_character_state(
		&"pursuit_primary_state",
		"Pursuit Primary"
	)
	primary_target.set_character_state(primary_state)
	var backup_state: CharacterStateResource = _create_character_state(
		&"pursuit_backup_state",
		"Pursuit Backup"
	)
	backup_target.set_character_state(backup_state)

	var pursuit_ai: CombatAI = CombatAIResource.new()
	add_child(pursuit_ai)
	pursuit_ai.set_controller(pursuit_controller)
	pursuit_ai.set_combatants([pursuit_controller, primary_target, backup_target])
	pursuit_controller.movement_started.connect(_on_movement_started)
	pursuit_controller.movement_stopped.connect(_on_movement_stopped)

	var initial_start_count: int = _movement_started_count
	pursuit_ai.start_pursuit()
	pursuit_ai.start_pursuit()
	_check("Autonomous pursuit can start", pursuit_ai.is_pursuing)
	_check(
		"Repeated start calls do not duplicate movement",
		_movement_started_count == initial_start_count + 1
	)

	var initial_target_distance: float = pursuit_controller.global_position.distance_to(
		primary_target.global_position
	)
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		if (
			pursuit_controller.global_position.distance_to(primary_target.global_position)
			< initial_target_distance - 1.0
		):
			break
	_check(
		"Controller moves toward the selected target",
		pursuit_controller.global_position.distance_to(primary_target.global_position)
			< initial_target_distance - 1.0
	)

	var position_before_target_move: Vector2 = pursuit_controller.global_position
	var starts_before_target_move: int = _movement_started_count
	primary_target.global_position = Vector2(1160.0, 1120.0)
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		if pursuit_controller.global_position.y > position_before_target_move.y + 1.0:
			break
	_check(
		"Pursuit updates toward a target's new position",
		pursuit_controller.global_position.y > position_before_target_move.y + 1.0
	)
	_check(
		"Target updates do not repeatedly emit movement-started",
		_movement_started_count == starts_before_target_move
	)

	var distance_to_backup_before_death: float = pursuit_controller.global_position.distance_to(
		backup_target.global_position
	)
	primary_state.apply_damage(primary_state.max_health)
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		if (
			pursuit_controller.global_position.distance_to(backup_target.global_position)
			< distance_to_backup_before_death - 1.0
		):
			break
	_check(
		"Pursuit switches to another opponent when the target dies",
		not primary_state.is_alive
			and pursuit_controller.global_position.distance_to(backup_target.global_position)
				< distance_to_backup_before_death - 1.0
	)

	var stops_before_no_target: int = _movement_stopped_count
	backup_state.apply_damage(backup_state.max_health)
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		if _movement_stopped_count > stops_before_no_target:
			break
	_check(
		"Pursuit stops movement when no valid target remains",
		_movement_stopped_count == stops_before_no_target + 1
			and pursuit_controller.velocity == Vector2.ZERO
	)
	pursuit_ai.stop_pursuit()

	var dead_controller_state: CharacterStateResource = _create_character_state(
		&"dead_pursuit_state",
		"Dead Pursuit Controller"
	)
	dead_controller_state.apply_damage(dead_controller_state.max_health)
	dead_controller.set_character_state(dead_controller_state)
	var dead_controller_ai: CombatAI = CombatAIResource.new()
	add_child(dead_controller_ai)
	dead_controller_ai.set_controller(dead_controller)
	dead_controller_ai.set_combatants([dead_controller_target])
	var starts_before_dead_controller: int = _movement_started_count
	dead_controller_ai.start_pursuit()
	_check(
		"Dead controllers cannot start pursuit",
		not dead_controller_ai.is_pursuing
			and dead_controller.velocity == Vector2.ZERO
			and _movement_started_count == starts_before_dead_controller
	)

	var stop_ai: CombatAI = CombatAIResource.new()
	add_child(stop_ai)
	stop_ai.set_controller(stop_controller)
	stop_ai.set_combatants([stop_target])
	stop_controller.movement_started.connect(_on_movement_started)
	stop_controller.movement_stopped.connect(_on_movement_stopped)
	var starts_before_stop: int = _movement_started_count
	stop_ai.start_pursuit()
	stop_ai.start_pursuit()
	_check(
		"Explicit pursuit controller starts once",
		stop_ai.is_pursuing and _movement_started_count == starts_before_stop + 1
	)

	var stop_position_before_travel: Vector2 = stop_controller.global_position
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		if stop_controller.global_position.distance_to(stop_position_before_travel) > 1.0:
			break
	var moved_before_explicit_stop: bool = (
		stop_controller.global_position.distance_to(stop_position_before_travel) > 1.0
	)
	var stops_before_explicit_stop: int = _movement_stopped_count
	stop_ai.stop_pursuit()
	stop_ai.stop_pursuit()
	var stopped_position: Vector2 = stop_controller.global_position
	for _frame in range(3):
		await get_tree().physics_frame
	_check(
		"Stopping pursuit halts autonomous movement",
		moved_before_explicit_stop
			and not stop_ai.is_pursuing
			and stop_controller.velocity == Vector2.ZERO
			and stop_controller.global_position.distance_to(stopped_position) <= DESTINATION_TOLERANCE
			and _movement_stopped_count == stops_before_explicit_stop + 1
	)

	var starts_before_restart: int = _movement_started_count
	stop_ai.start_pursuit()
	stop_ai.start_pursuit()
	_check(
		"Repeated pursuit restart creates one movement",
		stop_ai.is_pursuing and _movement_started_count == starts_before_restart + 1
	)
	for _frame in range(12):
		await get_tree().physics_frame
	_check(
		"Repeated pursuit starts do not duplicate behavior",
		_movement_started_count == starts_before_restart + 1
	)
	var stops_before_repeated_stop: int = _movement_stopped_count
	stop_ai.stop_pursuit()
	stop_ai.stop_pursuit()
	_check(
		"Repeated pursuit stops stop movement once",
		not stop_ai.is_pursuing
			and _movement_stopped_count == stops_before_repeated_stop + 1
	)


func _run_attack_tests() -> void:
	var attacker: Combatant = _create_target_test_combatant(
		&"attack_test_attacker",
		Combatant.Faction.ALLY,
		Vector2(1000.0, 2200.0)
	)
	var valid_target: Combatant = _create_target_test_combatant(
		&"attack_test_target",
		Combatant.Faction.ENEMY,
		Vector2(1020.0, 2200.0)
	)
	var same_faction_target: Combatant = _create_target_test_combatant(
		&"same_faction_attack_target",
		Combatant.Faction.ALLY,
		Vector2(1010.0, 2200.0)
	)
	var distant_target: Combatant = _create_target_test_combatant(
		&"distant_attack_target",
		Combatant.Faction.ENEMY,
		Vector2(1100.0, 2200.0)
	)
	var dead_attacker: Combatant = _create_target_test_combatant(
		&"dead_attack_attacker",
		Combatant.Faction.ALLY,
		Vector2(1000.0, 2400.0)
	)
	var dead_target: Combatant = _create_target_test_combatant(
		&"dead_attack_target",
		Combatant.Faction.ENEMY,
		Vector2(1020.0, 2400.0)
	)
	var lethal_target: Combatant = _create_target_test_combatant(
		&"lethal_attack_target",
		Combatant.Faction.ENEMY,
		Vector2(1020.0, 2600.0)
	)
	_check(
		"Attack test Combatants instantiate",
		attacker != null
			and valid_target != null
			and same_faction_target != null
			and distant_target != null
			and dead_attacker != null
			and dead_target != null
			and lethal_target != null
	)
	if (
		attacker == null
		or valid_target == null
		or same_faction_target == null
		or distant_target == null
		or dead_attacker == null
		or dead_target == null
		or lethal_target == null
	):
		return

	attacker.attack_range = 32.0
	attacker.attack_damage = 25
	var valid_target_state: CharacterStateResource = _create_character_state(
		&"attack_target_state",
		"Attack Target"
	)
	valid_target.set_character_state(valid_target_state)
	attacker.attack_performed.connect(_on_attack_performed)

	_check(
		"Living enemy inside attack range is eligible",
		attacker.can_attack(valid_target)
	)
	var health_before_attack: int = valid_target_state.current_health
	var signals_before_valid_attack: int = _attack_signal_count
	var valid_attack_succeeded: bool = attacker.attack(valid_target)
	_check("Valid attack succeeds", valid_attack_succeeded)
	_check(
		"Successful attack applies the configured damage",
		valid_target_state.current_health == health_before_attack - attacker.attack_damage
	)
	_check(
		"Successful attack emits its signal once with target and damage",
		_attack_signal_count == signals_before_valid_attack + 1
			and _last_attack_target == valid_target
			and _last_attack_damage == attacker.attack_damage
	)

	var signals_before_rejected_attacks: int = _attack_signal_count
	_check_attack_rejected(attacker, distant_target, "Enemy outside range is rejected")
	_check_attack_rejected(attacker, same_faction_target, "Same-faction target is rejected")
	_check_attack_rejected(attacker, attacker, "Combatant cannot attack itself")
	_check_attack_rejected(attacker, null, "Null target is rejected")

	var uninitialized_attacker: Combatant = CombatantScene.instantiate() as Combatant
	if uninitialized_attacker != null:
		add_child(uninitialized_attacker)
		uninitialized_attacker.faction = Combatant.Faction.ALLY
		uninitialized_attacker.global_position = attacker.global_position
		_check_attack_rejected(
			uninitialized_attacker,
			valid_target,
			"Attacker without CharacterState is rejected"
		)
	else:
		_check("Attacker without CharacterState is rejected", false)

	var dead_attacker_state: CharacterStateResource = _create_character_state(
		&"dead_attacker_state",
		"Dead Attacker"
	)
	dead_attacker_state.apply_damage(dead_attacker_state.max_health)
	dead_attacker.set_character_state(dead_attacker_state)
	dead_attacker.global_position = attacker.global_position
	_check_attack_rejected(dead_attacker, valid_target, "Dead attacker is rejected")

	var dead_target_state: CharacterStateResource = _create_character_state(
		&"dead_target_state_for_attack",
		"Dead Attack Target"
	)
	dead_target_state.apply_damage(dead_target_state.max_health)
	dead_target.set_character_state(dead_target_state)
	dead_target.global_position = attacker.global_position + Vector2(20.0, 0.0)
	_check_attack_rejected(attacker, dead_target, "Dead target is rejected")

	var freed_target: Combatant = _create_target_test_combatant(
		&"freed_attack_target",
		Combatant.Faction.ENEMY,
		attacker.global_position + Vector2(10.0, 0.0)
	)
	_check("Freed attack target instantiates", freed_target != null)
	if freed_target != null:
		freed_target.free()
		_check_attack_rejected(attacker, freed_target, "Freed target is rejected")

	attacker.attack_damage = 0
	_check_attack_rejected(attacker, valid_target, "Zero attack damage is rejected")
	attacker.attack_damage = -1
	_check_attack_rejected(attacker, valid_target, "Negative attack damage is rejected")
	attacker.attack_damage = 25

	attacker.attack_range = 0.0
	_check_attack_rejected(attacker, valid_target, "Zero attack range is rejected")
	attacker.attack_range = -1.0
	_check_attack_rejected(attacker, valid_target, "Negative attack range is rejected")
	attacker.attack_range = 32.0

	_check(
		"Rejected attacks do not emit the attack signal",
		_attack_signal_count == signals_before_rejected_attacks
	)

	var lethal_state: CharacterStateResource = _create_character_state(
		&"lethal_attack_target_state",
		"Lethal Attack Target"
	)
	lethal_target.set_character_state(lethal_state)
	lethal_target.global_position = attacker.global_position + Vector2(20.0, 0.0)
	attacker.attack_damage = lethal_state.current_health
	_check("Lethal attack succeeds", attacker.attack(lethal_target))
	_check(
		"Lethal attack records permanent death through CharacterState",
		not lethal_state.is_alive
			and lethal_state.permanently_dead
			and lethal_state.current_health == 0
	)


func _check_attack_rejected(
	attacker: Combatant,
	target: Variant,
	test_name: String
) -> void:
	var target_state: CharacterStateResource
	var captured_health: int
	var has_health_snapshot: bool = false
	if is_instance_valid(target):
		target_state = target._character_state
		if is_instance_valid(target_state):
			captured_health = target_state.current_health
			has_health_snapshot = true

	var eligible: bool = false
	var succeeded: bool = false
	if is_instance_valid(target):
		eligible = attacker.can_attack(target)
		succeeded = attacker.attack(target)
	var health_unchanged: bool = true
	if has_health_snapshot:
		health_unchanged = (
			is_instance_valid(target_state)
			and target_state.current_health == captured_health
		)

	_check(test_name, not eligible and not succeeded and health_unchanged)


func _run_autonomous_attack_tests() -> void:
	var controller: Combatant = _create_target_test_combatant(
		&"autonomous_attacker",
		Combatant.Faction.ALLY,
		Vector2(4000.0, 3000.0)
	)
	var target: Combatant = _create_target_test_combatant(
		&"autonomous_attack_target",
		Combatant.Faction.ENEMY,
		Vector2(4140.0, 3000.0)
	)
	var backup_target: Combatant = _create_target_test_combatant(
		&"autonomous_backup_target",
		Combatant.Faction.ENEMY,
		Vector2(4260.0, 3000.0)
	)
	var dead_controller: Combatant = _create_target_test_combatant(
		&"dead_autonomous_attacker",
		Combatant.Faction.ALLY,
		Vector2(5000.0, 3000.0)
	)
	var dead_controller_target: Combatant = _create_target_test_combatant(
		&"dead_autonomous_attack_target",
		Combatant.Faction.ENEMY,
		Vector2(5020.0, 3000.0)
	)
	_check(
		"Autonomous attack test Combatants instantiate",
		controller != null
			and target != null
			and backup_target != null
			and dead_controller != null
			and dead_controller_target != null
	)
	if (
		controller == null
		or target == null
		or backup_target == null
		or dead_controller == null
		or dead_controller_target == null
	):
		return

	controller.movement_speed = 300.0
	controller.attack_range = 48.0
	controller.attack_damage = 10
	var target_state: CharacterStateResource = _create_character_state(
		&"autonomous_attack_target_state",
		"Autonomous Attack Target"
	)
	target.set_character_state(target_state)
	var backup_state: CharacterStateResource = _create_character_state(
		&"autonomous_backup_state",
		"Autonomous Backup Target"
	)
	backup_target.set_character_state(backup_state)

	var attack_ai: CombatAI = CombatAIResource.new()
	add_child(attack_ai)
	attack_ai.attack_cooldown_seconds = 0.6
	attack_ai.set_controller(controller)
	attack_ai.set_combatants([controller, target, backup_target])
	controller.attack_performed.connect(_on_attack_performed)

	var initial_attack_count: int = _attack_signal_count
	var initial_target_distance: float = controller.global_position.distance_to(
		target.global_position
	)
	attack_ai.start_pursuit()
	attack_ai.start_pursuit()
	_check(
		"Autonomous attacker pursues an enemy outside attack range",
		attack_ai.is_pursuing
			and _attack_signal_count == initial_attack_count
			and controller.global_position.distance_to(target.global_position)
				== initial_target_distance
	)

	var moved_toward_target: bool = false
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		if (
			controller.global_position.distance_to(target.global_position)
			< initial_target_distance - 1.0
		):
			moved_toward_target = true
			break
	_check("AI approaches an enemy outside attack range", moved_toward_target)

	var first_attack_landed: bool = false
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		if _attack_signal_count >= initial_attack_count + 1:
			first_attack_landed = true
			break
	_check(
		"AI attacks after entering attack range",
		first_attack_landed
			and _attack_signal_count == initial_attack_count + 1
			and _last_attack_target == target
			and target_state.current_health == target_state.max_health - controller.attack_damage
	)
	_check(
		"AI stops moving after entering attack range",
		controller.velocity == Vector2.ZERO
			and controller.global_position.distance_to(target.global_position)
				<= controller.attack_range
	)

	attack_ai.start_pursuit()
	attack_ai.start_pursuit()
	_check(
		"Repeated pursuit starts do not duplicate an attack",
		_attack_signal_count == initial_attack_count + 1
	)
	var health_after_first_attack: int = target_state.current_health
	await get_tree().create_timer(
		attack_ai.attack_cooldown_seconds * 0.5,
		true,
		true
	).timeout
	_check(
		"AI does not attack again before cooldown expires",
		_attack_signal_count == initial_attack_count + 1
			and target_state.current_health == health_after_first_attack
	)

	await get_tree().create_timer(
		attack_ai.attack_cooldown_seconds + AI_UPDATE_INTERVAL,
		true,
		true
	).timeout
	_check(
		"AI attacks again after cooldown expires",
		_attack_signal_count == initial_attack_count + 2
			and target_state.current_health == health_after_first_attack - controller.attack_damage
	)

	backup_target.global_position = controller.global_position + Vector2(500.0, 0.0)
	target.global_position = controller.global_position + Vector2(0.0, 160.0)
	var position_before_reapproach: Vector2 = controller.global_position
	var resumed_pursuit: bool = false
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		if controller.global_position.distance_to(position_before_reapproach) > 1.0:
			resumed_pursuit = true
			break
	_check(
		"AI resumes pursuit when the target leaves attack range",
		resumed_pursuit
			and controller.global_position.distance_to(target.global_position)
				< position_before_reapproach.distance_to(target.global_position)
	)

	var target_distance_before_death: float = controller.global_position.distance_to(
		backup_target.global_position
	)
	target_state.apply_damage(target_state.current_health)
	var switched_target: bool = attack_ai.select_target() == backup_target
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		if (
			controller.global_position.distance_to(backup_target.global_position)
			< target_distance_before_death - 1.0
		):
			break
	_check(
		"AI switches targets when the current target dies",
		switched_target
			and not target_state.is_alive
			and controller.global_position.distance_to(backup_target.global_position)
				< target_distance_before_death
	)

	attack_ai.stop_pursuit()
	backup_target.global_position = controller.global_position + Vector2(20.0, 0.0)
	var attacks_before_stop: int = _attack_signal_count
	await get_tree().create_timer(
		attack_ai.attack_cooldown_seconds + AI_UPDATE_INTERVAL,
		true,
		true
	).timeout
	_check(
		"Stopping pursuit prevents subsequent attacks",
		not attack_ai.is_pursuing
			and _attack_signal_count == attacks_before_stop
			and controller.velocity == Vector2.ZERO
	)

	var dead_controller_state: CharacterStateResource = _create_character_state(
		&"dead_autonomous_controller_state",
		"Dead Autonomous Controller"
	)
	dead_controller_state.apply_damage(dead_controller_state.max_health)
	dead_controller.set_character_state(dead_controller_state)
	dead_controller.attack_range = 48.0
	var dead_controller_ai: CombatAI = CombatAIResource.new()
	add_child(dead_controller_ai)
	dead_controller_ai.set_controller(dead_controller)
	dead_controller_ai.set_combatants([dead_controller, dead_controller_target])
	dead_controller.attack_performed.connect(_on_attack_performed)
	var attacks_before_dead_controller: int = _attack_signal_count
	dead_controller_ai.start_pursuit()
	await get_tree().create_timer(
		AI_UPDATE_INTERVAL * 2.0,
		true,
		true
	).timeout
	_check(
		"Dead controllers cannot attack",
		not dead_controller_ai.is_pursuing
			and _attack_signal_count == attacks_before_dead_controller
			and dead_controller_target.is_alive()
	)


func _run_focused_target_tests() -> void:
	var controller: Combatant = _create_target_test_combatant(
		&"focused_target_controller",
		Combatant.Faction.ALLY,
		Vector2(10000.0, 5000.0)
	)
	var nearest_target: Combatant = _create_target_test_combatant(
		&"focused_target_nearest",
		Combatant.Faction.ENEMY,
		Vector2(10000.0, 5060.0)
	)
	var focused_target: Combatant = _create_target_test_combatant(
		&"focused_target_designated",
		Combatant.Faction.ENEMY,
		Vector2(10120.0, 5000.0)
	)
	var same_faction_target: Combatant = _create_target_test_combatant(
		&"focused_target_friendly",
		Combatant.Faction.ALLY,
		Vector2(10000.0, 5200.0)
	)
	_check(
		"Focused-target test Combatants instantiate",
		controller != null
			and nearest_target != null
			and focused_target != null
			and same_faction_target != null
	)
	if (
		controller == null
		or nearest_target == null
		or focused_target == null
		or same_faction_target == null
	):
		return

	controller.attack_range = 48.0
	controller.attack_damage = 10
	controller.movement_speed = 240.0
	var focused_state: CharacterStateResource = _create_character_state(
		&"focused_target_state",
		"Focused Target"
	)
	focused_target.set_character_state(focused_state)

	var focused_ai: CombatAI = CombatAIResource.new()
	add_child(focused_ai)
	focused_ai.set_controller(controller)
	focused_ai.set_combatants(
		[controller, nearest_target, focused_target, same_faction_target]
	)
	controller.movement_started.connect(_on_movement_started)
	controller.attack_performed.connect(_on_attack_performed)

	_check(
		"AI initially selects the nearest opponent",
		focused_ai.select_target() == nearest_target
	)
	_check(
		"Valid focused target overrides nearest-target selection",
		focused_ai.set_focused_target(focused_target)
			and focused_ai.select_target() == focused_target
	)

	var movement_count_before_focus_pursuit: int = _movement_started_count
	var attacks_before_focus_pursuit: int = _attack_signal_count
	focused_ai.start_pursuit()
	var focused_attack_observed: bool = false
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		if _attack_signal_count > attacks_before_focus_pursuit:
			focused_attack_observed = true
			break
	_check(
		"AI pursues and attacks its focused target",
		_movement_started_count == movement_count_before_focus_pursuit + 1
			and focused_attack_observed
			and _attack_signal_count == attacks_before_focus_pursuit + 1
			and _last_attack_target == focused_target
			and focused_state.current_health
				== focused_state.max_health - controller.attack_damage
	)

	focused_target.global_position = controller.global_position + Vector2(1000.0, 0.0)
	var movement_count_before_clearing_focus: int = _movement_started_count
	focused_ai.clear_focused_target()
	_check(
		"Clearing focus immediately restores nearest-target pursuit",
		focused_ai.is_pursuing
			and focused_ai.select_target() == nearest_target
			and _movement_started_count == movement_count_before_clearing_focus + 1
	)

	var valid_focus_preserved: bool = focused_ai.set_focused_target(focused_target)
	var same_faction_rejected: bool = not focused_ai.set_focused_target(
		same_faction_target
	)
	_check(
		"Same-faction target is rejected without replacing a valid focus",
		valid_focus_preserved
			and same_faction_rejected
			and focused_ai.select_target() == focused_target
	)
	focused_ai.clear_focused_target()

	_check(
		"Living opponent can be focused again",
		focused_ai.set_focused_target(focused_target)
			and focused_ai.select_target() == focused_target
	)
	focused_target.faction = controller.faction
	_check(
		"Focused target that becomes same-faction is cleared",
		focused_ai.select_target() == nearest_target
	)
	focused_target.faction = Combatant.Faction.ENEMY
	_check(
		"Restored opponent can be focused again",
		focused_ai.set_focused_target(focused_target)
			and focused_ai.select_target() == focused_target
	)
	focused_state.apply_damage(focused_state.current_health)
	_check(
		"Defeated focused target falls back to autonomous selection",
		not focused_state.is_alive
			and focused_ai.select_target() == nearest_target
	)

	var freed_target: Combatant = _create_target_test_combatant(
		&"focused_target_freed",
		Combatant.Faction.ENEMY,
		Vector2(10200.0, 5000.0)
	)
	if freed_target == null:
		_check("Freed focused target is handled safely", false)
	else:
		focused_ai.set_combatants(
			[controller, nearest_target, same_faction_target, freed_target]
		)
		var freed_target_assigned: bool = focused_ai.set_focused_target(freed_target)
		freed_target.free()
		var freed_target_assignment_rejected: bool = not focused_ai.set_focused_target(
			freed_target
		)
		_check(
			"Freed focused target is handled safely",
			freed_target_assigned
				and freed_target_assignment_rejected
				and focused_ai.select_target() == nearest_target
		)

	focused_ai.stop_pursuit()

	var repeat_controller: Combatant = _create_target_test_combatant(
		&"focused_repeat_controller",
		Combatant.Faction.ALLY,
		Vector2(13000.0, 7000.0)
	)
	var repeat_target: Combatant = _create_target_test_combatant(
		&"focused_repeat_target",
		Combatant.Faction.ENEMY,
		Vector2(13400.0, 7000.0)
	)
	if repeat_controller == null or repeat_target == null:
		_check("Repeated focus assignment does not duplicate behavior", false)
		return

	var repeat_ai: CombatAI = CombatAIResource.new()
	add_child(repeat_ai)
	repeat_ai.set_controller(repeat_controller)
	repeat_ai.set_combatants([repeat_controller, repeat_target])
	repeat_controller.movement_started.connect(_on_movement_started)
	var repeat_focus_assigned: bool = repeat_ai.set_focused_target(repeat_target)
	var movement_count_before_reassign: int = _movement_started_count
	repeat_ai.start_pursuit()
	var movement_count_after_start: int = _movement_started_count
	var repeated_assignment_valid: bool = true
	for _assignment in range(3):
		repeated_assignment_valid = (
			repeated_assignment_valid
			and repeat_ai.set_focused_target(repeat_target)
		)
	_check(
		"Reassigning the same focus does not duplicate behavior",
		repeat_focus_assigned
			and repeat_ai.is_pursuing
			and repeated_assignment_valid
			and movement_count_after_start == movement_count_before_reassign + 1
			and _movement_started_count == movement_count_after_start
	)

	var dead_controller: Combatant = _create_target_test_combatant(
		&"focused_dead_controller",
		Combatant.Faction.ALLY,
		Vector2(14000.0, 7000.0)
	)
	var dead_controller_target: Combatant = _create_target_test_combatant(
		&"focused_dead_controller_target",
		Combatant.Faction.ENEMY,
		Vector2(14200.0, 7000.0)
	)
	if dead_controller == null or dead_controller_target == null:
		_check("Defeated controllers cannot execute focused overrides", false)
		repeat_ai.stop_pursuit()
		return

	var dead_controller_state: CharacterStateResource = _create_character_state(
		&"focused_dead_controller_state",
		"Focused Dead Controller"
	)
	dead_controller_state.apply_damage(dead_controller_state.max_health)
	dead_controller.set_character_state(dead_controller_state)
	var dead_controller_ai: CombatAI = CombatAIResource.new()
	add_child(dead_controller_ai)
	dead_controller_ai.set_controller(dead_controller)
	dead_controller_ai.set_combatants([dead_controller, dead_controller_target])
	var dead_controller_focus_accepted: bool = dead_controller_ai.set_focused_target(
		dead_controller_target
	)
	dead_controller_ai.start_pursuit()
	_check(
		"Defeated controllers cannot execute focused overrides",
		not dead_controller_focus_accepted
			and not dead_controller_ai.is_pursuing
			and dead_controller_ai.select_target() == null
	)
	repeat_ai.stop_pursuit()


func _run_target_lifecycle_tests() -> void:
	var controller: Combatant = _create_target_test_combatant(
		&"lifecycle_controller",
		Combatant.Faction.ALLY,
		Vector2(7000.0, 4000.0)
	)
	var first_target: Combatant = _create_target_test_combatant(
		&"lifecycle_first_target",
		Combatant.Faction.ENEMY,
		Vector2(7020.0, 4000.0)
	)
	var backup_target: Combatant = _create_target_test_combatant(
		&"lifecycle_backup_target",
		Combatant.Faction.ENEMY,
		Vector2(7300.0, 4000.0)
	)
	_check(
		"Target-lifecycle Combatants instantiate",
		controller != null and first_target != null and backup_target != null
	)
	if controller == null or first_target == null or backup_target == null:
		return

	controller.attack_range = 40.0
	controller.attack_damage = 100
	controller.movement_speed = 240.0
	var first_state: CharacterStateResource = _create_character_state(
		&"lifecycle_first_target_state",
		"Lifecycle First Target"
	)
	first_target.set_character_state(first_state)
	var backup_state: CharacterStateResource = _create_character_state(
		&"lifecycle_backup_target_state",
		"Lifecycle Backup Target"
	)
	backup_target.set_character_state(backup_state)

	var lifecycle_ai: CombatAI = CombatAIResource.new()
	add_child(lifecycle_ai)
	lifecycle_ai.attack_cooldown_seconds = 0.3
	lifecycle_ai.set_controller(controller)
	lifecycle_ai.set_combatants([controller, first_target, backup_target])
	controller.movement_started.connect(_on_movement_started)
	controller.movement_stopped.connect(_on_movement_stopped)
	controller.attack_performed.connect(_on_attack_performed)

	var attacks_before_lifecycle: int = _attack_signal_count
	lifecycle_ai.start_pursuit()
	var first_attack_observed: bool = false
	for _frame in range(30):
		await get_tree().physics_frame
		if _attack_signal_count > attacks_before_lifecycle:
			first_attack_observed = true
			break
	_check(
		"Defeated target is discarded and another opponent is selected",
		first_attack_observed
			and not first_state.is_alive
			and lifecycle_ai.select_target() == backup_target
			and _attack_signal_count == attacks_before_lifecycle + 1
			and _last_attack_target == first_target
	)
	var first_target_collision: CollisionShape2D = first_target.get_node(
		"CollisionShape2D"
	) as CollisionShape2D
	first_target_collision.set_deferred("disabled", true)

	var starts_before_backup_pursuit: int = _movement_started_count
	var backup_distance_before_pursuit: float = controller.global_position.distance_to(
		backup_target.global_position
	)
	for _frame in range(30):
		await get_tree().physics_frame
		if _movement_started_count > starts_before_backup_pursuit:
			break
	var moved_toward_backup: bool = false
	for _frame in range(8):
		await get_tree().physics_frame
		if (
			controller.global_position.distance_to(backup_target.global_position)
			< backup_distance_before_pursuit - 1.0
		):
			moved_toward_backup = true
	_check(
		"AI attacks the first target once and pursues the backup",
		lifecycle_ai.select_target() == backup_target
			and _movement_started_count == starts_before_backup_pursuit + 1
			and moved_toward_backup
			and _attack_signal_count == attacks_before_lifecycle + 1
			and _last_attack_target == first_target
	)

	var stops_before_all_targets_defeated: int = _movement_stopped_count
	backup_state.apply_damage(backup_state.current_health)
	for _frame in range(30):
		await get_tree().physics_frame
		if _movement_stopped_count > stops_before_all_targets_defeated:
			break
	_check(
		"AI stops moving while remaining active with no valid opponents",
		lifecycle_ai.is_pursuing
			and lifecycle_ai.select_target() == null
			and _movement_stopped_count == stops_before_all_targets_defeated + 1
			and controller.velocity == Vector2.ZERO
	)

	var introduced_target: Combatant = _create_target_test_combatant(
		&"lifecycle_introduced_target",
		Combatant.Faction.ENEMY,
		controller.global_position + Vector2(180.0, 0.0)
	)
	if introduced_target == null:
		_check("Active AI acquires a newly supplied opponent", false)
		lifecycle_ai.stop_pursuit()
		return

	var starts_before_reacquisition: int = _movement_started_count
	lifecycle_ai.set_combatants([controller, first_target, backup_target, introduced_target])
	_check(
		"Active AI acquires a newly supplied opponent",
		lifecycle_ai.is_pursuing
			and lifecycle_ai.select_target() == introduced_target
			and _movement_started_count == starts_before_reacquisition + 1
	)

	var stops_before_freed_target: int = _movement_stopped_count
	introduced_target.free()
	for _frame in range(30):
		await get_tree().physics_frame
		if _movement_stopped_count > stops_before_freed_target:
			break
	_check(
		"AI releases a freed active target and stops movement",
		lifecycle_ai.select_target() == null
			and _movement_stopped_count == stops_before_freed_target + 1
			and controller.velocity == Vector2.ZERO
	)
	lifecycle_ai.stop_pursuit()


func _run_multi_combatant_engagement_tests() -> void:
	var ally_one: Combatant = _create_target_test_combatant(
		&"multi_ally_one",
		Combatant.Faction.ALLY,
		Vector2(9000.0, 5000.0)
	)
	var ally_two: Combatant = _create_target_test_combatant(
		&"multi_ally_two",
		Combatant.Faction.ALLY,
		Vector2(9000.0, 5500.0)
	)
	var enemy_one: Combatant = _create_target_test_combatant(
		&"multi_enemy_one",
		Combatant.Faction.ENEMY,
		Vector2(9072.0, 5000.0)
	)
	var enemy_two: Combatant = _create_target_test_combatant(
		&"multi_enemy_two",
		Combatant.Faction.ENEMY,
		Vector2(9072.0, 5500.0)
	)
	_check(
		"Multi-combatant test participants instantiate",
		ally_one != null and ally_two != null and enemy_one != null and enemy_two != null
	)
	if ally_one == null or ally_two == null or enemy_one == null or enemy_two == null:
		for combatant in [ally_one, ally_two, enemy_one, enemy_two]:
			if is_instance_valid(combatant):
				combatant.queue_free()
		await get_tree().process_frame
		return

	var ally_one_state: CharacterStateResource = _create_character_state(
		&"multi_ally_one_state",
		"Multi Ally One"
	)
	var ally_two_state: CharacterStateResource = _create_character_state(
		&"multi_ally_two_state",
		"Multi Ally Two"
	)
	var enemy_one_state: CharacterStateResource = _create_character_state(
		&"multi_enemy_one_state",
		"Multi Enemy One"
	)
	var enemy_two_state: CharacterStateResource = _create_character_state(
		&"multi_enemy_two_state",
		"Multi Enemy Two"
	)
	ally_one.set_character_state(ally_one_state)
	ally_two.set_character_state(ally_two_state)
	enemy_one.set_character_state(enemy_one_state)
	enemy_two.set_character_state(enemy_two_state)

	ally_one.movement_speed = 240.0
	ally_one.attack_range = 40.0
	ally_one.attack_damage = 1
	ally_two.movement_speed = 240.0
	ally_two.attack_range = 40.0
	ally_two.attack_damage = 1

	var ally_one_ai: CombatAI = CombatAIResource.new()
	var ally_two_ai: CombatAI = CombatAIResource.new()
	add_child(ally_one_ai)
	add_child(ally_two_ai)
	ally_one_ai.attack_cooldown_seconds = 0.25
	ally_two_ai.attack_cooldown_seconds = 0.8
	ally_one_ai.set_controller(ally_one)
	ally_two_ai.set_controller(ally_two)
	var combatant_roster: Array = [ally_one, ally_two, enemy_one, enemy_two]
	ally_one_ai.set_combatants(combatant_roster)
	ally_two_ai.set_combatants(combatant_roster)

	var attack_counts_by_attacker: Dictionary = {
		ally_one.combatant_id: 0,
		ally_two.combatant_id: 0,
	}
	var last_attack_target_by_attacker: Dictionary = {}
	ally_one.attack_performed.connect(
		_on_multi_combatant_attack_performed.bind(
			ally_one,
			attack_counts_by_attacker,
			last_attack_target_by_attacker
		)
	)
	ally_two.attack_performed.connect(
		_on_multi_combatant_attack_performed.bind(
			ally_two,
			attack_counts_by_attacker,
			last_attack_target_by_attacker
		)
	)
	ally_one.movement_started.connect(_on_movement_started)
	ally_two.movement_started.connect(_on_movement_started)
	ally_one.movement_stopped.connect(_on_movement_stopped)
	ally_two.movement_stopped.connect(_on_movement_stopped)

	_check(
		"Multi-combatant AIs select independent opposing targets",
		ally_one_ai.select_target() == enemy_one
			and ally_two_ai.select_target() == enemy_two
	)

	var starts_before_engagement: int = _movement_started_count
	var ally_one_start_position: Vector2 = ally_one.global_position
	var ally_two_start_position: Vector2 = ally_two.global_position
	ally_one_ai.start_pursuit()
	ally_two_ai.start_pursuit()
	_check(
		"Both multi-combatant AIs start pursuit",
		ally_one_ai.is_pursuing
			and ally_two_ai.is_pursuing
			and _movement_started_count == starts_before_engagement + 2
	)

	var ally_one_pursued: bool = false
	var ally_two_pursued: bool = false
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		ally_one_pursued = (
			ally_one.global_position.distance_to(enemy_one.global_position)
			< ally_one_start_position.distance_to(enemy_one.global_position) - 1.0
		)
		ally_two_pursued = (
			ally_two.global_position.distance_to(enemy_two.global_position)
			< ally_two_start_position.distance_to(enemy_two.global_position) - 1.0
		)
		if ally_one_pursued and ally_two_pursued:
			break
	_check("Both allies pursue their selected targets", ally_one_pursued and ally_two_pursued)

	var both_allies_attacked: bool = false
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		if (
			int(attack_counts_by_attacker[ally_one.combatant_id]) > 0
			and int(attack_counts_by_attacker[ally_two.combatant_id]) > 0
		):
			both_allies_attacked = true
			break
	_check(
		"Simultaneous attacks are attributed to the correct allies",
		both_allies_attacked
			and last_attack_target_by_attacker[ally_one.combatant_id] == enemy_one.combatant_id
			and last_attack_target_by_attacker[ally_two.combatant_id] == enemy_two.combatant_id
	)

	var ally_one_attacks_when_both_first_hit: int = int(
		attack_counts_by_attacker[ally_one.combatant_id]
	)
	var ally_two_attacks_when_both_first_hit: int = int(
		attack_counts_by_attacker[ally_two.combatant_id]
	)
	for _frame in range(35):
		await get_tree().physics_frame
	_check(
		"One AI cooldown does not delay the other AI's attacks",
		int(attack_counts_by_attacker[ally_one.combatant_id])
			> ally_one_attacks_when_both_first_hit
			and int(attack_counts_by_attacker[ally_two.combatant_id])
				== ally_two_attacks_when_both_first_hit
	)

	var ally_one_distance_to_backup: float = ally_one.global_position.distance_to(
		enemy_two.global_position
	)
	enemy_one_state.apply_damage(enemy_one_state.current_health)
	var enemy_one_collision: CollisionShape2D = enemy_one.get_node(
		"CollisionShape2D"
	) as CollisionShape2D
	enemy_one_collision.set_deferred("disabled", true)
	var ally_one_switched_target: bool = false
	var ally_two_attacked_after_target_death: bool = false
	var ally_two_attack_count_at_death: int = int(
		attack_counts_by_attacker[ally_two.combatant_id]
	)
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		ally_one_switched_target = (
			ally_one_ai.select_target() == enemy_two
			and ally_one.global_position.distance_to(enemy_two.global_position)
				< ally_one_distance_to_backup - 1.0
		)
		ally_two_attacked_after_target_death = (
			int(attack_counts_by_attacker[ally_two.combatant_id])
			> ally_two_attack_count_at_death
		)
		if ally_one_switched_target and ally_two_attacked_after_target_death:
			break
	_check(
		"AI switches to the remaining enemy after its target is defeated",
		not enemy_one_state.is_alive and ally_one_switched_target
	)
	_check(
		"Other AI continues operating independently after target death",
		ally_two_ai.is_pursuing
			and ally_two_ai.select_target() == enemy_two
			and ally_two_attacked_after_target_death
			and enemy_two_state.is_alive
	)

	ally_one_state.apply_damage(ally_one_state.current_health)
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		if not ally_one_ai.is_pursuing:
			break
	_check(
		"Defeated ally stops its AI without stopping the other AI",
		not ally_one_state.is_alive
			and not ally_one_ai.is_pursuing
			and ally_one.velocity == Vector2.ZERO
			and ally_two_ai.is_pursuing
			and ally_two_ai.select_target() == enemy_two
	)

	var starts_before_final_pursuit: int = _movement_started_count
	enemy_two.global_position = ally_two.global_position + Vector2(180.0, 0.0)
	var ally_two_pursued_final_target: bool = false
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		if (
			_movement_started_count > starts_before_final_pursuit
			and ally_two.velocity != Vector2.ZERO
		):
			ally_two_pursued_final_target = true
			break
	_check(
		"Remaining AI is moving before its final opponent is defeated",
		ally_two_pursued_final_target
	)

	var stops_before_no_opponents: int = _movement_stopped_count
	enemy_two_state.apply_damage(enemy_two_state.current_health)
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		if _movement_stopped_count > stops_before_no_opponents:
			break
	_check(
		"Both controllers stop moving when no valid opponents remain",
		not enemy_two_state.is_alive
			and not ally_one_ai.is_pursuing
			and ally_two_ai.is_pursuing
			and ally_one_ai.select_target() == null
			and ally_two_ai.select_target() == null
			and ally_one.velocity == Vector2.ZERO
			and ally_two.velocity == Vector2.ZERO
			and _movement_stopped_count == stops_before_no_opponents + 1
	)

	ally_one_ai.stop_pursuit()
	ally_two_ai.stop_pursuit()
	ally_one_ai.queue_free()
	ally_two_ai.queue_free()
	for combatant in [ally_one, ally_two, enemy_one, enemy_two]:
		combatant.queue_free()
	await get_tree().process_frame


func _run_combat_encounter_tests() -> void:
	await _run_invalid_encounter_setup_test()
	await _run_encounter_roster_lifecycle_test()
	await _run_freed_encounter_combatant_test()
	await _run_encounter_outcome_test(
		&"encounter_enemy_victory",
		"Encounter reports enemy victory",
		CombatEncounter.Outcome.ENEMY_VICTORY,
		true,
		false
	)
	await _run_encounter_outcome_test(
		&"encounter_draw",
		"Encounter reports a draw when both factions are defeated",
		CombatEncounter.Outcome.DRAW,
		true,
		true
	)
	await _run_encounter_outcome_test(
		&"encounter_aborted",
		"Manual encounter end reports ABORTED once",
		CombatEncounter.Outcome.ABORTED,
		false,
		false,
		true
	)


func _run_encounter_outcome_presentation_tests() -> void:
	await _check_encounter_outcome_presentation(
		CombatEncounter.Outcome.ALLY_VICTORY,
		"Victory",
		"Your squad has won the encounter."
	)
	await _check_encounter_outcome_presentation(
		CombatEncounter.Outcome.ENEMY_VICTORY,
		"Defeat",
		"Your squad has been defeated."
	)
	await _check_encounter_outcome_presentation(
		CombatEncounter.Outcome.DRAW,
		"Draw",
		"Neither side remains standing."
	)
	await _check_encounter_outcome_presentation(
		CombatEncounter.Outcome.ABORTED,
		"Encounter Aborted",
		"The encounter has ended."
	)


func _check_encounter_outcome_presentation(
	outcome: int,
	expected_title: String,
	expected_description: String
) -> void:
	var encounter: CombatEncounter = CombatEncounterResource.new()
	var presentation: EncounterOutcomePresentation = (
		EncounterOutcomePresentationScene.instantiate() as EncounterOutcomePresentation
	)
	if not is_instance_valid(encounter) or not is_instance_valid(presentation):
		_check("Encounter outcome presentation test setup instantiates", false)
		if is_instance_valid(encounter):
			encounter.free()
		if is_instance_valid(presentation):
			presentation.free()
		return

	add_child(encounter)
	add_child(presentation)
	var configured: bool = presentation.configure(encounter)
	var overlay_blocker: Control = presentation.get_node("OverlayBlocker") as Control
	var outcome_title: Label = presentation.get_node(
		"OverlayBlocker/CenterPanel/Content/OutcomeTitle"
	) as Label
	var outcome_description: Label = presentation.get_node(
		"OverlayBlocker/CenterPanel/Content/OutcomeDescription"
	) as Label
	_check(
		"Outcome presentation connects to the configured encounter",
		configured
			and presentation.get_encounter() == encounter
			and encounter.encounter_ended.is_connected(
				Callable(presentation, "_on_encounter_ended")
			)
	)
	_check(
		"Outcome overlay starts hidden and blocks input only while shown",
		not overlay_blocker.visible and overlay_blocker.mouse_filter == Control.MOUSE_FILTER_STOP
	)

	encounter.encounter_ended.emit(outcome)
	_check(
		"Outcome presentation displays %s" % expected_title,
		overlay_blocker.visible
			and outcome_title.text == expected_title
			and outcome_description.text == expected_description
	)
	var displayed_title: String = outcome_title.text
	var repeated_outcome: int = (
		CombatEncounter.Outcome.ABORTED
		if outcome != CombatEncounter.Outcome.ABORTED
		else CombatEncounter.Outcome.ALLY_VICTORY
	)
	encounter.encounter_ended.emit(repeated_outcome)
	_check(
		"Outcome presentation ignores duplicate end signals",
		overlay_blocker.visible and outcome_title.text == displayed_title
	)

	encounter.queue_free()
	presentation.queue_free()
	await get_tree().process_frame


func _run_tactical_command_controller_tests() -> void:
	var ally_one: Combatant = _create_target_test_combatant(
		&"tactical_command_ally_one",
		Combatant.Faction.ALLY,
		Vector2(34000.0, 9000.0)
	)
	var ally_two: Combatant = _create_target_test_combatant(
		&"tactical_command_ally_two",
		Combatant.Faction.ALLY,
		Vector2(34000.0, 9500.0)
	)
	var enemy_one: Combatant = _create_target_test_combatant(
		&"tactical_command_enemy_one",
		Combatant.Faction.ENEMY,
		Vector2(34400.0, 9000.0)
	)
	var enemy_two: Combatant = _create_target_test_combatant(
		&"tactical_command_enemy_two",
		Combatant.Faction.ENEMY,
		Vector2(34040.0, 9100.0)
	)
	var unregistered_ally: Combatant = _create_target_test_combatant(
		&"tactical_command_unregistered_ally",
		Combatant.Faction.ALLY,
		Vector2(34200.0, 9500.0)
	)
	var unregistered_enemy: Combatant = _create_target_test_combatant(
		&"tactical_command_unregistered_enemy",
		Combatant.Faction.ENEMY,
		Vector2(34300.0, 9300.0)
	)
	var command_controller: TacticalCommandController = (
		TacticalCommandControllerResource.new() as TacticalCommandController
	)
	if (
		ally_one == null
		or ally_two == null
		or enemy_one == null
		or enemy_two == null
		or unregistered_ally == null
		or unregistered_enemy == null
		or command_controller == null
	):
		_check("Tactical command test setup instantiates", false)
		if is_instance_valid(command_controller):
			command_controller.queue_free()
		await _cleanup_encounter_test(
			null,
			[
				ally_one,
				ally_two,
				enemy_one,
				enemy_two,
				unregistered_ally,
				unregistered_enemy
			]
		)
		return

	add_child(command_controller)
	var accepted_events: Array = []
	var rejected_events: Array = []
	command_controller.command_accepted.connect(
		_on_tactical_command_accepted.bind(accepted_events)
	)
	command_controller.command_rejected.connect(
		_on_tactical_command_rejected.bind(rejected_events)
	)
	_check("TacticalCommandController instantiates", is_instance_valid(command_controller))

	var encounter: CombatEncounter = CombatEncounterResource.new()
	add_child(encounter)
	var ally_one_ai: CombatAI = encounter.register_combatant(ally_one)
	var ally_two_ai: CombatAI = encounter.register_combatant(ally_two)
	var enemy_one_ai: CombatAI = encounter.register_combatant(enemy_one)
	var enemy_two_ai: CombatAI = encounter.register_combatant(enemy_two)
	if (
		not is_instance_valid(ally_one_ai)
		or not is_instance_valid(ally_two_ai)
		or not is_instance_valid(enemy_one_ai)
		or not is_instance_valid(enemy_two_ai)
	):
		_check("Tactical command participants register", false)
		command_controller.queue_free()
		await _cleanup_encounter_test(
			encounter,
			[
				ally_one,
				ally_two,
				enemy_one,
				enemy_two,
				unregistered_ally,
				unregistered_enemy
			]
		)
		return

	_check_focus_command_attempt(
		"Focus command rejects an unassigned encounter",
		command_controller,
		ally_one,
		enemy_one,
		false,
		accepted_events,
		rejected_events
	)
	_check("Valid encounter reference can be assigned", command_controller.set_encounter(encounter))
	_check_focus_command_attempt(
		"Focus command rejects an encounter that has not started",
		command_controller,
		ally_one,
		enemy_one,
		false,
		accepted_events,
		rejected_events
	)
	_check_clear_focus_command_attempt(
		"Clear-focus rejects an encounter that has not started",
		command_controller,
		ally_one,
		false,
		accepted_events,
		rejected_events
	)

	var encounter_started: bool = encounter.start_encounter()
	_check("Tactical command test encounter starts", encounter_started)
	_check(
		"Normal AI selection prefers the nearer enemy before focus",
		ally_one_ai.select_target() == enemy_two
	)
	_check_focus_command_attempt(
		"Focus command succeeds for registered opposing Combatants",
		command_controller,
		ally_one,
		enemy_one,
		true,
		accepted_events,
		rejected_events
	)
	_check(
		"Successful focus reaches only the commanding Combatant's AI",
		ally_one_ai.select_target() == enemy_one
			and ally_two_ai.select_target() == enemy_two
	)
	_check(
		"Accepted signal identifies the focus command and target",
		accepted_events.size() == 1
			and accepted_events[0][0] == ally_one
			and accepted_events[0][1] == TacticalCommandController.COMMAND_FOCUS_TARGET
			and accepted_events[0][2] == enemy_one
	)

	_check_focus_command_attempt(
		"Focus command rejects an unregistered ally",
		command_controller,
		unregistered_ally,
		enemy_one,
		false,
		accepted_events,
		rejected_events
	)
	_check_focus_command_attempt(
		"Focus command rejects an unregistered target",
		command_controller,
		ally_one,
		unregistered_enemy,
		false,
		accepted_events,
		rejected_events
	)
	_check_focus_command_attempt(
		"Focus command rejects a same-faction target",
		command_controller,
		ally_one,
		ally_two,
		false,
		accepted_events,
		rejected_events
	)
	_check_focus_command_attempt(
		"Focus command rejects its commanding Combatant as target",
		command_controller,
		ally_one,
		ally_one,
		false,
		accepted_events,
		rejected_events
	)
	_check_focus_command_attempt(
		"Focus command rejects a non-allied commanding Combatant",
		command_controller,
		enemy_one,
		ally_one,
		false,
		accepted_events,
		rejected_events
	)

	ally_two.receive_damage(ally_two.current_health)
	_check_focus_command_attempt(
		"Focus command rejects a defeated ally",
		command_controller,
		ally_two,
		enemy_one,
		false,
		accepted_events,
		rejected_events
	)
	enemy_two.receive_damage(enemy_two.current_health)
	_check_focus_command_attempt(
		"Focus command rejects a defeated target",
		command_controller,
		ally_one,
		enemy_two,
		false,
		accepted_events,
		rejected_events
	)
	_check(
		"Rejected commands preserve the existing valid focus",
		ally_one_ai.select_target() == enemy_one
	)

	_check_focus_command_attempt(
		"Focus command safely rejects a null ally",
		command_controller,
		null,
		enemy_one,
		false,
		accepted_events,
		rejected_events
	)
	_check_focus_command_attempt(
		"Focus command safely rejects a null target",
		command_controller,
		ally_one,
		null,
		false,
		accepted_events,
		rejected_events
	)

	var freed_ally: Combatant = _create_target_test_combatant(
		&"tactical_command_freed_ally",
		Combatant.Faction.ALLY,
		Vector2(34500.0, 9500.0)
	)
	var freed_enemy: Combatant = _create_target_test_combatant(
		&"tactical_command_freed_enemy",
		Combatant.Faction.ENEMY,
		Vector2(34500.0, 9300.0)
	)
	if freed_ally != null and freed_enemy != null:
		freed_ally.free()
		freed_enemy.free()
		_check_focus_command_attempt(
			"Focus command safely rejects freed references",
			command_controller,
			freed_ally,
			enemy_one,
			false,
			accepted_events,
			rejected_events
		)
		_check_focus_command_attempt(
			"Focus command safely rejects a freed target",
			command_controller,
			ally_one,
			freed_enemy,
			false,
			accepted_events,
			rejected_events
		)
	else:
		_check("Freed-reference command test participants instantiate", false)
		if is_instance_valid(freed_ally):
			freed_ally.queue_free()
		if is_instance_valid(freed_enemy):
			freed_enemy.queue_free()

	_check_clear_focus_command_attempt(
		"Clear-focus succeeds for a registered living ally",
		command_controller,
		ally_one,
		true,
		accepted_events,
		rejected_events
	)
	_check(
		"Clear-focus accepted signal identifies the command with no target",
		accepted_events.size() == 2
			and accepted_events[1][0] == ally_one
			and accepted_events[1][1] == TacticalCommandController.COMMAND_CLEAR_FOCUS
			and accepted_events[1][2] == null
	)
	_check_clear_focus_command_attempt(
		"Clearing an empty focus succeeds idempotently",
		command_controller,
		ally_one,
		true,
		accepted_events,
		rejected_events
	)
	_check_clear_focus_command_attempt(
		"Clear-focus rejects an unregistered ally",
		command_controller,
		unregistered_ally,
		false,
		accepted_events,
		rejected_events
	)
	_check_clear_focus_command_attempt(
		"Clear-focus rejects a defeated ally",
		command_controller,
		ally_two,
		false,
		accepted_events,
		rejected_events
	)

	_check(
		"Rejected signal reports command type and reason",
		not rejected_events.is_empty()
			and rejected_events[0][1] == TacticalCommandController.COMMAND_FOCUS_TARGET
			and rejected_events[0][2] != &""
	)
	encounter.end_encounter()
	_check_focus_command_attempt(
		"Focus command rejects an ended encounter",
		command_controller,
		ally_one,
		enemy_one,
		false,
		accepted_events,
		rejected_events
	)
	_check_clear_focus_command_attempt(
		"Clear-focus rejects an ended encounter",
		command_controller,
		ally_one,
		false,
		accepted_events,
		rejected_events
	)
	_check_hold_command_attempt(
		"Hold Position rejects an ended encounter",
		command_controller,
		ally_one,
		false,
		accepted_events,
		rejected_events
	)
	_check_clear_command_attempt(
		"Clear Command rejects an ended encounter",
		command_controller,
		ally_one,
		false,
		accepted_events,
		rejected_events
	)
	_check(
		"Every command attempt emitted exactly one result signal",
		accepted_events.size() + rejected_events.size() == 23
	)

	command_controller.queue_free()
	await _cleanup_encounter_test(
		encounter,
		[
			ally_one,
			ally_two,
			enemy_one,
			enemy_two,
			unregistered_ally,
			unregistered_enemy
		]
	)


func _run_hold_position_command_tests() -> void:
	var ally_one: Combatant = _create_target_test_combatant(
		&"hold_position_ally_one",
		Combatant.Faction.ALLY,
		Vector2(40000.0, 12000.0)
	)
	var ally_two: Combatant = _create_target_test_combatant(
		&"hold_position_ally_two",
		Combatant.Faction.ALLY,
		Vector2(44000.0, 12000.0)
	)
	var defeated_ally: Combatant = _create_target_test_combatant(
		&"hold_position_defeated_ally",
		Combatant.Faction.ALLY,
		Vector2(42000.0, 14000.0)
	)
	var removed_ally: Combatant = _create_target_test_combatant(
		&"hold_position_removed_ally",
		Combatant.Faction.ALLY,
		Vector2(42500.0, 14000.0)
	)
	var unregistered_ally: Combatant = _create_target_test_combatant(
		&"hold_position_unregistered_ally",
		Combatant.Faction.ALLY,
		Vector2(43000.0, 14000.0)
	)
	var enemy_one: Combatant = _create_target_test_combatant(
		&"hold_position_enemy_one",
		Combatant.Faction.ENEMY,
		Vector2(40400.0, 12000.0)
	)
	var enemy_two: Combatant = _create_target_test_combatant(
		&"hold_position_enemy_two",
		Combatant.Faction.ENEMY,
		Vector2(44400.0, 12000.0)
	)
	var encounter: CombatEncounter = CombatEncounterResource.new()
	var command_controller: TacticalCommandController = (
		TacticalCommandControllerResource.new() as TacticalCommandController
	)
	var participants: Array = [
		ally_one,
		ally_two,
		defeated_ally,
		removed_ally,
		unregistered_ally,
		enemy_one,
		enemy_two
	]
	if (
		ally_one == null
		or ally_two == null
		or defeated_ally == null
		or removed_ally == null
		or unregistered_ally == null
		or enemy_one == null
		or enemy_two == null
		or not is_instance_valid(encounter)
		or not is_instance_valid(command_controller)
	):
		_check("Hold Position test setup instantiates", false)
		if is_instance_valid(command_controller):
			command_controller.queue_free()
		if is_instance_valid(encounter):
			encounter.queue_free()
		await _cleanup_encounter_test(null, participants)
		return

	add_child(encounter)
	add_child(command_controller)
	var accepted_events: Array = []
	var rejected_events: Array = []
	command_controller.command_accepted.connect(
		_on_tactical_command_accepted.bind(accepted_events)
	)
	command_controller.command_rejected.connect(
		_on_tactical_command_rejected.bind(rejected_events)
	)
	var allied_units: Array[Combatant] = [
		ally_one,
		ally_two,
		defeated_ally,
		removed_ally
	]
	var enemy_units: Array[Combatant] = [enemy_one, enemy_two]
	for ally in allied_units:
		ally.movement_speed = 60.0
		ally.attack_range = 48.0
		ally.attack_damage = 10
	for enemy in enemy_units:
		enemy.movement_speed = 180.0
		enemy.attack_range = 48.0
		enemy.attack_damage = 0

	var encounter_registered: bool = command_controller.set_encounter(encounter)
	var ally_one_ai: CombatAI = encounter.register_combatant(ally_one)
	var ally_two_ai: CombatAI = encounter.register_combatant(ally_two)
	var defeated_ally_ai: CombatAI = encounter.register_combatant(defeated_ally)
	var removed_ally_ai: CombatAI = encounter.register_combatant(removed_ally)
	var enemy_one_ai: CombatAI = encounter.register_combatant(enemy_one)
	var enemy_two_ai: CombatAI = encounter.register_combatant(enemy_two)
	if (
		not encounter_registered
		or not is_instance_valid(ally_one_ai)
		or not is_instance_valid(ally_two_ai)
		or not is_instance_valid(defeated_ally_ai)
		or not is_instance_valid(removed_ally_ai)
		or not is_instance_valid(enemy_one_ai)
		or not is_instance_valid(enemy_two_ai)
	):
		_check("Hold Position test participants register", false)
		command_controller.queue_free()
		await _cleanup_encounter_test(encounter, participants)
		return

	_check_hold_command_attempt(
		"Hold Position rejects an encounter that has not started",
		command_controller,
		ally_one,
		false,
		accepted_events,
		rejected_events
	)
	ally_one.movement_started.connect(_on_movement_started)
	ally_two.movement_started.connect(_on_movement_started)
	var movement_starts_before_encounter: int = _movement_started_count
	var encounter_started: bool = encounter.start_encounter()
	_check("Hold Position test encounter starts", encounter_started)
	enemy_one_ai.stop_pursuit()
	enemy_two_ai.stop_pursuit()
	_check(
		"Both allies begin autonomous pursuit before tactical commands",
		encounter_started
			and ally_one_ai.is_pursuing
			and ally_two_ai.is_pursuing
			and _movement_started_count == movement_starts_before_encounter + 2
	)

	var removed_from_encounter: bool = (
		encounter.get_ai_for(removed_ally) == removed_ally_ai
	)
	encounter.unregister_combatant(removed_ally)
	defeated_ally.receive_damage(defeated_ally.current_health)
	_check(
		"Removed and defeated allies are set up for command rejection",
		removed_from_encounter
			and encounter.get_ai_for(removed_ally) == null
			and not defeated_ally.is_alive()
	)

	_check_hold_command_attempt(
		"Hold Position succeeds for a registered living ally",
		command_controller,
		ally_one,
		true,
		accepted_events,
		rejected_events
	)
	var ally_one_hold_position: Vector2 = ally_one.global_position
	_check(
		"Hold Position immediately stops the ally's pursuit",
		ally_one_ai.is_holding_position and ally_one.velocity == Vector2.ZERO
	)
	var ally_two_position_before_hold_wait: Vector2 = ally_two.global_position
	for _frame in range(12):
		await get_tree().physics_frame
	_check(
		"Held ally stays in place while another ally continues pursuing",
		ally_one.global_position.distance_to(ally_one_hold_position) <= 0.1
			and ally_two.global_position.distance_to(ally_two_position_before_hold_wait) > 0.1
			and not ally_two_ai.is_holding_position
	)
	_check(
		"Hold Position acceptance identifies the ally and command",
		accepted_events.size() == 1
			and accepted_events[0][0] == ally_one
			and accepted_events[0][1] == TacticalCommandController.COMMAND_HOLD_POSITION
			and accepted_events[0][2] == null
	)

	var enemy_health_before_entering_range: int = enemy_one.current_health
	enemy_one.global_position = ally_one_hold_position + Vector2(24.0, 0.0)
	var held_ally_attack_observed: bool = false
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		if enemy_one.current_health < enemy_health_before_entering_range:
			held_ally_attack_observed = true
			break
	_check(
		"Held ally attacks an enemy that enters attack range",
		held_ally_attack_observed
			and enemy_one.current_health
				== enemy_health_before_entering_range - ally_one.attack_damage
			and ally_one.global_position.distance_to(ally_one_hold_position) <= 0.1
	)

	enemy_one.global_position = ally_one_hold_position + Vector2(200.0, 0.0)
	var enemy_health_after_leaving_range: int = enemy_one.current_health
	for _frame in range(24):
		await get_tree().physics_frame
	_check(
		"Held ally does not pursue an enemy outside attack range",
		ally_one_ai.is_holding_position
			and ally_one.global_position.distance_to(ally_one_hold_position) <= 0.1
			and enemy_one.current_health == enemy_health_after_leaving_range
	)

	var ally_two_hold_position: Vector2 = ally_two.global_position
	_check_hold_command_attempt(
		"Second ally can hold position independently",
		command_controller,
		ally_two,
		true,
		accepted_events,
		rejected_events
	)
	for _frame in range(12):
		await get_tree().physics_frame
	_check(
		"Multiple allies hold position across repeated AI updates",
		ally_one_ai.is_holding_position
			and ally_two_ai.is_holding_position
			and ally_one.global_position.distance_to(ally_one_hold_position) <= 0.1
			and ally_two.global_position.distance_to(ally_two_hold_position) <= 0.1
	)

	var freed_ally: Combatant = _create_target_test_combatant(
		&"hold_position_freed_ally",
		Combatant.Faction.ALLY,
		Vector2(43500.0, 14000.0)
	)
	if is_instance_valid(freed_ally):
		freed_ally.free()
		_check_hold_command_attempt(
			"Hold Position rejects a freed Combatant reference",
			command_controller,
			freed_ally,
			false,
			accepted_events,
			rejected_events
		)
	else:
		_check("Freed Hold Position test ally instantiates", false)
	_check_hold_command_attempt(
		"Hold Position rejects a null Combatant",
		command_controller,
		null,
		false,
		accepted_events,
		rejected_events
	)
	_check_hold_command_attempt(
		"Hold Position rejects an unregistered ally",
		command_controller,
		unregistered_ally,
		false,
		accepted_events,
		rejected_events
	)
	_check_hold_command_attempt(
		"Hold Position rejects a defeated ally",
		command_controller,
		defeated_ally,
		false,
		accepted_events,
		rejected_events
	)
	_check_hold_command_attempt(
		"Hold Position rejects an unregistered Combatant removed from encounter",
		command_controller,
		removed_ally,
		false,
		accepted_events,
		rejected_events
	)
	_check_hold_command_attempt(
		"Hold Position rejects an enemy Combatant",
		command_controller,
		enemy_one,
		false,
		accepted_events,
		rejected_events
	)
	_check(
		"Rejected commands do not change another ally's held position",
		ally_one_ai.is_holding_position
			and ally_one.global_position.distance_to(ally_one_hold_position) <= 0.1
	)
	_check_clear_command_attempt(
		"Clear Command rejects a defeated ally",
		command_controller,
		defeated_ally,
		false,
		accepted_events,
		rejected_events
	)
	_check_clear_command_attempt(
		"Clear Command rejects an ally removed from encounter",
		command_controller,
		removed_ally,
		false,
		accepted_events,
		rejected_events
	)

	_check(
		"Hold Position commands are accepted independently for each ally",
		accepted_events.size() == 2
			and accepted_events[1][0] == ally_two
			and accepted_events[1][1] == TacticalCommandController.COMMAND_HOLD_POSITION
	)
	_check(
		"Focus Target overwrites Hold Position for only the commanded ally",
		command_controller.issue_focus_target_command(ally_two, enemy_one)
			and not ally_two_ai.is_holding_position
			and ally_two_ai.select_target() == enemy_one
			and ally_one_ai.is_holding_position
	)
	var ally_two_position_before_focus_pursuit: Vector2 = ally_two.global_position
	var ally_two_distance_to_focus: float = ally_two.global_position.distance_to(
		enemy_one.global_position
	)
	var focus_pursuit_observed: bool = false
	for _frame in range(12):
		await get_tree().physics_frame
		if (
			ally_two.global_position.distance_to(enemy_one.global_position)
			< ally_two_distance_to_focus - 0.1
		):
			focus_pursuit_observed = true
			break
	_check(
		"Focus Target restores pursuit without moving another held ally",
		focus_pursuit_observed
			and ally_two.global_position.distance_to(
				ally_two_position_before_focus_pursuit
			) > 0.1
			and ally_one_ai.is_holding_position
			and ally_one.global_position.distance_to(ally_one_hold_position) <= 0.1
	)

	_check_clear_command_attempt(
		"Clear Command succeeds while Focus Target is active",
		command_controller,
		ally_two,
		true,
		accepted_events,
		rejected_events
	)
	_check(
		"Clear Command acceptance identifies its ally with no target",
		accepted_events.size() == 4
			and accepted_events[3][0] == ally_two
			and accepted_events[3][1] == TacticalCommandController.COMMAND_CLEAR_COMMAND
			and accepted_events[3][2] == null
	)
	var ally_two_distance_to_autonomous_target: float = ally_two.global_position.distance_to(
		enemy_two.global_position
	)
	_check(
		"Clear Command restores autonomous target selection and pursuit",
		not ally_two_ai.is_holding_position
			and ally_two_ai.select_target() == enemy_two
			and ally_two_ai.is_pursuing
	)
	var autonomous_pursuit_observed: bool = false
	for _frame in range(12):
		await get_tree().physics_frame
		if (
			ally_two.global_position.distance_to(enemy_two.global_position)
			< ally_two_distance_to_autonomous_target - 0.1
		):
			autonomous_pursuit_observed = true
			break
	_check(
		"Cleared ally pursues its autonomous target",
		autonomous_pursuit_observed
			and ally_one_ai.is_holding_position
			and ally_one.global_position.distance_to(ally_one_hold_position) <= 0.1
	)

	var ally_one_distance_before_clear: float = ally_one.global_position.distance_to(
		enemy_one.global_position
	)
	_check_clear_command_attempt(
		"Clear Command succeeds while Hold Position is active",
		command_controller,
		ally_one,
		true,
		accepted_events,
		rejected_events
	)
	_check(
		"Clear Command also emits the general command type for Hold Position",
		accepted_events.size() == 5
			and accepted_events[4][0] == ally_one
			and accepted_events[4][1] == TacticalCommandController.COMMAND_CLEAR_COMMAND
			and accepted_events[4][2] == null
	)
	_check(
		"Clearing Hold Position restores autonomous pursuit",
		not ally_one_ai.is_holding_position
			and ally_one_ai.is_pursuing
			and ally_one_ai.select_target() == enemy_one
	)
	var cleared_hold_pursuit_observed: bool = false
	for _frame in range(12):
		await get_tree().physics_frame
		if (
			ally_one.global_position.distance_to(enemy_one.global_position)
			< ally_one_distance_before_clear - 0.1
		):
			cleared_hold_pursuit_observed = true
			break
	_check(
		"Ally resumes movement after clearing Hold Position",
		cleared_hold_pursuit_observed
	)

	command_controller.queue_free()
	await _cleanup_encounter_test(encounter, participants)


func _run_tactical_input_controller_tests() -> void:
	var ally_one: Combatant = _create_target_test_combatant(
		&"tactical_input_ally_one",
		Combatant.Faction.ALLY,
		Vector2(34700.0, 9800.0)
	)
	var ally_two: Combatant = _create_target_test_combatant(
		&"tactical_input_ally_two",
		Combatant.Faction.ALLY,
		Vector2(35000.0, 10000.0)
	)
	var enemy_one: Combatant = _create_target_test_combatant(
		&"tactical_input_enemy_one",
		Combatant.Faction.ENEMY,
		Vector2(35400.0, 9800.0)
	)
	var enemy_two: Combatant = _create_target_test_combatant(
		&"tactical_input_enemy_two",
		Combatant.Faction.ENEMY,
		Vector2(35060.0, 10000.0)
	)
	var encounter: CombatEncounter = CombatEncounterResource.new()
	var command_controller: TacticalCommandController = (
		TacticalCommandControllerResource.new() as TacticalCommandController
	)
	var input_controller: TacticalInputController = (
		TacticalInputControllerResource.new() as TacticalInputController
	)
	var tactical_hud: TacticalHUD = TacticalHUDScene.instantiate() as TacticalHUD
	if (
		ally_one == null
		or ally_two == null
		or enemy_one == null
		or enemy_two == null
		or not is_instance_valid(encounter)
		or not is_instance_valid(command_controller)
		or not is_instance_valid(input_controller)
		or not is_instance_valid(tactical_hud)
	):
		_check("Tactical input test setup instantiates", false)
		if is_instance_valid(command_controller):
			command_controller.queue_free()
		if is_instance_valid(input_controller):
			input_controller.queue_free()
		if is_instance_valid(tactical_hud):
			tactical_hud.queue_free()
		if is_instance_valid(encounter):
			encounter.queue_free()
		await _cleanup_encounter_test(null, [ally_one, ally_two, enemy_one, enemy_two])
		return

	add_child(encounter)
	add_child(command_controller)
	add_child(input_controller)
	add_child(tactical_hud)
	ally_one.display_name = "Input Ally One"
	ally_two.display_name = "Input Ally Two"
	enemy_one.display_name = "Input Enemy One"
	enemy_two.display_name = "Input Enemy Two"
	var ally_one_ai: CombatAI = encounter.register_combatant(ally_one)
	var ally_two_ai: CombatAI = encounter.register_combatant(ally_two)
	var enemy_one_ai: CombatAI = encounter.register_combatant(enemy_one)
	var enemy_two_ai: CombatAI = encounter.register_combatant(enemy_two)
	if (
		not is_instance_valid(ally_one_ai)
		or not is_instance_valid(ally_two_ai)
		or not is_instance_valid(enemy_one_ai)
		or not is_instance_valid(enemy_two_ai)
	):
		_check("Tactical input participants register", false)
		input_controller.queue_free()
		command_controller.queue_free()
		tactical_hud.queue_free()
		await _cleanup_encounter_test(
			encounter,
			[ally_one, ally_two, enemy_one, enemy_two]
		)
		return

	var command_controller_assigned: bool = command_controller.set_encounter(encounter)
	var input_controller_assigned: bool = (
		input_controller.set_tactical_command_controller(command_controller)
	)
	var hud_configured: bool = tactical_hud.configure(
		input_controller,
		command_controller
	)
	var selected_ally_label: Label = tactical_hud.get_node(
		"HUDRoot/BottomPanel/ContentContainer/SelectionRow/SelectedAllyLabel"
	) as Label
	var selected_enemy_label: Label = tactical_hud.get_node(
		"HUDRoot/BottomPanel/ContentContainer/SelectionRow/SelectedEnemyLabel"
	) as Label
	var command_feedback_label: Label = tactical_hud.get_node(
		"HUDRoot/BottomPanel/ContentContainer/CommandRow/CommandFeedbackLabel"
	) as Label
	var hold_position_button: Button = tactical_hud.get_node(
		"HUDRoot/BottomPanel/ContentContainer/CommandRow/HoldPositionButton"
	) as Button
	var clear_command_button: Button = tactical_hud.get_node(
		"HUDRoot/BottomPanel/ContentContainer/CommandRow/ClearCommandButton"
	) as Button
	_check("TacticalInputController instantiates", is_instance_valid(input_controller))
	_check("Valid tactical command controller can be assigned", input_controller_assigned)
	_check("TacticalHUD instantiates and configures", hud_configured)
	_check(
		"TacticalHUD references the existing controllers",
		tactical_hud.get_tactical_input_controller() == input_controller
			and tactical_hud.get_tactical_command_controller() == command_controller
	)
	_check(
		"TacticalInputController initially has no selected Combatants",
		input_controller.get_selected_ally() == null
			and input_controller.get_selected_enemy() == null
	)
	_check(
		"HUD starts with placeholder labels and disabled command buttons",
		selected_ally_label.text == "Ally: None selected"
			and selected_enemy_label.text == "Enemy: None selected"
			and hold_position_button.disabled
			and clear_command_button.disabled
	)

	var command_rejections: Array = []
	var ally_selection_events: Array = []
	var enemy_selection_events: Array = []
	input_controller.command_rejected.connect(
		_on_tactical_command_rejected.bind(command_rejections)
	)
	input_controller.selected_ally_changed.connect(
		_on_tactical_ally_selection_changed.bind(ally_selection_events)
	)
	input_controller.selected_enemy_changed.connect(
		_on_tactical_enemy_selection_changed.bind(enemy_selection_events)
	)

	var allies: Array[Combatant] = [ally_one, ally_two]
	var enemies: Array[Combatant] = [enemy_one, enemy_two]
	for combatant in allies + enemies:
		_check(
			"Combatant input hitbox registers for " + String(combatant.combatant_id),
			input_controller.register_combatant_input(combatant)
		)

	var encounter_started: bool = (
		command_controller_assigned
		and input_controller_assigned
		and encounter.start_encounter()
	)
	_check("Tactical input test encounter starts", encounter_started)
	_check("Selecting a valid ally succeeds", input_controller.select_ally(ally_one))
	var ally_one_indicator: CombatantSelectionIndicator = ally_one.get_node(
		"SelectionIndicator"
	) as CombatantSelectionIndicator
	var ally_two_indicator: CombatantSelectionIndicator = ally_two.get_node(
		"SelectionIndicator"
	) as CombatantSelectionIndicator
	var enemy_one_indicator: CombatantSelectionIndicator = enemy_one.get_node(
		"SelectionIndicator"
	) as CombatantSelectionIndicator
	var enemy_two_indicator: CombatantSelectionIndicator = enemy_two.get_node(
		"SelectionIndicator"
	) as CombatantSelectionIndicator
	_check(
		"Selected ally indicator becomes visible",
		input_controller.get_selected_ally() == ally_one
			and ally_one_indicator.visible
			and selected_ally_label.text == "Ally: Input Ally One"
			and not hold_position_button.disabled
			and not clear_command_button.disabled
	)
	_check(
		"Selecting an enemy updates its label and reports accepted focus",
		input_controller.select_enemy(enemy_one)
			and input_controller.get_selected_enemy() == enemy_one
			and enemy_one_indicator.visible
			and selected_enemy_label.text == "Enemy: Input Enemy One"
			and command_feedback_label.text
			== "Focus set: Input Ally One -> Input Enemy One."
			and ally_one_ai.select_target() == enemy_one
	)
	_check("Selecting a different valid ally succeeds", input_controller.select_ally(ally_two))
	_check(
		"Changing ally updates only the ally label and indicator",
		not ally_one_indicator.visible
			and ally_two_indicator.visible
			and input_controller.get_selected_ally() == ally_two
			and selected_ally_label.text == "Ally: Input Ally Two"
			and selected_enemy_label.text == "Enemy: Input Enemy One"
			and not hold_position_button.disabled
			and not clear_command_button.disabled
	)
	_check(
		"Selecting a different ally does not issue a focus command",
		ally_two_ai.select_target() == enemy_two
	)
	_check(
		"Selecting a new enemy updates the selected ally's focus and feedback",
		input_controller.select_enemy(enemy_two)
			and input_controller.get_selected_enemy() == enemy_two
			and not enemy_one_indicator.visible
			and enemy_two_indicator.visible
			and selected_enemy_label.text == "Enemy: Input Enemy Two"
			and command_feedback_label.text
			== "Focus set: Input Ally Two -> Input Enemy Two."
			and ally_two_ai.select_target() == enemy_two
	)
	hold_position_button.pressed.emit()
	_check(
		"Hold Position button applies command without changing selections",
		ally_two_ai.is_holding_position
			and input_controller.get_selected_ally() == ally_two
			and input_controller.get_selected_enemy() == enemy_two
			and command_feedback_label.text == "Hold Position set for Input Ally Two."
	)
	_check(
		"Focus Target overwrites Hold Position and updates the HUD",
		input_controller.select_enemy(enemy_one)
			and input_controller.get_selected_enemy() == enemy_one
			and enemy_one_indicator.visible
			and not enemy_two_indicator.visible
			and selected_enemy_label.text == "Enemy: Input Enemy One"
			and command_feedback_label.text
			== "Focus set: Input Ally Two -> Input Enemy One."
			and ally_two_ai.select_target() == enemy_one
			and not ally_two_ai.is_holding_position
	)
	clear_command_button.pressed.emit()
	_check(
		"Clear Command preserves both selections and displays acceptance",
		input_controller.get_selected_ally() == ally_two
			and input_controller.get_selected_enemy() == enemy_one
			and ally_two_ai.select_target() == enemy_two
			and ally_two_indicator.visible
			and enemy_one_indicator.visible
			and not enemy_two_indicator.visible
			and not clear_command_button.disabled
			and command_feedback_label.text == "Command cleared for Input Ally Two."
	)
	_check(
		"Legacy clear-focus API remains compatible",
		input_controller.clear_selected_ally_focus()
			and input_controller.get_selected_ally() == ally_two
			and input_controller.get_selected_enemy() == enemy_one
			and command_feedback_label.text == "Command cleared for Input Ally Two."
	)
	_check(
		"Wrong-faction ally selection is rejected without changing selection",
		not input_controller.select_ally(enemy_one)
			and input_controller.get_selected_ally() == ally_two
	)
	_check(
		"Wrong-faction enemy selection is rejected without changing selection",
		not input_controller.select_enemy(ally_one)
			and input_controller.get_selected_enemy() == enemy_one
	)
	_check(
		"Null Combatants are rejected safely",
		not input_controller.select_ally(null)
			and not input_controller.select_enemy(null)
			and input_controller.get_selected_ally() == ally_two
			and input_controller.get_selected_enemy() == enemy_one
	)

	var freed_ally: Combatant = _create_target_test_combatant(
		&"tactical_input_freed_ally",
		Combatant.Faction.ALLY,
		Vector2(35600.0, 10000.0)
	)
	var freed_enemy: Combatant = _create_target_test_combatant(
		&"tactical_input_freed_enemy",
		Combatant.Faction.ENEMY,
		Vector2(35700.0, 10000.0)
	)
	if is_instance_valid(freed_ally) and is_instance_valid(freed_enemy):
		freed_ally.free()
		freed_enemy.free()
		_check(
			"Freed Combatant references are rejected safely",
			not input_controller.select_ally(freed_ally)
				and not input_controller.select_enemy(freed_enemy)
				and input_controller.get_selected_ally() == ally_two
					and input_controller.get_selected_enemy() == enemy_one
		)
	else:
		_check("Freed-reference selection participants instantiate", false)
		if is_instance_valid(freed_ally):
			freed_ally.queue_free()
		if is_instance_valid(freed_enemy):
			freed_enemy.queue_free()

	encounter.end_encounter()
	_check(
		"Rejected focus command preserves valid selections and reports rejection",
		not input_controller.select_enemy(enemy_one)
			and input_controller.get_selected_ally() == ally_two
			and input_controller.get_selected_enemy() == enemy_one
			and command_rejections.size() == 1
			and command_rejections[0][0] == ally_two
			and command_rejections[0][1] == TacticalCommandController.COMMAND_FOCUS_TARGET
			and command_feedback_label.text.contains("Focus rejected for Input Ally Two")
			and command_feedback_label.text.contains("encounter inactive")
	)
	var rejected_clear: bool = input_controller.clear_selected_ally_command()
	_check(
		"Rejected clear-command request updates HUD feedback",
		not rejected_clear
			and command_rejections.size() == 2
			and command_rejections[1][1]
				== TacticalCommandController.COMMAND_CLEAR_COMMAND
			and command_feedback_label.text
			== "Clear command rejected for Input Ally Two: encounter inactive."
	)
	hold_position_button.pressed.emit()
	_check(
		"Rejected Hold Position request reports feedback without changing selection",
		command_rejections.size() == 3
			and command_rejections[2][1]
				== TacticalCommandController.COMMAND_HOLD_POSITION
			and input_controller.get_selected_ally() == ally_two
			and command_feedback_label.text
				== "Hold Position rejected for Input Ally Two: encounter inactive."
	)

	enemy_one.receive_damage(enemy_one.current_health)
	_check(
		"Defeated selected enemy is deselected and its indicator is hidden",
		input_controller.get_selected_enemy() == null
			and not enemy_one_indicator.visible
			and selected_enemy_label.text == "Enemy: None selected"
			and not input_controller.select_enemy(enemy_one)
	)
	enemy_two.receive_damage(enemy_two.current_health)
	_check(
		"Defeated enemy cannot be selected",
		not input_controller.select_enemy(enemy_two)
			and input_controller.get_selected_enemy() == null
			and not enemy_two_indicator.visible
	)
	ally_two.receive_damage(ally_two.current_health)
	_check(
		"Defeated selected ally is deselected and its indicator is hidden",
		input_controller.get_selected_ally() == null
			and not ally_two_indicator.visible
			and selected_ally_label.text == "Ally: None selected"
			and hold_position_button.disabled
			and clear_command_button.disabled
			and not input_controller.select_ally(ally_two)
	)
	_check(
		"Freed selected Combatant is deselected and its indicator is hidden",
		input_controller.select_ally(ally_one)
			and ally_one_indicator.visible
	)
	ally_one.free()
	_check(
		"Tree exit clears selection and frees its visual indicator",
		input_controller.get_selected_ally() == null
			and not is_instance_valid(ally_one_indicator)
			and selected_ally_label.text == "Ally: None selected"
			and hold_position_button.disabled
			and clear_command_button.disabled
	)
	_check(
		"Selection signals report changes and deselection",
		ally_selection_events.size() == 5
			and ally_selection_events[0] == ally_one
			and ally_selection_events[1] == ally_two
			and ally_selection_events[2] == null
			and ally_selection_events[3] == ally_one
			and ally_selection_events[4] == null
			and enemy_selection_events.size() == 4
			and enemy_selection_events[0] == enemy_one
			and enemy_selection_events[1] == enemy_two
			and enemy_selection_events[2] == enemy_one
			and enemy_selection_events[3] == null
	)

	input_controller.queue_free()
	command_controller.queue_free()
	tactical_hud.queue_free()
	await _cleanup_encounter_test(
		encounter,
		[ally_two, enemy_one, enemy_two]
	)


func _run_combat_scene_integration_tests() -> void:
	var scene_instance: Node2D = CombatEncounterScene.instantiate() as Node2D
	_check("Combat encounter scene instantiates", scene_instance != null)
	if scene_instance == null:
		return

	add_child(scene_instance)
	var encounter: CombatEncounter = scene_instance.get_node_or_null(
		"CombatEncounter"
	) as CombatEncounter
	var tactical_node: Node = scene_instance.get_node_or_null(
		"TacticalCommandController"
	)
	var tactical_input_node: Node = scene_instance.get_node_or_null(
		"TacticalInputController"
	)
	var tactical_hud: TacticalHUD = scene_instance.get_node_or_null(
		"TacticalHUD"
	) as TacticalHUD
	var outcome_presentation: EncounterOutcomePresentation = (
		scene_instance.get_node_or_null("EncounterOutcomePresentation")
		as EncounterOutcomePresentation
	)
	var tactical_commands: TacticalCommandController = scene_instance.call(
		"get_tactical_command_controller"
	) as TacticalCommandController
	var tactical_inputs: TacticalInputController = scene_instance.call(
		"get_tactical_input_controller"
	) as TacticalInputController
	var allies: Node2D = scene_instance.get_node_or_null("Combatants/Allies") as Node2D
	var enemies: Node2D = scene_instance.get_node_or_null("Combatants/Enemies") as Node2D
	if (
		not is_instance_valid(encounter)
		or not is_instance_valid(tactical_node)
		or not is_instance_valid(tactical_input_node)
		or not is_instance_valid(tactical_hud)
		or not is_instance_valid(outcome_presentation)
		or not is_instance_valid(tactical_commands)
		or not is_instance_valid(tactical_inputs)
		or not is_instance_valid(allies)
		or not is_instance_valid(enemies)
	):
		_check(
			"Scene exposes its encounter, tactical controllers, HUD, and faction containers",
			false
		)
		scene_instance.queue_free()
		await get_tree().process_frame
		return

	_check(
		"Scene controller references its TacticalCommandController child",
		tactical_node == tactical_commands
	)
	_check(
		"Scene controller references its TacticalInputController child",
		tactical_input_node == tactical_inputs
	)
	_check(
		"Scene HUD references the existing tactical controllers",
		tactical_hud.get_tactical_input_controller() == tactical_inputs
			and tactical_hud.get_tactical_command_controller() == tactical_commands
	)
	_check(
		"Scene outcome presentation references the existing encounter",
		outcome_presentation.get_encounter() == encounter
			and encounter.encounter_ended.is_connected(
				Callable(outcome_presentation, "_on_encounter_ended")
			)
	)
	var hud_ally_label: Label = tactical_hud.get_node(
		"HUDRoot/BottomPanel/ContentContainer/SelectionRow/SelectedAllyLabel"
	) as Label
	var hud_enemy_label: Label = tactical_hud.get_node(
		"HUDRoot/BottomPanel/ContentContainer/SelectionRow/SelectedEnemyLabel"
	) as Label
	var hud_hold_position_button: Button = tactical_hud.get_node(
		"HUDRoot/BottomPanel/ContentContainer/CommandRow/HoldPositionButton"
	) as Button
	var hud_clear_command_button: Button = tactical_hud.get_node(
		"HUDRoot/BottomPanel/ContentContainer/CommandRow/ClearCommandButton"
	) as Button
	var outcome_overlay: Control = outcome_presentation.get_node(
		"OverlayBlocker"
	) as Control
	_check(
		"Scene HUD is ready with empty-selection placeholders before player selection",
		hud_ally_label.text == "Ally: None selected"
			and hud_enemy_label.text == "Enemy: None selected"
			and hud_hold_position_button.disabled
			and hud_clear_command_button.disabled
			and not outcome_overlay.visible
	)
	_check(
		"TacticalInputController references the existing command controller",
		tactical_inputs.get_tactical_command_controller() == tactical_commands
	)
	_check(
		"Tactical command controller references the scene encounter",
		tactical_commands.get_encounter() == encounter
	)
	_check(
		"Scene controller configures commands before starting the encounter",
		encounter.state == CombatEncounter.EncounterState.ACTIVE
			and tactical_commands.get_encounter() == encounter
			and tactical_inputs.get_tactical_command_controller() == tactical_commands
	)
	var expected_roster_spawned: bool = (
		allies.get_child_count() == 2 and enemies.get_child_count() == 2
	)
	_check(
		"Scene hierarchy initially contains two allies and two enemies",
		expected_roster_spawned
	)
	if not expected_roster_spawned:
		scene_instance.queue_free()
		await get_tree().process_frame
		return

	var ally_one: Combatant = allies.get_child(0) as Combatant
	var ally_two: Combatant = allies.get_child(1) as Combatant
	var enemy_one: Combatant = enemies.get_child(0) as Combatant
	var enemy_two: Combatant = enemies.get_child(1) as Combatant
	var scene_combatants: Array[Combatant] = [
		ally_one,
		ally_two,
		enemy_one,
		enemy_two
	]
	var registered_ais: Array[CombatAI] = [
		encounter.get_ai_for(ally_one),
		encounter.get_ai_for(ally_two),
		encounter.get_ai_for(enemy_one),
		encounter.get_ai_for(enemy_two)
	]
	var all_participants_valid: bool = true
	for combatant in scene_combatants:
		all_participants_valid = all_participants_valid and is_instance_valid(combatant)
	for combatant_ai in registered_ais:
		all_participants_valid = (
			all_participants_valid and is_instance_valid(combatant_ai)
		)
	if (
		not all_participants_valid
	):
		_check("All four scene participants are registered", false)
		scene_instance.queue_free()
		await get_tree().process_frame
		return

	_check(
		"All four Combatants have correct factions and unique display names",
		ally_one.faction == Combatant.Faction.ALLY
			and ally_two.faction == Combatant.Faction.ALLY
			and enemy_one.faction == Combatant.Faction.ENEMY
			and enemy_two.faction == Combatant.Faction.ENEMY
			and ally_one.display_name == "Demo Ally 1"
			and ally_two.display_name == "Demo Ally 2"
			and enemy_one.display_name == "Demo Enemy 1"
			and enemy_two.display_name == "Demo Enemy 2"
	)
	var positions_are_distinct: bool = true
	for first_index in range(scene_combatants.size()):
		for second_index in range(first_index + 1, scene_combatants.size()):
			if (
				scene_combatants[first_index].global_position
				== scene_combatants[second_index].global_position
			):
				positions_are_distinct = false
	_check("All four Combatants spawn at distinct positions", positions_are_distinct)

	var character_states: Array = [
		ally_one._character_state,
		ally_two._character_state,
		enemy_one._character_state,
		enemy_two._character_state
	]
	var character_states_are_independent: bool = true
	for first_index in range(character_states.size()):
		if not is_instance_valid(character_states[first_index]):
			character_states_are_independent = false
		for second_index in range(first_index + 1, character_states.size()):
			if character_states[first_index] == character_states[second_index]:
				character_states_are_independent = false
	_check(
		"Every Combatant has its own CharacterState instance",
		character_states_are_independent
	)

	var input_hitboxes_registered: bool = true
	var ally_one_hitbox: Area2D
	for combatant in scene_combatants:
		var hitbox: Area2D = combatant.get_node_or_null(
			"TacticalInputHitbox"
		) as Area2D
		if (
			not is_instance_valid(hitbox)
			or not hitbox.input_event.is_connected(
				Callable(tactical_inputs, "_on_hitbox_input_event").bind(combatant)
			)
		):
			input_hitboxes_registered = false
		if combatant == ally_one:
			ally_one_hitbox = hitbox
	_check(
		"Scene controller registers input hitboxes for all four Combatants",
		input_hitboxes_registered
	)

	var ally_movement_shape: CircleShape2D = (
		ally_one.get_node("CollisionShape2D").shape as CircleShape2D
	)
	var ally_input_shape: CircleShape2D = (
		ally_one_hitbox.get_node("CollisionShape2D").shape as CircleShape2D
		if is_instance_valid(ally_one_hitbox)
		else null
	)
	_check(
		"Input hitbox is larger and isolated from movement collisions",
		is_instance_valid(ally_input_shape)
			and is_instance_valid(ally_movement_shape)
			and ally_input_shape.radius > ally_movement_shape.radius
			and ally_one_hitbox.input_pickable
			and ally_one_hitbox.collision_layer != 0
			and ally_one_hitbox.collision_mask == 0
			and not ally_one_hitbox.monitoring
			and not ally_one.input_pickable
	)
	_check(
		"Object picking is enabled and synthesized touch/mouse events are disabled",
		ProjectSettings.get_setting("physics/common/enable_object_picking", false) == true
			and ProjectSettings.get_setting(
				"input_devices/pointing/emulate_mouse_from_touch",
				true
			) == false
			and ProjectSettings.get_setting(
				"input_devices/pointing/emulate_touch_from_mouse",
				true
			) == false
	)

	_check(
		"Autonomous combat starts without tactical commands",
		encounter.state == CombatEncounter.EncounterState.ACTIVE
			and registered_ais[0].is_pursuing
			and registered_ais[1].is_pursuing
			and registered_ais[2].is_pursuing
			and registered_ais[3].is_pursuing
			and registered_ais[0].select_target() == enemy_one
			and registered_ais[1].select_target() == enemy_two
			and registered_ais[2].select_target() == ally_one
			and registered_ais[3].select_target() == ally_two
	)

	var nearer_enemy: Combatant = CombatantScene.instantiate() as Combatant
	if nearer_enemy == null:
		_check("Scene integration can instantiate a nearer enemy", false)
		scene_instance.queue_free()
		await get_tree().process_frame
		return

	nearer_enemy.combatant_id = &"milestone_2103_test_enemy"
	nearer_enemy.display_name = "Scene Integration Nearby Enemy"
	nearer_enemy.faction = Combatant.Faction.ENEMY
	nearer_enemy.position = ally_one.position + Vector2(0.0, 80.0)
	nearer_enemy.attack_damage = 0
	nearer_enemy.set_character_state(
		_create_character_state(
			&"milestone_2103_test_enemy_state",
			"Scene Integration Nearby Enemy"
		)
	)
	enemies.add_child(nearer_enemy)
	var nearer_enemy_ai: CombatAI = encounter.register_combatant(nearer_enemy)
	_check(
		"Active scene AI acquires a newly registered nearer enemy",
		is_instance_valid(nearer_enemy_ai)
			and registered_ais[0].is_pursuing
			and registered_ais[0].select_target() == nearer_enemy
	)
	_check(
		"Scene input controller registers additional Combatant hitboxes",
		tactical_inputs.register_combatant_input(nearer_enemy)
	)

	_check(
		"Scene-level ally selection succeeds",
		tactical_inputs.select_ally(ally_one)
			and tactical_inputs.get_selected_ally() == ally_one
	)
	_check(
		"Scene-level focus command reaches the allied AI",
		tactical_inputs.select_enemy(enemy_one)
			and encounter.get_ai_for(ally_one) == registered_ais[0]
			and registered_ais[0].select_target() == enemy_one
	)
	_check(
		"Scene-level enemy selection updates the allied AI focus",
		tactical_inputs.select_enemy(nearer_enemy)
			and registered_ais[0].select_target() == nearer_enemy
	)
	_check(
		"Scene-level clear command restores autonomous target selection",
		tactical_inputs.clear_selected_ally_command()
			and registered_ais[0].select_target() == nearer_enemy
	)

	scene_instance.queue_free()
	await get_tree().process_frame


func _run_invalid_encounter_setup_test() -> void:
	var ally_state: CharacterStateResource = _create_character_state(
		&"invalid_encounter_ally_state",
		"Invalid Encounter Ally"
	)
	var dead_enemy_state: CharacterStateResource = _create_character_state(
		&"invalid_encounter_dead_enemy_state",
		"Invalid Encounter Dead Enemy"
	)
	dead_enemy_state.apply_damage(dead_enemy_state.max_health)
	var ally: Combatant = _create_encounter_test_combatant(
		&"invalid_encounter_ally",
		Combatant.Faction.ALLY,
		Vector2(24000.0, 9000.0),
		ally_state
	)
	var dead_enemy: Combatant = _create_encounter_test_combatant(
		&"invalid_encounter_dead_enemy",
		Combatant.Faction.ENEMY,
		Vector2(24200.0, 9000.0),
		dead_enemy_state
	)
	if ally == null or dead_enemy == null:
		_check("Invalid-setup Combatants instantiate", false)
		await _cleanup_encounter_test(null, [ally, dead_enemy])
		return

	var encounter: CombatEncounter = CombatEncounterResource.new()
	add_child(encounter)
	var ally_ai: CombatAI = encounter.register_combatant(ally)
	var dead_enemy_ai: CombatAI = encounter.register_combatant(dead_enemy)
	var invalid_start_rejected: bool = not encounter.start_encounter()
	var stayed_unstarted: bool = (
		encounter.state == CombatEncounter.EncounterState.NOT_STARTED
		and not ally_ai.is_pursuing
		and not dead_enemy_ai.is_pursuing
	)

	var living_enemy_state: CharacterStateResource = _create_character_state(
		&"invalid_encounter_living_enemy_state",
		"Encounter Opponent Added"
	)
	var living_enemy: Combatant = _create_encounter_test_combatant(
		&"invalid_encounter_living_enemy",
		Combatant.Faction.ENEMY,
		Vector2(24200.0, 9100.0),
		living_enemy_state
	)
	var living_enemy_ai: CombatAI
	if living_enemy != null:
		living_enemy_ai = encounter.register_combatant(living_enemy)
	var corrected_setup_started: bool = (
		living_enemy != null
		and encounter.start_encounter()
		and encounter.state == CombatEncounter.EncounterState.ACTIVE
		and ally_ai.is_pursuing
		and is_instance_valid(living_enemy_ai)
		and living_enemy_ai.is_pursuing
	)
	_check(
		"Encounter rejects a faction with no living Combatants and can start after roster correction",
		invalid_start_rejected and stayed_unstarted and corrected_setup_started
	)
	var participants: Array = [ally, dead_enemy, living_enemy]
	await _cleanup_encounter_test(encounter, participants)


func _run_encounter_roster_lifecycle_test() -> void:
	var ally_one_state: CharacterStateResource = _create_character_state(
		&"encounter_roster_ally_one_state",
		"Encounter Ally One"
	)
	var ally_two_state: CharacterStateResource = _create_character_state(
		&"encounter_roster_ally_two_state",
		"Encounter Ally Two"
	)
	var enemy_one_state: CharacterStateResource = _create_character_state(
		&"encounter_roster_enemy_one_state",
		"Encounter Enemy One"
	)
	var enemy_two_state: CharacterStateResource = _create_character_state(
		&"encounter_roster_enemy_two_state",
		"Encounter Enemy Two"
	)
	var ally_one: Combatant = _create_encounter_test_combatant(
		&"encounter_roster_ally_one",
		Combatant.Faction.ALLY,
		Vector2(26000.0, 9000.0),
		ally_one_state
	)
	var ally_two: Combatant = _create_encounter_test_combatant(
		&"encounter_roster_ally_two",
		Combatant.Faction.ALLY,
		Vector2(26000.0, 9500.0),
		ally_two_state
	)
	var enemy_one: Combatant = _create_encounter_test_combatant(
		&"encounter_roster_enemy_one",
		Combatant.Faction.ENEMY,
		Vector2(26072.0, 9000.0),
		enemy_one_state
	)
	var enemy_two: Combatant = _create_encounter_test_combatant(
		&"encounter_roster_enemy_two",
		Combatant.Faction.ENEMY,
		Vector2(26072.0, 9500.0),
		enemy_two_state
	)
	if ally_one == null or ally_two == null or enemy_one == null or enemy_two == null:
		_check("Encounter roster Combatants instantiate", false)
		await _cleanup_encounter_test(
			null,
			[ally_one, ally_two, enemy_one, enemy_two]
		)
		return

	for combatant in [ally_one, ally_two, enemy_one, enemy_two]:
		combatant.attack_damage = 1
		combatant.attack_range = 40.0
		combatant.movement_speed = 240.0

	var encounter: CombatEncounter = CombatEncounterResource.new()
	add_child(encounter)
	var ally_one_ai: CombatAI = encounter.register_combatant(ally_one)
	var ally_two_ai: CombatAI = encounter.register_combatant(ally_two)
	var enemy_one_ai: CombatAI = encounter.register_combatant(enemy_one)
	var enemy_two_ai: CombatAI = encounter.register_combatant(enemy_two)
	var duplicate_ai: CombatAI = encounter.register_combatant(ally_one)
	_check(
		"Encounter registers multiple allies and enemies",
		is_instance_valid(ally_one_ai)
			and is_instance_valid(ally_two_ai)
			and is_instance_valid(enemy_one_ai)
			and is_instance_valid(enemy_two_ai)
	)
	_check("Duplicate registration returns the existing AI", duplicate_ai == ally_one_ai)
	_check(
		"Encounter maintains exactly one AI per Combatant",
		encounter.get_ai_for(ally_one) == ally_one_ai
			and encounter.get_ai_for(ally_two) == ally_two_ai
			and encounter.get_ai_for(enemy_one) == enemy_one_ai
			and encounter.get_ai_for(enemy_two) == enemy_two_ai
			and ally_one_ai != ally_two_ai
			and ally_one_ai != enemy_one_ai
			and ally_one_ai != enemy_two_ai
			and ally_two_ai != enemy_one_ai
			and ally_two_ai != enemy_two_ai
			and enemy_one_ai != enemy_two_ai
	)
	_check(
		"Every AI receives the complete opposing roster",
		ally_one_ai.select_target() == enemy_one
			and ally_two_ai.select_target() == enemy_two
			and enemy_one_ai.select_target() == ally_one
			and enemy_two_ai.select_target() == ally_two
	)

	var outcome_events: Array[int] = []
	encounter.encounter_ended.connect(_on_encounter_outcome_recorded.bind(outcome_events))
	var started: bool = encounter.start_encounter()
	var duplicate_start_rejected: bool = not encounter.start_encounter()
	_check(
		"Valid encounter starts all assigned AIs once",
		started
			and encounter.state == CombatEncounter.EncounterState.ACTIVE
			and ally_one_ai.is_pursuing
			and ally_two_ai.is_pursuing
			and enemy_one_ai.is_pursuing
			and enemy_two_ai.is_pursuing
			and duplicate_start_rejected
	)

	var late_enemy_state: CharacterStateResource = _create_character_state(
		&"encounter_late_enemy_state",
		"Late Encounter Enemy"
	)
	var late_enemy: Combatant = _create_encounter_test_combatant(
		&"encounter_late_enemy",
		Combatant.Faction.ENEMY,
		ally_one.global_position + Vector2(0.0, 55.0),
		late_enemy_state
	)
	var late_enemy_ai: CombatAI
	if late_enemy != null:
		late_enemy.attack_damage = 1
		late_enemy_ai = encounter.register_combatant(late_enemy)
	_check(
		"Active registration updates all rosters and creates one AI",
		is_instance_valid(late_enemy)
			and is_instance_valid(late_enemy_ai)
			and encounter.get_ai_for(late_enemy) == late_enemy_ai
			and ally_one_ai.select_target() == late_enemy
			and late_enemy_ai.is_pursuing
			and encounter.state == CombatEncounter.EncounterState.ACTIVE
	)
	if late_enemy != null:
		encounter.unregister_combatant(late_enemy)
	_check(
		"Active unregistration removes the AI and refreshes remaining rosters",
		is_instance_valid(late_enemy)
			and encounter.get_ai_for(late_enemy) == null
			and ally_one_ai.select_target() == enemy_one
			and encounter.state == CombatEncounter.EncounterState.ACTIVE
			and late_enemy.is_alive()
	)

	var distance_to_backup: float = ally_one.global_position.distance_to(enemy_two.global_position)
	enemy_one_state.apply_damage(enemy_one_state.current_health)
	var ally_one_reacquired: bool = false
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		ally_one_reacquired = (
			ally_one_ai.select_target() == enemy_two
			and ally_one.global_position.distance_to(enemy_two.global_position)
				< distance_to_backup - 1.0
		)
		if ally_one_reacquired and not enemy_one_ai.is_pursuing:
			break
	_check(
		"Defeated Combatant remains registered while its AI stops",
		not enemy_one_state.is_alive
			and encounter.get_ai_for(enemy_one) == enemy_one_ai
			and not enemy_one_ai.is_pursuing
			and encounter.state == CombatEncounter.EncounterState.ACTIVE
	)
	_check(
		"Remaining AI reacquires a living opponent",
		ally_one_reacquired
			and ally_two_ai.is_pursuing
			and ally_two_ai.select_target() == enemy_two
	)

	enemy_two_state.apply_damage(enemy_two_state.current_health)
	for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
		await get_tree().physics_frame
		if not outcome_events.is_empty():
			break
	await get_tree().process_frame
	_check(
		"Encounter declares ally victory once and stops every AI",
		encounter.state == CombatEncounter.EncounterState.ENDED
			and outcome_events.size() == 1
			and outcome_events[0] == CombatEncounter.Outcome.ALLY_VICTORY
			and not is_instance_valid(ally_one_ai)
			and not is_instance_valid(ally_two_ai)
			and not is_instance_valid(enemy_one_ai)
			and not is_instance_valid(enemy_two_ai)
			and encounter.get_ai_for(ally_one) == null
			and encounter.get_ai_for(ally_two) == null
			and encounter.get_ai_for(enemy_one) == null
			and encounter.get_ai_for(enemy_two) == null
	)
	var late_registration_rejected: bool = encounter.register_combatant(late_enemy) == null
	encounter.end_encounter()
	encounter.end_encounter()
	_check(
		"Ended encounter rejects registration and repeated end emits no duplicate outcome",
		late_registration_rejected and outcome_events.size() == 1
	)
	_check(
		"Encounter cleanup preserves registered Combatants",
		is_instance_valid(ally_one)
			and is_instance_valid(ally_two)
			and is_instance_valid(enemy_one)
			and is_instance_valid(enemy_two)
			and ally_one.is_inside_tree()
			and ally_two.is_inside_tree()
			and enemy_one.is_inside_tree()
			and enemy_two.is_inside_tree()
			and encounter.get_ai_for(ally_one) == null
	)
	await _cleanup_encounter_test(
		encounter,
		[ally_one, ally_two, enemy_one, enemy_two, late_enemy]
	)


func _run_freed_encounter_combatant_test() -> void:
	var ally_state: CharacterStateResource = _create_character_state(
		&"freed_encounter_ally_state",
		"Freed Encounter Ally"
	)
	var freed_enemy_state: CharacterStateResource = _create_character_state(
		&"freed_encounter_enemy_state",
		"Freed Encounter Enemy"
	)
	var backup_enemy_state: CharacterStateResource = _create_character_state(
		&"freed_encounter_backup_state",
		"Freed Encounter Backup"
	)
	var ally: Combatant = _create_encounter_test_combatant(
		&"freed_encounter_ally",
		Combatant.Faction.ALLY,
		Vector2(28000.0, 9000.0),
		ally_state
	)
	var freed_enemy: Combatant = _create_encounter_test_combatant(
		&"freed_encounter_enemy",
		Combatant.Faction.ENEMY,
		Vector2(28072.0, 9000.0),
		freed_enemy_state
	)
	var backup_enemy: Combatant = _create_encounter_test_combatant(
		&"freed_encounter_backup",
		Combatant.Faction.ENEMY,
		Vector2(28200.0, 9000.0),
		backup_enemy_state
	)
	if ally == null or freed_enemy == null or backup_enemy == null:
		_check("Freed-reference encounter participants instantiate", false)
		await _cleanup_encounter_test(null, [ally, freed_enemy, backup_enemy])
		return

	var encounter: CombatEncounter = CombatEncounterResource.new()
	add_child(encounter)
	var ally_ai: CombatAI = encounter.register_combatant(ally)
	var freed_enemy_ai: CombatAI = encounter.register_combatant(freed_enemy)
	encounter.register_combatant(backup_enemy)
	var outcome_events: Array[int] = []
	encounter.encounter_ended.connect(_on_encounter_outcome_recorded.bind(outcome_events))
	var started: bool = encounter.start_encounter()
	freed_enemy.free()
	var tree_exit_removed_reference: bool = ally_ai.select_target() == backup_enemy
	await get_tree().process_frame
	_check(
		"Freed Combatant is safely unregistered and remaining AI reacquires",
		started
			and tree_exit_removed_reference
			and not is_instance_valid(freed_enemy_ai)
			and encounter.state == CombatEncounter.EncounterState.ACTIVE
			and backup_enemy.is_alive()
			and outcome_events.is_empty()
	)

	encounter.end_encounter()
	encounter.end_encounter()
	await get_tree().process_frame
	_check(
		"Repeated manual end emits ABORTED once and preserves surviving Combatants",
		encounter.state == CombatEncounter.EncounterState.ENDED
			and outcome_events.size() == 1
			and outcome_events[0] == CombatEncounter.Outcome.ABORTED
			and is_instance_valid(ally)
			and is_instance_valid(backup_enemy)
			and ally.is_inside_tree()
			and backup_enemy.is_inside_tree()
	)
	await _cleanup_encounter_test(encounter, [ally, backup_enemy])


func _run_encounter_outcome_test(
	combatant_id: StringName,
	test_name: String,
	expected_outcome: int,
	defeat_ally: bool,
	defeat_enemy: bool,
	abort: bool = false
) -> void:
	var ally_state: CharacterStateResource = _create_character_state(
		StringName("%s_ally_state" % combatant_id),
		"Outcome Test Ally"
	)
	var enemy_state: CharacterStateResource = _create_character_state(
		StringName("%s_enemy_state" % combatant_id),
		"Outcome Test Enemy"
	)
	var ally: Combatant = _create_encounter_test_combatant(
		StringName("%s_ally" % combatant_id),
		Combatant.Faction.ALLY,
		Vector2(30000.0, 9000.0),
		ally_state
	)
	var enemy: Combatant = _create_encounter_test_combatant(
		StringName("%s_enemy" % combatant_id),
		Combatant.Faction.ENEMY,
		Vector2(30200.0, 9000.0),
		enemy_state
	)
	if ally == null or enemy == null:
		_check(test_name + " participants instantiate", false)
		await _cleanup_encounter_test(null, [ally, enemy])
		return

	var encounter: CombatEncounter = CombatEncounterResource.new()
	add_child(encounter)
	var ally_ai: CombatAI = encounter.register_combatant(ally)
	var enemy_ai: CombatAI = encounter.register_combatant(enemy)
	var outcome_events: Array[int] = []
	encounter.encounter_ended.connect(_on_encounter_outcome_recorded.bind(outcome_events))
	var started: bool = encounter.start_encounter()
	if abort:
		encounter.end_encounter()
		encounter.end_encounter()
	else:
		if defeat_ally:
			ally_state.apply_damage(ally_state.current_health)
		if defeat_enemy:
			enemy_state.apply_damage(enemy_state.current_health)
		for _frame in range(MAX_MOVEMENT_PHYSICS_FRAMES):
			await get_tree().physics_frame
			if not outcome_events.is_empty():
				break

	encounter.end_encounter()
	encounter.end_encounter()
	await get_tree().process_frame
	_check(
		test_name,
		started
			and encounter.state == CombatEncounter.EncounterState.ENDED
			and outcome_events.size() == 1
			and outcome_events[0] == expected_outcome
	)
	_check(
		test_name + " stops AIs without freeing Combatants",
		not is_instance_valid(ally_ai)
			and not is_instance_valid(enemy_ai)
			and encounter.get_ai_for(ally) == null
			and encounter.get_ai_for(enemy) == null
			and is_instance_valid(ally)
			and is_instance_valid(enemy)
			and ally.is_inside_tree()
			and enemy.is_inside_tree()
	)
	await _cleanup_encounter_test(encounter, [ally, enemy])


func _create_encounter_test_combatant(
	combatant_id: StringName,
	faction: Combatant.Faction,
	world_position: Vector2,
	character_state: CharacterStateResource
) -> Combatant:
	var combatant: Combatant = CombatantScene.instantiate() as Combatant
	if combatant == null:
		return null

	add_child(combatant)
	combatant.combatant_id = combatant_id
	combatant.faction = faction
	combatant.global_position = world_position
	combatant.set_character_state(character_state)
	return combatant


func _cleanup_encounter_test(
	encounter: CombatEncounter,
	combatants: Array
) -> void:
	if is_instance_valid(encounter):
		encounter.end_encounter()
		encounter.queue_free()
	for candidate in combatants:
		var combatant: Combatant = candidate as Combatant
		if is_instance_valid(combatant):
			combatant.queue_free()
	await get_tree().process_frame


func _create_target_test_combatant(
	combatant_id: StringName,
	faction: Combatant.Faction,
	world_position: Vector2
) -> Combatant:
	var combatant: Combatant = CombatantScene.instantiate() as Combatant
	if combatant == null:
		return null

	add_child(combatant)
	combatant.combatant_id = combatant_id
	combatant.faction = faction
	combatant.global_position = world_position
	combatant.set_character_state(
		_create_character_state(combatant_id, String(combatant_id))
	)
	return combatant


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


func _on_destination_reached() -> void:
	_destination_reached_count += 1


func _on_attack_performed(target: Combatant, damage: int) -> void:
	_attack_signal_count += 1
	_last_attack_target = target
	_last_attack_damage = damage


func _check_focus_command_attempt(
	test_name: String,
	command_controller: TacticalCommandController,
	ally: Variant,
	target: Variant,
	expected_result: bool,
	accepted_events: Array,
	rejected_events: Array
) -> bool:
	var accepted_before: int = accepted_events.size()
	var rejected_before: int = rejected_events.size()
	var result: bool = command_controller.issue_focus_target_command(ally, target)
	_check_tactical_command_result(
		test_name,
		result,
		expected_result,
		accepted_before,
		rejected_before,
		accepted_events,
		rejected_events
	)
	return result


func _check_clear_focus_command_attempt(
	test_name: String,
	command_controller: TacticalCommandController,
	ally: Variant,
	expected_result: bool,
	accepted_events: Array,
	rejected_events: Array
) -> bool:
	var accepted_before: int = accepted_events.size()
	var rejected_before: int = rejected_events.size()
	var result: bool = command_controller.issue_clear_focus_command(ally)
	_check_tactical_command_result(
		test_name,
		result,
		expected_result,
		accepted_before,
		rejected_before,
		accepted_events,
		rejected_events
	)
	return result


func _check_hold_command_attempt(
	test_name: String,
	command_controller: TacticalCommandController,
	ally: Variant,
	expected_result: bool,
	accepted_events: Array,
	rejected_events: Array
) -> bool:
	var accepted_before: int = accepted_events.size()
	var rejected_before: int = rejected_events.size()
	var result: bool = command_controller.issue_hold_position_command(ally)
	_check_tactical_command_result(
		test_name,
		result,
		expected_result,
		accepted_before,
		rejected_before,
		accepted_events,
		rejected_events
	)
	return result


func _check_clear_command_attempt(
	test_name: String,
	command_controller: TacticalCommandController,
	ally: Variant,
	expected_result: bool,
	accepted_events: Array,
	rejected_events: Array
) -> bool:
	var accepted_before: int = accepted_events.size()
	var rejected_before: int = rejected_events.size()
	var result: bool = command_controller.issue_clear_command(ally)
	_check_tactical_command_result(
		test_name,
		result,
		expected_result,
		accepted_before,
		rejected_before,
		accepted_events,
		rejected_events
	)
	return result


func _check_tactical_command_result(
	test_name: String,
	result: bool,
	expected_result: bool,
	accepted_before: int,
	rejected_before: int,
	accepted_events: Array,
	rejected_events: Array
) -> void:
	_check(
		test_name,
		result == expected_result
			and accepted_events.size() == accepted_before + int(expected_result)
			and rejected_events.size() == rejected_before + int(not expected_result)
	)


func _on_tactical_command_accepted(
	combatant: Combatant,
	command_type: StringName,
	target: Combatant,
	command_events: Array
) -> void:
	command_events.append([combatant, command_type, target])


func _on_tactical_command_rejected(
	combatant: Combatant,
	command_type: StringName,
	reason: StringName,
	command_events: Array
) -> void:
	command_events.append([combatant, command_type, reason])


func _on_tactical_ally_selection_changed(
	combatant: Combatant,
	selection_events: Array
) -> void:
	selection_events.append(combatant)


func _on_tactical_enemy_selection_changed(
	combatant: Combatant,
	selection_events: Array
) -> void:
	selection_events.append(combatant)


func _on_multi_combatant_attack_performed(
	target: Combatant,
	_damage: int,
	attacker: Combatant,
	attack_counts_by_attacker: Dictionary,
	last_attack_target_by_attacker: Dictionary
) -> void:
	var attacker_id: StringName = attacker.combatant_id
	attack_counts_by_attacker[attacker_id] = (
		int(attack_counts_by_attacker.get(attacker_id, 0)) + 1
	)
	last_attack_target_by_attacker[attacker_id] = target.combatant_id


func _on_encounter_outcome_recorded(outcome: int, outcome_events: Array) -> void:
	outcome_events.append(outcome)


func _on_health_change_recorded(
	current_health: int,
	maximum_health: int,
	recorded_changes: Array[Vector2i]
) -> void:
	recorded_changes.append(Vector2i(current_health, maximum_health))


func _check(test_name: String, condition: bool) -> void:
	_checks_run += 1
	if condition:
		_checks_passed += 1
		print("PASS | " + test_name)
	else:
		push_error("FAIL | " + test_name)


func _finish() -> void:
	print("RESULT | %d/%d checks passed" % [_checks_passed, _checks_run])
