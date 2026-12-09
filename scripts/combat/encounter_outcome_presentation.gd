extends CanvasLayer
class_name EncounterOutcomePresentation

@onready var _overlay_blocker: Control = $OverlayBlocker
@onready var _outcome_title: Label = $OverlayBlocker/CenterPanel/Content/OutcomeTitle
@onready var _outcome_description: Label = (
	$OverlayBlocker/CenterPanel/Content/OutcomeDescription
)

var _encounter: CombatEncounter
var _has_presented_outcome: bool = false


func _ready() -> void:
	_overlay_blocker.hide()


func configure(encounter: Variant) -> bool:
	if typeof(encounter) != TYPE_OBJECT or not is_instance_valid(encounter):
		return false
	if not (encounter is CombatEncounter):
		return false

	var valid_encounter: CombatEncounter = encounter as CombatEncounter
	if _encounter == valid_encounter:
		return true
	if is_instance_valid(_encounter):
		if _encounter.encounter_ended.is_connected(_on_encounter_ended):
			_encounter.encounter_ended.disconnect(_on_encounter_ended)

	_encounter = valid_encounter
	_has_presented_outcome = false
	_overlay_blocker.hide()
	_outcome_title.text = "Encounter Over"
	_outcome_description.text = "The encounter has ended."
	if not _encounter.encounter_ended.is_connected(_on_encounter_ended):
		_encounter.encounter_ended.connect(_on_encounter_ended)
	return true


func get_encounter() -> CombatEncounter:
	if not is_instance_valid(_encounter):
		return null
	return _encounter


func _on_encounter_ended(outcome: int) -> void:
	if _has_presented_outcome:
		return

	_has_presented_outcome = true
	match outcome:
		CombatEncounter.Outcome.ALLY_VICTORY:
			_show_outcome("Victory", "Your squad has won the encounter.")
		CombatEncounter.Outcome.ENEMY_VICTORY:
			_show_outcome("Defeat", "Your squad has been defeated.")
		CombatEncounter.Outcome.DRAW:
			_show_outcome("Draw", "Neither side remains standing.")
		CombatEncounter.Outcome.ABORTED:
			_show_outcome("Encounter Aborted", "The encounter has ended.")
		_:
			push_error("Encounter ended with an unknown outcome: %d." % outcome)


func _show_outcome(title: String, description: String) -> void:
	_outcome_title.text = title
	_outcome_description.text = description
	_overlay_blocker.show()