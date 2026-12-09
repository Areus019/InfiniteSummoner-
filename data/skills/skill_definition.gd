extends Resource
class_name SkillDefinition

enum SkillCategory { ACTIVE, PASSIVE, TOGGLE }
enum ResourceType { NONE, STAMINA, MANA }
enum TargetingType { SELF, ALLY, ENEMY, AREA }

@export var skill_id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var category: SkillCategory = SkillCategory.ACTIVE
@export var cooldown_duration: float = 0.0
@export var resource_type: ResourceType = ResourceType.NONE
@export var resource_cost: int = 0
@export var targeting_type: TargetingType = TargetingType.SELF
@export var icon: Texture2D


func validate_definition() -> PackedStringArray:
	var errors: PackedStringArray = []
	if String(skill_id).strip_edges().is_empty():
		errors.append("Skill ID must not be empty.")
	if display_name.strip_edges().is_empty():
		errors.append("Skill display name must not be empty.")
	if cooldown_duration < 0.0:
		errors.append("Skill cooldown duration must not be negative.")
	if resource_cost < 0:
		errors.append("Skill resource cost must not be negative.")
	if not _is_enum_value_valid(int(category), int(SkillCategory.TOGGLE)):
		errors.append("Skill category is invalid.")
	if not _is_enum_value_valid(int(resource_type), int(ResourceType.MANA)):
		errors.append("Skill resource type is invalid.")
	if not _is_enum_value_valid(int(targeting_type), int(TargetingType.AREA)):
		errors.append("Skill targeting type is invalid.")
	return errors


func _is_enum_value_valid(value: int, maximum: int) -> bool:
	return value >= 0 and value <= maximum
