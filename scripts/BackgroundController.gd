extends Node2D

# ── Exports ───────────────────────────────────────────────────────────
@export var target_height: int = 50   ## climb_factor reaches 1.0 at this height

@export_group("Sky Colours")
@export var sky_warm: Array[Color] = [
	Color(0.01, 0.01, 0.06),   # top
	Color(0.04, 0.04, 0.18),
	Color(0.10, 0.08, 0.30),
	Color(0.30, 0.18, 0.28),
	Color(0.55, 0.32, 0.18)    # bottom
]
@export var sky_cold: Array[Color] = [
	Color(0.04, 0.02, 0.14),
	Color(0.18, 0.06, 0.36),
	Color(0.58, 0.14, 0.30),
	Color(0.96, 0.42, 0.10),
	Color(1.00, 0.72, 0.22)
]

# ── Mountain shape — normalised (x, y) fractions of viewport size ─────
# X: 0 = left edge, 1 = right edge.  Y: 0 = top, 1 = bottom.
# The two base corners (bottom-left / bottom-right) are always added automatically.
@export_group("Mountain Shape")
@export var mountain_far_ridge: Array[Vector2] = [
	Vector2(0.00, 0.64), Vector2(0.08, 0.56), Vector2(0.18, 0.62),
	Vector2(0.28, 0.50), Vector2(0.40, 0.60), Vector2(0.52, 0.54),
	Vector2(0.62, 0.62), Vector2(0.72, 0.51), Vector2(0.84, 0.59),
	Vector2(0.93, 0.55), Vector2(1.00, 0.63)
]
@export var mountain_near_ridge: Array[Vector2] = [
	Vector2(0.00, 0.76), Vector2(0.06, 0.66), Vector2(0.14, 0.74),
	Vector2(0.22, 0.58), Vector2(0.30, 0.72), Vector2(0.38, 0.63),
	Vector2(0.46, 0.70), Vector2(0.54, 0.60), Vector2(0.62, 0.73),
	Vector2(0.70, 0.65), Vector2(0.80, 0.76), Vector2(0.88, 0.62),
	Vector2(0.95, 0.74), Vector2(1.00, 0.80)
]

# ── Parallax factors — Vector2(x_ratio, y_ratio) ─────────────────────
# Formula: screen_offset = -camera_pos * factor
# Camera moves up → camera_pos.y more negative → offset.y positive → layer drifts down (lags behind)
const _PAR_STARS:         Vector2 = Vector2(0.004, 0.003)   # almost fixed — very far
const _PAR_MOUNTAIN_FAR:  Vector2 = Vector2(0.020, 0.012)   # subtle depth on far ridge
const _PAR_MOUNTAIN_NEAR: Vector2 = Vector2(0.045, 0.028)   # noticeably closer
const _PAR_CLOUDS:        Vector2 = Vector2(0.10,  0.07)    # mid-distance
const _PAR_EAGLE:         Vector2 = Vector2(0.07,  0.05)    # closer than clouds

# ── Sky gradient stops ────────────────────────────────────────────────
const _STOPS: Array[float] = [0.0, 0.22, 0.52, 0.76, 1.0]

# ── Pre-generated data ────────────────────────────────────────────────
var _star_data:  Array = []
var _cloud_data: Array = []   # [{center, puffs:[{off, r}]}]

# ── Eagle ─────────────────────────────────────────────────────────────
var _eagle_x:   float = -150.0
var _eagle_y:   float = 260.0
var _eagle_dir: int   = 1
const _EAGLE_SPEED: float = 55.0

# ── Satellite ─────────────────────────────────────────────────────────
var _satellite_x: float = -100.0
const _SAT_SPEED: float = 28.0

# ── Runtime ───────────────────────────────────────────────────────────
var climb_factor:  float   = 0.0
var _camera_pos:   Vector2 = Vector2.ZERO
var _time:         float   = 0.0
var _vp:           Vector2 = Vector2(1280.0, 720.0)

# ── Lifecycle ─────────────────────────────────────────────────────────

func _ready() -> void:
	_vp = get_viewport_rect().size
	_generate_stars()
	_generate_clouds()
	_eagle_y = _vp.y * 0.40
	call_deferred("_connect_signal")

func _connect_signal() -> void:
	var gm := get_node_or_null("/root/Main/GameManager")
	if gm and gm.has_signal("height_changed"):
		gm.height_changed.connect(_on_height_changed)

func _on_height_changed(total_height: int, _cards: int) -> void:
	climb_factor = clampf(float(total_height) / float(target_height), 0.0, 1.0)

func _process(delta: float) -> void:
	_time += delta

	# Camera position for parallax
	var cam := get_node_or_null("/root/Main/Camera2D")
	if cam:
		_camera_pos = (cam as Camera2D).global_position

	# Remove clouds whose screen position has drifted far off screen
	var cull := _vp.y * 0.5
	var i := _cloud_data.size() - 1
	while i >= 0:
		var sp: Vector2 = (_cloud_data[i]["world_pos"] as Vector2) - _camera_pos * _PAR_CLOUDS
		if sp.y > _vp.y + cull or sp.y < -cull or sp.x < -cull or sp.x > _vp.x + cull:
			_cloud_data.remove_at(i)
		i -= 1

	# Eagle flies when factor >= 0.6
	if climb_factor >= 0.6:
		_eagle_x += float(_eagle_dir) * _EAGLE_SPEED * delta
		if _eagle_x > _vp.x + 150.0:
			_eagle_x = -150.0
			_eagle_y = randf_range(_vp.y * 0.28, _vp.y * 0.52)
		elif _eagle_x < -150.0:
			_eagle_x = _vp.x + 150.0
			_eagle_y = randf_range(_vp.y * 0.28, _vp.y * 0.52)

	# Satellite drifts when factor >= 0.8
	if climb_factor >= 0.8:
		_satellite_x += _SAT_SPEED * delta
		if _satellite_x > _vp.x + 100.0:
			_satellite_x = -100.0

	queue_redraw()

# ── Generation ────────────────────────────────────────────────────────

func _generate_stars() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8675309
	for i in 90:
		_star_data.append({
			"x":       rng.randf(),
			"y":       rng.randf_range(0.0, 0.72),
			"r":       rng.randf_range(0.8, 2.2),
			"a":       rng.randf_range(0.5, 1.0),
			"twinkle": rng.randf()
		})

func _generate_clouds() -> void:
	_cloud_data.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	for i in 6:
		_cloud_data.append(_make_cloud(rng,
			rng.randf_range(80.0, _vp.x - 80.0),
			_vp.y - rng.randf_range(30.0, 110.0)))

func _make_cloud(rng: RandomNumberGenerator, wx: float, wy: float) -> Dictionary:
	var puffs: Array = []
	for _j in rng.randi_range(4, 7):
		puffs.append({
			"off": Vector2(rng.randf_range(-55.0, 55.0), rng.randf_range(-18.0, 10.0)),
			"r":   rng.randf_range(16.0, 36.0)
		})
	return {"world_pos": Vector2(wx, wy), "puffs": puffs}

# ── Draw ──────────────────────────────────────────────────────────────

func _draw() -> void:
	_draw_sky()
	if climb_factor >= 0.8:
		_draw_stars()
	_draw_mountain_silhouette()
	_draw_clouds()
	if climb_factor >= 0.6:
		_draw_eagle()
	if climb_factor >= 0.8:
		_draw_satellite()

# ── Sky gradient ──────────────────────────────────────────────────────

func _draw_sky() -> void:
	# Swap warm/cold direction: warm at 0 (sunset), cold at 1 (space)
	var band_colors: Array[Color] = []
	for i in _STOPS.size():
		band_colors.append(sky_cold[i].lerp(sky_warm[i], 1.0 - climb_factor))

	for i in range(_STOPS.size() - 1):
		var y0: float = _STOPS[i]       * _vp.y
		var y1: float = _STOPS[i + 1]   * _vp.y
		var c0: Color = band_colors[i]
		var c1: Color = band_colors[i + 1]
		draw_polygon(
			PackedVector2Array([
				Vector2(0.0,  y0), Vector2(_vp.x, y0),
				Vector2(_vp.x, y1), Vector2(0.0, y1)
			]),
			PackedColorArray([c0, c0, c1, c1])
		)

# ── Stars ─────────────────────────────────────────────────────────────

func _draw_stars() -> void:
	var alpha := clampf((_climb_factor_stars() - 0.8) / 0.2, 0.0, 1.0)
	var par_off := -_camera_pos * _PAR_STARS
	for star in _star_data:
		var twinkle := 0.7 + 0.3 * sin(_time * 1.8 + (star["twinkle"] as float) * TAU)
		var a := (star["a"] as float) * alpha * twinkle
		if a < 0.03:
			continue
		var pos := Vector2((star["x"] as float) * _vp.x,
						   (star["y"] as float) * _vp.y) + par_off
		draw_circle(pos, star["r"] as float, Color(1.0, 0.94, 0.82, a))

func _climb_factor_stars() -> float:
	return climb_factor   # separate accessor so it can be tuned independently

# ── Mountain silhouette ───────────────────────────────────────────────

func _draw_mountain_silhouette() -> void:
	var by := _vp.y
	# Mountains fade out slightly as you rise above them
	var fade := clampf(1.0 - (climb_factor - 0.5) / 0.5, 0.4, 1.0)

	# floor_y extends well below the visible screen so the bottom edge is never seen
	var floor_y := by * 2.0

	var far_off := -_camera_pos * _PAR_MOUNTAIN_FAR
	var far_col := Color(0.10, 0.06, 0.18, 0.60 * fade)
	var far_pts := PackedVector2Array()
	var far_w := _vp.x * 1.4   # 20 % bleed on each side
	var far_x0 := far_off.x - _vp.x * 0.2
	far_pts.append(Vector2(far_x0, floor_y + far_off.y))
	for v: Vector2 in mountain_far_ridge:
		far_pts.append(Vector2(far_x0 + v.x * far_w, far_off.y + v.y * by))
	far_pts.append(Vector2(far_x0 + far_w, floor_y + far_off.y))
	draw_colored_polygon(far_pts, far_col)

	var near_off := -_camera_pos * _PAR_MOUNTAIN_NEAR
	var near_col := Color(0.05, 0.03, 0.10, 0.88 * fade)
	var near_pts := PackedVector2Array()
	var near_w := _vp.x * 1.4
	var near_x0 := near_off.x - _vp.x * 0.2
	near_pts.append(Vector2(near_x0, floor_y + near_off.y))
	for v: Vector2 in mountain_near_ridge:
		near_pts.append(Vector2(near_x0 + v.x * near_w, near_off.y + v.y * by))
	near_pts.append(Vector2(near_x0 + near_w, floor_y + near_off.y))
	draw_colored_polygon(near_pts, near_col)

# ── Clouds ────────────────────────────────────────────────────────────

func _draw_clouds() -> void:
	for cloud in _cloud_data:
		var screen_pos: Vector2 = (cloud["world_pos"] as Vector2) - _camera_pos * _PAR_CLOUDS
		for puff in (cloud["puffs"] as Array):
			var p: Vector2 = screen_pos + (puff["off"] as Vector2)
			var r: float   = puff["r"]
			draw_circle(p, r, Color(1.0, 1.0, 1.0, 0.55))
			draw_circle(p + Vector2(0.0, -r * 0.3), r * 0.6, Color(1.0, 1.0, 1.0, 0.20))

# ── Eagle ─────────────────────────────────────────────────────────────

func _draw_eagle() -> void:
	var alpha := clampf((climb_factor - 0.60) / 0.08, 0.0, 1.0) \
			   * clampf(1.0 - (climb_factor - 0.78) / 0.06, 0.0, 1.0)
	if alpha < 0.01:
		return

	var par_off := -_camera_pos * _PAR_EAGLE
	var pos     := Vector2(_eagle_x, _eagle_y) + par_off
	var col     := Color(0.12, 0.12, 0.18, 0.75 * alpha)
	var span    := 26.0
	# Flapping wings: bob up when moving forward
	var bob     := sin(_time * 4.5) * 7.0

	draw_line(pos + Vector2(-span, bob - 6.0), pos, col, 2.5)
	draw_line(pos, pos + Vector2(span, bob - 6.0), col, 2.5)
	# Body dot
	draw_circle(pos, 2.0, col)

# ── Satellite ─────────────────────────────────────────────────────────

func _draw_satellite() -> void:
	var alpha := clampf((climb_factor - 0.80) / 0.12, 0.0, 1.0)
	if alpha < 0.01:
		return

	var pos := Vector2(_satellite_x, _vp.y * 0.11)
	var col := Color(0.78, 0.84, 0.92, 0.88 * alpha)
	var dim := col.darkened(0.15)

	# Body
	draw_rect(Rect2(pos + Vector2(-10.0, -4.0), Vector2(20.0, 8.0)), col)
	# Solar panels
	draw_rect(Rect2(pos + Vector2(-32.0, -2.5), Vector2(18.0, 5.0)), dim)
	draw_rect(Rect2(pos + Vector2( 14.0, -2.5), Vector2(18.0, 5.0)), dim)
	# Panel divider lines
	for ox in [-30.0, -24.0, -18.0, 16.0, 22.0, 28.0]:
		draw_line(pos + Vector2(ox, -2.5), pos + Vector2(ox, 2.5),
				  Color(0.0, 0.0, 0.0, 0.3 * alpha), 1.0)
	# Antenna
	draw_line(pos + Vector2(0.0, -4.0), pos + Vector2(0.0, -13.0), col, 1.0)
	draw_circle(pos + Vector2(0.0, -14.0), 1.5, col)
