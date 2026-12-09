extends Node

const CharacterRosterScript = preload("res://scripts/characters/character_roster.gd")
const CharacterStateResource = preload("res://scripts/characters/character_state.gd")
const CharacterDefinitionResource = preload("res://data/characters/character_definition.gd")
const CharacterProgressionResource = preload(
	"res://data/characters/character_progression_data.gd"
)
const CharacterStatRangeResource = preload(
	"res://data/characters/character_stat_range_data.gd"
)
const CombatantScript = preload("res://scripts/combat/combatant.gd")

const PRIMARY_CHARACTER_ID: StringName = &"roster_test_primary"
const SECONDARY_CHARACTER_ID: StringName = &"roster_test_secondary"
const DEAD_CHARACTER_ID: StringName = &"roster_test_dead"
const RELEASED_CHARACTER_ID: StringName = &"roster_test_released"
const UNINITIALIZED_CHARACTER_ID: StringName = &"roster_test_uninitialized"
const ATTEMPTED_CHARACTER_ID: StringName = &"roster_test_attempted_change"
const EMPTY_CHARACTER_ID: StringName = &""
const WHITESPACE_CHARACTER_ID: StringName = &"   "
const UNKNOWN_CHARACTER_ID: StringName = &"roster_test_unknown"
const TEST_CHARACTER_IDS: Array[StringName] = [
	PRIMARY_CHARACTER_ID,
	SECONDARY_CHARACTER_ID,
	DEAD_CHARACTER_ID,
	RELEASED_CHARACTER_ID,
	UNINITIALIZED_CHARACTER_ID,
	ATTEMPTED_CHARACTER_ID,
	EMPTY_CHARACTER_ID,
	WHITESPACE_CHARACTER_ID
]

var _checks_run: int = 0
var _checks_passed: int = 0
var _registered_states: Array[WeakRef] = []
var _removed_ids: Array[StringName] = []


func _ready() -> void:
	for character_id in TEST_CHARACTER_IDS:
		CharacterRoster.unregister_character(character_id)

	CharacterRoster.character_registered.connect(_on_character_registered)
	CharacterRoster.character_removed.connect(_on_character_removed)
	_run_tests()


func _run_tests() -> void:
	_check(
		"CharacterRoster Autoload is registered and accessible",
		is_instance_valid(CharacterRoster)
			and get_node_or_null("/root/CharacterRoster") == CharacterRoster
	)
	_check(
		"CharacterRoster uses its dedicated Autoload script",
   		CharacterRoster.get_script() == CharacterRosterScript
	)

	var initial_count: int = CharacterRoster.get_character_count()
	var primary_state: CharacterStateResource = _create_character_state(
		PRIMARY_CHARACTER_ID
	)
	var primary_registered: bool = CharacterRoster.register_character(primary_state)
	_check("Valid CharacterState registers successfully", primary_registered)
	_check(
		"Registered CharacterState is retrievable by its ID",
		CharacterRoster.get_character(PRIMARY_CHARACTER_ID) == primary_state
			and CharacterRoster.has_character(PRIMARY_CHARACTER_ID)
	)
	primary_state.character_id = ATTEMPTED_CHARACTER_ID
	_check(
		"CharacterRoster lookup remains valid after an attempted ID change",
		primary_state.character_id == PRIMARY_CHARACTER_ID
			and CharacterRoster.get_character(PRIMARY_CHARACTER_ID) == primary_state
			and not CharacterRoster.has_character(ATTEMPTED_CHARACTER_ID)
	)
	_check(
		"Registering a character increases the roster count",
		CharacterRoster.get_character_count() == initial_count + 1
	)
	_check(
		"Registration emits one signal with the registered instance",
		_registered_states.size() == 1
			and _registered_states[0].get_ref() == primary_state
	)

	var same_instance_registered: bool = CharacterRoster.register_character(primary_state)
	_check(
		"Re-registering the same instance is safe and does not duplicate it",
		same_instance_registered
			and CharacterRoster.get_character_count() == initial_count + 1
			and _registered_states.size() == 1
	)

	var conflicting_state: CharacterStateResource = _create_character_state(
		PRIMARY_CHARACTER_ID
	)
	var conflicting_registration: bool = CharacterRoster.register_character(
		conflicting_state
	)
	_check(
		"A different CharacterState with a duplicate ID is rejected",
		not conflicting_registration
			and CharacterRoster.get_character(PRIMARY_CHARACTER_ID) == primary_state
			and CharacterRoster.get_character_count() == initial_count + 1
	)

	var uninitialized_state: CharacterStateResource = _create_character_state(
		UNINITIALIZED_CHARACTER_ID
	)
	uninitialized_state.is_initialized = false
	var empty_id_state: CharacterStateResource = _create_character_state(
		EMPTY_CHARACTER_ID
	)
	var whitespace_id_state: CharacterStateResource = _create_character_state(
		WHITESPACE_CHARACTER_ID
	)
	var invalid_registrations_rejected: bool = (
		not CharacterRoster.register_character(null)
		and not CharacterRoster.register_character(uninitialized_state)
		and not CharacterRoster.register_character(empty_id_state)
		and not CharacterRoster.register_character(whitespace_id_state)
	)
	_check(
		"Null, uninitialized, empty-ID, and whitespace-ID states are rejected",
		invalid_registrations_rejected
	)
	_check(
		"Rejected registrations emit no signal and do not change the roster",
		_registered_states.size() == 1
			and CharacterRoster.get_character_count() == initial_count + 1
	)
	_check(
		"Unknown character lookup returns null safely",
		CharacterRoster.get_character(UNKNOWN_CHARACTER_ID) == null
			and not CharacterRoster.has_character(UNKNOWN_CHARACTER_ID)
	)

	var secondary_state: CharacterStateResource = _create_character_state(
		SECONDARY_CHARACTER_ID
	)
	_check(
		"A second character can coexist in the roster",
		CharacterRoster.register_character(secondary_state)
			and CharacterRoster.get_character_count() == initial_count + 2
			and CharacterRoster.get_character(SECONDARY_CHARACTER_ID) == secondary_state
	)
	var all_characters: Array[CharacterStateResource] = (
		CharacterRoster.get_all_characters()
	)
	_check(
		"Roster queries return the actual registered state references",
		all_characters.size() == initial_count + 2
			and all_characters.has(primary_state)
			and all_characters.has(secondary_state)
	)

	var unknown_removal: bool = CharacterRoster.unregister_character(
		UNKNOWN_CHARACTER_ID
	)
	_check(
		"Removing an unknown ID is safely rejected without a signal",
		not unknown_removal and _removed_ids.is_empty()
	)

	_prepare_primary_state(primary_state)
	var health_before_removal: int = primary_state.current_health
	var max_health_before_removal: int = primary_state.max_health
	var stamina_before_removal: int = primary_state.current_stamina
	var max_stamina_before_removal: int = primary_state.max_stamina
	var mana_before_removal: int = primary_state.current_mana
	var max_mana_before_removal: int = primary_state.max_mana
	var level_before_removal: int = primary_state.level
	var experience_before_removal: int = primary_state.experience
	var learned_skills_before_removal: Array[StringName] = (
		primary_state.learned_skill_ids.duplicate()
	)

	var combatant: Combatant = CombatantScript.new()
	combatant.set_character_state(primary_state)
	add_child(combatant)
	var combatant_references_registered_state: bool = (
		combatant.is_inside_tree()
			and CharacterRoster.get_character(PRIMARY_CHARACTER_ID) == primary_state
	)
	combatant.free()
	_check(
		"Freeing a Combatant preserves the exact registered CharacterState",
		combatant_references_registered_state
			and not is_instance_valid(combatant)
			and CharacterRoster.get_character(PRIMARY_CHARACTER_ID) == primary_state
			and _removed_ids.is_empty()
	)

	var released_state_reference: WeakRef = _register_state_without_external_reference(
		RELEASED_CHARACTER_ID
	)
	var recovered_state: CharacterStateResource
	if is_instance_valid(released_state_reference):
		recovered_state = (
			released_state_reference.get_ref() as CharacterStateResource
		)
	_check(
		"Roster retains a strong reference after external state references are released",
		is_instance_valid(recovered_state)
			and CharacterRoster.get_character(RELEASED_CHARACTER_ID) == recovered_state
	)

	var dead_state: CharacterStateResource = _create_character_state(DEAD_CHARACTER_ID)
	var dead_state_registered: bool = CharacterRoster.register_character(dead_state)
	dead_state.apply_damage(dead_state.max_health)
	_check(
		"Dead characters remain registered until explicitly removed",
		dead_state_registered
			and dead_state.permanently_dead
			and CharacterRoster.has_character(DEAD_CHARACTER_ID)
			and CharacterRoster.get_character(DEAD_CHARACTER_ID) == dead_state
	)
	_check(
		"Each successful new registration emits exactly one signal",
		_registered_states.size() == 4
			and _registered_states[1].get_ref() == secondary_state
			and _registered_states[2].get_ref() == recovered_state
			and _registered_states[3].get_ref() == dead_state
	)

	var primary_removed: bool = CharacterRoster.unregister_character(
		PRIMARY_CHARACTER_ID
	)
	_check(
		"Registered characters can be explicitly removed with one signal",
		primary_removed
			and _removed_ids == [PRIMARY_CHARACTER_ID]
			and not CharacterRoster.has_character(PRIMARY_CHARACTER_ID)
			and CharacterRoster.get_character(PRIMARY_CHARACTER_ID) == null
	)
	_check(
		"Removal does not modify CharacterState data or mark it dead",
		primary_state.current_health == health_before_removal
			and primary_state.max_health == max_health_before_removal
			and primary_state.current_stamina == stamina_before_removal
			and primary_state.max_stamina == max_stamina_before_removal
			and primary_state.current_mana == mana_before_removal
			and primary_state.max_mana == max_mana_before_removal
			and primary_state.level == level_before_removal
			and primary_state.experience == experience_before_removal
			and primary_state.learned_skill_ids == learned_skills_before_removal
			and not primary_state.permanently_dead
	)
	_check(
		"Removing one character leaves other registered characters available",
		CharacterRoster.get_character(SECONDARY_CHARACTER_ID) == secondary_state
			and CharacterRoster.get_character(RELEASED_CHARACTER_ID) == recovered_state
			and CharacterRoster.get_character(DEAD_CHARACTER_ID) == dead_state
	)

	var repeated_removal: bool = CharacterRoster.unregister_character(
		PRIMARY_CHARACTER_ID
	)
	_check(
		"Repeated removal is rejected without duplicate signals",
		not repeated_removal and _removed_ids == [PRIMARY_CHARACTER_ID]
	)
	_check(
		"Removal signals identify the removed character",
		_removed_ids.size() == 1 and _removed_ids[0] == PRIMARY_CHARACTER_ID
	)

	_finish()


func _prepare_primary_state(character_state: CharacterStateResource) -> void:
	character_state.apply_damage(15)
	character_state.consume_stamina(5)
	character_state.consume_mana(7)
	character_state.gain_experience(20)
	character_state.learn_skill(&"roster_test_skill")


func _create_character_state(character_id: StringName) -> CharacterStateResource:
	var definition: CharacterDefinitionResource = CharacterDefinitionResource.new()
	definition.character_id = character_id
	definition.character_name = String(character_id)
	definition.starting_level = 2
	definition.progression = CharacterProgressionResource.new()

	var stat_ranges: CharacterStatRangeResource = CharacterStatRangeResource.new()
	stat_ranges.min_health = 100
	stat_ranges.max_health = 100
	stat_ranges.min_attack = 10
	stat_ranges.max_attack = 10
	stat_ranges.min_defense = 5
	stat_ranges.max_defense = 5
	stat_ranges.min_speed = 7
	stat_ranges.max_speed = 7
	stat_ranges.min_stamina = 30
	stat_ranges.max_stamina = 30
	stat_ranges.min_mana = 40
	stat_ranges.max_mana = 40
	definition.stat_ranges = stat_ranges

	return CharacterStateResource.new(definition)


func _register_state_without_external_reference(character_id: StringName) -> WeakRef:
	var character_state: CharacterStateResource = _create_character_state(character_id)
	if not CharacterRoster.register_character(character_state):
		return null
	return weakref(character_state)


func _on_character_registered(character_state: CharacterStateResource) -> void:
	_registered_states.append(weakref(character_state))


func _on_character_removed(character_id: StringName) -> void:
	_removed_ids.append(character_id)


func _check(test_name: String, condition: bool) -> void:
	_checks_run += 1
	if condition:
		_checks_passed += 1
		print("PASS | " + test_name)
	else:
		push_error("FAIL | " + test_name)


func _finish() -> void:
	if CharacterRoster.character_registered.is_connected(_on_character_registered):
		CharacterRoster.character_registered.disconnect(_on_character_registered)
	if CharacterRoster.character_removed.is_connected(_on_character_removed):
		CharacterRoster.character_removed.disconnect(_on_character_removed)
	for character_id in TEST_CHARACTER_IDS:
		CharacterRoster.unregister_character(character_id)
	print("RESULT | %d/%d checks passed" % [_checks_passed, _checks_run])
