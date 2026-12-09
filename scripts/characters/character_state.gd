extends RefCounted
class_name CharacterState

const CharacterDefinitionResource = preload("res://data/characters/character_definition.gd")
const CharacterProgressionResource = preload("res://data/characters/character_progression_data.gd")
const CharacterStatRangeResource = preload("res://data/characters/character_stat_range_data.gd")

signal health_changed(current_health: int, max_health: int)

var definition: CharacterDefinitionResource

var _character_id: StringName = &""
var _character_id_locked: bool = false
var character_id: StringName:
	get:
		return _character_id
	set(value):
		if _character_id_locked:
			if value != _character_id:
				push_warning("Character ID cannot be changed after initialization.")
			return
		_character_id = value
var character_name: String
var rarity: int
var level: int
var experience: int = 0
var is_initialized: bool = false
var base_max_health: int = 0
var base_attack: int = 0
var base_defense: int = 0
var base_speed: int = 0
var base_max_stamina: int = 0
var base_max_mana: int = 0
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
var _max_stamina: int = 0
var max_stamina: int:
	get:
		return _max_stamina
var _max_mana: int = 0
var max_mana: int:
	get:
		return _max_mana
var _current_health: int = 0
var current_health: int:
	get:
		return _current_health
var _current_stamina: int = 0
var current_stamina: int:
	get:
		return _current_stamina
var _current_mana: int = 0
var current_mana: int:
	get:
		return _current_mana
var _is_alive: bool = false
var is_alive: bool:
	get:
		return _is_alive
var _permanently_dead: bool = false
var permanently_dead: bool:
	get:
		return _permanently_dead
var skill_proficiency: Dictionary[StringName, int] = {}
var learned_skill_ids: Array[StringName] = []


func _init(
	character_definition: CharacterDefinitionResource,
	random_generator: RandomNumberGenerator = null
) -> void:
	if character_definition == null:
		push_error("CharacterState requires a CharacterDefinition.")
		return
	if character_definition.progression == null:
		push_error("CharacterDefinition requires progression data.")
		return
	if character_definition.stat_ranges != null:
		var range_errors: PackedStringArray = character_definition.stat_ranges.validate_ranges()
		if not range_errors.is_empty():
			push_error(
				"CharacterDefinition has invalid stat ranges: %s" % ", ".join(range_errors)
			)
			return

	definition = character_definition
	character_id = definition.character_id
	character_name = definition.character_name
	rarity = definition.rarity
	level = definition.starting_level
	skill_proficiency = {}
	learned_skill_ids = []

	var levels_above_start: int = maxi(level - 1, 0)
	if definition.stat_ranges == null:
		base_max_health = definition.base_max_health
		base_attack = definition.base_attack
		base_defense = definition.base_defense
		base_speed = definition.base_speed
	else:
		var rng: RandomNumberGenerator = random_generator
		if rng == null:
			rng = RandomNumberGenerator.new()
			rng.randomize()
		var stat_ranges: CharacterStatRangeResource = definition.stat_ranges
		base_max_health = rng.randi_range(stat_ranges.min_health, stat_ranges.max_health)
		base_attack = rng.randi_range(stat_ranges.min_attack, stat_ranges.max_attack)
		base_defense = rng.randi_range(stat_ranges.min_defense, stat_ranges.max_defense)
		base_speed = rng.randi_range(stat_ranges.min_speed, stat_ranges.max_speed)
		base_max_stamina = rng.randi_range(stat_ranges.min_stamina, stat_ranges.max_stamina)
		base_max_mana = rng.randi_range(stat_ranges.min_mana, stat_ranges.max_mana)

	_max_health = (
		base_max_health
		+ definition.progression.max_health_growth * levels_above_start
	)
	_current_health = _max_health
	attack = base_attack + definition.progression.attack_growth * levels_above_start
	defense = base_defense + definition.progression.defense_growth * levels_above_start
	speed = base_speed + definition.progression.speed_growth * levels_above_start
	if base_max_stamina > 0:
		_max_stamina = (
			base_max_stamina + definition.progression.max_stamina_growth * levels_above_start
		)
	_current_stamina = _max_stamina
	if base_max_mana > 0:
		_max_mana = base_max_mana + definition.progression.max_mana_growth * levels_above_start
	_current_mana = _max_mana
	_is_alive = true
	_character_id_locked = true
	is_initialized = true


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


func consume_stamina(amount: int) -> bool:
	if amount <= 0:
		push_warning("Stamina consumption amount must be greater than zero.")
		return false
	if _max_stamina <= 0 or _current_stamina < amount:
		return false

	_current_stamina -= amount
	return true


func consume_mana(amount: int) -> bool:
	if amount <= 0:
		push_warning("Mana consumption amount must be greater than zero.")
		return false
	if _max_mana <= 0 or _current_mana < amount:
		return false

	_current_mana -= amount
	return true


func learn_skill(skill_id: StringName) -> bool:
	if not _is_valid_skill_id(skill_id):
		push_warning("Skill ID must not be empty.")
		return false
	if learned_skill_ids.has(skill_id):
		return false

	learned_skill_ids.append(skill_id)
	return true


func has_learned_skill(skill_id: StringName) -> bool:
	return _is_valid_skill_id(skill_id) and learned_skill_ids.has(skill_id)


func forget_skill(skill_id: StringName) -> bool:
	if not _is_valid_skill_id(skill_id):
		push_warning("Skill ID must not be empty.")
		return false
	var skill_index: int = learned_skill_ids.find(skill_id)
	if skill_index < 0:
		return false

	learned_skill_ids.remove_at(skill_index)
	return true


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
	if base_max_stamina > 0:
		_max_stamina = maxi(_max_stamina + progression.max_stamina_growth, 0)
		_current_stamina = clampi(
			_current_stamina + progression.max_stamina_growth,
			0,
			_max_stamina
		)
	else:
		_max_stamina = 0
		_current_stamina = 0
	if base_max_mana > 0:
		_max_mana = maxi(_max_mana + progression.max_mana_growth, 0)
		_current_mana = clampi(
			_current_mana + progression.max_mana_growth,
			0,
			_max_mana
		)
	else:
		_max_mana = 0
		_current_mana = 0
	_emit_health_changed_if_needed(previous_current_health, previous_max_health)


func _is_valid_skill_id(skill_id: StringName) -> bool:
	return not String(skill_id).strip_edges().is_empty()


func _emit_health_changed_if_needed(
	previous_current_health: int,
	previous_max_health: int
) -> void:
	if previous_current_health == _current_health and previous_max_health == _max_health:
		return

	health_changed.emit(current_health, max_health)
