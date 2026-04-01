extends RigidBody2D

const CARD_W: float = 140.0
const CARD_H: float = 65.0

var height_value: int = 1
var terrain: String = "snow"
var card_color: Color = Color.WHITE
var is_selected: bool = false
var is_placed: bool = false

var _smoke_timer:    float = 0.0
const _SMOKE_INTERVAL: float = 0.38  ## Seconds between tent smoke puffs

# Ice cracking state (set by StackManager after prolonged top-card exposure)
var is_cracking:        bool  = false
var crack_progress:     float = 0.0   ## 0.0 = pristine, 1.0 = fully cracked (visual)
var _crack_height_loss: float = 0.0   ## Accumulated height units lost (display only)
var _crack_lines:       Array = []    ## Pre-generated crack geometry [{start,end,branch_end}]

const TERRAIN_COLORS: Dictionary = {
	"snow":  Color(0.86, 0.93, 1.0),
	"rock":  Color(0.58, 0.52, 0.46),
	"grass": Color(0.28, 0.72, 0.22),
	"ice":   Color(0.55, 0.88, 0.95),
	"super": Color(1.00, 0.85, 0.10),
	"tent":  Color(0.90, 0.27, 0.20)
}

const TERRAIN_DARK_COLORS: Dictionary = {
	"snow":  Color(0.62, 0.78, 0.95),
	"rock":  Color(0.38, 0.33, 0.28),
	"grass": Color(0.15, 0.50, 0.12),
	"ice":   Color(0.25, 0.62, 0.78),
	"super": Color(0.82, 0.52, 0.00),
	"tent":  Color(0.70, 0.15, 0.10)
}

@export_group("Tent Campfire")
@export var campfire_glow_size:      float = 120.0  ## Glow circle radius (card-local px)
@export var campfire_glow_intensity: float = 0.6    ## Peak glow alpha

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

func _process(delta: float) -> void:
	# Tent campfire: continuous smoke while resting
	if terrain == "tent" and is_placed:
		queue_redraw()
		_smoke_timer += delta
		if _smoke_timer >= _SMOKE_INTERVAL:
			_smoke_timer = 0.0
			var pm := get_node_or_null("/root/Main/World/EffectLayer")
			if pm and pm.has_method("play_tent_smoke"):
				pm.play_tent_smoke(global_position + Vector2(0.0, -CARD_H * 0.30))

	# Ice cracking: deteriorate when exposed as top card
	if is_cracking and terrain == "ice":
		crack_progress = minf(1.0, crack_progress + delta / 6.0)   # ~6 s to fully cracked
		_crack_height_loss = minf(float(height_value - 1), _crack_height_loss + 0.5 * delta)
		queue_redraw()

func start_cracking() -> void:
	if terrain != "ice" or is_cracking:
		return
	is_cracking = true
	_crack_height_loss = 0.0
	# Pre-generate deterministic crack geometry so _draw() stays fast
	_crack_lines.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = height_value * 7919 + 12345
	var hw := CARD_W * 0.5
	var hh := CARD_H * 0.5
	for _i in 6:
		var cx   := rng.randf_range(-hw * 0.55, hw * 0.55)
		var cy   := rng.randf_range(-hh * 0.55, hh * 0.55)
		var len  := rng.randf_range(14.0, 30.0)
		var ang  := rng.randf_range(0.0, TAU)
		var dir  := Vector2(cos(ang), sin(ang))
		var mid  := Vector2(cx, cy) + dir * len * 0.55
		var bdir := dir.rotated(rng.randf_range(-0.9, 0.9))
		_crack_lines.append({
			"start":      Vector2(cx, cy),
			"end":        Vector2(cx, cy) + dir * len,
			"branch_end": mid + bdir * len * 0.45
		})

func stop_cracking() -> void:
	is_cracking = false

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

	# Large height number (shows reduced value when ice is cracking)
	var font := ThemeDB.fallback_font
	var fsize := 42
	var txt := str(height_value - int(_crack_height_loss)) if is_cracking else str(height_value)
	var tsz := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
	var tx := -tsz.x * 0.5
	var ty := tsz.y * 0.3

	# Shadow
	draw_string(font, Vector2(tx + 2, ty + 2), txt,
		HORIZONTAL_ALIGNMENT_CENTER, -1, fsize, Color(0, 0, 0, 0.55))
	# Main number
	var num_col := Color(0.12, 0.05, 0.00) if terrain == "super" \
		else (Color(0.96, 0.93, 0.88) if terrain == "rock" \
		else (Color(0.04, 0.22, 0.35) if terrain == "ice" \
		else (Color(1.00, 0.94, 0.90) if terrain == "tent" \
		else Color(0.06, 0.06, 0.06))))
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
		"ice":
			# Hex snowflake — 6 arms with cross-ticks
			var ic := accent
			ic.a = 0.85
			for i in range(6):
				var angle := PI / 3.0 * i
				var dir   := Vector2(cos(angle), sin(angle))
				draw_line(Vector2.ZERO, dir * 20.0, ic, 1.8)
				var mid  := dir * 12.0
				var perp := Vector2(-dir.y, dir.x) * 5.0
				draw_line(mid - perp, mid + perp, ic, 1.5)
			draw_circle(Vector2.ZERO, 3.0, ic)
			# Crack lines revealed progressively as crack_progress advances
			if is_cracking and crack_progress > 0.0 and not _crack_lines.is_empty():
				var num_visible := mini(_crack_lines.size(),
					1 + int(crack_progress * float(_crack_lines.size())))
				var crack_alpha := minf(1.0, crack_progress * 2.0) * 0.85
				var cc := Color(0.12, 0.22, 0.42, crack_alpha)
				for ci in num_visible:
					var cl = _crack_lines[ci]
					draw_line(cl["start"], cl["end"], cc, 1.8)
					var branch_start: Vector2 = cl["start"].lerp(cl["end"], 0.55)
					draw_line(branch_start, cl["branch_end"], cc, 1.2)
		"super":
			# 8-pointed sparkle
			var sc := accent
			sc.a = 0.9
			for i in range(8):
				var angle := PI * 0.25 * i
				var tip   := Vector2(cos(angle), sin(angle)) * 24.0
				var base  := Vector2(cos(angle), sin(angle)) * 8.0
				draw_line(base, tip, sc, 2.5)
			# Centre dot
			draw_circle(Vector2.ZERO, 4.5, sc)
		"tent":
			# Breathing campfire glow (orange halo)
			var t := Time.get_ticks_msec() * 0.001
			var breath := 0.5 + 0.5 * sin(t * 2.0)
			var glow_r := campfire_glow_size * (0.85 + 0.15 * breath)
			var glow_a := campfire_glow_intensity * (0.65 + 0.35 * breath)
			draw_circle(Vector2(0.0, hh - 8.0), glow_r * 0.45,
				Color(1.0, 0.50, 0.08, glow_a * 0.22))
			draw_circle(Vector2(0.0, hh - 8.0), glow_r * 0.20,
				Color(1.0, 0.78, 0.20, glow_a * 0.45))
			# Tent silhouette (triangle + door)
			var tc := Color(1.0, 0.94, 0.90, 0.88)
			var bx := 0.0
			var by := hh - 4.0
			var tw := 44.0
			var th := 26.0
			draw_line(Vector2(bx - tw * 0.5, by), Vector2(bx, by - th), tc, 2.5)
			draw_line(Vector2(bx, by - th), Vector2(bx + tw * 0.5, by), tc, 2.5)
			draw_line(Vector2(bx - tw * 0.5, by), Vector2(bx + tw * 0.5, by), tc, 2.0)
			# Door arch
			draw_arc(Vector2(bx, by), 7.5, PI, 0.0, 8, accent.lightened(0.3), 1.5)

func place_with_wobble() -> void:
	is_placed = true
	freeze = false
	var impulse := Vector2(randf_range(-25.0, 25.0), randf_range(-20.0, 5.0))
	apply_central_impulse(impulse)
	apply_torque_impulse(randf_range(-40.0, 40.0))
