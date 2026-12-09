extends Control

const CharacterStateResource = preload("res://scripts/characters/character_state.gd")
const CharacterDefinitionResource = preload("res://data/characters/character_definition.gd")
const SkillDefinitionResource = preload("res://data/skills/skill_definition.gd")
const ExampleDefinition: CharacterDefinitionResource = preload(
	"res://data/characters/foundation_example.tres"
)

@onready var _results: VBoxContainer = %Results
@onready var _summary: Label = %Summary


var _checks_run: int = 0
var _checks_passed: int = 0


func _ready() -> void:
	_run_assertions()


func _run_assertions() -> void:
	_check("Example character resource loads", ExampleDefinition != null)
	if ExampleDefinition == null:
		_finish()
		return
	_check("Progression resource is assigned", ExampleDefinition.progression != null)
	if ExampleDefinition.progression == null:
		_finish()
		return

	var character: CharacterStateResource = CharacterStateResource.new(ExampleDefinition)
	_check(
		"Character identity and rarity load from the definition",
		character.character_id == &"foundation_example"
			and character.character_name == "Foundation Example"
			and character.rarity == 3
			and character.level == 1
	)
	_check(
		"Character starts at full health",
		character.current_health == 100 and character.max_health == 100
	)

	character.apply_damage(30)
	_check(
		"Damage lowers health and leaves the character alive",
		character.current_health == 70 and character.is_alive
	)
	character.heal(15)
	_check("Healing restores health", character.current_health == 85)
	character.heal(100)
	_check("Healing is capped at maximum health", character.current_health == 100)
	character.apply_damage(15)

	var levels_gained_before_threshold: int = character.gain_experience(99)
	_check(
		"Experience accumulates below the first threshold",
		levels_gained_before_threshold == 0 and character.experience == 99 and character.level == 1
	)
	var levels_gained: int = character.gain_experience(151)
	_check(
		"Accumulated experience crosses multiple data-driven thresholds",
		levels_gained == 2 and character.level == 3 and character.experience == 0
	)
	_check(
		"Level-ups apply configured health growth",
		character.max_health == 140 and character.current_health == 125
	)
	_check(
		"Level-ups apply configured attack, defense, and speed growth",
		character.attack == 26 and character.defense == 14 and character.speed == 10
	)

	var proficiency: int = character.record_skill_use(&"guard", 2)
	_check("Skill proficiency increases per configured use", proficiency == 10)
	proficiency = character.record_skill_use(&"guard", 100)
	_check(
		"Skill proficiency is capped by progression data",
		proficiency == ExampleDefinition.progression.max_skill_proficiency
	)

	character.apply_damage(1000)
	_check(
		"Lethal damage automatically records permanent death",
		character.permanently_dead and not character.is_alive and character.current_health == 0
	)
	var dead_character_level: int = character.level
	var dead_character_experience: int = character.experience
	var dead_character_proficiency: int = character.get_skill_proficiency(&"guard")
	character.heal(50)
	character.apply_damage(1)
	var experience_gained_after_death: int = character.gain_experience(10)
	var proficiency_after_death: int = character.record_skill_use(&"guard")
	_check(
		"Ordinary healing, damage, and progression cannot modify permanent death",
		character.permanently_dead
			and not character.is_alive
			and character.current_health == 0
			and character.level == dead_character_level
			and character.experience == dead_character_experience
			and character.get_skill_proficiency(&"guard") == dead_character_proficiency
			and experience_gained_after_death == 0
			and proficiency_after_death == dead_character_proficiency
	)

	_run_skill_definition_tests()
	_finish()


func _run_skill_definition_tests() -> void:
	var active_skill: SkillDefinitionResource = _create_valid_skill_definition(
		&"foundation_active_skill",
		"Active Skill"
	)
	active_skill.description = "A directly activated skill."
	active_skill.category = SkillDefinitionResource.SkillCategory.ACTIVE
	active_skill.cooldown_duration = 2.5
	active_skill.resource_type = SkillDefinitionResource.ResourceType.MANA
	active_skill.resource_cost = 20
	active_skill.targeting_type = SkillDefinitionResource.TargetingType.ENEMY
	_check(
		"Active skill definition stores its static data and validates",
		active_skill.category == SkillDefinitionResource.SkillCategory.ACTIVE
			and active_skill.skill_id == &"foundation_active_skill"
			and active_skill.display_name == "Active Skill"
			and active_skill.description == "A directly activated skill."
			and active_skill.cooldown_duration == 2.5
			and active_skill.resource_type == SkillDefinitionResource.ResourceType.MANA
			and active_skill.resource_cost == 20
			and active_skill.targeting_type == SkillDefinitionResource.TargetingType.ENEMY
			and active_skill.validate_definition().is_empty()
	)

	var passive_skill: SkillDefinitionResource = _create_valid_skill_definition(
		&"foundation_passive_skill",
		"Passive Skill"
	)
	passive_skill.category = SkillDefinitionResource.SkillCategory.PASSIVE
	passive_skill.resource_type = SkillDefinitionResource.ResourceType.NONE
	passive_skill.targeting_type = SkillDefinitionResource.TargetingType.SELF
	_check(
		"Passive skill definition supports no resource cost and self targeting",
		passive_skill.category == SkillDefinitionResource.SkillCategory.PASSIVE
			and passive_skill.resource_type == SkillDefinitionResource.ResourceType.NONE
			and passive_skill.resource_cost == 0
			and passive_skill.targeting_type == SkillDefinitionResource.TargetingType.SELF
			and passive_skill.validate_definition().is_empty()
	)

	var toggle_skill: SkillDefinitionResource = _create_valid_skill_definition(
		&"foundation_toggle_skill",
		"Toggle Skill"
	)
	toggle_skill.category = SkillDefinitionResource.SkillCategory.TOGGLE
	toggle_skill.resource_type = SkillDefinitionResource.ResourceType.STAMINA
	toggle_skill.resource_cost = 5
	toggle_skill.targeting_type = SkillDefinitionResource.TargetingType.AREA
	_check(
		"Toggle skill definition supports stamina and area targeting",
		toggle_skill.category == SkillDefinitionResource.SkillCategory.TOGGLE
			and toggle_skill.resource_type == SkillDefinitionResource.ResourceType.STAMINA
			and toggle_skill.resource_cost == 5
			and toggle_skill.targeting_type == SkillDefinitionResource.TargetingType.AREA
			and toggle_skill.validate_definition().is_empty()
	)
	active_skill.targeting_type = SkillDefinitionResource.TargetingType.ALLY
	_check(
		"Ally targeting type can be assigned",
		active_skill.targeting_type == SkillDefinitionResource.TargetingType.ALLY
			and active_skill.validate_definition().is_empty()
	)

	var invalid_skill: SkillDefinitionResource = _create_valid_skill_definition(
		&"foundation_invalid_skill",
		"Invalid Skill"
	)
	invalid_skill.skill_id = &""
	_check(
		"Empty skill ID is reported by validation",
		invalid_skill.validate_definition().has("Skill ID must not be empty.")
	)

	invalid_skill = _create_valid_skill_definition(
		&"foundation_invalid_name_skill",
		"Valid Name"
	)
	invalid_skill.display_name = "  "
	_check(
		"Whitespace-only skill name is reported by validation",
		invalid_skill.validate_definition().has(
			"Skill display name must not be empty."
		)
	)

	invalid_skill = _create_valid_skill_definition(
		&"foundation_invalid_cooldown_skill",
		"Invalid Cooldown"
	)
	invalid_skill.cooldown_duration = -0.1
	_check(
		"Negative cooldown is reported by validation",
		invalid_skill.validate_definition().has(
			"Skill cooldown duration must not be negative."
		)
	)

	invalid_skill = _create_valid_skill_definition(
		&"foundation_invalid_cost_skill",
		"Invalid Cost"
	)
	invalid_skill.resource_cost = -1
	_check(
		"Negative resource cost is reported by validation",
		invalid_skill.validate_definition().has(
			"Skill resource cost must not be negative."
		)
	)

	invalid_skill = _create_valid_skill_definition(
		&"foundation_invalid_category_skill",
		"Invalid Category"
	)
	invalid_skill.set("category", 99)
	_check(
		"Invalid skill category is reported by validation",
		invalid_skill.validate_definition().has("Skill category is invalid.")
	)

	invalid_skill = _create_valid_skill_definition(
		&"foundation_invalid_resource_skill",
		"Invalid Resource"
	)
	invalid_skill.set("resource_type", 99)
	_check(
		"Invalid resource type is reported by validation",
		invalid_skill.validate_definition().has(
			"Skill resource type is invalid."
		)
	)

	invalid_skill = _create_valid_skill_definition(
		&"foundation_invalid_target_skill",
		"Invalid Target"
	)
	invalid_skill.set("targeting_type", 99)
	_check(
		"Invalid targeting type is reported by validation",
		invalid_skill.validate_definition().has(
			"Skill targeting type is invalid."
		)
	)

	var property_names: PackedStringArray = []
	for property in active_skill.get_property_list():
		property_names.append(String(property.name))
	_check(
		"Skill definition contains no character-specific runtime state",
		not property_names.has("current_cooldown")
			and not property_names.has("cooldown_remaining")
			and not property_names.has("toggle_active")
			and not property_names.has("proficiency")
	)


func _create_valid_skill_definition(
	skill_id: StringName,
	display_name: String
) -> SkillDefinitionResource:
	var skill: SkillDefinitionResource = SkillDefinitionResource.new()
	skill.skill_id = skill_id
	skill.display_name = display_name
	return skill


func _check(test_name: String, condition: bool) -> void:
	_checks_run += 1
	if condition:
		_checks_passed += 1
		_add_result("PASS | " + test_name, Color(0.25, 0.8, 0.35))
	else:
		_add_result("FAIL | " + test_name, Color(0.95, 0.25, 0.2))
		push_error("Character foundation test failed: " + test_name)


func _add_result(result_text: String, result_color: Color) -> void:
	var result_label := Label.new()
	result_label.text = result_text
	result_label.add_theme_color_override("font_color", result_color)
	_results.add_child(result_label)


func _finish() -> void:
	var failures: int = _checks_run - _checks_passed
	if failures == 0:
		_summary.text = "PASS: %d/%d checks passed" % [_checks_passed, _checks_run]
		_summary.add_theme_color_override("font_color", Color(0.25, 0.8, 0.35))
	else:
		_summary.text = "FAIL: %d/%d checks passed (%d failed)" % [
			_checks_passed,
			_checks_run,
			failures
		]
		_summary.add_theme_color_override("font_color", Color(0.95, 0.25, 0.2))
