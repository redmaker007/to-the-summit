extends RigidBody2D

const CARD_W: float = 140.0
const CARD_H: float = 65.0

var height_value: int = 1
var terrain: String = "snow"
var card_color: Color = Color.WHITE
var is_selected: bool = false
var is_placed: bool = false

const TERRAIN_COLORS: Dictionary = {
	"snow": Color(0.86, 0.93, 1.0),
	"rock": Color(0.58, 0.52, 0.46),
	"grass": Color(0.28, 0.72, 0.22)
}

const TERRAIN_DARK_COLORS: Dictionary = {
	"snow": Color(0.62, 0.78, 0.95),
	"rock": Color(0.38, 0.33, 0.28),
	"grass": Color(0.15, 0.50, 0.12)
}

signal card_clicked(card: Node)

func setup(h: int, t: String) -> void:
	height_value = h
	terrain = t
	card_color = TERRAIN_COLORS[terrain] if terrain in TERRAIN_COLORS else Color.WHITE
	freeze = true
	queue_redraw()

func _ready() -> void:
	card_color = TERRAIN_COLORS[terrain] if terrain in TERRAIN_COLORS else Color.WHITE
	gravity_scale = 0.4
	linear_damp = 7.0
	angular_damp = 14.0
	mass = 1.5
	contact_monitor = true
	max_contacts_reported = 4

	# Build collision shape if not present
	if find_child("CollisionShape2D") == null:
		var col = CollisionShape2D.new()
		col.name = "CollisionShape2D"
		var shape = RectangleShape2D.new()
		shape.size = Vector2(CARD_W - 4.0, CARD_H - 4.0)
		col.shape = shape
		add_child(col)

	queue_redraw()

func _input_event(_viewport: Viewport, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			emit_signal("card_clicked", self)

func _draw() -> void:
	var hw := CARD_W * 0.5
	var hh := CARD_H * 0.5
	var rect := Rect2(-hw, -hh, CARD_W, CARD_H)
	var dark: Color = TERRAIN_DARK_COLORS[terrain] if terrain in TERRAIN_DARK_COLORS else Color.GRAY

	# Rounded-rect approximation via filled rect
	draw_rect(rect, card_color)

	# Gradient strips (top = light, bottom = darker)
	for i in range(5):
		var strip_h := CARD_H / 5.0
		var t_val := float(i) / 4.0
		var strip_col := card_color.lerp(dark, t_val * 0.55)
		strip_col.a = 0.35
		draw_rect(Rect2(-hw, -hh + strip_h * i, CARD_W, strip_h + 1.0), strip_col)

	# Selection glow
	if is_selected:
		draw_rect(rect, Color(1.0, 0.92, 0.15, 0.45))
		draw_rect(rect, Color(1.0, 0.85, 0.0, 0.9), false, 4.0)

	# Border
	draw_rect(rect, Color(0.07, 0.07, 0.07, 0.92), false, 3.0)

	# Inner highlight top-left bevel
	draw_line(Vector2(-hw + 3, -hh + 3), Vector2(hw - 3, -hh + 3),
		Color(1.0, 1.0, 1.0, 0.35), 2.0)
	draw_line(Vector2(-hw + 3, -hh + 3), Vector2(-hw + 3, hh - 3),
		Color(1.0, 1.0, 1.0, 0.20), 2.0)

	# Terrain art
	_draw_terrain_art(dark)

	# Large height number
	var font := ThemeDB.fallback_font
	var fsize := 42
	var txt := str(height_value)
	var tsz := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
	var tx := -tsz.x * 0.5
	var ty := tsz.y * 0.3

	# Shadow
	draw_string(font, Vector2(tx + 2, ty + 2), txt,
		HORIZONTAL_ALIGNMENT_CENTER, -1, fsize, Color(0, 0, 0, 0.55))
	# Main number
	var num_col := Color(0.06, 0.06, 0.06) if terrain != "rock" else Color(0.96, 0.93, 0.88)
	draw_string(font, Vector2(tx, ty), txt,
		HORIZONTAL_ALIGNMENT_CENTER, -1, fsize, num_col)

	# Small terrain tag bottom-right
	var small_font_size := 11
	var tag := terrain.substr(0, 2).to_upper()
	draw_string(font, Vector2(hw - 24, hh - 5), tag,
		HORIZONTAL_ALIGNMENT_LEFT, -1, small_font_size, dark)

func _draw_terrain_art(accent: Color) -> void:
	var hw := CARD_W * 0.5
	var hh := CARD_H * 0.5
	match terrain:
		"snow":
			# Mini peaks bottom strip
			var peaks := [Vector2(-hw + 10, hh - 4),
				Vector2(-hw + 26, hh - 18),
				Vector2(-hw + 42, hh - 8),
				Vector2(-hw + 58, hh - 22),
				Vector2(-hw + 74, hh - 10),
				Vector2(-hw + 90, hh - 4)]
			for i in range(peaks.size() - 1):
				draw_line(peaks[i], peaks[i + 1], accent, 1.5)
		"rock":
			# Crack pattern
			var crack_col := accent
			crack_col.a = 0.7
			draw_line(Vector2(-20, -8), Vector2(-8, 6), crack_col, 1.5)
			draw_line(Vector2(-8, 6), Vector2(12, -2), crack_col, 1.5)
			draw_line(Vector2(-8, 6), Vector2(-4, 18), crack_col, 1.2)
			# Boulder dots
			draw_circle(Vector2(-30, 12), 4.0, accent)
			draw_circle(Vector2(28, -14), 3.0, accent)
		"grass":
			# Grass tufts row
			var grass_col := accent
			grass_col.a = 0.85
			for i in range(6):
				var gx := -hw + 14.0 + i * 22.0
				var gy := hh - 7.0
				draw_line(Vector2(gx, gy), Vector2(gx - 4, gy - 12), grass_col, 1.8)
				draw_line(Vector2(gx, gy), Vector2(gx, gy - 14), grass_col, 2.0)
				draw_line(Vector2(gx, gy), Vector2(gx + 4, gy - 12), grass_col, 1.8)

func place_with_wobble() -> void:
	is_placed = true
	freeze = false
	var impulse := Vector2(randf_range(-25.0, 25.0), randf_range(-20.0, 5.0))
	apply_central_impulse(impulse)
	apply_torque_impulse(randf_range(-40.0, 40.0))
