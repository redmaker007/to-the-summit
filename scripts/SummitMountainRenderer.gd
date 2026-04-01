class_name SummitMountainRenderer
extends Node2D

## Equilateral-triangle tessellation mountain renderer.
##
## Each card occupies exactly one row (counted from the top).
## Row k (0 = top) contains  2k + 1  triangles:  k+1 up-pointing (▲)  and  k down-pointing (▽).
## Total triangles for N cards: 1 + 3 + 5 + … + (2N-1) = N²
##
## Performance: all N² triangles are baked into a single ArrayMesh in setup().
## _draw() issues ONE draw_mesh call regardless of card count.
## Outline is drawn as 3 silhouette edges instead of N² polylines.

@export var triangle_side: float = 30.0   ## Edge length of every equilateral triangle
@export var outline_color: Color = Color(0.06, 0.06, 0.06, 0.50)
@export var outline_width: float = 1.0    ## 0 = no outlines

@export_group("Terrain Colours")
@export var color_snow:  Color = Color(0.86, 0.93, 1.0)
@export var color_rock:  Color = Color(0.58, 0.52, 0.46)
@export var color_grass: Color = Color(0.28, 0.72, 0.22)
@export var color_ice:   Color = Color(0.55, 0.88, 0.95)
@export var color_super: Color = Color(1.00, 0.85, 0.10)
@export var color_tent:  Color = Color(0.90, 0.27, 0.20)

@export_group("Tent Campfire")
@export var campfire_glow_size:      float = 14.0
@export var campfire_glow_intensity: float = 0.6

var cards_data: Array = []

# Single mesh built once in setup() — replaces the old per-triangle Array.
var _mesh: ArrayMesh = null

# Tent campfire state
var _tent_positions:    Array[Vector2] = []
var _particle_mgr:      Node           = null
var _tent_smoke_timer:  float          = 0.0
const _TENT_SMOKE_INTERVAL: float      = 0.38

# ── Lifecycle ────────────────────────────────────────────────────────

func _ready() -> void:
	_particle_mgr = get_node_or_null("/root/Main/World/EffectLayer")

func _process(delta: float) -> void:
	if _tent_positions.is_empty():
		return
	queue_redraw()
	if _particle_mgr == null:
		return
	_tent_smoke_timer += delta
	if _tent_smoke_timer >= _TENT_SMOKE_INTERVAL:
		_tent_smoke_timer = 0.0
		for local_pos in _tent_positions:
			_particle_mgr.play_tent_smoke(global_position + local_pos)

# ── Public API ───────────────────────────────────────────────────────

func setup(data: Array) -> void:
	cards_data = data.duplicate()
	_build_mesh()
	queue_redraw()

## Bounding rect in local space, used by CameraController for framing.
func get_rect() -> Rect2:
	var n := cards_data.size()
	if n == 0:
		return Rect2()
	var h_tri: float = triangle_side * sqrt(3.0) * 0.5
	var bw: float    = float(n) * triangle_side
	var ht: float    = float(n) * h_tri
	return Rect2(-bw * 0.5, -ht, bw, ht)

# ── Drawing ──────────────────────────────────────────────────────────

func _draw() -> void:
	# All N² triangles in one draw call
	if _mesh != null:
		draw_mesh(_mesh, null)

	# Silhouette outline: 3 edges of the outer triangle (replaces N² polylines)
	if outline_width > 0.0 and cards_data.size() > 0:
		var n     := cards_data.size()
		var s     := triangle_side
		var h_tri := s * sqrt(3.0) * 0.5
		var hw    := float(n) * s * 0.5
		var peak  := Vector2(0.0, -float(n) * h_tri)
		var bl    := Vector2(-hw, 0.0)
		var br    := Vector2(hw,  0.0)
		draw_line(peak, bl, outline_color, outline_width)
		draw_line(peak, br, outline_color, outline_width)
		draw_line(bl,   br, outline_color, outline_width)

	# Campfire glow at tent row centres (breathing)
	if not _tent_positions.is_empty():
		var t := Time.get_ticks_msec() * 0.001
		for pos in _tent_positions:
			var breath := 0.5 + 0.5 * sin(t * 1.8)
			var r := campfire_glow_size * (0.85 + 0.15 * breath)
			var a := campfire_glow_intensity * (0.60 + 0.40 * breath)
			draw_circle(pos, r,        Color(1.0, 0.50, 0.08, a * 0.45))
			draw_circle(pos, r * 0.40, Color(1.0, 0.82, 0.25, a * 0.70))

# ── Mesh construction ─────────────────────────────────────────────────
# Runs once in setup(). Bakes all N² triangles into a single ArrayMesh
# so _draw() can issue one draw_mesh call instead of N² draw_polygon calls.

func _build_mesh() -> void:
	_tent_positions.clear()
	var n := cards_data.size()
	if n == 0 or triangle_side <= 0.0:
		_mesh = null
		return

	var s:     float = triangle_side
	var h_tri: float = s * sqrt(3.0) * 0.5
	var apex_y: float = -float(n) * h_tri

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for k in n:
		var card_idx: int  = n - 1 - k
		var terrain: String = cards_data[card_idx].get("terrain", "rock")
		var col:      Color = _terrain_color(terrain)
		var dark_col: Color = col.darkened(0.12)

		if terrain == "tent":
			_tent_positions.append(Vector2(0.0, apex_y + (float(k) + 0.5) * h_tri))

		var dy_top: float = apex_y + float(k)     * h_tri
		var dy_bot: float = apex_y + float(k + 1) * h_tri
		var hw_top: float = float(k)     * s * 0.5
		var hw_bot: float = float(k + 1) * s * 0.5

		# ▲ Up-pointing triangles (k+1 per row)
		for j in range(k + 1):
			var x_left:  float = -hw_bot + float(j) * s
			var x_right: float = x_left + s
			var x_apex:  float = x_left + s * 0.5
			st.set_color(col); st.add_vertex(Vector3(x_left,  dy_bot, 0.0))
			st.set_color(col); st.add_vertex(Vector3(x_right, dy_bot, 0.0))
			st.set_color(col); st.add_vertex(Vector3(x_apex,  dy_top, 0.0))

		# ▽ Down-pointing triangles (k per row)
		for j in range(k):
			var x_tl:  float = -hw_top + float(j) * s
			var x_tr:  float = x_tl + s
			var x_bot: float = x_tl + s * 0.5
			st.set_color(dark_col); st.add_vertex(Vector3(x_tl,  dy_top, 0.0))
			st.set_color(dark_col); st.add_vertex(Vector3(x_tr,  dy_top, 0.0))
			st.set_color(dark_col); st.add_vertex(Vector3(x_bot, dy_bot, 0.0))

	_mesh = st.commit()

# ── Helpers ──────────────────────────────────────────────────────────

func _terrain_color(terrain: String) -> Color:
	match terrain:
		"snow":  return color_snow
		"rock":  return color_rock
		"grass": return color_grass
		"ice":   return color_ice
		"super": return color_super
		"tent":  return color_tent
	return Color.GRAY
