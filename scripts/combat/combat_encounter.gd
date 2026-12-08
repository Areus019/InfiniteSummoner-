extends Node
class_name CombatEncounter

signal encounter_ended(outcome: Outcome)

enum EncounterState { NOT_STARTED, ACTIVE, ENDED }
enum Outcome { ALLY_VICTORY, ENEMY_VICTORY, DRAW, ABORTED }

var _state: EncounterState = EncounterState.NOT_STARTED
var state: EncounterState:
	get:
		return _state

var _combatant_ids: Array[int] = []
var _combatants_by_id: Dictionary[int, WeakRef] = {}
var _ais_by_id: Dictionary[int, CombatAI] = {}


func register_combatant(combatant: Combatant) -> CombatAI:
	if not is_instance_valid(combatant):
		push_warning("CombatEncounter cannot register an invalid Combatant.")
		return null
	if _state == EncounterState.ENDED:
		push_warning("CombatEncounter cannot register Combatants after it has ended.")
		return null
	if not combatant.is_inside_tree():
		push_warning("CombatEncounter requires registered Combatants to be inside the scene tree.")
		return null

	var combatant_id: int = combatant.get_instance_id()
	if _combatants_by_id.has(combatant_id):
		var existing_combatant: Combatant = _get_combatant(combatant_id)
		var existing_ai: CombatAI = get_ai_for(combatant)
		if existing_combatant == combatant and is_instance_valid(existing_ai):
			return existing_ai
		_remove_combatant_by_id(combatant_id)
		if _state == EncounterState.ENDED:
			push_warning("CombatEncounter cannot register Combatants after it has ended.")
			return null

	var ai: CombatAI = CombatAI.new()
	ai.name = "CombatAI_%d" % combatant_id
	add_child(ai)
	ai.set_controller(combatant)

	_combatant_ids.append(combatant_id)
	_combatants_by_id[combatant_id] = weakref(combatant)
	_ais_by_id[combatant_id] = ai

	var state_callback: Callable = _on_combatant_state_changed.bind(combatant_id)
	if not combatant.combat_state_changed.is_connected(state_callback):
		combatant.combat_state_changed.connect(state_callback)
	var tree_exiting_callback: Callable = _on_combatant_tree_exiting.bind(combatant_id)
	if not combatant.tree_exiting.is_connected(tree_exiting_callback):
		combatant.tree_exiting.connect(tree_exiting_callback)

	_refresh_all_rosters()
	if _state == EncounterState.ACTIVE:
		if combatant.is_alive():
			ai.start_pursuit()
		_evaluate_encounter()

	return ai


func unregister_combatant(combatant: Combatant) -> void:
	if not is_instance_valid(combatant):
		return

	_remove_combatant_by_id(combatant.get_instance_id())


func get_ai_for(combatant: Combatant) -> CombatAI:
	if not is_instance_valid(combatant):
		return null

	var ai: CombatAI = _ais_by_id.get(combatant.get_instance_id()) as CombatAI
	if not is_instance_valid(ai):
		return null
	return ai


func start_encounter() -> bool:
	if _state != EncounterState.NOT_STARTED:
		return false

	var has_living_ally: bool = false
	var has_living_enemy: bool = false
	for combatant in _get_combatants():
		if not combatant.is_alive():
			continue
		if combatant.faction == Combatant.Faction.ALLY:
			has_living_ally = true
		elif combatant.faction == Combatant.Faction.ENEMY:
			has_living_enemy = true
	if not has_living_ally or not has_living_enemy:
		return false

	_refresh_all_rosters()
	_state = EncounterState.ACTIVE
	for combatant_id in _combatant_ids:
		var combatant: Combatant = _get_combatant(combatant_id)
		var ai: CombatAI = _ais_by_id.get(combatant_id) as CombatAI
		if is_instance_valid(combatant) and combatant.is_alive() and is_instance_valid(ai):
			ai.start_pursuit()

	_evaluate_encounter()
	return true


func end_encounter() -> void:
	if _state == EncounterState.ENDED:
		return
	_finish_encounter(Outcome.ABORTED)


func _exit_tree() -> void:
	if _state == EncounterState.ACTIVE:
		_finish_encounter(Outcome.ABORTED)
	else:
		_cleanup_encounter()


func _on_combatant_state_changed(
	alive: bool,
	_permanently_dead: bool,
	combatant_id: int
) -> void:
	if _state != EncounterState.ACTIVE:
		return

	var ai: CombatAI = _ais_by_id.get(combatant_id) as CombatAI
	if not alive:
		if is_instance_valid(ai):
			ai.stop_pursuit()
	else:
		if is_instance_valid(ai):
			ai.start_pursuit()
	_evaluate_encounter()


func _on_combatant_tree_exiting(combatant_id: int) -> void:
	_remove_combatant_by_id(combatant_id, true)


func _remove_combatant_by_id(combatant_id: int, is_exiting: bool = false) -> void:
	if not _combatants_by_id.has(combatant_id) and not _ais_by_id.has(combatant_id):
		return

	var combatant: Combatant = _get_combatant(combatant_id)
	if is_instance_valid(combatant):
		_disconnect_combatant_signals(combatant, combatant_id, is_exiting)

	var ai: CombatAI = _ais_by_id.get(combatant_id) as CombatAI
	if is_instance_valid(ai):
		ai.stop_pursuit()
		ai.queue_free()

	_ais_by_id.erase(combatant_id)
	_combatants_by_id.erase(combatant_id)
	_combatant_ids.erase(combatant_id)

	if _state == EncounterState.ENDED:
		return

	_refresh_all_rosters()
	_evaluate_encounter()


func _disconnect_combatant_signals(
	combatant: Combatant,
	combatant_id: int,
	is_exiting: bool = false
) -> void:
	var state_callback: Callable = _on_combatant_state_changed.bind(combatant_id)
	if combatant.combat_state_changed.is_connected(state_callback):
		combatant.combat_state_changed.disconnect(state_callback)

	if not is_exiting:
		var tree_exiting_callback: Callable = _on_combatant_tree_exiting.bind(combatant_id)
		if combatant.tree_exiting.is_connected(tree_exiting_callback):
			combatant.tree_exiting.disconnect(tree_exiting_callback)


func _get_combatant(combatant_id: int) -> Combatant:
	var weak_combatant: WeakRef = _combatants_by_id.get(combatant_id) as WeakRef
	if not is_instance_valid(weak_combatant):
		return null
	return weak_combatant.get_ref() as Combatant


func _get_combatants() -> Array[Combatant]:
	var roster: Array[Combatant] = []
	for combatant_id in _combatant_ids:
		var combatant: Combatant = _get_combatant(combatant_id)
		if is_instance_valid(combatant):
			roster.append(combatant)
	return roster


func _refresh_all_rosters() -> void:
	var roster: Array[Combatant] = _get_combatants()
	for combatant_id in _combatant_ids:
		var ai: CombatAI = _ais_by_id.get(combatant_id) as CombatAI
		if is_instance_valid(ai):
			ai.set_combatants(roster)


func _evaluate_encounter() -> void:
	if _state != EncounterState.ACTIVE:
		return

	var has_living_ally: bool = false
	var has_living_enemy: bool = false
	for combatant in _get_combatants():
		if not combatant.is_alive():
			continue
		if combatant.faction == Combatant.Faction.ALLY:
			has_living_ally = true
		elif combatant.faction == Combatant.Faction.ENEMY:
			has_living_enemy = true

	if not has_living_ally and not has_living_enemy:
		_finish_encounter(Outcome.DRAW)
	elif not has_living_enemy:
		_finish_encounter(Outcome.ALLY_VICTORY)
	elif not has_living_ally:
		_finish_encounter(Outcome.ENEMY_VICTORY)


func _finish_encounter(outcome: Outcome) -> void:
	if _state == EncounterState.ENDED:
		return

	_state = EncounterState.ENDED
	_cleanup_encounter()
	encounter_ended.emit(outcome)


func _cleanup_encounter() -> void:
	var combatant_ids: Array[int] = _combatant_ids.duplicate()
	for combatant_id in combatant_ids:
		var combatant: Combatant = _get_combatant(combatant_id)
		if is_instance_valid(combatant):
			_disconnect_combatant_signals(combatant, combatant_id)

		var ai: CombatAI = _ais_by_id.get(combatant_id) as CombatAI
		if is_instance_valid(ai):
			ai.stop_pursuit()
			ai.queue_free()

	_ais_by_id.clear()
	_combatants_by_id.clear()
	_combatant_ids.clear()
