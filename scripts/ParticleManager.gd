extends Node2D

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
