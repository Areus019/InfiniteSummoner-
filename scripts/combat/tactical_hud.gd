extends CanvasLayer
class_name TacticalHUD

const ALLY_PLACEHOLDER: String = "Ally: None selected"
const ENEMY_PLACEHOLDER: String = "Enemy: None selected"

@onready var _selected_ally_label: Label = (
	$HUDRoot/BottomPanel/ContentContainer/SelectionRow/SelectedAllyLabel
)
@onready var _selected_enemy_label: Label = (
	$HUDRoot/BottomPanel/ContentContainer/SelectionRow/SelectedEnemyLabel
)
@onready var _command_feedback_label: Label = (
	$HUDRoot/BottomPanel/ContentContainer/CommandRow/CommandFeedbackLabel
)
@onready var _hold_position_button: Button = (
	$HUDRoot/BottomPanel/ContentContainer/CommandRow/HoldPositionButton
)
@onready var _clear_command_button: Button = (
	$HUDRoot/BottomPanel/ContentContainer/CommandRow/ClearCommandButton
)

var _tactical_input_controller: TacticalInputController
var _tactical_command_controller: TacticalCommandController


func _ready() -> void:
	_selected_ally_label.text = ALLY_PLACEHOLDER
	_selected_enemy_label.text = ENEMY_PLACEHOLDER
	_hold_position_button.disabled = true
	_clear_command_button.disabled = true
	_hold_position_button.pressed.connect(_on_hold_position_pressed)
	_clear_command_button.pressed.connect(_on_clear_command_pressed)
	_refresh_selection_display()


func configure(
	input_controller: Variant,
	command_controller: Variant
) -> bool:
	if (
		typeof(input_controller) != TYPE_OBJECT
		or not is_instance_valid(input_controller)
		or not (input_controller is TacticalInputController)
	):
		return false
	if (
		typeof(command_controller) != TYPE_OBJECT
		or not is_instance_valid(command_controller)
		or not (command_controller is TacticalCommandController)
	):
		return false

	var valid_input_controller: TacticalInputController = (
		input_controller as TacticalInputController
	)
	var valid_command_controller: TacticalCommandController = (
		command_controller as TacticalCommandController
	)
	if (
		valid_input_controller.get_tactical_command_controller()
		!= valid_command_controller
	):
		return false

	_disconnect_controllers()
	_tactical_input_controller = valid_input_controller
	_tactical_command_controller = valid_command_controller

	if not _tactical_input_controller.selected_ally_changed.is_connected(
		_on_selection_changed
	):
		_tactical_input_controller.selected_ally_changed.connect(
			_on_selection_changed
		)
	if not _tactical_input_controller.selected_enemy_changed.is_connected(
		_on_selection_changed
	):
		_tactical_input_controller.selected_enemy_changed.connect(
			_on_selection_changed
		)
	if not _tactical_input_controller.command_rejected.is_connected(
		_on_command_rejected
	):
		_tactical_input_controller.command_rejected.connect(_on_command_rejected)
	if not _tactical_command_controller.command_accepted.is_connected(
		_on_command_accepted
	):
		_tactical_command_controller.command_accepted.connect(_on_command_accepted)

	if is_node_ready():
		_refresh_selection_display()
	return true


func get_tactical_input_controller() -> TacticalInputController:
	if not is_instance_valid(_tactical_input_controller):
		return null
	return _tactical_input_controller


func get_tactical_command_controller() -> TacticalCommandController:
	if not is_instance_valid(_tactical_command_controller):
		return null
	return _tactical_command_controller


func _disconnect_controllers() -> void:
	if is_instance_valid(_tactical_input_controller):
		if _tactical_input_controller.selected_ally_changed.is_connected(
			_on_selection_changed
		):
			_tactical_input_controller.selected_ally_changed.disconnect(
				_on_selection_changed
			)
		if _tactical_input_controller.selected_enemy_changed.is_connected(
			_on_selection_changed
		):
			_tactical_input_controller.selected_enemy_changed.disconnect(
				_on_selection_changed
			)
		if _tactical_input_controller.command_rejected.is_connected(
			_on_command_rejected
		):
			_tactical_input_controller.command_rejected.disconnect(
				_on_command_rejected
			)
	if is_instance_valid(_tactical_command_controller):
		if _tactical_command_controller.command_accepted.is_connected(
			_on_command_accepted
		):
			_tactical_command_controller.command_accepted.disconnect(
				_on_command_accepted
			)


func _refresh_selection_display() -> void:
	if not is_instance_valid(_selected_ally_label):
		return

	var ally: Combatant
	var enemy: Combatant
	if is_instance_valid(_tactical_input_controller):
		ally = _tactical_input_controller.get_selected_ally()
		enemy = _tactical_input_controller.get_selected_enemy()

	_selected_ally_label.text = (
		ALLY_PLACEHOLDER
		if ally == null
		else "Ally: %s" % _get_combatant_name(ally)
	)
	_selected_enemy_label.text = (
		ENEMY_PLACEHOLDER
		if enemy == null
		else "Enemy: %s" % _get_combatant_name(enemy)
	)

	var has_living_ally: bool = (
		is_instance_valid(ally)
		and ally.is_alive()
	)
	_hold_position_button.disabled = not has_living_ally
	_clear_command_button.disabled = not has_living_ally


func _on_selection_changed(_combatant: Combatant) -> void:
	_refresh_selection_display()


func _on_hold_position_pressed() -> void:
	if not is_instance_valid(_tactical_input_controller):
		_set_command_feedback("Hold Position is unavailable.")
		_hold_position_button.disabled = true
		return

	_tactical_input_controller.hold_selected_ally_position()


func _on_clear_command_pressed() -> void:
	if not is_instance_valid(_tactical_input_controller):
		_set_command_feedback("Clear Command is unavailable.")
		_clear_command_button.disabled = true
		return

	_tactical_input_controller.clear_selected_ally_command()


func _on_command_accepted(
	combatant: Combatant,
	command_type: StringName,
	target: Combatant
) -> void:
	match command_type:
		TacticalCommandController.COMMAND_FOCUS_TARGET:
			_set_command_feedback(
				"Focus set: %s -> %s."
				% [_get_combatant_name(combatant), _get_combatant_name(target)]
			)
		TacticalCommandController.COMMAND_HOLD_POSITION:
			_set_command_feedback(
				"Hold Position set for %s." % _get_combatant_name(combatant)
			)
		TacticalCommandController.COMMAND_CLEAR_COMMAND:
			_set_command_feedback(
				"Command cleared for %s." % _get_combatant_name(combatant)
			)
		TacticalCommandController.COMMAND_CLEAR_FOCUS:
			_set_command_feedback(
				"Command cleared for %s." % _get_combatant_name(combatant)
			)


func _on_command_rejected(
	combatant: Combatant,
	command_type: StringName,
	reason: StringName
) -> void:
	var command_name: String = "Command"
	if command_type == TacticalCommandController.COMMAND_FOCUS_TARGET:
		command_name = "Focus"
	elif command_type == TacticalCommandController.COMMAND_HOLD_POSITION:
		command_name = "Hold Position"
	elif (
		command_type == TacticalCommandController.COMMAND_CLEAR_COMMAND
		or command_type == TacticalCommandController.COMMAND_CLEAR_FOCUS
	):
		command_name = "Clear command"

	var message: String = "%s rejected" % command_name
	if is_instance_valid(combatant):
		message += " for %s" % _get_combatant_name(combatant)
	var reason_text: String = String(reason).replace("_", " ")
	if not reason_text.is_empty():
		message += ": %s" % reason_text
	message += "."
	_set_command_feedback(message)


func _get_combatant_name(candidate: Variant) -> String:
	if typeof(candidate) != TYPE_OBJECT or not is_instance_valid(candidate):
		return "Unknown combatant"
	if not (candidate is Combatant):
		return "Unknown combatant"

	var combatant: Combatant = candidate as Combatant
	var display_name: String = combatant.display_name.strip_edges()
	if display_name.is_empty():
		return "Unnamed combatant"
	return display_name


func _set_command_feedback(message: String) -> void:
	if is_instance_valid(_command_feedback_label):
		_command_feedback_label.text = message
