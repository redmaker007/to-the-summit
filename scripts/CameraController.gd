extends Camera2D

@export var zoom_out_per_card: float = 0.03          ## Zoom reduction each time a card is placed
@export var min_zoom_scale: float    = 0.55          ## Lowest zoom before win screen
@export var first_card_camera_pos: Vector2 = Vector2(640, 720) ## Camera world position when the first card lands

const FOLLOW_SPEED: float = 2.5
const DEFAULT_ZOOM: Vector2 = Vector2(1.4, 1.4)
const OVERVIEW_ZOOM: Vector2 = Vector2(0.45, 0.45)

# Computed at runtime from first_card_camera_pos and the actual first card Y
var _deck_offset_y: float = 220.0
var _first_card_placed: bool = false

var target_y: float = 0.0
var target_zoom: float = 1.4
var shake_timer: float = 0.0
var shake_intensity: float = 0.0
var is_overview: bool = false

var _tween: Tween
var _zoom_tween: Tween

func _ready() -> void:
	zoom = DEFAULT_ZOOM
	target_zoom = DEFAULT_ZOOM.x
	target_y = position.y
	call_deferred("_connect_stack_signal")

func _connect_stack_signal() -> void:
	var sm := get_node_or_null("/root/Main/World/StackArea")
	if sm and sm.has_signal("card_placed_on_stack"):
		sm.card_placed_on_stack.connect(_on_card_placed)

func _process(delta: float) -> void:
	if is_overview:
		return

	# Smooth follow
	var stack_mgr := get_node_or_null("/root/Main/World/StackArea")
	if stack_mgr and stack_mgr.cards.size() > 0:
		var top_pos: Vector2 = stack_mgr.get_top_position()
		target_y = top_pos.y + _deck_offset_y

	position.y = lerpf(position.y, target_y, FOLLOW_SPEED * delta)

	# Shake decay
	if shake_timer > 0.0:
		shake_timer -= delta
		offset = Vector2(
			randf_range(-shake_intensity, shake_intensity),
			randf_range(-shake_intensity, shake_intensity)
		)
	else:
		offset = Vector2.ZERO

func _on_card_placed(_card_height: int) -> void:
	if is_overview:
		return

	# First card: lock in the deck_offset from the exported camera position
	if not _first_card_placed:
		_first_card_placed = true
		var sm := get_node_or_null("/root/Main/World/StackArea")
		if sm and (sm.cards as Array).size() > 0:
			var first_card := (sm.cards as Array)[0] as Node2D
			_deck_offset_y = first_card_camera_pos.y - first_card.global_position.y
		target_y = first_card_camera_pos.y

	target_zoom = maxf(target_zoom - zoom_out_per_card, min_zoom_scale)
	if _zoom_tween and _zoom_tween.is_valid():
		_zoom_tween.kill()
	_zoom_tween = create_tween()
	_zoom_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_zoom_tween.tween_property(self, "zoom", Vector2(target_zoom, target_zoom), 0.4)

func shake(duration: float, intensity: float) -> void:
	shake_timer = duration
	shake_intensity = intensity

## Fly to frame a specific Node2D (e.g. SummitMountainRenderer).
## The node must expose get_rect() → Rect2 in local space.
func fly_to_overview_with_target(target_node: Node2D) -> void:
	is_overview = true
	if _tween and _tween.is_valid():
		_tween.kill()
	if _zoom_tween and _zoom_tween.is_valid():
		_zoom_tween.kill()

	# Bounding rect in local space (no scale assumed on the renderer)
	var local_rect: Rect2
	if target_node.has_method("get_rect"):
		local_rect = target_node.get_rect()
	else:
		local_rect = Rect2(-200.0, -400.0, 400.0, 400.0)

	var world_center: Vector2 = target_node.to_global(local_rect.get_center())

	# Compute zoom so the mountain fills ~80 % of the shorter viewport axis
	var vp: Vector2 = get_viewport_rect().size
	const FILL: float = 0.80
	var fit_zoom: float = minf(
		vp.x * FILL / local_rect.size.x,
		vp.y * FILL / local_rect.size.y
	)
	fit_zoom = clampf(fit_zoom, 0.15, 3.0)

	_tween = create_tween()
	_tween.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_property(self, "position", world_center, 1.8)
	_tween.parallel().tween_property(self, "zoom", Vector2(fit_zoom, fit_zoom), 2.0)

	shake(0.8, 15.0)

func fly_to_overview() -> void:
	is_overview = true

	# Cancel existing tween
	if _tween and _tween.is_valid():
		_tween.kill()

	var stack_mgr := get_node_or_null("/root/Main/World/StackArea")
	var center_y := position.y
	if stack_mgr and stack_mgr.cards.size() > 0:
		var top: Vector2 = stack_mgr.get_top_position()
		var bot :Vector2= stack_mgr.global_position
		center_y = (top.y + bot.y) * 0.5

	_tween = create_tween()
	_tween.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_property(self, "position:y", center_y, 1.8)
	_tween.parallel().tween_property(self, "zoom", OVERVIEW_ZOOM, 2.0)

	# Extra camera shake on win
	shake(0.8, 15.0)
