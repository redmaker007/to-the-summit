class_name GearButton
extends Button

## Gear-shaped settings icon, drawn entirely in code.
## Add to any Control container; connect its `pressed` signal.

@export var gear_color:  Color = Color(0.82, 0.80, 0.74, 0.88)
@export var hover_color: Color = Color(1.00, 0.90, 0.40, 1.00)
@export var gear_size:   float = 13.0  ## Outer body radius in px
@export var gear_teeth:  int   = 8

func _ready() -> void:
	flat = true
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var d := gear_size * 2.0 + 10.0
	custom_minimum_size = Vector2(d, d)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)

func _draw() -> void:
	var col    := hover_color if is_hovered() else gear_color
	var center := size * 0.5
	var r_body := gear_size
	var r_hub  := r_body * 0.40
	var tw     := r_body * 0.35   # tooth half-width (tangential)
	var th     := r_body * 0.36   # tooth half-height (radial)

	# Circular body
	draw_circle(center, r_body, col)

	# Rectangular teeth around the perimeter
	for i in gear_teeth:
		var a     := TAU * float(i) / float(gear_teeth)
		var fwd   := Vector2(cos(a), sin(a))
		var right := Vector2(-sin(a), cos(a))
		var tc    := center + fwd * (r_body + th * 0.15)
		var pts   := PackedVector2Array([
			tc - right * tw - fwd * th * 0.5,
			tc + right * tw - fwd * th * 0.5,
			tc + right * tw + fwd * th * 0.5,
			tc - right * tw + fwd * th * 0.5,
		])
		draw_colored_polygon(pts, col)

	# Dark centre hole
	draw_circle(center, r_hub, Color(0.08, 0.07, 0.12, 1.0))
