extends Node
class_name TacticalCommandController

signal command_accepted(combatant: Combatant, command_type: StringName, target: Combatant)
signal command_rejected(
	combatant: Combatant,
	command_type: StringName,
	reason: StringName
)

const COMMAND_FOCUS_TARGET: StringName = &"focus_target"
const COMMAND_CLEAR_FOCUS: StringName = &"clear_focus"

var _encounter: CombatEncounter


func set_encounter(encounter: Variant) -> bool:
	if typeof(encounter) == TYPE_NIL:
		_encounter = null
		return true
	if typeof(encounter) != TYPE_OBJECT or not is_instance_valid(encounter):
		return false
	if not (encounter is CombatEncounter):
		return false

	_encounter = encounter as CombatEncounter
	return true


func get_encounter() -> CombatEncounter:
	if not is_instance_valid(_encounter):
		return null
	return _encounter


func issue_focus_target_command(ally: Variant, target: Variant) -> bool:
	var commanding_ally: Combatant = _get_valid_combatant(ally)
	var focus_target: Combatant = _get_valid_combatant(target)
	if not is_instance_valid(_encounter):
		return _reject_command(commanding_ally, COMMAND_FOCUS_TARGET, &"encounter_unassigned")
	if _encounter.state != CombatEncounter.EncounterState.ACTIVE:
		return _reject_command(commanding_ally, COMMAND_FOCUS_TARGET, &"encounter_inactive")
	if not is_instance_valid(commanding_ally):
		return _reject_command(commanding_ally, COMMAND_FOCUS_TARGET, &"invalid_ally")
	if not commanding_ally.is_alive():
		return _reject_command(commanding_ally, COMMAND_FOCUS_TARGET, &"ally_defeated")
	if commanding_ally.faction != Combatant.Faction.ALLY:
		return _reject_command(commanding_ally, COMMAND_FOCUS_TARGET, &"ally_not_allied")

	var ally_ai: CombatAI = _encounter.get_ai_for(commanding_ally)
	if not is_instance_valid(ally_ai):
		return _reject_command(commanding_ally, COMMAND_FOCUS_TARGET, &"ally_not_registered")

	if not is_instance_valid(focus_target):
		return _reject_command(commanding_ally, COMMAND_FOCUS_TARGET, &"invalid_target")
	if focus_target == commanding_ally:
		return _reject_command(commanding_ally, COMMAND_FOCUS_TARGET, &"target_is_ally")
	if not focus_target.is_alive():
		return _reject_command(commanding_ally, COMMAND_FOCUS_TARGET, &"target_defeated")
	if focus_target.faction != Combatant.Faction.ENEMY:
		return _reject_command(commanding_ally, COMMAND_FOCUS_TARGET, &"target_not_opposing")
	if not is_instance_valid(_encounter.get_ai_for(focus_target)):
		return _reject_command(commanding_ally, COMMAND_FOCUS_TARGET, &"target_not_registered")
	if not ally_ai.set_focused_target(focus_target):
		return _reject_command(commanding_ally, COMMAND_FOCUS_TARGET, &"ai_rejected_focus")

	command_accepted.emit(commanding_ally, COMMAND_FOCUS_TARGET, focus_target)
	return true


func issue_clear_focus_command(ally: Variant) -> bool:
	var commanding_ally: Combatant = _get_valid_combatant(ally)
	if not is_instance_valid(_encounter):
		return _reject_command(commanding_ally, COMMAND_CLEAR_FOCUS, &"encounter_unassigned")
	if _encounter.state != CombatEncounter.EncounterState.ACTIVE:
		return _reject_command(commanding_ally, COMMAND_CLEAR_FOCUS, &"encounter_inactive")
	if not is_instance_valid(commanding_ally):
		return _reject_command(commanding_ally, COMMAND_CLEAR_FOCUS, &"invalid_ally")
	if not commanding_ally.is_alive():
		return _reject_command(commanding_ally, COMMAND_CLEAR_FOCUS, &"ally_defeated")
	if commanding_ally.faction != Combatant.Faction.ALLY:
		return _reject_command(commanding_ally, COMMAND_CLEAR_FOCUS, &"ally_not_allied")

	var ally_ai: CombatAI = _encounter.get_ai_for(commanding_ally)
	if not is_instance_valid(ally_ai):
		return _reject_command(commanding_ally, COMMAND_CLEAR_FOCUS, &"ally_not_registered")

	ally_ai.clear_focused_target()
	command_accepted.emit(commanding_ally, COMMAND_CLEAR_FOCUS, null)
	return true


func _get_valid_combatant(candidate: Variant) -> Combatant:
	if typeof(candidate) != TYPE_OBJECT or not is_instance_valid(candidate):
		return null
	if not (candidate is Combatant):
		return null
	return candidate as Combatant


func _reject_command(
	combatant: Combatant,
	command_type: StringName,
	reason: StringName
) -> bool:
	command_rejected.emit(combatant, command_type, reason)
	return false
