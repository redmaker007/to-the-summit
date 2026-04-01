extends Node2D

@export_group("Tent Smoke")
@export var smoke_puff_count:    int   = 5     ## Circles per smoke cluster
@export var smoke_base_radius:   float = 7.0   ## Starting circle radius in px
@export var smoke_final_radius:  float = 22.0  ## Radius at top of travel (controls spread)
@export var smoke_rise_distance: float = 67.0  ## Total vertical px travelled before fading out
@export var smoke_drift_x:       float = 8.0   ## Horizontal sine-wobble amplitude px/s
@export var smoke_lifetime:      float = 2.4   ## Seconds before smoke fully fades


# TentSmoke is globally available via its class_name — no preload needed.

# Pool of CPUParticles2D, reused for performance
const POOL_SIZE := 6

var _pool: Array[CPUParticles2D] = []
var _pool_idx: int = 0

func _ready() -> void:
	for i in POOL_SIZE:
		var p := _make_particles()
		add_child(p)
		_pool.append(p)

func _make_particles() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 28
	p.lifetime = 0.9
	p.speed_scale = 1.0

	# Spread
	p.direction = Vector2(0, -1)
	p.spread = 120.0
	p.gravity = Vector2(0, 300)

	# Velocity
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 160.0

	# Size
	p.scale_amount_min = 3.0
	p.scale_amount_max = 7.0
	p.scale_amount_curve = null

	# Color
	p.color = Color(0.9, 0.87, 0.82, 1.0)

	return p

func play_at(pos: Vector2, terrain: String = "snow") -> void:
	# Tent gets soft smoke puffs instead of a particle burst
	if terrain == "tent":
		for _i in 3:
			play_tent_smoke(pos + Vector2(randf_range(-14.0, 14.0), randf_range(-6.0, 4.0)))
		return

	var p: CPUParticles2D = _pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % POOL_SIZE

	p.global_position = pos

	# Terrain-tinted color
	match terrain:
		"snow":
			p.color = Color(0.92, 0.96, 1.0, 0.95)
		"rock":
			p.color = Color(0.65, 0.60, 0.54, 0.95)
		"grass":
			p.color = Color(0.40, 0.78, 0.30, 0.95)
		_:
			p.color = Color(0.9, 0.87, 0.82, 0.95)

	p.emitting = false
	p.emitting = true

## Horizontal wind streak. Spawns a fresh particle (auto-freed) so pool state is unaffected.
func play_wind(origin: Vector2) -> void:
	var dir  := 1.0 if randf() > 0.5 else -1.0
	var p    := _make_particles()
	p.amount                 = 20
	p.lifetime               = 0.7
	p.direction              = Vector2(dir, -0.2)
	p.spread                 = 22.0
	p.gravity                = Vector2(dir * 40.0, 120.0)
	p.initial_velocity_min   = 90.0
	p.initial_velocity_max   = 220.0
	p.scale_amount_min       = 2.0
	p.scale_amount_max       = 4.0
	p.color                  = Color(0.88, 0.94, 1.0, 0.65)
	p.global_position        = origin + Vector2(dir * -80.0, randf_range(-30.0, 30.0))
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)

## Soft cloud-style smoke cluster rising from a tent campfire.
## Uses TentSmoke (draw_circle) — same visual approach as BackgroundController clouds.
func play_tent_smoke(origin: Vector2) -> void:
	var s := TentSmoke.new()
	s.puff_count   = smoke_puff_count
	s.base_radius  = smoke_base_radius
	s.final_radius = smoke_final_radius
	s.rise_speed   = smoke_rise_distance / maxf(smoke_lifetime, 0.01)
	s.drift_x      = smoke_drift_x
	s.lifetime     = smoke_lifetime
	add_child(s)
	# global_position must be set AFTER add_child (node needs to be in tree first)
	s.global_position = origin + Vector2(randf_range(-6.0, 6.0), 0.0)

# Summit celebration — huge burst everywhere
func play_summit_burst(positions: Array) -> void:
	for pos in positions:
		for _i in range(2):
			var p := _make_particles()
			p.amount = 50
			p.initial_velocity_min = 120.0
			p.initial_velocity_max = 300.0
			p.lifetime = 1.5
			p.color = Color(1.0, 0.9, 0.2, 1.0)
			p.global_position = pos
			add_child(p)
			p.emitting = true
			# Auto-cleanup
			get_tree().create_timer(2.0).timeout.connect(p.queue_free)
