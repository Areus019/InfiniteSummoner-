extends Node

const CharacterStateResource = preload("res://scripts/characters/character_state.gd")

signal character_registered(character_state: CharacterStateResource)
signal character_removed(character_id: StringName)

var _characters_by_id: Dictionary[StringName, CharacterStateResource] = {}


func register_character(character_state: CharacterStateResource) -> bool:
	if not is_instance_valid(character_state) or not character_state.is_initialized:
		return false

	var character_id: StringName = character_state.character_id
	if not _is_valid_character_id(character_id):
		return false

	if _characters_by_id.has(character_id):
		return _characters_by_id[character_id] == character_state

	_characters_by_id[character_id] = character_state
	character_registered.emit(character_state)
	return true


func unregister_character(character_id: StringName) -> bool:
	if not _is_valid_character_id(character_id) or not _characters_by_id.has(character_id):
		return false

	_characters_by_id.erase(character_id)
	character_removed.emit(character_id)
	return true


func get_character(character_id: StringName) -> CharacterStateResource:
	if not _is_valid_character_id(character_id):
		return null

	var character_state: CharacterStateResource = (
		_characters_by_id.get(character_id) as CharacterStateResource
	)
	if not is_instance_valid(character_state):
		return null
	return character_state


func has_character(character_id: StringName) -> bool:
	return _is_valid_character_id(character_id) and _characters_by_id.has(character_id)


func get_all_characters() -> Array[CharacterStateResource]:
	var characters: Array[CharacterStateResource] = []
	for character_id in _characters_by_id:
		characters.append(_characters_by_id[character_id])
	return characters


func get_character_count() -> int:
	return _characters_by_id.size()


func _is_valid_character_id(character_id: StringName) -> bool:
	return not String(character_id).strip_edges().is_empty()
