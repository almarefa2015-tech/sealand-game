class_name HandPointer
extends Control
## A cartoon pointing hand drawn in code. Its fingertip is the node's origin,
## pointing down, so you place it just above the thing the player should press.

const SKIN := Color(1.0, 0.86, 0.66)
const EDGE := Color(0.12, 0.08, 0.05)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100


func _draw() -> void:
	# outline first (slightly bigger shapes), then the fill on top
	_hand(EDGE, 3.0)
	_hand(SKIN, 0.0)
	# knuckle lines
	draw_line(Vector2(-9, -34), Vector2(-9, -26), EDGE, 2.0)
	draw_line(Vector2(9, -34), Vector2(9, -26), EDGE, 2.0)


func _hand(col: Color, grow: float) -> void:
	# pointing finger
	draw_rect(Rect2(-7 - grow, -46 - grow, 14 + grow * 2, 40 + grow), col)
	draw_circle(Vector2(0, -6), 7 + grow, col)
	# palm
	draw_circle(Vector2(0, -52), 22 + grow, col)
	# folded fingers
	for i in 3:
		draw_circle(Vector2(-14 + i * 14, -70), 8 + grow, col)
	# thumb
	draw_circle(Vector2(-22, -48), 8 + grow, col)
