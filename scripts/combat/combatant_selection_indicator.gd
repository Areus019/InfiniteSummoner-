extends Node2D
class_name CombatantSelectionIndicator

const RING_RADIUS: float = 24.0
const RING_POINT_COUNT: int = 32
const RING_WIDTH: float = 2.0

var _is_selected: bool = false
var _indicator_color: Color = Color.WHITE


func _ready() -> void:
	visible = false


func set_selected(selected: bool, indicator_color: Color) -> void:
	_is_selected = selected
	_indicator_color = indicator_color
	visible = selected
	queue_redraw()


func _draw() -> void:
	if not _is_selected:
		return

	draw_arc(
		Vector2.ZERO,
		RING_RADIUS,
		0.0,
		TAU,
		RING_POINT_COUNT,
		_indicator_color,
		RING_WIDTH,
		true
	)
