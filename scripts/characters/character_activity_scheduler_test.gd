extends Node

const SchedulerScript = preload(
	"res://scripts/characters/character_activity_scheduler.gd"
)
const ActivityStateScript = preload(
	"res://scripts/characters/character_activity_state.gd"
)
const CharacterStateResource = preload("res://scripts/characters/character_state.gd")
const CharacterDefinitionResource = preload("res://data/characters/character_definition.gd")
const CharacterProgressionResource = preload(
	"res://data/characters/character_progression_data.gd"
)
const WorldClockScript = preload("res://scripts/world/world_clock.gd")

var PRIMARY_CHARACTER_ID: StringName
var SECONDARY_CHARACTER_ID: StringName
var STARTUP_CHARACTER_ID: StringName
var DEAD_CHARACTER_ID: StringName
var UNKNOWN_CHARACTER_ID: StringName
var INVALID_CHARACTER_ID: StringName
var INVALID_PROGRESSION_CHARACTER_ID: StringName
var MALFORMED_ROSTER_PROBE_ID: StringName
var TEST_CHARACTER_IDS: Array[StringName] = []

var _checks_run: int = 0
var _checks_passed: int = 0
var _created_character_ids: Array[StringName] = []
var _removed_character_ids: Array[StringName] = []
var _observed_clock_sources: Array[int] = []
var _clock_safety_checkpoint_indices: Array[int] = []
var _clock_safety_legacy_events: Array[Vector2] = []
var _clock_safety_source_events: Array[Dictionary] = []
var _original_roster_characters: Array[CharacterStateResource] = []
var _initial_roster_character_count: int = 0
var _initial_valid_roster_record_count: int = 0
var _initial_scheduler_record_count: int = 0
var _test_scheduler_record_baseline: int = 0
var _malformed_roster_probe: CharacterStateResource
var _malformed_roster_probe_registered: bool = false


func _ready() -> void:
	_prepare_test_roster_context()
	_test_empty_scheduler_initialization()
	_prepare_malformed_roster_probe()
	CharacterActivityScheduler.activity_record_created.connect(
		_on_activity_record_created
	)
	CharacterActivityScheduler.activity_record_removed.connect(
		_on_activity_record_removed
	)

	_test_initial_queries()
	_test_registration_and_synchronization()
	_test_removal_and_death()
	_test_world_clock_observation()
	_test_invalid_time_events()
	_test_large_world_clock_advancement_safety()
	_finish()


func _prepare_test_roster_context() -> void:
	_original_roster_characters = CharacterRoster.get_all_characters()
	_initial_roster_character_count = CharacterRoster.get_character_count()
	_initial_scheduler_record_count = (
		CharacterActivityScheduler.get_tracked_character_count()
	)
	_initial_valid_roster_record_count = (
		_count_valid_initial_roster_characters()
	)

	PRIMARY_CHARACTER_ID = _unique_test_character_id(
		"activity_scheduler_test_primary"
	)
	SECONDARY_CHARACTER_ID = _unique_test_character_id(
		"activity_scheduler_test_secondary"
	)
	STARTUP_CHARACTER_ID = _unique_test_character_id(
		"activity_scheduler_test_startup"
	)
	DEAD_CHARACTER_ID = _unique_test_character_id(
		"activity_scheduler_test_dead"
	)
	UNKNOWN_CHARACTER_ID = _unique_test_character_id(
		"activity_scheduler_test_unknown"
	)
	INVALID_CHARACTER_ID = _unique_test_character_id(
		"activity_scheduler_test_invalid"
	)
	INVALID_PROGRESSION_CHARACTER_ID = _unique_test_character_id(
		"activity_scheduler_test_invalid_progression"
	)
	MALFORMED_ROSTER_PROBE_ID = _unique_test_character_id(
		"activity_scheduler_test_malformed_roster_probe"
	)
	TEST_CHARACTER_IDS = [
		PRIMARY_CHARACTER_ID,
		SECONDARY_CHARACTER_ID,
		STARTUP_CHARACTER_ID,
		DEAD_CHARACTER_ID,
	]


func _prepare_malformed_roster_probe() -> void:
	_malformed_roster_probe = _create_character_state(
		MALFORMED_ROSTER_PROBE_ID
	)
	_malformed_roster_probe_registered = CharacterRoster.register_character(
		_malformed_roster_probe
	)
	if _malformed_roster_probe_registered:
		_malformed_roster_probe.definition = null

	_test_scheduler_record_baseline = (
		CharacterActivityScheduler.get_tracked_character_count()
	)


func _unique_test_character_id(base_id: String) -> StringName:
	var candidate: StringName = StringName(base_id)
	var suffix: int = 1
	while CharacterRoster.has_character(candidate):
		candidate = StringName("%s_%d" % [base_id, suffix])
		suffix += 1
	return candidate


func _count_valid_initial_roster_characters() -> int:
	var valid_count: int = 0
	for character_state in _original_roster_characters:
		if (
			is_instance_valid(character_state)
			and character_state.definition != null
			and character_state.definition.progression != null
			and not String(character_state.character_id).strip_edges().is_empty()
		):
			valid_count += 1
	return valid_count


func _test_empty_scheduler_initialization() -> void:
	var empty_scheduler: SchedulerScript = SchedulerScript.new()
	add_child(empty_scheduler)
	_check(
		"CharacterActivityScheduler Autoload is registered and accessible",
		is_instance_valid(CharacterActivityScheduler)
			and get_node_or_null("/root/CharacterActivityScheduler")
				== CharacterActivityScheduler
			and CharacterActivityScheduler.get_script() == SchedulerScript
	)
	_check(
		"A scheduler starts empty for an empty roster and syncs existing valid entries",
		CharacterRoster.get_character_count()
				== _initial_roster_character_count
			and empty_scheduler.get_tracked_character_count()
				== _initial_valid_roster_record_count
			and CharacterActivityScheduler.get_tracked_character_count()
				== _initial_scheduler_record_count
	)
	_check(
		"A scheduler initializes its observed time from WorldClock",
		empty_scheduler.last_observed_game_time_seconds
			== WorldClock.game_time_seconds
			and CharacterActivityScheduler.last_observed_game_time_seconds
				== WorldClock.game_time_seconds
	)
	remove_child(empty_scheduler)
	empty_scheduler.free()


func _test_initial_queries() -> void:
	_check(
		"Unknown character IDs have no record and are not available",
		CharacterActivityScheduler.get_activity_state(UNKNOWN_CHARACTER_ID)
			== null
			and not CharacterActivityScheduler.has_activity_record(
				UNKNOWN_CHARACTER_ID
			)
			and not CharacterActivityScheduler.is_available(
				UNKNOWN_CHARACTER_ID
			)
			and CharacterActivityScheduler.get_tracked_character_count()
				== _test_scheduler_record_baseline
	)


func _test_registration_and_synchronization() -> void:
	var primary_state: CharacterStateResource = _create_character_state(
		PRIMARY_CHARACTER_ID
	)
	_check(
		"Registering a character creates an AVAILABLE activity record",
		CharacterRoster.register_character(primary_state)
			and CharacterActivityScheduler.has_activity_record(
				PRIMARY_CHARACTER_ID
			)
			and CharacterActivityScheduler.get_activity_state(
				PRIMARY_CHARACTER_ID
			).activity_state
				== ActivityStateScript.ActivityType.AVAILABLE
			and CharacterActivityScheduler.is_available(PRIMARY_CHARACTER_ID)
			and CharacterActivityScheduler.get_tracked_character_count()
				== _test_scheduler_record_baseline + 1
	)
	_check(
		"Record creation emits exactly one signal",
		_created_character_ids == [PRIMARY_CHARACTER_ID]
	)

	var original_activity_record = CharacterActivityScheduler.get_activity_state(
		PRIMARY_CHARACTER_ID
	)
	CharacterRoster.register_character(primary_state)
	CharacterRoster.character_registered.emit(primary_state)
	_check(
		"Duplicate registration notifications do not replace or recreate a record",
		CharacterActivityScheduler.get_activity_state(PRIMARY_CHARACTER_ID)
			== original_activity_record
			and CharacterActivityScheduler.get_tracked_character_count()
				== _test_scheduler_record_baseline + 1
			and _created_character_ids == [PRIMARY_CHARACTER_ID]
	)

	var secondary_state: CharacterStateResource = _create_character_state(
		SECONDARY_CHARACTER_ID
	)
	_check(
		"Multiple registered characters receive independent records",
		CharacterRoster.register_character(secondary_state)
			and CharacterActivityScheduler.get_tracked_character_count()
				== _test_scheduler_record_baseline + 2
			and CharacterActivityScheduler.get_activity_state(SECONDARY_CHARACTER_ID)
				!= original_activity_record
			and CharacterActivityScheduler.is_available(SECONDARY_CHARACTER_ID)
			and _created_character_ids
				== [PRIMARY_CHARACTER_ID, SECONDARY_CHARACTER_ID]
	)

	var startup_state: CharacterStateResource = _create_character_state(
		STARTUP_CHARACTER_ID
	)
	CharacterRoster.register_character(startup_state)
	var startup_scheduler: SchedulerScript = SchedulerScript.new()
	add_child(startup_scheduler)
	_check(
		"Scheduler startup synchronizes characters already in CharacterRoster",
		startup_scheduler.get_tracked_character_count()
			== _initial_valid_roster_record_count + 3
			and startup_scheduler.get_activity_state(PRIMARY_CHARACTER_ID) != null
			and startup_scheduler.get_activity_state(SECONDARY_CHARACTER_ID) != null
			and startup_scheduler.get_activity_state(STARTUP_CHARACTER_ID) != null
	)
	remove_child(startup_scheduler)
	startup_scheduler.free()

	var count_before_invalid_notification: int = (
		CharacterActivityScheduler.get_tracked_character_count()
	)
	CharacterRoster.character_registered.emit(null)
	var invalid_state: CharacterStateResource = _create_character_state(
		INVALID_CHARACTER_ID
	)
	invalid_state.definition = null
	CharacterRoster.character_registered.emit(invalid_state)
	var invalid_progression_state: CharacterStateResource = (
		_create_character_state(INVALID_PROGRESSION_CHARACTER_ID)
	)
	invalid_progression_state.definition.progression = null
	CharacterRoster.character_registered.emit(invalid_progression_state)
	_check(
		"Invalid registration notifications do not create records",
		CharacterActivityScheduler.get_tracked_character_count()
			== count_before_invalid_notification
			and not CharacterActivityScheduler.has_activity_record(
				INVALID_CHARACTER_ID
			)
			and not CharacterActivityScheduler.has_activity_record(
				INVALID_PROGRESSION_CHARACTER_ID
			)
			and _created_character_ids.size() == 3
	)


func _test_removal_and_death() -> void:
	var secondary_count_before_unknown_removal: int = (
		CharacterActivityScheduler.get_tracked_character_count()
	)
	_check(
		"Removing an unknown ID leaves registered records unchanged",
		not CharacterRoster.unregister_character(UNKNOWN_CHARACTER_ID)
			and CharacterActivityScheduler.get_tracked_character_count()
				== secondary_count_before_unknown_removal
			and CharacterActivityScheduler.has_activity_record(
				SECONDARY_CHARACTER_ID
			)
	)

	var dead_state: CharacterStateResource = _create_character_state(
		DEAD_CHARACTER_ID
	)
	CharacterRoster.register_character(dead_state)
	dead_state.apply_damage(dead_state.current_health)
	_check(
		"Dead registered characters retain their activity records",
		dead_state.permanently_dead
			and CharacterActivityScheduler.has_activity_record(DEAD_CHARACTER_ID)
			and CharacterActivityScheduler.get_activity_state(DEAD_CHARACTER_ID)
				!= null
	)
	_check(
		"Dead characters are not considered available",
		not CharacterActivityScheduler.is_available(DEAD_CHARACTER_ID)
	)

	var primary_state: CharacterStateResource = CharacterRoster.get_character(
		PRIMARY_CHARACTER_ID
	)
	var primary_health_before_removal: int = primary_state.current_health
	_check(
		"Removing a registered character removes its record but leaves its state intact",
		CharacterRoster.unregister_character(PRIMARY_CHARACTER_ID)
			and not CharacterActivityScheduler.has_activity_record(
				PRIMARY_CHARACTER_ID
			)
			and CharacterActivityScheduler.get_activity_state(
				PRIMARY_CHARACTER_ID
			) == null
			and primary_state.current_health == primary_health_before_removal
			and not primary_state.permanently_dead
	)
	_check(
		"Record removal emits exactly once and duplicate removal emits nothing",
		_removed_character_ids == [PRIMARY_CHARACTER_ID]
			and not CharacterRoster.unregister_character(PRIMARY_CHARACTER_ID)
			and _removed_character_ids == [PRIMARY_CHARACTER_ID]
	)


func _test_world_clock_observation() -> void:
	var sources_before: int = _observed_clock_sources.size()
	WorldClock.time_advanced_with_source.connect(
		_on_time_advanced_with_source
	)
	var previous_game_time: float = WorldClock.game_time_seconds
	var previous_speed: float = WorldClock.simulation_speed
	WorldClock.set_simulation_speed(1.0)
	var active_advanced: float = WorldClock.advance_real_time(1.0)
	var active_source: int = WorldClockScript.AdvancementSource.ACTIVE_SIMULATION
	_check(
		"Active WorldClock advancement updates the observed game time",
		active_advanced == 12.0
			and WorldClock.game_time_seconds == previous_game_time + 12.0
			and CharacterActivityScheduler.last_observed_game_time_seconds
				== WorldClock.game_time_seconds
			and _observed_clock_sources.size() == sources_before + 1
			and _observed_clock_sources[sources_before] == active_source
	)

	var offline_credited: float = WorldClock.apply_offline_progression(2.0)
	var offline_source: int = WorldClockScript.AdvancementSource.OFFLINE_PROGRESSION
	_check(
		"Offline WorldClock advancement updates the observed game time",
		offline_credited == 2.0
			and WorldClock.game_time_seconds == previous_game_time + 36.0
			and CharacterActivityScheduler.last_observed_game_time_seconds
				== WorldClock.game_time_seconds
			and _observed_clock_sources.size() == sources_before + 2
			and _observed_clock_sources[sources_before + 1] == offline_source
	)
	WorldClock.set_simulation_speed(previous_speed)
	WorldClock.time_advanced_with_source.disconnect(
		_on_time_advanced_with_source
	)


func _test_invalid_time_events() -> void:
	var previous_observed_time: float = (
		CharacterActivityScheduler.last_observed_game_time_seconds
	)
	var active_source: int = WorldClockScript.AdvancementSource.ACTIVE_SIMULATION
	WorldClock.time_advanced_with_source.emit(-1.0, 1.0, active_source)
	WorldClock.time_advanced_with_source.emit(NAN, 1.0, active_source)
	WorldClock.time_advanced_with_source.emit(INF, 1.0, active_source)
	WorldClock.time_advanced_with_source.emit(
		previous_observed_time + 1.0,
		-1.0,
		active_source
	)
	WorldClock.time_advanced_with_source.emit(
		previous_observed_time + 1.0,
		NAN,
		active_source
	)
	WorldClock.time_advanced_with_source.emit(
		previous_observed_time + 1.0,
		INF,
		active_source
	)
	WorldClock.time_advanced_with_source.emit(
		previous_observed_time - 1.0,
		1.0,
		active_source
	)
	WorldClock.time_advanced_with_source.emit(
		previous_observed_time + 1.0,
		1.0,
		99
	)
	_check(
		"Invalid, non-finite, backward, or unknown-source time events are ignored",
		CharacterActivityScheduler.last_observed_game_time_seconds
			== previous_observed_time
	)


func _test_large_world_clock_advancement_safety() -> void:
	var clock: WorldClockScript = WorldClockScript.new()
	add_child(clock)
	clock.set_process(false)
	_clock_safety_checkpoint_indices.clear()
	_clock_safety_legacy_events.clear()
	_clock_safety_source_events.clear()
	clock.checkpoint_reached.connect(_on_clock_safety_checkpoint)
	clock.time_advanced.connect(_on_clock_safety_legacy_advanced)
	clock.time_advanced_with_source.connect(_on_clock_safety_source_advanced)

	var rejected_advance: float = clock.advance_real_time(1.0e306)
	_check(
		"Extremely large finite advancement is rejected without partial events",
		rejected_advance == 0.0
			and clock.game_time_seconds == 0.0
			and clock.checkpoint_index == 0
			and _clock_safety_checkpoint_indices.is_empty()
			and _clock_safety_legacy_events.is_empty()
			and _clock_safety_source_events.is_empty()
	)

	var normal_advance: float = clock.advance_real_time(1.0)
	var expected_source: Dictionary = {
		"game_time_seconds": 12.0,
		"delta_game_seconds": 12.0,
		"source": WorldClockScript.AdvancementSource.ACTIVE_SIMULATION,
	}
	_check(
		"Normal advancement still emits the legacy and source events once",
		normal_advance == 12.0
			and clock.game_time_seconds == 12.0
			and _clock_safety_checkpoint_indices.is_empty()
			and _clock_safety_legacy_events == [Vector2(12.0, 12.0)]
			and _clock_safety_source_events.size() == 1
			and _clock_safety_source_events[0] == expected_source
	)
	clock.free()

	var offline_clock: WorldClockScript = WorldClockScript.new()
	add_child(offline_clock)
	offline_clock.set_process(false)
	_clock_safety_checkpoint_indices.clear()
	offline_clock.checkpoint_reached.connect(_on_clock_safety_checkpoint)
	var offline_credit: float = offline_clock.apply_offline_progression(
		72.0 * 60.0 * 60.0
	)
	_check(
		"Offline progression retains the 48-hour cap and chronological checkpoints",
		offline_credit == 48.0 * 60.0 * 60.0
			and offline_clock.checkpoint_index == 96
			and _clock_safety_checkpoint_indices.size() == 96
			and _clock_safety_checkpoints_are_chronological()
	)
	offline_clock.free()


func _create_character_state(character_id: StringName) -> CharacterStateResource:
	var definition: CharacterDefinitionResource = CharacterDefinitionResource.new()
	definition.character_id = character_id
	definition.character_name = String(character_id)
	definition.progression = CharacterProgressionResource.new()
	return CharacterStateResource.new(definition)


func _on_activity_record_created(character_id: StringName) -> void:
	_created_character_ids.append(character_id)


func _on_activity_record_removed(character_id: StringName) -> void:
	_removed_character_ids.append(character_id)


func _on_time_advanced_with_source(
	_game_time_seconds: float,
	_delta_game_seconds: float,
	source: int
) -> void:
	_observed_clock_sources.append(source)


func _on_clock_safety_checkpoint(
	checkpoint_index: int,
	_game_day: int,
	_game_hour: int
) -> void:
	_clock_safety_checkpoint_indices.append(checkpoint_index)


func _on_clock_safety_legacy_advanced(
	game_time_seconds: float,
	delta_game_seconds: float
) -> void:
	_clock_safety_legacy_events.append(
		Vector2(game_time_seconds, delta_game_seconds)
	)


func _on_clock_safety_source_advanced(
	game_time_seconds: float,
	delta_game_seconds: float,
	source: int
) -> void:
	_clock_safety_source_events.append(
		{
			"game_time_seconds": game_time_seconds,
			"delta_game_seconds": delta_game_seconds,
			"source": source,
		}
	)


func _clock_safety_checkpoints_are_chronological() -> bool:
	for index in range(_clock_safety_checkpoint_indices.size()):
		if _clock_safety_checkpoint_indices[index] != index + 1:
			return false
	return true


func _check(test_name: String, condition: bool) -> void:
	_checks_run += 1
	if condition:
		_checks_passed += 1
		print("PASS | " + test_name)
	else:
		push_error("FAIL | " + test_name)


func _finish() -> void:
	if WorldClock.time_advanced_with_source.is_connected(
		_on_time_advanced_with_source
	):
		WorldClock.time_advanced_with_source.disconnect(
			_on_time_advanced_with_source
		)
	if CharacterActivityScheduler.activity_record_created.is_connected(
		_on_activity_record_created
	):
		CharacterActivityScheduler.activity_record_created.disconnect(
			_on_activity_record_created
		)
	if CharacterActivityScheduler.activity_record_removed.is_connected(
		_on_activity_record_removed
	):
		CharacterActivityScheduler.activity_record_removed.disconnect(
			_on_activity_record_removed
		)
	_check(
		"Malformed probe remains registered until test cleanup",
		_malformed_roster_probe_registered
			and is_instance_valid(_malformed_roster_probe)
			and CharacterRoster.get_character(
				_malformed_roster_probe.character_id
			) == _malformed_roster_probe
			and _malformed_roster_probe.definition == null
	)

	for character_id in TEST_CHARACTER_IDS:
		CharacterRoster.unregister_character(character_id)

	var probe_removed: bool = true
	if _malformed_roster_probe_registered:
		probe_removed = CharacterRoster.unregister_character(
			_malformed_roster_probe.character_id
		)
	_check(
		"Test-created malformed probe is removed without re-registration",
		probe_removed
			and not CharacterRoster.has_character(MALFORMED_ROSTER_PROBE_ID)
	)
	_check(
		"Pre-existing roster entries and scheduler records remain unchanged",
		CharacterRoster.get_character_count()
			== _initial_roster_character_count
		and _original_roster_entries_are_preserved()
		and CharacterActivityScheduler.get_tracked_character_count()
			== _initial_scheduler_record_count
	)
	print("RESULT | %d/%d checks passed" % [_checks_passed, _checks_run])


func _original_roster_entries_are_preserved() -> bool:
	for character_state in _original_roster_characters:
		if (
			not is_instance_valid(character_state)
			or CharacterRoster.get_character(character_state.character_id)
				!= character_state
		):
			return false
	return true
