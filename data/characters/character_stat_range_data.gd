extends Resource
class_name CharacterStatRangeData

@export_range(1, 1000000, 1) var min_health: int = 1
@export_range(1, 1000000, 1) var max_health: int = 1
@export_range(0, 1000000, 1) var min_attack: int = 0
@export_range(0, 1000000, 1) var max_attack: int = 0
@export_range(0, 1000000, 1) var min_defense: int = 0
@export_range(0, 1000000, 1) var max_defense: int = 0
@export_range(0, 1000000, 1) var min_speed: int = 0
@export_range(0, 1000000, 1) var max_speed: int = 0
@export_range(0, 1000000, 1) var min_stamina: int = 0
@export_range(0, 1000000, 1) var max_stamina: int = 0
@export_range(0, 1000000, 1) var min_mana: int = 0
@export_range(0, 1000000, 1) var max_mana: int = 0


func validate_ranges() -> PackedStringArray:
	var errors: PackedStringArray = []
	_append_range_errors(errors, "Health", min_health, max_health, 1)
	_append_range_errors(errors, "Attack", min_attack, max_attack, 0)
	_append_range_errors(errors, "Defense", min_defense, max_defense, 0)
	_append_range_errors(errors, "Speed", min_speed, max_speed, 0)
	_append_range_errors(errors, "Stamina", min_stamina, max_stamina, 0)
	_append_range_errors(errors, "Mana", min_mana, max_mana, 0)
	return errors


func _append_range_errors(
	errors: PackedStringArray,
	attribute_name: String,
	minimum: int,
	maximum: int,
	lowest_allowed: int
) -> void:
	if minimum < lowest_allowed:
		errors.append("%s minimum must be at least %d." % [attribute_name, lowest_allowed])
	if maximum < minimum:
		errors.append("%s maximum must not be lower than its minimum." % attribute_name)
