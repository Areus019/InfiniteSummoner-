extends Node

const CharacterStateResource = preload("res://scripts/characters/character_state.gd")
const CharacterActivityStateResource = preload(
	"res://scripts/characters/character_activity_state.gd"
)
const WorldClockScript = preload("res://scripts/world/world_clock.gd")

signal activity_record_created(character_id: StringName)
signal activity_record_removed(character_id: StringName)

var _activity_records: Dictionary[StringName, CharacterActivityStateResource] = {}
var _last_observed_game_time_seconds: float = 0.0

var last_observed_game_time_seconds: float:
	get:
		return _last_observed_game_time_seconds


func _ready() -> void:
	if not CharacterRoster.character_registered.is_connected(
		_on_character_registered
	):
		CharacterRoster.character_registered.connect(_on_character_registered)
	if not CharacterRoster.character_removed.is_connected(
		_on_character_removed
	):
		CharacterRoster.character_removed.connect(_on_character_removed)
	if not WorldClock.time_advanced_with_source.is_connected(
		_on_time_advanced_with_source
	):
		WorldClock.time_advanced_with_source.connect(
			_on_time_advanced_with_source
		)

	var current_game_time: float = WorldClock.game_time_seconds
	if is_finite(current_game_time) and current_game_time >= 0.0:
		_last_observed_game_time_seconds = current_game_time
	else:
		push_error("CharacterActivityScheduler received an invalid initial game time.")

	for character_state in CharacterRoster.get_all_characters():
		_on_character_registered(character_state)


func _exit_tree() -> void:
	if CharacterRoster.character_registered.is_connected(
		_on_character_registered
	):
		CharacterRoster.character_registered.disconnect(_on_character_registered)
	if CharacterRoster.character_removed.is_connected(_on_character_removed):
		CharacterRoster.character_removed.disconnect(_on_character_removed)
	if WorldClock.time_advanced_with_source.is_connected(
		_on_time_advanced_with_source
	):
		WorldClock.time_advanced_with_source.disconnect(
			_on_time_advanced_with_source
		)


func get_activity_state(
	character_id: StringName
) -> CharacterActivityStateResource:
	return _activity_records.get(character_id) as CharacterActivityStateResource


func is_available(character_id: StringName) -> bool:
	var activity_state: CharacterActivityStateResource = get_activity_state(
		character_id
	)
	if (
		activity_state == null
		or activity_state.activity_state
			!= CharacterActivityStateResource.ActivityType.AVAILABLE
	):
		return false

	var character_state: CharacterStateResource = (
		_get_valid_registered_character_state(character_id)
	)
	return (
		is_instance_valid(character_state)
		and character_state.is_alive
		and not character_state.permanently_dead
	)


func has_activity_record(character_id: StringName) -> bool:
	return _activity_records.has(character_id)


func get_tracked_character_count() -> int:
	return _activity_records.size()


func _on_character_registered(character_state: CharacterStateResource) -> void:
	if not _is_valid_character_state(character_state):
		return

	var character_id: StringName = character_state.character_id
	if CharacterRoster.get_character(character_id) != character_state:
		return
	if _activity_records.has(character_id):
		return

	_activity_records[character_id] = CharacterActivityStateResource.new()
	activity_record_created.emit(character_id)


func _on_character_removed(character_id: StringName) -> void:
	if not _activity_records.has(character_id):
		return

	_activity_records.erase(character_id)
	activity_record_removed.emit(character_id)


func _get_valid_registered_character_state(
	character_id: StringName
) -> CharacterStateResource:
	if String(character_id).strip_edges().is_empty():
		return null

	var character_state: CharacterStateResource = CharacterRoster.get_character(
		character_id
	)
	if not _is_valid_character_state(character_state):
		return null
	if character_state.character_id != character_id:
		return null
	return character_state


func _is_valid_character_state(
	character_state: CharacterStateResource
) -> bool:
	if not is_instance_valid(character_state):
		return false
	if (
		character_state.definition == null
		or character_state.definition.progression == null
	):
		return false
	if String(character_state.character_id).strip_edges().is_empty():
		return false
	return true


func _on_time_advanced_with_source(
	game_time_seconds: float,
	delta_game_seconds: float,
	source: int
) -> void:
	if (
		not is_finite(game_time_seconds)
		or game_time_seconds < 0.0
		or not is_finite(delta_game_seconds)
		or delta_game_seconds <= 0.0
		or game_time_seconds < _last_observed_game_time_seconds
	):
		return
	if (
		source != WorldClockScript.AdvancementSource.ACTIVE_SIMULATION
		and source != WorldClockScript.AdvancementSource.OFFLINE_PROGRESSION
	):
		return

	_last_observed_game_time_seconds = game_time_seconds
