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

func _ready() -> void:
	# Defer lookups so sibling nodes are ready
	call_deferred("_connect_siblings")

func _connect_siblings() -> void:
	camera_ctrl = get_node_or_null("/root/Main/Camera2D")
	particle_mgr = get_node_or_null("/root/Main/World/EffectLayer")
	audio_mgr    = get_node_or_null("/root/Main/Audio")

func add_card(card: Node) -> void:
	var container := $CardContainer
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

func _create_pin_joint(body_a: Node, body_b: Node, pin_pos: Vector2) -> void:
	var container := $CardContainer
	var joint := PinJoint2D.new()
	container.add_child(joint)
	joint.global_position = pin_pos   # set after add_child so global_position is valid
	joint.softness = 2.0
	# NodePath is relative to the joint itself; both cards are siblings in CardContainer
	joint.node_a = joint.get_path_to(body_a)
	joint.node_b = joint.get_path_to(body_b)
