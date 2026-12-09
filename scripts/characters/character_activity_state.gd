extends RefCounted
class_name CharacterActivityState

enum ActivityType {
	AVAILABLE,
	TRAINING,
	RESTING
}

var _activity_state: ActivityType = ActivityType.AVAILABLE
var _activity_start_game_time_seconds: float = 0.0
var _activity_duration_game_seconds: float = 0.0
var _remaining_activity_duration_game_seconds: float = 0.0
var _is_active: bool = false

var activity_state: ActivityType:
	get:
		return _activity_state

var activity_start_game_time_seconds: float:
	get:
		return _activity_start_game_time_seconds

var activity_duration_game_seconds: float:
	get:
		return _activity_duration_game_seconds

var remaining_activity_duration_game_seconds: float:
	get:
		return _remaining_activity_duration_game_seconds

var is_active: bool:
	get:
		return _is_active


func start_activity(
	activity_type: int,
	start_game_time_seconds: float,
	duration_game_seconds: float
) -> bool:
	if _is_active:
		return false
	if (
		activity_type != ActivityType.TRAINING
		and activity_type != ActivityType.RESTING
	):
		return false
	if (
		not is_finite(start_game_time_seconds)
		or start_game_time_seconds < 0.0
		or not is_finite(duration_game_seconds)
		or duration_game_seconds <= 0.0
	):
		return false

	if activity_type == ActivityType.TRAINING:
		_activity_state = ActivityType.TRAINING
	else:
		_activity_state = ActivityType.RESTING
	_activity_start_game_time_seconds = start_game_time_seconds
	_activity_duration_game_seconds = duration_game_seconds
	_remaining_activity_duration_game_seconds = duration_game_seconds
	_is_active = true
	return true


func update_remaining_duration(elapsed_game_seconds: float) -> bool:
	if (
		not _is_active
		or not is_finite(elapsed_game_seconds)
		or elapsed_game_seconds < 0.0
	):
		return false

	_remaining_activity_duration_game_seconds = maxf(
		_remaining_activity_duration_game_seconds - elapsed_game_seconds,
		0.0
	)
	return true


func is_completed() -> bool:
	return _is_active and _remaining_activity_duration_game_seconds <= 0.0


func complete_activity() -> bool:
	if not is_completed():
		return false

	_reset_activity()
	return true


func cancel_activity() -> bool:
	if not _is_active:
		return false

	_reset_activity()
	return true


func get_activity_state() -> ActivityType:
	return _activity_state


func get_remaining_duration_game_seconds() -> float:
	return _remaining_activity_duration_game_seconds


func _reset_activity() -> void:
	_activity_state = ActivityType.AVAILABLE
	_activity_start_game_time_seconds = 0.0
	_activity_duration_game_seconds = 0.0
	_remaining_activity_duration_game_seconds = 0.0
	_is_active = false
