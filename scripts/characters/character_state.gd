extends RefCounted
class_name CharacterState

const CharacterDefinitionResource = preload("res://data/characters/character_definition.gd")
const CharacterProgressionResource = preload("res://data/characters/character_progression_data.gd")

signal health_changed(current_health: int, max_health: int)

var definition: CharacterDefinitionResource

var character_id: StringName
var character_name: String
var rarity: int
var level: int
var experience: int = 0
var _max_health: int = 0
var max_health: int:
	get:
		return _max_health
	set(value):
		var previous_current_health: int = _current_health
		var previous_max_health: int = _max_health
		_max_health = value
		_current_health = mini(_current_health, _max_health)
		_emit_health_changed_if_needed(previous_current_health, previous_max_health)
var attack: int
var defense: int
var speed: int
var _current_health: int = 0
var current_health: int:
	get:
		return _current_health
var _is_alive: bool = true
var is_alive: bool:
	get:
		return _is_alive
var _permanently_dead: bool = false
var permanently_dead: bool:
	get:
		return _permanently_dead
var skill_proficiency: Dictionary[StringName, int] = {}


func _init(character_definition: CharacterDefinitionResource) -> void:
	if character_definition == null:
		push_error("CharacterState requires a CharacterDefinition.")
		return
	if character_definition.progression == null:
		push_error("CharacterDefinition requires progression data.")
		return

	definition = character_definition
	character_id = definition.character_id
	character_name = definition.character_name
	rarity = definition.rarity
	level = definition.starting_level

	var levels_above_start: int = maxi(level - 1, 0)
	_max_health = (
		definition.base_max_health
		+ definition.progression.max_health_growth * levels_above_start
	)
	_current_health = _max_health
	attack = definition.base_attack + definition.progression.attack_growth * levels_above_start
	defense = definition.base_defense + definition.progression.defense_growth * levels_above_start
	speed = definition.base_speed + definition.progression.speed_growth * levels_above_start


func apply_damage(amount: int) -> void:
	if amount <= 0:
		push_warning("Damage amount must be greater than zero.")
		return
	if _permanently_dead or not _is_alive:
		return

	var previous_current_health: int = _current_health
	_current_health = maxi(current_health - amount, 0)
	if current_health == 0:
		_is_alive = false
		_permanently_dead = true
	_emit_health_changed_if_needed(previous_current_health, _max_health)


func heal(amount: int) -> void:
	if amount <= 0:
		push_warning("Healing amount must be greater than zero.")
		return
	if _permanently_dead or not _is_alive:
		return

	var previous_current_health: int = _current_health
	_current_health = mini(current_health + amount, max_health)
	_emit_health_changed_if_needed(previous_current_health, _max_health)


func gain_experience(amount: int) -> int:
	if amount <= 0:
		push_warning("Experience amount must be greater than zero.")
		return 0
	if _permanently_dead or not _is_alive or level >= definition.progression.max_level:
		return 0

	experience += amount
	var levels_gained: int = 0
	while level < definition.progression.max_level:
		var required_experience: int = definition.progression.experience_required_for_level(level)
		if experience < required_experience:
			break

		experience -= required_experience
		level += 1
		_apply_level_growth()
		levels_gained += 1

	return levels_gained


func record_skill_use(skill_id: StringName, uses: int = 1) -> int:
	if String(skill_id).is_empty():
		push_warning("Skill ID must not be empty.")
		return 0
	if uses <= 0:
		push_warning("Skill uses must be greater than zero.")
		return get_skill_proficiency(skill_id)
	if _permanently_dead or not _is_alive:
		return get_skill_proficiency(skill_id)

	var progression: CharacterProgressionResource = definition.progression
	var current_proficiency: int = get_skill_proficiency(skill_id)
	var gained_proficiency: int = uses * progression.skill_proficiency_per_use
	var updated_proficiency: int = mini(
		current_proficiency + gained_proficiency,
		progression.max_skill_proficiency
	)
	skill_proficiency[skill_id] = updated_proficiency
	return updated_proficiency


func get_skill_proficiency(skill_id: StringName) -> int:
	return skill_proficiency.get(skill_id, 0)


func mark_permanently_dead() -> void:
	var previous_current_health: int = _current_health
	_current_health = 0
	_is_alive = false
	_permanently_dead = true
	_emit_health_changed_if_needed(previous_current_health, _max_health)


func _apply_level_growth() -> void:
	var progression: CharacterProgressionResource = definition.progression
	var previous_current_health: int = _current_health
	var previous_max_health: int = _max_health
	_max_health += progression.max_health_growth
	_current_health += progression.max_health_growth
	attack += progression.attack_growth
	defense += progression.defense_growth
	speed += progression.speed_growth
	_emit_health_changed_if_needed(previous_current_health, previous_max_health)


func _emit_health_changed_if_needed(
	previous_current_health: int,
	previous_max_health: int
) -> void:
	if previous_current_health == _current_health and previous_max_health == _max_health:
		return

	health_changed.emit(current_health, max_health)
