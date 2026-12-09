extends Node

enum AdvancementSource {
	ACTIVE_SIMULATION,
	OFFLINE_PROGRESSION
}

signal checkpoint_reached(checkpoint_index: int, game_day: int, game_hour: int)
signal time_advanced(game_time_seconds: float, delta_game_seconds: float)
signal time_advanced_with_source(
	game_time_seconds: float,
	delta_game_seconds: float,
	source: int
)
signal simulation_speed_changed(speed: float)
signal simulation_pause_changed(paused: bool)

const GAME_SECONDS_PER_REAL_SECOND: float = 12.0
const GAME_SECONDS_PER_HOUR: float = 3600.0
const GAME_SECONDS_PER_DAY: float = 86400.0
const CHECKPOINT_GAME_SECONDS: float = 6.0 * GAME_SECONDS_PER_HOUR
const MAX_OFFLINE_REAL_SECONDS: float = 48.0 * 60.0 * 60.0
const MAX_CHECKPOINTS_PER_ADVANCEMENT: int = 256
const NORMAL_SIMULATION_SPEED: float = 1.0
const SUPPORTED_SIMULATION_SPEEDS: Array[float] = [0.5, 1.0, 2.0, 4.0]

var _game_time_seconds: float = 0.0
var _checkpoint_index: int = 0
var _simulation_speed: float = NORMAL_SIMULATION_SPEED
var _simulation_paused: bool = false

var game_time_seconds: float:
	get:
		return _game_time_seconds

var checkpoint_index: int:
	get:
		return _checkpoint_index

var simulation_speed: float:
	get:
		return _simulation_speed

var game_day: int:
	get:
		return floori(_game_time_seconds / GAME_SECONDS_PER_DAY) + 1

var game_hour: int:
	get:
		var seconds_in_day: float = fmod(_game_time_seconds, GAME_SECONDS_PER_DAY)
		return floori(seconds_in_day / GAME_SECONDS_PER_HOUR)


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	set_process(true)


func _process(delta: float) -> void:
	advance_real_time(delta)


func set_simulation_speed(speed: float) -> bool:
	if not SUPPORTED_SIMULATION_SPEEDS.has(speed):
		return false
	if is_equal_approx(_simulation_speed, speed):
		return true

	_simulation_speed = speed
	simulation_speed_changed.emit(_simulation_speed)
	return true


func advance_real_time(real_seconds: float) -> float:
	if (
		not is_finite(real_seconds)
		or real_seconds <= 0.0
		or is_simulation_paused()
	):
		return 0.0

	var game_delta: float = (
		real_seconds * GAME_SECONDS_PER_REAL_SECOND * _simulation_speed
	)
	if not is_finite(game_delta):
		return 0.0
	if not _advance_game_time(game_delta, AdvancementSource.ACTIVE_SIMULATION):
		return 0.0
	return game_delta


func calculate_offline_credited_seconds(elapsed_real_seconds: float) -> float:
	return clampf(elapsed_real_seconds, 0.0, MAX_OFFLINE_REAL_SECONDS)


func apply_offline_progression(elapsed_real_seconds: float) -> float:
	if (
		not is_finite(elapsed_real_seconds)
		or is_simulation_paused()
	):
		return 0.0

	var credited_real_seconds: float = calculate_offline_credited_seconds(
		elapsed_real_seconds
	)
	if credited_real_seconds <= 0.0:
		return 0.0

	var game_delta: float = (
		credited_real_seconds * GAME_SECONDS_PER_REAL_SECOND
	)
	if not _advance_game_time(
		game_delta,
		AdvancementSource.OFFLINE_PROGRESSION
	):
		return 0.0
	return credited_real_seconds


func pause_simulation() -> void:
	if _simulation_paused:
		return

	_simulation_paused = true
	if is_inside_tree():
		get_tree().paused = true
	simulation_pause_changed.emit(true)


func resume_simulation() -> void:
	var was_paused: bool = is_simulation_paused()
	_simulation_paused = false
	if is_inside_tree():
		get_tree().paused = false
	if was_paused:
		simulation_pause_changed.emit(false)


func is_simulation_paused() -> bool:
	return _simulation_paused or (is_inside_tree() and get_tree().paused)


func _advance_game_time(game_delta: float, source: AdvancementSource) -> bool:
	if not is_finite(game_delta) or game_delta <= 0.0:
		return false

	var target_game_time: float = _game_time_seconds + game_delta
	if not is_finite(target_game_time):
		return false

	var first_disallowed_checkpoint_time: float = (
		float(_checkpoint_index)
		+ float(MAX_CHECKPOINTS_PER_ADVANCEMENT + 1)
	) * CHECKPOINT_GAME_SECONDS
	if target_game_time >= first_disallowed_checkpoint_time:
		return false

	while target_game_time >= float(_checkpoint_index + 1) * CHECKPOINT_GAME_SECONDS:
		_checkpoint_index += 1
		_game_time_seconds = float(_checkpoint_index) * CHECKPOINT_GAME_SECONDS
		var seconds_in_day: int = int(fmod(_game_time_seconds, GAME_SECONDS_PER_DAY))
		var checkpoint_day: int = (
			floori(_game_time_seconds / GAME_SECONDS_PER_DAY) + 1
		)
		var checkpoint_hour: int = int(seconds_in_day / GAME_SECONDS_PER_HOUR)
		checkpoint_reached.emit(_checkpoint_index, checkpoint_day, checkpoint_hour)

	_game_time_seconds = target_game_time
	time_advanced.emit(_game_time_seconds, game_delta)
	time_advanced_with_source.emit(_game_time_seconds, game_delta, source)
	return true
