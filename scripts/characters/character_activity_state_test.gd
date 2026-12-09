extends Node

const ActivityStateScript = preload(
	"res://scripts/characters/character_activity_state.gd"
)

var _checks_run: int = 0
var _checks_passed: int = 0


func _ready() -> void:
	_run_tests()


func _run_tests() -> void:
	_test_default_state()
	_test_activity_start_validation()
	_test_duration_updates()
	_test_completion_and_cancellation()
	_test_independent_records()
	_finish()


func _test_default_state() -> void:
	var state: ActivityStateScript = ActivityStateScript.new()
	_check(
		"New activity record starts AVAILABLE with cleared timing",
		state.activity_state == ActivityStateScript.ActivityType.AVAILABLE
			and state.get_activity_state()
				== ActivityStateScript.ActivityType.AVAILABLE
			and not state.is_active
			and state.activity_start_game_time_seconds == 0.0
			and state.activity_duration_game_seconds == 0.0
			and state.remaining_activity_duration_game_seconds == 0.0
			and state.get_remaining_duration_game_seconds() == 0.0
	)


func _test_activity_start_validation() -> void:
	var training_state: ActivityStateScript = ActivityStateScript.new()
	_check(
		"TRAINING starts with the requested timing",
		training_state.start_activity(
			ActivityStateScript.ActivityType.TRAINING,
			120.0,
			300.0
		)
			and training_state.activity_state
				== ActivityStateScript.ActivityType.TRAINING
			and training_state.activity_start_game_time_seconds == 120.0
			and training_state.activity_duration_game_seconds == 300.0
			and training_state.remaining_activity_duration_game_seconds == 300.0
			and training_state.is_active
	)

	var resting_state: ActivityStateScript = ActivityStateScript.new()
	_check(
		"RESTING starts with the requested timing",
		resting_state.start_activity(
			ActivityStateScript.ActivityType.RESTING,
			0.0,
			60.0
		)
			and resting_state.activity_state
				== ActivityStateScript.ActivityType.RESTING
			and resting_state.activity_start_game_time_seconds == 0.0
			and resting_state.activity_duration_game_seconds == 60.0
			and resting_state.remaining_activity_duration_game_seconds == 60.0
			and resting_state.is_active
	)

	var state: ActivityStateScript = ActivityStateScript.new()
	_check(
		"AVAILABLE cannot be started as an active activity",
		not state.start_activity(
			ActivityStateScript.ActivityType.AVAILABLE,
			10.0,
			30.0
		)
			and _is_available_and_cleared(state)
	)
	_check(
		"Unsupported activity enum values are rejected",
		not state.start_activity(99, 10.0, 30.0)
			and _is_available_and_cleared(state)
	)
	_check(
		"Zero activity duration is rejected",
		not state.start_activity(
			ActivityStateScript.ActivityType.TRAINING,
			10.0,
			0.0
		)
			and _is_available_and_cleared(state)
	)
	_check(
		"Negative activity duration is rejected",
		not state.start_activity(
			ActivityStateScript.ActivityType.TRAINING,
			10.0,
			-1.0
		)
			and _is_available_and_cleared(state)
	)
	_check(
		"NaN activity duration is rejected",
		not state.start_activity(
			ActivityStateScript.ActivityType.TRAINING,
			10.0,
			NAN
		)
			and _is_available_and_cleared(state)
	)
	_check(
		"Positive infinite activity duration is rejected",
		not state.start_activity(
			ActivityStateScript.ActivityType.TRAINING,
			10.0,
			INF
		)
			and _is_available_and_cleared(state)
	)
	_check(
		"Negative infinite activity duration is rejected",
		not state.start_activity(
			ActivityStateScript.ActivityType.TRAINING,
			10.0,
			-INF
		)
			and _is_available_and_cleared(state)
	)
	_check(
		"Negative activity start time is rejected",
		not state.start_activity(
			ActivityStateScript.ActivityType.TRAINING,
			-1.0,
			30.0
		)
			and _is_available_and_cleared(state)
	)
	_check(
		"NaN activity start time is rejected",
		not state.start_activity(
			ActivityStateScript.ActivityType.TRAINING,
			NAN,
			30.0
		)
			and _is_available_and_cleared(state)
	)
	_check(
		"Positive infinite activity start time is rejected",
		not state.start_activity(
			ActivityStateScript.ActivityType.TRAINING,
			INF,
			30.0
		)
			and _is_available_and_cleared(state)
	)
	_check(
		"Negative infinite activity start time is rejected",
		not state.start_activity(
			ActivityStateScript.ActivityType.TRAINING,
			-INF,
			30.0
		)
			and _is_available_and_cleared(state)
	)

	var original_state: ActivityStateScript = ActivityStateScript.new()
	original_state.start_activity(
		ActivityStateScript.ActivityType.TRAINING,
		50.0,
		90.0
	)
	_check(
		"Starting a second activity does not replace the active record",
		not original_state.start_activity(
			ActivityStateScript.ActivityType.RESTING,
			100.0,
			40.0
		)
			and original_state.activity_state
				== ActivityStateScript.ActivityType.TRAINING
			and original_state.activity_start_game_time_seconds == 50.0
			and original_state.activity_duration_game_seconds == 90.0
			and original_state.remaining_activity_duration_game_seconds == 90.0
	)


func _test_duration_updates() -> void:
	var inactive_state: ActivityStateScript = ActivityStateScript.new()
	_check(
		"An inactive record rejects duration updates",
		not inactive_state.update_remaining_duration(1.0)
			and _is_available_and_cleared(inactive_state)
	)
	_check(
		"An inactive record rejects completion",
		not inactive_state.complete_activity()
			and _is_available_and_cleared(inactive_state)
	)

	var state: ActivityStateScript = ActivityStateScript.new()
	state.start_activity(ActivityStateScript.ActivityType.TRAINING, 10.0, 100.0)
	_check(
		"Valid elapsed time reduces the remaining duration",
		state.update_remaining_duration(20.0)
			and state.remaining_activity_duration_game_seconds == 80.0
			and state.get_remaining_duration_game_seconds() == 80.0
			and state.is_active
	)
	_check(
		"Partial updates accumulate without changing the original duration",
		state.update_remaining_duration(15.0)
			and state.update_remaining_duration(25.0)
			and state.remaining_activity_duration_game_seconds == 40.0
			and state.activity_duration_game_seconds == 100.0
	)
	_check(
		"Zero elapsed time is valid and leaves remaining duration unchanged",
		state.update_remaining_duration(0.0)
			and state.remaining_activity_duration_game_seconds == 40.0
	)

	var exact_boundary_state: ActivityStateScript = ActivityStateScript.new()
	exact_boundary_state.start_activity(
		ActivityStateScript.ActivityType.RESTING,
		15.0,
		30.0
	)
	_check(
		"Exact duration boundary detects completion without deactivating the record",
		exact_boundary_state.update_remaining_duration(30.0)
			and exact_boundary_state.is_completed()
			and exact_boundary_state.is_active
			and exact_boundary_state.remaining_activity_duration_game_seconds == 0.0
	)

	var oversized_delta_state: ActivityStateScript = ActivityStateScript.new()
	oversized_delta_state.start_activity(
		ActivityStateScript.ActivityType.TRAINING,
		15.0,
		30.0
	)
	_check(
		"Oversized elapsed time clamps the remaining duration to zero",
		oversized_delta_state.update_remaining_duration(45.0)
			and oversized_delta_state.is_completed()
			and oversized_delta_state.remaining_activity_duration_game_seconds == 0.0
	)

	var invalid_delta_state: ActivityStateScript = ActivityStateScript.new()
	invalid_delta_state.start_activity(
		ActivityStateScript.ActivityType.TRAINING,
		25.0,
		80.0
	)
	_check(
		"Negative elapsed time is rejected without changing the record",
		not invalid_delta_state.update_remaining_duration(-1.0)
			and _is_unchanged_active_record(invalid_delta_state, 25.0, 80.0)
	)
	_check(
		"NaN elapsed time is rejected without changing the record",
		not invalid_delta_state.update_remaining_duration(NAN)
			and _is_unchanged_active_record(invalid_delta_state, 25.0, 80.0)
	)
	_check(
		"Positive infinite elapsed time is rejected without changing the record",
		not invalid_delta_state.update_remaining_duration(INF)
			and _is_unchanged_active_record(invalid_delta_state, 25.0, 80.0)
	)
	_check(
		"Negative infinite elapsed time is rejected without changing the record",
		not invalid_delta_state.update_remaining_duration(-INF)
			and _is_unchanged_active_record(invalid_delta_state, 25.0, 80.0)
	)


func _test_completion_and_cancellation() -> void:
	var premature_state: ActivityStateScript = ActivityStateScript.new()
	premature_state.start_activity(
		ActivityStateScript.ActivityType.TRAINING,
		5.0,
		20.0
	)
	_check(
		"An activity cannot complete before its duration expires",
		not premature_state.complete_activity()
			and _is_unchanged_active_record(premature_state, 5.0, 20.0)
	)

	var completed_state: ActivityStateScript = ActivityStateScript.new()
	completed_state.start_activity(
		ActivityStateScript.ActivityType.RESTING,
		10.0,
		10.0
	)
	completed_state.update_remaining_duration(10.0)
	_check(
		"Completing an expired activity clears its timing data",
		completed_state.complete_activity()
			and _is_available_and_cleared(completed_state)
			and not completed_state.is_completed()
	)
	_check(
		"Repeated completion and inactive cancellation are rejected",
		not completed_state.complete_activity()
			and not completed_state.cancel_activity()
			and _is_available_and_cleared(completed_state)
	)

	var cancelled_state: ActivityStateScript = ActivityStateScript.new()
	cancelled_state.start_activity(
		ActivityStateScript.ActivityType.TRAINING,
		25.0,
		80.0
	)
	cancelled_state.update_remaining_duration(20.0)
	_check(
		"Cancelling an active activity clears its timing data",
		cancelled_state.cancel_activity()
			and _is_available_and_cleared(cancelled_state)
	)
	_check(
		"Repeated cancellation is rejected",
		not cancelled_state.cancel_activity()
			and _is_available_and_cleared(cancelled_state)
	)

	var inactive_cancel_state: ActivityStateScript = ActivityStateScript.new()
	_check(
		"Cancelling an inactive record is rejected",
		not inactive_cancel_state.cancel_activity()
			and _is_available_and_cleared(inactive_cancel_state)
	)


func _test_independent_records() -> void:
	var first_state: ActivityStateScript = ActivityStateScript.new()
	var second_state: ActivityStateScript = ActivityStateScript.new()
	first_state.start_activity(
		ActivityStateScript.ActivityType.TRAINING,
		10.0,
		100.0
	)
	second_state.start_activity(
		ActivityStateScript.ActivityType.RESTING,
		20.0,
		200.0
	)
	first_state.update_remaining_duration(40.0)
	_check(
		"Updating one activity record does not affect another",
		first_state.remaining_activity_duration_game_seconds == 60.0
			and second_state.activity_state
				== ActivityStateScript.ActivityType.RESTING
			and second_state.activity_start_game_time_seconds == 20.0
			and second_state.activity_duration_game_seconds == 200.0
			and second_state.remaining_activity_duration_game_seconds == 200.0
			and second_state.is_active
	)


func _is_available_and_cleared(state: ActivityStateScript) -> bool:
	return (
		state.activity_state == ActivityStateScript.ActivityType.AVAILABLE
		and not state.is_active
		and state.activity_start_game_time_seconds == 0.0
		and state.activity_duration_game_seconds == 0.0
		and state.remaining_activity_duration_game_seconds == 0.0
	)


func _is_unchanged_active_record(
	state: ActivityStateScript,
	expected_start_time: float,
	expected_duration: float
) -> bool:
	return (
		state.activity_state == ActivityStateScript.ActivityType.TRAINING
		and state.is_active
		and state.activity_start_game_time_seconds == expected_start_time
		and state.activity_duration_game_seconds == expected_duration
		and state.remaining_activity_duration_game_seconds == expected_duration
	)


func _check(test_name: String, condition: bool) -> void:
	_checks_run += 1
	if condition:
		_checks_passed += 1
		print("PASS | " + test_name)
	else:
		push_error("FAIL | " + test_name)


func _finish() -> void:
	print("RESULT | %d/%d checks passed" % [_checks_passed, _checks_run])
