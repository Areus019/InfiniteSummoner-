extends CharacterBody2D
class_name Combatant

const CharacterStateResource = preload("res://scripts/characters/character_state.gd")

signal movement_started(destination: Vector2)
signal movement_stopped
signal destination_reached
signal combat_state_changed(alive: bool, permanently_dead: bool)
signal attack_performed(target: Combatant, damage: int)
signal health_changed(current_health: int, max_health: int)

enum Faction { ALLY, ENEMY }

@export var combatant_id: StringName = &""
@export var display_name: String = ""
@export var faction: Faction = Faction.ALLY
@export_range(0.0, 10000.0, 0.1) var movement_speed: float = 100.0
@export_range(0.0, 10000.0, 0.1) var attack_range: float = 32.0
@export_range(0, 1000000, 1) var attack_damage: int = 10

var _character_state: CharacterStateResource
var _move_target: Vector2
var _has_move_target: bool = false
var _observed_alive: bool = false
var _observed_permanently_dead: bool = false

var current_health: int:
	get:
		return _character_state.current_health if is_instance_valid(_character_state) else 0

var max_health: int:
	get:
		return _character_state.max_health if is_instance_valid(_character_state) else 0


func set_character_state(state: CharacterStateResource) -> void:
	if not is_instance_valid(state):
		push_error("Combatant requires a CharacterState.")
		return

	if is_instance_valid(_character_state):
		if _character_state == state:
			_sync_character_state()
			return
		_disconnect_character_state()

	_character_state = state
	if not _character_state.health_changed.is_connected(_on_character_state_health_changed):
		_character_state.health_changed.connect(_on_character_state_health_changed)
	health_changed.emit(current_health, max_health)
	_sync_character_state()


func is_alive() -> bool:
	return _character_state != null and _character_state.is_alive


func is_defeated() -> bool:
	return _character_state != null and not _character_state.is_alive


func can_attack(target: Combatant) -> bool:
	if not is_instance_valid(_character_state) or not is_alive():
		return false
	if not is_instance_valid(target) or target == self:
		return false
	if faction == target.faction or not target.is_alive():
		return false
	if attack_range <= 0.0 or attack_damage <= 0:
		return false

	return global_position.distance_squared_to(target.global_position) <= attack_range * attack_range


func attack(target: Combatant) -> bool:
	if not can_attack(target) or not target.receive_damage(attack_damage):
		return false

	attack_performed.emit(target, attack_damage)
	return true


func receive_damage(amount: int) -> bool:
	if (
		not is_instance_valid(_character_state)
		or not _character_state.is_alive
		or amount <= 0
	):
		return false

	_character_state.apply_damage(amount)
	return true


func move_to(world_position: Vector2) -> void:
	if not is_alive():
		stop_movement()
		return

	_move_target = world_position
	if global_position.distance_to(_move_target) <= 0.5:
		stop_movement()
		destination_reached.emit()
		return

	var was_moving: bool = _has_move_target
	_has_move_target = true
	if not was_moving:
		movement_started.emit(_move_target)


func stop_movement() -> void:
	var was_moving: bool = _has_move_target
	_has_move_target = false
	velocity = Vector2.ZERO
	if was_moving:
		movement_stopped.emit()


func _physics_process(delta: float) -> void:
	_sync_character_state()
	if not is_alive():
		stop_movement()
		return
	if not _has_move_target:
		velocity = Vector2.ZERO
		return
	if movement_speed <= 0.0 or delta <= 0.0:
		stop_movement()
		return

	var offset: Vector2 = _move_target - global_position
	var distance: float = offset.length()
	if distance <= 0.5:
		_finish_movement()
		return

	velocity = offset / distance * minf(movement_speed, distance / delta)
	move_and_slide()
	if global_position.distance_to(_move_target) <= 0.5:
		_finish_movement()


func _finish_movement() -> void:
	var was_moving: bool = _has_move_target
	_has_move_target = false
	velocity = Vector2.ZERO
	if was_moving:
		movement_stopped.emit()
	destination_reached.emit()


func _disconnect_character_state() -> void:
	if (
		is_instance_valid(_character_state)
		and _character_state.health_changed.is_connected(_on_character_state_health_changed)
	):
		_character_state.health_changed.disconnect(_on_character_state_health_changed)


func _on_character_state_health_changed(
	updated_current_health: int,
	updated_max_health: int
) -> void:
	health_changed.emit(updated_current_health, updated_max_health)


func _sync_character_state() -> void:
	var alive: bool = is_alive()
	var permanently_dead: bool = (
		_character_state != null and _character_state.permanently_dead
	)
	if alive == _observed_alive and permanently_dead == _observed_permanently_dead:
		return

	_observed_alive = alive
	_observed_permanently_dead = permanently_dead
	if not alive:
		stop_movement()
	combat_state_changed.emit(alive, permanently_dead)
