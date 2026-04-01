class_name BlizzardOverlay
extends Node2D

## Full-screen snowstorm overlay drawn inside a CanvasLayer (layer=5) spawned by GameManager.
## GameManager calls fade_in() / fade_out() to trigger and dismiss blizzards.
## Snow particles use draw_circle to match the BackgroundController cloud aesthetic.

@export var flake_count:     int   = 80
@export var flake_speed_min: float = 50.0
@export var flake_speed_max: float = 140.0
@export var flake_size_min:  float = 2.0
@export var flake_size_max:  float = 5.5
@export var flake_drift_amp: float = 30.0  ## Horizontal sin-wave oscillation amplitude (px)
@export var max_opacity:     float = 0.72  ## Alpha ceiling at full intensity

var _flakes:       Array = []
var _opacity:      float = 0.0
var _active_tween: Tween = null

const _VP_W: float = 1280.0
const _VP_H: float = 720.0

# ── Lifecycle ──────────────────────────────────────────────────────────────

func _ready() -> void:
	_spawn_flakes()

func _spawn_flakes() -> void:
	_flakes.clear()
	for _i in flake_count:
		_flakes.append({
			"pos":   Vector2(randf() * _VP_W, randf() * _VP_H),
			"speed": randf_range(flake_speed_min, flake_speed_max),
			"size":  randf_range(flake_size_min, flake_size_max),
			"phase": randf() * TAU
		})

func _process(delta: float) -> void:
	if _opacity < 0.005:
		return
	var t := Time.get_ticks_msec() * 0.001
	for f in _flakes:
		f["pos"].y += f["speed"] * delta
		f["pos"].x += sin(t * 0.9 + f["phase"]) * flake_drift_amp * delta
		if f["pos"].y > _VP_H + 8.0:
			f["pos"].y = -8.0
			f["pos"].x = randf() * _VP_W
	queue_redraw()

func _draw() -> void:
	if _opacity < 0.005:
		return
	for f in _flakes:
		draw_circle(f["pos"], f["size"], Color(1.0, 1.0, 1.0, _opacity * 0.88))

# ── Public API ─────────────────────────────────────────────────────────────

func fade_in(duration: float = 1.5) -> void:
	if _active_tween:
		_active_tween.kill()
	_active_tween = create_tween()
	_active_tween.tween_property(self, "_opacity", max_opacity, duration) \
		.set_trans(Tween.TRANS_SINE)

func fade_out(duration: float = 2.5) -> void:
	if _active_tween:
		_active_tween.kill()
	_active_tween = create_tween()
	_active_tween.tween_property(self, "_opacity", 0.0, duration) \
		.set_trans(Tween.TRANS_SINE)
