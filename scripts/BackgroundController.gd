extends Node2D

# climb_factor: 0.0 = ground level warm sunset, 1.0 = summit cold night
var climb_factor: float = 0.0
var _star_data: Array = []   # pre-generated star positions

const TARGET_HEIGHT: int = 50

# Sunset warm palette (bottom of sky = horizon, top = high altitude)
const PALETTE_WARM: Array = [
	Color(0.04, 0.02, 0.14),   # top — deep indigo
	Color(0.18, 0.06, 0.36),   # upper — dark violet
	Color(0.58, 0.14, 0.30),   # mid — crimson-magenta
	Color(0.96, 0.42, 0.10),   # lower — burnt orange
	Color(1.00, 0.72, 0.22)    # bottom — warm golden horizon
]

# High-altitude cold palette (as climb_factor → 1)
const PALETTE_COLD: Array = [
	Color(0.01, 0.01, 0.06),   # top — near black
	Color(0.04, 0.04, 0.18),   # upper — deep navy
	Color(0.10, 0.08, 0.30),   # mid — dark purple
	Color(0.30, 0.18, 0.28),   # lower — dusty mauve
	Color(0.55, 0.32, 0.18)    # bottom — muted amber
]

const STOPS: Array = [0.0, 0.22, 0.52, 0.76, 1.0]

func _ready() -> void:
	_generate_stars()
	call_deferred("_connect_signal")

func _process(_delta: float) -> void:
	# Re-draw every frame only when stars are visible (twinkling)
	if climb_factor > 0.05:
		queue_redraw()

func _connect_signal() -> void:
	var gm := get_node_or_null("/root/Main/GameManager")
	if gm and gm.has_signal("height_changed"):
		gm.height_changed.connect(_on_height_changed)

func _on_height_changed(total_height: int, _cards: int) -> void:
	climb_factor = clampf(float(total_height) / TARGET_HEIGHT, 0.0, 1.0)
	queue_redraw()

func _generate_stars() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8675309
	for i in 80:
		_star_data.append({
			"x":    rng.randf(),
			"y":    rng.randf_range(0.0, 0.65),
			"r":    rng.randf_range(0.8, 2.2),
			"a":    rng.randf_range(0.5, 1.0),
			"twinkle": rng.randf()
		})

func _draw() -> void:
	var vp := get_viewport_rect().size
	_draw_sky(vp)
	_draw_stars(vp)
	_draw_mountain_silhouette(vp)

# ── Sky gradient ────────────────────────────────────────────────────
func _draw_sky(vp: Vector2) -> void:
	var band_colors: Array[Color] = []
	for i in STOPS.size():
		var cw: Color = PALETTE_WARM[i]
		var cc: Color = PALETTE_COLD[i]
		band_colors.append(cw.lerp(cc, climb_factor))

	for i in range(STOPS.size() - 1):
		var y0 :float= STOPS[i] * vp.y
		var y1 :float= STOPS[i + 1] * vp.y
		var c0: Color = band_colors[i]
		var c1: Color = band_colors[i + 1]
		# Per-vertex colored quad → smooth gradient band
		var verts := PackedVector2Array([
			Vector2(0.0, y0), Vector2(vp.x, y0),
			Vector2(vp.x, y1), Vector2(0.0, y1)
		])
		var cols := PackedColorArray([c0, c0, c1, c1])
		draw_polygon(verts, cols)

# ── Stars ────────────────────────────────────────────────────────────
func _draw_stars(vp: Vector2) -> void:
	# Stars appear when climbing higher
	var base_alpha := 0.08 + climb_factor * 0.75
	var t := Time.get_ticks_msec() * 0.001
	for star in _star_data:
		var twinkle := 0.7 + 0.3 * sin(t * 1.8 + (star["twinkle"] as float) * TAU)
		var a := (star["a"] as float) * base_alpha * twinkle
		if a < 0.03:
			continue
		var pos := Vector2((star["x"] as float) * vp.x, (star["y"] as float) * vp.y)
		var radius: float = star["r"]
		draw_circle(pos, radius, Color(1.0, 0.94, 0.82, a))

# ── Mountain silhouette ─────────────────────────────────────────────
func _draw_mountain_silhouette(vp: Vector2) -> void:
	var by := vp.y
	# Darker as player climbs (mountains become silhouettes)
	var m_col := Color(0.05, 0.03, 0.10, 0.88)

	# Far range (slightly lighter, behind)
	var far_col := Color(0.10, 0.06, 0.18, 0.60)
	var far_pts := PackedVector2Array([
		Vector2(0, by),
		Vector2(0, by * 0.64),
		Vector2(vp.x * 0.08, by * 0.56),
		Vector2(vp.x * 0.18, by * 0.62),
		Vector2(vp.x * 0.28, by * 0.50),
		Vector2(vp.x * 0.40, by * 0.60),
		Vector2(vp.x * 0.52, by * 0.54),
		Vector2(vp.x * 0.62, by * 0.62),
		Vector2(vp.x * 0.72, by * 0.51),
		Vector2(vp.x * 0.84, by * 0.59),
		Vector2(vp.x * 0.93, by * 0.55),
		Vector2(vp.x,        by * 0.63),
		Vector2(vp.x, by)
	])
	draw_colored_polygon(far_pts, far_col)

	# Near range (dark, foreground)
	var near_pts := PackedVector2Array([
		Vector2(0, by),
		Vector2(0, by * 0.76),
		Vector2(vp.x * 0.06, by * 0.66),
		Vector2(vp.x * 0.14, by * 0.74),
		Vector2(vp.x * 0.22, by * 0.58),   # peak
		Vector2(vp.x * 0.30, by * 0.72),
		Vector2(vp.x * 0.38, by * 0.63),
		Vector2(vp.x * 0.46, by * 0.70),
		Vector2(vp.x * 0.54, by * 0.60),   # peak
		Vector2(vp.x * 0.62, by * 0.73),
		Vector2(vp.x * 0.70, by * 0.65),
		Vector2(vp.x * 0.80, by * 0.76),
		Vector2(vp.x * 0.88, by * 0.62),   # peak
		Vector2(vp.x * 0.95, by * 0.74),
		Vector2(vp.x,        by * 0.80),
		Vector2(vp.x, by)
	])
	draw_colored_polygon(near_pts, m_col)
