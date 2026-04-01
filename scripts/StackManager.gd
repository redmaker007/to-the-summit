extends Node2D

signal card_placed_on_stack(card_height: int)

@export var first_card_world_pos: Vector2 = Vector2(640, 500) ## World position where the first card lands
@export var stack_x_jitter: float = 8.0                       ## Max random X offset per card (natural wobble)

const CARD_H: float = 65.0
const CARD_W: float = 140.0

var cards: Array[Node] = []
var total_height: int = 0

var camera_ctrl: Node
var particle_mgr: Node
var audio_mgr: Node

# Ice cracking: track how long the top ice card has been exposed
var _top_ice_timer:  float = 0.0
const _ICE_CRACK_DELAY: float = 3.0  ## Seconds before top ice card starts cracking

func _ready() -> void:
	# Defer lookups so sibling nodes are ready
	call_deferred("_connect_siblings")

func _connect_siblings() -> void:
	camera_ctrl = get_node_or_null("/root/Main/Camera2D")
	particle_mgr = get_node_or_null("/root/Main/World/EffectLayer")
	audio_mgr    = get_node_or_null("/root/Main/Audio")

func _process(delta: float) -> void:
	_update_ice_cracking(delta)

func _update_ice_cracking(delta: float) -> void:
	if cards.is_empty():
		_top_ice_timer = 0.0
		return
	var top := cards[-1]
	if not is_instance_valid(top):
		_top_ice_timer = 0.0
		return
	# Top card must be ice AND not shielded by any tent in the stack
	if (top as Node).get("terrain") == "ice" and not _has_tent_in_stack():
		_top_ice_timer += delta
		if _top_ice_timer >= _ICE_CRACK_DELAY and not (top as Node).get("is_cracking"):
			(top as Node).call("start_cracking")
	else:
		_top_ice_timer = 0.0

## Returns true if any tent card exists anywhere in the stack (provides shelter).
func _has_tent_in_stack() -> bool:
	for c in cards:
		if is_instance_valid(c) and (c as Node).get("terrain") == "tent":
			return true
	return false

func add_card(card: Node) -> void:
	var container := $CardContainer
	# Stop ice cracking on the card about to be covered
	if not cards.is_empty():
		var prev_top := cards[-1]
		if is_instance_valid(prev_top) and prev_top.has_method("stop_cracking"):
			(prev_top as Node).call("stop_cracking")
	_top_ice_timer = 0.0
	container.add_child(card)

	# Calculate placement position in world space
	var place_pos: Vector2
	if cards.is_empty():
		place_pos = first_card_world_pos
	else:
		var top_card: Node = cards[-1]
		place_pos = top_card.global_position + Vector2(
			randf_range(-stack_x_jitter, stack_x_jitter),
			-CARD_H + 2.0
		)

	card.global_position = place_pos
	card.rotation = deg_to_rad(randf_range(-3.0, 3.0))

	# Optional: PinJoint2D between new card and card below
	if cards.size() > 0:
		_create_pin_joint(cards[-1], card, place_pos + Vector2(0, CARD_H * 0.5))

	cards.append(card)
	total_height += card.height_value

	# Wobble physics
	card.place_with_wobble()

	# Notify others
	emit_signal("card_placed_on_stack", card.height_value)

	if camera_ctrl and camera_ctrl.has_method("shake"):
		camera_ctrl.shake(0.35, 7.0)

	if particle_mgr and particle_mgr.has_method("play_at"):
		particle_mgr.play_at(place_pos, card.terrain)

	if audio_mgr and audio_mgr.has_method("play_place_sound"):
		audio_mgr.play_place_sound()

func get_top_position() -> Vector2:
	if cards.is_empty():
		return global_position
	return cards[-1].global_position

func get_cards_data_from_bottom() -> Array:
	var result: Array = []
	for card in cards:
		if is_instance_valid(card):
			result.append({
				"terrain":      card.terrain,
				"height_value": card.height_value,
				"is_tent":      card.terrain == "tent"
			})
	return result

func get_top_terrain() -> String:
	if cards.is_empty():
		return ""
	var top := cards[-1]
	if not is_instance_valid(top):
		return ""
	return (top as Node).get("terrain") as String

func hide_all_cards() -> void:
	for card in cards:
		if is_instance_valid(card):
			card.visible = false

## Lateral wind impulse. Upper cards receive more force to simulate wind loading.
## Tune: force_range 20–60 gives sway; > 100 risks collapse.
func apply_wind_gust() -> void:
	if cards.is_empty():
		return
	var dir := 1.0 if randf() > 0.5 else -1.0
	var n    := cards.size()
	for i in n:
		var card := cards[i]
		if not is_instance_valid(card):
			continue
		var height_ratio := float(i) / maxf(float(n - 1), 1.0)
		var fx := dir * randf_range(22.0, 55.0) * lerpf(0.25, 1.0, height_ratio)
		var fy := randf_range(-6.0, 6.0)   # tiny vertical turbulence
		(card as RigidBody2D).apply_central_impulse(Vector2(fx, fy))

func _create_pin_joint(body_a: Node, body_b: Node, pin_pos: Vector2) -> void:
	var container := $CardContainer
	var joint := PinJoint2D.new()
	container.add_child(joint)
	joint.global_position = pin_pos   # set after add_child so global_position is valid
	joint.softness = 2.0
	# NodePath is relative to the joint itself; both cards are siblings in CardContainer
	joint.node_a = joint.get_path_to(body_a)
	joint.node_b = joint.get_path_to(body_b)
