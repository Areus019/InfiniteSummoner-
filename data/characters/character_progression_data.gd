extends Resource
class_name CharacterProgressionData

@export_range(1, 100, 1) var max_level: int = 50
@export_range(1, 1000000, 1) var base_experience_to_level: int = 100
@export_range(1.0, 3.0, 0.01) var experience_growth: float = 1.25
@export_range(0, 100000, 1) var max_health_growth: int = 10
@export_range(0, 100000, 1) var attack_growth: int = 2
@export_range(0, 100000, 1) var defense_growth: int = 1
@export_range(0, 100000, 1) var speed_growth: int = 1
@export_range(0, 100000, 1) var max_stamina_growth: int = 0
@export_range(0, 100000, 1) var max_mana_growth: int = 0
@export_range(1, 1000, 1) var skill_proficiency_per_use: int = 1
@export_range(1, 1000000, 1) var max_skill_proficiency: int = 100


func experience_required_for_level(current_level: int) -> int:
	if current_level >= max_level:
		return 0

	var level_index: int = maxi(current_level - 1, 0)
	return maxi(
		1,
		int(ceil(float(base_experience_to_level) * pow(experience_growth, level_index)))
	)
