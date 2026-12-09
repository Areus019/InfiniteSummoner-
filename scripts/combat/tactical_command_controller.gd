extends Node
class_name TacticalCommandController

signal command_accepted(combatant: Combatant, command_type: StringName, target: Combatant)
signal command_rejected(
	combatant: Combatant,
	command_type: StringName,
	reason: StringName
)

const COMMAND_FOCUS_TARGET: StringName = &"focus_target"
const COMMAND_HOLD_POSITION: StringName = &"hold_position"
const COMMAND_CLEAR_FOCUS: StringName = &"clear_focus"
const COMMAND_CLEAR_COMMAND: StringName = &"clear_command"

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
	var focus_target: Combatant = _get_valid_combatant(target)
	var commanding_ally: Combatant = _get_commanding_ally(ally, COMMAND_FOCUS_TARGET)
	if not is_instance_valid(commanding_ally):
		return false
	var ally_ai: CombatAI = _encounter.get_ai_for(commanding_ally)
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


func issue_hold_position_command(ally: Variant) -> bool:
	var commanding_ally: Combatant = _get_commanding_ally(
		ally,
		COMMAND_HOLD_POSITION
	)
	if not is_instance_valid(commanding_ally):
		return false

	var ally_ai: CombatAI = _encounter.get_ai_for(commanding_ally)
	if not ally_ai.hold_position():
		return _reject_command(
			commanding_ally,
			COMMAND_HOLD_POSITION,
			&"ai_rejected_hold_position"
		)

	command_accepted.emit(commanding_ally, COMMAND_HOLD_POSITION, null)
	return true


func issue_clear_focus_command(ally: Variant) -> bool:
	return _issue_clear_command(ally, COMMAND_CLEAR_FOCUS)


func issue_clear_command(ally: Variant) -> bool:
	return _issue_clear_command(ally, COMMAND_CLEAR_COMMAND)


func _issue_clear_command(ally: Variant, command_type: StringName) -> bool:
	var commanding_ally: Combatant = _get_commanding_ally(ally, command_type)
	if not is_instance_valid(commanding_ally):
		return false

	var ally_ai: CombatAI = _encounter.get_ai_for(commanding_ally)
	ally_ai.clear_tactical_command()
	command_accepted.emit(commanding_ally, command_type, null)
	return true


func _get_commanding_ally(
	ally: Variant,
	command_type: StringName
) -> Combatant:
	var commanding_ally: Combatant = _get_valid_combatant(ally)
	if not is_instance_valid(_encounter):
		_reject_command(commanding_ally, command_type, &"encounter_unassigned")
		return null
	if _encounter.state != CombatEncounter.EncounterState.ACTIVE:
		_reject_command(commanding_ally, command_type, &"encounter_inactive")
		return null
	if not is_instance_valid(commanding_ally):
		_reject_command(commanding_ally, command_type, &"invalid_ally")
		return null
	if not commanding_ally.is_alive():
		_reject_command(commanding_ally, command_type, &"ally_defeated")
		return null
	if commanding_ally.faction != Combatant.Faction.ALLY:
		_reject_command(commanding_ally, command_type, &"ally_not_allied")
		return null
	if not is_instance_valid(_encounter.get_ai_for(commanding_ally)):
		_reject_command(commanding_ally, command_type, &"ally_not_registered")
		return null
	return commanding_ally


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
