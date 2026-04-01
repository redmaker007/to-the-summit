extends Node

signal height_changed(total_height: int, cards_placed: int)
signal game_won(final_height: int)

const RULE_THRESHOLD: int     = 50   # Phase 2 activates once total_height crosses this
const CHECKPOINT_EVERY: int   = 5    # Cards per checkpoint in phase 2
const CHECKPOINT_MODULO: int  = 10   # Height must be divisible by this at each checkpoint
const HAND_SIZE: int          = 5
@export var card_deal_delay: float = 0.3   ## Seconds before a new card slides into the hand

@export_group("Layout")
@export var height_label_pos:   Vector2 = Vector2(560, 16)    ## Screen position of the altitude readout
@export var settings_btn_pos:   Vector2 = Vector2(1210.0, 14.0) ## Gear icon top-left position
@export var settings_panel_pos: Vector2 = Vector2(440.0, 210.0) ## Settings panel top-left position

# Hand card dimensions in SCREEN pixels (UI space)
const CARD_W_UI: float     = 128.0
const CARD_H_UI: float     = 76.0
const CARD_GAP: float      = 16.0
const HAND_Y_SCREEN: float = 620.0   # Distance from top of screen

const TERRAIN_COLORS: Dictionary = {
	"snow":  Color(0.86, 0.93, 1.0),
	"rock":  Color(0.58, 0.52, 0.46),
	"grass": Color(0.28, 0.72, 0.22),
	"ice":   Color(0.55, 0.88, 0.95),
	"super": Color(1.00, 0.85, 0.10),
	"tent":  Color(0.90, 0.27, 0.20)
}
const TERRAIN_LABEL_COLORS: Dictionary = {
	"snow":  Color(0.08, 0.08, 0.25),
	"rock":  Color(0.95, 0.92, 0.88),
	"grass": Color(0.05, 0.18, 0.05),
	"ice":   Color(0.04, 0.22, 0.35),
	"super": Color(0.12, 0.05, 0.00),
	"tent":  Color(1.00, 0.94, 0.90)
}

var deck_data: Array[Dictionary]  = []
# Each slot: null  OR  {"data": {height, terrain}, "panel": Panel}
var hand_slots: Array             = []
var selected_slot: int            = -1   # -1 = nothing selected

# No-repeat rule: track last placed terrain per slot
var _last_placed_terrain: String = ""
var _last_placed_slot: int       = -1

var total_height: int  = 0
var cards_placed: int  = 0
var game_state: String = "playing"   # "playing" | "won" | "failed"

# Phase 2 (rule kicks in after RULE_THRESHOLD)
var phase2_active: bool      = false
var cards_since_phase2: int  = 0
var _checkpoint_label: Label = null
var _high_score_label: Label = null
var high_score: int          = 0

# Streak → super block
var streak_terrain: String = ""
var streak_count: int      = 0
@export var max_super_blocks: int = 3   ## Max super blocks allowed in hand at once
var _super_slots: Array[int]   = []    # slots that hold super blocks
var _super_pending_count: int  = 0     # earned but waiting for an empty slot

# Tent block
var _tent_slots: Array[int]  = []    # slots that hold tent cards
var _tent_pending: bool      = false  # a tent card is queued for next refill
var _just_placed_tent: bool  = false  # flag to trigger effects in callback

const _SAVE_PATH := "user://summit_scores.cfg"
const _SAVE_SECTION := "scores"

# ── Oxygen ────────────────────────────────────────────────────────────
@export_group("Oxygen")
@export var oxygen_decay_base:      float = 2.0   ## /s at height 0
@export var oxygen_decay_per_unit:  float = 0.10  ## extra /s per height unit
@export var oxygen_decay_max:       float = 8.0   ## hard cap on decay rate /s
@export var oxygen_recover_on_card: float = 15.0  ## recovered each card placed
@export var oxygen_warn_threshold:  float = 30.0  ## bar turns red below this
@export var oxygen_bar_pos:         Vector2 = Vector2(20.0, 52.0) ## 氧氣條位置
@export var oxygen_bar_size:        Vector2 = Vector2(160.0, 12.0) ## 氧氣條尺寸

var oxygen: float = 100.0

# ── Hazards ───────────────────────────────────────────────────────────
@export_group("Hazards")
@export var wind_threshold:       int   = 25
@export var freeze_threshold:     int   = 35
@export var hypoxia_threshold:    int   = 45
@export var wind_interval_min:    float = 4.0
@export var wind_interval_max:    float = 8.0
@export var freeze_interval_min:  float = 7.0
@export var freeze_interval_max:  float = 14.0

const FREEZE_CLICKS_NEEDED: int = 3

@export_group("Blizzard")
@export var blizzard_trigger_height: int   = 100   ## Height at which blizzard can first occur
@export var blizzard_interval_min:   float = 15.0  ## Min seconds between blizzard rolls
@export var blizzard_interval_max:   float = 35.0  ## Max seconds between blizzard rolls
@export var blizzard_duration_min:   float = 6.0   ## Min blizzard duration
@export var blizzard_duration_max:   float = 12.0  ## Max blizzard duration
@export var blizzard_trigger_chance: float = 0.60  ## Probability per interval roll (0–1)

@export_group("Weight")
@export var drag_base_speed:      float = 15.0  ## Ghost lerp speed for a height-1 card
@export var drag_heavy_threshold: int   = 5     ## Cards above this value show HEAVY indicator

var _frozen_slot:       int   = -1
var _freeze_click_count: int  = 0
var _wind_timer:        float = 0.0
var _wind_next:         float = 6.0
var _freeze_timer:      float = 0.0
var _freeze_next:       float = 10.0

# ── Hazard UI ─────────────────────────────────────────────────────────
var _oxygen_bg:         ColorRect = null
var _oxygen_bar:        ColorRect = null
var _hypoxia_overlay:   ColorRect = null
var _hypoxia_tween:     Tween     = null

var stack_mgr: Node
var cam_ctrl: Node
var particle_mgr: Node
var audio_mgr: Node
var card_scene: PackedScene

var _settings_window: SettingsWindow = null
var _pre_settings_state: String = "playing"

# Blizzard
var _blizzard_layer:     CanvasLayer     = null
var _blizzard_overlay:   BlizzardOverlay = null
var _blizzard_active:    bool            = false
var _blizzard_timer:     float           = 0.0
var _blizzard_next:      float           = 20.0
var _blizzard_dur_timer: float           = 0.0
var _blizzard_dur:       float           = 0.0

# Weight drag ghost
var _drag_ghost:     Panel   = null
var _drag_ghost_pos: Vector2 = Vector2.ZERO

# HUD status labels
var _status_blizzard_lbl: Label = null
var _status_heavy_lbl:    Label = null

@onready var hud: Control         = $"../UI/HUD"
@onready var height_label: Label  = $"../UI/HUD/HeightLabel"
@onready var score_label: Label   = $"../UI/HUD/ScoreLabel"
@onready var target_label: Label  = $"../UI/HUD/TargetLabel"
@onready var hint_label: Label = $"../UI/HUD/HintLabel"

@onready var game_over_panel: Control = $"../UI/GameOverPanel"
@onready var win_label: Label     = $"../UI/GameOverPanel/WinLabel"
@onready var restart_btn: Button  = $"../UI/GameOverPanel/RestartButton"

var _first_card_placed: bool = false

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

	height_label.position = height_label_pos
	height_label.add_theme_font_size_override("font_size", 36)
	height_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	height_label.size.x = 160.0

	_create_settings_button()

	game_over_panel.hide()
	_load_high_score()
	_generate_deck()
	_fill_hand()
	_create_checkpoint_ui()
	_create_oxygen_bar()
	_update_ui()

	oxygen     = 100.0
	_wind_next    = randf_range(wind_interval_min, wind_interval_max)
	_freeze_next  = randf_range(freeze_interval_min, freeze_interval_max)
	_blizzard_next = randf_range(blizzard_interval_min, blizzard_interval_max)
	_spawn_blizzard_overlay()
	_create_status_labels()
	
	hint_label.add_theme_font_size_override("font_size", 28) # 稍微再大一點
	hint_label.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1)) # 深色字

	# 設定描邊顏色為純白
	hint_label.add_theme_color_override("font_outline_color", Color(1, 1, 1)) 
	# 設定描邊寬度（數值越大越厚，建議 4-8 之間）
	hint_label.add_theme_constant_override("outline_size", 6)
	# 加個陰影讓它在不同背景下都清晰（選配）
	hint_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.2))
	hint_label.add_theme_constant_override("shadow_offset_x", 1)
	hint_label.add_theme_constant_override("shadow_offset_y", 1)

# ── Update ───────────────────────────────────────────────────────────

func _process(delta: float) -> void:
	if game_state != "playing":
		return

	# ── Oxygen decay — suspended when resting at a full tent ──────────
	if _first_card_placed and not (_is_top_card_tent() and oxygen >= 100.0):
		var rate := minf(oxygen_decay_base + total_height * oxygen_decay_per_unit, oxygen_decay_max)
		oxygen = maxf(0.0, oxygen - rate * delta)
	_update_oxygen_bar()
	if oxygen <= 0.0:
		_trigger_fail()
		return

	# ── Hazards suppressed while resting at tent ─────────────────────
	if not (_is_top_card_tent() and oxygen >= 100.0):
		# ── Wind gust timer ───────────────────────────────────────────
		if total_height > wind_threshold:
			_wind_timer += delta
			if _wind_timer >= _wind_next:
				_wind_timer = 0.0
				_wind_next  = randf_range(wind_interval_min, wind_interval_max)
				_trigger_wind()

		# ── Freeze timer (only when no slot is already frozen) ────────
		if total_height > freeze_threshold and _frozen_slot < 0:
			_freeze_timer += delta
			if _freeze_timer >= _freeze_next:
				_freeze_timer = 0.0
				_freeze_next  = randf_range(freeze_interval_min, freeze_interval_max)
				_trigger_freeze()

		# ── Blizzard timer ────────────────────────────────────────────
		if total_height > blizzard_trigger_height:
			if not _blizzard_active:
				_blizzard_timer += delta
				if _blizzard_timer >= _blizzard_next:
					_blizzard_timer = 0.0
					_blizzard_next  = randf_range(blizzard_interval_min, blizzard_interval_max)
					if randf() < blizzard_trigger_chance:
						_start_blizzard()
			else:
				_blizzard_dur_timer += delta
				if _blizzard_dur_timer >= _blizzard_dur:
					_stop_blizzard()

	# ── Hypoxia overlay ───────────────────────────────────────────────
	if total_height > hypoxia_threshold and _hypoxia_tween == null:
		_start_hypoxia()

	# ── Weight drag ghost follow ──────────────────────────────────────
	#if is_instance_valid(_drag_ghost):
		#var target := get_viewport().get_mouse_position() \
			#- Vector2(CARD_W_UI * 0.5, CARD_H_UI * 0.5)
		#var h := 1
		#if selected_slot >= 0 and hand_slots[selected_slot] != null:
			#h = ((hand_slots[selected_slot] as Dictionary)["data"]["height"]) as int
		#_drag_ghost_pos = _drag_ghost_pos.lerp(
			#target, (drag_base_speed / maxf(float(h), 1.0)) * delta)
		#_drag_ghost.position = _drag_ghost_pos

# ── Deck ────────────────────────────────────────────────────────────

func _generate_deck() -> void:
	deck_data.clear()
	# snow: 1–3 only | rock: 7–9 only | grass: odd 1–9 | ice: even 2/4/6
	var rules: Dictionary = {
		"snow":  [1, 2, 3],
		"rock":  [7, 8, 9],
		"grass": [1, 3, 5, 7, 9],
		"ice":   [2, 4, 6]
	}
	for _rep in range(6):
		for terrain in rules:
			for h in rules[terrain]:
				deck_data.append({"height": h, "terrain": terrain})
	deck_data.shuffle()

func _pop_card_data(exclude_terrain: String = "") -> Dictionary:
	_refill_if_terrain_exhausted()
	if exclude_terrain.is_empty():
		return deck_data.pop_back()
	# Search from top of deck for first card that isn't the excluded terrain
	for i in range(deck_data.size() - 1, -1, -1):
		if deck_data[i]["terrain"] != exclude_terrain:
			var card: Dictionary = deck_data[i]
			deck_data.remove_at(i)
			return card
	# Fallback: deck is all the same terrain, just pop normally
	return deck_data.pop_back()

func _refill_if_terrain_exhausted() -> void:
	if deck_data.is_empty():
		_generate_deck()
		return
	var terrains := ["snow", "rock", "grass", "ice"]
	for t in terrains:
		var found := false
		for card in deck_data:
			if card["terrain"] == t:
				found = true
				break
		if not found:
			_append_deck_batch()
			return

func _append_deck_batch() -> void:
	var rules: Dictionary = {
		"snow":  [1, 2, 3],
		"rock":  [7, 8, 9],
		"grass": [1, 3, 5, 7, 9],
		"ice":   [2, 4, 6]
	}
	var batch: Array[Dictionary] = []
	for terrain in rules:
		for h in rules[terrain]:
			batch.append({"height": h, "terrain": terrain})
	batch.shuffle()
	deck_data.append_array(batch)

# ── Hand (UI space, always visible) ─────────────────────────────────

func _hand_x(slot: int) -> float:
	var total_w: float = HAND_SIZE * CARD_W_UI + (HAND_SIZE - 1) * CARD_GAP
	var start_x: float = (1280.0 - total_w) * 0.5
	return start_x + slot * (CARD_W_UI + CARD_GAP)

func _fill_hand() -> void:
	# Inject pending tent card into first available empty slot
	if _tent_pending:
		for i in HAND_SIZE:
			if hand_slots[i] == null and i not in _super_slots and i not in _tent_slots:
				_spawn_tent_hand_ui(i)
				_tent_pending = false
				break

	# Inject pending super block into first available empty slot
	while _super_pending_count > 0:
		var injected := false
		for i in HAND_SIZE:
			if hand_slots[i] == null and i not in _super_slots:
				_spawn_super_hand_ui(i)
				_super_pending_count -= 1
				injected = true
				break
		if not injected:
			break

	# Critical guarantee: the slot we're about to fill IS the checkpoint card.
	# Force it to be exactly the value needed to reach the next ×10.
	var forced_slot := -1
	if _is_critical_zone() and _last_placed_slot >= 0 \
			and hand_slots[_last_placed_slot] == null:
		var needed := (CHECKPOINT_MODULO - total_height % CHECKPOINT_MODULO) % CHECKPOINT_MODULO
		if needed > 0 and not _hand_contains_value(needed):
			forced_slot = _last_placed_slot
			var terrain := _terrain_for_value_excluding(needed, _last_placed_terrain)
			_build_hand_panel(forced_slot, {"height": needed, "terrain": terrain})

	for i in HAND_SIZE:
		if hand_slots[i] == null and i not in _super_slots and i not in _tent_slots and i != forced_slot:
			var exclude := _last_placed_terrain if i == _last_placed_slot else ""
			_spawn_hand_ui(i, exclude)

	# Exclusion consumed — reset for next placement
	_last_placed_terrain = ""
	_last_placed_slot = -1

	_ensure_solvable()

func _spawn_hand_ui(slot: int, exclude_terrain: String = "") -> void:
	var data := _pop_card_data(exclude_terrain)
	_build_hand_panel(slot, data)

func _spawn_super_hand_ui(slot: int) -> void:
	var data := {"height": _super_block_height(), "terrain": "super"}
	_super_slots.append(slot)
	_build_hand_panel(slot, data)

func _spawn_tent_hand_ui(slot: int) -> void:
	var data := {"height": 10, "terrain": "tent"}
	_tent_slots.append(slot)
	_build_hand_panel(slot, data)

func _build_hand_panel(slot: int, data: Dictionary) -> void:
	var panel := Panel.new()
	panel.size     = Vector2(CARD_W_UI, CARD_H_UI)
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
	lbl.name = "HeightLabel"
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
	_super_slots.erase(slot)
	_tent_slots.erase(slot)
	if slot == _frozen_slot:
		_frozen_slot = -1
		_freeze_click_count = 0

# ── Selection ────────────────────────────────────────────────────────

func _on_hand_panel_clicked(slot: int) -> void:
	if AudioServer.get_bus_volume_db(0) < -79:
		AudioServer.set_bus_mute(0, false)
		
	
	if game_state != "playing":
		return
	if hand_slots[slot] == null:
		return

	# Frozen slot: count clicks to thaw — cannot select until unfrozen
	if slot == _frozen_slot:
		_freeze_click_count += 1
		_update_freeze_label()
		if _freeze_click_count >= FREEZE_CLICKS_NEEDED:
			_apply_freeze_visual(_frozen_slot, false)
			_frozen_slot = -1
		return

	if selected_slot == slot:
		_deselect()
		hint_label.text = ""
		return

	_deselect()
	selected_slot = slot
	_set_panel_selected(slot, true)
	#_create_drag_ghost(slot)
	
	# --- 新增：動態功能提示 ---
	var data = hand_slots[slot]["data"]
	match data["terrain"]:
		"tent":
			hint_label.add_theme_color_override("font_color", Color(0.5, 0.1, 0.1)) # 深紅色
			hint_label.text = "⛺ TENT: Refills Oxygen & Clears Frostbite. Safe zone!"
		"super":
			hint_label.add_theme_color_override("font_color", Color(0.4, 0.3, 0.0)) # 深金色
			var h = data["height"]
			if h == 10:
				hint_label.text = "⭐ GOLDEN 10: Placing this awards a TENT next turn!"
			else:
				hint_label.text = "⭐ SUPER: Fills the gap to the next 10m."
		_:
			hint_label.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2)) # 一般深灰色
			hint_label.text = "Terrain: " + data["terrain"].capitalize() + " | Altitude: +" + str(data["height"]) + "m"
			
func _deselect() -> void:
	if selected_slot >= 0 and selected_slot < HAND_SIZE:
		_set_panel_selected(selected_slot, false)
	selected_slot = -1
	# --- 新增 ---
	if is_instance_valid(hint_label):
		hint_label.text = ""
	_remove_drag_ghost()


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

func _unhandled_input(event: InputEvent) -> void:
	# ESC opens settings from anywhere except terminal states
	if event is InputEventKey and (event as InputEventKey).pressed:
		if (event as InputEventKey).keycode == KEY_ESCAPE:
			if game_state == "playing":
				_open_settings()
				get_viewport().set_input_as_handled()
			return

	if game_state != "playing":
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var mp := get_viewport().get_mouse_position()
			if _is_in_stack_zone(mp) and selected_slot >= 0:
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
	var is_super := slot in _super_slots
	var is_tent  := slot in _tent_slots
	_deselect()
	_remove_hand_slot(slot)

	if is_super:
		# Super block: if value == 10 award a tent on next refill
		var height := _super_block_height()
		if height == 10:
			_tent_pending = true
		streak_terrain = "super"
		streak_count   = 0
		var card: Node = card_scene.instantiate()
		card.setup(height, "super")
		stack_mgr.add_card(card)
	elif is_tent:
		# Tent block: adaptive height, triggers rest effects
		_just_placed_tent = true
		var height := (data["height"]) as int
		var card: Node = card_scene.instantiate()
		card.setup(height, "tent")
		stack_mgr.add_card(card)
	else:
		# Normal card
		_last_placed_terrain = data["terrain"] as String
		_last_placed_slot    = slot
		_update_streak(data["terrain"] as String)
		var card: Node = card_scene.instantiate()
		card.setup(data["height"] as int, data["terrain"] as String)
		stack_mgr.add_card(card)

# ── Stack feedback ────────────────────────────────────────────────────

func _on_card_placed_on_stack(card_height: int) -> void:
	_first_card_placed = true
	var prev_height := total_height
	total_height += card_height
	cards_placed  += 1

	# ── Tent effects ──────────────────────────────────────────────────
	var was_tent := _just_placed_tent
	if _just_placed_tent:
		_just_placed_tent = false
		_clear_all_freezes()
		_tween_oxygen_refill()
		_stop_blizzard()
	else:
		oxygen = minf(100.0, oxygen + oxygen_recover_on_card)

	# ── Milestone 100 guarantee: award tent when crossing ×100 ────────
	if prev_height / 100 < total_height / 100:
		_tent_pending = true

	# ── Phase 2 activation ──
	if not phase2_active and total_height >= RULE_THRESHOLD:
		phase2_active = true
		cards_since_phase2 = 0
		_show_phase2_notice()

	# ── Checkpoint check ──
	if phase2_active:
		if was_tent:
			# Tent acts as the 5th card: resets the window without triggering a check
			cards_since_phase2 = 0
		else:
			cards_since_phase2 += 1
			if cards_since_phase2 % CHECKPOINT_EVERY == 0:
				if total_height % CHECKPOINT_MODULO != 0:
					_update_ui()
					emit_signal("height_changed", total_height, cards_placed)
					_trigger_fail()
					return

	_update_ui()
	_update_checkpoint_ui()
	emit_signal("height_changed", total_height, cards_placed)
	get_tree().create_timer(card_deal_delay).timeout.connect(_fill_hand)

# ── UI ────────────────────────────────────────────────────────────────

func _create_checkpoint_ui() -> void:
	_checkpoint_label = Label.new()
	_checkpoint_label.add_theme_font_size_override("font_size", 16)
	_checkpoint_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.20, 1.0))
	_checkpoint_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	_checkpoint_label.add_theme_constant_override("shadow_offset_x", 1)
	_checkpoint_label.add_theme_constant_override("shadow_offset_y", 1)
	_checkpoint_label.position = Vector2(20, 128)
	_checkpoint_label.visible = false
	hud.add_child(_checkpoint_label)

	# High score label — top right
	_high_score_label = Label.new()
	_high_score_label.add_theme_font_size_override("font_size", 20)
	_high_score_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35, 1.0))
	_high_score_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_high_score_label.add_theme_constant_override("shadow_offset_x", 2)
	_high_score_label.add_theme_constant_override("shadow_offset_y", 2)
	_high_score_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_high_score_label.offset_left   = -240.0
	_high_score_label.offset_top    = 18.0
	_high_score_label.offset_right  = -16.0
	_high_score_label.offset_bottom = 52.0
	_high_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_high_score_label.text = "BEST  %d" % high_score
	_high_score_label.visible = false
	hud.add_child(_high_score_label)

func _update_checkpoint_ui() -> void:
	if not phase2_active or not is_instance_valid(_checkpoint_label):
		return
	var cards_left := CHECKPOINT_EVERY - (cards_since_phase2 % CHECKPOINT_EVERY)
	if cards_left == CHECKPOINT_EVERY:
		cards_left = 5   # just hit a checkpoint
	var next_required := int(ceil(float(total_height) / CHECKPOINT_MODULO)) * CHECKPOINT_MODULO
	if total_height % CHECKPOINT_MODULO == 0:
		next_required = total_height + CHECKPOINT_MODULO
	_checkpoint_label.text = "CHECKPOINT: %d cards left\nGOAL: Reach a multiple of 10m (Next: %dm)" % [cards_left, next_required]

	# Flash red when only 1 card left before checkpoint
	if cards_left == 1:
		_checkpoint_label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.15, 1.0))
	else:
		_checkpoint_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.20, 1.0))

func _show_phase2_notice() -> void:
	if not is_instance_valid(_checkpoint_label):
		return
	_checkpoint_label.visible = true
	_checkpoint_label.text = "⚠  PHASE 2 — every %d cards must land on ×%d" % [
		CHECKPOINT_EVERY, CHECKPOINT_MODULO]
	# Fade to normal checkpoint display after 2s
	await get_tree().create_timer(2.0).timeout
	_update_checkpoint_ui()

func _update_ui() -> void:
	height_label.text = "ALT  %d" % total_height+ " m"
	score_label.text  = "×%d" % cards_placed
	target_label.text = "P2 @  %d" % RULE_THRESHOLD if not phase2_active else "PHASE 2"
	_refresh_super_display()

func _refresh_super_display() -> void:
	if _super_slots.is_empty():
		return
	var new_h := _super_block_height()
	for s in _super_slots:
		var entry = hand_slots[s]
		if entry == null or not (entry is Dictionary):
			continue
		entry["data"]["height"] = new_h
		var lbl := (entry["panel"] as Panel).get_node_or_null("HeightLabel") as Label
		if lbl:
			lbl.text = str(new_h)

# ── End game (celebration animation — used for both natural stop & checkpoint fail) ──

func _trigger_fail() -> void:
	if game_state != "playing":
		return
	game_state = "failed"

	# Check & save high score
	var is_new_record := total_height > high_score
	if is_new_record:
		high_score = total_height
		_save_high_score()
		if is_instance_valid(_high_score_label):
			_high_score_label.text = "BEST  %d" % high_score
			_high_score_label.visible = true

	# Celebration animation
	emit_signal("game_won", total_height)
	audio_mgr.duck_bgm()
	audio_mgr.play_win_sound()
	audio_mgr.play_summit_loop()
	cam_ctrl.shake(1.2, 18.0)

	# Particle burst at current card positions (before hiding)
	var positions: Array = []
	for c in stack_mgr.cards:
		if is_instance_valid(c):
			positions.append(c.global_position)
	particle_mgr.play_summit_burst(positions)

	# Build summit mountain, replace physics cards, fly camera to frame it
	var cards_data: Array = stack_mgr.get_cards_data_from_bottom()
	var world_node: Node = get_node_or_null("../World")
	if world_node != null and cards_data.size() > 0:
		var mountain := SummitMountainRenderer.new()
		world_node.add_child(mountain)
		mountain.global_position = (stack_mgr.cards[0] as Node2D).global_position
		mountain.setup(cards_data)
		stack_mgr.hide_all_cards()
		cam_ctrl.fly_to_overview_with_target(mountain)
	else:
		cam_ctrl.fly_to_overview()

	await get_tree().create_timer(2.5).timeout

	# Build result panel text
	win_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.15, 1.0))
	if is_new_record:
		win_label.text = "NEW RECORD!\n%d" % total_height
	else:
		win_label.text = "HEIGHT  %d\nBEST  %d" % [total_height, high_score]
	if is_instance_valid(_high_score_label):
		_high_score_label.visible = true
	game_over_panel.show()

# ── Tent helpers ─────────────────────────────────────────────────────

## Instantly remove all active card freezes (tent placement perk).
func _clear_all_freezes() -> void:
	if _frozen_slot >= 0:
		_apply_freeze_visual(_frozen_slot, false)
		_frozen_slot       = -1
		_freeze_click_count = 0

## Smooth oxygen refill to 100 over ~1.5 s.
func _tween_oxygen_refill() -> void:
	var tw := create_tween()
	tw.tween_property(self, "oxygen", 100.0, 1.5).set_trans(Tween.TRANS_SINE)

## True when the top stacked card is a tent (enables oxygen rest).
func _is_top_card_tent() -> bool:
	if stack_mgr == null:
		return false
	return stack_mgr.get_top_terrain() == "tent"

# ── Super block ──────────────────────────────────────────────────────

func _super_block_height() -> int:
	if total_height % CHECKPOINT_MODULO == 0:
		return CHECKPOINT_MODULO
	return ((total_height / CHECKPOINT_MODULO) + 1) * CHECKPOINT_MODULO - total_height

func _update_streak(terrain: String) -> void:
	if terrain == streak_terrain:
		streak_count += 1
	else:
		streak_terrain = terrain
		streak_count   = 1
	if streak_count >= 4 and (_super_slots.size() + _super_pending_count) < max_super_blocks:
		streak_count = 0
		_award_super_block()

func _award_super_block() -> void:
	for i in HAND_SIZE:
		if hand_slots[i] == null and i not in _super_slots:
			_spawn_super_hand_ui(i)
			return
	_super_pending_count += 1

# ── Config ────────────────────────────────────────────────────────────

func _load_high_score() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(_SAVE_PATH) == OK:
		high_score = cfg.get_value(_SAVE_SECTION, "high_score", 0) as int

func _save_high_score() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(_SAVE_SECTION, "high_score", high_score)
	cfg.save(_SAVE_PATH)

# ── Solvability guarantee ─────────────────────────────────────────────

## After every fill, ensure at least one subset of hand cards sums to the
## value needed to reach the next multiple of CHECKPOINT_MODULO.
func _ensure_solvable() -> void:
	if not phase2_active:
		return
	if not _super_slots.is_empty() or not _tent_slots.is_empty():
		return   # super/tent block already provides the exact gap

	# Gather non-super slots and their height values
	var values:   Array[int] = []
	var slot_ids: Array[int] = []
	for i in HAND_SIZE:
		var entry = hand_slots[i]
		if entry != null and i not in _super_slots:
			values.append((entry as Dictionary)["data"]["height"] as int)
			slot_ids.append(i)

	if slot_ids.is_empty():
		return

	var mod    := CHECKPOINT_MODULO
	var target := (mod - total_height % mod) % mod

	# Enumerate all non-empty subsets (2^n − 1, max 31 iterations)
	var n := values.size()
	for mask in range(1, 1 << n):
		var s := 0
		for bit in n:
			if mask & (1 << bit):
				s += values[bit]
		if s % mod == target:
			return   # already solvable

	# ── Not solvable: push the needed card onto the top of the deck ──────
	# The current hand stays unchanged; the fix arrives on the next draw.
	var inject_value: int
	if target > 0:
		inject_value = target
	else:
		# total already on a multiple — inject complement of first card so
		# the pair sums to mod (e.g. 3 → inject 7, giving 3+7=10)
		inject_value = mod - values[0]

	deck_data.append({"height": inject_value, "terrain": _terrain_for_value(inject_value)})

func _hand_contains_value(value: int) -> bool:
	for i in HAND_SIZE:
		var entry = hand_slots[i]
		if entry != null and (entry as Dictionary)["data"]["height"] as int == value:
			return true
	return false

func _is_critical_zone() -> bool:
	return phase2_active \
		and _super_slots.is_empty() \
		and total_height > RULE_THRESHOLD \
		and cards_since_phase2 % CHECKPOINT_EVERY == CHECKPOINT_EVERY - 1

func _terrain_for_value_excluding(value: int, exclude: String) -> String:
	var rules := {"snow": [1,2,3], "rock": [7,8,9], "grass": [1,3,5,7,9], "ice": [2,4,6]}
	var options: Array = []
	for terrain in rules:
		if value in (rules[terrain] as Array) and terrain != exclude:
			options.append(terrain)
	if options.is_empty():
		return _terrain_for_value(value)   # all terrains for this value are excluded → override
	return options[randi() % options.size()]

func _terrain_for_value(value: int) -> String:  ## visible for testing
	# Return a random valid terrain that carries this height value
	var rules := {"snow": [1,2,3], "rock": [7,8,9], "grass": [1,3,5,7,9], "ice": [2,4,6]}
	var options: Array = []
	for terrain in rules:
		if value in (rules[terrain] as Array):
			options.append(terrain)
	if options.is_empty():
		return "rock"
	return options[randi() % options.size()]

# ── Oxygen UI ────────────────────────────────────────────────────────

func _create_oxygen_bar() -> void:
	_oxygen_bg = ColorRect.new()
	_oxygen_bg.color    = Color(0.08, 0.08, 0.08, 0.70)
	_oxygen_bg.size      = oxygen_bar_size
	_oxygen_bg.position = oxygen_bar_pos
	hud.add_child(_oxygen_bg)

	_oxygen_bar = ColorRect.new()
	_oxygen_bar.size      = oxygen_bar_size
	_oxygen_bar.position = oxygen_bar_pos
	hud.add_child(_oxygen_bar)
	_update_oxygen_bar()

func _update_oxygen_bar() -> void:
	if _oxygen_bar == null:
		return
	var t := clampf(oxygen / 100.0, 0.0, 1.0)
	# 根據導出的 oxygen_bar_size 動態調整寬度
	_oxygen_bar.size.x = oxygen_bar_size.x * t
	# Cyan (full) → red (empty)
	_oxygen_bar.color = Color(0.1, 0.7, 1.0).lerp(Color(1.0, 0.1, 0.1), 1.0 - t)
	if not _first_card_placed:
		# 開局未放置前，氧氣條顯示為金黃色或閃爍，代表「待機中」
		_oxygen_bar.color = Color(1.0, 0.9, 0.4) 
	else:
		# 正常消耗顏色：Cyan (full) → red (empty)
		_oxygen_bar.color = Color(0.1, 0.7, 1.0).lerp(Color(1.0, 0.1, 0.1), 1.0 - t)

# ── Hazard: Wind ─────────────────────────────────────────────────────

func _trigger_wind() -> void:
	if stack_mgr and stack_mgr.has_method("apply_wind_gust"):
		stack_mgr.apply_wind_gust()
	if particle_mgr and particle_mgr.has_method("play_wind"):
		particle_mgr.play_wind(stack_mgr.get_top_position())
	if cam_ctrl and cam_ctrl.has_method("shake"):
		cam_ctrl.shake(0.5, 9.0)

# ── Hazard: Freeze ────────────────────────────────────────────────────

func _trigger_freeze() -> void:
	var candidates: Array[int] = []
	for i in HAND_SIZE:
		if hand_slots[i] != null and i not in _super_slots:
			candidates.append(i)
	if candidates.is_empty():
		return
	_frozen_slot       = candidates[randi() % candidates.size()]
	_freeze_click_count = 0
	if selected_slot == _frozen_slot:
		_deselect()
	_apply_freeze_visual(_frozen_slot, true)

func _apply_freeze_visual(slot: int, frozen: bool) -> void:
	var entry = hand_slots[slot]
	if entry == null:
		return
	var panel: Panel = (entry as Dictionary)["panel"]
	if not is_instance_valid(panel):
		return
	if frozen:
		var overlay := ColorRect.new()
		overlay.name = "FreezeOverlay"
		overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		overlay.color        = Color(0.45, 0.80, 1.0, 0.55)
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(overlay)
		var lbl := Label.new()
		lbl.name = "FreezeLabel"
		lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
		lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		lbl.add_theme_constant_override("shadow_offset_x", 1)
		lbl.add_theme_constant_override("shadow_offset_y", 1)
		panel.add_child(lbl)
		_update_freeze_label()
	else:
		for child_name in ["FreezeOverlay", "FreezeLabel"]:
			var n := panel.get_node_or_null(child_name)
			if n:
				n.queue_free()

func _update_freeze_label() -> void:
	if _frozen_slot < 0:
		return
	var entry = hand_slots[_frozen_slot]
	if entry == null:
		return
	var panel: Panel = (entry as Dictionary)["panel"]
	if not is_instance_valid(panel):
		return
	var lbl := panel.get_node_or_null("FreezeLabel") as Label
	if lbl:
		lbl.text = "x%d" % (FREEZE_CLICKS_NEEDED - _freeze_click_count)

# ── Hazard: Hypoxia ───────────────────────────────────────────────────

func _start_hypoxia() -> void:
	if _hypoxia_overlay == null:
		_hypoxia_overlay = ColorRect.new()
		_hypoxia_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_hypoxia_overlay.color        = Color(0.25, 0.0, 0.40, 0.0)
		_hypoxia_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.add_child(_hypoxia_overlay)
	_hypoxia_tween = create_tween().set_loops()
	_hypoxia_tween.tween_property(_hypoxia_overlay, "color:a", 0.22, 0.9) \
		.set_trans(Tween.TRANS_SINE)
	_hypoxia_tween.tween_property(_hypoxia_overlay, "color:a", 0.0, 0.9) \
		.set_trans(Tween.TRANS_SINE)

# ── Settings ──────────────────────────────────────────────────────────────

func _create_settings_button() -> void:
	var btn := GearButton.new()
	btn.position = settings_btn_pos
	btn.pressed.connect(_open_settings)
	hud.add_child(btn)

func _open_settings() -> void:
	if _settings_window != null:
		return
	_pre_settings_state = game_state
	game_state = "settings"
	_settings_window = SettingsWindow.new()
	_settings_window.panel_position = settings_panel_pos
	_settings_window.closed.connect(_close_settings)
	get_parent().add_child(_settings_window)

func _close_settings() -> void:
	game_state = _pre_settings_state
	_settings_window = null   # SettingsWindow already queue_free'd itself

# ── Blizzard ─────────────────────────────────────────────────────────────

func _spawn_blizzard_overlay() -> void:
	_blizzard_layer = CanvasLayer.new()
	_blizzard_layer.layer = 5
	get_parent().add_child.call_deferred(_blizzard_layer)
	_blizzard_overlay = BlizzardOverlay.new()
	_blizzard_layer.add_child(_blizzard_overlay)

func _start_blizzard() -> void:
	if _blizzard_active or _blizzard_overlay == null:
		return
	_blizzard_active    = true
	_blizzard_dur       = randf_range(blizzard_duration_min, blizzard_duration_max)
	_blizzard_dur_timer = 0.0
	_blizzard_overlay.fade_in()
	if is_instance_valid(_status_blizzard_lbl):
		_status_blizzard_lbl.visible = true

func _stop_blizzard() -> void:
	if not _blizzard_active or _blizzard_overlay == null:
		return
	_blizzard_active = false
	_blizzard_overlay.fade_out()
	if is_instance_valid(_status_blizzard_lbl):
		_status_blizzard_lbl.visible = false

# ── Weight drag ghost ─────────────────────────────────────────────────────

func _create_drag_ghost(slot: int) -> void:
	_remove_drag_ghost()
	var entry = hand_slots[slot]
	if entry == null:
		return
	var data: Dictionary = (entry as Dictionary)["data"]
	var terrain_name: String = data["terrain"] as String
	var h := data["height"] as int
	_drag_ghost = Panel.new()
	_drag_ghost.size = Vector2(CARD_W_UI, CARD_H_UI)
	_drag_ghost.modulate     = Color(1.0, 1.0, 1.0, 0.50)
	_drag_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color     = TERRAIN_COLORS[terrain_name] if terrain_name in TERRAIN_COLORS else Color.WHITE
	style.border_color = Color(1.0, 0.88, 0.1, 0.7)
	style.set_border_width_all(2)
	style.set_corner_radius_all(5)
	_drag_ghost.add_theme_stylebox_override("panel", style)
	var lbl := Label.new()
	lbl.text = str(h)
	lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	lbl.add_theme_font_size_override("font_size", 38)
	var lc: Color = TERRAIN_LABEL_COLORS[terrain_name] if terrain_name in TERRAIN_LABEL_COLORS else Color.BLACK
	lbl.add_theme_color_override("font_color", lc)
	_drag_ghost.add_child(lbl)
	_drag_ghost_pos = get_viewport().get_mouse_position() - Vector2(CARD_W_UI * 0.5, CARD_H_UI * 0.5)
	_drag_ghost.position = _drag_ghost_pos
	hud.add_child(_drag_ghost)
	if h > drag_heavy_threshold and is_instance_valid(_status_heavy_lbl):
		_status_heavy_lbl.visible = true

func _remove_drag_ghost() -> void:
	if is_instance_valid(_drag_ghost):
		_drag_ghost.queue_free()
	_drag_ghost = null
	if is_instance_valid(_status_heavy_lbl):
		_status_heavy_lbl.visible = false

# ── HUD status labels ─────────────────────────────────────────────────────

func _create_status_labels() -> void:
	_status_blizzard_lbl = Label.new()
	_status_blizzard_lbl.text = "❄ BLIZZARD"
	_status_blizzard_lbl.add_theme_font_size_override("font_size", 15)
	_status_blizzard_lbl.add_theme_color_override("font_color", Color(0.75, 0.92, 1.0, 1.0))
	_status_blizzard_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_status_blizzard_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_status_blizzard_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_status_blizzard_lbl.position = Vector2(20.0, 70.0)
	_status_blizzard_lbl.visible  = false
	hud.add_child(_status_blizzard_lbl)

	_status_heavy_lbl = Label.new()
	_status_heavy_lbl.text = "⛰ HEAVY"
	_status_heavy_lbl.add_theme_font_size_override("font_size", 15)
	_status_heavy_lbl.add_theme_color_override("font_color", Color(0.92, 0.78, 0.55, 1.0))
	_status_heavy_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_status_heavy_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_status_heavy_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_status_heavy_lbl.position = Vector2(20.0, 90.0)
	_status_heavy_lbl.visible  = false
	hud.add_child(_status_heavy_lbl)

# ── Restart ───────────────────────────────────────────────────────────

func _restart_game() -> void:
	get_tree().reload_current_scene()
