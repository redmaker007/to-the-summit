class_name SettingsWindow
extends CanvasLayer

## Full-screen dimmed settings overlay.
## Created dynamically by GameManager; emits `closed` when dismissed.

signal closed

@export var panel_position: Vector2 = Vector2(440.0, 210.0)  ## Top-left of the inner panel

var _audio_mgr: Node = null

func _ready() -> void:
	layer = 20   # above HUD (layer 10) and everything else
	_audio_mgr = get_node_or_null("/root/Main/Audio")
	_build_ui()

# ── Build ─────────────────────────────────────────────────────────────────

func _build_ui() -> void:
	# Full-screen dim that also blocks clicks from reaching the game
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color        = Color(0.0, 0.0, 0.0, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	# Panel background
	var panel := Panel.new()
	panel.position = panel_position
	panel.size     = Vector2(360.0, 230.0)
	var sty := StyleBoxFlat.new()
	sty.bg_color = Color(0.09, 0.08, 0.13, 0.97)
	sty.border_color = Color(0.50, 0.46, 0.38, 0.85)
	sty.set_border_width_all(2)
	sty.set_corner_radius_all(9)
	panel.add_theme_stylebox_override("panel", sty)
	add_child(panel)

	# Title
	var title := Label.new()
	title.text = "SETTINGS"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35, 1.0))
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top    = 20.0
	title.offset_bottom = 52.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(title)

	# Sliders
	var bgm_init = _audio_mgr.get_bgm_linear() if (_audio_mgr and _audio_mgr.has_method("get_bgm_linear")) else 1.0
	var sfx_init = _audio_mgr.get_sfx_linear() if (_audio_mgr and _audio_mgr.has_method("get_sfx_linear")) else 1.0
	_add_row(panel, "BGM",  84.0,  bgm_init, _on_bgm)
	_add_row(panel, "SFX", 148.0,  sfx_init, _on_sfx)

	# Close button
	var close_btn := Button.new()
	close_btn.text         = "CLOSE  [ESC]"
	close_btn.position     = Vector2(105.0, 183.0)
	close_btn.size         = Vector2(150.0, 34.0)
	close_btn.flat         = false
	close_btn.focus_mode   = Control.FOCUS_NONE
	close_btn.pressed.connect(_do_close)
	panel.add_child(close_btn)

# ── Row helper ────────────────────────────────────────────────────────────

func _add_row(parent: Control, label_text: String, y: float, init_val: float, cb: Callable) -> void:
	var lbl := Label.new()
	lbl.text     = label_text
	lbl.position = Vector2(26.0, y + 2.0)
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", Color(0.88, 0.86, 0.82, 1.0))
	parent.add_child(lbl)

	var slider := HSlider.new()
	slider.position  = Vector2(90.0, y + 4.0)
	slider.size      = Vector2(198.0, 24.0)
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step      = 0.01
	slider.value     = init_val
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(cb)
	parent.add_child(slider)

	var pct := Label.new()
	pct.text     = "%d%%" % int(init_val * 100.0)
	pct.position = Vector2(296.0, y + 2.0)
	pct.size     = Vector2(46.0, 24.0)
	pct.add_theme_font_size_override("font_size", 14)
	pct.add_theme_color_override("font_color", Color(0.65, 0.63, 0.58, 1.0))
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	parent.add_child(pct)

	# Keep percentage label in sync
	slider.value_changed.connect(func(v: float) -> void:
		pct.text = "%d%%" % int(v * 100.0))

# ── Callbacks ─────────────────────────────────────────────────────────────

func _on_bgm(v: float) -> void:
	if _audio_mgr and _audio_mgr.has_method("set_bgm_linear"):
		_audio_mgr.set_bgm_linear(v)

func _on_sfx(v: float) -> void:
	if _audio_mgr and _audio_mgr.has_method("set_sfx_linear"):
		_audio_mgr.set_sfx_linear(v)

# ── Dismiss ───────────────────────────────────────────────────────────────

func _do_close() -> void:
	emit_signal("closed")
	queue_free()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed:
		if (event as InputEventKey).keycode == KEY_ESCAPE:
			_do_close()
			get_viewport().set_input_as_handled()
