extends ProgressBar

var _combatant: Combatant
var _visual: Polygon2D
var _normal_visual_modulate: Color = Color.WHITE


func _ready() -> void:
	min_value = 0.0
	step = 1.0
	show_percentage = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_combatant = get_parent() as Combatant
	if not is_instance_valid(_combatant):
		visible = false
		push_error("CombatantHealthBar must be a child of a Combatant.")
		return

	_visual = _combatant.get_node_or_null("Visual") as Polygon2D
	if is_instance_valid(_visual):
		_normal_visual_modulate = _visual.modulate
	else:
		push_warning("CombatantHealthBar could not find the Combatant Visual node.")

	if not _combatant.health_changed.is_connected(_on_health_changed):
		_combatant.health_changed.connect(_on_health_changed)
	if not _combatant.combat_state_changed.is_connected(_on_combat_state_changed):
		_combatant.combat_state_changed.connect(_on_combat_state_changed)

	_on_health_changed(_combatant.current_health, _combatant.max_health)
	if _combatant.max_health > 0:
		_apply_defeat_presentation(_combatant.is_alive())


func _on_health_changed(current_health: int, maximum_health: int) -> void:
	if maximum_health <= 0:
		max_value = 1.0
		value = 0.0
		visible = false
		return

	min_value = 0.0
	max_value = maximum_health
	value = clampi(current_health, 0, maximum_health)
	visible = true


func _on_combat_state_changed(alive: bool, _permanently_dead: bool) -> void:
	_apply_defeat_presentation(alive)


func _apply_defeat_presentation(alive: bool) -> void:
	if not is_instance_valid(_visual) or _combatant.max_health <= 0:
		return

	if alive:
		_visual.modulate = _normal_visual_modulate
		return

	var defeated_modulate: Color = _normal_visual_modulate.darkened(0.55)
	defeated_modulate.a = _normal_visual_modulate.a * 0.6
	_visual.modulate = defeated_modulate
