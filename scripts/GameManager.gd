extends Node

signal height_changed(total_height: int, cards_placed: int)
signal game_won(final_height: int)

const TARGET_HEIGHT: int   = 50
const HAND_SIZE: int       = 5

# Hand card dimensions in SCREEN pixels (UI space)
const CARD_W_UI: float     = 128.0
const CARD_H_UI: float     = 76.0
const CARD_GAP: float      = 16.0
const HAND_Y_SCREEN: float = 620.0   # Distance from top of screen

const TERRAIN_COLORS: Dictionary = {
	"snow": Color(0.86, 0.93, 1.0),
	"rock": Color(0.58, 0.52, 0.46),
	"grass": Color(0.28, 0.72, 0.22)
}
const TERRAIN_LABEL_COLORS: Dictionary = {
	"snow": Color(0.08, 0.08, 0.25),
	"rock": Color(0.95, 0.92, 0.88),
	"grass": Color(0.05, 0.18, 0.05)
}

var deck_data: Array[Dictionary]  = []
# Each slot: null  OR  {"data": {height, terrain}, "panel": Panel}
var hand_slots: Array             = []
var selected_slot: int            = -1   # -1 = nothing selected

var total_height: int  = 0
var cards_placed: int  = 0
var game_state: String = "playing"

var stack_mgr: Node
var cam_ctrl: Node
var particle_mgr: Node
var audio_mgr: Node
var card_scene: PackedScene

@onready var hud: Control         = $"../UI/HUD"
@onready var height_label: Label  = $"../UI/HUD/HeightLabel"
@onready var score_label: Label   = $"../UI/HUD/ScoreLabel"
@onready var target_label: Label  = $"../UI/HUD/TargetLabel"
@onready var game_over_panel: Control = $"../UI/GameOverPanel"
@onready var win_label: Label     = $"../UI/GameOverPanel/WinLabel"
@onready var restart_btn: Button  = $"../UI/GameOverPanel/RestartButton"

func _ready() -> void:
	card_scene   = preload("res://scenes/Card.tscn")
	stack_mgr    = $"../World/StackArea"
	cam_ctrl     = $"../Camera2D"
	particle_mgr = $"../World/EffectLayer"
	audio_mgr    = $"../Audio"

	hand_slots.resize(HAND_SIZE)
	hand_slots.fill(null)

	stack_mgr.card_placed_on_stack.connect(_on_card_placed_on_stack)
	restart_btn.pressed.connect(_restart_game)

	game_over_panel.hide()
	_generate_deck()
	_fill_hand()
	_update_ui()

# ── Deck ────────────────────────────────────────────────────────────

func _generate_deck() -> void:
	deck_data.clear()
	var terrains := ["snow", "rock", "grass"]
	for _rep in range(5):
		for h in range(1, 10):
			for t in terrains:
				deck_data.append({"height": h, "terrain": t})
	deck_data.shuffle()

func _pop_card_data() -> Dictionary:
	if deck_data.is_empty():
		_generate_deck()
	return deck_data.pop_back()

# ── Hand (UI space, always visible) ─────────────────────────────────

func _hand_x(slot: int) -> float:
	var total_w: float = HAND_SIZE * CARD_W_UI + (HAND_SIZE - 1) * CARD_GAP
	var start_x: float = (1280.0 - total_w) * 0.5
	return start_x + slot * (CARD_W_UI + CARD_GAP)

func _fill_hand() -> void:
	for i in HAND_SIZE:
		if hand_slots[i] == null:
			_spawn_hand_ui(i)

func _spawn_hand_ui(slot: int) -> void:
	var data := _pop_card_data()

	var panel := Panel.new()
	panel.size    = Vector2(CARD_W_UI, CARD_H_UI)
	panel.position = Vector2(_hand_x(slot), HAND_Y_SCREEN)

	# Card background style
	var style := StyleBoxFlat.new()
	style.bg_color = TERRAIN_COLORS[data.terrain] if data.terrain in TERRAIN_COLORS else Color.WHITE
	style.border_width_left   = 3
	style.border_width_right  = 3
	style.border_width_top    = 3
	style.border_width_bottom = 3
	style.border_color        = Color(0.08, 0.08, 0.08, 0.9)
	style.corner_radius_top_left     = 5
	style.corner_radius_top_right    = 5
	style.corner_radius_bottom_left  = 5
	style.corner_radius_bottom_right = 5
	panel.add_theme_stylebox_override("panel", style)

	# Height number label (centered)
	var lbl := Label.new()
	lbl.text = str(data["height"])
	lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	lbl.add_theme_font_size_override("font_size", 40)
	var lc: Color = TERRAIN_LABEL_COLORS[data.terrain] if data.terrain in TERRAIN_LABEL_COLORS else Color.BLACK
	lbl.add_theme_color_override("font_color", lc)
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	lbl.add_theme_constant_override("shadow_offset_x", 2)
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	panel.add_child(lbl)

	# Terrain tag (bottom-right)
	var tag := Label.new()
	tag.text = (data.terrain as String).substr(0, 2).to_upper()
	tag.add_theme_font_size_override("font_size", 11)
	tag.add_theme_color_override("font_color", lc)
	tag.position = Vector2(CARD_W_UI - 26.0, CARD_H_UI - 18.0)
	panel.add_child(tag)

	hud.add_child(panel)

	# Click handler via lambda (captures slot index)
	var s := slot   # capture copy
	panel.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
					and (event as InputEventMouseButton).pressed:
				_on_hand_panel_clicked(s)
	)

	hand_slots[slot] = {"data": data, "panel": panel}

func _remove_hand_slot(slot: int) -> void:
	var entry = hand_slots[slot]
	if entry != null and entry is Dictionary:
		var p: Panel = entry["panel"]
		if is_instance_valid(p):
			p.queue_free()
	hand_slots[slot] = null

# ── Selection ────────────────────────────────────────────────────────

func _on_hand_panel_clicked(slot: int) -> void:
	if game_state != "playing":
		return
	if hand_slots[slot] == null:
		return

	if selected_slot == slot:
		_deselect()
		return

	_deselect()
	selected_slot = slot
	_set_panel_selected(slot, true)

func _deselect() -> void:
	if selected_slot >= 0 and selected_slot < HAND_SIZE:
		_set_panel_selected(selected_slot, false)
	selected_slot = -1

func _set_panel_selected(slot: int, sel: bool) -> void:
	var entry = hand_slots[slot]
	if entry == null or not (entry is Dictionary):
		return
	var p: Panel = entry["panel"]
	if not is_instance_valid(p):
		return

	var style := StyleBoxFlat.new()
	var data: Dictionary = entry["data"]
	var base_col: Color = TERRAIN_COLORS[data.terrain] if data.terrain in TERRAIN_COLORS else Color.WHITE
	style.bg_color = base_col
	if sel:
		style.bg_color = base_col.lightened(0.15)
		style.border_color = Color(1.0, 0.9, 0.1, 1.0)
		style.border_width_left   = 4
		style.border_width_right  = 4
		style.border_width_top    = 4
		style.border_width_bottom = 4
	else:
		style.border_color = Color(0.08, 0.08, 0.08, 0.9)
		style.border_width_left   = 3
		style.border_width_right  = 3
		style.border_width_top    = 3
		style.border_width_bottom = 3
	style.corner_radius_top_left     = 5
	style.corner_radius_top_right    = 5
	style.corner_radius_bottom_left  = 5
	style.corner_radius_bottom_right = 5
	p.add_theme_stylebox_override("panel", style)

# ── Input: click in stack zone places card ───────────────────────────

func _input(event: InputEvent) -> void:
	if game_state != "playing" or selected_slot < 0:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var mp := get_viewport().get_mouse_position()
			if _is_in_stack_zone(mp):
				_place_selected_card()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_deselect()

func _is_in_stack_zone(screen_pos: Vector2) -> bool:
	return screen_pos.y < HAND_Y_SCREEN - 10.0

# ── Placement ────────────────────────────────────────────────────────

func _place_selected_card() -> void:
	if selected_slot < 0:
		return
	var slot := selected_slot
	var entry = hand_slots[slot]
	if entry == null or not (entry is Dictionary):
		_deselect()
		return

	var data: Dictionary = entry["data"]
	_deselect()
	_remove_hand_slot(slot)

	# Instantiate physics card — StackManager handles add_child internally
	var card: Node = card_scene.instantiate()
	card.setup(data["height"] as int, data["terrain"] as String)
	stack_mgr.add_card(card)

# ── Stack feedback ────────────────────────────────────────────────────

func _on_card_placed_on_stack(card_height: int) -> void:
	total_height += card_height
	cards_placed  += 1
	_update_ui()
	emit_signal("height_changed", total_height, cards_placed)
	get_tree().create_timer(0.3).timeout.connect(_fill_hand)
	if total_height >= TARGET_HEIGHT:
		_trigger_win()

# ── UI ────────────────────────────────────────────────────────────────

func _update_ui() -> void:
	height_label.text = "ALT  %d" % total_height
	score_label.text  = "×%d" % cards_placed
	target_label.text = "GOAL  %d" % TARGET_HEIGHT

# ── Win ───────────────────────────────────────────────────────────────

func _trigger_win() -> void:
	if game_state == "won":
		return
	game_state = "won"
	emit_signal("game_won", total_height)
	audio_mgr.play_win_sound()
	cam_ctrl.fly_to_overview()
	cam_ctrl.shake(1.2, 18.0)

	var positions: Array = []
	for c in stack_mgr.cards:
		if is_instance_valid(c):
			positions.append(c.global_position)
	particle_mgr.play_summit_burst(positions)

	await get_tree().create_timer(2.2).timeout
	win_label.text = "S U M M I T !\nHeight  %d / %d" % [total_height, TARGET_HEIGHT]
	game_over_panel.show()

# ── Restart ───────────────────────────────────────────────────────────

func _restart_game() -> void:
	get_tree().reload_current_scene()
