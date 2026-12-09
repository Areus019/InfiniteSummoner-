extends Node
class_name CombatAI

const PURSUIT_EVALUATION_INTERVAL: float = 0.1
const DESTINATION_UPDATE_THRESHOLD: float = 0.5

@export_range(0.0, 60.0, 0.05) var attack_cooldown_seconds: float = 1.0

var _controller: Combatant
var _combatants: Array = []
var _pursuit_active: bool = false
var _hold_position_active: bool = false
var _pursuit_elapsed: float = 0.0
var _attack_cooldown_remaining: float = 0.0
var _current_target: Combatant
var _focused_target: Combatant
var _has_focused_target: bool = false
var _last_commanded_destination: Vector2
var _has_commanded_destination: bool = false
var _has_issued_movement: bool = false

var is_pursuing: bool:
	get:
		return _pursuit_active

var is_holding_position: bool:
	get:
		return _hold_position_active


func _init() -> void:
	set_physics_process(false)


func set_controller(combatant: Combatant) -> void:
	if _controller == combatant:
		return

	if _pursuit_active:
		_stop_controller_movement()
	_clear_focused_target_state()
	_hold_position_active = false
	_controller = combatant
	if _pursuit_active:
		if is_instance_valid(_controller) and _controller.is_alive():
			_update_pursuit()
		else:
			stop_pursuit()


func set_combatants(combatants: Array) -> void:
	_combatants = combatants.duplicate()
	if _has_focused_target:
		if (
			not is_instance_valid(_focused_target)
			or not _is_valid_focused_target(_focused_target)
		):
			_clear_focused_target_state()
	if _pursuit_active:
		_update_pursuit()


func set_focused_target(target: Variant) -> bool:
	if typeof(target) != TYPE_OBJECT or not is_instance_valid(target):
		return false
	if not (target is Combatant):
		return false

	var combatant_target: Combatant = target as Combatant
	if not _is_valid_focused_target(combatant_target):
		return false
	_hold_position_active = false
	if (
		_has_focused_target
		and is_instance_valid(_focused_target)
		and _focused_target == combatant_target
	):
		return true

	_focused_target = combatant_target
	_has_focused_target = true
	if _pursuit_active:
		_update_pursuit()
	return true


func hold_position() -> bool:
	if not is_instance_valid(_controller) or not _controller.is_alive():
		return false

	_hold_position_active = true
	_clear_focused_target_state()
	_stop_controller_movement(true)
	if _pursuit_active:
		_update_pursuit()
	return true


func clear_tactical_command() -> void:
	if not _has_focused_target and not _hold_position_active:
		return

	_hold_position_active = false
	_clear_focused_target_state()
	if _pursuit_active:
		_update_pursuit()


func clear_focused_target() -> void:
	clear_tactical_command()


func select_target() -> Combatant:
	if not is_instance_valid(_controller) or not _controller.is_alive():
		_clear_focused_target_state()
		return null
	if _has_focused_target:
		if (
			is_instance_valid(_focused_target)
			and _is_valid_focused_target(_focused_target)
		):
			return _focused_target
		_clear_focused_target_state()

	var nearest_target: Combatant
	var nearest_distance_squared: float = INF
	for candidate in _combatants:
		if typeof(candidate) != TYPE_OBJECT:
			continue
		if not is_instance_valid(candidate):
			continue
		if not (candidate is Combatant):
			continue

		var opponent: Combatant = candidate as Combatant
		if (
			opponent == _controller
			or opponent.faction == _controller.faction
			or not opponent.is_alive()
		):
			continue

		var distance_squared: float = _controller.global_position.distance_squared_to(
			opponent.global_position
		)
		if distance_squared < nearest_distance_squared:
			nearest_target = opponent
			nearest_distance_squared = distance_squared

	return nearest_target


func start_pursuit() -> void:
	if _pursuit_active:
		return
	if not is_instance_valid(_controller) or not _controller.is_alive():
		return

	_pursuit_active = true
	_pursuit_elapsed = 0.0
	set_physics_process(true)
	_update_pursuit()


func stop_pursuit() -> void:
	_pursuit_active = false
	_pursuit_elapsed = 0.0
	set_physics_process(false)
	_stop_controller_movement()


func _physics_process(delta: float) -> void:
	if not _pursuit_active:
		return

	_attack_cooldown_remaining = maxf(_attack_cooldown_remaining - delta, 0.0)
	_pursuit_elapsed += delta
	if _pursuit_elapsed < PURSUIT_EVALUATION_INTERVAL:
		return

	_pursuit_elapsed = 0.0
	_update_pursuit()


func _update_pursuit() -> void:
	if not _pursuit_active:
		return
	if not is_instance_valid(_controller) or not _controller.is_alive():
		_clear_focused_target_state()
		stop_pursuit()
		return

	var target: Combatant = select_target()
	if target == null:
		_stop_controller_movement(true)
		return

	var target_position: Vector2 = target.global_position
	if (
		_controller.attack_range > 0.0
		and _controller.global_position.distance_squared_to(target_position)
			<= _controller.attack_range * _controller.attack_range
	):
		if _has_issued_movement or _controller.velocity != Vector2.ZERO:
			_controller.stop_movement()
		_has_issued_movement = false
		_has_commanded_destination = false
		_current_target = target
		if _attack_cooldown_remaining <= 0.0 and _controller.can_attack(target):
			if _controller.attack(target):
				_attack_cooldown_remaining = maxf(attack_cooldown_seconds, 0.0)
				if not is_instance_valid(target) or not target.is_alive():
					_current_target = null
					_last_commanded_destination = Vector2.ZERO
					_has_commanded_destination = false
					_has_issued_movement = false
		return

	if _hold_position_active:
		_stop_controller_movement(_controller.velocity != Vector2.ZERO)
		return

	var target_changed: bool = (
		not is_instance_valid(_current_target) or target != _current_target
	)
	var destination_changed: bool = (
		not _has_commanded_destination
		or target_position.distance_to(_last_commanded_destination)
			> DESTINATION_UPDATE_THRESHOLD
	)
	if target_changed or destination_changed:
		_controller.move_to(target_position)
		_current_target = target
		_last_commanded_destination = target_position
		_has_commanded_destination = true
		_has_issued_movement = true


func _stop_controller_movement(force: bool = false) -> void:
	if (force or _has_issued_movement) and is_instance_valid(_controller):
		_controller.stop_movement()

	_current_target = null
	_has_commanded_destination = false
	_has_issued_movement = false


func _is_valid_focused_target(target: Combatant) -> bool:
	if not is_instance_valid(_controller) or not _controller.is_alive():
		return false
	if not is_instance_valid(target) or not target.is_inside_tree():
		return false
	return (
		target != _controller
		and target.faction != _controller.faction
		and target.is_alive()
		and _combatants.has(target)
	)


func _clear_focused_target_state() -> void:
	_focused_target = null
	_has_focused_target = false
