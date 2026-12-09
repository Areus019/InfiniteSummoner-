extends Node

const WorldClockScript = preload("res://scripts/world/world_clock.gd")
const CombatantScript = preload("res://scripts/combat/combatant.gd")
const CombatAIScript = preload("res://scripts/combat/combat_ai.gd")
const CharacterStateScript = preload("res://scripts/characters/character_state.gd")
const CharacterDefinitionResource = preload("res://data/characters/character_definition.gd")
const CharacterProgressionResource = preload(
	"res://data/characters/character_progression_data.gd"
)

var _checks_run: int = 0
var _checks_passed: int = 0
var _checkpoint_events: Array[Vector3i] = []
var _legacy_advancement_events: Array[Vector2] = []
var _source_advancement_events: Array[Dictionary] = []
var _advancement_event_order: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await _run_tests()


func _run_tests() -> void:
	_test_time_accumulation()
	_test_non_finite_elapsed_values()
	_test_speed_changes()
	_test_checkpoints()
	_test_offline_progression()
	_test_source_aware_advancement()
	await _test_pause_and_combat()
	await _test_offline_does_not_advance_combat()
	_finish()


func _test_time_accumulation() -> void:
	var clock: WorldClockScript = _create_clock()
	_check(
		"World clock starts at day 1 midnight and defaults to 1x speed",
		clock.simulation_speed == 1.0 and clock.game_day == 1 and clock.game_hour == 0
	)

	var before: float = clock.game_time_seconds
	clock.advance_real_time(1.0)
	_check(
		"One real second at 1x advances 12 game seconds",
		is_equal_approx(clock.game_time_seconds - before, 12.0)
	)

	clock.set_simulation_speed(2.0)
	before = clock.game_time_seconds
	clock.advance_real_time(1.0)
	_check(
		"One real second at 2x advances 24 game seconds",
		is_equal_approx(clock.game_time_seconds - before, 24.0)
	)

	clock.set_simulation_speed(4.0)
	before = clock.game_time_seconds
	clock.advance_real_time(1.0)
	_check(
		"One real second at 4x advances 48 game seconds",
		is_equal_approx(clock.game_time_seconds - before, 48.0)
	)

	var fractional_clock: WorldClockScript = _create_clock()
	fractional_clock.set_simulation_speed(0.5)
	fractional_clock.advance_real_time(0.25)
	fractional_clock.advance_real_time(0.75)
	_check(
		"Fractional real-time deltas accumulate correctly",
		is_equal_approx(fractional_clock.game_time_seconds, 6.0)
	)


func _test_non_finite_elapsed_values() -> void:
	var invalid_elapsed_values: Array[float] = [NAN, INF, -INF]
	var invalid_elapsed_labels: Array[String] = [
		"NaN",
		"positive infinity",
		"negative infinity"
	]
	var active_clock: WorldClockScript = _create_clock()
	var offline_clock: WorldClockScript = _create_clock()
	_reset_advancement_observations()
	active_clock.time_advanced.connect(_on_time_advanced)
	active_clock.time_advanced_with_source.connect(
		_on_time_advanced_with_source
	)
	offline_clock.time_advanced.connect(_on_time_advanced)
	offline_clock.time_advanced_with_source.connect(
		_on_time_advanced_with_source
	)

	for index in range(invalid_elapsed_values.size()):
		var elapsed_seconds: float = invalid_elapsed_values[index]
		var active_result: float = active_clock.advance_real_time(elapsed_seconds)
		_check(
			"advance_real_time rejects " + invalid_elapsed_labels[index],
			active_result == 0.0
				and active_clock.game_time_seconds == 0.0
				and active_clock.checkpoint_index == 0
		)

		var offline_result: float = offline_clock.apply_offline_progression(
			elapsed_seconds
		)
		_check(
			"apply_offline_progression rejects " + invalid_elapsed_labels[index],
			offline_result == 0.0
				and offline_clock.game_time_seconds == 0.0
				and offline_clock.checkpoint_index == 0
		)

	var negative_active_result: float = active_clock.advance_real_time(-3600.0)
	var negative_offline_result: float = offline_clock.apply_offline_progression(
		-3600.0
	)
	_check(
		"Non-finite and negative elapsed values emit no advancement events",
		negative_active_result == 0.0
			and negative_offline_result == 0.0
			and _legacy_advancement_events.is_empty()
			and _source_advancement_events.is_empty()
	)

	var overflow_clock: WorldClockScript = _create_clock()
	_reset_advancement_observations()
	overflow_clock.time_advanced.connect(_on_time_advanced)
	overflow_clock.time_advanced_with_source.connect(
		_on_time_advanced_with_source
	)
	var overflow_result: float = overflow_clock.advance_real_time(1.0e308)
	_check(
		"advance_real_time rejects a delta that overflows world-time conversion",
		overflow_result == 0.0
			and overflow_clock.game_time_seconds == 0.0
			and overflow_clock.checkpoint_index == 0
			and _legacy_advancement_events.is_empty()
			and _source_advancement_events.is_empty()
	)


func _test_speed_changes() -> void:
	_checkpoint_events.clear()
	var clock: WorldClockScript = _create_clock()
	clock.checkpoint_reached.connect(_on_checkpoint_reached)
	clock.advance_real_time(1799.5)
	var accumulated_before_change: float = clock.game_time_seconds
	var changed: bool = clock.set_simulation_speed(2.0)
	_check(
		"Changing speed preserves accumulated world time",
		changed and clock.game_time_seconds == accumulated_before_change
	)
	clock.advance_real_time(0.25)
	_check(
		"Speed changes do not skip or duplicate a checkpoint",
		_checkpoint_events == [Vector3i(1, 1, 6)]
	)

	clock.set_simulation_speed(4.0)
	clock.advance_real_time(0.0)
	_check(
		"Speed changes do not emit duplicate checkpoint notifications",
		_checkpoint_events.size() == 1 and clock.checkpoint_index == 1
	)

	var retained_speed: float = clock.simulation_speed
	var invalid_speeds_rejected: bool = (
		not clock.set_simulation_speed(0.0)
		and not clock.set_simulation_speed(1.5)
		and not clock.set_simulation_speed(-1.0)
	)
	_check(
		"Unsupported world speeds are rejected without changing the speed",
		invalid_speeds_rejected and clock.simulation_speed == retained_speed
	)
	_check(
		"All configured world speeds are accepted",
		clock.set_simulation_speed(0.5)
			and clock.set_simulation_speed(1.0)
			and clock.set_simulation_speed(2.0)
			and clock.set_simulation_speed(4.0)
	)


func _test_checkpoints() -> void:
	_checkpoint_events.clear()
	var clock: WorldClockScript = _create_clock()
	clock.checkpoint_reached.connect(_on_checkpoint_reached)
	clock.advance_real_time(1799.0)
	_check(
		"No checkpoint is emitted before the 06:00 boundary",
		_checkpoint_events.is_empty() and clock.checkpoint_index == 0
	)
	clock.advance_real_time(1.0)
	_check(
		"The first checkpoint is emitted at day 1 06:00",
		_checkpoint_events == [Vector3i(1, 1, 6)]
	)

	clock.advance_real_time(5400.0)
	_check(
		"Multiple checkpoints emit in order and midnight advances the day",
		_checkpoint_events == [
			Vector3i(1, 1, 6),
			Vector3i(2, 1, 12),
			Vector3i(3, 1, 18),
			Vector3i(4, 2, 0)
		]
			and clock.checkpoint_index == 4
			and clock.game_day == 2
			and clock.game_hour == 0
	)
	clock.advance_real_time(0.0)
	_check(
		"Checkpoint notifications are not duplicated",
		_checkpoint_events.size() == 4
	)


func _test_offline_progression() -> void:
	var one_hour_clock: WorldClockScript = _create_clock()
	_checkpoint_events.clear()
	one_hour_clock.checkpoint_reached.connect(_on_checkpoint_reached)
	var one_hour_credited: float = one_hour_clock.apply_offline_progression(3600.0)
	_check(
		"One hour offline credits one hour and advances at normal speed",
		one_hour_credited == 3600.0
			and is_equal_approx(one_hour_clock.game_time_seconds, 43200.0)
			and one_hour_clock.checkpoint_index == 2
			and _checkpoint_events == [Vector3i(1, 1, 6), Vector3i(2, 1, 12)]
	)

	var day_clock: WorldClockScript = _create_clock()
	var day_credited: float = day_clock.apply_offline_progression(24.0 * 60.0 * 60.0)
	_check(
		"Twenty-four offline hours are credited without a duration cap",
		day_credited == 24.0 * 60.0 * 60.0
			and is_equal_approx(day_clock.game_time_seconds, 1036800.0)
			and day_clock.checkpoint_index == 48
	)

	var two_day_clock: WorldClockScript = _create_clock()
	var two_day_credited: float = two_day_clock.apply_offline_progression(
		48.0 * 60.0 * 60.0
	)
	_check(
		"Forty-eight offline hours are credited",
		two_day_credited == 48.0 * 60.0 * 60.0
			and is_equal_approx(two_day_clock.game_time_seconds, 2073600.0)
			and two_day_clock.checkpoint_index == 96
	)

	var capped_clock: WorldClockScript = _create_clock()
	_checkpoint_events.clear()
	capped_clock.checkpoint_reached.connect(_on_checkpoint_reached)
	var capped_credited: float = capped_clock.apply_offline_progression(
		72.0 * 60.0 * 60.0
	)
	var offline_checkpoints_chronological: bool = _are_checkpoints_chronological(
		_checkpoint_events
	)
	_check(
		"Offline time above 48 hours is capped",
		capped_credited == 48.0 * 60.0 * 60.0
			and capped_clock.game_time_seconds == two_day_clock.game_time_seconds
			and capped_clock.checkpoint_index == 96
			and _checkpoint_events.size() == 96
			and _checkpoint_events[0] == Vector3i(1, 1, 6)
			and _checkpoint_events[95] == Vector3i(96, 25, 0)
			and offline_checkpoints_chronological
	)

	var negative_clock: WorldClockScript = _create_clock()
	var negative_credited: float = negative_clock.apply_offline_progression(-3600.0)
	_check(
		"Negative offline elapsed time grants no progression",
		negative_credited == 0.0
			and negative_clock.game_time_seconds == 0.0
			and negative_clock.checkpoint_index == 0
	)

	var fast_clock: WorldClockScript = _create_clock()
	fast_clock.set_simulation_speed(4.0)
	_checkpoint_events.clear()
	fast_clock.checkpoint_reached.connect(_on_checkpoint_reached)
	var fast_offline_credited: float = fast_clock.apply_offline_progression(3600.0)
	_check(
		"Offline progression ignores the selected 4x world speed",
		fast_offline_credited == 3600.0
			and is_equal_approx(fast_clock.game_time_seconds, 43200.0)
			and fast_clock.checkpoint_index == 2
			and _checkpoint_events == [Vector3i(1, 1, 6), Vector3i(2, 1, 12)]
	)


func _test_source_aware_advancement() -> void:
	var clock: WorldClockScript = _create_clock()
	_reset_advancement_observations()
	clock.checkpoint_reached.connect(_on_checkpoint_reached)
	clock.time_advanced.connect(_on_time_advanced)
	clock.time_advanced_with_source.connect(_on_time_advanced_with_source)
	clock.set_simulation_speed(2.0)

	var active_advanced: float = clock.advance_real_time(1800.0)
	var expected_active_order: Array[String] = [
		"checkpoint",
		"checkpoint",
		"legacy",
		"source"
	]
	var active_source_event: Dictionary = {}
	if not _source_advancement_events.is_empty():
		active_source_event = _source_advancement_events[0]
	_check(
		"Active advancement emits one event with the active simulation source",
		active_advanced == 43200.0
			and _source_advancement_events.size() == 1
			and active_source_event.get("source", -1)
				== WorldClockScript.AdvancementSource.ACTIVE_SIMULATION
	)
	_check(
		"Active legacy and source-aware events agree and emit once",
		_legacy_advancement_events.size() == 1
			and is_equal_approx(
				_legacy_advancement_events[0].x,
				float(active_source_event.get("game_time_seconds", -1.0))
			)
			and is_equal_approx(
				_legacy_advancement_events[0].y,
				float(active_source_event.get("delta_game_seconds", -1.0))
			)
			and is_equal_approx(
				float(active_source_event.get("game_time_seconds", -1.0)),
				43200.0
			)
			and is_equal_approx(
				float(active_source_event.get("delta_game_seconds", -1.0)),
				43200.0
			)
	)
	_check(
		"Multiple active checkpoints are chronological and precede advancement events",
		_checkpoint_events == [Vector3i(1, 1, 6), Vector3i(2, 1, 12)]
			and _advancement_event_order == expected_active_order
	)

	_reset_advancement_observations()
	clock.set_simulation_speed(4.0)
	var offline_credited: float = clock.apply_offline_progression(3600.0)
	var expected_offline_order: Array[String] = [
		"checkpoint",
		"checkpoint",
		"legacy",
		"source"
	]
	var offline_source_event: Dictionary = {}
	if not _source_advancement_events.is_empty():
		offline_source_event = _source_advancement_events[0]
	_check(
		"Offline advancement emits one event with the offline source at normal speed",
		offline_credited == 3600.0
			and _source_advancement_events.size() == 1
			and offline_source_event.get("source", -1)
				== WorldClockScript.AdvancementSource.OFFLINE_PROGRESSION
			and is_equal_approx(
				float(offline_source_event.get("delta_game_seconds", -1.0)),
				43200.0
			)
	)
	_check(
		"Offline legacy and source-aware events agree and emit once",
		_legacy_advancement_events.size() == 1
			and is_equal_approx(
				_legacy_advancement_events[0].x,
				float(offline_source_event.get("game_time_seconds", -1.0))
			)
			and is_equal_approx(
				_legacy_advancement_events[0].y,
				float(offline_source_event.get("delta_game_seconds", -1.0))
			)
			and is_equal_approx(
				float(offline_source_event.get("game_time_seconds", -1.0)),
				86400.0
			)
	)
	_check(
		"Offline checkpoint notifications precede its aggregate events",
		_checkpoint_events == [Vector3i(3, 1, 18), Vector3i(4, 2, 0)]
			and _advancement_event_order == expected_offline_order
	)

	var capped_clock: WorldClockScript = _create_clock()
	_reset_advancement_observations()
	capped_clock.checkpoint_reached.connect(_on_checkpoint_reached)
	capped_clock.time_advanced.connect(_on_time_advanced)
	capped_clock.time_advanced_with_source.connect(
		_on_time_advanced_with_source
	)
	var capped_credit: float = capped_clock.apply_offline_progression(
		72.0 * 60.0 * 60.0
	)
	var capped_source_event: Dictionary = {}
	if not _source_advancement_events.is_empty():
		capped_source_event = _source_advancement_events[0]
	_check(
		"Capped offline source event reports exactly the credited advancement",
		capped_credit == 48.0 * 60.0 * 60.0
			and _legacy_advancement_events.size() == 1
			and _source_advancement_events.size() == 1
			and is_equal_approx(
				float(capped_source_event.get("game_time_seconds", -1.0)),
				2073600.0
			)
			and is_equal_approx(
				float(capped_source_event.get("delta_game_seconds", -1.0)),
				2073600.0
			)
			and is_equal_approx(
				_legacy_advancement_events[0].x,
				float(capped_source_event.get("game_time_seconds", -1.0))
			)
			and is_equal_approx(
				_legacy_advancement_events[0].y,
				float(capped_source_event.get("delta_game_seconds", -1.0))
			)
			and capped_source_event.get("source", -1)
				== WorldClockScript.AdvancementSource.OFFLINE_PROGRESSION
	)
	_check(
		"Capped offline checkpoints remain chronological and precede both events",
		_checkpoint_events.size() == 96
			and _are_checkpoints_chronological(_checkpoint_events)
			and _advancement_event_order.size() == 98
			and _advancement_event_order[96] == "legacy"
			and _advancement_event_order[97] == "source"
	)

	var paused_clock: WorldClockScript = _create_clock()
	_reset_advancement_observations()
	paused_clock.time_advanced.connect(_on_time_advanced)
	paused_clock.time_advanced_with_source.connect(
		_on_time_advanced_with_source
	)
	paused_clock.pause_simulation()
	var paused_result: float = paused_clock.advance_real_time(60.0)
	_check(
		"Paused active advancement emits neither legacy nor source-aware events",
		paused_result == 0.0
			and paused_clock.game_time_seconds == 0.0
			and _legacy_advancement_events.is_empty()
			and _source_advancement_events.is_empty()
	)
	paused_clock.resume_simulation()


func _test_pause_and_combat() -> void:
	var clock: WorldClockScript = _create_clock(true)

	var mover: Combatant = _create_combatant(
		&"world_clock_mover",
		Combatant.Faction.ALLY,
		Vector2(0.0, 128.0)
	)
	mover.move_to(Vector2(1000.0, 128.0))
	await get_tree().physics_frame
	var position_at_normal_speed: Vector2 = mover.global_position
	for _frame in range(4):
		await get_tree().physics_frame
	var displacement_at_normal_world_speed: Vector2 = (
		mover.global_position - position_at_normal_speed
	)
	var position_at_fast_speed: Vector2 = mover.global_position
	clock.set_simulation_speed(4.0)
	for _frame in range(4):
		await get_tree().physics_frame
	var displacement_at_fast_world_speed: Vector2 = (
		mover.global_position - position_at_fast_speed
	)
	_check(
		"World speed does not accelerate Combatant movement",
		displacement_at_normal_world_speed.is_equal_approx(
			displacement_at_fast_world_speed
		)
	)

	var ally: Combatant = _create_combatant(
		&"world_clock_ally",
		Combatant.Faction.ALLY,
		Vector2(0.0, 0.0)
	)
	var enemy: Combatant = _create_combatant(
		&"world_clock_enemy",
		Combatant.Faction.ENEMY,
		Vector2(32.0, 0.0)
	)
	ally.attack_range = 64.0
	ally.attack_damage = 1
	enemy.attack_damage = 1

	var ai: CombatAIScript = CombatAIScript.new()
	ai.process_mode = Node.PROCESS_MODE_PAUSABLE
	ai.attack_cooldown_seconds = 0.1
	add_child(ai)
	ai.set_controller(ally)
	ai.set_combatants([ally, enemy])
	ai.start_pursuit()
	var enemy_health_after_initial_attack: int = enemy.current_health
	for _frame in range(3):
		await get_tree().physics_frame
	_check(
		"World speed does not accelerate CombatAI cooldowns",
		enemy.current_health == enemy_health_after_initial_attack
	)

	var checkpoint_count_before_pause: int = clock.checkpoint_index
	var position_before_pause: Vector2 = mover.global_position
	clock.pause_simulation()
	var paused_world_time: float = clock.game_time_seconds
	var paused_advance: float = clock.advance_real_time(3600.0)
	var paused_offline_advance: float = clock.apply_offline_progression(3600.0)
	for _frame in range(8):
		await get_tree().physics_frame

	_check(
		"Global pause stops WorldClock accumulation and checkpoint processing",
		get_tree().paused
			and clock.is_simulation_paused()
			and paused_advance == 0.0
			and paused_offline_advance == 0.0
			and clock.game_time_seconds == paused_world_time
			and clock.checkpoint_index == checkpoint_count_before_pause
	)
	_check(
		"Global pause freezes Combatant movement and CombatAI cooldown decisions",
		mover.global_position == position_before_pause
			and enemy.current_health == enemy_health_after_initial_attack
	)

	clock.set_process(false)
	clock.resume_simulation()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(
		"Resume preserves selected speed and continues combat simulation",
		not get_tree().paused
			and not clock.is_simulation_paused()
			and clock.simulation_speed == 4.0
			and mover.global_position != position_before_pause
	)
	var world_time_before_resume_step: float = clock.game_time_seconds
	clock.advance_real_time(1.0)
	_check(
		"Resume continues world time using the preserved speed",
		is_equal_approx(clock.game_time_seconds - world_time_before_resume_step, 48.0)
			and world_time_before_resume_step >= paused_world_time
	)

	mover.queue_free()
	ally.queue_free()
	enemy.queue_free()
	ai.queue_free()


func _test_offline_does_not_advance_combat() -> void:
	var clock: WorldClockScript = _create_clock()
	clock.set_simulation_speed(4.0)
	var mover: Combatant = _create_combatant(
		&"offline_combat_mover",
		Combatant.Faction.ALLY,
		Vector2(0.0, 256.0)
	)
	mover.move_to(Vector2(1000.0, 256.0))
	await get_tree().physics_frame
	var position_before_offline_credit: Vector2 = mover.global_position
	var credited_seconds: float = clock.apply_offline_progression(3600.0)
	_check(
		"Applying offline world time does not advance combat movement",
		credited_seconds == 3600.0
			and mover.global_position == position_before_offline_credit
			and clock.simulation_speed == 4.0
	)
	mover.queue_free()


func _create_clock(run_process: bool = false) -> WorldClockScript:
	var clock: WorldClockScript = WorldClockScript.new()
	add_child(clock)
	if not run_process:
		clock.set_process(false)
	return clock


func _create_combatant(
	combatant_id: StringName,
	faction: Combatant.Faction,
	spawn_position: Vector2
) -> CombatantScript:
	var definition: CharacterDefinitionResource = CharacterDefinitionResource.new()
	definition.character_id = combatant_id
	definition.character_name = String(combatant_id)
	definition.progression = CharacterProgressionResource.new()

	var combatant: CombatantScript = CombatantScript.new()
	combatant.process_mode = Node.PROCESS_MODE_PAUSABLE
	combatant.combatant_id = combatant_id
	combatant.faction = faction
	combatant.position = spawn_position
	combatant.movement_speed = 240.0
	combatant.set_character_state(CharacterStateScript.new(definition))
	add_child(combatant)
	return combatant


func _on_checkpoint_reached(
	checkpoint: int,
	day: int,
	hour: int
) -> void:
	_checkpoint_events.append(Vector3i(checkpoint, day, hour))
	_advancement_event_order.append("checkpoint")


func _on_time_advanced(game_time_seconds: float, delta_game_seconds: float) -> void:
	_legacy_advancement_events.append(
		Vector2(game_time_seconds, delta_game_seconds)
	)
	_advancement_event_order.append("legacy")


func _on_time_advanced_with_source(
	game_time_seconds: float,
	delta_game_seconds: float,
	source: int
) -> void:
	_source_advancement_events.append({
		"game_time_seconds": game_time_seconds,
		"delta_game_seconds": delta_game_seconds,
		"source": source,
	})
	_advancement_event_order.append("source")


func _reset_advancement_observations() -> void:
	_checkpoint_events.clear()
	_legacy_advancement_events.clear()
	_source_advancement_events.clear()
	_advancement_event_order.clear()


func _are_checkpoints_chronological(events: Array[Vector3i]) -> bool:
	for event_index in range(events.size()):
		var expected_checkpoint: int = event_index + 1
		var expected_day: int = floori(float(expected_checkpoint) / 4.0) + 1
		var expected_hour: int = (expected_checkpoint % 4) * 6
		if events[event_index] != Vector3i(
			expected_checkpoint,
			expected_day,
			expected_hour
		):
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
	if get_tree().paused:
		get_tree().paused = false
	print("RESULT | %d/%d checks passed" % [_checks_passed, _checks_run])
