extends Node
class_name CombatAI

var _controller: Combatant
var _combatants: Array = []


func set_controller(combatant: Combatant) -> void:
	_controller = combatant


func set_combatants(combatants: Array) -> void:
	_combatants = combatants.duplicate()


func select_target() -> Combatant:
	if not is_instance_valid(_controller) or not _controller.is_alive():
		return null

	var nearest_target: Combatant
	var nearest_distance_squared: float = INF
	for candidate in _combatants:
		if typeof(candidate) != TYPE_OBJECT:
			continue
		if not is_instance_valid(candidate):
			continue
		if not (candidate is Combatant):
			continue

		var opponent: Combatant = candidate as Combatant
		if (
			opponent == _controller
			or opponent.faction == _controller.faction
			or not opponent.is_alive()
		):
			continue

		var distance_squared: float = _controller.global_position.distance_squared_to(
			opponent.global_position
		)
		if distance_squared < nearest_distance_squared:
			nearest_target = opponent
			nearest_distance_squared = distance_squared

	return nearest_target
