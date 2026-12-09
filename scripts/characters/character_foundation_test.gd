extends Control

const CharacterStateResource = preload("res://scripts/characters/character_state.gd")
const CharacterDefinitionResource = preload("res://data/characters/character_definition.gd")
const CharacterProgressionResource = preload("res://data/characters/character_progression_data.gd")
const CharacterStatRangeResource = preload("res://data/characters/character_stat_range_data.gd")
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

	_run_character_identity_tests()

	var character: CharacterStateResource = CharacterStateResource.new(ExampleDefinition)
	_check(
		"Character identity and rarity load from the definition",
		character.character_id == &"foundation_example"
			and character.character_name == "Foundation Example"
			and character.rarity == 3
			and character.level == 1
			and character.is_initialized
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
	_run_attribute_generation_tests()
	_run_character_resource_tests()
	_run_learned_skill_tests()
	_run_proficiency_independence_test()
	_finish()


func _run_character_identity_tests() -> void:
	var definition: CharacterDefinitionResource = CharacterDefinitionResource.new()
	definition.character_id = &"immutable_identity_test"
	definition.character_name = "Immutable Identity Test"
	definition.progression = CharacterProgressionResource.new()

	var character: CharacterStateResource = CharacterStateResource.new(definition)
	var expected_character_id: StringName = definition.character_id
	_check(
		"CharacterState receives its ID from CharacterDefinition during initialization",
		character.is_initialized and character.character_id == expected_character_id
	)
	_check(
		"Initialized CharacterState ID remains readable",
		character.character_id == &"immutable_identity_test"
	)

	character.character_id = &"changed_identity_test"
	_check(
		"CharacterState rejects ID changes after initialization",
		character.character_id == expected_character_id
	)


func _run_attribute_generation_tests() -> void:
	var ranges: CharacterStatRangeResource = _create_test_stat_ranges()
	var first_rng := RandomNumberGenerator.new()
	first_rng.seed = 12345
	var first_state: CharacterStateResource = _create_test_state(ranges, null, first_rng)
	var second_rng := RandomNumberGenerator.new()
	second_rng.seed = 67890
	var second_state: CharacterStateResource = _create_test_state(ranges, null, second_rng)

	_check(
		"Generated base attributes stay within their configured ranges",
		first_state.base_max_health >= ranges.min_health
			and first_state.base_max_health <= ranges.max_health
			and first_state.base_attack >= ranges.min_attack
			and first_state.base_attack <= ranges.max_attack
			and first_state.base_defense >= ranges.min_defense
			and first_state.base_defense <= ranges.max_defense
			and first_state.base_speed >= ranges.min_speed
			and first_state.base_speed <= ranges.max_speed
			and first_state.base_max_stamina >= ranges.min_stamina
			and first_state.base_max_stamina <= ranges.max_stamina
			and first_state.base_max_mana >= ranges.min_mana
			and first_state.base_max_mana <= ranges.max_mana
	)

	var first_attributes: Array[int] = [
		first_state.base_max_health,
		first_state.base_attack,
		first_state.base_defense,
		first_state.base_speed,
		first_state.base_max_stamina,
		first_state.base_max_mana
	]
	var attributes_stay_stable: bool = true
	for _access_index in range(5):
		var current_attributes: Array[int] = [
			first_state.base_max_health,
			first_state.base_attack,
			first_state.base_defense,
			first_state.base_speed,
			first_state.base_max_stamina,
			first_state.base_max_mana
		]
		if current_attributes != first_attributes:
			attributes_stay_stable = false
	_check("Generated attributes do not reroll when accessed", attributes_stay_stable)

	_check(
		"Separate characters can receive different generated attributes",
		first_state.base_max_health != second_state.base_max_health
			or first_state.base_attack != second_state.base_attack
			or first_state.base_defense != second_state.base_defense
			or first_state.base_speed != second_state.base_speed
			or first_state.base_max_stamina != second_state.base_max_stamina
			or first_state.base_max_mana != second_state.base_max_mana
	)

	var growth_progression: CharacterProgressionResource = CharacterProgressionResource.new()
	growth_progression.max_health_growth = 2
	growth_progression.attack_growth = 3
	growth_progression.defense_growth = 4
	growth_progression.speed_growth = 5
	var growth_rng := RandomNumberGenerator.new()
	growth_rng.seed = 24680
	var growing_state: CharacterStateResource = _create_test_state(
		ranges,
		growth_progression,
		growth_rng
	)
	var gained_levels: int = growing_state.gain_experience(100)
	_check(
		"Generated base attributes retain configured level growth",
		gained_levels == 1
			and growing_state.max_health == growing_state.base_max_health + 2
			and growing_state.attack == growing_state.base_attack + 3
			and growing_state.defense == growing_state.base_defense + 4
			and growing_state.speed == growing_state.base_speed + 5
	)

	var invalid_ranges: CharacterStatRangeResource = _create_test_stat_ranges()
	invalid_ranges.min_health = 0
	invalid_ranges.max_health = 0
	invalid_ranges.min_attack = -1
	invalid_ranges.max_mana = -1
	var range_errors: PackedStringArray = invalid_ranges.validate_ranges()
	_check(
		"Invalid ranges reject nonpositive health and negative attribute values",
		range_errors.has("Health minimum must be at least 1.")
			and range_errors.has("Attack minimum must be at least 0.")
			and range_errors.has("Mana maximum must not be lower than its minimum.")
	)

	var reversed_ranges: CharacterStatRangeResource = _create_test_stat_ranges()
	reversed_ranges.min_stamina = 10
	reversed_ranges.max_stamina = 5
	_check(
		"Invalid ranges reject maximum values below minimum values",
		reversed_ranges.validate_ranges().has(
			"Stamina maximum must not be lower than its minimum."
		)
	)

	var invalid_definition: CharacterDefinitionResource = CharacterDefinitionResource.new()
	invalid_definition.progression = CharacterProgressionResource.new()
	invalid_definition.stat_ranges = reversed_ranges
	var invalid_state: CharacterStateResource = CharacterStateResource.new(invalid_definition)
	_check(
		"Invalid ranges prevent CharacterState initialization",
		not invalid_state.is_initialized
			and not invalid_state.is_alive
			and invalid_state.definition == null
			and invalid_state.max_health == 0
	)


func _run_character_resource_tests() -> void:
	var both_ranges: CharacterStatRangeResource = _create_test_stat_ranges()
	both_ranges.min_stamina = 12
	both_ranges.max_stamina = 12
	both_ranges.min_mana = 8
	both_ranges.max_mana = 8
	var progression: CharacterProgressionResource = CharacterProgressionResource.new()
	progression.max_stamina_growth = 3
	progression.max_mana_growth = 2
	var both_state: CharacterStateResource = _create_test_state(both_ranges, progression)
	_check(
		"Stamina and mana initialize to their generated maximum values",
		both_state.max_stamina == 12
			and both_state.current_stamina == 12
			and both_state.max_mana == 8
			and both_state.current_mana == 8
	)

	var stamina_only_ranges: CharacterStatRangeResource = _create_test_stat_ranges()
	stamina_only_ranges.min_stamina = 7
	stamina_only_ranges.max_stamina = 7
	var stamina_only_state: CharacterStateResource = _create_test_state(stamina_only_ranges)
	_check(
		"Stamina-only characters have no usable mana pool",
		stamina_only_state.max_stamina == 7
			and stamina_only_state.max_mana == 0
			and not stamina_only_state.consume_mana(1)
			and stamina_only_state.current_mana == 0
	)

	var mana_only_ranges: CharacterStatRangeResource = _create_test_stat_ranges()
	mana_only_ranges.min_mana = 9
	mana_only_ranges.max_mana = 9
	var mana_only_state: CharacterStateResource = _create_test_state(mana_only_ranges)
	_check(
		"Mana-only characters have no usable stamina pool",
		mana_only_state.max_mana == 9
			and mana_only_state.max_stamina == 0
			and not mana_only_state.consume_stamina(1)
			and mana_only_state.current_stamina == 0
	)

	var neither_ranges: CharacterStatRangeResource = _create_test_stat_ranges()
	var neither_state: CharacterStateResource = _create_test_state(neither_ranges)
	_check(
		"Characters can have neither stamina nor mana",
		neither_state.max_stamina == 0
			and neither_state.current_stamina == 0
			and neither_state.max_mana == 0
			and neither_state.current_mana == 0
	)

	var empty_pool_progression: CharacterProgressionResource = CharacterProgressionResource.new()
	empty_pool_progression.max_stamina_growth = 4
	empty_pool_progression.max_mana_growth = 6
	var empty_pool_state: CharacterStateResource = _create_test_state(
		neither_ranges,
		empty_pool_progression
	)
	var empty_pool_levels_gained: int = empty_pool_state.gain_experience(1000)
	_check(
		"Zero base resources remain unavailable after multiple level-ups",
		empty_pool_levels_gained > 1
			and empty_pool_state.base_max_stamina == 0
			and empty_pool_state.base_max_mana == 0
			and empty_pool_state.max_stamina == 0
			and empty_pool_state.current_stamina == 0
			and empty_pool_state.max_mana == 0
			and empty_pool_state.current_mana == 0
			and not empty_pool_state.consume_stamina(1)
			and not empty_pool_state.consume_mana(1)
	)

	var stamina_consumed: bool = both_state.consume_stamina(3)
	var mana_consumed: bool = both_state.consume_mana(2)
	_check(
		"Resource consumption succeeds and subtracts the requested amounts",
		stamina_consumed
			and both_state.current_stamina == 9
			and mana_consumed
			and both_state.current_mana == 6
	)

	var stamina_before_rejection: int = both_state.current_stamina
	var mana_before_rejection: int = both_state.current_mana
	var insufficient_stamina_rejected: bool = not both_state.consume_stamina(10)
	var insufficient_mana_rejected: bool = not both_state.consume_mana(7)
	_check(
		"Insufficient resource consumption is rejected without changing values",
		insufficient_stamina_rejected
			and insufficient_mana_rejected
			and both_state.current_stamina == stamina_before_rejection
			and both_state.current_mana == mana_before_rejection
	)

	var invalid_stamina_rejected: bool = (
		not both_state.consume_stamina(0)
		and not both_state.consume_stamina(-1)
	)
	var invalid_mana_rejected: bool = (
		not both_state.consume_mana(0)
		and not both_state.consume_mana(-1)
	)
	_check(
		"Zero and negative resource consumption is rejected without mutation",
		invalid_stamina_rejected
			and invalid_mana_rejected
			and both_state.current_stamina == stamina_before_rejection
			and both_state.current_mana == mana_before_rejection
	)

	both_state.gain_experience(100)
	_check(
		"Resource growth preserves current values within increased maximums",
		both_state.max_stamina == 15
			and both_state.current_stamina == 12
			and both_state.max_mana == 10
			and both_state.current_mana == 8
			and both_state.current_stamina <= both_state.max_stamina
			and both_state.current_mana <= both_state.max_mana
	)


func _run_learned_skill_tests() -> void:
	var ranges: CharacterStatRangeResource = _create_test_stat_ranges()
	var first_state: CharacterStateResource = _create_test_state(ranges)
	var second_state: CharacterStateResource = _create_test_state(ranges)

	var learned: bool = first_state.learn_skill(&"guard")
	_check(
		"Characters can learn and query a skill",
		learned and first_state.has_learned_skill(&"guard")
	)
	_check(
		"Duplicate skill acquisition is rejected",
		not first_state.learn_skill(&"guard") and first_state.learned_skill_ids.size() == 1
	)
	second_state.learn_skill(&"fire_bolt")
	_check(
		"Learned skill lists are independent between characters",
		second_state.has_learned_skill(&"fire_bolt")
			and not second_state.has_learned_skill(&"guard")
			and first_state.has_learned_skill(&"guard")
			and not first_state.has_learned_skill(&"fire_bolt")
	)
	_check(
		"Empty and whitespace-only skill IDs are rejected",
		not first_state.learn_skill(&"")
			and not first_state.learn_skill(&"   ")
			and not first_state.has_learned_skill(&"")
			and not first_state.has_learned_skill(&"   ")
	)
	_check(
		"Learned skills can be forgotten",
		first_state.forget_skill(&"guard")
			and not first_state.has_learned_skill(&"guard")
			and not first_state.forget_skill(&"guard")
	)


func _run_proficiency_independence_test() -> void:
	var ranges: CharacterStatRangeResource = _create_test_stat_ranges()
	var progression: CharacterProgressionResource = CharacterProgressionResource.new()
	progression.skill_proficiency_per_use = 7
	var first_state: CharacterStateResource = _create_test_state(ranges, progression)
	var second_state: CharacterStateResource = _create_test_state(ranges, progression)
	first_state.learn_skill(&"guard")
	first_state.record_skill_use(&"guard", 2)
	second_state.record_skill_use(&"guard", 1)

	_check(
		"Proficiency uses progression data and remains character-specific",
		first_state.get_skill_proficiency(&"guard") == 14
			and second_state.get_skill_proficiency(&"guard") == 7
			and second_state.learned_skill_ids.is_empty()
	)


func _create_test_stat_ranges() -> CharacterStatRangeResource:
	var ranges: CharacterStatRangeResource = CharacterStatRangeResource.new()
	ranges.min_health = 80
	ranges.max_health = 160
	ranges.min_attack = 10
	ranges.max_attack = 30
	ranges.min_defense = 3
	ranges.max_defense = 15
	ranges.min_speed = 4
	ranges.max_speed = 12
	return ranges


func _create_test_state(
	ranges: CharacterStatRangeResource,
	progression: CharacterProgressionResource = null,
	random_generator: RandomNumberGenerator = null
) -> CharacterStateResource:
	if progression == null:
		progression = CharacterProgressionResource.new()
	var definition: CharacterDefinitionResource = CharacterDefinitionResource.new()
	definition.character_id = &"foundation_generated"
	definition.character_name = "Generated Test Character"
	definition.progression = progression
	definition.stat_ranges = ranges
	return CharacterStateResource.new(definition, random_generator)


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
