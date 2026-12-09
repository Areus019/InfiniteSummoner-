extends Resource
class_name CharacterDefinition

const CharacterProgressionResource = preload("res://data/characters/character_progression_data.gd")
const CharacterStatRangeResource = preload("res://data/characters/character_stat_range_data.gd")

@export var character_id: StringName = &""
@export var character_name: String = ""
@export_range(1, 7, 1) var rarity: int = 1
@export_range(1, 100, 1) var starting_level: int = 1
@export_range(1, 1000000, 1) var base_max_health: int = 100
@export_range(0, 1000000, 1) var base_attack: int = 10
@export_range(0, 1000000, 1) var base_defense: int = 5
@export_range(0, 1000000, 1) var base_speed: int = 5
@export var progression: CharacterProgressionResource
@export var stat_ranges: CharacterStatRangeResource
