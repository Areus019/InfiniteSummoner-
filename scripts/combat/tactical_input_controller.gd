extends Node
class_name TacticalInputController

signal selected_ally_changed(ally: Combatant)
signal selected_enemy_changed(enemy: Combatant)
signal command_rejected(
	combatant: Combatant,
	command_type: StringName,
	reason: StringName
)

const SELECTED_ALLY_COLOR: Color = Color(0.25, 0.85, 1.0)
const SELECTED_ENEMY_COLOR: Color = Color(1.0, 0.45, 0.2)

var _tactical_command_controller: TacticalCommandController
var _selected_ally: Combatant
var _selected_enemy: Combatant


func set_tactical_command_controller(controller: Variant) -> bool:
	if typeof(controller) != TYPE_OBJECT or not is_instance_valid(controller):
		return false
	if not (controller is TacticalCommandController):
		return false

	var valid_controller: TacticalCommandController = (
		controller as TacticalCommandController
	)
	if _tactical_command_controller == valid_controller:
		return true

	if is_instance_valid(_tactical_command_controller):
		if _tactical_command_controller.command_rejected.is_connected(
			_on_command_rejected
		):
			_tactical_command_controller.command_rejected.disconnect(
				_on_command_rejected
			)

	_tactical_command_controller = valid_controller
	if not _tactical_command_controller.command_rejected.is_connected(
		_on_command_rejected
	):
		_tactical_command_controller.command_rejected.connect(_on_command_rejected)
	return true


func get_tactical_command_controller() -> TacticalCommandController:
	if not is_instance_valid(_tactical_command_controller):
		return null
	return _tactical_command_controller


func register_combatant_input(combatant: Variant) -> bool:
	var valid_combatant: Combatant = _get_valid_combatant(combatant)
	if not is_instance_valid(valid_combatant) or not valid_combatant.is_inside_tree():
		return false

	var hitbox: Area2D = valid_combatant.get_node_or_null(
		"TacticalInputHitbox"
	) as Area2D
	var indicator: CombatantSelectionIndicator = valid_combatant.get_node_or_null(
		"SelectionIndicator"
	) as CombatantSelectionIndicator
	if (
		not is_instance_valid(hitbox)
		or not is_instance_valid(indicator)
		or not hitbox.input_pickable
		or hitbox.collision_layer == 0
	):
		return false

	var input_callback: Callable = Callable(
		self,
		"_on_hitbox_input_event"
	).bind(valid_combatant)
	if not hitbox.input_event.is_connected(input_callback):
		hitbox.input_event.connect(input_callback)

	var state_callback: Callable = Callable(
		self,
		"_on_combatant_state_changed"
	).bind(valid_combatant)
	if not valid_combatant.combat_state_changed.is_connected(state_callback):
		valid_combatant.combat_state_changed.connect(state_callback)

	var tree_exiting_callback: Callable = Callable(
		self,
		"_on_combatant_tree_exiting"
	).bind(valid_combatant)
	if not valid_combatant.tree_exiting.is_connected(tree_exiting_callback):
		valid_combatant.tree_exiting.connect(tree_exiting_callback)

	return true


func select_ally(combatant: Variant) -> bool:
	if not _is_selectable_combatant(combatant, Combatant.Faction.ALLY):
		return false

	_set_selected_ally(combatant as Combatant)
	return true


func select_enemy(combatant: Variant) -> bool:
	if not _is_selectable_combatant(combatant, Combatant.Faction.ENEMY):
		return false

	var enemy: Combatant = combatant as Combatant
	_set_selected_enemy(enemy)
	var ally: Combatant = get_selected_ally()
	if ally == null:
		return true
	if not is_instance_valid(_tactical_command_controller):
		_emit_command_rejected(
			ally,
			TacticalCommandController.COMMAND_FOCUS_TARGET,
			&"command_controller_unavailable"
		)
		return false

	return _tactical_command_controller.issue_focus_target_command(ally, enemy)


func hold_selected_ally_position() -> bool:
	var ally: Combatant = _get_selected_ally_for_command(
		TacticalCommandController.COMMAND_HOLD_POSITION
	)
	if not is_instance_valid(ally):
		return false

	return _tactical_command_controller.issue_hold_position_command(ally)


func clear_selected_ally_command() -> bool:
	var ally: Combatant = _get_selected_ally_for_command(
		TacticalCommandController.COMMAND_CLEAR_COMMAND
	)
	if not is_instance_valid(ally):
		return false

	return _tactical_command_controller.issue_clear_command(ally)


func clear_selected_ally_focus() -> bool:
	var ally: Combatant = _get_selected_ally_for_command(
		TacticalCommandController.COMMAND_CLEAR_FOCUS
	)
	if not is_instance_valid(ally):
		return false

	return _tactical_command_controller.issue_clear_focus_command(ally)


func _get_selected_ally_for_command(
	command_type: StringName
) -> Combatant:
	var ally: Combatant = get_selected_ally()
	if ally == null:
		_emit_command_rejected(
			null,
			command_type,
			&"no_selected_ally"
		)
		return null
	if not is_instance_valid(_tactical_command_controller):
		_emit_command_rejected(
			ally,
			command_type,
			&"command_controller_unavailable"
		)
		return null

	return ally


func get_selected_ally() -> Combatant:
	if not _is_selectable_combatant(_selected_ally, Combatant.Faction.ALLY):
		_set_selected_ally(null)
		return null
	return _selected_ally


func get_selected_enemy() -> Combatant:
	if not _is_selectable_combatant(_selected_enemy, Combatant.Faction.ENEMY):
		_set_selected_enemy(null)
		return null
	return _selected_enemy


func _on_hitbox_input_event(
	_viewport: Viewport,
	event: InputEvent,
	_shape_index: int,
	combatant: Combatant
) -> void:
	if not is_instance_valid(combatant):
		return

	var is_tap: bool = false
	if event is InputEventScreenTouch:
		var touch_event: InputEventScreenTouch = event as InputEventScreenTouch
		is_tap = touch_event.pressed and not touch_event.canceled
	elif event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		is_tap = (
			mouse_event.pressed
			and not mouse_event.canceled
			and mouse_event.button_index == MOUSE_BUTTON_LEFT
		)

	if not is_tap:
		return
	if combatant.faction == Combatant.Faction.ALLY:
		select_ally(combatant)
	elif combatant.faction == Combatant.Faction.ENEMY:
		select_enemy(combatant)


func _on_combatant_state_changed(
	alive: bool,
	_permanently_dead: bool,
	combatant: Combatant
) -> void:
	if alive:
		return
	_clear_selection_for(combatant)


func _on_combatant_tree_exiting(combatant: Combatant) -> void:
	_clear_selection_for(combatant)


func _on_command_rejected(
	combatant: Combatant,
	command_type: StringName,
	reason: StringName
) -> void:
	command_rejected.emit(combatant, command_type, reason)


func _get_valid_combatant(candidate: Variant) -> Combatant:
	if typeof(candidate) != TYPE_OBJECT or not is_instance_valid(candidate):
		return null
	if not (candidate is Combatant):
		return null
	return candidate as Combatant


func _is_selectable_combatant(
	candidate: Variant,
	expected_faction: Combatant.Faction
) -> bool:
	var combatant: Combatant = _get_valid_combatant(candidate)
	if not is_instance_valid(combatant):
		return false
	return (
		combatant.is_inside_tree()
		and combatant.is_alive()
		and combatant.faction == expected_faction
	)


func _set_selected_ally(combatant: Combatant) -> void:
	if _selected_ally == combatant:
		return

	_set_selection_indicator(_selected_ally, false, SELECTED_ALLY_COLOR)
	_selected_ally = combatant
	_set_selection_indicator(_selected_ally, true, SELECTED_ALLY_COLOR)
	selected_ally_changed.emit(combatant)


func _set_selected_enemy(combatant: Combatant) -> void:
	if _selected_enemy == combatant:
		return

	_set_selection_indicator(_selected_enemy, false, SELECTED_ENEMY_COLOR)
	_selected_enemy = combatant
	_set_selection_indicator(_selected_enemy, true, SELECTED_ENEMY_COLOR)
	selected_enemy_changed.emit(combatant)


func _set_selection_indicator(
	candidate: Variant,
	selected: bool,
	indicator_color: Color
) -> void:
	var combatant: Combatant = _get_valid_combatant(candidate)
	if not is_instance_valid(combatant):
		return

	var indicator: CombatantSelectionIndicator = combatant.get_node_or_null(
		"SelectionIndicator"
	) as CombatantSelectionIndicator
	if is_instance_valid(indicator):
		indicator.set_selected(selected, indicator_color)


func _clear_selection_for(combatant: Combatant) -> void:
	if _selected_ally == combatant:
		_set_selected_ally(null)
	if _selected_enemy == combatant:
		_set_selected_enemy(null)


func _emit_command_rejected(
	combatant: Combatant,
	command_type: StringName,
	reason: StringName
) -> void:
	command_rejected.emit(combatant, command_type, reason)
