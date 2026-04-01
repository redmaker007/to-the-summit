class_name TentSmoke
extends Node2D

## One smoke cluster: overlapping soft circles that expand and drift upward.
## Spawned by ParticleManager.play_tent_smoke(); self-destructs after lifetime.
## Tweak all exports on the ParticleManager node — values are forwarded at spawn time.

# ── Per-instance config (set by spawner) ──────────────────────────────────
var puff_count:        int   = 5     ## Number of overlapping circles
var base_radius:       float = 7.0   ## Starting radius of each circle
var final_radius:      float = 22.0  ## Radius at end of lifetime (controls how wide it spreads)
var rise_speed:        float = 28.0  ## Upward speed in px/s (positive = up)
var drift_x:           float = 8.0   ## Max horizontal sine-wobble in px/s
var lifetime:          float = 2.4   ## Total lifespan in seconds

# ── Internal state ────────────────────────────────────────────────────────
# Each puff: { pos: Vector2, r_start: float, r_end: float, phase: float, drift: float }
var _puffs: Array = []
var _age:   float = 0.0

# ── Lifecycle ─────────────────────────────────────────────────────────────

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for _i in puff_count:
		var scale := rng.randf_range(0.65, 1.40)
		_puffs.append({
			"pos":     Vector2(rng.randf_range(-9.0, 9.0), rng.randf_range(-5.0, 5.0)),
			"r_start": base_radius  * scale,
			"r_end":   final_radius * scale,
			"phase":   rng.randf() * TAU,
			"drift":   rng.randf_range(-1.0, 1.0)
		})

func _process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		queue_free()
		return

	for puff in _puffs:
		var ph:    float   = puff["phase"]
		var lean:  float   = puff["drift"]
		# Horizontal: slow sine wobble + slight lean
		var dx: float = (sin(_age * 1.1 + ph) * drift_x + lean * 4.0) * delta
		# Vertical: constant rise (rise_speed > 0 → upward in screen space means -y)
		var dy: float = -rise_speed * delta
		puff["pos"] = (puff["pos"] as Vector2) + Vector2(dx, dy)

	queue_redraw()

func _draw() -> void:
	var t := clampf(_age / lifetime, 0.0, 1.0)
	# Envelope: fade in quickly (0→15 %), hold, fade out (60→100 %)
	var env: float
	if t < 0.15:
		env = t / 0.15
	elif t > 0.60:
		env = 1.0 - (t - 0.60) / 0.40
	else:
		env = 1.0

	for puff in _puffs:
		var pos: Vector2 = puff["pos"]
		var r: float     = lerpf(puff["r_start"], puff["r_end"], t)
		# Main body — warm grey, semi-transparent like cloud puffs
		draw_circle(pos, r,
			Color(0.75, 0.73, 0.71, 0.52 * env))
		# Soft highlight offset upward — identical trick to BackgroundController clouds
		draw_circle(pos + Vector2(0.0, -r * 0.30), r * 0.55,
			Color(0.90, 0.89, 0.88, 0.22 * env))
